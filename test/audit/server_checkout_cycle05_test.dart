import 'package:flutter_test/flutter_test.dart';
// إصلاح CI: استيراد حزمة بدل المسار النسبي (avoid_relative_lib_imports)
import 'package:a2z_horizon/ui/customer/server_market_view.dart';

void main() {
  test('server money stays decimal text without double rounding', () {
    expect(serverMoney('100.12345678'), '100.12345678');
    expect(serverMoney('100.00000000'), '100');
    expect(serverMoney('0.01000000'), '0.01');
    expect(serverMoney(null), '—');
  });
  test('server collection parser ignores malformed entries', () {
    expect(serverRows([{'id': 'p'}, null, 3]), [{'id': 'p'}]);
    expect(serverRows(null), isEmpty);
  });
  test('catalog method JSON tolerates malformed values', () {
    expect(serverJson('{"id":"food_cafe"}'), {'id':'food_cafe'});
    expect(serverJson('invalid-json'), isNull);
  });
}
