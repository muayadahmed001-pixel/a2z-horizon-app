// ============================================================
// هارنس التدقيق (v16.19) — يرفع التطبيق الحقيقي على قاعدة SQLite
// معزولة لكل «جهاز»، ينفّذ ضغطات فعلية على العناصر، يتحقق من القاعدة
// مباشرة (حَكَم مستقل)، ويصدّر لقطات PNG بالخط الحقيقي للفحص البصري.
//
// «الجهاز» = قاعدة بيانات + AppState + تفضيلات (رمز الجلسة). يمكن فتح
// جهازين في الاختبار نفسه لمحاكاة مستخدمين مختلفين: قبل كل إجراء يُستدعى
// activate() ليربط الجهاز الحالي بقاعدته وتفضيلاته.
// ============================================================
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:a2z_horizon/core/network/api_client.dart';
import 'package:a2z_horizon/core/network/api_config.dart' show ApiConfig;
import 'package:a2z_horizon/core/server_meta.dart' show invalidateServerMeta;
import 'package:a2z_horizon/data/db.dart';
import 'package:a2z_horizon/data/engine.dart' show hashPassword;
import 'package:a2z_horizon/data/models.dart';
import 'package:a2z_horizon/main.dart';
import 'package:a2z_horizon/state/app_state.dart';
import 'package:a2z_horizon/ui/common/premium.dart' show PremiumNavBar;

/// منفذ مغلق على الجهاز نفسه = عنوان «جهاز بلا اتصال»
const String kOfflineBaseUrl = 'http://127.0.0.1:9/api';

/// يضبط Dio الخاص بالتطبيق على وضع الجهاز: العنوان الأساسي وسجلات هادئة،
/// ولجهاز بلا اتصال يرفض كل طلب بخطأ اتصال (بلا كود استجابة) — كما على هاتف
/// فقد الشبكة — مع بقاء معترض المصادقة الحقيقي للتطبيق (الرمز ومعالج 401).
/// يُستدعى من مُنشئ ApiClient عبر [ApiClient.testDioSetup] أي قبل إقلاع
/// التطبيق، فلا يمرّ أي طلب من الإقلاع عبر العميل الافتراضي.
void tuneDio(Dio dio, String baseUrl) {
  dio.options.baseUrl = baseUrl;
  dio.interceptors.removeWhere((i) => i is LogInterceptor);
  if (baseUrl != kOfflineBaseUrl) return;
  dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
    handler.reject(DioException(
      requestOptions: options,
      type: DioExceptionType.connectionError,
      error: const SocketException('audit: offline'),
    ));
  }));
}
/// خادم الاختبار المحلي (Next.js dev) — يُشغَّل عبر scripts/backend_local.sh
const String kLocalServerUrl = 'http://127.0.0.1:3000/api';
const Size kPhone = Size(390, 844);
const Size kSmallPhone = Size(360, 640);
const Key kAuditRoot = ValueKey('audit_root');
const String kShotsDir = 'build/audit_shots';

/// أخطاء الواجهة الملتقطة أثناء الاختبار (تجاوزات، استثناءات البناء…)
final List<String> auditErrors = [];

/// أخطاء متوقعة لأن بيئة الاختبار بلا منصة (إضافات الجهاز: المايكروفون…) —
/// تُسجَّل هنا كدليل «محظور» ولا تُحتسب عيباً في التطبيق ولا تُسقط الاختبار.
/// استثناءات أخرى تليها (مثلاً null غير متوقع) تبقى تُسجَّل في [auditErrors].
final List<String> blockedErrors = [];

/// يركّب مسجّل أخطاء الواجهة فوق معالج ربط الاختبار: الجولة تستمر بعد الخطأ
/// وتسجّله في [auditErrors] (تجاوزات، أخطاء تخطيط، استثناءات البناء) بدل
/// إسقاط الاختبار عند أول خطأ — ويجب على الاختبار التحقق من [auditErrors]
/// صراحة عند النهاية ثم استدعاء الدالة التي يعيدها لاستعادة المعالج.
void Function() installErrorRecorder() {
  final prev = FlutterError.onError;
  auditErrors.clear();
  blockedErrors.clear();
  callFailures.clear();
  FlutterError.onError = (details) {
    final text = details.exceptionAsString();
    if (text.contains('No MaterialLocalizations found')) return;
    // v16.52: تحذير تجميلي جديد في Flutter 3.50 — ListTile فوق DecoratedBox
    // ملونة (نصيحة عن حبر اللمس) ليس خطأ تطبيق ولا يؤثر في الوظيفة
    if (text.contains(
        'ListTile background color or ink splashes may be invisible')) {
      return;
    }
    // إضافة جهاز غير متاحة في بيئة الاختبار: التطبيق يلتقطها ويعرض رسالة،
    // والإطار يبلغ عنها أيضاً — لا تُحتسب عيباً في التطبيق ولا تُسقط الاختبار
    if (details.exception is MissingPluginException) {
      if (!blockedErrors.any((b) => b.endsWith(text))) blockedErrors.add('بيئة الاختبار بلا منصة: $text');
      // الخطأ الذي يصل عبر منطقة الاختبار (استثناء غير معالَج داخل runAsync)
      // يفرضه رابط الاختبار على المعالج أن يخزّنه، وإلا فشل الاختبار بتأكيد
      // «overrode FlutterError.onError». نمرّره إذن ثم نسحبه من الرابط فوراً؛
      // وإن كان المعلّق قبله خطأ حقيقي آخر يبقى مسجَّلاً في [auditErrors].
      prev?.call(details);
      final taken = TestWidgetsFlutterBinding.instance.takeException();
      if (taken != null && !identical(taken, details.exception)) {
        final msg = 'استثناء معلّق سُحب مع استثناء المنصة: $taken';
        if (!auditErrors.any((a) => a.endsWith('$taken'))) auditErrors.add(msg);
      }
      return;
    }
    final line = '${details.library ?? 'Flutter'}: $text';
    if (auditErrors.isEmpty || auditErrors.last != line) auditErrors.add(line);
    // تمرير الخطأ لمعالج رابط الاختبار أيضاً: يطبع تفاصيله الكاملة، وأي
    // expect فاشل يبقى برسالته الأصلية (بلا التمرير كان الرابط يخفي السبب)
    prev?.call(details);
  };
  return () => FlutterError.onError = prev;
}

