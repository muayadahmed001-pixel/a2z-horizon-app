import 'package:flutter_test/flutter_test.dart';
import 'package:a2z_horizon/ui/customer/customer_checkout_view.dart';

void main() {
  group('حالة تحميل سلة العميل', () {
    test('يعرض حالة الخطأ عندما تفشل عملية التحميل ولا توجد عناصر', () {
      expect(
        customerCartShouldShowLoadError(isEmpty: true, hasError: true),
        isTrue,
      );
    });

    test('لا يخلط بين السلة الفارغة فعلياً وحالة فشل التحميل', () {
      expect(
        customerCartShouldShowLoadError(isEmpty: true, hasError: false),
        isFalse,
      );
    });

    test('لا يخفي محتوى السلة عند وجود خطأ جانبي مع عناصر محملة', () {
      expect(
        customerCartShouldShowLoadError(isEmpty: false, hasError: true),
        isFalse,
      );
    });
  });
}
