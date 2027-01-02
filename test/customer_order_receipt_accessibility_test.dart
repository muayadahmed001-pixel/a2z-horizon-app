import 'package:flutter_test/flutter_test.dart';
import 'package:a2z_horizon/ui/customer/customer_checkout_view.dart';

void main() {
  group('دلالات إيصال الطلب بعد التأكيد', () {
    test('يجمع عنوان رقم الطلب مع قيمته', () {
      expect(
        customerOrderReceiptSemanticsLabel(title: 'رقم الطلب', value: 'A2Z-1042'),
        'رقم الطلب، A2Z-1042',
      );
    });

    test('يصف رمز تسليم الكابتن دون تغيير قيمته', () {
      expect(
        customerOrderReceiptSemanticsLabel(title: 'رمز تسليم الكابتن', value: '4821'),
        'رمز تسليم الكابتن، 4821',
      );
    });

    test('يتجاهل العنوان أو القيمة الفارغة', () {
      expect(
        customerOrderReceiptSemanticsLabel(title: ' طريقة الدفع ', value: '  '),
        'طريقة الدفع',
      );
    });
  });
}
