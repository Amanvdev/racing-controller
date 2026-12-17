import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone/screens/connect.dart';
import 'package:phone/settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget app(void Function(String, int, int) onConnect) =>
    MaterialApp(home: ConnectScreen(onConnect: onConnect));

ElevatedButton connectButton(WidgetTester t) =>
    t.widget<ElevatedButton>(find.byKey(const Key('connect')));

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('connect_button_disabled_until_all_fields_valid', (t) async {
    await t.pumpWidget(app((_, _, _) {}));
    await t.pumpAndSettle();
    expect(connectButton(t).onPressed, isNull);
    await t.enterText(find.byKey(const Key('ip')), '192.168.1.20');
    await t.pump();
    expect(connectButton(t).onPressed, isNull); // token still empty
    await t.enterText(find.byKey(const Key('token')), '1234');
    await t.pump();
    expect(connectButton(t).onPressed, isNotNull); // port prefilled 9876
    await t.enterText(find.byKey(const Key('port')), '80');
    await t.pump();
    expect(connectButton(t).onPressed, isNull);
  });

  testWidgets('saved_values_prefill_fields', (t) async {
    SharedPreferences.setMockInitialValues(
        {'ip': '10.0.0.7', 'port': 9000, 'token': 1234});
    await t.pumpWidget(app((_, _, _) {}));
    await t.pumpAndSettle();
    expect(find.widgetWithText(TextField, '10.0.0.7'), findsOneWidget);
    expect(find.widgetWithText(TextField, '9000'), findsOneWidget);
    expect(find.widgetWithText(TextField, '1234'), findsOneWidget);
    expect(connectButton(t).onPressed, isNotNull);
  });

  testWidgets('tapping_connect_calls_onConnect_and_saves', (t) async {
    String? gotIp;
    int? gotPort, gotToken;
    await t.pumpWidget(app((ip, port, token) {
      gotIp = ip;
      gotPort = port;
      gotToken = token;
    }));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('ip')), ' 192.168.1.20 ');
    await t.enterText(find.byKey(const Key('token')), '1234');
    await t.pump();
    await t.tap(find.byKey(const Key('connect')));
    await t.pumpAndSettle();
    expect(gotIp, '192.168.1.20');
    expect(gotPort, 9876);
    expect(gotToken, 1234);
    final saved = await SettingsStore.load();
    expect(saved.ip, '192.168.1.20');
    expect(saved.token, 1234);
  });

  testWidgets('reconnect_keeps_steering_settings_changed_after_screen_loaded',
      (t) async {
    await t.pumpWidget(app((_, _, _) {}));
    await t.pumpAndSettle();
    // Simulates tuning in the Drive settings sheet while this screen stays mounted.
    final tuned = AppSettings();
    tuned.steering.maxAngleDeg = 90;
    await SettingsStore.save(tuned);
    await t.enterText(find.byKey(const Key('ip')), '192.168.1.20');
    await t.enterText(find.byKey(const Key('token')), '1234');
    await t.pump();
    await t.tap(find.byKey(const Key('connect')));
    await t.pumpAndSettle();
    final saved = await SettingsStore.load();
    expect(saved.steering.maxAngleDeg, 90);
    expect(saved.ip, '192.168.1.20');
  });

  testWidgets('connect_button_disabled_while_connecting_blocks_double_tap',
      (t) async {
    var calls = 0;
    final done = Completer<void>();
    await t.pumpWidget(MaterialApp(
      home: ConnectScreen(onConnect: (_, _, _) {
        calls++;
        return done.future;
      }),
    ));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('ip')), '192.168.1.20');
    await t.enterText(find.byKey(const Key('token')), '1234');
    await t.pump();
    await t.tap(find.byKey(const Key('connect')));
    await t.pump();
    await t.tap(find.byKey(const Key('connect')), warnIfMissed: false);
    await t.pump();
    expect(calls, 1);
    expect(connectButton(t).onPressed, isNull);
    done.complete();
    await t.pumpAndSettle();
    expect(connectButton(t).onPressed, isNotNull);
  });

  testWidgets('help_text_mentions_same_wifi_and_client_isolation', (t) async {
    await t.pumpWidget(app((_, _, _) {}));
    await t.pumpAndSettle();
    expect(find.textContaining('same Wi-Fi'), findsOneWidget);
    expect(find.textContaining('client isolation'), findsOneWidget);
  });
}
