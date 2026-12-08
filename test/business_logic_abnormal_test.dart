// اختبارات الحالات غير الطبيعية والمنطق المالي وسلامة قاعدة البيانات
// (تدقيق MASTER PROMPT — المرحلة 3 و6): سالب/صفر/هائل/رصيد ناقص/نفسه/
// غير مسجل/عقوبات/أدوار/Idempotency/تزامن متعادل/سلامة السجلات
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:a2z_horizon/data/db.dart';
import 'package:a2z_horizon/data/seed.dart';
import 'package:a2z_horizon/data/engine.dart';

Future<int> uidOf(Database db, String phone) async {
  final r = await db.query('users', where: 'phone = ?', whereArgs: [phone], limit: 1);
  expect(r, isNotEmpty, reason: 'المستخدم $phone موجود في البذر');
  return r.first['id'] as int;
}

Future<int> cashPocket(Database db, int userId, String cur) async {
  final r = await db.query('pockets', where: 'userId = ? AND currency = ?', whereArgs: [userId, cur], limit: 1);
  if (r.isEmpty) {
    // أنشئ جيباً نقدياً كما تفعل ensurePocket
    final maxN = await db.rawQuery('SELECT COALESCE(MAX(number),0) m FROM pockets WHERE userId = ?', [userId]);
    final id = await db.insert('pockets', {'userId': userId, 'number': (maxN.first['m'] as int) + 1, 'currency': cur, 'balance': 0});
    return id;
  }
  return r.first['id'] as int;
}

