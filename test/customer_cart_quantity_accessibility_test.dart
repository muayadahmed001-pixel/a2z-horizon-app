import 'package:a2z_horizon/ui/customer/customer_checkout_view.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('دلالات أزرار كمية السلة', () {
    test('تسمّي زر التقليل باسم المنتج', () {
      expect(
        customerCartQuantitySemanticsLabel(productName: 'قهوة عربية', increase: false),
        'تقليل كمية قهوة عربية',
      );
    });

    test('تسمّي زر الزيادة باسم المنتج', () {
      expect(
        customerCartQuantitySemanticsLabel(productName: 'حليب', increase: true),
        'زيادة كمية حليب',
      );
    });

    test('تستخدم اسماً بديلاً عند غياب اسم المنتج', () {
      expect(
        customerCartQuantitySemanticsLabel(productName: '  ', increase: true),
        'زيادة كمية المنتج',
      );
    });

    test('تعلن الكمية الحالية ولا تعرض قيمة سالبة', () {
      expect(customerCartQuantitySemanticsValue(3), 'الكمية الحالية 3');
      expect(customerCartQuantitySemanticsValue(-1), 'الكمية الحالية 0');
    });
  });
}
