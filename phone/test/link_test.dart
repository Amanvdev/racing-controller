import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone/link.dart';
import 'package:phone/protocol.dart';
import 'package:phone/steering.dart';
import 'package:phone/udp_transport.dart';

const token = 0xAABBCCDD;

class FakeTransport implements DatagramTransport {
  final sent = <Uint8List>[];
  final controller = StreamController<Uint8List>.broadcast();
  bool failSends = false;
  bool closed = false;

  @override
  void send(Uint8List data) {
    if (failSends) throw const SocketException('network unreachable');
    sent.add(data);
  }

  @override
  Stream<Uint8List> get incoming => controller.stream;

  @override
  void close() => closed = true;

  List<Uint8List> get states => sent.where((d) => d.length == 16).toList();
  List<Uint8List> get pings => sent.where((d) => d.length == 12).toList();
}

ControllerLink makeLink(FakeAsync async, FakeTransport t, InputState input) =>
    ControllerLink(
      transport: t,
      token: token,
      readInput: () => input,
      nowMs: () => async.elapsed.inMilliseconds,
    );

int seqOf(Uint8List d) => ByteData.sublistView(d).getUint16(4, Endian.little);

void main() {
  test('sends_about_120_state_packets_per_second', () {
    fakeAsync((async) {
      final t = FakeTransport();
      makeLink(async, t, InputState()).start();
      async.elapse(const Duration(seconds: 1));
      expect(t.states.length, inInclusiveRange(118, 122));
    });
  });

  test('seq_increments_and_wraps_at_65536', () {
    fakeAsync((async) {
      final t = FakeTransport();
      makeLink(async, t, InputState()).start();
      async.elapse(const Duration(seconds: 600));
      final s = t.states;
      expect(seqOf(s[0]), 0);
      expect(seqOf(s[1]), 1);
      expect(seqOf(s[65535]), 65535);
      expect(seqOf(s[65536]), 0);
    });
  });

  test('state_packet_reflects_input', () {
    fakeAsync((async) {
      final t = FakeTransport();
      final input = InputState()
        ..steer = 0.5
        ..throttle = 1.0
        ..brake = 0.5
        ..buttons = Buttons.handbrake;
      makeLink(async, t, input).start();
      async.elapse(const Duration(milliseconds: 10));
      expect(
          t.states.first,
          encodeState(
              seq: 0,
              token: token,
              steer: steerToInt16(0.5),
              throttle: 255,
              brake: 128,
              buttons: Buttons.handbrake));
    });
  });

  test('ping_sent_every_second_and_echo_sets_rtt', () {
    fakeAsync((async) {
      final t = FakeTransport();
      final link = makeLink(async, t, InputState())..start();
      async.elapse(const Duration(milliseconds: 12));
      expect(link.status.value.connected, isFalse);
      t.controller.add(t.pings.first);
      async.flushMicrotasks();
      expect(link.status.value.connected, isTrue);
      expect(link.status.value.rttMs, 12);
      async.elapse(const Duration(milliseconds: 3500));
      expect(t.pings.length, 4);
    });
  });

  test('connected_false_after_1s_without_echo', () {
    fakeAsync((async) {
      final t = FakeTransport();
      final link = makeLink(async, t, InputState())..start();
      async.elapse(const Duration(milliseconds: 12));
      t.controller.add(t.pings.first);
      async.flushMicrotasks();
      expect(link.status.value.connected, isTrue);
      async.elapse(const Duration(milliseconds: 1100));
      expect(link.status.value.connected, isFalse);
    });
  });

  test('send_exception_is_swallowed_and_link_recovers', () {
    fakeAsync((async) {
      final t = FakeTransport()..failSends = true;
      final link = makeLink(async, t, InputState())..start();
      async.elapse(const Duration(seconds: 2));
      expect(link.status.value.connected, isFalse);
      t.failSends = false;
      async.elapse(const Duration(milliseconds: 1000));
      expect(t.pings, isNotEmpty);
      t.controller.add(t.pings.last);
      async.flushMicrotasks();
      expect(link.status.value.connected, isTrue);
    });
  });

  test('stop_cancels_timers_and_sends_one_neutral_packet', () {
    fakeAsync((async) {
      final t = FakeTransport();
      final input = InputState()
        ..steer = 1
        ..throttle = 1
        ..brake = 1
        ..buttons = 7;
      final link = makeLink(async, t, input)..start();
      async.elapse(const Duration(milliseconds: 100));
      link.stop();
      final countAtStop = t.sent.length;
      expect(
          t.states.last,
          encodeState(
              seq: seqOf(t.states.last),
              token: token,
              steer: 0,
              throttle: 0,
              brake: 0,
              buttons: 0));
      async.elapse(const Duration(seconds: 2));
      expect(t.sent.length, countAtStop);
    });
  });

  test('UdpTransport_delivers_datagrams_to_loopback_receiver', () async {
    final receiver = await RawDatagramSocket.bind(InternetAddress.loopbackIPv4, 0);
    final got = Completer<List<int>>();
    receiver.listen((e) {
      if (e == RawSocketEvent.read) {
        final dg = receiver.receive();
        if (dg != null && !got.isCompleted) got.complete(dg.data);
      }
    });
    final transport = await UdpTransport.open('127.0.0.1', receiver.port);
    transport.send(Uint8List.fromList([1, 2, 3]));
    expect(await got.future.timeout(const Duration(seconds: 3)), [1, 2, 3]);
    transport.close();
    receiver.close();
  });
}
