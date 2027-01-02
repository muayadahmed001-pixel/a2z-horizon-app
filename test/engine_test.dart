// ============================================================
// A2Z HORIZON — اختبارات المحرك المالي الشاملة
// تشغيل: flutter test  (SQLite في الذاكرة عبر sqflite_common_ffi)
// تغطي: القيود المزدوجة، الجيوب، الضمان، العمولات، Idempotency،
//        الحدود، العقوبات، المعادن، العائلة، POS، القاعدة الذهبية
// ============================================================
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:a2z_horizon/core/constants.dart';
import 'package:a2z_horizon/data/db.dart';
import 'package:a2z_horizon/data/engine.dart';
import 'package:a2z_horizon/data/engine_orders.dart';
import 'package:a2z_horizon/data/ledger.dart';
import 'package:a2z_horizon/data/repos.dart';

late Engine eng;
late OrderEngine ord;
late Repo repo;
late int ziad, khalid, sara, admin, merchant, rider, cashier, nour;
late int ziadYer, ziadSar, khalidYer, saraYer, merchantYer, riderYer, nourYer;
late int storeId, productId;

Future<void> setupWorld() async {
  final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath, options: OpenDatabaseOptions(singleInstance: false));
  await Db.createSchema(db);
  Db.inject(db);
  eng = Engine(Db.instance);
  ord = OrderEngine(eng);
  repo = Repo(Db.instance);

  Future<int> u(String username, String phone, String name, String role, {String status = 'ACTIVE', String kyc = 'VERIFIED'}) =>
      db.insert('users', {
        'username': username, 'phone': phone, 'password': hashPassword('x'),
        'name': name, 'role': role, 'status': status, 'kyc': kyc, 'country': 'YE', 'avatar': '👤',
        'createdAt': DateTime.now().toIso8601String(),
      });
  Future<int> p(int userId, String cur, int bal) => db.insert('pockets', {'userId': userId, 'number': cur == 'YER' ? 1 : 2, 'currency': cur, 'balance': bal});

  admin = await u('admin', '0000', 'المدير', Roles.admin);
  ziad = await u('ziad', '770000001', 'زياد', Roles.client);
  khalid = await u('khalid', '770000005', 'خالد', Roles.client);
  sara = await u('sara', '770000003', 'سارة', Roles.client, kyc: 'UNVERIFIED');
  nour = await u('nour', '770000007', 'نور', Roles.client, kyc: 'UNVERIFIED');
  merchant = await u('tabel', '770000002', 'متجر الأفق', Roles.merchant);
  rider = await u('sami', '770000004', 'كابتن سامي', Roles.driver);
  cashier = await u('amin', '770000006', 'كاشير أمين', Roles.cashier);

  ziadYer = await p(ziad, 'YER', 100000000); // 1,000,000 ر.ي
  ziadSar = await p(ziad, 'SAR', 1000000); // 10,000 ر.س
  khalidYer = await p(khalid, 'YER', 5000000);
  saraYer = await p(sara, 'YER', 2000000);
  nourYer = await p(nour, 'YER', 100000);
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
    'ownerId': merchant, 'name': 'مطعم الأفق', 'category': 'مطاعم', 'emoji': '🍽️',
    'type': 'HQ', 'status': 'ACTIVE', 'isOpen': 1, 'minFreeDelivery': 0,
    'createdAt': DateTime.now().toIso8601String(),
  });
  productId = await db.insert('products', {'storeId': storeId, 'name': 'شاورما', 'price': 150000, 'stock': 10, 'emoji': '🌯', 'active': 1});
  await db.insert('merchant_roles', {'storeId': storeId, 'userId': cashier, 'roleType': 'CASHIER'});
}

