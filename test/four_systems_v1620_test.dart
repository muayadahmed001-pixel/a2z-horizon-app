// ============================================================
// A2Z HORIZON — v16.20 اختبارات الأنظمة الأربعة (طلبات العميل ١٤/١٢)
// ١) كود الخصم: ربط المتجر الصارم + الصلاحية + الحد الكلي + حد
//    الزبون + الكود الشخصي من الدردشة + الحد الأدنى للطلب
// ٢) القسيمة بالاستخدام الجزئي: الباقي يبقى رصيداً (PARTIAL)
// ٣) العرض بحد الكمية: نفاد الكمية يوقف العرض ويرجع السعر الأصلي
// ٤) الإعلانات بالنقاط: شراء النقاط + التكلفة = سعر النطاق × المدة +
//    رفض الرصيد غير الكافي + المطابقة بالنطاق + القاعدة الذهبية
// تشغيل: flutter test test/four_systems_v1620_test.dart
// ============================================================
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:a2z_horizon/core/constants.dart';
import 'package:a2z_horizon/data/db.dart';
import 'package:a2z_horizon/data/engine.dart';
import 'package:a2z_horizon/data/engine_orders.dart';
import 'package:a2z_horizon/data/repos.dart';

late Engine eng;
late OrderEngine ord;
late Repo repo;
late int ziad, khalid, sara, merchant;
late int ziadYer, khalidYer, saraYer, merchantYer;
late int storeId, store2Id, productId, product2Id;

Future<void> setupWorld() async {
  final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath, options: OpenDatabaseOptions(singleInstance: false));
  await Db.createSchema(db);
  Db.inject(db);
  eng = Engine(Db.instance);
  ord = OrderEngine(eng);
  repo = Repo(Db.instance);

  Future<int> u(String username, String phone, String name, String role) => db.insert('users', {
        'username': username, 'phone': phone, 'password': 'x',
        'name': name, 'role': role, 'status': 'ACTIVE', 'kyc': 'VERIFIED', 'country': 'YE', 'avatar': '👤',
        'createdAt': DateTime.now().toIso8601String(),
      });
  Future<int> p(int userId, String cur, int bal) => db.insert('pockets', {'userId': userId, 'number': cur == 'YER' ? 1 : 2, 'currency': cur, 'balance': bal});

  ziad = await u('ziad', '770000001', 'زياد', Roles.client);
  khalid = await u('khalid', '770000005', 'خالد', Roles.client);
  sara = await u('sara', '770000003', 'سارة', Roles.client);
  merchant = await u('tabel', '770000002', 'متجر الأفق', Roles.merchant);

  ziadYer = await p(ziad, 'YER', 100000000); // 1,000,000 ر.ي
  khalidYer = await p(khalid, 'YER', 5000000);
  saraYer = await p(sara, 'YER', 20000000);
  merchantYer = await p(merchant, 'YER', 20000000); // 200,000 ر.ي لشراء النقاط

  await db.insert('settings', {'key': 'fx_SAR', 'value': '141.33'});
  await db.insert('settings', {'key': 'fx_USD', 'value': '530.5'});
  await db.insert('settings', {'key': SettingsKeys.deliveryFee, 'value': '100000'});
  await db.insert('settings', {'key': SettingsKeys.commissionBps, 'value': '500'});
  await db.insert('settings', {'key': SettingsKeys.cashbackBps, 'value': '0'});
  await db.insert('bank_trust', {'name': 'بنك الأمانة', 'currency': 'YER', 'balance': 10000000000});
  // عمود المدينة يُضاف عادة عبر _migrateSafe عند فتح القاعدة الحقيقية — نضيفه
  // هنا يدوياً لأن بيئة الاختبار تستدعي createSchema فقط (مثل بقيت الاختبارات)
  try { await db.execute('ALTER TABLE stores ADD COLUMN city TEXT'); } catch (_) {}

  storeId = await db.insert('stores', {
    'ownerId': merchant, 'name': 'مطعم الأفق', 'category': 'مطاعم', 'emoji': '🍽️',
    'type': 'HQ', 'status': 'ACTIVE', 'isOpen': 1, 'minFreeDelivery': 0, 'city': 'صنعاء',
    'createdAt': DateTime.now().toIso8601String(),
  });
  store2Id = await db.insert('stores', {
    'ownerId': merchant, 'name': 'فرع صنعاء الثاني', 'category': 'مطاعم', 'emoji': '🍽️',
    'type': 'HQ', 'status': 'ACTIVE', 'isOpen': 1, 'minFreeDelivery': 0, 'city': 'صنعاء',
    'createdAt': DateTime.now().toIso8601String(),
  });
  productId = await db.insert('products', {'storeId': storeId, 'name': 'شاورما', 'price': 150000, 'stock': 50, 'emoji': '🌯', 'active': 1});
  product2Id = await db.insert('products', {'storeId': store2Id, 'name': 'برجر', 'price': 100000, 'stock': 50, 'emoji': '🍔', 'active': 1});
}

