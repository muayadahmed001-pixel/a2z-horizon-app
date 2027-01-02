// ============================================================
// PART 6 TESTS: التسوق الذاتي، تكوين الطلب، خدمات التوصيل، والدفع
// ============================================================
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:a2z_horizon/core/constants.dart';
import 'package:a2z_horizon/data/db.dart';
import 'package:a2z_horizon/data/engine.dart';
import 'package:a2z_horizon/data/engine_orders.dart';
import 'package:a2z_horizon/data/models.dart';
import 'package:a2z_horizon/data/repos.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('الجزء 6: التسوق الذاتي، الطلبات، خدمات وتوصيل التاجر والمنصة', () {
    late Database rawDb;
    late Engine eng;
    late OrderEngine ord;
    late Repo repo;
    late int customerId;
    late int merchantId;
    late int riderId;
    late int storeId;
    late int prod1Id;
    late int prod2Id;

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

      customerId = await rawDb.insert('users', {
        'username': 'ziad_client',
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

      merchantId = await rawDb.insert('users', {
        'username': 'owais_merchant',
        'phone': '777000002',
        'password': hashPassword('123456'),
        'name': 'التاجر أويس',
        'role': Roles.merchant,
        'status': 'ACTIVE',
        'kyc': 'VERIFIED',
        'country': 'YE',
        'avatar': '🏪',
        'createdAt': DateTime.now().toIso8601String(),
      });

      riderId = await rawDb.insert('users', {
        'username': 'khaled_rider',
        'phone': '777000004',
        'password': hashPassword('123456'),
        'name': 'خالد الأهدل',
        'role': Roles.driver,
        'status': 'ACTIVE',
        'kyc': 'VERIFIED',
        'country': 'YE',
        'avatar': '🛵',
        'createdAt': DateTime.now().toIso8601String(),
      });

      storeId = await rawDb.insert('stores', {
        'ownerId': merchantId,
        'name': 'سوبرماركت الأفق المركزي',
        'category': 'بقالة ومواد غذائية',
        'type': 'HQ',
        'isOpen': 1,
        'minFreeDelivery': 500000, // 5,000 YER
        'createdAt': DateTime.now().toIso8601String(),
      });

      prod1Id = await rawDb.insert('products', {
        'storeId': storeId,
        'name': 'أرز شعلان بسمتي 10 كجم',
        'category': 'مواد تموينية',
        'price': 2200000, // 22,000 YER
        'wholesalePrice': 2000000,
        'wholesaleMinQty': 5,
        'bulkPrice': 1800000,
        'bulkMinQty': 20,
        'stock': 50,
        'unit': 'كيس',
        'active': 1,
      });

      prod2Id = await rawDb.insert('products', {
        'storeId': storeId,
        'name': 'زيت عافية ذرة 1.5 لتر',
        'category': 'زيوت وسمن',
        'price': 450000, // 4,500 YER
        'wholesalePrice': 400000,
        'wholesaleMinQty': 6,
        'bulkPrice': 380000,
        'bulkMinQty': 24,
        'stock': 100,
        'unit': 'حبة',
        'active': 1,
      });

      // إيداع رصيد مبدئي للعميل 100,000 ريال يمني
      await rawDb.insert('pockets', {
        'userId': customerId,
        'number': 1,
        'currency': 'YER',
        'balance': 10000000,
      });

      // جيوب التاجر والسائق
      await rawDb.insert('pockets', {
        'userId': merchantId,
        'number': 1,
        'currency': 'YER',
        'balance': 0,
      });
      await rawDb.insert('pockets', {
        'userId': riderId,
        'number': 1,
        'currency': 'YER',
        'balance': 0,
      });

      final custPocket = (await repo.pockets(customerId)).first;
      // إيداع محاسبي أولي
      await eng.deposit(
        userId: customerId,
        pocketId: custPocket.id,
        amount: 10000000,
      );
    });

    tearDown(() async {
      await rawDb.close();
    });

    test('1. التسوق الذاتي: إضافة منتجات للسلة وحساب أسعار الشرائح (تجزئة/جملة)', () async {
      // إضافة 2 أرز (تجزئة)
      await ord.addToCart(customerId, prod1Id, 2);
      var cart = await ord.cartDetailed(customerId);
      expect(cart.length, 1);
      expect(cart.first['qty'], 2);

      // زيادة الكمية إلى 5 ليطبق سعر الجملة (20,000 بدلاً من 22,000)
      await ord.setCartQty(customerId, prod1Id, 5);
      final custPocket = (await repo.pockets(customerId)).first;
      final preview = await ord.previewCheckout(userId: customerId, pocketId: custPocket.id, paymentMethod: 'WALLET');
      expect(preview['ok'], true);
      // 5 * 20,000 = 100,000 YER (10,000,000 fils)
      expect(preview['subtotal'], 10000000);
    });

    test('2. طلب التوصيل: التحقق من إلزامية العنوان وحساب رسوم التوصيل والـ PIN', () async {
      await ord.addToCart(customerId, prod2Id, 2); // 9,000 YER

      // محاولة إنهاء الطلب بعنوان غير واضح
      final failRes = await ord.checkout(
        userId: customerId,
        address: 'ص', // قصير جداً
        paymentMethod: 'WALLET',
      );
      expect(failRes.ok, false);
      expect(failRes.message, contains('عنوان التوصيل'));

      // إنهاء الطلب بعنوان واضح
      final okRes = await ord.checkout(
        userId: customerId,
        address: 'صنعاء — شارع الستين الجنوبي — عمارة النور',
        paymentMethod: 'WALLET',
      );
      expect(okRes.ok, true);
      expect(okRes.data['orderId'], isNotNull);

      // التحقق من إنشاء كود التتبع ورمز الـ PIN المكون من 4 أرقام
      final o = okRes.data['order'] as Order;
      expect(o.deliveryPin.length, 4);
      expect(o.deliveryPin, isNot('1234'));
      expect(o.status, OrderStatus.pending);
    });

    test('3. حجز أمانة النظام Escrow والتأكد من مطابقة القيد المزدوج 1101=2101', () async {
      await ord.addToCart(customerId, prod2Id, 1); // 4,500 YER + 1,000 YER delivery

      final res = await ord.checkout(
        userId: customerId,
        address: 'صنعاء — شارع حدة — أمام برج الأفق',
        paymentMethod: 'WALLET',
      );
      expect(res.ok, true);

      // التحقق من اتزان الأمانة والقيد المزدوج
      final golden = await repo.goldenRule();
      expect(golden['balanced'], isTrue);
    });

    test('4. دورة حياة التوصيل والتأكيد برمز الـ PIN وإطلاق المستحقات', () async {
      await ord.addToCart(customerId, prod2Id, 1);
      final res = await ord.checkout(
        userId: customerId,
        address: 'صنعاء — شارع الزبيري',
        paymentMethod: 'WALLET',
      );
      final o = res.data['order'] as Order;

      // 1) تأكيد التاجر
      final confRes = await ord.merchantConfirm(merchantUserId: merchantId, orderId: o.id);
      expect(confRes.ok, true);

      // 2) قبول الكابتن للطلب
      final riderAccept = await ord.driverAccept(riderId: riderId, orderId: o.id);
      expect(riderAccept.ok, true);

      // 3) محاولة إكمال التوصيل برمز PIN خاطئ
      final wrongPinRes = await ord.deliver(
        riderId: riderId,
        orderId: o.id,
        pin: '0000',
      );
      expect(wrongPinRes.ok, false);
      expect(wrongPinRes.message, contains('غير صحيح'));

      // 4) إكمال التوصيل برمز PIN الصحيح
      final correctPinRes = await ord.deliver(
        riderId: riderId,
        orderId: o.id,
        pin: o.deliveryPin,
      );
      expect(correctPinRes.ok, true);

      // التحقق من اكتمال الطلب وميزان المراجعة والقاعدة الذهبية
      final finalOrder = await repo.order(o.id);
      expect(finalOrder.status, OrderStatus.delivered);
      final golden = await repo.goldenRule();
      expect(golden['balanced'], isTrue);
    });
  });
}
