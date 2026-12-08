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

  group('الجزء 3: إدخال المنتجات المرن، التجزئة/الجملة/جملة الجملة، وسلاسل الإمداد والعروض', () {
    late Database rawDb;
    late Engine eng;
    late OrderEngine ord;
    late Repo repo;
    late int merchantId;
    late int customerId;
    late int customerPocketId;
    late int storeId;

    setUp(() async {
      rawDb = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(singleInstance: false),
      );
      await Db.createSchema(rawDb);
      Db.inject(rawDb);
      eng = Engine(Db.instance);
      ord = OrderEngine(eng);
      repo = Repo(Db.instance);

      merchantId = await rawDb.insert('users', {
        'username': 'owais',
        'phone': '777000003',
        'password': hashPassword('123456'),
        'name': 'التاجر أويس',
        'role': Roles.merchant,
        'status': 'ACTIVE',
        'kyc': 'VERIFIED',
        'country': 'YE',
        'avatar': '🏪',
        'createdAt': DateTime.now().toIso8601String(),
      });

      customerId = await rawDb.insert('users', {
        'username': 'ziad',
        'phone': '777000001',
        'password': hashPassword('123456'),
        'name': 'زياد ليث',
        'role': Roles.client,
        'status': 'ACTIVE',
        'kyc': 'VERIFIED',
        'country': 'YE',
        'avatar': '👤',
        'createdAt': DateTime.now().toIso8601String(),
      });

      customerPocketId = await rawDb.insert('pockets', {
        'userId': customerId,
        'number': 1,
        'currency': 'YER',
        'balance': 10000000, // 100,000 ر.ي
      });

      storeId = await rawDb.insert('stores', {
        'ownerId': merchantId,
        'name': 'مركز الجملة والتجزئة الشامل',
        'category': 'GENERAL',
        'emoji': '🏢',
        'type': 'HQ',
        'parentId': null,
        'status': 'ACTIVE',
        'isOpen': 1,
        'minFreeDelivery': 500000,
        'rating': 4.9,
        'createdAt': DateTime.now().toIso8601String(),
      });
    });

    tearDown(() async {
      await rawDb.close();
    });

    test('القاعدة 1 و2: إدخال منتج مرن وفصل وحدة البيع عن كمية العبوة', () async {
      final res = await repo.upsertProduct(
        ownerId: merchantId,
        storeId: storeId,
        name: 'كرتون زيت عافية 1.5 لتر',
        category: 'زيوت ومواد غذائية',
        price: 360000, // 3,600 ر.ي للكرتون تجزئة
        wholesalePrice: 340000, // 3,400 ر.ي جملة
        wholesaleMinQty: 5,
        bulkPrice: 320000, // 3,200 ر.ي جملة الجملة
        bulkMinQty: 20,
        stock: 50,
        unit: 'كرتون',
        unitPackQty: 12, // 12 حبة داخل الكرتون
        supplierName: 'شركة السعيد للتجارة',
        costPrice: 300000, // 3,000 ر.ي سعر التكلفة
        reorderLevel: 8,
        barcode: '62910000001',
        emoji: '🛢️',
        desc: 'زيت ذرة نقي عالي الجودة عبوة كرتون',
      );

      expect(res.ok, isTrue);
      final products = await repo.products(storeId);
      expect(products.length, 1);
      final p = products.first;

      expect(p.name, 'كرتون زيت عافية 1.5 لتر');
      expect(p.unit, 'كرتون');
      expect(p.unitPackQty, 12); // مفصول تماماً
      expect(p.price, 360000);
      expect(p.wholesalePrice, 340000);
      expect(p.wholesaleMinQty, 5);
      expect(p.bulkPrice, 320000);
      expect(p.bulkMinQty, 20);
      expect(p.supplierName, 'شركة السعيد للتجارة');
      expect(p.costPrice, 300000);
      expect(p.reorderLevel, 8);
      expect(p.needsReorder, isFalse); // stock is 50 > 8
    });

    test('القاعدة 3 و4: تفعيل شرائح الأسعار التنازلية آلياً في السلة والدفع حسب الكمية', () async {
      // إضافة المنتج بشرائح تسعير
      await repo.upsertProduct(
        ownerId: merchantId,
        storeId: storeId,
        name: 'أرز بسمتي الشعلان 10 كجم',
        price: 150000, // 1,500 ر.ي تجزئة
        wholesalePrice: 135000, // 1,350 ر.ي جملة (من 6 أكياس)
        wholesaleMinQty: 6,
        bulkPrice: 120000, // 1,200 ر.ي جملة الجملة (من 20 كيس)
        bulkMinQty: 20,
        stock: 100,
        unit: 'كيس',
        unitPackQty: 1,
        emoji: '🍚',
        desc: 'أرز بسمتي هندي نخب أول',
      );

      final products = await repo.products(storeId);
      final p = products.first;

      // 1. كمية 2 -> سعر التجزئة (1500 ر.ي)
      expect(p.effectivePriceForQty(2), 150000);
      expect(p.tierLabelForQty(2), 'تجزئة');

      // 2. كمية 8 -> تفعيل سعر الجملة آلياً (1350 ر.ي)
      expect(p.effectivePriceForQty(8), 135000);
      expect(p.tierLabelForQty(8), 'جملة');

      // 3. كمية 25 -> تفعيل سعر جملة الجملة آلياً (1200 ر.ي)
      expect(p.effectivePriceForQty(25), 120000);
      expect(p.tierLabelForQty(25), 'جملة الجملة');

      // فحص إتمام الطلب بالمحرك مع كمية جملة (10 أكياس)
      await ord.addToCart(customerId, p.id, 10);
      final preview = await ord.previewCheckout(userId: customerId, paymentMethod: 'WALLET', pocketId: customerPocketId);
      expect(preview['ok'], isTrue);
      // 10 أكياس × 1350 ر.ي = 13500 ر.ي (+ رسوم التوصيل 1000 ر.ي) = 14500 ر.ي
      expect(preview['itemsTotal'], 10 * 135000);

      final checkoutRes = await ord.checkout(
        userId: customerId,
        pocketId: customerPocketId,
        paymentMethod: 'WALLET',
        address: 'صنعاء - حدة',
      );
      expect(checkoutRes.ok, isTrue);

      // التأكد من تسجيل سعر شريحة الجملة داخل بنود الطلب
      final orderId = checkoutRes.data['orderId'] as int;
      final items = await repo.orderItems(orderId);
      expect(items.first.price, 135000); // wholesale price applied
      expect(items.first.qty, 10);
    });

    test('القاعدة 5: تنبيه حد إعادة التوريد للمخزون (Supply Chain Reorder Alert)', () async {
      await repo.upsertProduct(
        ownerId: merchantId,
        storeId: storeId,
        name: 'شاي الكبوس أحمر خشن',
        price: 50000,
        stock: 4, // أقل من حد التوريد 10
        minStockAlert: 5,
        reorderLevel: 10,
        supplierName: 'مجموعة الكبوس التجارية',
        costPrice: 38000,
        unit: 'باكت',
        unitPackQty: 1,
        emoji: '🍵',
        desc: 'شاي يمني فاخر',
      );

      final products = await repo.products(storeId);
      final p = products.first;
      expect(p.needsReorder, isTrue);
      expect(p.isLowStock, isTrue);
      expect(p.supplierName, 'مجموعة الكبوس التجارية');
      expect(p.costPrice, 38000);
    });

    test('القاعدة 6: إنشاء العروض الترويجية والقسائم وربطها بالسوق والدفع', () async {
      // 1. إنشاء عرض ترويجي للمتجر
      final offerRes = await repo.createMerchantOffer(
        storeId: storeId,
        title: 'عرض مهرجان الصيف 2026',
        desc: 'خصم 15% على جميع الأصناف المختارة',
        discountPercent: 15,
        badgeText: 'عرض ناري 🔥',
        durationDays: 10,
      );
      expect(offerRes.ok, isTrue);

      final offers = await repo.merchantOffers(storeId);
      expect(offers.length, 1);
      expect(offers.first.title, 'عرض مهرجان الصيف 2026');
      expect(offers.first.discountPercent, 15);
      expect(offers.first.badgeText, 'عرض ناري 🔥');

      final activeOffers = await repo.allActiveOffers();
      expect(activeOffers.any((o) => o.title == 'عرض مهرجان الصيف 2026'), isTrue);

      // 2. إنشاء قسيمة تخفيض للمتجر بمبلغ ثابت 500 ر.ي
      final couponRes = await repo.createMerchantCoupon(
        storeId: storeId,
        code: 'SUMMER500',
        title: 'قسيمة خصم ترحيبي',
        discountPercent: 0,
        discountAmount: 50000, // 500 ر.ي
        minOrder: 200000, // حد أدنى 2000 ر.ي
      );
      expect(couponRes.ok, isTrue);

      final coupons = await repo.storeCoupons(storeId);
      expect(coupons.length, 1);
      final c = coupons.first;
      expect(c.code, 'SUMMER500');
      expect(c.discountAmount, 50000);

      // 3. فحص تطبيق القسيمة في Checkout
      // إضافة منتج بقيمة 3000 ر.ي (أعلى من الحد الأدنى)
      final prodId = await rawDb.insert('products', {
        'storeId': storeId,
        'name': 'حليب الممتاز مجفف 900 جرام',
        'price': 300000, // 3,000 ر.ي
        'stock': 20,
        'active': 1,
        'unit': 'علبة',
        'unitPackQty': 1,
        'emoji': '🥛',
        'desc': 'حليب كامل الدسم',
      });

      await ord.addToCart(customerId, prodId, 1);

      // مراجعة الطلب مع كود الخصم
      final preview = await ord.previewCheckout(
        userId: customerId,
        paymentMethod: 'WALLET',
        pocketId: customerPocketId,
        couponCode: 'SUMMER500',
      );
      expect(preview['ok'], isTrue);
      expect(preview['discount'], 50000); // 500 ر.ي خصم
      expect(preview['grandYer'], (300000 + 100000) - 50000); // 3000 منتجات + 1000 توصيل - 500 خصم = 3500 ر.ي

      // حذف العرض والقسيمة
      await repo.deleteMerchantOffer(offers.first.id);
      expect((await repo.merchantOffers(storeId)).isEmpty, isTrue);

      await repo.deleteMerchantCoupon(c.id);
      expect((await repo.storeCoupons(storeId)).isEmpty, isTrue);
    });
  });
}