void main() {
  setUp(() async {
    sqfliteFfiInit();
    await setupWorld();
  });

  group('١) كود الخصم بقواعده الكاملة', () {
    test('ربط المتجر الصارم — كود متجر آخر يُرفض بكوبونError في المعاينة ويرفض الإتمام', () async {
      final d = await Db.instance();
      await d.insert('coupons', {
        'code': 'BURGER10', 'storeId': store2Id, 'discountPercent': 10, 'maxDiscount': 500000,
        'minOrder': 0, 'active': 1, 'usedCount': 0, 'createdAt': DateTime.now().toIso8601String(),
      });
      await ord.addToCart(ziad, productId, 1);
      final pv = await ord.previewCheckout(userId: ziad, pocketId: ziadYer, paymentMethod: 'WALLET', couponCode: 'BURGER10');
      expect(pv['couponError'], 'هذا الكود غير صالح لهذا المتجر');
      expect(pv['discount'], 0, reason: 'لا خصم بصمت لكود متجر آخر');
      final co = await ord.checkout(userId: ziad, address: 'صنعاء', paymentMethod: 'WALLET', couponCode: 'BURGER10');
      expect(co.ok, isFalse, reason: 'الإتمام يرفض الكود الصادر من متجر آخر');
      expect(co.message, 'هذا الكود غير صالح لهذا المتجر');
    });

    test('الحد الأدنى للطلب + الصلاحية + الحد الكلي', () async {
      final d = await Db.instance();
      // الحد الأدنى: الشاورما 1500 ر.ي < 3000 ر.ي
      await d.insert('coupons', {
        'code': 'MIN3000', 'storeId': storeId, 'discountPercent': 10, 'maxDiscount': 500000,
        'minOrder': 300000, 'active': 1, 'usedCount': 0, 'createdAt': DateTime.now().toIso8601String(),
      });
      await ord.addToCart(ziad, productId, 1);
      final pv = await ord.previewCheckout(userId: ziad, pocketId: ziadYer, paymentMethod: 'WALLET', couponCode: 'MIN3000');
      expect(pv['couponError'], contains('الحد الأدنى'));
      // الصلاحية: منتهي بالفعل
      await d.insert('coupons', {
        'code': 'EXPIRED1', 'storeId': storeId, 'discountPercent': 10, 'maxDiscount': 500000,
        'minOrder': 0, 'active': 1, 'usedCount': 0,
        'expiresAt': DateTime.now().subtract(const Duration(hours: 1)).toIso8601String(),
        'createdAt': DateTime.now().toIso8601String(),
      });
      final pv2 = await ord.previewCheckout(userId: ziad, pocketId: ziadYer, paymentMethod: 'WALLET', couponCode: 'EXPIRED1');
      expect(pv2['couponError'], 'انتهت صلاحية هذا الكود');
      // الحد الكلي: maxUses=1 وalready used 1
      await d.insert('coupons', {
        'code': 'ONCEONLY', 'storeId': storeId, 'discountPercent': 10, 'maxDiscount': 500000,
        'minOrder': 0, 'active': 1, 'usedCount': 1, 'maxUses': 1, 'createdAt': DateTime.now().toIso8601String(),
      });
      final pv3 = await ord.previewCheckout(userId: ziad, pocketId: ziadYer, paymentMethod: 'WALLET', couponCode: 'ONCEONLY');
      expect(pv3['couponError'], 'استُنفد هذا الكود بالكامل');
    });

    test('الكود الشخصي من الدردشة: صاحبه يستخدمه — غيره يُرفض — ومرة واحدة فقط', () async {
      final d = await Db.instance();
      // التاجر يرسل كوداً شخصياً لزياد بمبلغ 500 ر.ي
      final r = await repo.createChatDiscountCode(storeId: storeId, boundUserId: ziad, amount: 50000);
      expect(r.ok, isTrue, reason: r.message);
      final code = r.message;
      // سارة (زبون آخر) تحاول → رفض
      await ord.addToCart(sara, productId, 1);
      final pvSara = await ord.previewCheckout(userId: sara, pocketId: saraYer, paymentMethod: 'WALLET', couponCode: code);
      expect(pvSara['couponError'], 'هذا الكود شخصي لزبون آخر');
      // زياد يستخدمه: خصم 500 ر.ي من 1500 = 1000
      await ord.addToCart(ziad, productId, 1);
      final pvZiad = await ord.previewCheckout(userId: ziad, pocketId: ziadYer, paymentMethod: 'WALLET', couponCode: code);
      expect(pvZiad['discount'], 50000, reason: 'خصم المبلغ الثابت 500 ر.ي');
      final co = await ord.checkout(userId: ziad, address: 'صنعاء', paymentMethod: 'WALLET', couponCode: code);
      expect(co.ok, isTrue, reason: co.message);
      // الاسترداد سُجل باسم زياد
      final reds = await d.query('coupon_redemptions', where: 'couponId = (SELECT id FROM coupons WHERE code = ?)', whereArgs: [code]);
      expect(reds.length, 1);
      expect(reds.first['userId'], ziad);
      // مرة ثانية لنفس الزبون → رفض (maxUses=1 و perUserLimit=1 — يفعل أحدهما)
      await ord.addToCart(ziad, productId, 1);
      final pv2 = await ord.previewCheckout(userId: ziad, pocketId: ziadYer, paymentMethod: 'WALLET', couponCode: code);
      expect(pv2['couponError'], anyOf(contains('استُنفد'), contains('استنفدت استخداماتك')),
          reason: 'الكود مرة واحدة — الرفض إما بالحد الكلي أو بحد الزبون');
    });

    test('كوبون نسبة مئوية يعمل مع الحد الأدنى المستوفى + الخصم لا يتجاوز السقف', () async {
      final d = await Db.instance();
      await d.insert('coupons', {
        'code': 'SAVE20', 'storeId': storeId, 'discountPercent': 20, 'maxDiscount': 200000, // سقف 2000 ر.ي
        'minOrder': 0, 'active': 1, 'usedCount': 0, 'createdAt': DateTime.now().toIso8601String(),
      });
      await ord.addToCart(ziad, productId, 4); // 6000 ر.ي → 20% = 1200 < 2000
      final pv = await ord.previewCheckout(userId: ziad, pocketId: ziadYer, paymentMethod: 'WALLET', couponCode: 'SAVE20');
      expect(pv['discount'], 120000, reason: '20% من 6000 = 1200 ر.ي');
      final co = await ord.checkout(userId: ziad, address: 'صنعاء', paymentMethod: 'WALLET', couponCode: 'SAVE20');
      expect(co.ok, isTrue);
      final row = await (await Db.instance()).query('coupons', where: "code = 'SAVE20'");
      expect(row.first['usedCount'], 1, reason: 'العدّاد الكلي زاد');
    });
  });

  group('٢) القسيمة بالاستخدام الجزئي', () {
    test('صرف جزئي: القسيمة 3000 على طلب 1500 → الباقي 1500 يبقى (PARTIAL) ثم يُستنفد', () async {
      final d = await Db.instance();
      final fin = eng.fin;
      // خالد يُصدر قسيمة 3000 ر.ي (من جيبه)
      final r = await fin.createVoucher(issuerUserId: khalid, mode: 'RANDOM', amount: 300000, pocketId: khalidYer);
      expect(r.ok, isTrue, reason: r.message);
      final code = (r.data['code'] ?? '') as String;
      // زياد يدفع بها طلباً بقيمة 1500 → يصرف 1500 فقط
      await ord.addToCart(ziad, productId, 1); // 1500 ر.ي
      final co1 = await ord.checkout(userId: ziad, address: 'صنعاء', paymentMethod: 'VOUCHER', voucherCode: code);
      expect(co1.ok, isTrue, reason: co1.message);
      final v1 = await d.query('vouchers', where: 'code = ?', whereArgs: [code]);
      expect(v1.first['usedAmount'], 150000, reason: 'صُرف 1500 فقط');
      expect(v1.first['status'], 'PARTIAL', reason: 'قسيمة مستخدمة جزئياً — فيها باقٍ');
      // طلب ثانٍ 1500 → يصرف الباقي 1500 كاملاً وتصبح REDEEMED
      await ord.addToCart(ziad, productId, 1);
      final co2 = await ord.checkout(userId: ziad, address: 'صنعاء', paymentMethod: 'VOUCHER', voucherCode: code);
      expect(co2.ok, isTrue, reason: co2.message);
      final v2 = await d.query('vouchers', where: 'code = ?', whereArgs: [code]);
      expect(v2.first['usedAmount'], 300000);
      expect(v2.first['status'], 'REDEEMED');
      // مرة ثالثة → مرفوضة: استُنفدت
      await ord.addToCart(ziad, productId, 1);
      final co3 = await ord.checkout(userId: ziad, address: 'صنعاء', paymentMethod: 'VOUCHER', voucherCode: code);
      expect(co3.ok, isFalse);
      expect(co3.message, anyOf(contains('استُنفدت'), contains('مستعملة')));
      // القاعدة الذهبية متوازنة بعد الصرف الجزئي
      expect((await repo.goldenRule())['balanced'], isTrue);
    });

    test('قسيمة أصغر من الطلب تغطي جزءه والباقي من الجيب (ترتيب العميل الأساسي)', () async {
      final d = await Db.instance();
      final fin = eng.fin;
      final r = await fin.createVoucher(issuerUserId: khalid, mode: 'RANDOM', amount: 100000, pocketId: khalidYer); // 1000 ر.ي
      expect(r.ok, isTrue);
      final code = (r.data['code'] ?? '') as String;
      final balBefore = (await d.query('pockets', where: 'id = ?', whereArgs: [ziadYer])).first['balance'] as int;
      await ord.addToCart(ziad, productId, 2); // 3000 ر.ي → القسيمة 1000 والباقي 2000 + توصيل 1000 من الجيب
      final co = await ord.checkout(userId: ziad, address: 'صنعاء', paymentMethod: 'VOUCHER', voucherCode: code);
      expect(co.ok, isTrue, reason: co.message);
      final balAfter = (await d.query('pockets', where: 'id = ?', whereArgs: [ziadYer])).first['balance'] as int;
      expect(balBefore - balAfter, 300000, reason: 'الباقي 2000 + توصيل 1000 من جيب زياد');
      final v = await d.query('vouchers', where: 'code = ?', whereArgs: [code]);
      expect(v.first['status'], 'REDEEMED', reason: 'القسيمة الصغيرة صُرفت كاملة');
    });
  });

  group('٣) العرض بحد الكمية', () {
    test('نفاد الكمية يوقف العرض ويرجع السعر الأصلي تلقائياً', () async {
      final d = await Db.instance();
      // عرض على الشاورما: من 1500 إلى 1000، حد كمية = 3 فقط
      final r = await repo.createMerchantOffer(
        storeId: storeId, title: 'عرض شاورما', desc: '', productId: productId,
        discountPercent: 33, offerPrice: 100000, durationDays: 7, quantityLimit: 3,
      );
      expect(r.ok, isTrue, reason: r.message);
      // طلب 1: سعر العرض 1000
      await ord.addToCart(ziad, productId, 1);
      final pv1 = await ord.previewCheckout(userId: ziad, pocketId: ziadYer, paymentMethod: 'WALLET');
      expect(pv1['itemsTotal'], 100000, reason: 'سعر العرض 1000 ر.ي');
      final co1 = await ord.checkout(userId: ziad, address: 'صنعاء', paymentMethod: 'WALLET');
      expect(co1.ok, isTrue);
      // طلب 2 بكمية 2 → لا يزال العرض حياً (soldCount=1 < 3) بسعر العرض
      await ord.addToCart(ziad, productId, 2);
      final pv2 = await ord.previewCheckout(userId: ziad, pocketId: ziadYer, paymentMethod: 'WALLET');
      expect(pv2['itemsTotal'], 200000, reason: 'عرضان بسعر العرض 1000/وحدة قبل نفاد الكمية');
      final co2 = await ord.checkout(userId: ziad, address: 'صنعاء', paymentMethod: 'WALLET');
      expect(co2.ok, isTrue, reason: co2.message);
      // عدّاد المبيعات الآن 3 = الحد → العرض توقف
      final offer = await d.query('merchant_offers', where: 'productId = ?', whereArgs: [productId]);
      expect(offer.first['soldCount'], 3, reason: 'عدّاد مبيعات العرض زاد بالصرف');
      // طلب 3: الكمية نفدت → رجع السعر الأصلي 1500/وحدة
      await ord.addToCart(ziad, productId, 1);
      final pv3 = await ord.previewCheckout(userId: ziad, pocketId: ziadYer, paymentMethod: 'WALLET');
      expect(pv3['itemsTotal'], 150000, reason: 'نفدت الكمية — رجع السعر الأصلي 1500 ر.ي');
      expect(offer.first['active'], 1, reason: 'العرض نشط لكن التسعير أوقفه بالكمية');
      // القاعدة الذهبية
      expect((await repo.goldenRule())['balanced'], isTrue);
    });

    test('منع تكرار المنتج في عرضين نشطين — القديم يُلغى تلقائياً', () async {
      final d = await Db.instance();
      await repo.createMerchantOffer(storeId: storeId, title: 'الأول', desc: '', productId: product2Id, discountPercent: 10, offerPrice: 90000, durationDays: 3);
      await repo.createMerchantOffer(storeId: storeId, title: 'الثاني', desc: '', productId: product2Id, discountPercent: 20, offerPrice: 80000, durationDays: 5);
      final rows = await d.query('merchant_offers', where: 'productId = ? AND active = 1', whereArgs: [product2Id]);
      expect(rows.length, 1, reason: 'عرض حي واحد للمنتج — القديم أُلغي');
      expect(rows.first['title'], 'الثاني');
    });
  });

  group('٤) الإعلانات بالنقاط', () {
    test('شراء النقاط من الجيب + التكلفة = سعر النطاق × المدة + رفض الرصيد غير الكافي', () async {
      final d = await Db.instance();
      final balBefore = (await d.query('pockets', where: 'id = ?', whereArgs: [merchantYer])).first['balance'] as int;
      // شراء 1000 نقطة بـ 50,000 ر.ي
      final buy = await repo.buyPoints(ownerId: merchant, storeId: storeId, points: 1000, priceYer: 5000000);
      expect(buy.ok, isTrue, reason: buy.message);
      final balAfter = (await d.query('pockets', where: 'id = ?', whereArgs: [merchantYer])).first['balance'] as int;
      expect(balBefore - balAfter, 5000000, reason: 'دُفع 50,000 ر.ي من جيب التاجر');
      final w = await repo.pointsWalletFor(merchant, storeId);
      expect(w.balancePoints, 1000);
      // إعلان مدينة صنعاء 3 أيام = 100 × 3 = 300 نقطة
      final ad = await repo.saveAdCampaign(
        ownerId: merchant, storeId: storeId, title: 'افتتاح مطعم الأفق', body: 'خصم 20% أول أسبوع',
        scopeType: 'CITY', scopeName: 'صنعاء', durationDays: 3,
      );
      expect(ad.ok, isTrue, reason: ad.message);
      final wAfter = await repo.pointsWalletFor(merchant, storeId);
      expect(wAfter.balancePoints, 700, reason: '1000 - 300 = 700 نقطة متبقية');
      // رفض رصيد غير كافٍ: إعلان وطني 30 يوم = 500 × 30 = 15000 > 700
      final tooBig = await repo.saveAdCampaign(
        ownerId: merchant, storeId: storeId, title: 'وطني كبير', scopeType: 'COUNTRY', durationDays: 30,
      );
      expect(tooBig.ok, isFalse);
      expect(tooBig.message, contains('غير كافٍ'));
      // مدة غير صالحة
      final badDur = await repo.saveAdCampaign(
        ownerId: merchant, storeId: storeId, title: 'مدة غريبة', scopeType: 'CITY', scopeName: 'صنعاء', durationDays: 5,
      );
      expect(badDur.ok, isFalse, reason: 'المدة يجب أن تكون 1/3/7/30');
    });

    test('live-ads: النطاق الوطني يصل للجميع والمدينة تطابق اسمها + الإيقاف والانتهاء', () async {
      await repo.buyPoints(ownerId: merchant, storeId: storeId, points: 3000, priceYer: 15000000);
      // إعلان وطني (COUNTRY) — يظهر لكل المدن
      await repo.saveAdCampaign(ownerId: merchant, storeId: storeId, title: 'إعلان وطني', scopeType: 'COUNTRY', durationDays: 1);
      // إعلان مدينة عدن — لا يظهر لصنعاء
      await repo.saveAdCampaign(ownerId: merchant, storeId: storeId, title: 'إعلان عدن', scopeType: 'CITY', scopeName: 'عدن', durationDays: 1);
      final adsSanaa = await repo.liveAds(cities: ['صنعاء']);
      final titles = adsSanaa.map((a) => a['title']).toList();
      expect(titles, contains('إعلان وطني'), reason: 'الوطني يصل للجميع');
      expect(titles, isNot(contains('إعلان عدن')), reason: 'إعلان مدينة أخرى لا يظهر لصنعاء');
      // الإيقاف
      final adId = adsSanaa.first['id'] as int;
      final paused = await repo.pauseAd(storeId: storeId, adId: adId);
      expect(paused.ok, isTrue);
      final adsAfter = await repo.liveAds(cities: ['صنعاء']);
      expect(adsAfter.map((a) => a['id']), isNot(contains(adId)), reason: 'الإعلان الموقوف لا يظهر');
      // القاعدة الذهبية بعد شراء النقاط
      expect((await repo.goldenRule())['balanced'], isTrue);
    });
  });
}