/// فشل استدعاء داخل runAsync (عنصر غير موجود، ضغطة لا تصل…) — استثناء
/// runAsync لا يعود إلى جسم الاختبار: يُبلَّغ عنه فقط عند النهاية ويتابع
/// الاختبار خطواته كأن الإجراء تمّ. يُسجَّل هنا ليُحتسب مع [auditErrors].
final List<String> callFailures = [];

/// تجهيز البيئة مرة واحدة لكل ملف اختبار
Future<void> auditSetUpAll() async {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  await loadRealFonts();
  Directory(kShotsDir).createSync(recursive: true);
}

/// الخطوط الحقيقية للتطبيق (العائلة A2Z) + أيقونات Material — بدونها
/// تُرسَم كل النصوص كمربعات ولا يصلح الفحص البصري لشيء.
Future<void> loadRealFonts() async {
  if (loadRealFontsDone) return;
  loadRealFontsDone = true;
  final a2z = FontLoader('A2Z');
  // خطوط مدمجة (عربي + لاتيني) لكل وزن: يُولَّدها scripts/make_test_fonts.py —
  // خطوط التطبيق المنفصلة ترسم مربعات في الاختبار لغيابة خط بديل للعربية
  for (final f in const ['A2ZAudit-Regular.ttf', 'A2ZAudit-Medium.ttf', 'A2ZAudit-Bold.ttf']) {
    final bytes = File('test/audit/fonts/$f').readAsBytesSync();
    a2z.addFont(Future.value(ByteData.view(bytes.buffer)));
  }
  await a2z.load();
  const iconFont = '/home/z/my-project/.tools/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf';
  final f = File(iconFont);
  if (f.existsSync()) {
    final bytes = f.readAsBytesSync();
    final icons = FontLoader('MaterialIcons')..addFont(Future.value(ByteData.view(bytes.buffer)));
    await icons.load();
  }
}

bool loadRealFontsDone = false;

class AuditDevice {
  AuditDevice._(this.id, this.db, this.app, this.demoAccounts,
      {required this.client, required this.baseUrl, this.token, Map<String, Object> prefs = const {}})
      : _prefs = Map.of(prefs);

  /// تفضيلات محفوظة مسبقاً على «الجهاز» (مثل علم شوهد تلميح من تشغيل سابق)
  /// يُعاد زرعها عند كل تفعيل — activate() يعيد ضبط القيم الوهمية
  final Map<String, Object> _prefs;

  final String id;
  final Database db;
  final AppState app;
  final List<Map<String, String>> demoAccounts;

  /// عميل الشبكة الذي أنشأه مُنشئ [AppState] لهذا الجهاز (بمعالج 401 الحقيقي)
  /// بعد توجيهه بـ [tuneDio]
  final ApiClient client;
  final String baseUrl;
  final String? token;

  bool get isOffline => baseUrl == kOfflineBaseUrl;

  /// هل ظهرت دعوة ضبط رمز الدفع بعد الدخول (أُجيب عنها بـ«لاحقاً» في pumpApp)
  bool pinOfferShown = false;

  /// يربط هذا الجهاز بقاعدته وتفضيلاته قبل أي إجراء (ضروري عند وجود
  /// أكثر من جهاز في الاختبار لأن Db/SharedPreferences مشتركة ثابتة).
  void activate() {
    Db.inject(db);
    SharedPreferences.setMockInitialValues({if (token != null) ApiConfig.tokenKey: token!, ..._prefs});
    ApiClient.injectForTest(client);
  }

  Future<List<Map<String, Object?>>> rows(String table, {String? where, List<Object?>? whereArgs, String? orderBy}) =>
      _io(() => db.query(table, where: where, whereArgs: whereArgs, orderBy: orderBy));

  Future<Map<String, Object?>?> one(String table, {String? where, List<Object?>? whereArgs}) async {
    final r = await rows(table, where: where, whereArgs: whereArgs);
    return r.isEmpty ? null : r.first;
  }

  Future<int> count(String table, {String? where, List<Object?>? whereArgs}) => _io(() async {
        final r = await db.query(table, columns: ['COUNT(*) AS c'], where: where, whereArgs: whereArgs);
        return (r.first['c'] as int?) ?? 0;
      });

  Future<List<Map<String, Object?>>> raw(String sql, [List<Object?>? args]) => _io(() => db.rawQuery(sql, args));

  /// بصمة كاملة للقاعدة — أي تغيير في أي صف يغيّرها (لكشف الأزرار التي
  /// «لا تفعل شيئاً» ولا لبيانات محفوظة ظاهرياً)
  Future<String> fingerprint() => _io(() async {
        final tables = await db.rawQuery("SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%' ORDER BY name");
        final out = StringBuffer();
        for (final t in tables) {
          final name = t['name'] as String;
          final rows = await db.rawQuery('SELECT * FROM "$name"');
          final norm = rows.map((r) => (r.keys.toList()..sort()).map((k) => '$k=${r[k]}').join('|')).toList()..sort();
          out.writeln('$name:${rows.length}:${norm.join('\n')}');
        }
        return sha256.convert(utf8.encode(out.toString())).toString();
      });

