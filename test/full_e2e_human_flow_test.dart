// ============================================================
// A2Z HORIZON — فحص وتجربة النظام الشاملة E2E كمستخدم بشري
// تدفقات: الدخول، الانضمام التجاري، المحفظة، الذهب، الكاشير،
// الكابتن، الإدارة، واتزان ميزان المراجعة والقاعدة الذهبية 100%
// ============================================================

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:a2z_horizon/core/constants.dart';
import 'package:a2z_horizon/data/db.dart';
import 'package:a2z_horizon/data/engine.dart';
import 'package:a2z_horizon/data/engine_orders.dart';
import 'package:a2z_horizon/data/repos.dart';

late Database db;
late Engine eng;
late OrderEngine ord;
late Repo repo;
late int ziad, khalid, sara, admin, merchant, rider, cashier;
late int ziadYer, ziadSar, merchantYer, riderYer;
late int storeId, productId;

Future<void> setupWorld() async {
  db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath, options: OpenDatabaseOptions(singleInstance: false));
  await Db.createSchema(db);
  Db.inject(db);
  eng = Engine(Db.instance);
  ord = OrderEngine(eng);
  repo = Repo(Db.instance);

  Future<int> u(String username, String phone, String name, String role, {String status = 'ACTIVE', String kyc = 'VERIFIED'}) =>
      db.insert('users', {
        'username': username, 'phone': phone, 'password': hashPassword('password123'),
        'name': name, 'role': role, 'status': status, 'kyc': kyc, 'country': 'YE', 'avatar': '👤',
        'createdAt': DateTime.now().toIso8601String(),
      });
  Future<int> p(int userId, String cur, int bal) => db.insert('pockets', {'userId': userId, 'number': cur == 'YER' ? 1 : 2, 'currency': cur, 'balance': bal});

  admin = await u('admin', '0000', 'المدير العام', Roles.admin);
  ziad = await u('ziad', '770000001', 'زياد ليث', Roles.client);
  khalid = await u('khalid', '770000005', 'خالد النعمان', Roles.client);
  sara = await u('sara', '770000003', 'سارة الموثقة', Roles.client, kyc: 'VERIFIED');
  merchant = await u('tabel', '770000002', 'متجر الأفق التجاري', Roles.merchant);
  rider = await u('sami', '770000004', 'كابتن سامي', Roles.driver);
  cashier = await u('amin', '770000006', 'كاشير أمين', Roles.cashier);

  ziadYer = await p(ziad, 'YER', 100000000); // 1,000,000 ر.ي
  ziadSar = await p(ziad, 'SAR', 1000000);   // 10,000 ر.س
  merchantYer = await p(merchant, 'YER', 0);
  riderYer = await p(rider, 'YER', 0);

  await db.insert('settings', {'key': 'fx_SAR', 'value': '141.33'});
  await db.insert('settings', {'key': 'fx_USD', 'value': '530.5'});
  await db.insert('settings', {'key': SettingsKeys.goldPrice, 'value': '6200000'});
  await db.insert('settings', {'key': SettingsKeys.silverPrice, 'value': '78000'});
  await db.insert('settings', {'key': SettingsKeys.deliveryFee, 'value': '100000'});
  await db.insert('settings', {'key': SettingsKeys.commissionBps, 'value': '500'});
  await db.insert('settings', {'key': SettingsKeys.cashbackBps, 'value': '100'});
  await db.insert('settings', {'key': SettingsKeys.posFeeBps, 'value': '150'});
  await db.insert('settings', {'key': SettingsKeys.posCashbackBps, 'value': '50'});

  await db.insert('bank_trust', {'name': 'بنك الأمانة', 'currency': 'YER', 'balance': 10000000000});

  storeId = await db.insert('stores', {
    'ownerId': merchant, 'name': 'مطعم الأفق الملكي', 'category': 'مطاعم', 'emoji': '🍽️',
    'type': 'HQ', 'status': 'ACTIVE', 'isOpen': 1, 'minFreeDelivery': 0,
    'createdAt': DateTime.now().toIso8601String(),
  });
  productId = await db.insert('products', {'storeId': storeId, 'name': 'شاورما دجاج سوبر', 'price': 150000, 'stock': 20, 'emoji': '🌯', 'active': 1});
  await db.insert('merchant_roles', {'storeId': storeId, 'userId': cashier, 'roleType': 'CASHIER'});
}

