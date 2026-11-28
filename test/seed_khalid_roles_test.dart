// اختبار: أدوار خالد التاجر (تجريبي) في البذر + مسار ensureSeedCompleteness
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:a2z_horizon/data/db.dart';
import 'package:a2z_horizon/data/seed.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test('البذر الطازج: خالد يملك OWNER + CASHIER + DRIVER ومتجره الخاص', () async {
    final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath, options: OpenDatabaseOptions(singleInstance: false));
    await Db.createSchema(db);
    await Seed.run(() async => db);

    final kh = await db.query('users', where: "phone = '770000005'", limit: 1);
    expect(kh, isNotEmpty, reason: 'حساب خالد موجود');
    final khId = kh.first['id'] as int;
    print('khalid: name=${kh.first['name']} id=$khId role=${kh.first['role']}');

    final roles = await db.query(
      'merchant_roles',
      where: 'userId = ?',
      whereArgs: [khId],
      orderBy: 'storeId, roleType',
    );
    for (final r in roles) {
      print('role: ${r['roleType']} @ storeId=${r['storeId']}');
    }
    print('OWNER count: ${roles.where((r) => r['roleType'] == 'OWNER').length}');
    print('CASHIER count: ${roles.where((r) => r['roleType'] == 'CASHIER').length}');
    print('DRIVER count: ${roles.where((r) => r['roleType'] == 'DRIVER').length}');

    final store = await db.query('stores', where: 'ownerId = ?', whereArgs: [khId]);
    print('khalid owned stores: ${store.map((s) => s['name']).toList()}');

    expect(roles.where((r) => r['roleType'] == 'OWNER'), isNotEmpty);
    expect(roles.where((r) => r['roleType'] == 'CASHIER'), isNotEmpty);
    expect(roles.where((r) => r['roleType'] == 'DRIVER'), isNotEmpty,
        reason: 'دور الكابتن يجب أن يُبذر ليظهر زر بوابة الكابتن');
    await db.close();
  });

  test('القواعد القديمة: ensureSeedCompleteness يرقّي خالد بنفس الأدوار', () async {
    final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath, options: OpenDatabaseOptions(singleInstance: false));
    await Db.createSchema(db);
    // قاعدة قديمة: نزرع ثم نحذف أدوار خالد لنحاكي قاعدة قبل الترقية
    await Seed.run(() async => db);
    final kh = await db.query('users', where: "phone = '770000005'", limit: 1);
    final khId = kh.first['id'] as int;
    await db.delete('merchant_roles', where: 'userId = ?', whereArgs: [khId]);
    await db.delete('stores', where: 'ownerId = ?', whereArgs: [khId]);

    // الاستدعاء الثاني يتخطى البذر الطازج ويمر عبر ensureSeedCompleteness
    await Seed.run(() async => db);

    final roles = await db.query('merchant_roles', where: 'userId = ?', whereArgs: [khId]);
    print('old-db roles after completeness: ${roles.map((r) => r['roleType']).toList()}');
    final renamed = await db.query('users', where: 'id = ?', whereArgs: [khId]);
    print('name after: ${renamed.first['name']}');
    expect(roles.where((r) => r['roleType'] == 'DRIVER'), isNotEmpty,
        reason: 'ترقية القواعد القديمة يجب أن تضيف دور الكابتن');
    await db.close();
  });
}
