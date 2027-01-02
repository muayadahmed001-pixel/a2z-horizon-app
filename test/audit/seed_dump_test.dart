// أداة تدقيق: تطبع مستخدمي البذور وأدوارهم ومتاجرهم (بلا كلمات مرور)
// التشغيل: flutter test test/audit/seed_dump_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:a2z_horizon/data/db.dart';
import 'package:a2z_horizon/data/seed.dart';

void main() {
  test('seed dump', () async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath, options: OpenDatabaseOptions(singleInstance: false));
    await Db.createSchema(db);
    await Db.runSafeMigrationsForTest(db);
    await Seed.run(() async => db);
    for (final u in await db.query('users', orderBy: 'id')) {
      final stores = await db.query('stores', where: 'ownerId = ?', whereArgs: [u['id']]);
      final roles = await db.rawQuery('SELECT r.roleType, r.storeId, s.name AS store FROM merchant_roles r LEFT JOIN stores s ON s.id = r.storeId WHERE r.userId = ?', [u['id']]);
      // ignore: avoid_print
      print('id=${u['id']} role=${u['role']} name=${u['name']} phone=${u['phone']} kyc=${u['kyc']} stores=${stores.map((s) => '#${s['id']} ${s['name']} (${s['type']})').join(', ')} roles=${roles.map((r) => '${r['roleType']}@${r['storeId']}:${r['store']}').join(', ')}');
    }
    for (final s in await db.query('stores', orderBy: 'id')) {
      final n = (await db.query('products', where: 'storeId = ?', whereArgs: [s['id']])).length;
      // ignore: avoid_print
      print('store #${s['id']} ${s['name']} owner=${s['ownerId']} type=${s['type']} parent=${s['parentId']} products=$n');
    }
    await db.close();
  });
}
