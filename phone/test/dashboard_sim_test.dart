import 'package:flutter_test/flutter_test.dart';
import 'package:phone/dashboard_sim.dart';

void run(DashboardSim s, double seconds,
    {double throttle = 0, double brake = 0, bool handbrake = false}) {
  for (var t = 0.0; t < seconds; t += 0.033) {
    s.step(0.033, throttle: throttle, brake: brake, handbrake: handbrake);
  }
}

void main() {
  test('starts_stopped_in_first_gear_with_full_tank_and_idle_rpm', () {
    final s = DashboardSim();
    expect(s.speedKmh, 0);
    expect(s.gear, 1);
    expect(s.fuel, 1.0);
    expect(s.rpmK, closeTo(0.9, 1e-9));
  });

  test('throttle_accelerates_and_the_gearbox_shifts_up', () {
    final s = DashboardSim();
    run(s, 3, throttle: 1);
    final early = s.speedKmh;
    expect(early, greaterThan(20));
    run(s, 40, throttle: 1);
    expect(s.speedKmh, greaterThan(early));
    expect(s.gear, greaterThan(1));
  });

  test('rpm_and_speed_stay_in_range_under_full_throttle', () {
    final s = DashboardSim();
    for (var i = 0; i < 3000; i++) {
      s.step(0.033, throttle: 1, brake: 0);
      expect(s.rpmK, inInclusiveRange(0.9, 9.0));
      expect(s.speedKmh, inInclusiveRange(0, 300));
      expect(s.gear, inInclusiveRange(1, 6));
    }
  });

  test('brake_stops_the_car_and_speed_never_goes_negative', () {
    final s = DashboardSim();
    run(s, 10, throttle: 1);
    run(s, 15, brake: 1);
    expect(s.speedKmh, 0);
    expect(s.gear, 1); // shifted back down while slowing
  });

  test('coasting_slows_gently_and_handbrake_slows_more', () {
    final a = DashboardSim()..speedKmh = 100;
    final b = DashboardSim()..speedKmh = 100;
    run(a, 3);
    run(b, 3, handbrake: true);
    expect(a.speedKmh, lessThan(100));
    expect(a.speedKmh, greaterThan(80));
    expect(b.speedKmh, lessThan(a.speedKmh));
  });

  test('manual_shift_is_clamped_and_not_undone_right_away', () {
    final s = DashboardSim();
    s.shiftDown();
    expect(s.gear, 1);
    s.shiftUp();
    expect(s.gear, 2);
    run(s, 1); // standing still would normally drop back to 1st
    expect(s.gear, 2);
    for (var i = 0; i < 10; i++) {
      s.shiftUp();
    }
    expect(s.gear, 6);
  });

  test('fuel_drains_with_throttle_and_stops_at_zero', () {
    final s = DashboardSim();
    run(s, 10);
    expect(s.fuel, closeTo(1.0, 0.01)); // idling uses almost nothing
    run(s, 60, throttle: 1);
    expect(s.fuel, lessThan(0.95));
    for (var i = 0; i < 100000; i++) {
      s.step(0.05, throttle: 1, brake: 0);
    }
    expect(s.fuel, 0.0);
  });
}