  /// صفوف جدول واحد كقائمة خرائط نصية (للمقارنة في السيناريوهات)
  Future<List<Map<String, String>>> tableText(String table, {String? where, List<Object?>? whereArgs}) => _io(() async {
        final rows = await db.query(table, where: where, whereArgs: whereArgs);
        return rows.map((r) => {for (final k in r.keys) k: '${r[k]}'}).toList();
      });

  // ---- تشغيل عمليات القاعدة من جسم الاختبار مباشرة ----
  // جسم testWidgets يعمل في منطقة زمنية وهمية لا تشغّل حلقة الأحداث الحقيقية،
  // فأي انتظار على إدخال/إخراج حقيقي خارج runAsync يعلّق الاختبار إلى الأبد.
  // نلتقط منطقة جسم الاختبار في pumpApp، وكل قراءة قاعدة تُستدعى منها تُمرَّر
  // تلقائياً عبر runAsync — داخل runAsync (منطقة ابنة) تُنفَّذ مباشرة.
  Zone? _fakeZone;
  WidgetTester? _tester;

  /// يشغّل عملاً حقيقياً (كتابة مباشرة على [db]، استدعاء محرك…) بأمان من جسم
  /// الاختبار: يمرّ عبر runAsync عند الحاجة — استخدمه لكل استدعاء لا يمرّ
  /// بطرق هذا الصنف (مثال: `await d.io(() => d.db.insert(...))`).
  Future<T> io<T>(Future<T> Function() f) => _io(f);

  Future<T> _io<T>(Future<T> Function() f) async {
    final z = _fakeZone;
    final t = _tester;
    if (t != null && z != null && identical(Zone.current, z)) {
      return (await t.runAsync(f)) as T;
    }
    return f();
  }

  bool _pumped = false;

  /// يُستدعى في نهاية كل اختبار: يغلق القاعدة (AppState يُنهيه الـ Provider
  /// تلقائياً عند إزالة شجرة الواجهة — استدعاؤه يدوياً هنا سيكون إغلاقاً مزدوجاً)
  void dispose() {
    if (!_pumped) app.dispose();
    db.close();
  }
}

/// فتح «جهاز» اختبار: قاعدة جديدة + مسار الإقلاع الحقيقي bootstrap()
/// (البذور عند فراغ الجدول، تهيئة الخدمات، محاولة استعادة الجلسة) ثم جلسة
/// محلية للمستخدم [userId] أو لأول مستخدم بدور [role].
///
/// [seed] = false يمنع بذور العرض؛ ويُستخدم [beforeBoot] لإدراج مستخدمي
/// الاختبار قبل الإقلاع (وجود أي مستخدم يمنع البذور كما في التشغيل الحقيقي).
Future<AuditDevice> bootDevice({
  required String id,
  int? userId,
  String? role,
  bool seed = true,
  String baseUrl = kOfflineBaseUrl,
  String? token,
  Future<void> Function(Database db)? beforeBoot,
  Map<String, Object> prefs = const {},
}) async {
  final db = await databaseFactoryFfi.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(singleInstance: false),
  );
  await Db.createSchema(db);
  await Db.runSafeMigrationsForTest(db);
  Db.inject(db);
  if (!seed && beforeBoot == null) {
    throw ArgumentError('بدون بذور يجب إدراج مستخدم عبر beforeBoot');
  }
  if (beforeBoot != null) await beforeBoot(db);
  SharedPreferences.setMockInitialValues({if (token != null) ApiConfig.tokenKey: token, ...prefs});
  ApiClient.markServerOnline();
  // ربط الاختبار يردّ على كل طلب HttpClient بالخطأ 400 — نعيد HttpClient الحقيقي
  // ليصل جهاز «متصل» إلى خادم الاختبار المحلي فعلاً
  HttpOverrides.global = null;
  invalidateServerMeta();
  // العميل الوحيد ينشئه مُنشئ AppState الحقيقي (بمعالج 401 الخاص به)؛ نوجّه
  // Dio قبل الإقلاع فلا يمرّ طلب من bootstrap عبر العميل الافتراضي
  ApiClient.testDioSetup = (dio) => tuneDio(dio, baseUrl);
  ApiClient.resetForTest();
  final app = AppState();
  final client = ApiClient.instance;
  ApiClient.testDioSetup = null;
  await app.bootstrap();
  final row = userId != null
      ? (await db.query('users', where: 'id = ?', whereArgs: [userId])).single
      : (await db.query('users', where: 'role = ?', whereArgs: [role], orderBy: 'id')).first;
  await app.startLocalSessionForTest(User.fromMap(row));
  return AuditDevice._(id, db, app, List.of(app.demoAccounts), client: client, baseUrl: baseUrl, token: token, prefs: prefs)..activate();
}

/// إدراج مستخدم اختبار في قاعدة الجهاز (بدون بذور) — كلمة المرور تُجزَّأ
/// بدالة التطبيق نفسها ليعمل الدخول المحلي الحقيقي.
Future<int> insertUser(
  Database db, {
  required String phone,
  required String name,
  required String role,
  String password = 'Audit#Pass1',
  String kyc = 'VERIFIED',
}) {
  return db.insert('users', {
    'username': 'u_$phone',
    'phone': phone,
    'password': hashPassword(password),
    'name': name,
    'role': role,
    'status': 'ACTIVE',
    'kyc': kyc,
    'country': 'YE',
    'avatar': '👤',
    'createdAt': DateTime.now().toIso8601String(),
  });
}


// ------------------------------------------------------------
// رفع التطبيق والتفاعل
// ------------------------------------------------------------

