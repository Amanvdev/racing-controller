import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:phone/steering.dart';

double rad(double deg) => deg * pi / 180;

SteeringProcessor proc({
  double maxAngle = 60,
  double deadzone = 0,
  double curve = 1,
  double smoothing = 0,
}) =>
    SteeringProcessor(SteeringConfig()
      ..maxAngleDeg = maxAngle
      ..deadzone = deadzone
      ..curve = curve
      ..smoothing = smoothing);

void main() {
  test('angle_upright_is_zero', () {
    expect(steerAngleDegrees(1, 0, landscapeLeft: true), closeTo(0, 1e-9));
  });

  test('angle_30deg_vector_gives_plus_30', () {
    expect(steerAngleDegrees(cos(rad(30)), sin(rad(30)), landscapeLeft: true),
        closeTo(30, 1e-9));
  });

  test('angle_mirror_gives_minus_30', () {
    expect(steerAngleDegrees(cos(rad(30)), -sin(rad(30)), landscapeLeft: true),
        closeTo(-30, 1e-9));
  });

  test('landscapeRight_with_negated_vector_equals_landscapeLeft', () {
    final left = steerAngleDegrees(cos(rad(30)), sin(rad(30)), landscapeLeft: true);
    final right =
        steerAngleDegrees(-cos(rad(30)), -sin(rad(30)), landscapeLeft: false);
    expect(right, closeTo(left, 1e-9));
  });

  test('process_zero_input_is_zero', () {
    expect(proc().process(0), 0);
  });

  test('process_full_angle_is_one_and_clamps_beyond', () {
    expect(proc().process(60), closeTo(1, 1e-9));
    expect(proc().process(200), closeTo(1, 1e-9));
  });

  test('process_negative_symmetry', () {
    expect(proc().process(-30), closeTo(-proc().process(30), 1e-9));
    expect(proc().process(-200), closeTo(-1, 1e-9));
  });

  test('deadzone_swallows_small_input_and_rescales', () {
    final p = proc(deadzone: 0.1);
    expect(p.process(60 * 0.05), 0);
    expect(p.process(60 * 0.55), closeTo(0.5, 1e-9));
  });

  test('curve_2_squares_half_to_quarter', () {
    expect(proc(curve: 2).process(30), closeTo(0.25, 1e-9));
  });

  test('smoothing_blends_with_previous', () {
    expect(proc(smoothing: 0.5).process(60), closeTo(0.5, 1e-9));
  });

  test('smoothing_1_0_still_follows_input', () {
    final p = proc(smoothing: 1.0);
    var out = 0.0;
    for (var i = 0; i < 200; i++) {
      out = p.process(60);
    }
    expect(out, greaterThan(0.99));
  });

  test('calibrate_sets_zero_so_current_angle_reads_zero', () {
    final p = proc();
    p.calibrate(12);
    expect(p.process(12), closeTo(0, 1e-9));
    expect(p.process(72), closeTo(1, 1e-9));
  });

  test('steerToInt16_maps_1_0_minus1_and_clamps', () {
    expect(steerToInt16(1), 32767);
    expect(steerToInt16(0), 0);
    expect(steerToInt16(-1), -32767);
    expect(steerToInt16(2), 32767);
  });
}
