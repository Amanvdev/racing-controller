import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:phone/protocol.dart';

Uint8List hex(String s) => Uint8List.fromList(
    s.split(' ').map((b) => int.parse(b, radix: 16)).toList());

void main() {
  const token = 0xAABBCCDD;

  test('encodeState_matches_golden_vector', () {
    final got = encodeState(
        seq: 0x0102,
        token: token,
        steer: -1000,
        throttle: 255,
        brake: 0,
        buttons: Buttons.handbrake | Buttons.shiftUp);
    expect(got, hex('52 43 01 01 02 01 DD CC BB AA 18 FC FF 00 03 00'));
  });

  test('encodePing_matches_golden_vector', () {
    expect(encodePing(token: token, timestamp: 0x01020304),
        hex('52 43 02 01 DD CC BB AA 04 03 02 01'));
  });

  test('parsePingEcho_returns_timestamp_for_golden_ping', () {
    expect(parsePingEcho(hex('52 43 02 01 DD CC BB AA 04 03 02 01'), token),
        0x01020304);
  });

  test('parsePingEcho_null_for_wrong_token', () {
    expect(parsePingEcho(hex('52 43 02 01 DD CC BB AA 04 03 02 01'), 1), isNull);
  });

  test('parsePingEcho_null_for_state_packet_and_short_data', () {
    expect(
        parsePingEcho(
            hex('52 43 01 01 02 01 DD CC BB AA 18 FC FF 00 03 00'), token),
        isNull);
    expect(parsePingEcho(hex('52 43 02 01'), token), isNull);
    expect(parsePingEcho(Uint8List(0), token), isNull);
  });

  test('encodeState_masks_seq_wrap', () {
    final got = encodeState(
        seq: 65536, token: token, steer: 0, throttle: 0, brake: 0, buttons: 0);
    expect(got[4], 0);
    expect(got[5], 0);
  });
}