/// يضبط مقاس الشاشة ويرفع التطبيق الحقيقي على حالة الجهاز
Future<void> pumpApp(WidgetTester tester, AuditDevice d, {Size viewport = kPhone}) async {
  activeDevice = d;
  tester.view.physicalSize = viewport;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  // منطقة جسم الاختبار: قراءات القاعدة منها تُمرَّر عبر runAsync تلقائياً
  d._fakeZone = Zone.current;
  d._tester = tester;
  _fakeZoneOfTester[tester] = Zone.current;
  // ربط الاختبار يمنع الشبكة الحقيقية (كل طلب يُردّ 400) — نعيد HttpClient
  // الحقيقي حتى تصل الأجهزة المتصلة إلى خادم الاختبار المحلي فعلاً
  HttpOverrides.global = null;
  d._pumped = true;
  d.activate();
  await tester.runAsync(() async {
    // مفتاح لكل جهاز: بدونها كان رفع جهاز ثانٍ في الاختبار نفسه يعيد استخدام
    // كائنات State القديمة (الجذر من النوع والمفتاح نفسهما) فلا تُنفَّذ
    // initState من جديد وتتسرب حالة الجهاز الأول إلى الثاني
    await tester.pumpWidget(RepaintBoundary(
      key: kAuditRoot,
      child: KeyedSubtree(key: ValueKey('audit_dev_${d.id}'), child: A2ZApp(appState: d.app)),
    ));
    await rest(tester);
  });
  d.pinOfferShown = await dismissPinOffer(tester);
}

/// ينتظر دعوة ضبط رمز الدفع (تفتحها Shell نحو ثانية ونصف بعد كل دخول لرقم لم
/// تُعرض له) ويختار «لاحقاً» كما يفعل المستخدم الذي يريد المتابعة — بلا ذلك
/// يبتلع حاجز النافذة أول ضغطة على الشاشة. تعيد true إذا كانت الدعوة ظهرت.
Future<bool> dismissPinOffer(WidgetTester tester) async {
  await tester.runAsync(() async {
    await Future<void>.delayed(const Duration(milliseconds: 2000));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  });
  final later = find.text('لاحقاً');
  if (later.evaluate().isEmpty || find.text('رمز الدفع السري').evaluate().isEmpty) return false;
  await tapAt(tester, later.first);
  return true;
}

/// يمنح الشاشة وقتاً حقيقياً للاستعلامات والحركات (داخل runAsync)
/// منطقة جسم الاختبار لكل tester — تُلتقط في pumpApp
final Expando<Zone> _fakeZoneOfTester = Expando<Zone>();

/// يمنح الشاشة وقتاً حقيقياً للاستعلامات والحركات — من جسم الاختبار مباشرةً
/// يمرّ عبر runAsync تلقائياً (التأخير الحقيقي في المنطقة الوهمية يعلّق
/// الاختبار إلى الأبد)، ومن داخل runAsync يُنفَّذ مباشرة
/// الجهاز الذي أُقيم عليه التطبيق آخر مرة — تستخدمه [quiesce] لحاجز القاعدة
AuditDevice? activeDevice;

/// انتظار «سكون» العمل الذي دفعه الاختبار: حاجز قاعدة (SELECT 1) ينزف كل
/// عملية كانت في الطابور قبله، ثم لا يبقى إطار مجدول. الانتظار محدود بـ
/// [maxRounds] لأن حركة مستمرة (مؤشّر حقل نصي، عدّاد…) تجدول إطارات دائماً.
/// (ملاحظة تدقيق: لم يكن هذا هو سبب إخفاق التشغيل الكامل لملف العميل —
/// أسبابه الحقيقية: نصّ خارج القائمة الكسولة، ضغطة مغطّاة، وتأكيد رابط
/// الاختبار مع استثناء المنصة.)
Future<void> quiesce(WidgetTester tester, {int maxRounds = 12, int quietRounds = 2}) async {
  final d = activeDevice;
  var quiet = 0;
  for (var i = 0; i < maxRounds && quiet < quietRounds; i++) {
    if (d != null) {
      try {
        await d.raw('SELECT 1').timeout(const Duration(seconds: 2));
      } catch (_) {}
    }
    await Future<void>.delayed(const Duration(milliseconds: 40));
    await tester.pump(const Duration(milliseconds: 80));
    // إطار مجدول بعد الضخ = عمل واجهة لم يكتمل بعد
    if (tester.binding.hasScheduledFrame) {
      quiet = 0;
    } else {
      quiet++;
    }
  }
}

Future<void> rest(WidgetTester tester, {int rounds = 12, int millis = 60}) async {
  if (identical(Zone.current, _fakeZoneOfTester[tester])) {
    await tester.runAsync(() async {
      await _restLoop(tester, rounds: rounds, millis: millis);
      await quiesce(tester);
    });
    return;
  }
  await _restLoop(tester, rounds: rounds, millis: millis);
  await quiesce(tester);
}

Future<void> _restLoop(WidgetTester tester, {required int rounds, required int millis}) async {
  for (var i = 0; i < rounds; i++) {
    await Future<void>.delayed(Duration(milliseconds: millis));
    await tester.pump(const Duration(milliseconds: 80));
  }
  await tester.pump(const Duration(milliseconds: 400));
}

/// هل تصل ضغطة عند [point] إلى كائن الرسم [ro] نفسه أو ما تحته؟
bool hitReaches(WidgetTester tester, Offset point, RenderObject ro) {
  final path = tester.hitTestOnBinding(point).path;
  for (final hr in path) {
    RenderObject? t = hr.target is RenderObject ? hr.target as RenderObject : null;
    while (t != null) {
      if (identical(t, ro)) return true;
      t = t.parent;
    }
  }
  return false;
}

