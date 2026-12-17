import 'package:flutter_test/flutter_test.dart';
import 'package:phone/settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('defaults_when_empty', () async {
    final s = await SettingsStore.load();
    expect(s.steering.maxAngleDeg, 60);
    expect(s.steering.deadzone, 0.02);
    expect(s.steering.curve, 1.0);
    expect(s.steering.smoothing, 0.3);
    expect(s.port, 9876);
    expect(s.ip, '');
    expect(s.token, isNull);
  });

  test('save_then_load_roundtrip', () async {
    final s = AppSettings();
    s.steering
      ..maxAngleDeg = 90
      ..deadzone = 0.05
      ..curve = 1.5
      ..smoothing = 0.6;
    s.ip = '192.168.1.20';
    s.port = 9000;
    s.token = 1234;
    await SettingsStore.save(s);
    final r = await SettingsStore.load();
    expect(r.steering.maxAngleDeg, 90);
    expect(r.steering.deadzone, 0.05);
    expect(r.steering.curve, 1.5);
    expect(r.steering.smoothing, 0.6);
    expect(r.ip, '192.168.1.20');
    expect(r.port, 9000);
    expect(r.token, 1234);
  });

  test('out_of_range_values_are_clamped_on_load', () async {
    SharedPreferences.setMockInitialValues({
      'maxAngleDeg': 500.0,
      'deadzone': 0.9,
      'curve': 0.0,
      'smoothing': 5.0,
      'port': 70000,
    });
    final s = await SettingsStore.load();
    expect(s.steering.maxAngleDeg, 120);
    expect(s.steering.deadzone, 0.10);
    expect(s.steering.curve, 0.5);
    expect(s.steering.smoothing, 1);
    expect(s.port, 9876);
  });

  test('old_8_digit_code_is_dropped_on_load', () async {
    SharedPreferences.setMockInitialValues({'token': 0xAABBCCDD});
    expect((await SettingsStore.load()).token, isNull);
  });

  test('nan_and_infinite_values_fall_back_to_defaults', () async {
    SharedPreferences.setMockInitialValues({
      'maxAngleDeg': double.nan,
      'curve': double.infinity,
    });
    final s = await SettingsStore.load();
    expect(s.steering.maxAngleDeg, 60);
    expect(s.steering.curve, 1.0);
  });

  test('pedal_sensitivity_defaults_roundtrips_and_is_clamped', () async {
    var s = await SettingsStore.load();
    expect(s.pedals.throttleSensitivity, 1.0);
    expect(s.pedals.brakeSensitivity, 1.0);
    s.pedals
      ..throttleSensitivity = 1.6
      ..brakeSensitivity = 0.7;
    await SettingsStore.save(s);
    s = await SettingsStore.load();
    expect(s.pedals.throttleSensitivity, 1.6);
    expect(s.pedals.brakeSensitivity, 0.7);
    SharedPreferences.setMockInitialValues({
      'throttleSens': 9.0,
      'brakeSens': double.nan,
    });
    s = await SettingsStore.load();
    expect(s.pedals.throttleSensitivity, 2.0);
    expect(s.pedals.brakeSensitivity, 1.0);
  });

  test('wrong_type_values_fall_back_to_defaults', () async {
    SharedPreferences.setMockInitialValues({
      'maxAngleDeg': 'abc',
      'port': 'xyz',
      'ip': 5,
    });
    final s = await SettingsStore.load();
    expect(s.steering.maxAngleDeg, 60);
    expect(s.port, 9876);
    expect(s.ip, '');
  });
}
