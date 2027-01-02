// ============================================================
// تدقيق جيوب العميل عند التسجيل المحلي وعند فتح القاعدة — قاعدة حقيقية
// في الذاكرة بلا واجهة؛ النتيجة تُقرأ من الصفوف نفسها لا من رسائل الشاشة.
// الخلفية: خطوة «ضمان وجود المحافظ الثلاث» في db.dart (_migrateSafe، تعمل
// عند كل فتح للقاعدة) كانت تحمل أرصدة جاهزة (250,000 ر.ي / 5,000 ر.س /
// 1,250 دولار) وتفحص العملة ثم تُدرج برقم جيب ثابت (1/2/3) يشغله جيب قائم.
// ============================================================
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:a2z_horizon/core/constants.dart' show Acct, Countries;
import 'package:a2z_horizon/data/db.dart';
import 'package:a2z_horizon/data/engine.dart';

/// عملات الجيوب الثلاثة المنتظرة لكل بلد إقامة (ترتيب أرقام الجيوب 1→3):
/// عملة البلد + الريال السعودي (أو اليمني إن كانت عملة البلد الريال) +
/// الدولار (أو اليمني إن كانت عملة البلد الدولار — كان العميل الأمريكي
/// يحصل على جيبين بالدولار وبلا جيب يمني).
const Map<String, List<String>> kExpectedWallets = {
  'YE': ['YER', 'SAR', 'USD'],
  'SA': ['SAR', 'YER', 'USD'],
  'AE': ['AED', 'SAR', 'USD'],
  'EG': ['EGP', 'SAR', 'USD'],
  'US': ['USD', 'SAR', 'YER'],
};

/// قاعدة جديدة كما تُفتح على الجهاز: المخطط ثم خطوات الترحيل الآمن
Future<Database> freshDb() async {
  final db = await databaseFactoryFfi.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(singleInstance: false),
  );
  await Db.createSchema(db);
  await Db.runSafeMigrationsForTest(db);
  return db;
}

Future<int> registerClient(Database db, String country, String phone) async {
  final r = await Engine(() async => db).register(
    name: 'عميل $country',
    username: 'u_$phone',
    phone: phone,
    password: 'Client#2026',
    asMerchant: false,
    country: country,
  );
  expect(r.ok, isTrue, reason: 'التسجيل المحلي ينجح ($country): ${r.message}');
  final rows = await db.query('users', where: 'phone = ?', whereArgs: [phone]);
  return rows.single['id'] as int;
}

Future<List<Map<String, Object?>>> pocketsOf(Database db, int uid) =>
    db.query('pockets', where: 'userId = ?', whereArgs: [uid], orderBy: 'number');

/// صورة الجيوب «رقم:عملة:رصيد» مرتبة بالرقم — تُطبع في السجل كدليل
Future<String> layout(Database db, int uid) async {
  final rows = await pocketsOf(db, uid);
  return rows.map((r) => '${r['number']}:${r['currency'] ?? '-'}:${r['balance']}').join(', ');
}

List<String> currenciesOf(List<Map<String, Object?>> rows) =>
    rows.map((r) => r['currency'] as String?).whereType<String>().toList();

int totalOf(List<Map<String, Object?>> rows) =>
    rows.fold<int>(0, (a, r) => a + ((r['balance'] as int?) ?? 0));

/// مجموع أرصدة جيوب العملاء بعملة معينة (ما يظهر للمستخدم)
Future<int> pocketSum(Database db, String cur) async {
  final r = await db.rawQuery(
      'SELECT COALESCE(SUM(p.balance), 0) AS v FROM pockets p JOIN users u ON u.id = p.userId '
      "WHERE u.role = 'CLIENT' AND p.currency = ?",
      [cur]);
  return (r.first['v'] as int?) ?? 0;
}

