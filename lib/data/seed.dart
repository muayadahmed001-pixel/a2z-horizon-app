import 'dart:math' as math;
﻿// ============================================================
// A2Z HORIZON — بذر البيانات المحلية (نفس حسابات مشروع الويب)
// يُشغَّل مرة واحدة عند أول تشغيل — كل الأدوار + متاجر + إعدادات
// ============================================================
import 'package:sqflite/sqflite.dart';
import '../core/constants.dart';
import 'engine.dart';
import 'ledger.dart';

class Seed {
  static String _newDemoDeliveryPin() => (1000 + math.Random.secure().nextInt(9000)).toString();

  /// يزرع البيانات إن كانت القاعدة فارغة — ويعيد خريطة الحسابات (للوصول السريع)
  static Future<List<Map<String, String>>> run(Future<Database> Function() open) async {
    final db = await open();
    final usersCount = (await db.rawQuery('SELECT COUNT(*) AS n FROM users')).first['n'] as int? ?? 0;
    if (usersCount > 0) {
      await ensureSeedCompleteness(db);
      return await demoAccounts(db);
    }

    final eng = Engine(open);
    final d = await open();

    // ================= الإعدادات =================
    final settings = {
      'fx_YER': '1',
      'fx_SAR': '141.33',
      'fx_USD': '530.5',
      'fx_AED': '144.4',
      'fx_EGP': '11.4',
      SettingsKeys.goldPrice: '6200000', // 62,000.00 ر.ي للغرام
      SettingsKeys.silverPrice: '78000', // 780.00 ر.ي للغرام
      SettingsKeys.deliveryFee: '100000', // 1,000 ر.ي
      SettingsKeys.commissionBps: '500', // 5%
      SettingsKeys.cashbackBps: '100', // 1%
      SettingsKeys.posCashbackBps: '50', // 0.5%
      SettingsKeys.posFeeBps: '150', // 1.5%
      SettingsKeys.limitUnverifiedUsd: '500',
      SettingsKeys.limitVerifiedUsd: '2000',
    };
    for (final e in settings.entries) {
      await d.insert('settings', {'key': e.key, 'value': e.value});
    }

    // بنوك الأمانة (1101) — تغطي كل الأمانات + هامش
    await d.insert('bank_trust', {'name': 'بنك الأمانة الرئيسي', 'currency': 'YER', 'balance': 5000000000});
    await d.insert('bank_trust', {'name': 'بنك الأمانة الرئيسي', 'currency': 'SAR', 'balance': 20000000});
    await d.insert('bank_trust', {'name': 'بنك الأمانة الرئيسي', 'currency': 'USD', 'balance': 2500000});

    // ================= المستخدمون (نفس حسابات الويب) =================
    Future<int> mkUser({
      required String username,
      required String phone,
      required String password,
      required String name,
      required String role,
      String status = 'ACTIVE',
      String kyc = 'VERIFIED',
      String country = 'YE',
      String avatar = '👤',
    }) async {
      return await d.insert('users', {
        'username': username,
        'phone': phone,
        'password': hashPassword(password),
        'name': name,
        'role': role,
        'status': status,
        'kyc': kyc,
        'country': country,
        'avatar': avatar,
        'createdAt': DateTime.now().toIso8601String(),
      });
    }

    final admin = await mkUser(username: 'admin', phone: '0000', password: 'Admin@2026', name: 'مدير النظام', role: Roles.admin, avatar: '🛡️');
    final ziad = await mkUser(username: 'ziad', phone: '770000001', password: 'Ziad@2026', name: 'زياد الأفق', role: Roles.client, avatar: '🧑‍💼');
    final horizon = await mkUser(username: 'horizon', phone: '770000002', password: 'Horizon@2026', name: 'متجر الأفق', role: Roles.merchant, avatar: '🍽️');
    final sara = await mkUser(username: 'sara', phone: '770000003', password: 'Sara@2026', name: 'سارة العمري', role: Roles.client, kyc: 'UNVERIFIED', avatar: '👩');
    final sami = await mkUser(username: 'sami', phone: '770000004', password: 'Rider@2026', name: 'كابتن سامي', role: Roles.driver, avatar: '🛵');
    final khalid = await mkUser(username: 'khalid', phone: '770000005', password: 'Khalid@2026', name: 'خالد التاجر (تجريبي)', role: Roles.client, avatar: '🧑‍💼');
    final amin = await mkUser(username: 'amin', phone: '770000006', password: 'Cashier@2026', name: 'كاشير أمين', role: Roles.cashier, avatar: '🧾');
    final nour = await mkUser(username: 'nour', phone: '770000007', password: 'Nour@2026', name: 'نور الهدى', role: Roles.client, kyc: 'UNVERIFIED', avatar: '🧕');
    final wafa = await mkUser(username: 'wafa', phone: '770000008', password: 'Wafa@2026', name: 'مركز الوفاء', role: Roles.merchant, avatar: '🛒');
    final fahd = await mkUser(username: 'fahd', phone: '770000009', password: 'Fahd@2026', name: 'كابتن فهد', role: Roles.driver, avatar: '🏍️');
    final laila = await mkUser(username: 'laila', phone: '770000010', password: 'Laila@2026', name: 'كاشير ليلى', role: Roles.cashier, avatar: '👩‍💼');
    // v16.30 (QA): حساب وكيل تغذية تجريبي — كانت بوابة الوكيل معطلة لأنه لا يوجد
    // أي مستخدم AGENT في البذور، فلا يمكن تجربة الوساطة/التسوية إطلاقاً
    final qasim = await mkUser(username: 'agent', phone: '770000011', password: 'Agent@2026', name: 'وكيل التغذية — قاسم', role: Roles.agent, avatar: '🤝');
    // تاجر بانتظار موافقة الإدارة (لتجربة دورة الموافقة)
    final newMerchant = await mkUser(username: 'tajir', phone: '771111111', password: 'New@2026', name: 'مطعم البركة', role: Roles.merchant, status: 'PENDING', avatar: '🏪');

    // جيوب: 1 = عملة الدولة، 2 = عملة ثانية
    Future<void> pocket(int userId, String cur, int balanceMinor, {int number = 1}) async {
      await d.insert('pockets', {'userId': userId, 'number': number, 'currency': cur, 'balance': balanceMinor});
    }

    await pocket(admin, 'YER', 0);
    await pocket(ziad, 'YER', 3347798089); // 33,477,980.89
    await pocket(ziad, 'SAR', 5000000, number: 2); // 50,000.00 ر.س
    await pocket(ziad, 'USD', 1250000, number: 3); // 12,500.00 دولار
    await pocket(horizon, 'YER', 800000000); // 8,000,000
    await pocket(sara, 'YER', 148000000); // 1,480,000
    await pocket(sara, 'SAR', 200000, number: 2);
    await pocket(sara, 'USD', 50000, number: 3);
    await pocket(sami, 'YER', 15000000); // 150,000
    await pocket(khalid, 'YER', 125000000); // 1,250,000
    await pocket(khalid, 'SAR', 1500000, number: 2);
    await pocket(khalid, 'USD', 400000, number: 3);
    await pocket(amin, 'YER', 0);
    await pocket(nour, 'YER', 9500000); // 95,000
    await pocket(nour, 'SAR', 100000, number: 2);
    await pocket(nour, 'USD', 25000, number: 3);
    await pocket(wafa, 'YER', 250000000); // 2,500,000
    await pocket(fahd, 'YER', 9000000);
    await pocket(laila, 'YER', 0);
    await pocket(qasim, 'YER', 50000000); // 500,000 — رصيد وكيل التغذية
    await pocket(qasim, 'USD', 100000, number: 2); // 1,000.00 دولار
    await pocket(newMerchant, 'YER', 0);

    // جيب المعادن لزياد (4): ذهب 25غ + فضة 500غ
    await d.insert('metal_vault', {'userId': ziad, 'metal': MetalType.gold, 'milliGrams': 25000});
    await d.insert('metal_vault', {'userId': ziad, 'metal': MetalType.silver, 'milliGrams': 500000});
    // نقاط مكافآت
    await d.insert('rewards', {'userId': ziad, 'points': 1250});
    await d.insert('rewards', {'userId': khalid, 'points': 300});

    // ================= المتاجر والمنتجات =================
    final stHorizon = await d.insert('stores', {
      'ownerId': horizon, 'name': 'مطعم الأفق', 'category': 'مطاعم', 'emoji': '🍽️',
        'city': 'صنعاء',
      'type': 'HQ', 'status': 'ACTIVE', 'isOpen': 1, 'minFreeDelivery': 500000, 'rating': 4.8,
      'createdAt': DateTime.now().toIso8601String(),
    });
    await d.insert('stores', {
      'ownerId': horizon, 'name': 'الأفق — فرع شارع تعز', 'category': 'مطاعم', 'emoji': '🏬',
        'city': 'صنعاء',
      'type': 'BRANCH', 'parentId': stHorizon, 'status': 'ACTIVE', 'isOpen': 1,
      'createdAt': DateTime.now().toIso8601String(),
    });
    final stWafa = await d.insert('stores', {
      'ownerId': wafa, 'name': 'مركز الوفاء', 'category': 'بقالة وماركت', 'emoji': '🛒',
        'city': 'صنعاء',
      'type': 'HQ', 'status': 'ACTIVE', 'isOpen': 1, 'minFreeDelivery': 1000000, 'rating': 4.6,
      'createdAt': DateTime.now().toIso8601String(),
    });
    // متجر التاجر المنتظر
    await d.insert('stores', {
      'ownerId': newMerchant, 'name': 'مطعم البركة', 'category': 'مطاعم', 'emoji': '🏪',
      'type': 'HQ', 'status': 'PENDING', 'isOpen': 1, 'createdAt': DateTime.now().toIso8601String(),
    });

    // أدوار الفريق
    await d.insert('merchant_roles', {'storeId': stHorizon, 'userId': horizon, 'roleType': 'OWNER'});
    await d.insert('merchant_roles', {'storeId': stHorizon, 'userId': amin, 'roleType': 'CASHIER'});
    await d.insert('merchant_roles', {'storeId': stHorizon, 'userId': sami, 'roleType': 'DRIVER'});
    await d.insert('merchant_roles', {'storeId': stWafa, 'userId': wafa, 'roleType': 'OWNER'});
    await d.insert('merchant_roles', {'storeId': stWafa, 'userId': laila, 'roleType': 'CASHIER'});
    await d.insert('merchant_roles', {'storeId': stWafa, 'userId': fahd, 'roleType': 'DRIVER'});

    // الحساب التجريبي — خالد التاجر: عميل + مالك متجر خاص فقط
    // كل دور يرى لوحته هو فقط: التاجر يرى بوابة التاجر، الكاشير (amin)
    // يرى نقطة البيع، الكابتن (sami) يرى بوابة الكابتن — لا أكثر
    final stKhalid = await d.insert('stores', {
      'ownerId': khalid, 'name': 'متجر خالد التجريبي', 'category': 'سوبرماركت', 'emoji': '🏪',
        'city': 'صنعاء',
      'type': 'HQ', 'status': 'ACTIVE', 'isOpen': 1, 'minFreeDelivery': 800000, 'rating': 4.7,
      'createdAt': DateTime.now().toIso8601String(),
    });
    await d.insert('merchant_roles', {'storeId': stKhalid, 'userId': khalid, 'roleType': 'OWNER'});

    Future<void> product(int storeId, String name, String emoji, int priceYer, int stock, [String desc = '']) async {
      await d.insert('products', {
        'storeId': storeId, 'name': name, 'desc': desc, 'emoji': emoji,
        'price': priceYer * 100, 'stock': stock, 'active': 1,
      });
    }

    await product(stHorizon, 'شاورما دجاج', '🌯', 1500, 40, 'شاورما سوري with صوص الثوم');
    await product(stHorizon, 'مشاوي مشكلة', '🍢', 5500, 20, 'لحم غنم مع الأرز والسلطة');
    await product(stHorizon, 'برياني لحم', '🍛', 3800, 25);
    await product(stHorizon, 'عصير مانجو طازج', '🥤', 800, 60);
    await product(stHorizon, 'سلطة فتوش', '🥗', 900, 30);
    await product(stHorizon, 'فحسة لحم', '🍲', 2500, 18);
    await product(stWafa, 'أرز بسمتي 5كجم', '🍚', 6500, 35);
    await product(stWafa, 'زيت دوار الشمس 1.5ل', '🫗', 3200, 50);
    await product(stWafa, 'سكر 2كجم', '🧂', 1800, 80);
    await product(stWafa, 'حليب مجفف 900غ', '🥛', 4200, 40);
    await product(stWafa, 'شاي أحمر 450غ', '🫖', 1500, 70);
    await product(stWafa, 'معكرونة 400غ', '🍝', 350, 120);
    await product(stWafa, 'صابون 3 حبات', '🧼', 600, 90);
    await product(stWafa, 'بيض طبق 30', '🥚', 4200, 25);
    await product(stWafa, 'دقيق 10كجم', '🌾', 9800, 30);
    await product(stWafa, 'عصير برتقال 1ل', '🧃', 1100, 55);
    // أصناف متجر خالد التجريبي (يملكه فعلياً — تحكم كامل من لوحة التاجر)
    await product(stKhalid, 'أرز بسمتي 5كجم', '🍚', 6500, 35, 'أرز هندي حبة طويلة ممتاز');
    await product(stKhalid, 'زيت دوار الشمس 1.5ل', '🫗', 3200, 50, 'زيت نقي خفيف للطبخ والقلي');
    await product(stKhalid, 'معكرونة 400غ', '🍝', 350, 120, 'معكرونة إيطالية سريعة الطهي');
    await product(stKhalid, 'سكر 2كجم', '🧂', 1800, 80, 'سكر أبيض ناعم نقي');
    await product(stKhalid, 'عصير برتقال 1ل', '🧃', 1100, 55, 'عصير طبيعي 100%');

    // مزودو الفواتير
    await d.insert('bill_providers', {'name': 'اليمن نت', 'category': 'إنترنت', 'emoji': '📶'});
    await d.insert('bill_providers', {'name': 'كهرباء صنعاء', 'category': 'كهرباء', 'emoji': '⚡'});
    await d.insert('bill_providers', {'name': 'مياه صنعاء', 'category': 'مياه', 'emoji': '💧'});
    await d.insert('bill_providers', {'name': 'النور للاتصالات', 'category': 'اتصالات', 'emoji': '📱'});

    // عائلة زياد
    final fam = await d.insert('family_groups', {'headUserId': ziad, 'name': 'عائلة الأفق', 'createdAt': DateTime.now().toIso8601String()});
    await d.insert('family_members', {'groupId': fam, 'userId': khalid});
    await d.insert('family_members', {'groupId': fam, 'userId': nour});

    // عقوبة تجريبية (رقم غير مسجل)
    await d.insert('sanctions', {'phone': '777000000', 'reason': 'حساب مشتبه به — نشاط احتيالي', 'active': 1, 'createdBy': admin, 'createdAt': DateTime.now().toIso8601String()});

    // إشعارات ترحيب
    for (final u in [
      [ziad, 'أهلاً بك زياد 👋'],
      [horizon, 'متجرك جاهز 🍽️'],
      [sara, 'أهلاً بك سارة 👋'],
      [khalid, 'أهلاً بك خالد 👋'],
    ]) {
      await d.insert('notifications', {
        'userId': u[0], 'title': u[1] as String,
        'body': 'هذا نظامك المحلي الكامل — كل العمليات حقيقية وموثقة بقيود مزدوجة',
        'type': 'system', 'read': 0, 'createdAt': DateTime.now().toIso8601String(),
      });
    }

    // طلب تجريبي معلّق (ليؤكده التاجر فوراً من تطبيقه)
    // شاورما 1500 + فحسة 2500 = 4000 ر.ي | توصيل 1000 | عمولة 5% = 200
    await d.transaction((txn) async {
      final code = await Ledger.nextCode(txn, SettingsKeys.ordCounter, 'ORD');
      final oid = await txn.insert('orders', {
        'code': code, 'customerId': sara, 'storeId': stHorizon, 'merchantId': horizon,
        'total': 400000, 'deliveryFee': 100000, 'commission': 20000,
        'paymentMethod': 'WALLET', 'status': 'PENDING',
        'stage': 'PENDING', 'deliveryPin': _newDemoDeliveryPin(),
        'address': 'صنعاء — شارع حدة — قرب جامع النور', 'note': 'بدون بصل رجاءً',
        'createdAt': DateTime.now().toIso8601String(), 'updatedAt': DateTime.now().toIso8601String(),
      });
      await txn.insert('order_items', {'orderId': oid, 'productId': 1, 'name': 'شاورما دجاج', 'price': 150000, 'qty': 1});
      await txn.insert('order_items', {'orderId': oid, 'productId': 6, 'name': 'فحسة لحم', 'price': 250000, 'qty': 1});
      await txn.rawInsert('''
        INSERT OR IGNORE INTO coupons (code, discountPercent, maxDiscount, minOrder, active, usedCount, createdAt)
        VALUES ('A2Z10', 10, 500000, 100000, 1, 0, ?)
      ''', [DateTime.now().toIso8601String()]);
      await txn.rawInsert('''
        INSERT OR IGNORE INTO coupons (code, discountPercent, maxDiscount, minOrder, active, usedCount, createdAt)
        VALUES ('WELCOME20', 20, 1000000, 200000, 1, 0, ?)
      ''', [DateTime.now().toIso8601String()]);
    });
    // مزامنة أمانة التاجر مع الطلب المعلق عبر قيد افتتاحي متوازن
    // (حجز مبلغ الطلب من محفظة سارة: مدين عملاء 500,000 / دائن أمانة تجار 400,000 + لوجستيات 100,000)
    await d.transaction((txn) async {
      await Ledger.movePocket(txn, (await eng.pocketByCurrency(txn, sara, 'YER'))!.id, -500000);
      await Ledger.entry(txn,
          opType: Ops.purchase,
          note: 'تسوق من مطعم الأفق — طلب افتتاحي تجريبي — سارة العمري',
          currency: 'YER', amount: 500000, actorId: sara, refType: 'ORDER',
          lines: [(Acct.clientCash, 'DEBIT', 500000), (Acct.merchantEscrow, 'CREDIT', 400000), (Acct.logisticsEscrow, 'CREDIT', 100000)]);
    });

    await ensureSeedCompleteness(d);
    return await demoAccounts(d);
  }