bool _onScreen(WidgetTester tester, Offset p) {
  final w = tester.view.physicalSize.width;
  final h = tester.view.physicalSize.height;
  return p.dx >= 0 && p.dx <= w && p.dy >= 0 && p.dy <= h;
}

/// يجلب العنصر إلى ما يمكن ضغطه فعلاً ويعيد نقطة الضغط. إن كانت الضغطة عند
/// مركزه تصل إليه لا يُمرَّر شيء؛ وإلا يُوضع في وسط أقرب شريط تمرير ثم
/// عند حافتيه. (ensureVisible الافتراضية تحاذي الحافة العليا دائماً حتى
/// لو كان العنصر ظاهراً، فينزلق زر داخل ترويسة قابلة للطي تحت الشريط
/// المثبّت وتقع الضغطة على زر آخر — تدقيق v16.19.)
Future<Offset> reveal(WidgetTester tester, Finder finder) async {
  final el = tester.element(finder);
  final ro = el.renderObject;
  if (ro is! RenderBox || !ro.hasSize) return tester.getCenter(finder);
  Offset centre() => ro.localToGlobal(ro.size.center(Offset.zero));
  if (_onScreen(tester, centre()) && hitReaches(tester, centre(), ro)) return centre();
  for (final alignment in const <double>[0.5, 1.0, 0.0]) {
    try {
      await Scrollable.ensureVisible(el, alignment: alignment, duration: Duration.zero);
    } catch (_) {
      // بلا شريط تمرير سلف
      break;
    }
    await tester.pump(const Duration(milliseconds: 500));
    if (_onScreen(tester, centre()) && hitReaches(tester, centre(), ro)) return centre();
  }
  return centre();
}

/// ما يستقبل الضغطة فعلاً عند [p]، من الأعلى للأسفل: نوع العنصر وأقرب نصّ
/// فيه — لسبر الضغطات التي لا تصل إلى هدفها (مغطّاة بلوحة/توست/حاجز…)
String hitTop(WidgetTester tester, Offset p, {int depth = 6}) {
  final deepest = <RenderObject, Element>{};
  for (final e in find.byWidgetPredicate((_) => true).evaluate()) {
    final ro = e.renderObject;
    if (ro != null) deepest[ro] = e; // الاجتياز عمقياً: الأخير هو الأعمق
  }
  final out = <String>[];
  String describe(Element e) {
    final w = e.widget;
    var s = w.runtimeType.toString();
    if (w is Text && w.data != null) s += '«${w.data}»';
    if (w is Tooltip) s += '«${w.message}»';
    if (w is RichText) s += '«${w.text.toPlainText()}»';
    return s;
  }

  for (final hr in tester.hitTestOnBinding(p).path) {
    final ro = hr.target;
    final e = ro is RenderObject ? deepest[ro] : null;
    if (e == null) continue;
    // سلسلة قصيرة من الأسلاف تميّز اللوحة الغاطسة (Snackbar/Dialog/Sheet…)
    final chain = <String>[];
    e.visitAncestorElements((a) {
      final n = a.widget.runtimeType.toString();
      if (!n.startsWith('_') && !const ['Builder', 'SizedBox', 'Padding', 'Center'].contains(n)) {
        chain.add(n);
      }
      return chain.length < 4;
    });
    out.add(chain.isEmpty ? describe(e) : '${describe(e)} < ${chain.join(' < ')}');
    if (out.length >= depth) break;
  }
  return out.join('  |  ');
}

/// الشريط الرأسي الأطول في الشاشة = قائمة الصفحة الأساسية (تُمرَّر للوصول
/// إلى عناصر تُبنى كسولاً في أسفلها)
ScrollableState? mainScroll(WidgetTester tester) {
  ScrollableState? best;
  for (final e in tester.elementList(find.byType(Scrollable))) {
    final s = (e as StatefulElement).state as ScrollableState;
    if (s.position.axis != Axis.vertical) continue;
    if (best == null || s.position.maxScrollExtent > best.position.maxScrollExtent) best = s;
  }
  return best;
}

/// يمرّر القائمة الأساسية حتى يدخل [text] شجرة العناصر (القوائم الطويلة
/// تُبنى كسولاً: نصّ في أسفل الصفحة لا وجود له قبل التمرير إليه).
/// يعيد true إن وُجد النص (أصلاً أو بعد التمرير).
Future<bool> revealPageText(WidgetTester tester, String text, {double step = 300}) async {
  final f = find.text(text);
  if (f.evaluate().isNotEmpty) return true;
  final s = mainScroll(tester);
  if (s == null) return false;
  for (var i = 0; i < 60 && f.evaluate().isEmpty; i++) {
    s.position.jumpTo(s.position.pixels + step);
    await tester.pump(const Duration(milliseconds: 120));
  }
  return f.evaluate().isNotEmpty;
}

