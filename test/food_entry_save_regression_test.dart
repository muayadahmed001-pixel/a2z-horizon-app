// ============================================================
// اختبارات انحدار إدخال المنتجات — v16.16.2 (إصلاح «تعذر الحفظ»)
// العطل الميداني: أجهزة الترقية (من ≤16.15) بلا عمود minOrderSteps وبلا
// جداول العروض/المعدِّلات — لأن الترحيل كان في createSchema (تثبيت جديد فقط).
// 1) التدفق الثلاثي الغذائي 🍔 كاملاً على قاعدة جديدة — حفظ وتسعير وظهور بالقسم
// 2) محاكاة جهاز ترقية قديم — بعد الترحيل الآمن الجديد: الحفظ الغذائي يعمل
//    والجداول الناقصة (merchant_offers/product_modifiers/minOrderSteps) تُرمم
// 3) المعالج الرسمي رباعي الخطوات على قاعدة الترقية نفسها — يعمل
// ============================================================
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:a2z_horizon/data/db.dart';
import 'package:a2z_horizon/data/repos.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  Future<(Database, Repo, int, int)> buildApp() async {
    final rawDb = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    await Db.createSchema(rawDb);
    Db.inject(rawDb);
    final repo = Repo(Db.instance);
    final merchantId = await rawDb.insert('users', {
      'username': 'merchant',
      'phone': '777110011',
      'password': 'x',
      'name': 'التاجر',
      'role': 'MERCHANT',
      'status': 'ACTIVE',
      'kyc': 'VERIFIED',
      'country': 'YE',
      'avatar': '🍔',
      'createdAt': DateTime.now().toIso8601String(),
    });
    final storeId = await rawDb.insert('stores', {
      'ownerId': merchantId,
      'name': 'مطعم الاختبار',
      'category': 'GENERAL',
      'emoji': '🍔',
      'type': 'HQ',
      'parentId': null,
      'status': 'ACTIVE',
      'isOpen': 1,
      'minFreeDelivery': 0,
      'rating': 4.5,
      'createdAt': DateTime.now().toIso8601String(),
    });
    return (rawDb, repo, merchantId, storeId);
  }

  const imgB64 =
      '/9j/4AAQSkZJRgABAQEAYABgAAD/2wBDAAgGBgcGBQgHBwcJCQgKDBQNDAsLDBkSEQ8IGRkaGxkhGREaHRocGiEhIyInHykyMjAwJB4kNDk5Njc6MjIO/f/tABQABQAAAAAAAAAAAAAAAAAAAAAL/wAARCAABAAEDAREAAhEBAxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JkggckUlBCgRLXnDUskCEyY2YhOwJHarry4jCR0Y2KSbG0+JyeqLS0vMjnHQkV2NjY3ODg/QDs5OTk6Ozs8PDw8PDw8PDw8PDw8PDw8PDw8PDw8PDw8PDw8PDw8PDw8PDw8PDw8PDw8PDw8P/wgARCAABAAEDAREAAhEBAxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/wD//g';

  test('① التدفق الثلاثي الغذائي 🍔 كاملاً — حفظ + كمية وفئة + تسعير + ظهور بالقسم', () async {
    final (rawDb, repo, merchantId, storeId) = await buildApp();
    final sectionId = await repo.ensureFoodSymbolSection(ownerId: merchantId, storeId: storeId);
    await repo.ensureFoodSymbolCategories(ownerId: merchantId, storeId: storeId, sectionId: sectionId);

    // الخطوة ① — بيانات المنتج (اسم + صورة + تكلفة إجبارية)
    final r1 = await repo.createFoodProductBasics(
      ownerId: merchantId,
      storeId: storeId,
      sectionId: sectionId,
      name: 'برجر لحم مشوي',
      images: ['data:image/jpeg;base64,$imgB64'],
      costPrice: 1200,
      desc: 'برجر لحم طازج',
    );
    expect(r1.ok, isTrue, reason: 'فشل الخطوة ①: ${r1.message}');
    final productId = r1.entityId!;

    // الخطوة ② — الوحدة والكمية والفئة وأقل كمية للطلب
    final cats = await repo.categoriesOfStore(storeId, sectionId: sectionId);
    final r2 = await repo.saveFoodProductLogistics(
      ownerId: merchantId,
      storeId: storeId,
      productId: productId,
      unit: 'وجبة',
      unitStep: 1.0,
      qtyUnits: 12,
      minOrderUnits: 2,
      categoryId: cats.isNotEmpty ? cats.first.id : null,
    );
    expect(r2.ok, isTrue, reason: 'فشل الخطوة ②: ${r2.message}');

    // الخطوة ③ — التسعير (يُفعّل المنتج)
    final r3 = await repo.saveFoodProductPricing(
      ownerId: merchantId,
      storeId: storeId,
      productId: productId,
      price: 2500,
    );
    expect(r3.ok, isTrue, reason: 'فشل الخطوة ③: ${r3.message}');

    // المنتج يظهر في قائمة القسم وبسعره ووحدته
    final list = await repo.productsBySection(storeId, sectionId);
    expect(list, isNotEmpty, reason: 'المنتج المُسعَّر لا يظهر في قائمة القسم');
    final p = list.first;
    expect(p.name, 'برجر لحم مشوي');
    expect(p.minOrderSteps, 2, reason: 'أقل كمية للطلب لم تُحفظ (عمود minOrderSteps)');
    await rawDb.close();
  });

  test('② جهاز ترقية قديم — عمود minOrderSteps وجداول العروض ناقصة، الترحيل الجديد يرممها والحفظ يعمل', () async {
    final (rawDb, repo, merchantId, storeId) = await buildApp();

    // إعادة جهاز التاجر إلى حالة إصدار ≤16.15: احذف ما كان غير موجود عنده
    await rawDb.execute('DROP TABLE IF EXISTS merchant_offers');
    await rawDb.execute('DROP TABLE IF EXISTS product_modifiers');
    await rawDb.execute('ALTER TABLE products DROP COLUMN minOrderSteps');

    // قبل الإصلاح كان الحفظ الغذائي يفشل هنا بصمت — الآن الترحيل يرمم كله
    await Db.runSafeMigrationsForTest(rawDb);

    final col = await rawDb.rawQuery(
        "SELECT name FROM pragma_table_info('products') WHERE name = 'minOrderSteps'");
    expect(col, isNotEmpty, reason: 'عمود minOrderSteps لم يُرمم بعد الترحيل');
    final offers = await rawDb.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='table' AND name='merchant_offers'");
    expect(offers, isNotEmpty, reason: 'جدول العروض لم يُرمم بعد الترحيل');

    // حفظ غذائي كامل على الجهاز المُرمم
    final sectionId = await repo.ensureFoodSymbolSection(ownerId: merchantId, storeId: storeId);
    final r = await repo.createFoodProductBasics(
      ownerId: merchantId,
      storeId: storeId,
      sectionId: sectionId,
      name: 'شاورما دجاج',
      images: ['data:image/jpeg;base64,$imgB64'],
      costPrice: 900,
    );
    expect(r.ok, isTrue, reason: 'فشل الحفظ الغذائي على جهاز الترقية المُرمم: ${r.message}');
    final r2 = await repo.saveFoodProductLogistics(
      ownerId: merchantId,
      storeId: storeId,
      productId: r.entityId!,
      unit: 'سندويش',
      unitStep: 1.0,
      qtyUnits: 8,
    );
    expect(r2.ok, isTrue, reason: 'فشل حفظ الكميات على جهاز الترقية: ${r2.message}');
    await rawDb.close();
  });

  test('③ المعالج الرسمي رباعي الخطوات على جهاز الترقية المُرمم — يعمل ويظهر بالقسم', () async {
    final (rawDb, repo, merchantId, storeId) = await buildApp();
    await rawDb.execute('ALTER TABLE products DROP COLUMN minOrderSteps');
    await Db.runSafeMigrationsForTest(rawDb);

    final sec = await repo.upsertSection(ownerId: merchantId, storeId: storeId, name: 'الطعام والوجبات', emoji: '🍔', kind: 'FOOD');
    expect(sec.ok, isTrue, reason: 'فشل إنشاء القسم: ${sec.message}');
    final secRow = await rawDb.query('store_sections', where: 'storeId = ?', whereArgs: [storeId], limit: 1);
    final sectionId = secRow.first['id'] as int;

    final r = await repo.upsertProduct(
      ownerId: merchantId,
      storeId: storeId,
      name: 'منتج المعالج الرسمي',
      sizeName: '',
      desc: '',
      category: '',
      price: 2500,
      stock: 0,
      emoji: '📦',
      sectionId: sectionId,
      unit: 'قطعة',
      unitStep: 1.0,
      productType: 'READY',
      pricingType: 'FIXED',
      stockType: 'STOCK',
      imagesJson: '["data:image/jpeg;base64,$imgB64"]',
    );
    expect(r.ok, isTrue, reason: 'فشل حفظ المعالج: ${r.message}');
    final list = await repo.productsBySection(storeId, sectionId, onlyActive: false);
    expect(list, isNotEmpty, reason: 'منتج المعالج لا يظهر في قائمة القسم');
    await rawDb.close();
  });
}
