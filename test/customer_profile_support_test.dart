import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:a2z_horizon/data/models.dart';
import 'package:a2z_horizon/ui/customer/customer_account_view.dart';
import 'package:a2z_horizon/ui/customer/customer_support_about_view.dart';

Widget _page(Widget child) => MaterialApp(
  home: Directionality(textDirection: TextDirection.rtl, child: child),
);

User _user() => User(
  id: 18,
  username: 'qa_user',
  phone: '770123456',
  name: 'عميل اختبار طويل للاسم الكامل',
  role: 'CLIENT',
  status: 'ACTIVE',
  kyc: 'VERIFIED',
  country: 'YE',
  avatar: '🧑‍💼',
  createdAt: '2026-01-01',
);

void main() {
  testWidgets('الملف الشخصي يعرض بيانات الحساب على هاتف ضيق', (tester) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _page(CustomerProfileScreen(me: _user(), pocketCount: 3)),
    );

    expect(find.text('الملف الشخصي'), findsOneWidget);
    expect(find.text('الاسم الكامل'), findsOneWidget);
    expect(find.text('عميل اختبار طويل للاسم الكامل'), findsOneWidget);
    expect(find.text('770123456'), findsOneWidget);
    expect(find.text('اليمن 🇾🇪'), findsOneWidget);
    expect(find.text('موثّق بالكامل'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.text('🧑‍💼'), findsOneWidget);
    expect(find.textContaining('تعديل الاسم ورقم الهاتف'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('أسئلة الدعم قابلة للتوسيع باللمس ودلالات قارئ الشاشة', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_page(const CustomerSupportView()));

    const question = 'أين أموالي فعلياً؟';
    const answer =
        'كل مبلغ في محفظتك له مقابل حقيقي محفوظ في البنك أو الخزنة. المنصة لا تُقرض ولا تولّد نقوداً — أموالك تبقى لك بالكامل.';
    final semanticFinder = find.bySemanticsLabel(question);
    expect(semanticFinder, findsOneWidget);
    final data = tester.getSemantics(semanticFinder).getSemanticsData();
    expect(data.hasAction(ui.SemanticsAction.tap), isTrue);
    expect(data.hint, 'عرض الإجابة');

    final faqButton = find.byKey(const ValueKey('customer-faq-0'));
    await tester.ensureVisible(faqButton);
    await tester.tap(faqButton);
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(semanticFinder).getSemanticsData().hint,
      'إخفاء الإجابة',
    );
    expect(find.text(answer), findsOneWidget);
    expect(
      tester.getSemantics(semanticFinder).getSemanticsData().hint,
      'إخفاء الإجابة',
    );

    await tester.tap(faqButton);
    await tester.pumpAndSettle();
    expect(find.text(answer), findsNothing);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets('عن التطبيق يتكيف مع العرض الضيق في الوضع الليلي', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: const Directionality(
          textDirection: TextDirection.rtl,
          child: CustomerAboutView(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('حول المنصة'), findsOneWidget);
    expect(find.text('القاعدة الذهبية'), findsOneWidget);
    expect(find.text('لا إقراض'), findsOneWidget);
    expect(find.text('لا فوائد'), findsOneWidget);
    expect(find.text('أموالك محفوظة بالكامل'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
