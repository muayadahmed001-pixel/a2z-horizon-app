// ============================================================
// اختبار دخان الهارنس: يرفع التطبيق الحقيقي كعميل على قاعدة معزولة،
// يلتقط لقطة، ويسرد ما هو ظاهر — للتحقق من أن الهارنس يصلح للجولات.
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

void main() {
  setUpAll(auditSetUpAll);

  testWidgets('smoke: بوابة العميل في وضع عدم الاتصال', (tester) async {
    final restoreErrors = installErrorRecorder();
    final sw = Stopwatch()..start();
    final d = (await tester.runAsync(() => bootDevice(id: 'c1', role: 'CLIENT')))!;
    addTearDown(d.dispose);
    debugPrint('boot ms: ${sw.elapsedMilliseconds}');
    await pumpApp(tester, d);
    final f = await shot(tester, 'smoke_client_portal');
    debugPrint('shot: ${f.path} ${f.lengthSync()} bytes');
    debugPrint('portals: ${d.app.availablePortals} active: ${d.app.activePortal} online: ${d.app.serverOnline}');
    debugPrint('TEXT: ${visibleText(tester)}');
    debugPrint('TAPPABLES(${listTappables(tester).length}): ${listTappables(tester).join(' || ')}');
    debugPrint('ERRORS(${auditErrors.length}): ${auditErrors.take(8).join(' ## ')}');
    for (final l in layoutAudit(tester)) {
      debugPrint('LAYOUT: $l');
    }
    restoreErrors();
    expect(find.byType(Scaffold), findsWidgets);
    expect(auditErrors, isEmpty);
  });
}
