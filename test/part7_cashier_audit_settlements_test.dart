// ============================================================
// PART 7 TESTS: الكاشير، الموافقة والمطابقة والتغليف، البيع الفوري، والرقابة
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

  group('الجزء 7: الكاشير والبيع الفوري وإدارة الطلبات عبر النظام والتسويات', () {
    late Database rawDb;
    late Engine eng;
    late OrderEngine ord;
    late Repo repo;
    late int customerId;
    late int merchantId;
    late int cashierId;
    late int storeId;
    late int prodId;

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

      cashierId = await rawDb.insert('users', {
        'username': 'amin_cashier',
        'phone': '777000006',
        'password': hashPassword('123456'),
        'name': 'الكاشير أمين',
        'role': Roles.cashier,
        'status': 'ACTIVE',
        'kyc': 'VERIFIED',
        'country': 'YE',
        'avatar': '🧾',
        'createdAt': DateTime.now().toIso8601String(),
      });

      storeId = await rawDb.insert('stores', {
        'ownerId': merchantId,
        'name': 'سوبرماركت الأفق المركزي',
        'category': 'بقالة ومواد غذائية',
        'type': 'HQ',
        'isOpen': 1,
        'minFreeDelivery': 500000,
        'createdAt': DateTime.now().toIso8601String(),
      });

      // ربط الكاشير بالمتجر وصلاحياته
      await rawDb.insert('merchant_roles', {
        'storeId': storeId,
        'userId': cashierId,
        'roleType': 'CASHIER',
        'canViewSales': 1,
        'canWalletTransfer': 0,
        'canWalletWithdraw': 0,
        'canSettlement': 0,
      });

      prodId = await rawDb.insert('products', {
        'storeId': storeId,
        'name': 'شاي كبوس 100 خيط',
        'category': 'مشروبات ساخنة',
        'price': 120000, // 1,200 YER
        'stock': 80,
        'unit': 'علبة',
        'barcode': '629110001001',
        'active': 1,
      });

      // جيوب المستخدمين
      await rawDb.insert('pockets', {
        'userId': customerId,
        'number': 1,
        'currency': 'YER',
        'balance': 10000000,
      });
      await rawDb.insert('pockets', {
        'userId': merchantId,
        'number': 1,
        'currency': 'YER',
        'balance': 0,
      });
      await rawDb.insert('pockets', {
        'userId': cashierId,
        'number': 1,
        'currency': 'YER',
        'balance': 0,
      });

      final custPocket = (await repo.pockets(customerId)).first;
      await eng.deposit(
        userId: customerId,
        pocketId: custPocket.id,
        amount: 10000000,
      );
    });

    tearDown(() async {
      await rawDb.close();
    });

    test('1. وضع الطلبات عبر النظام: مطابقة الأصناف، تأكيد الطلب، وإتمام التغليف', () async {
      // 1) إنشاء طلب مدفوع من العميل
      await ord.addToCart(customerId, prodId, 2);
      final checkRes = await ord.checkout(
        userId: customerId,
        address: 'صنعاء — شارع بغداد',
        paymentMethod: 'WALLET',
      );
      expect(checkRes.ok, true);
      final o = checkRes.data['order'] as Order;

      // 2) الكاشير يطالع طلبات المتجر عبر النظام
      final storeOrders = await repo.orders(storeId: storeId);
      expect(storeOrders.any((item) => item.id == o.id), true);

      // 3) الكاشير المخول يؤكد الطلب عبر النظام
      final confRes = await ord.merchantConfirm(merchantUserId: cashierId, orderId: o.id);
      expect(confRes.ok, true);

      // 4) الكاشير يطابق الأصناف ويحدث حالة المطبخ/التجهيز إلى الجاهزية للتسليم (READY_FOR_PICKUP)
      final stageRes = await ord.merchantSetKitchenStage(
        merchantUserId: cashierId,
        orderId: o.id,
        stage: 'READY_FOR_PICKUP',
      );
      expect(stageRes.ok, true);

      final updatedOrder = await repo.order(o.id);
      expect(updatedOrder.stage, 'READY_FOR_PICKUP');

      // لم يحدث أي خصم مالي مزدوج على العميل
      final golden = await repo.goldenRule();
      expect(golden['balanced'], isTrue);
    });

    test('2. وضع البيع الفوري/المباشر: فتح الشفت والبيع الرقمي بتفويض العميل', () async {
      // 1) فتح الشفت
      final shift = await ord.posOpenShift(cashierId: cashierId, storeId: storeId, openingFloat: 200000);
      expect(shift.ok, true);

      // 2) العميل ينشئ كود تفويض للدفع المباشر عند الكاشير
      final authRes = await eng.createPosAuthCode(userId: customerId, amount: 240000);
      expect(authRes.ok, true);
      final authCode = authRes.data['code'] as String;

      // 3) الكاشير ينفذ البيع الرقمي
      final saleRes = await ord.posDigitalSale(
        cashierId: cashierId,
        storeId: storeId,
        customerPhone: '777000001',
        amount: 240000, // 2 علب شاي
        authCode: authCode,
      );
      expect(saleRes.ok, true);

      // التحقق من اتزان القيد المزدوج وميزان المراجعة
      final golden = await repo.goldenRule();
      expect(golden['balanced'], isTrue);
    });

    test('3. منع الكاشير غير المخول مالياً من السحب أو التسوية المصرفية', () async {
      // الكاشير لا يملك canWalletWithdraw أو canSettlement
      final staffList = await repo.storeStaffWithPermissions(merchantId);
      final found = staffList.firstWhere((s) => s.userId == cashierId);
      expect(found.canWalletWithdraw, isFalse);
      expect(found.canSettlement, isFalse);

      // محاولة طلب تسوية/سحب لغير المالك/غير المخول ترفض
      final withdrawRes = await ord.requestStorePayout(
        merchantId: cashierId,
        storeId: storeId,
        amountMinor: 50000,
        bankName: 'بنك الكريمي',
        iban: '1234567',
        payoutMethod: 'BANK',
      );
      expect(withdrawRes.ok, false);
      expect(withdrawRes.message, contains('لست مالكاً'));
    });
  });
}
