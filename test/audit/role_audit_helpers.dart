// ============================================================
// أدوات مساعدة لاختبارات تدقيق الأدوار (المصادقة + بوابة التاجر)
// — ملفات اختبار الوكيل فقط: لا تُعدّل harness.dart ولا smoke_test.dart.
// كل جهاز يعمل على قاعدة SQLite معزولة في الذاكرة وعميل شبكة يرفض
// كل طلب (لا خادم حقيقي في أي خطوة).
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:a2z_horizon/core/network/api_client.dart';
import 'package:a2z_horizon/data/seed.dart' show Seed;
import 'package:a2z_horizon/main.dart';
import 'package:a2z_horizon/state/app_state.dart';

import 'harness.dart';

/// قناة local_auth الافتراضية (بلا إضافة أصلية في بيئة الاختبار) —
/// تُحاكّى في ملف الاختبار ليصبح قفل البصمة قابلاً للوصول فعلاً.
const MethodChannel kLocalAuthChannel = MethodChannel('plugins.flutter.io/local_auth');

/// جهاز وهمي يدعم البصمة؛ نجاح التحقق يحدده [authenticateResult]
void mockBiometrics({required bool Function() authenticateResult}) {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(kLocalAuthChannel, (call) async {
    switch (call.method) {
      case 'getAvailableBiometrics':
        return <String>['fingerprint'];
      case 'isDeviceSupported':
        return true;
      case 'authenticate':
        return authenticateResult();
      case 'stopAuthentication':
        return true;
    }
    return null;
  });
}

void unmockBiometrics() {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(kLocalAuthChannel, null);
}

/// نسخة من تفضيلات الجهاز كما هي الآن — تُمرَّر لإعادة التشغيل لمحاكاة
/// «أغلق المستخدم التطبيق وفتحه مرة أخرى» بنفس ما تركه على الجهاز.
Future<Map<String, Object>> capturePrefs() async {
  final p = await SharedPreferences.getInstance();
  final out = <String, Object>{};
  for (final k in p.getKeys()) {
    final v = p.get(k);
    if (v != null) out[k] = v;
  }
  return out;
}

/// الأجهزة التي رُفعت شجرتها أول مرة عبر pumpApp (يلتزم dispose الصحيح في الهارنس)
final Set<AuditDevice> _pumpedDevices = <AuditDevice>{};

/// إعادة تشغيل الجهاز: AppState جديد ينفّذ bootstrap() الحقيقي على نفس
/// القاعدة ومع [prefs] (أو التفضيلات المحفوظة لحظة الاستدعاء) ثم يرفع
/// التطبيق عليها. يعيد الحالة الجديدة — القديمة تُنهى مع إزالة شجرتها.
Future<AppState> restartDevice(
  WidgetTester tester,
  AuditDevice d, {
  Map<String, Object>? prefs,
  Size viewport = kPhone,
}) async {
  if (!_pumpedDevices.contains(d)) {
    await pumpApp(tester, d, viewport: viewport);
    _pumpedDevices.add(d);
  }
  final saved = prefs ?? (await tester.runAsync(capturePrefs)) ?? <String, Object>{};
  d.activate();
  SharedPreferences.setMockInitialValues(saved);
  final app = (await tester.runAsync(() async {
    // مثل bootDevice: مُنشئ AppState الحقيقي هو من ينشئ عميل الشبكة الوحيد
    // (بمعالج 401 الخاص به)، ونوجّه Dio قبل الإقلاع — فلا يخرج أي طلب من
    // الاختبار إلى العميل الافتراضي
    ApiClient.testDioSetup = (dio) => tuneDio(dio, d.baseUrl);
    ApiClient.resetForTest();
    final a = AppState();
    ApiClient.testDioSetup = null;
    await a.bootstrap();
    return a;
  }))!;
  await tester.runAsync(() async {
    // v16.19 (تدقيق): مفتاح خاص بحالة كل إعادة تشغيل — ChangeNotifierProvider
    // ينشئ الحالة مرة واحدة فقط (create)، فبدون المفتاح كانت الواجهة تبقى
    // مربوطة بحالة الإقلاع السابقة بعد ثاني إعادة تشغيل، وتحقق الاختبار من
    // حالة (me/lockPending) لا تعرضها الشاشة فعلاً.
    await tester.pumpWidget(RepaintBoundary(
      key: kAuditRoot,
      child: A2ZApp(key: ObjectKey(app), appState: app),
    ));
    await rest(tester);
  });
  return app;
}

/// تشغيل بارد بلا أي جلسة محفوظة (جهاز جديد أو بعد خروج مسح الجلسة)
Future<AppState> coldStart(WidgetTester tester, AuditDevice d, {Map<String, Object> extraPrefs = const {}}) =>
    restartDevice(tester, d, prefs: Map<String, Object>.of(extraPrefs));

/// تصريف مؤقتات الواجهة (رسائل التنبيه 2.8–3.8 ث) قبل نهاية الاختبار
/// حتى لا يبقى مؤقت معلّق يُسقط الاختبار.
Future<void> drainUiTimers(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 4200));
  await tester.pump(const Duration(milliseconds: 700));
  await tester.pump(const Duration(milliseconds: 100));
}

// ------------------------------------------------------------
// محددات العناصر
// ------------------------------------------------------------

/// حقل نصي بعنوانه (labelText)
Finder fieldByLabel(String label) => find.byWidgetPredicate((w) => w is TextField && (w.decoration?.labelText ?? '') == label);

