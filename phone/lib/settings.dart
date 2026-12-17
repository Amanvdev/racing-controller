import 'package:shared_preferences/shared_preferences.dart';

import 'input_controller.dart';
import 'steering.dart';

const defaultPort = 9876;

class AppSettings {
  SteeringConfig steering = SteeringConfig();
  PedalConfig pedals = PedalConfig();
  String ip = '';
  int port = defaultPort;
  int? token;
  bool landscapeLeft = true;

  /// Forces every field into its allowed range (see spec).
  static AppSettings clamped(AppSettings s) {
    s.steering
      ..maxAngleDeg = s.steering.maxAngleDeg.clamp(30.0, 120.0)
      ..deadzone = s.steering.deadzone.clamp(0.0, 0.10)
      ..curve = s.steering.curve.clamp(0.5, 2.0)
      ..smoothing = s.steering.smoothing.clamp(0.0, 1.0);
    s.pedals
      ..throttleSensitivity = s.pedals.throttleSensitivity.clamp(0.5, 2.0)
      ..brakeSensitivity = s.pedals.brakeSensitivity.clamp(0.5, 2.0);
    if (s.port < 1024 || s.port > 65535) s.port = defaultPort;
    final t = s.token;
    if (t != null && (t < 0 || t > 9999)) s.token = null; // codes are 4 digits
    return s;
  }
}

class SettingsStore {
  static Future<AppSettings> load() async {
    final p = await SharedPreferences.getInstance();
    double d(String k, double fallback) {
      final v = p.get(k);
      return v is num && v.isFinite ? v.toDouble() : fallback;
    }

    final s = AppSettings();
    s.steering
      ..maxAngleDeg = d('maxAngleDeg', s.steering.maxAngleDeg)
      ..deadzone = d('deadzone', s.steering.deadzone)
      ..curve = d('curve', s.steering.curve)
      ..smoothing = d('smoothing', s.steering.smoothing);
    s.pedals
      ..throttleSensitivity = d('throttleSens', 1.0)
      ..brakeSensitivity = d('brakeSens', 1.0);
    final ip = p.get('ip');
    s.ip = ip is String ? ip : '';
    final port = p.get('port');
    s.port = port is int ? port : defaultPort;
    final token = p.get('token');
    s.token = token is int ? token : null;
    final ll = p.get('landscapeLeft');
    s.landscapeLeft = ll is bool ? ll : true;
    return AppSettings.clamped(s);
  }

  static Future<void> save(AppSettings s) async {
    final p = await SharedPreferences.getInstance();
    await p.setDouble('maxAngleDeg', s.steering.maxAngleDeg);
    await p.setDouble('deadzone', s.steering.deadzone);
    await p.setDouble('curve', s.steering.curve);
    await p.setDouble('smoothing', s.steering.smoothing);
    await p.setDouble('throttleSens', s.pedals.throttleSensitivity);
    await p.setDouble('brakeSens', s.pedals.brakeSensitivity);
    await p.setString('ip', s.ip);
    await p.setInt('port', s.port);
    final t = s.token;
    if (t == null) {
      await p.remove('token');
    } else {
      await p.setInt('token', t);
    }
    await p.setBool('landscapeLeft', s.landscapeLeft);
  }
}
