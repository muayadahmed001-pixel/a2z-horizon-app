import 'package:flutter_test/flutter_test.dart';
import 'package:a2z_horizon/core/pos_auth_code.dart';

void main() {
  group('POS authorization QR payload', () {
    test('accepts exactly six digits', () {
      expect(posAuthCodeFromQr('123456'), '123456');
    });

    test('trims harmless surrounding whitespace', () {
      expect(posAuthCodeFromQr(' 123456\n'), '123456');
    });

    test('rejects prefixed delivery QR payloads', () {
      expect(posAuthCodeFromQr('A2Z:ORD-123:1234'), isNull);
    });

    test('rejects short, long and non-numeric codes', () {
      expect(posAuthCodeFromQr('12345'), isNull);
      expect(posAuthCodeFromQr('1234567'), isNull);
      expect(posAuthCodeFromQr('12A456'), isNull);
      expect(posAuthCodeFromQr(null), isNull);
    });
  });
}
