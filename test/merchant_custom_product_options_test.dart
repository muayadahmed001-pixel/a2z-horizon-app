import 'package:a2z_horizon/core/sale_methods.dart';
import 'package:a2z_horizon/ui/merchant/method_flow_shared.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('تُضاف وحدة وإضافة خاصة لمنتج الوحدات المتعددة', (tester) async {
    final method = kSaleMethods.firstWhere((item) => item.isUnitMulti);
    final info = ProductMethodInfo.blank(method);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: MethodSetupFields(info: info, onChanged: () {}),
          ),
        ),
      ),
    );

    await tester.enterText(find.byType(TextField).first, 'قلص صغير');
    await tester.tap(find.text('إضافة وحدة'));
    await tester.pump();
    expect(info.multiUnits.any((unit) => unit.name == 'قلص صغير'), isTrue);

    await tester.enterText(
      find.byWidgetPredicate(
        (widget) =>
            widget is TextField &&
            widget.decoration?.hintText == 'مثال: ثلج / سكر / نكهة / تغليف',
      ),
      'تغليف',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'إضافة'));
    await tester.pump();
    expect(info.addons.any((option) => option.name == 'تغليف'), isTrue);
  });

  testWidgets('يمكن إضافة خيار تجهيز خاص لطريقة المتر', (tester) async {
    final method = kSaleMethods.firstWhere((item) => item.id == 'meter_price');
    final info = ProductMethodInfo.blank(method);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: MethodSetupFields(info: info, onChanged: () {}),
          ),
        ),
      ),
    );

    final customPrep = find.byWidgetPredicate(
      (widget) =>
          widget is TextField &&
          widget.decoration?.hintText == 'أضف خيار تجهيز خاص',
    );
    await tester.enterText(customPrep, 'قص حسب التصميم');
    await tester.tap(find.widgetWithText(FilledButton, 'إضافة'));
    await tester.pump();
    expect(info.prepOptions, contains('قص حسب التصميم'));
  });
}
