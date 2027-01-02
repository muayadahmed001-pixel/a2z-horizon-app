// ============================================================
// A2Z HORIZON — قاعدة البيانات المحلية SQLite (تعمل دون إنترنت)
// مطابقة معمارية مشروع الويب: جيوب + قيود مزدوجة + مفاتيح Idempotency
// ============================================================
import 'dart:io' show Platform;
import 'dart:math' as math;
import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:a2z_horizon/core/constants.dart' show Countries;
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

class Db {
  static Database? _db;

  static Future<Database> instance() async {
    if (_db != null) return _db!;
    _db = await _open();
    return _db!;
  }

  /// للفحوصات — حقن قاعدة في الذاكرة
  static void inject(Database db) => _db = db;

  static Future<Database> _open() async {
    if (kIsWeb) {
      databaseFactory = databaseFactoryFfiWeb;
      return databaseFactory.openDatabase(
        'a2z_horizon.db',
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, v) => createSchema(db),
          onOpen: (db) => _migrateSafe(db),
        ),
      );
    }
    if (Platform.isWindows || Platform.isLinux) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }
    final dir = await getDatabasesPath();
    return openDatabase(
      join(dir, 'a2z_horizon.db'),
      version: 1,
      onCreate: (db, v) => createSchema(db),
      onOpen: (db) => _migrateSafe(db),
    );
  }

  /// للفحوصات — تشغيل الترحيل الآمن على قاعدة جاهزة (محاكاة جهاز ترقية قديم)
  @visibleForTesting
  static Future<void> runSafeMigrationsForTest(Database db) => _migrateSafe(db);

  static Future<void> _migrateSafe(Database db) async {
    // v16.16.2 — إصلاح جذري لأجهزة الترقية: كل الجداول تُنشأ هنا أيضاً.
    // createSchema DDL خالص (CREATE IF NOT EXISTS بلا أي بيانات) — آمنة ومتكررة،
    // كانت تُستدعى عند الإنشاء الجديد فقط فتُغيب جداول العروض والمعدِّلات والبنوك
    // عن أي جهاز رقّى من إصدار أقدم، وعمود minOrderSteps أُضيف سابقاً في موضع خاطئ.
    await createSchema(db);
    try { await db.execute('ALTER TABLE stores ADD COLUMN remoteId TEXT'); } catch (_) {}
    // يمنع إنشاء أكثر من سجل محلي لنفس متجر الخادم بعد إعادة المزامنة.
    try { await db.execute("CREATE UNIQUE INDEX IF NOT EXISTS idx_stores_remote_id ON stores(remoteId) WHERE remoteId IS NOT NULL AND remoteId != ''"); } catch (_) {}
    try { await db.execute("ALTER TABLE orders ADD COLUMN deliveryPin TEXT NOT NULL DEFAULT ''"); } catch (_) {}
    for (final table in ['products', 'product_variants']) {
      final columns = await db.rawQuery('PRAGMA table_info($table)');
      if (!columns.any((c) => c['name'] == 'remoteId')) {
        await db.execute('ALTER TABLE $table ADD COLUMN remoteId TEXT');
      }
      await db.execute("CREATE UNIQUE INDEX IF NOT EXISTS idx_${table}_remote_id ON $table(remoteId) WHERE remoteId IS NOT NULL AND remoteId != ''");
    }
    // التخلص من الرمز الافتراضي المعروف في قواعد الأجهزة التي رُقّيت من إصدار قديم.
    // نُصدر PIN عشوائياً تشفيرياً لكل طلب نشط مرة واحدة ولا نغيّره في كل تشغيل.
    try {
      final legacyPins = await db.query('orders', columns: ['id'], where: "(deliveryPin = '1234' OR deliveryPin = '') AND status IN ('PENDING', 'CONFIRMED', 'IN_DELIVERY') AND id NOT IN (SELECT localOrderId FROM remote_orders)");
      final secureRandom = math.Random.secure();
      for (final row in legacyPins) {
        var pin = (1000 + secureRandom.nextInt(9000)).toString();
        while (pin == '1234') { pin = (1000 + secureRandom.nextInt(9000)).toString(); }
        await db.update('orders', {'deliveryPin': pin}, where: 'id = ?', whereArgs: [row['id']]);
      }
    } catch (_) {}
    try { await db.execute("ALTER TABLE orders ADD COLUMN stage TEXT NOT NULL DEFAULT 'PENDING'"); } catch (_) {}
    // v16.51: وسم التسوية الفورية عند قبول التاجر (رسوم المنصة 1%)
    try { await db.execute("ALTER TABLE orders ADD COLUMN settledAtAccept INTEGER NOT NULL DEFAULT 0"); } catch (_) {}
    try { await db.execute("ALTER TABLE orders ADD COLUMN clientRating REAL"); } catch (_) {}
    try { await db.execute("ALTER TABLE orders ADD COLUMN clientReview TEXT"); } catch (_) {}
    try { await db.execute("ALTER TABLE orders ADD COLUMN pickedUpAt TEXT"); } catch (_) {}
    try { await db.execute("ALTER TABLE orders ADD COLUMN orderType TEXT NOT NULL DEFAULT 'DELIVERY'"); } catch (_) {}
    try { await db.execute("ALTER TABLE orders ADD COLUMN tableNumber INTEGER"); } catch (_) {}
    try { await db.execute('ALTER TABLE orders ADD COLUMN deliveryLat REAL'); } catch (_) {}
    try { await db.execute('ALTER TABLE orders ADD COLUMN deliveryLng REAL'); } catch (_) {}
    try { await db.execute('ALTER TABLE orders ADD COLUMN driverLat REAL'); } catch (_) {}
    try { await db.execute('ALTER TABLE orders ADD COLUMN driverLng REAL'); } catch (_) {}
    try { await db.execute('ALTER TABLE orders ADD COLUMN driverLocationAt TEXT'); } catch (_) {}
    try {
      await db.update(
        'notifications',
        {'body': 'طلبك #ORD-1003 من مركز الوفاء في الطريق إليك. افتح تفاصيل الطلب للاطلاع على رمز الاستلام السري.'},
        where: "body LIKE '%PIN: 1984%'",
      );
    } catch (_) {}
    // v16.19 (تدقيق): حالة توثيق رقم الهاتف للحساب المحلي — القيمة الافتراضية 1
    // تجعل كل حساب قائم (قديم أو ظل لحساب الخادم) موثَّقاً فلا يُغلق أي حساب
    // كان يعمل؛ حساب عميل جديد يُنشأ بلا خادم يبدأ غير موثَّق حتى رمز التحقق
    try { await db.execute("ALTER TABLE users ADD COLUMN phoneVerified INTEGER NOT NULL DEFAULT 1"); } catch (_) {}
    // P0 مزامنة طلبات الخادم: خريطة الطلب البعيد (cuid الخادم) → الطلب المحلي
    // CREATE IF NOT EXISTS يعمل على القواعد الجديدة والقديمة على حد سواء
    try {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS remote_orders (
          remoteId TEXT PRIMARY KEY,
          localOrderId INTEGER NOT NULL,
          storeId TEXT NOT NULL,
          status TEXT NOT NULL,
          updatedAt TEXT NOT NULL
        )''');
    } catch (_) {}

    // ضمان وجود الجيوب النقدية الثلاثة لكل عميل.
    // v16.19 (تدقيق): كانت الخطوة تُدرج الجيب الناقص برصيد جاهز (250,000 ر.ي /
    // 5,000 ر.س / 1,250 دولار) وبأرقام ثابتة (1/2/3) يشغلها جيب قائم — فعلى
    // المخطط الحالي يفشل الإدراج بقيد التفرّد ويُبتلع فلا يُضاف أي جيب، وعلى جدول
    // بلا قيد التفرّد يظهر رصيد بلا أي قيد في دفتر الأمانة (رصده اختبار W2).
    // الآن: نفس عملات التسجيل (Countries.walletCurrencies)، رصيد صفر، أول رقم
    // حر من 5 فما بعد (الرقم 4 محجوز لجيب المعادن)، وعزل كل عميل كي لا يوقف
    // خطأُ صفٍّ واحد بقية العملاء.
    try {
      final clients = await db.query('users', where: "role = 'CLIENT'", columns: ['id', 'country']);
      for (final c in clients) {
        try {
          final uid = c['id'] as int;
          final rows = await db.query('pockets', where: 'userId = ?', whereArgs: [uid]);
          final haveCur = rows.map((r) => r['currency'] as String?).whereType<String>().toSet();
          final haveNum = rows.map((r) => (r['number'] as int?) ?? 0).toSet();
          int next = 5;
          for (final cur in Countries.walletCurrencies((c['country'] as String?) ?? 'YE')) {
            if (haveCur.contains(cur)) continue;
            while (haveNum.contains(next)) {
              next++;
            }
            await db.insert('pockets', {'userId': uid, 'number': next, 'currency': cur, 'balance': 0});
            haveCur.add(cur);
            haveNum.add(next);
          }
        } catch (_) {}
      }
    } catch (_) {}

    await db.execute('''
      CREATE TABLE IF NOT EXISTS pos_shifts (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        cashierId INTEGER NOT NULL,
        storeId INTEGER NOT NULL,
        openingFloat INTEGER NOT NULL DEFAULT 0,
        closingCash INTEGER,
        expectedCash INTEGER,
        status TEXT NOT NULL DEFAULT 'OPEN',
        notes TEXT,
        openedAt TEXT NOT NULL,
        closedAt TEXT
      )''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS pos_held_orders (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        cashierId INTEGER NOT NULL,
        storeId INTEGER NOT NULL,
        customerPhone TEXT,
        label TEXT NOT NULL,
        total INTEGER NOT NULL DEFAULT 0,
        itemsJson TEXT NOT NULL,
        createdAt TEXT NOT NULL
      )''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS coupons (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        code TEXT UNIQUE NOT NULL,
        storeId INTEGER,
        discountPercent INTEGER NOT NULL DEFAULT 10,
        maxDiscount INTEGER NOT NULL DEFAULT 500000,
        minOrder INTEGER NOT NULL DEFAULT 0,
        active INTEGER NOT NULL DEFAULT 1,
        usedCount INTEGER NOT NULL DEFAULT 0,
        createdAt TEXT NOT NULL
      )''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS audit_logs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        actorId INTEGER,
        action TEXT NOT NULL,
        details TEXT NOT NULL,
        createdAt TEXT NOT NULL
      )''');

    // صلاحيات فريق المبيعات المستقلة (الجزء 2)
    try { await db.execute("ALTER TABLE merchant_roles ADD COLUMN canViewSales INTEGER NOT NULL DEFAULT 1"); } catch (_) {}
    try { await db.execute("ALTER TABLE merchant_roles ADD COLUMN canWalletTransfer INTEGER NOT NULL DEFAULT 0"); } catch (_) {}
    try { await db.execute("ALTER TABLE merchant_roles ADD COLUMN canWalletWithdraw INTEGER NOT NULL DEFAULT 0"); } catch (_) {}
    try { await db.execute("ALTER TABLE merchant_roles ADD COLUMN canSettlement INTEGER NOT NULL DEFAULT 0"); } catch (_) {}
    // v16.18: صلاحية الرد على دردشات الزبائن — يحددها المالك لكل موظف
    try { await db.execute("ALTER TABLE merchant_roles ADD COLUMN canReplyChat INTEGER NOT NULL DEFAULT 0"); } catch (_) {}

    // v16.19 (تدقيق): الجزء النقدي من البيع المجزأ — قواعد أُنشئت قبل عمود cashPart
    try { await db.execute("ALTER TABLE cashier_sales ADD COLUMN cashPart INTEGER NOT NULL DEFAULT 0"); } catch (_) {}

    // v16.18: مرفقات الدردشة (صورة/صوت) + دور واسم المرسل + ختم القراءة
    try { await db.execute("ALTER TABLE chat_messages ADD COLUMN kind TEXT NOT NULL DEFAULT 'text'"); } catch (_) {}
    try { await db.execute("ALTER TABLE chat_messages ADD COLUMN attachment TEXT"); } catch (_) {}
    try { await db.execute("ALTER TABLE chat_messages ADD COLUMN audioMs INTEGER"); } catch (_) {}
    try { await db.execute("ALTER TABLE chat_messages ADD COLUMN senderRole TEXT"); } catch (_) {}
    try { await db.execute("ALTER TABLE chat_messages ADD COLUMN senderName TEXT"); } catch (_) {}
    try { await db.execute("ALTER TABLE chat_messages ADD COLUMN readAt TEXT"); } catch (_) {}

    // v16.18: المفضلة — منتجات ومحلات — مخزّنة في قاعدة البيانات لكل مستخدم
    try {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS favorites (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          userId INTEGER NOT NULL,
          kind TEXT NOT NULL,
          refId INTEGER NOT NULL,
          createdAt TEXT NOT NULL,
          UNIQUE(userId, kind, refId)
        )''');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_favorites_user ON favorites(userId, kind)');
    } catch (_) {}

    // تعديلات الجزء الرابع: فصل محافظ الفروع، الحساب العائلي المقيد، والتسويات، وباقات الإحالة
    try { await db.execute("ALTER TABLE users ADD COLUMN isFamilyRestricted INTEGER NOT NULL DEFAULT 0"); } catch (_) {}
    try { await db.execute("ALTER TABLE users ADD COLUMN familyHeadId INTEGER"); } catch (_) {}
    // REQ العميل 30/11: اسم العرض + الحساب العائلي المؤقت + صلة القرابة
    try { await db.execute("ALTER TABLE users ADD COLUMN displayName TEXT"); } catch (_) {}
    try { await db.execute("ALTER TABLE users ADD COLUMN provisional INTEGER NOT NULL DEFAULT 0"); } catch (_) {}
    try { await db.execute("ALTER TABLE family_members ADD COLUMN relationship TEXT"); } catch (_) {}
    try { await db.execute("ALTER TABLE stores ADD COLUMN balance INTEGER NOT NULL DEFAULT 0"); } catch (_) {}
    try { await db.execute("ALTER TABLE store_payout_requests ADD COLUMN payoutMethod TEXT NOT NULL DEFAULT 'BANK'"); } catch (_) {}
    try { await db.execute("ALTER TABLE products ADD COLUMN image TEXT NOT NULL DEFAULT ''"); } catch (_) {}
    try { await db.execute("ALTER TABLE products ADD COLUMN variants TEXT NOT NULL DEFAULT ''"); } catch (_) {}
    // v16.10 خدمة الأقسام: جدول أقسام المتجر + ربط المنتج بقسمه
    // (نمط المشروع: CREATE IF NOT EXISTS + ALTER محصور بـ try/catch — آمن على القواعد الجديدة والقديمة)
    try {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS store_sections (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          storeId INTEGER NOT NULL,
          name TEXT NOT NULL,
          emoji TEXT NOT NULL DEFAULT '📦',
          sortIndex INTEGER NOT NULL DEFAULT 0,
          active INTEGER NOT NULL DEFAULT 1,
          kind TEXT NOT NULL DEFAULT 'GENERIC',
          createdAt TEXT NOT NULL
        )''');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_store_sections_store ON store_sections(storeId)');
    } catch (_) {}
    try { await db.execute('ALTER TABLE store_sections ADD COLUMN kind TEXT NOT NULL DEFAULT ''GENERIC'''); } catch (_) {}
    try { await db.execute('ALTER TABLE products ADD COLUMN sectionId INTEGER'); } catch (_) {}
    // ============================================================
    // v16.11 نظام إدخال المنتجات الجديد (طلب العميل 6/12):
    // الفئة (product_categories) كيان مستقل عن القسم — القسم = طريقة إدخال
    // تناسب النشاط، والفئة = تقسيم دقيق لمنتجات القسم (فنايل/قمصان/أكوات…).
    // البيانات مفصولة عن التسعير والتسعير عن الكمية: nameWithSize، وحدة البيع
    // بخطوة زيادة (نص نفر)، طريقة تسعير واحدة (ثابت/خيارات/وزن)، 3 مستويات
    // بيع + قاعدة قفل «طلب سعر خاص» حتى سعرين، ونوع التوفر (محضّرة/مخزون/
    // وقت/عند الطلب). الصور تُلتقط بالكاميرا بدل رمز المنتج.
    // (نمط المشروع: CREATE IF NOT EXISTS + ALTER محصور بـ try/catch — آمن
    // على القواعد الجديدة والقديمة على حد سواء)
    // ============================================================
    try {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS product_categories (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          storeId INTEGER NOT NULL,
          sectionId INTEGER,
          name TEXT NOT NULL,
          emoji TEXT NOT NULL DEFAULT '🏷️',
          sortIndex INTEGER NOT NULL DEFAULT 0,
          active INTEGER NOT NULL DEFAULT 1,
          createdAt TEXT NOT NULL
        )''');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_product_categories_store ON product_categories(storeId)');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_product_categories_section ON product_categories(sectionId)');
    } catch (_) {}
    try { await db.execute("ALTER TABLE products ADD COLUMN sizeName TEXT NOT NULL DEFAULT ''"); } catch (_) {}
    try { await db.execute('ALTER TABLE products ADD COLUMN categoryId INTEGER'); } catch (_) {}
    try { await db.execute("ALTER TABLE products ADD COLUMN productType TEXT NOT NULL DEFAULT 'READY'"); } catch (_) {}
    try { await db.execute('ALTER TABLE products ADD COLUMN unitStep REAL NOT NULL DEFAULT 1'); } catch (_) {}
    try { await db.execute("ALTER TABLE products ADD COLUMN pricingType TEXT NOT NULL DEFAULT 'FIXED'"); } catch (_) {}
    try { await db.execute("ALTER TABLE products ADD COLUMN optionsJson TEXT NOT NULL DEFAULT ''"); } catch (_) {}
    try { await db.execute('ALTER TABLE products ADD COLUMN unitPrice INTEGER NOT NULL DEFAULT 0'); } catch (_) {}
    try { await db.execute("ALTER TABLE products ADD COLUMN stockType TEXT NOT NULL DEFAULT 'STOCK'"); } catch (_) {}
    try { await db.execute("ALTER TABLE products ADD COLUMN availableTimesJson TEXT NOT NULL DEFAULT ''"); } catch (_) {}
    try { await db.execute('ALTER TABLE products ADD COLUMN isSpecialPrice INTEGER NOT NULL DEFAULT 0'); } catch (_) {}
    try { await db.execute("ALTER TABLE products ADD COLUMN imagesJson TEXT NOT NULL DEFAULT ''"); } catch (_) {}
    // ============================================================
    // v16.13 طلب العميل 8/12 — خمسة ملفات:
    // 1) إعدادات المتجر: رقم الهاتف + صورة الخلفية + أوقات الدوام
    //    (الزبون يرى المتاجر المفتوحة فقط حسب الدوام، والمغلق يختفي)
    // 2) نوع نشاط القسم kind: ملابس/أحذية/أثاث/أجهزة/وقود… يحدد سمات
    //    الإدخال (مقاسات، أبعاد الطول/العرض/الارتفاع، قوة السحب) وحدود
    //    عدد الصور (ملابس 6، أحذية 4، أثاث متعدد/360°، الباقي 1-2)
    // 3) صور التشكيلات variantsJson: لون + صورة لكل تشكيلة
    // 4) تقييمات المتجر store_reviews: نجوم + تعليق
    // 5) بلاغ عن متجر نصاب store_reports: مع تنبيه الزبائن عند التكرار
    // ============================================================
    try { await db.execute("ALTER TABLE stores ADD COLUMN phone TEXT NOT NULL DEFAULT ''"); } catch (_) {}
    try { await db.execute("ALTER TABLE stores ADD COLUMN backgroundImage TEXT NOT NULL DEFAULT ''"); } catch (_) {}
    try { await db.execute("ALTER TABLE stores ADD COLUMN hoursJson TEXT NOT NULL DEFAULT ''"); } catch (_) {}
    try { await db.execute("ALTER TABLE store_sections ADD COLUMN kind TEXT NOT NULL DEFAULT 'GENERIC'"); } catch (_) {}
    try { await db.execute("ALTER TABLE products ADD COLUMN variantsJson TEXT NOT NULL DEFAULT ''"); } catch (_) {}
    try {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS store_reviews (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          storeId INTEGER NOT NULL,
          userId INTEGER NOT NULL,
          userName TEXT NOT NULL DEFAULT '',
          rating INTEGER NOT NULL DEFAULT 5,
          comment TEXT NOT NULL DEFAULT '',
          createdAt TEXT NOT NULL
        )''');
    } catch (_) {}
    try { await db.execute('CREATE INDEX IF NOT EXISTS idx_store_reviews_store ON store_reviews(storeId)'); } catch (_) {}
    try {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS store_reports (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          storeId INTEGER NOT NULL,
          userId INTEGER NOT NULL,
          reason TEXT NOT NULL DEFAULT '',
          note TEXT NOT NULL DEFAULT '',
          status TEXT NOT NULL DEFAULT 'OPEN',
          createdAt TEXT NOT NULL
        )''');
    } catch (_) {}
    try { await db.execute('CREATE INDEX IF NOT EXISTS idx_store_reports_store ON store_reports(storeId)'); } catch (_) {}
    // ============================================================
    // v16.14 محرك المنتجات متعدد الأنشطة — دراسة WooCommerce/Odoo/Saleor/
    // PrestaShop/Magento: سمات القالب attributesJson + تشكيلات مستقلة
    // product_variants (سعر/كمية/باركود/صورة لكل توليفة) + فئات فرعية
    // + variantId في السلة والطلب (تكامل المبيعات والمخزون والباركود)
    // + إعدادات النظام system_settings (حدود الصور قابلة للتعديل)
    // ============================================================
    try { await db.execute("ALTER TABLE products ADD COLUMN attributesJson TEXT NOT NULL DEFAULT ''"); } catch (_) {}
    try { await db.execute('ALTER TABLE product_categories ADD COLUMN parentCategoryId INTEGER'); } catch (_) {}
    try { await db.execute("ALTER TABLE order_items ADD COLUMN variantId INTEGER"); } catch (_) {}
    try { await db.execute("ALTER TABLE order_items ADD COLUMN serverLineTotal INTEGER"); } catch (_) {}
    try {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS system_settings (
          key TEXT PRIMARY KEY,
          value TEXT NOT NULL DEFAULT ''
        )''');
    } catch (_) {}
    try {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS product_variants (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          productId INTEGER NOT NULL,
          storeId INTEGER NOT NULL,
          optionsJson TEXT NOT NULL DEFAULT '',
          label TEXT NOT NULL DEFAULT '',
          price INTEGER,
          priceDelta INTEGER NOT NULL DEFAULT 0,
          stockSteps INTEGER NOT NULL DEFAULT 0,
          barcode TEXT NOT NULL DEFAULT '',
          image TEXT NOT NULL DEFAULT '',
          active INTEGER NOT NULL DEFAULT 1,
          createdAt TEXT NOT NULL,
          UNIQUE(productId, optionsJson)
        )''');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_product_variants_product ON product_variants(productId)');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_product_variants_barcode ON product_variants(barcode)');
    } catch (_) {}
    // v16.15: عارض 360 درجة للمنتجات متعددة الصور (أثاث/أرائك) — علم يفعله التاجر
    try { await db.execute('ALTER TABLE products ADD COLUMN spin360 INTEGER NOT NULL DEFAULT 0'); } catch (_) {}
    // v16.16.2 — أقل كمية للطلب (بالخطوات): كان ALTER في createSchema فقط (تثبيت جديد)
    // فبقي جهاز الترقية بلا العمود وكل حفظ من مسار رمز الطعام 🍔 يفشل — الآن هنا لكل الأجهزة
    try { await db.execute('ALTER TABLE products ADD COLUMN minOrderSteps INTEGER DEFAULT 0'); } catch (_) {}
    // السلة: فك قيد UNIQUE(userId,productId) القديم وإعادة البناء بفهرس
    // يشمل التشكيلة — كي يستطيع الزبون إضافة أكثر من تشكيلة لنفس المنتج
    try {
      final cartCols = await db.rawQuery("PRAGMA table_info(cart_items)");
      final hasVariant = cartCols.any((c) => c['name'] == 'variantId');
      if (!hasVariant) {
        await db.execute('ALTER TABLE cart_items RENAME TO cart_items_old_v14');
        await db.execute('''
          CREATE TABLE IF NOT EXISTS cart_items (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            userId INTEGER NOT NULL,
            productId INTEGER NOT NULL,
            qty INTEGER NOT NULL DEFAULT 1,
            note TEXT NOT NULL DEFAULT '',
            variantId INTEGER NOT NULL DEFAULT 0,
            unitPrice INTEGER,
            stockUnits REAL,
            optionsJson TEXT NOT NULL DEFAULT ''
          )''');
        await db.execute('CREATE UNIQUE INDEX IF NOT EXISTS idx_cart_user_product_variant_opt ON cart_items(userId, productId, variantId, optionsJson)');
        await db.execute("INSERT INTO cart_items(id, userId, productId, qty, note, variantId) SELECT id, userId, productId, qty, note, 0 FROM cart_items_old_v14");
        await db.execute('DROP TABLE cart_items_old_v14');
      }
    } catch (_) {}
    // ============================================================
    // v16.12 البيع بالسعر (نمط الوقود) + أوامر المنتجات الكتابية/الصوتية
    // طلب العميل 6/12: للمنتجات بالكيلو يكتب الزبون المبلغ (بالفين سمك)
    // والنظام يحسب الكمية المساوية فوراً، والملاحظة (نص أو صوت) ترافق
    // المنتج في السلة حتى بند الطلب الذي يراه التاجر.
    // ============================================================
    try { await db.execute("ALTER TABLE cart_items ADD COLUMN note TEXT NOT NULL DEFAULT ''"); } catch (_) {}
    try { await db.execute("ALTER TABLE order_items ADD COLUMN note TEXT NOT NULL DEFAULT ''"); } catch (_) {}
    // المرحلة ج (19 ديسمبر 2026): تسعير سطر السلة من خيارات طرق البيع الست —
    // حقول اختيارية: unitPrice بالفلس، stockUnits (كمية المخزون الفعلية للخصم:
    // جرامات/كيلوغرامات أو عامل الوحدة كالدرزن)، optionsJson (خيارات السطر للعرض
    // وللتفريق بين سطرين لنفس المنتج بخيارات مختلفة).
    try { await db.execute('ALTER TABLE cart_items ADD COLUMN unitPrice INTEGER'); } catch (_) {}
    try { await db.execute('ALTER TABLE cart_items ADD COLUMN stockUnits REAL'); } catch (_) {}
    try { await db.execute("ALTER TABLE cart_items ADD COLUMN optionsJson TEXT NOT NULL DEFAULT ''"); } catch (_) {}
    try {
      await db.execute('DROP INDEX IF EXISTS idx_cart_user_product_variant');
      await db.execute('CREATE UNIQUE INDEX IF NOT EXISTS idx_cart_user_product_variant_opt ON cart_items(userId, productId, variantId, optionsJson)');
    } catch (_) {}
    // v16.7 (هندسة عكسية للمحافظ اليمنية): إخفاء الاسم عند التحويل
    try { await db.execute("ALTER TABLE users ADD COLUMN hideName INTEGER NOT NULL DEFAULT 0"); } catch (_) {}
    // v16.7: سلفة شحن الرصيد — نمط جيب وكاش ONE
    try {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS airtime_advances (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          userId INTEGER NOT NULL,
          pocketId INTEGER NOT NULL,
          amount INTEGER NOT NULL,
          fee INTEGER NOT NULL DEFAULT 0,
          state TEXT NOT NULL DEFAULT 'OPEN',
          createdAt TEXT NOT NULL,
          repaidAt TEXT
        )''');
    } catch (_) {}
    // حذف نهائي للميزات الملغاة: البطاقة الافتراضية وصناديق الادخار وإدارة المصروفات —
    // إزالة جداولها القديمة من الأجهزة المرقّاة بأمان (تعمل على كل فتح إن وُجدت)
    try {
      await db.execute('DROP INDEX IF EXISTS idx_expenses_user_month');
      await db.execute('DROP TABLE IF EXISTS money_boxes');
      await db.execute('DROP TABLE IF EXISTS money_box_logs');
      await db.execute('DROP TABLE IF EXISTS virtual_cards');
      await db.execute('DROP TABLE IF EXISTS virtual_card_logs');
      await db.execute('DROP TABLE IF EXISTS expenses');
      await db.execute('DROP TABLE IF EXISTS expense_budgets');
    } catch (_) {}
    await db.execute('''
      CREATE TABLE IF NOT EXISTS referral_packs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        userId INTEGER NOT NULL,
        targetCount INTEGER NOT NULL,
        rewardPoints INTEGER NOT NULL,
        currentCount INTEGER NOT NULL DEFAULT 0,
        status TEXT NOT NULL DEFAULT 'IN_PROGRESS',
        createdAt TEXT NOT NULL,
        completedAt TEXT
      )''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS referral_records (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        referrerId INTEGER NOT NULL,
        referredUserId INTEGER NOT NULL,
        packId INTEGER,
        createdAt TEXT NOT NULL,
        UNIQUE(referrerId, referredUserId)
      )''');

    // ============================================================
    // v16.9 — مكتمل تقرير المحافظ اليمنية (ترحيل آمن إضافي)
    // طلب سداد + الرقم البديل + الاسترجاع الآلي REVERSE +
    // كود الاسترداد النقدي + الأجهزة المسجلة + حذف الحساب بأسباب
    // ============================================================
    try { await db.execute("ALTER TABLE users ADD COLUMN alias TEXT"); } catch (_) {}
    try { await db.execute("ALTER TABLE users ADD COLUMN aliasEnabled INTEGER NOT NULL DEFAULT 0"); } catch (_) {}
    try {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS sada_requests (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          creatorId INTEGER NOT NULL,
          title TEXT NOT NULL,
          amount INTEGER NOT NULL,
          currency TEXT NOT NULL DEFAULT 'YER',
          kind TEXT NOT NULL DEFAULT 'SINGLE',
          status TEXT NOT NULL DEFAULT 'OPEN',
          note TEXT,
          dueDate TEXT,
          createdAt TEXT NOT NULL,
          closedAt TEXT
        )''');
      await db.execute('''
        CREATE TABLE IF NOT EXISTS sada_members (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          requestId INTEGER NOT NULL,
          userId INTEGER NOT NULL,
          phone TEXT NOT NULL,
          amount INTEGER NOT NULL,
          status TEXT NOT NULL DEFAULT 'PENDING',
          paidAt TEXT,
          UNIQUE(requestId, userId)
        )''');
    } catch (_) {}
    try {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS registered_devices (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          userId INTEGER NOT NULL,
          fingerprint TEXT NOT NULL,
          deviceName TEXT NOT NULL,
          status TEXT NOT NULL DEFAULT 'ACTIVE',
          tempPin TEXT,
          tempPinExpiresAt TEXT,
          wrongAttempts INTEGER NOT NULL DEFAULT 0,
          registeredAt TEXT NOT NULL,
          lastSeenAt TEXT,
          UNIQUE(userId, fingerprint)
        )''');
    } catch (_) {}
    try {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS cash_codes (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          userId INTEGER NOT NULL,
          pocketId INTEGER NOT NULL,
          code TEXT NOT NULL,
          amount INTEGER NOT NULL,
          currency TEXT NOT NULL,
          status TEXT NOT NULL DEFAULT 'OPEN',
          agentId INTEGER,
          expiresAt TEXT NOT NULL,
          createdAt TEXT NOT NULL,
          redeemedAt TEXT
        )''');
    } catch (_) {}
    try {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS deletion_requests (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          userId INTEGER NOT NULL,
          reasons TEXT NOT NULL DEFAULT '',
          otherReason TEXT,
          status TEXT NOT NULL DEFAULT 'PENDING',
          createdAt TEXT NOT NULL
        )''');
    } catch (_) {}
    try { await db.execute("ALTER TABLE escrow_links ADD COLUMN expireAt TEXT"); } catch (_) {}
    try { await db.execute("ALTER TABLE escrow_links ADD COLUMN reversedAt TEXT"); } catch (_) {}

    // ============================================================
    // v16.9.13 (إصلاح P0 — REQ العميل «اضاف وافعل انشاء لا يتم انشاء اي شي
    // وايضا لا يعرض شي وايضا يظل يدور»): جداول النظام المالي الموسع كانت
    // تُنشأ داخل createSchema فقط (تعمل مرة واحدة عند أول إنشاء للقاعدة)
    // ولم تكن في هذا الترحيل الآمن — فجهاز العميل بقاعدته القديمة (أُنشئت
    // قبل وجود هذه الجداول) كان يرفض «حساباتي» بالكامل:
    //   • التحميل → «تعذر تحميل حساباتك المحفوظة» (no such table: payment_methods)
    //   • الإضافة → لا يُنشأ أي شيء (فشل صامت)
    //   • شيت الدفع الفوري → يدور للأبد (linked == null بسبب الاستثناء)
    // الإصلاح: إنشاء آمن IF NOT EXISTS عند كل فتح — يعمل على القواعد
    // القديمة والجديدة على حد سواء بلا أي خسارة بيانات.
    // ============================================================

    // وسائل الدفع المضافة (حساباتي: كريمي • وان كاش • جيب • جوالي • بنوك • بطاقات)
    await db.execute('''
      CREATE TABLE IF NOT EXISTS payment_methods (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        userId INTEGER NOT NULL,
        kind TEXT NOT NULL DEFAULT 'EWALLET',
        providerName TEXT NOT NULL,
        holderName TEXT NOT NULL,
        accountNumber TEXT NOT NULL,
        phone TEXT,
        currency TEXT NOT NULL DEFAULT 'YER',
        isDefault INTEGER NOT NULL DEFAULT 0,
        linkStatus TEXT NOT NULL DEFAULT 'SAVED',
        linkMethod TEXT,
        linkRef TEXT,
        linkCode TEXT,
        linkedAt TEXT,
        createdAt TEXT NOT NULL
      )''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_pm_user ON payment_methods(userId)');
    // ترقية تركيبات أقدم (جدول قديم بلا أعمدة الربط)
    try { await db.execute("ALTER TABLE payment_methods ADD COLUMN linkStatus TEXT NOT NULL DEFAULT 'SAVED'"); } catch (_) {}
    try { await db.execute('ALTER TABLE payment_methods ADD COLUMN linkMethod TEXT'); } catch (_) {}
    try { await db.execute('ALTER TABLE payment_methods ADD COLUMN linkRef TEXT'); } catch (_) {}
    try { await db.execute('ALTER TABLE payment_methods ADD COLUMN linkCode TEXT'); } catch (_) {}
    try { await db.execute('ALTER TABLE payment_methods ADD COLUMN linkedAt TEXT'); } catch (_) {}

    // ============================================================
    // v16.9.14 (REQ العميل «تأكد من بقية الخدمات الجديدة انه كل يتم تخزينه
    // في قاعدة البيانات MySQL»): أعمدة المزامنة الخادمية — remoteId يربط كل
    // صف محلي بصفه في MySQL وownerUserId يحدد صاحب القائمة المحلية لصفوف
    // الخادم المدمجة، وجدول finance_pending_ops يأجل العمليات المنفذة
    // أوفلاين (حذف حساب/إلغاء قسيمة...) حتى عودة الاتصال — تُدفَع تلقائياً.
    // ============================================================
    try { await db.execute('ALTER TABLE payment_methods ADD COLUMN remoteId TEXT'); } catch (_) {}
    try { await db.execute('ALTER TABLE vouchers ADD COLUMN remoteId TEXT'); } catch (_) {}
    try { await db.execute('ALTER TABLE vouchers ADD COLUMN ownerUserId INTEGER'); } catch (_) {}
    try { await db.execute('ALTER TABLE gift_baskets ADD COLUMN remoteId TEXT'); } catch (_) {}
    try { await db.execute('ALTER TABLE gift_baskets ADD COLUMN ownerUserId INTEGER'); } catch (_) {}
    try { await db.execute('ALTER TABLE merchant_pending ADD COLUMN remoteId TEXT'); } catch (_) {}
    try { await db.execute('ALTER TABLE merchant_pending ADD COLUMN ownerUserId INTEGER'); } catch (_) {}
    try { await db.execute('ALTER TABLE direct_pay_intents ADD COLUMN remoteId TEXT'); } catch (_) {}
    try { await db.execute('ALTER TABLE pfo_allowees ADD COLUMN remoteId TEXT'); } catch (_) {}
    try { await db.execute('ALTER TABLE pfo_allowees ADD COLUMN allowedName TEXT'); } catch (_) {}
    try { await db.execute('ALTER TABLE pfo_allowees ADD COLUMN allowedPhone TEXT'); } catch (_) {}
    try { await db.execute('ALTER TABLE pfo_requests ADD COLUMN remoteId TEXT'); } catch (_) {}
    try { await db.execute('ALTER TABLE pfo_requests ADD COLUMN peerName TEXT'); } catch (_) {}
    try { await db.execute('ALTER TABLE chat_messages ADD COLUMN remoteId TEXT'); } catch (_) {}
    await db.execute('''
      CREATE TABLE IF NOT EXISTS finance_pending_ops (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        userId INTEGER NOT NULL,
        op TEXT NOT NULL,
        remoteId TEXT,
        payload TEXT,
        createdAt TEXT NOT NULL
      )''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_fpo_user ON finance_pending_ops(userId)');

    // القسائم
    await db.execute('''
      CREATE TABLE IF NOT EXISTS vouchers (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        code TEXT UNIQUE NOT NULL,
        kind TEXT NOT NULL DEFAULT 'CUSTOM',
        senderUserId INTEGER,
        recipientUserId INTEGER,
        recipientPhone TEXT,
        amount INTEGER NOT NULL,
        currency TEXT NOT NULL DEFAULT 'YER',
        storeId INTEGER,
        sourceLabel TEXT,
        note TEXT,
        status TEXT NOT NULL DEFAULT 'ACTIVE',
        expiresAt TEXT NOT NULL,
        redeemedAt TEXT,
        redeemedUserId INTEGER,
        redeemedOrderId INTEGER,
        createdAt TEXT NOT NULL,
        ownerUserId INTEGER,
        usedAmount INTEGER NOT NULL DEFAULT 0
      )''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_voucher_recipient ON vouchers(recipientUserId)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_voucher_sender ON vouchers(senderUserId)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_voucher_status ON vouchers(status)');

    // إهداء سلة مشتريات
    await db.execute('''
      CREATE TABLE IF NOT EXISTS gift_baskets (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        giftNumber TEXT UNIQUE NOT NULL,
        senderUserId INTEGER NOT NULL,
        recipientUserId INTEGER,
        recipientName TEXT NOT NULL,
        recipientPhone TEXT NOT NULL,
        recipientAddress TEXT NOT NULL DEFAULT '',
        recipientLat REAL,
        recipientLng REAL,
        pocketId INTEGER NOT NULL,
        amount INTEGER NOT NULL,
        currency TEXT NOT NULL DEFAULT 'YER',
        deliveryMode TEXT NOT NULL DEFAULT 'SINGLE_STORE',
        status TEXT NOT NULL DEFAULT 'ACTIVE',
        spentAmount INTEGER NOT NULL DEFAULT 0,
        note TEXT,
        expiresAt TEXT NOT NULL,
        createdAt TEXT NOT NULL
      )''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_gift_sender ON gift_baskets(senderUserId)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_gift_recipient ON gift_baskets(recipientUserId)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_gift_status ON gift_baskets(status)');

    // الرصيد المستحق للتاجر
    await db.execute('''
      CREATE TABLE IF NOT EXISTS merchant_pending (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        merchantUserId INTEGER NOT NULL,
        storeId INTEGER NOT NULL,
        orderId INTEGER,
        orderCode TEXT,
        amount INTEGER NOT NULL,
        currency TEXT NOT NULL DEFAULT 'YER',
        kind TEXT NOT NULL DEFAULT 'CREDIT',
        sourceLabel TEXT,
        status TEXT NOT NULL DEFAULT 'PENDING',
        settledAt TEXT,
        createdAt TEXT NOT NULL
      )''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_mp_merchant ON merchant_pending(merchantUserId, status)');

    // الدفع المباشر (بدون تغذية)
    await db.execute('''
      CREATE TABLE IF NOT EXISTS direct_pay_intents (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        dpNumber TEXT UNIQUE NOT NULL,
        userId INTEGER NOT NULL,
        paymentMethodId INTEGER,
        kind TEXT NOT NULL DEFAULT 'EWALLET',
        providerName TEXT,
        platformAccountLabel TEXT,
        amount INTEGER NOT NULL,
        currency TEXT NOT NULL DEFAULT 'YER',
        status TEXT NOT NULL DEFAULT 'WAITING_DEPOSIT',
        claimRef TEXT,
        confirmCode TEXT,
        codeExpiresAt TEXT,
        orderId INTEGER,
        orderCode TEXT,
        storeId INTEGER,
        createdAt TEXT NOT NULL
      )''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_dpi_user ON direct_pay_intents(userId, status)');

    // الدفع عن الآخرين
    await db.execute('''
      CREATE TABLE IF NOT EXISTS pfo_allowees (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        ownerUserId INTEGER NOT NULL,
        allowedUserId INTEGER NOT NULL,
        capPerRequest INTEGER NOT NULL DEFAULT 0,
        capDaily INTEGER NOT NULL DEFAULT 0,
        createdAt TEXT NOT NULL,
        UNIQUE(ownerUserId, allowedUserId)
      )''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS pfo_requests (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        requestNumber TEXT UNIQUE NOT NULL,
        requesterUserId INTEGER NOT NULL,
        ownerUserId INTEGER NOT NULL,
        amount INTEGER NOT NULL,
        currency TEXT NOT NULL DEFAULT 'YER',
        purpose TEXT,
        status TEXT NOT NULL DEFAULT 'PENDING',
        decidedAt TEXT,
        paidAt TEXT,
        paidOrderId INTEGER,
        createdAt TEXT NOT NULL
      )''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_pfo_owner ON pfo_requests(ownerUserId, status)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_pfo_requester ON pfo_requests(requesterUserId, status)');

    // الدردشة المحفوظة
    await db.execute('''
      CREATE TABLE IF NOT EXISTS chat_messages (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        threadKey TEXT NOT NULL,
        fromUserId INTEGER NOT NULL,
        toUserId INTEGER,
        storeId INTEGER,
        body TEXT NOT NULL,
        createdAt TEXT NOT NULL,
        expiresAt TEXT NOT NULL,
        kind TEXT NOT NULL DEFAULT 'text',
        attachment TEXT,
        audioMs INTEGER,
        senderRole TEXT,
        senderName TEXT,
        readAt TEXT
      )''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_chat_thread ON chat_messages(threadKey, createdAt)');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS delivery_offices (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        city TEXT NOT NULL DEFAULT 'صنعاء',
        phone TEXT NOT NULL DEFAULT '',
        fee INTEGER NOT NULL DEFAULT 100000,
        estimatedTime TEXT NOT NULL DEFAULT '30-45 دقيقة',
        rating REAL NOT NULL DEFAULT 4.8,
        isActive INTEGER NOT NULL DEFAULT 1,
        createdAt TEXT NOT NULL
      )''');

    // v16.31 (طلب العميل): مناطق توصيل المتجر — توصيل مجاني/مدفوع لكل منطقة
    // برسومها وحدّ الطلب الذي يجعل التوصيل مجانياً والوقت التقريبي بالدقائق
    await db.execute('''
      CREATE TABLE IF NOT EXISTS delivery_zones (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        storeId INTEGER NOT NULL,
        name TEXT NOT NULL,
        fee INTEGER NOT NULL DEFAULT 0,
        minFree INTEGER NOT NULL DEFAULT 0,
        etaMinutes INTEGER NOT NULL DEFAULT 30,
        isActive INTEGER NOT NULL DEFAULT 1,
        createdAt TEXT NOT NULL
      )''');

    // v16.18: المفضلة — منتجات ومحلات — لكل مستخدم من القاعدة لا إعدادات الجهاز
    try {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS favorites (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          userId INTEGER NOT NULL,
          kind TEXT NOT NULL,
          refId INTEGER NOT NULL,
          createdAt TEXT NOT NULL,
          UNIQUE(userId, kind, refId)
        )''');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_favorites_user ON favorites(userId, kind)');
    } catch (_) {}

    // إعدادات النظام المالي (الاحتفاظ بالدردشة وسقف الدفع عن الآخرين)
    try {
      final finSettings = <String, String>{
        'chat.retentionDays': '7',
        'chat.maxMessages': '200',
        'payforothers.capDefault': '500000',
      };
      for (final e in finSettings.entries) {
        final sRows = await db.query('settings', where: 'key = ?', whereArgs: [e.key]);
        if (sRows.isEmpty) {
          await db.insert('settings', {'key': e.key, 'value': e.value});
        }
      }
    } catch (_) {}

    // ============================================================
    // v16.23 (إصلاح جوهري — «الكميات تظهر ٠/نفد»): تزامن إجمالي مخزون
    // منتجات التشكيلات. كان تعديل كمية التشكيلة (شاشة ٢) يحدّث
    // product_variants.stockSteps فقط ويترك products.stock صفراً للأبد،
    // فتعرض شاشة (٣) التسعير «الكمية: 0» ويعرض السوق للزبون «نفد»
    // ويفشل الدفع بـ«نفد مخزون المنتج» رغم مخزون التشكيلات الحقيقي.
    // الهجرة تعيد حساب stock = SUM(التشكيلات النشطة) لكل منتج له تشكيلات
    // نشطة — تُصلح بيانات الأجهزة القائمة (قمصان العميل المخزنة) وتصبح
    // لا-عملية (idempotent) بعدها. المنتجات بلا تشكيلات أو بلا تتبع كمية
    // (ON_DEMAND/TIME) لا تُلمس إطلاقاً.
    // ============================================================
    try {
      await db.execute('''
        UPDATE products SET stock = (
          SELECT COALESCE(SUM(pv.stockSteps), 0) FROM product_variants pv
          WHERE pv.productId = products.id AND pv.active = 1
        )
        WHERE stockType IN ('STOCK', 'PREPARED')
          AND EXISTS (
            SELECT 1 FROM product_variants pv2
            WHERE pv2.productId = products.id AND pv2.active = 1
          )
          AND COALESCE(stock, 0) != (
            SELECT COALESCE(SUM(pv3.stockSteps), 0) FROM product_variants pv3
            WHERE pv3.productId = products.id AND pv3.active = 1
          )
      ''');
    } catch (_) {}
  }

  static Future<void> createSchema(Database db) async {
    await db.execute('PRAGMA foreign_keys = ON');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS users (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        username TEXT UNIQUE NOT NULL,
        phone TEXT UNIQUE NOT NULL,
        password TEXT NOT NULL,
        name TEXT NOT NULL,
        role TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'ACTIVE',
        kyc TEXT NOT NULL DEFAULT 'UNVERIFIED',
        country TEXT NOT NULL DEFAULT 'YE',
        avatar TEXT NOT NULL DEFAULT '👤',
        isFamilyRestricted INTEGER NOT NULL DEFAULT 0,
        familyHeadId INTEGER,
        displayName TEXT,
        provisional INTEGER NOT NULL DEFAULT 0,
        alias TEXT,
        aliasEnabled INTEGER NOT NULL DEFAULT 0,
        phoneVerified INTEGER NOT NULL DEFAULT 1,
        createdAt TEXT NOT NULL
      )''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS pockets (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        userId INTEGER NOT NULL,
        number INTEGER NOT NULL,
        currency TEXT,
        balance INTEGER NOT NULL DEFAULT 0,
        UNIQUE(userId, number)
      )''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS metal_vault (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        userId INTEGER NOT NULL,
        metal TEXT NOT NULL,
        milliGrams INTEGER NOT NULL DEFAULT 0,
        UNIQUE(userId, metal)
      )''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS metal_locks (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        userId INTEGER NOT NULL,
        metal TEXT NOT NULL,
        lastBuyAt TEXT,
        UNIQUE(userId, metal)
      )''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS journal_entries (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        code TEXT UNIQUE NOT NULL,
        opType TEXT NOT NULL,
        note TEXT NOT NULL DEFAULT '',
        currency TEXT NOT NULL DEFAULT 'YER',
        amount INTEGER NOT NULL DEFAULT 0,
        actorId INTEGER,
        refType TEXT,
        refId INTEGER,
        createdAt TEXT NOT NULL
      )''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS journal_lines (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        entryId INTEGER NOT NULL,
        accountCode TEXT NOT NULL,
        side TEXT NOT NULL,
        amount INTEGER NOT NULL,
        currency TEXT NOT NULL
      )''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_lines_entry ON journal_lines(entryId)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_entries_actor ON journal_entries(actorId)');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS idempotency_keys (
        key TEXT PRIMARY KEY,
        opType TEXT NOT NULL,
        userId INTEGER NOT NULL,
        resultNote TEXT,
        createdAt TEXT NOT NULL
      )''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS stores (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        ownerId INTEGER NOT NULL,
        name TEXT NOT NULL,
        category TEXT NOT NULL DEFAULT '',
        emoji TEXT NOT NULL DEFAULT '🏪',
        type TEXT NOT NULL DEFAULT 'HQ',
        parentId INTEGER,
        status TEXT NOT NULL DEFAULT 'ACTIVE',
        isOpen INTEGER NOT NULL DEFAULT 1,
        minFreeDelivery INTEGER NOT NULL DEFAULT 0,
        rating REAL NOT NULL DEFAULT 4.5,
        balance INTEGER NOT NULL DEFAULT 0,
        phone TEXT NOT NULL DEFAULT '',
        backgroundImage TEXT NOT NULL DEFAULT '',
        hoursJson TEXT NOT NULL DEFAULT '',
        -- v16.21 (إصلاح جوهري): مدينة المتجر — كانت مفقودة من المخطط فكان
        -- استعلام الإعلانات liveAds (s.city) يفشل بصمت فلا تظهر الإعلانات المدفوعة
        city TEXT NOT NULL DEFAULT 'صنعاء',
        currency TEXT NOT NULL DEFAULT 'YER',
        remoteId TEXT,
        lat REAL,
        lng REAL,
        deliveryRadiusKm INTEGER NOT NULL DEFAULT 0,
        supportsMerchantDelivery INTEGER NOT NULL DEFAULT 1,
        supportsPlatformDelivery INTEGER NOT NULL DEFAULT 1,
        createdAt TEXT NOT NULL
      )''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS merchant_roles (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        storeId INTEGER NOT NULL,
        userId INTEGER NOT NULL,
        roleType TEXT NOT NULL,
        canViewSales INTEGER NOT NULL DEFAULT 1,
        canWalletTransfer INTEGER NOT NULL DEFAULT 0,
        canWalletWithdraw INTEGER NOT NULL DEFAULT 0,
        canSettlement INTEGER NOT NULL DEFAULT 0,
        canReplyChat INTEGER NOT NULL DEFAULT 0,
        UNIQUE(storeId, userId)
      )''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS store_sections (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        storeId INTEGER NOT NULL,
        name TEXT NOT NULL,
        emoji TEXT NOT NULL DEFAULT '📦',
        sortIndex INTEGER NOT NULL DEFAULT 0,
        active INTEGER NOT NULL DEFAULT 1,
        kind TEXT NOT NULL DEFAULT 'GENERIC',
        createdAt TEXT NOT NULL
      )''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_store_sections_store ON store_sections(storeId)');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS products (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        remoteId TEXT,
        storeId INTEGER NOT NULL,
        sectionId INTEGER,
        categoryId INTEGER,
        name TEXT NOT NULL,
        sizeName TEXT NOT NULL DEFAULT '',
        desc TEXT NOT NULL DEFAULT '',
        category TEXT NOT NULL DEFAULT '',
        productType TEXT NOT NULL DEFAULT 'READY',
        price INTEGER NOT NULL DEFAULT 0,
        wholesalePrice INTEGER NOT NULL DEFAULT 0,
        wholesaleMinQty INTEGER NOT NULL DEFAULT 6,
        bulkPrice INTEGER NOT NULL DEFAULT 0,
        bulkMinQty INTEGER NOT NULL DEFAULT 24,
        stock INTEGER NOT NULL DEFAULT 0,
        unit TEXT NOT NULL DEFAULT 'قطعة',
        unitStep REAL NOT NULL DEFAULT 1,
        pricingType TEXT NOT NULL DEFAULT 'FIXED',
        optionsJson TEXT NOT NULL DEFAULT '',
        unitPrice INTEGER NOT NULL DEFAULT 0,
        stockType TEXT NOT NULL DEFAULT 'STOCK',
        availableTimesJson TEXT NOT NULL DEFAULT '',
        isSpecialPrice INTEGER NOT NULL DEFAULT 0,
        imagesJson TEXT NOT NULL DEFAULT '',
        image TEXT NOT NULL DEFAULT '',
        variants TEXT NOT NULL DEFAULT '',
        variantsJson TEXT NOT NULL DEFAULT '',
        attributesJson TEXT NOT NULL DEFAULT '',
        spin360 INTEGER NOT NULL DEFAULT 0,
        unitPackQty INTEGER NOT NULL DEFAULT 1,
        barcode TEXT NOT NULL DEFAULT '',
        minStockAlert INTEGER NOT NULL DEFAULT 5,
        supplierId INTEGER,
        supplierName TEXT NOT NULL DEFAULT '',
        costPrice INTEGER NOT NULL DEFAULT 0,
        reorderLevel INTEGER NOT NULL DEFAULT 10,
        minOrderSteps INTEGER NOT NULL DEFAULT 0,
        emoji TEXT NOT NULL DEFAULT '📦',
        active INTEGER NOT NULL DEFAULT 1
      )''');
    // v16.11 فئات المنتجات — كيان مستقل عن القسم (تقسيم دقيق لمنتجات القسم)
    await db.execute('''
      CREATE TABLE IF NOT EXISTS product_categories (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        storeId INTEGER NOT NULL,
        sectionId INTEGER,
        name TEXT NOT NULL,
        emoji TEXT NOT NULL DEFAULT '🏷️',
        sortIndex INTEGER NOT NULL DEFAULT 0,
        active INTEGER NOT NULL DEFAULT 1,
        parentCategoryId INTEGER,
        createdAt TEXT NOT NULL
      )''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_product_categories_store ON product_categories(storeId)');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS cart_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        userId INTEGER NOT NULL,
        productId INTEGER NOT NULL,
        qty INTEGER NOT NULL DEFAULT 1,
        note TEXT NOT NULL DEFAULT '',
        variantId INTEGER NOT NULL DEFAULT 0,
        unitPrice INTEGER,
        stockUnits REAL,
        optionsJson TEXT NOT NULL DEFAULT ''
      )''');
    await db.execute('CREATE UNIQUE INDEX IF NOT EXISTS idx_cart_user_product_variant_opt ON cart_items(userId, productId, variantId, optionsJson)');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS orders (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        code TEXT UNIQUE NOT NULL,
        customerId INTEGER NOT NULL,
        storeId INTEGER NOT NULL,
        merchantId INTEGER NOT NULL,
        riderId INTEGER,
        total INTEGER NOT NULL DEFAULT 0,
        deliveryFee INTEGER NOT NULL DEFAULT 0,
        commission INTEGER NOT NULL DEFAULT 0,
        paymentMethod TEXT NOT NULL DEFAULT 'WALLET',
        status TEXT NOT NULL DEFAULT 'PENDING',
        stage TEXT NOT NULL DEFAULT 'PENDING',
        deliveryPin TEXT NOT NULL DEFAULT '',
        deliveryLat REAL,
        deliveryLng REAL,
        driverLat REAL,
        driverLng REAL,
        driverLocationAt TEXT,
        clientRating REAL,
        clientReview TEXT,
        pickedUpAt TEXT,
        orderType TEXT NOT NULL DEFAULT 'DELIVERY',
        tableNumber INTEGER,
        address TEXT NOT NULL DEFAULT '',
        note TEXT NOT NULL DEFAULT '',
        deliveryMode TEXT NOT NULL DEFAULT 'PLATFORM_DELIVERY',
        deliveryOfficeId INTEGER,
        createdAt TEXT NOT NULL,
        updatedAt TEXT NOT NULL
      )''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_orders_customer ON orders(customerId)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_orders_merchant ON orders(merchantId)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_orders_status ON orders(status)');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS order_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        orderId INTEGER NOT NULL,
        productId INTEGER NOT NULL,
        name TEXT NOT NULL,
        price INTEGER NOT NULL,
        qty INTEGER NOT NULL,
        serverLineTotal INTEGER,
        note TEXT NOT NULL DEFAULT '',
        variantId INTEGER
      )''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS bill_providers (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        category TEXT NOT NULL,
        emoji TEXT NOT NULL DEFAULT '🧾',
        countryCode TEXT NOT NULL DEFAULT 'YE',
        currency TEXT NOT NULL DEFAULT 'YER'
      )''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS bill_favorites (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        userId INTEGER NOT NULL,
        providerId INTEGER NOT NULL,
        accountNumber TEXT NOT NULL,
        label TEXT,
        createdAt TEXT NOT NULL,
        UNIQUE(userId, providerId, accountNumber)
      )''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS bills (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        userId INTEGER NOT NULL,
        providerId INTEGER NOT NULL,
        accountNo TEXT NOT NULL,
        amount INTEGER NOT NULL,
        createdAt TEXT NOT NULL
      )''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS family_groups (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        headUserId INTEGER NOT NULL,
        name TEXT NOT NULL,
        createdAt TEXT NOT NULL
      )''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS family_members (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        groupId INTEGER NOT NULL,
        userId INTEGER NOT NULL,
        relationship TEXT,
        UNIQUE(groupId, userId)
      )''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS rewards (
        userId INTEGER PRIMARY KEY,
        points INTEGER NOT NULL DEFAULT 0
      )''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS reward_logs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        userId INTEGER NOT NULL,
        kind TEXT NOT NULL,
        points INTEGER NOT NULL,
        note TEXT NOT NULL DEFAULT '',
        createdAt TEXT NOT NULL
      )''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS cashier_sales (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        code TEXT UNIQUE NOT NULL,
        cashierId INTEGER NOT NULL,
        storeId INTEGER NOT NULL,
        customerId INTEGER,
        amount INTEGER NOT NULL,
        fee INTEGER NOT NULL DEFAULT 0,
        saleType TEXT NOT NULL,
        authCodeId INTEGER,
        -- v16.19 (تدقيق): الجزء النقدي من البيع المجزأ — يُحسب في توقع نقد الدرج
        -- عند إغلاق الوردية (كان يُهمل فيُظهر عجزاً وهمياً)
        cashPart INTEGER NOT NULL DEFAULT 0,
        createdAt TEXT NOT NULL
      )''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS pos_auth_codes (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        userId INTEGER NOT NULL,
        code TEXT NOT NULL,
        amount INTEGER NOT NULL,
        expiresAt TEXT NOT NULL,
        usedAt TEXT,
        createdAt TEXT NOT NULL
      )''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS refund_consents (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        merchantId INTEGER NOT NULL,
        userId INTEGER NOT NULL,
        amount INTEGER NOT NULL,
        note TEXT NOT NULL DEFAULT '',
        status TEXT NOT NULL DEFAULT 'PENDING',
        createdAt TEXT NOT NULL,
        resolvedAt TEXT
      )''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS sanctions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        phone TEXT NOT NULL,
        reason TEXT NOT NULL DEFAULT '',
        active INTEGER NOT NULL DEFAULT 1,
        createdBy INTEGER,
        createdAt TEXT NOT NULL
      )''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS notifications (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        userId INTEGER NOT NULL,
        title TEXT NOT NULL,
        body TEXT NOT NULL,
        type TEXT NOT NULL DEFAULT 'system',
        read INTEGER NOT NULL DEFAULT 0,
        createdAt TEXT NOT NULL
      )''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_notif_user ON notifications(userId)');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS remote_orders (
        remoteId TEXT PRIMARY KEY,
        localOrderId INTEGER NOT NULL,
        storeId TEXT NOT NULL,
        status TEXT NOT NULL,
        updatedAt TEXT NOT NULL
      )''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS remote_driver_queue (
        userId INTEGER NOT NULL,
        remoteOrderId TEXT NOT NULL,
        PRIMARY KEY (userId, remoteOrderId)
      )''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS deposit_intents (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        userId INTEGER NOT NULL,
        pocketId INTEGER NOT NULL,
        amount INTEGER NOT NULL,
        method TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'CONFIRMED',
        createdAt TEXT NOT NULL,
        confirmedAt TEXT
      )''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS supply_requests (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        branchStoreId INTEGER NOT NULL,
        hqStoreId INTEGER NOT NULL,
        amount INTEGER NOT NULL,
        currency TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'PENDING_APPROVAL',
        createdAt TEXT NOT NULL,
        resolvedAt TEXT
      )''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS settings (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS seq (
        key TEXT PRIMARY KEY,
        value INTEGER NOT NULL DEFAULT 0
      )''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS bank_trust (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        currency TEXT NOT NULL,
        balance INTEGER NOT NULL DEFAULT 0
      )''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS join_requests (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        submittedByUserId INTEGER,
        applicantName TEXT NOT NULL,
        phone TEXT NOT NULL,
        username TEXT NOT NULL,
        passwordHash TEXT NOT NULL,
        bizName TEXT NOT NULL,
        topCategory TEXT NOT NULL,
        activityType TEXT NOT NULL,
        city TEXT NOT NULL,
        street TEXT NOT NULL DEFAULT '',
        status TEXT NOT NULL DEFAULT 'PENDING',
        reviewNote TEXT,
        createdUserId INTEGER,
        createdStoreId INTEGER,
        createdAt TEXT NOT NULL,
        resolvedAt TEXT
      )''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_join_status ON join_requests(status)');
    // الغرف — تسجيل مزودي الخدمة الذاتي (شبكات واي فاي + شركات توصيل) — REQ العميل 29/11
    await db.execute('''
      CREATE TABLE IF NOT EXISTS provider_registrations (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        kind TEXT NOT NULL, -- WIFI_NETWORK / DELIVERY_COMPANY
        submittedByUserId INTEGER,
        companyName TEXT NOT NULL,
        contactName TEXT NOT NULL,
        phone TEXT NOT NULL,
        city TEXT NOT NULL,
        area TEXT,
        details TEXT,
        licenseImageRef TEXT,
        status TEXT NOT NULL DEFAULT 'PENDING',
        reviewNote TEXT,
        serverId TEXT,
        createdAt TEXT NOT NULL,
        resolvedAt TEXT
      )''');
    await db.execute("CREATE INDEX IF NOT EXISTS idx_provreg_status ON provider_registrations(status, kind)");
    await db.execute('''
      CREATE TABLE IF NOT EXISTS pos_shifts (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        cashierId INTEGER NOT NULL,
        storeId INTEGER NOT NULL,
        openingFloat INTEGER NOT NULL DEFAULT 0,
        closingCash INTEGER,
        expectedCash INTEGER,
        status TEXT NOT NULL DEFAULT 'OPEN',
        notes TEXT,
        openedAt TEXT NOT NULL,
        closedAt TEXT
      )''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS pos_held_orders (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        cashierId INTEGER NOT NULL,
        storeId INTEGER NOT NULL,
        customerPhone TEXT,
        label TEXT NOT NULL,
        total INTEGER NOT NULL DEFAULT 0,
        itemsJson TEXT NOT NULL,
        createdAt TEXT NOT NULL
      )''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS coupons (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        code TEXT UNIQUE NOT NULL,
        storeId INTEGER,
        discountPercent INTEGER NOT NULL DEFAULT 10,
        maxDiscount INTEGER NOT NULL DEFAULT 500000,
        minOrder INTEGER NOT NULL DEFAULT 0,
        active INTEGER NOT NULL DEFAULT 1,
        usedCount INTEGER NOT NULL DEFAULT 0,
        title TEXT NOT NULL DEFAULT '',
        discountAmount INTEGER NOT NULL DEFAULT 0,
        maxUses INTEGER NOT NULL DEFAULT 0,
        perUserLimit INTEGER NOT NULL DEFAULT 0,
        boundUserId INTEGER,
        expiresAt TEXT,
        createdAt TEXT NOT NULL
      )''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS coupon_redemptions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        couponId INTEGER NOT NULL,
        userId INTEGER NOT NULL,
        orderId INTEGER,
        createdAt TEXT NOT NULL
      )''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS ad_campaigns (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        storeId INTEGER NOT NULL,
        title TEXT NOT NULL,
        body TEXT NOT NULL DEFAULT '',
        mediaPath TEXT,
        mediaKind TEXT NOT NULL DEFAULT 'image',
        linkKind TEXT NOT NULL DEFAULT 'STORE',
        linkRef TEXT,
        scopeType TEXT NOT NULL DEFAULT 'CITY',
        scopeName TEXT NOT NULL DEFAULT '',
        radiusKm REAL,
        durationDays INTEGER NOT NULL DEFAULT 1,
        costPoints INTEGER NOT NULL DEFAULT 0,
        viewsCount INTEGER NOT NULL DEFAULT 0,
        clicksCount INTEGER NOT NULL DEFAULT 0,
        storeVisitsCount INTEGER NOT NULL DEFAULT 0,
        startsAt TEXT NOT NULL,
        endsAt TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'ACTIVE',
        createdAt TEXT NOT NULL
      )''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS points_wallets (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        ownerId INTEGER NOT NULL,
        storeId INTEGER NOT NULL,
        balancePoints INTEGER NOT NULL DEFAULT 0,
        totalBought INTEGER NOT NULL DEFAULT 0,
        totalSpent INTEGER NOT NULL DEFAULT 0,
        updatedAt TEXT NOT NULL,
        createdAt TEXT NOT NULL,
        UNIQUE(ownerId, storeId)
      )''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS points_logs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        ownerId INTEGER NOT NULL,
        storeId INTEGER NOT NULL,
        delta INTEGER NOT NULL,
        kind TEXT NOT NULL,
        refId INTEGER,
        note TEXT,
        createdAt TEXT NOT NULL
      )''');
    // قسيمة بالاستخدام الجزئي + عرض بحد كمية — الأعمدة في جداولها الأصلية

    await db.execute('''
      CREATE TABLE IF NOT EXISTS audit_logs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        actorId INTEGER,
        action TEXT NOT NULL,
        details TEXT NOT NULL,
        createdAt TEXT NOT NULL
      )''');

    // جداول الأنظمة المتقدمة
    await db.execute('''
      CREATE TABLE IF NOT EXISTS escrow_links (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        code TEXT UNIQUE NOT NULL,
        creatorUserId INTEGER NOT NULL,
        buyerUserId INTEGER,
        amount INTEGER NOT NULL,
        currency TEXT NOT NULL DEFAULT 'YER',
        title TEXT NOT NULL,
        desc TEXT NOT NULL DEFAULT '',
        status TEXT NOT NULL DEFAULT 'ACTIVE',
        createdAt TEXT NOT NULL,
        completedAt TEXT,
        expireAt TEXT,
        reversedAt TEXT
      )''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS split_bills (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        code TEXT UNIQUE NOT NULL,
        orderId INTEGER,
        creatorUserId INTEGER NOT NULL,
        totalAmount INTEGER NOT NULL,
        currency TEXT NOT NULL DEFAULT 'YER',
        title TEXT NOT NULL DEFAULT 'تقسيم فاتورة',
        status TEXT NOT NULL DEFAULT 'PENDING',
        createdAt TEXT NOT NULL
      )''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS split_bill_participants (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        splitBillId INTEGER NOT NULL,
        phone TEXT NOT NULL,
        name TEXT NOT NULL DEFAULT '',
        amount INTEGER NOT NULL,
        status TEXT NOT NULL DEFAULT 'PENDING',
        paidAt TEXT
      )''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS recurring_payments (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        userId INTEGER NOT NULL,
        recipientPhone TEXT NOT NULL,
        amount INTEGER NOT NULL,
        currency TEXT NOT NULL DEFAULT 'YER',
        title TEXT NOT NULL,
        frequency TEXT NOT NULL DEFAULT 'MONTHLY',
        nextRunAt TEXT NOT NULL,
        active INTEGER NOT NULL DEFAULT 1,
        createdAt TEXT NOT NULL
      )''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS saved_addresses (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        userId INTEGER NOT NULL,
        label TEXT NOT NULL,
        emoji TEXT NOT NULL DEFAULT '🏠',
        city TEXT NOT NULL DEFAULT 'صنعاء',
        street TEXT NOT NULL,
        details TEXT NOT NULL DEFAULT '',
        isDefault INTEGER NOT NULL DEFAULT 0
      )''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS driver_settlements (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        driverId INTEGER NOT NULL,
        storeId INTEGER NOT NULL,
        cashAmount INTEGER NOT NULL,
        orderCount INTEGER NOT NULL DEFAULT 1,
        status TEXT NOT NULL DEFAULT 'CONFIRMED',
        settledAt TEXT NOT NULL
      )''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS disputes (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        orderId INTEGER,
        complainantUserId INTEGER NOT NULL,
        respondentUserId INTEGER,
        reason TEXT NOT NULL,
        amount INTEGER NOT NULL DEFAULT 0,
        status TEXT NOT NULL DEFAULT 'OPEN',
        resolution TEXT,
        createdAt TEXT NOT NULL,
        resolvedAt TEXT
      )''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS store_payout_requests (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        storeId INTEGER NOT NULL,
        merchantUserId INTEGER NOT NULL,
        amount INTEGER NOT NULL,
        currency TEXT NOT NULL DEFAULT 'YER',
        bankName TEXT NOT NULL,
        accountIban TEXT NOT NULL,
        payoutMethod TEXT NOT NULL DEFAULT 'BANK',
        status TEXT NOT NULL DEFAULT 'PENDING',
        createdAt TEXT NOT NULL,
        resolvedAt TEXT
      )''');

    // v16.14 جداول محرك المنتجات متعدد الأنشطة — تُبنى أيضاً في التثبيت الجديد
    // (والترقية في _migrateSafe تغطي القواعد القديمة)
    await db.execute('''
      CREATE TABLE IF NOT EXISTS system_settings (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL DEFAULT ''
      )''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS product_variants (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        remoteId TEXT,
        productId INTEGER NOT NULL,
        storeId INTEGER NOT NULL,
        optionsJson TEXT NOT NULL DEFAULT '',
        label TEXT NOT NULL DEFAULT '',
        price INTEGER,
        priceDelta INTEGER NOT NULL DEFAULT 0,
        stockSteps INTEGER NOT NULL DEFAULT 0,
        barcode TEXT NOT NULL DEFAULT '',
        image TEXT NOT NULL DEFAULT '',
        active INTEGER NOT NULL DEFAULT 1,
        createdAt TEXT NOT NULL,
        UNIQUE(productId, optionsJson)
      )''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_product_variants_product ON product_variants(productId)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_product_variants_barcode ON product_variants(barcode)');
    // v16.13 جداول التقييمات والبلاغات — أيضاً في التثبيت الجديد
    await db.execute('''
      CREATE TABLE IF NOT EXISTS store_reviews (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        storeId INTEGER NOT NULL,
        userId INTEGER NOT NULL,
        userName TEXT NOT NULL DEFAULT '',
        rating INTEGER NOT NULL DEFAULT 5,
        comment TEXT NOT NULL DEFAULT '',
        createdAt TEXT NOT NULL
      )''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_store_reviews_store ON store_reviews(storeId)');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS store_reports (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        storeId INTEGER NOT NULL,
        userId INTEGER NOT NULL,
        reason TEXT NOT NULL DEFAULT '',
        note TEXT NOT NULL DEFAULT '',
        status TEXT NOT NULL DEFAULT 'OPEN',
        createdAt TEXT NOT NULL
      )''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_store_reports_store ON store_reports(storeId)');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS referral_packs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        userId INTEGER NOT NULL,
        targetCount INTEGER NOT NULL,
        rewardPoints INTEGER NOT NULL,
        currentCount INTEGER NOT NULL DEFAULT 0,
        status TEXT NOT NULL DEFAULT 'IN_PROGRESS',
        createdAt TEXT NOT NULL,
        completedAt TEXT
      )''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS referral_records (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        referrerId INTEGER NOT NULL,
        referredUserId INTEGER NOT NULL,
        packId INTEGER,
        createdAt TEXT NOT NULL,
        UNIQUE(referrerId, referredUserId)
      )''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS inquiries (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        storeId INTEGER NOT NULL,
        userId INTEGER NOT NULL,
        message TEXT NOT NULL,
        reply TEXT,
        status TEXT NOT NULL DEFAULT 'OPEN',
        repliedByUserId INTEGER,
        createdAt TEXT NOT NULL,
        repliedAt TEXT
      )''');

    // أعمدة إضافية للطلبات والمنتجات
    try {
      await db.execute("ALTER TABLE orders ADD COLUMN tableNumber TEXT");
    } catch (_) {}
    try {
      await db.execute("ALTER TABLE orders ADD COLUMN orderType TEXT DEFAULT 'DELIVERY'");
    } catch (_) {}
    try {
      await db.execute("ALTER TABLE orders ADD COLUMN vehicleType TEXT DEFAULT 'MOTO'");
    } catch (_) {}
    try {
      await db.execute("ALTER TABLE products ADD COLUMN expiryDate TEXT");
    } catch (_) {}
    try {
      await db.execute("ALTER TABLE products ADD COLUMN batchNo TEXT");
    } catch (_) {}
    try {
      await db.execute("ALTER TABLE products ADD COLUMN category TEXT DEFAULT ''");
    } catch (_) {}
    try {
      await db.execute("ALTER TABLE products ADD COLUMN barcode TEXT DEFAULT ''");
    } catch (_) {}
    try {
      await db.execute("ALTER TABLE products ADD COLUMN wholesalePrice INTEGER DEFAULT 0");
    } catch (_) {}
    try {
      await db.execute("ALTER TABLE products ADD COLUMN unit TEXT DEFAULT 'قطعة'");
    } catch (_) {}
    try {
      await db.execute("ALTER TABLE products ADD COLUMN minStockAlert INTEGER DEFAULT 5");
    } catch (_) {}
    try {
      await db.execute("ALTER TABLE products ADD COLUMN wholesaleMinQty INTEGER DEFAULT 6");
    } catch (_) {}
    try {
      await db.execute("ALTER TABLE products ADD COLUMN bulkPrice INTEGER DEFAULT 0");
    } catch (_) {}
    try {
      await db.execute("ALTER TABLE products ADD COLUMN bulkMinQty INTEGER DEFAULT 24");
    } catch (_) {}
    try {
      await db.execute("ALTER TABLE products ADD COLUMN unitPackQty INTEGER DEFAULT 1");
    } catch (_) {}
    try {
      await db.execute("ALTER TABLE products ADD COLUMN supplierId INTEGER");
    } catch (_) {}
    try {
      await db.execute("ALTER TABLE products ADD COLUMN supplierName TEXT DEFAULT ''");
    } catch (_) {}
    try {
      await db.execute("ALTER TABLE products ADD COLUMN costPrice INTEGER DEFAULT 0");
    } catch (_) {}
    try {
      await db.execute("ALTER TABLE products ADD COLUMN reorderLevel INTEGER DEFAULT 10");
    } catch (_) {}
    try {
      // v16.16 أقل كمية للطلب (بالخطوات) — 0 = بلا قيد، لا يؤثر على المنتجات الموجودة
      await db.execute("ALTER TABLE products ADD COLUMN minOrderSteps INTEGER DEFAULT 0");
    } catch (_) {}
    try {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS merchant_offers (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          storeId INTEGER NOT NULL,
          title TEXT NOT NULL,
          desc TEXT NOT NULL DEFAULT '',
          productId INTEGER,
          discountPercent INTEGER NOT NULL DEFAULT 0,
          offerPrice INTEGER,
          badgeText TEXT NOT NULL DEFAULT 'عرض خاص 🔥',
          active INTEGER NOT NULL DEFAULT 1,
          startsAt TEXT NOT NULL,
          expiresAt TEXT NOT NULL,
          createdAt TEXT NOT NULL
        )''');
    } catch (_) {}
    try {
      await db.execute("ALTER TABLE coupons ADD COLUMN title TEXT NOT NULL DEFAULT ''");
    } catch (_) {}
    try {
      await db.execute("ALTER TABLE coupons ADD COLUMN discountAmount INTEGER NOT NULL DEFAULT 0");
    } catch (_) {}
    // ============================================================
    // v16.20 — الأنظمة الأربعة (مرآة الخادم 395c58f):
    // كود الخصم بالصلاحية والحدود + قسيمة بالاستخدام الجزئي +
    // عرض بحد كمية + إعلانات بالنقاط.
    // ============================================================
    // A) كود الخصم: صلاحية/حد استخدام كلي/حد لكل زبون/كود شخصي من الدردشة
    try { await db.execute("ALTER TABLE coupons ADD COLUMN maxUses INTEGER NOT NULL DEFAULT 0"); } catch (_) {}
    try { await db.execute("ALTER TABLE coupons ADD COLUMN perUserLimit INTEGER NOT NULL DEFAULT 0"); } catch (_) {}
    try { await db.execute("ALTER TABLE coupons ADD COLUMN boundUserId INTEGER"); } catch (_) {}
    try { await db.execute("ALTER TABLE coupons ADD COLUMN expiresAt TEXT"); } catch (_) {}
    try {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS coupon_redemptions (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          couponId INTEGER NOT NULL,
          userId INTEGER NOT NULL,
          orderId INTEGER,
          createdAt TEXT NOT NULL
        )''');
    } catch (_) {}
    // B) القسائم: الاستخدام الجزئي — المبلغ المستخدم يُخصم والباقي يبقى
    // في رصيد الزبون (حالة PARTIAL بين الاستخدام الكامل والصفر)
    try { await db.execute("ALTER TABLE vouchers ADD COLUMN usedAmount INTEGER NOT NULL DEFAULT 0"); } catch (_) {}
    // C) العروض: حد الكمية — نفاد الكمية يوقف العرض ويرجع السعر الأصلي
    try { await db.execute("ALTER TABLE merchant_offers ADD COLUMN quantityLimit INTEGER"); } catch (_) {}
    try { await db.execute("ALTER TABLE merchant_offers ADD COLUMN soldCount INTEGER NOT NULL DEFAULT 0"); } catch (_) {}
    // D) الإعلانات بالنقاط: النطاق × المدة = التكلفة، لا استرداد نقدي
    try {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS ad_campaigns (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          storeId INTEGER NOT NULL,
          title TEXT NOT NULL,
          body TEXT NOT NULL DEFAULT '',
          mediaPath TEXT,
          mediaKind TEXT NOT NULL DEFAULT 'image',
          linkKind TEXT NOT NULL DEFAULT 'STORE',
          linkRef TEXT,
          scopeType TEXT NOT NULL DEFAULT 'CITY',
          scopeName TEXT NOT NULL DEFAULT '',
          radiusKm REAL,
          durationDays INTEGER NOT NULL DEFAULT 1,
          costPoints INTEGER NOT NULL DEFAULT 0,
          startsAt TEXT NOT NULL,
          endsAt TEXT NOT NULL,
          status TEXT NOT NULL DEFAULT 'ACTIVE',
          createdAt TEXT NOT NULL
        )''');
    } catch (_) {}
    try {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS points_wallets (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          ownerId INTEGER NOT NULL,
          storeId INTEGER NOT NULL,
          balancePoints INTEGER NOT NULL DEFAULT 0,
          totalBought INTEGER NOT NULL DEFAULT 0,
          totalSpent INTEGER NOT NULL DEFAULT 0,
          updatedAt TEXT NOT NULL,
          createdAt TEXT NOT NULL,
          UNIQUE(ownerId, storeId)
        )''');
    } catch (_) {}
    try {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS points_logs (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          ownerId INTEGER NOT NULL,
          storeId INTEGER NOT NULL,
          delta INTEGER NOT NULL,
          kind TEXT NOT NULL,
          refId INTEGER,
          note TEXT,
          createdAt TEXT NOT NULL
        )''');
    } catch (_) {}
    try {
      await db.execute("CREATE INDEX IF NOT EXISTS idx_ad_store_status ON ad_campaigns(storeId, status)");
    } catch (_) {}
    try {
      await db.execute("CREATE INDEX IF NOT EXISTS idx_coupon_redemptions ON coupon_redemptions(couponId, userId)");
    } catch (_) {}
    try {
      await db.execute("ALTER TABLE order_items ADD COLUMN notes TEXT DEFAULT ''");
    } catch (_) {}
    try {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS product_modifiers (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          storeId INTEGER NOT NULL,
          title TEXT NOT NULL,
          extraPrice INTEGER NOT NULL DEFAULT 0,
          category TEXT NOT NULL DEFAULT 'عام',
          active INTEGER NOT NULL DEFAULT 1,
          createdAt TEXT NOT NULL
        )''');
    } catch (_) {}

    // v16.21 (إصلاح جوهري): عمود مدينة المتجر للقواعد القديمة — كان مفقوداً
    // من المخطط كلياً فكان استعلام إعلانات liveAds (s.city) يرمي استثناءاً
    // يُبتلع صمتاً فلا تظهر الإعلانات المدفوعة للزبائن أبداً
    try { await db.execute("ALTER TABLE stores ADD COLUMN city TEXT NOT NULL DEFAULT 'صنعاء'"); } catch (_) {}
    // v16.47.6 (موجة 2 — P1): علامة متاجر الخادم المُزامَنة — بوابة الكاشير كانت
    // تلتقط متجر البذر المحلي (معرفه الأصغر يتصدر الترتيب) بدل متاجر الدور
    // الحقيقية؛ بهذه العلامة تتصدر المتاجر الخادمية أي اختيار افتراضي.
    try { await db.execute("ALTER TABLE stores ADD COLUMN remoteSynced INTEGER NOT NULL DEFAULT 0"); } catch (_) {}

    // ضمان وجود الجيوب النقدية الثلاثة (YER, SAR, USD) لكل عميل
    try {
      final clients = await db.query('users', where: "role = 'CLIENT'");
      for (final c in clients) {
        final uid = c['id'] as int;
        final phone = (c['phone'] as String?) ?? '';
        // 1. YER
        final p1 = await db.query('pockets', where: 'userId = ? AND number = 1', whereArgs: [uid]);
        if (p1.isEmpty) {
          await db.insert('pockets', {'userId': uid, 'number': 1, 'currency': 'YER', 'balance': 0});
        }
        // 2. SAR
        final p2 = await db.query('pockets', where: 'userId = ? AND number = 2', whereArgs: [uid]);
        if (p2.isEmpty) {
          await db.insert('pockets', {'userId': uid, 'number': 2, 'currency': 'SAR', 'balance': phone == '770000001' ? 5000000 : 0});
        }
        // 3. USD
        final p3 = await db.query('pockets', where: 'userId = ? AND number = 3', whereArgs: [uid]);
        if (p3.isEmpty) {
          await db.insert('pockets', {'userId': uid, 'number': 3, 'currency': 'USD', 'balance': phone == '770000001' ? 1250000 : 0});
        }
      }
    } catch (_) {}

    // جدول المفضلة للفواتير (نمط جيب)
    await db.execute('''
      CREATE TABLE IF NOT EXISTS bill_favorites (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        userId INTEGER NOT NULL,
        providerId INTEGER NOT NULL,
        accountNumber TEXT NOT NULL,
        label TEXT,
        createdAt TEXT NOT NULL,
        UNIQUE(userId, providerId, accountNumber)
      )''');

    // أعمدة إضافية لمزودي الفواتير
    try {
      await db.execute("ALTER TABLE bill_providers ADD COLUMN countryCode TEXT NOT NULL DEFAULT 'YE'");
    } catch (_) {}
    try {
      await db.execute("ALTER TABLE bill_providers ADD COLUMN currency TEXT NOT NULL DEFAULT 'YER'");
    } catch (_) {}

    // تغذية مزودي الفواتير المتكاملين (نمط جيب)
    try {
      final pCount = (await db.rawQuery('SELECT COUNT(*) as c FROM bill_providers')).first['c'] as int? ?? 0;
      if (pCount <= 4) {
        final providers = [
          {'name': 'يمن موبايل 4G/5G', 'category': 'اتصالات', 'emoji': '📱', 'countryCode': 'YE', 'currency': 'YER'},
          {'name': 'سبأفون (SabaFon)', 'category': 'اتصالات', 'emoji': '📞', 'countryCode': 'YE', 'currency': 'YER'},
          {'name': 'يو للاتصالات (YOU)', 'category': 'اتصالات', 'emoji': '📶', 'countryCode': 'YE', 'currency': 'YER'},
          {'name': 'واي للاتصالات (Y-Telecom)', 'category': 'اتصالات', 'emoji': '📡', 'countryCode': 'YE', 'currency': 'YER'},
          {'name': 'الهاتف الثابت والانترنت المنزلي (PTC)', 'category': 'اتصالات', 'emoji': '☎️', 'countryCode': 'YE', 'currency': 'YER'},
          {'name': 'يمن نت ADSL السريع', 'category': 'إنترنت', 'emoji': '🌐', 'countryCode': 'YE', 'currency': 'YER'},
          {'name': 'عدن نت 4G اللاسلكي', 'category': 'إنترنت', 'emoji': '💻', 'countryCode': 'YE', 'currency': 'YER'},
          {'name': 'المؤسسة العامة للكهرباء - صنعاء', 'category': 'كهرباء', 'emoji': '⚡', 'countryCode': 'YE', 'currency': 'YER'},
          {'name': 'مؤسسة كهرباء عدن', 'category': 'كهرباء', 'emoji': '⚡', 'countryCode': 'YE', 'currency': 'YER'},
          {'name': 'مؤسسة المياه والصرف الصحي - صنعاء', 'category': 'مياه', 'emoji': '💧', 'countryCode': 'YE', 'currency': 'YER'},
          {'name': 'مؤسسة المياه والصرف الصحي - عدن', 'category': 'مياه', 'emoji': '🚰', 'countryCode': 'YE', 'currency': 'YER'},
          {'name': 'شركة الغاز اليمنية (YGC)', 'category': 'غاز', 'emoji': '🔥', 'countryCode': 'YE', 'currency': 'YER'},
        ];
        for (final p in providers) {
          final exists = await db.query('bill_providers', where: 'name = ?', whereArgs: [p['name']]);
          if (exists.isEmpty) {
            await db.insert('bill_providers', p);
          }
        }
      }
    } catch (_) {}

    // جداول طبقة البنوك والتسوية والرقابة (مطابقة admin-banking.tsx و admin-overview.tsx)
    await db.execute('''
      CREATE TABLE IF NOT EXISTS bank_accounts (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        bankName TEXT NOT NULL,
        countryCode TEXT NOT NULL DEFAULT 'YE',
        currency TEXT NOT NULL DEFAULT 'YER',
        accountPurpose TEXT NOT NULL DEFAULT 'TRUST',
        maskedAccountNumber TEXT NOT NULL,
        currentBalance INTEGER NOT NULL DEFAULT 0,
        lastStatementAt TEXT,
        status TEXT NOT NULL DEFAULT 'ACTIVE',
        connectionStatus TEXT NOT NULL DEFAULT 'CONNECTED'
      )''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS settlement_batches (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        batchNumber TEXT UNIQUE NOT NULL,
        countryFrom TEXT NOT NULL DEFAULT 'YE',
        currencyFrom TEXT NOT NULL DEFAULT 'YER',
        merchantCount INTEGER NOT NULL DEFAULT 0,
        grossAmount INTEGER NOT NULL DEFAULT 0,
        platformCommission INTEGER NOT NULL DEFAULT 0,
        bankFeeAmount INTEGER NOT NULL DEFAULT 0,
        netAmount INTEGER NOT NULL DEFAULT 0,
        status TEXT NOT NULL DEFAULT 'PENDING',
        batchReference TEXT,
        statusHistory TEXT NOT NULL DEFAULT '[]',
        itemsJson TEXT NOT NULL DEFAULT '[]',
        createdAt TEXT NOT NULL,
        submittedAt TEXT,
        settledAt TEXT
      )''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS reconciliation_runs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        runNumber TEXT UNIQUE NOT NULL,
        bankAccountId INTEGER NOT NULL,
        periodStart TEXT NOT NULL,
        periodEnd TEXT NOT NULL,
        runStatus TEXT NOT NULL DEFAULT 'COMPLETED',
        matchedCount INTEGER NOT NULL DEFAULT 0,
        unmatchedCount INTEGER NOT NULL DEFAULT 0,
        systemBalance INTEGER NOT NULL DEFAULT 0,
        bankBalance INTEGER NOT NULL DEFAULT 0,
        differenceAmount INTEGER NOT NULL DEFAULT 0,
        reviewedBy TEXT,
        reviewNote TEXT,
        triggeredBy TEXT NOT NULL DEFAULT 'ADMIN',
        breakdownJson TEXT NOT NULL DEFAULT '[]',
        createdAt TEXT NOT NULL
      )''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS system_halts (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        checkName TEXT NOT NULL,
        details TEXT NOT NULL,
        isResolved INTEGER NOT NULL DEFAULT 0,
        resolvedBy TEXT,
        resolvedAt TEXT,
        createdAt TEXT NOT NULL
      )''');

    // تغذية الحسابات البنكية المعتمدة أول مرة
    try {
      final bCount = (await db.rawQuery('SELECT COUNT(*) as c FROM bank_accounts')).first['c'] as int? ?? 0;
      if (bCount == 0) {
        final now = DateTime.now().toIso8601String();
        final banks = [
          {
            'bankName': 'بنك التضامن الإسلامي',
            'countryCode': 'YE',
            'currency': 'YER',
            'accountPurpose': 'TRUST',
            'maskedAccountNumber': '•••• 4821',
            'currentBalance': 1250000000,
            'lastStatementAt': now,
            'status': 'ACTIVE',
            'connectionStatus': 'CONNECTED',
          },
          {
            'bankName': 'البنك الأهلي السعودي (SNB)',
            'countryCode': 'SA',
            'currency': 'SAR',
            'accountPurpose': 'TRUST',
            'maskedAccountNumber': '•••• 9102',
            'currentBalance': 25000000,
            'lastStatementAt': now,
            'status': 'ACTIVE',
            'connectionStatus': 'CONNECTED',
          },
          {
            'bankName': 'بنك أبوظبي الأول (FAB)',
            'countryCode': 'AE',
            'currency': 'AED',
            'accountPurpose': 'LOCAL_SETTLEMENT',
            'maskedAccountNumber': '•••• 3044',
            'currentBalance': 15000000,
            'lastStatementAt': now,
            'status': 'ACTIVE',
            'connectionStatus': 'CONNECTED',
          },
          {
            'bankName': 'بنك اليمن والكويت (YKB)',
            'countryCode': 'YE',
            'currency': 'USD',
            'accountPurpose': 'OPERATING',
            'maskedAccountNumber': '•••• 7712',
            'currentBalance': 5000000,
            'lastStatementAt': now,
            'status': 'ACTIVE',
            'connectionStatus': 'CONNECTED',
          },
          {
            'bankName': 'بنك الكريمي للتمويل الأصغر',
            'countryCode': 'YE',
            'currency': 'YER',
            'accountPurpose': 'LOCAL_SETTLEMENT',
            'maskedAccountNumber': '•••• 6631',
            'currentBalance': 850000000,
            'lastStatementAt': now,
            'status': 'ACTIVE',
            'connectionStatus': 'CONNECTED',
          },
        ];
        for (final b in banks) {
          await db.insert('bank_accounts', b);
        }
      }
    } catch (_) {}

    // مزامنة الإشعارات من الخادم (v16.1): عمود serverId للتمييز والمنع من التكرار
    try {
      await db.execute("ALTER TABLE notifications ADD COLUMN serverId TEXT");
    } catch (_) {}
    await db.execute('CREATE INDEX IF NOT EXISTS idx_notif_server ON notifications(serverId)');

    // أعمدة التوثيق KYC للمستخدمين
    try {
      await db.execute("ALTER TABLE users ADD COLUMN kycDocumentRef TEXT");
    } catch (_) {}
    try {
      await db.execute("ALTER TABLE users ADD COLUMN kycReviewedAt TEXT");
    } catch (_) {}
    try {
      await db.execute("ALTER TABLE users ADD COLUMN kycRejectionReason TEXT");
    } catch (_) {}
    try {
      await db.execute("ALTER TABLE users ADD COLUMN kycSubmittedAt TEXT");
    } catch (_) {}

    // بذور طلب توثيق قيد المراجعة لفحص شاشة KYC
    try {
      final subUser = await db.query('users', where: "kyc = 'SUBMITTED'");
      if (subUser.isEmpty) {
        final candidate = await db.query('users', where: "role = 'CLIENT' AND kyc != 'VERIFIED' LIMIT 1");
        if (candidate.isNotEmpty) {
          final cid = candidate.first['id'] as int;
          await db.update('users', {
            'kyc': 'SUBMITTED',
            'kycDocumentRef': 'ID-YE-2024-88419',
            'kycSubmittedAt': DateTime.now().subtract(const Duration(hours: 3)).toIso8601String(),
          }, where: 'id = ?', whereArgs: [cid]);
        }
      }
    } catch (_) {}

    // أعمدة العقوبات وطلبات الانضمام
    try {
      await db.execute("ALTER TABLE sanctions ADD COLUMN fullName TEXT");
    } catch (_) {}
    try {
      await db.execute("ALTER TABLE sanctions ADD COLUMN country TEXT DEFAULT 'YE'");
    } catch (_) {}
    try {
      await db.execute("ALTER TABLE join_requests ADD COLUMN mapCoords TEXT");
    } catch (_) {}
    try {
      await db.execute("ALTER TABLE join_requests ADD COLUMN licenseImageRef TEXT");
    } catch (_) {}

    // جدول الحدود التشغيلية (مطابقة Next.js LimitsAdmin)
    await db.execute('''
      CREATE TABLE IF NOT EXISTS limit_rules (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        operationType TEXT NOT NULL,
        operationLabel TEXT NOT NULL,
        period TEXT NOT NULL DEFAULT 'DAILY',
        kycStatus TEXT,
        subjectType TEXT,
        maxAmountUsd REAL NOT NULL,
        minAmountUsd REAL NOT NULL DEFAULT 0,
        active INTEGER NOT NULL DEFAULT 1
      )''');

    // تغذية الحدود التشغيلية الافتراضية
    try {
      final lCount = (await db.rawQuery('SELECT COUNT(*) as c FROM limit_rules')).first['c'] as int? ?? 0;
      if (lCount == 0) {
        final defaultLimits = [
          {
            'operationType': 'TRANSFERS',
            'operationLabel': 'التحويل المالي بين الأفراد (P2P)',
            'period': 'DAILY',
            'kycStatus': 'VERIFIED',
            'subjectType': 'CLIENT',
            'maxAmountUsd': 2000.0,
            'minAmountUsd': 1.0,
            'active': 1,
          },
          {
            'operationType': 'TRANSFERS',
            'operationLabel': 'التحويل المالي بين الأفراد (P2P)',
            'period': 'DAILY',
            'kycStatus': 'PENDING',
            'subjectType': 'CLIENT',
            'maxAmountUsd': 200.0,
            'minAmountUsd': 1.0,
            'active': 1,
          },
          {
            'operationType': 'WITHDRAWALS',
            'operationLabel': 'سحب رصيد المحفظة إلى بنك الأمانة',
            'period': 'DAILY',
            'kycStatus': 'VERIFIED',
            'subjectType': 'CLIENT',
            'maxAmountUsd': 5000.0,
            'minAmountUsd': 5.0,
            'active': 1,
          },
          {
            'operationType': 'MERCHANT_PAYOUT',
            'operationLabel': 'سحب أرباح التاجر (2105 إلى البنك)',
            'period': 'DAILY',
            'kycStatus': 'VERIFIED',
            'subjectType': 'MERCHANT',
            'maxAmountUsd': 50000.0,
            'minAmountUsd': 10.0,
            'active': 1,
          },
          {
            'operationType': 'POS_SALES',
            'operationLabel': 'مبيعات الكاشير الرقمية اليومية',
            'period': 'DAILY',
            'kycStatus': null,
            'subjectType': 'MERCHANT',
            'maxAmountUsd': 20000.0,
            'minAmountUsd': 0.0,
            'active': 1,
          },
          {
            'operationType': 'P2P_ESCROW',
            'operationLabel': 'الضمان المالي المشروط (Escrow)',
            'period': 'PER_TX',
            'kycStatus': 'VERIFIED',
            'subjectType': null,
            'maxAmountUsd': 10000.0,
            'minAmountUsd': 5.0,
            'active': 1,
          },
        ];
        for (final l in defaultLimits) {
          await db.insert('limit_rules', l);
        }
      }
    } catch (_) {}

    // ضمان وجود عمود العملة في الطلبات
    try {
      await db.execute("ALTER TABLE orders ADD COLUMN currency TEXT NOT NULL DEFAULT 'YER'");
    } catch (_) {}

    // ============================================================
    // النظام المالي الموسع (REQ العميل 2/12):
    // وسائل الدفع المضافة + الدفع المباشر من المحفظة/البنك بدون تغذية
    // + رصيد مستحق للتاجر قابل للتسوية في أي وقت + القسائم
    // + إهداء سلة مشتريات + الدفع عن الآخرين + الدردشة المحفوظة
    // ============================================================

    // وسائل الدفع المضافة للمستخدم: محفظة إلكترونية / حساب بنكي / بطاقة
    // v16.9.7 (REQ العميل): ربط الحساب عبر API أو كود تحقق + الدفع الفوري:
    //  linkStatus: SAVED (بيانات محفوظة فقط) | PENDING_CODE (بانتظار كود) | LINKED (مرتبط)
    //  linkMethod: CODE (كود تحقق من المحفظة) | API (ربط مباشر عبر الـ API)
    await db.execute('''
      CREATE TABLE IF NOT EXISTS payment_methods (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        userId INTEGER NOT NULL,
        kind TEXT NOT NULL DEFAULT 'EWALLET',
        providerName TEXT NOT NULL,
        holderName TEXT NOT NULL,
        accountNumber TEXT NOT NULL,
        phone TEXT,
        currency TEXT NOT NULL DEFAULT 'YER',
        isDefault INTEGER NOT NULL DEFAULT 0,
        linkStatus TEXT NOT NULL DEFAULT 'SAVED',
        linkMethod TEXT,
        linkRef TEXT,
        linkCode TEXT,
        linkedAt TEXT,
        createdAt TEXT NOT NULL
      )''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_pm_user ON payment_methods(userId)');
    // ترقية التركيبات القديمة (نمط المشروع: ALTER محصور بـ try/catch)
    try { await db.execute("ALTER TABLE payment_methods ADD COLUMN linkStatus TEXT NOT NULL DEFAULT 'SAVED'"); } catch (_) {}
    try { await db.execute('ALTER TABLE payment_methods ADD COLUMN linkMethod TEXT'); } catch (_) {}
    try { await db.execute('ALTER TABLE payment_methods ADD COLUMN linkRef TEXT'); } catch (_) {}
    try { await db.execute('ALTER TABLE payment_methods ADD COLUMN linkCode TEXT'); } catch (_) {}
    try { await db.execute('ALTER TABLE payment_methods ADD COLUMN linkedAt TEXT'); } catch (_) {}

    // v16.9.14: أعمدة المزامنة الخادمية + طابور العمليات المؤجلة (انظر الكتلة الأولى)
    try { await db.execute('ALTER TABLE payment_methods ADD COLUMN remoteId TEXT'); } catch (_) {}
    try { await db.execute('ALTER TABLE vouchers ADD COLUMN remoteId TEXT'); } catch (_) {}
    try { await db.execute('ALTER TABLE vouchers ADD COLUMN ownerUserId INTEGER'); } catch (_) {}
    try { await db.execute('ALTER TABLE gift_baskets ADD COLUMN remoteId TEXT'); } catch (_) {}
    try { await db.execute('ALTER TABLE gift_baskets ADD COLUMN ownerUserId INTEGER'); } catch (_) {}
    try { await db.execute('ALTER TABLE merchant_pending ADD COLUMN remoteId TEXT'); } catch (_) {}
    try { await db.execute('ALTER TABLE merchant_pending ADD COLUMN ownerUserId INTEGER'); } catch (_) {}
    try { await db.execute('ALTER TABLE direct_pay_intents ADD COLUMN remoteId TEXT'); } catch (_) {}
    try { await db.execute('ALTER TABLE pfo_allowees ADD COLUMN remoteId TEXT'); } catch (_) {}
    try { await db.execute('ALTER TABLE pfo_allowees ADD COLUMN allowedName TEXT'); } catch (_) {}
    try { await db.execute('ALTER TABLE pfo_allowees ADD COLUMN allowedPhone TEXT'); } catch (_) {}
    try { await db.execute('ALTER TABLE pfo_requests ADD COLUMN remoteId TEXT'); } catch (_) {}
    try { await db.execute('ALTER TABLE pfo_requests ADD COLUMN peerName TEXT'); } catch (_) {}
    try { await db.execute('ALTER TABLE chat_messages ADD COLUMN remoteId TEXT'); } catch (_) {}
    await db.execute('''
      CREATE TABLE IF NOT EXISTS finance_pending_ops (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        userId INTEGER NOT NULL,
        op TEXT NOT NULL,
        remoteId TEXT,
        payload TEXT,
        createdAt TEXT NOT NULL
      )''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_fpo_user ON finance_pending_ops(userId)');

    // القسائم: قيمة مخزنة برمز — عشوائية أو مخصصة أو تسويقية، بمدة صلاحية
    // وغير قابلة للاسترداد النقدي — تُستخدم للدفع والتسوق فقط
    await db.execute('''
      CREATE TABLE IF NOT EXISTS vouchers (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        code TEXT UNIQUE NOT NULL,
        kind TEXT NOT NULL DEFAULT 'CUSTOM',
        senderUserId INTEGER,
        recipientUserId INTEGER,
        recipientPhone TEXT,
        amount INTEGER NOT NULL,
        currency TEXT NOT NULL DEFAULT 'YER',
        storeId INTEGER,
        sourceLabel TEXT,
        note TEXT,
        status TEXT NOT NULL DEFAULT 'ACTIVE',
        expiresAt TEXT NOT NULL,
        redeemedAt TEXT,
        redeemedUserId INTEGER,
        redeemedOrderId INTEGER,
        createdAt TEXT NOT NULL,
        ownerUserId INTEGER,
        usedAmount INTEGER NOT NULL DEFAULT 0
      )''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_voucher_recipient ON vouchers(recipientUserId)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_voucher_sender ON vouchers(senderUserId)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_voucher_status ON vouchers(status)');

    // إهداء سلة مشتريات: المرسل يدخل بيانات المستلم (اسم/عنوان/موقع/هاتف)
    // ويحجز رصيد السلة — المستلم يتسوق ويدفع من السلة
    await db.execute('''
      CREATE TABLE IF NOT EXISTS gift_baskets (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        giftNumber TEXT UNIQUE NOT NULL,
        senderUserId INTEGER NOT NULL,
        recipientUserId INTEGER,
        recipientName TEXT NOT NULL,
        recipientPhone TEXT NOT NULL,
        recipientAddress TEXT NOT NULL DEFAULT '',
        recipientLat REAL,
        recipientLng REAL,
        pocketId INTEGER NOT NULL,
        amount INTEGER NOT NULL,
        currency TEXT NOT NULL DEFAULT 'YER',
        deliveryMode TEXT NOT NULL DEFAULT 'SINGLE_STORE',
        status TEXT NOT NULL DEFAULT 'ACTIVE',
        spentAmount INTEGER NOT NULL DEFAULT 0,
        note TEXT,
        expiresAt TEXT NOT NULL,
        createdAt TEXT NOT NULL
      )''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_gift_sender ON gift_baskets(senderUserId)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_gift_recipient ON gift_baskets(recipientUserId)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_gift_status ON gift_baskets(status)');

    // الرصيد المستحق للتاجر: يصدر عن الدفع المباشر من محفظة/بنك أو قسيمة
    // — قابل للتسوية في أي وقت (CREDIT يزيد / DEBIT عند التسوية)
    await db.execute('''
      CREATE TABLE IF NOT EXISTS merchant_pending (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        merchantUserId INTEGER NOT NULL,
        storeId INTEGER NOT NULL,
        orderId INTEGER,
        orderCode TEXT,
        amount INTEGER NOT NULL,
        currency TEXT NOT NULL DEFAULT 'YER',
        kind TEXT NOT NULL DEFAULT 'CREDIT',
        sourceLabel TEXT,
        status TEXT NOT NULL DEFAULT 'PENDING',
        settledAt TEXT,
        createdAt TEXT NOT NULL
      )''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_mp_merchant ON merchant_pending(merchantUserId, status)');

    // الدفع المباشر: يودع من محفظته/بنكه إلى حساب المنصة — عند تأكد وصول
    // الدفع يصله رمز إلى الهاتف يؤكد به الدفع للتاجر (أسرع من التغذية)
    await db.execute('''
      CREATE TABLE IF NOT EXISTS direct_pay_intents (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        dpNumber TEXT UNIQUE NOT NULL,
        userId INTEGER NOT NULL,
        paymentMethodId INTEGER,
        kind TEXT NOT NULL DEFAULT 'EWALLET',
        providerName TEXT,
        platformAccountLabel TEXT,
        amount INTEGER NOT NULL,
        currency TEXT NOT NULL DEFAULT 'YER',
        status TEXT NOT NULL DEFAULT 'WAITING_DEPOSIT',
        claimRef TEXT,
        confirmCode TEXT,
        codeExpiresAt TEXT,
        orderId INTEGER,
        orderCode TEXT,
        storeId INTEGER,
        createdAt TEXT NOT NULL
      )''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_dpi_user ON direct_pay_intents(userId, status)');

    // الدفع عن الآخرين: قائمة الأشخاص المسموح لهم بطلب الدفع + السقف
    await db.execute('''
      CREATE TABLE IF NOT EXISTS pfo_allowees (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        ownerUserId INTEGER NOT NULL,
        allowedUserId INTEGER NOT NULL,
        capPerRequest INTEGER NOT NULL DEFAULT 0,
        capDaily INTEGER NOT NULL DEFAULT 0,
        createdAt TEXT NOT NULL,
        UNIQUE(ownerUserId, allowedUserId)
      )''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS pfo_requests (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        requestNumber TEXT UNIQUE NOT NULL,
        requesterUserId INTEGER NOT NULL,
        ownerUserId INTEGER NOT NULL,
        amount INTEGER NOT NULL,
        currency TEXT NOT NULL DEFAULT 'YER',
        purpose TEXT,
        status TEXT NOT NULL DEFAULT 'PENDING',
        decidedAt TEXT,
        paidAt TEXT,
        paidOrderId INTEGER,
        createdAt TEXT NOT NULL
      )''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_pfo_owner ON pfo_requests(ownerUserId, status)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_pfo_requester ON pfo_requests(requesterUserId, status)');

    // الدردشة المحفوظة: تُحفظ لمدة محددة (أسبوع افتراضياً) أو بحد مساحة
    // — threadKey صيغته: u{a}:u{b} للناس أو u{user}:s{store} للمتاجر
    await db.execute('''
      CREATE TABLE IF NOT EXISTS chat_messages (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        threadKey TEXT NOT NULL,
        fromUserId INTEGER NOT NULL,
        toUserId INTEGER,
        storeId INTEGER,
        body TEXT NOT NULL,
        createdAt TEXT NOT NULL,
        expiresAt TEXT NOT NULL,
        kind TEXT NOT NULL DEFAULT 'text',
        attachment TEXT,
        audioMs INTEGER,
        senderRole TEXT,
        senderName TEXT,
        readAt TEXT
      )''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_chat_thread ON chat_messages(threadKey, createdAt)');

    // إعدادات الاحتفاظ بالدردشة وسقف الدفع عن الآخرين
    try {
      final finSettings = <String, String>{
        'chat.retentionDays': '7',
        'chat.maxMessages': '200',
        'payforothers.capDefault': '500000',
      };
      for (final e in finSettings.entries) {
        final sRows = await db.query('settings', where: 'key = ?', whereArgs: [e.key]);
        if (sRows.isEmpty) {
          await db.insert('settings', {'key': e.key, 'value': e.value});
        }
      }
    } catch (_) {}

    for (final sql in const [
      "ALTER TABLE stores ADD COLUMN currency TEXT NOT NULL DEFAULT 'YER'",
      "ALTER TABLE stores ADD COLUMN lat REAL",
      "ALTER TABLE stores ADD COLUMN lng REAL",
      "ALTER TABLE stores ADD COLUMN deliveryRadiusKm INTEGER NOT NULL DEFAULT 15",
      "ALTER TABLE stores ADD COLUMN supportsMerchantDelivery INTEGER NOT NULL DEFAULT 1",
      "ALTER TABLE stores ADD COLUMN supportsPlatformDelivery INTEGER NOT NULL DEFAULT 1",
      "ALTER TABLE orders ADD COLUMN deliveryMode TEXT NOT NULL DEFAULT 'PLATFORM_DELIVERY'",
      "ALTER TABLE orders ADD COLUMN deliveryOfficeId INTEGER",
      "ALTER TABLE merchant_offers ADD COLUMN offerMode TEXT NOT NULL DEFAULT 'SINGLE'",
      "ALTER TABLE merchant_offers ADD COLUMN bundleProductIds TEXT",
      "ALTER TABLE ad_campaigns ADD COLUMN viewsCount INTEGER NOT NULL DEFAULT 0",
      "ALTER TABLE ad_campaigns ADD COLUMN clicksCount INTEGER NOT NULL DEFAULT 0",
      "ALTER TABLE ad_campaigns ADD COLUMN storeVisitsCount INTEGER NOT NULL DEFAULT 0",
    ]) {
      try { await db.execute(sql); } catch (_) {}
    }
    // القيم القديمة 15 كم كانت قيمة افتراضية للعرض، لا نطاقاً أدخله التاجر.
    // لا نحولها إلى نطاق موثوق إذا لم يكن للمتجر موقع مسجل يمكن القياس منه.
    try {
      await db.execute("UPDATE stores SET deliveryRadiusKm = 0 WHERE deliveryRadiusKm = 15 AND (lat IS NULL OR lng IS NULL)");
    } catch (_) {}
    try {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS delivery_offices (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          name TEXT NOT NULL,
          city TEXT NOT NULL DEFAULT 'صنعاء',
          phone TEXT NOT NULL DEFAULT '',
          fee INTEGER NOT NULL DEFAULT 100000,
          estimatedTime TEXT NOT NULL DEFAULT '30-45 دقيقة',
          rating REAL NOT NULL DEFAULT 4.8,
          isActive INTEGER NOT NULL DEFAULT 1,
          createdAt TEXT NOT NULL
        )''');

        // v16.31: مناطق توصيل المتجر — تُنشأ هنا أيضاً لأجهزة الترقية
        await db.execute('''
          CREATE TABLE IF NOT EXISTS delivery_zones (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            storeId INTEGER NOT NULL,
            name TEXT NOT NULL,
            fee INTEGER NOT NULL DEFAULT 0,
            minFree INTEGER NOT NULL DEFAULT 0,
            etaMinutes INTEGER NOT NULL DEFAULT 30,
            isActive INTEGER NOT NULL DEFAULT 1,
            createdAt TEXT NOT NULL
          )''');
    } catch (_) {}

    // بذر نزاعات تجريبية في حال كان الجدول فارغاً
    try {
      final dispCount = await db.rawQuery('SELECT COUNT(*) as n FROM disputes');
      if (((dispCount.first['n'] as int?) ?? 0) == 0) {
        final clients = await db.query('users', where: "role = 'CLIENT'", limit: 1);
        final stores = await db.query('stores', limit: 1);
        final cid = clients.isNotEmpty ? (clients.first['id'] as int) : 2;
        final sid = stores.isNotEmpty ? (stores.first['id'] as int) : 1;
        await db.insert('disputes', {
          'orderId': 1,
          'complainantUserId': cid,
          'respondentUserId': sid,
          'reason': 'تأخر استلام الطلب وتلف الوجبة أثناء النقل',
          'amount': 250000,
          'status': 'OPEN',
          'resolution': null,
          'createdAt': DateTime.now().subtract(const Duration(hours: 3)).toIso8601String(),
          'resolvedAt': null,
        });
        await db.insert('disputes', {
          'orderId': 2,
          'complainantUserId': cid,
          'respondentUserId': sid,
          'reason': 'خصم مضاعف من المحفظة عند الدفع في نقطة البيع',
          'amount': 150000,
          'status': 'RESOLVED',
          'resolution': 'تمت مطابقة قيود الدفتر وإرجاع المبلغ الزائد إلى المحفظة',
          'createdAt': DateTime.now().subtract(const Duration(days: 2)).toIso8601String(),
          'resolvedAt': DateTime.now().subtract(const Duration(days: 1)).toIso8601String(),
        });
      }
    } catch (_) {}
  }
}