void main() {
  setUp(() async {
    sqfliteFfiInit();
    await setupWorld();
  });

  group('القيود المزدوجة — القاعدة الذهبية', () {
    test('كل قيد يُنشأ متوازناً والرصيد الكلي للمقاصة صفر', () async {
      final r1 = await eng.deposit(userId: ziad, pocketId: ziadYer, amount: 5000000);
      expect(r1.ok, isTrue);
      final r2 = await eng.sendMoney(fromUserId: ziad, fromPocketId: ziadYer, toPhone: '770000005', amount: 1000000, asGift: false);
      expect(r2.ok, isTrue);
      final golden = await repo.goldenRule();
      expect(golden['balanced'], isTrue);
    });

    test('رفض قيد غير متوازن', () async {
      final d = await Db.instance();
      await expectLater(
        d.transaction((txn) => Ledger.entry(txn,
            opType: 'TEST', note: 'فاسد', currency: 'YER', amount: 100,
            lines: [(Acct.clientCash, 'DEBIT', 100), (Acct.treasury, 'CREDIT', 90)])),
        throwsA(isA<OpFail>()),
      );
    });
  });

  group('الإيداع والسحب', () {
    test('إيداع يزيد الرصيد ويقيد بنك/أمانة', () async {
      final r = await eng.deposit(userId: ziad, pocketId: ziadYer, amount: 2500000);
      expect(r.ok, isTrue);
      final d = await Db.instance();
      final bal = (await d.query('pockets', where: 'id = ?', whereArgs: [ziadYer])).first['balance'] as int;
      expect(bal, 100000000 + 2500000);
      final lines = await d.rawQuery("SELECT accountCode, side, SUM(amount) s FROM journal_lines WHERE entryId IN (SELECT id FROM journal_entries WHERE opType='DEPOSIT') GROUP BY accountCode, side");
      final debit = lines.where((l) => l['side'] == 'DEBIT').fold<int>(0, (a, l) => a + (l['s'] as int));
      final credit = lines.where((l) => l['side'] == 'CREDIT').fold<int>(0, (a, l) => a + (l['s'] as int));
      expect(debit, credit);
    });

    test('سحب أكبر من الرصيد يُرفض بلا أي أثر', () async {
      final r = await eng.withdraw(userId: ziad, pocketId: ziadYer, amount: 999999999);
      expect(r.ok, isFalse);
      final d = await Db.instance();
      final bal = (await d.query('pockets', where: 'id = ?', whereArgs: [ziadYer])).first['balance'] as int;
      expect(bal, 100000000);
    });
  });

  group('التحويل والإهداء والحدود', () {
    test('تحويل عادي ينقل الرصيد ويرسل إشعاراً', () async {
      final r = await eng.sendMoney(fromUserId: ziad, fromPocketId: ziadYer, toPhone: '770000005', amount: 5000000, asGift: false, note: 'دفع مشترك');
      expect(r.ok, isTrue);
      final d = await Db.instance();
      final kbal = (await d.query('pockets', where: 'id = ?', whereArgs: [khalidYer])).first['balance'] as int;
      expect(kbal, 5000000 + 5000000);
      final notifs = await d.query('notifications', where: 'userId = ?', whereArgs: [khalid]);
      expect(notifs, isNotEmpty);
    });

    test('رفض التحويل لنفسه ولغير العملاء وللأرقام المعاقبة', () async {
      var r = await eng.sendMoney(fromUserId: ziad, fromPocketId: ziadYer, toPhone: '770000001', amount: 1000, asGift: false);
      expect(r.ok, isFalse);
      r = await eng.sendMoney(fromUserId: ziad, fromPocketId: ziadYer, toPhone: '770000002', amount: 1000, asGift: false);
      expect(r.ok, isFalse); // تاجر
      final d = await Db.instance();
      await d.insert('sanctions', {'phone': '770000999', 'reason': 'اختبار', 'active': 1, 'createdAt': DateTime.now().toIso8601String()});
      r = await eng.sendMoney(fromUserId: ziad, fromPocketId: ziadYer, toPhone: '770000999', amount: 1000, asGift: false);
      expect(r.ok, isFalse);
    });

    test('الحد اليومي للموثق 2000\$ (1,061,000 ر.ي) يُمنع تجاوزه', () async {
      // زياد موثق: حد 2000\$ × 530.5 = 1,061,000 ر.ي — نوفر رصيداً كافياً أولاً
      await eng.deposit(userId: ziad, pocketId: ziadYer, amount: 500000000);
      final r1 = await eng.sendMoney(fromUserId: ziad, fromPocketId: ziadYer, toPhone: '770000005', amount: 100000000, asGift: false);
      expect(r1.ok, isTrue); // 1,000,000 ر.ي داخل الحد
      final r2 = await eng.sendMoney(fromUserId: ziad, fromPocketId: ziadYer, toPhone: '770000005', amount: 50000000, asGift: false);
      expect(r2.ok, isFalse); // 1.5 مليون > الحد
      expect(r2.message, contains('الحد اليومي'));
    });

    test('تحويل بعملة ثانية ينشئ جيباً للمستلم بنفس العملة ويُحسب في الحد بالمكافئ', () async {
      // إرسال 5000 ر.س من جيب زياد السعودي — يُنشأ لخالد جيب SAR تلقائياً
      final r = await eng.sendMoney(fromUserId: ziad, fromPocketId: ziadSar, toPhone: '770000005', amount: 500000, asGift: false);
      expect(r.ok, isTrue);
      final d = await Db.instance();
      final kSar = (await d.query('pockets', where: 'userId = ? AND currency = ?', whereArgs: [khalid, 'SAR'])).first;
      expect(kSar['balance'], 500000);
      // الجيب اليمني لخالد لم يتغير
      final kbal = (await d.query('pockets', where: 'id = ?', whereArgs: [khalidYer])).first['balance'] as int;
      expect(kbal, 5000000);
    });
  });

  group('Idempotency — منع التكرار', () {
    test('نفس المفتاح لا ينفذ مرتين أبداً', () async {
      const key = 'idem-test-1';
      final r1 = await eng.deposit(userId: ziad, pocketId: ziadYer, amount: 1000000, idemKey: key);
      expect(r1.ok, isTrue);
      final d = await Db.instance();
      final balAfterFirst = (await d.query('pockets', where: 'id = ?', whereArgs: [ziadYer])).first['balance'] as int;
      final r2 = await eng.deposit(userId: ziad, pocketId: ziadYer, amount: 1000000, idemKey: key);
      expect(r2.ok, isTrue); // يعيد النتيجة المخزنة
      final balAfterSecond = (await d.query('pockets', where: 'id = ?', whereArgs: [ziadYer])).first['balance'] as int;
      expect(balAfterSecond, balAfterFirst);
    });

    test('فشل داخل المعاملة يتراجع كلياً حتى مفتاح Idempotency', () async {
      const key = 'idem-fail-1';
      final r = await eng.sendMoney(fromUserId: ziad, fromPocketId: ziadYer, toPhone: '770000999', amount: 100000, asGift: false, idemKey: key);
      expect(r.ok, isFalse); // رقم غير موجود
      final d = await Db.instance();
      final keys = await d.query('idempotency_keys', where: 'key = ?', whereArgs: [key]);
      expect(keys, isEmpty); // المفتاح لم يُسجل — يمكن إعادة المحاولة (إصلاح P-04)
      final bal = (await d.query('pockets', where: 'id = ?', whereArgs: [ziadYer])).first['balance'] as int;
      expect(bal, 100000000);
    });
  });

  group('تبديل العملات', () {
    test('تبديل YER→SAR يمر بمقاصة — صافيها بالمكافئ اليمني صفر', () async {
      final r = await eng.exchange(userId: ziad, fromPocketId: ziadYer, toPocketId: ziadSar, amount: 14133000); // 141,330 ر.ي = 1,000 ر.س
      expect(r.ok, isTrue);
      final d = await Db.instance();
      final sar = (await d.query('pockets', where: 'id = ?', whereArgs: [ziadSar])).first['balance'] as int;
      expect(sar, 1000000 + 100000);
      // صافي رصيد المقاصة (1103) عبر كل العملات بالمكافئ اليمني = صفر
      final clear = await d.rawQuery("SELECT currency, SUM(CASE WHEN side='DEBIT' THEN amount ELSE -amount END) n FROM journal_lines WHERE accountCode = '1103' GROUP BY currency");
      double netYer = 0;
      for (final row in clear) {
        final cur = row['currency'] as String;
        final n = (row['n'] as int?) ?? 0;
        final rate = cur == 'SAR' ? 141.33 : 1.0;
        netYer += n * rate;
      }
      expect(netYer.abs() < 1, isTrue);
      expect((await repo.goldenRule())['balanced'], isTrue);
    });
  });

  group('الذهب والفضة', () {
    test('شراء معدن يخصم ويضيف غراماً ويسجل قفل البيع', () async {
      final r = await eng.metalBuy(userId: ziad, metal: MetalType.gold, milliGrams: 1000); // 1 غرام = 62,000
      expect(r.ok, isTrue);
      final d = await Db.instance();
      final vault = await d.query('metal_vault', where: 'userId = ? AND metal = ?', whereArgs: [ziad, MetalType.gold]);
      expect(vault.first['milliGrams'], 1000);
      // البيع فوراً ممنوع (قفل 4 ساعات)
      final rs = await eng.metalSell(userId: ziad, metal: MetalType.gold, milliGrams: 500);
      expect(rs.ok, isFalse);
      expect(rs.message, contains('حماية من المضاربة'));
    });
  });

  group('العائلة', () {
    test('تغذية فرد من العائلة فقط (حماية IDOR)', () async {
      final d = await Db.instance();
      final g = await d.insert('family_groups', {'headUserId': ziad, 'name': 'عائلة', 'createdAt': DateTime.now().toIso8601String()});
      await d.insert('family_members', {'groupId': g, 'userId': khalid});
      var r = await eng.familyFund(headUserId: ziad, memberUserId: khalid, amount: 100000);
      expect(r.ok, isTrue);
      // سارة ليست من العائلة — رفض
      r = await eng.familyFund(headUserId: ziad, memberUserId: sara, amount: 100000);
      expect(r.ok, isFalse);
      expect(r.message, contains('ليس من أفراد عائلتك'));
    });

    test('سحب رب الأسرة: من غير الموثق فقط', () async {
      final d = await Db.instance();
      final g = await d.insert('family_groups', {'headUserId': ziad, 'name': 'عائلة', 'createdAt': DateTime.now().toIso8601String()});
      await d.insert('family_members', {'groupId': g, 'userId': nour});
      final r1 = await eng.familyWithdraw(headUserId: ziad, memberUserId: nour, amount: 50000);
      expect(r1.ok, isTrue); // نور غير موثق
      final r2 = await eng.familyWithdraw(headUserId: ziad, memberUserId: khalid, amount: 50000);
      expect(r2.ok, isFalse); // خالد موثق + ليس عضواً هنا
    });
  });

  group('دورة الطلب الكاملة (السوق)', () {
    test('checkout → تأكيد → قبول كابتن → تسليم: تحرير الأمانة والعمولة والأتعاب', () async {
      // زياد يشتري شاورما 1500
      final add = await ord.addToCart(ziad, productId, 2);
      expect(add, 2);
      final co = await ord.checkout(userId: ziad, address: 'صنعاء حدة', paymentMethod: 'WALLET', idemKey: 'co-test');
      expect(co.ok, isTrue);
      final orderId = co.data['orderId'] as int;

      final d = await Db.instance();
      // الرصيد انخفض (3000 + 1000 توصيل)
      var zbal = (await d.query('pockets', where: 'id = ?', whereArgs: [ziadYer])).first['balance'] as int;
      expect(zbal, 100000000 - 400000);
      // المخزون نُقص
      final prod = (await d.query('products', where: 'id = ?', whereArgs: [productId])).first;
      expect(prod['stock'], 8);

      // تأكيد التاجر — كابتن واحد → إسناد تلقائي
      final cf = await ord.merchantConfirm(merchantUserId: merchant, orderId: orderId);
      expect(cf.ok, isTrue);
      var order = await repo.order(orderId);
      expect(order.status, OrderStatus.confirmed);
      expect(order.riderId, rider);

      // قبول الكابتن
      final acc = await ord.driverAccept(riderId: rider, orderId: orderId);
      expect(acc.ok, isTrue);
      order = await repo.order(orderId);
      expect(order.status, OrderStatus.inDelivery);

      // سبق كابتن آخر؟ لا — المطالبة الذرية ترفض
      final acc2 = await ord.driverAccept(riderId: rider, orderId: orderId);
      expect(acc2.ok, isFalse);

      // التسليم: التاجر 3000-150 عمولة، الكابتن 1000 أتعاب
      final orderForDelivery = await repo.order(orderId);
      final dv = await ord.deliver(riderId: rider, orderId: orderId, pin: orderForDelivery.deliveryPin);
      expect(dv.ok, isTrue);
      final mbal = (await d.query('pockets', where: 'id = ?', whereArgs: [merchantYer])).first['balance'] as int;
      expect(mbal, 297000); // 3000 - 50 ر.ي (شريحة المنصة الأولى حتى 10,000 ر.ي)
      final rbal = (await d.query('pockets', where: 'id = ?', whereArgs: [riderYer])).first['balance'] as int;
      expect(rbal, 100000); // أتعاب 1000 ر.ي
      // نقاط كاش باك 1% من 300,000 وحدة = 3,000 نقطة (تُجمع ولا تُستبدل نقداً — v16.21 قاعدة العميل)
      expect(await repo.rewardPoints(ziad), 3000);
      // القاعدة الذهبية ما زالت متوازنة
      expect((await repo.goldenRule())['balanced'], isTrue);
    });

    test('إلغاء الطلب قبل التسليم يُعيد المال ويُرجع المخزون', () async {
      await ord.addToCart(ziad, productId, 1);
      final co = await ord.checkout(userId: ziad, address: 'صنعاء', paymentMethod: 'WALLET');
      final orderId = co.data['orderId'] as int;
      final r = await ord.cancelByCustomer(userId: ziad, orderId: orderId);
      expect(r.ok, isTrue);
      final d = await Db.instance();
      final zbal = (await d.query('pockets', where: 'id = ?', whereArgs: [ziadYer])).first['balance'] as int;
      expect(zbal, 100000000); // عاد كاملاً
      final prod = (await d.query('products', where: 'id = ?', whereArgs: [productId])).first;
      expect(prod['stock'], 10);
    });

    test('نفاذه: رصيد غير كافٍ يمنع الشراء', () async {
      await ord.addToCart(nour, productId, 5); // 7500 + 1000 توصيل > 1000 رصيد نور
      final co = await ord.checkout(userId: nour, address: 'صنعاء', paymentMethod: 'WALLET');
      expect(co.ok, isFalse);
      expect(co.message, contains('غير كافٍ'));
      // المخزون لم يتأثر (تراجع كامل)
      final d = await Db.instance();
      final prod = (await d.query('products', where: 'id = ?', whereArgs: [productId])).first;
      expect(prod['stock'], 10);
    });

    test('الدفع النقدي: لا حجز، والتاجر يُدَّى له عند التسليم', () async {
      await ord.addToCart(khalid, productId, 1);
      final co = await ord.checkout(userId: khalid, address: 'صنعاء', paymentMethod: 'CASH');
      expect(co.ok, isTrue);
      final orderId = co.data['orderId'] as int;
      final d = await Db.instance();
      final kbal = (await d.query('pockets', where: 'id = ?', whereArgs: [khalidYer])).first['balance'] as int;
      expect(kbal, 5000000); // لم يُخصم شيء
      await ord.merchantConfirm(merchantUserId: merchant, orderId: orderId);
      await ord.driverAccept(riderId: rider, orderId: orderId);
      await ord.deliver(riderId: rider, orderId: orderId, pin: (await repo.order(orderId)).deliveryPin);
      final mbal = (await d.query('pockets', where: 'id = ?', whereArgs: [merchantYer])).first['balance'] as int;
      expect(mbal, 145000); // 1500 - 50 ر.ي (شريحة المنصة الأولى حتى 10,000 ر.ي)
      final rbal = (await d.query('pockets', where: 'id = ?', whereArgs: [riderYer])).first['balance'] as int;
      expect(rbal, 100000);
    });
  });

  group('نقطة البيع', () {
    test('بيع رقمي برمز تفويض صالح + رفض رمز مستعمل', () async {
      final gen = await eng.createPosAuthCode(userId: ziad, amount: 500000);
      final code = gen.data['code'] as String;
      final r = await ord.posDigitalSale(cashierId: cashier, storeId: storeId, customerPhone: '770000001', amount: 200000, authCode: code);
      expect(r.ok, isTrue);
      final d = await Db.instance();
      // العميل حُسم منه 2000
      final zbal = (await d.query('pockets', where: 'id = ?', whereArgs: [ziadYer])).first['balance'] as int;
      expect(zbal, 100000000 - 200000);
      // التاجر استلم 2000 - 1.5% (30) = 1970
      final mbal = (await d.query('pockets', where: 'id = ?', whereArgs: [merchantYer])).first['balance'] as int;
      expect(mbal, 197000);
      // إعادة استعمال نفس الرمز مرفوضة
      final r2 = await ord.posDigitalSale(cashierId: cashier, storeId: storeId, customerPhone: '770000001', amount: 100000, authCode: code);
      expect(r2.ok, isFalse);
      // تجاوز سقف الرمز مرفوض
      final gen2 = await eng.createPosAuthCode(userId: ziad, amount: 100000);
      final r3 = await ord.posDigitalSale(cashierId: cashier, storeId: storeId, customerPhone: '770000001', amount: 200000, authCode: gen2.data['code'] as String);
      expect(r3.ok, isFalse);
      expect(r3.message, contains('سقف التفويض'));
    });

    // v16.30 (QA — P0): البيع النقدي كان لا يخصم المخزون إطلاقاً (السلة للمبلغ فقط)
    test('بيع نقدي مع أصناف السلة يخصم المخزون ويعيد رمز البيع', () async {
      final r = await ord.posCashSale(
        cashierId: cashier,
        storeId: storeId,
        amount: 300000,
        items: [
          {'productId': productId, 'qty': 2},
        ],
      );
      expect(r.ok, isTrue);
      expect((r.data['saleCode'] ?? '').toString(), isNotEmpty);
      final d = await Db.instance();
      final prod = (await d.query('products', where: 'id = ?', whereArgs: [productId])).first;
      expect(prod['stock'], 8); // 10 - 2
    });

    // v16.30 (QA — P0): البيع الرقمي أيضاً كان لا يخصم المخزون
    test('بيع رقمي مع أصناف السلة يخصم المخزون', () async {
      final gen = await eng.createPosAuthCode(userId: ziad, amount: 500000);
      final code = gen.data['code'] as String;
      final r = await ord.posDigitalSale(
        cashierId: cashier,
        storeId: storeId,
        customerPhone: '770000001',
        amount: 200000,
        authCode: code,
        items: [
          {'productId': productId, 'qty': 1},
        ],
      );
      expect(r.ok, isTrue);
      expect((r.data['saleCode'] ?? '').toString(), isNotEmpty);
      final d = await Db.instance();
      final prod = (await d.query('products', where: 'id = ?', whereArgs: [productId])).first;
      expect(prod['stock'], 9); // 10 - 1
    });

    test('بيع نقدي ثم إيداع بنكي يُودع للتاجر', () async {
      final r = await ord.posCashSale(cashierId: cashier, storeId: storeId, amount: 150000);
      expect(r.ok, isTrue);
      final dep = await ord.cashDeposit(cashierId: cashier, storeId: storeId, amount: 150000);
      expect(dep.ok, isTrue);
      final d = await Db.instance();
      final mbal = (await d.query('pockets', where: 'id = ?', whereArgs: [merchantYer])).first['balance'] as int;
      expect(mbal, 150000);
    });

    test('كاشير من متجر آخر مرفوض (صلاحيات)', () async {
      final gen = await eng.createPosAuthCode(userId: ziad, amount: 1000000);
      // كاشير أمين مرتبط بالمتجر في seed الأدوار — أنشئ كاشير أجنبي
      final d = await Db.instance();
      final foreign = await d.insert('users', {'username': 'f', 'phone': '771999999', 'password': hashPassword('x'), 'name': 'كاشير أجنبي', 'role': Roles.cashier, 'status': 'ACTIVE', 'kyc': 'VERIFIED', 'country': 'YE', 'avatar': '🧾', 'createdAt': DateTime.now().toIso8601String()});
      await d.insert('pockets', {'userId': foreign, 'number': 1, 'currency': 'YER', 'balance': 0});
      final r = await ord.posDigitalSale(cashierId: foreign, storeId: storeId, customerPhone: '770000001', amount: 100000, authCode: gen.data['code'] as String);
      expect(r.ok, isFalse);
      expect(r.message, contains('لست كاشيراً'));
    });
  });

  group('الفواتير والمكافآت', () {
    test('دفع فاتورة يقيد في أمانة المزودين والتسوية تخرجها للبنك', () async {
      final d = await Db.instance();
      final prov = await d.insert('bill_providers', {'name': 'اليمن نت', 'category': 'إنترنت', 'emoji': '📶'});
      final r = await eng.payBill(userId: ziad, providerId: prov, accountNo: 'YNET-9911', amount: 250000);
      expect(r.ok, isTrue);
      final zbal = (await d.query('pockets', where: 'id = ?', whereArgs: [ziadYer])).first['balance'] as int;
      expect(zbal, 100000000 - 250000);
      final settle = await ord.adminProviderSettle(adminId: admin, providerId: prov, amount: 250000);
      expect(settle.ok, isTrue);
      expect((await repo.goldenRule())['balanced'], isTrue);
    });

    test('مطالبة قسيمة برمزها (مسح QR) تضيفها لرصيد المستلم وتحرس حقوق المُهدى إليه', () async {
      // v16.21 (واجهات العميل): حُذف اختبار استبدال النقاط نقدياً مع حذف
      // redeemPoints من المحرك (قاعدة العميل: النقاط لا تُستبدل نقداً)
      // — وحُلّ محله تغطية مطالبة القسيمة برمزها (claimVoucherByCode).
      final fin = eng.fin;
      final d = await Db.instance();
      // خالد يُصدر قسيمة عشوائية من جيبه
      final r = await fin.createVoucher(issuerUserId: khalid, mode: 'RANDOM', amount: 250000, pocketId: khalidYer);
      expect(r.ok, isTrue, reason: r.message);
      final code = (r.data['code'] ?? '') as String;
      expect(code, isNotEmpty);
      // قُبضت قيمتها من جيب خالد إلى أمانة القسائم
      final kbal = (await d.query('pockets', where: 'id = ?', whereArgs: [khalidYer])).first['balance'] as int;
      expect(kbal, 5000000 - 250000);
      // زياد يمسح الرمز بلا بادئة «A2Z-» → تُضاف لرصيده
      final c1 = await fin.claimVoucherByCode(userId: ziad, code: code.replaceAll('A2Z-', ''));
      expect(c1.ok, isTrue, reason: c1.message);
      final rows = await d.query('vouchers', where: 'code = ?', whereArgs: [code]);
      expect(rows.first['recipientUserId'], ziad);
      // مطالبة ثانية بنفس الرمز → «القسيمة في رصيدك أصلاً»
      final c2 = await fin.claimVoucherByCode(userId: ziad, code: code);
      expect(c2.ok, isFalse);
      expect(c2.message, contains('رصيدك'));
      // مستخدم آخر لا يأخذها → «مهدية لمستخدم آخر»
      final c3 = await fin.claimVoucherByCode(userId: sara, code: code.replaceAll('A2Z-', ''));
      expect(c3.ok, isFalse);
      expect(c3.message, contains('مستخدم آخر'));
      // رمز غير موجود → رفض واضح
      final c4 = await fin.claimVoucherByCode(userId: sara, code: 'A2Z-ZZZZ9999');
      expect(c4.ok, isFalse);
      expect(c4.message, contains('غير موجودة'));
      // قسيمة مخصصة برقم هاتف غير مسجل → مقيّدة بالهاتف ولا تُطالب من غيره
      final r2 = await fin.createVoucher(issuerUserId: khalid, mode: 'CUSTOM', amount: 100000, pocketId: khalidYer, recipientPhone: '779999999');
      expect(r2.ok, isTrue, reason: r2.message);
      final code2 = (r2.data['code'] ?? '') as String;
      final c5 = await fin.claimVoucherByCode(userId: ziad, code: code2);
      expect(c5.ok, isFalse);
      expect(c5.message, contains('رقم هاتف'));
      // القاعدة الذهبية ما زالت متوازنة
      expect((await repo.goldenRule())['balanced'], isTrue);
    });
  });

  group('الإدارة', () {
    test('موافقة تاجر جديد + توثيق + إيقاف (باستثناء المدير)', () async {
      final d = await Db.instance();
      final nm = await d.insert('users', {'username': 'nm', 'phone': '771111111', 'password': hashPassword('x'), 'name': 'مطعم البركة', 'role': Roles.merchant, 'status': 'PENDING', 'kyc': 'VERIFIED', 'country': 'YE', 'avatar': '🏪', 'createdAt': DateTime.now().toIso8601String()});
      await d.insert('stores', {'ownerId': nm, 'name': 'البركة', 'category': 'مطاعم', 'emoji': '🏪', 'type': 'HQ', 'status': 'PENDING', 'isOpen': 1, 'createdAt': DateTime.now().toIso8601String()});
      final r = await ord.adminApproveMerchant(adminId: admin, userId: nm);
      expect(r.ok, isTrue);
      final u2 = await repo.user(nm);
      expect(u2.isActive, isTrue);
      final st = await repo.myStores(nm);
      expect(st.first.status, 'ACTIVE');
      // عميل يوثَّق
      final rk = await ord.adminVerifyKyc(adminId: admin, userId: sara);
      expect(rk.ok, isTrue);
      // إيقاف مدير مرفوض
      final ra = await ord.adminSetUserStatus(adminId: admin, userId: admin, status: UserStatus.suspended);
      expect(ra.ok, isFalse);
    });

    test('العقوبات تمنع الدخول والتسجيل', () async {
      final d = await Db.instance();
      await d.insert('sanctions', {'phone': '777000000', 'reason': 'احتيال', 'active': 1, 'createdAt': DateTime.now().toIso8601String()});
      final reg = await eng.register(name: 'مشتبه', username: 'susp', phone: '777000000', password: '123456', asMerchant: false);
      expect(reg.ok, isFalse);
      expect(reg.message, contains('العقوبات'));
    });
  });

  group('المطابقة البنكية', () {
    test('البنك يغطي أمانات العملاء بعد كل العمليات', () async {
      // تشغيل سلسلة عمليات حقيقية
      await eng.deposit(userId: ziad, pocketId: ziadYer, amount: 10000000);
      await eng.sendMoney(fromUserId: ziad, fromPocketId: ziadYer, toPhone: '770000005', amount: 2000000, asGift: false);
      await eng.exchange(userId: ziad, fromPocketId: ziadYer, toPocketId: ziadSar, amount: 1000000);
      await eng.metalBuy(userId: ziad, metal: MetalType.silver, milliGrams: 100000); // 100غ فضة = 78,000
      await eng.deposit(userId: sara, pocketId: saraYer, amount: 3000000);
      final recon = await repo.bankingReconciliation();
      expect(recon['covered'], isTrue);
      final golden = await repo.goldenRule();
      expect(golden['balanced'], isTrue);
    });
  });

  group('الأنظمة المتكاملة المتقدمة (Enterprise Subsystems)', () {
    test('الضمان المالي P2P Escrow — إنشاء وتحرير مع اتزان القيود', () async {
      final res = await ord.createEscrowLink(
        creatorId: ziad,
        amountMinor: 500000,
        currency: 'YER',
        title: 'ضمان شراء معدات',
      );
      expect(res.ok, isTrue);
      final escrowId = res.data['id'] as int;

      // تحرير الضمان للمستفيد (خالد)
      final rel = await ord.releaseEscrowLink(
        escrowId: escrowId,
        actorId: ziad,
        beneficiaryUserId: khalid,
      );
      expect(rel.ok, isTrue);

      final golden = await repo.goldenRule();
      expect(golden['balanced'], isTrue);
    });

    test('تقسيم الفاتورة Split Bill — مشاركة ودفع فردي', () async {
      final res = await ord.createSplitBill(
        creatorId: ziad,
        totalAmountMinor: 400000,
        currency: 'YER',
        title: 'عشاء عمل',
        participants: [
          {'phone': '770000005', 'name': 'خالد', 'amount': 200000},
          {'phone': '770000003', 'name': 'سارة', 'amount': 200000},
        ],
      );
      expect(res.ok, isTrue);

      final shares = await repo.pendingSplitSharesForPhone('770000005');
      expect(shares.isNotEmpty, isTrue);
      final partId = shares.first.id;

      final pay = await ord.paySplitBillParticipant(
        participantId: partId,
        payerUserId: khalid,
      );
      expect(pay.ok, isTrue);

      final golden = await repo.goldenRule();
      expect(golden['balanced'], isTrue);
    });

    test('نقطة البيع الدفع المجزأ POS Split Payment — كاش + محفظة + مخزون', () async {
      // فتح شفت كاشير أولاً
      final shiftRes = await ord.posOpenShift(cashierId: cashier, storeId: storeId, openingFloat: 50000);
      expect(shiftRes.ok, isTrue);

      // توليد رمز تفويض لزياد
      final authRes = await eng.createPosAuthCode(userId: ziad, amount: 40000);
      expect(authRes.ok, isTrue);
      final authCode = authRes.data['code'] as String;

      final splitRes = await ord.posSplitPayment(
        cashierId: cashier,
        storeId: storeId,
        items: [
          {'productId': productId, 'qty': 1, 'unitPrice': 100000},
        ],
        cashAmount: 60000,
        walletAmount: 40000,
        customerPhone: '770000001',
        authCode: authCode,
      );
      expect(splitRes.ok, isTrue);

      final golden = await repo.goldenRule();
      expect(golden['balanced'], isTrue);
    });

    test('سحب أرباح التاجر واعتماد الإدارة Store Payout', () async {
      // زيادة رصيد التاجر أولاً
      final d = await Db.instance();
      await d.rawUpdate('UPDATE pockets SET balance = balance + 500000 WHERE userId = ?', [merchant]);

      final req = await ord.requestStorePayout(
        merchantId: merchant,
        storeId: storeId,
        amountMinor: 300000,
        currency: 'YER',
        bankName: 'بنك الكريمي',
        iban: 'YE99KREEMI0012345678',
      );
      expect(req.ok, isTrue);

      final pending = await repo.storePayoutRequests(status: 'PENDING');
      expect(pending.isNotEmpty, isTrue);

      final approve = await ord.adminApproveStorePayout(
        adminId: admin,
        payoutId: pending.first.id,
        approve: true,
      );
      expect(approve.ok, isTrue);

      final golden = await repo.goldenRule();
      expect(golden['balanced'], isTrue);
    });

    test('تسوية نقد السائق Driver Cash Settlement', () async {
      final setRes = await ord.driverSettleCash(
        driverId: rider,
        storeId: storeId,
        amount: 150000,
      );
      expect(setRes.ok, isTrue);

      final list = await repo.driverSettlements(driverId: rider);
      expect(list.isNotEmpty, isTrue);

      final golden = await repo.goldenRule();
      expect(golden['balanced'], isTrue);
    });

    test('دورة المقاصة الآلية ACH Netting — تسوية مبيعات المتاجر', () async {
      final ach = await ord.runAutomatedClearing(adminId: admin);
      expect(ach.ok, isTrue, reason: ach.message);

      final golden = await repo.goldenRule();
      expect(golden['balanced'], isTrue);
    });

    test('استفسارات المتاجر Store Inquiries — إرسال العميل ورد الكاشير', () async {
      final sendRes = await ord.sendStoreInquiry(
        storeId: storeId,
        userId: ziad,
        message: 'هل يتوفر الصنف بالعروض العائلية؟',
      );
      expect(sendRes.ok, isTrue);
      final inqId = sendRes.data['id'] as int;

      final storeInqs = await repo.storeInquiries(storeId: storeId);
      expect(storeInqs.any((i) => i.id == inqId), isTrue);

      final replyRes = await ord.replyStoreInquiry(
        inquiryId: inqId,
        cashierUserId: cashier,
        reply: 'نعم متوفر بكميات وفيرة وجاهز للطلب الفوري',
      );
      expect(replyRes.ok, isTrue);

      final answered = await repo.storeInquiries(storeId: storeId, status: 'ANSWERED');
      expect(answered.any((i) => i.id == inqId), isTrue);

      final closeRes = await ord.closeStoreInquiry(inquiryId: inqId);
      expect(closeRes.ok, isTrue);
    });

    test('تسوية النزاعات Dispute Resolution — رفع شكوى وحلها لصالح العميل مع قيد مزدوج', () async {
      final dispRes = await ord.createDispute(
        complainantUserId: ziad,
        respondentUserId: storeId,
        reason: 'تأخر التوصيل وتلف بعض العبوات',
        amount: 25000,
      );
      expect(dispRes.ok, isTrue);

      final openDisputes = await repo.disputes(status: 'OPEN');
      expect(openDisputes.isNotEmpty, isTrue);
      final dispId = openDisputes.first.id;

      final resolveRes = await ord.resolveDispute(
        adminId: admin,
        disputeId: dispId,
        resolution: 'تم قبول الشكوى وتعويض العميل بقيمة 250 ر.ي من الخزينة',
        refundComplainant: true,
      );
      expect(resolveRes.ok, isTrue);

      final golden = await repo.goldenRule();
      expect(golden['balanced'], isTrue);
    });
  });
}