/// حقل نصي بنصه الإرشادي (hintText)
Finder fieldByHint(String hint) => find.byWidgetPredicate((w) => w is TextField && (w.decoration?.hintText ?? '') == hint);

/// كل حقول TextField الظاهرة على الشاشة بترتيب الشجرة
Finder allFields() => find.byType(TextField);

/// زر مملوء يحمل نصاً — لا يتطابق مع عنوان المقطع الذي يحمل النص نفسه
Finder filledButton(String label) => find.descendant(of: find.byType(FilledButton), matching: find.text(label));

Finder elevatedButton(String label) => find.descendant(of: find.byType(ElevatedButton), matching: find.text(label));

Finder outlinedButton(String label) => find.descendant(of: find.byType(OutlinedButton), matching: find.text(label));

/// شريحة حساب تجريبي في شريط شاشة الدخول تخص المستخدم [name]
/// (التسمية «الاسم (الدور)» — تطابق بداية التسمية حتى لا يلتبس اسم بجزء من آخر)
Finder demoChip(String name) => find.byWidgetPredicate((w) => w is ActionChip && w.label is Text && ((w.label as Text).data ?? '').startsWith('$name ('));

/// قراءة من قاعدة الجهاز داخل runAsync (الاستعلامات حقيقية لا مؤقتات وهمية)
Future<T> q<T>(WidgetTester tester, Future<T> Function() f) async => (await tester.runAsync(f)) as T;

/// تفضيلات الجهاز كما هي الآن
Future<Map<String, Object>> prefsNow(WidgetTester tester) => q(tester, capturePrefs);

/// مهلة إضافية لاستقرار الشاشة بعد إجراء خارج tapAt
Future<void> settle(WidgetTester tester, {int rounds = 8}) async {
  await tester.runAsync(() => rest(tester, rounds: rounds));
}

/// دعوة ضبط رمز الدفع بعد الدخول تُغلق بـ«لاحقاً» عبر dismissPinOffer في harness.dart

/// تشغيل بارد ثم دخول فعلي بكتابة بيانات [acc] (كلمة المرور من Seed.passwordFor)
Future<AppState> coldStartAndLogin(
  WidgetTester tester,
  AuditDevice d,
  Map<String, String> acc, {
  String? password,
}) async {
  final app = await coldStart(tester, d);
  await typeCredentialsAndSubmit(tester, acc, password: password);
  await settle(tester);
  await dismissPinOffer(tester);
  return app;
}

/// الضغط على نص (النص داخل الزر/البلاطة فيصل الضغط إلى معالجه).
/// استثناء داخل runAsync لا يعود إلى متن الاختبار، فالفشل الصامت كان يظهر
/// لاحقاً برسالة مضلِّة — هنا يُكشف فور مكانه.
Future<void> tapText(WidgetTester tester, String label, {int index = 0, int settleMillis = 900}) async {
  final before = callFailures.length;
  await tapAt(tester, find.text(label).at(index), settleMillis: settleMillis);
  if (callFailures.length > before) {
    throw StateError('فشلت الضغطة على «$label»: ${callFailures.last}');
  }
}

/// هل النص ظاهر في الشاشة الحالية (ضمن حدود العرض)؟
bool onScreen(WidgetTester tester, String part) => visibleText(tester).contains(part);

/// نص شريط الخطأ الأحمر في شاشة الدخول وحده (لون خطّه 0xFFC62828) — يميّز
/// رسالة الرفض عن بقية نصوص الشاشة التي تحمل الكلمات نفسها
String errorText(WidgetTester tester) => find
    .byWidgetPredicate((w) => w is Text && w.style?.color == const Color(0xFFC62828))
    .evaluate()
    .map((e) => ((e.widget as Text).data ?? '').trim())
    .where((s) => s.isNotEmpty)
    .join(' ¦ ');

/// مطابقة حساب تجريبي بدوره من حسابات البذور (بلا كلمات مرور ثابتة في الاختبار)
Map<String, String> demoAccount(AuditDevice d, String role, {int index = 0}) =>
    d.demoAccounts.where((a) => a['role'] == role).toList()[index];

/// كتابة بيانات حساب تجريبي في شاشة الدخول والضغط على زر الدخول
Future<void> typeCredentialsAndSubmit(
  WidgetTester tester,
  Map<String, String> acc, {
  String? password,
  String button = 'تسجيل الدخول',
}) async {
  await enterText(tester, fieldByLabel('رقم الهاتف'), acc['phone']!);
  await enterText(tester, fieldByLabel('كلمة المرور'), password ?? Seed.passwordFor(acc));
  await tapAt(tester, filledButton(button), settleMillis: 1500);
}

/// سطر مطبوع للسجل: ما هو ظاهر + العناصر القابلة للضغط + قياسات التخطيط
Future<void> recordScreen(WidgetTester tester, String screen, {String? shotName}) async {
  if (shotName != null) await shot(tester, shotName);
  debugPrint('[$screen] TEXT: ${visibleText(tester)}');
  final t = listTappables(tester);
  debugPrint('[$screen] TAPPABLES(${t.length}): ${t.join(' || ')}');
  for (final l in layoutAudit(tester)) {
    debugPrint('[$screen] LAYOUT: $l');
  }
}

/// يلف جسم السيناريو ليُطبع سبب الفشل الأول قبل أن يبتلعه مسجّل الأخطاء
Future<void> auditBody(Future<void> Function() body) async {
  try {
    await body();
  } catch (e, st) {
    debugPrint('### SCENARIO FAILED: $e');
    debugPrint(st.toString().split('\n').take(6).join('\n'));
    rethrow;
  }
}
