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

  group('الجزء 4: المحافظ والجيوب والعملة ورسوم المنصة المتدرجة والحساب العائلي المقيد وباقات الإحالة', () {
    late Database rawDb;
    late Engine eng;
    late OrderEngine ord;
    late Repo repo;
    late int headUserId;
    late int headPocketId;
    late int merchantUserId;
    late int storeId;
    late int riderUserId;
    late int adminUserId;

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

      // 1. العميل (رب الأسرة)
      headUserId = await rawDb.insert('users', {
        'username': 'ziad_head',
        'phone': '777000001',
        'password': hashPassword('123456'),
        'name': 'زياد ليث (رب الأسرة)',
        'role': Roles.client,
        'status': 'ACTIVE',
        'kyc': 'VERIFIED',
        'country': 'YE',
        'avatar': '👤',
        'createdAt': DateTime.now().toIso8601String(),
      });

      headPocketId = await rawDb.insert('pockets', {
        'userId': headUserId,
        'number': 1,
        'currency': 'YER',
        'balance': 50000000, // 500,000 YER in minor units
      });

      // 2. التاجر والمتجر
      merchantUserId = await rawDb.insert('users', {
        'username': 'owais_merchant',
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

      await rawDb.insert('pockets', {
        'userId': merchantUserId,
        'number': 1,
        'currency': 'YER',
        'balance': 0,
      });

      storeId = await rawDb.insert('stores', {
        'ownerId': merchantUserId,
        'name': 'سوبرماركت البركة الرئيسي',
        'category': 'SUPERMARKET',
        'emoji': '🏪',
        'type': 'HQ',
        'rating': 4.9,
        'isOpen': 1,
        'balance': 0,
        'createdAt': DateTime.now().toIso8601String(),
      });

      // 3. الكابتن / السائق
      riderUserId = await rawDb.insert('users', {
        'username': 'rider_khaled',
        'phone': '777000004',
        'password': hashPassword('123456'),
        'name': 'الكابتن خالد',
        'role': Roles.driver,
        'status': 'ACTIVE',
        'kyc': 'VERIFIED',
        'country': 'YE',
        'avatar': '🛵',
        'createdAt': DateTime.now().toIso8601String(),
      });

      await rawDb.insert('pockets', {
        'userId': riderUserId,
        'number': 1,
        'currency': 'YER',
        'balance': 0,
      });

      // 4. المدير / Admin
      adminUserId = await rawDb.insert('users', {
        'username': 'admin_omar',
        'phone': '777000000',
        'password': hashPassword('123456'),
        'name': 'عمر المدير',
        'role': Roles.admin,
        'status': 'ACTIVE',
        'kyc': 'VERIFIED',
        'country': 'YE',
        'avatar': '👑',
        'createdAt': DateTime.now().toIso8601String(),
      });

      await rawDb.insert('settings', {'key': 'fx_SAR', 'value': '141.33'});
      await rawDb.insert('settings', {'key': 'fx_USD', 'value': '530.5'});
      await rawDb.insert('settings', {'key': SettingsKeys.deliveryFee, 'value': '100000'});
      await rawDb.insert('settings', {'key': SettingsKeys.cashbackBps, 'value': '100'});
    });

    tearDown(() async {
      await rawDb.close();
    });

    test('1. حساب رسوم المنصة المتدرجة بدقة وفق الشرائح الخمس', () {
      // شريحة 1: حتى 10,000 ر.ي (1,000,000 فلس) -> 50 ر.ي (5,000 فلس)
      expect(calculateTieredPlatformCommission(500000), 5000);
      expect(calculateTieredPlatformCommission(1000000), 5000);

      // شريحة 2: أكثر من 10,000 إلى 25,000 ر.ي -> 80 ر.ي (8,000 فلس)
      expect(calculateTieredPlatformCommission(1000100), 8000);
      expect(calculateTieredPlatformCommission(2500000), 8000);

      // شريحة 3: أكثر من 25,000 إلى 50,000 ر.ي -> 100 ر.ي (10,000 فلس)
      expect(calculateTieredPlatformCommission(2500100), 10000);
      expect(calculateTieredPlatformCommission(5000000), 10000);

      // شريحة 4: أكثر من 50,000 إلى 100,000 ر.ي -> 180 ر.ي (18,000 فلس)
      expect(calculateTieredPlatformCommission(5000100), 18000);
      expect(calculateTieredPlatformCommission(10000000), 18000);

      // شريحة 5: أكثر من 100,000 ر.ي -> 200 ر.ي (20,000 فلس)
      expect(calculateTieredPlatformCommission(10000100), 20000);
      expect(calculateTieredPlatformCommission(35000000), 20000);
    });

    test('2. تسوية رصيد الفرع التشغيلي وطلب السحب متعدد القنوات (BANK, WALLET, AGENT)', () async {
      // Insert product and deliver an order to credit store.balance
      final prodId = await rawDb.insert('products', {
        'storeId': storeId,
        'name': 'كيس أرز بسمتي 10 كجم',
        'price': 2000000, // 20,000 YER
        'stock': 10,
        'active': 1,
        'unit': 'كيس',
      });

      // Add to cart & checkout order
      await ord.addToCart(headUserId, prodId, 1);
      final chk = await ord.checkout(
        userId: headUserId,
        address: 'صنعاء - شارع حدة',
        paymentMethod: 'WALLET',
        pocketId: headPocketId,
      );
      expect(chk.ok, isTrue);
      final orderData = chk.data as Map<String, dynamic>;
      final orderId = orderData['orderId'] as int;

      // Merchant confirms, driver accepts and delivers
      final conf = await ord.merchantConfirm(merchantUserId: merchantUserId, orderId: orderId);
      expect(conf.ok, isTrue);

      final acc = await ord.driverAccept(riderId: riderUserId, orderId: orderId);
      expect(acc.ok, isTrue);

      final deliv = await ord.deliver(riderId: riderUserId, orderId: orderId, pin: (await repo.order(orderId)).deliveryPin);
      expect(deliv.ok, isTrue);

      // Net merchant balance: 20,000 YER - 80 YER commission = 19,920 YER = 1,992,000 فلس
      final s = await repo.store(storeId);
      expect(s.balance, equals(1992000));

      // Attempt payout exceeding balance -> should fail
      final excessPayout = await ord.requestStorePayout(
        merchantId: merchantUserId,
        storeId: storeId,
        amountMinor: 2500000,
        bankName: 'بنك الكريمي',
        iban: 'YE0001',
        payoutMethod: 'BANK',
      );
      expect(excessPayout.ok, isFalse);

      // Payout via WALLET for 10,000 YER (1,000,000 فلس) -> should succeed
      final payoutRes = await ord.requestStorePayout(
        merchantId: merchantUserId,
        storeId: storeId,
        amountMinor: 1000000,
        bankName: 'محفظة جيب',
        iban: '777000003',
        payoutMethod: 'WALLET',
      );
      expect(payoutRes.ok, isTrue);

      // Payout requests list contains method
      final reqs = await repo.storePayoutRequests(storeId: storeId);
      expect(reqs.length, 1);
      expect(reqs.first.payoutMethod, equals('WALLET'));
      expect(reqs.first.amount, equals(1000000));

      // Admin approves payout -> store balance deducted
      final approveRes = await ord.adminApproveStorePayout(
        adminId: adminUserId,
        payoutId: reqs.first.id,
        approve: true,
      );
      expect(approveRes.ok, isTrue);

      final storeAfter = await repo.store(storeId);
      expect(storeAfter.balance, equals(1992000 - 1000000));
    });

    test('3. الحساب العائلي المقيد: منع الإيداع والسحب الذاتي، وإتاحة تمويل واسترداد رب الأسرة', () async {
      final groupId = await rawDb.insert('family_groups', {
        'headUserId': headUserId,
        'name': 'عائلة زياد',
        'createdAt': DateTime.now().toIso8601String(),
      });

      // Create managed family member under head
      final memberRes = await repo.createManagedFamilyMember(
        headUserId: headUserId,
        groupId: groupId,
        name: 'أحمد زياد (ابن قاصر)',
        username: 'ahmed_ziad',
        password: 'password123',
        phone: '777000999',
      );
      expect(memberRes.ok, isTrue);

      final memberUser = await repo.userByPhone('777000999');
      expect(memberUser, isNotNull);
      expect(memberUser!.isFamilyRestricted, isTrue);
      expect(memberUser.familyHeadId, equals(headUserId));

      final memberPockets = await repo.pockets(memberUser.id);
      expect(memberPockets.isNotEmpty, isTrue);
      final memberPocket = memberPockets.first;

      // Restricted member tries to deposit directly -> BLOCKED
      final depRes = await eng.deposit(
        userId: memberUser.id,
        pocketId: memberPocket.id,
        amount: 500000,
      );
      expect(depRes.ok, isFalse);
      expect(depRes.message, contains('الحساب العائلي التابع لا يسمح'));

      // Restricted member tries to withdraw directly -> BLOCKED
      final withRes = await eng.withdraw(
        userId: memberUser.id,
        pocketId: memberPocket.id,
        amount: 100000,
      );
      expect(withRes.ok, isFalse);
      expect(withRes.message, contains('الحساب العائلي التابع لا يسمح'));

      // Head funds member pocket via familyFund
      final fundRes = await eng.familyFund(
        headUserId: headUserId,
        memberUserId: memberUser.id,
        amount: 1500000,
      );
      expect(fundRes.ok, isTrue);

      final memberPocketAfterFund = (await repo.pockets(memberUser.id)).first;
      expect(memberPocketAfterFund.balance, equals(1500000));

      // Head reclaims funds from restricted member via familyWithdraw
      final reclaimRes = await eng.familyWithdraw(
        headUserId: headUserId,
        memberUserId: memberUser.id,
        amount: 1000000,
      );
      expect(reclaimRes.ok, isTrue);

      final memberPocketAfterReclaim = (await repo.pockets(memberUser.id)).first;
      expect(memberPocketAfterReclaim.balance, equals(500000));
    });

    test('4. باقات الإحالة: عدم صرف المكافأة إلا بعد اكتمال الباقة بنسبة 100%', () async {
      // Select referral pack (target: 5 members, reward: 5,000 points)
      final selRes = await repo.selectReferralPack(
        userId: headUserId,
        targetCount: 5,
        rewardPoints: 5000,
      );
      expect(selRes.ok, isTrue);

      var activePack = await repo.activeReferralPack(headUserId);
      expect(activePack, isNotNull);
      expect(activePack!.currentCount, equals(0));
      expect(activePack.targetCount, equals(5));
      expect(activePack.isCompleted, isFalse);

      // Add 4 referrals (4/5) -> pack remains incomplete, reward not yet unlocked
      for (int i = 1; i <= 4; i++) {
        final recRes = await repo.recordReferral(
          referrerId: headUserId,
          referredUserId: 1000 + i,
        );
        expect(recRes.ok, isTrue);
        expect(recRes.message, isNot(contains('تهانينا')));
      }

      activePack = await repo.activeReferralPack(headUserId);
      expect(activePack!.currentCount, equals(4));
      expect(activePack.isCompleted, isFalse);

      // Check referrer user points -> should still be 0
      final pointsBefore5 = await repo.rewardPoints(headUserId);
      expect(pointsBefore5, equals(0));

      // Add 5th referral (5/5) -> Milestone completed! Points awarded
      final recRes5 = await repo.recordReferral(
        referrerId: headUserId,
        referredUserId: 1005,
      );
      expect(recRes5.ok, isTrue);
      expect(recRes5.message, contains('تهانينا'));

      final completedPacks = await repo.allReferralPacks(headUserId);
      expect(completedPacks.isNotEmpty, isTrue);
      expect(completedPacks.first.currentCount, equals(5));
      expect(completedPacks.first.isCompleted, isTrue);

      final pointsAfter5 = await repo.rewardPoints(headUserId);
      expect(pointsAfter5, equals(5000));
    });
  });
}
