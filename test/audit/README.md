# هارنس التدقيق — `test/audit/`

يرفع **التطبيق الحقيقي** على قاعدة SQLite معزولة لكل «جهاز»، وينفّذ ضغطات فعلية، ويتحقق من القاعدة مباشرة، ويصدّر لقطات، ويقيس التخطيط آلياً. لا بيانات إنتاج ولا خادم حقيقي في أي ملف هنا.

## التشغيل

```bash
scripts/audit_test.sh test/audit/<الملف>        # أو أي مسار اختبار آخر
```

الغلاف يأخذ قفلاً مشتركاً حتى لا تتعارض عدة جولات على مجلد البناء. لا تشغّل `flutter test` مباشرة عند العمل بالتوازي.

## أصحاب الأدوار في بذور العرض (بعد `bootDevice`)

| role | id | ملاحظات |
|---|---|---|
| ADMIN | 1 | بوابة الإدارة |
| CLIENT | 2 | زياد الأفق — رصيد عرض كبير |
| MERCHANT | 3 | يملك المتاجر 1، 2 (فرع)، 6، 8 |
| CLIENT | 4 | سارة — غير موثق (KYC UNVERIFIED) |
| DRIVER | 5 | كابتن سامي — متجر 1 |
| CLIENT | 6 | خالد — يملك المتجر 5 بدور OWNER (دور المستخدم CLIENT) |
| CASHIER | 7 | كاشير أمين — متجر 1 |
| CLIENT | 8 | نور — غير موثقة |
| MERCHANT | 9 | يملك 3، 7، 9 |
| DRIVER | 10 | كابتن فهد — متجر 3 |
| CASHIER | 11 | كاشير ليلى — متجر 3 |
| MERCHANT | 12 | مطعم البركة (بلا منتجات) |

لا يوجد وكيل تغذية (AGENT) ولا أدوار فرعية (GENERAL_MANAGER / SUPERVISOR / TREASURER / INVENTORY_MANAGER / DELIVERY_CAPTAIN) في البذور — تُنشأ بالواجهة أو بإدراج صفوف في `merchant_roles` و`users` عبر `beforeBoot`/`db`.

## API مختصر (`harness.dart`)

```dart
setUpAll(auditSetUpAll);                       // خطوط حقيقية + sqflite ffi

// جهاز: قاعدة جديدة → bootstrap() الحقيقي → جلسة مستخدم
final d = (await tester.runAsync(() => bootDevice(id: 'c1', role: 'CLIENT')))!;
addTearDown(d.dispose);
// بلا بذور مع مستخدم اختبار:
bootDevice(id: 'x', userId: id, seed: false, beforeBoot: (db) async { id = await insertUser(db, phone: '770999001', name: '...', role: 'MERCHANT'); });
// جهاز متصل بخادم الاختبار المحلي (يحتاج scripts/backend_local.sh start):
bootDevice(id: 's1', userId: ..., baseUrl: kLocalServerUrl, token: token)

final restore = installErrorRecorder();        // يجمع أخطاء الواجهة في auditErrors بدل إسقاط الاختبار
await pumpApp(tester, d);                      // يرفع A2ZApp على حالة الجهاز (مقاس هاتف 390×844)
await tapAt(tester, find.text('السوق'));       // ضغطة حقيقية + مهلة للاستعلامات والحركات
await enterText(tester, find.byType(TextField).first, 'نص');
await shot(tester, 'role_screen');             // build/audit_shots/role_screen.png
layoutAudit(tester);                           // قياسات: مربعات/تداخل/أهداف لمس صغيرة/خروج عن العرض/خط صغير
visibleText(tester);                           // كل النص الظاهر
listTappables(tester);                         // كل العنصر القابل للضغط الظاهر
back(tester);                                  // إغلاق حوار/صفحة

// حَكَم مستقل على القاعدة
await d.count('orders'); await d.one('users', where: 'id = ?', whereArgs: [2]);
await d.rows('cart', where: 'userId = ?', whereArgs: [2]);
await d.raw('SELECT ...'); await d.fingerprint();   // تتغير عند أي تعديل في أي جدول
expect(auditErrors, isEmpty); restore();           // في نهاية كل اختبار
```

قواعد الجولة:

1. كل إجراء يُتحقق منه بثلاثة أدلة: نص الشاشة/العنصر بعد الإجراء، صف القاعدة (بـ SQL)، وغياب أخطاء الواجهة.
2. راسل «المتوقع» قبل الإجراء ثم قارن بالفعلي؛ لا تعتمد على رسالة نجاح وحدها.
3. أي `expect` فاشل في كود التطبيق = خلل يُسجَّل (لا تحذف التأكيد ولا توسّعه لينجح).
4. اللقطات في `build/audit_shots/` بأسماء `<الدور>_<الشاشة>_<الحالة>.png`.
5. الإيموجي لا يُرسم في بيئة الاختبار (مربعات) — هذا قيد بيئة وليس خللاً في التطبيق؛ يتجاهله `layoutAudit`.
