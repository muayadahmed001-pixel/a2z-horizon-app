// ============================================================
// A2Z HORIZON — اختبارات العروض والعارض 360 (v16.15)
// طلب العميل رقم 6: فئة العروض وعروض اليوم مع السعر قبل وبعد الخصم
// وتاريخ بداية العرض ونهايته — والتسعير يطبق العرض في السلة والمعاينة
// والخروج فعلياً. وعمود spin360 لعارض الأثاث والأرائك.
// ============================================================
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:a2z_horizon/core/constants.dart';
import 'package:a2z_horizon/data/db.dart';
import 'package:a2z_horizon/data/engine.dart';
import 'package:a2z_horizon/data/engine_orders.dart';
import 'package:a2z_horizon/data/repos.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('v16.15 العروض عند الإدخال والعارض 360', () {
    late Database db;
    late Repo repo;
    late Engine eng;
    late OrderEngine ord;
    late int merchantId, customerId, storeId, productId;

    setUp(() async {
      db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath, options: OpenDatabaseOptions(singleInstance: false));
      await Db.createSchema(db);
      Db.inject(db);
      eng = Engine(Db.instance);
      ord = OrderEngine(eng);
      repo = Repo(Db.instance);

      merchantId = await db.insert('users', {
        'username': 'merchant', 'phone': '777110011', 'password': 'x', 'name': 'موبيليا التاجر',
        'role': Roles.merchant, 'status': 'ACTIVE', 'kyc': 'VERIFIED', 'country': 'YE', 'avatar': '🏪',
        'createdAt': DateTime.now().toIso8601String(),
      });
      customerId = await db.insert('users', {
        'username': 'ziad', 'phone': '770000001', 'password': 'x', 'name': 'زياد الزبون',
        'role': Roles.client, 'status': 'ACTIVE', 'kyc': 'VERIFIED', 'country': 'YE', 'avatar': '👤',
        'createdAt': DateTime.now().toIso8601String(),
      });
      await db.insert('pockets', {'userId': customerId, 'number': 1, 'currency': 'YER', 'balance': 10000000});
      storeId = await db.insert('stores', {
        'ownerId': merchantId, 'name': 'موبيليا الأفق', 'category': 'أثاث ومفروشات', 'emoji': '🛋️',
        'type': 'HQ', 'status': 'ACTIVE', 'isOpen': 1, 'minFreeDelivery': 0, 'rating': 4.5,
        'createdAt': DateTime.now().toIso8601String(),
      });
      final r = await repo.upsertProduct(
        ownerId: merchantId,
        storeId: storeId,
        name: 'كنبة عائلية مودرن',
        desc: 'كنبة مودرن بثلاث مقاعد — عارض 360',
        price: 1000000, // 10,000 ر.ي
        stock: 10,
        emoji: '🛋️',
        unit: 'قطعة',
        spin360: 1,
      );
      expect(r.ok, isTrue, reason: r.message);
      productId = r.entityId!;
    });

    tearDown(() async => db.close());

    test('O1) عمود 360° يُحفظ ويُقرأ من المنتج', () async {
      final rows = await db.query('products', where: 'id = ?', whereArgs: [productId]);
      expect(rows.first['spin360'], 1);
      // منتج آخر بلا عارض
      final r2 = await repo.upsertProduct(ownerId: merchantId, storeId: storeId, name: 'طاولة قهوة', desc: 'طاولة خشب صغيرة', emoji: '🪑', price: 300000, stock: 5);
      final rows2 = await db.query('products', where: 'id = ?', whereArgs: [r2.entityId]);
      expect(rows2.first['spin360'], 0);
    });

    test('O2) إنشاء عرض: السعر قبل/بعد ونسبة الخصم تُحسب وتاريخان محفوظان', () async {
      final now = DateTime.now();
      final r = await repo.upsertProductOffer(
        ownerId: merchantId,
        storeId: storeId,
        productId: productId,
        offerPrice: 800000, // 8,000 بعد خصم 20%
        startsAt: now.subtract(const Duration(hours: 1)).toIso8601String(),
        expiresAt: now.add(const Duration(days: 7)).toIso8601String(),
      );
      expect(r.ok, isTrue, reason: r.message);
      final offers = await repo.activeOffersByProduct(storeId);
      expect(offers[productId], isNotNull);
      expect(offers[productId]!.offerPrice, 800000);
      expect(offers[productId]!.discountPercent, 20);
      expect(offers[productId]!.active, 1);
    });

    test('O3) سعر العرض أكبر من أو يساوي الأساس مرفوض — والنهاية قبل البداية مرفوضة', () async {
      final now = DateTime.now();
      final r1 = await repo.upsertProductOffer(
        ownerId: merchantId, storeId: storeId, productId: productId,
        offerPrice: 1000000,
        startsAt: now.toIso8601String(), expiresAt: now.add(const Duration(days: 3)).toIso8601String(),
      );
      expect(r1.ok, isFalse, reason: 'العرض يجب أن يكون أقل من الأساس');
      final r2 = await repo.upsertProductOffer(
        ownerId: merchantId, storeId: storeId, productId: productId,
        offerPrice: 800000,
        startsAt: now.toIso8601String(), expiresAt: now.subtract(const Duration(days: 1)).toIso8601String(),
      );
      expect(r2.ok, isFalse, reason: 'النهاية قبل البداية');
      // ولا عرض نشط بقي
      expect((await repo.activeOffersByProduct(storeId)).containsKey(productId), isFalse);
    });

    test('O4) عرض جديد لمنتج له عرض يلغي القديم — عرض واحد حي لكل منتج', () async {
      final now = DateTime.now();
      await repo.upsertProductOffer(
        ownerId: merchantId, storeId: storeId, productId: productId,
        offerPrice: 900000, startsAt: now.toIso8601String(), expiresAt: now.add(const Duration(days: 5)).toIso8601String(),
      );
      await repo.upsertProductOffer(
        ownerId: merchantId, storeId: storeId, productId: productId,
        offerPrice: 750000, startsAt: now.toIso8601String(), expiresAt: now.add(const Duration(days: 10)).toIso8601String(),
      );
      final all = await db.query('merchant_offers', where: 'productId = ?', whereArgs: [productId]);
      expect(all.length, 2);
      final actives = all.where((e) => e['active'] == 1).toList();
      expect(actives.length, 1, reason: 'عرض حي واحد فقط');
      expect(actives.first['offerPrice'], 750000, reason: 'الأحدث يفوز');
    });

    test('O5) الخروج يطبق سعر العرض فعلياً — البند 8000 بدل 10000', () async {
      final now = DateTime.now();
      await repo.upsertProductOffer(
        ownerId: merchantId, storeId: storeId, productId: productId,
        offerPrice: 800000,
        startsAt: now.subtract(const Duration(hours: 1)).toIso8601String(),
        expiresAt: now.add(const Duration(days: 7)).toIso8601String(),
      );
      await ord.addToCart(customerId, productId, 2);
      final res = await ord.checkout(userId: customerId, address: 'صنعاء - الستين', paymentMethod: 'WALLET');
      expect(res.ok, isTrue, reason: res.message);
      final items = await db.query('order_items', where: 'productId = ?', whereArgs: [productId]);
      expect(items.first['price'], 800000, reason: 'سعر العرض في بند الطلب');
    });

    test('O6) عرض منتهي الصلاحية لا يطبق — السعر الأساسي يبقى', () async {
      final now = DateTime.now();
      await repo.upsertProductOffer(
        ownerId: merchantId, storeId: storeId, productId: productId,
        offerPrice: 800000,
        startsAt: now.subtract(const Duration(days: 10)).toIso8601String(),
        expiresAt: now.subtract(const Duration(days: 2)).toIso8601String(),
      );
      expect((await repo.activeOffersByProduct(storeId)).containsKey(productId), isFalse, reason: 'منتهٍ → غير نشط');
      await ord.addToCart(customerId, productId, 1);
      final res = await ord.checkout(userId: customerId, address: 'صنعاء - الستين', paymentMethod: 'WALLET');
      expect(res.ok, isTrue);
      final items = await db.query('order_items', where: 'productId = ?', whereArgs: [productId]);
      expect(items.first['price'], 1000000, reason: 'بلا عرض نشط → الأساس');
    });

    test('O7) سحب العرض (remove) يلغيه ويعيد السعر الأساسي', () async {
      final now = DateTime.now();
      await repo.upsertProductOffer(
        ownerId: merchantId, storeId: storeId, productId: productId,
        offerPrice: 800000, startsAt: now.toIso8601String(), expiresAt: now.add(const Duration(days: 3)).toIso8601String(),
      );
      final r = await repo.upsertProductOffer(
        ownerId: merchantId, storeId: storeId, productId: productId,
        offerPrice: 0, startsAt: '', expiresAt: '', remove: true,
      );
      expect(r.ok, isTrue, reason: r.message);
      expect((await repo.activeOffersByProduct(storeId)).containsKey(productId), isFalse);
    });

    test('O8) سلة المتسوق تعرض السعر الفعلي بعد العرض (effPrice)', () async {
      final now = DateTime.now();
      await repo.upsertProductOffer(
        ownerId: merchantId, storeId: storeId, productId: productId,
        offerPrice: 800000,
        startsAt: now.subtract(const Duration(hours: 1)).toIso8601String(),
        expiresAt: now.add(const Duration(days: 7)).toIso8601String(),
      );
      await ord.addToCart(customerId, productId, 1);
      final cart = await ord.cartDetailed(customerId);
      expect(cart.first['effPrice'], 800000, reason: 'السلة تعرض السعر بعد الخصم');
      expect(cart.first['offerBadge'], 'عرض خاص 🔥');
    });

    test('O9) عرض على منتج بتشكيلة بسعر صريح — التشكيلة تفوز (سعرها مستقل)', () async {
      final now = DateTime.now();
      await repo.upsertProductOffer(
        ownerId: merchantId, storeId: storeId, productId: productId,
        offerPrice: 800000,
        startsAt: now.subtract(const Duration(hours: 1)).toIso8601String(),
        expiresAt: now.add(const Duration(days: 7)).toIso8601String(),
      );
      // تشكيلة بسعر صريح 950000 — أعلى من العرض لكنها سعر تشكيلة مستقل
      await repo.saveProductVariants(ownerId: merchantId, storeId: storeId, productId: productId, variants: [
        (options: {'اللون': 'بني'}, price: 950000, priceDelta: 0, stockSteps: 3, barcode: 'SOFA-BRN', image: ''),
      ]);
      final variants = await repo.variantsOf(productId);
      final brown = variants.first;
      await ord.addToCart(customerId, productId, 1, variantId: brown.id);
      final res = await ord.checkout(userId: customerId, address: 'صنعاء - الستين', paymentMethod: 'WALLET');
      expect(res.ok, isTrue, reason: res.message);
      final items = await db.query('order_items', where: 'variantId = ?', whereArgs: [brown.id]);
      expect(items.first['price'], 950000, reason: 'سعر التشكيلة الصريح يتجاوز عرض المنتج');
    });
  });
}