  /// يضمن وجود جميع فئات المتاجر الست وكامل أصناف الـ 48 بصورها المحلية
  static Future<void> ensureSeedCompleteness(Database d) async {
    // جلب مستخدم تاجر
    final merchants = await d.query('users', where: "role = 'MERCHANT'", limit: 2);
    if (merchants.isEmpty) return;
    final int mOwner = merchants.first['id'] as int;
    final int mSecond = (merchants.length > 1 ? merchants[1]['id'] : mOwner) as int;

    Future<int> ensureStore({
      required String name,
      required String category,
      required String emoji,
      required int ownerId,
      int minFreeDelivery = 500000,
      double rating = 4.8,
    }) async {
      final rows = await d.query('stores', where: 'name = ?', whereArgs: [name]);
      if (rows.isNotEmpty) return rows.first['id'] as int;
      return await d.insert('stores', {
        'ownerId': ownerId,
        'name': name,
        'category': category,
        'emoji': emoji,
        'type': 'HQ',
        'status': 'ACTIVE',
        'isOpen': 1,
        'minFreeDelivery': minFreeDelivery,
        'rating': rating,
        'createdAt': DateTime.now().toIso8601String(),
      });
    }

    Future<void> ensureProd(int storeId, String name, String emoji, int priceYer, int stock, String desc, [String category = '']) async {
      final rows = await d.query('products', where: 'storeId = ? AND name = ?', whereArgs: [storeId, name]);
      if (rows.isEmpty) {
        await d.insert('products', {
          'storeId': storeId,
          'name': name,
          'desc': desc,
          'category': category,
          'emoji': emoji,
          'price': priceYer * 100,
          'stock': stock,
          'active': 1,
        });
      }
    }

    // 1. مطعم الأفق (مطاعم)
    final stHorizonRows = await d.query('stores', where: "name = 'مطعم الأفق'");
    final int stHorizon = stHorizonRows.isNotEmpty
        ? (stHorizonRows.first['id'] as int)
        : await ensureStore(name: 'مطعم الأفق', category: 'مطاعم', emoji: '🍽️', ownerId: mOwner, minFreeDelivery: 500000, rating: 4.8);

    await ensureProd(stHorizon, 'شاورما دجاج', '🌯', 1500, 40, 'شاورما سوري مع صوص الثوم', 'وجبات رئيسية');
    await ensureProd(stHorizon, 'مشاوي مشكلة', '🍢', 5500, 20, 'لحم غنم مع الأرز والسلطة', 'مشاوي ولحوم');
    await ensureProd(stHorizon, 'برياني لحم', '🍛', 3800, 25, 'برياني هندي أصيل', 'وجبات رئيسية');
    await ensureProd(stHorizon, 'فحسة لحم بلدي', '🍲', 2500, 18, 'فحسة لحم طازجة في المقلى الحجري', 'وجبات رئيسية');
    await ensureProd(stHorizon, 'مندي غنم كامل', '🍖', 18000, 10, 'مندي يمني على الحطب مع الأرز', 'وجبات رئيسية');
    await ensureProd(stHorizon, 'سلتة يمنية', '🥘', 2200, 15, 'سلتة حارة بالحلبة والخضار', 'وجبات رئيسية');
    await ensureProd(stHorizon, 'سمك زبيدي مشوي', '🐟', 6500, 12, 'سمك طازج متبل بالبهارات العدنية', 'مشاوي ولحوم');
    await ensureProd(stHorizon, 'عصير مانجو طازج', '🥤', 800, 60, 'عصير مانجو حضرمي طبيعي 100%', 'مشروبات');
    await ensureProd(stHorizon, 'شاي عدني', '☕', 400, 100, 'شاي كرك عدني بالحليب والهيل', 'مشروبات');
    await ensureProd(stHorizon, 'قهوة يمنية', '☕', 600, 80, 'بن قشري يمني فاخر مع الزنجبيل', 'مشروبات');
    await ensureProd(stHorizon, 'سلطة فتوش', '🥗', 900, 30, 'سلطة خضراء مع الخبز المحمص والرمان', 'مقبلات وسلطات');
    await ensureProd(stHorizon, 'خبز تنور', '🫓', 100, 200, 'خبز يمني حار طازج من التنور', 'مخبوزات');
    await ensureProd(stHorizon, 'معصوب بالعسل والقشطة', '🍯', 1800, 25, 'معصوب ملكي بالموز والعسل اليمني والقشطة', 'حلويات');
    await ensureProd(stHorizon, 'بف يمني', '🥟', 300, 70, 'مثلثات بف مقرمشة محشوة باللحم', 'مقبلات وسلطات');
    await ensureProd(stHorizon, 'حلوى بيتية', '🍰', 1200, 20, 'رواني يمنية طرية بالقطر والفستق', 'حلويات');
    await ensureProd(stHorizon, 'بيتزا مارجريتا', '🍕', 3500, 15, 'جبنة موزاريلا وصلصة الطماطم الإيطالية', 'وجبات رئيسية');

    // 2. مركز الوفاء (سوبرماركت)
    final stWafa = await ensureStore(name: 'مركز الوفاء', category: 'سوبرماركت', emoji: '🛒', ownerId: mSecond, minFreeDelivery: 1000000, rating: 4.6);
    await ensureProd(stWafa, 'أرز بسمتي 5كجم', '🍚', 6500, 35, 'أرز هندي حبة طويلة ممتاز', 'مواد غذائية');
    await ensureProd(stWafa, 'زيت دوار الشمس 1.5ل', '🫗', 3200, 50, 'زيت نقي خفيف للطبخ والقلي', 'مواد غذائية');
    await ensureProd(stWafa, 'سكر 2كجم', '🧂', 1800, 80, 'سكر أبيض ناعم نقي', 'مواد غذائية');
    await ensureProd(stWafa, 'حليب مجفف 900غ', '🥛', 4200, 40, 'حليب كامل الدسم غني بالفيتامينات', 'ألبان وأجبان');
    await ensureProd(stWafa, 'شاي أحمر 450غ', '🫖', 1500, 70, 'شاي أسود حبيبات فاخر', 'مواد غذائية');
    await ensureProd(stWafa, 'بيض طبق 30', '🥚', 4200, 25, 'بيض مائدة طازج مغلف', 'ألبان وأجبان');
    await ensureProd(stWafa, 'لبن رايب', '🥛', 700, 45, 'لبن يمني طازج بارد', 'ألبان وأجبان');
    await ensureProd(stWafa, 'بهار يمني بالحبحب', '🌶️', 1200, 60, 'خلطة بهارات يمنية مشكلة أصلية', 'مواد غذائية');

    // 3. صيدلية النور — كريتر (صيدليات)
    final stPharm = await ensureStore(name: 'صيدلية النور — كريتر', category: 'صيدليات', emoji: '💊', ownerId: mOwner, minFreeDelivery: 300000, rating: 4.9);
    await ensureProd(stPharm, 'باراسيتامول 500 ملغ — 20 قرصاً', '💊', 800, 200, 'مسكن للألم وخافض للحرارة معتمد', 'أدوية');
    await ensureProd(stPharm, 'فيتامين سي فوار 20 قرصاً', '🟠', 2200, 90, 'دعم المناعة السريع بنكهة البرتقال', 'فيتامينات ومكملات');
    await ensureProd(stPharm, 'شامبو أطفال لطيف 400 مل', '🧴', 3400, 60, 'خالٍ من الدموع ومناسب للبشرة الحساسة', 'عناية شخصية');
    await ensureProd(stPharm, 'معجون أسنان بالنعناع 100 مل', '🪥', 1900, 120, 'حماية كاملة من التسوس وانتعاش يدوم', 'عناية شخصية');
    await ensureProd(stPharm, 'كريم مرطب بالصبار 200 مل', '🧴', 4200, 45, 'ترطيب عميق للبشرة وتغذية طبيعية', 'عناية شخصية');
    await ensureProd(stPharm, 'كمامات طبية 50 حبة', '🩹', 1500, 80, 'ثلاث طبقات طبية معقمة ومريحة', 'مستلزمات طبية');

    // 4. محطة السلام — الدربيني (محطات وقود)
    final stFuel = await ensureStore(name: 'محطة السلام — الدربيني', category: 'محطات وقود', emoji: '⛽', ownerId: mSecond, minFreeDelivery: 0, rating: 4.7);
    await ensureProd(stFuel, 'تعبئة بنزين 20 لتر', '⛽', 12000, 999, 'بنزين ممتاز نقي للمحركات الحديثة', 'وقود وزيوت');
    await ensureProd(stFuel, 'تعبئة ديزل 20 لتر', '⛽', 9500, 999, 'ديزل نقي عالي الكفاءة للمركبات الثقيلة', 'وقود وزيوت');
    await ensureProd(stFuel, 'زيت محرك 4 لتر', '🛢️', 14500, 40, 'زيت تخليقي متطور لحماية المحرك', 'وقود وزيوت');
    await ensureProd(stFuel, 'غسيل سيارة خارجي', '🚗', 3000, 100, 'غسيل بالبخار والشامبو مع تلميع الإطارات', 'خدمات');
    await ensureProd(stFuel, 'فحص ضغط الإطارات', '🛞', 500, 200, 'فحص وتعديل ضغط الهواء بالنيتروجين', 'خدمات');

    // 5. دار المنزل — شارع تعز (منتجات منزلية)
    final stHome = await ensureStore(name: 'دار المنزل — شارع تعز', category: 'منتجات منزلية', emoji: '🧹', ownerId: mOwner, minFreeDelivery: 800000, rating: 4.8);
    await ensureProd(stHome, 'منظف أرضيات 2 لتر — عبير الليمون', '🧴', 2600, 150, 'لمعان فائق ورائحة ليمون تدوم طويلاً', 'مواد تنظيف');
    await ensureProd(stHome, 'صابون أطباق 1 لتر', '🧼', 1800, 200, 'يذيب الدهون القوية بلطف على اليدين', 'مواد تنظيف');
    await ensureProd(stHome, 'مسحوق غسيل 3 كغ', '🧺', 4900, 90, 'نظافة ناصعة وإزالة البقع المستعصية', 'مواد تنظيف');
    await ensureProd(stHome, 'معطر جو أوتوماتيكي', '🌸', 3200, 70, 'عبير اللافندر المنعش يدوم حتى 60 يوماً', 'منتجات منزلية');
    await ensureProd(stHome, 'مناديل مطبخ 6 لفات', '🧻', 2200, 110, 'امتصاص فائق للزيوت والماء بطبقتين', 'منتجات منزلية');
    await ensureProd(stHome, 'أكياس نفايات 50 كيساً', '🗑️', 1200, 130, 'أكياس متينة برباط سحب عملي', 'منتجات منزلية');

    // 6. قرطاسية النور — المنصورة (خدمات وتجهيزات)
    final stStat = await ensureStore(name: 'قرطاسية النور — المنصورة', category: 'خدمات وتجهيزات', emoji: '🏫', ownerId: mSecond, minFreeDelivery: 500000, rating: 4.9);
    await ensureProd(stStat, 'دفتر 100 ورقة — مسطر', '📓', 900, 300, 'ورق أبيض ناعم عالي الجودة مقاس A4', 'أدوات مكتبية');
    await ensureProd(stStat, 'أقلام حبر سائل 10 قطع', '🖊️', 1600, 120, 'أقلام كتابة انسيابية مريحة لليد', 'أدوات مكتبية');
    await ensureProd(stStat, 'حقيبة مدرسية مقاومة للماء', '🎒', 8500, 35, 'جيوب متعددة وأحزمة ظهر مبطنة صحية', 'أدوات مكتبية');
    await ensureProd(stStat, 'ملفات بلاستيك ملونة 10 قطع', '📁', 1300, 90, 'حفظ وترتيب الوثائق والأوراق بسهولة', 'أدوات مكتبية');

    // 7. مزودو باقات الاتصالات والإنترنت وكروت الواي فاي والألعاب والتطبيقات (تعديلات زياد 10)
    final digitalProviders = [
      {'name': 'يمن موبايل', 'category': 'اتصالات', 'emoji': '📱'},
      {'name': 'سبأفون', 'category': 'اتصالات', 'emoji': '📲'},
      {'name': 'يو للاتصالات (YOU)', 'category': 'اتصالات', 'emoji': '🟡'},
      {'name': 'واي للاتصالات (Y)', 'category': 'اتصالات', 'emoji': '🔴'},
      {'name': 'اليمن نت ADSL', 'category': 'إنترنت', 'emoji': '🌐'},
      {'name': 'عدن نت 4G', 'category': 'إنترنت', 'emoji': '📶'},
      {'name': 'كروت شبكات الواي فاي المحلية', 'category': 'إنترنت', 'emoji': '📡'},
      {'name': 'شحن شدات ببجي (PUBG Mobile)', 'category': 'ألعاب وتطبيقات', 'emoji': '🎮'},
      {'name': 'شحن جواهر فري فاير (Free Fire)', 'category': 'ألعاب وتطبيقات', 'emoji': '💎'},
      {'name': 'بطاقات جوجل بلاي (Google Play)', 'category': 'ألعاب وتطبيقات', 'emoji': '🃏'},
      {'name': 'بطاقات أبل آيتونز (Apple iTunes)', 'category': 'ألعاب وتطبيقات', 'emoji': '🍎'},
      {'name': 'بطاقات بلايستيشن (PlayStation)', 'category': 'ألعاب وتطبيقات', 'emoji': '🎯'},
      {'name': 'كهرباء صنعاء', 'category': 'كهرباء', 'emoji': '⚡'},
      {'name': 'مياه صنعاء', 'category': 'مياه', 'emoji': '💧'},
      {'name': 'غاز صنعاء المنزلي', 'category': 'غاز', 'emoji': '🔥'},
    ];
    for (final bp in digitalProviders) {
      final ex = await d.query('bill_providers', where: 'name = ?', whereArgs: [bp['name']]);
      if (ex.isEmpty) {
        await d.insert('bill_providers', bp);
      }
    }

    // ============================================================
    // بيانات تجريبية جاهزة للمستخدم (عناوين، قسائم، طلبات حية، إشعارات، تسويات)
    // ============================================================
    final ziadUser = await d.query('users', where: "phone = '770000001'");
    final int ziadId = ziadUser.isNotEmpty ? (ziadUser.first['id'] as int) : 2;

    // 1. عناوين التوصيل المحفوظة لزياد
    final addrCount = await d.query('saved_addresses', where: 'userId = ?', whereArgs: [ziadId]);
    if (addrCount.isEmpty) {
      await d.insert('saved_addresses', {
        'userId': ziadId,
        'label': 'المنزل',
        'emoji': '🏠',
        'city': 'صنعاء',
        'street': 'شارع حدة — حي الأندلس',
        'details': 'فيلا رقم 14 بجانب سوبرماركت الهدى',
        'isDefault': 1,
      });
      await d.insert('saved_addresses', {
        'userId': ziadId,
        'label': 'مقر العمل',
        'emoji': '🏢',
        'city': 'صنعاء',
        'street': 'شارع الستين الجنوبي — برج الأفق',
        'details': 'الدور الرابع — شركة آفاق التقنية',
        'isDefault': 0,
      });
      await d.insert('saved_addresses', {
        'userId': ziadId,
        'label': 'بيت العائلة',
        'emoji': '🏡',
        'city': 'صنعاء',
        'street': 'حي الأصبحي — شارع 24',
        'details': 'قرب جامع التوحيد',
        'isDefault': 0,
      });
      await d.insert('saved_addresses', {
        'userId': ziadId,
        'label': 'شقة عدن',
        'emoji': '🏖️',
        'city': 'عدن',
        'street': 'خور مكسر — كورنيش ساحل أبين',
        'details': 'عمارة النورس — شقة 3',
        'isDefault': 0,
      });
    }

    // 2. القسائم الفعالة
    final couponsToSeed = [
      {'code': 'A2Z10', 'discountPercent': 10, 'maxDiscount': 500000, 'minOrder': 100000},
      {'code': 'WELCOME20', 'discountPercent': 20, 'maxDiscount': 1000000, 'minOrder': 200000},
      {'code': 'A2Z500', 'discountPercent': 15, 'maxDiscount': 750000, 'minOrder': 150000},
      {'code': 'SUPER20', 'discountPercent': 20, 'maxDiscount': 1000000, 'minOrder': 300000},
      {'code': 'FAST50', 'discountPercent': 5, 'maxDiscount': 300000, 'minOrder': 50000},
    ];
    for (final c in couponsToSeed) {
      final existing = await d.query('coupons', where: 'code = ?', whereArgs: [c['code']]);
      if (existing.isEmpty) {
        await d.insert('coupons', {
          'code': c['code'],
          'discountPercent': c['discountPercent'],
          'maxDiscount': c['maxDiscount'],
          'minOrder': c['minOrder'],
          'active': 1,
          'usedCount': 0,
          'createdAt': DateTime.now().toIso8601String(),
        });
      }
    }

    // 3. طلبات حية في مراحل مختلفة لزياد (PENDING, CONFIRMED, IN_DELIVERY, DELIVERED)
    final existingOrders = await d.query('orders', where: 'customerId = ?', whereArgs: [ziadId]);
    if (existingOrders.isEmpty) {
      final riderUser = await d.query('users', where: "phone = '770000004'");
      final int riderId = riderUser.isNotEmpty ? (riderUser.first['id'] as int) : 5;

      // أ) طلب مؤكد وجارٍ تحضيره
      final ord2Id = await d.insert('orders', {
        'code': 'ORD-1002',
        'customerId': ziadId,
        'storeId': stHorizon,
        'merchantId': mOwner,
        'total': 420000,
        'deliveryFee': 80000,
        'commission': 21000,
        'paymentMethod': 'WALLET',
        'status': 'CONFIRMED',
        'stage': 'ACCEPTED',
        'deliveryPin': _newDemoDeliveryPin(),
        'address': 'صنعاء — شارع حدة — حي الأندلس',
        'note': 'الرجاء جعل الشاي ساخناً',
        'createdAt': DateTime.now().subtract(const Duration(minutes: 35)).toIso8601String(),
        'updatedAt': DateTime.now().subtract(const Duration(minutes: 25)).toIso8601String(),
      });
      await d.insert('order_items', {'orderId': ord2Id, 'productId': 3, 'name': 'برياني لحم', 'price': 380000, 'qty': 1});
      await d.insert('order_items', {'orderId': ord2Id, 'productId': 9, 'name': 'شاي عدني', 'price': 40000, 'qty': 1});

      // ب) طلب جارٍ توصيله مع الكابتن
      final ord3Id = await d.insert('orders', {
        'code': 'ORD-1003',
        'customerId': ziadId,
        'storeId': stWafa,
        'merchantId': mSecond,
        'riderId': riderId,
        'total': 1070000,
        'deliveryFee': 100000,
        'commission': 53500,
        'paymentMethod': 'WALLET',
        'status': 'IN_DELIVERY',
        'stage': 'HEADING_TO_CLIENT',
        'deliveryPin': _newDemoDeliveryPin(),
        'address': 'صنعاء — شارع حدة — حي الأندلس',
        'note': 'الاتصال عند الوصول للبوابة',
        'createdAt': DateTime.now().subtract(const Duration(minutes: 45)).toIso8601String(),
        'updatedAt': DateTime.now().subtract(const Duration(minutes: 10)).toIso8601String(),
      });
      await d.insert('order_items', {'orderId': ord3Id, 'productId': 17, 'name': 'أرز بسمتي 5كجم', 'price': 650000, 'qty': 1});
      await d.insert('order_items', {'orderId': ord3Id, 'productId': 22, 'name': 'بيض طبق 30', 'price': 420000, 'qty': 1});

      // ج) طلب مكتمل ومسلّم مع تقييم 5 نجوم
      final ord4Id = await d.insert('orders', {
        'code': 'ORD-1004',
        'customerId': ziadId,
        'storeId': stHorizon,
        'merchantId': mOwner,
        'riderId': riderId,
        'total': 630000,
        'deliveryFee': 100000,
        'commission': 31500,
        'paymentMethod': 'WALLET',
        'status': 'DELIVERED',
        'stage': 'DELIVERED',
        'deliveryPin': _newDemoDeliveryPin(),
        'clientRating': 5.0,
        'clientReview': 'خدمة سريعة جداً وطعام ساخن ممتاز، شكراً جزيلاً لسرعة التوصيل 🌟',
        'address': 'صنعاء — شارع الستين الجنوبي — برج الأفق',
        'note': 'بدون حار',
        'createdAt': DateTime.now().subtract(const Duration(days: 1, hours: 2)).toIso8601String(),
        'updatedAt': DateTime.now().subtract(const Duration(days: 1)).toIso8601String(),
      });
      await d.insert('order_items', {'orderId': ord4Id, 'productId': 2, 'name': 'مشاوي مشكلة', 'price': 550000, 'qty': 1});
      await d.insert('order_items', {'orderId': ord4Id, 'productId': 8, 'name': 'عصير مانجو طازج', 'price': 80000, 'qty': 1});
    }

    // 4. إشعارات حية لزياد
    // v16.9.19 (إصلاح P2 تدقيق الويب): كان الحارس يبحث عن «%الكابتن%» بأداة
    // التعريف بينما العنوان المزروع «كابتن سامي في الطريق» بلا «ال» — فلا يطابق
    // أبداً وتُزرع 3 إشعارات مكررة عند كل إقلاع. الحارس الآن على العنوان الفعلي.
    final existingNotifs = await d.query('notifications', where: 'userId = ? AND title LIKE ?', whereArgs: [ziadId, '%كابتن سامي في الطريق%']);
    if (existingNotifs.isEmpty) {
      await d.insert('notifications', {
        'userId': ziadId,
        'title': 'كابتن سامي في الطريق لموقعك 🛵',
        'body': 'طلبك #ORD-1003 من مركز الوفاء في الطريق إليك. افتح تفاصيل الطلب للاطلاع على رمز الاستلام السري.',
        'type': 'order',
        'read': 0,
        'createdAt': DateTime.now().subtract(const Duration(minutes: 5)).toIso8601String(),
      });
      await d.insert('notifications', {
        'userId': ziadId,
        'title': 'تم تأكيد طلبك بنجاح 🍽️',
        'body': 'قبل مطعم الأفق طلبك #ORD-1002 وجارٍ تحضيره في المطبخ الآن',
        'type': 'order',
        'read': 0,
        'createdAt': DateTime.now().subtract(const Duration(minutes: 25)).toIso8601String(),
      });
      await d.insert('notifications', {
        'userId': ziadId,
        'title': 'مكافأة إحالة مكتملة 🎉',
        'body': 'تمت إضافة 1,250 نقطة مكافأة إلى رصيدك بنجاح لانضمام صديقك',
        'type': 'reward',
        'read': 1,
        'createdAt': DateTime.now().subtract(const Duration(hours: 2)).toIso8601String(),
      });
    }

    // 5. تسويات ومطالبات مالية للمتجر (Store Payout Requests)
    final payouts = await d.query('store_payout_requests');
    if (payouts.isEmpty) {
      await d.insert('store_payout_requests', {
        'storeId': stHorizon,
        'merchantUserId': mOwner,
        'amount': 25000000, // 250,000 YER
        'currency': 'YER',
        'bankName': 'بنك الكريمي الإسلامي',
        'accountIban': 'YE8800040001234567890123',
        'payoutMethod': 'BANK',
        'status': 'PENDING',
        'createdAt': DateTime.now().subtract(const Duration(hours: 4)).toIso8601String(),
      });
    }

    // 6. شفت مفتوح لنقطة البيع POS
    final shifts = await d.query('pos_shifts', where: 'storeId = ? AND status = ?', whereArgs: [stHorizon, 'OPEN']);
    if (shifts.isEmpty) {
      final cashierUser = await d.query('users', where: "phone = '770000006'");
      if (cashierUser.isNotEmpty) {
        final int cashierId = cashierUser.first['id'] as int;
        await d.insert('pos_shifts', {
          'cashierId': cashierId,
          'storeId': stHorizon,
          'openingFloat': 5000000, // 50,000 YER
          'status': 'OPEN',
          'notes': 'شفت الدوام الرسمي — خزينة الصندوق جاهزة ومطابقة',
          'openedAt': DateTime.now().subtract(const Duration(hours: 3)).toIso8601String(),
        });
      }
    }

    // 7. إضافات وخيارات المنتجات التجريبية (Modifiers)
    try {
      final mods = await d.query('product_modifiers');
      if (mods.isEmpty) {
        final sampleMods = [
          {'title': 'تغليف هدايا فاخر وشريط حريري', 'extraPrice': 50000, 'category': 'تغليف'},
          {'title': 'أكياس تبريد عازلة للحرارة', 'extraPrice': 30000, 'category': 'تغليف'},
          {'title': 'صوص ثوم وجبن إضافي', 'extraPrice': 20000, 'category': 'إضافات'},
          {'title': 'حجم عائلي مضاعف XL', 'extraPrice': 120000, 'category': 'أحجام'},
        ];
        for (final m in sampleMods) {
          await d.insert('product_modifiers', {
            'storeId': stHorizon,
            'title': m['title'],
            'extraPrice': m['extraPrice'],
            'category': m['category'],
            'active': 1,
            'createdAt': DateTime.now().toIso8601String(),
          });
        }
      }
    } catch (_) {}

    // 8. عروض ترويجية تجريبية (Merchant Offers)
    try {
      final offers = await d.query('merchant_offers');
      if (offers.isEmpty) {
        await d.insert('merchant_offers', {
          'storeId': stHorizon,
          'title': 'وجبة التوفير الذهبية لشخصين 🔥',
          'desc': 'مشاوي مشكلة + برياني + مقبلات ومشروبات مجانية',
          'discountPercent': 25,
          'offerPrice': 750000,
          'badgeText': 'خصم 25% حصري 🔥',
          'active': 1,
          'startsAt': DateTime.now().subtract(const Duration(days: 1)).toIso8601String(),
          'expiresAt': DateTime.now().add(const Duration(days: 14)).toIso8601String(),
          'createdAt': DateTime.now().toIso8601String(),
        });
      }
    } catch (_) {}

    // 9. الحساب التجريبي — خالد التاجر (تجريبي): عميل + مالك متجر خاص فقط.
    // ترقية للقواعد القديمة: إنشاء متجره وإن كان ناقصاً + تنظيف أدوار
    // الكاشير/الكابتن الزائدة المزروعة في v15.2.5 — كل دور يرى لوحته فقط
    try {
      final kh = await d.query('users', where: "phone = '770000005'", limit: 1);
      if (kh.isNotEmpty) {
        final int khId = kh.first['id'] as int;
        if ((kh.first['name'] as String? ?? '') == 'خالد الحكيمي') {
          await d.update('users', {'name': 'خالد التاجر (تجريبي)'}, where: 'id = ?', whereArgs: [khId]);
        }
        final stKhRows = await d.query('stores', where: "name = 'متجر خالد التجريبي'");
        final int stKh = stKhRows.isNotEmpty
            ? (stKhRows.first['id'] as int)
            : await ensureStore(name: 'متجر خالد التجريبي', category: 'سوبرماركت', emoji: '🏪', ownerId: khId, minFreeDelivery: 800000, rating: 4.7);
        await ensureProd(stKh, 'أرز بسمتي 5كجم', '🍚', 6500, 35, 'أرز هندي حبة طويلة ممتاز', 'مواد غذائية');
        await ensureProd(stKh, 'زيت دوار الشمس 1.5ل', '🫗', 3200, 50, 'زيت نقي خفيف للطبخ والقلي', 'مواد غذائية');
        await ensureProd(stKh, 'معكرونة 400غ', '🍝', 350, 120, 'معكرونة إيطالية سريعة الطهي', 'مواد غذائية');
        await ensureProd(stKh, 'سكر 2كجم', '🧂', 1800, 80, 'سكر أبيض ناعم نقي', 'مواد غذائية');
        await ensureProd(stKh, 'عصير برتقال 1ل', '🧃', 1100, 55, 'عصير طبيعي 100%', 'مشروبات');
        // ضمان دور المالك على متجره الخاص
        final ownerExists = await d.query(
          'merchant_roles',
          where: 'storeId = ? AND userId = ? AND roleType = ?',
          whereArgs: [stKh, khId, 'OWNER'],
        );
        if (ownerExists.isEmpty) {
          await d.insert('merchant_roles', {'storeId': stKh, 'userId': khId, 'roleType': 'OWNER'});
        }
        // تنظيف الأدوار الزائدة (v15.2.5 كانت تزرع كاشير وكابتن لحساب خالد):
        // نحذف كاشير/كابتن خالد من متاجر الآخرين — يبقى مالكاً لمتجره فقط
        final extraRoles = await d.rawQuery('''
          SELECT mr.id FROM merchant_roles mr
          LEFT JOIN stores s ON s.id = mr.storeId
          WHERE mr.userId = ? AND mr.roleType IN ('CASHIER', 'DRIVER')
            AND (s.ownerId IS NULL OR s.ownerId != ?)
        ''', [khId, khId]);
        for (final row in extraRoles) {
          await d.delete('merchant_roles', where: 'id = ?', whereArgs: [row['id']]);
        }
        if (extraRoles.isNotEmpty) print('Seed: removed ${extraRoles.length} extra demo roles from khalid (770000005)');
      }
    } catch (_) {}

    // ================= خدمة الأقسام (v16.10) — بذر أقسام تجريبية =================
    // الهدف التجريبي المعلن: مطعم يفتح قسماً خارج نشاطه (ملابس وأزياء) بكل سهولة —
    // والمنتجات تُربط بأقسامها حسب الفئة النصية الحالية (توافق خلفي كامل).
    try {
      Future<void> seedSections(int storeId, List<(String, String)> defs) async {
        final existing = await d.query('store_sections', where: 'storeId = ?', whereArgs: [storeId]);
        if (existing.isNotEmpty) return; // لا تكرار — البذر مرة واحدة
        final now = DateTime.now().toIso8601String();
        for (int i = 0; i < defs.length; i++) {
          final secId = await d.insert('store_sections', {
            'storeId': storeId, 'name': defs[i].$1, 'emoji': defs[i].$2,
            'sortIndex': i, 'active': 1, 'createdAt': now,
          });
          // ربط منتجات المتجر التي تحمل نفس اسم الفئة القديمة بالقسم الجديد
          await d.rawUpdate('UPDATE products SET sectionId = ? WHERE storeId = ? AND category = ? AND sectionId IS NULL', [secId, storeId, defs[i].$1]);
        }
      }

      final hzRows = await d.query('stores', where: "name = 'مطعم الأفق'");
      if (hzRows.isNotEmpty) {
        await seedSections(hzRows.first['id'] as int, const [
          ('وجبات رئيسية', '🍛'), ('مشاوي ولحوم', '🍢'), ('مشروبات', '🥤'),
          ('مقبلات وسلطات', '🥗'), ('حلويات', '🍰'), ('مخبوزات', '🥖'),
          // قسم خارج نشاط المطعم — إثبات مضمون «أي متجر يفتح أي قسم»
          ('ملابس وأزياء', '👕'),
        ]);
      }
      final wfRows = await d.query('stores', where: "name IN ('مركز الوفاء', 'سوبرماركت الوفاء')");
      if (wfRows.isNotEmpty) {
        await seedSections(wfRows.first['id'] as int, const [
          ('مواد غذائية', '🛒'), ('مشروبات', '🥤'), ('عناية شخصية', '🧴'),
        ]);
      }
      final khRows = await d.query('stores', where: "name = 'متجر خالد التجريبي'");
      if (khRows.isNotEmpty) {
        await seedSections(khRows.first['id'] as int, const [
          ('مواد غذائية', '🛒'), ('مشروبات', '🥤'),
        ]);
      }
    } catch (_) {}

    // 10. مكاتب التوصيل المعتمدة في المنصة
    try {
      final offRows = await d.query('delivery_offices');
      if (offRows.isEmpty) {
        final nowIso = DateTime.now().toIso8601String();
        await d.insert('delivery_offices', {
          'name': 'مكتب سبأ للتوصيل السريع',
          'city': 'صنعاء',
          'phone': '770100200',
          'fee': 80000,
          'estimatedTime': '25-40 دقيقة',
          'rating': 4.9,
          'isActive': 1,
          'createdAt': nowIso,
        });
        await d.insert('delivery_offices', {
          'name': 'مكتب صنعاء إكسبرس',
          'city': 'صنعاء',
          'phone': '770300400',
          'fee': 100000,
          'estimatedTime': '30-45 دقيقة',
          'rating': 4.7,
          'isActive': 1,
          'createdAt': nowIso,
        });
        await d.insert('delivery_offices', {
          'name': 'مكتب الأمانة الموحد',
          'city': 'صنعاء',
          'phone': '770500600',
          'fee': 120000,
          'estimatedTime': '20-35 دقيقة',
          'rating': 4.8,
          'isActive': 1,
          'createdAt': nowIso,
        });
      }
    } catch (_) {}
  }

