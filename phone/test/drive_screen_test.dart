import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone/link.dart';
import 'package:phone/screens/drive.dart';
import 'package:phone/sensor_source.dart';
import 'package:phone/settings.dart';
import 'package:phone/steering.dart';
import 'package:shared_preferences/shared_preferences.dart';

const token = 0xAABBCCDD;

class FakeTransport implements DatagramTransport {
  final sent = <Uint8List>[];
  final controller = StreamController<Uint8List>.broadcast();
  bool closed = false;

  @override
  void send(Uint8List data) => sent.add(data);

  @override
  Stream<Uint8List> get incoming => controller.stream;

  @override
  void close() => closed = true;

  List<Uint8List> get states => sent.where((d) => d.length == 16).toList();
  List<Uint8List> get pings => sent.where((d) => d.length == 12).toList();
}

Offset topOf(WidgetTester t, String key) {
  final r = t.getRect(find.byKey(Key(key)));
  return Offset(r.center.dx, r.top);
}

int steerOf(Uint8List d) => ByteData.sublistView(d).getInt16(10, Endian.little);

class Rig {
  Rig(WidgetTester t)
      : settings = AppSettings(),
        sensor = FakeSensorSource(),
        transport = FakeTransport(),
        drivingCalls = [],
        tester = t {
    settings.steering
      ..smoothing = 0
      ..deadzone = 0
      ..maxAngleDeg = 60;
  }

  final WidgetTester tester;
  final AppSettings settings;
  final FakeSensorSource sensor;
  final FakeTransport transport;
  final List<bool> drivingCalls;

  Future<void> pump() async {
    await tester.pumpWidget(MaterialApp(
      home: DriveScreen(
        settings: settings,
        sensor: sensor,
        transport: transport,
        token: token,
        setDriving: (on) async => drivingCalls.add(on),
        nowMs: () => tester.binding.clock.now().millisecondsSinceEpoch,
      ),
    ));
    await tester.pump(const Duration(milliseconds: 50));
  }

