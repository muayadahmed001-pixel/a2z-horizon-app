import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:a2z_horizon/ui/common/geo_qr_views.dart';

void main() {
  testWidgets('خريطة التوصيل تستخدم أهداف لمس 48 بكسل عند عروض الهاتف', (
    tester,
  ) async {
    for (final width in [320.0, 390.0]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: width,
                child: const A2ZDeliveryMapView(
                  storeName: 'متجر طويل الاسم لاختبار التفاف عنوان العلامة',
                  customerAddress:
                      'صنعاء — شارع حدة — بجانب سوبرماركت الهدى — مدخل المبنى الخلفي',
                  orderCode: 'ORD-12345',
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      expect(
        tester.getSize(find.byTooltip('تكبير الخريطة')),
        const Size(48, 48),
      );
      expect(
        tester.getSize(find.byTooltip('تصغير الخريطة')),
        const Size(48, 48),
      );
      expect(tester.takeException(), isNull, reason: 'عرض الخريطة: $width');
    }
  });
}
