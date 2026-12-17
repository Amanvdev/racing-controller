/// Decorative instrument-cluster model. The game sends nothing back to the
/// phone, so speed, rpm, gear and fuel are simulated from the pedals and gear
/// buttons. They are for looks only and do not match the game.
class DashboardSim {
  double speedKmh = 0;
  double fuel = 1.0; // 0..1
  int gear = 1;

  static const idleRpmK = 0.9;
  static const redlineRpmK = 9.0;
  static const _gearTop = [0, 60.0, 100.0, 140.0, 180.0, 220.0, 260.0]; // km/h, index = gear

  double _manualHold = 0; // seconds during which auto-shifting is paused

  /// Engine speed in thousands of rpm.
  double get rpmK {
    final ratio = (speedKmh / _gearTop[gear]).clamp(0.0, 1.0);
    return idleRpmK + ratio * (redlineRpmK - idleRpmK);
  }

  void shiftUp() => _manual(gear + 1);
  void shiftDown() => _manual(gear - 1);

  void _manual(int g) {
    gear = g.clamp(1, 6);
    _manualHold = 2.0;
  }

  void step(double dt,
      {required double throttle, required double brake, bool handbrake = false}) {
    final top = _gearTop[gear];
    final accel = 30 * throttle * (1 - speedKmh / top).clamp(0.0, 1.0);
    final drag = 1 + 0.01 * speedKmh;
    final braking = 70 * brake + (handbrake ? 35 : 0);
    speedKmh = (speedKmh + (accel - drag - braking) * dt).clamp(0.0, 300.0);

    fuel = (fuel - (0.00005 + 0.002 * throttle) * dt).clamp(0.0, 1.0);

    if (_manualHold > 0) {
      _manualHold -= dt;
    } else if (gear < 6 && speedKmh >= 0.8 * _gearTop[gear]) {
      gear++;
    } else if (gear > 1 && speedKmh < 0.5 * _gearTop[gear - 1]) {
      gear--;
    }
  }
}
