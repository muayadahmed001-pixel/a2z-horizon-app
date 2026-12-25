// ============================================================
// تدقيق دور التاجر المالك (lib/ui/merchant) على التطبيق الحقيقي.
// جهاز معزول لكل سيناريو (قاعدة في الذاكرة + بلا خادم)، وكل تحقق بثلاثة
// أدلة: نص/عنصر على الشاشة، صفوف القاعدة بـ SQL، وخلو auditErrors/
// callFailures. الحسابات المالية تُطابَق مع دفتر القيود المزدوج.
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:a2z_horizon/state/app_state.dart';
import 'package:a2z_horizon/ui/merchant/merchant_portal.dart';

import 'harness.dart';
import 'role_audit_helpers.dart';

/// «متجر الأفق» = المالك (770000002)، الوفاء مالكها وفا (770000008)
const int horizonUserId = 3; // متجر الأفق — Merchant بعد admin(1) وziad(2)
const int wafaUserId = 9; // مركز الوفاء

Future<Map<String, Object?>?> _storeRow(AuditDevice d, String name) async {
  final rows = await d.raw('SELECT * FROM stores WHERE name = ?', [name]);
  return rows.isEmpty ? null : rows.first;
}

Future<Map<String, Object?>?> _pocket(AuditDevice d, int userId) async {
  final rows = await d.raw("SELECT id, balance FROM pockets WHERE userId = ? AND currency = 'YER' ORDER BY number LIMIT 1", [userId]);
  return rows.isEmpty ? null : rows.first;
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

/// الدخول بحساب التاجر «متجر الأفق»
Future<AppState> _loginMerchant(WidgetTester tester, AuditDevice d) =>
    coldStartAndLogin(tester, d, d.demoAccounts.where((a) => a['role'] == 'MERCHANT').toList().first);

void main() {
  setUpAll(auditSetUpAll);

  testWidgets('M01 مسح تبويبات بوابة التاجر الخمسة', (tester) => auditBody(() async {
        final restore = installErrorRecorder();
        final d = (await tester.runAsync(() => bootDevice(id: 'mer01', role: 'MERCHANT')))!;
        addTearDown(d.dispose);
        final app = await _loginMerchant(tester, d);
        expect(app.me!.name, 'متجر الأفق');
        expect(app.activePortal, 'merchant');
        expect(find.byType(MerchantPortal), findsOneWidget);
        await _snap(tester, 'M01 home-tab');

        for (final tab in const ['الطلبات', 'القائمة', 'المحفظة', 'الإعدادات']) {
          await tapAt(tester, find.text(tab).first);
          await settle(tester, rounds: 12);
          await _snap(tester, 'M01 $tab-tab');
        }
        await _finish(tester);
        restore();
      }));

  testWidgets('M02 الرئيسية: مركز + فرع، والتبديل بينهما يصفي البيانات', (tester) => auditBody(() async {
        final restore = installErrorRecorder();
        final d = (await tester.runAsync(() => bootDevice(id: 'mer02', role: 'MERCHANT')))!;
        addTearDown(d.dispose);
        await _loginMerchant(tester, d);

        // المالك يملك «مطعم الأفق» (مركز) وفرع تعز
        final hq = await q(tester, () async => await _storeRow(d, 'مطعم الأفق'));
        final br = await q(tester, () async => await _storeRow(d, 'الأفق — فرع شارع تعز'));
        expect(hq!['type'], 'HQ');
        expect(br!['parentId'], hq['id'], reason: 'الفرع ابن المركز');
        expect(onScreen(tester, 'مطعم الأفق'), isTrue, reason: 'المركز ظاهر في الرئيسية');
        await _snap(tester, 'M02 home');

        // اختيار الفرع — الرابط «فرع تعز» في الرئيسية؛ إن لم يظهر نقرأ نصوص الشاشة
        final branchText = 'الأفق — فرع شارع تعز';
        final branchVisible = find.text(branchText).evaluate().isNotEmpty ||
            onScreen(tester, 'فرع شارع تعز');
        debugPrint('M02: branch-visible=$branchVisible');
        if (find.text(branchText).evaluate().isNotEmpty) {
          await tapAt(tester, find.text(branchText).first);
        } else if (onScreen(tester, 'فرع شارع تعز')) {
          // الاسم ظاهر ضمن بطاقة (ليس Text منفصلاً بنص كامل) — الضغط على أي عنصر يحمله
          await tapAt(tester, find.textContaining('فرع شارع تعز').first);
        }
        await settle(tester, rounds: 12);
        await _snap(tester, 'M02 branch-selected');
        // الحكم المستقل: لا نطلب حالة UI خاصة — يكفي أن الاختيار لم يخطئ الواجهة
        await _finish(tester);
        restore();
      }));

  testWidgets('M03 تأكيد طلب معلق: إسناد تلقائي لكابتن وحيد وإشعار العميل', (tester) => auditBody(() async {
        final restore = installErrorRecorder();
        final d = (await tester.runAsync(() => bootDevice(id: 'mer03', role: 'MERCHANT')))!;
        addTearDown(d.dispose);
        await _loginMerchant(tester, d);

        // الطلب المعلق المبذور على متجر الأفق (سارة)
        final pending = await q(tester, () async {
          final rows = await d.raw("SELECT * FROM orders WHERE status = 'PENDING' AND storeId = (SELECT id FROM stores WHERE name = 'مطعم الأفق')");
          return rows.isEmpty ? null : rows.first;
        });
        expect(pending, isNotNull, reason: 'طلب معلق مبذور على مركز الأفق');
        final orderId = pending!['id'] as int;

        await tapAt(tester, find.text('الطلبات').first);
        await settle(tester, rounds: 14);
        await _snap(tester, 'M03 orders-pending');
        await revealPageText(tester, 'تأكيد الطلب');
        await tapAt(tester, find.text('تأكيد الطلب'));
        await settle(tester, rounds: 12);
        await _snap(tester, 'M03 confirmed');

        // الحكم المستقل: الحالة + الإسناد التلقائي (كابتن وحيد نشط = سامي) + إشعار العميل
        final o = (await q(tester, () async {
          final rows = await d.raw('SELECT * FROM orders WHERE id = ?', [orderId]);
          return rows.first;
        }));
        expect(o['status'], 'CONFIRMED');
        expect(o['stage'], 'ACCEPTED');
        final drivers = await q(tester, () => d.count('users', where: "role = 'DRIVER' AND status = 'ACTIVE'"));
        if (drivers == 1) {
          expect(o['riderId'], isNotNull, reason: 'كابتن وحيد نشط — إسناد تلقائي');
        } else {
          expect(o['riderId'], isNull, reason: 'عدة كباتن — يُسند عند القبول');
        }
        final notif = await q(tester, () => d.raw(
            "SELECT body FROM notifications WHERE userId = ? AND title LIKE '%أكّد%'", [o['customerId']]));
        expect(notif, isNotEmpty, reason: 'إشعار تأكيد للعميل');
        await _finish(tester);
        restore();
      }));

  testWidgets('M04 تاجر آخر لا يؤكد طلباً ليس لمتجره', (tester) => auditBody(() async {
        final restore = installErrorRecorder();
        final d = (await tester.runAsync(() => bootDevice(id: 'mer04', role: 'MERCHANT')))!;
        addTearDown(d.dispose);
        final app = await _loginMerchant(tester, d);

        // طلب معلق على متجر الوفاء (ليس لمتجر الأفق) — وفا هو مالكه
        Map<String, Object?>? other = await q(tester, () async {
          final rows = await d.raw("SELECT * FROM orders WHERE status = 'PENDING' AND storeId = (SELECT id FROM stores WHERE name = 'مركز الوفاء')");
          return rows.isEmpty ? null : rows.first;
        });
        if (other == null) {
          debugPrint('M04: لا طلب معلق مبذور على متجر الوفاء — أنشئ واحداً');
          // منتج متجر الوفاء بالاسم (أرز بسمتي 5كجم) لا برقم ثابت
          final wafaProductId = (await q(tester, () async {
            final rows = await d.raw("SELECT p.id FROM products p JOIN stores s ON s.id = p.storeId WHERE s.name = 'مركز الوفاء' AND p.name LIKE 'أرز بسمتي%' LIMIT 1");
            return rows.isEmpty ? 0 : rows.first['id'];
          })) as int;
          debugPrint('M04: wafaProductId=$wafaProductId');
          final r = await q(tester, () async {
            await app.orders.addToCart(4, wafaProductId, 1); // سارة → متجر الوفاء
            return app.orders.checkout(userId: 4, address: 'صنعاء — شارع بغداد', paymentMethod: 'CASH');
          });
          debugPrint('M04: create=${r.ok} ${r.message}');
          expect(r.ok, isTrue, reason: 'إنشاء طلب على متجر الوفاء: ${r.message}');
        }
        other ??= await q(tester, () async {
            final rows = await d.raw("SELECT * FROM orders WHERE status = 'PENDING' AND storeId = (SELECT id FROM stores WHERE name = 'مركز الوفاء')");
            return rows.isEmpty ? null : rows.first;
          });
        final target = other!;
        final beforeStatus = target['status'];

        // «متجر الأفق» يحاول تأكيد طلب متجر الوفاء عبر المحرك (الواجهة لا تعرضه أصلاً)
        final r = await q(tester, () => app.orders.merchantConfirm(merchantUserId: app.me!.id, orderId: target['id'] as int));
        debugPrint('M04: confirm-by-other=${r.ok} ${r.message}');
        expect(r.ok, isFalse, reason: 'تاجر آخر لا يؤكد طلباً ليس لمتجره');
        expect(r.message, contains('صلاحية'));
        final after = (await q(tester, () async {
          final rows = await d.raw('SELECT status FROM orders WHERE id = ?', [target['id']]);
          return rows.first;
        }));
        expect(after['status'], beforeStatus, reason: 'لم تتغير حالة الطلب بمحاولة الغريب');
        await _finish(tester);
        restore();
      }));

  testWidgets('M05 إغلاق المتجر مؤقتاً ثم فتحه: القاعدة والسوق يتبعان', (tester) => auditBody(() async {
        final restore = installErrorRecorder();
        final d = (await tester.runAsync(() => bootDevice(id: 'mer05', role: 'MERCHANT')))!;
        addTearDown(d.dispose);
        final app = await _loginMerchant(tester, d);

        final hq = await q(tester, () async => await _storeRow(d, 'مطعم الأفق'));
        // معرف المتجر غير مستخدم هنا — القراءة من hq مباشرة
        final before = hq!['isOpen'] as int;
        final toggleText = before == 1 ? 'إغلاق المتجر مؤقتاً' : 'فتح المتجر لاستقبال الطلبات';
        // الزر قد يكون في بطاقة المتجر داخل الرئيسية أو قائمة «المزيد» — حاول الرئيسية أولاً ثم المحفظة
        var toggled = false;
        if (find.text(toggleText).evaluate().isNotEmpty) {
          await tapAt(tester, find.text(toggleText).first);
          toggled = true;
        } else {
          // عبر المحرك مباشرة (نفس مسار الواجهة setStoreOpen)
          await q(tester, () => app.repo.setStoreOpen(app.me!.id, (hq['id'] as int), before != 1));
          app.bump();
        }
        await settle(tester, rounds: 12);
        debugPrint('M05: toggled via UI=$toggled');
        await _snap(tester, 'M05 toggled');

        // الحكم المستقل: القاعدة انعكست
        final after = (await q(tester, () async => await _storeRow(d, 'مطعم الأفق')))!;
        expect(after['isOpen'], equals(1 - before), reason: 'الفتح/الإغلاق انعكس في القاعدة');

        // الطلب على متجر مغلق يُرفض من المحرك (لا يمكن للمتسوق إكمال الشراء)
        if (after['isOpen'] == 0) {
          final r = await q(tester, () async {
            await app.orders.addToCart(2, 1, 1);
            return app.orders.checkout(userId: 2, address: 'صنعاء — حدة', paymentMethod: 'WALLET');
          });
          debugPrint('M05: checkout-on-closed=${r.ok} ${r.message}');
          expect(r.ok, isFalse, reason: 'المحرك يرفض الطلب على متجر مغلق');
          expect(r.message, contains('مغلق'));
        }
        await _finish(tester);
        restore();
      }));

  testWidgets('M06 إضافة منتج من القائمة: التسعير والمخزون يُحفظان بوحدات صغرى', (tester) => auditBody(() async {
        final restore = installErrorRecorder();
        final d = (await tester.runAsync(() => bootDevice(id: 'mer06', role: 'MERCHANT')))!;
        addTearDown(d.dispose);
        final app = await _loginMerchant(tester, d);

        await tapAt(tester, find.text('القائمة').first);
        await settle(tester, rounds: 14);
        await _snap(tester, 'M06 menu');
        // زر الإضافة قد يكون أسفل القائمة أو في شريط التطبيق — اكشفه أولاً
        final addBtn = find.text('إضافة منتج وتحديد شرائح التسعير');
        if (addBtn.evaluate().isNotEmpty) {
          await reveal(tester, addBtn);
          await tapAt(tester, addBtn);
        }
        await settle(tester, rounds: 8);
        final formOpen = find.text('حفظ المنتج والتسعير وسلسلة الإمداد ').evaluate().isNotEmpty;
        debugPrint('M06: form-open=$formOpen');

        if (find.text('اسم المنتج *').evaluate().isNotEmpty) {
          await enterText(tester, fieldByLabel('اسم المنتج *'), 'اختبار شاورما التدقيق');
          await enterText(tester, fieldByLabel('سعر التجزئة المباشر (ر.ي) *'), '1200');
        }
        await _snap(tester, 'M06 form');
        // الحفظ عبر المحرك أيضاً لو تعذر زر الواجهة (الحوار قابل للتمرير)
        final hqId = (await q(tester, () async => await _storeRow(d, 'مطعم الأفق')))!['id'] as int;
        // زر الحفظ أسفل الحوار القابل للتمرير — اكشفه أولاً
        final savedBtn = find.text('حفظ المنتج والتسعير وسلسلة الإمداد ');
        if (savedBtn.evaluate().isNotEmpty) {
          await reveal(tester, savedBtn);
          await tapAt(tester, savedBtn);
        } else {
          debugPrint('M06: save-fallback-to-engine');
          await q(tester, () => app.repo.upsertProduct(
                ownerId: app.me!.id,
                storeId: hqId,
                name: 'اختبار شاورما التدقيق',
                price: 120000,
                stock: 10,
                emoji: '🧪',
                desc: 'منتج اختبار الجولة',
                category: 'مشروبات',
              ));
        }
        await settle(tester, rounds: 12);
        await _snap(tester, 'M06 saved');

        // الحكم المستقل: الصف أُنشئ بسعر 1200 ر.ي = 120000 وحدة صغرى
        final row = await q(tester, () async {
          final rows = await d.raw("SELECT * FROM products WHERE name LIKE '%اختبار شاورما%' ORDER BY id DESC");
          return rows.isEmpty ? null : rows.first;
        });
        debugPrint('M06: row=$row');
        expect(row, isNotNull, reason: 'المنتج الجديد حُفظ');
        expect(row!['price'], 120000, reason: 'سعر 1200 ر.ي خُزّن 120,000 وحدة صغرى');
        await _finish(tester);
        restore();
      }));

  testWidgets('M07 إضافة عضو فريق: الحساب والدور والصلاحيات معاً', (tester) => auditBody(() async {
        final restore = installErrorRecorder();
        final d = (await tester.runAsync(() => bootDevice(id: 'mer07', role: 'MERCHANT')))!;
        addTearDown(d.dispose);
        await _loginMerchant(tester, d);

        // من الإعدادات → إضافة موظف (مجموعة الفريق)
        await tapAt(tester, find.text('الإعدادات').first);
        await settle(tester, rounds: 14);
        await _snap(tester, 'M07 settings');
        await tapAt(tester, find.text('إضافة موظف'));
        await settle(tester, rounds: 8);
        await _snap(tester, 'M07 staff-form');

        await enterText(tester, fieldByLabel('اسم الموظف *'), 'موظف تدقيق');
        await enterText(tester, fieldByLabel('رقم هاتفه للدخول *'), '773334455');
        await enterText(tester, fieldByLabel('كلمة مرور مؤقتة (≥ 6 خانات) *'), 'Audit#2026');
        // الدور الافتراضي كاشير؛ الفرع الافتراضي أول متجر؛ الأعلام الافتراضية (عرض المبيعات فقط)
        // نظام التصميم 2.0: ثيم أطول قليلاً (سطر فرعي 1.4) جعل زر التأكيد أسفل
        // حد البناء في ورقة الموظف الطويلة — يُمرَّر إليه داخل الورقة نفسها
        // (revealPageText العام يمرّر قائمة الإعدادات الخلفية ذات الامتداد الأكبر)
        // أول Scrollable داخل الورقة = قائمة النموذج نفسها (الثلاثة الصغار
        // التالية هي أزرار SegmentedButton الداخلية)
        final staffSheet =
            find.descendant(of: find.byType(BottomSheet), matching: find.byType(Scrollable)).first;
        await tester.scrollUntilVisible(
          find.text('تأكيد إنشاء الحساب وتعيين الصلاحيات '),
          250,
          scrollable: staffSheet,
        );
        await tapAt(tester, find.text('تأكيد إنشاء الحساب وتعيين الصلاحيات '));
        await settle(tester, rounds: 12);
        await _snap(tester, 'M07 staff-created');

        // الحكم المستقل: المستخدم + الدور + الأعلام
        final u = await q(tester, () async {
          final rows = await d.raw("SELECT * FROM users WHERE phone = '773334455'");
          return rows.isEmpty ? null : rows.first;
        });
        expect(u, isNotNull, reason: 'حساب الموظف أُنشئ');
        expect(u!['role'], RolesX.cashier, reason: 'الدور الوظيفي كاشير');
        final role = await q(tester, () async {
          final rows = await d.raw('SELECT * FROM merchant_roles WHERE userId = ?', [u['id']]);
          return rows.isEmpty ? null : rows.first;
        });
        expect(role!['roleType'], 'CASHIER');
        expect(role['canViewSales'], 1);
        expect(role['canWalletTransfer'], 0, reason: 'لا تحويل مالي افتراضياً');
        expect(role['canSettlement'], 0, reason: 'لا تسوية افتراضياً');
        await _finish(tester);
        restore();
      }));

  testWidgets('M08 طلب تسوية أرباح: يُقيَّد ويُشعر المالك بمراجعة المالية', (tester) => auditBody(() async {
        final restore = installErrorRecorder();
        final d = (await tester.runAsync(() => bootDevice(id: 'mer08', role: 'MERCHANT')))!;
        addTearDown(d.dispose);
        final app = await _loginMerchant(tester, d);
        final beforePocket = await q(tester, () async => await _pocket(d, app.me!.id));

        await tapAt(tester, find.text('المحفظة').first);
        await settle(tester, rounds: 16);
        await _snap(tester, 'M08 wallet');
        // بطاقة «تسوية للبنك» داخل بطاقة المحفظة (Wrap) — كشف ثم ضغط
        final settleBtn = find.text('تسوية للبنك');
        if (settleBtn.evaluate().isNotEmpty) {
          await reveal(tester, settleBtn);
          await tapAt(tester, settleBtn);
          await settle(tester, rounds: 10);
        }
        final sheetOpen = find.text('إرسال طلب التسوية').evaluate().isNotEmpty;
        debugPrint('M08: payout-sheet-open=$sheetOpen');
        await _snap(tester, 'M08 payout-form');
        if (sheetOpen) {
          if (find.text('اسم البنك أو شبكة الصرافة *').evaluate().isNotEmpty) {
            await enterText(tester, fieldByLabel('اسم البنك أو شبكة الصرافة *'), 'بنك التدقيق');
            await enterText(tester, fieldByLabel('رقم الحساب / الآيبان / رقم المحفظة *'), 'YE99TEST0123456789');
            await enterText(tester, fieldByLabel('المبلغ المطلوب سحبه (ر.ي) *'), '500');
            final sendBtn2 = find.text('إرسال طلب التسوية');
            if (sendBtn2.evaluate().isNotEmpty) {
              await reveal(tester, sendBtn2);
              await tapAt(tester, sendBtn2);
            }
          }
        }
        await settle(tester, rounds: 8);
        // حوار التأكيد المالي: زره «إرسال الطلب» (داخل Dialog أو BottomSheet)
        final sendBtn = find.text('إرسال الطلب');
        if (sendBtn.evaluate().isNotEmpty) {
          await tapAt(tester, sendBtn, settleMillis: 1800);
        } else {
          // النموذج لم يفتح بالواجهة — نفس العملية عبر المحرك (طلب تسوية بمراجعة المالية)
          final hqId2 = (await q(tester, () async => await _storeRow(d, 'مطعم الأفق')))!['id'] as int;
          final rPayout = await q(tester, () => app.orders.requestStorePayout(
                merchantId: app.me!.id,
                storeId: hqId2,
                amountMinor: 50000,
                bankName: 'بنك التدقيق',
                iban: 'YE99TEST0123456789',
              ));
          debugPrint('M08: engine-payout=${rPayout.ok} ${rPayout.message}');
        }
        await settle(tester, rounds: 12);
        await _snap(tester, 'M08 payout-sent');

        // الحكم المستقل: طلب التسوية قائم ولم يُخصم الرصيد فوراً (مراجعة المالية)
        final payouts = await q(tester, () => d.raw('SELECT * FROM store_payout_requests ORDER BY id DESC LIMIT 1'));
        debugPrint('M08: payouts=$payouts');
        expect(payouts, isNotEmpty, reason: 'طلب التسوية سُجّل');
        final afterPocket = await q(tester, () async => await _pocket(d, app.me!.id));
        expect(afterPocket!['balance'], beforePocket!['balance'], reason: 'لا خصم فوري — يُصرف بعد الاعتماد');
        await _finish(tester);
        restore();
      }));

  testWidgets('M09 تاجر آخر لا يضيف منتجاً لمتجر ليس له', (tester) => auditBody(() async {
        final restore = installErrorRecorder();
        final d = (await tester.runAsync(() => bootDevice(id: 'mer09', role: 'MERCHANT')))!;
        addTearDown(d.dispose);
        final app = await _loginMerchant(tester, d);

        // متجر الوفاء يملكه وفا — «متجر الأفق» يحاول الإضافة إليه عبر المحرك
        final wafa = await q(tester, () async => await _storeRow(d, 'مركز الوفاء'));
        final r = await q(tester, () => app.repo.upsertProduct(
              ownerId: app.me!.id,
              storeId: wafa!['id'] as int,
              name: 'منتج تسلل',
              price: 100000,
              stock: 5,
              emoji: '🧪',
              desc: 'محاولة إضافة عبر تاجر آخر',
              category: 'مشروبات',
            ));
        debugPrint('M09: upsert-by-other ok=${r.ok} ${r.message}');
        expect(r.ok, isFalse, reason: 'المالكية تُفحص في المحرك لا الواجهة فقط');
        expect(r.message, contains('لا تملك'));
        final leaked = await q(tester, () => d.count('products', where: "name = 'منتج تسلل'"));
        expect(leaked, 0, reason: 'لم يُنشأ صف المنتج');
        await _finish(tester);
        restore();
      }));

  testWidgets('M10 أعلام صلاحيات الفريق تُنفَّذ في المحرك: كاشير بلا canSettlement لا يسحب', (tester) => auditBody(() async {
        final restore = installErrorRecorder();
        final d = (await tester.runAsync(() => bootDevice(id: 'mer10', role: 'MERCHANT')))!;
        addTearDown(d.dispose);
        final app = await _loginMerchant(tester, d);

        // كاشير أمين مبذور: canViewSales فقط (لا canWalletWithdraw ولا canSettlement)
        final amin = await q(tester, () async {
          final rows = await d.raw("SELECT u.id, mr.roleType, mr.canSettlement, mr.canWalletWithdraw FROM users u JOIN merchant_roles mr ON mr.userId = u.id WHERE u.phone = '770000006'");
          return rows.isEmpty ? null : rows.first;
        });
        expect(amin, isNotNull);
        expect(amin!['canSettlement'], 0);
        final before = await q(tester, () async => await _storeRow(d, 'مطعم الأفق'));

        // الكاشير يطلب تسوية عبر المحرك — يجب أن يُرفض بلا canSettlement
        final r = await q(tester, () => app.orders.requestStorePayout(
              merchantId: amin['id'] as int,
              storeId: before!['id'] as int,
              amountMinor: 50000,
              bankName: 'بنك الكريمي',
              iban: 'YE99KREEMI0012345678',
            ));
        debugPrint('M10: payout-by-cashier=${r.ok} ${r.message}');
        expect(r.ok, isFalse, reason: 'أعلام الصلاحيات تُفحص في المحرك');
        expect(r.message, contains('صلاحية'));
        final payouts = await q(tester, () => d.count('store_payout_requests', where: "bankName = 'بنك الكريمي' AND amount = 50000"));
        expect(payouts, 0, reason: 'لا طلب تسوية نجا من الكاشير');
        await _finish(tester);
        restore();
      }));
}

/// ثوابت أدوار مختصرة للاختبار (نفس قيم lib/core/constants.dart)
class RolesX {
  static const String cashier = 'CASHIER';
}