  Future<void> openSettings() async {
    await tester.tap(find.byKey(const Key('settings')));
    await tester.pumpAndSettle();
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('sensor_angle_drives_steer_in_sent_packets', (t) async {
    final rig = Rig(t);
    await rig.pump();
    rig.sensor.emit(60);
    await t.pump(const Duration(milliseconds: 50));
    expect(steerOf(rig.transport.states.last), steerToInt16(1.0));
  });

  testWidgets('calibrate_button_zeroes_current_angle', (t) async {
    final rig = Rig(t);
    await rig.pump();
    rig.sensor.emit(20);
    await t.pump(const Duration(milliseconds: 20));
    await rig.openSettings();
    await t.tap(find.byKey(const Key('calibrate')));
    await t.pump();
    rig.sensor.emit(20);
    await t.pump(const Duration(milliseconds: 20));
    expect(steerOf(rig.transport.states.last), 0);
    rig.sensor.emit(80);
    await t.pump(const Duration(milliseconds: 20));
    expect(steerOf(rig.transport.states.last), steerToInt16(1.0));
  });

  testWidgets('changing_slider_updates_processor_and_saves_settings', (t) async {
    final rig = Rig(t);
    await rig.pump();
    await rig.openSettings();
    final slider = t.widget<Slider>(find.byKey(const Key('maxAngle')));
    slider.onChanged!(90);
    await t.pump();
    expect(rig.settings.steering.maxAngleDeg, 90);
    await t.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final saved = await SettingsStore.load();
      expect(saved.steering.maxAngleDeg, 90);
    });
    // The live processor uses the new value: 45 degrees is now half lock.
    await t.tapAt(const Offset(5, 5)); // dismiss sheet
    await t.pumpAndSettle();
    rig.sensor.emit(45);
    await t.pump(const Duration(milliseconds: 20));
    expect(steerOf(rig.transport.states.last), steerToInt16(0.5));
  });

  testWidgets('pedal_sensitivity_sliders_update_and_save_settings', (t) async {
    final rig = Rig(t);
    await rig.pump();
    await rig.openSettings();
    t.widget<Slider>(find.byKey(const Key('throttleSens'))).onChanged!(1.5);
    t.widget<Slider>(find.byKey(const Key('brakeSens'))).onChanged!(0.8);
    await t.pump();
    expect(rig.settings.pedals.throttleSensitivity, 1.5);
    expect(rig.settings.pedals.brakeSensitivity, 0.8);
    await t.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final saved = await SettingsStore.load();
      expect(saved.pedals.throttleSensitivity, 1.5);
      expect(saved.pedals.brakeSensitivity, 0.8);
    });
  });

  testWidgets('app_paused_calls_releaseAll_and_sends_neutral_state', (t) async {
    final rig = Rig(t);
    await rig.pump();
    final g = await t.startGesture(topOf(t, 'throttle'));
    await t.pump(const Duration(milliseconds: 20));
    final d = ByteData.sublistView(rig.transport.states.last);
    expect(d.getUint8(12), 255); // throttle held
    for (final s in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      t.binding.handleAppLifecycleStateChanged(s);
    }
    await t.pump(const Duration(milliseconds: 20));
    final after = ByteData.sublistView(rig.transport.states.last);
    expect(after.getUint8(12), 0);
    expect(after.getUint16(14, Endian.little), 0);
    await g.up();
  });

  testWidgets('status_bar_shows_disconnected_then_latency_after_echo', (t) async {
    final rig = Rig(t);
    await rig.pump();
    expect(find.text('PC DISCONNECTED'), findsOneWidget);
    await t.pump(const Duration(milliseconds: 20));
    rig.transport.controller.add(rig.transport.pings.first);
    await t.pump(); // delivers the stream event
    await t.pump(); // rebuilds with the new status
    expect(find.text('PC DISCONNECTED'), findsNothing);
    expect(find.textContaining('PC CONNECTED'), findsOneWidget);
  });

  String textOf(WidgetTester t, String key) =>
      t.widget<Text>(find.byKey(Key(key))).data!;

  testWidgets('dashboard_speed_follows_throttle_and_stays_zero_without_it', (t) async {
    final rig = Rig(t);
    await rig.pump();
    expect(textOf(t, 'speed'), '0');
    expect(textOf(t, 'gear'), '1');
    await t.pump(const Duration(seconds: 2));
    expect(textOf(t, 'speed'), '0');
    final g = await t.startGesture(topOf(t, 'throttle'));
    for (var i = 0; i < 30; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(int.parse(textOf(t, 'speed')), greaterThan(20));
    await g.up();
  });

  testWidgets('dashboard_gear_follows_up_and_down_buttons', (t) async {
    final rig = Rig(t);
    await rig.pump();
    var g = await t.startGesture(t.getCenter(find.byKey(const Key('shiftUp'))));
    await t.pump(const Duration(milliseconds: 100));
    await g.up();
    await t.pump(const Duration(milliseconds: 100));
    expect(textOf(t, 'gear'), '2');
    g = await t.startGesture(t.getCenter(find.byKey(const Key('shiftDown'))));
    await t.pump(const Duration(milliseconds: 100));
    await g.up();
    await t.pump(const Duration(milliseconds: 100));
    expect(textOf(t, 'gear'), '1');
  });

  testWidgets('gyro_reset_button_zeroes_current_angle', (t) async {
    final rig = Rig(t);
    await rig.pump();
    rig.sensor.emit(20);
    await t.pump(const Duration(milliseconds: 20));
    await t.tap(find.byKey(const Key('gyroReset')));
    await t.pump();
    rig.sensor.emit(20);
    await t.pump(const Duration(milliseconds: 20));
    expect(steerOf(rig.transport.states.last), 0);
  });

  testWidgets('leaving_screen_stops_link_and_turns_driving_mode_off', (t) async {
    final rig = Rig(t);
    await rig.pump();
    expect(rig.drivingCalls, [true]);
    await t.pumpWidget(const MaterialApp(home: SizedBox()));
    expect(rig.drivingCalls, [true, false]);
    expect(rig.transport.closed, isTrue);
    final d = ByteData.sublistView(rig.transport.states.last);
    expect(d.getUint8(12), 0);
    final count = rig.transport.sent.length;
    await t.pump(const Duration(seconds: 2));
    expect(rig.transport.sent.length, count);
  });

  testWidgets('sensor_error_shows_warning_and_screen_keeps_working', (t) async {
    final rig = Rig(t);
    await rig.pump();
    expect(find.textContaining('sensor'), findsNothing);
    rig.sensor.emitError(PlatformException(code: 'NO_SENSOR'));
    await t.pump();
    await t.pump();
    expect(find.textContaining('Tilt sensor unavailable'), findsOneWidget);
    // Pedals still send packets.
    final g = await t.startGesture(topOf(t, 'throttle'));
    await t.pump(const Duration(milliseconds: 20));
    expect(ByteData.sublistView(rig.transport.states.last).getUint8(12), 255);
    await g.up();
  });

  testWidgets('background_zeroes_steer_and_ignores_sensor_until_resumed', (t) async {
    final rig = Rig(t);
    await rig.pump();
    rig.sensor.emit(60);
    await t.pump(const Duration(milliseconds: 20));
    expect(steerOf(rig.transport.states.last), steerToInt16(1.0));
    for (final s in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      t.binding.handleAppLifecycleStateChanged(s);
    }
    await t.pump(const Duration(milliseconds: 20));
    expect(steerOf(rig.transport.states.last), 0);
    rig.sensor.emit(60); // sensor event arriving while backgrounded
    await t.pump(const Duration(milliseconds: 20));
    expect(steerOf(rig.transport.states.last), 0);
    for (final s in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      t.binding.handleAppLifecycleStateChanged(s);
    }
    rig.sensor.emit(60);
    await t.pump(const Duration(milliseconds: 20));
    expect(steerOf(rig.transport.states.last), steerToInt16(1.0));
  });
}
