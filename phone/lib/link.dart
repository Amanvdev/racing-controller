import 'dart:async';

import 'package:flutter/foundation.dart';

import 'protocol.dart';
import 'steering.dart';

class InputState {
  double steer = 0; // -1..1
  double throttle = 0; // 0..1
  double brake = 0; // 0..1
  int buttons = 0;
}

abstract class DatagramTransport {
  void send(Uint8List data);
  Stream<Uint8List> get incoming;
  void close();
}

@immutable
class LinkStatus {
  const LinkStatus(this.connected, this.rttMs);
  final bool connected;
  final int? rttMs;

  @override
  bool operator ==(Object other) =>
      other is LinkStatus && other.connected == connected && other.rttMs == rttMs;

  @override
  int get hashCode => Object.hash(connected, rttMs);
}

/// Sends state at 120 Hz and a ping every second; tracks echo for status.
class ControllerLink {
  ControllerLink({
    required this.transport,
    required this.token,
    required this.readInput,
    required this.nowMs,
  });

  final DatagramTransport transport;
  final int token;
  final InputState Function() readInput;
  final int Function() nowMs;
  final ValueNotifier<LinkStatus> status =
      ValueNotifier(const LinkStatus(false, null));

  static const _stateInterval = Duration(microseconds: 8333);
  static const _echoTimeoutMs = 1000;

  int _seq = 0;
  int? _lastEchoMs;
  int? _rtt;
  Timer? _stateTimer;
  Timer? _pingTimer;
  StreamSubscription<Uint8List>? _sub;

  void start() {
    _sub = transport.incoming.listen(_onIncoming);
    _stateTimer = Timer.periodic(_stateInterval, (_) {
      _sendState(readInput());
      _refreshStatus();
    });
    _sendPing();
    _pingTimer = Timer.periodic(const Duration(seconds: 1), (_) => _sendPing());
  }

  /// Stops timers and sends one neutral packet so the PC releases immediately.
  void stop() {
    _stateTimer?.cancel();
    _pingTimer?.cancel();
    _sub?.cancel();
    _stateTimer = _pingTimer = null;
    _sub = null;
    _sendState(InputState());
  }

  void _sendState(InputState s) {
    final packet = encodeState(
      seq: _seq,
      token: token,
      steer: steerToInt16(s.steer),
      throttle: (s.throttle.clamp(0.0, 1.0) * 255).round(),
      brake: (s.brake.clamp(0.0, 1.0) * 255).round(),
      buttons: s.buttons,
    );
    _seq = (_seq + 1) & 0xFFFF;
    _trySend(packet);
  }

  void _sendPing() =>
      _trySend(encodePing(token: token, timestamp: nowMs() & 0xFFFFFFFF));

  void _trySend(Uint8List data) {
    try {
      transport.send(data);
    } catch (_) {
      // Wi-Fi drop: keep running, status turns disconnected without echoes.
    }
  }

  void _onIncoming(Uint8List data) {
    final ts = parsePingEcho(data, token);
    if (ts == null) return;
    final now = nowMs();
    _lastEchoMs = now;
    _rtt = (now - ts) & 0xFFFFFFFF;
    _refreshStatus();
  }

  void _refreshStatus() {
    final last = _lastEchoMs;
    final connected = last != null && nowMs() - last < _echoTimeoutMs;
    status.value = LinkStatus(connected, connected ? _rtt : null);
  }
}
