// اختبار: مبدّل البوابات محصور بالدور — كل دور يرى لوحته فقط
// خالد التاجر (تجريبي) = عميل + مالك متجره فقط (لا كاشير ولا كابتن)
// + القواعد القديمة (v15.2.5) تُنظّف من الأدوار الزائدة
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:a2z_horizon/data/db.dart';
import 'package:a2z_horizon/data/seed.dart';

Future<List<String>> roleTypesOf(Database db, int userId) async {
  final rows = await db.query('merchant_roles', where: 'userId = ?', whereArgs: [userId]);
  return rows.map((r) => (r['roleType'] as String).toUpperCase()).toList()..sort();
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test('البذر الطازج: خالد تاجر فقط — OWNER على متجره دون كاشير/كابتن', () async {
    final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath, options: OpenDatabaseOptions(singleInstance: false));
    await Db.createSchema(db);
    await Seed.run(() async => db);

    final kh = await db.query('users', where: "phone = '770000005'", limit: 1);
    expect(kh, isNotEmpty, reason: 'حساب خالد موجود');
    final khId = kh.first['id'] as int;
    print('khalid: name=${kh.first['name']} role=${kh.first['role']}');

    final roles = await roleTypesOf(db, khId);
    print('khalid merchant_roles: $roles');
    expect(roles, ['OWNER'], reason: 'التاجر يرى بوابة التاجر فقط — بلا كاشير أو كابتن');

    // حسابات الأدوار المفردة الأخرى تبقى كما هي
    for (final pair in [{'phone': '770000002', 'role': 'OWNER'}, {'phone': '770000006', 'role': 'CASHIER'}, {'phone': '770000004', 'role': 'DRIVER'}]) {
      final u = await db.query('users', where: 'phone = ?', whereArgs: [pair['phone']], limit: 1);
      expect(u, isNotEmpty);
      final rt = await roleTypesOf(db, u.first['id'] as int);
      print('${u.first['name']}: $rt');
      expect(rt, [pair['role']], reason: 'كل دور يرى لوحته هو فقط');
    }

    final store = await db.query('stores', where: 'ownerId = ?', whereArgs: [khId]);
    print('khalid owned stores: ${store.map((s) => s['name']).toList()}');
    expect(store, isNotEmpty);
    await db.close();
  });

  test('القواعد القديمة (v15.2.5 بأدوار زائدة): التنظيف يبقي OWNER ويحذف CASHIER/DRIVER', () async {
    final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath, options: OpenDatabaseOptions(singleInstance: false));
    await Db.createSchema(db);
    await Seed.run(() async => db); // بذر نظيف

    // نحاكي قاعدة v15.2.5: نعيد زرع الأدوار الزائدة لخالد
    final kh = await db.query('users', where: "phone = '770000005'", limit: 1);
    final khId = kh.first['id'] as int;
    final horizon = await db.query('stores', where: "name = 'مطعم الأفق'", limit: 1);
    final wafa = await db.query('stores', where: "name = 'مركز الوفاء'", limit: 1);
    await db.insert('merchant_roles', {'storeId': horizon.first['id'], 'userId': khId, 'roleType': 'CASHIER'});
    await db.insert('merchant_roles', {'storeId': wafa.first['id'], 'userId': khId, 'roleType': 'DRIVER'});
    print('before cleanup: ${await roleTypesOf(db, khId)}');
    expect((await roleTypesOf(db, khId)).length, 3);

    // الاستدعاء الثاني يتخطى البذر الطازج ويمر عبر ensureSeedCompleteness
    await Seed.run(() async => db);

    final after = await roleTypesOf(db, khId);
    print('after cleanup: $after');
    expect(after, ['OWNER'], reason: 'الترقية تنظف الأدوار الزائدة ويبقي مالك متجره');
    await db.close();
  });
}
