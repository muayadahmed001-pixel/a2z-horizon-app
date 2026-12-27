// ============================================================
// v16.46.5 (QA POS) — اختبار ورقة تحصيل الطلب وبقاء اللوحات:
// (١) زر «تحصيل الطلب» في السلة كان يكتفي بتلميح «اختر طريقة الدفع في
//     لوحة المبيعات» — الآن يفتح ورقة تحصيل (طريقة الدفع + حقولها +
//     «تنفيذ البيع») وينفّذ البيع فعلاً فيسجل في القاعدة ويظهر الإيصال.
// (٢) لوحات نقطة البيع (لوحة المبيعات/السلة/الكتالوج) كانت تختفي من
//     الشجرة بعد إغلاق حوار الإيصال والضغط على منتج حتى إعادة التحميل —
//     الآن تبقى: الاستعلام مُذكَّر (A2ZMemoFuture) لا يُعاد مع كل ضغطة.
// يرفع التطبيق الحقيقي على قاعدة SQLite معزولة عبر هارنس التدقيق
// (bootDevice بجلسة محلية جاهزة لدور CASHIER — بوابة نقطة البيع مباشرة).
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:a2z_horizon/ui/pos/pos_catalog_view.dart';
import 'package:a2z_horizon/ui/pos/pos_portal.dart';

import 'audit/harness.dart';

Finder _field(String label) => find.byWidgetPredicate((w) => w is TextField && (w.decoration?.labelText ?? '') == label);

/// زر داخل ورقة سفلية (يستهدف ورقة تحصيل الطلب لا لوحة المبيعات خلفها)
Finder _sheetButton(String label) => find.descendant(of: find.byType(BottomSheet), matching: find.text(label));

void main() {
  setUpAll(auditSetUpAll);

  testWidgets('زر «تحصيل الطلب» يفتح ورقة الدفع وينفّذ البيع النقدي — واللوحات تبقى بعد إغلاق الإيصال', (tester) async {
    final restore = installErrorRecorder();
    final d = (await tester.runAsync(() => bootDevice(id: 'pos_checkout', role: 'CASHIER')))!;
    addTearDown(d.dispose);
    // شاشة طويلة: كل أقسام نقطة البيع (الوردية/المبيعات/السلة/الكتالوج) داخل
    // نطاق العرض فلا يُقصها التمرير الكسول — كما تظهر للكاشير على تابلت
    await pumpApp(tester, d, viewport: const Size(780, 2400));

    // بوابة الكاشير مفتوحة بجلسة البذور: كتالوج الأصناف ولوحة المبيعات ظاهران
    expect(find.byType(PosPortal), findsOneWidget, reason: 'بوابة نقطة البيع مفتوحة');
    expect(_field('المبلغ الإجمالي للفاتورة (ر.ي)'), findsOneWidget, reason: 'لوحة المبيعات (قسم التحصيل) ظاهرة');
    expect(find.byType(PosCatalogPanel), findsOneWidget, reason: 'كتالوج الأصناف ظاهر');

    // (١) منتج إلى السلة من الكتالوج
    await tapAt(tester, find.text('خبز تنور').first, settleMillis: 700);
    await rest(tester, rounds: 6);
    expect(find.text('سلة الطلب'), findsOneWidget, reason: 'لوحة السلة ظاهرة بعد إضافة منتج');
    expect(find.textContaining('تحصيل الطلب'), findsOneWidget, reason: 'زر تحصيل الطلب ظاهر في السلة');

    // (٢) الزر يفتح ورقة تحصيل الطلب: طريقة الدفع قابلة للاختيار فيها مباشرة
    await tapAt(tester, find.textContaining('تحصيل الطلب'), settleMillis: 900);
    await rest(tester, rounds: 6);
    expect(find.text('طريقة الدفع'), findsOneWidget, reason: 'ورقة تحصيل الطلب فُتحت مع طريقة الدفع — الزر لم يعد تلميحاً');
    expect(find.text('رقمي'), findsWidgets);
    expect(find.text('نقدي'), findsWidgets);

    // (٣) نقدي ثم «تنفيذ البيع» من الورقة نفسها (نفس مسار لوحة المبيعات)
    await tapAt(tester, _sheetButton('نقدي'), settleMillis: 700);
    await tapAt(tester, _sheetButton('تنفيذ البيع'), settleMillis: 1400);
    // تأكيد الحوار المالي «تنفيذ البيع»
    await tapAt(tester, find.descendant(of: find.byType(Dialog), matching: find.text('تنفيذ البيع')), settleMillis: 1800);
    await rest(tester, rounds: 10);

    // (٤) الإيصال ظهر والورقة أُغلقت تلقائياً بعد النجاح
    expect(find.text('فاتورة مبيعات معتمدة'), findsOneWidget, reason: 'إيصال البيع الحراري ظهر بعد التنفيذ من ورقة التحصيل');
    expect(find.byType(BottomSheet), findsNothing, reason: 'ورقة التحصيل أُغلقت بعد نجاح البيع (الإيصال نفسه فيه سطر «طريقة الدفع»)');
    await tapAt(tester, find.text('إغلاق').last, settleMillis: 900);
    await rest(tester, rounds: 8);

    // (٥) QA POS #2 — بعد إغلاق الإيصال والضغط على منتج: اللوحات كلها باقية
    await tapAt(tester, find.text('خبز تنور').last, settleMillis: 700);
    await rest(tester, rounds: 8);
    expect(_field('المبلغ الإجمالي للفاتورة (ر.ي)'), findsOneWidget, reason: 'لوحة المبيعات (قسم التحصيل) باقية بعد إغلاق الإيصال وضغط منتج');
    expect(find.text('سلة الطلب'), findsOneWidget, reason: 'لوحة السلة باقية بعد إغلاق الإيصال وضغط منتج');
    expect(find.byType(PosCatalogPanel), findsOneWidget, reason: 'كتالوج الأصناف باقٍ بعد إغلاق الإيصال وضغط منتج');
    expect(find.text('وردية الكاشير نشطة'), findsOneWidget, reason: 'شريط الوردية باقٍ بعد إغلاق الإيصال وضغط منتج');

    // الحكم المستقل: البيع سُجل فعلاً في القاعدة (لا مجرد إيصال)
    final sales = await d.count('cashier_sales');
    expect(sales, greaterThanOrEqualTo(1), reason: 'بيع نقدي سُجل في cashier_sales من ورقة التحصيل');

    // تصريف مؤقتات التوست/الحوارات قبل النهاية
    await tester.pump(const Duration(milliseconds: 4200));
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump(const Duration(milliseconds: 120));

    expect(auditErrors, isEmpty, reason: 'أخطاء واجهة أثناء السيناريو:\n${auditErrors.join('\n')}');
    expect(callFailures, isEmpty, reason: 'خطوات لم تصل لهدفها:\n${callFailures.join('\n')}');
    restore();
  });
}