Future<void> tapAt(WidgetTester tester, Finder finder, {int settleMillis = 900, bool warnIfMissed = false}) async {
  await tester.runAsync(() async {
    try {
      final f = finder.first;
      final point = await reveal(tester, f);
      final ro = tester.element(f).renderObject;
      // ضغطة لا تصل إلى العنصر تُصمت على خلل أو تضغط شيئاً آخر: خطأ صريح
      if (ro != null && !hitReaches(tester, point, ro)) {
        throw StateError('الضغطة عند $point لا تصل إلى العنصر ${describeControl(tester, tester.widget(f))} — مغطّى أو خارج الشاشة؛ '
            'يعلوها: ${hitTop(tester, point)}');
      }
      // (بلا warnIfMissed: الفحص أعلاه أدق — يتحقق أن الضغطة تصل إلى العنصر نفسه)
      await tester.tapAt(point);
      await Future<void>.delayed(const Duration(milliseconds: 120));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await Future<void>.delayed(Duration(milliseconds: settleMillis));
      await rest(tester, rounds: 6);
    } catch (e) {
      // الاستثناء لا يعود إلى جسم الاختبار من runAsync — يُسجَّل ليُرى سببه
      // (وصف الباحث نفسه قد يرمي إذا لم يطابق عنصراً، فلا يُقيَّم هنا)
      final msg = 'tapAt(${finder.runtimeType}): $e';
      if (!callFailures.contains(msg)) callFailures.add(msg);
      rethrow;
    }
  });
}

Future<void> enterText(WidgetTester tester, Finder finder, String text) async {
  await tester.runAsync(() async {
    final f = finder.first;
    await reveal(tester, f);
    await tester.enterText(f, text);
    await tester.pump(const Duration(milliseconds: 120));
  });
}

/// لقطة PNG للشاشة الحالية (بالخط الحقيقي)
Future<File> shot(WidgetTester tester, String name, {double pixelRatio = 1}) async {
  final f = File('$kShotsDir/$name.png');
  await tester.runAsync(() async {
    await tester.pump();
    final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(kAuditRoot));
    final image = await boundary.toImage(pixelRatio: pixelRatio);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    await f.writeAsBytes(bytes!.buffer.asUint8List(), flush: true);
  });
  return f;
}

/// نص وصفي لعنصر تفاعلي (للسجل)
String describeControl(WidgetTester tester, Widget w) {
  String? textOf(Finder f) {
    final els = f.evaluate();
    for (final e in els) {
      final widget = e.widget;
      if (widget is Text && widget.data != null && widget.data!.trim().isNotEmpty) return widget.data!.trim();
      if (widget is Tooltip && widget.message != null) return widget.message!;
      if (widget is RichText) {
        final p = widget.text.toPlainText().trim();
        if (p.isNotEmpty) return p;
      }
    }
    return null;
  }

  String? label;
  if (w is Tooltip) label = w.message;
  label ??= textOf(find.descendant(of: find.byWidget(w), matching: find.byType(Text)));
  label ??= textOf(find.descendant(of: find.byWidget(w), matching: find.byType(RichText)));
  final icon = find.descendant(of: find.byWidget(w), matching: find.byType(Icon));
  String? iconName;
  if (icon.evaluate().isNotEmpty) iconName = '${(icon.evaluate().first.widget as Icon).icon}';
  final parts = <String>[
    w.runtimeType.toString(),
    if (label != null) '«$label»',
    if (iconName != null) iconName,
  ];
  return parts.join(' ');
}

/// العناصر القابلة للضغط الظاهرة على الشاشة الحالية
Finder tappables() => find.byWidgetPredicate((w) {
      if (w is IconButton || w is TextButton || w is ElevatedButton || w is OutlinedButton) return true;
      if (w is FloatingActionButton) return true;
      if (w is ListTile || w is CheckboxListTile || w is SwitchListTile || w is RadioListTile) return true;
      if (w is PopupMenuButton) return true;
      if (w is InkWell || w is GestureDetector) return true;
      return false;
    });

/// يسرد العناصر القابلة للضغط الظاهرة فعلاً (داخل حدود الشاشة)
List<String> listTappables(WidgetTester tester) {
  final out = <String>[];
  for (final e in tappables().evaluate()) {
    final rect = tester.getRect(find.byWidget(e.widget));
    if (rect.width < 4 || rect.height < 4) continue;
    if (rect.bottom < 0 || rect.top > tester.view.physicalSize.height) continue;
    out.add(describeControl(tester, e.widget));
  }
  return out;
}

/// ينفّذ إجراءً ما ويعيد ما تغيّر: خطأ الواجهة، تغيّر القاعدة، تغيّر الشاشة
Future<ChangeReport> act(
  WidgetTester tester,
  AuditDevice d,
  Future<void> Function() action, {
  String? shotBefore,
  String? shotAfter,
}) async {
  auditErrors.clear();
  final before = await d.fingerprint();
  await action();
  final after = await d.fingerprint();
  return ChangeReport(
    dbChanged: before != after,
    errors: List.of(auditErrors),
  );
}

class ChangeReport {
  ChangeReport({required this.dbChanged, required this.errors});
  final bool dbChanged;
  final List<String> errors;
}

/// مربّع الرسم الفعلي على الشاشة — من الزاويتين المتحوّلتين، لا من الزاوية
/// وحدها: الأيقونة المعكوسة لاتجاه RTL (Transform بمقياس −1) تُرجع من
/// localToGlobal(صفر) حافّتها اليمنى، فيظهر مربّعها منزاحاً بعرضها كاملاً
/// وتُحسب «متداخلة» مع النص الذي بجانبها (تدقيق v16.19: قياس مضلِّل)
Rect paintRect(RenderBox ro) {
  final tl = ro.localToGlobal(Offset.zero);
  final br = ro.localToGlobal(Offset(ro.size.width, ro.size.height));
  return Rect.fromPoints(tl, br);
}

/// نص كل ما هو ظاهر على الشاشة (للتحققات والسجل)
String visibleText(WidgetTester tester) {
  final out = <String>[];
  for (final e in find.byType(Text).evaluate()) {
    final w = e.widget as Text;
    final t = (w.data ?? w.textSpan?.toPlainText() ?? '').trim();
    if (t.isEmpty) continue;
    // الموضع من كائن الرسم نفسه: النص نفسه قد يتكرر في موضعين فيتعثر getRect
    final ro = e.renderObject;
    if (ro is! RenderBox || !ro.attached || !ro.hasSize) continue;
    final rect = paintRect(ro);
    if (rect.bottom < 0 || rect.top > tester.view.physicalSize.height) continue;
    out.add(t);
  }
  return out.join(' ¦ ');
}

