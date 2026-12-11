// ============================================================
// هارنس التدقيق (v16.19) — يرفع التطبيق الحقيقي على قاعدة SQLite
// معزولة لكل «جهاز»، ينفّذ ضغطات فعلية على العناصر، يتحقق من القاعدة
// مباشرة (حَكَم مستقل)، ويصدّر لقطات PNG بالخط الحقيقي للفحص البصري.
//
// «الجهاز» = قاعدة بيانات + AppState + تفضيلات (رمز الجلسة). يمكن فتح
// جهازين في الاختبار نفسه لمحاكاة مستخدمين مختلفين: قبل كل إجراء يُستدعى
// activate() ليربط الجهاز الحالي بقاعدته وتفضيلاته.
// ============================================================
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
import 'package:a2z_horizon/data/db.dart';
import 'package:a2z_horizon/data/engine.dart' show hashPassword;
import 'package:a2z_horizon/data/models.dart';
import 'package:a2z_horizon/main.dart';
import 'package:a2z_horizon/state/app_state.dart';

/// منفذ مغلق على الجهاز نفسه: اتصال مرفوض فوراً = وضع عدم اتصال حقيقي
const String kOfflineBaseUrl = 'http://127.0.0.1:9/api';

/// عميل «عدم اتصال» حقيقي: كل طلب يُرفَض بخطأ اتصال (بلا كود استجابة) —
/// نفس ما يحدث عند انقطاع الشبكة على الهاتف.
ApiClient offlineClient() {
  final dio = Dio(BaseOptions(
    baseUrl: kOfflineBaseUrl,
    connectTimeout: ApiConfig.connectTimeout,
    receiveTimeout: ApiConfig.receiveTimeout,
    sendTimeout: ApiConfig.sendTimeout,
    responseType: ResponseType.json,
  ));
  dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
    handler.reject(DioException(
      requestOptions: options,
      type: DioExceptionType.connectionError,
      error: const SocketException('audit: offline'),
    ));
  }));
  return ApiClient(customDio: dio);
}

/// عميل متصل بخادم الاختبار المحلي الحقيقي
ApiClient liveClient() => ApiClient(baseUrl: kLocalServerUrl, debugLogging: false);
/// خادم الاختبار المحلي (Next.js dev) — يُشغَّل عبر scripts/backend_local.sh
const String kLocalServerUrl = 'http://127.0.0.1:3000/api';
const Size kPhone = Size(390, 844);
const Size kSmallPhone = Size(360, 640);
const Key kAuditRoot = ValueKey('audit_root');
const String kShotsDir = 'build/audit_shots';

/// أخطاء الواجهة الملتقطة أثناء الاختبار (تجاوزات، استثناءات البناء…)
final List<String> auditErrors = [];

/// يركّب مسجّل أخطاء الواجهة فوق معالج ربط الاختبار: الجولة تستمر بعد الخطأ
/// وتسجّله في [auditErrors] (تجاوزات، أخطاء تخطيط، استثناءات البناء) بدل
/// إسقاط الاختبار عند أول خطأ — ويجب على الاختبار التحقق من [auditErrors]
/// صراحة عند النهاية ثم استدعاء الدالة التي يعيدها لاستعادة المعالج.
void Function() installErrorRecorder() {
  final prev = FlutterError.onError;
  auditErrors.clear();
  FlutterError.onError = (details) {
    final text = details.exceptionAsString();
    if (text.contains('No MaterialLocalizations found')) return;
    auditErrors.add('${details.library ?? 'Flutter'}: $text');
  };
  return () => FlutterError.onError = prev;
}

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
  AuditDevice._(this.id, this.db, this.app, this.demoAccounts, {required this.baseUrl, this.token});

  final String id;
  final Database db;
  final AppState app;
  final List<Map<String, String>> demoAccounts;
  final String baseUrl;
  final String? token;

  bool get isOffline => baseUrl == kOfflineBaseUrl;

  /// يربط هذا الجهاز بقاعدته وتفضيلاته قبل أي إجراء (ضروري عند وجود
  /// أكثر من جهاز في الاختبار لأن Db/SharedPreferences مشتركة ثابتة).
  void activate() {
    Db.inject(db);
    SharedPreferences.setMockInitialValues({if (token != null) ApiConfig.tokenKey: token!});
    ApiClient.injectForTest(isOffline ? offlineClient() : (ApiClient(baseUrl: baseUrl, debugLogging: false)));
  }

  Future<List<Map<String, Object?>>> rows(String table, {String? where, List<Object?>? whereArgs, String? orderBy}) =>
      db.query(table, where: where, whereArgs: whereArgs, orderBy: orderBy);

  Future<Map<String, Object?>?> one(String table, {String? where, List<Object?>? whereArgs}) async {
    final r = await rows(table, where: where, whereArgs: whereArgs);
    return r.isEmpty ? null : r.first;
  }

  Future<int> count(String table, {String? where, List<Object?>? whereArgs}) async {
    final r = await db.query(table, columns: ['COUNT(*) AS c'], where: where, whereArgs: whereArgs);
    return (r.first['c'] as int?) ?? 0;
  }

  Future<List<Map<String, Object?>>> raw(String sql, [List<Object?>? args]) => db.rawQuery(sql, args);

  /// بصمة كاملة للقاعدة — أي تغيير في أي صف يغيّرها (لكشف الأزرار التي
  /// «لا تفعل شيئاً» ولا لبيانات محفوظة ظاهرياً)
  Future<String> fingerprint() async {
    final tables = await db.rawQuery("SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%' ORDER BY name");
    final out = StringBuffer();
    for (final t in tables) {
      final name = t['name'] as String;
      final rows = await db.rawQuery('SELECT * FROM "$name"');
      final norm = rows.map((r) => (r.keys.toList()..sort()).map((k) => '$k=${r[k]}').join('|')).toList()..sort();
      out.writeln('$name:${rows.length}:${norm.join('\n')}');
    }
    return sha256.convert(utf8.encode(out.toString())).toString();
  }

  /// صفوف جدول واحد كقائمة خرائط نصية (للمقارنة في السيناريوهات)
  Future<List<Map<String, String>>> tableText(String table, {String? where, List<Object?>? whereArgs}) async {
    final rows = await db.query(table, where: where, whereArgs: whereArgs);
    return rows.map((r) => {for (final k in r.keys) k: '${r[k]}'}).toList();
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
  SharedPreferences.setMockInitialValues({if (token != null) ApiConfig.tokenKey: token});
  ApiClient.markServerOnline();
  final app = AppState();
  await app.bootstrap();
  final row = userId != null
      ? (await db.query('users', where: 'id = ?', whereArgs: [userId])).single
      : (await db.query('users', where: 'role = ?', whereArgs: [role], orderBy: 'id')).first;
  await app.startLocalSessionForTest(User.fromMap(row));
  return AuditDevice._(id, db, app, List.of(app.demoAccounts), baseUrl: baseUrl, token: token)..activate();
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
  tester.view.physicalSize = viewport;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  // ربط الاختبار يمنع الشبكة الحقيقية (كل طلب يُردّ 400) — نعيد HttpClient
  // الحقيقي حتى تصل الأجهزة المتصلة إلى خادم الاختبار المحلي فعلاً
  HttpOverrides.global = null;
  d._pumped = true;
  d.activate();
  await tester.runAsync(() async {
    await tester.pumpWidget(RepaintBoundary(key: kAuditRoot, child: A2ZApp(appState: d.app)));
    await rest(tester);
  });
}

