// ============================================================
// A2Z HORIZON — اختبار الانحدار v16.28
// (١) إصلاح شاشة التسوق الفارغة: بلا دوام محفوظ = مفتوح دائماً
// (٢) ميزات التعديلات الأخيرة: مكاتب التوصيل، عروض الباقات، الإعلانات،
//     محادثات المتجر — كلها على قاعدة مبذرة كاملة (السوق 7 متاجر/55 منتجاً)
// ============================================================
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:a2z_horizon/data/db.dart';
import 'package:a2z_horizon/data/seed.dart';
import 'package:a2z_horizon/data/repos.dart';
import 'package:a2z_horizon/data/models.dart';

void main() {
  test('v16.28 إصلاح السوق: المتاجر بلا دوام محفوظ مفتوحة دائماً وتظهر منتجاتها', () async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final rawDb = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    await Db.createSchema(rawDb);
    Db.inject(rawDb);
    await Seed.run(() async => rawDb);

    final repo = Repo(Db.instance);

    // (١) الجوهر: hoursJson فارغ → مفتوح الآن مهما كان الوقت
    // (قبل الإصلاح كان يطبق دواماً وهمياً 08:00-22:00 فيختفي السوق كله مساءً)
    for (final s in await repo.stores()) {
      if (s.hoursJson.trim().isEmpty) {
        expect(s.openByHours, isTrue, reason: 'المتجر ${s.name} بلا دوام محفوظ يجب أن يكون مفتوحاً دائماً');
      }
    }

    // (٢) السوق يعيد متاجر ومنتجات
    final stores = await repo.stores();
    final products = await repo.allMarketProducts();
    expect(stores.where((s) => s.active && s.openByHours).length, greaterThanOrEqualTo(7),
        reason: 'متاجر السوق المفترض ظهورها');
    expect(products.length, greaterThanOrEqualTo(50), reason: 'منتجات السوق');

    // (٣) ميزات التعديلات الأخيرة على القاعدة المبذرة (البذرة لا تنشئ
    // حملات إعلانية — محركها يُختبر في client_v1625_features_test)
    expect((await repo.deliveryOffices(activeOnly: true)).length, greaterThanOrEqualTo(3),
        reason: 'مكاتب توصيل المنصة');
    expect((await repo.allActiveOffers()).isNotEmpty, isTrue, reason: 'عروض الباقات النشطة');

    // (٤) دوام حقيقي محفوظ يُحترم: 08:00→22:00 مع الوقت الحالي
    final real = StoreHours.parse('{"from":"08:00","to":"22:00"}');
    expect(real.isOpenNow(DateTime(2026, 1, 1, 12)), isTrue, reason: 'داخل الدوام = مفتوح');
    expect(real.isOpenNow(DateTime(2026, 1, 1, 23)), isFalse, reason: 'خارج الدوام = مغلق');
    // (٥) always:true مفتوح دوماً
    final always = StoreHours.parse('{"always":true}');
    expect(always.isOpenNow(DateTime(2026, 1, 1, 3)), isTrue);

    await rawDb.close();
  });
}