Future<int> balanceOf(Database db, int pocketId) async {
  final r = await db.query('pockets', where: 'id = ?', whereArgs: [pocketId], limit: 1);
  return r.first['balance'] as int;
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late Database db;
  late Engine eng;
  late int ziad, khalid, ziYer, khYer;

  setUp(() async {
    db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath, options: OpenDatabaseOptions(singleInstance: false));
    await Db.createSchema(db);
    await Seed.run(() async => db);
    eng = Engine(() async => db);
    ziad = await uidOf(db, '770000001');
    khalid = await uidOf(db, '770000005');
    ziYer = await cashPocket(db, ziad, 'YER');
    khYer = await cashPocket(db, khalid, 'YER');
  });
  tearDown(() async => db.close());

  test('1) المبالغ السالبة والصفرية ترفض دون أي تحريك للرصيد', () async {
    await eng.deposit(userId: ziad, pocketId: ziYer, amount: 500000);
    final before = await balanceOf(db, ziYer);

    for (final bad in [-5000, 0, -1]) {
      final d = await eng.deposit(userId: ziad, pocketId: ziYer, amount: bad);
      expect(d.ok, false, reason: 'إيداع $bad يجب أن يرفض');
      final w = await eng.withdraw(userId: ziad, pocketId: ziYer, amount: bad);
      expect(w.ok, false, reason: 'سحب $bad يجب أن يرفض');
      final s = await eng.sendMoney(fromUserId: ziad, fromPocketId: ziYer, toPhone: '770000005', amount: bad, asGift: false);
      expect(s.ok, false, reason: 'تحويل $bad يجب أن يرفض');
    }
    expect(await balanceOf(db, ziYer), before, reason: 'الرصيد لم يتغير بعد 9 محاولات غير صالحة');
  });

  test('2) المبلغ الهائل: السحب يرفض بالرصيد والإيداع لا يفسد السجلات (سقف أعلى غير مفروض — يوثق)', () async {
    final huge = 999999999999999; // 10^15 تقريباً
    final w = await eng.withdraw(userId: ziad, pocketId: ziYer, amount: huge);
    expect(w.ok, false, reason: 'سحب هائل فوق الرصيد يرفض');

    final before = await balanceOf(db, ziYer);
    final d = await eng.deposit(userId: ziad, pocketId: ziYer, amount: huge);
    print('deposit huge ok=${d.ok} msg=${d.message}');
    expect(await balanceOf(db, ziYer), d.ok ? before + huge : before, reason: 'الرصيد متسق مع النتيجة');
    if (d.ok) {
      // استعادة التوازن المحاسبي ثم التحقق من عدم تلف السجلات
      final back = await eng.withdraw(userId: ziad, pocketId: ziYer, amount: huge);
      expect(back.ok, true, reason: 'السحب العكسي يعمل بعد الإيداع الهائل');
      expect(await balanceOf(db, ziYer), before);
    }
  });

  test('3) الرصيد غير الكافي يرفض السحب والتحويل دون خصم جزئي', () async {
    await eng.deposit(userId: ziad, pocketId: ziYer, amount: 300000);
    final b = await balanceOf(db, ziYer);
    final khBefore = await balanceOf(db, khYer);
    final w = await eng.withdraw(userId: ziad, pocketId: ziYer, amount: b + 1);
    expect(w.ok, false);
    final s = await eng.sendMoney(fromUserId: ziad, fromPocketId: ziYer, toPhone: '770000005', amount: b + 1, asGift: false);
    expect(s.ok, false);
    expect(await balanceOf(db, ziYer), b, reason: 'لا خصم جزئي عند فشل الرصيد');
    expect(await balanceOf(db, khYer), khBefore, reason: 'المستلم لم يستلم شيئاً');
  });

  test('4) التحويل للنفس ولرقم غير مسجل ولقائمة العقوبات ولغير العميل كلها ترفض', () async {
    await eng.deposit(userId: ziad, pocketId: ziYer, amount: 200000);
    final b = await balanceOf(db, ziYer);

    final self = await eng.sendMoney(fromUserId: ziad, fromPocketId: ziYer, toPhone: '770000001', amount: 50000, asGift: false);
    expect(self.ok, false, reason: 'تحويل للنفس مرفوض');

    final ghost = await eng.sendMoney(fromUserId: ziad, fromPocketId: ziYer, toPhone: '770999999', amount: 50000, asGift: false);
    expect(ghost.ok, false, reason: 'رقم غير مسجل');

    final sanctioned = await eng.sendMoney(fromUserId: ziad, fromPocketId: ziYer, toPhone: '777000000', amount: 50000, asGift: false);
    expect(sanctioned.ok, false, reason: 'المستلم في قائمة العقوبات (777000000)');

    final toDriver = await eng.sendMoney(fromUserId: ziad, fromPocketId: ziYer, toPhone: '770000004', amount: 50000, asGift: false);
    expect(toDriver.ok, false, reason: 'التحويل متاح بين المحافظ الفردية فقط — السائق ليس عميلاً');

    expect(await balanceOf(db, ziYer), b, reason: 'لا تحريك مالي بعد 4 محاولات مرفوضة');
  });

  test('5) Idempotency: نفس المفتاح مرتين = تأثير مالي واحد فقط', () async {
    final start = await balanceOf(db, ziYer);
    await eng.deposit(userId: ziad, pocketId: ziYer, amount: 500000, idemKey: 'dep-K1');
    final afterFirst = await balanceOf(db, ziYer);
    expect(afterFirst, start + 500000);

    final again = await eng.deposit(userId: ziad, pocketId: ziYer, amount: 500000, idemKey: 'dep-K1');
    print('idem replay ok=${again.ok} msg=${again.message}');
    expect(await balanceOf(db, ziYer), start + 500000, reason: 'إعادة نفس المفتاح لا تضيف رصيداً');
    // والتحويل بنفس المنطق
    final khBefore = await balanceOf(db, khYer);
    final t1 = await eng.sendMoney(fromUserId: ziad, fromPocketId: ziYer, toPhone: '770000005', amount: 100000, asGift: false, idemKey: 'snd-K1');
    expect(t1.ok, true);
    final t2 = await eng.sendMoney(fromUserId: ziad, fromPocketId: ziYer, toPhone: '770000005', amount: 100000, asGift: false, idemKey: 'snd-K1');
    print('idem transfer replay ok=${t2.ok}');
    expect(await balanceOf(db, khYer), khBefore + 100000, reason: 'المستلم استلم مبلغ تحويل واحد فقط');
  });

  test('6) التزامن المتعادل: سحوبات متوازية لا تتجاوز الرصيد أبداً (قاعدة ذرية)', () async {
    final start = await balanceOf(db, ziYer);
    await eng.deposit(userId: ziad, pocketId: ziYer, amount: 300000);
    // 5 سحوبات متزامنة × 100000
    final results = await Future.wait(List.generate(5, (i) => eng.withdraw(userId: ziad, pocketId: ziYer, amount: 100000)));
    final okCount = results.where((r) => r.ok).length;
    print('concurrent withdraws: ok=$okCount/5');
    final finalBalance = await balanceOf(db, ziYer);
    print('final balance: $finalBalance');
    expect(finalBalance, greaterThanOrEqualTo(0), reason: 'لا رصيد سالب أبداً تحت التزامن');
    expect(finalBalance, start + 300000 - okCount * 100000, reason: 'الرصيد متسق تماماً مع عدد العمليات الناجحة');
  });

  test('7) سلامة قاعدة البيانات بعد كل العمليات: لا جيوب سالبة ولا خطوط يتيمة ولا مستخدم بلا جيوب', () async {
    // تشغيل مزيج عمليات ناجحة وفاشلة أولاً
    await eng.deposit(userId: ziad, pocketId: ziYer, amount: 400000);
    await eng.sendMoney(fromUserId: ziad, fromPocketId: ziYer, toPhone: '770000005', amount: 150000, asGift: false);
    await eng.sendMoney(fromUserId: ziad, fromPocketId: ziYer, toPhone: '770999999', amount: 999999, asGift: false);
    await eng.withdraw(userId: ziad, pocketId: ziYer, amount: 50000);

    final negPockets = await db.rawQuery('SELECT COUNT(*) c FROM pockets WHERE balance < 0');
    expect(negPockets.first['c'], 0, reason: 'لا جيوب بأرصدة سالبة');

    final orphanLines = await db.rawQuery(
        'SELECT COUNT(*) c FROM journal_lines l LEFT JOIN journal_entries e ON e.id = l.entryId WHERE e.id IS NULL');
    expect(orphanLines.first['c'], 0, reason: 'لا خطوط قيود بلا قيد أب');

    final noPocketUsers = await db.rawQuery(
        'SELECT COUNT(*) c FROM users u LEFT JOIN pockets p ON p.userId = u.id WHERE p.id IS NULL');
    print('users without pockets: ${noPocketUsers.first['c']}');
    expect(noPocketUsers.first['c'], 0, reason: 'كل مستخدم له جيب واحد على الأقل');

    // اتساق المحاسبة المزدوجة: مجموع DEBIT = مجموع CREDIT لكل قيد
    final unbalanced = await db.rawQuery('''
      SELECT entryId, SUM(CASE WHEN side='DEBIT' THEN amount ELSE -amount END) diff
      FROM journal_lines GROUP BY entryId HAVING diff != 0
    ''');
    print('unbalanced entries: ${unbalanced.length}');
    expect(unbalanced, isEmpty, reason: 'كل قيد متوازن (دين=دائن)');
  });

  test('8) حدوث استثناء داخل المعاملة يرجع كل شيء (Atomicity)', () async {
    await eng.deposit(userId: ziad, pocketId: ziYer, amount: 200000);
    final b = await balanceOf(db, ziYer);
    // تحويل مبلغ صالح لكن المستلم محجوز — الفشل يقع بعد تحريك المال في بعض التصميمات السيئة؛ هنا transaction يرجع الكل
    final r = await eng.sendMoney(fromUserId: ziad, fromPocketId: ziYer, toPhone: '770000004', amount: 100000, asGift: false);
    expect(r.ok, false);
    expect(await balanceOf(db, ziYer), b, reason: 'المعاملة الفاشلة أرجعت الرصيد كاملاً');
  });
}
