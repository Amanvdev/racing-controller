import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'link.dart';
import 'protocol.dart';

enum Control { throttle, brake, handbrake, shiftUp, shiftDown }

/// Pedal response. Output = level ^ (1 / sensitivity): 1.0 is linear, above 1
/// gives more at the same finger height, below 1 gives less.
class PedalConfig {
  double throttleSensitivity = 1.0;
  double brakeSensitivity = 1.0;
}

/// Holds the live input read by [ControllerLink]. Each pointer (finger) holds
/// at most one control; a control is active while any finger holds it.
/// Pedals are analog: each finger carries a level 0..1 (finger height on the
/// pedal); with several fingers on one pedal the highest level wins.
class InputController extends ChangeNotifier {
  InputController({PedalConfig? pedals}) : pedals = pedals ?? PedalConfig();

  final PedalConfig pedals;
  final InputState state = InputState();
  final Map<int, Control> _held = {};
  final Map<int, double> _level = {};

  /// Steering changes at sensor rate, so it never notifies this controller's
  /// listeners; only the small wheel indicator listens to [steerView].
  final ValueNotifier<double> steerView = ValueNotifier(0);

  void setSteer(double v) {
    state.steer = v;
    steerView.value = v;
  }

  @override
  void dispose() {
    steerView.dispose();
    super.dispose();
  }

  bool isHeld(Control c) => _held.containsValue(c);

  void press(Control c, int pointer, [double level = 1.0]) {
    _held[pointer] = c;
    _level[pointer] = level.clamp(0.0, 1.0);
    _sync();
  }

  /// A held finger slid to a new height on its pedal.
  void move(int pointer, double level) {
    if (!_held.containsKey(pointer)) return;
    _level[pointer] = level.clamp(0.0, 1.0);
    _sync();
  }

  void release(int pointer) {
    if (_held.remove(pointer) != null) {
      _level.remove(pointer);
      _sync();
    }
  }

  void releaseAll() {
    if (_held.isEmpty) return;
    _held.clear();
    _level.clear();
    _sync();
  }

  double _pedal(Control c, double sensitivity) {
    var best = 0.0;
    _held.forEach((p, held) {
      if (held == c) best = math.max(best, _level[p] ?? 0.0);
    });
    return math.pow(best, 1 / sensitivity).toDouble();
  }

  void _sync() {
    final throttle = _pedal(Control.throttle, pedals.throttleSensitivity);
    final brake = _pedal(Control.brake, pedals.brakeSensitivity);
    var buttons = 0;
    if (isHeld(Control.handbrake)) buttons |= Buttons.handbrake;
    if (isHeld(Control.shiftUp)) buttons |= Buttons.shiftUp;
    if (isHeld(Control.shiftDown)) buttons |= Buttons.shiftDown;
    if (throttle == state.throttle &&
        brake == state.brake &&
        buttons == state.buttons) {
      return;
    }
    state
      ..throttle = throttle
      ..brake = brake
      ..buttons = buttons;
    notifyListeners();
  }
}