  /// قائمة الحسابات التجريبية للوصول السريع (تُعرض في شاشة الدخول)
  static Future<List<Map<String, String>>> demoAccounts(Database d) async {
    final rows = await d.query('users', where: "role IN ('ADMIN','CLIENT','MERCHANT','CASHIER','DRIVER','AGENT')", orderBy: "CASE role WHEN 'ADMIN' THEN 0 WHEN 'CLIENT' THEN 1 WHEN 'MERCHANT' THEN 2 WHEN 'CASHIER' THEN 3 WHEN 'DRIVER' THEN 4 ELSE 5 END, id");
    return rows.map((r) => {
          'name': r['name'] as String,
          'phone': r['phone'] as String,
          'role': r['role'] as String,
          'avatar': (r['avatar'] ?? '👤') as String,
          'status': r['status'] as String,
        }).toList();
  }

  /// كلمات المرور المعروفة (تُستخدم فقط في الوصول السريع المحلي — النظام ملكك)
  static String passwordFor(Map<String, String> acc) {
    final phones = {
      '0000': 'Admin@2026',
      '770000001': 'Ziad@2026',
      '770000002': 'Horizon@2026',
      '770000003': 'Sara@2026',
      '770000004': 'Rider@2026',
      '770000005': 'Khalid@2026',
      '770000006': 'Cashier@2026',
      '770000007': 'Nour@2026',
      '770000008': 'Wafa@2026',
      '770000009': 'Fahd@2026',
      '770000010': 'Laila@2026',
      '770000011': 'Agent@2026',
      '771111111': 'New@2026',
    };
    return phones[acc['phone']] ?? 'Ziad@2026';
  }
}
