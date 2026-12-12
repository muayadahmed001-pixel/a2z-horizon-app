// ============================================================
// تدقيق دور مدير النظام والوكيل على خادم حي (next dev + SQLite
// على localhost:3000) — الجهاز يبدأ ببذرة التطبيق محلياً ثم يسجّل
// الدخول عبر الخادم الحقيقي (كلمات مرور الخادم من scripts/seed.ts)،
// والتحققات المالية تقرأ قاعدة الخادم مباشرة.
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:a2z_horizon/ui/admin/admin_portal.dart';
import 'package:a2z_horizon/ui/agent/agent_portal.dart';
import 'package:a2z_horizon/ui/common/premium.dart';

import 'harness.dart';
import 'role_audit_helpers.dart';

const String kServerBase = 'http://localhost:3000/api';
// كلمات مرور بذرة الخادم (scripts/seed.ts) — ليست بذرة التطبيق
const Map<String, String> kServerPasswords = {
  '0000': 'Admin@2026',
  '770000001': 'Ziad@2026',
  '770000003': 'Sara@2026',
  '770000008': 'Agent@2026',
};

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

  testWidgets('AD1 أدمن حي: الدخول عبر الخادم ولوحة القيادة', (tester) => auditBody(() async {
        final restore = installErrorRecorder();
        final d = (await tester.runAsync(() => bootDevice(id: 'admin01', role: 'ADMIN', baseUrl: kServerBase)))!;
        addTearDown(d.dispose);
        // بذرة التطبيق زرعت أدمن 0000 محلياً؛ الدخول الحي عبر كلمة الخادم
        final app = await coldStartAndLogin(
          tester,
          d,
          {'phone': '0000', 'role': 'ADMIN', 'name': 'مدير النظام'},
          password: kServerPasswords['0000'],
        );
        expect(app.me, isNotNull, reason: 'الدخول الحي عبر الخادم');
        await _snap(tester, 'AD1 overview');
        await _finish(tester);
        restore();
      }));

  testWidgets('AD2 مسح تبويبات الأدمن الخمسة', (tester) => auditBody(() async {
        final restore = installErrorRecorder();
        final d = (await tester.runAsync(() => bootDevice(id: 'admin02', role: 'ADMIN', baseUrl: kServerBase)))!;
        addTearDown(d.dispose);
        await coldStartAndLogin(tester, d, {'phone': '0000', 'role': 'ADMIN'}, password: kServerPasswords['0000']);
        await tapAt(tester, find.text('المصرفية').first);
        await settle(tester, rounds: 12);
        await _snap(tester, 'AD2 banking');
        await tapAt(tester, find.text('الأمانة').first);
        await settle(tester, rounds: 12);
        await _snap(tester, 'AD2 amanah');
        await tapAt(tester, find.text('الطلبات').first);
        await settle(tester, rounds: 12);
        await _snap(tester, 'AD2 orders');
        await tapAt(tester, find.text('الإعدادات').first);
        await settle(tester, rounds: 12);
        await _snap(tester, 'AD2 settings');
        await _finish(tester);
        restore();
      }));

  testWidgets('AG1 وكيل حي: الدخول وبوابة الوكيل', (tester) => auditBody(() async {
        final restore = installErrorRecorder();
        // بذرة التطبيق لا تملك حساب AGENT — جهاز بلا بذور + إدراج وكيل
        // الخادم نفسه (770000008) محلياً لجلسة UI، والدخول الحي عبر الخادم
        final d = (await tester.runAsync(() => bootDevice(
              id: 'agent01',
              baseUrl: kServerBase,
              role: 'AGENT',
              seed: false,
              beforeBoot: (db) async {
                await insertUser(db, phone: '770000008', name: 'وكيل التغذية الرئيسي', role: 'AGENT');
              },
            )))!;
        addTearDown(d.dispose);
        final app = await coldStartAndLogin(
          tester,
          d,
          {'phone': '770000008', 'role': 'AGENT', 'name': 'وكيل التغذية الرئيسي'},
          password: kServerPasswords['770000008'],
        );
        expect(app.me, isNotNull, reason: 'دخول الوكيل عبر الخادم');
        await _snap(tester, 'AG1 home');

        // تشخيص: ما النصوص الموجودة فعلاً + هل بوابة الوكيل وشريطها في الشجرة؟
        final allTexts = find
            .byType(Text)
            .evaluate()
            .map((e) => (e.widget as Text).data ?? '')
            .where((t) => t.trim().isNotEmpty)
            .toList();
        debugPrint('AG1 diag: texts(${allTexts.length})= ${allTexts.take(60).join(' | ')}');
        debugPrint('AG1 diag: agentPortal=${find.byType(AgentPortal).evaluate().length} '
            'navBar=${find.byType(PremiumNavBar).evaluate().length} '
            'tabRequests=${find.text('الطلبات').evaluate().length} '
            'tabWallet=${find.text('المحفظة').evaluate().length}');
        // مسح تبويبات الوكيل — عبر عناصر شريط التنقل نفسه (نص التبويب داخل PremiumNavBar)
        for (final tab in const ['الطلبات', 'المحفظة', 'السجل', 'الإعدادات']) {
          final inNav = find.descendant(of: find.byType(PremiumNavBar), matching: find.text(tab));
          await tapAt(tester, inNav.evaluate().isNotEmpty ? inNav.last : find.text(tab).last);
          await settle(tester, rounds: 10);
          await _snap(tester, 'AG1 $tab');
        }
        await _finish(tester);
        restore();
      }));


}
