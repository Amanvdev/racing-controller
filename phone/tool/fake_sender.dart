// Test sender for the receiver. Usage:
//   dart run tool/fake_sender.dart <pc-ip> <4-digit-code> [port]
import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:phone/protocol.dart';

Future<void> main(List<String> args) async {
  if (args.length < 2) {
    stderr.writeln('usage: dart run tool/fake_sender.dart <pc-ip> <4-digit-code> [port]');
    exit(64);
  }
  final ip = InternetAddress(args[0]);
  final token = int.parse(args[1]); // the 4-digit code shown on the PC
  final port = args.length > 2 ? int.parse(args[2]) : 9876;
  final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
  final clock = Stopwatch()..start();
  var seq = 0;

  socket.listen((event) {
    if (event != RawSocketEvent.read) return;
    final dg = socket.receive();
    if (dg == null) return;
    final ts = parsePingEcho(Uint8List.fromList(dg.data), token);
    if (ts != null) {
      stdout.writeln('RTT ${(clock.elapsedMilliseconds - ts) & 0xFFFFFFFF} ms');
    }
  });

  Timer.periodic(const Duration(microseconds: 8333), (_) {
    final t = clock.elapsedMilliseconds / 1000.0;
    final steer = (sin(t * 2) * 32767).round();
    final throttle = ((t % 5) / 5 * 255).round();
    final handbrake = (t % 4) < 0.5 ? Buttons.handbrake : 0;
    socket.send(
        encodeState(
            seq: seq++,
            token: token,
            steer: steer,
            throttle: throttle,
            brake: 0,
            buttons: handbrake),
        ip,
        port);
  });

  Timer.periodic(const Duration(seconds: 1), (_) {
    socket.send(
        encodePing(token: token, timestamp: clock.elapsedMilliseconds), ip, port);
  });
}
