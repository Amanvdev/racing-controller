import 'package:flutter_test/flutter_test.dart';
import 'package:phone/validation.dart';

void main() {
  test('validateIp_accepts_dotted_quads', () {
    expect(validateIp('192.168.1.20'), isNull);
    expect(validateIp(' 192.168.1.20 '), isNull);
  });

  test('validateIp_rejects_bad_input', () {
    for (final bad in ['', '192.168.1', '256.1.1.1', 'abc', '1.2.3.4.5', '1.2.3.-4']) {
      expect(validateIp(bad), isNotNull, reason: bad);
    }
  });

  test('validatePort_accepts_1024_to_65535', () {
    expect(validatePort('9876'), isNull);
    expect(validatePort('1024'), isNull);
    expect(validatePort('65535'), isNull);
  });

  test('validatePort_rejects_bad_input', () {
    for (final bad in ['', '80', '1023', '65536', '70000', 'abc', '98 76']) {
      expect(validatePort(bad), isNotNull, reason: bad);
    }
  });

  test('parseToken_accepts_exactly_4_digits', () {
    expect(parseToken('1234'), 1234);
    expect(parseToken(' 0007 '), 7);
    expect(parseToken('9999'), 9999);
  });

  test('parseToken_rejects_bad_input', () {
    for (final bad in ['', '123', '12345', 'abcd', '12 4', 'aabbccdd', '-123']) {
      expect(parseToken(bad), isNull, reason: bad);
    }
  });
}
