import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:a2z_horizon/ui/common/geo_qr_views.dart';
import 'package:a2z_horizon/ui/customer/customer_market.dart';

void main() {
  group('دلالات زر تتبع سجل الطلبات', () {
    test('تضمّن رقم الطلب والحالة المعروضة', () {
      expect(
        customerOrderHistoryTrackLabel(42, 'تم التسليم'),
        'تتبع الطلب رقم 42، الحالة تم التسليم',
      );
    });

    test('تتجاوز الحالة الفارغة دون فاصلة زائدة', () {
      expect(customerOrderHistoryTrackLabel(7, '  '), 'تتبع الطلب رقم 7');
    });

    test('يختار تخطيطاً عمودياً للسجل عندما تضيق البطاقة', () {
      expect(customerOrderHistoryUsesCompactLayout(359), isTrue);
      expect(customerOrderHistoryUsesCompactLayout(360), isFalse);
      expect(customerOrderHistoryUsesCompactLayout(420), isFalse);
    });
  });

  testWidgets('عنوان وجهة طويل لا يسبب تجاوزاً في خريطة التتبع', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: A2ZDeliveryMapView(
            customerAddress:
                'صنعاء — شارع حدة — حي السنينة — جوار مركز المدينة، المدخل الشمالي',
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    expect(tester.takeException(), isNull);
  });

  testWidgets('لوحة الخريطة تستخدم ألوان الثيم الداكن', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final darkTheme = ThemeData.dark();

    await tester.pumpWidget(
      MaterialApp(
        theme: darkTheme,
        home: const Scaffold(
          body: A2ZDeliveryMapView(customerAddress: 'صنعاء'),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    final panel = tester.widget<Container>(
      find.byKey(const ValueKey('delivery-map-info-panel')),
    );
    expect(panel.color, darkTheme.colorScheme.surface);
    expect(tester.takeException(), isNull);
  });
}
