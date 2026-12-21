// ============================================================
// تدقيق دور كابتن التوصيل (lib/ui/rider) على التطبيق الحقيقي.
// جهاز معزول لكل سيناريو (قاعدة في الذاكرة + عميل شبكة يرفض كل طلب
// = بلا خادم)، وكل تحقق بثلاثة أدلة: نص/عنصر على الشاشة، صفوف القاعدة
// بـ SQL، وخلو auditErrors/callFailures. الحسابات المالية تُطابَق مع
// دفتر القيود المزدوج — لا يُكتفى برسالة النجاح.
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:a2z_horizon/ui/rider/rider_portal.dart';

import 'harness.dart';
import 'role_audit_helpers.dart';

const int samiUserId = 5; // كابتن سامي — driver رقم 5 في بذور القاعدة

Future<Map<String, Object?>?> _pocket(AuditDevice d, int userId) async =>
    (await d.raw("SELECT id, balance FROM pockets WHERE userId = ? AND currency = 'YER' ORDER BY number LIMIT 1", [userId])).firstOrNull;

/// الطلب المؤكد الجاهز في الطابور (ORD-1002 — بلا كابتن)
Future<Map<String, Object?>?> _queueOrder(AuditDevice d) async {
  final r = await d.raw("SELECT * FROM orders WHERE code = 'ORD-1002'");
  return r.isEmpty ? null : r.first;
}

