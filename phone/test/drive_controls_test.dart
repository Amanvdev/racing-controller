import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone/input_controller.dart';
import 'package:phone/protocol.dart';
import 'package:phone/screens/drive_controls.dart';

Widget host(InputController input) => MaterialApp(
      home: Scaffold(body: DriveControls(input: input)),
    );

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
  });

  // Pedals are analog: top edge = full, bottom edge = none.
  Offset top(WidgetTester t, String key) {
    final r = t.getRect(find.byKey(Key(key)));
    return Offset(r.center.dx, r.top);
  }

  testWidgets('controls_fit_a_small_landscape_phone_without_overlap', (t) async {
    t.view.physicalSize = const Size(640, 290);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(host(InputController()));
    final screen = Offset.zero & const Size(640, 290);
    final rects = ['brake', 'throttle', 'handbrake', 'shiftDown', 'shiftUp']
        .map((k) => t.getRect(find.byKey(Key(k))))
        .toList();
    for (final r in rects) {
      expect(screen.contains(r.topLeft) && screen.contains(r.bottomRight - const Offset(1, 1)), isTrue);
    }
    for (var i = 0; i < rects.length; i++) {
      for (var j = i + 1; j < rects.length; j++) {
        expect(rects[i].overlaps(rects[j]), isFalse, reason: '$i vs $j');
      }
    }
  });

  testWidgets('throttle_pointer_down_sets_throttle_1_and_up_clears', (t) async {
    final input = InputController();
    await t.pumpWidget(host(input));
    final g = await t.startGesture(top(t, 'throttle'));
    expect(input.state.throttle, 1.0);
    await g.up();
    expect(input.state.throttle, 0.0);
  });

  // Finger position at a given pedal level: bottom edge = 0, top of the
  // slide range (the bottom of the tread pad) = 1.
  Offset at(WidgetTester t, String key, double level) {
    final r = t.getRect(find.byKey(Key(key)));
    return Offset(r.center.dx, r.bottom - level * (1 - pedalMaxZone) * r.height);
  }

  testWidgets('pedal_level_follows_finger_height_and_slides', (t) async {
    final input = InputController();
    await t.pumpWidget(host(input));
    final r = t.getRect(find.byKey(const Key('throttle')));
    final g = await t.startGesture(Offset(r.center.dx, r.bottom - 1));
    expect(input.state.throttle, closeTo(0, 0.02));
    await g.moveTo(at(t, 'throttle', 0.5));
    expect(input.state.throttle, closeTo(0.5, 0.01));
    await g.moveTo(Offset(r.center.dx, r.top - 80)); // slid past the top edge
    expect(input.state.throttle, 1.0);
    await g.moveTo(Offset(r.center.dx, r.bottom + 80)); // and past the bottom
    expect(input.state.throttle, 0.0);
    await g.up();
  });

  testWidgets('tread_pad_zone_at_the_top_is_full_for_both_pedals', (t) async {
    final input = InputController();
    await t.pumpWidget(host(input));
    for (final key in ['throttle', 'brake']) {
      final r = t.getRect(find.byKey(Key(key)));
      // Anywhere in the top pad, including just above its lower edge.
      final g = await t.startGesture(
          Offset(r.center.dx, r.top + r.height * pedalMaxZone * 0.9));
      final v = key == 'throttle' ? input.state.throttle : input.state.brake;
      expect(v, 1.0, reason: key);
      await g.up();
    }
    // Just below the pad is not yet full.
    final r = t.getRect(find.byKey(const Key('throttle')));
    final g = await t.startGesture(
        Offset(r.center.dx, r.top + r.height * (pedalMaxZone + 0.05)));
    expect(input.state.throttle, lessThan(1.0));
    expect(input.state.throttle, greaterThan(0.9));
    await g.up();
  });

  testWidgets('pedal_sensitivity_setting_changes_response_live', (t) async {
    final input = InputController();
    await t.pumpWidget(host(input));
    final g = await t.startGesture(at(t, 'brake', 0.75));
    expect(input.state.brake, closeTo(0.75, 0.01));
    input.pedals.brakeSensitivity = 2.0; // 0.75 ^ (1/2)
    await g.moveBy(const Offset(0, 1));
    await g.moveBy(const Offset(0, -1));
    expect(input.state.brake, closeTo(0.866, 0.01));
    await g.up();
  });

  testWidgets('throttle_and_brake_held_simultaneously_both_set', (t) async {
    final input = InputController();
    await t.pumpWidget(host(input));
    final a = await t.startGesture(top(t, 'throttle'), pointer: 1);
    final b = await t.startGesture(top(t, 'brake'), pointer: 2);
    expect(input.state.throttle, 1.0);
    expect(input.state.brake, 1.0);
    await a.up();
    expect(input.state.throttle, 0.0);
    expect(input.state.brake, 1.0);
    await b.up();
    expect(input.state.brake, 0.0);
  });

  testWidgets('pointer_cancel_releases', (t) async {
    final input = InputController();
    await t.pumpWidget(host(input));
    final g = await t.startGesture(top(t, 'throttle'));
    expect(input.state.throttle, 1.0);
    await g.cancel();
    expect(input.state.throttle, 0.0);
  });

  testWidgets('press_responds_on_pointer_down_without_waiting_for_tap_up',
      (t) async {
    final input = InputController();
    await t.pumpWidget(host(input));
    await t.startGesture(t.getCenter(find.byKey(const Key('handbrake'))));
    expect(input.state.buttons & Buttons.handbrake, Buttons.handbrake);
  });

  test('level_is_clamped_and_move_updates_only_that_pointer', () {
    final input = InputController();
    input.press(Control.throttle, 1, 1.7);
    expect(input.state.throttle, 1.0);
    input.press(Control.brake, 2, 0.4);
    input.move(1, -0.3);
    expect(input.state.throttle, 0.0);
    expect(input.state.brake, closeTo(0.4, 1e-9));
    input.move(99, 1.0); // unknown pointer is ignored
    expect(input.state.brake, closeTo(0.4, 1e-9));
  });

  test('two_fingers_on_one_pedal_use_the_higher_and_fall_back_on_release', () {
    final input = InputController();
    input.press(Control.throttle, 1, 0.3);
    input.press(Control.throttle, 2, 0.8);
    expect(input.state.throttle, closeTo(0.8, 1e-9));
    input.release(2);
    expect(input.state.throttle, closeTo(0.3, 1e-9));
  });

  test('sensitivity_is_a_power_curve_per_pedal', () {
    final input = InputController(
        pedals: PedalConfig()
          ..throttleSensitivity = 2.0
          ..brakeSensitivity = 0.5);
    input.press(Control.throttle, 1, 0.25);
    input.press(Control.brake, 2, 0.5);
    expect(input.state.throttle, closeTo(0.5, 1e-9)); // 0.25 ^ (1/2)
    expect(input.state.brake, closeTo(0.25, 1e-9)); // 0.5 ^ 2
    input.move(1, 0);
    input.move(2, 1);
    expect(input.state.throttle, 0.0);
    expect(input.state.brake, 1.0);
  });

  test('releaseAll_clears_every_control_and_buttons', () {
    final input = InputController();
    input.press(Control.throttle, 1);
    input.press(Control.brake, 2);
    input.press(Control.handbrake, 3);
    input.press(Control.shiftUp, 4);
    input.releaseAll();
    expect(input.state.throttle, 0.0);
    expect(input.state.brake, 0.0);
    expect(input.state.buttons, 0);
  });

  test('shift_and_handbrake_set_bitmask_bits', () {
    final input = InputController();
    input.press(Control.handbrake, 1);
    expect(input.state.buttons, Buttons.handbrake);
    input.press(Control.shiftUp, 2);
    expect(input.state.buttons, Buttons.handbrake | Buttons.shiftUp);
    input.press(Control.shiftDown, 3);
    expect(input.state.buttons,
        Buttons.handbrake | Buttons.shiftUp | Buttons.shiftDown);
    input.release(1);
    expect(input.state.buttons, Buttons.shiftUp | Buttons.shiftDown);
  });

  test('controller_notifies_only_on_change', () {
    final input = InputController();
    var n = 0;
    input.addListener(() => n++);
    input.press(Control.throttle, 1);
    expect(n, 1);
    input.press(Control.throttle, 2); // second finger, no state change
    expect(n, 1);
    input.release(1); // still held by pointer 2
    expect(n, 1);
    input.release(2);
    expect(n, 2);
    input.release(99); // unknown pointer
    input.releaseAll(); // already empty
    expect(n, 2);
  });

  test('setSteer_updates_state_without_notifying', () {
    final input = InputController();
    var n = 0;
    input.addListener(() => n++);
    input.setSteer(0.4);
    expect(input.state.steer, 0.4);
    expect(input.steerView.value, 0.4); // for the wheel indicator only
    expect(n, 0);
  });
}
