// ============================================================
// v16.46.5 (QA rider): اختبارات قبول مهمة التوصيل بدور التاجر
// (merchant_roles DRIVER — مطابقة قاعدة الإنتاج) + تفكيك نطاق
// التوصيل «أمانة العاصمة — 15 كم» (parseRiderRangeInput).
// ============================================================
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:a2z_horizon/core/constants.dart';
import 'package:a2z_horizon/data/db.dart';
import 'package:a2z_horizon/data/engine.dart';
import 'package:a2z_horizon/data/engine_orders.dart';
import 'package:a2z_horizon/data/models.dart';
import 'package:a2z_horizon/data/repos.dart';
import 'package:a2z_horizon/ui/rider/rider_vehicle_input.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('v16.46.5 (QA rider #1): قبول الكابتن — دور التاجر أو كابتن المنصة', () {
    late Database rawDb;
    late Engine eng;
    late OrderEngine ord;
    late Repo repo;
    late int customerId;
    late int merchantId;
    late int storeId;
    late int branchId;
    late int staffRiderId;
    late int plainClientId;

    /// إنشاء مستخدم وإرجاع معرفه
    Future<int> seedUser({
      required String username,
      required String phone,
      required String name,
      required String role,
      String status = 'ACTIVE',
    }) async {
      return rawDb.insert('users', {
        'username': username,
        'phone': phone,
        'password': hashPassword('123456'),
        'name': name,
        'role': role,
        'status': status,
        'kyc': 'VERIFIED',
        'country': 'YE',
        'avatar': '👤',
        'createdAt': DateTime.now().toIso8601String(),
      });
    }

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

      customerId = await seedUser(
          username: 'ziad_client', phone: '777000001', name: 'زياد ليث', role: Roles.client);
      merchantId = await seedUser(
          username: 'owais_merchant', phone: '777000002', name: 'التاجر أويس', role: Roles.merchant);

      // كابتن التاجر: عميل (CLIENT) يحمل دور DRIVER في merchant_roles —
      // هذه هي صيغة الإنتاج التي كان يرفضها القديم «هذا القسم للكباتن النشطين فقط»
      staffRiderId = await seedUser(
          username: 'salem_staff_rider', phone: '777000003', name: 'سالم الشامي', role: Roles.client);
      plainClientId = await seedUser(
          username: 'amal_plain_client', phone: '777000005', name: 'أمل بلا دور', role: Roles.client);

      storeId = await rawDb.insert('stores', {
        'ownerId': merchantId,
        'name': 'سوبرماركت الأفق المركزي',
        'category': 'بقالة ومواد غذائية',
        'type': 'HQ',
        'isOpen': 1,
        'minFreeDelivery': 500000,
        'createdAt': DateTime.now().toIso8601String(),
      });
      // فرع لنفس التاجر (ownerId مشترك — مكافئ merchantWalletId في الويب)
      branchId = await rawDb.insert('stores', {
        'ownerId': merchantId,
        'name': 'فرع شارع الزبيري',
        'category': 'بقالة ومواد غذائية',
        'type': 'BRANCH',
        'parentId': storeId,
        'isOpen': 1,
        'minFreeDelivery': 500000,
        'createdAt': DateTime.now().toIso8601String(),
      });

      await rawDb.insert('products', {
        'storeId': storeId,
        'name': 'زيت عافية ذرة 1.5 لتر',
        'category': 'زيوت وسمن',
        'price': 450000,
        'wholesalePrice': 400000,
        'wholesaleMinQty': 6,
        'bulkPrice': 380000,
        'bulkMinQty': 24,
        'stock': 100,
        'unit': 'حبة',
        'active': 1,
      });
      await rawDb.insert('products', {
        'storeId': branchId,
        'name': 'أرز بسمتي فرع 5 كجم',
        'category': 'مواد تموينية',
        'price': 350000,
        'wholesalePrice': 320000,
        'wholesaleMinQty': 6,
        'bulkPrice': 300000,
        'bulkMinQty': 24,
        'stock': 50,
        'unit': 'كيس',
        'active': 1,
      });

      // دور الكابتن على متجر المركز (HQ) — الفرع بلا دور مباشر
      await rawDb.insert('merchant_roles', {
        'storeId': storeId,
        'userId': staffRiderId,
        'roleType': 'DRIVER',
      });

      // جيب العميل ورصيد كافٍ للشراء
      await rawDb.insert('pockets',
          {'userId': customerId, 'number': 1, 'currency': 'YER', 'balance': 10000000});
      final custPocket = (await repo.pockets(customerId)).first;
      await eng.deposit(userId: customerId, pocketId: custPocket.id, amount: 10000000);
    });

    tearDown(() async {
      await rawDb.close();
    });

    /// طلب مؤكد (CONFIRMED) للمتجر المركزي — بلا كابتن منصة نشط فيُسند لاحقاً
    Future<Order> confirmedOrder({int? productStoreId}) async {
      final store = productStoreId ?? storeId;
      final prod = (await rawDb.query('products',
          where: 'storeId = ?', whereArgs: [store], limit: 1)).first;
      final prodId = prod['id'] as int;
      await ord.addToCart(customerId, prodId, 1);
      final res = await ord.checkout(
        userId: customerId,
        address: 'صنعاء — شارع حدة — أمام برج الأفق',
        paymentMethod: 'WALLET',
      );
      expect(res.ok, true, reason: res.message);
      final o = res.data['order'] as Order;
      final conf = await ord.merchantConfirm(merchantUserId: merchantId, orderId: o.id);
      expect(conf.ok, true, reason: conf.message);
      return o;
    }

    test('1. عميل بدور DRIVER في merchant_roles يقبل الطلب المؤكد → IN_DELIVERY', () async {
      final o = await confirmedOrder();
      final r = await ord.driverAccept(riderId: staffRiderId, orderId: o.id);
      expect(r.ok, true, reason: r.message);
      final after = await repo.order(o.id);
      expect(after.status, OrderStatus.inDelivery);
      expect(after.stage, 'HEADING_TO_STORE');
      expect(after.riderId, staffRiderId);
    });

    test('2. الدور على المركز يشمل فرع نفس التاجر (مطابقة merchantWalletId)', () async {
      final o = await confirmedOrder(productStoreId: branchId);
      final r = await ord.driverAccept(riderId: staffRiderId, orderId: o.id);
      expect(r.ok, true, reason: r.message);
      expect((await repo.order(o.id)).status, OrderStatus.inDelivery);
    });

    test('3. عميل بلا دور كابتن يُرفض برسالة الصلاحية الجديدة', () async {
      final o = await confirmedOrder();
      final r = await ord.driverAccept(riderId: plainClientId, orderId: o.id);
      expect(r.ok, false);
      expect(r.message, contains('غير مصرح'));
      expect((await repo.order(o.id)).status, OrderStatus.confirmed);
    });

    test('4. كابتن المنصة القديم (users.role = DRIVER) لا يزال يقبل', () async {
      final o = await confirmedOrder();
      final legacyRiderId = await seedUser(
          username: 'khaled_legacy_rider', phone: '777000004', name: 'خالد الأهدل', role: Roles.driver);
      final r = await ord.driverAccept(riderId: legacyRiderId, orderId: o.id);
      expect(r.ok, true, reason: r.message);
      expect((await repo.order(o.id)).status, OrderStatus.inDelivery);
    });

    test('5. كابتن تاجر موقوف (SUSPENDED) يُرفض — القسم للنشطين فقط', () async {
      final suspendedRiderId = await seedUser(
        username: 'mohammed_suspended',
        phone: '777000006',
        name: 'محمد الموقوف',
        role: Roles.client,
        status: 'SUSPENDED',
      );
      await rawDb.insert('merchant_roles', {
        'storeId': storeId,
        'userId': suspendedRiderId,
        'roleType': 'DRIVER',
      });
      final o = await confirmedOrder();
      final r = await ord.driverAccept(riderId: suspendedRiderId, orderId: o.id);
      expect(r.ok, false);
      expect(r.message, contains('كباتن النشطين'));
    });

    test('6. دور كابتن على متجر تاجر آخر لا يشمل هذا الطلب', () async {
      final otherMerchantId = await seedUser(
          username: 'wafa_other_merchant', phone: '777000007', name: 'تاجر آخر', role: Roles.merchant);
      final otherStoreId = await rawDb.insert('stores', {
        'ownerId': otherMerchantId,
        'name': 'متجر وفا',
        'category': 'بقالة',
        'type': 'HQ',
        'isOpen': 1,
        'createdAt': DateTime.now().toIso8601String(),
      });
      final otherRiderId = await seedUser(
          username: 'fahd_other_rider', phone: '777000008', name: 'فهد متجر آخر', role: Roles.client);
      await rawDb.insert('merchant_roles', {
        'storeId': otherStoreId,
        'userId': otherRiderId,
        'roleType': 'DRIVER',
      });
      final o = await confirmedOrder();
      final r = await ord.driverAccept(riderId: otherRiderId, orderId: o.id);
      expect(r.ok, false);
      expect(r.message, contains('غير مصرح'));
    });

    test('7. دور غير كابتن (CASHIER) على متجر الطلب لا يكفي', () async {
      final cashierId = await seedUser(
          username: 'laila_cashier', phone: '777000009', name: 'ليلى الكاشيرة', role: Roles.cashier);
      await rawDb.insert('merchant_roles', {
        'storeId': storeId,
        'userId': cashierId,
        'roleType': 'CASHIER',
      });
      final o = await confirmedOrder();
      final r = await ord.driverAccept(riderId: cashierId, orderId: o.id);
      expect(r.ok, false);
      expect(r.message, contains('غير مصرح'));
    });

    test('8. المهمة المقبولة لا تُقبل ثانية — المطالبة الذرية محفوظة', () async {
      final o = await confirmedOrder();
      expect((await ord.driverAccept(riderId: staffRiderId, orderId: o.id)).ok, true);
      final again = await ord.driverAccept(riderId: staffRiderId, orderId: o.id);
      expect(again.ok, false);
      expect(again.message, contains('المهمة لم تعد متاحة'));
    });
  });

  group('v16.46.5 (QA rider #3): تفكيك نطاق التوصيل parseRiderRangeInput', () {
    test('صيغة التوثيق كاملة «أمانة العاصمة — 15 كم» → منطقة + قيمة أساس', () {
      final r = parseRiderRangeInput('أمانة العاصمة — 15 كم');
      expect(r, isNotNull);
      expect(r!.region, 'أمانة العاصمة');
      expect(r.value, '15 كم');
    });

    test('«15 كم» بلا منطقة → قيمة فقط', () {
      final r = parseRiderRangeInput('15 كم');
      expect(r, isNotNull);
      expect(r!.region, '');
      expect(r.value, '15 كم');
    });

    test('أرقام بلا وحدة (كم) تبقى كما هي', () {
      final r = parseRiderRangeInput('20');
      expect(r, isNotNull);
      expect(r!.region, '');
      expect(r.value, '20');
    });

    test('الفراغ قيمة صالحة (مسح مقصود) وليس خطأ', () {
      final r = parseRiderRangeInput('   ');
      expect(r, isNotNull);
      expect(r!.region, '');
      expect(r.value, '');
    });

    test('نص بلا أي أرقام → غير صالح (null) — يُرفض برسالة لا بصمت', () {
      expect(parseRiderRangeInput('أمانة العاصمة'), isNull);
      expect(parseRiderRangeInput('صنعاء'), isNull);
    });

    test('صيغة اللوحة «7421 - صنعاء» تُفكَّك قيمة بلا منطقة (الرأس فيه أرقام)', () {
      final r = parseRiderRangeInput('7421 - صنعاء');
      expect(r, isNotNull);
      expect(r!.region, '');
      expect(r.value, '7421');
    });
  });
}