/// يمنح الشاشة وقتاً حقيقياً للاستعلامات والحركات (داخل runAsync)
Future<void> rest(WidgetTester tester, {int rounds = 12, int millis = 60}) async {
  for (var i = 0; i < rounds; i++) {
    await Future<void>.delayed(Duration(milliseconds: millis));
    await tester.pump(const Duration(milliseconds: 80));
  }
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> tapAt(WidgetTester tester, Finder finder, {int settleMillis = 900, bool warnIfMissed = false}) async {
  await tester.runAsync(() async {
    final f = finder.first;
    await tester.ensureVisible(f);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tap(f, warnIfMissed: warnIfMissed);
    await Future<void>.delayed(const Duration(milliseconds: 120));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await Future<void>.delayed(Duration(milliseconds: settleMillis));
    await rest(tester, rounds: 6);
  });
}

Future<void> enterText(WidgetTester tester, Finder finder, String text) async {
  await tester.runAsync(() async {
    await tester.ensureVisible(finder.first);
    await tester.enterText(finder.first, text);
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

/// نص كل ما هو ظاهر على الشاشة (للتحققات والسجل)
String visibleText(WidgetTester tester) {
  final out = <String>[];
  for (final e in find.byType(Text).evaluate()) {
    final w = e.widget as Text;
    final t = (w.data ?? w.textSpan?.toPlainText() ?? '').trim();
    if (t.isEmpty) continue;
    final rect = tester.getRect(find.byWidget(w));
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

/// يعيد قائمة مشكلات التخطيط القابلة للقياس في الشاشة الحالية
List<String> layoutAudit(WidgetTester tester, {double minTarget = 40}) {
  _loadCoverage();
  final issues = <String>[];
  final screen = Offset.zero & tester.view.physicalSize;
  final paras = <Element>[];
  for (final e in find.byType(RichText).evaluate()) {
    paras.add(e);
  }

  final boxes = <(Rect, String)>[];
  final smallFonts = <String>[];
  final emojiOnly = <String>[];
  for (final e in paras) {
    final p = e.renderObject;
    if (p is! RenderParagraph) continue;
    final box = p.localToGlobal(Offset.zero) & p.size;
    if (!box.overlaps(screen) || box.width <= 0 || box.height <= 0) continue;
    final plain = p.text.toPlainText();
    if (plain.trim().isEmpty) continue;
    boxes.add((box, plain));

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

    // (ج) تجاوز حدود العرض
    if (box.left < -1 || box.right > screen.right + 1) {
      issues.add('نص خارج حدود العرض ${box.left.toStringAsFixed(0)}..${box.right.toStringAsFixed(0)} «${_short(plain, 24)}»');
    }
  }

  // (د) تداخل نصين (تقاطع كبير بين مربعين مختلفين لا يحتوي أحدهما الآخر)
  for (var i = 0; i < boxes.length; i++) {
    for (var j = i + 1; j < boxes.length; j++) {
      final (a, ta) = boxes[i];
      final (b, tb) = boxes[j];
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
