import 'package:flutter_test/flutter_test.dart';
import 'package:a2z_horizon/ui/customer/customer_checkout_view.dart';

void main() {
  group('دلالات خيارات إتمام الطلب', () {
    // v16.40: خيارات الاستلام صارت قائمة منسدلة واحدة — اختبار نقاط
    // التوقف بين التخطيطين الأفقي/الرأسي لم يعد له سلوك قائم، حُذف مع الدالة.

    test('يعلن عنوان الخيار وتفاصيله وحالة تحديده', () {
      expect(
        customerCheckoutOptionSemanticsLabel(
          title: 'توصيل التاجر المباشر',
          detail: 'التوصيل بإدارة المتجر',
          selected: true,
          enabled: true,
        ),
        'توصيل التاجر المباشر، التوصيل بإدارة المتجر، محدد',
      );
    });

    test('يوضح أن الخيار غير محدد', () {
      expect(
        customerCheckoutOptionSemanticsLabel(
          title: 'استلام سفري',
          selected: false,
          enabled: true,
        ),
        'استلام سفري، غير محدد',
      );
    });

    test('يوضح أن الخيار المعطل غير متاح', () {
      expect(
        customerCheckoutOptionSemanticsLabel(
          title: 'توصيل التاجر المباشر',
          detail: 'متجر واحد فقط',
          selected: false,
          enabled: false,
        ),
        'توصيل التاجر المباشر، متجر واحد فقط، غير محدد، غير متاح',
      );
    });

    test('يتجاهل التفاصيل الفارغة والمسافات الزائدة', () {
      expect(
        customerCheckoutOptionSemanticsLabel(
          title: '  نقدي  ',
          detail: '   ',
          selected: true,
          enabled: true,
        ),
        'نقدي، محدد',
      );
    });

    test('يعلن رقم جيب الدفع وعملته ورصيده بوضوح', () {
      expect(
        customerCheckoutPocketSemanticsLabel(
          pocketNumber: 'POCKET_03',
          currency: 'USD',
          balance: '12.50 USD',
        ),
        'جيب 03، USD، الرصيد 12.50 USD',
      );
    });
  });
}
