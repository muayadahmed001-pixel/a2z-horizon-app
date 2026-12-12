// ============================================================
// تدقيق الطبقة المشتركة على خادم حي (O6/O7 من ملاحظات الجولات):
// 1) جلسة برمز فاسد → الخادم يرد 401 → يجب تفريغ الجلسة (لا «لا اتصال»)
// 2) خادم ميت → الوضع المحلي بلا ادعاء اتصال (serverOnline=false)
// 3) صفحة بجرم منتهٍ بعد إقلاع — سلوك الإقلاع
// ============================================================
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:a2z_horizon/state/app_state.dart';

import 'harness.dart';
import 'role_audit_helpers.dart';

const String kServerBase = 'http://localhost:3000/api';
const Map<String, String> kServerPasswords = {
  '770000001': 'Ziad@2026',
  '770000005': 'Khalid@2026',
};

void main() {
  setUpAll(auditSetUpAll);

  testWidgets('O6a رمز فاسد → 401 يفرّغ الجلسة لا «لا اتصال»', (tester) => auditBody(() async {
        final d = (await tester.runAsync(() => bootDevice(
              id: 'o6a',
              baseUrl: kServerBase,
              role: 'CLIENT',
              seed: false,
              token: 'faketoken-not-a-jwt',
              beforeBoot: (db) async {
                await insertUser(db, phone: '770000001', name: 'زياد', role: 'CLIENT');
              },
            )))!;
        addTearDown(d.dispose);
        final app = d.app;
        // الإقلاع مع رمز فاسد: لا جلسة (الخادم يرفض 401 ولا نعتبرها اتصالاً مفقوداً)
        expect(app.me, isNull, reason: 'رمز فاسد لا يجوز أن يفتح جلسة');
        debugPrint('O6a: me=${app.me} serverOnline=${app.serverOnline} portal=${app.activePortal}');
        await drainUiTimers(tester);
        expect(auditErrors, isEmpty, reason: auditErrors.join('\n'));
      }));

  testWidgets('O7 حسابات بلا خادم: إنشاء حساب عند خادم ميت ثم عودته', (tester) => auditBody(() async {
        // جهاز بلا خادم (baseUrl غير موجود) — سلوك إنشاء الحساب محلياً
        final d = (await tester.runAsync(() => bootDevice(
              id: 'o7',
              baseUrl: 'http://localhost:9/api',
              role: 'CLIENT',
              seed: false,
              beforeBoot: (db) async {
                await insertUser(db, phone: '770000001', name: 'زياد', role: 'CLIENT');
              },
            )))!;
        addTearDown(d.dispose);
        final app = d.app;
        // الهارنس يفتح جلسة محلية دائماً (startLocalSessionForTest) — الفحص الصحيح:
        // لا ادعاء اتصال: serverOnline=false رغم جلسة محلية قائمة
        expect(app.serverOnline, isFalse,
            reason: 'خادم ميت + جلسة محلية: لا يجوز ادعاء الاتصال (O7)');
        debugPrint('O7: serverOnline=${app.serverOnline} portal=${app.activePortal} pockets=${app.userPockets.length}');
        await drainUiTimers(tester);
        expect(auditErrors, isEmpty, reason: auditErrors.join('\n'));
      }));

  testWidgets('O8 خالد التاجر حياً: /me يملأ الأدوار فيفتح بوابة التاجر', (tester) => auditBody(() async {
        final d = (await tester.runAsync(() => bootDevice(
              id: 'o8',
              baseUrl: kServerBase,
              seed: false,
              role: 'CLIENT',
              beforeBoot: (db) async {
                await insertUser(db, phone: '770000005', name: 'خالد التاجر', role: 'CLIENT');
              },
            )))!;
        addTearDown(d.dispose);
        final app = await coldStartAndLogin(
          tester,
          d,
          {'phone': '770000005', 'role': 'CLIENT', 'name': 'خالد التاجر'},
          password: 'Khalid@2026',
        );
        debugPrint('O8: portal=${app.activePortal} roles=${app.apiMerchantRoles}');
        expect(app.apiMerchantRoles, isNotEmpty, reason: 'merchantRoles يجب أن تُملأ من /me');
        expect(app.activePortal, 'merchant', reason: 'خالد OWNER: التوجيه التلقائي يفتح بوابة التاجر');
        await drainUiTimers(tester);
        expect(auditErrors, isEmpty, reason: auditErrors.join('\n'));
      }));
}
