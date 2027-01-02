import 'package:flutter_test/flutter_test.dart';
import 'package:a2z_horizon/ui/customer/customer_order_tracking_view.dart';

void main() {
  group('دلالات مراحل تتبع الطلب', () {
    test('توضح المرحلة الحالية', () {
      expect(
        customerOrderTrackingStageSemanticsLabel(
          title: 'الكابتن في الطريق لموقعك',
          state: 'المرحلة الحالية',
        ),
        'الكابتن في الطريق لموقعك، المرحلة الحالية',
      );
    });

    test('توضح أن المرحلة السابقة مكتملة', () {
      expect(
        customerOrderTrackingStageSemanticsLabel(
          title: 'استلام الطلب من المتجر',
          state: 'مكتملة',
        ),
        'استلام الطلب من المتجر، مكتملة',
      );
    });

    test('يتعامل مع النصوص الاختيارية الفارغة', () {
      expect(
        customerOrderTrackingStageSemanticsLabel(title: '  ', state: 'لم تبدأ بعد'),
        'لم تبدأ بعد',
      );
      expect(
        customerOrderTrackingStageSemanticsLabel(title: 'تم التسليم', state: '  '),
        'تم التسليم',
      );
    });
  });
}