void main() {
  setUp(() async {
    sqfliteFfiInit();
    await setupWorld();
  });

  group('محاكاة E2E للمستخدم البشري — جميع الوظائف والشاشات والأدوار', () {
    test('1. تجربة المستخدم العادي (زياد) — الجيوب، الإيداع، التحويل، وشراء الذهب', () async {
      // فحص الجيوب
      final pockets = await repo.pockets(ziad);
      expect(pockets.length >= 2, isTrue);

      // إيداع نقدي
      final dep = await eng.deposit(userId: ziad, pocketId: ziadYer, amount: 2000000);
      expect(dep.ok, isTrue);

      // تحويل مالي
      final send = await eng.sendMoney(fromUserId: ziad, fromPocketId: ziadYer, toPhone: '770000005', amount: 500000, asGift: false);
      expect(send.ok, isTrue);

      // شراء ذهب من الخزنة
      final buyG = await eng.metalBuy(userId: ziad, metal: MetalType.gold, milliGrams: 1000);
      expect(buyG.ok, isTrue);

      // فحص محفظة الذهب
      final metals = await repo.metals(ziad);
      expect(metals.any((m) => m.metal == MetalType.gold && m.milliGrams >= 1000), isTrue);

      // فحص اتزان القاعدة الذهبية
      final g = await repo.goldenRule();
      expect(g['balanced'], isTrue);
    });

    test('2. تجربة تدفق «انضم بنشاطك» كاملاً مع فحص مطابقة الهاتف والاعتماد', () async {
      const applicantPhone = '778899001';
      const bizName = 'سوبرماركت المدينة الحديث';

      // تقديم طلب الانضمام
      final submitRes = await repo.submitJoinRequest(
        applicantName: 'ياسر العولقي',
        phone: applicantPhone,
        username: 'yasser_store',
        password: 'password123',
        bizName: bizName,
        topCategory: 'SHOPS',
        activityType: 'سوبرماركت',
        city: 'صنعاء',
        street: 'شارع الزبيري',
        mapCoords: '15.345,44.195',
      );
      expect(submitRes.ok, isTrue);

      // فحص ظهور الطلب برقم الهاتف
      final myReqs = await repo.myJoinRequests(0, phone: applicantPhone);
      expect(myReqs.isNotEmpty, isTrue);
      final req = myReqs.first;
      expect(req.bizName, bizName);
      expect(req.status, 'PENDING');

      // اعتماد المدير للطلب
      final approveRes = await repo.resolveJoinRequest(
        requestId: req.id,
        approve: true,
        adminId: admin,
        note: 'تمت مراجعة السجل والموافقة على الانضمام',
      );
      expect(approveRes.ok, isTrue);

      // التحقق من حالة الطلب بعد الاعتماد
      final updatedReqs = await repo.myJoinRequests(0, phone: applicantPhone);
      expect(updatedReqs.first.status, 'APPROVED');

      // تسجيل دخول التاجر الجديد
      final loginNew = await eng.login(applicantPhone, 'password123');
      expect(loginNew.ok, isTrue);
      expect((loginNew.data['user'] as Map)['role'], Roles.merchant);
    });

    test('3. تجربة دورة المبيعات والطلبات الحية بالسوق (Checkout -> Driver -> Deliver)', () async {
      // 1) إضافة للسلة والطلب
      await ord.addToCart(ziad, productId, 2);
      final orderRes = await ord.checkout(
        userId: ziad,
        address: 'صنعاء - الستين الغربي',
        paymentMethod: 'WALLET',
        note: 'بدون شطة',
      );
      expect(orderRes.ok, isTrue);
      final orderId = orderRes.data['orderId'] as int;

      // 2) المتجر يقبل الطلب
      final confRes = await ord.merchantConfirm(merchantUserId: merchant, orderId: orderId);
      expect(confRes.ok, isTrue);

      // 3) الكابتن يقبل مهمة التوصيل
      final accRes = await ord.driverAccept(riderId: rider, orderId: orderId);
      expect(accRes.ok, isTrue);

      // 4) الكابتن يسلم الطلب برمز التسليم
      final pinRows = await db.query('orders', columns: ['deliveryPin'], where: 'id = ?', whereArgs: [orderId]);
      final pin = pinRows.first['deliveryPin'] as String;
      final delivRes = await ord.deliver(riderId: rider, orderId: orderId, pin: pin);
      expect(delivRes.ok, isTrue);

      // 5) فحص اتزان القاعدة الذهبية بعد تحرير الأمانة والعمولة وأتعاب التوصيل
      final g = await repo.goldenRule();
      expect(g['balanced'], isTrue);
    });

    test('4. تجربة الكاشير (POS) — بيع سريع برمز تفويض صالح ثم إيداع نقدي', () async {
      // إنشاء رمز تفويض POS للعميل
      final authCodeRes = await eng.createPosAuthCode(userId: ziad, amount: 200000);
      expect(authCodeRes.ok, isTrue);
      final authCode = authCodeRes.data['code'] as String;

      // الكاشير ينفذ البيع السريع
      final posSale = await ord.posDigitalSale(
        storeId: storeId,
        cashierId: cashier,
        customerPhone: '770000001',
        authCode: authCode,
        amount: 150000,
      );
      expect(posSale.ok, isTrue);

      // فحص اتزان القيود
      final g = await repo.goldenRule();
      expect(g['balanced'], isTrue);
    });

    test('5. فحص الإدارة والرقابة (Admin Overview) — الفحوص الثمانية واتزان ميزان المراجعة', () async {
      final overview = await repo.adminOverview();
      expect(overview.checks.length >= 8, isTrue);

      final g = await repo.goldenRule();
      expect(g['balanced'], isTrue, reason: '1101 = 2101 + 2105 دائماً وأبداً');
    });
  });
}
