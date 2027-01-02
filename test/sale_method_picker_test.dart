import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:a2z_horizon/core/sale_methods.dart';
import 'package:a2z_horizon/ui/merchant/sale_method_picker.dart';

void main() {
  testWidgets('يعرض طرق البيع الست ويثبت اختيار التاجر على الهاتف الضيق', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    SaleMethod? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: SaleMethodPicker(
                selectedId: 'unit_general',
                onSelected: (method) => selected = method,
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.text('اختر طريقة إدخال المنتج'), findsOneWidget);
    expect(kSaleMethods, hasLength(6));
    for (final method in kSaleMethods) {
      expect(find.text(method.shortName), findsOneWidget);
    }

    // v16.47.4: طلب العميل — «بالكيلو وبالسعر» بالواو لا بالفاء
    final weightMethod = find.text('بالكيلو وبالسعر');
    await tester.ensureVisible(weightMethod);
    await tester.tap(weightMethod);
    await tester.pumpAndSettle();

    expect(selected?.id, 'weight_price');
    expect(tester.takeException(), isNull);
  });
}
