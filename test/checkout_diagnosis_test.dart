// ============================================================
// A2Z HORIZON — اختبار انحدار v16.28 (صفحة الدفع)
// الإصلاح: listPaymentMethods كان بلا whereArgs فيرمي استثناء يصعد
// إلى initState صفحة الدفع فيبتلع try واحدة مكاتب التوصيل كلها.
// + منع الانحدار: pfo/directPay استعلامات معطوبة بنفس النمط.
// ============================================================
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:a2z_horizon/data/db.dart';
import 'package:a2z_horizon/data/seed.dart';
import 'package:a2z_horizon/data/repos.dart';
import 'package:a2z_horizon/data/engine.dart';
import 'package:a2z_horizon/data/engine_finance.dart';

void main() {
  test('v16.28 إصلاح صفحة الدفع: قوائم التحميل الثلاث كلها ترجع بلا استثناءات', () async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final rawDb = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    await Db.createSchema(rawDb);
    // بيئة الإنتاج تُشغّل الترحيلات عند الفتح — هنا أيضاً (عمود ownerUserId يُضاف هنا)
    await Db.runSafeMigrationsForTest(rawDb);
    Db.inject(rawDb);
    await Seed.run(() async => rawDb);

    final eng = Engine(Db.instance);
    final fin = FinanceEngine(eng);
    final repo = Repo(Db.instance);

    final ziad = (await rawDb.rawQuery("SELECT id FROM users WHERE phone='770000001'")).first['id'] as int;

    // ١) الوسائل — كانت ترمي «Expected 1 parameters, got 0»
    final pms = await fin.listPaymentMethods(ziad);
    expect(pms, isA<List>());

    // ٢) سلات الإهداء — بعمود ownerUserId بعد الترحيلات كما في الإنتاج
    final gifts = await fin.myGiftBaskets(ziad);
    expect(gifts, isA<List>());

    // ٣) مكاتب التوصيل — الجوهر: يجب أن ترجع الثلاثة المبذرة
    final offices = await repo.deliveryOffices(activeOnly: true);
    expect(offices.length, greaterThanOrEqualTo(3), reason: 'مكاتب توصيل المنصة في صفحة الدفع');
    expect(offices.any((o) => o.name.contains('سبأ')), isTrue);

    // ٤) الاستعلامات المعطوبة الأخرى بنفس النمط — لا ترمي أبداً
    await fin.myDirectPays(ziad);
    await fin.pfoMyAllowees(ziad);
    await fin.pfoMyRequests(ziad);

    await rawDb.close();
  });
}
