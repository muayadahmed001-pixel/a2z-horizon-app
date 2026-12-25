import 'package:flutter_test/flutter_test.dart';
import 'package:a2z_horizon/ui/customer/customer_checkout_view.dart';

void main() {
  group('دلالات ملخص فاتورة السلة', () {
    test('يجمع عنوان المجموع وقيمته في وصف واحد', () {
      expect(
        customerCartSummarySemanticsLabel(
          title: 'المجموع الفرعي',
          value: '١٥٠٠ ريال يمني',
        ),
        'المجموع الفرعي، ١٥٠٠ ريال يمني',
      );
    });

    test('يضيف وقت التوصيل عندما يكون متاحاً', () {
      expect(
        customerCartSummarySemanticsLabel(
          title: 'أجرة التوصيل',
          value: 'مجاني',
          detail: 'الوقت التقريبي ٣٠ دقيقة',
        ),
        'أجرة التوصيل، مجاني، الوقت التقريبي ٣٠ دقيقة',
      );
    });

    test('يتجاهل التفاصيل الاختيارية الفارغة', () {
      expect(
        customerCartSummarySemanticsLabel(
          title: 'الإجمالي المستحق',
          value: '٢٥٠٠ ريال يمني',
          detail: '  ',
        ),
        'الإجمالي المستحق، ٢٥٠٠ ريال يمني',
      );
    });
  });
}
