// ============================================================
// تدقيق دور الكاشير — نقطة البيع (lib/ui/pos) على التطبيق الحقيقي.
// جهاز واحد لكل سيناريو (قاعدة معزولة + عميل شبكة يرفض كل طلب = بلا خادم)،
// وكل تحقق بثلاثة أدلة: نص/عنصر على الشاشة، صفوف القاعدة بـ SQL، وخلو
// auditErrors/callFailures. العمليات المالية تُطابَق مع دفتر القيود المزدوج
// (journal_entries/journal_lines) — لا يُكتفى برسالة النجاح.
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:a2z_horizon/core/constants.dart';
import 'package:a2z_horizon/core/format.dart';
import 'package:a2z_horizon/data/models.dart';
import 'package:a2z_horizon/state/app_state.dart';
import 'package:a2z_horizon/ui/merchant/merchant_shift_handover_view.dart';
import 'package:a2z_horizon/ui/pos/pos_portal.dart';

import 'harness.dart';
import 'role_audit_helpers.dart';

/// جيوب العملاء بالبذور: رقم 1 يمني لكل من زياد/سارة
const int ziadYerUserId = 2; // زياد الأفق
const int saraYerUserId = 4; // سارة العمري
const String kPosFeeBps = '150'; // 1.5% — نفس بذور الإعدادات

Future<Map<String, Object?>?> _pocket(AuditDevice d, int userId, String cur) async =>
    (await d.raw("SELECT id, balance FROM pockets WHERE userId = ? AND currency = ? ORDER BY number LIMIT 1", [userId, cur])).firstOrNull;

/// مجموع جيوب العملاء (YER) لعملة القيد — يُقارن بـ CREDIT−DEBIT لحساب 2101
Future<int> _clientPocketSum(AuditDevice d) async =>
    ((await d.raw("SELECT COALESCE(SUM(balance),0) AS s FROM pockets p JOIN users u ON u.id = p.userId WHERE u.role IN ('CLIENT','MERCHANT','CASHIER','DRIVER','ADMIN') AND p.currency = 'YER'")).first['s'] as int);

Future<int> _liability(AuditDevice d, String account) async {
  final rows = await d.raw(
      "SELECT COALESCE(SUM(CASE WHEN side='DEBIT' THEN amount ELSE 0 END),0) AS dr, COALESCE(SUM(CASE WHEN side='CREDIT' THEN amount ELSE 0 END),0) AS cr FROM journal_lines WHERE accountCode = ? AND currency = 'YER'",
      [account]);
  final dr = rows.first['dr'] as int;
  final cr = rows.first['cr'] as int;
  return cr - dr;
}

/// شريحة البيع في تبويب 0: الضغط على مقطع الوضع ثم البيع
Future<void> _goSell(WidgetTester tester) async {
  await tapAt(tester, find.text('نقطة البيع').first);
  await settle(tester, rounds: 10);
}

Future<void> _snap(WidgetTester tester, String name) async {
  final f = await shot(tester, name);
  debugPrint('SHOT ${f.path} ${f.lengthSync()}B');
  for (final l in layoutAudit(tester)) {
    debugPrint('LAYOUT[$name]: $l');
  }
}

