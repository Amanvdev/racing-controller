import 'dart:math';

/// Steering angle in degrees from the world "up" direction in device
/// coordinates (x, y). Positive = clockwise turn as the driver sees it.
/// Landscape-left upright is (1, 0); landscape-right is the same physical turn
/// with both components negated.
double steerAngleDegrees(double ux, double uy, {required bool landscapeLeft}) {
  final x = landscapeLeft ? ux : -ux;
  final y = landscapeLeft ? uy : -uy;
  return atan2(y, x) * 180 / pi;
}

class SteeringConfig {
  double maxAngleDeg = 60;
  double deadzone = 0.02;
  double curve = 1.0;
  double smoothing = 0.3;
}

class SteeringProcessor {
  SteeringProcessor(this.config);

  final SteeringConfig config;
  double zeroDeg = 0;
  double _prev = 0;

  void calibrate(double angleDeg) => zeroDeg = angleDeg;

  /// Returns steering in -1..1: normalize, deadzone, curve, smooth.
  double process(double angleDeg) {
    final n = ((angleDeg - zeroDeg) / config.maxAngleDeg).clamp(-1.0, 1.0);
    final mag = n.abs();
    final dz = config.deadzone;
    final afterDead = mag < dz ? 0.0 : (mag - dz) / (1 - dz);
    final curved = pow(afterDead, config.curve).toDouble();
    final target = n.isNegative ? -curved : curved;
    // Capped below 1.0: at exactly 1.0 the output would never leave its start value.
    final s = config.smoothing.clamp(0.0, 0.95);
    final out = s * _prev + (1 - s) * target;
    _prev = out;
    return out;
  }
}

int steerToInt16(double v) => (v.clamp(-1.0, 1.0) * 32767).round();
