import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'link.dart';

class UdpTransport implements DatagramTransport {
  UdpTransport._(this._socket, this._address, this._port) {
    _socket.listen((event) {
      if (event != RawSocketEvent.read) return;
      final dg = _socket.receive();
      if (dg != null) _incoming.add(Uint8List.fromList(dg.data));
    }, onError: (Object _) {
      // A socket error must not crash the app: pings stop echoing and the status shows Disconnected.
    });
  }

  final RawDatagramSocket _socket;
  final InternetAddress _address;
  final int _port;
  final _incoming = StreamController<Uint8List>.broadcast();

  static Future<UdpTransport> open(String ip, int port) async {
    final address = InternetAddress(ip); // throws on a bad IP, before a socket exists to leak
    final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    return UdpTransport._(socket, address, port);
  }

  @override
  void send(Uint8List data) => _socket.send(data, _address, _port);

  @override
  Stream<Uint8List> get incoming => _incoming.stream;

  @override
  void close() {
    _socket.close();
    _incoming.close();
  }
}
