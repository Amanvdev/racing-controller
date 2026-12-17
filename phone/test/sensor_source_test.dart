import 'dart:async';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:phone/sensor_source.dart';

double rad(double deg) => deg * pi / 180;

void main() {
  test('DeviceSensorSource_converts_up_vectors_to_angles', () async {
    final c = StreamController<List<double>>();
    final src = DeviceSensorSource(upVectors: c.stream);
    final angles = <double>[];
    final sub = src.angleDegrees.listen(angles.add);
    c.add([1, 0, 0]);
    c.add([cos(rad(30)), sin(rad(30)), 0]);
    await Future<void>.delayed(Duration.zero);
    expect(angles.length, 2);
    expect(angles[0], closeTo(0, 1e-9));
    expect(angles[1], closeTo(30, 1e-9));
    await sub.cancel();
    await c.close();
  });

  test('DeviceSensorSource_uses_display_rotation_4th_element', () async {
    // rotation 3 = landscape-right: same physical turn arrives negated.
    final c = StreamController<List<double>>();
    final src = DeviceSensorSource(upVectors: c.stream);
    final angles = <double>[];
    final sub = src.angleDegrees.listen(angles.add);
    c.add([-cos(rad(30)), -sin(rad(30)), 0, 3]);
    await Future<void>.delayed(Duration.zero);
    expect(angles.single, closeTo(30, 1e-9));
    await sub.cancel();
    await c.close();
  });

  test('FakeSensorSource_emits_given_angles', () async {
    final fake = FakeSensorSource();
    final angles = <double>[];
    final sub = fake.angleDegrees.listen(angles.add);
    fake.emit(12.5);
    await Future<void>.delayed(Duration.zero);
    expect(angles, [12.5]);
    await sub.cancel();
  });
}
