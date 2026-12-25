import 'package:a2z_horizon/ui/customer/customer_checkout_view.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('تخطيط عناصر سلة العميل', () {
    test('يستخدم التخطيط العمودي في المساحات الضيقة', () {
      expect(customerCartUsesCompactItemLayout(320), isTrue);
      expect(customerCartUsesCompactItemLayout(379.9), isTrue);
    });

    test('يحتفظ بالتخطيط الأفقي عندما تتسع المساحة', () {
      expect(customerCartUsesCompactItemLayout(380), isFalse);
      expect(customerCartUsesCompactItemLayout(420), isFalse);
    });
  });
}