/// حلقة قصوى: تضغط زر الرجوع حتى إغلاق الحوار/الورقة أو تصل [max] مرة
Future<void> back(WidgetTester tester, {int times = 1}) async {
  for (var i = 0; i < times; i++) {
    await tester.runAsync(() async {
      final nav = Navigator.of(tester.element(find.byType(Scaffold).first));
      nav.maybePop();
      await rest(tester, rounds: 6);
    });
  }
}

// ------------------------------------------------------------
// تدقيق تخطيط آلي — «عيون» الاختبار: يقيس من شجرة العناصر ما يمكن
// قياسه (مربعات الرموز، النصوص المختصرة، تداخل النصوص، أهداف اللمس
// الصغيرة، تجاوز حدود العرض، الخطوط الصغيرة، اتجاه النص).
// ------------------------------------------------------------
List<(int, int)> _coveredRanges = [];

void _loadCoverage() {
  if (_coveredRanges.isNotEmpty) return;
  final f = File('test/audit/fonts/coverage.txt');
  if (!f.existsSync()) return;
  for (final line in const LineSplitter().convert(f.readAsStringSync())) {
    final parts = line.trim().split('-');
    if (parts.length == 2) _coveredRanges.add((int.parse(parts[0], radix: 16), int.parse(parts[1], radix: 16)));
  }
}

bool _isEmoji(int cp) =>
    (cp >= 0x1F000 && cp <= 0x1FAFF) || cp == 0x200D || cp == 0xFE0F || (cp >= 0x2600 && cp <= 0x27BF) || cp == 0xA9 || cp == 0xAE || (cp >= 0x2190 && cp <= 0x21FF) || (cp >= 0x2B00 && cp <= 0x2BFF);

bool _hasGlyph(int cp) {
  if (cp <= 0x20 || cp == 0xA0 || cp == 0x200C || cp == 0x200E || cp == 0x200F || cp == 0x061C || cp == 0x202F || cp == 0xFEFF) return true;
  if (cp >= 0xE000 && cp <= 0xF8FF) return true; // أيقونات Material (منطقة الاستخدام الخاص)
  if (_coveredRanges.isEmpty) return true;
  var lo = 0, hi = _coveredRanges.length - 1;
  while (lo <= hi) {
    final mid = (lo + hi) ~/ 2;
    final r = _coveredRanges[mid];
    if (cp < r.$1) {
      hi = mid - 1;
    } else if (cp > r.$2) {
      lo = mid + 1;
    } else {
      return true;
    }
  }
  return false;
}

String _short(String s, [int n = 34]) {
  final t = s.replaceAll('\n', ' ').trim();
  return t.length <= n ? t : '${t.substring(0, n)}…';
}

bool _containsRect(Rect a, Rect b) =>
    b.left >= a.left - 0.5 && b.right <= a.right + 0.5 && b.top >= a.top - 0.5 && b.bottom <= a.bottom + 0.5;

/// نسبة مساحة [a] الواقعة داخل [b] (0..1)
double _covered(Rect a, Rect b) {
  final area = a.width * a.height;
  if (area <= 0) return 0;
  final inter = a.intersect(b);
  return inter.isEmpty ? 0 : (inter.width * inter.height) / area;
}

/// هل [e] داخل شجرة أحد العناصر [roots]؟
bool withinAny(Element e, Iterable<Element> roots) {
  for (final r in roots) {
    var inside = false;
    e.visitAncestorElements((a) {
      if (identical(a, r)) {
        inside = true;
        return false;
      }
      return true;
    });
    if (inside) return true;
  }
  return false;
}

/// الجزء المرئي فعلاً من مربّع [box] الذي يرسمه [ro]: تقاطعه مع الشاشة ومع
/// كل نوافذ العرض (Viewport) أسلافه — النص المتمرّر خارج نافذة العرض مقصوص
/// ولا يُرسم، وقياسه بموضعه العالمي وحده يوهم تداخلاً مع ما فوق الشاشة.
/// يعيد null إن لم يبقَ منه شيء ظاهر.
Rect? visiblePart(RenderObject ro, Rect box, Rect screen) {
  var region = screen;
  RenderObject? p = ro.parent;
  while (p != null) {
    if (p is RenderAbstractViewport) {
      // كل نافذة عرض في Flutter كائن صندوق (RenderViewport وما يرثه)
      final vp = p as RenderBox;
      if (vp.hasSize) {
        region = region.intersect(paintRect(vp));
        if (region.isEmpty) return null;
      }
    }
    p = p.parent;
  }
  final visible = box.intersect(region);
  return visible.isEmpty ? null : visible;
}

