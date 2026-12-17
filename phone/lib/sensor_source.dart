import 'dart:async';

import 'package:flutter/services.dart';

import 'steering.dart';

abstract class SensorSource {
  Stream<double> get angleDegrees;
}

const _upVectorChannel = EventChannel('racing/up_vector');
const _drivingChannel = MethodChannel('racing/driving');

/// Steering angle from the native game-rotation-vector stream.
/// Events are [ux, uy, uz] or [ux, uy, uz, displayRotation]; rotation 3
/// (Surface.ROTATION_270) means landscape-right, anything else landscape-left.
class DeviceSensorSource implements SensorSource {
  DeviceSensorSource({Stream<List<double>>? upVectors})
      : _upVectors = upVectors ?? _nativeUpVectors();

  final Stream<List<double>> _upVectors;

  static Stream<List<double>> _nativeUpVectors() => _upVectorChannel
      .receiveBroadcastStream()
      .map((e) => (e as List).map((x) => (x as num).toDouble()).toList());

  @override
  Stream<double> get angleDegrees => _upVectors.map((v) => steerAngleDegrees(
        v[0],
        v[1],
        landscapeLeft: v.length < 4 || v[3] != 3,
      ));
}

class FakeSensorSource implements SensorSource {
  final _controller = StreamController<double>.broadcast();

  void emit(double angle) => _controller.add(angle);

  void emitError(Object error) => _controller.addError(error);

  @override
  Stream<double> get angleDegrees => _controller.stream;
}

/// Takes (true) or releases (false) the low-latency Wi-Fi lock.
Future<void> setDrivingMode(bool on) => _drivingChannel.invokeMethod('set', on);
