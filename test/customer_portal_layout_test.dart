import 'package:a2z_horizon/ui/customer/customer_portal.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('شبكة خدمات العميل المتجاوبة', () {
    test('تستخدم عمودين عندما تكون المساحة ضيقة جداً', () {
      expect(customerServiceColumnsForWidth(288), 2);
      expect(customerServiceColumnsForWidth(299), 2);
    });

    test('تحافظ على ثلاثة أعمدة في الهواتف المعتادة', () {
      expect(customerServiceColumnsForWidth(300), 3);
      expect(customerServiceColumnsForWidth(328), 3);
      expect(customerServiceColumnsForWidth(560), 3);
    });

    test('تزيد الأعمدة على الأجهزة اللوحية والشاشات الواسعة', () {
      expect(customerServiceColumnsForWidth(680), 4);
      expect(customerServiceColumnsForWidth(959), 4);
      expect(customerServiceColumnsForWidth(960), 5);
    });
  });
}
