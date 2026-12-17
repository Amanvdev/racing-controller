import 'dart:typed_data';

/// Wire format: see docs/protocol.md.
class Buttons {
  static const handbrake = 1;
  static const shiftUp = 2;
  static const shiftDown = 4;
}

const _magic0 = 0x52;
const _magic1 = 0x43;
const _typeState = 0x01;
const _typePing = 0x02;
const _version = 1;

Uint8List encodeState({
  required int seq,
  required int token,
  required int steer,
  required int throttle,
  required int brake,
  required int buttons,
}) {
  final d = ByteData(16);
  d.setUint8(0, _magic0);
  d.setUint8(1, _magic1);
  d.setUint8(2, _typeState);
  d.setUint8(3, _version);
  d.setUint16(4, seq & 0xFFFF, Endian.little);
  d.setUint32(6, token & 0xFFFFFFFF, Endian.little);
  d.setInt16(10, steer.clamp(-32768, 32767), Endian.little);
  d.setUint8(12, throttle.clamp(0, 255));
  d.setUint8(13, brake.clamp(0, 255));
  d.setUint16(14, buttons & 0xFFFF, Endian.little);
  return d.buffer.asUint8List();
}

Uint8List encodePing({required int token, required int timestamp}) {
  final d = ByteData(12);
  d.setUint8(0, _magic0);
  d.setUint8(1, _magic1);
  d.setUint8(2, _typePing);
  d.setUint8(3, _version);
  d.setUint32(4, token & 0xFFFFFFFF, Endian.little);
  d.setUint32(8, timestamp & 0xFFFFFFFF, Endian.little);
  return d.buffer.asUint8List();
}

/// Returns the echoed timestamp, or null if [data] is not a valid ping for [token].
int? parsePingEcho(Uint8List data, int token) {
  if (data.length != 12) return null;
  final d = ByteData.sublistView(data);
  if (d.getUint8(0) != _magic0 ||
      d.getUint8(1) != _magic1 ||
      d.getUint8(2) != _typePing ||
      d.getUint8(3) != _version) {
    return null;
  }
  if (d.getUint32(4, Endian.little) != (token & 0xFFFFFFFF)) return null;
  return d.getUint32(8, Endian.little);
}
