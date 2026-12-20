import 'package:a2z_horizon/ui/customer/customer_store_details_view.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('تسميات فلاتر أقسام المتجر لقارئات الشاشة', () {
    test('توضح فلتر جميع المنتجات وعددها', () {
      expect(customerStoreCategorySemanticsLabel('الكل', 12), 'كل المنتجات، عدد المنتجات 12');
    });

    test('تضمّن اسم القسم وعدد المنتجات', () {
      expect(customerStoreCategorySemanticsLabel('المشروبات', 4), 'المشروبات، عدد المنتجات 4');
    });

    test('تتعامل مع القسم الذي لا يحتوي منتجات', () {
      expect(customerStoreCategorySemanticsLabel('العروض', 0), 'العروض، عدد المنتجات 0');
    });
  });
}
