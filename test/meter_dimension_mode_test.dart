import 'dart:convert';

import 'package:a2z_horizon/ui/customer/method_storefront_view.dart';
import 'package:a2z_horizon/ui/merchant/method_flow_shared.dart';
import 'package:a2z_horizon/core/sale_methods.dart';
import 'package:a2z_horizon/data/models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('قياس منتجات المتر', () {
    test('يحسب الطول والمساحة والحجم بعد تحويل السنتيمتر إلى متر', () {
      expect(meterMeasureValue(mode: 'linear', length: 2.5, unit: 'م'), 2.5);
      expect(
        meterMeasureValue(mode: 'area', length: 200, width: 300, unit: 'سم'),
        closeTo(6, 0.000001),
      );
      expect(
        meterMeasureValue(
          mode: 'volume',
          length: 200,
          width: 300,
          height: 100,
          unit: 'سم',
        ),
        closeTo(6, 0.000001),
      );
    });

    test('يحفظ نمط القياس داخل بيانات المنتج ويستعيده', () {
      final info = ProductMethodInfo.blank(saleMethodById('meter_price'))
        ..dimensionMode = 'volume';
      info.multiUnits.first.price = 1200;
      final product = Product(
        id: 8,
        storeId: 3,
        name: 'خزانة',
        desc: '',
        price: 250000,
        stock: 20,
        emoji: '',
        active: 0,
        attributesJson: jsonEncode({ProductMethodInfo.attrKey: info.encode()}),
      );

      final restored = ProductMethodInfo.fromProduct(product);
      expect(restored.dimensionMode, 'volume');
      expect(restored.customerStartingPrice(product), product.price);
    });

    testWidgets('يتيح للتاجر اختيار الطولي والمساحة والحجم', (tester) async {
      final info = ProductMethodInfo.blank(saleMethodById('meter_price'));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: MethodSetupFields(info: info, onChanged: () {}),
            ),
          ),
        ),
      );

    // دورة 25: نمط القياس قائمة منسدلة — تُفتح ثم يُختار «طول × عرض × ارتفاع»
    final dimDropdown = find.byWidgetPredicate(
      (w) => w is DropdownButtonFormField<String> && w.key == ValueKey('measured-dimmode-${info.dimensionMode}'),
    );
    await tester.ensureVisible(dimDropdown);
    await tester.tap(dimDropdown);
    await tester.pumpAndSettle();
    await tester.tap(find.text('طول × عرض × ارتفاع').last);
    await tester.pumpAndSettle();
    expect(info.dimensionMode, 'volume');
    });

    testWidgets('يعرض العميل أبعاد المساحة ويحدّث المقياس الحي', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final product = Product(
        id: 9,
        storeId: 3,
        name: 'قماش',
        desc: 'قماش للأثاث',
        category: 'أقمشة وستائر',
        price: 10000,
        stock: 30,
        unit: 'متر',
        emoji: '',
        active: 1,
      );
      final info = ProductMethodInfo.blank(saleMethodById('meter_price'))
        ..dimensionMode = 'area';
      final store = Store(
        id: 3,
        ownerId: 1,
        name: 'متجر الأفق',
        category: 'أقمشة',
        emoji: '',
        type: 'HQ',
        parentId: null,
        status: 'ACTIVE',
        isOpen: 1,
        minFreeDelivery: 0,
        rating: 4.5,
        createdAt: '',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: MethodProductDetailPage(
            product: product,
            info: info,
            variants: const [],
            store: store,
            isFav: false,
            onToggleFav: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.takeException(),
        isNull,
        reason: 'عرض التفاصيل قبل إدخال الأبعاد',
      );

      expect(find.text('أدخل الطول والعرض'), findsOneWidget);
      final length = find.byWidgetPredicate(
        (widget) =>
            widget is TextField && widget.decoration?.labelText == 'الطول',
      );
      final width = find.byWidgetPredicate(
        (widget) =>
            widget is TextField && widget.decoration?.labelText == 'العرض',
      );
      await tester.enterText(length, '2');
      await tester.pump();
      expect(tester.takeException(), isNull, reason: 'بعد إدخال الطول');
      await tester.enterText(width, '3');
      await tester.pumpAndSettle();

      expect(find.text('6 م²'), findsOneWidget);
      expect(find.textContaining('المتوفر:'), findsNothing);
      expect(find.text('متاح للطلب الآن'), findsOneWidget);
      final layoutError = tester.takeException();
      expect(layoutError, isNull, reason: layoutError?.toString());
    });
  });
}