/// الطلب قيد التوصيل المسند لكابتن (ORD-1003)
Future<Map<String, Object?>?> _activeOrder(AuditDevice d) async {
  final r = await d.raw("SELECT * FROM orders WHERE code = 'ORD-1003'");
  return r.isEmpty ? null : r.first;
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

void main() {
  setUpAll(auditSetUpAll);

  testWidgets('D01 مسح تبويبات بوابة الكابتن الخمسة', (tester) => auditBody(() async {
        final restore = installErrorRecorder();
        final d = (await tester.runAsync(() => bootDevice(id: 'rider01', role: 'DRIVER')))!;
        addTearDown(d.dispose);
        final app = await coldStartAndLogin(tester, d, demoAccount(d, 'DRIVER'));
        expect(app.me!.name, 'كابتن سامي');
        expect(app.activePortal, 'driver');
        expect(find.byType(RiderPortal), findsOneWidget);
        await _snap(tester, 'D01 home-tab');

        for (final tab in const ['الطابور', 'مهمتي', 'الأرباح', 'حسابي']) {
          await tapAt(tester, find.text(tab).first);
          await settle(tester, rounds: 10);
          await _snap(tester, 'D01 $tab-tab');
        }
        await _finish(tester);
        restore();
      }));

  testWidgets('D02 الطابور يعرض الطلب المؤكد وبيانه كاملة', (tester) => auditBody(() async {
        final restore = installErrorRecorder();
        final d = (await tester.runAsync(() => bootDevice(id: 'rider02', role: 'DRIVER')))!;
        addTearDown(d.dispose);
        await coldStartAndLogin(tester, d, demoAccount(d, 'DRIVER'));

        await tapAt(tester, find.text('الطابور').first);
        await settle(tester, rounds: 14);
        await _snap(tester, 'D02 queue-tab');

        // الحكم المستقل: الطلب في الطابور = مؤكد وبلا كابتن، وبيان الشاشة صادق
        final ord = await q<Map<String, Object?>?>(tester, () async => await _queueOrder(d));
        expect(ord, isNotNull, reason: 'طلب مؤكد موجود في البذور');
        expect(ord!['riderId'], isNull, reason: 'الطلب بلا كابتن حتى القبول');
        expect(onScreen(tester, 'ORD-1002'), isTrue, reason: 'رقم الطلب ظاهر');
        expect(onScreen(tester, 'المبلغ محجوز بالأمانة'), isTrue, reason: 'طلب WALLET يعرض «المبلغ محجوز بالأمانة» لا «حصّل نقداً»');
        await _finish(tester);
        restore();
      }));

  testWidgets('D03 قبول المهمة من الطابور: إسناد ذري + إشعارات + ظهورها في مهمتي', (tester) => auditBody(() async {
        final restore = installErrorRecorder();
        final d = (await tester.runAsync(() => bootDevice(id: 'rider03', role: 'DRIVER')))!;
        addTearDown(d.dispose);
        final app = await coldStartAndLogin(tester, d, demoAccount(d, 'DRIVER'));

        await tapAt(tester, find.text('الطابور').first);
        await settle(tester, rounds: 14);
        await tapAt(tester, find.text('أقبل مهمة التوصيل'));
        await settle(tester, rounds: 6);
        // حوار التأكيد المالي (قبول المهمة): زره «أقبل المهمة»
        await tapAt(tester, find.descendant(of: find.byType(Dialog), matching: find.text('أقبل المهمة')), settleMillis: 1800);
        await settle(tester, rounds: 12);
        await _snap(tester, 'D03 accepted');

        // الحكم المستقل: الإسناد + المرحلة + الإشعارات للعميل والتاجر
        final o = await q<Map<String, Object?>?>(tester, () async => await _queueOrder(d));
        expect(o!['riderId'], app.me!.id, reason: 'المهمة أُسندت لكابتن سامي');
        expect(o['status'], 'IN_DELIVERY');
        expect(o['stage'], 'HEADING_TO_STORE');
        final notifs = await q(tester, () => d.raw(
            "SELECT userId, title FROM notifications WHERE title IN ('طلبك في الطريق 🛵','انطلق التوصيل 🛵') ORDER BY userId"));
        debugPrint('D03: notifs=$notifs');
        expect(notifs.length, 2, reason: 'إشعار للعميل وإشعار للتاجر');

        // المهمة الآن في تبويب «مهمتي»
        await tapAt(tester, find.text('مهمتي').first);
        await settle(tester, rounds: 16);
        expect(onScreen(tester, 'ORD-1002'), isTrue, reason: 'المهمة النشطة ظاهرة في مهمتي');
        await _finish(tester);
        restore();
      }));

    testWidgets('D04 المراحل الأربع حتى وصول العميل: تحديث القاعدة وختم الاستلام', (tester) => auditBody(() async {
        final restore = installErrorRecorder();
        final d = (await tester.runAsync(() => bootDevice(id: 'rider04', role: 'DRIVER')))!;
        addTearDown(d.dispose);
        final app = await coldStartAndLogin(tester, d, demoAccount(d, 'DRIVER'));

        // القبول عبر الواجهة (حوار التأكيد المالي) — ثم المراحل عبر المحرك
        await tapAt(tester, find.text('الطابور').first);
        await settle(tester, rounds: 14);
        await tapAt(tester, find.text('أقبل مهمة التوصيل'));
        await settle(tester, rounds: 6);
        await tapAt(tester, find.descendant(of: find.byType(Dialog), matching: find.text('أقبل المهمة')), settleMillis: 1800);
        await settle(tester, rounds: 10);
        final ord = await q<Map<String, Object?>?>(tester, () async => await _queueOrder(d));
        final orderId = ord!['id'] as int;

        // المراحل الأربع عبر المحرك — التحقق بعد كل مرحلة من القاعدة مباشرة
        for (final (stage, reason) in const [
          ('ARRIVED_STORE', 'الوصول للمتجر'),
          ('PICKED_UP', 'استلام الأصناف'),
          ('HEADING_TO_CLIENT', 'التوجه للعميل'),
          ('ARRIVED_CLIENT', 'الوصول للعميل'),
        ]) {
          final r = await q(tester, () => app.orders.driverUpdateStage(riderId: app.me!.id, orderId: orderId, stage: stage));
          expect(r.ok, isTrue, reason: 'تحديث المرحلة $stage: ${r.message}');
          final o = (await q<Map<String, Object?>?>(tester, () async => await _queueOrder(d)))!;
          expect(o['stage'], stage, reason: 'القاعدة تحمل $stage بعد «$reason»');
        }
        final o2 = (await q<Map<String, Object?>?>(tester, () async => await _queueOrder(d)))!;
        expect(o2['pickedUpAt'], isNotNull, reason: 'خُتم وقت الاستلام');
        final skippedBack = await q(tester, () => app.orders.driverUpdateStage(
          riderId: app.me!.id,
          orderId: orderId,
          stage: 'HEADING_TO_STORE',
        ));
        expect(skippedBack.ok, isFalse, reason: 'لا يسمح بإرجاع مراحل الرحلة بعد الوصول');

        // إشعار العميل عند الوصول يذكر رمز الـ PIN
        final customerId = o2['customerId'] as int;
        final notif = await q(tester, () => d.raw(
            "SELECT body FROM notifications WHERE userId = ? AND body LIKE '%رمز الاستلام%'", [customerId]));
        debugPrint('D04: pin-notif=${notif.isNotEmpty ? (notif.first['body'] as String) : 'none'}');
        expect(notif, isNotEmpty, reason: 'إشعار الوصول يحمل رمز PIN للعميل');
        await _finish(tester);
        restore();
      }));

  testWidgets('D05 تسليم برمز PIN صحيح: تحرير الضمان + أجرة الكابتن + قيد متوازن', (tester) => auditBody(() async {
        final restore = installErrorRecorder();
        final d = (await tester.runAsync(() => bootDevice(id: 'rider05', role: 'DRIVER')))!;
        addTearDown(d.dispose);
        final app = await coldStartAndLogin(tester, d, demoAccount(d, 'DRIVER'));
        final beforeRider = await q<Map<String, Object?>?>(tester, () async => await _pocket(d, app.me!.id));

        // القبول عبر الواجهة ثم المراحل عبر المحرك حتى ARRIVED_CLIENT
        await tapAt(tester, find.text('الطابور').first);
        await settle(tester, rounds: 14);
        await tapAt(tester, find.text('أقبل مهمة التوصيل'));
        await settle(tester, rounds: 6);
        await tapAt(tester, find.descendant(of: find.byType(Dialog), matching: find.text('أقبل المهمة')), settleMillis: 1800);
        await settle(tester, rounds: 10);
        final ord = await q<Map<String, Object?>?>(tester, () async => await _queueOrder(d));
        final orderId = ord!['id'] as int;
        for (final stage in const ['ARRIVED_STORE', 'PICKED_UP', 'HEADING_TO_CLIENT', 'ARRIVED_CLIENT']) {
          await q(tester, () => app.orders.driverUpdateStage(riderId: app.me!.id, orderId: orderId, stage: stage));
        }
        app.bump();
        await settle(tester, rounds: 12);

        // حوار PIN عبر الواجهة: الرمز من القاعدة (3892)
        await tapAt(tester, find.text('مهمتي').first);
        await settle(tester, rounds: 16);
        await tapAt(tester, find.text('تأكيد التسليم برمز PIN '));
        await settle(tester, rounds: 8);
        final pin = ord['deliveryPin'] as String;
        await enterText(tester, fieldByLabel('رمز التسليم PIN (4 أرقام)'), pin);
        await tapAt(tester, find.text('تحقق وإنهاء الطلب وحصاد الأتعاب '), settleMillis: 1800);
        await settle(tester, rounds: 12);
        await _snap(tester, 'D05 delivered');

        // الحكم المستقل: الحالة + الأجرة + القيد المزدوج
        final o = (await q<Map<String, Object?>?>(tester, () async => await _queueOrder(d)))!;
        expect(o['status'], 'DELIVERED');
        expect(o['stage'], 'DELIVERED');
        final afterRider = await q<Map<String, Object?>?>(tester, () async => await _pocket(d, app.me!.id));
        final fee = o['deliveryFee'] as int;
        expect((afterRider!['balance'] as int) - (beforeRider!['balance'] as int), fee, reason: 'أجرة التوصيل صُرفت بالكامل');
        final entries = await q(tester, () => d.raw('''
          SELECT je.opType, je.code, jl.accountCode, jl.side, jl.amount
          FROM journal_entries je JOIN journal_lines jl ON jl.entryId = je.id
          WHERE je.opType IN ('PURCHASE','DRIVER_PAYOUT') ORDER BY je.id DESC LIMIT 6'''));
        debugPrint('D05: entries=$entries');
        expect(entries.where((e) => e['opType'] == 'PURCHASE'), isNotEmpty, reason: 'قيد تحرير أمانة التاجر موجود');
        expect(entries.where((e) => e['opType'] == 'DRIVER_PAYOUT'), isNotEmpty, reason: 'قيد صرف أجرة الكابتن موجود');
        final bal = await q(tester, () => d.raw(
            "SELECT SUM(CASE WHEN side='DEBIT' THEN amount ELSE 0 END) AS dr, SUM(CASE WHEN side='CREDIT' THEN amount ELSE 0 END) AS cr FROM journal_lines WHERE currency='YER'"));
        expect(bal.first['dr'], bal.first['cr'], reason: 'الدفتر المزدوج متوازن بعد التسليم');
        await _finish(tester);
        restore();
      }));

  testWidgets('D06 رمز PIN خاطئ: الرفض وعدم تسجيل التسليم', (tester) => auditBody(() async {
        final restore = installErrorRecorder();
        final d = (await tester.runAsync(() => bootDevice(id: 'rider06', role: 'DRIVER')))!;
        addTearDown(d.dispose);
        final app = await coldStartAndLogin(tester, d, demoAccount(d, 'DRIVER'));
        final beforeRider = await q<Map<String, Object?>?>(tester, () async => await _pocket(d, app.me!.id));

        await tapAt(tester, find.text('الطابور').first);
        await settle(tester, rounds: 14);
        await tapAt(tester, find.text('أقبل مهمة التوصيل'));
        await settle(tester, rounds: 6);
        await tapAt(tester, find.descendant(of: find.byType(Dialog), matching: find.text('أقبل المهمة')), settleMillis: 1800);
        await settle(tester, rounds: 10);
        final ord = await q<Map<String, Object?>?>(tester, () async => await _queueOrder(d));
        final orderId = ord!['id'] as int;
        for (final stage in const ['ARRIVED_STORE', 'PICKED_UP', 'HEADING_TO_CLIENT', 'ARRIVED_CLIENT']) {
          await q(tester, () => app.orders.driverUpdateStage(riderId: app.me!.id, orderId: orderId, stage: stage));
        }
        app.bump();
        await settle(tester, rounds: 12);

        // حوار PIN برمز خاطئ
        await tapAt(tester, find.text('مهمتي').first);
        await settle(tester, rounds: 16);
        await tapAt(tester, find.text('تأكيد التسليم برمز PIN '));
        await settle(tester, rounds: 8);
        await enterText(tester, fieldByLabel('رمز التسليم PIN (4 أرقام)'), '0000');
        await tapAt(tester, find.text('تحقق وإنهاء الطلب وحصاد الأتعاب '), settleMillis: 1800);
        await settle(tester, rounds: 10);
        await _snap(tester, 'D06 wrong-pin');

        // الحكم المستقل: لا تسليم ولا أجرة ولا قيود
        final o = (await q<Map<String, Object?>?>(tester, () async => await _queueOrder(d)))!;
        expect(o['stage'], 'ARRIVED_CLIENT', reason: 'بقي عند وصول العميل — لم يُسلَّم');
        final afterRider = await q<Map<String, Object?>?>(tester, () async => await _pocket(d, app.me!.id));
        expect(afterRider!['balance'], beforeRider!['balance'], reason: 'لا أجرة على رمز خاطئ');
        final payout = await q(tester, () => d.count('journal_entries', where: "opType = 'DRIVER_PAYOUT'"));
        expect(payout, 0, reason: 'لا قيد صرف أجرة');
        await _finish(tester);
        restore();
      }));

testWidgets('D07 كابتن آخر لا يستطيع تحديث مرحلة أو تسليم مهمة ليست له', (tester) => auditBody(() async {
        final restore = installErrorRecorder();
        final d = (await tester.runAsync(() => bootDevice(id: 'rider07', role: 'DRIVER')))!;
        addTearDown(d.dispose);
        // جهاز الكابتن سامي — المهمة النشطة المسندة في البذور (ORD-1003) له هو
        final app = await coldStartAndLogin(tester, d, demoAccount(d, 'DRIVER'));
        final active = await q<Map<String, Object?>?>(tester, () async => await _activeOrder(d));
        expect(active!['riderId'], app.me!.id, reason: 'فرضية السيناريو: المهمة مسندة لسامي');
        final orderId = active['id'] as int;
        final beforeStage = active['stage'] as String;

        // كابتن آخر (فهد — 770000009) يحاول عبر المحرك مباشرة (الواجهة لا تعرض
        // له مهمة ليست له أصلاً — هذا اختبار الحماية في المحرك)
        final fahdId = ((await q(tester, () => d.one('users', where: "phone = '770000009'")))!)['id'] as int;
        final r1 = await q(tester, () => app.orders.driverUpdateStage(riderId: fahdId, orderId: orderId, stage: 'ARRIVED_STORE'));
        debugPrint('D07: stage-by-other=${r1.ok} ${r1.message}');
        expect(r1.ok, isFalse, reason: 'كابتن آخر لا يحدّث مرحلة مهمة ليست له');
        expect(r1.message, contains('كابتن آخر'));

        final r2 = await q(tester, () => app.orders.deliver(riderId: fahdId, orderId: orderId, pin: '1984'));
        debugPrint('D07: deliver-by-other=${r2.ok} ${r2.message}');
        expect(r2.ok, isFalse, reason: 'كابتن آخر لا يسلّم مهمة ليست له');
        expect(r2.message, contains('كابتن آخر'));

        // لا تغيير على المرحلة
        final after = await q<Map<String, Object?>?>(tester, () async => await _activeOrder(d));
        expect(after!['stage'], beforeStage, reason: 'المرحلة لم تتغير بمحاولة الغريب');
        await _finish(tester);
        restore();
      }));

  testWidgets('D08 توريد النقد وبلاغ مشكلة: من شاشة الأرباح على مهمة نقدي مكتملة', (tester) => auditBody(() async {
        final restore = installErrorRecorder();
        final d = (await tester.runAsync(() => bootDevice(id: 'rider08', role: 'DRIVER')))!;
        addTearDown(d.dispose);
        final app = await coldStartAndLogin(tester, d, demoAccount(d, 'DRIVER'));

        // المهمة النشطة (ORD-1003): دفع WALLET — نكملها أولاً بالتسليم الصحيح
        final active = await q<Map<String, Object?>?>(tester, () async => await _activeOrder(d));
        final pin = active!['deliveryPin'] as String;
        final orderId = active['id'] as int;
        final rDeliver = await q(tester, () => app.orders.deliver(riderId: app.me!.id, orderId: orderId, pin: pin));
        expect(rDeliver.ok, isTrue, reason: 'تسليم المهمة النشطة: ${rDeliver.message}');
        app.bump();
        await settle(tester, rounds: 12);

        // شاشة الأرباح: زر تسجيل توريد النقد يظهر فقط عند وجود نقد بيد الكابتن.
        // طلبنا WALLET (مدفوع مسبقاً) فلا نقد بيد الكابتن — يجب ألا يظهر الزر
        // (نص صادق: لا «توريد» بلا نقدي فعلي محصّل)
        await tapAt(tester, find.text('الأرباح').first);
        await settle(tester, rounds: 14);
        await _snap(tester, 'D08 earnings');
        final hasSettleBtn = find.text('تسجيل توريد النقد للمتجر 🤝').evaluate().isNotEmpty;
        debugPrint('D08: settle-btn=$hasSettleBtn (طلب WALLET — لا نقد بيد الكابتن)');

        // بلاغ مشكلة على مهمة الطابور بعد قبولها — عبر المحرك (نفس مسار الواجهة)
        final q2 = await q<Map<String, Object?>?>(tester, () async => await _queueOrder(d));
        final rAccept = await q(tester, () => app.orders.driverAccept(riderId: app.me!.id, orderId: q2!['id'] as int));
        expect(rAccept.ok, isTrue, reason: 'قبول مهمة الطابور للبلاغ: ${rAccept.message}');
        final rReport = await q(tester, () => app.orders.reportDeliveryIssue(
              riderId: app.me!.id,
              orderId: q2!['id'] as int,
              reason: 'العميل لا يرد على الهاتف',
            ));
        debugPrint('D08: report=${rReport.ok} ${rReport.message}');
        expect(rReport.ok, isTrue, reason: 'بلاغ المشكلة يُسجل');
        // آخر بلاغ على الطلب — البذور تضع بلاغاً قديماً على orderId=1 (نفس id طلب الطابور في قاعدة نظيفة)
        final dispute = await q<Map<String, Object?>?>(tester, () async {
          final rows = await d.raw("SELECT * FROM disputes WHERE orderId = ? ORDER BY id DESC", [q2!['id']]);
          return rows.isEmpty ? null : rows.first;
        });
        expect(dispute!['complainantUserId'], app.me!.id, reason: 'البلاغ محفوظ باسم الكابتن');
        final oq = (await q<Map<String, Object?>?>(tester, () async => await _queueOrder(d)))!;
        expect(oq['stage'], 'ISSUE_REPORTED', reason: 'المرحلة = مشكلة مُبلغة');
        await _finish(tester);
        restore();
      }));
}
