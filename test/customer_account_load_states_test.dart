import 'package:flutter_test/flutter_test.dart';
import 'package:a2z_horizon/ui/customer/customer_devices_page.dart';
import 'package:a2z_horizon/ui/customer/customer_privacy_account_page.dart';

void main() {
  group('تحميل إعدادات العميل', () {
    test('لا يظهر خطأ الخصوصية قبل انتهاء التحميل', () {
      expect(
        customerPrivacyShouldShowRetry(loading: true, failed: true),
        isFalse,
      );
    });

    test('يعرض إعادة المحاولة بعد فشل تحميل الخصوصية', () {
      expect(
        customerPrivacyShouldShowRetry(loading: false, failed: true),
        isTrue,
      );
    });

    test('لا يصف الأجهزة بأنها فارغة عند فشل التحميل', () {
      expect(
        customerDevicesShouldShowEmpty(loading: false, failed: true, count: 0),
        isFalse,
      );
    });

    test('يعرض الحالة الفارغة فقط بعد نجاح التحميل دون أجهزة', () {
      expect(
        customerDevicesShouldShowEmpty(loading: false, failed: false, count: 0),
        isTrue,
      );
    });
  });
}
