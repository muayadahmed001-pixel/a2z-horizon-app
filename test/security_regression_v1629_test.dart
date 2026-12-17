// ============================================================
// A2Z HORIZON — اختبار انحدار v16.29 (إصلاحات التدقيق الأمني)
// B2: إلغاء القسيمة يتطلب الملكية قبل أي مسار
// ============================================================
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:a2z_horizon/data/db.dart';
import 'package:a2z_horizon/data/seed.dart';
import 'package:a2z_horizon/data/repos.dart';
import 'package:a2z_horizon/data/engine.dart';
import 'package:a2z_horizon/data/engine_finance.dart';

Future<int> _mainBalance(Engine eng, int userId) async {
  final db = await Db.instance(); // Future<Database> — يُنتظر
  return db.transaction((txn) async => (await eng.mainPocket(txn, userId)).balance);
}

void main() {
  test('v16.29 B2: إلغاء قسيمة من مستخدم آخر يُرفض قبل أي قيد مالي', () async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final rawDb = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    await Db.createSchema(rawDb);
    await Db.runSafeMigrationsForTest(rawDb);
    Db.inject(rawDb);
    await Seed.run(() async => rawDb);

    final eng = Engine(Db.instance);
    final fin = FinanceEngine(eng);
    final repo = Repo(Db.instance);

    final ziad = (await rawDb.rawQuery("SELECT id FROM users WHERE phone='770000001'")).first['id'] as int;
    final sara = (await rawDb.rawQuery("SELECT id FROM users WHERE phone='770000003'")).first['id'] as int;

    // جيب زيد الرئيسي
    final ziadPockets = await repo.pockets(ziad);
    expect(ziadPockets, isNotEmpty, reason: 'جيوب زيد من البذرة');
    final ziadMain = ziadPockets.firstWhere((p) => p.number == 1, orElse: () => ziadPockets.first);

    // زيد يصدر قسيمة
    final vRes = await fin.createVoucher(
      issuerUserId: ziad,
      mode: 'RANDOM',
      amount: 100000,
      pocketId: ziadMain.id,
    );
    expect(vRes.ok, isTrue, reason: 'إصدار القسيمة');
    final vouchers = await fin.myVouchers(ziad);
    expect(vouchers, isNotEmpty);
    final vid = vouchers.first.id;

    final before = await _mainBalance(eng, ziad);
    final saraBefore = await _mainBalance(eng, sara);

    // سارة تحاول إلغاء قسيمة زيد — رفض فوري بلا أي قيد
    final hack = await fin.cancelVoucher(userId: sara, voucherId: vid);
    expect(hack.ok, isFalse, reason: 'لا يجوز إلغاء قسيمة الغير');
    expect(hack.message, contains('مُصدر القسيمة'));

    final afterHack = await _mainBalance(eng, ziad);
    final saraAfter = await _mainBalance(eng, sara);
    expect(afterHack, before, reason: 'رصيد المالك لم يتغير عند رفض إلغاء الغير');
    expect(saraAfter, saraBefore, reason: 'المهاجم لم يُقَد له شيء');

    // المالك يلغي — يعمل ويعاد المبلغ
    final okCancel = await fin.cancelVoucher(userId: ziad, voucherId: vid);
    expect(okCancel.ok, isTrue, reason: 'المالك يلغي قسيمته');
    final afterCancel = await _mainBalance(eng, ziad);
    expect(afterCancel, greaterThan(before), reason: 'عاد المبلغ لجيب المالك');

    await rawDb.close();
  });
}
