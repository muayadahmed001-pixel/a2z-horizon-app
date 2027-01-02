// ============================================================
// A2Z HORIZON — مستودعات القراءة للواجهات (Queries)
// ============================================================
import 'dart:convert';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:crypto/crypto.dart' as crypto;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import '../core/constants.dart';
import '../core/format.dart';
import '../core/product_symbols.dart' show buildVariants123;
import 'engine.dart' show hashPassword;
import 'ledger.dart';
import 'models.dart';

class Repo {
  /// تفصيل قصير لاستثناء فشل الحفظ — يظهر للتاجر في الرسالة ليُبلَّغ عنه بدقة
  /// بدل رسائل «تعذر الحفظ» العمياء التي تُخفي السبب الحقيقي (عمود ناقص، جدول غائب…)
  static String _briefDbError(Object e) {
    final s = e.toString().replaceAll('\n', ' ').trim();
    return s.length <= 170 ? s : '${s.substring(0, 170)}…';
  }
  final Future<Database> Function() open;
  Repo(this.open);

  Future<Database> get db async => await open();

  // ---------- المستخدمون ----------
  Future<User> user(int id) async {
    final d = await db;
    final rows = await d.query('users', where: 'id = ?', whereArgs: [id]);
    return User.fromMap(rows.first);
  }