/// أمانة عملاء — كاش (2101) بعملة معينة في دفتر القيود: الدائن ناقص المدين.
/// كل حركة على جيب عميل تُقيد مقابلها، فيجب أن يساوي هذا المجموع أرصدة الجيوب.
Future<int> liability(Database db, String cur) async {
  final r = await db.rawQuery(
      "SELECT COALESCE(SUM(CASE WHEN side = 'CREDIT' THEN amount ELSE -amount END), 0) AS v "
      'FROM journal_lines WHERE accountCode = ? AND currency = ?',
      [Acct.clientCash, cur]);
  return (r.first['v'] as int?) ?? 0;
}

void main() {
  setUpAll(sqfliteFfiInit);

  test('W1 التسجيل المحلي في خمس دول ثم إعادة فتح القاعدة مرتين: ثلاثة جيوب بعملات مختلفة وبلا أي رصيد', () async {
    for (final c in Countries.all) {
      final db = await freshDb();
      final uid = await registerClient(db, c, '77200000${Countries.all.indexOf(c)}');
      final afterRegister = await layout(db, uid);
      // إغلاق التطبيق وفتحه مرتين: خطوات الترحيل تعمل عند كل فتح
      await Db.runSafeMigrationsForTest(db);
      await Db.runSafeMigrationsForTest(db);
      final afterReopen = await layout(db, uid);
      debugPrint('[W1 $c] بعد التسجيل: $afterRegister');
      debugPrint('[W1 $c] بعد فتحين: $afterReopen');

      final rows = await pocketsOf(db, uid);
      final curs = currenciesOf(rows);
      expect(totalOf(rows), 0, reason: '$c: فتح القاعدة لا يمنح رصيداً');
      expect(curs.toSet().length, curs.length, reason: '$c: لا جيبين بعملة واحدة');
      expect(curs, kExpectedWallets[c], reason: '$c: عملات الجيوب الثلاثة');
      expect(await pocketSum(db, 'YER'), await liability(db, 'YER'), reason: '$c: جيوب اليمني تطابق دفتر الأمانة');
      expect(await pocketSum(db, 'USD'), await liability(db, 'USD'), reason: '$c: جيوب الدولار تطابق دفتر الأمانة');
      await db.close();
    }
  });

  test('W2 جدول جيوب بلا قيد التفرّد (قاعدة أُنشئت بمخطط أقدم): الفتح يضيف الجيب الناقص برصيد صفر', () async {
    final db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    // نفس أعمدة الجدول الحالية بلا UNIQUE(userId, number)
    await db.execute('''CREATE TABLE pockets (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        userId INTEGER NOT NULL,
        number INTEGER NOT NULL,
        currency TEXT,
        balance INTEGER NOT NULL DEFAULT 0)''');
    await Db.createSchema(db);
    await Db.runSafeMigrationsForTest(db);
    // صفات عميل أمريكي كما خزّنها الإصدار السابق (قبل إصلاح التسجيل): جيبان
    // بالدولار وبلا جيب يمني — الحالة التي كان الفتح يضيف فيها الرصيد الجاهز
    final uid = await db.insert('users', {
      'username': 'u_772000019',
      'phone': '772000019',
      'password': 'x',
      'name': 'عميل أمريكي قديم',
      'role': 'CLIENT',
      'status': 'ACTIVE',
      'kyc': 'UNVERIFIED',
      'country': 'US',
      'avatar': '👤',
      'createdAt': DateTime.now().toIso8601String(),
    });
    for (final p in [
      [1, 'USD'],
      [2, 'SAR'],
      [3, 'USD'],
    ]) {
      await db.insert('pockets', {'userId': uid, 'number': p[0], 'currency': p[1], 'balance': 0});
    }
    debugPrint('[W2] قبل الفتح: ${await layout(db, uid)}');
    await Db.runSafeMigrationsForTest(db);
    debugPrint('[W2] بعد الفتح: ${await layout(db, uid)}');
    await Db.runSafeMigrationsForTest(db);
    debugPrint('[W2] بعد فتح ثانٍ: ${await layout(db, uid)}');

    final rows = await pocketsOf(db, uid);
    expect(totalOf(rows), 0, reason: 'لا رصيد يُنشأ عند فتح القاعدة');
    expect(rows.firstWhere((r) => r['currency'] == 'YER')['balance'], 0, reason: 'الجيب اليمني الناقص أُضيف برصيد صفر');
    expect(await pocketSum(db, 'YER'), await liability(db, 'YER'));
    expect(rows.length, 4, reason: 'تكرار الفتح لا يضيف جيباً جديداً');
    await db.close();
  });

  test('W4 عميل قديم سُجِّل ببلد أمريكا قبل الإصلاح (جيبان بالدولار): الفتح يضيف الجيب اليمني برصيد صفر ولا يمسّ جيب المعادن', () async {
    final db = await freshDb();
    // صفات كما خزّنها الإصدار السابق: جيب 1 دولار، جيب 2 ريال، جيب 3 دولار،
    // وجيب المعادن (4) بلا عملة أنشأته صفحة المحفظة
    final uid = await db.insert('users', {
      'username': 'u_772000031',
      'phone': '772000031',
      'password': 'x',
      'name': 'عميل أمريكي قديم',
      'role': 'CLIENT',
      'status': 'ACTIVE',
      'kyc': 'UNVERIFIED',
      'country': 'US',
      'avatar': '👤',
      'createdAt': DateTime.now().toIso8601String(),
    });
    for (final p in [
      [1, 'USD'],
      [2, 'SAR'],
      [3, 'USD'],
      [4, null],
    ]) {
      await db.insert('pockets', {'userId': uid, 'number': p[0], 'currency': p[1], 'balance': 0});
    }
    await Db.runSafeMigrationsForTest(db);
    await Db.runSafeMigrationsForTest(db);
    debugPrint('[W4] بعد فتحين: ${await layout(db, uid)}');

    final rows = await pocketsOf(db, uid);
    expect(totalOf(rows), 0);
    expect(rows.firstWhere((r) => r['number'] == 4)['currency'], isNull, reason: 'الرقم 4 يبقى لجيب المعادن');
    expect(rows.firstWhere((r) => r['currency'] == 'YER')['balance'], 0, reason: 'الجيب اليمني الناقص أُضيف برصيد صفر');
    expect(rows.firstWhere((r) => r['currency'] == 'YER')['number'], 5);
    expect(rows.length, 5, reason: 'تكرار الفتح لا يضيف جيباً جديداً');
    expect(await pocketSum(db, 'YER'), await liability(db, 'YER'));
    await db.close();
  });

  test('W3 رصيد قائم يبقى بعد إعادة الفتح ويطابق دفتر الأمانة (إيداع حقيقي عبر المحرك)', () async {
    final db = await freshDb();
    final eng = Engine(() async => db);
    final uid = await registerClient(db, 'YE', '772000021');
    final yer = (await db.query('pockets', where: 'userId = ? AND currency = ?', whereArgs: [uid, 'YER'])).single;
    final usd = (await db.query('pockets', where: 'userId = ? AND currency = ?', whereArgs: [uid, 'USD'])).single;
    final d1 = await eng.deposit(userId: uid, pocketId: yer['id'] as int, amount: 50000);
    expect(d1.ok, isTrue, reason: d1.message);
    final d2 = await eng.deposit(userId: uid, pocketId: usd['id'] as int, amount: 7500);
    expect(d2.ok, isTrue, reason: d2.message);
    expect(await liability(db, 'YER'), 50000);
    expect(await liability(db, 'USD'), 7500);
    expect(await pocketSum(db, 'YER'), 50000);
    expect(await pocketSum(db, 'USD'), 7500);

    await Db.runSafeMigrationsForTest(db);
    debugPrint('[W3] بعد الإيداع والفتح: ${await layout(db, uid)}');
    final rows = await pocketsOf(db, uid);
    expect(rows.firstWhere((r) => r['currency'] == 'YER')['balance'], 50000, reason: 'الفتح لا يغيّر رصيداً قائماً');
    expect(rows.firstWhere((r) => r['currency'] == 'USD')['balance'], 7500);
    expect(currenciesOf(rows), kExpectedWallets['YE']);
    expect(await pocketSum(db, 'YER'), await liability(db, 'YER'));
    expect(await pocketSum(db, 'USD'), await liability(db, 'USD'));
    await db.close();
  });
}