/// يعيد قائمة مشكلات التخطيط القابلة للقياس في الشاشة الحالية
List<String> layoutAudit(WidgetTester tester, {double minTarget = 40}) {
  _loadCoverage();
  final issues = <String>[];
  final screen = Offset.zero & tester.view.physicalSize;
  final paras = <Element>[];
  for (final e in find.byType(RichText).evaluate()) {
    paras.add(e);
  }

  // طبقات العرض: الصفحة 0، الحوار 1، الورقة السفلية 2، التنبيه العابر 3 —
  // نصّان في طبقتين مختلفتين لا يُعدّان متداخلين (الصفحة خلف الحجاب المعتم
  // للحوار، والمحتوى تحت التنبيه العابر الذي يمرّ فوقه ثوانٍ بالتصميم)
  final dialogs = find.byType(Dialog).evaluate().toSet();
  final sheets = find.byType(BottomSheet).evaluate().toSet();
  final snackBars = find.byType(SnackBar).evaluate().toSet();
  // الشريط السفلي العائم شفاف فوق المحتوى المتمرّر بالتصميم — ما يمرّ خلفه
  // من نصوص الصفحة لا يُقاس عليه
  final docks = <Rect>[
    for (final e in find.byType(PremiumNavBar).evaluate()) tester.getRect(find.byWidget(e.widget)),
  ];

  final boxes = <(Rect, String, int)>[];
  final smallFonts = <String>[];
  final emojiOnly = <String>[];
  for (final e in paras) {
    final p = e.renderObject;
    if (p is! RenderParagraph) continue;
    final full = paintRect(p);
    if (!full.overlaps(screen) || full.width <= 0 || full.height <= 0) continue;
    final plain = p.text.toPlainText();
    if (plain.trim().isEmpty) continue;
    final visible = visiblePart(p, full, screen);
    if (visible == null) continue;
    final layer = withinAny(e, dialogs) ? 1 : (withinAny(e, sheets) ? 2 : (withinAny(e, snackBars) ? 3 : 0));
    if (layer == 0 && docks.any((dk) => _covered(visible, dk) >= 0.5)) continue;
    boxes.add((visible, plain, layer));

    // (أ) رموز لا يغطيها أي خط مسجَّل = مربعات
    final missing = <int>[];
    var emoji = 0;
    for (final r in plain.runes) {
      if (_isEmoji(r)) {
        emoji++;
        continue;
      }
      if (!_hasGlyph(r)) missing.add(r);
    }
    if (missing.isNotEmpty) {
      final sample = missing.take(4).map((c) => 'U+${c.toRadixString(16).toUpperCase()}').join(' ');
      issues.add('رمز بلا خط ($sample) في «${_short(plain)}»');
    } else if (emoji > 0 && plain.runes.length <= emoji + 1 && plain.runes.every((r) => _isEmoji(r) || r == 0x20)) {
      emojiOnly.add(plain.trim());
    }

    // (ب) خط صغير
    final size = p.text.style?.fontSize;
    if (size != null && size < 10) smallFonts.add('${size.toStringAsFixed(1)} «${_short(plain, 20)}»');

    // (ج) تجاوز حدود العرض (المربع الكامل قبل القصّ)
    if (full.left < -1 || full.right > screen.right + 1) {
      issues.add('نص خارج حدود العرض ${full.left.toStringAsFixed(0)}..${full.right.toStringAsFixed(0)} «${_short(plain, 24)}»');
    }
  }

  // (د) تداخل نصين (تقاطع كبير بين مربعين مختلفين لا يحتوي أحدهما الآخر)
  for (var i = 0; i < boxes.length; i++) {
    for (var j = i + 1; j < boxes.length; j++) {
      final (a, ta, la) = boxes[i];
      final (b, tb, lb) = boxes[j];
      if (la != lb) continue;
      final inter = a.intersect(b);
      if (inter.isEmpty) continue;
      if (_containsRect(a, b) || _containsRect(b, a)) continue;
      final smaller = a.width * a.height < b.width * b.height ? a : b;
      final ratio = (inter.width * inter.height) / (smaller.width * smaller.height);
      if (ratio > 0.35) issues.add('تداخل نصوص (${(ratio * 100).toStringAsFixed(0)}%): «${_short(ta, 18)}» × «${_short(tb, 18)}»');
    }
  }

  // (هـ) أهداف لمس صغيرة ظاهرة (غير محتواة في هدف أكبر)
  final targets = <(Rect, String)>[];
  for (final e in tappables().evaluate()) {
    final rect = tester.getRect(find.byWidget(e.widget));
    if (rect.width < 2 || rect.height < 2) continue;
    if (!rect.overlaps(screen)) continue;
    targets.add((rect, describeControl(tester, e.widget)));
  }
  final small = <String>[];
  for (final (r, label) in targets) {
    final m = r.width < r.height ? r.width : r.height;
    if (m >= minTarget) continue;
    final insideBigger = targets.any((o) {
      final (orr, _) = o;
      final om = orr.width < orr.height ? orr.width : orr.height;
      return om >= 44 && orr.contains(r.topLeft) && orr.contains(r.bottomRight) && orr != r;
    });
    if (!insideBigger) small.add('${r.width.toStringAsFixed(0)}×${r.height.toStringAsFixed(0)} ${_short(label, 26)}');
  }

  // (و) عناصر تفاعلية خارج حدود العرض
  for (final (r, label) in targets) {
    if (r.left < -1 || r.right > screen.right + 1) issues.add('عنصر تفاعلي خارج حدود العرض «${_short(label, 24)}»');
  }

  // (ز) اتجاه النص
  var ltr = 0;
  for (final e in find.byType(Directionality).evaluate()) {
    if ((e.widget as Directionality).textDirection == TextDirection.ltr) ltr++;
  }
  if (ltr > 0) issues.add('عناصر باتجاه LTR: $ltr');

  final out = <String>[...issues];
  out.add('ملخص: نصوص ظاهرة ${boxes.length}، أهداف لمس صغيرة ${small.length}');
  if (small.isNotEmpty) out.add('أهداف صغيرة: ${small.take(12).join(' | ')}');
  if (smallFonts.isNotEmpty) out.add('خطوط أصغر من 10: ${smallFonts.take(8).join(' | ')}');
  if (emojiOnly.isNotEmpty) out.add('إيموجي فقط (لا يُرسم في بيئة الاختبار): ${emojiOnly.take(6).join(' | ')}');
  return out;
}