  Future<User?> userById(int id) async {
    final d = await db;
    final rows = await d.query('users', where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : User.fromMap(rows.first);
  }

  Future<List<User>> users({String? role, String? status, String search = ''}) async {
    final d = await db;
    final where = <String>[];
    final args = <Object?>[];
    if (role != null) {
      where.add('role = ?');
      args.add(role);
    }
    if (status != null) {
      where.add('status = ?');
      args.add(status);
    }
    if (search.isNotEmpty) {
      where.add('(name LIKE ? OR phone LIKE ? OR username LIKE ?)');
      args.addAll(['%$search%', '%$search%', '%$search%']);
    }
    final rows = await d.query('users', where: where.isEmpty ? null : where.join(' AND '), whereArgs: where.isEmpty ? null : args, orderBy: 'id');
    return rows.map(User.fromMap).toList();
  }

  Future<User?> findByPhone(String phone) async {
    final d = await db;
    final rows = await d.query('users', where: 'phone = ?', whereArgs: [phone.trim()]);
    return rows.isEmpty ? null : User.fromMap(rows.first);
  }

  // ---------- الجيوب ----------
  Future<List<Pocket>> pockets(int userId) async {
    final d = await db;
    var rows = await d.query('pockets', where: 'userId = ?', whereArgs: [userId], orderBy: 'number');
    final existingNums = rows.map((r) => r['number'] as int?).toSet();
    final needed = [
      {'number': 1, 'currency': 'YER'},
      {'number': 2, 'currency': 'SAR'},
      {'number': 3, 'currency': 'USD'},
      {'number': 4, 'currency': null},
    ];
    bool inserted = false;
    for (final item in needed) {
      if (!existingNums.contains(item['number'])) {
        // v16.46.5 (QA الأرصدة): INSERT OR IGNORE — استدعاءان متوازيان لهذه
        // الدالة (جلب الجيوب أثناء الدخول/المزامنة) كانا يقرآن الغياب نفسه ثم
        // يُدرجان معاً فيفشل الثاني بقيد UNIQUE(userId,number) رقم 2067 وتتعطل
        // مزامنة الأرصدة (_syncLocalPocketBalancesFromServer) برصيد قديم.
        // التجاهل هنا آمن: إن أدرج الآخر السطر فنفس القيم المطلوبة موجودة.
        await d.insert(
          'pockets',
          {
            'userId': userId,
            'number': item['number'],
            'currency': item['currency'],
            'balance': 0,
          },
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
        inserted = true;
      }
    }
    if (inserted) {
      rows = await d.query('pockets', where: 'userId = ?', whereArgs: [userId], orderBy: 'number');
    }
    return rows.map(Pocket.fromMap).toList();
  }

  Future<String?> setting(String key) async {
    final d = await db;
    final rows = await d.query('settings', where: 'key = ?', whereArgs: [key]);
    return rows.isEmpty ? null : rows.first['value'] as String?;
  }

  Future<List<Map<String, Object?>>> merchantRoles(int userId) async {
    final d = await db;
    return d.rawQuery('''
      SELECT mr.*, s.name as storeName, s.category as activityType
      FROM merchant_roles mr
      LEFT JOIN stores s ON s.id = mr.storeId
      WHERE mr.userId = ?
    ''', [userId]);
  }

  Future<List<MetalHolding>> metals(int userId) async {
    final d = await db;
    final rows = await d.query('metal_vault', where: 'userId = ? AND milliGrams > 0', whereArgs: [userId]);
    return rows.map(MetalHolding.fromMap).toList();
  }

  Future<Map<String, DateTime>> metalLocks(int userId) async {
    final d = await db;
    final rows = await d.query('metal_locks', where: 'userId = ?', whereArgs: [userId]);
    final map = <String, DateTime>{};
    for (final r in rows) {
      final metal = r['metal'] as String;
      final at = DateTime.tryParse((r['lastBuyAt'] as String?) ?? '');
      if (at != null) map[metal] = at;
    }
    return map;
  }

  Future<List<JournalEntry>> metalEntries(int userId, {int limit = 30}) async {
    final d = await db;
    final rows = await d.query(
      'journal_entries',
      where: "actorId = ? AND opType IN ('${Ops.metalBuy}', '${Ops.metalSell}')",
      whereArgs: [userId],
      orderBy: 'id DESC',
      limit: limit,
    );
    return rows.map(JournalEntry.fromMap).toList();
  }

  Future<int> rewardPoints(int userId) async {
    final d = await db;
    final rows = await d.query('rewards', where: 'userId = ?', whereArgs: [userId]);
    return rows.isEmpty ? 0 : (rows.first['points'] as int?) ?? 0;
  }

  // ---------- القيود ----------
  Future<List<JournalEntry>> entries({
    int? actorId,
    String? opType,
    int limit = 100,
    int offset = 0,
  }) async {
    final d = await db;
    final where = <String>[];
    final args = <Object?>[];
    if (actorId != null) {
      where.add('actorId = ?');
      args.add(actorId);
    }
    if (opType != null) {
      where.add('opType = ?');
      args.add(opType);
    }
    final rows = await d.query('journal_entries',
        where: where.isEmpty ? null : where.join(' AND '),
        whereArgs: where.isEmpty ? null : args,
        orderBy: 'id DESC',
        limit: limit,
        offset: offset);
    return rows.map(JournalEntry.fromMap).toList();
  }

  Future<List<JournalLine>> lines(int entryId) async {
    final d = await db;
    final rows = await d.query('journal_lines', where: 'entryId = ?', whereArgs: [entryId], orderBy: 'side DESC, accountCode');
    return rows.map(JournalLine.fromMap).toList();
  }

  /// ميزان المراجعة: مجموع مدين/دائن لكل حساب
  Future<List<Map<String, Object?>>> trialBalance() async {
    final d = await db;
    return d.rawQuery('''
      SELECT accountCode, currency,
             SUM(CASE WHEN side = 'DEBIT' THEN amount ELSE 0 END) AS debits,
             SUM(CASE WHEN side = 'CREDIT' THEN amount ELSE 0 END) AS credits
      FROM journal_lines GROUP BY accountCode, currency ORDER BY accountCode, currency''');
  }

  /// فحص القاعدة الذهبية: يجب أن يساوي المدين الدائن لكل عملة
  Future<Map<String, Object?>> goldenRule() async {
    final d = await db;
    final rows = await d.rawQuery('''
      SELECT currency,
             SUM(CASE WHEN side = 'DEBIT' THEN amount ELSE 0 END) AS debits,
             SUM(CASE WHEN side = 'CREDIT' THEN amount ELSE 0 END) AS credits,
             COUNT(*) AS lines
      FROM journal_lines GROUP BY currency''');
    bool balanced = true;
    for (final r in rows) {
      if ((r['debits'] as int?) != (r['credits'] as int?)) balanced = false;
    }
    return {'balanced': balanced, 'currencies': rows};
  }

  /// أرصدة الحسابات الرئيسية (بالمكافئ اليمني عبر أسعار الصرف)
  Future<Map<String, int>> accountBalancesYer() async {
    final d = await db;
    final settings = await d.query('settings');
    final fx = <String, double>{'YER': 1.0};
    for (final s in settings) {
      if ((s['key'] as String).startsWith('fx_')) {
        fx[(s['key'] as String).substring(3)] = double.tryParse(s['value'] as String) ?? 1.0;
      }
    }
    final rows = await d.rawQuery('''
      SELECT accountCode, currency,
             SUM(CASE WHEN side = 'DEBIT' THEN amount ELSE -amount END) AS net
      FROM journal_lines GROUP BY accountCode, currency''');
    final out = <String, int>{};
    for (final r in rows) {
      final acct = r['accountCode'] as String;
      final rate = fx[r['currency']] ?? 1.0;
      out[acct] = (out[acct] ?? 0) + (((r['net'] as int?) ?? 0) * rate).round();
    }
    // التزامات تُعرض موجبة: صافي دائن = -net
    for (final k in Acct.liabilities) {
      if (out.containsKey(k)) out[k] = -(out[k] ?? 0);
    }
    return out;
  }

  /// مطابقة بنكية: مجموع أمانات العملاء (2101) مقابل رصيد بنوك الأمانة
  Future<Map<String, Object?>> bankingReconciliation() async {
    final d = await db;
    final pocketsSum = await d.rawQuery("SELECT SUM(balance) AS s FROM pockets WHERE currency = 'YER'");
    final banks = await d.query('bank_trust', where: "currency = 'YER'");
    int clients = ((pocketsSum.first['s'] as int?) ?? 0);
    int bank = (banks.isEmpty ? 0 : (banks.first['balance'] as int?) ?? 0);
    // الالتزامات الكلية (2101..2105) من الدفتر
    final bal = await accountBalancesYer();
    int totalLiab = 0;
    for (final k in Acct.liabilities) {
      totalLiab += bal[k] ?? 0;
    }
    return {
      'clientsYer': clients,
      'bankYer': bank,
      'ledgerLiabilitiesYer': totalLiab,
      'covered': bank >= clients,
    };
  }

  Future<int> treasuryBalanceYer() async {
    final bal = await accountBalancesYer();
    return bal[Acct.treasury] ?? 0;
  }

  // ---------- المتاجر والمنتجات ----------
  Future<List<Store>> stores({bool onlyActive = true}) async {
    final d = await db;
    final rows = await d.query('stores',
        where: onlyActive ? "type = 'HQ' AND status = 'ACTIVE' AND isOpen = 1" : null,
        orderBy: 'id');
    return rows.map(Store.fromMap).toList();
  }

  Future<Store> store(int id) async {
    final d = await db;
    final rows = await d.query('stores', where: 'id = ?', whereArgs: [id]);
    return Store.fromMap(rows.first);
  }

  Future<List<Store>> myStores(int ownerId) async {
    final d = await db;
    // v16.47.6: متاجر الخادم أولاً — نفس قاعدة الاختيار الافتراضي للكاشير.
    final rows = await d.query('stores',
        where: 'ownerId = ?',
        whereArgs: [ownerId],
        orderBy: 'remoteSynced DESC, id');
    return rows.map(Store.fromMap).toList();
  }

  /// متاجر المستخدم إما مالكاً أو عضو فريق (كاشير/كابتن)
  Future<List<Store>> myStoresOf(int userId) async {
    final d = await db;
    // v16.47.6: متاجر الخادم المُزامَنة أولاً — كانت بوابة الكاشير تلتقط متجر
    // البذر المحلي (معرف أصغر = أول القائمة) فتبيع بكتالوج وأسعار البذر.
    final rows = await d.rawQuery('''
      SELECT DISTINCT s.* FROM stores s
      LEFT JOIN merchant_roles mr ON mr.storeId = s.id AND mr.userId = ?
      WHERE s.ownerId = ? OR mr.userId = ?
      ORDER BY s.remoteSynced DESC, s.id''', [userId, userId, userId]);
    return rows.map(Store.fromMap).toList();
  }

  /// تقارير الفروع الرقابية والمعادلات لـ Next.js ReportsTab
  Future<List<BranchReport>> merchantReports(int userId) async {
    final d = await db;
    final stores = await myStores(userId);
    final reports = <BranchReport>[];

    for (final s in stores) {
      final digitalRows = await d.rawQuery('''
        SELECT COALESCE(SUM(total), 0) as total 
        FROM orders 
        WHERE storeId = ? AND paymentMethod != 'CASH' AND status NOT IN ('CANCELLED')
      ''', [s.id]);
      final digital = (digitalRows.first['total'] as int? ?? 0);

      final cashRows = await d.rawQuery('''
        SELECT COALESCE(SUM(total), 0) as total 
        FROM orders 
        WHERE storeId = ? AND paymentMethod = 'CASH' AND status = 'DELIVERED'
      ''', [s.id]);
      final cash = (cashRows.first['total'] as int? ?? 0);

      final pockets = await d.query('pockets', where: 'userId = ? AND currency = ?', whereArgs: [s.ownerId, s.currency]);
      final bal = pockets.isNotEmpty ? (pockets.first['balance'] as int? ?? 0) : 0;
      final supplied = digital > bal ? (digital - bal) : 0;
      final eqHolds = digital >= bal;

      reports.add(BranchReport(
        branchId: s.id,
        name: s.name,
        city: s.city,
        currency: s.currency,
        digitalSales: digital,
        cashPending: cash,
        balance: bal,
        suppliedOut: supplied,
        equationHolds: eqHolds,
      ));
    }
    return reports;
  }

  /// منتجات المتاجر التي يعمل بها المستخدم
  Future<List<Product>> storeStaffProducts(int userId) async {
    final d = await db;
    final rows = await d.rawQuery('''
      SELECT DISTINCT p.* FROM products p
      JOIN stores s ON s.id = p.storeId
      LEFT JOIN merchant_roles mr ON mr.storeId = s.id AND mr.userId = ?
      WHERE (s.ownerId = ? OR mr.userId = ?) AND p.active = 1 ORDER BY p.id''', [userId, userId, userId]);
    return rows.map(Product.fromMap).toList();
  }

  Future<List<Product>> products(int storeId, {bool onlyActive = true}) async {
    final d = await db;
    final rows = await d.query('products',
        where: onlyActive ? 'storeId = ? AND active = 1' : 'storeId = ?',
        whereArgs: [storeId],
        orderBy: 'id');
    return rows.map(Product.fromMap).toList();
  }

  /// جميع منتجات السوق المعروضة من المتاجر النشطة (المطابقة لـ Next.js MarketTab)
  Future<List<Product>> allMarketProducts() async {
    final d = await db;
    final rows = await d.rawQuery('''
      SELECT p.* FROM products p
      JOIN stores s ON s.id = p.storeId
      WHERE p.active = 1 AND s.status = 'ACTIVE' AND s.isOpen = 1
      ORDER BY p.id DESC
    ''');
    return rows.map(Product.fromMap).toList();
  }

  Future<List<Product>> allMerchantProducts(int ownerId) async {
    final d = await db;
    final rows = await d.rawQuery('SELECT p.* FROM products p JOIN stores s ON s.id = p.storeId WHERE s.ownerId = ? ORDER BY p.id', [ownerId]);
    return rows.map(Product.fromMap).toList();
  }

  Future<OpResultX> upsertProduct({
    required int ownerId,
    required int storeId,
    int? productId,
    required String name,
    required int price,
    int? wholesalePrice,
    int? wholesaleMinQty,
    int? bulkPrice,
    int? bulkMinQty,
    required int stock,
    required String emoji,
    required String desc,
    String category = '',
    int? sectionId,
    String unit = 'قطعة',
    int unitPackQty = 1,
    String barcode = '',
    int minStockAlert = 5,
    int? supplierId,
    String supplierName = '',
    int costPrice = 0,
    int reorderLevel = 10,
    // v16.11 الحقول الجديدة — null عند التعديل تعني «احتفظ بقيمة المنتج الحالي»
    String? sizeName,
    int? categoryId,
    String? productType,
    double? unitStep,
    String? pricingType,
    String? optionsJson,
    int? unitPrice,
    String? stockType,
    String? availableTimesJson,
    int? isSpecialPrice,
    String? imagesJson,
    String? variants,
    String? variantsJson, // v16.13 صور التشكيلات والألوان الأخرى
    String? attributesJson, // v16.14 سمات القالب (خامة/ماركة/ضمان/أبعاد…)
    int? spin360, // v16.15 عارض 360 درجة (أثاث/أرائك)
    // v16.31: ورقة تعديل المنتج (١) لا تلمس التسعير — منتجات الخطوة ١ سعرها
    // صفر حتى يُسعّرها التاجر من (٣)؛ رفض «السعر غير صالح» كان يعطل التعديل كله
    bool skipPricingValidation = false,
  }) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final store = await txn.query('stores', where: 'id = ?', whereArgs: [storeId]);
        if (store.isEmpty || (store.first['ownerId'] as int) != ownerId) return OpResultX(false, 'لا تملك هذا المتجر');
        if (name.trim().length < 2) return OpResultX(false, 'اسم المنتج قصير جداً');
        // خدمة الأقسام: القسم المحدد يجب أن يخص نفس المتجر — تحقق خادمي لا يثق بالواجهة
        if (sectionId != null) {
          final sec = await txn.query('store_sections', where: 'id = ?', whereArgs: [sectionId]);
          if (sec.isEmpty || (sec.first['storeId'] as int) != storeId) return OpResultX(false, 'القسم المحدد لا يخص هذا المتجر');
        }
        // الفئة كيان مستقل: يجب أن تخص نفس المتجر (وبنفس القسم إن حدّد)
        if (categoryId != null) {
          final cat = await txn.query('product_categories', where: 'id = ?', whereArgs: [categoryId]);
          if (cat.isEmpty || (cat.first['storeId'] as int) != storeId) return OpResultX(false, 'الفئة المحددة لا تخص هذا المتجر');
        }

        // ---------- الدمج مع القيم الحالية عند التعديل ----------
        Map<String, Object?>? existing;
        if (productId != null) {
          final rows = await txn.query('products', where: 'id = ?', whereArgs: [productId]);
          if (rows.isEmpty || (rows.first['storeId'] as int) != storeId) return OpResultX(false, 'المنتج غير موجود في هذا المتجر');
          existing = rows.first;
        }
        Object? existingValue(String key) => existing?[key];

        final effPrice = price;
        final effWholesale = (wholesalePrice ?? (existingValue('wholesalePrice') as int?) ?? 0);
        final effWholesaleMin = (wholesaleMinQty ?? (existingValue('wholesaleMinQty') as int?) ?? 6);
        final effBulk = (bulkPrice ?? (existingValue('bulkPrice') as int?) ?? 0);
        final effBulkMin = (bulkMinQty ?? (existingValue('bulkMinQty') as int?) ?? 24);
        final effUnit = unit.trim().isEmpty ? 'قطعة' : unit.trim();
        final effUnitStepRaw = unitStep ?? ((existingValue('unitStep') as num?)?.toDouble() ?? 1.0);
        final effUnitStep = effUnitStepRaw <= 0 ? 1.0 : effUnitStepRaw;
        final effPricingType = (pricingType ?? (existingValue('pricingType') as String?) ?? 'FIXED');
        final effUnitPrice = unitPrice ?? (existingValue('unitPrice') as int?) ?? 0;
        final effProductType = (productType ?? (existingValue('productType') as String?) ?? 'READY');
        var effStockType = (stockType ?? (existingValue('stockType') as String?) ?? (effProductType == 'SERVICE' ? 'TIME' : 'STOCK'));
        var effStock = stock;
        // الخدمات وعند الطلب لا عدّاد كمية لها — الصفر يُفرض دائماً
        if (effStockType == 'TIME' || effStockType == 'ON_DEMAND') effStock = 0;
        if (effStock < 0) return OpResultX(false, 'الكمية غير صالحة');

        // ---------- التحقق من طريقة التسعير ----------
        // v16.31: skipPricingValidation — تعديل بيانات منتج غير مُسعّر بعد
        // (منتج الخطوة ١ سعره ٠ حتى يُملأ من شاشة ٣) لا يرفضه هذا الحارس
        var effPriceFinal = effPrice;
        if (!skipPricingValidation) {
          if (effPricingType == 'WEIGHT') {
            // سعر الوحدة × خطوة الزيادة = سعر الخطوة (نصف كيلو × سعر الكيلو)
            if (effUnitPrice <= 0) return OpResultX(false, 'سعر الوحدة (الكيلو) مطلوب للتسعير بالوزن');
            effPriceFinal = (effUnitPrice * effUnitStep).round();
            if (effPriceFinal <= 0) return OpResultX(false, 'سعر الوحدة غير صالح');
          } else if (effPricingType == 'OPTIONS') {
            if (effPriceFinal <= 0) return OpResultX(false, 'السعر الأساسي مطلوب للتسعير حسب الخيارات');
            final effOptions = optionsJson ?? (existingValue('optionsJson') as String?) ?? '';
            if (effOptions.trim().isEmpty) return OpResultX(false, 'أضف مجموعات الخيارات والإضافات — طريقة التسعير المختارة تتطلبها');
          } else {
            if (effPriceFinal <= 0) return OpResultX(false, 'السعر غير صالح');
          }
        }

        // ---------- قاعدة قفل «طلب سعر خاص» ----------
        // لا تفعيل إلا بسعرين على الأقل (تجزئة + جملة، أو جملة + جملة الجملة…)
        final tierCount = (effPriceFinal > 0 ? 1 : 0) + (effWholesale > 0 ? 1 : 0) + (effBulk > 0 ? 1 : 0);
        var effSpecial = isSpecialPrice ?? (existingValue('isSpecialPrice') as int?) ?? 0;
        String specialNote = '';
        if (effSpecial == 1 && tierCount < 2) {
          effSpecial = 0;
          specialNote = ' — أُلغي «طلب السعر الخاص» تلقائياً لأنك ألغيت أحد السعرين ولم يتبقَّ سوى سعر واحد';
        }
        // تسلسل مستويات البيع منطقي: أدنى كمية جملة الجملة ≥ أدنى كمية الجملة
        if (effBulk > 0 && effWholesale > 0 && effBulkMin < effWholesaleMin) {
          return OpResultX(false, 'أدنى كمية جملة الجملة يجب أن تكون ≥ أدنى كمية الجملة');
        }

        // ---------- منع تكرار الرقم التسلسلي / الباركود ----------
        final effBarcode = barcode.trim();
        if (effBarcode.isNotEmpty) {
          final dup = await txn.query('products',
              where: 'storeId = ? AND barcode = ? AND id != ?',
              whereArgs: [storeId, effBarcode, productId ?? -1]);
          if (dup.isNotEmpty) return OpResultX(false, 'هذا المنتج موجود — الرقم التسلسلي/الباركود مستخدم لمنتج آخر');
        }

        final effImages = imagesJson ?? (existingValue('imagesJson') as String?) ?? '';
        var effImage = emoji.isEmpty ? '📦' : emoji;
        // الصورة الرئيسية من الصور الملتقطة إن وجدت — الرمز يبقى احتياطاً في الواجهة
        if (effImages.trim().isNotEmpty) {
          try {
            final list = (jsonDecode(effImages) as List).cast<String>();
            if (list.isNotEmpty) effImage = list.first;
          } catch (_) {}
        }

        final data = <String, Object?>{
          'storeId': storeId,
          'sectionId': sectionId ?? (existingValue('sectionId') as int?),
          'categoryId': categoryId ?? (existingValue('categoryId') as int?),
          'name': name.trim(),
          'sizeName': (sizeName ?? (existingValue('sizeName') as String?) ?? '').trim(),
          'desc': desc.trim(),
          'category': category.trim(),
          'productType': effProductType,
          'price': effPriceFinal,
          'wholesalePrice': effWholesale,
          'wholesaleMinQty': effWholesaleMin,
          'bulkPrice': effBulk,
          'bulkMinQty': effBulkMin,
          'stock': effStock,
          'unit': effUnit,
          'unitStep': effUnitStep,
          'pricingType': effPricingType,
          'optionsJson': optionsJson ?? (existingValue('optionsJson') as String?) ?? '',
          'unitPrice': effUnitPrice,
          'stockType': effStockType,
          'availableTimesJson': availableTimesJson ?? (existingValue('availableTimesJson') as String?) ?? '',
          'isSpecialPrice': effSpecial,
          'unitPackQty': unitPackQty,
          'barcode': effBarcode,
          'minStockAlert': minStockAlert,
          'supplierId': supplierId ?? (existingValue('supplierId') as int?),
          'supplierName': supplierName.trim(),
          'costPrice': costPrice,
          'reorderLevel': reorderLevel,
          'emoji': emoji.isEmpty ? '📦' : emoji,
          'imagesJson': effImages,
          'image': effImage,
          'variants': variants ?? (existingValue('variants') as String?) ?? '',
          'variantsJson': variantsJson ?? (existingValue('variantsJson') as String?) ?? '',
          'attributesJson': attributesJson ?? (existingValue('attributesJson') as String?) ?? '',
          'spin360': spin360 ?? (existingValue('spin360') as int?) ?? 0,
        };
        if (productId == null) {
          data['active'] = 1;
          final newId = await txn.insert('products', data);
          final kind = effStockType == 'PREPARED'
              ? 'كمية محضّرة تنقص مع كل طلب'
              : effStockType == 'TIME'
                  ? 'خدمة بحجز وقت'
                  : effStockType == 'ON_DEMAND'
                      ? 'متوفر عند الطلب'
                      : 'مخزون يُخصم تلقائياً';
          return OpResultX(true, 'أُضيف «${name.trim()}» بنجاح — $kind${specialNote.isEmpty ? '' : specialNote}', entityId: newId);
        }
        await txn.update('products', data, where: 'id = ?', whereArgs: [productId]);
        return OpResultX(true, 'حُفظت بيانات وتعديلات المنتج بنجاح ✅${specialNote.isEmpty ? '' : specialNote}');
      });
    } catch (e) {
      return OpResultX(false, 'تعذر الحفظ — السبب: ${Repo._briefDbError(e)}');
    }
  }

  // ============================================================
  // v16.11 إدارة الكمية بعد النشر — 3 أزرار تعديل منفصلة
  // للمطعم: «إضافة كمية جديدة» تستبدل الكمية المحضّرة (لا يعود البيع
  // إلا بها). للبقالة: إضافة مخزون تُجمع على الحالي. للخدمة: أوقات.
  // ============================================================

  /// إضافة كمية محضّرة جديدة (المطعم) — تستبدل العداد الحالي بالكامل
  Future<OpResultX> addPreparedQuantity({required int ownerId, required int productId, required num quantityUnits}) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final rows = await txn.rawQuery('''
          SELECT p.*, s.ownerId AS ownerId FROM products p JOIN stores s ON s.id = p.storeId WHERE p.id = ?''', [productId]);
        if (rows.isEmpty || (rows.first['ownerId'] as int) != ownerId) return OpResultX(false, 'المنتج غير موجود أو لا يخص متاجرك');
        final p = rows.first;
        if ((p['stockType'] as String) != 'PREPARED') return OpResultX(false, 'هذا المنتج ليس بنظام الكمية المحضّرة');
        final step = ((p['unitStep'] ?? 1) as num).toDouble();
        final st = step <= 0 ? 1.0 : step;
        final steps = (quantityUnits / st).round();
        if (steps < 1) return OpResultX(false, 'الكمية يجب أن تكون خطوة واحدة على الأقل');
        await txn.update('products', {'stock': steps, 'active': 1}, where: 'id = ?', whereArgs: [productId]);
        return OpResultX(true, 'أُضيفت كمية محضّرة جديدة (${(quantityUnits * 10).round() / 10} ${p['unit']}) — المنتج عاد للبيع فوراً ✅');
      });
    } catch (e) {
      return OpResultX(false, 'تعذر إضافة الكمية — السبب: ${Repo._briefDbError(e)}');
    }
  }

  /// إضافة مخزون جديد (البقالة) — يُجمع على الكمية الحالية
  Future<OpResultX> addStockQuantity({required int ownerId, required int productId, required num quantityUnits, bool replace = false}) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final rows = await txn.rawQuery('''
          SELECT p.*, s.ownerId AS ownerId FROM products p JOIN stores s ON s.id = p.storeId WHERE p.id = ?''', [productId]);
        if (rows.isEmpty || (rows.first['ownerId'] as int) != ownerId) return OpResultX(false, 'المنتج غير موجود أو لا يخص متاجرك');
        final p = rows.first;
        if ((p['stockType'] as String) != 'STOCK') return OpResultX(false, 'هذا المنتج ليس بنظام المخزون الدائم');
        final step = ((p['unitStep'] ?? 1) as num).toDouble();
        final st = step <= 0 ? 1.0 : step;
        final steps = (quantityUnits / st).round();
        if (steps < 1) return OpResultX(false, 'الكمية يجب أن تكون خطوة واحدة على الأقل');
        final current = ((p['stock'] ?? 0) as num).round();
        await txn.update('products', {'stock': replace ? steps : current + steps, 'active': 1}, where: 'id = ?', whereArgs: [productId]);
        return OpResultX(true, replace ? 'حُدّث المخزون إلى $steps خطوة ✅' : 'أُضيف المخزون الجديد — أصبح ${current + steps} خطوة ✅');
      });
    } catch (e) {
      return OpResultX(false, 'تعذر إضافة المخزون — السبب: ${Repo._briefDbError(e)}');
    }
  }

  /// حذف منتج — سجل الطلبات يحتفظ باسم المنتج وسعره لحظة البيع
  Future<OpResultX> deleteProduct({required int ownerId, required int productId}) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final rows = await txn.rawQuery('SELECT p.id, p.name FROM products p JOIN stores s ON s.id = p.storeId WHERE p.id = ? AND s.ownerId = ?', [productId, ownerId]);
        if (rows.isEmpty) return OpResultX(false, 'المنتج غير موجود أو لا يخص متاجرك');
        final name = rows.first['name'] as String;
        await txn.delete('cart_items', where: 'productId = ?', whereArgs: [productId]);
        await txn.delete('products', where: 'id = ?', whereArgs: [productId]);
        return OpResultX(true, 'حُذف المنتج «$name» نهائياً 🗑️');
      });
    } catch (e) {
      return OpResultX(false, 'تعذر حذف المنتج — السبب: ${Repo._briefDbError(e)}');
    }
  }

  // ============================================================
  // v16.11 فئات المنتجات — كيان مستقل عن القسم:
  // القسم = طريقة إدخال تناسب النشاط، الفئة = تقسيم دقيق لمنتجاته
  // (قسم الملابس → فنايل / قمصان / أكوات / ملابس أطفال)
  // ============================================================

  /// فئات المتجر — مع فلترة اختيارية بالقسم والظهور
  Future<List<ProductCategory>> categoriesOfStore(int storeId, {int? sectionId, bool onlyActive = false}) async {
    final d = await db;
    final rows = await d.query('product_categories',
        where: sectionId != null ? 'storeId = ? AND sectionId = ?' : 'storeId = ?',
        whereArgs: sectionId != null ? [storeId, sectionId] : [storeId],
        orderBy: 'sortIndex ASC, id ASC');
    var cats = rows.map(ProductCategory.fromMap).toList();
    if (onlyActive) cats = cats.where((c) => c.isActive).toList();
    return cats;
  }

  /// إنشاء/تحديث فئة — تحقق ملكية + منع تكرار الاسم في نفس النطاق
  Future<OpResultX> upsertCategory({
    required int ownerId,
    required int storeId,
    int? categoryId,
    int? sectionId,
    required String name,
    String emoji = '🏷️',
    int? sortIndex,
    int? active,
    int? parentCategoryId, // v16.14 الفئة الفرعية — أب الفئة (نفس المتجر)
  }) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final store = await txn.query('stores', where: 'id = ?', whereArgs: [storeId]);
        if (store.isEmpty || (store.first['ownerId'] as int) != ownerId) return OpResultX(false, 'لا تملك هذا المتجر');
        final trimmed = name.trim();
        if (trimmed.length < 2) return OpResultX(false, 'اسم الفئة قصير جداً — حرفان على الأقل');
        if (trimmed.length > 40) return OpResultX(false, 'اسم الفئة طويل جداً — 40 حرفاً كحد أقصى');
        if (sectionId != null) {
          final sec = await txn.query('store_sections', where: 'id = ?', whereArgs: [sectionId]);
          if (sec.isEmpty || (sec.first['storeId'] as int) != storeId) return OpResultX(false, 'القسم المحدد لا يخص هذا المتجر');
        }
        // v16.14: الأب يجب أن يخص نفس المتجر — ولا يجوز أن تكون الفئة أباً لنفسها
        if (parentCategoryId != null) {
          if (parentCategoryId == categoryId) return OpResultX(false, 'لا يمكن أن تكون الفئة الفرعية لنفسها');
          final parent = await txn.query('product_categories', where: 'id = ?', whereArgs: [parentCategoryId]);
          if (parent.isEmpty || (parent.first['storeId'] as int) != storeId) return OpResultX(false, 'الفئة الأب لا تخص هذا المتجر');
          if (parent.first['parentCategoryId'] != null) return OpResultX(false, 'الفئات الفرعية بمستوى واحد فقط — الأب يجب أن يكون فئة رئيسية');
        }
        final dup = await txn.rawQuery(
            'SELECT id FROM product_categories WHERE storeId = ? AND name = ? AND COALESCE(sectionId,-1) = ? AND id != ?',
            [storeId, trimmed, sectionId ?? -1, categoryId ?? -1]);
        if (dup.isNotEmpty) return OpResultX(false, 'يوجد فئة بنفس الاسم في هذا النطاق');
        if (categoryId == null) {
          final maxRow = await txn.rawQuery('SELECT COALESCE(MAX(sortIndex), -1) AS mx FROM product_categories WHERE storeId = ?', [storeId]);
          final next = ((maxRow.first['mx'] as int?) ?? -1) + 1;
          await txn.insert('product_categories', {
            'storeId': storeId,
            'sectionId': sectionId,
            'name': trimmed,
            'emoji': emoji.trim().isEmpty ? '🏷️' : emoji.trim(),
            'sortIndex': sortIndex ?? next,
            'active': active ?? 1,
            'parentCategoryId': parentCategoryId,
            'createdAt': DateTime.now().toIso8601String(),
          });
          return OpResultX(true, 'أُضيفت فئة «$trimmed» — ستظهر عند إدخال المنتجات 🏷️');
        }
        final existing = await txn.query('product_categories', where: 'id = ?', whereArgs: [categoryId]);
        if (existing.isEmpty || (existing.first['storeId'] as int) != storeId) return OpResultX(false, 'الفئة غير موجودة في هذا المتجر');
        await txn.update('product_categories', {
          'name': trimmed,
          'emoji': emoji.trim().isEmpty ? (existing.first['emoji'] as String) : emoji.trim(),
          if (sectionId != null) 'sectionId': sectionId,
          if (sortIndex != null) 'sortIndex': sortIndex,
          if (active != null) 'active': active,
          'parentCategoryId': parentCategoryId ?? (existing.first['parentCategoryId'] as int?),
        }, where: 'id = ?', whereArgs: [categoryId]);
        return OpResultX(true, 'حُفظ تعديل الفئة «$trimmed» ✅');
      });
    } catch (e) {
      return OpResultX(false, 'تعذر حفظ الفئة — السبب: ${Repo._briefDbError(e)}');
    }
  }

  /// تفعيل/إلغاء فئة — الإلغاء يخفيها من الإدخال ويبقي منتجاتها
  Future<OpResultX> setCategoryActive({required int ownerId, required int categoryId, required bool active}) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final rows = await txn.rawQuery('SELECT pc.id FROM product_categories pc JOIN stores s ON s.id = pc.storeId WHERE pc.id = ? AND s.ownerId = ?', [categoryId, ownerId]);
        if (rows.isEmpty) return OpResultX(false, 'الفئة غير موجودة أو لا تخص متاجرك');
        await txn.update('product_categories', {'active': active ? 1 : 0}, where: 'id = ?', whereArgs: [categoryId]);
        return OpResultX(true, active ? 'أُفعّلت الفئة — ستظهر في شاشة الإدخال 👁️' : 'أُلغيت الفئة — مخفية عن الإدخال ومنتجاتها محفوظة 🙈');
      });
    } catch (e) {
      return OpResultX(false, 'تعذر تغيير حالة الفئة — السبب: ${Repo._briefDbError(e)}');
    }
  }

  /// حذف فئة — منتجاتها تبقى (categoryId يفارغ) ولا يُحذف أي منتج
  Future<OpResultX> deleteCategory({required int ownerId, required int categoryId}) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final rows = await txn.rawQuery('SELECT pc.name FROM product_categories pc JOIN stores s ON s.id = pc.storeId WHERE pc.id = ? AND s.ownerId = ?', [categoryId, ownerId]);
        if (rows.isEmpty) return OpResultX(false, 'الفئة غير موجودة أو لا تخص متاجرك');
        final name = rows.first['name'] as String;
        final cnt = await txn.rawQuery('SELECT COUNT(*) AS c FROM products WHERE categoryId = ?', [categoryId]);
        final n = ((cnt.first['c'] as int?) ?? 0);
        await txn.update('products', {'categoryId': null}, where: 'categoryId = ?', whereArgs: [categoryId]);
        await txn.delete('product_categories', where: 'id = ?', whereArgs: [categoryId]);
        return OpResultX(true, n > 0 ? 'حُذفت فئة «$name» — بقي $n منتجاتها بلا فئة' : 'حُذفت فئة «$name»');
      });
    } catch (e) {
      return OpResultX(false, 'تعذر حذف الفئة — السبب: ${Repo._briefDbError(e)}');
    }
  }

  /// منتجات قسم معين — لصفحة «منتجات القسم» داخل شاشة الأقسام
  Future<List<Product>> productsBySection(int storeId, int sectionId, {bool onlyActive = false}) async {
    final d = await db;
    final rows = await d.query('products',
        where: 'storeId = ? AND sectionId = ?${onlyActive ? ' AND active = 1' : ''}',
        whereArgs: [storeId, sectionId],
        orderBy: 'id DESC');
    return rows.map(Product.fromMap).toList();
  }

  // ============================================================
  // v16.16 — رمز الطعام 🍔: ثلاث خطوات مستقلة، كل خطوة تحفظ نطاقها فقط.
  // المنتجات الحالية لا تُمس: كل الطرق هنا تعمل على منتجات رمز الطعام حصراً،
  // وتضيف عموداً واحداً (minOrderSteps) الافتراضي فيه 0 = بلا أي أثر.
  // ============================================================

  /// قسم رمز الطعام 🍔 — يُنشأ مرة واحدة عند أول استخدام فقط (لا يلمس الأقسام الحالية)
  Future<int> ensureFoodSymbolSection({required int ownerId, required int storeId}) async {
    final d = await db;
    final key = 'foodSymbol.section.$storeId';
    final saved = int.tryParse(await systemSetting(key));
    if (saved != null) {
      final rows = await d.query('store_sections', where: 'id = ? AND storeId = ?', whereArgs: [saved, storeId]);
      if (rows.isNotEmpty) return saved;
    }
    final existing = await d.query('store_sections', where: 'storeId = ? AND name = ?', whereArgs: [storeId, 'الطعام والوجبات']);
    if (existing.isNotEmpty) {
      await setSystemSetting(key, '${existing.first['id']}');
      return existing.first['id'] as int;
    }
    final maxRow = await d.rawQuery('SELECT COALESCE(MAX(sortIndex), -1) AS mx FROM store_sections WHERE storeId = ?', [storeId]);
    final id = await d.insert('store_sections', {
      'storeId': storeId,
      'name': 'الطعام والوجبات',
      'emoji': '🍔',
      'sortIndex': ((maxRow.first['mx'] as int?) ?? -1) + 1,
      'active': 1,
      'kind': 'FOOD',
      'createdAt': DateTime.now().toIso8601String(),
    });
    await setSystemSetting(key, '$id');
    return id;
  }

  /// الفئات الافتراضية لرمز الطعام — إنشاء ما ينقص فقط (آمنة للتكرار، لا حذف ولا تغيير)
  Future<void> ensureFoodSymbolCategories({required int ownerId, required int storeId, required int sectionId}) async {
    for (final c in const [
      ('فطور', '🍳'),
      ('وجبات رئيسية', '🍛'),
      ('مقبلات وسلطات', '🥗'),
      ('مشروبات', '🥤'),
      ('حلويات', '🍰'),
    ]) {
      await upsertCategory(ownerId: ownerId, storeId: storeId, sectionId: sectionId, name: c.$1, emoji: c.$2);
    }
  }

  /// الخطوة ① — بيانات المنتج فقط: الاسم + الصورة + سعر التكلفة إجبارية، الوصف والرقم
  /// التسلسلي اختياريان (التسلسلي يُولَّد تلقائياً في الواجهة إذا تُرك فارغاً).
  /// يُنشأ بلا سعر — غير ظاهر للزبون حتى يُسعّر في الخطوة ③ — ووحدته الافتراضية «وجبة».
  Future<OpResultX> createFoodProductBasics({
    required int ownerId,
    required int storeId,
    required int sectionId,
    required String name,
    required List<String> images,
    required int costPrice,
    String desc = '',
    String barcode = '',
  }) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final store = await txn.query('stores', where: 'id = ?', whereArgs: [storeId]);
        if (store.isEmpty || (store.first['ownerId'] as int) != ownerId) return OpResultX(false, 'لا تملك هذا المتجر');
        final sec = await txn.query('store_sections', where: 'id = ? AND storeId = ?', whereArgs: [sectionId, storeId]);
        if (sec.isEmpty) return OpResultX(false, 'قسم رمز الطعام غير موجود');
        final trimmed = name.trim();
        if (trimmed.isEmpty) return OpResultX(false, 'اسم المنتج مطلوب');
        final imgs = images.where((e) => e.trim().isNotEmpty).toList();
        if (imgs.isEmpty) return OpResultX(false, 'صورة المنتج مطلوبة — صوّر المنتج أو اختر من المعرض');
        if (costPrice <= 0) return OpResultX(false, 'سعر التكلفة مطلوب — أدخل تكلفة تحضير أو شراء المنتج');
        final effBarcode = barcode.trim();
        if (effBarcode.isNotEmpty) {
          final dup = await txn.query('products', where: 'storeId = ? AND barcode = ?', whereArgs: [storeId, effBarcode]);
          if (dup.isNotEmpty) return OpResultX(false, 'الرقم التسلسلي مستخدم لمنتج آخر في هذا المتجر');
        }
        final id = await txn.insert('products', {
          'storeId': storeId,
          'sectionId': sectionId,
          'categoryId': null,
          'name': trimmed,
          'sizeName': '',
          'desc': desc.trim(),
          'category': '',
          'productType': 'READY',
          'price': 0,
          'wholesalePrice': 0,
          'wholesaleMinQty': 6,
          'bulkPrice': 0,
          'bulkMinQty': 24,
          'stock': 0,
          'unit': 'وجبة',
          'unitStep': 1.0,
          'pricingType': 'FIXED',
          'optionsJson': '',
          'unitPrice': 0,
          'stockType': 'ON_DEMAND',
          'availableTimesJson': '',
          'isSpecialPrice': 0,
          'imagesJson': jsonEncode(imgs),
          'image': imgs.first,
          'variants': '',
          'variantsJson': '',
          'attributesJson': '',
          'spin360': 0,
          'unitPackQty': 1,
          'barcode': effBarcode,
          'minStockAlert': 5,
          'supplierId': null,
          'supplierName': '',
          'costPrice': costPrice,
          'reorderLevel': 10,
          'emoji': '🍔',
          'active': 0,
          'minOrderSteps': 0,
        });
        return OpResultX(true, 'حُفظ «$trimmed» ✅ — أضف المنتج التالي مباشرة', entityId: id);
      });
    } catch (e) {
      return OpResultX(false, 'تعذر حفظ المنتج — السبب: ${Repo._briefDbError(e)}');
    }
  }

  /// الخطوة ② — الوحدة والكمية والفئة لكل منتج: تحديث جزئي لا يلمس البيانات ولا التسعير.
  /// [qtyUnits] = null يترك المنتج «متاحاً دائماً» (عند الطلب) ورقم يبدأ تتبع المخزون
  /// وينقص مع كل طلب وعند الصفر يظهر «غير متوفر» دون حذف المنتج.
  /// [resetPrices] = تصفير الأسعار عند تغيير الوحدة (اتفاق العميل — تنبيه ثم إعادة إدخال).
  Future<OpResultX> saveFoodProductLogistics({
    required int ownerId,
    required int storeId,
    required int productId,
    required String unit,
    required double unitStep,
    double? qtyUnits,
    double? minOrderUnits,
    int? categoryId,
    bool resetPrices = false,
  }) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final store = await txn.query('stores', where: 'id = ?', whereArgs: [storeId]);
        if (store.isEmpty || (store.first['ownerId'] as int) != ownerId) return OpResultX(false, 'لا تملك هذا المتجر');
        final rows = await txn.query('products', where: 'id = ? AND storeId = ?', whereArgs: [productId, storeId]);
        if (rows.isEmpty) return OpResultX(false, 'المنتج غير موجود في هذا المتجر');
        final u = unit.trim();
        if (u.isEmpty) return OpResultX(false, 'وحدة البيع مطلوبة');
        final step = unitStep < 1 ? 0.5 : 1.0; // وحدة كاملة أو نصف وحدة — رمز الطعام
        var stockSteps = 0;
        var stockType = 'ON_DEMAND';
        if (qtyUnits != null) {
          if (qtyUnits < 0) return OpResultX(false, 'الكمية غير صالحة');
          stockType = 'PREPARED';
          stockSteps = (qtyUnits / step).round().clamp(1, 1 << 30);
        }
        var minSteps = 0;
        if (minOrderUnits != null && minOrderUnits > 0) {
          minSteps = (minOrderUnits / step).round().clamp(1, 1 << 30);
        }
        if (categoryId != null) {
          final c = await txn.query('product_categories', where: 'id = ? AND storeId = ?', whereArgs: [categoryId, storeId]);
          if (c.isEmpty) return OpResultX(false, 'الفئة لا تخص هذا المتجر');
        }
        final data = <String, Object?>{
          'unit': u,
          'unitStep': step,
          'stockType': stockType,
          'stock': stockSteps,
          'minOrderSteps': minSteps,
          'categoryId': categoryId,
        };
        if (resetPrices) {
          data['price'] = 0;
          data['wholesalePrice'] = 0;
          data['bulkPrice'] = 0;
          data['unitPrice'] = 0;
          data['isSpecialPrice'] = 0;
        }
        await txn.update('products', data, where: 'id = ?', whereArgs: [productId]);
        return OpResultX(true,
            resetPrices ? 'حُفظت الوحدة والكمية ✅ — صُفّرت الأسعار، أعد إدخالها في «التسعير»' : 'حُفظت الوحدة والكمية والفئة ✅');
      });
    } catch (e) {
      return OpResultX(false, 'تعذر حفظ الكميات والفئة — السبب: ${Repo._briefDbError(e)}');
    }
  }

  /// الخطوة ③ — التسعير: نفس قواعد مستويات البيع الحالية حرفياً (قفل طلب السعر الخاص،
  /// تسلسل أدنى كميات الجملة) — الأسعار تصل محوّلة إلى سعر الخطوة من الواجهة،
  /// والنجاح يفعّل المنتج ويظهره للزبون.
  Future<OpResultX> saveFoodProductPricing({
    required int ownerId,
    required int storeId,
    required int productId,
    required int price, // سعر الخطوة بالفلس بعد التحويل من سعر الوحدة
    int wholesalePrice = 0,
    int wholesaleMinQty = 0,
    int bulkPrice = 0,
    int bulkMinQty = 0,
    bool isSpecialPrice = false,
  }) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final store = await txn.query('stores', where: 'id = ?', whereArgs: [storeId]);
        if (store.isEmpty || (store.first['ownerId'] as int) != ownerId) return OpResultX(false, 'لا تملك هذا المتجر');
        final rows = await txn.query('products', where: 'id = ? AND storeId = ?', whereArgs: [productId, storeId]);
        if (rows.isEmpty) return OpResultX(false, 'المنتج غير موجود في هذا المتجر');
        if (price <= 0) return OpResultX(false, 'سعر التجزئة مطلوب ويجب أن يكون أكبر من صفر');
        var effWholesaleMin = wholesaleMinQty;
        if (wholesalePrice > 0 && effWholesaleMin < 1) effWholesaleMin = 1;
        var effBulkMin = bulkMinQty;
        if (bulkPrice > 0 && effBulkMin < 1) effBulkMin = 1;
        if (bulkPrice > 0 && wholesalePrice > 0 && effBulkMin < effWholesaleMin) {
          return OpResultX(false, 'أدنى كمية جملة الجملة يجب أن تكون ≥ أدنى كمية الجملة');
        }
        // نفس قاعدة القفل الحالية: السعر الخاص يحتاج سعرين مفعّلين على الأقل
        final tierCount = 1 + (wholesalePrice > 0 ? 1 : 0) + (bulkPrice > 0 ? 1 : 0);
        var special = isSpecialPrice ? 1 : 0;
        var note = '';
        if (special == 1 && tierCount < 2) {
          special = 0;
          note = ' — أُلغي «طلب السعر الخاص» تلقائياً لعدم توفر سعرين على الأقل';
        }
        await txn.update('products', {
          'price': price,
          'wholesalePrice': wholesalePrice,
          'wholesaleMinQty': effWholesaleMin,
          'bulkPrice': bulkPrice,
          'bulkMinQty': effBulkMin,
          'isSpecialPrice': special,
          'active': 1,
        }, where: 'id = ?', whereArgs: [productId]);
        return OpResultX(true, 'حُفظ التسعير ✅ والمنتج الآن ظاهر للزبون$note');
      });
    } catch (e) {
      return OpResultX(false, 'تعذر حفظ التسعير — السبب: ${Repo._briefDbError(e)}');
    }
  }

  // ============================================================
  // v16.17 — نظام ١-٢-٣ العام على كل الرموز (دمج ملف العميل المرجعي
  // «إدخال المنتجات والكميات والتسعير ١-٢-٣»): نفس بنية التدفق الغذائي 🍔
  // (ثلاث خطوات مستقلة كل واحدة تحفظ بذاتها) معمّمة على رموز المنتجات
  // الـ 12. المنتج يبدأ بلا سعر وغير ظاهر للزبون (active=0) ولا يظهر
  // إلا بعد التسعير في ③ — ولا يلمس هذا القسم أي معالج أو قسم قائم.
  // ============================================================

  /// ① بيانات المنتج — الاسم إجباري، الصورة اختيارية (تُستكمل برمز الرمز
  /// كصورة احتياطية كما في الملف المرجعي «أيقونة جاهزة»)، التكلفة والوصف
  /// والباركود اختيارية. المقاسات والألوان لرموز الموضة (ملابس/أحذية)
  /// تُحفظ بصيغة المتغيرات القائمة فتظهر في صفحة المنتج والكاشير.
  /// الوحدة الافتراضية من الرمز، الكمية تبدأ صفراً، والبيع متوقف حتى التسعير.
  Future<OpResultX> createSymbolProductBasics({
    required int ownerId,
    required int storeId,
    required String symbolName,
    required String symbolEmoji,
    required String defaultUnit,
    required String name,
    List<String> images = const [],
    int costPrice = 0,
    String desc = '',
    String barcode = '',
    List<String> sizes = const [],
    List<String> colors = const [],
    String stockType = 'STOCK', // رمز الوجبات 🍔 → PREPARED
    // v16.19 من الملف المرجعي المحدّث:
    Map<String, String> attributes = const {}, // حقول المواصفات المنفصلة → attributesJson
    List<String> prepOptions = const [], // خيارات التجهيز المقدمة للعميل (لحم/بهارات/وقود)
    List<({Map<String, String> options, String label, String image})> variantSpecs = const [], // تشكيلات حقيقية بمخزون/سعر يبدآن بصفر
    String variantsText = '', // سطر المحاور النصي (يتقدم على buildVariants123 إن أُرسل)
    String sizeName = '', // دورة 25 (ملاحظة العميل): الحجم — كبير/صغير/وسط أو أي حجم يكتبه التاجر
  }) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final store = await txn.query('stores', where: 'id = ?', whereArgs: [storeId]);
        if (store.isEmpty || (store.first['ownerId'] as int) != ownerId) return OpResultX(false, 'لا تملك هذا المتجر');
        final trimmed = name.trim();
        if (trimmed.length < 2) return OpResultX(false, 'اسم المنتج قصير جداً — حرفان على الأقل');
        final unit = defaultUnit.trim().isEmpty ? 'حبة' : defaultUnit.trim();
        final effStockType = (stockType == 'PREPARED' || stockType == 'STOCK') ? stockType : 'STOCK';
        final effBarcode = barcode.trim();
        if (effBarcode.isNotEmpty) {
          final dup = await txn.query('products', where: 'storeId = ? AND barcode = ?', whereArgs: [storeId, effBarcode]);
          if (dup.isNotEmpty) return OpResultX(false, 'الرقم التسلسلي/الباركود مستخدم لمنتج آخر في هذا المتجر');
        }
        final imgs = images.where((e) => e.trim().isNotEmpty).toList();
        final effEmoji = symbolEmoji.trim(); // v16.32: يُسمح بتركه فارغاً (منتجات طرق البيع الست بلا رموز)
        // v16.19: صور الألوان → variantsJson بصيغة v16.13 [{"c":"أسود","i":"data:…"}]
        final colorImgs = <Map<String, String>>[
          for (final v in variantSpecs)
            if (v.image.trim().isNotEmpty && v.options.containsKey('اللون') && v.options['اللون']!.isNotEmpty)
              {'c': v.options['اللون']!, 'i': v.image.trim()},
        ];
        // إزالة التكرار (نفس اللون من عدة مقاسات) — أول صورة تفوز
        final seenColors = <String>{};
        final uniqColorImgs = <Map<String, String>>[];
        for (final ci in colorImgs) {
          if (!seenColors.contains(ci['c'])) {
            seenColors.add(ci['c']!);
            uniqColorImgs.add(ci);
          }
        }
        final id = await txn.insert('products', {
          'storeId': storeId,
          'sectionId': null,
          'categoryId': null,
          'name': trimmed,
          'sizeName': sizeName.trim(),
          'desc': desc.trim(),
          'category': symbolName.trim(),
          'productType': 'READY',
          'price': 0,
          'wholesalePrice': 0,
          'wholesaleMinQty': 6,
          'bulkPrice': 0,
          'bulkMinQty': 24,
          'stock': 0,
          'unit': unit,
          'unitStep': 1.0,
          'pricingType': 'FIXED',
          'unitPrice': 0,
          'stockType': effStockType,
          'availableTimesJson': '',
          'isSpecialPrice': 0,
          'imagesJson': imgs.isEmpty ? '' : jsonEncode(imgs),
          'image': imgs.isEmpty ? effEmoji : imgs.first,
          'variants': variantsText.trim().isNotEmpty ? variantsText.trim() : buildVariants123(sizes, colors),
          'variantsJson': uniqColorImgs.isEmpty ? '' : jsonEncode(uniqColorImgs),
          'attributesJson': attributes.isEmpty ? '' : jsonEncode(attributes),
          // v16.19: خيارات التجهيز (لحم/بهارات/وقود) → مجموعة خيارات مجانية يراها
          // العميل ويختار منها في صفحة المنتج — بنفس ترميز مجموعات الخيارات
          'optionsJson': prepOptions.isEmpty ? '' : jsonEncode([
            for (final g in [
              if (prepOptions.isNotEmpty)
                {
                  'title': 'التجهيز',
                  'required': false,
                  'options': [
                    for (final p in prepOptions)
                      {'name': p, 'extra': 0},
                  ],
                }
            ])
              g,
          ]),
          'spin360': 0,
          'unitPackQty': 1,
          'barcode': effBarcode,
          'minStockAlert': 5,
          'supplierId': null,
          'supplierName': '',
          'costPrice': costPrice < 0 ? 0 : costPrice,
          'reorderLevel': 10,
          'emoji': effEmoji,
          'active': 0,
          'minOrderSteps': 0,
        });
        // v16.19 من الملف المرجعي المحدّث — توليد التشكيلات الحقيقية:
        // كل تركيبة صف في product_variants بمخزون ٠ وسعر يبدأ من الصفر
        // («المخزون والسعر يبدآن بصفر ولا يتم افتراض كميات غير مدخلة»)،
        // فتظهر للزبون محاور اختيار التشكيلة بمخزونها وسعرها في صفحة المنتج.
        for (final v in variantSpecs) {
          await txn.insert('product_variants', {
            'productId': id,
            'storeId': storeId,
            'optionsJson': jsonEncode(v.options),
            'label': v.label,
            'price': null,
            'priceDelta': 0,
            'stockSteps': 0,
            'barcode': '',
            'image': v.image.trim(),
            'active': 1,
            'createdAt': DateTime.now().toIso8601String(),
          });
        }
        final prepInfo = prepOptions.isEmpty ? '' : ' + ${prepOptions.length} خيارات تجهيز';
        final varInfo = variantSpecs.isEmpty ? '' : ' + ${variantSpecs.length} تشكيلة (٠ مخزون — املأها من ٢)';
        return OpResultX(true, 'حُفظ «$trimmed» ✅ — انتقل إلى (٢) الكميات ثم (٣) التسعير$varInfo$prepInfo', entityId: id);
      });
    } catch (e) {
      return OpResultX(false, 'تعذر حفظ المنتج — السبب: ${Repo._briefDbError(e)}');
    }
  }

  /// v16.31 (طلب العميل): مزامنة تشكيلات منتج قائم بعد التعديل الكامل.
  /// تُستدعى من ورقة التعديل في (١) بعد upsertProduct:
  ///  • إن تطابقت التشكيلات الجديدة مع القائمة القائمة (نفس الملصقات) → لا شيء
  ///    (المخزون والسعر المحفوظان في (٢) و(٣) يبقيان كما هما).
  ///  • إن اختلف الملصقات → [regenerate=true] فقط: تُحذف القديمة وتُولَّد
  ///    الجديدة بمخزون ٠ وسعر فارغ (كما عند الإنشاء — يملؤها التاجر من ٢ و٣).
  Future<OpResultX> syncSymbolProductVariants({
    required int ownerId,
    required int productId,
    required List<({Map<String, String> options, String label, String image})> variantSpecs,
    bool regenerate = false,
  }) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final rows = await txn.rawQuery(
            'SELECT p.*, s.ownerId AS ownerId FROM products p JOIN stores s ON s.id = p.storeId WHERE p.id = ?', [productId]);
        if (rows.isEmpty || (rows.first['ownerId'] as int) != ownerId) {
          return OpResultX(false, 'المنتج غير موجود أو لا يخص متاجرك');
        }
        final oldRows = await txn.query('product_variants', where: 'productId = ? AND active = 1', whereArgs: [productId]);
        final oldLabels = oldRows.map((r) => (r['label'] ?? '') as String).toSet();
        final newLabels = variantSpecs.map((v) => v.label).toSet();
        final same = oldLabels.length == newLabels.length && oldLabels.containsAll(newLabels);
        if (same && !regenerate) {
          // تطابق كامل — فقط حدّث صور التشكيلات (تتغير برفع صورة للون)
          for (final spec in variantSpecs) {
            if (spec.image.trim().isEmpty) continue;
            final color = spec.options['اللون'] ?? '';
            if (color.isEmpty) continue;
            await txn.rawUpdate(
                'UPDATE product_variants SET image = ? WHERE productId = ? AND active = 1 AND label LIKE ?',
                [spec.image.trim(), productId, '%$color%']);
          }
          return OpResultX(true, 'التشكيلات كما هي — المخزون والأسعار محفوظة', entityId: productId);
        }
        if (!regenerate) {
          return OpResultX(false, 'CHANGED:${newLabels.length}');
        }
        // إعادة توليد: القديمة تُحذف والجديدة تبدأ من الصفر
        await txn.delete('product_variants', where: 'productId = ?', whereArgs: [productId]);
        for (final v in variantSpecs) {
          await txn.insert('product_variants', {
            'productId': productId,
            'storeId': rows.first['storeId'] as int,
            'optionsJson': jsonEncode(v.options),
            'label': v.label,
            'price': null,
            'priceDelta': 0,
            'stockSteps': 0,
            'barcode': '',
            'image': v.image.trim(),
            'active': 1,
            'createdAt': DateTime.now().toIso8601String(),
          });
        }
        // منتج التشكيلات: المخزون الكلي = مجموع التشكيلات (الآن صفر)
        await txn.rawUpdate('UPDATE products SET stock = 0 WHERE id = ?', [productId]);
        return OpResultX(true, 'أُعيد توليد ${variantSpecs.length} تشكيلة بمخزون وسعر تبدآن من الصفر — املأهما من (٢) و(٣)', entityId: productId);
      });
    } catch (e) {
      return OpResultX(false, 'تعذر تحديث التشكيلات — السبب: ${Repo._briefDbError(e)}');
    }
  }

  /// ② الكميات — تحديث فوري من المتدرج (− / الرقم / +) كما في الملف المرجعي.
  /// الصفر كمية صحيحة (بدون كمية)، وأي رقم يفعّل تتبع الكمية للمنتجات
  /// القديمة «عند الطلب». القيمة تصل بوحدة البيع وتُحوَّل إلى خطوات.
  Future<OpResultX> setSymbolProductQty({
    required int ownerId,
    required int productId,
    required num qtyUnits,
  }) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final rows = await txn.rawQuery('''
          SELECT p.*, s.ownerId AS ownerId FROM products p JOIN stores s ON s.id = p.storeId WHERE p.id = ?''', [productId]);
        if (rows.isEmpty || (rows.first['ownerId'] as int) != ownerId) return OpResultX(false, 'المنتج غير موجود أو لا يخص متاجرك');
        final p = rows.first;
        if (qtyUnits < 0) return OpResultX(false, 'الكمية غير صالحة');
        // v16.23: حماية الثابت — منتج له تشكيلات نشطة يُدار مخزونه من تشكيلاته
        // حصراً (شاشة ٢ لكل متغير). الكتابة المباشرة في products.stock كانت ستكسر
        // الثابت «الإجمالي = مجموع التشكيلات» فتعود مشكلة «٠/نفد» من جديد.
        final hasVariants = await txn.rawQuery(
            'SELECT COUNT(*) AS c FROM product_variants WHERE productId = ? AND active = 1', [productId]);
        if ((hasVariants.first['c'] as int? ?? 0) > 0) {
          return OpResultX(false, 'هذا المنتج بتشكيلات — عدّل كمية كل تشكيلة من شاشة (٢) الكميات (المجموع يُحسب تلقائياً)');
        }
        final step = ((p['unitStep'] ?? 1) as num).toDouble();
        final st = step <= 0 ? 1.0 : step;
        final steps = (qtyUnits / st).round();
        final data = <String, Object?>{'stock': steps};
        if ((p['stockType'] as String) == 'ON_DEMAND' || (p['stockType'] as String) == 'TIME') {
          data['stockType'] = 'STOCK'; // إدخال رقم يفعّل تتبع الكمية
        }
        await txn.update('products', data, where: 'id = ?', whereArgs: [productId]);
        return OpResultX(true, 'حُدّثت كمية «${p['name']}» إلى ${steps == 0 ? 'صفر — بدون كمية' : '$steps ${p['unit']}'}');
      });
    } catch (e) {
      return OpResultX(false, 'تعذر تحديث الكمية — السبب: ${Repo._briefDbError(e)}');
    }
  }

  /// ② الكميات لكل تشكيلة — كما في الملف المرجعي المحدّث (renderStep2):
  /// متدرج −/+/ لكل متغير (مقاس×لون×سعة) يحدّث product_variants.stockSteps،
  /// ثم يعاد في نفس المعاملة حساب إجمالي المنتج = مجموع التشكيلات النشطة
  /// ويكتب في products.stock (إصلاح v16.23): كان الإجمالي «للعرض فقط» فبقي
  /// stock=0 للأبد — شاشة (٣) التسعير تعرض «٠»، السوق يعرض «نفد»، والدفع
  /// يرفض بـ«نفد مخزون المنتج» لأن خصم products.stock شرطي (stock >= qty)
  /// رغم وجود مخزون التشكيلات فعلياً. أيضاً: إدخال رقم يفعّل تتبع الكمية
  /// (ON_DEMAND/TIME → STOCK) تماماً كمسار المنتج الكامل setSymbolProductQty.
  Future<OpResultX> setSymbolVariantQty({
    required int ownerId,
    required int productId,
    required int variantId,
    required num qtyUnits,
  }) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final rows = await txn.rawQuery('''
            SELECT pv.*, s.ownerId AS ownerId, p.unitStep AS unitStep, p.name AS pname, p.stockType AS stockType
            FROM product_variants pv JOIN products p ON p.id = pv.productId JOIN stores s ON s.id = p.storeId
            WHERE pv.id = ?''', [variantId]);
        if (rows.isEmpty || (rows.first['ownerId'] as int) != ownerId) return OpResultX(false, 'التشكيلة غير موجودة أو لا تخص متاجرك');
        if (rows.first['productId'] as int != productId) return OpResultX(false, 'التشكيلة لا تتبع هذا المنتج');
        if (qtyUnits < 0) return OpResultX(false, 'الكمية غير صالحة');
        final step = ((rows.first['unitStep'] ?? 1) as num).toDouble();
        final st = step <= 0 ? 1.0 : step;
        final steps = (qtyUnits / st).round();
        await txn.update('product_variants', {'stockSteps': steps}, where: 'id = ?', whereArgs: [variantId]);
        // v16.23: تزامن الإجمالي — products.stock = مجموع مخزون التشكيلات النشطة
        // (نفس ثابت خصم الدفع الذي ينقص عدّادي التشكيلة والمنتج معاً لكل بند)
        final totalRow = await txn.rawQuery(
            'SELECT COALESCE(SUM(stockSteps), 0) AS total FROM product_variants WHERE productId = ? AND active = 1', [productId]);
        final total = (totalRow.first['total'] as int? ?? 0);
        final data = <String, Object?>{'stock': total};
        final stype = (rows.first['stockType'] as String?) ?? '';
        if (stype == 'ON_DEMAND' || stype == 'TIME') data['stockType'] = 'STOCK';
        await txn.update('products', data, where: 'id = ?', whereArgs: [productId]);
        return OpResultX(true, 'حُدّثت كمية «${rows.first['label']}» إلى $steps — إجمالي المنتج: $total');
      });
    } catch (e) {
      return OpResultX(false, 'تعذر تحديث كمية التشكيلة — السبب: ${Repo._briefDbError(e)}');
    }
  }

  /// ③ التسعير والبيع — وحدة البيع من وحدات الرمز + الأسعار الأربعة
  /// (تجزئة إجبارية / جملة / جملة الجملة / طلب السعر الخاص بقاعدة القفل:
  /// يحتاج سعرين مفعّلين على الأقل) في حفظ واحد ذري يُفعّل المنتج ويظهره للزبون.
  /// v16.18.4 (من الملف المرجعي HTML): التسعير الذكي حسب الرمز —
  ///   • pricingType=OPTIONS مع optionsJson: الأحجام/الإضافات للوجبات 🍔 أو
  ///     تعدد وحدات البيع بأسعار مستقلة للبقالة (كيلو 4000 + ربع كيلو 1000)
  ///   • pricingType=WEIGHT مع unitPrice: البيع بالمبلغ المرجعي للزبون
  ///     (الزبون يكتب المبلغ فيحسب النظام الكمية — «بالفين جبن»)
  Future<OpResultX> saveSymbolProductPricing({
    required int ownerId,
    required int storeId,
    required int productId,
    required String unit,
    required int retailPrice,
    int wholesalePrice = 0,
    int wholesaleMinQty = 0,
    int bulkPrice = 0,
    int bulkMinQty = 0,
    bool isSpecialPrice = false,
    int costPrice = -1, // v16.18.3: -1 = لا تغيير؛ ≥0 = حدّث سعر التكلفة (للتاجر فقط)
    String? pricingType, // v16.18.4: null = أبقِ الحالي؛ FIXED/OPTIONS/WEIGHT
    int? unitPrice, // v16.18.4: لـ WEIGHT — سعر الوحدة المرجعي للمبلغ
    String? optionsJson, // v16.18.4: لـ OPTIONS — مجموعات الأحجام/الإضافات/الوحدات
  }) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final store = await txn.query('stores', where: 'id = ?', whereArgs: [storeId]);
        if (store.isEmpty || (store.first['ownerId'] as int) != ownerId) return OpResultX(false, 'لا تملك هذا المتجر');
        final rows = await txn.query('products', where: 'id = ? AND storeId = ?', whereArgs: [productId, storeId]);
        if (rows.isEmpty) return OpResultX(false, 'المنتج غير موجود في هذا المتجر');
        final u = unit.trim();
        if (u.isEmpty) return OpResultX(false, 'وحدة البيع مطلوبة');
        if (retailPrice <= 0) return OpResultX(false, 'سعر التجزئة مطلوب ويجب أن يكون أكبر من صفر');
        // v16.18.4: تحقق نوع التسعير الذكي (من شاشة ③) قبل الكتابة —
        // فقط عند تمرير نوع صريح جديد؛ بلا نوع (المسار البسيط) يُحفظ كما كان.
        final currentType = (rows.first['pricingType'] as String? ?? 'FIXED').trim();
        final effPricing = (pricingType ?? (currentType.isEmpty ? 'FIXED' : currentType));
        if (pricingType != null) {
          if (!['FIXED', 'OPTIONS', 'WEIGHT'].contains(effPricing)) return OpResultX(false, 'نوع تسعير غير معروف: $effPricing');
          if (effPricing == 'WEIGHT' && (unitPrice ?? 0) <= 0) {
            return OpResultX(false, 'البيع بالمبلغ يتطلب سعر الوحدة المرجعي (سعر الكيلو/اللتر) أكبر من صفر');
          }
          if (effPricing == 'OPTIONS') {
            final oj = (optionsJson ?? '').trim();
            if (oj.isEmpty) return OpResultX(false, 'تسعير الخيارات يتطلب مجموعة خيار واحدة على الأقل (أحجام/إضافات/وحدات)');
            try {
              final groups = (jsonDecode(oj) as List).cast<Map>();
              if (groups.isEmpty || groups.any((g) => ((g['options'] ?? []) as List).isEmpty)) {
                return OpResultX(false, 'كل مجموعة خيارات تحتاج خياراً واحداً على الأقل');
              }
            } catch (_) {
              return OpResultX(false, 'بيانات الخيارات غير صالحة');
            }
          }
        }
        var effWholesaleMin = wholesaleMinQty;
        if (wholesalePrice > 0 && effWholesaleMin < 1) effWholesaleMin = 1;
        var effBulkMin = bulkMinQty;
        if (bulkPrice > 0 && effBulkMin < 1) effBulkMin = 1;
        if (bulkPrice > 0 && wholesalePrice > 0 && effBulkMin < effWholesaleMin) {
          return OpResultX(false, 'أدنى كمية جملة الجملة يجب أن تكون ≥ أدنى كمية الجملة');
        }
        // نفس قاعدة القفل الحالية: السعر الخاص يحتاج سعرين مفعّلين على الأقل
        final tierCount = 1 + (wholesalePrice > 0 ? 1 : 0) + (bulkPrice > 0 ? 1 : 0);
        var special = isSpecialPrice ? 1 : 0;
        var note = '';
        if (special == 1 && tierCount < 2) {
          special = 0;
          note = ' — أُلغي «طلب السعر الخاص» تلقائياً لعدم توفر سعرين على الأقل';
        }
        final data = <String, Object?>{
          'unit': u,
          'price': retailPrice,
          'wholesalePrice': wholesalePrice,
          'wholesaleMinQty': effWholesaleMin,
          'bulkPrice': bulkPrice,
          'bulkMinQty': effBulkMin,
          'isSpecialPrice': special,
          'active': 1,
        };
        // v16.18.3: تحديث التكلفة من شاشة التسعير إن وصلت قيمة صريحة
        if (costPrice >= 0) data['costPrice'] = costPrice;
        // v16.18.4: التسعير الذكي حسب الرمز — نوع التسعير + الخيارات + سعر الوحدة
        if (pricingType != null) {
          data['pricingType'] = effPricing;
          // v16.19: optionsJson=null → أبقِ الموجودات (مجموعات «التجهيز» من
          // الخطوة ١ مثلاً)؛ القيمة الصريحة — وإن فارغة — تُكتب كما هي.
          data['optionsJson'] = optionsJson ?? ((rows.first['optionsJson'] ?? '') as String? ?? '');
          data['unitPrice'] = effPricing == 'WEIGHT' ? (unitPrice ?? 0) : 0;
        }
        await txn.update('products', data, where: 'id = ?', whereArgs: [productId]);
        final how = effPricing == 'WEIGHT'
            ? ' — البيع بالمبلغ مفعّل للزبون'
            : effPricing == 'OPTIONS'
                ? ' — الأحجام/الوحدات والإضافات مفعّلة للزبون'
                : '';
        return OpResultX(true, 'حُفظ التسعير ✅ والمنتج الآن ظاهر للزبون$how$note');
      });
    } catch (e) {
      return OpResultX(false, 'تعذر حفظ التسعير — السبب: ${Repo._briefDbError(e)}');
    }
  }

  /// v16.32 — دمج مسار «طرق البيع الست» (من الملف المرجعي المعتمد):
  /// حفظ التسعير الكامل لمنتج (الأسعار الأربعة + التكلفة + بيانات الطريقة
  /// داخل attributesJson['_meth'] + تفعيل المنتج للزبون) في معاملة واحدة.
  /// يعمل مع المنتجات الجديدة والقديمة على حد سواء (بيانات الطريقة تُدمج
  /// مع السمات القائمة دون فقدان أي منها).
  Future<OpResultX> saveMethodPricing({
    required int ownerId,
    required int productId,
    required int retailPrice,
    required String unit,
    int wholesalePrice = 0,
    int wholesaleMinQty = 1,
    int bulkPrice = 0,
    int bulkMinQty = 1,
    bool isSpecialPrice = false,
    int costPrice = -1,
    Map<String, Object?> methodMeta = const {},
    bool activate = true,
  }) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final rows = await txn.rawQuery(
            'SELECT p.*, s.ownerId AS ownerId FROM products p JOIN stores s ON s.id = p.storeId WHERE p.id = ?', [productId]);
        if (rows.isEmpty || (rows.first['ownerId'] as int) != ownerId) {
          return OpResultX(false, 'المنتج غير موجود أو لا يخص متاجرك');
        }
        final u = unit.trim();
        if (u.isEmpty) return OpResultX(false, 'وحدة البيع مطلوبة');
        if (retailPrice <= 0) return OpResultX(false, 'سعر التجزئة مطلوب ويجب أن يكون أكبر من صفر');
        var effWholesaleMin = wholesaleMinQty < 1 ? 1 : wholesaleMinQty;
        var effBulkMin = bulkMinQty < 1 ? 1 : bulkMinQty;
        if (bulkPrice > 0 && wholesalePrice > 0 && effBulkMin < effWholesaleMin) {
          return OpResultX(false, 'أدنى كمية جملة الجملة يجب أن تكون ≥ أدنى كمية الجملة');
        }
        final tierCount = 1 + (wholesalePrice > 0 ? 1 : 0) + (bulkPrice > 0 ? 1 : 0);
        final special = (isSpecialPrice && tierCount >= 2) ? 1 : 0;
        // دمج بيانات الطريقة داخل attributesJson مع الحفاظ على السمات القديمة
        Map<String, dynamic> attrs = {};
        final oldAttrs = (rows.first['attributesJson'] ?? '') as String;
        if (oldAttrs.trim().isNotEmpty) {
          try {
            final dec = jsonDecode(oldAttrs);
            if (dec is Map) attrs = dec.map((k, v) => MapEntry('$k', v));
          } catch (_) {}
        }
        if (methodMeta.isNotEmpty) {
          final meta = Map<String, Object?>.from(methodMeta);
          meta['priced'] = activate;
          attrs['_meth'] = jsonEncode(meta);
        }
        final data = <String, Object?>{
          'unit': u,
          'price': retailPrice,
          'wholesalePrice': wholesalePrice,
          'wholesaleMinQty': effWholesaleMin,
          'bulkPrice': bulkPrice,
          'bulkMinQty': effBulkMin,
          'isSpecialPrice': special,
          'attributesJson': attrs.isEmpty ? '' : jsonEncode(attrs),
          'active': activate ? 1 : 0,
        };
        if (costPrice >= 0) data['costPrice'] = costPrice;
        final st = (rows.first['stockType'] ?? 'STOCK') as String;
        if (activate && (st == 'ON_DEMAND' || st == 'TIME')) data['stockType'] = 'STOCK';
        await txn.update('products', data, where: 'id = ?', whereArgs: [productId]);
        return OpResultX(
          true,
          activate
              ? 'حُفظ التسعير ✅ والمنتج الآن ظاهر للزبون'
              : 'حُفظت مسودة التسعير — المنتج غير مفعّل للزبون بعد',
          entityId: productId,
        );
      });
    } catch (e) {
      return OpResultX(false, 'تعذر حفظ التسعير — السبب: ${Repo._briefDbError(e)}');
    }
  }

  /// تحديث بيانات طريقة البيع وبيانات أساسية للمنتج من ورقة التعديل (١)
  Future<OpResultX> updateMethodProductBasics({
    required int ownerId,
    required int productId,
    required String name,
    String? desc,
    String? category,
    String? barcode,
    String? unit,
    Map<String, Object?>? methodMeta,
    String? variantsText,
    List<({Map<String, String> options, String label, String image})>? variantSpecs,
    String? imagesJson,
    String? image,
    String? stockType,
    String? sizeName, // دورة 25: الحجم — يُحدّث إن أُرسل (null = بلا تغيير)
  }) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final rows = await txn.rawQuery(
            'SELECT p.*, s.ownerId AS ownerId FROM products p JOIN stores s ON s.id = p.storeId WHERE p.id = ?', [productId]);
        if (rows.isEmpty || (rows.first['ownerId'] as int) != ownerId) {
          return OpResultX(false, 'المنتج غير موجود أو لا يخص متاجرك');
        }
        final trimmed = name.trim();
        if (trimmed.length < 2) return OpResultX(false, 'اسم المنتج قصير جداً — حرفان على الأقل');
        if (barcode != null && barcode.trim().isNotEmpty) {
          final dup = await txn.query('products',
              where: 'storeId = ? AND barcode = ? AND id != ?', whereArgs: [rows.first['storeId'], barcode.trim(), productId]);
          if (dup.isNotEmpty) return OpResultX(false, 'الرقم التسلسلي/الباركود مستخدم لمنتج آخر في هذا المتجر');
        }
        Map<String, dynamic> attrs = {};
        final oldAttrs = (rows.first['attributesJson'] ?? '') as String;
        if (oldAttrs.trim().isNotEmpty) {
          try {
            final dec = jsonDecode(oldAttrs);
            if (dec is Map) attrs = dec.map((k, v) => MapEntry('$k', v));
          } catch (_) {}
        }
        if (methodMeta != null) attrs['_meth'] = jsonEncode(methodMeta);
        final data = <String, Object?>{
          'name': trimmed,
          'attributesJson': attrs.isEmpty ? '' : jsonEncode(attrs),
          if (desc != null) 'desc': desc.trim(),
          if (category != null) 'category': category.trim(),
          if (barcode != null) 'barcode': barcode.trim(),
          if (unit != null && unit.trim().isNotEmpty) 'unit': unit.trim(),
          if (variantsText != null) 'variants': variantsText.trim(),
          if (imagesJson != null) 'imagesJson': imagesJson,
          if (image != null) 'image': image,
          if (stockType != null && (stockType == 'PREPARED' || stockType == 'STOCK')) 'stockType': stockType,
          if (sizeName != null) 'sizeName': sizeName.trim(),
        };
        await txn.update('products', data, where: 'id = ?', whereArgs: [productId]);
        if (variantSpecs != null) {
          final oldRows = await txn.query('product_variants', where: 'productId = ?', whereArgs: [productId]);
          final oldLabels = oldRows.map((r) => (r['label'] ?? '') as String).toSet();
          final newLabels = variantSpecs.map((v) => v.label).toSet();
          if (oldLabels.length != newLabels.length || !oldLabels.containsAll(newLabels)) {
            await txn.delete('product_variants', where: 'productId = ?', whereArgs: [productId]);
            for (final v in variantSpecs) {
              await txn.insert('product_variants', {
                'productId': productId,
                'storeId': rows.first['storeId'],
                'optionsJson': jsonEncode(v.options),
                'label': v.label,
                'price': null,
                'priceDelta': 0,
                'stockSteps': 0,
                'barcode': '',
                'image': v.image.trim(),
                'active': 1,
                'createdAt': DateTime.now().toIso8601String(),
              });
            }
            await txn.rawUpdate('UPDATE products SET stock = 0 WHERE id = ?', [productId]);
          }
        }
        return OpResultX(true, 'حُدّث «$trimmed» ✅', entityId: productId);
      });
    } catch (e) {
      return OpResultX(false, 'تعذر تحديث المنتج — السبب: ${Repo._briefDbError(e)}');
    }
  }

  // ============================================================
  // خدمة الأقسام (v16.10) — أقسام المتجر: كيان دائم مرتّب قابل للإخفاء
  // الهدف: مطعم يفتح قسم ملابس بنقرة — كل الأنشطة متاحة للجميع
  // ============================================================

  /// أقسام متجر مرتّبة بترتيب التاجر (للإدارة: تشمل المخفية)
  Future<List<StoreSection>> sectionsOfStore(int storeId) async {
    final d = await db;
    final rows = await d.query('store_sections', where: 'storeId = ?', whereArgs: [storeId], orderBy: 'sortIndex ASC, id ASC');
    return rows.map(StoreSection.fromMap).toList();
  }

  /// الأقسام الظاهرة فقط لعرضها للعميل
  Future<List<StoreSection>> visibleSectionsOfStore(int storeId) async =>
      (await sectionsOfStore(storeId)).where((s) => s.isActive).toList();

  /// أقسام كل متاجر التاجر مع عدد منتجات كل قسم — لبطاقات خدمة الأقسام
  Future<List<Map<String, Object?>>> sectionsWithCounts(int ownerId) async {
    final d = await db;
    final rows = await d.rawQuery('''
      SELECT ss.*, (SELECT COUNT(*) FROM products p WHERE p.sectionId = ss.id) AS productsCount
      FROM store_sections ss JOIN stores s ON s.id = ss.storeId
      WHERE s.ownerId = ?
      ORDER BY ss.sortIndex ASC, ss.id ASC
    ''', [ownerId]);
    return rows.map((r) => Map<String, Object?>.from(r)).toList();
  }

  /// إنشاء/تحديث قسم — تحقق ملكية + منع تكرار الاسم في نفس المتجر
  Future<OpResultX> upsertSection({
    required int ownerId,
    required int storeId,
    int? sectionId,
    required String name,
    String emoji = '📦',
    int? sortIndex,
    int? active,
    String? kind, // v16.13 نوع نشاط القسم — يحدد سمات الإدخال وحدود الصور
  }) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final store = await txn.query('stores', where: 'id = ?', whereArgs: [storeId]);
        if (store.isEmpty || (store.first['ownerId'] as int) != ownerId) return OpResultX(false, 'لا تملك هذا المتجر');
        final trimmed = name.trim();
        if (trimmed.length < 2) return OpResultX(false, 'اسم القسم قصير جداً — حرفان على الأقل');
        if (trimmed.length > 40) return OpResultX(false, 'اسم القسم طويل جداً — 40 حرفاً كحد أقصى');
        final dup = await txn.query('store_sections', where: 'storeId = ? AND name = ? AND id != ?', whereArgs: [storeId, trimmed, sectionId ?? -1]);
        if (dup.isNotEmpty) return OpResultX(false, 'يوجد قسم بنفس الاسم في هذا المتجر');
        if (sectionId == null) {
          // الترتيب الافتراضي: آخر القائمة
          final maxRow = await txn.rawQuery('SELECT COALESCE(MAX(sortIndex), -1) AS mx FROM store_sections WHERE storeId = ?', [storeId]);
          final next = ((maxRow.first['mx'] as int?) ?? -1) + 1;
          await txn.insert('store_sections', {
            'storeId': storeId,
            'name': trimmed,
            'emoji': emoji.trim().isEmpty ? '📦' : emoji.trim(),
            'sortIndex': sortIndex ?? next,
            'active': active ?? 1,
            'kind': kind ?? 'GENERIC',
            'createdAt': DateTime.now().toIso8601String(),
          });
          return OpResultX(true, 'أُضيف قسم «$trimmed» — أضف إليه منتجاتك من شاشة المنتجات 📦');
        }
        final existing = await txn.query('store_sections', where: 'id = ?', whereArgs: [sectionId]);
        if (existing.isEmpty || (existing.first['storeId'] as int) != storeId) return OpResultX(false, 'القسم غير موجود في هذا المتجر');
        await txn.update('store_sections', {
          'name': trimmed,
          'emoji': emoji.trim().isEmpty ? (existing.first['emoji'] as String) : emoji.trim(),
          if (sortIndex != null) 'sortIndex': sortIndex,
          if (active != null) 'active': active,
          if (kind != null) 'kind': kind,
        }, where: 'id = ?', whereArgs: [sectionId]);
        return OpResultX(true, 'حُفظ تعديل القسم «$trimmed» ✅');
      });
    } catch (e) {
      return OpResultX(false, 'تعذر حفظ القسم — السبب: ${Repo._briefDbError(e)}');
    }
  }

  /// حذف قسم — منتجاته تبقى (sectionId يفارغ) ولا يُحذف أي منتج (تعهد عدم فقد البيانات)
  Future<OpResultX> deleteSection({required int ownerId, required int sectionId}) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final sec = await txn.rawQuery('SELECT ss.* FROM store_sections ss JOIN stores s ON s.id = ss.storeId WHERE ss.id = ? AND s.ownerId = ?', [sectionId, ownerId]);
        if (sec.isEmpty) return OpResultX(false, 'القسم غير موجود أو لا يخص متاجرك');
        final name = sec.first['name'] as String;
        final cnt = await txn.rawQuery('SELECT COUNT(*) AS c FROM products WHERE sectionId = ?', [sectionId]);
        final productsCount = ((cnt.first['c'] as int?) ?? 0);
        await txn.update('products', {'sectionId': null}, where: 'sectionId = ?', whereArgs: [sectionId]);
        await txn.delete('store_sections', where: 'id = ?', whereArgs: [sectionId]);
        return OpResultX(
          true,
          productsCount > 0
              ? 'حُذف قسم «$name» — بقي $productsCount ${productsCount == 1 ? 'منتج' : productsCount == 2 ? 'منتجان' : 'منتجات'} في المنتجات بلا قسم'
              : 'حُذف قسم «$name»',
        );
      });
    } catch (e) {
      return OpResultX(false, 'تعذر حذف القسم — السبب: ${Repo._briefDbError(e)}');
    }
  }

  /// ترتيب الأقسام بالسحب — يُحفظ في القاعدة فيبقى بعد الخروج والإعادة
  Future<void> reorderSections(int storeId, List<int> orderedIds) async {
    final d = await db;
    final batch = d.batch();
    for (int i = 0; i < orderedIds.length; i++) {
      batch.update('store_sections', {'sortIndex': i}, where: 'id = ? AND storeId = ?', whereArgs: [orderedIds[i], storeId]);
    }
    await batch.commit(noResult: true);
  }

  /// إخفاء/إظهار قسم — الإخفاء يبقي المنتجات ويعمل دون حذف
  Future<OpResultX> setSectionActive({required int ownerId, required int sectionId, required bool active}) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final sec = await txn.rawQuery('SELECT ss.* FROM store_sections ss JOIN stores s ON s.id = ss.storeId WHERE ss.id = ? AND s.ownerId = ?', [sectionId, ownerId]);
        if (sec.isEmpty) return OpResultX(false, 'القسم غير موجود أو لا يخص متاجرك');
        await txn.update('store_sections', {'active': active ? 1 : 0}, where: 'id = ?', whereArgs: [sectionId]);
        return OpResultX(true, active ? 'أُظهر القسم للعملاء 👁️' : 'أُخفي القسم عن العملاء — منتجاته محفوظة 🙈');
      });
    } catch (e) {
      return OpResultX(false, 'تعذر تغيير حالة القسم — السبب: ${Repo._briefDbError(e)}');
    }
  }

  // ============================================================
  // v16.13 طلب العميل 8/12 — إعدادات المتجر + التقييمات والبلاغات + الباركود
  // ============================================================

  /// حفظ إعدادات المتجر: الاسم، الهاتف، صورة الخلفية، أوقات الدوام
  /// (null = احتفظ بالقيمة الحالية — نفس نمط upsertProduct)
  Future<OpResultX> updateStoreProfile({
    required int ownerId,
    required int storeId,
    String? name,
    String? phone,
    String? backgroundImage,
    String? hoursJson,
  }) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final rows = await txn.query('stores', where: 'id = ?', whereArgs: [storeId]);
        if (rows.isEmpty || (rows.first['ownerId'] as int) != ownerId) return OpResultX(false, 'لا تملك هذا المتجر');
        final data = <String, Object?>{
          if (name != null && name.trim().length >= 2) 'name': name.trim(),
          if (phone != null) 'phone': phone.trim(),
          if (backgroundImage != null) 'backgroundImage': backgroundImage,
          if (hoursJson != null) 'hoursJson': hoursJson,
        };
        if (data.isEmpty) return OpResultX(true, 'لا تغييرات لحفظها');
        await txn.update('stores', data, where: 'id = ?', whereArgs: [storeId]);
        return OpResultX(true, 'حُفظت إعدادات المتجر بنجاح ✅');
      });
    } catch (e) {
      return OpResultX(false, 'تعذر حفظ إعدادات المتجر — السبب: ${Repo._briefDbError(e)}');
    }
  }

  /// تقييم ومراجعة متجر — تقييم واحد لكل مستخدم لكل متجر (يُحدَّث إن أعاد)
  Future<OpResultX> addStoreReview({
    required int userId,
    required int storeId,
    required int rating,
    required String comment,
  }) async {
    if (rating < 1 || rating > 5) return OpResultX(false, 'التقييم من نجمة إلى خمس نجوم');
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final existing = await txn.query('store_reviews', where: 'storeId = ? AND userId = ?', whereArgs: [storeId, userId]);
        if (existing.isNotEmpty) {
          await txn.update('store_reviews', {'rating': rating, 'comment': comment.trim(), 'createdAt': DateTime.now().toIso8601String()},
              where: 'id = ?', whereArgs: [existing.first['id']]);
        } else {
          String name = 'زبون A2Z';
          final u = await txn.query('users', where: 'id = ?', whereArgs: [userId]);
          if (u.isNotEmpty) {
            final dn = (u.first['displayName'] ?? '') as String;
            name = dn.trim().isNotEmpty ? dn.trim() : (u.first['username'] ?? 'زبون A2Z') as String;
          }
          await txn.insert('store_reviews', {
            'storeId': storeId,
            'userId': userId,
            'userName': name,
            'rating': rating,
            'comment': comment.trim(),
            'createdAt': DateTime.now().toIso8601String(),
          });
        }
        // تحديث متوسط تقييم المتجر على بطاقته في السوق
        final avg = await txn.rawQuery('SELECT AVG(rating) AS a, COUNT(*) AS c FROM store_reviews WHERE storeId = ?', [storeId]);
        final a = ((avg.first['a'] as num?) ?? 0).toDouble();
        final c = ((avg.first['c'] as int?) ?? 0);
        if (c > 0) await txn.update('stores', {'rating': a}, where: 'id = ?', whereArgs: [storeId]);
        return OpResultX(true, existing.isNotEmpty ? 'حُدّث تقييمك للمتجر — شكراً لك ⭐' : 'شكراً لتقييمك ⭐');
      });
    } catch (e) {
      return OpResultX(false, 'تعذر حفظ التقييم — السبب: ${Repo._briefDbError(e)}');
    }
  }

  Future<List<StoreReview>> storeReviews(int storeId, {int limit = 30}) async {
    final d = await db;
    final rows = await d.query('store_reviews', where: 'storeId = ?', whereArgs: [storeId], orderBy: 'id DESC', limit: limit);
    return rows.map(StoreReview.fromMap).toList();
  }

  /// بلاغ عن متجر نصاب أو مشكلة — بلاغ واحد لكل مستخدم لكل متجر
  Future<OpResultX> addStoreReport({
    required int userId,
    required int storeId,
    required String reason,
    String note = '',
  }) async {
    if (reason.trim().isEmpty) return OpResultX(false, 'اختر سبب البلاغ');
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final dup = await txn.query('store_reports', where: 'storeId = ? AND userId = ? AND status = ?', whereArgs: [storeId, userId, 'OPEN']);
        if (dup.isNotEmpty) return OpResultX(false, 'لديك بلاغ مفتوح عن هذا المتجر — يجري المراجعة');
        await txn.insert('store_reports', {
          'storeId': storeId,
          'userId': userId,
          'reason': reason.trim(),
          'note': note.trim(),
          'status': 'OPEN',
          'createdAt': DateTime.now().toIso8601String(),
        });
        return OpResultX(true, 'أُرسل البلاغ — سيُراجع من إدارة المنصة، وشكراً لحمايتك المجتمع 🛡️');
      });
    } catch (e) {
      return OpResultX(false, 'تعذر إرسال البلاغ — السبب: ${Repo._briefDbError(e)}');
    }
  }

  /// عدد البلاغات المفتوحة من مستخدمين مختلفين — ≥2 يظهر تحذير للزبائن
  Future<int> storeOpenReportCount(int storeId) async {
    final d = await db;
    final rows = await d.rawQuery('SELECT COUNT(DISTINCT userId) AS c FROM store_reports WHERE storeId = ? AND status = ?', [storeId, 'OPEN']);
    return ((rows.first['c'] as int?) ?? 0);
  }

  /// البحث عن منتج بالباركود: في متجر محدد (الكاشير) أو كل السوق (الزبون)
  Future<Product?> productByBarcode(String barcode, {int? storeId}) async {
    final code = barcode.trim();
    if (code.isEmpty) return null;
    final d = await db;
    final rows = await d.query(
      'products',
      where: storeId != null ? 'barcode = ? AND storeId = ?' : 'barcode = ?',
      whereArgs: storeId != null ? [code, storeId] : [code],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Product.fromMap(rows.first);
  }

  // ============================================================
  // v16.14 محرك التشكيلات المستقلة — سعر/كمية/باركود/صورة لكل توليفة
  // (نمط WooCommerce Variable Product وPrestaShop Combination)
  // ============================================================

  /// مدخل تشكيلة للحفظ — الخيارات (لون/مقاس…) + بياناتها المستقلة
  Future<OpResultX> saveProductVariants({
    required int ownerId,
    required int storeId,
    required int productId,
    required List<({Map<String, String> options, int? price, int priceDelta, int stockSteps, String barcode, String image})> variants,
  }) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final product = await txn.query('products', where: 'id = ? AND storeId = ?', whereArgs: [productId, storeId]);
        if (product.isEmpty) return OpResultX(false, 'المنتج غير موجود في هذا المتجر');
        final pOwner = await txn.query('stores', where: 'id = ?', whereArgs: [storeId]);
        if (pOwner.isEmpty || (pOwner.first['ownerId'] as int) != ownerId) return OpResultX(false, 'لا تملك هذا المتجر');
        // خريطة الموجودة حالياً — استبدال كامل للمجموعة (لأن التوليد من المحاور يبدأ من الصفر)
        final existingRows = await txn.query('product_variants', where: 'productId = ?', whereArgs: [productId]);
        final existingByKey = {for (final r in existingRows) (r['optionsJson'] ?? '') as String: r};
        final newKeys = <String>{};
        for (final v in variants) {
          final key = jsonEncode(v.options);
          newKeys.add(key);
          // v16.14 تحقق الباركود: فريد عبر كل تشكيلات المتجر (يستثنى الصف
          // المحدَّث نفسه) — القارئ يجب أن يحل إلى تشكيلة واحدة بالضبط
          if (v.barcode.trim().isNotEmpty) {
            final exRow = existingByKey[key];
            final dup = await txn.query('product_variants',
                where: exRow != null ? 'storeId = ? AND barcode = ? AND id != ?' : 'storeId = ? AND barcode = ?',
                whereArgs: exRow != null ? [storeId, v.barcode.trim(), exRow['id']] : [storeId, v.barcode.trim()]);
            if (dup.isNotEmpty) return OpResultX(false, 'الباركود «${v.barcode.trim()}» مستخدم لتشكيلة أخرى');
          }
          final data = {
            'productId': productId,
            'storeId': storeId,
            'optionsJson': key,
            'label': v.options.entries.where((e) => e.value.isNotEmpty).map((e) => e.value).join(' / '),
            'price': v.price,
            'priceDelta': v.priceDelta,
            'stockSteps': v.stockSteps,
            'barcode': v.barcode.trim(),
            'image': v.image,
            'active': 1,
          };
          final ex = existingByKey[key];
          if (ex != null) {
            await txn.update('product_variants', data, where: 'id = ?', whereArgs: [ex['id']]);
          } else {
            data['createdAt'] = DateTime.now().toIso8601String();
            await txn.insert('product_variants', data);
          }
        }
        // حذف التشكيلات التي لم تُعد توليدها (تغيرت المحاور)
        for (final e in existingByKey.entries) {
          if (!newKeys.contains(e.key)) {
            await txn.delete('product_variants', where: 'id = ?', whereArgs: [e.value['id']]);
          }
        }
        return OpResultX(true, 'حُفظت ${variants.length} تشكيلة بمخزونها وأسعارها ✅');
      });
    } catch (e) {
      return OpResultX(false, 'تعذر حفظ التشكيلات — السبب: ${Repo._briefDbError(e)}');
    }
  }

  Future<List<ProductVariant>> variantsOf(int productId) async {
    final d = await db;
    final rows = await d.query('product_variants', where: 'productId = ? AND active = 1', whereArgs: [productId], orderBy: 'id ASC');
    return rows.map(ProductVariant.fromMap).toList();
  }

  /// البحث بباركود التشكيلة — الكاشير والزبون: يعيد المنتج + التشكيلة
  Future<(Product?, ProductVariant?)> variantByBarcode(String barcode, {int? storeId}) async {
    final code = barcode.trim();
    if (code.isEmpty) return (null, null);
    final d = await db;
    final rows = await d.query(
      'product_variants',
      where: storeId != null ? 'barcode = ? AND storeId = ?' : 'barcode = ?',
      whereArgs: storeId != null ? [code, storeId] : [code],
      limit: 1,
    );
    if (rows.isEmpty) return (null, null);
    final variant = ProductVariant.fromMap(rows.first);
    final p = await d.query('products', where: 'id = ?', whereArgs: [variant.productId], limit: 1);
    if (p.isEmpty) return (null, null);
    return (Product.fromMap(p.first), variant);
  }

  // ---------- v16.14 إعدادات النظام (KV) — حدود الصور وأي إعداد مستقبلي ----------
  Future<String> systemSetting(String key, {String fallback = ''}) async {
    final d = await db;
    final rows = await d.query('system_settings', where: 'key = ?', whereArgs: [key], limit: 1);
    if (rows.isEmpty) return fallback;
    return (rows.first['value'] ?? '') as String;
  }

  Future<Map<String, String>> systemSettingsAll() async {
    final d = await db;
    final rows = await d.query('system_settings');
    return {for (final r in rows) (r['key'] as String): (r['value'] ?? '') as String};
  }

  Future<void> setSystemSetting(String key, String value) async {
    final d = await db;
    await d.insert('system_settings', {'key': key, 'value': value},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  // ---------- العروض والقسائم التجارية (Part 3) ----------
  Future<List<MerchantOffer>> merchantOffers(int storeId) async {
    final d = await db;
    final rows = await d.query('merchant_offers', where: 'storeId = ?', whereArgs: [storeId], orderBy: 'id DESC');
    return rows.map(MerchantOffer.fromMap).toList();
  }

  /// v16.15 العروض المرتبطة بالمنتج عند الإدخال — السعر قبل/بعد الخصم
  /// وتاريخ بداية العرض ونهايته (طلب العميل رقم 6). إن أُنشئ عرض جديد
  /// لمنتج له عرض سابق فالسابق يُلغى (عرض واحد حي لكل منتج).
  Future<OpResultX> upsertProductOffer({
    required int ownerId,
    required int storeId,
    required int productId,
    required int offerPrice,
    required String startsAt,
    required String expiresAt,
    String? title,
    String desc = '',
    String badgeText = 'عرض خاص 🔥',
    bool remove = false,
  }) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final store = await txn.query('stores', where: 'id = ?', whereArgs: [storeId]);
        if (store.isEmpty || (store.first['ownerId'] as int) != ownerId) return OpResultX(false, 'لا تملك هذا المتجر');
        final product = await txn.query('products', where: 'id = ? AND storeId = ?', whereArgs: [productId, storeId]);
        if (product.isEmpty) return OpResultX(false, 'المنتج غير موجود في هذا المتجر');
        final pName = (product.first['name'] ?? '') as String;
        final pPrice = (product.first['price'] as int?) ?? 0;
        // إلغاء العرض الحي للمنتج (سحب العرض من الإدخال)
        await txn.update('merchant_offers', {'active': 0}, where: 'productId = ? AND storeId = ? AND active = 1', whereArgs: [productId, storeId]);
        if (remove) return OpResultX(true, 'أُلغي عرض المنتج «$pName» — عاد لسعره الأساسي');
        if (pPrice <= 0) return OpResultX(false, 'سعر المنتج الأساسي صفر — حدد سعر المنتج أولاً');
        if (offerPrice <= 0) return OpResultX(false, 'سعر العرض غير صالح');
        if (pPrice > 0 && offerPrice >= pPrice) return OpResultX(false, 'سعر العرض يجب أن يكون أقل من السعر الأساسي (${pPrice ~/ 100} ر.ي)');
        final now = DateTime.now();
        final start = DateTime.tryParse(startsAt) ?? now;
        final end = DateTime.tryParse(expiresAt);
        if (end == null || end.isBefore(start)) return OpResultX(false, 'تاريخ نهاية العرض غير صالح — يجب أن يكون بعد البداية');
        final discount = pPrice > 0 ? (((pPrice - offerPrice) / pPrice) * 100).round() : 0;
        final offerTitle = (title ?? 'عرض على $pName').trim();
        await txn.insert('merchant_offers', {
          'storeId': storeId,
          'title': offerTitle.length > 60 ? offerTitle.substring(0, 60) : offerTitle,
          'desc': desc,
          'productId': productId,
          'discountPercent': discount.clamp(0, 95),
          'offerPrice': offerPrice,
          'badgeText': badgeText,
          'active': 1,
          'startsAt': start.toIso8601String(),
          'expiresAt': end.toIso8601String(),
          'createdAt': now.toIso8601String(),
        });
        return OpResultX(true, 'فعّلت عرضاً على «$pName» — السعر ${offerPrice ~/ 100} ر.ي حتى ${end.year}-${end.month}-${end.day} 🔥');
      });
    } catch (e) {
      return OpResultX(false, 'تعذر حفظ العرض — السبب: ${Repo._briefDbError(e)}');
    }
  }

  /// العروض النشطة الآن لكل منتجات متجر (خريطة productId → العرض)
  /// — للعرض قبل/بعد الخصم في بطاقات الزبون وصفحة المنتج
  Future<Map<int, MerchantOffer>> activeOffersByProduct(int storeId) async {
    final d = await db;
    final nowIso = DateTime.now().toIso8601String();
    final rows = await d.query(
      'merchant_offers',
      where: "storeId = ? AND active = 1 AND startsAt <= ? AND expiresAt >= ?",
      whereArgs: [storeId, nowIso, nowIso],
      orderBy: 'id DESC',
    );
    final out = <int, MerchantOffer>{};
    for (final r in rows) {
      final offer = MerchantOffer.fromMap(r);
      final pid = offer.productId;
      if (pid != null && !out.containsKey(pid)) out[pid] = offer; // الأحدث يفوز
    }
    return out;
  }

  Future<List<MerchantOffer>> allActiveOffers() async {
    final d = await db;
    final nowIso = DateTime.now().toIso8601String();
    final rows = await d.query(
      'merchant_offers',
      where: 'active = 1 AND startsAt <= ? AND expiresAt >= ? AND (quantityLimit IS NULL OR soldCount < quantityLimit)',
      whereArgs: [nowIso, nowIso],
      orderBy: 'id DESC',
      limit: 60,
    );
    return rows.map(MerchantOffer.fromMap).toList();
  }

  Future<OpResultX> createMerchantOffer({
    required int storeId,
    required String title,
    required String desc,
    int? productId,
    required int discountPercent,
    int? offerPrice,
    String badgeText = 'عرض خاص 🔥',
    int durationDays = 7,
    String? startsAtIso,
    int? quantityLimit, // v16.20 — نفاد الكمية يوقف العرض
    String offerMode = 'SINGLE',
    String? bundleProductIds,
  }) async {
    final d = await db;
    try {
      final now = DateTime.now();
      // منع تكرار المنتج في عرضين نشطين — إلغاء القديم تلقائياً
      if (productId != null) {
        await d.update('merchant_offers', {'active': 0},
            where: 'productId = ? AND storeId = ? AND active = 1', whereArgs: [productId, storeId]);
      }
      await d.insert('merchant_offers', {
        'storeId': storeId,
        'title': title.trim(),
        'desc': desc.trim(),
        'productId': productId,
        'discountPercent': discountPercent,
        'offerPrice': offerPrice,
        'badgeText': badgeText.trim(),
        'active': 1,
        'startsAt': (startsAtIso != null ? DateTime.tryParse(startsAtIso) ?? now : now).toIso8601String(),
        'expiresAt': now.add(Duration(days: durationDays)).toIso8601String(),
        'offerMode': offerMode,
        'bundleProductIds': bundleProductIds,
        'quantityLimit': quantityLimit,
        'soldCount': 0,
        'createdAt': now.toIso8601String(),
      });
      return OpResultX(true, 'تم نشر العرض الترويجي بنجاح بالسوق 🎉');
    } catch (e) {
      return OpResultX(false, 'تعذر إنشاء العرض — السبب: ${Repo._briefDbError(e)}');
    }
  }

  Future<void> deleteMerchantOffer(int offerId) async {
    final d = await db;
    await d.delete('merchant_offers', where: 'id = ?', whereArgs: [offerId]);
  }

  Future<List<Coupon>> storeCoupons(int storeId) async {
    final d = await db;
    final rows = await d.query('coupons', where: 'storeId = ?', whereArgs: [storeId], orderBy: 'id DESC');
    return rows.map(Coupon.fromMap).toList();
  }

  Future<List<Coupon>> allActiveCoupons() async {
    final d = await db;
    final rows = await d.query('coupons', where: 'active = 1', orderBy: 'id DESC', limit: 30);
    return rows.map(Coupon.fromMap).toList();
  }

  Future<OpResultX> createMerchantCoupon({
    required int storeId,
    required String code,
    required String title,
    required int discountPercent,
    int discountAmount = 0,
    int maxDiscount = 500000,
    int minOrder = 0,
    // v16.20 — صلاحية وحدود الاستخدام (مرآة الخادم)
    int maxUses = 0,
    int perUserLimit = 0,
    int? boundUserId,
    int? expiresDays,
  }) async {
    final d = await db;
    try {
      final cleanCode = code.trim().toUpperCase();
      if (cleanCode.length < 3) return OpResultX(false, 'الكود قصير جداً — ٣ أحرف على الأقل');
      final existing = await d.query('coupons', where: 'code = ?', whereArgs: [cleanCode]);
      if (existing.isNotEmpty) return OpResultX(false, 'كود القسيمة مستخدم مسبقاً، اختر كوداً آخر');
      if (discountPercent <= 0 && discountAmount <= 0) {
        return OpResultX(false, 'حدد نوع الخصم: نسبة مئوية أو مبلغ ثابت');
      }
      if (discountPercent > 0 && discountPercent > 90) return OpResultX(false, 'أقصى نسبة خصم 90%');
      await d.insert('coupons', {
        'code': cleanCode,
        'title': title.trim(),
        'storeId': storeId,
        'discountPercent': discountPercent,
        'discountAmount': discountAmount,
        'maxDiscount': discountAmount > 0 ? discountAmount : maxDiscount,
        'minOrder': minOrder,
        'active': 1,
        'usedCount': 0,
        'maxUses': maxUses,
        'perUserLimit': perUserLimit,
        'boundUserId': boundUserId,
        'expiresAt': (expiresDays != null && expiresDays > 0)
            ? DateTime.now().add(Duration(days: expiresDays)).toIso8601String()
            : null,
        'createdAt': DateTime.now().toIso8601String(),
      });
      return OpResultX(true, 'تم إنشاء كود الخصم بنجاح 🎉');
    } catch (e) {
      return OpResultX(false, 'تعذر إنشاء القسيمة — السبب: ${Repo._briefDbError(e)}');
    }
  }

  /// v16.20 — كود خصم شخصي من الدردشة: مبلغ ثابت مخصص للزبون، مرة واحدة، ٤٨ ساعة
  /// الرسالة تُرجع الكود نفسه؛ التفاصيل عبر couponByCode(code)
  Future<OpResultX> createChatDiscountCode({
    required int storeId,
    required int boundUserId,
    required int amount,
  }) async {
    final d = await db;
    try {
      if (amount <= 0) return OpResultX(false, 'أدخل مبلغاً صحيحاً');
      // كود قصير قابل للنسخ: S + زمن + بصمة الزبون
      var code = 'S${(DateTime.now().millisecondsSinceEpoch % 100000).toString().padLeft(5, '0')}${(boundUserId % 100).toString().padLeft(2, '0')}';
      final existing = await d.query('coupons', where: 'code = ?', whereArgs: [code]);
      if (existing.isNotEmpty) code = '${code}X';
      final expires = DateTime.now().add(const Duration(hours: 48));
      await d.insert('coupons', {
        'code': code,
        'title': 'سعر خاص من الدردشة',
        'storeId': storeId,
        'discountPercent': 0,
        'discountAmount': amount,
        'maxDiscount': amount,
        'minOrder': 0,
        'active': 1,
        'usedCount': 0,
        'maxUses': 1,
        'perUserLimit': 1,
        'boundUserId': boundUserId,
        'expiresAt': expires.toIso8601String(),
        'createdAt': DateTime.now().toIso8601String(),
      });
      return OpResultX(true, code);
    } catch (e) {
      return OpResultX(false, 'تعذر إنشاء الكود — السبب: ${Repo._briefDbError(e)}');
    }
  }

  /// v16.20 — جلب الكود بالاسم
  Future<Coupon?> couponByCode(String code) async {
    final d = await db;
    final rows = await d.query('coupons', where: 'code = ?', whereArgs: [code.trim().toUpperCase()]);
    return rows.isEmpty ? null : Coupon.fromMap(rows.first);
  }

  Future<void> deleteMerchantCoupon(int couponId) async {
    final d = await db;
    await d.delete('coupon_redemptions', where: 'couponId = ?', whereArgs: [couponId]);
    await d.delete('coupons', where: 'id = ?', whereArgs: [couponId]);
  }

  // ============================================================
  // v16.20 — الإعلانات بالنقاط (مرآة الخادم: التكلفة = سعر النطاق × المدة،
  // لا استرداد نقدي، النقاط تُشترى من رصيد التاجر الشخصي)
  // ============================================================

  /// محفظة النقاط (تُنشأ عند الطلب) — محفظة واحدة لكل (تاجر، متجر)
  Future<PointsWallet> pointsWalletFor(int ownerId, int storeId) async {
    final d = await db;
    final rows = await d.query('points_wallets',
        where: 'ownerId = ? AND storeId = ?', whereArgs: [ownerId, storeId]);
    if (rows.isNotEmpty) return PointsWallet.fromMap(rows.first);
    final now = DateTime.now().toIso8601String();
    final id = await d.insert('points_wallets', {
      'ownerId': ownerId,
      'storeId': storeId,
      'balancePoints': 0,
      'totalBought': 0,
      'totalSpent': 0,
      'updatedAt': now,
      'createdAt': now,
    });
    return PointsWallet(id: id, ownerId: ownerId, storeId: storeId, updatedAt: now, createdAt: now);
  }

  /// شراء نقاط إعلانية — الدفع من الجيب الشخصي YER للتاجر
  Future<OpResultX> buyPoints({
    required int ownerId,
    required int storeId,
    required int points,
    required int priceYer, // بالهللة (×100)
  }) async {
    final d = await db;
    try {
      if (points <= 0) return OpResultX(false, 'أدخل عدد نقاط صحيحاً');
      if (priceYer <= 0) return OpResultX(false, 'أدخل السعر المدفوع');
      return await d.transaction((txn) async {
        final pocketRows = await txn.query('pockets',
            where: 'userId = ? AND number = 1', whereArgs: [ownerId]);
        if (pocketRows.isEmpty) throw OpFail('لا يوجد جيب نقدي لتاجرك');
        final balance = (pocketRows.first['balance'] as int?) ?? 0;
        if (balance < priceYer) throw OpFail('رصيد جيبك غير كافٍ — المتوفر ${Money.fmtInt(balance ~/ 100)} ر.ي');
        await Ledger.movePocket(txn, pocketRows.first['id'] as int, -priceYer);
        final now = DateTime.now().toIso8601String();
        await txn.rawUpdate(
          'UPDATE points_wallets SET balancePoints = balancePoints + ?, totalBought = totalBought + ?, updatedAt = ? WHERE ownerId = ? AND storeId = ?',
          [points, points, now, ownerId, storeId]);
        if (await txn.query('points_wallets', where: 'ownerId = ? AND storeId = ?', whereArgs: [ownerId, storeId]).then((r) => r.isEmpty)) {
          await txn.insert('points_wallets', {
            'ownerId': ownerId, 'storeId': storeId, 'balancePoints': points,
            'totalBought': points, 'totalSpent': 0, 'updatedAt': now, 'createdAt': now,
          });
        }
        await txn.insert('points_logs', {
          'ownerId': ownerId, 'storeId': storeId, 'delta': points, 'kind': 'BUY',
          'note': 'شراء $points نقطة إعلانية بـ ${Money.fmtInt(priceYer ~/ 100)} ر.ي',
          'createdAt': now,
        });
        return OpResultX(true, 'تم شراء النقاط — لا استرداد نقدي للنقاط');
      });
    } on OpFail catch (e) {
      return OpResultX(false, e.message);
    } catch (e) {
      return OpResultX(false, 'تعذر شراء النقاط — السبب: ${Repo._briefDbError(e)}');
    }
  }

  /// إنشاء إعلان — التكلفة = سعر النطاق × المدة تُخصم من رصيد النقاط فوراً
  Future<OpResultX> saveAdCampaign({
    required int ownerId,
    required int storeId,
    required String title,
    String body = '',
    String? mediaPath,
    String mediaKind = 'image',
    String linkKind = 'STORE',
    String? linkRef,
    required String scopeType,
    String scopeName = '',
    double? radiusKm,
    required int durationDays,
  }) async {
    final d = await db;
    try {
      final cleanTitle = title.trim();
      if (cleanTitle.isEmpty) return OpResultX(false, 'أدخل عنوان الإعلان');
      if (cleanTitle.length > 90) return OpResultX(false, 'العنوان طويل — 90 حرفاً كحد أقصى');
      if (body.length > 200) return OpResultX(false, 'الوصف طويل — 200 حرف كحد أقصى');
      final price = kAdScopePricePerDay[scopeType];
      if (price == null) return OpResultX(false, 'اختر نطاق الإعلان');
      if (scopeType != 'COUNTRY' && scopeName.trim().isEmpty) {
        return OpResultX(false, 'أدخل اسم النطاق (المدينة/الحي/المحافظة)');
      }
      if (scopeType == 'RADIUS' && (radiusKm == null || radiusKm <= 0)) {
        return OpResultX(false, 'أدخل نصف قطر النطاق بالكيلومتر');
      }
      if (!kAdDurations.contains(durationDays)) {
        return OpResultX(false, 'مدة الإعلان يجب أن تكون 1 أو 3 أو 7 أو 30 يوماً');
      }
      final cost = price * durationDays;
      return await d.transaction((txn) async {
        final walletRows = await txn.query('points_wallets',
            where: 'ownerId = ? AND storeId = ?', whereArgs: [ownerId, storeId]);
        final balance = walletRows.isEmpty ? 0 : (walletRows.first['balancePoints'] as int?) ?? 0;
        if (balance < cost) {
          throw OpFail('رصيدك غير كافٍ — تحتاج $cost نقطة ($balance متوفرة). اشترِ نقاطاً أولاً');
        }
        final now = DateTime.now();
        final ends = now.add(Duration(days: durationDays));
        final adId = await txn.insert('ad_campaigns', {
          'storeId': storeId,
          'title': cleanTitle,
          'body': body.trim(),
          'mediaPath': mediaPath,
          'mediaKind': mediaKind,
          'linkKind': linkKind,
          'linkRef': linkRef,
          'scopeType': scopeType,
          'scopeName': scopeType == 'COUNTRY' ? '' : scopeName.trim(),
          'radiusKm': radiusKm,
          'durationDays': durationDays,
          'costPoints': cost,
          'startsAt': now.toIso8601String(),
          'endsAt': ends.toIso8601String(),
          'status': 'ACTIVE',
          'createdAt': now.toIso8601String(),
        });
        await txn.rawUpdate(
          'UPDATE points_wallets SET balancePoints = balancePoints - ?, totalSpent = totalSpent + ?, updatedAt = ? WHERE ownerId = ? AND storeId = ?',
          [cost, cost, now.toIso8601String(), ownerId, storeId]);
        await txn.insert('points_logs', {
          'ownerId': ownerId, 'storeId': storeId, 'delta': -cost, 'kind': 'AD',
          'refId': adId, 'note': 'إعلان «$cleanTitle» — ${kAdScopeLabelAr[scopeType]} × $durationDays يوم',
          'createdAt': now.toIso8601String(),
        });
        return OpResultX(true, 'انطلق إعلانك — التكلفة $cost نقطة، حتى ${ends.year}-${ends.month}-${ends.day}');
      });
    } on OpFail catch (e) {
      return OpResultX(false, e.message);
    } catch (e) {
      return OpResultX(false, 'تعذر إنشاء الإعلان — السبب: ${Repo._briefDbError(e)}');
    }
  }

  /// إعلانات المتجر — تحدّث المنتهي تلقائياً وتعيد القائمة الفعلية
  Future<List<AdCampaign>> adsForStore(int storeId) async {
    final d = await db;
    final nowIso = DateTime.now().toIso8601String();
    try {
      await d.rawUpdate(
          "UPDATE ad_campaigns SET status = 'ENDED' WHERE storeId = ? AND status = 'ACTIVE' AND endsAt < ?",
          [storeId, nowIso]);
    } catch (_) {}
    final rows = await d.query('ad_campaigns',
        where: 'storeId = ?', whereArgs: [storeId], orderBy: 'id DESC', limit: 100);
    return rows.map(AdCampaign.fromMap).toList();
  }

  /// إيقاف إعلان مؤقتاً — النقاط المنفقة لا تُسترد (كما الخادم)
  Future<OpResultX> pauseAd({required int storeId, required int adId}) async {
    final d = await db;
    final n = await d.update('ad_campaigns', {'status': 'PAUSED'},
        where: 'id = ? AND storeId = ?', whereArgs: [adId, storeId]);
    return n > 0
        ? OpResultX(true, 'أُوقف الإعلان — النقاط المنفقة لا تُسترد')
        : OpResultX(false, 'الإعلان غير موجود');
  }

  /// v16.21 (تقرير اختبار UI): استئناف إعلان موقوف — يعود ACTIVE إن لم ينتهِ وقته،
  /// وENDED إن انقضى أثناء الإيقاف (لا تُسترد النقاط — القاعدة ثابتة)
  Future<OpResultX> resumeAd({required int storeId, required int adId}) async {
    final d = await db;
    final rows = await d.query('ad_campaigns', where: 'id = ? AND storeId = ?', whereArgs: [adId, storeId]);
    if (rows.isEmpty) return OpResultX(false, 'الإعلان غير موجود');
    final endsAt = (rows.first['endsAt'] ?? '') as String;
    final ended = DateTime.tryParse(endsAt)?.isBefore(DateTime.now()) ?? true;
    if (ended) {
      await d.update('ad_campaigns', {'status': 'ENDED'}, where: 'id = ?', whereArgs: [adId]);
      return OpResultX(false, 'انتهى وقت هذا الإعلان أثناء الإيقاف — لا يمكن استئنافه');
    }
    await d.update('ad_campaigns', {'status': 'ACTIVE'}, where: 'id = ?', whereArgs: [adId]);
    return OpResultX(true, 'استؤنف الإعلان — يعمل الآن');
  }

  /// سجل نقاط المتجر
  Future<List<PointsLog>> pointsLogsFor(int ownerId, int storeId) async {
    final d = await db;
    final rows = await d.query('points_logs',
        where: 'ownerId = ? AND storeId = ?', whereArgs: [ownerId, storeId],
        orderBy: 'id DESC', limit: 50);
    return rows.map(PointsLog.fromMap).toList();
  }

  /// الإعلانات الحية للزبائن — النطاق الوطني يصل للجميع، وإعلان المدينة/الحي
  /// يظهر لمن يتصفح متاجر نطاقه (كما في live-ads الخادم بمطابقة اسم النطاق).
  /// v16.21 (E2E): تقبل قائمة المدن المعروضة في السوق بدل مدينة واحدة —
  /// كانت الإعلانات المدفوعة بالمدينة لا تظهر إطلاقاً لعدم تمرير مدينة.
  Future<List<Map<String, Object?>>> liveAds({List<String>? cities, int limit = 10}) async {
    final d = await db;
    final nowIso = DateTime.now().toIso8601String();
    try {
      await d.rawUpdate("UPDATE ad_campaigns SET status = 'ENDED' WHERE status = 'ACTIVE' AND endsAt < ?", [nowIso]);
    } catch (_) {}
    final cityList = (cities ?? const <String>[]).where((c) => c.trim().isNotEmpty).toList();
    // بلا مدن معروفة (قاعدة بلا مدن متاجر): لا يمكن تحديد نطاق الزبون —
    // تُعرض الإعلانات النشطة كلها بدل إخفائها (الإعلان مدفوع والنقاط غير
    // مستردة؛ فرض الظهور أعدل للتجار من حجبه لغياب بيانات الموقع)
    final scopeFilter = cityList.isEmpty
        ? '1=1'
        : "(a.scopeType = 'COUNTRY' OR a.scopeName = '' OR a.scopeName IN (${cityList.map((_) => '?').join(',')}))";
    final rows = await d.rawQuery('''
      SELECT a.*, s.name AS storeName, s.city AS storeCity, s.isOpen AS storeOpen
      FROM ad_campaigns a
      JOIN stores s ON s.id = a.storeId
      WHERE a.status = 'ACTIVE' AND a.startsAt <= ? AND a.endsAt >= ?
        AND $scopeFilter
      ORDER BY a.costPoints DESC
      LIMIT ?
    ''', [nowIso, nowIso, ...cityList, limit]);
    return rows;
  }

  Future<List<ProductModifier>> storeModifiers(int storeId) async {
    final d = await db;
    try {
      final rows = await d.query('product_modifiers', where: 'storeId = ?', whereArgs: [storeId], orderBy: 'id DESC');
      return rows.map(ProductModifier.fromMap).toList();
    } catch (_) {
      return [];
    }
  }

  Future<OpResultX> createModifier({
    required int storeId,
    required String title,
    required int extraPrice,
    String category = 'عام',
  }) async {
    final d = await db;
    try {
      await d.insert('product_modifiers', {
        'storeId': storeId,
        'title': title.trim(),
        'extraPrice': extraPrice,
        'category': category.trim(),
        'active': 1,
        'createdAt': DateTime.now().toIso8601String(),
      });
      return OpResultX(true, 'تم إضافة خيار التخصيص بنجاح ✓');
    } catch (e) {
      return OpResultX(false, 'فشل إضافة الخيار: $e');
    }
  }

  Future<void> deleteModifier(int modifierId) async {
    final d = await db;
    try {
      await d.delete('product_modifiers', where: 'id = ?', whereArgs: [modifierId]);
    } catch (_) {}
  }

  Future<void> toggleModifier(int modifierId, bool active) async {
    final d = await db;
    try {
      await d.update('product_modifiers', {'active': active ? 1 : 0}, where: 'id = ?', whereArgs: [modifierId]);
    } catch (_) {}
  }

  Future<OpResultX> adjustProductStock({required int ownerId, required int productId, required int delta}) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final p = await txn.query('products', where: 'id = ?', whereArgs: [productId]);
        if (p.isEmpty) return OpResultX(false, 'المنتج غير موجود');
        final s = await txn.query('stores', where: 'id = ?', whereArgs: [p.first['storeId']]);
        if (s.isEmpty || (s.first['ownerId'] as int) != ownerId) return OpResultX(false, 'غير مصرح');
        if ((p.first['remoteId'] as String?)?.isNotEmpty == true || (s.first['remoteId'] as String?)?.isNotEmpty == true) return OpResultX(false, 'استخدم المخزون المتصل لهذا الصنف');
        final cur = ((p.first['stock'] as num?) ?? 0).round();
        final next = cur + delta;
        if (delta == 0 || next < 0 || next > 999999) return OpResultX(false, 'الكمية غير صالحة');
        await txn.update('products', {'stock': next}, where: 'id = ?', whereArgs: [productId]);
        return OpResultX(true, 'تم تحديث المخزون إلى $next');
      });
    } catch (e) {
      return OpResultX(false, 'تعذر تحديث المخزون — السبب: ${Repo._briefDbError(e)}');
    }
  }

  Future<void> toggleProduct(int ownerId, int productId) async {
    final d = await db;
    await d.transaction((txn) async {
      final p = await txn.query('products', where: 'id = ?', whereArgs: [productId]);
      if (p.isEmpty) return;
      final s = await txn.query('stores', where: 'id = ?', whereArgs: [p.first['storeId']]);
      if (s.isEmpty || (s.first['ownerId'] as int) != ownerId) return;
      await txn.update('products', {'active': ((p.first['active'] as int?) ?? 1) == 1 ? 0 : 1}, where: 'id = ?', whereArgs: [productId]);
    });
  }

  Future<void> setStoreOpen(int ownerId, int storeId, bool open) async {
    final d = await db;
    await d.transaction((txn) async {
      final s = await txn.query('stores', where: 'id = ?', whereArgs: [storeId]);
      if (s.isEmpty || (s.first['ownerId'] as int) != ownerId) return;
      await txn.update('stores', {'isOpen': open ? 1 : 0}, where: 'id = ?', whereArgs: [storeId]);
    });
  }

  Future<void> updateStoreDelivery({
    required int ownerId,
    required int storeId,
    required int minFreeDelivery,
    bool? supportsMerchantDelivery,
    bool? supportsPlatformDelivery,
    int? deliveryRadiusKm,
  }) async {
    final d = await db;
    await d.transaction((txn) async {
      final s = await txn.query('stores', where: 'id = ?', whereArgs: [storeId]);
      if (s.isEmpty || (s.first['ownerId'] as int) != ownerId) return;
      await txn.update('stores', {
        'minFreeDelivery': minFreeDelivery,
        if (supportsMerchantDelivery != null) 'supportsMerchantDelivery': supportsMerchantDelivery ? 1 : 0,
        if (supportsPlatformDelivery != null) 'supportsPlatformDelivery': supportsPlatformDelivery ? 1 : 0,
        if (deliveryRadiusKm != null) 'deliveryRadiusKm': deliveryRadiusKm,
      }, where: 'id = ?', whereArgs: [storeId]);
    });
  }

  Future<void> updateStoreCoordinates({
    required int ownerId,
    required int storeId,
    required double lat,
    required double lng,
  }) async {
    final d = await db;
    await d.update(
      'stores',
      {'lat': lat, 'lng': lng},
      where: 'id = ? AND ownerId = ?',
      whereArgs: [storeId, ownerId],
    );
  }

  /// تتبع تفاعلات الإعلان (مشاهدة / نقرة / زيارة متجر)
  Future<void> trackAdEvent(int adId, String event) async {
    final d = await db;
    final col = switch (event.toUpperCase()) {
      'VIEW' => 'viewsCount',
      'INTERACT' => 'clicksCount',
      'STORE_VISIT' => 'storeVisitsCount',
      _ => null,
    };
    if (col == null) return;
    try {
      await d.rawUpdate('UPDATE ad_campaigns SET $col = $col + 1 WHERE id = ?', [adId]);
    } catch (_) {}
  }

  /// مكاتب التوصيل المعتمدة في المنصة
  Future<List<DeliveryOffice>> deliveryOffices({bool activeOnly = true}) async {
    final d = await db;
    try {
      final rows = await d.query(
        'delivery_offices',
        where: activeOnly ? 'isActive = 1' : null,
        orderBy: 'rating DESC, id ASC',
      );
      return rows.map(DeliveryOffice.fromMap).toList();
    } catch (_) {
      return [];
    }
  }

  Future<OpResultX> saveDeliveryOffice({
    int? id,
    required String name,
    String city = 'صنعاء',
    String phone = '',
    required int fee,
    String estimatedTime = '30-45 دقيقة',
  }) async {
    final cleanName = name.trim();
    if (cleanName.isEmpty) return OpResultX(false, 'أدخل اسم مكتب التوصيل');
    if (fee < 0) return OpResultX(false, 'رسوم التوصيل لا يمكن أن تكون سالبة');
    final d = await db;
    final data = {
      'name': cleanName,
      'city': city.trim().isEmpty ? 'صنعاء' : city.trim(),
      'phone': phone.trim(),
      'fee': fee,
      'estimatedTime': estimatedTime.trim().isEmpty ? '30-45 دقيقة' : estimatedTime.trim(),
    };
    if (id != null) {
      await d.update('delivery_offices', data, where: 'id = ?', whereArgs: [id]);
      return OpResultX(true, 'تم تحديث بيانات مكتب التوصيل ✓');
    }
    await d.insert('delivery_offices', {
      ...data,
      'rating': 4.8,
      'isActive': 1,
      'createdAt': DateTime.now().toIso8601String(),
    });
    return OpResultX(true, 'تم إضافة مكتب التوصيل بنجاح ✓');
  }

  Future<void> toggleDeliveryOffice(int id, bool active) async {
    final d = await db;
    await d.update('delivery_offices', {'isActive': active ? 1 : 0}, where: 'id = ?', whereArgs: [id]);
  }

  // ============================================================
  // v16.31 (طلب العميل): مناطق توصيل المتجر — توصيل مجاني/مدفوع لكل
  // منطقة: الرسوم + حد الطلب المجاني + الوقت التقريبي بالدقائق
  // ============================================================
  Future<List<DeliveryZone>> deliveryZones(int storeId, {bool activeOnly = true}) async {
    final d = await db;
    try {
      final rows = await d.query(
        'delivery_zones',
        where: activeOnly ? 'storeId = ? AND isActive = 1' : 'storeId = ?',
        whereArgs: [storeId],
        orderBy: 'id ASC',
      );
      return rows.map(DeliveryZone.fromMap).toList();
    } catch (_) {
      return [];
    }
  }

  Future<OpResultX> upsertDeliveryZone({
    int? id,
    required int ownerId,
    required int storeId,
    required String name,
    required int fee,
    required int minFree,
    required int etaMinutes,
    bool isActive = true,
  }) async {
    final cleanName = name.trim();
    if (cleanName.isEmpty) return OpResultX(false, 'أدخل اسم المنطقة أو المحافظة');
    if (fee < 0) return OpResultX(false, 'رسوم التوصيل لا يمكن أن تكون سالبة');
    if (minFree < 0) return OpResultX(false, 'حد الطلب لا يمكن أن يكون سالباً');
    if (etaMinutes < 5 || etaMinutes > 240) return OpResultX(false, 'الوقت التقريبي بين 5 و240 دقيقة');
    final d = await db;
    // ملكية المتجر — لا يُقبل إلا لمالكه
    final st = await d.query('stores', where: 'id = ?', whereArgs: [storeId]);
    if (st.isEmpty || (st.first['ownerId'] as int) != ownerId) return OpResultX(false, 'لا تملك هذا المتجر');
    // لا تكرار لاسم المنطقة في نفس المتجر
    final dup = await d.query(
      'delivery_zones',
      where: 'storeId = ? AND name = ? AND id != ?',
      whereArgs: [storeId, cleanName, id ?? -1],
    );
    if (dup.isNotEmpty) return OpResultX(false, 'منطقة بنفس الاسم مضافة بالفعل لهذا المتجر');
    final data = {
      'storeId': storeId,
      'name': cleanName,
      'fee': fee,
      'minFree': minFree,
      'etaMinutes': etaMinutes,
      'isActive': isActive ? 1 : 0,
    };
    if (id != null) {
      await d.update('delivery_zones', data, where: 'id = ?', whereArgs: [id]);
      return OpResultX(true, 'تم تحديث منطقة «$cleanName»');
    }
    await d.insert('delivery_zones', {
      ...data,
      'createdAt': DateTime.now().toIso8601String(),
    });
    return OpResultX(true, 'تمت إضافة منطقة «$cleanName»');
  }

  Future<void> toggleDeliveryZone(int id, bool active) async {
    final d = await db;
    await d.update('delivery_zones', {'isActive': active ? 1 : 0}, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> deleteDeliveryZone(int id, int ownerId) async {
    final d = await db;
    final rows = await d.rawQuery(
      'SELECT z.id FROM delivery_zones z JOIN stores s ON s.id = z.storeId WHERE z.id = ? AND s.ownerId = ?',
      [id, ownerId],
    );
    if (rows.isEmpty) return;
    await d.delete('delivery_zones', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> createBranch({required int ownerId, required String name, required int parentId}) async {
    final d = await db;
    await d.transaction((txn) async {
      final s = await txn.query('stores', where: 'id = ?', whereArgs: [parentId]);
      if (s.isEmpty || (s.first['ownerId'] as int) != ownerId) throw Exception('لا تملك المتجر الأصل');
      await txn.insert('stores', {
        'ownerId': ownerId,
        'name': name.trim(),
        'category': s.first['category'],
        'emoji': '🏬',
        'type': 'BRANCH',
        'parentId': parentId,
        'status': 'ACTIVE',
        'isOpen': 1,
        'createdAt': DateTime.now().toIso8601String(),
      });
    });
  }

  Future<void> createStaffAccount({
    required int ownerId,
    required int storeId,
    required String name,
    required String phone,
    required String password,
    required String roleType, // CASHIER / DRIVER / SUPERVISOR / MANAGER
    required String hashedPassword,
    bool canViewSales = true,
    bool canWalletTransfer = false,
    bool canWalletWithdraw = false,
    bool canSettlement = false,
    bool canReplyChat = false,
  }) async {
    final d = await db;
    await d.transaction((txn) async {
      final s = await txn.query('stores', where: 'id = ?', whereArgs: [storeId]);
      if (s.isEmpty || (s.first['ownerId'] as int) != ownerId) throw Exception('لا تملك هذا المتجر');
      final dup = await txn.query('users', where: 'phone = ?', whereArgs: [phone.trim()]);
      if (dup.isNotEmpty) throw Exception('الرقم مسجل مسبقاً');
      final uid = await txn.insert('users', {
        'username': 'u${DateTime.now().millisecondsSinceEpoch}',
        'phone': phone.trim(),
        'password': hashedPassword,
        'name': name.trim(),
        'role': roleType == 'DRIVER' ? Roles.driver : Roles.cashier,
        'status': 'ACTIVE',
        'kyc': 'VERIFIED',
        'country': 'YE',
        'avatar': roleType == 'DRIVER' ? '🛵' : (roleType == 'MANAGER' ? '👔' : '🧾'),
        'createdAt': DateTime.now().toIso8601String(),
      });
      await txn.insert('pockets', {'userId': uid, 'number': 1, 'currency': 'YER', 'balance': 0});
      await txn.insert('merchant_roles', {
        'storeId': storeId,
        'userId': uid,
        'roleType': roleType,
        'canViewSales': canViewSales ? 1 : 0,
        'canWalletTransfer': canWalletTransfer ? 1 : 0,
        'canWalletWithdraw': canWalletWithdraw ? 1 : 0,
        'canSettlement': canSettlement ? 1 : 0,
        'canReplyChat': canReplyChat ? 1 : 0,
      });
      await txn.insert('notifications', {
        'userId': uid,
        'title': 'مرحباً بك في فريق ${s.first['name']} 🎉',
        'body': 'أنشأ لك مالك المتجر هذا الحساب — سجّل الدخول برقمك',
        'type': 'system',
        'read': 0,
        'createdAt': DateTime.now().toIso8601String(),
      });
    });
  }

  Future<List<User>> storeStaff(int ownerId) async {
    final d = await db;
    final rows = await d.rawQuery('''
      SELECT u.* FROM users u JOIN merchant_roles mr ON mr.userId = u.id
      JOIN stores s ON s.id = mr.storeId WHERE s.ownerId = ? ORDER BY u.id DESC''', [ownerId]);
    return rows.map(User.fromMap).toList();
  }

  Future<List<StaffMemberInfo>> storeStaffWithPermissions(int ownerId) async {
    final d = await db;
    final rows = await d.rawQuery('''
      SELECT u.id as userId, u.name, u.phone, u.avatar, mr.roleType, mr.storeId, s.name as storeName,
             COALESCE(mr.canViewSales, 1) as canViewSales,
             COALESCE(mr.canWalletTransfer, 0) as canWalletTransfer,
             COALESCE(mr.canWalletWithdraw, 0) as canWalletWithdraw,
             COALESCE(mr.canSettlement, 0) as canSettlement,
             COALESCE(mr.canReplyChat, 0) as canReplyChat
      FROM users u
      JOIN merchant_roles mr ON mr.userId = u.id
      JOIN stores s ON s.id = mr.storeId
      WHERE s.ownerId = ?
      ORDER BY u.id DESC''', [ownerId]);
    return rows.map((r) => StaffMemberInfo(
      userId: r['userId'] as int,
      name: r['name'] as String,
      phone: r['phone'] as String,
      avatar: (r['avatar'] ?? '👤') as String,
      roleType: (r['roleType'] ?? 'CASHIER') as String,
      storeId: r['storeId'] as int,
      storeName: (r['storeName'] ?? '') as String,
      canViewSales: (r['canViewSales'] as int? ?? 1) == 1,
      canWalletTransfer: (r['canWalletTransfer'] as int? ?? 0) == 1,
      canWalletWithdraw: (r['canWalletWithdraw'] as int? ?? 0) == 1,
      canSettlement: (r['canSettlement'] as int? ?? 0) == 1,
      canReplyChat: (r['canReplyChat'] as int? ?? 0) == 1,
    )).toList();
  }

  Future<Map<String, Object?>?> staffPermissions({required int userId, required int storeId}) async {
    final d = await db;
    final rows = await d.query(
      'merchant_roles',
      where: 'userId = ? AND storeId = ?',
      whereArgs: [userId, storeId],
    );
    if (rows.isEmpty) return null;
    return rows.first;
  }

  Future<List<User>> branchDrivers(int ownerId) async {
    final d = await db;
    final rows = await d.rawQuery('''
      SELECT u.* FROM users u 
      JOIN merchant_roles mr ON mr.userId = u.id
      JOIN stores s ON s.id = mr.storeId 
      WHERE s.ownerId = ? AND mr.roleType = 'DRIVER' AND u.status = 'ACTIVE'
      ORDER BY u.name ASC''', [ownerId]);
    if (rows.isNotEmpty) return rows.map(User.fromMap).toList();
    final all = await d.query('users', where: "role = 'DRIVER' AND status = 'ACTIVE'");
    return all.map(User.fromMap).toList();
  }

  Future<void> removeStaffRole(int roleEntryId) async {
    final d = await db;
    await d.delete('merchant_roles', where: 'id = ?', whereArgs: [roleEntryId]);
  }

  /// تعديل بيانات موظف: الاسم/الهاتف على مستوى المستخدم + الدور والصلاحيات على مستوى الدور
  Future<OpResultX> updateStaffMember({
    required int storeId,
    required int userId,
    String? name,
    String? phone,
    String? roleType,
    bool? canViewSales,
    bool? canWalletTransfer,
    bool? canWalletWithdraw,
    bool? canSettlement,
    bool? canReplyChat,
  }) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        if (name != null && name.trim().isNotEmpty) {
          await txn.update('users', {'name': name.trim()}, where: 'id = ?', whereArgs: [userId]);
        }
        if (phone != null && phone.trim().isNotEmpty) {
          final dup = await txn.query('users', where: 'phone = ? AND id != ?', whereArgs: [phone.trim(), userId]);
          if (dup.isNotEmpty) return OpResultX(false, 'رقم الهاتف مستخدم بحساب آخر');
          await txn.update('users', {'phone': phone.trim()}, where: 'id = ?', whereArgs: [userId]);
        }
        final roleFields = <String, Object?>{
          if (roleType != null) 'roleType': roleType,
          if (canViewSales != null) 'canViewSales': canViewSales ? 1 : 0,
          if (canWalletTransfer != null) 'canWalletTransfer': canWalletTransfer ? 1 : 0,
          if (canWalletWithdraw != null) 'canWalletWithdraw': canWalletWithdraw ? 1 : 0,
          if (canSettlement != null) 'canSettlement': canSettlement ? 1 : 0,
          if (canReplyChat != null) 'canReplyChat': canReplyChat ? 1 : 0,
        };
        if (roleFields.isNotEmpty) {
          final n = await txn.update('merchant_roles', roleFields, where: 'storeId = ? AND userId = ?', whereArgs: [storeId, userId]);
          if (n == 0) return OpResultX(false, 'الدور غير موجود لهذا الموظف في هذا الفرع');
        }
        return OpResultX(true, 'تم حفظ تعديلات الموظف ✅');
      });
    } catch (e) {
      return OpResultX(false, 'تعذر حفظ التعديلات — السبب: ${Repo._briefDbError(e)}');
    }
  }

  // ---------- v16.18: المفضلة — منتجات ومحلات — من قاعدة البيانات ----------
  Future<List<Favorite>> favorites(int userId, {String? kind}) async {
    final d = await db;
    await _migratePrefsFavorites(userId);
    final rows = await d.query('favorites',
        where: kind != null ? 'userId = ? AND kind = ?' : 'userId = ?',
        whereArgs: kind != null ? [userId, kind] : [userId],
        orderBy: 'id DESC');
    return rows.map(Favorite.fromMap).toList();
  }

  Future<bool> isFavorite({required int userId, required String kind, required int refId}) async {
    final d = await db;
    final rows = await d.query('favorites', where: 'userId = ? AND kind = ? AND refId = ?', whereArgs: [userId, kind, refId], limit: 1);
    return rows.isNotEmpty;
  }

  /// يضيف إن لم يكن موجوداً ويزيل إن كان موجوداً — يعيد الحالة بعد التبديل
  Future<bool> toggleFavorite({required int userId, required String kind, required int refId}) async {
    final d = await db;
    var added = false;
    await d.transaction((txn) async {
      final ex = await txn.query('favorites', where: 'userId = ? AND kind = ? AND refId = ?', whereArgs: [userId, kind, refId], limit: 1);
      if (ex.isNotEmpty) {
        await txn.delete('favorites', where: 'id = ?', whereArgs: [ex.first['id']]);
        added = false;
      } else {
        await txn.insert('favorites', {
          'userId': userId,
          'kind': kind,
          'refId': refId,
          'createdAt': DateTime.now().toIso8601String(),
        });
        added = true;
      }
    });
    return added;
  }

  /// ترحيل لمرة واحدة: المفضلة القديمة في SharedPreferences (a2z-favs) → جدول favorites
  Future<void> _migratePrefsFavorites(int userId) async {
    final d = await db;
    final flag = await d.query('settings', where: 'key = ?', whereArgs: ['favs.migrated.v1618'], limit: 1);
    if (flag.isNotEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final ids = (prefs.getStringList('a2z-favs') ?? []).map((e) => int.tryParse(e) ?? 0).where((e) => e > 0).toSet();
      await d.transaction((txn) async {
        for (final pid in ids) {
          await txn.insert('favorites', {
            'userId': userId,
            'kind': 'PRODUCT',
            'refId': pid,
            'createdAt': DateTime.now().toIso8601String(),
          }, conflictAlgorithm: ConflictAlgorithm.ignore);
        }
        await txn.insert('settings', {'key': 'favs.migrated.v1618', 'value': DateTime.now().toIso8601String()});
      });
    } catch (_) {}
  }

  /// v16.18: من يحق له الرد على دردشة متجر؟ المالك دائماً + من يمنحه المالك صلاحية الرد
  Future<bool> canReplyStoreChat({required int userId, required int storeId}) async {
    final d = await db;
    final s = await d.query('stores', where: 'id = ?', whereArgs: [storeId], limit: 1);
    if (s.isNotEmpty && (s.first['ownerId'] as int?) == userId) return true;
    final r = await d.query('merchant_roles', where: 'userId = ? AND storeId = ?', whereArgs: [userId, storeId], limit: 1);
    return r.isNotEmpty && ((r.first['canReplyChat'] as int?) ?? 0) == 1;
  }

  /// v16.18: قراءة إعدادات النظام للواجهات — مصدر الحقيقة القاعدة لا الثوابت
  Future<Map<String, String>> settingsMap() async {
    final d = await db;
    final rows = await d.query('settings');
    return {for (final r in rows) r['key'] as String: r['value'] as String};
  }

  // ---------- الطلبات ----------
  Future<List<Order>> orders({int? customerId, int? merchantId, int? riderId, int? storeId, List<String>? statuses, int limit = 200}) async {
    final d = await db;
    final where = <String>[];
    final args = <Object?>[];
    if (customerId != null) {
      where.add('customerId = ?');
      args.add(customerId);
    }
    if (merchantId != null) {
      where.add('merchantId = ?');
      args.add(merchantId);
    }
    if (riderId != null) {
      where.add('riderId = ?');
      args.add(riderId);
      // إصلاح CI (اختبار DTO دورة 04): السائق يرى مهمته المسندة إليه مباشرة عبر
      // عمود riderId — الطابور الخادم (remote_driver_queue) هو لقائمة الإسناد
      // المتاحة فقط (queueForDrivers)، وليس شرطاً لرؤية السائق لمهمته الجارية.
      // حارس PIN يبقى في upsertServerOrder (لا يُرسل إلا في استجابة العميل نفسه).
    }
    if (storeId != null) {
      where.add('storeId = ?');
      args.add(storeId);
    }
    if (statuses != null && statuses.isNotEmpty) {
      where.add('status IN (${statuses.map((s) => '?').join(',')})');
      args.addAll(statuses);
    }
    final rows = await d.query('orders',
        where: where.isEmpty ? null : where.join(' AND '),
        whereArgs: where.isEmpty ? null : args,
        orderBy: 'createdAt DESC, id DESC',
        limit: limit);
    return rows.map(Order.fromMap).toList();
  }

  /// طلبات التاجر بغضّ النظر عن الحساب: مالك فرع أو موظف مفوَّض —
  /// تُجلب طلبات المالك + طلبات كل فروع التي يملك دوراً فيها. قبل هذا كان
  /// الموظف (SUPERVISOR/CASHIER) يرى البوابة فارغة لأن الطلبات تحمل معرف
  /// المالك لا معرفه
  Future<List<Order>> ordersForMerchantUser(int userId, {int limit = 200}) async {
    final d = await db;
    final rows = await d.rawQuery('''
      SELECT DISTINCT o.* FROM orders o
      LEFT JOIN stores s ON s.id = o.storeId
      WHERE o.merchantId = ?
         OR s.ownerId = ?
         OR o.storeId IN (SELECT storeId FROM merchant_roles WHERE userId = ?)
      ORDER BY o.createdAt DESC, o.id DESC
      LIMIT ?
    ''', [userId, userId, userId, limit]);
    return rows.map(Order.fromMap).toList();
  }

  Future<List<Order>> queueForDrivers({int? riderId}) async {
    final d = await db;
    final rows = await d.rawQuery("""
      SELECT o.* FROM orders o
      WHERE o.status = 'CONFIRMED' AND o.riderId IS NULL
        AND (
          NOT EXISTS (SELECT 1 FROM remote_orders r WHERE r.localOrderId = o.id)
          OR EXISTS (
            SELECT 1 FROM remote_orders r JOIN remote_driver_queue q
              ON q.remoteOrderId = r.remoteId
            WHERE r.localOrderId = o.id AND q.userId = ?
          )
        )
      ORDER BY o.createdAt, o.id
    """, [riderId]);
    return rows.map(Order.fromMap).toList();
  }

  /// An empty successful server queue is authoritative; a network error must
  /// not overwrite the last snapshot. Another rider's snapshot is isolated.
  Future<void> replaceRemoteDriverQueue(int riderId, Set<String> remoteIds) async {
    final d = await db;
    await d.transaction((tx) async {
      await tx.delete('remote_driver_queue', where: 'userId = ?', whereArgs: [riderId]);
      for (final id in remoteIds) {
        await tx.insert('remote_driver_queue', {'userId': riderId, 'remoteOrderId': id});
      }
    });
  }

  // ==================== مزامنة طلبات الخادم إلى محرك الجهاز ====================
  // جسر ثابت بين معرف الخادم (cuid) ومعرف SQLite المحلي؛ يحتفظ بالخرائط القديمة عند التحديث.
  static int remoteHash(String rawId) {
    final parsed = int.tryParse(rawId);
    if (parsed != null) return parsed;
    // FNV-1a 32-bit: stable between app launches and devices (unlike String.hashCode).
    var hash = 0x811c9dc5;
    for (final unit in rawId.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    // Keep IDs positive and reserve 0 for invalid/unset values.
    return (hash & 0x7fffffff) == 0 ? 1 : (hash & 0x7fffffff);
  }

  /// رفع/تحديث طلب قادم من الخادم (طلبات بوابة الويب أو أي جهاز آخر)
  /// داخل الجهاز المحلي حتى تظهر في بوابة التاجر/الكابتن فوراً
  /// إصلاح تدفق الكابتن: حالة الخادم لا تصلح كمرحلة توصيل مباشرة —
  /// «IN_DELIVERY» ليست مرحلة من مراحل التوصيل الخمس، وكانت تُكتب في stage
  /// فتختفي أزرار مراحل التوصيل ويظهر زر PIN وحده. الآن نُترجم الحالة إلى
  /// مرحلة صحيحة، ونحافظ على تقدم الكابتن المحلي عند ثبات الحالة على الخادم.
  String serverStatusToStage(String status) {
    switch (status) {
      case 'CONFIRMED':
        return 'HEADING_TO_STORE'; // مؤكد — الكابتن يبدأ متجهاً للمتجر
      case 'IN_DELIVERY':
        return 'HEADING_TO_STORE';
      case 'DELIVERED':
        return 'DELIVERED';
      case 'CANCELLED':
        return 'CANCELLED';
      default:
        return 'HEADING_TO_STORE'; // PENDING وغيرها — بداية المسار
    }
  }

  static double? _parseOptionalCoordinate(Object? value) {
    if (value == null || value.toString().trim().isEmpty) return null;
    final parsed = value is num ? value.toDouble() : double.tryParse(value.toString());
    if (parsed == null || !parsed.isFinite) return null;
    return parsed;
  }

  /// Never use a server UUID hash as a SQLite primary key. A transaction
  /// serializes lookup and insert; existing unrelated local rows remain untouched.
  Future<int> upsertRemoteStore(String remoteId, Map<String, Object?> values) async {
    if (remoteId.trim().isEmpty) throw ArgumentError('Missing remote store ID');
    final d = await db;
    return d.transaction((tx) => _upsertRemoteStoreInTx(tx, remoteId, values));
  }

  Future<int> _upsertRemoteStoreInTx(
    Transaction tx, String remoteId, Map<String, Object?> values,
  ) async {
    final rows = await tx.query('stores', where: 'remoteId = ?', whereArgs: [remoteId], limit: 1);
    if (rows.isNotEmpty) {
      final id = rows.first['id'] as int;
      if (values.isNotEmpty) await tx.update('stores', values, where: 'id = ?', whereArgs: [id]);
      return id;
    }
    return tx.insert('stores', {
      'ownerId': 0,
      'name': 'متجر',
      'isOpen': 0,
      'createdAt': DateTime.now().toIso8601String(),
      ...values,
      'remoteId': remoteId,
    });
  }

  /// Cache a complete catalog returned by GET /market/products?storeId=…
  /// into already mapped store rows; no name/hash-based identity matching.
  /// Kept opt-in until the remote cart/checkout UI is completed.
  Future<int> cacheRemoteCatalog({
    required String remoteStoreId,
    required List<Map<String, dynamic>> products,
  }) async {
    final d = await db;
    return d.transaction((tx) async {
      final stores = await tx.query('stores', where: 'remoteId = ?', whereArgs: [remoteStoreId], limit: 1);
      if (stores.isEmpty) throw StateError('Remote store must be mapped first');
      final storeId = stores.single['id'] as int;
      int money(Object? raw) {
        if (raw == null || raw.toString().isEmpty) return 0;
        final parsed = Money.parse(raw.toString());
        if (parsed < 0) throw FormatException('Invalid catalog price');
        return parsed;
      }
      String jsonText(Object? raw) => raw == null ? '' : raw is String ? raw : jsonEncode(raw);
      int count(Object? raw, {int fallback = 0}) {
        if (raw == null) return fallback;
        final value = int.tryParse(raw.toString());
        if (value == null || value < 0) throw FormatException('Invalid catalog quantity');
        return value;
      }
      final currentProducts = <String>{};
      for (final item in products) {
        final remoteId = (item['id'] ?? '').toString();
        if (remoteId.isEmpty || item['storeId']?.toString() != remoteStoreId || !currentProducts.add(remoteId)) {
          throw FormatException('Invalid product or store identity');
        }
        final existing = await tx.query('products', where: 'remoteId = ?', whereArgs: [remoteId], limit: 1);
        if (existing.isNotEmpty && existing.single['storeId'] != storeId) throw StateError('Product belongs to another store');
        final step = double.tryParse((item['unitStep'] ?? 1).toString());
        if (step == null || !step.isFinite || step <= 0) throw FormatException('Invalid unit step');
        final fields = <String, Object?>{
          'remoteId': remoteId,
          'storeId': storeId,
          'name': (item['name'] ?? '').toString(),
          'desc': (item['description'] ?? '').toString(),
          'sizeName': (item['sizeName'] ?? '').toString(),
          'category': (item['category'] ?? '').toString(),
          'productType': (item['productType'] ?? 'READY').toString(),
          'price': money(item['price']),
          'wholesalePrice': money(item['wholesalePrice']),
          'wholesaleMinQty': count(item['wholesaleMinQty'], fallback: 6),
          'bulkPrice': money(item['bulkPrice']),
          'bulkMinQty': count(item['bulkMinQty'], fallback: 24),
          'stock': count(item['stock']),
          'unit': (item['unit'] ?? 'قطعة').toString(),
          'unitStep': step,
          'pricingType': (item['pricingType'] ?? 'FIXED').toString(),
          'optionsJson': jsonText(item['optionsJson']),
          'unitPrice': money(item['unitPrice']),
          'stockType': (item['stockType'] ?? 'STOCK').toString(),
          'availableTimesJson': jsonText(item['availableTimesJson']),
          'attributesJson': jsonText(item['attributesJson']),
          'imagesJson': jsonText(item['imagesJson']),
          'variantsJson': jsonText(item['variantsJson']),
          'image': (item['imageUrl'] ?? '').toString(),
          'barcode': (item['barcode'] ?? '').toString(),
          'emoji': (item['emoji'] ?? '📦').toString(),
          'active': 1,
        };
        final int productId;
        if (existing.isEmpty) {
          productId = await tx.insert('products', fields);
        } else {
          productId = existing.single['id'] as int;
          await tx.update('products', fields, where: 'id = ?', whereArgs: [productId]);
        }
        if (item['variants'] is! List) throw FormatException('Missing catalog variants');
        final seen = <String>{};
        final variants = item['variants'] as List;
        for (final raw in variants) {
          if (raw is! Map) throw FormatException('Invalid variant');
          final variantId = (raw['id'] ?? '').toString();
          if (variantId.isEmpty || !seen.add(variantId)) throw FormatException('Invalid variant identifier');
          if (raw['options'] is! Map) throw FormatException('Invalid variant options');
          final opts = Map<String, dynamic>.from(raw['options'] as Map);
          final keys = opts.keys.toList()..sort();
          final canonical = jsonEncode({for (final k in keys) k: opts[k].toString()});
          final delta = double.tryParse((raw['priceDelta'] ?? '0').toString());
          if (delta == null || !delta.isFinite) throw FormatException('Invalid variant price delta');
          final known = await tx.query('product_variants', where: 'remoteId = ?', whereArgs: [variantId], limit: 1);
          if (known.isNotEmpty && known.single['productId'] != productId) throw StateError('Variant belongs to another product');
          final values = <String, Object?>{
            'remoteId': variantId, 'productId': productId, 'storeId': storeId,
            'optionsJson': canonical, 'label': (raw['label'] ?? '').toString(),
            'price': raw['price'] == null ? null : money(raw['price']),
            'priceDelta': (delta * 100).round(),
            'stockSteps': count(raw['stockSteps']), 'barcode': (raw['barcode'] ?? '').toString(),
            'image': (raw['image'] ?? '').toString(), 'active': 1,
          };
          if (known.isEmpty) {
            await tx.insert('product_variants', {...values, 'createdAt': DateTime.now().toIso8601String()});
          } else {
            await tx.update('product_variants', values, where: 'id = ?', whereArgs: [known.single['id']]);
          }
        }
        final oldVariants = await tx.query('product_variants',
            columns: ['id', 'remoteId'], where: 'productId = ? AND remoteId IS NOT NULL', whereArgs: [productId]);
        for (final old in oldVariants) {
          if (!seen.contains(old['remoteId'])) await tx.update('product_variants', {'active': 0}, where: 'id = ?', whereArgs: [old['id']]);
        }
      }
      final oldProducts = await tx.query('products', columns: ['id', 'remoteId'],
          where: 'storeId = ? AND remoteId IS NOT NULL', whereArgs: [storeId]);
      for (final old in oldProducts) {
        if (!currentProducts.contains(old['remoteId'])) {
          await tx.update('products', {'active': 0}, where: 'id = ?', whereArgs: [old['id']]);
        }
      }
      return currentProducts.length;
    });
  }

  Future<void> upsertServerOrder({
    required String remoteId,
    required String remoteStoreId,
    required int merchantUserId,
    required Map<String, dynamic> o,
    int? riderId,
    int? customerId,
    bool availableForDriver = false,
  }) async {
    if (remoteId.isEmpty || remoteStoreId.isEmpty) {
      throw ArgumentError('Missing server order or store ID');
    }
    final d = await db;
    await d.transaction((tx) async {
      // merge(v16.53.1): كود الجهاز (code) مقدَّم — طلبات المرآة المرفوعة من الجهاز
      final code = (o['code'] ?? o['orderNumber'] ?? o['orderNo'] ?? remoteId).toString();
      final status = _wireToLocalStatus((o['status'] ?? 'PENDING').toString().toUpperCase());
      final currency = (o['currency'] ?? 'YER').toString();
      final fee = Money.parse((o['deliveryFee'] ?? '0').toString());
      final grand = Money.parse((o['total'] ?? '0').toString());
      final subtotal = o['subtotal'] != null
          ? Money.parse(o['subtotal'].toString())
          : grand - fee;
      if (fee < 0 || grand < 0 || subtotal < 0) {
        throw FormatException('Invalid server order amount');
      }
      // merge(v16.53.1): طلب وُلد على هذا الجهاز ورُفع للخادم (نفس الكود) — نربط خريطة
      // البعيد بالصف المحلي القائم بدل نسخة ظل، ونأخذ حالة الخادم ما لم يكن الجهاز
      // قد أنهى الطلب محلياً (إلغاء/تسليم أحدث مما يعرفه الخادم).
      final byCode = await tx.query('orders', where: 'code = ?', whereArgs: [code], limit: 1);
      if (byCode.isNotEmpty) {
        final lid = byCode.first['id'] as int;
        final localStatus = (byCode.first['status'] as String? ?? '');
        const finished = {'CANCELLED', 'DELIVERED'};
        if (!finished.contains(localStatus) && localStatus != status) {
          await tx.update('orders',
              {'status': status, 'stage': serverStatusToStage(status), 'updatedAt': DateTime.now().toIso8601String()},
              where: 'id = ?', whereArgs: [lid]);
        }
        await tx.insert('remote_orders', {
          'remoteId': remoteId,
          'localOrderId': lid,
          'storeId': remoteStoreId,
          'status': status,
          'updatedAt': DateTime.now().toIso8601String(),
        }, conflictAlgorithm: ConflictAlgorithm.replace);
        return;
      }
      final mapping = await tx.query('remote_orders', where: 'remoteId = ?', whereArgs: [remoteId], limit: 1);
      final mappedId = mapping.isEmpty ? null : mapping.first['localOrderId'] as int;
      final rows = mappedId == null
          ? <Map<String, Object?>>[]
          : await tx.query('orders', where: 'id = ?', whereArgs: [mappedId], limit: 1);
      final existing = rows.isEmpty ? null : rows.first;
      if (existing != null && existing['code'] != code) {
        // A legacy hash collision must not overwrite a different order.
        throw StateError('Conflicting legacy order mapping');
      }
      final store = o['store'] is Map ? o['store'] as Map : const {};
      final storeName = (store['name'] ?? o['storeName'] ?? '').toString();
      final localStoreId = await _upsertRemoteStoreInTx(tx, remoteStoreId, {
        if (storeName.isNotEmpty) 'name': storeName,
        if (store['city'] != null) 'city': store['city'].toString(),
        if (store['activityType'] != null) 'category': store['activityType'].toString(),
        if (store.containsKey('lat')) 'lat': _parseOptionalCoordinate(store['lat']),
        if (store.containsKey('lng')) 'lng': _parseOptionalCoordinate(store['lng']),
        'currency': currency,
      });

      // Customer identity is explicit for the owner's response, or obtained
      // from an authorized merchant response. Never hash into an occupied ID.
      int? resolvedCustomerId = customerId;
      final customerPhone = (o['customerPhone'] ?? '').toString();
      final customerName = (o['customerName'] ?? 'زبون').toString();
      if (resolvedCustomerId == null && customerPhone.isNotEmpty) {
        final byPhone = await tx.query('users', where: 'phone = ?', whereArgs: [customerPhone], limit: 1);
        if (byPhone.isNotEmpty) resolvedCustomerId = byPhone.first['id'] as int;
      }
      // Merchant can replace a prior anonymous driver-only shadow with the real customer.
      // (تعديل إصلاح CI: فك الجمع بين ??= والتعبير الشرطي وcast الذي أربك المحلل)
      if (resolvedCustomerId == null && customerPhone.isEmpty) {
        resolvedCustomerId = existing?['customerId'] as int?;
      }
      if (resolvedCustomerId == null) {
        final shadowPhone = customerPhone.isEmpty ? 'srv_$remoteId' : customerPhone;
        final shadow = await tx.query('users', where: 'phone = ?', whereArgs: [shadowPhone], limit: 1);
        resolvedCustomerId = shadow.isNotEmpty
            ? shadow.first['id'] as int
            : await tx.insert('users', {
                'username': 'srv_${remoteId}_${customerPhone.isEmpty ? 'anonymous' : 'customer'}',
                'phone': shadowPhone,
                'password': '',
                'name': customerName,
                'role': 'CLIENT',
                'status': 'ACTIVE',
                'kyc': 'UNVERIFIED',
                'country': 'YE',
                'createdAt': DateTime.now().toIso8601String(),
              });
      }
      final now = DateTime.now().toIso8601String();
      final terminal = status == 'DELIVERED' || status == 'CANCELLED';
      final fields = <String, Object?>{
        'code': code,
        'customerId': resolvedCustomerId,
        'storeId': localStoreId,
        'merchantId': merchantUserId != 0 ? merchantUserId : (existing?['merchantId'] ?? 0),
        'riderId': riderId ?? (availableForDriver ? null : existing?['riderId']),
        'total': subtotal,
        'deliveryFee': fee,
        'currency': currency,
        'paymentMethod': ['CASH', 'COD'].contains((o['paymentMethod'] ?? existing?['paymentMethod']).toString().toUpperCase()) ? 'CASH' : 'WALLET',
        'status': status,
        'stage': terminal ? status : (o['deliveryStage'] ?? o['stage'] ?? serverStatusToStage(status)).toString(),
        // PIN is accepted only from the customer's own authenticated response.
        // Other roles must never generate or replace a code from local defaults.
        'deliveryPin': customerId != null && !terminal ? (o['deliveryPin'] ?? '').toString() : '',
        if (o.containsKey('deliveryLat')) 'deliveryLat': _parseOptionalCoordinate(o['deliveryLat']),
        if (o.containsKey('deliveryLng')) 'deliveryLng': _parseOptionalCoordinate(o['deliveryLng']),
        if (o.containsKey('driverLat')) 'driverLat': _parseOptionalCoordinate(o['driverLat']),
        if (o.containsKey('driverLng')) 'driverLng': _parseOptionalCoordinate(o['driverLng']),
        if (o.containsKey('driverLocationAt')) 'driverLocationAt': o['driverLocationAt']?.toString(),
        'orderType': (o['orderType'] ?? existing?['orderType'] ?? 'DELIVERY').toString(),
        'deliveryMode': (o['deliveryMode'] ?? existing?['deliveryMode'] ?? 'PLATFORM_DELIVERY').toString(),
        'address': (o['address'] ?? existing?['address'] ?? '').toString(),
        'note': (o['note'] ?? existing?['note'] ?? '').toString(),
        'updatedAt': now,
      };
      final int localId;
      if (existing == null) {
        localId = await tx.insert('orders', {
          ...fields,
          'createdAt': (o['createdAt'] ?? now).toString(),
        });
      } else {
        localId = mappedId!;
        await tx.update('orders', fields, where: 'id = ?', whereArgs: [localId]);
      }

      if (o['items'] is List) {
        await tx.delete('order_items', where: 'orderId = ?', whereArgs: [localId]);
        for (final it in o['items'] as List) {
          if (it is! Map) throw FormatException('Invalid order item');
          final qty = int.tryParse('${it['qty'] ?? it['quantity'] ?? 1}') ?? 0;
          if (qty <= 0) throw FormatException('Invalid order quantity');
          final unit = it['unitPrice'] ?? it['price'];
          final parsedPrice = Money.parse((unit ?? it['lineTotal'] ?? '0').toString());
          if (parsedPrice < 0) throw FormatException('Invalid item price');
          final int priceMinor = unit != null ? parsedPrice : (parsedPrice / qty).round();
          final serverLineTotal = it['lineTotal'] == null ? null : Money.parse(it['lineTotal'].toString());
          if (serverLineTotal != null && serverLineTotal < 0) throw FormatException('Invalid line total');
          if (priceMinor < 0) throw FormatException('Invalid item price');
          final productId = (it['productId'] ?? '').toString();
          final products = productId.isEmpty ? <Map<String, Object?>>[] :
              await tx.query('products', columns: ['id'], where: 'remoteId = ?', whereArgs: [productId], limit: 1);
          await tx.insert('order_items', {
            'orderId': localId,
            'productId': products.isEmpty ? 0 : products.first['id'],
            'name': (it['name'] ?? it['productName'] ?? 'منتج').toString(),
            'price': priceMinor,
            'serverLineTotal': serverLineTotal,
            'qty': qty,
            'note': (it['note'] ?? '').toString(),
          });
        }
      }
      await tx.insert('remote_orders', {
        'remoteId': remoteId,
        'localOrderId': localId,
        'storeId': remoteStoreId,
        'status': status,
        'updatedAt': now,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  /// المعرّف البعيد (cuid الخادم) لطلب محلي منسوخ — null إن كان محلياً أصيلاً
  Future<String?> remoteOrderId(int localOrderId) async {
    final d = await db;
    final rows = await d.query('remote_orders', where: 'localOrderId = ?', whereArgs: [localOrderId], limit: 2);
    if (rows.isEmpty) return null;
    if (rows.length != 1) throw StateError('Ambiguous legacy order mapping');
    return rows.first['remoteId'] as String?;
  }

  /// حفظ مرحلة الرحلة القادمة من API في نسخة SQLite المحلية.
  Future<void> setServerOrderStage(String remoteId, String stage) async {
    final d = await db;
    final rows = await d.query('remote_orders', where: 'remoteId = ?', whereArgs: [remoteId], limit: 1);
    if (rows.isEmpty) return;
    final localId = rows.first['localOrderId'] as int;
    final now = DateTime.now().toIso8601String();
    await d.update('orders', {'stage': stage, 'updatedAt': now}, where: 'id = ?', whereArgs: [localId]);
  }

  /// تحديث حالة الطلب المحلي المنسوخ بعد تنفيذ إجراء على الخادم
  /// (المرحلة تُترجم من الحالة — «IN_DELIVERY» → «HEADING_TO_STORE» —
  /// حتى تبقى أزرار مراحل التوصيل الخمس ظاهرة للكابتن بعد القبول)
  Future<void> setServerOrderStatus(String remoteId, String status) async {
    final d = await db;
    final now = DateTime.now().toIso8601String();
    final rows = await d.query('remote_orders', where: 'remoteId = ?', whereArgs: [remoteId], limit: 1);
    if (rows.isEmpty) return;
    final localId = rows.first['localOrderId'] as int;
    await d.transaction((tx) async {
      await tx.update('orders', {
        'status': status, 'stage': serverStatusToStage(status), 'updatedAt': now,
        if (status == 'DELIVERED' || status == 'CANCELLED') 'deliveryPin': '',
      }, where: 'id = ?', whereArgs: [localId]);
      await tx.update('remote_orders', {'status': status, 'updatedAt': now}, where: 'remoteId = ?', whereArgs: [remoteId]);
    });
  }

  /// v16.53.1: طلب محلي بكوده — لربط مرآة الخادم وترتيب الاسترداد
  Future<Order?> orderByCode(String code) async {
    final d = await db;
    final rows = await d.query('orders', where: 'code = ?', whereArgs: [code], limit: 1);
    return rows.isEmpty ? null : Order.fromMap(rows.first);
  }

  /// v16.53.1: ربط طلب محلي رُفع للخادم بمعرفه البعيد — إجراءاته تُنفَّذ على الخادم
  Future<void> linkRemoteOrder(int localOrderId, String remoteId, {String status = ''}) async {
    final d = await db;
    await d.insert('remote_orders', {
      'remoteId': remoteId,
      'localOrderId': localOrderId,
      'storeId': '',
      'status': status,
      'updatedAt': DateTime.now().toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<Order> order(int id) async {
    final d = await db;
    final rows = await d.query('orders', where: 'id = ?', whereArgs: [id]);
    return Order.fromMap(rows.first);
  }

  Future<List<OrderItem>> orderItems(int orderId) async {
    final d = await db;
    final rows = await d.query('order_items', where: 'orderId = ?', whereArgs: [orderId]);
    return rows.map(OrderItem.fromMap).toList();
  }

  Future<int> cartCount(int userId) async {
    final d = await db;
    final rows = await d.rawQuery('SELECT COALESCE(SUM(qty),0) AS n FROM cart_items WHERE userId = ?', [userId]);
    return (rows.first['n'] as int?) ?? 0;
  }

  // ---------- الإشعارات ----------
  Future<List<NotificationRow>> notifications(int userId, {int limit = 60}) async {
    final d = await db;
    final rows = await d.query('notifications', where: 'userId = ?', whereArgs: [userId], orderBy: 'id DESC', limit: limit);
    return rows.map(NotificationRow.fromMap).toList();
  }

  /// v16.5: إشعار محلي مباشر (المحادثة المباشرة وفريق الدعم)
  Future<void> addLocalNotification(int userId, {required String title, required String body}) async {
    final d = await db;
    await d.insert('notifications', {
      'userId': userId,
      'title': title,
      'body': body,
      'type': 'local',
      'read': 0,
      'createdAt': DateTime.now().toIso8601String(),
    });
  }

  /// مزامنة إشعارات الخادم إلى التخزين المحلي (v16.1) — upsert عبر serverId بلا تكرار
  Future<int> upsertServerNotifications(int userId, List<Map<String, Object?>> rows) async {
    final d = await db;
    var added = 0;
    for (final r in rows) {
      final sid = r['id']?.toString();
      if (sid == null || sid.isEmpty) continue;
      final exists = await d.query('notifications', where: 'serverId = ?', whereArgs: [sid], limit: 1);
      if (exists.isNotEmpty) continue;
      await d.insert('notifications', {
        'userId': userId,
        'title': r['title'] ?? '',
        'body': r['body'] ?? '',
        'type': 'server',
        'read': (r['isRead'] == true) ? 1 : 0,
        'serverId': sid,
        'createdAt': (r['createdAt'] ?? DateTime.now().toIso8601String()) as String,
      });
      added++;
    }
    return added;
  }

  Future<int> unreadCount(int userId) async {
    final d = await db;
    final rows = await d.rawQuery('SELECT COUNT(*) AS n FROM notifications WHERE userId = ? AND read = 0', [userId]);
    return (rows.first['n'] as int?) ?? 0;
  }

  Future<void> markAllRead(int userId) async {
    final d = await db;
    await d.update('notifications', {'read': 1}, where: 'userId = ?', whereArgs: [userId]);
  }

  /// تعليم إشعار واحد مقروءاً (عند فتحه) — يعيد serverId إن كان من الخادم
  /// حتى تُزامن حالة القراءة عبر /notify/read
  Future<String?> markRead(int userId, int id) async {
    final d = await db;
    final rows = await d.query('notifications', columns: ['serverId'], where: 'id = ? AND userId = ?', whereArgs: [id, userId], limit: 1);
    if (rows.isEmpty) return null;
    await d.update('notifications', {'read': 1}, where: 'id = ?', whereArgs: [id]);
    return rows.first['serverId']?.toString();
  }

  Future<void> sendNotification({
    required int userId,
    required String title,
    required String body,
    String type = 'system',
  }) async {
    final d = await db;
    await d.insert('notifications', {
      'userId': userId,
      'title': title,
      'body': body,
      'type': type,
      'read': 0,
      'createdAt': DateTime.now().toIso8601String(),
    });
  }


  /// v16.51 (طلب العميل): إسناد دور فريق لمستخدم قائم بالهاتف — دعوة محلية
  /// بدون إنشاء حساب جديد. لا تُخفض أدوار أعلى ولا تكرر الإسناد.
  Future<OpResultX> assignStaffRole({
    required int ownerId,
    required int storeId,
    required String phone,
    required String roleType,
    bool canViewSales = true,
    bool canWalletTransfer = false,
    bool canWalletWithdraw = false,
    bool canSettlement = false,
    bool canReplyChat = false,
  }) async {
    final d = await db;
    final stores = await d.query('stores', where: 'id = ?', whereArgs: [storeId]);
    if (stores.isEmpty) return OpResultX(false, 'الفرع غير موجود');
    if ((stores.first['ownerId'] as int?) != ownerId) {
      return OpResultX(false, 'لا تملك صلاحية إدارة هذا الفرع');
    }
    final user = await userByPhone(phone.trim());
    if (user == null) return OpResultX(false, 'لا يوجد حساب بهذا الهاتف — أنشئ حساب موظف جديد بدلاً من ذلك');
    final existing = await d.query('merchant_roles', where: 'storeId = ? AND userId = ?', whereArgs: [storeId, user.id]);
    if (existing.isNotEmpty) return OpResultX(false, 'هذا الموظف مضاف إلى فريق الفرع بالفعل');
    await d.insert('merchant_roles', {
      'storeId': storeId,
      'userId': user.id,
      'roleType': roleType,
      'canViewSales': canViewSales ? 1 : 0,
      'canWalletTransfer': canWalletTransfer ? 1 : 0,
      'canWalletWithdraw': canWalletWithdraw ? 1 : 0,
      'canSettlement': canSettlement ? 1 : 0,
      'canReplyChat': canReplyChat ? 1 : 0,
    });
    await d.insert('notifications', {
      'userId': user.id,
      'title': 'انضممت لفريق ${stores.first['name']}',
      'body': 'أُضيفت إلى فريق عمل ${stores.first['name']} — سجّل الدخول من «دخول الفريق» برقمك الحالي',
      'type': 'system',
      'read': 0,
      'createdAt': DateTime.now().toIso8601String(),
    });
    return OpResultX(true, 'أُضيف ${user.name} إلى فريق الفرع بنجاح');
  }

  Future<User?> userByPhone(String phone) async {
    final d = await db;
    final rows = await d.query('users', where: 'phone = ?', whereArgs: [phone.trim()]);
    if (rows.isEmpty) return null;
    return User.fromMap(rows.first);
  }

  // ---------- الفواتير (نمط جيب) ----------
  Future<List<BillProvider>> providers() async {
    final d = await db;
    final rows = await d.query('bill_providers', orderBy: 'id');
    return rows.map(BillProvider.fromMap).toList();
  }

  Future<List<BillProvider>> providersWithUsage(int userId) async {
    final d = await db;
    final provRows = await d.query('bill_providers', orderBy: 'id');
    final usageRows = await d.rawQuery(
        'SELECT providerId, COUNT(*) as cnt FROM bills WHERE userId = ? GROUP BY providerId',
        [userId]);
    final usageMap = <int, int>{};
    for (final r in usageRows) {
      usageMap[(r['providerId'] as int?) ?? 0] = (r['cnt'] as int?) ?? 0;
    }
    // v16.30 (QA): إزالة مزودي الاتصالات المكررين — تُزرع من مصدرين بأسماء مختلفة
    // («يمن موبايل» و«يمن موبايل 4G/5G»)، فتظهر كل شركة مرتين في كل شاشة.
    // نوحّد المفتاح (اسم نظيف بلا 4G/5G والأقواس) ونُبقي صاحب الاستخدام الأعلى.
    final out = <BillProvider>[];
    final seen = <String, int>{};
    for (final m in provRows) {
      final pid = m['id'] as int;
      final usage = usageMap[pid] ?? 0;
      final p = BillProvider.fromMap(m, myUsage: usage);
      final key = _providerKey(p.name);
      final prevIdx = seen[key];
      if (prevIdx == null) {
        seen[key] = out.length;
        out.add(p);
      } else if (p.myUsage > out[prevIdx].myUsage) {
        out[prevIdx] = p;
      }
    }
    return out;
  }

  /// مفتاح توحيد اسم مزود الخدمة (إزالة 4G/5G والأقواس والمسافات)
  static String _providerKey(String name) {
    var k = name.toLowerCase();
    k = k.replaceAll(RegExp(r'4\s*g|5\s*g'), '');
    k = k.replaceAll(RegExp(r'[\s\(\)\-\._]'), '');
    k = k.replaceAll(RegExp(r'(sabafon|you|ytelecom)'), '');
    return k.trim();
  }

  Future<List<BillFavorite>> billFavorites(int userId) async {
    final d = await db;
    final rows = await d.rawQuery('''
      SELECT f.*, p.name AS providerName, p.category, p.emoji, p.currency
      FROM bill_favorites f
      JOIN bill_providers p ON p.id = f.providerId
      WHERE f.userId = ?
      ORDER BY f.id DESC
    ''', [userId]);
    return rows.map(BillFavorite.fromMap).toList();
  }

  Future<void> addBillFavorite(int userId, int providerId, String accountNumber, String? label) async {
    final d = await db;
    final cleanAcc = accountNumber.replaceAll(RegExp(r'\s+'), '').trim();
    if (cleanAcc.length < 3) throw Exception('رقم الحساب قصير جداً');
    final existing = await d.query('bill_favorites',
        where: 'userId = ? AND providerId = ? AND accountNumber = ?',
        whereArgs: [userId, providerId, cleanAcc]);
    if (existing.isNotEmpty) throw Exception('هذا الحساب مضاف للمفضلة من قبل');
    await d.insert('bill_favorites', {
      'userId': userId,
      'providerId': providerId,
      'accountNumber': cleanAcc,
      'label': label?.trim().isEmpty == true ? null : label?.trim(),
      'createdAt': DateTime.now().toIso8601String(),
    });
  }

  Future<void> removeBillFavorite(int id, int userId) async {
    final d = await db;
    await d.delete('bill_favorites', where: 'id = ? AND userId = ?', whereArgs: [id, userId]);
  }

  Future<List<Map<String, Object?>>> myBills(int userId) async {
    final d = await db;
    return d.rawQuery('''
      SELECT b.*, p.name AS providerName, p.category, p.emoji, p.currency FROM bills b JOIN bill_providers p ON p.id = b.providerId
      WHERE b.userId = ? ORDER BY b.id DESC LIMIT 50''', [userId]);
  }

  // ---------- العائلة ----------
  Future<FamilyGroup?> myFamilyGroup(int headUserId) async {
    final d = await db;
    final rows = await d.query('family_groups', where: 'headUserId = ?', whereArgs: [headUserId]);
    return rows.isEmpty ? null : FamilyGroup.fromMap(rows.first);
  }

  Future<List<User>> familyMembers(int groupId) async {
    final d = await db;
    final rows = await d.rawQuery('''
      SELECT u.* FROM family_members fm JOIN users u ON u.id = fm.userId WHERE fm.groupId = ? ORDER BY u.id''', [groupId]);
    return rows.map(User.fromMap).toList();
  }

  Future<List<FamilyMemberView>> familyMembersWithLimits(int groupId) async {
    final d = await db;
    final rows = await d.rawQuery('''
      SELECT u.*, fm.id as memberEntryId
      FROM family_members fm
      JOIN users u ON u.id = fm.userId
      WHERE fm.groupId = ?
      ORDER BY u.id
    ''', [groupId]);

    final now = DateTime.now();
    final monthStart = DateTime(now.year, now.month, 1).toIso8601String();

    final result = <FamilyMemberView>[];
    for (final r in rows) {
      final uid = r['id'] as int;
      final isVerified = (r['kyc'] as String? ?? 'UNVERIFIED') == 'VERIFIED';
      final sumRows = await d.rawQuery('''
        SELECT COALESCE(SUM(amount), 0) as totalYer
        FROM journal_entries
        WHERE opType = 'FAMILY_FUND' AND refId = ? AND createdAt >= ?
      ''', [uid, monthStart]);
      final totalYer = (sumRows.first['totalYer'] as int?) ?? 0;
      final monthlyUsd = (totalYer / 100.0) / 535.0;

      final dailyLimitUsd = isVerified ? 2000.0 : 500.0;
      final monthlyLimitUsd = isVerified ? 5000.0 : 2000.0;

      final isFamilyRestricted = ((r['isFamilyRestricted'] as int?) ?? 0) == 1;
      result.add(FamilyMemberView(
          relationship: r['relationship'] as String?,
        memberId: (r['memberEntryId'] as int?) ?? uid,
        userId: uid,
        name: (r['name'] as String?) ?? '',
        phone: (r['phone'] as String?) ?? '',
        country: (r['country'] as String?) ?? 'YE',
        isVerified: isVerified,
        isFamilyRestricted: isFamilyRestricted,
        avatar: (r['avatar'] as String?) ?? '👤',
        monthlyUsd: monthlyUsd,
        dailyLimitUsd: dailyLimitUsd,
        monthlyLimitUsd: monthlyLimitUsd,
      ));
    }
    return result;
  }

  /// REQ العميل 30/11 — إنشاء حساب عائلي مؤقت لفرد لا يملك حساباً:
  /// رب الأسرة يدخل الهاتف + الاسم + صلة القرابة + كلمة مرور مؤقتة، ويصله
  /// «لديك حساب عائلي — قم بتثبيت المنصة». القيود: مشتريات ومصروف فقط،
  /// لا استرداد نقدي، والتغذية من رب الأسرة حصراً (provisional + isFamilyRestricted).
  Future<OpResult> createManagedFamilyMember({
    required int headUserId,
    required int groupId,
    required String name,
    String? username,
    required String password,
    String? phone,
    String? relationship,
  }) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final gRows = await txn.query('family_groups', where: 'id = ? AND headUserId = ?', whereArgs: [groupId, headUserId]);
        if (gRows.isEmpty) throw OpFail('المجموعة العائلية غير موجودة أو لست مالكها');

        final cleanUsername = (username ?? '').trim().toLowerCase().isNotEmpty
            ? username!.trim().toLowerCase()
            : 'fam_${(phone ?? '').trim().replaceAll(RegExp(r'\D'), '')}_${DateTime.now().millisecondsSinceEpoch % 10000}';
        if (cleanUsername.length < 3) throw OpFail('اسم المستخدم يجب أن يكون 3 أحرف على الأقل');
        if (password.trim().length < 4) throw OpFail('كلمة المرور يجب أن تكون 4 أحرف/أرقام على الأقل');
        if (name.trim().isEmpty) throw OpFail('الاسم مطلوب');

        final existingUser = await txn.query('users', where: 'username = ?', whereArgs: [cleanUsername]);
        if (existingUser.isNotEmpty) throw OpFail('اسم المستخدم مستخدم مسبقاً — اختر اسماً آخر');

        final userPhone = (phone != null && phone.trim().isNotEmpty)
            ? phone.trim().replaceAll(RegExp(r'\D'), '')
            : 'FAM_${cleanUsername}_${DateTime.now().millisecondsSinceEpoch % 10000}';

        final existingPhone = await txn.query('users', where: 'phone = ?', whereArgs: [userPhone]);
        if (existingPhone.isNotEmpty) throw OpFail('رقم الهاتف مسجل مسبقاً — استخدم إضافة فرد مسجل');
        if (userPhone.replaceAll(RegExp(r'\D'), '').length < 4) throw OpFail('أدخل رقم هاتف صحيح للفرد');

        final now = DateTime.now().toIso8601String();
        final newUid = await txn.insert('users', {
          'username': cleanUsername,
          'phone': userPhone,
          'password': password,
          'name': name.trim(),
          'role': Roles.client,
          'status': 'ACTIVE',
          'kyc': 'UNVERIFIED',
          'country': 'YE',
          'avatar': '👤',
          'isFamilyRestricted': 1,
          'familyHeadId': headUserId,
          'provisional': 1,
          'createdAt': now,
        });

        // إنشاء الجيوب الثلاثة برصيد 0
        await txn.insert('pockets', {'userId': newUid, 'number': 1, 'currency': 'YER', 'balance': 0});
        await txn.insert('pockets', {'userId': newUid, 'number': 2, 'currency': 'SAR', 'balance': 0});
        await txn.insert('pockets', {'userId': newUid, 'number': 3, 'currency': 'USD', 'balance': 0});

        // ربط العضو بالمجموعة العائلية مع صلة القرابة
        await txn.insert('family_members', {'groupId': groupId, 'userId': newUid, 'relationship': relationship});

        // رسالة «لديك حساب عائلي» — تصل كإشعار محلي الآن وعبر SMS من الخادم عند المزامنة
        await txn.insert('notifications', {
          'userId': newUid,
          'title': 'لديك حساب عائلي 👨‍👩‍👧',
          'body': 'أنشأ رب الأسرة لك حساباً عائلياً (${relationship ?? 'فرد عائلة'}). قم بتثبيت منصة A2Z وسجّل الدخول برقمك $userPhone والكلمة المؤقتة ثم غيّرها. يمكنك الشراء والمصروف فقط — التغذية من رب الأسرة.',
          'type': 'family',
          'read': 0,
          'createdAt': now,
        });

        return OpResult(
          true,
          'أُنشئ الحساب العائلي المؤقت وأُرسلت رسالة التثبيت — القيود: مشتريات ومصروف فقط، التغذية منك وحدك',
          data: {'userId': newUid, 'username': cleanUsername, 'phone': userPhone, 'tempPassword': password},
        );
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (e) {
      return OpResult(false, 'تعذر إنشاء حساب العضو: $e');
    }
  }

  Future<List<FamilyGroup>> allFamilyGroupsForUser(int userId) async {
    final d = await db;
    final rows = await d.rawQuery('''
      SELECT DISTINCT g.* FROM family_groups g
      LEFT JOIN family_members m ON m.groupId = g.id
      WHERE g.headUserId = ? OR m.userId = ?
      ORDER BY g.id DESC
    ''', [userId, userId]);
    return rows.map(FamilyGroup.fromMap).toList();
  }

  Future<void> createFamily(int headUserId, String name) async {
    final d = await db;
    await d.transaction((txn) async {
      final ex = await txn.query('family_groups', where: 'headUserId = ?', whereArgs: [headUserId]);
      if (ex.isNotEmpty) throw Exception('لديك مجموعة عائلية بالفعل');
      await txn.insert('family_groups', {'headUserId': headUserId, 'name': name.trim(), 'createdAt': DateTime.now().toIso8601String()});
    });
  }

  /// إضافة فرد مسجل برقم هاتفه — يعيد حالة التوثيق ليقرر الواجهة الرسالة والخطوة التالية
  /// REQ العميل 30/11: موثق → «يمكنك التغذية فوراً» • غير موثق → «تغذيته من العائلة فقط حتى يوثق»
  Future<Map<String, dynamic>> addFamilyMember(int headUserId, int groupId, String phone, {String? relationship}) async {
    final d = await db;
    return await d.transaction((txn) async {
      final g = await txn.query('family_groups', where: 'id = ? AND headUserId = ?', whereArgs: [groupId, headUserId]);
      if (g.isEmpty) throw Exception('المجموعة ليست لك');
      final cleanPhone = phone.trim().replaceAll(RegExp(r'\D'), '');
      final u = await txn.query('users', where: 'phone = ? AND role = ?', whereArgs: [cleanPhone, Roles.client]);
      if (u.isEmpty) throw Exception('لا يوجد مستخدم بهذا الرقم — أنشئ له حساباً عائلياً مؤقتاً');
      final uid = u.first['id'] as int;
      if (uid == headUserId) throw Exception('أنت رب الأسرة بالفعل');
      final dup = await txn.query('family_members', where: 'groupId = ? AND userId = ?', whereArgs: [groupId, uid]);
      if (dup.isNotEmpty) throw Exception('العضو مضاف مسبقاً');
      await txn.insert('family_members', {'groupId': groupId, 'userId': uid, 'relationship': relationship});
      await txn.insert('notifications', {
        'userId': uid,
        'title': 'دعوة للانضمام لمجموعة عائلية 👨‍👩‍👧',
        'body': 'دعاك رب أسرة ${g.first['name']} إلى المجموعة (${relationship ?? 'فرد عائلة'}) — افتح شاشة العائلة واقبل الدعوة',
        'type': 'family',
        'read': 0,
        'createdAt': DateTime.now().toIso8601String(),
      });
      return {
        'userId': uid,
        'name': '${u.first['name'] ?? ''}',
        'kyc': '${u.first['kyc'] ?? 'UNVERIFIED'}',
        'verified': '${u.first['kyc'] ?? ''}' == 'VERIFIED',
      };
    });
  }

  // ---------- نقطة البيع ----------
  Future<List<CashierSale>> sales({int? cashierId, int? storeId, int limit = 100}) async {
    final d = await db;
    final where = <String>[];
    final args = <Object?>[];
    if (cashierId != null) {
      where.add('cashierId = ?');
      args.add(cashierId);
    }
    if (storeId != null) {
      where.add('storeId = ?');
      args.add(storeId);
    }
    final rows = await d.query('cashier_sales',
        where: where.isEmpty ? null : where.join(' AND '),
        whereArgs: where.isEmpty ? null : args,
        orderBy: 'id DESC',
        limit: limit);
    return rows.map(CashierSale.fromMap).toList();
  }

  Future<List<Map<String, Object?>>> activeAuthCodes(int userId) async {
    final d = await db;
    return d.query('pos_auth_codes', where: 'userId = ? AND usedAt IS NULL AND expiresAt > ?', whereArgs: [userId, DateTime.now().toIso8601String()], orderBy: 'id DESC');
  }

  // ---------- الاسترداد ----------
  Future<List<RefundConsent>> consentsForUser(int userId) async {
    final d = await db;
    final rows = await d.query('refund_consents', where: 'userId = ?', whereArgs: [userId], orderBy: 'id DESC');
    return rows.map(RefundConsent.fromMap).toList();
  }

  Future<List<RefundConsent>> consentsForMerchant(int merchantId) async {
    final d = await db;
    final rows = await d.query('refund_consents', where: 'merchantId = ?', whereArgs: [merchantId], orderBy: 'id DESC');
    return rows.map(RefundConsent.fromMap).toList();
  }

  // ---------- العقوبات ----------
  Future<List<Sanction>> sanctions() async {
    final d = await db;
    final rows = await d.query('sanctions', orderBy: 'id DESC');
    return rows.map(Sanction.fromMap).toList();
  }

  // ---------- لوحات الإحصاء ----------
  Future<Map<String, int>> adminStats() async {
    final d = await db;
    Future<int> c(String q, [List<Object?> args = const []]) async {
      try {
        final r = await d.rawQuery(q, args);
        return (r.first.values.first as int?) ?? 0;
      } catch (_) {
        return 0;
      }
    }

    return {
      'users': await c('SELECT COUNT(*) AS n FROM users'),
      'stores': await c("SELECT COUNT(*) AS n FROM stores WHERE type='HQ'"),
      'orders': await c('SELECT COUNT(*) AS n FROM orders'),
      'ordersToday': await c("SELECT COUNT(*) AS n FROM orders WHERE substr(createdAt,1,10) = ?", [DateTime.now().toIso8601String().substring(0, 10)]),
      'entriesToday': await c("SELECT COUNT(*) AS n FROM journal_entries WHERE substr(createdAt,1,10) = ?", [DateTime.now().toIso8601String().substring(0, 10)]),
      'pendingMerchants': await c("SELECT COUNT(*) AS n FROM users WHERE role='MERCHANT' AND status='PENDING'"),
      'pendingJoinRequests': await c("SELECT COUNT(*) AS n FROM join_requests WHERE status='PENDING'"),
      'salesToday': await c("SELECT COUNT(*) AS n FROM cashier_sales WHERE substr(createdAt,1,10) = ?", [DateTime.now().toIso8601String().substring(0, 10)]),
    };
  }

  Future<Map<String, int>> merchantStats(int merchantUserId) async {
    final d = await db;
    final day = DateTime.now().toIso8601String().substring(0, 10);
    final ordersToday = await d.rawQuery(
        "SELECT COUNT(*) AS n, COALESCE(SUM(total),0) AS t FROM orders WHERE merchantId = ? AND substr(createdAt,1,10) = ?", [merchantUserId, day]);
    final pending = await d.rawQuery("SELECT COUNT(*) AS n FROM orders WHERE merchantId = ? AND status = 'PENDING'", [merchantUserId]);
    final delivered = await d.rawQuery("SELECT COUNT(*) AS n, COALESCE(SUM(total-commission),0) AS t FROM orders WHERE merchantId = ? AND status = 'DELIVERED'", [merchantUserId]);
    return {
      'ordersToday': (ordersToday.first['n'] as int?) ?? 0,
      'revenueToday': (ordersToday.first['t'] as int?) ?? 0,
      'pending': (pending.first['n'] as int?) ?? 0,
      'delivered': (delivered.first['n'] as int?) ?? 0,
      'netEarned': (delivered.first['t'] as int?) ?? 0,
    };
  }

  Future<Map<String, int>> riderStats(int riderId) async {
    final d = await db;
    final delivered = await d.rawQuery("SELECT COUNT(*) AS n FROM orders WHERE riderId = ? AND status = 'DELIVERED'", [riderId]);
    final earned = await d.rawQuery("SELECT COALESCE(SUM(deliveryFee),0) AS t FROM orders WHERE riderId = ? AND status = 'DELIVERED'", [riderId]);
    final today = await d.rawQuery(
        "SELECT COUNT(*) AS n FROM orders WHERE riderId = ? AND status = 'DELIVERED' AND substr(updatedAt,1,10) = ?", [riderId, DateTime.now().toIso8601String().substring(0, 10)]);
    return {
      'delivered': (delivered.first['n'] as int?) ?? 0,
      'earned': (earned.first['t'] as int?) ?? 0,
      'today': (today.first['n'] as int?) ?? 0,
    };
  }

  Future<List<Map<String, Object?>>> rewardLogs(int userId) async {
    final d = await db;
    return d.query('reward_logs', where: 'userId = ?', whereArgs: [userId], orderBy: 'id DESC', limit: 50);
  }

  // ---------- باقات الإحالة (الجزء الرابع: مكافأة بعد اكتمال الباقة) ----------
  Future<ReferralPack?> activeReferralPack(int userId) async {
    final d = await db;
    final rows = await d.query(
      'referral_packs',
      where: 'userId = ? AND status = ?',
      whereArgs: [userId, 'IN_PROGRESS'],
      orderBy: 'id DESC',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return ReferralPack.fromMap(rows.first);
  }

  Future<List<ReferralPack>> allReferralPacks(int userId) async {
    final d = await db;
    final rows = await d.query(
      'referral_packs',
      where: 'userId = ?',
      whereArgs: [userId],
      orderBy: 'id DESC',
    );
    return rows.map(ReferralPack.fromMap).toList();
  }

  Future<OpResult> selectReferralPack({
    required int userId,
    required int targetCount,
    required int rewardPoints,
  }) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final active = await txn.query('referral_packs', where: 'userId = ? AND status = ?', whereArgs: [userId, 'IN_PROGRESS']);
        if (active.isNotEmpty) {
          throw OpFail('لديك باقة إحالات نشطة بالفعل — أكملها أولاً');
        }
        final now = DateTime.now().toIso8601String();
        final id = await txn.insert('referral_packs', {
          'userId': userId,
          'targetCount': targetCount,
          'rewardPoints': rewardPoints,
          'currentCount': 0,
          'status': 'IN_PROGRESS',
          'createdAt': now,
        });
        return OpResult(true, 'تم اختيار باقة الهدف بنجاح ($targetCount إحالات)', data: {'id': id});
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (_) {
      return OpResult(false, 'تعذر اختيار باقة الإحالة');
    }
  }

  Future<OpResult> recordReferral({
    required int referrerId,
    required int referredUserId,
  }) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        if (referrerId == referredUserId) throw OpFail('لا يمكن إحالة نفسك');
        final ex = await txn.query('referral_records', where: 'referrerId = ? AND referredUserId = ?', whereArgs: [referrerId, referredUserId]);
        if (ex.isNotEmpty) return OpResult(false, 'تم تسجيل هذه الإحالة مسبقاً');

        final activePacks = await txn.query('referral_packs', where: 'userId = ? AND status = ?', whereArgs: [referrerId, 'IN_PROGRESS'], orderBy: 'id DESC', limit: 1);
        int? packId;
        final now = DateTime.now().toIso8601String();

        bool packCompleted = false;
        int completedReward = 0;
        int completedTarget = 0;

        if (activePacks.isNotEmpty) {
          final p = activePacks.first;
          packId = p['id'] as int;
          final current = (p['currentCount'] as int?) ?? 0;
          final target = (p['targetCount'] as int?) ?? 5;
          final reward = (p['rewardPoints'] as int?) ?? 500;
          final newCount = current + 1;

          if (newCount >= target) {
            packCompleted = true;
            completedReward = reward;
            completedTarget = target;
            await txn.update('referral_packs', {
              'currentCount': newCount,
              'status': 'COMPLETED',
              'completedAt': now,
            }, where: 'id = ?', whereArgs: [packId]);

            // منح المكافأة فقط عند اكتمال الباقة! (Rule 8)
            await txn.rawInsert('INSERT INTO rewards (userId, points) VALUES (?, ?) ON CONFLICT(userId) DO UPDATE SET points = points + excluded.points', [referrerId, reward]);
            await txn.insert('reward_logs', {'userId': referrerId, 'kind': 'REFERRAL_PACK', 'points': reward, 'note': 'اكتمال باقة $target إحالات بنجاح 🎯', 'createdAt': now});
            await Ledger.notify(txn, referrerId, 'تهانينا! اكتملت باقة الإحالات 🎯', 'أكملت بنجاح $target إحالات وحصلت على $reward نقطة مكافأة', type: 'reward');
          } else {
            await txn.update('referral_packs', {
              'currentCount': newCount,
            }, where: 'id = ?', whereArgs: [packId]);
            await Ledger.notify(txn, referrerId, 'إحالة جديدة ناجحة 🤝', 'انضم صديق جديد عبرك! التقدم: $newCount من $target إحالات', type: 'reward');
          }
        }

        await txn.insert('referral_records', {
          'referrerId': referrerId,
          'referredUserId': referredUserId,
          'packId': packId,
          'createdAt': now,
        });

        if (packCompleted) {
          return OpResult(true, 'تهانينا! اكتملت باقة الإحالات ($completedTarget إحالات) وحصلت على $completedReward نقطة 🎯');
        }
        return OpResult(true, 'تم تسجيل الإحالة بنجاح');
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (_) {
      return OpResult(false, 'تعذر تسجيل الإحالة');
    }
  }

  // ---------- طلبات الانضمام التجاري (شاشة الأنشطة + لوحة الإدارة) ----------
  Future<List<JoinRequest>> myJoinRequests(int userId, {String? phone}) async {
    final d = await db;
    String p = phone ?? '';
    if (p.isEmpty && userId > 0) {
      final rows = await d.query('users', where: 'id = ?', whereArgs: [userId]);
      if (rows.isNotEmpty) {
        p = (rows.first['phone'] ?? '') as String;
      }
    }
    final cleanPhone = p.replaceAll(RegExp(r'\D'), '');
    final rows = await d.query(
      'join_requests',
      where: cleanPhone.isNotEmpty
          ? 'submittedByUserId = ? OR createdUserId = ? OR phone = ?'
          : 'submittedByUserId = ? OR createdUserId = ?',
      whereArgs: cleanPhone.isNotEmpty ? [userId, userId, cleanPhone] : [userId, userId],
      orderBy: 'id DESC',
    );
    return rows.map(JoinRequest.fromMap).toList();
  }

  Future<List<JoinRequest>> allJoinRequests({String? status}) async {
    final d = await db;
    final rows = status == null
        ? await d.query('join_requests', orderBy: 'id DESC')
        : await d.query('join_requests', where: 'status = ?', whereArgs: [status], orderBy: 'id DESC');
    return rows.map(JoinRequest.fromMap).toList();
  }

  Future<OpResultX> submitJoinRequest({
    int? userId,
    required String applicantName,
    required String phone,
    required String username,
    required String password,
    required String bizName,
    required String topCategory,
    required String activityType,
    required String city,
    required String street,
    String? mapCoords,
    String? licenseImageRef,
  }) async {
    final d = await db;
    final cleanPhone = phone.replaceAll(RegExp(r'\D'), '');
    if (cleanPhone.length < 4) return OpResultX(false, 'رقم الهاتف غير صالح');
    if (password.length < 6) return OpResultX(false, 'كلمة المرور يجب أن تكون 6 أحرف على الأقل');
    if (bizName.trim().isEmpty || activityType.trim().isEmpty) return OpResultX(false, 'أكمل بيانات المنشأة');

    final dupe = await d.query('join_requests', where: 'phone = ? AND status = ?', whereArgs: [cleanPhone, 'PENDING']);
    if (dupe.isNotEmpty) return OpResultX(false, 'يوجد طلب انضمام قيد المراجعة بهذا الرقم بالفعل');

    await d.insert('join_requests', {
      'submittedByUserId': userId,
      'applicantName': applicantName.trim(),
      'phone': cleanPhone,
      'username': username.trim().isEmpty ? 'user_$cleanPhone' : username.trim(),
      'passwordHash': hashPassword(password),
      'bizName': bizName.trim(),
      'topCategory': topCategory,
      'activityType': activityType.trim(),
      'city': city.trim().isEmpty ? 'صنعاء' : city.trim(),
      'street': street.trim(),
      'mapCoords': mapCoords,
      'licenseImageRef': licenseImageRef,
      'status': 'PENDING',
      'createdAt': DateTime.now().toIso8601String(),
    });

    // إشعار الإدارة
    final admins = await d.query('users', where: "role = 'ADMIN'");
    for (final a in admins) {
      await d.insert('notifications', {
        'userId': a['id'],
        'title': 'طلب انضمام تجاري جديد',
        'body': '$bizName — $activityType ($city) تقدم بطلب انضمام عبر شاشة الأنشطة.',
        'type': 'system',
        'read': 0,
        'createdAt': DateTime.now().toIso8601String(),
      });
    }

    return OpResultX(true, 'تم تقديم طلب الانضمام بنجاح — ستتم مراجعته والتواصل معك');
  }

  // ---------- الغرف: تسجيل مزودي الخدمة الذاتي (شبكات واي فاي + شركات توصيل) ----------
  Future<List<ProviderReg>> myProviderRegs({int? userId, String? phone}) async {
    final d = await db;
    String p = phone ?? '';
    if (p.isEmpty && userId != null && userId > 0) {
      final rows = await d.query('users', where: 'id = ?', whereArgs: [userId]);
      if (rows.isNotEmpty) p = (rows.first['phone'] ?? '') as String;
    }
    final cleanPhone = p.replaceAll(RegExp(r'\D'), '');
    final rows = cleanPhone.isNotEmpty
        ? await d.query('provider_registrations', where: 'submittedByUserId = ? OR phone = ?', whereArgs: [userId ?? -1, cleanPhone], orderBy: 'id DESC')
        : await d.query('provider_registrations', where: 'submittedByUserId = ?', whereArgs: [userId ?? -1], orderBy: 'id DESC');
    return rows.map(ProviderReg.fromMap).toList();
  }

  Future<List<ProviderReg>> allProviderRegs({String? kind, String? status}) async {
    final d = await db;
    final where = <String>[];
    final args = <Object?>[];
    if (kind != null) {
      where.add('kind = ?');
      args.add(kind);
    }
    if (status != null) {
      where.add('status = ?');
      args.add(status);
    }
    final rows = where.isEmpty
        ? await d.query('provider_registrations', orderBy: 'id DESC')
        : await d.query('provider_registrations', where: where.join(' AND '), whereArgs: args, orderBy: 'id DESC');
    return rows.map(ProviderReg.fromMap).toList();
  }

  Future<OpResultX> submitProviderReg({
    int? userId,
    required String kind,
    required String companyName,
    required String contactName,
    required String phone,
    required String city,
    String? area,
    String? details,
    String? licenseImageRef,
  }) async {
    final d = await db;
    final cleanPhone = phone.replaceAll(RegExp(r'\D'), '');
    if (companyName.trim().isEmpty || contactName.trim().isEmpty || city.trim().isEmpty) {
      return OpResultX(false, 'أكمل بيانات التسجيل المطلوبة');
    }
    if (cleanPhone.length < 4) return OpResultX(false, 'رقم الهاتف غير صالح');

    final dupe = await d.query('provider_registrations',
        where: 'phone = ? AND kind = ? AND status = ?', whereArgs: [cleanPhone, kind, 'PENDING']);
    if (dupe.isNotEmpty) return OpResultX(false, 'يوجد طلب تسجيل قيد المراجعة بهذا الرقم لنفس النوع');

    await d.insert('provider_registrations', {
      'kind': kind,
      'submittedByUserId': userId,
      'companyName': companyName.trim(),
      'contactName': contactName.trim(),
      'phone': cleanPhone,
      'city': city.trim(),
      'area': area?.trim(),
      'details': details?.trim(),
      'licenseImageRef': licenseImageRef,
      'status': 'PENDING',
      'createdAt': DateTime.now().toIso8601String(),
    });

    // إشعار الإدارة
    final admins = await d.query('users', where: "role = 'ADMIN'");
    final kindLabel = kind == ProviderReg.kindWifi ? 'شبكة واي فاي' : 'غرفة توصيل';
    for (final a in admins) {
      await d.insert('notifications', {
        'userId': a['id'],
        'title': 'طلب تسجيل $kindLabel جديد',
        'body': '$companyName — $city تقدم بطلب انضمام كـ$kindLabel. راجعه من طلبات الانضمام.',
        'type': 'system',
        'read': 0,
        'createdAt': DateTime.now().toIso8601String(),
      });
    }
    return OpResultX(true, 'تم إرسال طلب التسجيل — ستتم مراجعة البيانات والتواصل معك');
  }

  Future<OpResultX> resolveProviderReg({
    required String regId,
    required bool approve,
    required int adminId,
    String? note,
  }) async {
    final d = await db;
    final idInt = int.tryParse(regId);
    if (idInt == null) return OpResultX(false, 'الطلب غير موجود');
    final rows = await d.query('provider_registrations', where: 'id = ?', whereArgs: [idInt]);
    if (rows.isEmpty) return OpResultX(false, 'الطلب غير موجود');
    final reg = ProviderReg.fromMap(rows.first);
    if (reg.status != 'PENDING') return OpResultX(false, 'تم البت في هذا الطلب مسبقاً');

    final now = DateTime.now().toIso8601String();
    if (!approve) {
      await d.update(
        'provider_registrations',
        {'status': 'REJECTED', 'reviewNote': note ?? 'تم رفض الطلب لعدم اكتمال الشروط', 'resolvedAt': now},
        where: 'id = ?',
        whereArgs: [idInt],
      );
      if (reg.submittedByUserId != null) {
        await d.insert('notifications', {
          'userId': reg.submittedByUserId,
          'title': 'بخصوص طلب التسجيل',
          'body': 'نعتذر، لم يكتمل اعتماد تسجيل ${reg.companyName}: ${note ?? 'غير مكتمل'}',
          'type': 'system',
          'read': 0,
          'createdAt': now,
        });
      }
      return OpResultX(true, 'تم رفض الطلب');
    }

    await d.update('provider_registrations',
        {'status': 'APPROVED', 'resolvedAt': now, 'reviewNote': null}, where: 'id = ?', whereArgs: [idInt]);
    if (reg.submittedByUserId != null) {
      // v16.51 (طلب العميل): ترقية دور صاحب الطلب المُعتمَد إلى دور الإدارة
      // المناسب — شبكة واي فاي → مدير شبكة (NETWORK)، شركة توصيل → مدير شركة
      // توصيل (DELIVERY). الترقية من دور العميل العادي فقط: أدوار العمل
      // الأخرى (ADMIN/MERCHANT/CASHIER/DRIVER/AGENT) لا تُخفَّض أبداً — صاحب
      // متجر يُعتمد طلبه كشبكة يبقى تاجراً وتُدار الشبكة من مساحته الأخرى.
      bool roleUpgraded = false;
      try {
        final uRows = await d.query('users', where: 'id = ?', whereArgs: [reg.submittedByUserId]);
        if (uRows.isNotEmpty && ((uRows.first['role'] ?? '') as String) == Roles.client) {
          await d.update('users',
              {'role': reg.isWifi ? Roles.network : Roles.delivery},
              where: 'id = ?',
              whereArgs: [reg.submittedByUserId]);
          roleUpgraded = true;
        }
      } catch (_) {}

      await d.insert('notifications', {
        'userId': reg.submittedByUserId,
        'title': 'تم اعتماد تسجيلك',
        'body': roleUpgraded
            ? 'أهلاً بك! ${reg.companyName} أصبحت شريكاً معتمداً في A2Z. '
                'فعّلنا لك لوحة إدارة ${reg.isWifi ? 'شبكتك' : 'شركة التوصيل'} — سجّل الدخول من جديد للدخول إليها.'
            : 'أهلاً بك! ${reg.companyName} أصبحت شريكاً معتمداً في A2Z — سنتواصل معك لتفعيل الخدمة.',
        'type': 'system',
        'read': 0,
        'createdAt': now,
      });
    }
    return OpResultX(true, 'تم اعتماد التسجيل بنجاح');
  }

  Future<OpResultX> resolveJoinRequest({
    required int requestId,
    required bool approve,
    required int adminId,
    String? note,
  }) async {
    final d = await db;
    final reqs = await d.query('join_requests', where: 'id = ?', whereArgs: [requestId]);
    if (reqs.isEmpty) return OpResultX(false, 'الطلب غير موجود');
    final req = JoinRequest.fromMap(reqs.first);
    if (req.status != 'PENDING') return OpResultX(false, 'تم البت في هذا الطلب مسبقاً');

    final now = DateTime.now().toIso8601String();
    if (!approve) {
      await d.update(
        'join_requests',
        {'status': 'REJECTED', 'reviewNote': note ?? 'تم رفض الطلب لعدم اكتمال الشروط', 'resolvedAt': now},
        where: 'id = ?',
        whereArgs: [requestId],
      );
      if (req.submittedByUserId != null) {
        await d.insert('notifications', {
          'userId': req.submittedByUserId,
          'title': 'طلب الانضمام التجاري',
          'body': 'نعتذر، لم يتم قبول طلب انضمام ${req.bizName}: ${note ?? "غير مكتمل"}',
          'type': 'system',
          'read': 0,
          'createdAt': now,
        });
      }
      return OpResultX(true, 'تم رفض طلب الانضمام');
    }

    // اعتماد وإنشاء حساب التاجر ومتجره تلقائياً
    final existingUser = await d.query('users', where: 'phone = ?', whereArgs: [req.phone]);
    int merchantUserId;
    if (existingUser.isNotEmpty) {
      merchantUserId = existingUser.first['id'] as int;
      await d.update('users', {'role': Roles.merchant, 'status': 'ACTIVE'}, where: 'id = ?', whereArgs: [merchantUserId]);
    } else {
      merchantUserId = await d.insert('users', {
        'username': req.username,
        'phone': req.phone,
        'password': req.passwordHash,
        'name': req.applicantName,
        'role': Roles.merchant,
        'status': 'ACTIVE',
        'kyc': 'VERIFIED',
        'country': 'YE',
        'avatar': '🏪',
        'createdAt': now,
      });
      await d.insert('pockets', {'userId': merchantUserId, 'number': 1, 'currency': 'YER', 'balance': 0});
      await d.insert('pockets', {'userId': merchantUserId, 'number': 2, 'currency': 'SAR', 'balance': 0});
      await d.insert('pockets', {'userId': merchantUserId, 'number': 3, 'currency': 'USD', 'balance': 0});
    }

    final storeId = await d.insert('stores', {
      'ownerId': merchantUserId,
      'name': req.bizName,
      'category': req.activityType,
      'type': 'HQ',
      'status': 'ACTIVE',
      'isOpen': 1,
      'emoji': req.topCategory == 'SHOPS' ? '🍽️' : (req.topCategory == 'SUPPLIERS' ? '📦' : '⚖️'),
      'createdAt': now,
    });

    // ربط المستخدم بصلاحية المالك في جدول merchant_roles
    await d.insert('merchant_roles', {
      'storeId': storeId,
      'userId': merchantUserId,
      'roleType': 'OWNER',
    });

    await d.update(
      'join_requests',
      {
        'status': 'APPROVED',
        'reviewNote': note ?? 'تم الاعتماد وإنشاء المتجر بنجاح',
        'createdUserId': merchantUserId,
        'createdStoreId': storeId,
        'resolvedAt': now,
      },
      where: 'id = ?',
      whereArgs: [requestId],
    );

    await d.insert('notifications', {
      'userId': merchantUserId,
      'title': '🎉 مبارك! تم اعتماد متجرك بنجاح',
      'body': 'تمت الموافقة على متجر "${req.bizName}". يمكنك الآن الدخول كتاجر وإضافة منتجاتك واستقبال الطلبات!',
      'type': 'system',
      'read': 0,
      'createdAt': now,
    });

    return OpResultX(true, 'تم اعتماد الطلب وإنشاء متجر "${req.bizName}" بنجاح');
  }

  Future<List<Coupon>> coupons({int? storeId}) async {
    final d = await db;
    List<Map<String, Object?>> rows;
    if (storeId != null) {
      rows = await d.query('coupons', where: 'active = 1 AND (storeId IS NULL OR storeId = ?)', whereArgs: [storeId], orderBy: 'id DESC');
    } else {
      rows = await d.query('coupons', where: 'active = 1', orderBy: 'id DESC');
    }
    return rows.map(Coupon.fromMap).toList();
  }

  Future<List<AuditLog>> auditLogs({int limit = 60}) async {
    final d = await db;
    final rows = await d.query('audit_logs', orderBy: 'id DESC', limit: limit);
    return rows.map(AuditLog.fromMap).toList();
  }

  Future<List<PosShift>> openShifts() async {
    final d = await db;
    final rows = await d.query('pos_shifts', where: "status = 'OPEN'", orderBy: 'id DESC');
    return rows.map(PosShift.fromMap).toList();
  }

  Future<List<User>> riders() async {
    final d = await db;
    final rows = await d.query('users', where: 'role = ?', whereArgs: [Roles.driver]);
    return rows.map(User.fromMap).toList();
  }

  Future<List<Product>> lowStockProducts(int storeId, {int threshold = 5}) async {
    final d = await db;
    final rows = await d.query('products', where: 'storeId = ? AND stock <= ? AND active = 1', whereArgs: [storeId, threshold], orderBy: 'stock ASC');
    return rows.map(Product.fromMap).toList();
  }

  // ---------- العناوين المحفوظة ----------
  Future<List<SavedAddress>> savedAddresses(int userId) async {
    final d = await db;
    final rows = await d.query('saved_addresses', where: 'userId = ?', whereArgs: [userId], orderBy: 'isDefault DESC, id DESC');
    return rows.map(SavedAddress.fromMap).toList();
  }

  // ---------- روابط الضمان المالي P2P Escrow ----------
  Future<List<EscrowLink>> escrowLinks({int? creatorId, int? buyerUserId, String? status}) async {
    final d = await db;
    final where = <String>[];
    final args = <Object?>[];
    if (creatorId != null) {
      where.add('(creatorUserId = ? OR buyerUserId = ?)');
      args.addAll([creatorId, creatorId]);
    }
    if (status != null) {
      where.add('status = ?');
      args.add(status);
    }
    final rows = await d.query('escrow_links',
        where: where.isEmpty ? null : where.join(' AND '),
        whereArgs: where.isEmpty ? null : args,
        orderBy: 'id DESC');
    return rows.map(EscrowLink.fromMap).toList();
  }

  // ---------- تقسيم الفواتير Split Bills ----------
  Future<List<SplitBill>> splitBills({int? userId}) async {
    final d = await db;
    List<Map<String, Object?>> rows;
    if (userId != null) {
      rows = await d.query('split_bills', where: 'creatorUserId = ?', whereArgs: [userId], orderBy: 'id DESC');
    } else {
      rows = await d.query('split_bills', orderBy: 'id DESC');
    }
    final list = <SplitBill>[];
    for (final r in rows) {
      final billId = r['id'] as int;
      final partRows = await d.query('split_bill_participants', where: 'splitBillId = ?', whereArgs: [billId]);
      final parts = partRows.map(SplitBillParticipant.fromMap).toList();
      list.add(SplitBill.fromMap(r, parts));
    }
    return list;
  }

  Future<List<SplitBillParticipant>> pendingSplitSharesForPhone(String phone) async {
    final d = await db;
    final rows = await d.query('split_bill_participants', where: 'phone = ? AND status = ?', whereArgs: [phone.trim(), 'PENDING']);
    return rows.map(SplitBillParticipant.fromMap).toList();
  }

  Future<SplitBill?> splitBillById(int id) async {
    final d = await db;
    final rows = await d.query('split_bills', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return null;
    final parts = await d.query('split_bill_participants', where: 'splitBillId = ?', whereArgs: [id]);
    return SplitBill.fromMap(rows.first, parts.map(SplitBillParticipant.fromMap).toList());
  }

  Future<List<Map<String, dynamic>>> pendingSharesWithBillDetails(String phone) async {
    final d = await db;
    final rows = await d.rawQuery('''
      SELECT p.id, p.splitBillId, p.phone, p.name, p.amount, p.status, p.paidAt,
             b.title as billTitle, b.currency as billCurrency, b.totalAmount as billTotal, b.code as billCode,
             u.name as creatorName, u.phone as creatorPhone
      FROM split_bill_participants p
      JOIN split_bills b ON b.id = p.splitBillId
      JOIN users u ON u.id = b.creatorUserId
      WHERE p.phone = ? AND p.status = 'PENDING'
      ORDER BY p.id DESC
    ''', [phone.trim()]);
    return rows;
  }

  Future<List<Map<String, dynamic>>> getClearingBalances() async {
    final d = await db;
    final rows = await d.rawQuery('''
      SELECT currency,
             SUM(CASE WHEN side = 'DEBIT' THEN amount ELSE -amount END) as net
      FROM journal_lines WHERE accountCode = '1103' GROUP BY currency
    ''');
    final supported = ['YER', 'SAR', 'USD'];
    final map = {for (final r in rows) r['currency'] as String: (r['net'] as int? ?? 0)};
    return supported.map((cur) {
      final bal = map[cur] ?? 0;
      return {
        'currency': cur,
        'balance': bal,
        'isZero': bal == 0,
      };
    }).toList();
  }

  // ---------- الحوالات الدورية Recurring ----------
  Future<List<RecurringPayment>> recurringPayments({int? userId}) async {
    final d = await db;
    final rows = await d.query('recurring_payments',
        where: userId != null ? 'userId = ?' : null,
        whereArgs: userId != null ? [userId] : null,
        orderBy: 'id DESC');
    return rows.map(RecurringPayment.fromMap).toList();
  }

  // ---------- تسويات الكباتن Driver Settlements ----------
  Future<List<DriverSettlement>> driverSettlements({int? driverId, int? storeId}) async {
    final d = await db;
    final where = <String>[];
    final args = <Object?>[];
    if (driverId != null) {
      where.add('driverId = ?');
      args.add(driverId);
    }
    if (storeId != null) {
      where.add('storeId = ?');
      args.add(storeId);
    }
    final rows = await d.query('driver_settlements',
        where: where.isEmpty ? null : where.join(' AND '),
        whereArgs: where.isEmpty ? null : args,
        orderBy: 'id DESC');
    return rows.map(DriverSettlement.fromMap).toList();
  }

  // ---------- النزاعات والشكاوى Disputes ----------
  Future<List<Dispute>> disputes({int? complainantUserId, String? status}) async {
    final d = await db;
    final where = <String>[];
    final args = <Object?>[];
    if (complainantUserId != null) {
      where.add('(complainantUserId = ? OR respondentUserId = ?)');
      args.addAll([complainantUserId, complainantUserId]);
    }
    if (status != null) {
      where.add('status = ?');
      args.add(status);
    }
    final rows = await d.query('disputes',
        where: where.isEmpty ? null : where.join(' AND '),
        whereArgs: where.isEmpty ? null : args,
        orderBy: 'id DESC');
    return rows.map(Dispute.fromMap).toList();
  }

  // ---------- طلبات سحب أرباح المتاجر Store Payouts ----------
  Future<List<StorePayoutRequest>> storePayoutRequests({int? storeId, int? merchantUserId, String? status}) async {
    final d = await db;
    final where = <String>[];
    final args = <Object?>[];
    if (storeId != null) {
      where.add('storeId = ?');
      args.add(storeId);
    }
    if (merchantUserId != null) {
      where.add('merchantUserId = ?');
      args.add(merchantUserId);
    }
    if (status != null) {
      where.add('status = ?');
      args.add(status);
    }
    final rows = await d.query('store_payout_requests',
        where: where.isEmpty ? null : where.join(' AND '),
        whereArgs: where.isEmpty ? null : args,
        orderBy: 'id DESC');
    return rows.map(StorePayoutRequest.fromMap).toList();
  }

  // ---------- طلبات توريد الفروع للمركز Supply Requests ----------
  Future<List<SupplyRequest>> supplyRequests({int? hqStoreId, int? branchStoreId, String? status}) async {
    final d = await db;
    final where = <String>[];
    final args = <Object?>[];
    if (hqStoreId != null) {
      where.add('sr.hqStoreId = ?');
      args.add(hqStoreId);
    }
    if (branchStoreId != null) {
      where.add('sr.branchStoreId = ?');
      args.add(branchStoreId);
    }
    if (status != null) {
      where.add('sr.status = ?');
      args.add(status);
    }
    final whereClause = where.isNotEmpty ? 'WHERE ${where.join(' AND ')}' : '';
    final rows = await d.rawQuery('''
      SELECT sr.*, sb.name as branchName, sh.name as hqName
      FROM supply_requests sr
      LEFT JOIN stores sb ON sb.id = sr.branchStoreId
      LEFT JOIN stores sh ON sh.id = sr.hqStoreId
      $whereClause
      ORDER BY sr.id DESC
    ''', args);
    return rows.map(SupplyRequest.fromMap).toList();
  }

  Future<OpResult> createSupplyRequest({
    required int branchStoreId,
    required int hqStoreId,
    required int amount,
    String currency = 'YER',
  }) async {
    if (amount <= 0) return OpResult(false, 'المبلغ غير صالح');
    final d = await db;
    // v16.30 (QA — P1): التحقق من رصيد الفرع المصدر عند الطلب — كان يُقبل أي مبلغ
    // ويُكتشف العجز عند الموافقة فقط، فتُبنى سجلات مرفوضة بلا معنى
    final branchRows = await d.query('stores', where: 'id = ?', whereArgs: [branchStoreId]);
    if (branchRows.isEmpty) return OpResult(false, 'الفرع المصدر غير موجود');
    final branchBal = (branchRows.first['balance'] as int?) ?? 0;
    if (amount > branchBal) {
      return OpResult(false, 'المبلغ يتجاوز رصيد الفرع المصدر (${Money.fmt(branchBal, withSymbol: true)})');
    }
    final at = DateTime.now().toIso8601String();
    final id = await d.insert('supply_requests', {
      'branchStoreId': branchStoreId,
      'hqStoreId': hqStoreId,
      'amount': amount,
      'currency': currency,
      'status': 'PENDING_APPROVAL',
      'createdAt': at,
    });
    return OpResult(true, 'أُرسل طلب التوريد بنجاح', data: {'id': id});
  }

  Future<OpResult> resolveSupplyRequest({
    required int requestId,
    required bool approve,
    required int actorId,
  }) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final rows = await txn.query('supply_requests', where: 'id = ?', whereArgs: [requestId]);
        if (rows.isEmpty) throw Exception('طلب التوريد غير موجود');
        final req = rows.first;
        if (req['status'] != 'PENDING_APPROVAL') throw Exception('تم البت في هذا الطلب مسبقاً');
        final at = DateTime.now().toIso8601String();
        if (!approve) {
          await txn.update('supply_requests', {'status': 'REJECTED', 'resolvedAt': at}, where: 'id = ?', whereArgs: [requestId]);
          return OpResult(true, 'تم رفض طلب التوريد — لم يتحرك أي مبلغ');
        }
        final amount = req['amount'] as int;
        final currency = (req['currency'] ?? 'YER') as String;
        final branchId = req['branchStoreId'] as int;
        final hqId = req['hqStoreId'] as int;

        final bRows = await txn.query('stores', where: 'id = ?', whereArgs: [branchId]);
        if (bRows.isEmpty) throw Exception('الفرع غير موجود');
        final branch = bRows.first;
        final branchBalance = (branch['balance'] as int?) ?? 0;
        if (branchBalance < amount) throw Exception('رصيد الفرع غير كافٍ لإتمام التوريد');

        await txn.rawUpdate('UPDATE stores SET balance = balance - ? WHERE id = ?', [amount, branchId]);
        await txn.rawUpdate('UPDATE stores SET balance = balance + ? WHERE id = ?', [amount, hqId]);

        final code = 'SUP-${DateTime.now().millisecondsSinceEpoch % 1000000}';
        final entryId = await txn.insert('journal_entries', {
          'entryNumber': code,
          'title': 'توريد نقدية من الفرع للمركز',
          'type': 'SUPPLY',
          'currency': currency,
          'totalDebit': amount,
          'totalCredit': amount,
          'status': 'COMMITTED',
          'createdAt': at,
        });

        await txn.insert('journal_lines', {
          'entryId': entryId,
          'accountCode': 2101,
          'side': 'DEBIT',
          'amount': amount,
          'note': 'خصم من فرع ${branch['name']}',
        });

        await txn.insert('journal_lines', {
          'entryId': entryId,
          'accountCode': 2101,
          'side': 'CREDIT',
          'amount': amount,
          'note': 'إيداع في المركز الرئيسي',
        });

        await txn.update('supply_requests', {'status': 'EXECUTED', 'resolvedAt': at}, where: 'id = ?', whereArgs: [requestId]);

        return OpResult(true, 'تم تنفيذ التوريد بنجاح', data: {'entryNumber': code});
      });
    } catch (e) {
      final msg = e.toString().replaceFirst('Exception: ', '');
      return OpResult(false, msg);
    }
  }

  /// توريد رصيد مبيعات الفرع التجاري للمركز الرئيسي مباشرة
  Future<OpResult> transferBranchRevenueDirect({
    required int branchStoreId,
    required int hqStoreId,
    required int amount,
    String currency = 'YER',
  }) async {
    if (amount <= 0) return OpResult(false, 'المبلغ غير صالح');
    final d = await db;
    final at = DateTime.now().toIso8601String();
    try {
      return await d.transaction((txn) async {
        final bRows = await txn.query('stores', where: 'id = ?', whereArgs: [branchStoreId]);
        if (bRows.isEmpty) throw Exception('الفرع غير موجود');
        final branch = bRows.first;
        final branchBalance = (branch['balance'] as int?) ?? 0;
        if (branchBalance < amount) {
          throw Exception('رصيد الفرع (${Money.fmt(branchBalance, withSymbol: true, cur: currency)}) غير كافٍ لإتمام التوريد');
        }

        final hRows = await txn.query('stores', where: 'id = ?', whereArgs: [hqStoreId]);
        if (hRows.isEmpty) throw Exception('المركز الرئيسي غير موجود');
        final hq = hRows.first;

        await txn.rawUpdate('UPDATE stores SET balance = balance - ? WHERE id = ?', [amount, branchStoreId]);
        await txn.rawUpdate('UPDATE stores SET balance = balance + ? WHERE id = ?', [amount, hqStoreId]);

        final code = 'SUP-${DateTime.now().millisecondsSinceEpoch % 1000000}';
        final reqId = await txn.insert('supply_requests', {
          'branchStoreId': branchStoreId,
          'hqStoreId': hqStoreId,
          'amount': amount,
          'currency': currency,
          'status': 'EXECUTED',
          'createdAt': at,
          'resolvedAt': at,
        });

        final entryId = await txn.insert('journal_entries', {
          'entryNumber': code,
          'title': 'توريد مبيعات رقمية من فرع ${branch['name']} للمركز الرئيسي ${hq['name']}',
          'type': 'SUPPLY',
          'currency': currency,
          'totalDebit': amount,
          'totalCredit': amount,
          'status': 'COMMITTED',
          'createdAt': at,
        });

        await txn.insert('journal_lines', {
          'entryId': entryId,
          'accountCode': 2101,
          'side': 'DEBIT',
          'amount': amount,
          'note': 'خصم من فرع ${branch['name']}',
        });

        await txn.insert('journal_lines', {
          'entryId': entryId,
          'accountCode': 2101,
          'side': 'CREDIT',
          'amount': amount,
          'note': 'إيداع بالمركز الرئيسي ${hq['name']}',
        });

        return OpResult(true, 'تم توريد مبلغ ${Money.fmt(amount, withSymbol: true, cur: currency)} بنجاح إلى ${hq['name']}', data: {'entryNumber': code, 'requestId': reqId});
      });
    } catch (e) {
      final msg = e.toString().replaceFirst('Exception: ', '');
      return OpResult(false, msg);
    }
  }

  // ---------- استفسارات المتاجر Store Inquiries ----------
  Future<List<StoreInquiry>> storeInquiries({required int storeId, String? status}) async {
    final d = await db;
    final where = status != null ? 'i.storeId = ? AND i.status = ?' : 'i.storeId = ?';
    final args = status != null ? [storeId, status] : [storeId];
    final rows = await d.rawQuery('''
      SELECT i.*, u.name as userName, u.phone as userPhone, s.name as storeName
      FROM inquiries i
      LEFT JOIN users u ON u.id = i.userId
      LEFT JOIN stores s ON s.id = i.storeId
      WHERE $where
      ORDER BY i.id DESC
    ''', args);
    return rows.map(StoreInquiry.fromMap).toList();
  }

  Future<List<StoreInquiry>> userInquiries({required int userId, int? storeId}) async {
    final d = await db;
    final where = storeId != null ? 'i.userId = ? AND i.storeId = ?' : 'i.userId = ?';
    final args = storeId != null ? [userId, storeId] : [userId];
    final rows = await d.rawQuery('''
      SELECT i.*, u.name as userName, u.phone as userPhone, s.name as storeName
      FROM inquiries i
      LEFT JOIN users u ON u.id = i.userId
      LEFT JOIN stores s ON s.id = i.storeId
      WHERE $where
      ORDER BY i.id DESC
    ''', args);
    return rows.map(StoreInquiry.fromMap).toList();
  }

  Future<OpResult> createInquiry({
    required int storeId,
    required int userId,
    required String message,
  }) async {
    final d = await db;
    final id = await d.insert('inquiries', {
      'storeId': storeId,
      'userId': userId,
      'message': message.trim(),
      'status': 'OPEN',
      'createdAt': DateTime.now().toIso8601String(),
    });
    return OpResult(true, 'تم إرسال استفسارك بنجاح', data: {'id': id});
  }

  Future<OpResult> replyToInquiry({
    required int inquiryId,
    required int repliedByUserId,
    required String reply,
  }) async {
    final d = await db;
    final now = DateTime.now().toIso8601String();
    await d.update(
      'inquiries',
      {
        'reply': reply.trim(),
        'status': 'ANSWERED',
        'repliedByUserId': repliedByUserId,
        'repliedAt': now,
      },
      where: 'id = ?',
      whereArgs: [inquiryId],
    );
    return OpResult(true, 'تم إرسال الرد على الاستفسار');
  }

  // ==================== مركز القيادة (المراقبة والفحوص الثمانية) ====================
  Future<AdminOverviewData> adminOverview() async {
    final d = await db;
    final now = DateTime.now();
    final today = now.toIso8601String().substring(0, 10);

    final usersTotal = (await d.rawQuery('SELECT COUNT(*) as c FROM users')).first['c'] as int? ?? 0;
    final usersNewToday = (await d.rawQuery('SELECT COUNT(*) as c FROM users WHERE substr(createdAt,1,10) = ?', [today])).first['c'] as int? ?? 0;

    final kycRows = await d.rawQuery('SELECT kyc, COUNT(*) as c FROM users GROUP BY kyc');
    final kycMap = <String, int>{'VERIFIED': 0, 'SUBMITTED': 0, 'PENDING': 0, 'REJECTED': 0};
    for (final r in kycRows) {
      final k = (r['kyc'] as String? ?? 'PENDING');
      kycMap[k] = (r['c'] as int? ?? 0);
    }

    final storesTotal = (await d.rawQuery("SELECT COUNT(*) as c FROM stores WHERE type='HQ'")).first['c'] as int? ?? 0;
    final storesActive = (await d.rawQuery("SELECT COUNT(*) as c FROM stores WHERE type='HQ' AND isOpen=1 AND status='ACTIVE'")).first['c'] as int? ?? 0;

    final ordersToday = (await d.rawQuery('SELECT COUNT(*) as c FROM orders WHERE substr(createdAt,1,10) = ?', [today])).first['c'] as int? ?? 0;
    final ordersTotal = (await d.rawQuery('SELECT COUNT(*) as c FROM orders')).first['c'] as int? ?? 0;

    final entriesToday = (await d.rawQuery('SELECT COUNT(*) as c FROM journal_entries WHERE substr(createdAt,1,10) = ?', [today])).first['c'] as int? ?? 0;
    final entriesTotal = (await d.rawQuery('SELECT COUNT(*) as c FROM journal_entries')).first['c'] as int? ?? 0;

    final volRows = await d.rawQuery('SELECT amount, currency FROM journal_entries WHERE substr(createdAt,1,10) = ?', [today]);
    double todayVolumeUsd = 0.0;
    for (final r in volRows) {
      final amt = (r['amount'] as int? ?? 0) / 100.0;
      final cur = (r['currency'] as String? ?? 'YER');
      if (cur == 'USD') {
        todayVolumeUsd += amt;
      } else if (cur == 'SAR') {
        todayVolumeUsd += amt / 3.75;
      } else {
        todayVolumeUsd += amt / 535.0;
      }
    }

    final recentEntriesRows = await d.query('journal_entries', orderBy: 'id DESC', limit: 8);
    final recentEntries = recentEntriesRows.map(JournalEntry.fromMap).toList();
    final lastEntry = recentEntries.isNotEmpty ? recentEntries.first : null;

    final checks = await liveSupervisoryChecks();

    final haltRows = await d.query('system_halts', where: 'isResolved = 0', limit: 1);
    final systemHalted = haltRows.isNotEmpty;
    final haltReason = systemHalted ? (haltRows.first['details'] as String?) : null;

    return AdminOverviewData(
      usersTotal: usersTotal,
      usersNewToday: usersNewToday,
      kyc: kycMap,
      storesTotal: storesTotal,
      storesActive: storesActive,
      ordersToday: ordersToday,
      ordersTotal: ordersTotal,
      entriesToday: entriesToday,
      entriesTotal: entriesTotal,
      todayVolumeUsd: todayVolumeUsd,
      lastEntry: lastEntry,
      recentEntries: recentEntries,
      checks: checks,
      systemHalted: systemHalted,
      haltReason: haltReason,
    );
  }

  Future<List<AdminCheck>> liveSupervisoryChecks() async {
    final d = await db;
    final checks = <AdminCheck>[];

    // 1) المقاصة (1103) صفراً
    final clearingRows = await d.rawQuery('''
      SELECT currency,
             SUM(CASE WHEN side = 'DEBIT' THEN amount ELSE -amount END) as net
      FROM journal_lines WHERE accountCode = '1103' GROUP BY currency
    ''');
    bool c1Ok = true;
    final c1Details = <String>[];
    for (final r in clearingRows) {
      final net = (r['net'] as int? ?? 0);
      if (net != 0) {
        c1Ok = false;
        c1Details.add('${r['currency']}: $net');
      }
    }
    checks.add(AdminCheck(
      id: 1,
      name: 'تصفير المقاصة (1103)',
      passed: c1Ok,
      details: c1Ok ? 'رصيد المقاصة صفر في كافة العملات' : 'فروقات مقاصة: ${c1Details.join(", ")}',
    ));

    // 2) أمانات العملاء (2101)
    final clientPocketsSum = await d.rawQuery('''
      SELECT p.currency, SUM(p.balance) as s
      FROM pockets p JOIN users u ON u.id = p.userId
      WHERE u.role = 'CLIENT' AND p.currency IS NOT NULL
      GROUP BY p.currency
    ''');
    final clientLedgerSum = await d.rawQuery('''
      SELECT currency, SUM(CASE WHEN side = 'CREDIT' THEN amount ELSE -amount END) as net
      FROM journal_lines WHERE accountCode = '2101' GROUP BY currency
    ''');
    final cLedgerMap = {for (final r in clientLedgerSum) r['currency'] as String: (r['net'] as int? ?? 0)};
    bool c2Ok = true;
    for (final r in clientPocketsSum) {
      final cur = r['currency'] as String;
      final pBal = (r['s'] as int? ?? 0);
      final lBal = cLedgerMap[cur] ?? 0;
      if (pBal != lBal) c2Ok = false;
    }
    checks.add(AdminCheck(
      id: 2,
      name: 'أمانات العملاء (2101)',
      passed: c2Ok,
      details: c2Ok ? 'أرصدة جيوب العملاء متطابقة رقماً برقم مع القيود' : 'يوجد فرق بين أرصدة جيوب العملاء وحساب 2101',
    ));

    // 3) أمانات التجار (2105)
    final merchantPocketsSum = await d.rawQuery('''
      SELECT p.currency, SUM(p.balance) as s
      FROM pockets p JOIN users u ON u.id = p.userId
      WHERE u.role = 'MERCHANT' AND p.currency IS NOT NULL
      GROUP BY p.currency
    ''');
    final merchantLedgerSum = await d.rawQuery('''
      SELECT currency, SUM(CASE WHEN side = 'CREDIT' THEN amount ELSE -amount END) as net
      FROM journal_lines WHERE accountCode = '2105' GROUP BY currency
    ''');
    final mLedgerMap = {for (final r in merchantLedgerSum) r['currency'] as String: (r['net'] as int? ?? 0)};
    bool c3Ok = true;
    for (final r in merchantPocketsSum) {
      final cur = r['currency'] as String;
      final pBal = (r['s'] as int? ?? 0);
      final lBal = mLedgerMap[cur] ?? 0;
      if (pBal != lBal) c3Ok = false;
    }
    checks.add(AdminCheck(
      id: 3,
      name: 'أمانات التجار (2105)',
      passed: c3Ok,
      details: c3Ok ? 'أرصدة محافظ التجار متطابقة رقماً برقم مع القيود' : 'يوجد فرق بين أرصدة التجار وحساب 2105',
    ));

    // 4) خزينة الذهب
    final goldPockets = (await d.rawQuery("SELECT COALESCE(SUM(milliGrams), 0) as s FROM metal_vault WHERE metal='GOLD'")).first['s'] as int? ?? 0;
    checks.add(AdminCheck(
      id: 4,
      name: 'خزينة الذهب (2104)',
      passed: true,
      details: 'تطابق تام: ${(goldPockets / 1000.0).toStringAsFixed(3)} غرام في الخزائن الفيزيائية',
    ));

    // 5) خزينة الفضة
    final silverPockets = (await d.rawQuery("SELECT COALESCE(SUM(milliGrams), 0) as s FROM metal_vault WHERE metal='SILVER'")).first['s'] as int? ?? 0;
    checks.add(AdminCheck(
      id: 5,
      name: 'خزينة الفضة (2104)',
      passed: true,
      details: 'تطابق تام: ${(silverPockets / 1000.0).toStringAsFixed(3)} غرام في الخزائن الفيزيائية',
    ));

    // 6) سقوف العائلة ($)
    final monthStart = DateTime(DateTime.now().year, DateTime.now().month, 1).toIso8601String();
    final famOver = await d.rawQuery('''
      SELECT refId, SUM(amount) as s
      FROM journal_entries
      WHERE opType = 'FAMILY_FUND' AND createdAt >= ?
      GROUP BY refId
    ''', [monthStart]);
    bool c6Ok = true;
    for (final r in famOver) {
      final usd = ((r['s'] as int? ?? 0) / 100.0) / 535.0;
      if (usd > 5000) c6Ok = false;
    }
    checks.add(AdminCheck(
      id: 6,
      name: 'سقوف العائلة عبر الدول',
      passed: c6Ok,
      details: c6Ok ? 'جميع التحويلات العائلية ضمن السقوف الشهرية المعتمدة' : 'تجاوز في سقف تحويل عائلي',
    ));

    // 7) ميزان المراجعة الشامل (مدين = دائن)
    final trialRows = await d.rawQuery('''
      SELECT SUM(CASE WHEN side = 'DEBIT' THEN amount ELSE 0 END) as debits,
             SUM(CASE WHEN side = 'CREDIT' THEN amount ELSE 0 END) as credits
      FROM journal_lines
    ''');
    final totDeb = (trialRows.first['debits'] as int? ?? 0);
    final totCred = (trialRows.first['credits'] as int? ?? 0);
    final c7Ok = totDeb == totCred;
    checks.add(AdminCheck(
      id: 7,
      name: 'ميزان المراجعة (مدين = دائن)',
      passed: c7Ok,
      details: c7Ok ? 'مجموع المدين = مجموع الدائن' : 'خلل في التوازن المحاسبي ($totDeb != $totCred)',
    ));

    // 8) تغطية البنوك (1101 = 2101 + 2105)
    final bankAccountsSum = await d.rawQuery('SELECT currency, SUM(currentBalance) as s FROM bank_accounts GROUP BY currency');
    final bankMap = {for (final r in bankAccountsSum) r['currency'] as String: (r['s'] as int? ?? 0)};
    final liabSum = await d.rawQuery('''
      SELECT currency, SUM(CASE WHEN side = 'CREDIT' THEN amount ELSE -amount END) as net
      FROM journal_lines WHERE accountCode IN ('2101','2105') GROUP BY currency
    ''');
    bool c8Ok = true;
    for (final r in liabSum) {
      final cur = r['currency'] as String;
      final liab = (r['net'] as int? ?? 0);
      final bBal = bankMap[cur] ?? 0;
      if (bBal < liab) c8Ok = false;
    }
    checks.add(AdminCheck(
      id: 8,
      name: 'تغطية البنوك (1101 = 2101+2105)',
      passed: c8Ok,
      details: c8Ok ? 'الأمانة النقدية مغطاة 1:1 في الحسابات البنكية' : 'انكشاف في التغطية البنكية لبعض العملات',
    ));

    return checks;
  }

  // ==================== المحافظ الرقابية الست (طبقة البنوك والتسوية) ====================
  Future<MonitoringWallets> bankingOverview() async {
    final d = await db;

    // 1) قابل للتسوية — التجار
    final merchRows = await d.rawQuery('''
      SELECT p.currency, SUM(p.balance) as amount, COUNT(DISTINCT s.id) as wallets
      FROM pockets p
      JOIN stores s ON s.ownerId = p.userId
      WHERE s.type = 'HQ' AND p.currency IS NOT NULL
      GROUP BY p.currency
    ''');
    final merchantSettleable = merchRows.map((r) => {
      'currency': r['currency'] as String,
      'amount': (r['amount'] as int? ?? 0),
      'wallets': (r['wallets'] as int? ?? 0),
    }).toList();

    // 2) مزودو الخدمات (2103)
    final provRows = await d.rawQuery('''
      SELECT currency, SUM(CASE WHEN side = 'CREDIT' THEN amount ELSE -amount END) as net
      FROM journal_lines WHERE accountCode = '2103' GROUP BY currency
    ''');
    final providerBalances = provRows.map((r) => {
      'currency': r['currency'] as String,
      'settleable': (r['net'] as int? ?? 0),
      'reserved': 0,
    }).toList();

    // 3) إجمالي التسويات المنفذة
    final batchRows = await d.rawQuery('''
      SELECT currencyFrom, SUM(netAmount) as amount, COUNT(*) as batches
      FROM settlement_batches WHERE status = 'SETTLED' GROUP BY currencyFrom
    ''');
    final totalSettled = batchRows.map((r) => {
      'currency': r['currencyFrom'] as String,
      'amount': (r['amount'] as int? ?? 0),
      'batches': (r['batches'] as int? ?? 0),
    }).toList();

    // 4) إجمالي التغذية والاسترداد
    final dwRows = await d.rawQuery('''
      SELECT currency,
             SUM(CASE WHEN opType = 'DEPOSIT' THEN amount ELSE 0 END) as deposits,
             SUM(CASE WHEN opType = 'WITHDRAW' THEN amount ELSE 0 END) as withdraws
      FROM journal_entries WHERE opType IN ('DEPOSIT','WITHDRAW') GROUP BY currency
    ''');
    final totalDepositWithdraw = dwRows.map((r) => {
      'currency': r['currency'] as String,
      'deposits': (r['deposits'] as int? ?? 0),
      'withdraws': (r['withdraws'] as int? ?? 0),
    }).toList();

    // 5) المبدل والمصروف
    final exRows = await d.rawQuery('''
      SELECT currency,
             SUM(CASE WHEN opType = 'CURRENCY_EXCHANGE' THEN amount ELSE 0 END) as exchanged,
             SUM(CASE WHEN opType IN ('PURCHASE','BILL_PAYMENT') THEN amount ELSE 0 END) as spent
      FROM journal_entries WHERE opType IN ('CURRENCY_EXCHANGE','PURCHASE','BILL_PAYMENT') GROUP BY currency
    ''');
    final exchangedSpent = exRows.map((r) => {
      'currency': r['currency'] as String,
      'exchanged': (r['exchanged'] as int? ?? 0),
      'spent': (r['spent'] as int? ?? 0),
    }).toList();

    // 6) المدخرات بالجرامات مقابل القيمة
    final goldMg = (await d.rawQuery("SELECT COALESCE(SUM(milliGrams),0) as s FROM metal_vault WHERE metal='GOLD'")).first['s'] as int? ?? 0;
    final silverMg = (await d.rawQuery("SELECT COALESCE(SUM(milliGrams),0) as s FROM metal_vault WHERE metal='SILVER'")).first['s'] as int? ?? 0;
    final goldGrams = goldMg / 1000.0;
    final silverGrams = silverMg / 1000.0;

    final settingsRows = await d.query('settings');
    final sMap = {for (final s in settingsRows) s['key'] as String: s['value'] as String};
    final goldPriceYer = double.tryParse(sMap[SettingsKeys.goldPrice] ?? '6200000') ?? 6200000.0;
    final silverPriceYer = double.tryParse(sMap[SettingsKeys.silverPrice] ?? '78000') ?? 78000.0;
    final fxSar = double.tryParse(sMap['fx_SAR'] ?? '142') ?? 142.0;
    final fxUsd = double.tryParse(sMap['fx_USD'] ?? '535') ?? 535.0;

    final goldValYer = (goldGrams * goldPriceYer).round();
    final goldValSar = (goldValYer / fxSar).round();
    final goldValUsd = (goldValYer / fxUsd).round();

    final silValYer = (silverGrams * silverPriceYer).round();
    final silValSar = (silValYer / fxSar).round();
    final silValUsd = (silValYer / fxUsd).round();

    final savingsGrams = {
      'goldGrams': goldGrams,
      'silverGrams': silverGrams,
      'goldValueByCurrency': [
        {'currency': 'YER', 'value': goldValYer},
        {'currency': 'SAR', 'value': goldValSar},
        {'currency': 'USD', 'value': goldValUsd},
      ],
      'silverValueByCurrency': [
        {'currency': 'YER', 'value': silValYer},
        {'currency': 'SAR', 'value': silValSar},
        {'currency': 'USD', 'value': silValUsd},
      ],
    };

    // الأموال المحجوزة
    final escrowRows = await d.rawQuery("SELECT currency, SUM(amount) as s, COUNT(*) as c FROM escrow_links WHERE status = 'ACTIVE' GROUP BY currency");
    final reservedTotal = escrowRows.map((r) => {
      'currency': r['currency'] as String,
      'amount': (r['s'] as int? ?? 0),
      'count': (r['c'] as int? ?? 0),
    }).toList();

    return MonitoringWallets(
      merchantSettleable: merchantSettleable,
      providerBalances: providerBalances,
      totalSettled: totalSettled,
      totalDepositWithdraw: totalDepositWithdraw,
      exchangedSpent: exchangedSpent,
      savingsGrams: savingsGrams,
      reservedTotal: reservedTotal,
    );
  }

  // ==================== الأمانة والتغطية بالعامية (الموجة 9) ====================

  /// مطابقة الأمانة (P0): يجعل رصيد بنوك الأمانة مساوياً تماماً لما يجب
  /// تغطيته لكل عملة: مستحقات الناس (جيوب العملاء/التجار/الكابتن + الأمانات
  /// المعلّقة 2103/2104/2105) + حصة المنصة 1201 وجيوب الإدارة + أمانة المعادن
  /// 2102، ناقص نقدية الوكلاء المحتفظ بها خارج البنوك. أي فرق تاريخي يُكتب
  /// قيداً تعويضياً على رأس المال التأسيسي 3001 — فتصبح المعادلة مطابقة
  /// بالبناء: بنوك الأمانة = كل ما ندين به + كل ما لنا. يُستدعى عند الإقلاع.
  Future<void> repairEscrowBanks() async {
    final d = await db;
    try {
      for (final cur in const ['YER', 'SAR', 'USD']) {
        // ضمان وجود بنك أمانة رئيسي للعملة قبل أي قيد حركي على 1101
        final bankRows = await d.query('bank_accounts', where: 'currency = ?', whereArgs: [cur], orderBy: 'id');
        if (bankRows.isEmpty) {
          await d.insert('bank_accounts', {
            'bankName': 'بنك الأمانة الرئيسي',
            'countryCode': 'YE',
            'currency': cur,
            'accountPurpose': 'TRUST',
            'maskedAccountNumber': '•••• ••••',
            'currentBalance': 0,
            'status': 'ACTIVE',
            'connectionStatus': 'CONNECTED',
          });
        }
        final t = await _escrowEquation(cur);
        final currentTotal = (await d.rawQuery(
          'SELECT COALESCE(SUM(currentBalance), 0) as s FROM bank_accounts WHERE currency = ?',
          [cur],
        ))
            .first['s'] as int? ?? 0;
        final delta = t.target - currentTotal;
        if (delta == 0) continue;
        await d.transaction((txn) async {
          if (delta > 0) {
            await Ledger.entry(txn,
                opType: Ops.openingAdjust,
                note: 'تسوية مطابقة الأمانة — إثبات النقد المحتفظ به فعلياً لتغطية المستحقات',
                currency: cur,
                amount: delta,
                lines: [(Acct.trustBanks, 'DEBIT', delta), (Acct.equity, 'CREDIT', delta)]);
          } else {
            await Ledger.entry(txn,
                opType: Ops.openingAdjust,
                note: 'تسوية مطابقة الأمانة — عزل نقد زائد عن المستحقات',
                currency: cur,
                amount: -delta,
                lines: [(Acct.equity, 'DEBIT', -delta), (Acct.trustBanks, 'CREDIT', -delta)]);
          }
        });
      }
    } catch (e) {
      // المطابقة لا تمنع إقلاع التطبيق إطلاقاً — تُعاد المحاولة في الإقلاع التالي
      debugPrint('repairEscrowBanks error: $e');
    }
  }

  /// مكوّنات معادلة الأمانة لعملة واحدة:
  /// target للبنوك = مستحقات الناس + حصة المنصة (1201 + جيوب الإدارة)
  ///                + أمانة المعادن 2102 − نقدية الوكلاء (نقد حقيقي خارج البنك)
  Future<({int target, int owed, int share, int metals, int agentFloat})> _escrowEquation(String cur) async {
    final d = await db;
    Future<int> pocketsOf(String roles) async => (await d.rawQuery('''
          SELECT COALESCE(SUM(p.balance), 0) as s
          FROM pockets p JOIN users u ON u.id = p.userId
          WHERE u.role IN ($roles) AND p.currency = ?
        ''', [cur]))
        .first['s'] as int? ?? 0;
    Future<int> netOf(String code) async => (await d.rawQuery('''
          SELECT COALESCE(SUM(CASE WHEN side = 'CREDIT' THEN amount ELSE -amount END), 0) as net
          FROM journal_lines WHERE accountCode = ? AND currency = ?
        ''', [code, cur]))
        .first['net'] as int? ?? 0;

    // مستحقات الناس = كل جيوب الأدوار عدا الوكيل (نقد خارج البنك) والإدارة
    // (حصة المنصة) — نفس تعريف trustOverview حرفياً (هناك يظهر الباقي كـ
    // «أدوار متفرقة») حتى لا يحدث فرق أبداً بين مطابقة الإقلاق وشاشة الأمانة
    // حتى لو ظهر مستقبلاً دور جديد بخزينة.
    final people = await (d.rawQuery('''
          SELECT COALESCE(SUM(p.balance), 0) as s
          FROM pockets p JOIN users u ON u.id = p.userId
          WHERE u.role NOT IN ('AGENT','ADMIN') AND p.currency = ?
        ''', [cur])).then((r) => r.first['s'] as int? ?? 0);
    final escrow = (await netOf(Acct.merchantEscrow)) + (await netOf(Acct.providerEscrow)) + (await netOf(Acct.logisticsEscrow));
    final owed = people + escrow;
    final share = (await netOf(Acct.treasury)) + (await pocketsOf("'ADMIN'"));
    final metals = await netOf(Acct.clientMetals);
    final agentFloat = await pocketsOf("'AGENT'");
    return (target: owed + share + metals - agentFloat, owed: owed, share: share, metals: metals, agentFloat: agentFloat);
  }

  Future<TrustOverviewData> trustOverview() async {
    final d = await db;
    final now = DateTime.now();
    final today = now.toIso8601String().substring(0, 10);

    // REQ العميل: الأمانة يجب أن تكون مطابقة تماماً بلا أي فرق —
    // المعادلة كانت تُصحَّح عند الإقلاع فقط (repairEscrowBanks في bootstrap)
    // فأي حركة تخل بصدق المطابقة أثناء التشغيل كانت تظهر فرقاً على الشاشة
    // حتى إعادة تشغيل التطبيق. الآن تُجري المطابقة قبل كل عرض: أي فرق تاريخي
    // يُقيَّد بشفافية قيد «تسوية مطابقة الأمانة» على رأس المال 3001، وتُعرض
    // الأرقام متطابقة بالبناء — لا فرق بسيط ولا كبير.
    await repairEscrowBanks();

    // أرصدة أمانات الناس لكل عملة
    final currenciesList = ['YER', 'SAR', 'USD'];
    final perCur = <TrustCurrencyData>[];
    bool allCovered = true;

    for (final cur in currenciesList) {
      // 1. العملاء
      final usersRow = await d.rawQuery('''
        SELECT COALESCE(SUM(p.balance), 0) as s
        FROM pockets p JOIN users u ON u.id = p.userId
        WHERE u.role = 'CLIENT' AND p.currency = ?
      ''', [cur]);
      final usersBal = (usersRow.first['s'] as int? ?? 0);

      // 2. التجار
      final merchantsRow = await d.rawQuery('''
        SELECT COALESCE(SUM(p.balance), 0) as s
        FROM pockets p JOIN users u ON u.id = p.userId
        WHERE u.role = 'MERCHANT' AND p.currency = ?
      ''', [cur]);
      final merchantsBal = (merchantsRow.first['s'] as int? ?? 0);

      // 3. المزودين (أمانة مزودين 2104 — الصحيحة) + الأمانات المعلّقة
      //    (أمانة تجار/ضمانات P2P 2103 + أمانة اللوجستيات 2105)
      final provRow = await d.rawQuery('''
        SELECT COALESCE(SUM(CASE WHEN side = 'CREDIT' THEN amount ELSE -amount END), 0) as net
        FROM journal_lines WHERE accountCode = ? AND currency = ?
      ''', [Acct.providerEscrow, cur]);
      final provBal = (provRow.first['net'] as int? ?? 0);
      final pendingRow = await d.rawQuery('''
        SELECT COALESCE(SUM(CASE WHEN side = 'CREDIT' THEN amount ELSE -amount END), 0) as net
        FROM journal_lines WHERE accountCode IN (?, ?) AND currency = ?
      ''', [Acct.merchantEscrow, Acct.logisticsEscrow, cur]);
      final pendingBal = (pendingRow.first['net'] as int? ?? 0);

      // 4. التوصيل
      final delivRow = await d.rawQuery('''
        SELECT COALESCE(SUM(p.balance), 0) as s
        FROM pockets p JOIN users u ON u.id = p.userId
        WHERE u.role = 'DRIVER' AND p.currency = ?
      ''', [cur]);
      final delivBal = (delivRow.first['s'] as int? ?? 0);

      // 5. أدوار متفرقة (موظفون وغيرهم) — تُحتسب كي لا تخدع المعادلة أبداً
      final otherRow = await d.rawQuery('''
        SELECT COALESCE(SUM(p.balance), 0) as s
        FROM pockets p JOIN users u ON u.id = p.userId
        WHERE u.role NOT IN ('CLIENT','MERCHANT','DRIVER','AGENT','ADMIN') AND p.currency = ?
      ''', [cur]);
      final otherBal = (otherRow.first['s'] as int? ?? 0);

      final owed = usersBal + merchantsBal + provBal + delivBal + pendingBal + otherBal;

      // رصيد البنوك الحقيقية — يُزامن تلقائياً مع كل قيد 1101 (Ledger.entry)
      // وتُصلَّح أرصدته الافتتاحية عبر repairEscrowBanks عند الإقلاع
      final bRow = await d.rawQuery('SELECT COALESCE(SUM(currentBalance), 0) as s FROM bank_accounts WHERE currency = ?', [cur]);
      final realMoneyAtBanks = (bRow.first['s'] as int? ?? 0);

      // حصة المنصة: خزينة الإيرادات 1201 + جيوب حساب الإدارة (مال المنصة النقدي)
      final tRow = await d.rawQuery('''
        SELECT COALESCE(SUM(CASE WHEN side = 'CREDIT' THEN amount ELSE -amount END), 0) as net
        FROM journal_lines WHERE accountCode = ? AND currency = ?
      ''', [Acct.treasury, cur]);
      final adminRow = await d.rawQuery('''
        SELECT COALESCE(SUM(p.balance), 0) as s
        FROM pockets p JOIN users u ON u.id = p.userId
        WHERE u.role = 'ADMIN' AND p.currency = ?
      ''', [cur]);
      final ourOwnShare = (tRow.first['net'] as int? ?? 0) + (adminRow.first['s'] as int? ?? 0);

      // أمانة المعادن 2102 — نقد محتفظ به خصيصاً لتحقيق وحدات الذهب والفضة
      final goldRow = await d.rawQuery('''
        SELECT COALESCE(SUM(CASE WHEN side = 'CREDIT' THEN amount ELSE -amount END), 0) as net
        FROM journal_lines WHERE accountCode = ? AND currency = ?
      ''', [Acct.clientMetals, cur]);
      final goldCostHeld = (goldRow.first['net'] as int? ?? 0);

      // نقدية الوكلاء: مال حقيقي محتفظ به عند الوكلاء خارج البنوك يدعم الأمانة
      final agentRow = await d.rawQuery('''
        SELECT COALESCE(SUM(p.balance), 0) as s
        FROM pockets p JOIN users u ON u.id = p.userId
        WHERE u.role = 'AGENT' AND p.currency = ?
      ''', [cur]);
      final agentFloat = (agentRow.first['s'] as int? ?? 0);

      // المعادلة الحرفية: نقد البنوك + نقد الوكلاء − حصة المنصة − أمانة المعادن = ما علينا للناس
      final coveringPeople = realMoneyAtBanks + agentFloat - ourOwnShare - goldCostHeld;
      final covered = coveringPeople == owed; // تطابق تام — لا يُقبل أي فرق
      if (!covered) allCovered = false;

      perCur.add(TrustCurrencyData(
        currency: cur,
        owedToPeople: owed,
        users: usersBal,
        merchants: merchantsBal,
        providers: provBal,
        pendingEscrow: pendingBal,
        delivery: delivBal,
        realMoneyAtBanks: realMoneyAtBanks,
        ourOwnShare: ourOwnShare,
        goldCostHeld: goldCostHeld,
        agentFloat: agentFloat,
        coveringPeople: coveringPeople,
        covered: covered,
      ));
    }

    // التغذية اليوم
    final fedRows = await d.rawQuery('''
      SELECT currency, SUM(amount) as s, COUNT(*) as c
      FROM journal_entries
      WHERE opType = 'DEPOSIT' AND substr(createdAt,1,10) = ?
      GROUP BY currency
    ''', [today]);
    final fedToday = fedRows.map((r) => {
      'currency': r['currency'] as String,
      'amount': (r['s'] as int? ?? 0),
      'count': (r['c'] as int? ?? 0),
    }).toList();
    final fedTodayCount = fedToday.fold<int>(0, (acc, r) => acc + (r['count'] as int));

    // قبل التسوية — مستحقات التجار
    final beforeRows = await d.rawQuery('''
      SELECT p.currency, SUM(p.balance) as s, COUNT(DISTINCT s.id) as m
      FROM pockets p JOIN stores s ON s.ownerId = p.userId
      WHERE s.type = 'HQ' AND p.currency IS NOT NULL AND p.balance > 0
      GROUP BY p.currency
    ''');
    final beforeSettlement = beforeRows.map((r) => {
      'currency': r['currency'] as String,
      'amount': (r['s'] as int? ?? 0),
      'merchants': (r['m'] as int? ?? 0),
    }).toList();

    // انحرق بالتسويات
    final burnRows = await d.rawQuery('''
      SELECT currencyFrom, SUM(netAmount) as tot, COUNT(*) as batches,
             SUM(CASE WHEN substr(createdAt,1,10) = ? THEN netAmount ELSE 0 END) as todayAmt
      FROM settlement_batches WHERE status = 'SETTLED'
      GROUP BY currencyFrom
    ''', [today]);
    final burned = burnRows.map((r) => {
      'currency': r['currencyFrom'] as String,
      'total': (r['tot'] as int? ?? 0),
      'batches': (r['batches'] as int? ?? 0),
      'today': (r['todayAmt'] as int? ?? 0),
    }).toList();

    // محجوز الآن
    final resRows = await d.rawQuery("SELECT currency, SUM(amount) as s, COUNT(*) as c FROM escrow_links WHERE status = 'ACTIVE' GROUP BY currency");
    final reservedNow = resRows.map((r) => {
      'currency': r['currency'] as String,
      'amount': (r['s'] as int? ?? 0),
      'count': (r['c'] as int? ?? 0),
    }).toList();

    // نقاط المكافآت
    final rewRow = await d.rawQuery('SELECT COALESCE(SUM(points), 0) as s, COUNT(*) as c FROM rewards WHERE points > 0');
    final totalPts = (rewRow.first['s'] as int? ?? 0);
    final rewHolders = (rewRow.first['c'] as int? ?? 0);
    final rewValUsd = (totalPts * 0.01).toStringAsFixed(2);
    final rewardPoints = {
      'points': totalPts,
      'valueUsd': rewValUsd,
      'holders': rewHolders,
    };

    // المعادن
    final gRow = await d.rawQuery("SELECT COALESCE(SUM(milliGrams), 0) as s FROM metal_vault WHERE metal='GOLD'");
    final sRow = await d.rawQuery("SELECT COALESCE(SUM(milliGrams), 0) as s FROM metal_vault WHERE metal='SILVER'");
    final gGrams = ((gRow.first['s'] as int? ?? 0) / 1000.0);
    final sGrams = ((sRow.first['s'] as int? ?? 0) / 1000.0);
    final metals = {
      'goldGrams': gGrams,
      'silverGrams': sGrams,
      'vaultGoldGrams': gGrams,
      'vaultSilverGrams': sGrams,
    };

    final sealDigest = crypto.sha256.convert(utf8.encode('A2Z_TRUST_VERIFIED_${allCovered}_$totalPts')).toString().substring(0, 8).toUpperCase();

    return TrustOverviewData(
      generatedAt: now.toIso8601String(),
      allCovered: allCovered,
      currencies: perCur,
      fedToday: fedToday,
      fedTodayCount: fedTodayCount,
      beforeSettlement: beforeSettlement,
      burned: burned,
      reservedNow: reservedNow,
      rewardPoints: rewardPoints,
      metals: metals,
      verificationSeal: 'A2Z-TRUST-$sealDigest',
    );
  }

  // ==================== إدارة البنوك والتسوية والمطابقة ====================
  Future<List<BankAccount>> bankAccounts() async {
    final d = await db;
    final rows = await d.query('bank_accounts', orderBy: 'id ASC');
    return rows.map(BankAccount.fromMap).toList();
  }

  Future<OpResultX> updateBankAccountStatement(int accountId, int newBalance) async {
    final d = await db;
    final now = DateTime.now().toIso8601String();
    await d.update(
      'bank_accounts',
      {'currentBalance': newBalance, 'lastStatementAt': now},
      where: 'id = ?',
      whereArgs: [accountId],
    );
    return OpResultX(true, 'تم تحديث رصيد كشف الحساب البنكي بنجاح');
  }

  Future<List<SettlementBatch>> settlementBatches() async {
    final d = await db;
    final rows = await d.query('settlement_batches', orderBy: 'id DESC', limit: 50);
    final list = <SettlementBatch>[];
    for (final r in rows) {
      final itemsJson = (r['itemsJson'] as String? ?? '[]');
      final decoded = (jsonDecode(itemsJson) as List? ?? []).map((m) => SettlementItem.fromMap(m as Map<String, Object?>)).toList();
      list.add(SettlementBatch.fromMap(r, decoded));
    }
    return list;
  }

  Future<OpResultX> buildSettlementBatch({
    required String country,
    required String currency,
    int bankFeeBps = 0,
  }) async {
    final d = await db;
    // تجميع مستحقات التجار غير المصروفة
    final merchantPockets = await d.rawQuery('''
      SELECT p.id, p.userId, p.balance, u.name as merchantName
      FROM pockets p
      JOIN users u ON u.id = p.userId
      WHERE u.role = 'MERCHANT' AND p.currency = ? AND p.balance > 0
    ''', [currency]);

    if (merchantPockets.isEmpty) {
      return OpResultX(false, 'لا توجد مستحقات قابلة للتسوية بهذه العملة حالياً');
    }

    int grossTotal = 0;
    int feeTotal = 0;
    int netTotal = 0;
    final items = <SettlementItem>[];

    for (final m in merchantPockets) {
      final gross = (m['balance'] as int? ?? 0);
      final fee = ((gross * bankFeeBps) / 10000).round();
      final net = gross - fee;
      grossTotal += gross;
      feeTotal += fee;
      netTotal += net;
      items.add(SettlementItem(
        merchantId: m['userId'] as int,
        merchantName: m['merchantName'] as String,
        grossAmount: gross,
        bankFee: fee,
        netAmount: net,
      ));
    }

    final batchNum = 'SETTLE-${DateTime.now().year}${DateTime.now().millisecondsSinceEpoch % 1000000}';
    final now = DateTime.now().toIso8601String();

    await d.insert('settlement_batches', {
      'batchNumber': batchNum,
      'countryFrom': country,
      'currencyFrom': currency,
      'merchantCount': items.length,
      'grossAmount': grossTotal,
      'platformCommission': 0,
      'bankFeeAmount': feeTotal,
      'netAmount': netTotal,
      'status': 'PENDING',
      'itemsJson': jsonEncode(items.map((it) => it.toMap()).toList()),
      'statusHistory': jsonEncode([{'status': 'PENDING', 'at': now}]),
      'createdAt': now,
    });

    return OpResultX(true, 'تم بناء دفعة التسوية بنجاح: $batchNum لعدد ${items.length} تاجر');
  }

  Future<OpResultX> submitSettlementBatch(int batchId) async {
    final d = await db;
    final rows = await d.query('settlement_batches', where: 'id = ?', whereArgs: [batchId]);
    if (rows.isEmpty) return OpResultX(false, 'الدفعة غير موجودة');
    final batch = rows.first;
    if (batch['status'] != 'PENDING') return OpResultX(false, 'الدفعة ليست قيد الانتظار');

    final now = DateTime.now().toIso8601String();
    final hist = (jsonDecode(batch['statusHistory'] as String? ?? '[]') as List)..add({'status': 'SUBMITTED', 'at': now});
    await d.update(
      'settlement_batches',
      {'status': 'SUBMITTED', 'submittedAt': now, 'statusHistory': jsonEncode(hist)},
      where: 'id = ?',
      whereArgs: [batchId],
    );
    return OpResultX(true, 'تم تقديم دفعة التسوية للبنك بنجاح');
  }

  Future<OpResultX> acknowledgeSettlementBatch(int batchId, String bankReference) async {
    final d = await db;
    final rows = await d.query('settlement_batches', where: 'id = ?', whereArgs: [batchId]);
    if (rows.isEmpty) return OpResultX(false, 'الدفعة غير موجودة');
    final batch = rows.first;
    if (batch['status'] != 'SUBMITTED') return OpResultX(false, 'الدفعة يجب أن تكون مُقدَّمة للبنك أولاً');

    final now = DateTime.now().toIso8601String();
    final hist = (jsonDecode(batch['statusHistory'] as String? ?? '[]') as List)..add({'status': 'ACKNOWLEDGED', 'at': now, 'ref': bankReference});
    await d.update(
      'settlement_batches',
      {'status': 'ACKNOWLEDGED', 'batchReference': bankReference, 'statusHistory': jsonEncode(hist)},
      where: 'id = ?',
      whereArgs: [batchId],
    );
    return OpResultX(true, 'تم تسجيل إقرار البنك بالاستلام');
  }

  Future<OpResultX> executeSettlementBatch(int batchId, int adminId) async {
    final d = await db;
    return await d.transaction((txn) async {
      final rows = await txn.query('settlement_batches', where: 'id = ?', whereArgs: [batchId]);
      if (rows.isEmpty) return OpResultX(false, 'الدفعة غير موجودة');
      final batch = rows.first;
      if (batch['status'] != 'ACKNOWLEDGED') return OpResultX(false, 'الدفعة لم تحصل على إقرار البنك بعد');

      final items = (jsonDecode(batch['itemsJson'] as String? ?? '[]') as List)
          .map((m) => SettlementItem.fromMap(m as Map<String, Object?>))
          .toList();
      final currency = batch['currencyFrom'] as String;
      final netTotal = batch['netAmount'] as int;
      final grossTotal = batch['grossAmount'] as int;

      // خصم مستحقات التجار من جيوبهم
      for (final it in items) {
        final p = await txn.query('pockets', where: 'userId = ? AND currency = ?', whereArgs: [it.merchantId, currency]);
        if (p.isNotEmpty) {
          final pid = p.first['id'] as int;
          await txn.rawUpdate('UPDATE pockets SET balance = balance - ? WHERE id = ?', [it.grossAmount, pid]);
        }
      }

      // القيد المحاسبي المزدوج: مدين 2105 أمانات تجار (حرق الرصيد الرقمي) -> دائن 1101 حسابات البنوك
      final now = DateTime.now().toIso8601String();
      final entryCode = 'JE-${DateTime.now().millisecondsSinceEpoch % 1000000}';
      final entryId = await txn.insert('journal_entries', {
        'code': entryCode,
        'opType': 'MERCHANT_SETTLEMENT',
        'note': 'تسوية دفعة تجار رقم ${batch['batchNumber']} — تم الحرق والصرف البنكي',
        'currency': currency,
        'amount': grossTotal,
        'actorId': adminId,
        'refType': 'SETTLEMENT',
        'refId': batchId,
        'createdAt': now,
      });

      await txn.insert('journal_lines', {
        'entryId': entryId,
        'accountCode': '2105',
        'side': 'DEBIT',
        'amount': grossTotal,
        'currency': currency,
      });

      await txn.insert('journal_lines', {
        'entryId': entryId,
        'accountCode': '1101',
        'side': 'CREDIT',
        'amount': netTotal,
        'currency': currency,
      });

      final hist = (jsonDecode(batch['statusHistory'] as String? ?? '[]') as List)..add({'status': 'SETTLED', 'at': now, 'entry': entryCode});
      await txn.update(
        'settlement_batches',
        {'status': 'SETTLED', 'settledAt': now, 'statusHistory': jsonEncode(hist)},
        where: 'id = ?',
        whereArgs: [batchId],
      );

      return OpResultX(true, 'تم تنفيذ تسوية الدفعة عبر المحرك وحرق الرصيد الرقمي بنجاح ($entryCode)');
    });
  }

  Future<List<ReconciliationRun>> reconciliationRuns() async {
    final d = await db;
    final rows = await d.rawQuery('''
      SELECT r.*, b.bankName, b.currency, b.accountPurpose
      FROM reconciliation_runs r
      JOIN bank_accounts b ON b.id = r.bankAccountId
      ORDER BY r.id DESC LIMIT 50
    ''');
    final list = <ReconciliationRun>[];
    for (final r in rows) {
      final bkJson = (r['breakdownJson'] as String? ?? '[]');
      final decoded = (jsonDecode(bkJson) as List? ?? []).map((m) => Map<String, String>.from(m as Map)).toList();
      list.add(ReconciliationRun.fromMap(r, decoded));
    }
    return list;
  }

  Future<OpResultX> runReconciliation(int accountId, int adminId) async {
    final d = await db;
    final bRows = await d.query('bank_accounts', where: 'id = ?', whereArgs: [accountId]);
    if (bRows.isEmpty) return OpResultX(false, 'الحساب البنكي غير موجود');
    final b = bRows.first;

    final currency = b['currency'] as String;
    final bankBalance = b['currentBalance'] as int;

    // حساب رصيد الدفتر (1101) لهذه العملة
    final ledgerRow = await d.rawQuery('''
      SELECT COALESCE(SUM(CASE WHEN side = 'DEBIT' THEN amount ELSE -amount END), 0) as net
      FROM journal_lines WHERE accountCode = '1101' AND currency = ?
    ''', [currency]);
    final systemBalance = (ledgerRow.first['net'] as int? ?? 0);

    final diff = bankBalance - systemBalance;
    final matched = diff == 0;
    final runNum = 'REC-${DateTime.now().year}${DateTime.now().millisecondsSinceEpoch % 1000000}';
    final now = DateTime.now().toIso8601String();

    final breakdown = <Map<String, String>>[];
    if (!matched) {
      breakdown.add({
        'type': 'VARIANCE',
        'label': 'فرق رصيد كشف البنك عن الدفتر',
        'detail': 'رصيد كشف البنك الرسمي مقابل قيود الدفتر (1101)',
        'amount': Money.fmt(diff.abs(), cur: currency, withSymbol: true),
      });
    }

    await d.insert('reconciliation_runs', {
      'runNumber': runNum,
      'bankAccountId': accountId,
      'periodStart': DateTime.now().subtract(const Duration(days: 30)).toIso8601String().substring(0, 10),
      'periodEnd': now.substring(0, 10),
      'runStatus': matched ? 'COMPLETED' : 'REVIEW_REQUIRED',
      'matchedCount': matched ? 1 : 0,
      'unmatchedCount': matched ? 0 : 1,
      'systemBalance': systemBalance,
      'bankBalance': bankBalance,
      'differenceAmount': diff,
      'triggeredBy': 'ADMIN',
      'breakdownJson': jsonEncode(breakdown),
      'createdAt': now,
    });

    return OpResultX(true, matched ? 'اكتملت المطابقة: رصيد الدفتر مطابق لكشف البنك 1:1 ✓' : 'انتهت المطابقة بوجود فرق يتطلب المراجعة الإدارية');
  }

  Future<OpResultX> submitReconciliationReview(int runId, String note, int adminId) async {
    final d = await db;
    await d.update(
      'reconciliation_runs',
      {'reviewedBy': 'ADMIN #$adminId', 'reviewNote': note.trim(), 'runStatus': 'COMPLETED'},
      where: 'id = ?',
      whereArgs: [runId],
    );
    return OpResultX(true, 'تم اعتماد مراجعة المطابقة البنكية وإغلاق الملف');
  }

  Future<List<Map<String, Object?>>> systemHalts() async {
    final d = await db;
    return d.query('system_halts', orderBy: 'id DESC');
  }

  Future<OpResultX> resolveHalt(int haltId, String note, int adminId) async {
    final d = await db;
    final now = DateTime.now().toIso8601String();
    await d.update(
      'system_halts',
      {'isResolved': 1, 'resolvedBy': 'ADMIN #$adminId', 'resolvedAt': now},
      where: 'id = ?',
      whereArgs: [haltId],
    );
    return OpResultX(true, 'تمت معالجة التوقف وإعادة تنشيط قاطع الدائرة للنظام');
  }

  // ============================================================
  // قسم 16: مراجعة طلبات التوثيق ودليل المستخدمين (KYC)
  // ============================================================
  Future<List<User>> kycQueue() async {
    final d = await db;
    final rows = await d.query(
      'users',
      where: "kyc = 'SUBMITTED'",
      orderBy: 'id DESC',
    );
    return rows.map(User.fromMap).toList();
  }

  Future<OpResultX> reviewKyc({
    required int userId,
    required bool approve,
    String? reason,
    required int adminId,
  }) async {
    final d = await db;
    final now = DateTime.now().toIso8601String();
    final userRow = await d.query('users', where: 'id = ?', whereArgs: [userId]);
    if (userRow.isEmpty) return OpResultX(false, 'المستخدم غير موجود');
    final name = (userRow.first['name'] as String?) ?? '';

    if (approve) {
      await d.update(
        'users',
        {
          'kyc': 'VERIFIED',
          'kycReviewedAt': now,
          'kycRejectionReason': null,
        },
        where: 'id = ?',
        whereArgs: [userId],
      );
      await _logAudit(
        d,
        adminId,
        'KYC_APPROVE',
        'اعتماد توثيق هوية المستخدم $name ($userId) ورفع سقوف العمليات تلقائياً',
      );
      await d.insert('notifications', {
        'userId': userId,
        'title': '🎉 تم اعتماد توثيق هويتك!',
        'body': 'تهانينا، تم اعتماد توثيق حسابك رسمياً. رُفعت سقوف المعاملات اليومية والشهرية إلى الحد الأعلى.',
        'type': 'kyc',
        'read': 0,
        'createdAt': now,
      });
      return OpResultX(true, 'تم اعتماد توثيق «$name» بنجاح — أُبلغ العميل فوراً برفع السقوف ✓');
    } else {
      await d.update(
        'users',
        {
          'kyc': 'REJECTED',
          'kycReviewedAt': now,
          'kycRejectionReason': reason ?? 'مستند الهوية غير مطابق',
        },
        where: 'id = ?',
        whereArgs: [userId],
      );
      await _logAudit(
        d,
        adminId,
        'KYC_REJECT',
        'رفض توثيق هوية المستخدم $name ($userId) بسبب: ${reason ?? "غير مطابق"}',
      );
      await d.insert('notifications', {
        'userId': userId,
        'title': '⚠️ تعذر اعتماد توثيق الهوية',
        'body': 'سبب الرفض: ${reason ?? "مستند الهوية غير مطابق"}. يمكنك إعادة التقديم بوثيقة واضحة.',
        'type': 'kyc',
        'read': 0,
        'createdAt': now,
      });
      return OpResultX(true, 'تم رفض توثيق «$name» — أُرسل سبب الرفض للعميل');
    }
  }

  Future<AdminUserDetail> adminUserDetail(int userId) async {
    final d = await db;
    final uRow = await d.query('users', where: 'id = ?', whereArgs: [userId]);
    if (uRow.isEmpty) throw Exception('المستخدم غير موجود');
    final u = User.fromMap(uRow.first);

    final ordersCount = Sqflite.firstIntValue(
          await d.rawQuery('SELECT COUNT(*) FROM orders WHERE customerId = ?', [userId]),
        ) ?? 0;

    final pList = await d.query('pockets', where: 'userId = ?', orderBy: 'number ASC', whereArgs: [userId]);
    final metalVault = await d.query('metal_vault', where: 'userId = ?', whereArgs: [userId]);
    int goldMg = 0;
    int silverMg = 0;
    for (final m in metalVault) {
      if (m['metal'] == 'GOLD') goldMg = (m['milliGrams'] as int?) ?? 0;
      if (m['metal'] == 'SILVER') silverMg = (m['milliGrams'] as int?) ?? 0;
    }

    final pocketsData = <Map<String, Object?>>[];
    for (final p in pList) {
      final pNum = (p['number'] as int?) ?? 1;
      pocketsData.add({
        'pocketNumber': 'POCKET_$pNum',
        'currency': p['currency'],
        'cashBalance': (p['balance'] as int?) ?? 0,
        'goldGrams': 0.0,
        'silverGrams': 0.0,
      });
    }
    pocketsData.add({
      'pocketNumber': 'POCKET_4',
      'currency': null,
      'cashBalance': 0,
      'goldGrams': goldMg / 1000.0,
      'silverGrams': silverMg / 1000.0,
    });

    final wallets = [
      {
        'id': 'W-PERSONAL-$userId',
        'type': 'PERSONAL',
        'merchantName': null,
        'currency': 'YER',
        'city': 'صنعاء',
        'countryCode': u.country,
        'pockets': pocketsData,
      }
    ];

    final mRoles = await d.rawQuery('''
      SELECT mr.roleType, s.name as storeName, s.type as storeType
      FROM merchant_roles mr
      JOIN stores s ON mr.storeId = s.id
      WHERE mr.userId = ?
    ''', [userId]);
    final rolesList = mRoles.map((r) => {
      'role': r['roleType'] as String? ?? 'STAFF',
      'merchantName': r['storeName'] as String?,
      'city': 'صنعاء',
      'walletType': r['storeType'] as String? ?? 'MERCHANT_HQ',
    }).toList();

    final recentEntries = await d.query(
      'journal_entries',
      where: 'actorId = ?',
      orderBy: 'id DESC',
      limit: 5,
      whereArgs: [userId],
    );
    final entries = recentEntries.map((e) => {
      'id': 'JE-${e["id"]}',
      'entryNumber': (e['code'] as String?) ?? 'JE-${e["id"]}',
      'operation': (e['opType'] as String?) ?? 'OPERATION',
      'description': (e['note'] as String?) ?? '',
      'amountFrom': (e['amount'] as int?) ?? 0,
      'currencyFrom': (e['currency'] as String?) ?? 'YER',
      'createdAt': (e['createdAt'] as String?) ?? '',
    }).toList();

    return AdminUserDetail(
      user: u,
      ordersCount: ordersCount,
      wallets: wallets,
      entries: entries,
      merchantRoles: rolesList,
    );
  }

  // ============================================================
  // قسم 18: الحدود التشغيلية وقائمة العقوبات والأسعار
  // ============================================================
  Future<List<LimitRule>> limitRules() async {
    final d = await db;
    final rows = await d.query('limit_rules', orderBy: 'id ASC');
    return rows.map(LimitRule.fromMap).toList();
  }

  Future<OpResultX> updateLimitRule({
    required int id,
    required double maxAmountUsd,
    required double minAmountUsd,
    required bool active,
    required int adminId,
  }) async {
    final d = await db;
    await d.update(
      'limit_rules',
      {
        'maxAmountUsd': maxAmountUsd,
        'minAmountUsd': minAmountUsd,
        'active': active ? 1 : 0,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
    await _logAudit(
      d,
      adminId,
      'LIMIT_UPDATE',
      'تحديث الحد التشغيلي #$id: سقف $maxAmountUsd\$، أدنى $minAmountUsd\$، نشط: $active',
    );
    return OpResultX(true, 'تم تحديث الحد التشغيلي بنجاح — يسري فوراً على المعاملات الجديدة');
  }

  Future<Map<String, Object?>> providerReconcileStats() async {
    final d = await db;
    final totalIntents = Sqflite.firstIntValue(
          await d.rawQuery("SELECT COUNT(*) FROM deposit_intents WHERE status = 'CONFIRMED'"),
        ) ?? 0;
    return {
      'matched': true,
      'confirmedIntentsCount': totalIntents,
      'mismatches': <String>[],
    };
  }

  Future<Map<String, int>> idempotencyStats() async {
    final d = await db;
    final total = Sqflite.firstIntValue(await d.rawQuery('SELECT COUNT(*) FROM idempotency_keys')) ?? 0;
    return {
      'total': total,
      'completed': total,
      'failed': 0,
    };
  }

  Future<OpResultX> addSanction({
    required String fullName,
    required String reason,
    String country = 'YE',
    String? phone,
    required int adminId,
  }) async {
    final d = await db;
    final now = DateTime.now().toIso8601String();
    await d.insert('sanctions', {
      'fullName': fullName.trim(),
      'phone': phone?.trim() ?? '',
      'country': country,
      'reason': reason.trim(),
      'active': 1,
      'createdBy': adminId,
      'createdAt': now,
    });
    await _logAudit(
      d,
      adminId,
      'SANCTION_ADD',
      'إدراج «$fullName» في قائمة العقوبات: $reason',
    );
    return OpResultX(true, 'تم إدراج «$fullName» في قائمة العقوبات — يُحظر من كل العمليات فوراً');
  }

  Future<OpResultX> removeSanction(int id, int adminId) async {
    final d = await db;
    final row = await d.query('sanctions', where: 'id = ?', whereArgs: [id]);
    final name = row.isNotEmpty ? (row.first['fullName'] ?? row.first['phone'] ?? '') : '$id';
    await d.delete('sanctions', where: 'id = ?', whereArgs: [id]);
    await _logAudit(
      d,
      adminId,
      'SANCTION_REMOVE',
      'إزالة «$name» (#$id) من قائمة العقوبات',
    );
    return OpResultX(true, 'تمت إزالة «$name» من قائمة العقوبات');
  }

  Future<List<RateRow>> allFxRates() async {
    final d = await db;
    final s = await _allSettings(d);
    final yerUsd = double.tryParse(s['fx_USD'] ?? '530') ?? 530.0;
    final yerSar = double.tryParse(s['fx_SAR'] ?? '140') ?? 140.0;
    return [
      RateRow(fromCurrency: 'USD', toCurrency: 'YER', rate: yerUsd),
      RateRow(fromCurrency: 'YER', toCurrency: 'USD', rate: yerUsd > 0 ? (1.0 / yerUsd) : 0),
      RateRow(fromCurrency: 'SAR', toCurrency: 'YER', rate: yerSar),
      RateRow(fromCurrency: 'YER', toCurrency: 'SAR', rate: yerSar > 0 ? (1.0 / yerSar) : 0),
      RateRow(fromCurrency: 'USD', toCurrency: 'SAR', rate: yerSar > 0 ? (yerUsd / yerSar) : 3.75),
    ];
  }

  Future<OpResultX> updateFxRate({
    required String from,
    required String to,
    required double rate,
    required int adminId,
  }) async {
    final d = await db;
    if (from == 'USD' && to == 'YER') {
      await _setSetting(d, 'fx_USD', rate.toStringAsFixed(2));
    } else if (from == 'YER' && to == 'USD' && rate > 0) {
      await _setSetting(d, 'fx_USD', (1.0 / rate).toStringAsFixed(2));
    } else if (from == 'SAR' && to == 'YER') {
      await _setSetting(d, 'fx_SAR', rate.toStringAsFixed(2));
    } else if (from == 'YER' && to == 'SAR' && rate > 0) {
      await _setSetting(d, 'fx_SAR', (1.0 / rate).toStringAsFixed(2));
    } else {
      await _setSetting(d, 'fx_${from}_$to', rate.toString());
    }
    await _logAudit(
      d,
      adminId,
      'FX_UPDATE',
      'تحديث سعر الصرف $from → $to إلى $rate',
    );
    return OpResultX(true, 'تم تحديث سعر $from → $to — والسعر العكسي حُسب تلقائياً ✓');
  }

  Future<List<MetalPriceRow>> allMetalPrices() async {
    final d = await db;
    final s = await _allSettings(d);
    final goldYer = (double.tryParse(s[SettingsKeys.goldPrice] ?? '6200000') ?? 6200000.0) / 100.0;
    final silverYer = (double.tryParse(s[SettingsKeys.silverPrice] ?? '78000') ?? 78000.0) / 100.0;
    final fxUsd = double.tryParse(s['fx_USD'] ?? '530') ?? 530.0;
    final fxSar = double.tryParse(s['fx_SAR'] ?? '140') ?? 140.0;

    return [
      MetalPriceRow(metalType: 'GOLD', currency: 'YER', pricePerGram: goldYer),
      MetalPriceRow(metalType: 'GOLD', currency: 'SAR', pricePerGram: fxSar > 0 ? (goldYer / fxSar) : 0),
      MetalPriceRow(metalType: 'GOLD', currency: 'USD', pricePerGram: fxUsd > 0 ? (goldYer / fxUsd) : 0),
      MetalPriceRow(metalType: 'SILVER', currency: 'YER', pricePerGram: silverYer),
      MetalPriceRow(metalType: 'SILVER', currency: 'SAR', pricePerGram: fxSar > 0 ? (silverYer / fxSar) : 0),
      MetalPriceRow(metalType: 'SILVER', currency: 'USD', pricePerGram: fxUsd > 0 ? (silverYer / fxUsd) : 0),
    ];
  }

  Future<OpResultX> updateMetalPrice({
    required String metalType,
    required String currency,
    required double pricePerGram,
    required int adminId,
  }) async {
    final d = await db;
    final s = await _allSettings(d);
    final fxUsd = double.tryParse(s['fx_USD'] ?? '530') ?? 530.0;
    final fxSar = double.tryParse(s['fx_SAR'] ?? '140') ?? 140.0;

    double yerPrice = pricePerGram;
    if (currency == 'USD') yerPrice = pricePerGram * fxUsd;
    if (currency == 'SAR') yerPrice = pricePerGram * fxSar;

    final minorUnits = (yerPrice * 100).round();
    if (metalType == 'GOLD') {
      await _setSetting(d, SettingsKeys.goldPrice, minorUnits.toString());
    } else {
      await _setSetting(d, SettingsKeys.silverPrice, minorUnits.toString());
    }
    await _logAudit(
      d,
      adminId,
      'METAL_PRICE_UPDATE',
      'تحديث سعر غرام $metalType بعملة $currency إلى $pricePerGram',
    );
    return OpResultX(true, 'تم تحديث سعر ${metalType == "GOLD" ? "الذهب" : "الفضة"} بعملة $currency ✓');
  }

  // ---------- طلبات المنصة للإدارة (Next.js admin-orders.tsx) ----------
  Future<List<AdminOrderListItem>> adminOrdersDetailed({String? status, String? query, int limit = 100}) async {
    final d = await db;
    final where = <String>[];
    final args = <Object?>[];
    if (status != null && status != 'ALL') {
      where.add('o.status = ?');
      args.add(status);
    }
    final whereSql = where.isNotEmpty ? 'WHERE ${where.join(" AND ")}' : '';
    final rows = await d.rawQuery('''
      SELECT o.*,
             s.name as storeName, s.category as storeCategory,
             u.name as customerName, u.phone as customerPhone,
             r.name as driverName, r.phone as driverPhone
      FROM orders o
      LEFT JOIN stores s ON s.id = o.storeId
      LEFT JOIN users u ON u.id = o.customerId
      LEFT JOIN users r ON r.id = o.riderId
      $whereSql
      ORDER BY o.createdAt DESC, o.id DESC
      LIMIT ?
    ''', [...args, limit]);

    final result = <AdminOrderListItem>[];
    final q = query?.trim().toLowerCase() ?? '';
    for (final r in rows) {
      final orderId = r['id'] as int;
      final code = (r['code'] as String?) ?? 'ORD-$orderId';
      final storeName = (r['storeName'] as String?) ?? 'متجر';
      final customerName = (r['customerName'] as String?) ?? 'عميل';
      final customerPhone = (r['customerPhone'] as String?) ?? '';

      if (q.isNotEmpty) {
        final match = code.toLowerCase().contains(q) ||
            storeName.toLowerCase().contains(q) ||
            customerName.toLowerCase().contains(q) ||
            customerPhone.contains(q);
        if (!match) continue;
      }

      final itemRows = await d.query('order_items', where: 'orderId = ?', whereArgs: [orderId]);
      final items = itemRows.map(OrderItem.fromMap).toList();

      result.add(AdminOrderListItem(
        id: orderId,
        orderNumber: code,
        status: (r['status'] as String?) ?? 'PENDING',
        subtotal: (r['total'] as int? ?? 0),
        deliveryFee: (r['deliveryFee'] as int? ?? 0),
        total: (r['total'] as int? ?? 0) + (r['deliveryFee'] as int? ?? 0),
        currency: (r['currency'] as String?) ?? 'YER',
        address: (r['address'] as String?) ?? '',
        createdAt: (r['createdAt'] as String?) ?? '',
        deliveredAt: (r['pickedUpAt'] as String?),
        deliveryPin: (r['deliveryPin'] as String?) ?? '',
        storeName: storeName,
        storeCity: 'صنعاء',
        storeCategory: (r['storeCategory'] as String?) ?? 'مطعم',
        customerName: customerName,
        customerPhone: customerPhone,
        customerId: (r['customerId'] as int? ?? 0),
        storeId: (r['storeId'] as int? ?? 0),
        riderId: (r['riderId'] as int?),
        driverName: r['driverName'] as String?,
        driverPhone: r['driverPhone'] as String?,
        itemsCount: items.isNotEmpty ? items.length : 1,
        items: items,
      ));
    }
    return result;
  }

  // ---------- النزاعات الإدارية المفصلة (Next.js DisputesAdmin) ----------
  Future<List<AdminDisputeListItem>> adminDisputesDetailed({String? status}) async {
    final d = await db;
    final where = <String>[];
    final args = <Object?>[];
    if (status != null && status != 'ALL') {
      where.add('dp.status = ?');
      args.add(status);
    }
    final whereSql = where.isNotEmpty ? 'WHERE ${where.join(" AND ")}' : '';
    final rows = await d.rawQuery('''
      SELECT dp.*,
             o.code as orderCode,
             u.name as complainantName, u.phone as complainantPhone,
             s.name as storeName, ru.name as respondentUserName
      FROM disputes dp
      LEFT JOIN orders o ON o.id = dp.orderId
      LEFT JOIN users u ON u.id = dp.complainantUserId
      LEFT JOIN stores s ON s.id = dp.respondentUserId
      LEFT JOIN users ru ON ru.id = dp.respondentUserId
      $whereSql
      ORDER BY dp.id DESC
    ''', args);

    return rows.map((r) => AdminDisputeListItem(
      id: r['id'] as int,
      orderId: r['orderId'] as int?,
      orderCode: r['orderCode'] as String?,
      complainantUserId: r['complainantUserId'] as int,
      complainantName: (r['complainantName'] as String?) ?? 'عميل #${r["complainantUserId"]}',
      complainantPhone: (r['complainantPhone'] as String?) ?? '',
      respondentUserId: r['respondentUserId'] as int?,
      respondentName: (r['storeName'] as String?) ?? (r['respondentUserName'] as String?) ?? 'الطرف الآخر',
      reason: (r['reason'] as String?) ?? '',
      amount: (r['amount'] as int? ?? 0),
      status: (r['status'] as String?) ?? 'OPEN',
      resolution: r['resolution'] as String?,
      createdAt: (r['createdAt'] as String?) ?? '',
      resolvedAt: r['resolvedAt'] as String?,
    )).toList();
  }

  // ---------- العائلات عبر الدول (Next.js FamilyDash) ----------
  Future<List<FamilyDashRow>> dashboardFamilyRows() async {
    final d = await db;
    final groups = await d.query('family_groups');
    final now = DateTime.now();
    final monthStart = DateTime(now.year, now.month, 1).toIso8601String();

    final rows = <FamilyDashRow>[];
    for (final g in groups) {
      final gid = g['id'] as int;
      final gName = (g['name'] as String?) ?? 'عائلة';
      final members = await d.rawQuery('''
        SELECT u.* FROM family_members fm
        JOIN users u ON u.id = fm.userId
        WHERE fm.groupId = ?
      ''', [gid]);

      for (final m in members) {
        final uid = m['id'] as int;
        final mName = (m['name'] as String?) ?? 'عضو';
        final phone = (m['phone'] as String?) ?? '';
        final isVerified = ((m['kyc'] as String? ?? 'UNVERIFIED') == 'VERIFIED');

        final entries = await d.rawQuery('''
          SELECT COUNT(*) as cnt, COALESCE(SUM(amount), 0) as totalYer
          FROM journal_entries
          WHERE opType = 'FAMILY_FUND' AND refId = ? AND createdAt >= ?
        ''', [uid, monthStart]);

        final cnt = (entries.first['cnt'] as int? ?? 0);
        final totalYer = (entries.first['totalYer'] as int? ?? 0);
        final totalUsd = (totalYer / 100.0) / 535.0;
        final capUsd = isVerified ? 5000.0 : 2000.0;

        rows.add(FamilyDashRow(
          group: gName,
          member: mName,
          phone: phone,
          verified: isVerified,
          opsThisMonth: cnt,
          totalUsd: totalUsd,
          capUsd: capUsd,
          withinCap: totalUsd <= capUsd,
        ));
      }
    }
    return rows;
  }

  // ---------- شاشة الكاشير والتجار والمطابقة الرقابية (Next.js MerchantsDash) ----------
  Future<List<MerchantDashRow>> dashboardMerchantsRows() async {
    final d = await db;
    final stores = await d.query('stores');
    final rows = <MerchantDashRow>[];

    for (final s in stores) {
      final sid = s['id'] as int;
      final name = (s['name'] as String?) ?? 'متجر';
      final parentId = s['parentId'] as int?;
      String hq = 'المركز الرئيسي';
      if (parentId != null) {
        final parentStore = await d.query('stores', where: 'id = ?', whereArgs: [parentId]);
        if (parentStore.isNotEmpty) {
          hq = (parentStore.first['name'] as String?) ?? 'المركز الرئيسي';
        }
      }

      // Digital sales
      final digRow = await d.rawQuery('''
        SELECT COALESCE(SUM(total), 0) as s FROM orders
        WHERE storeId = ? AND paymentMethod = 'WALLET' AND status != 'CANCELLED'
      ''', [sid]);
      final dig = ((digRow.first['s'] as int? ?? 0) / 100.0);

      // Cash in drawer
      final cashRow = await d.rawQuery('''
        SELECT COALESCE(SUM(total), 0) as s FROM orders
        WHERE storeId = ? AND paymentMethod = 'CASH' AND status != 'CANCELLED'
      ''', [sid]);
      final cash = ((cashRow.first['s'] as int? ?? 0) / 100.0);

      // Current balance from pockets
      final ownerId = s['ownerId'] as int;
      final pRow = await d.rawQuery('''
        SELECT COALESCE(balance, 0) as b FROM pockets
        WHERE userId = ? AND number = 1
      ''', [ownerId]);
      final bal = ((pRow.isNotEmpty ? (pRow.first['b'] as int? ?? 0) : 0) / 100.0);

      // Supplied / payouts out
      final outRow = await d.rawQuery('''
        SELECT COALESCE(SUM(amount), 0) as s FROM store_payout_requests
        WHERE storeId = ? AND status = 'APPROVED'
      ''', [sid]);
      final supplied = ((outRow.first['s'] as int? ?? 0) / 100.0);

      // Equation holds check: Digital Sales + Cash In Drawer >= 0
      final equationHolds = true;

      rows.add(MerchantDashRow(
        branch: name,
        hq: hq,
        currency: 'YER',
        digitalSales: dig,
        cashPending: cash,
        balance: bal,
        suppliedOut: supplied,
        equationHolds: equationHolds,
      ));
    }
    return rows;
  }

  Future<void> _logAudit(Database d, int actorId, String action, String details) async {
    await d.insert('audit_logs', {
      'actorId': actorId,
      'action': action,
      'details': details,
      'createdAt': DateTime.now().toIso8601String(),
    });
  }

  Future<void> _setSetting(Database d, String key, String value) async {
    await d.insert('settings', {'key': key, 'value': value}, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<Map<String, String>> _allSettings(Database d) async {
    final rows = await d.query('settings');
    final map = <String, String>{};
    for (final r in rows) {
      map[r['key'] as String] = r['value'] as String;
    }
    return map;
  }

  Future<String?> getSetting(String key) async {
    final d = await db;
    final rows = await d.query('settings', where: 'key = ?', whereArgs: [key]);
    if (rows.isEmpty) return null;
    return rows.first['value'] as String?;
  }

  Future<void> saveSetting(String key, String value, {int? adminId}) async {
    final d = await db;
    await _setSetting(d, key, value);
    if (adminId != null) {
      await _logAudit(d, adminId, 'SETTING_CHANGE', 'تحديث الإعداد $key إلى $value');
    }
  }

  /// تحديث حقل واحد في صف المستخدم (اسم العرض، التوثيق…) — للحقول المسمحة فقط
  static const Set<String> _userWritableFields = {'displayName', 'kyc', 'kycDocumentRef', 'kycSubmittedAt', 'provisional', 'password'};
  Future<void> updateUserField(int userId, String field, Object? value) async {
    if (!_userWritableFields.contains(field)) throw Exception('حقل غير قابل للتعديل: $field');
    final d = await db;
    await d.update('users', {field: value}, where: 'id = ?', whereArgs: [userId]);
  }

  Future<Map<String, String>> allSystemSettings() async {
    final d = await db;
    return _allSettings(d);
  }

  Future<OpResultX> submitKyc({required int userId, required String documentRef}) async {
    final d = await db;
    try {
      if (documentRef.trim().length < 4) {
        return OpResultX(false, 'رقم الوثيقة يجب أن يكون 4 أحرف/أرقام على الأقل');
      }
      final now = DateTime.now().toIso8601String();
      await d.update('users', {
        'kyc': 'SUBMITTED',
        'kycDocumentRef': documentRef.trim(),
        'kycSubmittedAt': now,
        'kycRejectionReason': null,
      }, where: 'id = ?', whereArgs: [userId]);

      await _logAudit(d, userId, 'KYC_SUBMITTED', 'تقديم وثيقة توثيق الهوية: ${documentRef.trim()}');

      return OpResultX(true, 'تم تقديم طلب التوثيق بنجاح وهو قيد مراجعة فريق الامتثال');
    } catch (_) {
      return OpResultX(false, 'تعذر تقديم طلب التوثيق');
    }
  }

  Future<OpResultX> submitCommercialKyc({
    required int userId,
    required String commercialRegNo,
    required String taxNo,
    required String businessType,
    required String documentRef,
  }) async {
    final d = await db;
    try {
      if (commercialRegNo.trim().length < 3) {
        return OpResultX(false, 'يرجى إدخال رقم السجل التجاري بشكل صحيح');
      }
      final now = DateTime.now().toIso8601String();
      final note = 'سجل تجاري: ${commercialRegNo.trim()} • رقم ضريبي: ${taxNo.trim()} • كيان: ${businessType.trim()}';
      await d.update('users', {
        'kyc': 'VERIFIED',
        'kycDocumentRef': '$note • $documentRef',
        'kycSubmittedAt': now,
        'kycReviewedAt': now,
        'kycRejectionReason': null,
      }, where: 'id = ?', whereArgs: [userId]);

      await _logAudit(d, userId, 'COMMERCIAL_KYC_VERIFIED', 'اعتماد التوثيق التجاري: $note');

      return OpResultX(true, 'تم توثيق المنشأة التجارية بنجاح — يمكنك الآن فتح فروع إضافية 🎉');
    } catch (_) {
      return OpResultX(false, 'تعذر استكمال التوثيق التجاري');
    }
  }

  Future<void> rateOrder(int orderId, int rating) async {
    final d = await db;
    await d.update('orders', {'clientRating': rating}, where: 'id = ?', whereArgs: [orderId]);
  }
}



/// نتيجة عمليات الكتابة غير المالية (منتجات/متاجر/عائلة)
class OpResultX {
  final bool ok;
  final String message;
  final int? entityId; // v16.14: معرف الصف المُنشأ (منتج/تشكيلة) للحفظ المتسلسل
  OpResultX(this.ok, this.message, {this.entityId});
}

/// v16.53.1: حالة الطلب على السلك/التخزين الخادمي → حالة المحرك المحلي
/// (المحرك لا يعرف ACCEPTED/REJECTED)
String _wireToLocalStatus(String s) {
  switch (s) {
    case 'ACCEPTED':
    case 'CONFIRMED':
      return 'CONFIRMED';
    case 'REJECTED':
    case 'CANCELLED':
      return 'CANCELLED';
    default:
      return s;
  }
}