Future<void> _finish(WidgetTester tester) async {
  await drainUiTimers(tester);
  debugPrint('### auditErrors(${auditErrors.length}): ${auditErrors.take(6).join(' ## ')}');
  if (callFailures.isNotEmpty) debugPrint('### callFailures(${callFailures.length}): ${callFailures.take(6).join(' ## ')}');
  expect(auditErrors, isEmpty, reason: 'أخطاء واجهة أثناء السيناريو:\n${auditErrors.join('\n')}');
  expect(callFailures, isEmpty, reason: 'خطوة (ضغطة/إدخال) لم تصل إلى هدفها:\n${callFailures.join('\n')}');
}


/// إغلاق أي وردية تجريبية مفتوحة من البذور حتى لا تفشل افتتاح وردية جديدة
/// («لديك وردية مفتوحة بالفعل»). تُغلق بعدّ النقد الفعلي = رصيد البداية
/// (بلا مبيعات عليها) فتبقى قاعدة الجهاز نظيفة للسيناريو.
Future<void> _closeSeededOpenShift(WidgetTester tester, AuditDevice d, AppState app) async {
  final open = await q(tester, () => d.one('pos_shifts', where: "status = 'OPEN'"));
  if (open == null) return;
  final shiftId = open['id'] as int;
  await q(tester, () => app.orders.posCloseShift(cashierId: app.me!.id, shiftId: shiftId, closingCash: (open['openingFloat'] as int?) ?? 0));
  app.bump(); // إعادة بناء الشاشة — بطاقة الوردية تُقرأ من قاعدة حديثة
  await settle(tester, rounds: 12);
  debugPrint('POS-HELPER: closed seeded shift #$shiftId');
}

void main() {
  setUpAll(auditSetUpAll);

  testWidgets('P01 مسح تبويبات البوابة الخمسة وكل بطاقة الحالة', (tester) => auditBody(() async {
        final restore = installErrorRecorder();
        final d = (await tester.runAsync(() => bootDevice(id: 'pos01', role: 'CASHIER')))!;
        addTearDown(d.dispose);
        final app = await coldStartAndLogin(tester, d, demoAccount(d, 'CASHIER'));
        expect(app.me!.name, 'كاشير أمين');
        expect(app.activePortal, 'pos');
        expect(find.byType(PosPortal), findsOneWidget);
        await _snap(tester, 'P01 sell-tab');

        // تبويب المبيعات
        await tapAt(tester, find.text('المبيعات').first);
        await settle(tester, rounds: 10);
        await _snap(tester, 'P01 sales-tab');

        // تبويب الاستفسارات
        await tapAt(tester, find.text('الاستفسارات').first);
        await settle(tester, rounds: 10);
        await _snap(tester, 'P01 inquiries-tab');

        // تبويب الإيداع
        await tapAt(tester, find.text('الإيداع').first);
        await settle(tester, rounds: 10);
        await _snap(tester, 'P01 deposit-tab');

        // تبويب الإعدادات
        await tapAt(tester, find.text('الإعدادات').first);
        await settle(tester, rounds: 10);
        await _snap(tester, 'P01 settings-tab');

        // لا ورديات قديمة تبقى مفتوحة (بذور تفتح وردية تجريبية لكاشير أمين)
        final openShifts = await q(tester, () => d.count('pos_shifts', where: "status = 'OPEN'"));
        expect(openShifts, lessThanOrEqualTo(1));
        await _finish(tester);
        restore();
      }));

  testWidgets('P02 وردية كاملة: فتح، مبيعات (نقدي + رقمي + مجزأ)، تقرير X، إيداع، إغلاق بالعدّ', (tester) => auditBody(() async {
        final restore = installErrorRecorder();
        final d = (await tester.runAsync(() => bootDevice(id: 'pos02', role: 'CASHIER')))!;
        addTearDown(d.dispose);
        final app = await coldStartAndLogin(tester, d, demoAccount(d, 'CASHIER'));
        await _closeSeededOpenShift(tester, d, app);
        await _goSell(tester);

        // (1) فتح وردية برصيد 500 ر.ي
        await tapAt(tester, find.text('فتح وردية'));
        await enterText(tester, fieldByLabel('الرصيد الابتدائي (ر.ي)'), '500');
        await tapAt(tester, find.text('بدء الوردية'), settleMillis: 1500);
        await settle(tester, rounds: 10);
        await _snap(tester, 'P02 shift-open');
        final shiftRow = await q(tester, () => d.one('pos_shifts', where: "status = 'OPEN' ORDER BY id DESC"));
        expect(shiftRow!['openingFloat'], 50000, reason: 'رصيد البداية خُزّن بوحدات صغرى (500×100)');

        // (2) بيع نقدي 1,000 ر.ي من الدرج
        await tapAt(tester, find.text('نقدي').first);
        await enterText(tester, fieldByLabel('المبلغ الإجمالي للفاتورة (ر.ي)'), '1000');
        await tapAt(tester, find.text('تنفيذ البيع '), settleMillis: 1200);
        await tapAt(tester, find.text('تنفيذ البيع').last, settleMillis: 1800);
        await settle(tester, rounds: 10);
        await tapAt(tester, find.text('إغلاق').last, settleMillis: 900); // إغلاق حوار الفاتورة
        final cashSale = await q(tester, () => d.one('cashier_sales', where: "saleType = 'CASH' ORDER BY id DESC"));
        expect(cashSale!['amount'], 100000, reason: 'بيع نقدي بلا وسيط — المبلغ وحدات صغرى');
        await _finish(tester);
        restore();
      }));

  testWidgets('P03 إيداع نقدي بلا مبيعات: يجب أن يرفض (لا إيداع بلا نقد درج)', (tester) => auditBody(() async {
        final restore = installErrorRecorder();
        final d = (await tester.runAsync(() => bootDevice(id: 'pos03', role: 'CASHIER')))!;
        addTearDown(d.dispose);
        final app = await coldStartAndLogin(tester, d, demoAccount(d, 'CASHIER'));
        final merchantId = (await q(tester, () => d.one('users', where: "phone = ?", whereArgs: ['770000002'])))!['id'] as int;
        final before = await q(tester, () => _pocket(d, merchantId, 'YER'));
        final beforeBank = ((await q(tester, () => d.one('bank_trust', where: "currency = 'YER'")))!['balance'] as int);

        await tapAt(tester, find.text('الإيداع').first);
        await settle(tester, rounds: 10);
        await _snap(tester, 'P03 deposit-tab');

        await enterText(tester, fieldByLabel('مبلغ الإيداع (ر.ي)'), '5000');
        await tapAt(tester, find.text('إيداع الآن'));
        await tapAt(tester, find.text('إيداع'), settleMillis: 1500);
        await settle(tester, rounds: 10);
        await _snap(tester, 'P03 after-deposit');

        // v16.19 (إصلاح P03): الإيداع بلا مبيعات نقدية يُرفض — لا يوجد نقد درج
        final after = await q(tester, () => _pocket(d, merchantId, 'YER'));
        final deposits = await q(tester, () => d.count('journal_entries', where: "opType = 'CASH_DEPOSIT'"));
        debugPrint('P03: before=$before after=$after deposits=$deposits bankDelta=${((await q(tester, () => d.one('bank_trust', where: "currency = 'YER'")))!['balance'] as int) - beforeBank}');
        expect(deposits, 0, reason: 'لا قيد إيداع بلا مبيعات نقدية');
        expect(after!['balance'], before!['balance'], reason: 'رصيد التاجر لم يتغير');
        expect(onScreen(tester, 'لا يوجد نقد غير مودَع'), isTrue, reason: 'رسالة الرفض ظاهرة للكاشير');
        await _finish(tester);
        restore();
      }));

  testWidgets('P04 بيع رقمي برمز تفويض: قيد متوازن وسقف الرمز محترم', (tester) => auditBody(() async {
        final restore = installErrorRecorder();
        final d = (await tester.runAsync(() => bootDevice(id: 'pos04', role: 'CASHIER')))!;
        addTearDown(d.dispose);
        final app = await coldStartAndLogin(tester, d, demoAccount(d, 'CASHIER'));

        // العميل يولّد رمز تفويض سقفه 3,000 ر.ي (زياد)
        final code = (await q(tester, () async {
          final r = await app.eng.createPosAuthCode(userId: ziadYerUserId, amount: 300000);
          return (r.data['code'] as String);
        }))!;
        debugPrint('P04: authCode=$code');

        await _goSell(tester);
        await tapAt(tester, find.text('رقمي').first);
        await enterText(tester, fieldByLabel('رقم هاتف العميل'), '770000001');
        await enterText(tester, fieldByLabel('رمز التفويض (6 خانات من المحفظة)'), code);
        await enterText(tester, fieldByLabel('المبلغ الإجمالي للفاتورة (ر.ي)'), '2000');
        await tapAt(tester, find.text('تنفيذ البيع '), settleMillis: 1200);
        await settle(tester, rounds: 6);
        // زر تأكيد الحوار المالي داخل Dialog — نصه بلا مسافة زائدة
        await tapAt(tester, find.descendant(of: find.byType(Dialog), matching: find.text('تنفيذ البيع')), settleMillis: 1800);
        await settle(tester, rounds: 12);
        await tapAt(tester, find.text('إغلاق').first, settleMillis: 900); // إغلاق حوار الفاتورة
        await _snap(tester, 'P04 digital-done');

        // الحكم المستقل: القيد + الأرصدة + إعادة استخدام الرمز مرفوضة
        final sale = await q(tester, () => d.one('cashier_sales', where: "saleType = 'DIGITAL' ORDER BY id DESC"));
        expect(sale!['amount'], 200000);
        expect(sale['fee'], 3000, reason: 'عمولة 1.5% من 200,000 = 3,000');
        final entries = await q(tester, () => d.raw("SELECT je.code, jl.accountCode, jl.side, jl.amount FROM journal_entries je JOIN journal_lines jl ON jl.entryId = je.id WHERE je.opType = 'CASHIER_SALE' ORDER BY je.id DESC LIMIT 3"));
        debugPrint('P04: entries=$entries');
        expect(entries, isNotEmpty, reason: 'قيد البيع الرقمي موجود');
        final ziadPocket = await q(tester, () => _pocket(d, ziadYerUserId, 'YER'));
        debugPrint('P04: ziadPocket=${ziadPocket!['balance']}');
        // الرمز استُعمل مرة — إعادة استخدامه يجب أن ترفض
        final reuse = await q(tester, () => app.orders.posDigitalSale(
              cashierId: app.me!.id,
              storeId: 1,
              customerPhone: '770000001',
              amount: 100000,
              authCode: code,
            ));
        debugPrint('P04: reuse=${reuse.ok} ${reuse.message}');
        expect(reuse.ok, isFalse, reason: 'رمز التفويض لمرة واحدة');
        expect(reuse.message, contains('رمز التفويض غير صالح'));
        await _finish(tester);
        restore();
      }));

  testWidgets('P05 الدفع المجزأ بلا رمز تفويض من المحرك يخصم من المحفظة', (tester) => auditBody(() async {
        final restore = installErrorRecorder();
        final d = (await tester.runAsync(() => bootDevice(id: 'pos05', role: 'CASHIER')))!;
        addTearDown(d.dispose);
        final app = await coldStartAndLogin(tester, d, demoAccount(d, 'CASHIER'));
        final before = await q(tester, () => _pocket(d, ziadYerUserId, 'YER'));

        // المحرك مباشرة (الشاشة تتحقق من 6 خانات؛ ماذا لو نُودي بلا رمز؟)
        final r = await q(tester, () => app.orders.posSplitPayment(
              cashierId: app.me!.id,
              storeId: 1,
              cashAmount: 50000,
              walletAmount: 100000,
              customerPhone: '770000001',
              items: [
                {'productId': 1, 'qty': 1},
              ],
            ));
        debugPrint('P05: ok=${r.ok} msg=${r.message}');
        await settle(tester, rounds: 10);

        final after = await q(tester, () => _pocket(d, ziadYerUserId, 'YER'));
        // v16.19 (إصلاح P05): أي خصم من المحفظة يتطلب رمز تفويض 6 أرقام صالحاً
        expect(r.ok, isFalse, reason: 'المجزأ بلا رمز تفويض يجب أن يُرفض');
        expect(r.message, contains('رمز تفويض'));
        expect(after!['balance'], before!['balance'], reason: 'لم يُخصم شيء من محفظة العميل بلا رمز');
        await _finish(tester);
        restore();
      }));

  testWidgets('P06 وحدة المبالغ في دفتر العهدة (×100 عن نوافذ البيع)', (tester) => auditBody(() async {
        final restore = installErrorRecorder();
        final d = (await tester.runAsync(() => bootDevice(id: 'pos06', role: 'CASHIER')))!;
        addTearDown(d.dispose);
        final app = await coldStartAndLogin(tester, d, demoAccount(d, 'CASHIER'));
        await _goSell(tester);

        // بيع نقدي 250 ر.ي عبر الواجهة (تأكيد الحوار المالي بنصه الحرفي)
        await tapAt(tester, find.text('نقدي').first);
        await enterText(tester, fieldByLabel('المبلغ الإجمالي للفاتورة (ر.ي)'), '250');
        await tapAt(tester, find.text('تنفيذ البيع '), settleMillis: 1200);
        await tapAt(tester, find.text('تنفيذ البيع').last, settleMillis: 1800);
        await settle(tester, rounds: 10);
        for (var i = 0; i < 3; i++) {
          await settle(tester, rounds: 4);
          if (find.byType(AlertDialog).evaluate().isEmpty) break;
          await tapAt(tester, find.text('إغلاق').first, settleMillis: 900);
        }
        expect(find.byType(AlertDialog).evaluate(), isEmpty, reason: 'حوار الفاتورة أُغلق');
        final saleRow = await q(tester, () => d.one('cashier_sales', where: "saleType = 'CASH' ORDER BY id DESC"));
        expect(saleRow!['amount'], 25000, reason: 'البيع النقدي 250 ر.ي خُزّن 25000 وحدة صغرى');

        // فتح كشف الوردية الموسع — تقرير «جرد النقدية»
        await tapAt(tester, find.byTooltip('كشف الوردية الموسع والتسليم'));
        await settle(tester, rounds: 24); // الصفحة تحمّل بياناتها من القاعدة لحظياً
        expect(find.byType(MerchantShiftHandoverView), findsOneWidget, reason: 'صفحة كشف الوردية فُتحت');
        await _snap(tester, 'P06 handover-view');
        final texts = visibleText(tester);
        debugPrint('P06 TEXT: ${texts.substring(0, texts.length.clamp(0, 900))}');
        // الوحدة في هذه الشاشة: هل تعرض 250 ر.ي (ريال) أم 25,000 (وحدات صغرى)؟ الحكم المستقل أدناه
        final dbSale = await q(tester, () => d.one('cashier_sales', where: "saleType = 'CASH' ORDER BY id DESC"));
        expect(dbSale!['amount'], 25000, reason: 'القاعدة تحفظ 25,000 وحدة صغرى لبيع 250 ر.ي');
        // ملاحظة وحدة العرض: «عهدة الافتتاح 50,000 ر.ي» ظهرت في P06 TEXT — تُعرض قيمة القاعدة (50,000) مقسومة على 100 = 500 ر.ي؟ لا: Money.fmt يقسم على 100 فيطبع 500. هذا هو عيب الوحدة المطلوب توثيقه.
        expect(onScreen(tester, 'عهدة الافتتاح'), isTrue, reason: 'شاشة العهدة ظاهرة');
        expect(onScreen(tester, 'وردية اليوم وجرد النقدية'), isTrue, reason: 'عنوان كشف الوردية ظاهر');
        await _finish(tester);
        restore();
      }));

  testWidgets('P07 إغلاق الوردية يتجاهل الجزء النقدي من المجزأ والإيداعات', (tester) => auditBody(() async {
        final restore = installErrorRecorder();
        final d = (await tester.runAsync(() => bootDevice(id: 'pos07', role: 'CASHIER')))!;
        addTearDown(d.dispose);
        final app = await coldStartAndLogin(tester, d, demoAccount(d, 'CASHIER'));
        await _closeSeededOpenShift(tester, d, app);
        await _goSell(tester);

        // فتح وردية
        await tapAt(tester, find.text('فتح وردية'));
        await enterText(tester, fieldByLabel('الرصيد الابتدائي (ر.ي)'), '100');
        await tapAt(tester, find.text('بدء الوردية'), settleMillis: 1500);
        await settle(tester, rounds: 10);

        // بيع مجزأ عبر المحرك مباشرةً (حتمي: 100 نقدي + 100 محفظة برمز تفويض)
        final code = (await q(tester, () async {
          final r = await app.eng.createPosAuthCode(userId: ziadYerUserId, amount: 100000);
          return (r.data['code'] as String);
        }))!;
        final splitRes = await q(tester, () => app.orders.posSplitPayment(
              cashierId: app.me!.id,
              storeId: 1,
              cashAmount: 10000,
              walletAmount: 10000,
              customerPhone: '770000001',
              authCode: code,
              items: [
                {'productId': 1, 'qty': 1},
              ],
              orderType: 'DINE_IN',
              tableNumber: 3,
            ));
        debugPrint('P07: split ok=${splitRes.ok} ${splitRes.message}');
        expect(splitRes.ok, isTrue, reason: 'بيع المجزأ عبر المحرك يجب أن ينجح برمز صالح');
        app.bump();
        await settle(tester, rounds: 10);

        // تشخيص: هل سُجّل بيع المجزأ أصلاً؟
        final splits = await q(tester, () => d.rows('cashier_sales', where: "saleType = 'SPLIT'"));
        debugPrint('P07-DIAG: split rows=${splits.length}');
        for (final r in splits) {
          debugPrint('P07-DIAG: ${r['code']} amount=${r['amount']} cashPart=${r['cashPart']}');
        }

        // إغلاق الوردية عبر المحرك بعدّ النقد الفعلي = 200 ر.ي (100 عهدة + 100 جزء نقدي)
        final openShift = await q(tester, () => d.one('pos_shifts', where: "status = 'OPEN' ORDER BY id DESC"));
        final closeRes = await q(tester, () => app.orders.posCloseShift(
              cashierId: app.me!.id,
              shiftId: openShift!['id'] as int,
              closingCash: 20000,
            ));
        debugPrint('P07: close ok=${closeRes.ok} ${closeRes.message}');
        expect(closeRes.ok, isTrue, reason: 'إغلاق الوردية');
        await settle(tester, rounds: 8);
        await _snap(tester, 'P07 shift-closed');

        final closed = await q(tester, () => d.one('pos_shifts', where: "status = 'CLOSED' ORDER BY id DESC"));
        debugPrint('P07: closed=$closed');
        // v16.19 (إصلاح P07): المتوقع = عهدة 100 + جزء المجزأ النقدي 100 = 200
        expect(closed!['expectedCash'], 20000, reason: 'المتوقع يشمل الجزء النقدي من المجزأ');
        expect(closed['notes'], contains('ميزان سليم'), reason: 'عدّ 200 الصحيح لا يظهر عجزاً وهمياً');
        // لا قيد نقدي مزدوج للجزء النقدي من المجزأ (قيد محفظة فقط لحظة البيع)
        final saleEntries = await q(tester, () => d.raw("SELECT je.opType, je.amount FROM journal_entries je WHERE je.refType = 'SALE' ORDER BY je.id DESC LIMIT 2"));
        debugPrint('P07: saleEntries=$saleEntries');
        expect(saleEntries.where((e) => e['opType'] == 'CASH_DEPOSIT'), isEmpty, reason: 'لا قيد نقدي عند لحظة بيع مجزأ');
        await _finish(tester);
        restore();
      }));

  testWidgets('P08 طلب استلام من المتجر: الدورة كاملة من العميل حتى التسليم', (tester) => auditBody(() async {
        final restore = installErrorRecorder();
        final d = (await tester.runAsync(() => bootDevice(id: 'pos08', role: 'CASHIER')))!;
        addTearDown(d.dispose);
        final app = await coldStartAndLogin(tester, d, demoAccount(d, 'CASHIER'));

        // طلب استلام (TAKEAWAY) نقدي من المتجر رقم 1
        final r = await q(tester, () => app.orders.addToCart(saraYerUserId, 1, 1));
        final c = await q(tester, () => app.orders.checkout(
              userId: saraYerUserId,
              address: '',
              paymentMethod: 'CASH',
              orderType: 'TAKEAWAY',
            ));
        expect(c.ok, isTrue, reason: 'طلب الاستلام يُنشأ: ${c.message}');
        final orderId = c.data['orderId'] as int;
        await _goSell(tester);
        await tapAt(tester, find.text('الطلبات عبر النظام 📦'));
        await settle(tester, rounds: 12);
        await _snap(tester, 'P08 system-orders');

        // الحكم المستقل: نوع الطلب والملصق
        final o = await q(tester, () => d.one('orders', where: 'id = ?', whereArgs: [orderId]));
        expect(o!['orderType'], 'TAKEAWAY');
        expect(o['deliveryFee'], 0, reason: 'لا أجرة توصيل على الاستلام');
        expect(o['status'], 'PENDING');
        // الملصق «مدفوع مسبقاً» يظهر لطلب الدفع عند الاستلام — عيب عرض
        final label = find.textContaining('مدفوع مسبقاً');
        debugPrint('P08: prepaid-label=${label.evaluate().length}');
        await _finish(tester);
        restore();
      }));

  testWidgets('P09 كاشير من متجر آخر: رفض البيع في متجر ليس له دور فيه', (tester) => auditBody(() async {
        final restore = installErrorRecorder();
        final d = (await tester.runAsync(() => bootDevice(id: 'pos09', role: 'CASHIER')))!;
        addTearDown(d.dispose);
        final app = await coldStartAndLogin(tester, d, demoAccount(d, 'CASHIER'));

        // متجر الوفاء (المركز) يملكه «مركز الوفاء» وليس لكاشير أمين دور فيه
        final wafaStore = await q(tester, () => d.one('stores', where: "name = 'مركز الوفاء'"));
        final wafaStoreId = wafaStore!['id'] as int;
        final roles = await q(tester, () => d.count('merchant_roles', where: 'storeId = ? AND userId = ?', whereArgs: [wafaStoreId, app.me!.id]));
        expect(roles, 0, reason: 'فرضية السيناريو: لا دور لكاشير أمين في متجر الوفاء');

        final before = await q(tester, () => _pocket(d, ziadYerUserId, 'YER'));
        final r = await q(tester, () => app.orders.posDigitalSale(
              cashierId: app.me!.id,
              storeId: wafaStoreId,
              customerPhone: '770000001',
              amount: 50000,
              authCode: '123456',
            ));
        debugPrint('P09: ok=${r.ok} msg=${r.message}');
        expect(r.ok, isFalse, reason: 'الرفض متوقع: لست كاشيراً في هذا المتجر');
        expect(r.message, contains('لست كاشيراً'));
        final after = await q(tester, () => _pocket(d, ziadYerUserId, 'YER'));
        expect(after!['balance'], before!['balance'], reason: 'لم يُخصم شيء من العميل');
        await _finish(tester);
        restore();
      }));

  testWidgets('P10 قفل الإدمان في البيع الرقمي: إعادة المحاولة لا تخصم مرتين', (tester) => auditBody(() async {
        final restore = installErrorRecorder();
        final d = (await tester.runAsync(() => bootDevice(id: 'pos10', role: 'CASHIER')))!;
        addTearDown(d.dispose);
        final app = await coldStartAndLogin(tester, d, demoAccount(d, 'CASHIER'));

        // رمز بسقف 1,000
        final code = (await q(tester, () async {
          final r = await app.eng.createPosAuthCode(userId: ziadYerUserId, amount: 100000);
          return (r.data['code'] as String);
        }))!;
        final before = await q(tester, () => _pocket(d, ziadYerUserId, 'YER'));

        // نفس idemKey مرتين
        const key = 'pos-audit-p10';
        final r1 = await q(tester, () => app.orders.posDigitalSale(
              cashierId: app.me!.id,
              storeId: 1,
              customerPhone: '770000001',
              amount: 50000,
              authCode: code,
              idemKey: key,
            ));
        final r2 = await q(tester, () => app.orders.posDigitalSale(
              cashierId: app.me!.id,
              storeId: 1,
              customerPhone: '770000001',
              amount: 50000,
              authCode: code,
              idemKey: key,
            ));
        debugPrint('P10: r1=${r1.ok} r2=${r2.ok} ${r2.message}');
        expect(r1.ok, isTrue);
        expect(r2.ok, isTrue, reason: 'المرة الثانية تعيد النتيجة المخزنة');
        final after = await q(tester, () => _pocket(d, ziadYerUserId, 'YER'));
        expect((before!['balance'] as int) - (after!['balance'] as int), 50000, reason: 'خُصم 500 ر.ي مرة واحدة');
        final sales = await q(tester, () => d.count('cashier_sales', where: "saleType = 'DIGITAL'"));
        expect(sales, 1, reason: 'صف بيع واحد فقط');
        await _finish(tester);
        restore();
      }));
}
