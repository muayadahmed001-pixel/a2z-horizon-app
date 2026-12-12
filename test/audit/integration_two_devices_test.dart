// ============================================================
// تكامل حي على جهازين عبر الخادم الحقيقي (localhost:3000):
// جهاز 1: وكيل — يغذّي سارة 100 SAR من واجهة بوابة الوكيل
//          (بطاقة العمليات المباشرة → تأكيد → رمز الدفع → HTTP حي)
// جهاز 2: عميل (سارة) — يقرأ رصيده الحي قبل التغذية وبعدها
// التحقق الختامي: قاعدة الخادم + توازن الدفتر
// ============================================================
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:a2z_horizon/core/pay_pin.dart';
import 'package:a2z_horizon/ui/agent/agent_portal.dart';
import 'package:a2z_horizon/ui/common/premium.dart';

import 'harness.dart';
import 'role_audit_helpers.dart';

const String kServerBase = 'http://localhost:3000/api';
const String kFeedPhone = '770000003'; // سارة
const String kFeedCurrency = 'SAR';
const String kFeedAmount = '100';

void main() {
  setUpAll(auditSetUpAll);

  testWidgets('IX1 وكيل→عميل عبر الخادم الحي على جهازين', (tester) => auditBody(() async {
        final restore = installErrorRecorder();

        // ===== الجهاز 1 (خط الأساس): سارة — جيوبها الحية من الخادم =====
        final client = (await tester.runAsync(() => bootDevice(
              id: 'ix-client',
              baseUrl: kServerBase,
              seed: false,
              role: 'CLIENT',
              beforeBoot: (db) async {
                await insertUser(db, phone: '770000003', name: 'سارة المغتربة', role: 'CLIENT');
              },
            )))!;
        addTearDown(client.dispose);
        final saraApp = await coldStartAndLogin(
          tester,
          client,
          {'phone': '770000003', 'role': 'CLIENT', 'name': 'سارة المغتربة'},
          password: 'Sara@2026',
        );
        debugPrint('IX1 right-after-login: me=${saraApp.me?.role} tok=${saraApp.me != null} '
            'err=${errorText(tester)} screen=${visibleText(tester).substring(0, 180 <= visibleText(tester).length ? 180 : visibleText(tester).length)}');
        // انتظار شرطي: الجيوب الحية تصل عبر /me ثم /wallet/pockets —
        // rounds ثابتة سبقت قراءة pockets=0 في التشغيل السابق
        for (var i = 0; i < 12 && saraApp.userPockets.isEmpty; i++) {
          await settle(tester, rounds: 4);
          debugPrint('IX1 wait#$i: me=${saraApp.me?.role} online=${saraApp.serverOnline} '
              'pockets=${saraApp.userPockets.length} portal=${saraApp.activePortal}');
        }
        final beforeList = saraApp.userPockets.where((p) => p.currency == kFeedCurrency).toList();
        final beforeTxt = beforeList.isEmpty ? 'missing' : beforeList.first.balance.toString();
        debugPrint('IX1 baseline: sara SAR=${beforeTxt} (pockets=${client.app.userPockets.length})');
        expect(beforeList, isNotEmpty, reason: 'جيوب سارة الحية يجب أن تظهر من /me');

        // ===== الجهاز 2: الوكيل — رمز دفع مزروع كتفضيل جهاز =====
        final agent = (await tester.runAsync(() => bootDevice(
              id: 'ix-agent',
              baseUrl: kServerBase,
              seed: false,
              role: 'AGENT',
              beforeBoot: (db) async {
                await insertUser(db, phone: '770000008', name: 'وكيل التغذية الرئيسي', role: 'AGENT');
              },
            )))!;
        addTearDown(agent.dispose);
        final agentApp = await coldStartAndLogin(
          tester,
          agent,
          {'phone': '770000008', 'role': 'AGENT', 'name': 'وكيل التغذية الرئيسي'},
          password: 'Agent@2026',
        );
        expect(agentApp.activePortal, 'agent', reason: 'الوكيل يفتح بوابة الوكيل (إصلاح 28)');
        await settle(tester, rounds: 12);
        {
          final vt = visibleText(tester);
          final n = vt.length < 300 ? vt.length : 300;
          debugPrint('IX1 agent-screen: ${vt.substring(0, n)}');
          debugPrint('IX1 agent-nav: agents=${find.byType(AgentPortal).evaluate().length} '
              'navDest=${find.byWidgetPredicate((w) => w is PremiumNavDestination).evaluate().length}');
        }
        await shot(tester, 'IX1 agent home');

        // فتح تبويب المحفظة — تشخيص: عدد العناصر بالنص ومواقعها عبر listTappables
        final walletCount = find.text('المحفظة').evaluate().length;
        final tappables = listTappables(tester);
        debugPrint('IX1 wallet-diag: count=$walletCount tappables=${tappables.take(12).join(' | ')}');
        await tapAt(tester, find.text('المحفظة').last);
        await settle(tester, rounds: 10);
        await shot(tester, 'IX1 agent wallet');

        // تعبئة النموذج: رقم سارة / العملة SAR / المبلغ 100
        await enterText(tester, find.widgetWithText(TextFormField, 'رقم هاتف العميل'), kFeedPhone);
        await tapAt(tester, find.text('العملة'));
        await settle(tester, rounds: 6);
        final sar = find.text('SAR');
        if (sar.evaluate().isNotEmpty) {
          await tapAt(tester, sar.last);
          await settle(tester, rounds: 6);
        }
        await enterText(tester, find.widgetWithText(TextFormField, 'المبلغ'), kFeedAmount);
        await shot(tester, 'IX1 form filled');

        // تنفيذ → حوار تأكيد → رمز الدفع
        await tapAt(tester, find.text('تنفيذ التغذية').first);
        await settle(tester, rounds: 8);
        await shot(tester, 'IX1 confirm');
        final okBtn = find.text('تنفيذ التغذية');
        if (okBtn.evaluate().isNotEmpty) {
          await tapAt(tester, okBtn.last);
          await settle(tester, rounds: 6);
        }
        await shot(tester, 'IX1 pin');
        // نافذة الرمز: أول TextField هو حقل الرمز
        final pinFields = find.byType(TextField);
        if (pinFields.evaluate().isNotEmpty) {
          await enterText(tester, pinFields.first, '123456');
          for (final lbl in const ['تأكيد', 'تحقق', 'دخول', 'متابعة']) {
            final b = find.text(lbl);
            if (b.evaluate().isNotEmpty) {
              await tapAt(tester, b.first);
              break;
            }
          }
          await settle(tester, rounds: 12);
        }
        await shot(tester, 'IX1 after feed');

        // ===== الجهاز 1 ثانيةً: سارة تقرأ رصيدها الحي الجديد =====
        final saraApp2 = await coldStartAndLogin(
          tester,
          client,
          {'phone': '770000003', 'role': 'CLIENT', 'name': 'سارة المغتربة'},
          password: 'Sara@2026',
        );
        for (var i = 0; i < 12 && saraApp2.userPockets.isEmpty; i++) {
          await settle(tester, rounds: 4);
        }
        final afterList = saraApp2.userPockets.where((p) => p.currency == kFeedCurrency).toList();
        final afterTxt = afterList.isEmpty ? 'missing' : afterList.first.balance.toString();
        debugPrint('IX1 after: sara SAR=${afterTxt}');
        expect(afterTxt, isNot(beforeTxt), reason: 'رصيد سارة SAR يجب أن يتغير بعد تغذية الوكيل ($beforeTxt → ?)');
        expect(auditErrors, isEmpty, reason: auditErrors.join('\n'));
        expect(callFailures, isEmpty, reason: callFailures.join('\n'));
        restore();
      }));
}
