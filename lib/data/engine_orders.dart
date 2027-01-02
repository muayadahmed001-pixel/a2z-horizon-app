// ============================================================
// A2Z HORIZON — المحرك المالي (الجزء 2): السوق والطلبات وPOS والإدارة
// ============================================================
import 'dart:math' as math;
import 'package:sqflite/sqflite.dart';
import '../core/constants.dart';
import '../core/format.dart';
import 'engine.dart';
import 'engine_finance.dart';
import 'ledger.dart';
import 'models.dart';

/// v16.51 (طلب العميل): رسوم المنصة على التاجر 1% ثابتة من قيمة الطلب
/// (تُخصم لحظة قبول التاجر الطلب) + رسوم العميل 0.5% على طلبات التوصيل
/// حصراً (تُضاف لفاتورة العميل). الاسم أُبقي للتوافق مع نقاط الاستدعاء
/// والاختبارات القديمة.
int calculateTieredPlatformCommission(int invoiceTotalYer) {
  return invoiceTotalYer ~/ 100; // 1% من قيمة الطلب
}

/// v16.51: رسوم العميل على التوصيل — 0.5% من قيمة الطلب، وصفر لغير التوصيل
/// (سفري/تسوق ذاتي/محلي). تُحسب من الطلب نفسه في أي مرحلة دون تخزين إضافي.
int customerDeliveryPlatformFee(int orderTotalYer, {required bool isDelivery}) {
  if (!isDelivery) return 0;
  return orderTotalYer ~/ 200; // 0.5%
}

class OrderEngine {
  final Engine eng;

  static String _newDeliveryPin() {
    final random = math.Random.secure();
    String pin;
    do { pin = (1000 + random.nextInt(9000)).toString(); } while (pin == '1234');
    return pin;
  }
  OrderEngine(this.eng);

  static double _distanceKm(double lat1, double lng1, double lat2, double lng2) {
    const radius = 6371.0;
    final dLat = (lat2 - lat1) * math.pi / 180;
    final dLng = (lng2 - lng1) * math.pi / 180;
    final a = math.pow(math.sin(dLat / 2), 2) +
        math.cos(lat1 * math.pi / 180) * math.cos(lat2 * math.pi / 180) *
            math.pow(math.sin(dLng / 2), 2);
    return radius * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  }

  Future<Database> get db => eng.db;

  // ==================== السلة ====================
  // v16.12: الملاحظة (أمر الزبون الكتابي/الصوتي) ترافق المنتج في السلة،
  // وقفل المخزون ينطبق على المحضّر والمخزون فقط — الخدمات وعند الطلب
  // لا عداد كمية لها فلا تُقفل بإعدادات العداد.
  /// v16.15 العروض النشطة الآن — الخريطة: productId → سعر العرض (أصغر وحدات)
  /// قاعدة السعر قبل/بعد الخصم: سعر العرض الصريح، وإلا خصم النسبة من السعر الأساسي
  /// v16.20: حد الكمية — نفاد الكمية يوقف العرض (يعود السعر الأساسي تلقائياً)
  Future<Map<int, int>> _activeOfferPrices(Transaction txn, List<int> productIds) async {
    final nowIso = DateTime.now().toIso8601String();
    final out = <int, int>{};
    if (productIds.isEmpty) return out;
    final rows = await txn.query(
      'merchant_offers',
      where: 'active = 1 AND productId IN (${productIds.map((_) => '?').join(',')}) AND startsAt <= ? AND expiresAt >= ? AND (quantityLimit IS NULL OR soldCount < quantityLimit)',
      whereArgs: [...productIds, nowIso, nowIso],
    );
    for (final r in rows) {
      final pid = r['productId'] as int?;
      if (pid == null || out.containsKey(pid)) continue;
      final explicit = r['offerPrice'] as int?;
      if (explicit != null && explicit > 0) {
        out[pid] = explicit;
      } else {
        final pct = (r['discountPercent'] as int?) ?? 0;
        if (pct <= 0) continue;
        final pRow = await txn.query('products', where: 'id = ?', whereArgs: [pid], limit: 1);
        final base = (pRow.isNotEmpty ? (pRow.first['price'] as int?) : null) ?? 0;
        if (base <= 0) continue;
        out[pid] = base - (base * pct ~/ 100);
      }
    }
    return out;
  }

  bool _tracksStock(Map<String, Object?> p) {
    final st = (p['stockType'] ?? 'STOCK') as String;
    return st == 'PREPARED' || st == 'STOCK';
  }

  /// المرحلة ج: مخزون المنتج كرقم حقيقي — قد يصبح كسرياً بعد خصم وزن/وحدة متعددة
  /// (مثال: 0.5 كجم من مخزون 10) فلا يجوز تحويله بـas int.
  double _stockNum(Map<String, Object?> p) => ((p['stock'] as num?) ?? 0).toDouble();

  /// v16.20 — فحص كود الخصم بقواعده الكاملة (مرآة الخادم resolveCouponForOrder):
  /// ربط المتجر الصارم + الصلاحية + الحد الكلي + حد الزبون + الكود الشخصي + الحد الأدنى.
  /// يعيد {ok, discount, coupon} أو {ok:false, error}.
  Future<Map<String, Object?>> resolveCoupon(DatabaseExecutor txn, {
    required String code,
    required int storeId,
    required int userId,
    required int subtotal,
  }) async {
    final clean = code.trim().toUpperCase();
    if (clean.isEmpty) return {'ok': false, 'error': 'أدخل كود الخصم'};
    final cRows = await txn.query('coupons', where: 'code = ? AND active = 1', whereArgs: [clean]);
    if (cRows.isEmpty) return {'ok': false, 'error': 'كود الخصم غير موجود'};
    final c = Coupon.fromMap(cRows.first);
    // v16.21 (إصلاح CI): storeId=null يعني كود منصة عام (قسائم البذرة القديمة
    // كـ A2Z10/WELCOME20) يُقبل في كل المتاجر — كان الرفض الصارم للقيمة null
    // يُبطل كل الأكواد التاريخية في القواعد الموجودة أصلاً عند العملاء ويفشل
    // إتمام الطلبات التي كانت تعمل قبل الترقية. القيد الصارم يبقى للكود المرتبط
    // بمتجر (storeId محدد) — مطابق لسلوك الخادم حيث storeId إلزامي في كل كود.
    if (c.storeId != null && c.storeId != storeId) {
      return {'ok': false, 'error': 'هذا الكود غير صالح لهذا المتجر'};
    }
    if (c.isExpired) return {'ok': false, 'error': 'انتهت صلاحية هذا الكود'};
    if (c.boundUserId != null && c.boundUserId != userId) {
      return {'ok': false, 'error': 'هذا الكود شخصي لزبون آخر'};
    }
    if (c.maxUses > 0 && c.usedCount >= c.maxUses) {
      return {'ok': false, 'error': 'استُنفد هذا الكود بالكامل'};
    }
    if (c.perUserLimit > 0) {
      final reds = await txn.rawQuery(
          'SELECT COUNT(*) AS n FROM coupon_redemptions WHERE couponId = ? AND userId = ?', [c.id, userId]);
      final count = ((reds.first['n'] as int?) ?? 0);
      if (count >= c.perUserLimit) return {'ok': false, 'error': 'استنفدت استخداماتك لهذا الكود'};
    }
    if (subtotal < c.minOrder) {
      return {'ok': false, 'error': 'الحد الأدنى لاستخدام الكود ${Money.fmt(c.minOrder, withSymbol: true)}'};
    }
    int discount = c.discountAmount > 0 ? c.discountAmount : (subtotal * c.discountPercent ~/ 100);
    if (discount > c.maxDiscount) discount = c.maxDiscount;
    if (discount > subtotal) discount = subtotal;
    return {'ok': true, 'discount': discount, 'coupon': c};
  }

  Future<int> addToCart(
    int userId,
    int productId,
    int qty, {
    String note = '',
    int variantId = 0,
    String deliveryMode = 'MERCHANT_DELIVERY',
    int? unitPrice,
    double? stockUnits,
    String optionsJson = '',
  }) async {
    final d = await db;
    return d.transaction((txn) async {
      // v16.19 (تدقيق): كمية غير موجبة لا تُقبل — كانت تُدرج كما هي عند أول
      // إضافة (سطر بكمية سالبة = إجمالي سالب)
      if (qty <= 0) throw OpFail('الكمية غير صالحة');
      final p = await txn.query('products', where: 'id = ?', whereArgs: [productId]);
      if (p.isEmpty) throw OpFail('المنتج غير موجود');
      final product = p.first;
      if ((product['active'] as int?) != 1) throw OpFail('المنتج غير متاح');
      final productStoreId = product['storeId'] as int;
      final stRows = await txn.query('stores', where: 'id = ?', whereArgs: [productStoreId]);
      if (stRows.isNotEmpty && deliveryMode == 'MERCHANT_DELIVERY' && (stRows.first['supportsMerchantDelivery'] as int? ?? 1) == 0) {
        throw OpFail('MERCHANT_UNSUPPORTED:هذا المتجر لا يدعم توصيل التاجر المباشر — اختر توصيل المنصة');
      }
      if (deliveryMode != 'PLATFORM_DELIVERY') {
        final existingRows = await txn.rawQuery('''
          SELECT DISTINCT p.storeId FROM cart_items c
          JOIN products p ON p.id = c.productId
          WHERE c.userId = ?''', [userId]);
        final otherStores = existingRows.map((r) => r['storeId'] as int).where((sid) => sid != productStoreId).toList();
        if (otherStores.isNotEmpty) {
          if (deliveryMode == 'SELF_SHOPPING') {
            throw OpFail('SELF_SHOPPING_LOCK:التسوق الذاتي متاح لمتجر واحد فقط في الجلسة — أتمم سلتك الحالية أو أفرغها أولاً');
          }
          throw OpFail('MERCHANT_DELIVERY_LOCK:توصيل التاجر يدعم التسوق من متجر واحد فقط — يمكنك التحويل إلى مكاتب توصيل المنصة للتسوق من عدة متاجر برسوم التوصيل');
        }
      }
      // المرحلة ج: تسعير السطر الاختياري من طرق البيع الست — سعر الوحدة الفعلي
      // بالفلس، كمية المخزون الفعلية (وزن/عامل وحدة كالدرزن)، وخيارات السطر JSON.
      final optJson = optionsJson.trim();
      final linePrice = unitPrice != null && unitPrice >= 0 ? unitPrice : null;
      final stockUse = stockUnits != null && stockUnits > 0 ? stockUnits : null;
      // v16.14: تشكيلة محددة — فحص مخزون التشكيلة بدل مخزون المنتج الكلي
      Map<String, Object?>? variant;
      if (variantId > 0) {
        final v = await txn.query('product_variants', where: 'id = ? AND productId = ? AND active = 1', whereArgs: [variantId, productId]);
        if (v.isEmpty) throw OpFail('التشكيلة غير متاحة');
        variant = v.first;
        // v16.24 (طلب العميل): رسائل بلا أرقام مخزون — الزبون لا يعرف الكميات
        if ((variant['stockSteps'] as int?)! < 1) throw OpFail('هذه التشكيلة غير متوفرة حالياً — اختر تشكيلة أخرى');
      } else if (_tracksStock(product) && stockUse != null) {
        if (stockUse > _stockNum(product)) throw OpFail('الكمية المطلوبة أكبر من المتاح حالياً — خفّف الكمية');
      } else if (_tracksStock(product) && _stockNum(product) < 1) {
        throw OpFail('هذا المنتج غير متوفر حالياً — جرّب لاحقاً');
      }
      final ex = await txn.query('cart_items',
          where: 'userId = ? AND productId = ? AND variantId = ? AND optionsJson = ?',
          whereArgs: [userId, productId, variantId, optJson]);
      if (ex.isNotEmpty) {
        final oldQty = (ex.first['qty'] as int?) ?? 0;
        final newQty = oldQty + qty;
        if (variant != null && (variant['stockSteps'] as int?)! < newQty) throw OpFail('الكمية المطلوبة أكبر من المتاح لهذه التشكيلة — خفّفها');
        final oldStock = (ex.first['stockUnits'] as num?)?.toDouble();
        final newStock = stockUse != null ? (oldStock ?? oldQty.toDouble()) + stockUse : oldStock;
        if (variant == null && _tracksStock(product)) {
          final need = newStock ?? newQty.toDouble();
          if (need > _stockNum(product)) throw OpFail('الكمية المطلوبة أكبر من المتاح حالياً — خفّف الكمية');
        }
        // الملاحظة الجديدة تُكتب فقط إن قُدمت — وإلا تبقى الملاحظة السابقة
        await txn.update(
            'cart_items',
            {
              'qty': newQty,
              if (note.isNotEmpty) 'note': note.trim(),
              if (linePrice != null) 'unitPrice': linePrice,
              if (newStock != null) 'stockUnits': newStock,
              if (optJson.isNotEmpty) 'optionsJson': optJson,
            },
            where: 'id = ?',
            whereArgs: [ex.first['id']]);
        return newQty;
      }
      // v16.19 (تدقيق): حدّ المخزون كان يُفحص عند الزيادة على سطر موجود فقط،
      // فكانت أول إضافة تقبل أي كمية وتُكتشف المشكلة عند الدفع فقط
      if (variant == null && _tracksStock(product)) {
        final need = stockUse ?? qty.toDouble();
        if (need > _stockNum(product)) throw OpFail('الكمية المطلوبة أكبر من المتاح حالياً — خفّف الكمية');
      }
      await txn.insert('cart_items', {
        'userId': userId,
        'productId': productId,
        'qty': qty,
        'note': note.trim(),
        'variantId': variantId,
        if (linePrice != null) 'unitPrice': linePrice,
        if (stockUse != null) 'stockUnits': stockUse,
        'optionsJson': optJson,
      });
      return qty;
    });
  }

  Future<void> setCartQty(
    int userId,
    int productId,
    int qty, {
    String? note,
    int variantId = 0,
    int cartId = 0,
    String optionsJson = '',
  }) async {
    final d = await db;
    await d.transaction((txn) async {
      final optJson = optionsJson.trim();
      if (qty <= 0) {
        if (cartId > 0) {
          await txn.delete('cart_items', where: 'id = ? AND userId = ?', whereArgs: [cartId, userId]);
        } else if (optJson.isNotEmpty) {
          await txn.delete('cart_items',
              where: 'userId = ? AND productId = ? AND variantId = ? AND optionsJson = ?',
              whereArgs: [userId, productId, variantId, optJson]);
        } else {
          await txn.delete('cart_items', where: 'userId = ? AND productId = ? AND variantId = ?', whereArgs: [userId, productId, variantId]);
        }
      } else {
        final p = await txn.query('products', where: 'id = ?', whereArgs: [productId]);
        if (p.isEmpty) throw OpFail('المنتج غير موجود');
        // تعديل سطر محدد من السلة (بالـ cartId) — يحافظ على تسعير السطر وخياراته
        if (cartId > 0) {
          final rowQ = await txn.query('cart_items', where: 'id = ? AND userId = ?', whereArgs: [cartId, userId]);
          if (rowQ.isEmpty) throw OpFail('العنصر غير موجود في السلة');
          final row = rowQ.first;
          final oldQty = (row['qty'] as int?) ?? 1;
          final oldStock = (row['stockUnits'] as num?)?.toDouble();
          final newStock = oldStock != null && oldQty > 0 ? oldStock / oldQty * qty : null;
          final vid = (row['variantId'] as int?) ?? 0;
          if (vid > 0) {
            final v = await txn.query('product_variants', where: 'id = ? AND productId = ? AND active = 1', whereArgs: [vid, productId]);
            if (v.isNotEmpty && (v.first['stockSteps'] as int?)! < qty) {
              throw OpFail('الكمية المطلوبة أكبر من المتاح لهذه التشكيلة — خفّفها');
            }
          } else if (_tracksStock(p.first)) {
            final need = newStock ?? qty.toDouble();
            if (need > _stockNum(p.first)) throw OpFail('الكمية المطلوبة أكبر من المتاح حالياً — خفّف الكمية');
          }
          await txn.update(
              'cart_items',
              {
                'qty': qty,
                if (note != null) 'note': note.trim(),
                if (newStock != null) 'stockUnits': newStock,
              },
              where: 'id = ?',
              whereArgs: [cartId]);
          return;
        }
        if (variantId > 0) {
          final v = await txn.query('product_variants', where: 'id = ? AND productId = ? AND active = 1', whereArgs: [variantId, productId]);
          if (v.isEmpty) throw OpFail('التشكيلة غير متاحة');
          if ((v.first['stockSteps'] as int?)! < qty) throw OpFail('الكمية المطلوبة أكبر من المتاح لهذه التشكيلة — خفّفها');
        } else if (_tracksStock(p.first) && qty > _stockNum(p.first)) {
          throw OpFail('الكمية المطلوبة أكبر من المتاح حالياً — خفّف الكمية');
        }
        // v16.14: عملية «تعيين كمية» بمعنى upsert — إن كان الصف موجوداً
        // (نفس المنتج+التشكيلة) حُدّث، وإلا أُدرج (تشكيلة جديدة لنفس المنتج)
        final whereOpt = optJson.isNotEmpty ? ' AND optionsJson = ?' : '';
        final n = await txn.update(
            'cart_items',
            {'qty': qty, if (note != null) 'note': note.trim()},
            where: 'userId = ? AND productId = ? AND variantId = ?$whereOpt',
            whereArgs: [userId, productId, variantId, if (optJson.isNotEmpty) optJson]);
        if (n == 0) {
          await txn.insert('cart_items', {
            'userId': userId,
            'productId': productId,
            'qty': qty,
            'note': (note ?? '').trim(),
            'variantId': variantId,
            'optionsJson': optJson,
          });
        }
      }
    });
  }

  Future<void> clearCart(int userId) async {
    final d = await db;
    await d.delete('cart_items', where: 'userId = ?', whereArgs: [userId]);
  }

  Future<List<Map<String, Object?>>> cartDetailed(int userId) async {
    final d = await db;
    final rows = await d.rawQuery('''
      SELECT c.id AS cartId, c.qty, c.note, c.variantId, c.unitPrice AS lineUnitPrice, c.stockUnits AS lineStockUnits, c.optionsJson AS lineOptionsJson,
             p.id AS productId, p.name, p.price, p.emoji, p.stock, p.unit, p.unitStep, p.image AS productImage, p.imagesJson AS productImagesJson, s.name AS storeName, s.id AS storeId, s.emoji AS storeEmoji,
             pv.label AS variantLabel, pv.image AS variantImage,
             mo.offerPrice AS offerPrice, mo.discountPercent AS offerDiscount, mo.title AS offerTitle, mo.badgeText AS offerBadge, mo.expiresAt AS offerEndsAt
      FROM cart_items c JOIN products p ON p.id = c.productId JOIN stores s ON s.id = p.storeId
      LEFT JOIN product_variants pv ON pv.id = c.variantId
      LEFT JOIN merchant_offers mo ON mo.productId = p.id AND mo.active = 1 AND mo.startsAt <= ? AND mo.expiresAt >= ?
      WHERE c.userId = ? ORDER BY c.id''', [DateTime.now().toIso8601String(), DateTime.now().toIso8601String(), userId]);
    // v16.15: السعر الفعلي بعد العرض — عرضه للمتسوق في السلة نفسها
    // المرحلة ج: سعر السطر المثبت من خيارات طريقة البيع يتقدم على سعر العرض
    return [
      for (final r in rows)
        {
          ...r,
          'unitPrice': r['lineUnitPrice'],
          'stockUnits': r['lineStockUnits'],
          'optionsJson': (r['lineOptionsJson'] ?? '') as String,
          'effPrice': (r['lineUnitPrice'] as int?) ?? offerEffectivePrice(r),
        }
    ];
  }

  /// v16.16 نص أقل كمية للطلب بوحدة البيع — من صف استعلام السلة (unit/unitStep/minOrderSteps)
  static String minOrderUnitsText(Map<String, Object?> it) {
    final steps = (it['minOrderSteps'] as int?) ?? 0;
    final step = ((it['unitStep'] ?? 1) as num).toDouble();
    final unit = (it['unit'] ?? 'وحدة') as String;
    final eff = step <= 0 ? 1.0 : step;
    final u = steps * eff;
    final txt = u == u.roundToDouble() ? u.round().toString() : u.toString();
    return '$txt $unit';
  }

  /// v16.15 السعر الفعلي لصف سلة بعد العرض — سعر العرض يجب أن يكون أقل من الأساس
  static int? offerEffectivePrice(Map<String, Object?> row) {    final base = (row['price'] as int?) ?? 0;
    if (base <= 0) return null;
    final explicit = row['offerPrice'] as int?;
    final pct = (row['offerDiscount'] as int?) ?? 0;
    int offerPrice;
    if (explicit != null && explicit > 0) {
      offerPrice = explicit;
    } else if (pct > 0) {
      offerPrice = base - (base * pct ~/ 100);
    } else {
      return null;
    }
    if (offerPrice <= 0 || offerPrice >= base) return null;
    return offerPrice;
  }

  // ==================== معاينة الشراء المزدوج (مطابقة Next.js) ====================
  Future<Map<String, dynamic>> previewCheckout({
    required int userId,
    required int? pocketId,
    required String paymentMethod,
    String? couponCode,
    // v16.19 (تدقيق): نوع الطلب — التوصيل وحده تُحسب عليه الأجرة
    String orderType = 'DELIVERY',
    String deliveryMode = 'MERCHANT_DELIVERY',
    int? deliveryOfficeId,
    // v16.31: منطقة توصيل المتجر — الرسوم من المنطقة لا الإعداد العام
    int? deliveryZoneId,
  }) async {
    final isDelivery = orderType == 'DELIVERY';
    final d = await db;
    return d.transaction((txn) async {
      final items = await txn.rawQuery('''
        SELECT c.qty, c.variantId, c.unitPrice AS lineUnitPrice, c.stockUnits AS lineStockUnits, c.optionsJson AS lineOptionsJson, p.id AS productId, p.remoteId AS remoteProductId, s.remoteId AS remoteStoreId, p.name, p.price, p.wholesalePrice, p.wholesaleMinQty, p.bulkPrice, p.bulkMinQty, p.stock, p.unit, p.unitStep, p.minOrderSteps, s.id AS storeId, s.ownerId, s.name AS storeName, s.minFreeDelivery
        FROM cart_items c JOIN products p ON p.id = c.productId JOIN stores s ON s.id = p.storeId
        WHERE c.userId = ?''', [userId]);
      if (items.isEmpty) return {'ok': false, 'message': 'السلة فارغة'};
      if (items.any((it) => (it['remoteProductId'] ?? '').toString().isNotEmpty ||
          (it['remoteStoreId'] ?? '').toString().isNotEmpty)) {
        return {'ok': false, 'message': 'تتطلب هذه السلة إتمام الطلب على الخادم.'};
      }

      // v16.15: العروض النشطة في المعاينة — نفس ما سيدفع فعلاً
      final offerPrices = await _activeOfferPrices(txn, items.map((it) => it['productId'] as int).toSet().toList());

      // v16.14: تسعير التشكيلات في المعاينة — سعر صريح أو الأساس + الفرق
      final variantIdsInCart = items.map((it) => (it['variantId'] as int?) ?? 0).where((v) => v > 0).toSet();
      final variantById = <int, Map<String, Object?>>{};
      for (final vid in variantIdsInCart) {
        final v = await txn.query('product_variants', where: 'id = ?', whereArgs: [vid]);
        if (v.isNotEmpty) variantById[vid] = v.first;
      }

      int total = 0;
      for (final it in items) {
        final pId = it['productId'] as int;
        final qty = (it['qty'] as int?) ?? 1;
        final retail = (it['price'] as int?) ?? 0;
        final vid = (it['variantId'] as int?) ?? 0;

        // v16.16: أقل كمية للطلب — قيد اختياري من التاجر (0 = بلا قيد، المنتجات القديمة بلا تأثير)
        final minStepsPreview = (it['minOrderSteps'] as int?) ?? 0;
        if (vid == 0 && minStepsPreview > 0 && qty < minStepsPreview) {
          return {'ok': false, 'message': '«${it['name']}» — أقل كمية للطلب: ${minOrderUnitsText(it)}'};
        }

        int unitPrice;
        final linePrice = it['lineUnitPrice'] as int?;
        if (linePrice != null) {
          // المرحلة ج: سعر السطر المثبت من خيارات طريقة البيع (وجبة+إضافات،
          // وزن بالجرام، مبلغ+طباخة، وحدة مستقلة) يتقدم على كل التسعير التلقائي
          unitPrice = linePrice;
        } else if (vid > 0 && variantById.containsKey(vid)) {
          final v = variantById[vid]!;
          final explicit = v['price'] as int?;
          final delta = (v['priceDelta'] as int?) ?? 0;
          unitPrice = explicit ?? (retail + delta);
        } else {
          final wholesale = (it['wholesalePrice'] as int?) ?? 0;
          final wholesaleMin = (it['wholesaleMinQty'] as int?) ?? 0;
          final bulk = (it['bulkPrice'] as int?) ?? 0;
          final bulkMin = (it['bulkMinQty'] as int?) ?? 0;
          unitPrice = retail;
          if (bulk > 0 && bulkMin > 0 && qty >= bulkMin) {
            unitPrice = bulk;
          } else if (wholesale > 0 && wholesaleMin > 0 && qty >= wholesaleMin) {
            unitPrice = wholesale;
          } else if (offerPrices.containsKey(pId)) {
            unitPrice = offerPrices[pId]!; // v16.15 عرض نشط على المنتج
          }
        }
        total += unitPrice * qty;
      }

      int discount = 0;
      String? couponError;
      // v16.20 — فحص الكود بقواعده الكاملة (مرآة الخادم): الخطأ يُعاد في
      // couponError ولا يُطبق الخصم — نفس ما يفعله الخادم في المعاينة
      if (couponCode != null && couponCode.trim().isNotEmpty) {
        final storeId = items.first['storeId'] as int;
        final res = await resolveCoupon(txn, code: couponCode, storeId: storeId, userId: userId, subtotal: total);
        if ((res['ok'] as bool) == true) {
          discount = res['discount'] as int;
        } else {
          couponError = res['error'] as String?;
        }
      }
      final finalTotal = total - discount;
      final storeIdsCount = items.map((it) => it['storeId'] as int).toSet().length;
      final minFree = (items.first['minFreeDelivery'] as int?) ?? 0;
      final s = await eng.settings(txn);
      final baseFee = int.tryParse(s[SettingsKeys.deliveryFee] ?? '') ?? 100000;
      int deliveryFee;
      int deliveryEta = 0; // v16.31: الوقت التقريبي للتوصيل (منطقة) — 0 = غير محدد
      if (deliveryMode == 'SELF_SHOPPING' || !isDelivery) {
        deliveryFee = 0;
      } else if (deliveryMode == 'PLATFORM_DELIVERY' && deliveryOfficeId != null) {
        final offRows = await txn.query('delivery_offices', where: 'id = ? AND isActive = 1', whereArgs: [deliveryOfficeId]);
        deliveryFee = offRows.isNotEmpty ? ((offRows.first['fee'] as int?) ?? baseFee) : baseFee;
      } else if (deliveryZoneId != null) {
        // v16.31: توصيل التاجر عبر منطقه المحددة — الرسوم من المنطقة،
        // وتصبح مجانية إذا بلغ الطلب حد المنطقة المجاني (minFree)
        final zRows = await txn.query('delivery_zones',
            where: 'id = ? AND storeId = ? AND isActive = 1', whereArgs: [deliveryZoneId, items.first['storeId'] as int]);
        if (zRows.isEmpty) throw OpFail('منطقة التوصيل غير متاحة لهذا المتجر');
        final zoneFee = (zRows.first['fee'] as int?) ?? 0;
        final zoneMinFree = (zRows.first['minFree'] as int?) ?? 0;
        deliveryEta = (zRows.first['etaMinutes'] as int?) ?? 0;
        deliveryFee = (zoneMinFree > 0 && finalTotal >= zoneMinFree) ? 0 : zoneFee;
      } else {
        deliveryFee = (minFree > 0 && finalTotal >= minFree && storeIdsCount <= 1) ? 0 : baseFee;
      }
      final grandYer = finalTotal + deliveryFee;

      Pocket pocket;
      if (pocketId != null) {
        final pRows = await txn.query('pockets', where: 'id = ? AND userId = ?', whereArgs: [pocketId, userId]);
        pocket = pRows.isNotEmpty ? Pocket.fromMap(pRows.first) : await eng.mainPocket(txn, userId);
      } else {
        pocket = await eng.mainPocket(txn, userId);
      }

      final pocketCur = pocket.currency ?? 'YER';
      int debitAmount = grandYer + customerDeliveryPlatformFee(finalTotal, isDelivery: isDelivery);
      double rate = 1.0;
      if (pocketCur != 'YER') {
        final fx = double.tryParse(s['fx_$pocketCur'] ?? '') ?? (pocketCur == 'SAR' ? 665.0 : 2500.0);
        rate = fx / 100.0;
        debitAmount = ((grandYer / fx) * 100).round();
      }

      final lines = [
        {'acct': '2101 أمانات عملاء (جيب $pocketCur)', 'type': 'DEBIT', 'amount': debitAmount, 'cur': pocketCur},
        {'acct': '2105 أمانات تجار ولوجستيات (حجز ضمان)', 'type': 'CREDIT', 'amount': debitAmount, 'cur': pocketCur},
      ];

      final commission = calculateTieredPlatformCommission(finalTotal);
      // v16.51: رسوم المنصة على العميل — 0.5% لطلبات التوصيل فقط
      final customerFee = customerDeliveryPlatformFee(finalTotal, isDelivery: isDelivery);

      return {
        'ok': true,
        'itemsTotal': total,
        'subtotal': finalTotal,
        'discount': discount,
        'couponError': couponError,
        'deliveryFee': deliveryFee,
        'commission': commission,
        'customerPlatformFee': customerFee,
        'grandYer': grandYer + customerFee,
        'debitAmount': debitAmount,
        'pocketCurrency': pocketCur,
        'exchangeRate': rate,
        'pocketBalance': pocket.balance,
        'balanceAfter': pocket.balance - debitAmount,
        'freeDeliveryApplied': deliveryFee == 0,
        'storesCount': storeIdsCount,
        'deliveryMode': deliveryMode,
        'deliveryEtaMinutes': deliveryEta, // v16.31: الوقت التقريبي للتوصيل (منطقة) — 0 = غير محدد
        'deliveryZoneId': deliveryZoneId,
        'lines': lines,
      };
    });
  }

  // ==================== إتمام الشراء ====================
  Future<OpResult> checkout({
    required int userId,
    required String address,
    // WALLET / CASH / OTHER / EWALLET / BANK / GIFT / VOUCHER
    required String paymentMethod,
    String? payerName,
    int? pocketId,
    double? deliveryLat,
    double? deliveryLng,
    String? note,
    String? couponCode,
    String? idemKey,
    DateTime? at,
    // الدفع المباشر من المحفظة/البنك (بدون تغذية) — نية + رمز التأكيد
    int? directPayId,
    String? directPayCode,
    // إهداء سلة مشتريات — الدفع من رصيد السلة المحجوز
    int? giftBasketId,
    // الدفع بقسيمة — الباقي من الجيب
    String? voucherCode,
    // v16.19 (تدقيق): نوع الطلب — DELIVERY (توصيل) / TAKEAWAY (استلام سفري)
    // / DINE_IN (حجز محلي). الأجرة وعنوان التوصيل للتوصيل وحده؛ سابقاً كان
    // محرك الطلب يحسب أجرة التوصيل على طلبات الاستلام من المتجر بينما الشاشة
    // تعرض إجمالياً بلا أجرة، فيُخصم من الجيب أكثر مما رأى الزبون.
    String orderType = 'DELIVERY',
    String deliveryMode = 'MERCHANT_DELIVERY',
    int? deliveryOfficeId,
    // v16.31 (طلب العميل): منطقة توصيل المتجر — الرسوم وحد الطلب المجاني
    // والوقت التقريبي تُقرأ من delivery_zones وليس من إعداد المنصة العام
    int? deliveryZoneId,
  }) async {
    const knownTypes = {'DELIVERY', 'TAKEAWAY', 'DINE_IN'};
    if (!knownTypes.contains(orderType)) return OpResult(false, 'نوع الاستلام غير صالح');
    final isDelivery = orderType == 'DELIVERY' && deliveryMode != 'SELF_SHOPPING';
    if (deliveryLat != null && (!deliveryLat.isFinite || deliveryLat < -90 || deliveryLat > 90)) {
      return OpResult(false, 'خط عرض موقع التسليم غير صالح');
    }
    if (deliveryLng != null && (!deliveryLng.isFinite || deliveryLng < -180 || deliveryLng > 180)) {
      return OpResult(false, 'خط طول موقع التسليم غير صالح');
    }
    if ((deliveryLat == null) != (deliveryLng == null)) {
      return OpResult(false, 'أرسل خط العرض وخط الطول معاً أو اتركهما فارغين');
    }
    if (isDelivery && address.trim().length < 5) return OpResult(false, 'اكتب عنوان التوصيل بشكل واضح');
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final cached = await eng.idemCheck(txn, idemKey);
        if (cached != null) return cached;
        final customer = await eng.userById(txn, userId);
        if (!customer.isActive) throw OpFail('حسابك غير نشط');

        final items = await txn.rawQuery('''
          SELECT c.id AS cartId, c.qty, c.note, c.variantId, c.unitPrice AS lineUnitPrice, c.stockUnits AS lineStockUnits, c.optionsJson AS lineOptionsJson, p.id AS productId, p.remoteId AS remoteProductId, p.name, p.price, p.wholesalePrice, p.wholesaleMinQty, p.bulkPrice, p.bulkMinQty, p.stock, p.stockType, p.unit, p.unitStep, p.minOrderSteps, s.id AS storeId, s.ownerId, s.name AS storeName, s.isOpen, s.minFreeDelivery, s.lat AS storeLat, s.lng AS storeLng, s.deliveryRadiusKm, s.remoteId AS remoteStoreId, s.supportsMerchantDelivery, s.supportsPlatformDelivery
          FROM cart_items c JOIN products p ON p.id = c.productId JOIN stores s ON s.id = p.storeId
          WHERE c.userId = ?''', [userId]);
        if (items.isEmpty) throw OpFail('السلة فارغة');

        if (items.any((item) => (item['remoteProductId'] ?? '').toString().isNotEmpty || (item['remoteStoreId'] ?? '').toString().isNotEmpty)) {
          throw OpFail('منتجات الخادم تحتاج إتمام الطلب عبر الخادم. لم يتم خصم أي مبلغ.');
        }
        final storeGroups = <int, List<Map<String, Object?>>>{};
        for (final it in items) {
          final sid = it['storeId'] as int;
          if ((it['isOpen'] as int? ?? 0) != 1) throw OpFail('المتجر «${it['storeName']}» مغلق حالياً — لا يستقبل طلبات');
          (storeGroups[sid] ??= []).add(it);
        }
        if (!['PLATFORM_DELIVERY', 'MERCHANT_DELIVERY', 'SELF_SHOPPING'].contains(deliveryMode)) {
          throw OpFail('طريقة التوصيل غير معروفة — حدّث التطبيق واختر طريقة صحيحة');
        }
        if (storeGroups.length > 1 && deliveryMode != 'PLATFORM_DELIVERY') {
          throw OpFail('السلة تحتوي على منتجات من أكثر من متجر — اختر توصيل المنصة أو أفرغ المنتجات الإضافية');
        }
        for (final group in storeGroups.values) {
          final storeRow = group.first;
          if (deliveryMode == 'MERCHANT_DELIVERY' && (storeRow['supportsMerchantDelivery'] as int? ?? 1) != 1) {
            throw OpFail('المتجر «${storeRow['storeName']}» لا يدعم توصيل التاجر المباشر — اختر توصيل المنصة');
          }
          if (deliveryMode == 'PLATFORM_DELIVERY' && (storeRow['supportsPlatformDelivery'] as int? ?? 1) != 1) {
            throw OpFail('المتجر «${storeRow['storeName']}» لا يدعم توصيل المنصة حالياً');
          }
        }
        if (isDelivery && deliveryMode == 'MERCHANT_DELIVERY' && storeGroups.length == 1) {
          final storeRow = storeGroups.values.first.first;
          final radiusKm = ((storeRow['deliveryRadiusKm'] as num?) ?? 0).toDouble();
          final storeLat = (storeRow['storeLat'] as num?)?.toDouble();
          final storeLng = (storeRow['storeLng'] as num?)?.toDouble();
          // Legacy local stores with no geofence retain their local zones.
          // A configured radius or a server-backed store must pass GPS checks.
          final requiresGeo = radiusKm != 0 || storeLat != null || storeLng != null ||
              (storeRow['remoteStoreId'] ?? '').toString().isNotEmpty;
          if (requiresGeo) {
            if (!radiusKm.isFinite || radiusKm <= 0 || radiusKm > 200) {
              throw OpFail('لم يضبط المتجر نطاق التوصيل بعد؛ اختر توصيل المنصة أو تواصل مع المتجر');
            }
            if (storeLat == null || storeLng == null) {
              throw OpFail('لم يسجل المتجر موقعه الجغرافي؛ لا يمكن تأكيد نطاق التوصيل حالياً');
            }
            if (deliveryLat == null || deliveryLng == null) {
              throw OpFail('حدد موقع التسليم عبر GPS للتحقق من وقوعه داخل نطاق المتجر');
            }
            final distance = _distanceKm(storeLat, storeLng, deliveryLat, deliveryLng);
            if (distance > radiusKm) {
              throw OpFail('عنوانك خارج نطاق توصيل المتجر البالغ ${radiusKm.toStringAsFixed(1)} كم (المسافة ${distance.toStringAsFixed(1)} كم)');
            }
          }
        }
        final s = await eng.settings(txn);
        final baseFee = int.tryParse(s[SettingsKeys.deliveryFee] ?? '') ?? 100000;
        int officeFee = baseFee;
        if (deliveryMode == 'PLATFORM_DELIVERY' && deliveryOfficeId != null) {
          final offRows = await txn.query('delivery_offices', where: 'id = ? AND isActive = 1', whereArgs: [deliveryOfficeId]);
          if (offRows.isNotEmpty) {
            officeFee = (offRows.first['fee'] as int?) ?? baseFee;
          }
        }

        // ===== مسار متعدد المتاجر (توصيل المنصة عبر مكتب توصيل) =====
        if (storeGroups.length > 1) {
          if (paymentMethod != 'WALLET' && paymentMethod != 'CASH') {
            throw OpFail('الطلبات متعددة المتاجر تدعم الدفع من المحفظة أو نقداً عند الاستلام');
          }
          final allPids = items.map((it) => it['productId'] as int).toSet().toList();
          final offerPricesMulti = await _activeOfferPrices(txn, allPids);
          final variantIdsMulti = items.map((it) => (it['variantId'] as int?) ?? 0).where((v) => v > 0).toSet();
          final variantByIdMulti = <int, Map<String, Object?>>{};
          for (final vid in variantIdsMulti) {
            final v = await txn.query('product_variants', where: 'id = ?', whereArgs: [vid]);
            if (v.isNotEmpty) variantByIdMulti[vid] = v.first;
          }
          final createdOrders = <Order>[];
          int groupIdx = 0;
          int grandAllYer = 0;
          for (final entryGroup in storeGroups.entries) {
            final gStoreId = entryGroup.key;
            final gItems = entryGroup.value;
            final gMerchantId = gItems.first['ownerId'] as int;
            final gStoreName = gItems.first['storeName'] as String;
            int gTotal = 0;
            final gItemPrices = <int, int>{};
            for (final it in gItems) {
              final cartId = (it['cartId'] as int?) ?? 0;
              final pId = it['productId'] as int;
              final qty = (it['qty'] as int?) ?? 1;
              final retail = (it['price'] as int?) ?? 0;
              final vid = (it['variantId'] as int?) ?? 0;
              final minSteps = (it['minOrderSteps'] as int?) ?? 0;
              if (vid == 0 && minSteps > 0 && qty < minSteps) {
                throw OpFail('«${it['name']}» — أقل كمية للطلب: ${minOrderUnitsText(it)}');
              }
              int unitPrice;
              final mLinePrice = it['lineUnitPrice'] as int?;
              if (mLinePrice != null) {
                unitPrice = mLinePrice; // المرحلة ج: سعر السطر المثبت من خيارات طريقة البيع
              } else if (vid > 0 && variantByIdMulti.containsKey(vid)) {
                final v = variantByIdMulti[vid]!;
                unitPrice = (v['price'] as int?) ?? (retail + ((v['priceDelta'] as int?) ?? 0));
              } else {
                final wholesale = (it['wholesalePrice'] as int?) ?? 0;
                final wholesaleMin = (it['wholesaleMinQty'] as int?) ?? 0;
                final bulk = (it['bulkPrice'] as int?) ?? 0;
                final bulkMin = (it['bulkMinQty'] as int?) ?? 0;
                unitPrice = retail;
                if (bulk > 0 && bulkMin > 0 && qty >= bulkMin) {
                  unitPrice = bulk;
                } else if (wholesale > 0 && wholesaleMin > 0 && qty >= wholesaleMin) {
                  unitPrice = wholesale;
                } else if (offerPricesMulti.containsKey(pId)) {
                  unitPrice = offerPricesMulti[pId]!;
                }
              }
              gItemPrices[cartId] = unitPrice;
              gTotal += unitPrice * qty;
              final st = (it['stockType'] ?? 'STOCK') as String;
              if (st == 'PREPARED' || st == 'STOCK') {
                // المرحلة ج: خصم كمية المخزون الفعلية (وزن/وحدات متعددة)
                final mStockUse = (it['lineStockUnits'] as num?)?.toDouble() ?? qty.toDouble();
                if (vid > 0 && variantByIdMulti.containsKey(vid)) {
                  final n = await txn.rawUpdate('UPDATE product_variants SET stockSteps = stockSteps - ? WHERE id = ? AND stockSteps >= ? AND active = 1', [qty, vid, qty]);
                  if (n != 1) throw OpFail('نفدت التشكيلة «${variantByIdMulti[vid]!['label']}» أثناء المراجعة');
                }
                final n = await txn.rawUpdate('UPDATE products SET stock = stock - ? WHERE id = ? AND stock >= ? AND active = 1', [mStockUse, pId, mStockUse]);
                if (n != 1) throw OpFail('نفد مخزون «${it['name']}» أثناء المراجعة');
              }
            }
            final gFee = groupIdx == 0 ? (isDelivery ? officeFee : 0) : 0;
            final gComm = calculateTieredPlatformCommission(gTotal);
            final code = await Ledger.nextCode(txn, SettingsKeys.ordCounter, 'ORD');
            final deliveryPin = _newDeliveryPin();
            final orderId = await txn.insert('orders', {
              'code': code,
              'customerId': userId,
              'storeId': gStoreId,
              'merchantId': gMerchantId,
              'riderId': null,
              'total': gTotal,
              'deliveryFee': gFee,
              'commission': gComm,
              'paymentMethod': paymentMethod,
              'status': OrderStatus.pending,
              'stage': 'PENDING',
              'deliveryPin': deliveryPin,
              'deliveryLat': isDelivery ? deliveryLat : null,
              'deliveryLng': isDelivery ? deliveryLng : null,
              'orderType': orderType,
              'deliveryMode': deliveryMode,
              'deliveryOfficeId': deliveryOfficeId,
              'address': address.trim(),
              'note': '${(note ?? '').trim()} [رحلة متعددة المتاجر]'.trim(),
              'createdAt': (at ?? DateTime.now()).toIso8601String(),
              'updatedAt': (at ?? DateTime.now()).toIso8601String(),
            });
            for (final it in gItems) {
              final pId = it['productId'] as int;
              final cartId = (it['cartId'] as int?) ?? 0;
              final vid = (it['variantId'] as int?) ?? 0;
              final appliedPrice = gItemPrices[cartId] ?? (it['price'] as int? ?? 0);
              final vLabel = vid > 0 && variantByIdMulti.containsKey(vid) ? (variantByIdMulti[vid]!['label'] ?? '') as String : '';
              final lineName = vLabel.isNotEmpty ? '${it["name"]} ($vLabel)' : it['name'];
              await txn.insert('order_items', {'orderId': orderId, 'productId': pId, 'name': lineName, 'price': appliedPrice, 'qty': it['qty'], 'note': (it['note'] ?? '') as String, 'variantId': vid > 0 ? vid : null});
            }
            if (paymentMethod == 'WALLET') {
              final pocket = pocketId != null
                  ? ((await txn.query('pockets', where: 'id = ? AND userId = ?', whereArgs: [pocketId, userId])).isNotEmpty
                      ? Pocket.fromMap((await txn.query('pockets', where: 'id = ? AND userId = ?', whereArgs: [pocketId, userId])).first)
                      : await eng.mainPocket(txn, userId))
                  : await eng.mainPocket(txn, userId);
              final grandYer = gTotal + gFee;
              final pocketCur = pocket.currency ?? 'YER';
              int grandInPocketCur = grandYer;
              double exchangeRate = 1.0;
              if (pocketCur != 'YER') {
                final fx = double.tryParse(s['fx_$pocketCur'] ?? '') ?? (pocketCur == 'SAR' ? 665.0 : 2500.0);
                exchangeRate = fx / 100.0;
                grandInPocketCur = ((grandYer / fx) * 100).round();
              }
              if (pocket.balance < grandInPocketCur) {
                throw OpFail('رصيد جيب $pocketCur غير كافٍ للطلب المجمع');
              }
              await Ledger.movePocket(txn, pocket.id, -grandInPocketCur);
              final feeConverted = pocketCur != 'YER' ? (gFee / exchangeRate).round() : gFee;
              final totalInPocketCur = grandInPocketCur - feeConverted;
              await Ledger.entry(txn,
                  opType: Ops.purchase,
                  note: 'تسوق متعدد المتاجر ($gStoreName) — طلب $code',
                  currency: pocketCur,
                  amount: grandInPocketCur,
                  actorId: userId,
                  refType: 'ORDER',
                  refId: orderId,
                  at: at,
                  lines: [
                    (Acct.clientCash, 'DEBIT', grandInPocketCur),
                    (Acct.merchantEscrow, 'CREDIT', totalInPocketCur),
                    if (feeConverted > 0) (Acct.logisticsEscrow, 'CREDIT', feeConverted),
                  ]);
            }
            final cashbackBps = int.tryParse(s[SettingsKeys.cashbackBps] ?? '') ?? 100;
            await eng.earnPoints(txn, userId, gTotal * cashbackBps ~/ 10000, 'EARN_CASHBACK', 'كاش باك طلب $code', at: at);
            await Ledger.notify(txn, gMerchantId, 'طلب جديد 🛎️', 'طلب $code من ${customer.name} ضمن توصيل المنصة', type: 'order', at: at);
            final row = await txn.query('orders', where: 'id = ?', whereArgs: [orderId]);
            createdOrders.add(Order.fromMap(row.first));
            grandAllYer += gTotal + gFee;
            groupIdx++;
          }
          await txn.delete('cart_items', where: 'userId = ?', whereArgs: [userId]);
          await Ledger.notify(txn, userId, 'تم إتمام طلبك من ${createdOrders.length} متاجر 🧾',
              'الإجمالي ${Money.fmt(grandAllYer, withSymbol: true)} عبر مكاتب توصيل المنصة', type: 'order', at: at);
          final firstOrd = createdOrders.first;
          final res = OpResult(true, 'أُنشئت ${createdOrders.length} طلبات بنجاح عبر مكتب التوصيل', data: {
            'order': firstOrd,
            'orders': createdOrders,
            'orderId': firstOrd.id,
            'code': firstOrd.code,
            'total': grandAllYer,
            'deliveryFee': officeFee,
          });
          await eng.idemPut(txn, idemKey, Ops.purchase, userId, res.message);
          return res;
        }

        // مسار المتجر الواحد (كل طرق الدفع)
        final storeId = items.first['storeId'] as int;
        final merchantId = items.first['ownerId'] as int;
        final storeName = items.first['storeName'] as String;

        // v16.15: العروض النشطة الآن — السعر قبل/بعد الخصم يُطبق في الطلب نفسه
        final offerPrices = await _activeOfferPrices(txn, items.map((it) => it['productId'] as int).toSet().toList());

        // v16.14: تسميات وبيانات التشكيلات الموجودة في السلة
        final variantIdsInCart = items.map((it) => (it['variantId'] as int?) ?? 0).where((v) => v > 0).toSet();
        final variantById = <int, Map<String, Object?>>{};
        for (final vid in variantIdsInCart) {
          final v = await txn.query('product_variants', where: 'id = ?', whereArgs: [vid]);
          if (v.isNotEmpty) variantById[vid] = v.first;
        }

        int total = 0;
        final itemPrices = <int, int>{}; // المفتاح: cartId (الصف) وليس productId — التشكيلات تتعدد لنفس المنتج
        for (final it in items) {
          final cartId = (it['cartId'] as int?) ?? 0;
          final pId = it['productId'] as int;
          final qty = (it['qty'] as int?) ?? 1;
          final retail = (it['price'] as int?) ?? 0;
          final vid = (it['variantId'] as int?) ?? 0;

          // v16.16: أقل كمية للطلب — نفس فحص المعاينة عند الإتمام الفعلي
          final minStepsCommit = (it['minOrderSteps'] as int?) ?? 0;
          if (vid == 0 && minStepsCommit > 0 && qty < minStepsCommit) {
            throw OpFail('«${it['name']}» — أقل كمية للطلب: ${minOrderUnitsText(it)}');
          }

          int unitPrice;
          final linePrice = it['lineUnitPrice'] as int?;
          if (linePrice != null) {
            // المرحلة ج: سعر السطر المثبت من خيارات طريقة البيع (وجبة+إضافات،
            // وزن بالجرام، مبلغ+طباخة، وحدة مستقلة) يتقدم على كل التسعير التلقائي
            unitPrice = linePrice;
          } else if (vid > 0 && variantById.containsKey(vid)) {
            // v16.14: التشكيلة تحدد سعرها — سعر صريح أو الأساس + الفرق (بدون تدرجات الجملة)
            final v = variantById[vid]!;
            final explicit = v['price'] as int?;
            final delta = (v['priceDelta'] as int?) ?? 0;
            unitPrice = explicit ?? (retail + delta);
          } else {
            final wholesale = (it['wholesalePrice'] as int?) ?? 0;
            final wholesaleMin = (it['wholesaleMinQty'] as int?) ?? 0;
            final bulk = (it['bulkPrice'] as int?) ?? 0;
            final bulkMin = (it['bulkMinQty'] as int?) ?? 0;
            unitPrice = retail;
            if (bulk > 0 && bulkMin > 0 && qty >= bulkMin) {
              unitPrice = bulk;
            } else if (wholesale > 0 && wholesaleMin > 0 && qty >= wholesaleMin) {
              unitPrice = wholesale;
            } else if (offerPrices.containsKey(pId)) {
              unitPrice = offerPrices[pId]!; // v16.15 عرض نشط على المنتج
            }
          }
          itemPrices[cartId] = unitPrice;
          total += unitPrice * qty;
        }

        int discount = 0;
        Coupon? appliedCoupon;
        // v16.20 — الكود بقواعده الكاملة (مرآة الخادم): ربط المتجر الصارم +
        // الصلاحية + الحدود + الكود الشخصي — الباطل يُرفض ولا يُخصم بصمت
        if (couponCode != null && couponCode.trim().isNotEmpty) {
          final res = await resolveCoupon(txn, code: couponCode, storeId: storeId, userId: userId, subtotal: total);
          if ((res['ok'] as bool) == true) {
            discount = res['discount'] as int;
            appliedCoupon = res['coupon'] as Coupon;
          } else {
            throw OpFail(res['error'] as String? ?? 'كود الخصم غير صالح');
          }
        }
        final finalTotal = total - discount;

        final minFree = (items.first['minFreeDelivery'] as int?) ?? 0;
        int deliveryFee;
        int deliveryEta = 0; // v16.31: الوقت التقريبي للتوصيل (منطقة)
        if (deliveryMode == 'SELF_SHOPPING' || !isDelivery) {
          deliveryFee = 0;
        } else if (deliveryMode == 'PLATFORM_DELIVERY' && deliveryOfficeId != null) {
          deliveryFee = officeFee;
        } else if (deliveryZoneId != null) {
          // v16.31: توصيل التاجر عبر منطقه المحددة — رسوم المنطقة وحدّها المجاني
          final zRows = await txn.query('delivery_zones',
              where: 'id = ? AND storeId = ? AND isActive = 1', whereArgs: [deliveryZoneId, items.first['storeId'] as int]);
          if (zRows.isEmpty) throw OpFail('منطقة التوصيل غير متاحة لهذا المتجر');
          final zoneFee = (zRows.first['fee'] as int?) ?? 0;
          final zoneMinFree = (zRows.first['minFree'] as int?) ?? 0;
          deliveryEta = (zRows.first['etaMinutes'] as int?) ?? 0;
          deliveryFee = (zoneMinFree > 0 && finalTotal >= zoneMinFree) ? 0 : zoneFee;
        } else {
          deliveryFee = (minFree > 0 && finalTotal >= minFree) ? 0 : baseFee;
        }
        final commission = calculateTieredPlatformCommission(finalTotal);
        // v16.51: رسوم المنصة على العميل 0.5% — للتوصيل فقط، تُضاف للإجمالي
        final customerPlatformFee = customerDeliveryPlatformFee(finalTotal, isDelivery: isDelivery);

        // خصم مخزون شرطي ذري (مطابق لإصلاح P-09 في الويب)
        // v16.12: الخدمات (TIME) وعند الطلب (ON_DEMAND) بلا عداد — لا خصم ولا قفل
        // v16.14: التشكيلة تخصم من مخزونها الخاص أولاً (ذرياً بشرط الكفاية)
        for (final it in items) {
          final st = (it['stockType'] ?? 'STOCK') as String;
          if (st != 'PREPARED' && st != 'STOCK') continue;
          final vid = (it['variantId'] as int?) ?? 0;
          // المرحلة ج: خصم كمية المخزون الفعلية (وزن/وحدات متعددة) بدل الكمية المعروضة
          final stockUse = (it['lineStockUnits'] as num?)?.toDouble() ?? ((it['qty'] as int?) ?? 1).toDouble();
          if (vid > 0 && variantById.containsKey(vid)) {
            final n = await txn.rawUpdate('UPDATE product_variants SET stockSteps = stockSteps - ? WHERE id = ? AND stockSteps >= ? AND active = 1',
                [it['qty'], vid, it['qty']]);
            if (n != 1) throw OpFail('نفدت التشكيلة «${variantById[vid]!['label']}» أثناء المراجعة — حدّث السلة');
          }
          final n = await txn.rawUpdate('UPDATE products SET stock = stock - ? WHERE id = ? AND stock >= ? AND active = 1',
              [stockUse, it['productId'], stockUse]);
          if (n != 1) throw OpFail('نفد مخزون «${it['name']}» أثناء المراجعة — حدّث السلة');
        }

        // v16.20 — عداد مبيعات العرض: كل بند استُعمل سعر عرضه يزيد soldCount
        // (نفاد الكمية يوقف العرض ويرجع السعر الأصلي تلقائياً)
        for (final pId in offerPrices.keys) {
          final used = items.where((it) => it['productId'] == pId && (it['variantId'] as int? ?? 0) == 0).fold<int>(0, (a, it) => a + ((it['qty'] as int?) ?? 1));
          if (used > 0) {
            await txn.rawUpdate(
                'UPDATE merchant_offers SET soldCount = soldCount + ? WHERE productId = ? AND active = 1 AND (quantityLimit IS NULL OR soldCount < quantityLimit)',
                [used, pId]);
          }
        }

        // v16.20 — تسجيل استرداد الكود (حد الزبون) + العدّاد الكلي
        if (appliedCoupon != null) {
          await txn.rawUpdate('UPDATE coupons SET usedCount = usedCount + 1 WHERE id = ?', [appliedCoupon.id]);
        }

        final code = await Ledger.nextCode(txn, SettingsKeys.ordCounter, 'ORD');
        final deliveryPin = _newDeliveryPin();
        final orderId = await txn.insert('orders', {
          'code': code,
          'customerId': userId,
          'storeId': storeId,
          'merchantId': merchantId,
          'riderId': null,
          'total': finalTotal,
          'deliveryFee': deliveryFee,
          'commission': commission,
          'paymentMethod': paymentMethod,
          'status': OrderStatus.pending,
          'stage': 'PENDING',
          'deliveryPin': deliveryPin,
              'deliveryLat': isDelivery ? deliveryLat : null,
              'deliveryLng': isDelivery ? deliveryLng : null,
          'orderType': orderType,
          'deliveryMode': deliveryMode,
          'deliveryOfficeId': deliveryOfficeId,
          // الاستلام من المتجر ليس له عنوان توصيل — يُحفظ وصف واضح بدلاً منه
          'address': isDelivery ? address.trim() : 'استلام من المتجر — $storeName',
          'note': (note ?? '').trim(),
          'createdAt': (at ?? DateTime.now()).toIso8601String(),
          'updatedAt': (at ?? DateTime.now()).toIso8601String(),
        });
        for (final it in items) {
          final pId = it['productId'] as int;
          final cartId = (it['cartId'] as int?) ?? 0;
          final vid = (it['variantId'] as int?) ?? 0;
          final appliedPrice = itemPrices[cartId] ?? (it['price'] as int? ?? 0);
          // v16.14: اسم البند يتضمن التشكيلة — والتشكيلة تُحفظ في البند للمبيعات والتقارير
          final vLabel = vid > 0 && variantById.containsKey(vid) ? (variantById[vid]!['label'] ?? '') as String : '';
          final lineName = vLabel.isNotEmpty ? '${it["name"]} ($vLabel)' : it['name'];
          // v16.12: أمر الزبون (الكتابي/الصوتي) ينتقل مع البند إلى الطلب
          await txn.insert('order_items', {'orderId': orderId, 'productId': pId, 'name': lineName, 'price': appliedPrice, 'qty': it['qty'], 'note': (it['note'] ?? '') as String, 'variantId': vid > 0 ? vid : null});
        }
        await txn.delete('cart_items', where: 'userId = ?', whereArgs: [userId]);

        // v16.20 — سجل استرداد الكود بخط الطلب (لحد الاستخدامات لكل زبون)
        if (appliedCoupon != null) {
          await txn.insert('coupon_redemptions', {
            'couponId': appliedCoupon.id,
            'userId': userId,
            'orderId': orderId,
            'createdAt': (at ?? DateTime.now()).toIso8601String(),
          });
        }

        if (paymentMethod == 'WALLET') {
          // الحجز في أمانة التاجر واللوجستيات (ضمان — Escrow)
          Pocket pocket;
          if (pocketId != null) {
            final pRows = await txn.query('pockets', where: 'id = ? AND userId = ?', whereArgs: [pocketId, userId]);
            pocket = pRows.isNotEmpty ? Pocket.fromMap(pRows.first) : await eng.mainPocket(txn, userId);
          } else {
            pocket = await eng.mainPocket(txn, userId);
          }

          final grandYer = finalTotal + deliveryFee + customerPlatformFee;
          final pocketCur = pocket.currency ?? 'YER';
          int grandInPocketCur = grandYer;
          double exchangeRate = 1.0;

          if (pocketCur != 'YER') {
            final fx = double.tryParse(s['fx_$pocketCur'] ?? '') ?? (pocketCur == 'SAR' ? 665.0 : 2500.0);
            exchangeRate = fx / 100.0;
            grandInPocketCur = ((grandYer / fx) * 100).round();
          }

          if (pocket.balance < grandInPocketCur) {
            throw OpFail('رصيد جيب $pocketCur غير كافٍ — المطلوب ${Money.fmt(grandInPocketCur, withSymbol: true, cur: pocketCur)} والمتاح ${Money.fmt(pocket.balance, withSymbol: true, cur: pocketCur)}');
          }

          await Ledger.movePocket(txn, pocket.id, -grandInPocketCur);
          // إصلاح مطابقة الأمانة: أمولة التوصيل تُحجز في أمانة اللوجستيات 2105
          // (وهي التي يُصرف منها أتعاب الكابتن عند التسليم) وليس في أمانة
          // التجار 2103 — سابقاً حُجزت كلها في 2103 بينما التسليم يخصم 2105
          // فترك أثراً شبحياً دائماً بمقدار الأجرة في كل طلب
          final feeConverted = pocketCur != 'YER' ? (deliveryFee / exchangeRate).round() : deliveryFee;
          final totalInPocketCur = grandInPocketCur - feeConverted;
          await Ledger.entry(txn,
              opType: Ops.purchase,
              note: 'تسوق من $storeName — طلب $code — ${customer.name}${pocketCur != 'YER' ? " (خصم $pocketCur بسعر صرف $exchangeRate)" : ""}${discount > 0 ? " (خصم كوبون: ${Money.fmt(discount, withSymbol: true)})" : ""}',
              currency: pocketCur,
              amount: grandInPocketCur,
              actorId: userId,
              refType: 'ORDER',
              refId: orderId,
              at: at,
              lines: [
                (Acct.clientCash, 'DEBIT', grandInPocketCur),
                (Acct.merchantEscrow, 'CREDIT', totalInPocketCur),
                if (feeConverted > 0) (Acct.logisticsEscrow, 'CREDIT', feeConverted),
              ]);
          // كاش باك فوري للتسوق الرقمي
          final cashbackBps = int.tryParse(s[SettingsKeys.cashbackBps] ?? '') ?? 100;
          await eng.earnPoints(txn, userId, finalTotal * cashbackBps ~/ 10000, 'EARN_CASHBACK', 'كاش باك طلب $code', at: at);
        }
        // ===== الدفع المباشر من المحفظة الإلكترونية/البنك — بدون تغذية =====
        // يودع المستخدم من حسابه الخارجي إلى حساب المنصة → رمز للهاتف → تأكيد
        // → الخادم يُصدر «رصيد مستحق للتاجر» فقط قابل للتسوية في أي وقت
        else if (paymentMethod == 'EWALLET' || paymentMethod == 'BANK') {
          if (directPayId == null) throw OpFail('عملية الدفع المباشر غير محددة — ابدأ من شاشة الدفع');
          final fin = FinanceEngine(eng);
          final grandYer = finalTotal + deliveryFee + customerPlatformFee;
          final intentRow = await fin.validateDirectPayForOrder(txn,
              userId: userId, dpId: directPayId, code: directPayCode ?? '', grandYer: grandYer);
          await fin.captureDirectPayForOrder(txn,
              intentRow: intentRow,
              orderId: orderId,
              orderCode: code,
              storeId: storeId,
              merchantUserId: merchantId,
              finalTotal: finalTotal,
              deliveryFee: deliveryFee,
              commission: commission,
              userId: userId,
              storeName: storeName,
              at: at);
          final cashbackBps = int.tryParse(s[SettingsKeys.cashbackBps] ?? '') ?? 100;
          await eng.earnPoints(txn, userId, finalTotal * cashbackBps ~/ 10000, 'EARN_CASHBACK', 'كاش باك طلب $code', at: at);
        }
        // ===== الدفع من سلة إهداء مشتريات =====
        else if (paymentMethod == 'GIFT') {
          if (giftBasketId == null) throw OpFail('سلة الإهداء غير محددة');
          final fin = FinanceEngine(eng);
          final grandYer = finalTotal + deliveryFee + customerPlatformFee;
          final gift = await fin.validateGiftBasketForOrder(txn, userId: userId, giftId: giftBasketId, grandYer: grandYer);
          await fin.captureGiftBasketForOrder(txn,
              gift: gift,
              orderId: orderId,
              orderCode: code,
              storeId: storeId,
              merchantUserId: merchantId,
              finalTotal: finalTotal,
              deliveryFee: deliveryFee,
              commission: commission,
              userId: userId,
              storeName: storeName,
              at: at);
          final cashbackBps = int.tryParse(s[SettingsKeys.cashbackBps] ?? '') ?? 100;
          await eng.earnPoints(txn, userId, finalTotal * cashbackBps ~/ 10000, 'EARN_CASHBACK', 'كاش باك طلب $code', at: at);
        }
        // ===== الدفع بقسيمة — v16.20 استخدام جزئي =====
        // القسيمة تُصرف مثل النقد: تُغطي من رصيدها بقدر قيمة الأصناف والباقي
        // من الجيب؛ ما لم يُصرف يبقى في القسيمة (حالة PARTIAL) لطلبات قادمة.
        else if (paymentMethod == 'VOUCHER') {
          final fin = FinanceEngine(eng);
          final v = await fin.validateVoucherForOrder(txn, userId: userId, code: voucherCode ?? '', storeId: storeId);
          // الباقي المتاح من القسيمة (بصيغة عملتها) — ليس قيمتها الكاملة
          final remainingVcur = v.remainingAmount;
          if (remainingVcur <= 0) throw OpFail('استُنفدت هذه القسيمة');
          final remainingYer = v.currency == 'YER' ? remainingVcur : await eng.convert(txn, remainingVcur, v.currency, 'YER');
          // الاستخدام الجزئي: تُطبَّق بقدر قيمة الأصناف لا أكثر
          final appliedYer = remainingYer > finalTotal ? finalTotal : remainingYer;
          // المبلغ المطبق بصيغة عملة القسيمة (لدفتر القسائم)
          final appliedVcur = v.currency == 'YER'
              ? appliedYer
              : ((appliedYer / (double.tryParse(s['fx_${v.currency}'] ?? '') ?? 665.0)) * 100).round();
          await fin.consumeVoucherForOrder(txn,
              voucher: v,
              appliedAmount: appliedVcur,
              orderId: orderId,
              orderCode: code,
              storeId: storeId,
              merchantUserId: merchantId,
              userId: userId,
              at: at);
          // الباقي من جيب المستخدم (مثل مسار WALLET)
          final restYer = finalTotal - appliedYer;
          if (restYer > 0) {
            Pocket pocket;
            if (pocketId != null) {
              final pRows = await txn.query('pockets', where: 'id = ? AND userId = ?', whereArgs: [pocketId, userId]);
              pocket = pRows.isNotEmpty ? Pocket.fromMap(pRows.first) : await eng.mainPocket(txn, userId);
            } else {
              pocket = await eng.mainPocket(txn, userId);
            }
            final grandRest = restYer + deliveryFee;
            final pocketCur = pocket.currency ?? 'YER';
            int grandRestCur = grandRest;
            if (pocketCur != 'YER') {
              final fx = double.tryParse(s['fx_$pocketCur'] ?? '') ?? (pocketCur == 'SAR' ? 665.0 : 2500.0);
              grandRestCur = ((grandRest / fx) * 100).round();
            }
            if (pocket.balance < grandRestCur) {
              throw OpFail('الباقي بعد القسيمة من جيب $pocketCur غير كافٍ — المطلوب ${Money.fmt(grandRestCur, withSymbol: true, cur: pocketCur)}');
            }
            final commissionRest = calculateTieredPlatformCommission(restYer);
            final feeConverted = pocketCur != 'YER' ? ((deliveryFee / (double.tryParse(s['fx_$pocketCur'] ?? '') ?? 665.0)) * 100).round() : deliveryFee;
            await Ledger.movePocket(txn, pocket.id, -grandRestCur);
            await Ledger.entry(txn,
                opType: Ops.purchase,
                note: 'تسوق بقسيمة ${v.code} من $storeName — طلب $code (قسيمة: ${Money.fmt(appliedYer, withSymbol: true)} + جيب: ${Money.fmt(restYer, withSymbol: true)})',
                currency: pocketCur,
                amount: grandRestCur,
                actorId: userId,
                refType: 'ORDER',
                refId: orderId,
                at: at,
                lines: [
                  (Acct.clientCash, 'DEBIT', grandRestCur),
                  (Acct.merchantPending, 'CREDIT', restYer - commissionRest),
                  // v16.20 (تدقيق): عمولة الجزء النقدي تُقيَّد للخزينة — بدونها
                  // كان القيد مديناً بأكثر من دائنه بقدر العمولة فيُرفض «قيد غير
                  // متوازن» (نفس نمط الدفع المباشر captureDirectPayForOrder)
                  if (commissionRest > 0) (Acct.treasury, 'CREDIT', commissionRest),
                  if (feeConverted > 0) (Acct.logisticsEscrow, 'CREDIT', feeConverted),
                ]);
            await txn.insert('merchant_pending', {
              'merchantUserId': merchantId,
              'storeId': storeId,
              'orderId': orderId,
              'orderCode': code,
              'amount': restYer - commissionRest,
              'currency': 'YER',
              'kind': 'CREDIT',
              'sourceLabel': 'الجزء النقدي بعد القسيمة ${v.code}',
              'status': 'PENDING',
              'createdAt': (at ?? DateTime.now()).toIso8601String(),
            });
          }
          final cashbackBps = int.tryParse(s[SettingsKeys.cashbackBps] ?? '') ?? 100;
          await eng.earnPoints(txn, userId, finalTotal * cashbackBps ~/ 10000, 'EARN_CASHBACK', 'كاش باك طلب $code', at: at);
        }

        await Ledger.notify(txn, merchantId, 'طلب جديد 🛎️',
            'طلب $code من ${customer.name} بقيمة ${Money.fmt(finalTotal, withSymbol: true)} — بانتظار تأكيدك',
            type: 'order', at: at);
        final payNoteAr = switch (paymentMethod) {
          'WALLET' => 'حُجز المبلغ في أمانة المنصة حتى التسليم',
          'EWALLET' || 'BANK' => 'دُفع مباشرة من محفظتك/بنكك — وصدر رصيد مستحق للتاجر',
          'GIFT' => 'دُفع من سلة الإهداء — رمز الإغلاق وصل للمستلم',
          'VOUCHER' => 'دُفع بقسيمة والباقي من جيبك',
          _ => 'الدفع نقداً عند الاستلام',
        };
        await Ledger.notify(txn, userId, 'تم إنشاء طلبك 🧾',
            'طلبك $code من $storeName بقيمة ${Money.fmt(finalTotal + deliveryFee, withSymbol: true)} — $payNoteAr',
            type: 'order', at: at);
        final createdOrderRow = await txn.query('orders', where: 'id = ?', whereArgs: [orderId]);
        final createdOrder = Order.fromMap(createdOrderRow.first);
        final res = OpResult(true, 'أُنشئ الطلب $code بنجاح', data: {
          'order': createdOrder,
          'orderId': orderId,
          'code': code,
          'total': finalTotal,
          'deliveryFee': deliveryFee,
          // v16.31: الوقت التقريبي للتوصيل من المنطقة (0 = غير محدد)
          'deliveryEtaMinutes': deliveryEta,
        });
        await eng.idemPut(txn, idemKey, Ops.purchase, userId, res.message);
        return res;
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (e) {
      return OpResult(false, 'تعذر إتمام الشراء — أعد المحاولة');
    }
  }

  // ==================== تأكيد التاجر ====================
  /// v16.51: معرف حساب إدارة المنصة صاحب جيب «العوائد من العمليات» —
  /// حساب المدير الأول، وإلا أول ADMIN نشط.
  Future<int?> _platformAdminUserId(DatabaseExecutor txn) async {
    final admin = await txn.rawQuery(
        "SELECT id FROM users WHERE role = 'ADMIN' AND status = 'ACTIVE' ORDER BY id LIMIT 1");
    if (admin.isNotEmpty) return admin.first['id'] as int;
    final fallback = await txn.rawQuery('SELECT id FROM users WHERE id = 1 LIMIT 1');
    return fallback.isNotEmpty ? 1 : null;
  }

  Future<OpResult> merchantConfirm({required int merchantUserId, required int orderId, DateTime? at}) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final rows = await txn.query('orders', where: 'id = ?', whereArgs: [orderId]);
        if (rows.isEmpty) throw OpFail('الطلب غير موجود');
        final o = Order.fromMap(rows.first);
        if (o.status != OrderStatus.pending) throw OpFail('الطلب ليس في حالة الانتظار');
        final store = await txn.query('stores', where: 'id = ?', whereArgs: [o.storeId]);
        final isOwner = store.isNotEmpty && (store.first['ownerId'] as int) == merchantUserId;
        final isStaff = (await txn.query('merchant_roles', where: 'storeId = ? AND userId = ?', whereArgs: [o.storeId, merchantUserId])).isNotEmpty;
        if (!isOwner && !isStaff) {
          throw OpFail('لا تملك صلاحية تأكيد هذا الطلب');
        }
        // إسناد تلقائي إن كان كابتن واحد نشط (قاعدة الويب)
        final drivers = await txn.query('users', where: "role = 'DRIVER' AND status = 'ACTIVE'");
        int? autoRider = drivers.length == 1 ? drivers.first['id'] as int : null;
        final n = await txn.rawUpdate("UPDATE orders SET status = 'CONFIRMED', stage = 'ACCEPTED', riderId = ?, updatedAt = ? WHERE id = ? AND status = 'PENDING'",
            [autoRider, (at ?? DateTime.now()).toIso8601String(), orderId]);
        if (n != 1) throw OpFail('تعذر تأكيد الطلب — حاول مجدداً');
        // v16.51 (طلب العميل): التسوية الفورية لحظة القبول — رسوم المنصة 1%
        // تنتقل فوراً إلى جيب «العوائد من العمليات» للإدارة، والصافي إلى
        // محفظة التاجر. تُنفذ للطلبات المدفوعة مسبقاً عبر المحفظة (الأموال
        // محجوزة في الأمانة)؛ النقد تُسوى عند التسليم بالمنطق نفسه.
        var feeLine = '';
        // v16.51: التسوية الفورية محمية — أي خلل فيها لا يمنع تأكيد الطلب
        try {
        if (o.paymentMethod == 'WALLET') {
          final merchantPocket = await eng.mainPocket(txn, o.merchantId);
          final adminId = await _platformAdminUserId(txn);
          final customerFee = customerDeliveryPlatformFee(
              o.total, isDelivery: o.orderType == 'DELIVERY' && o.deliveryMode != 'SELF_SHOPPING');
          final platformTake = o.commission + customerFee;
          final netMerchant = o.total - o.commission;
          await Ledger.movePocket(txn, merchantPocket.id, netMerchant);
          await txn.rawUpdate('UPDATE stores SET balance = balance + ? WHERE id = ?', [netMerchant, o.storeId]);
          if (adminId != null) {
            final adminPocket = await eng.mainPocket(txn, adminId);
            await Ledger.movePocket(txn, adminPocket.id, platformTake);
          }
          // إفراج كامل متوازن من الأمانة: رسوم المنصة للخزينة (جيب العوائد)
          // والصافي للتاجر — يطابق نمط قيد التسليم الأصلي
          await Ledger.entry(txn,
              opType: Ops.purchase,
              note: 'رسوم المنصة ${o.code} — 1% تاجر${customerFee > 0 ? ' + 0.5% توصيل' : ''} إلى العوائد من العمليات',
              currency: 'YER',
              amount: o.total + customerFee,
              actorId: merchantUserId,
              refType: 'ORDER',
              refId: o.id,
              at: at,
              lines: [
                (Acct.merchantEscrow, 'DEBIT', o.total + customerFee),
                (Acct.treasury, 'CREDIT', platformTake),
                (Acct.clientCash, 'CREDIT', netMerchant),
              ]);
          await txn.rawUpdate('UPDATE orders SET settledAtAccept = 1 WHERE id = ?', [orderId]);
          feeLine = ' — رسوم المنصة ${Money.fmt(o.commission, withSymbol: true)} وصافيك ${Money.fmt(netMerchant, withSymbol: true)}';
          await Ledger.notify(txn, o.merchantId, 'استلمت صافي طلب ${o.code} ✅',
              'قيمة الطلب ${Money.fmt(o.total, withSymbol: true)} — رسوم المنصة 1% ${Money.fmt(o.commission, withSymbol: true)} — الصافي أُودع محفظتك',
              type: 'order', at: at);
        }
        } catch (_) {
          // تُسوى الرسوم عند التسليم بدلاً من ذلك (المسار الاحتياطي)
        }
        await Ledger.notify(txn, o.customerId, 'متجرك أكّد الطلب ✅', 'طلب ${o.code} مؤكد الآن${autoRider != null ? ' — سُند للكابتن' : ' — بانتظار قبول كابتن'}', type: 'order', at: at);
        if (autoRider != null) {
          await Ledger.notify(txn, autoRider, 'مهمة توصيل جديدة 🛵', 'طلب ${o.code} بانتظار قبولك من طابور المهام', type: 'order', at: at);
        }
        return OpResult(true, 'أُكد الطلب ${o.code}$feeLine');
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (e) {
      return OpResult(false, 'تعذر التأكيد — أعد المحاولة');
    }
  }

  // ==================== قبول الكابتن ====================
  // v16.46.5 (QA rider #1): مطابقة قاعدة الإنتاج (orders/driver-accept في الويب
  // تتطلب merchantRole {walletId: store.merchantWalletId, role: 'DRIVER'}) —
  // الكابتن هنا عميل يحمل دور تاجر، فمحلياً الدور من merchant_roles على متجر
  // الطلب أو أي فرع لنفس التاجر (المالك المشترك = مكافئ merchantWalletId)،
  // أو كابتن المنصة القديم (users.role = DRIVER). المرحلة والتسليم والبلاغ
  // لا تفحص الدور أصلاً بل إسناد المهمة (o.riderId) فلا تتغير.
  Future<OpResult> driverAccept({required int riderId, required int orderId, DateTime? at}) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final rider = await eng.userById(txn, riderId);
        if (!rider.isActive) throw OpFail('غير مصرح — هذا القسم للكباتن النشطين فقط');
        final rows = await txn.query('orders', where: 'id = ?', whereArgs: [orderId]);
        if (rows.isEmpty) throw OpFail('الطلب غير موجود');
        final o = Order.fromMap(rows.first);
        // دور كابن على متجر الطلب أو أحد فروعه (نفس مالك المتجر)
        final staffDriverRole = await txn.rawQuery(
            'SELECT mr.id FROM merchant_roles mr JOIN stores s ON s.id = mr.storeId '
            "WHERE mr.userId = ? AND UPPER(mr.roleType) = 'DRIVER' "
            'AND s.ownerId = (SELECT ownerId FROM stores WHERE id = ?) LIMIT 1',
            [riderId, o.storeId]);
        final isPlatformDriver = rider.role == Roles.driver;
        if (staffDriverRole.isEmpty && !isPlatformDriver) {
          throw OpFail('غير مصرح — يجب أن تكون كابتن توصيل مسجلاً على متجر هذا الطلب أو كابتن منصة نشطاً');
        }
        if (o.status != OrderStatus.confirmed) throw OpFail('المهمة لم تعد متاحة في الطابور');
        // مطالبة ذرية (إصلاح P-13 في الويب)
        final n = await txn.rawUpdate(
            "UPDATE orders SET status = 'IN_DELIVERY', stage = 'HEADING_TO_STORE', riderId = ?, updatedAt = ? WHERE id = ? AND status = 'CONFIRMED' AND (riderId IS NULL OR riderId = ?)",
            [riderId, (at ?? DateTime.now()).toIso8601String(), orderId, riderId]);
        if (n != 1) throw OpFail('سبقك كابتن آخر لهذه المهمة');
        await Ledger.notify(txn, o.customerId, 'طلبك في الطريق 🛵', 'الكابتن ${rider.name} في طريقه للمتجر لاستلام طلب ${o.code}', type: 'order', at: at);
        await Ledger.notify(txn, o.merchantId, 'انطلق التوصيل 🛵', 'الكابتن ${rider.name} قبل طلب ${o.code}', type: 'order', at: at);
        return OpResult(true, 'استلمت المهمة ${o.code}');
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (e) {
      return OpResult(false, 'تعذر قبول المهمة — أعد المحاولة');
    }
  }

  // ==================== التسليم (تحرير الضمان + تحقق PIN) ====================
  Future<OpResult> deliver({required int riderId, required int orderId, required String pin, DateTime? at}) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final rider = await eng.userById(txn, riderId);
        final rows = await txn.query('orders', where: 'id = ?', whereArgs: [orderId]);
        if (rows.isEmpty) throw OpFail('الطلب غير موجود');
        final o = Order.fromMap(rows.first);
        if (o.status != OrderStatus.inDelivery) throw OpFail('الطلب ليس قيد التوصيل');
        if (o.riderId != riderId) throw OpFail('هذه المهمة مسندة لكابتن آخر');
        final suppliedPin = pin.trim();
        if (!RegExp(r'^\d{4}$').hasMatch(suppliedPin) || o.deliveryPin.isEmpty) {
          throw OpFail('تعذر التحقق من رمز التسليم. اطلب من العميل تحديث الطلب أو إعادة مزامنته.');
        }
        if (suppliedPin != o.deliveryPin) {
          throw OpFail('رمز التسليم (PIN) غير صحيح! اطلب الرمز المكون من 4 أرقام من العميل');
        }
        final n = await txn.rawUpdate("UPDATE orders SET status = 'DELIVERED', stage = 'DELIVERED', updatedAt = ? WHERE id = ? AND status = 'IN_DELIVERY' AND riderId = ?",
            [(at ?? DateTime.now()).toIso8601String(), orderId, riderId]);
        if (n != 1) throw OpFail('تعذر تسجيل التسليم');

        final s = await eng.settings(txn);
        final customer = await eng.userById(txn, o.customerId);
        final merchantPocket = await eng.mainPocket(txn, o.merchantId);
        final riderPocket = await eng.mainPocket(txn, riderId);

        final prepaidExternal = o.paymentMethod == 'EWALLET' || o.paymentMethod == 'BANK' || o.paymentMethod == 'GIFT' || o.paymentMethod == 'VOUCHER';
        final settledAtAccept = (Sqflite.firstIntValue(
                await txn.rawQuery('SELECT settledAtAccept FROM orders WHERE id = ?', [o.id])) ?? 0) == 1;
        if (o.paymentMethod == 'WALLET') {
          // v16.51: إن سُوّي الطلب لحظة قبول التاجر (رسوم المنصة انتقلت لجيب
          // العوائد والصافي لمحفظة التاجر) فلا تحرير مزدوج هنا — أجرة الكابتن فقط
          if (!settledAtAccept) {
            final netMerchant = o.total - o.commission;
            await Ledger.movePocket(txn, merchantPocket.id, netMerchant);
            await txn.rawUpdate('UPDATE stores SET balance = balance + ? WHERE id = ?', [netMerchant, o.storeId]);
            await Ledger.entry(txn,
                opType: Ops.purchase,
                note: 'تحرير أمانة التاجر عند تسليم ${o.code} — عمولة المنصة ${Money.fmt(o.commission, withSymbol: true)}',
              currency: 'YER',
              amount: o.total,
              actorId: riderId,
              refType: 'ORDER',
              refId: o.id,
              at: at,
              lines: [
                (Acct.merchantEscrow, 'DEBIT', o.total),
                (Acct.treasury, 'CREDIT', o.commission),
                (Acct.clientCash, 'CREDIT', netMerchant),
              ]);
          }
          // صرف أجرة التوصيل للكابتن من أمانة اللوجستيات
          if (o.deliveryFee > 0) {
            await Ledger.movePocket(txn, riderPocket.id, o.deliveryFee);
            await Ledger.entry(txn,
                opType: Ops.driverPayout,
                note: 'أتعاب توصيل ${o.code} — ${rider.name}',
                currency: 'YER',
                amount: o.deliveryFee,
                actorId: riderId,
                refType: 'ORDER',
                refId: o.id,
                at: at,
                lines: [(Acct.logisticsEscrow, 'DEBIT', o.deliveryFee), (Acct.clientCash, 'CREDIT', o.deliveryFee)]);
          }
        } else if (prepaidExternal) {
          // الدفع المباشر (محفظة/بنك) أو سلة الإهداء أو القسيمة: قيمة الطلب
          // قُيدت عند الدفع في «الرصيد المستحق للتاجر» (2108) ولا تُحرَّر هنا
          // مرتين — عند التسليم يُصرف أتعاب الكابتن فقط من أمانة اللوجستيات
          if (o.deliveryFee > 0) {
            await Ledger.movePocket(txn, riderPocket.id, o.deliveryFee);
            await Ledger.entry(txn,
                opType: Ops.driverPayout,
                note: 'أتعاب توصيل ${o.code} — ${rider.name}',
                currency: 'YER',
                amount: o.deliveryFee,
                actorId: riderId,
                refType: 'ORDER',
                refId: o.id,
                at: at,
                lines: [(Acct.logisticsEscrow, 'DEBIT', o.deliveryFee), (Acct.clientCash, 'CREDIT', o.deliveryFee)]);
          }
          await Ledger.notify(txn, o.merchantId, 'سُلم طلبك المدفوع مسبقاً ✅',
              'الطلب ${o.code} سُلم للعميل — قيمته عندك في «الرصيد المستحق» وتقدر تسويه في أي وقت',
              type: 'order', at: at);
        } else {
          // دفع عند الاستلام: النقد تحصّل فعلياً — قيد تحصيل شامل متوازن
          // v16.51: رسوم المنصة (1% تاجر + 0.5% توصيل عميل إن وجدت) إلى
          // جيب «العوائد من العمليات» للإدارة — رصيد قابل للتسوية
          final customerFeeCash = customerDeliveryPlatformFee(
              o.total, isDelivery: o.orderType == 'DELIVERY' && o.deliveryMode != 'SELF_SHOPPING');
          final netMerchant = o.total - o.commission;
          await Ledger.movePocket(txn, merchantPocket.id, netMerchant);
          await txn.rawUpdate('UPDATE stores SET balance = balance + ? WHERE id = ?', [netMerchant, o.storeId]);
          try {
            if (o.commission + customerFeeCash > 0) {
              final adminId = await _platformAdminUserId(txn);
              if (adminId != null) {
                final adminPocket = await eng.mainPocket(txn, adminId);
                await Ledger.movePocket(txn, adminPocket.id, o.commission + customerFeeCash);
                await Ledger.entry(txn,
                    opType: Ops.purchase,
                    note: 'رسوم المنصة ${o.code} — 1% تاجر${customerFeeCash > 0 ? ' + 0.5% توصيل' : ''} إلى العوائد من العمليات',
                    currency: 'YER',
                    amount: o.commission + customerFeeCash,
                    actorId: riderId,
                    refType: 'ORDER',
                    refId: o.id,
                    at: at,
                    lines: [
                      (Acct.merchantEscrow, 'DEBIT', o.commission + customerFeeCash),
                      (Acct.treasury, 'CREDIT', o.commission + customerFeeCash),
                    ]);
              }
            }
          } catch (_) {
            // رسوم النقد تُسجل لاحقاً — لا تفشل عملية التسليم
          }
          await Ledger.movePocket(txn, riderPocket.id, o.deliveryFee);
          await Ledger.entry(txn,
              opType: Ops.cashDeposit,
              note: 'تحصيل نقدي عند تسليم ${o.code} — ${customer.name}',
              currency: 'YER',
              amount: o.total + o.deliveryFee,
              actorId: riderId,
              refType: 'ORDER',
              refId: o.id,
              at: at,
              lines: [
                (Acct.trustBanks, 'DEBIT', o.total + o.deliveryFee),
                (Acct.treasury, 'CREDIT', o.commission),
                (Acct.clientCash, 'CREDIT', netMerchant),
                if (o.deliveryFee > 0) (Acct.clientCash, 'CREDIT', o.deliveryFee),
              ]);
          // كاش باك للطلبات النقدية يُحتسب عند التسليم
          final cashbackBps = int.tryParse(s[SettingsKeys.cashbackBps] ?? '') ?? 100;
          await eng.earnPoints(txn, o.customerId, o.total * cashbackBps ~/ 10000, 'EARN_CASHBACK', 'كاش باك طلب نقدي ${o.code}', at: at);
        }

        await Ledger.notify(txn, o.customerId, 'سُلم طلبك ✅', 'طلب ${o.code} وصل — نتمنى لك تجربة سعيدة', type: 'order', at: at);
        await Ledger.notify(txn, o.merchantId, 'انتهى الطلب 💰',
            o.paymentMethod == 'WALLET'
                ? 'أُودع ${Money.fmt(o.total - o.commission, withSymbol: true)} (بعد عمولة ${Money.fmt(o.commission, withSymbol: true)}) في محفظتك'
                : o.paymentMethod == 'CASH'
                    ? 'سُلم طلبك النقدي ${o.code}'
                    : 'سُلم طلبك ${o.code} — قيمته في رصيدك المستحق',
            type: 'order', at: at);
        return OpResult(true, 'سُلم الطلب ${o.code} — أتعابك ${Money.fmt(o.deliveryFee, withSymbol: true)}');
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (e) {
      return OpResult(false, 'تعذر تسجيل التسليم — أعد المحاولة');
    }
  }

  // ==================== إلغاء العميل (قبل التسليم) ====================
  Future<OpResult> cancelByCustomer({required int userId, required int orderId, DateTime? at}) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final rows = await txn.query('orders', where: 'id = ?', whereArgs: [orderId]);
        if (rows.isEmpty) throw OpFail('الطلب غير موجود');
        final o = Order.fromMap(rows.first);
        if (o.customerId != userId) throw OpFail('هذا الطلب ليس لك');
        if (o.status != OrderStatus.pending && o.status != OrderStatus.confirmed) {
          throw OpFail('لا يمكن الإلغاء بعد انطلاق التوصيل — تواصل مع المتجر');
        }
        final n = await txn.rawUpdate("UPDATE orders SET status = 'CANCELLED', updatedAt = ? WHERE id = ? AND status IN ('PENDING','CONFIRMED')",
            [(at ?? DateTime.now()).toIso8601String(), orderId]);
        if (n != 1) throw OpFail('تعذر الإلغاء — حاول مجدداً');

        // v16.51: إعادة رسم منصة التوصيل (0.5%) للعميل عند الإلغاء — العميل
        // يسترد كل ما دفعه، والرسم يُسترد من جيب عوائد المنصة
        try {
          final cancelFee = customerDeliveryPlatformFee(
              o.total, isDelivery: o.orderType == 'DELIVERY' && o.deliveryMode != 'SELF_SHOPPING');
          if (cancelFee > 0) {
            final custPocket = await eng.mainPocket(txn, o.customerId);
            await Ledger.movePocket(txn, custPocket.id, cancelFee);
            final adminId = await _platformAdminUserId(txn);
            if (adminId != null) {
              final adminPocket = await eng.mainPocket(txn, adminId);
              await Ledger.movePocket(txn, adminPocket.id, -cancelFee);
            }
            await Ledger.entry(txn,
                opType: Ops.purchase,
                note: 'إعادة رسم منصة التوصيل عند إلغاء ${o.code}',
                currency: 'YER',
                amount: cancelFee,
                actorId: o.customerId,
                refType: 'ORDER',
                refId: o.id,
                at: at,
                lines: [
                  (Acct.treasury, 'DEBIT', cancelFee),
                  (Acct.clientCash, 'CREDIT', cancelFee),
                ]);
          }
        } catch (_) {
          // الإلغاء لا يفشل أبداً بسبب إعادة الرسم
        }
        // إرجاع المخزون
        final items = await txn.query('order_items', where: 'orderId = ?', whereArgs: [orderId]);
        for (final it in items) {
          // v16.23: بند التشكيلة يُرجع لمخزون تشكيلته أيضاً — خصم الدفع أنقص
          // عدّادي التشكيلة والمنتج معاً فالإرجاع يعيدهما معاً، وإلا انكسر
          // ثابت «إجمالي المنتج = مجموع التشكيلات» بعد أول إلغاء
          final vid = (it['variantId'] as int?) ?? 0;
          if (vid > 0) {
            await txn.rawUpdate('UPDATE product_variants SET stockSteps = stockSteps + ? WHERE id = ? AND active = 1', [it['qty'], vid]);
          }
          await txn.rawUpdate('UPDATE products SET stock = stock + ? WHERE id = ?', [it['qty'], it['productId']]);
        }
        if (o.paymentMethod == 'WALLET') {
          // استرداد من أمانتي التاجر واللوجستيات (لم يُحرَّر شيء بعد)
          final pocket = await eng.mainPocket(txn, userId);
          await Ledger.movePocket(txn, pocket.id, o.total + o.deliveryFee);
          await Ledger.entry(txn,
              opType: Ops.refund,
              note: 'استرداد مبلغ الطلب ${o.code} بعد الإلغاء',
              currency: 'YER',
              amount: o.total + o.deliveryFee,
              actorId: userId,
              refType: 'ORDER',
              refId: o.id,
              at: at,
              lines: [
                (Acct.merchantEscrow, 'DEBIT', o.total),
                if (o.deliveryFee > 0) (Acct.logisticsEscrow, 'DEBIT', o.deliveryFee),
                (Acct.clientCash, 'CREDIT', o.total + o.deliveryFee),
              ]);
        }
        await Ledger.notify(txn, o.merchantId, 'أُلغي الطلب ❌', 'ألغى العميل طلب ${o.code} — عُدّ المخزون', type: 'order', at: at);
        return OpResult(true, 'أُلغي الطلب ${o.code}${o.paymentMethod == 'WALLET' ? ' وعُد المبلغ لمحفظتك' : ''}');
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (e) {
      return OpResult(false, 'تعذر الإلغاء — أعد المحاولة');
    }
  }

  // ==================== نقطة البيع ====================
  Future<OpResult> posDigitalSale({
    required int cashierId,
    required int storeId,
    required String customerPhone,
    required int amount,
    required String authCode,
    String? idemKey,
    DateTime? at,
    List<Map<String, dynamic>> items = const [],
  }) async {
    if (amount <= 0) return OpResult(false, 'المبلغ غير صالح');
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final cached = await eng.idemCheck(txn, idemKey);
        if (cached != null) return cached;
        final cashier = await eng.userById(txn, cashierId);
        final store = await txn.query('stores', where: 'id = ?', whereArgs: [storeId]);
        if (store.isEmpty) throw OpFail('المتجر غير موجود');
        if ((store.first['remoteId'] as String?)?.isNotEmpty == true) throw OpFail('الفرع الخادمي يتطلب البيع عبر الخادم');
        // الكاشير يجب أن يكون له دور في هذا المتجر (حماية صلاحيات)
        final role = await txn.query('merchant_roles', where: 'storeId = ? AND userId = ?', whereArgs: [storeId, cashierId]);
        if (role.isEmpty && (store.first['ownerId'] as int) != cashierId) throw OpFail('لست كاشيراً في هذا المتجر');

        final customer = await eng.userByPhone(txn, customerPhone);
        if (customer.role != Roles.client) throw OpFail('البيع الرقمي لعملاء المنصة فقط');
        if (!customer.isActive) throw OpFail('حساب العميل غير نشط');

        // التحقق من رمز التفويض — بلا رمز صالح لا يجوز الخصم (P-12)
        final codeRows = await txn.query('pos_auth_codes',
            where: 'userId = ? AND code = ? AND usedAt IS NULL AND expiresAt > ?',
            whereArgs: [customer.id, authCode.trim(), Dates.nowIso()]);
        if (codeRows.isEmpty) throw OpFail('رمز التفويض غير صالح أو منتهي — اطلب من العميل توليد رمز جديد');
        final authAmount = (codeRows.first['amount'] as int?) ?? 0;
        if (amount > authAmount) throw OpFail('المبلغ يتجاوز سقف التفويض (${Money.fmt(authAmount, withSymbol: true)})');

        final pocket = await eng.mainPocket(txn, customer.id);
        if (pocket.balance < amount) throw OpFail('رصيد العميل غير كافٍ');

        final s = await eng.settings(txn);
        final feeBps = int.tryParse(s[SettingsKeys.posFeeBps] ?? '') ?? 150;
        final fee = amount * feeBps ~/ 10000;
        final netMerchant = amount - fee;
        final merchantId = store.first['ownerId'] as int;
        final merchantPocket = await eng.mainPocket(txn, merchantId);

        await Ledger.movePocket(txn, pocket.id, -amount);
        await Ledger.movePocket(txn, merchantPocket.id, netMerchant);
        await txn.rawUpdate('UPDATE stores SET balance = balance + ? WHERE id = ?', [netMerchant, storeId]);
        await txn.update('pos_auth_codes', {'usedAt': (at ?? DateTime.now()).toIso8601String()}, where: 'id = ?', whereArgs: [codeRows.first['id']]);
        // v16.30 (QA — P0): خصم المخزون في البيع الرقمي أيضاً — كان السلة تُستخدم
        // للمبلغ فقط فلا يُخصم stock ولا يظهر الأثر في تقارير المخزون
        for (final it in items) {
          final pId = it['productId'] as int;
          final qty = (it['qty'] as int?) ?? 1;
          if (qty <= 0) throw OpFail('كمية الصنف غير صالحة');
          final product = await txn.query('products', where: 'id = ? AND storeId = ? AND active = 1', whereArgs: [pId, storeId]);
          if (product.isEmpty || (product.first['remoteId'] as String?)?.isNotEmpty == true) throw OpFail('الصنف غير متاح لهذا الفرع');
          if (!_tracksStock(product.first)) continue;
          final changed = await txn.rawUpdate(
            'UPDATE products SET stock = stock - ? WHERE id = ? AND storeId = ? AND stock >= ? AND (remoteId IS NULL OR remoteId = ?)',
            [qty, pId, storeId, qty, ''],
          );
          if (changed != 1) throw OpFail('الصنف غير متاح أو كميته غير كافية');
        }
        final saleCode = await Ledger.nextCode(txn, SettingsKeys.saleCounter, 'CS');
        await txn.insert('cashier_sales', {
          'code': saleCode,
          'cashierId': cashierId,
          'storeId': storeId,
          'customerId': customer.id,
          'amount': amount,
          'fee': fee,
          'saleType': 'DIGITAL',
          'authCodeId': codeRows.first['id'],
          'createdAt': (at ?? DateTime.now()).toIso8601String(),
        });
        await Ledger.entry(txn,
            opType: Ops.cashierSale,
            note: 'بيع رقمي $saleCode — كاشير ${cashier.name} — عميل ${customer.name}',
            currency: 'YER',
            amount: amount,
            actorId: cashierId,
            refType: 'SALE',
            at: at,
            lines: [
              (Acct.clientCash, 'DEBIT', amount),
              // إصلاح مطابقة الأمانة: نصيب التاجر يُدفع مباشرة من أمانة العملاء
              // 2101 — إقياده سابقاً في أمانة التجار 2103 دون تحرير أبداً كان
              // يحصي مال التاجر مرتين (جيبه + الأمانة) فيفسد تطابق الأمانة
              (Acct.clientCash, 'CREDIT', netMerchant),
              if (fee > 0) (Acct.treasury, 'CREDIT', fee),
            ]);
        final posCashbackBps = int.tryParse(s[SettingsKeys.posCashbackBps] ?? '') ?? 50;
        await eng.earnPoints(txn, customer.id, amount * posCashbackBps ~/ 10000, 'EARN_POS', 'كاش باك شراء نقطة البيع $saleCode', at: at);
        await Ledger.notify(txn, customer.id, 'خصم من نقطة البيع 🧾',
            'دُفع ${Money.fmt(amount, withSymbol: true)} في ${store.first['name']} — وفرت نقاط كاش باك',
            type: 'pos', at: at);
        await Ledger.notify(txn, merchantId, 'بيع رقمي جديد 💳', 'بيع $saleCode بمبلغ ${Money.fmt(netMerchant, withSymbol: true)} (بعد عمولة ${Money.fmt(fee, withSymbol: true)})', type: 'pos', at: at);
        final res = OpResult(true, 'أُنجز البيع $saleCode — حُسم ${Money.fmt(amount, withSymbol: true)} من العميل', data: {'saleCode': saleCode});
        await eng.idemPut(txn, idemKey, Ops.cashierSale, cashierId, res.message);
        return res;
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (e) {
      return OpResult(false, 'تعذر إتمام البيع — أعد المحاولة');
    }
  }

  Future<OpResult> posCashSale({
    required int cashierId,
    required int storeId,
    required int amount,
    DateTime? at,
    List<Map<String, dynamic>> items = const [],
  }) async {
    if (amount <= 0) return OpResult(false, 'المبلغ غير صالح');
    final d = await db;
    try {
      return await d.transaction((txn) async {
        await eng.userById(txn, cashierId);
        final store = await txn.query('stores', where: 'id = ?', whereArgs: [storeId]);
        if (store.isEmpty) throw OpFail('المتجر غير موجود');
        if ((store.first['remoteId'] as String?)?.isNotEmpty == true) throw OpFail('الفرع الخادمي يتطلب البيع عبر الخادم');
        final role = await txn.query('merchant_roles', where: 'storeId = ? AND userId = ?', whereArgs: [storeId, cashierId]);
        if (role.isEmpty && (store.first['ownerId'] as int) != cashierId) throw OpFail('لست كاشيراً في هذا المتجر');
        final saleCode = await Ledger.nextCode(txn, SettingsKeys.saleCounter, 'CS');
        // v16.30 (QA — P0): خصم المخزون في البيع النقدي — كان لا يُخصم إطلاقاً
        for (final it in items) {
          final pId = it['productId'] as int;
          final qty = (it['qty'] as int?) ?? 1;
          if (qty <= 0) throw OpFail('كمية الصنف غير صالحة');
          final product = await txn.query('products', where: 'id = ? AND storeId = ? AND active = 1', whereArgs: [pId, storeId]);
          if (product.isEmpty || (product.first['remoteId'] as String?)?.isNotEmpty == true) throw OpFail('الصنف غير متاح لهذا الفرع');
          if (!_tracksStock(product.first)) continue;
          final changed = await txn.rawUpdate(
            'UPDATE products SET stock = stock - ? WHERE id = ? AND storeId = ? AND stock >= ? AND (remoteId IS NULL OR remoteId = ?)',
            [qty, pId, storeId, qty, ''],
          );
          if (changed != 1) throw OpFail('الصنف غير متاح أو كميته غير كافية');
        }
        await txn.insert('cashier_sales', {
          'code': saleCode,
          'cashierId': cashierId,
          'storeId': storeId,
          'customerId': null,
          'amount': amount,
          'fee': 0,
          'saleType': 'CASH',
          'authCodeId': null,
          'createdAt': (at ?? DateTime.now()).toIso8601String(),
        });
        await Ledger.notify(txn, store.first['ownerId'] as int, 'بيع نقدي جديد 💵', 'بيع $saleCode بمبلغ ${Money.fmt(amount, withSymbol: true)} — نقد في الدرج', type: 'pos', at: at);
        return OpResult(true, 'سُجل بيع نقدي $saleCode — ${Money.fmt(amount, withSymbol: true)}', data: {'saleCode': saleCode});
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (e) {
      return OpResult(false, 'تعذر تسجيل البيع');
    }
  }

  /// إيداع المبيعات النقدية في بنك الأمانة (DR 1101 / CR 2101 التاجر)
  /// v16.19 (تدقيق — إصلاح P03): لا إيداع فوق النقد غير المودَع في الدرج —
  /// كان بلا سقف فيمكن للكاشير إيداع أي مبلغ بلا مبيعات فيُضاف للتاجر من العدم.
  Future<OpResult> cashDeposit({required int cashierId, required int storeId, required int amount, DateTime? at}) async {
    if (amount <= 0) return OpResult(false, 'المبلغ غير صالح');
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final store = await txn.query('stores', where: 'id = ?', whereArgs: [storeId]);
        if (store.isEmpty) throw OpFail('المتجر غير موجود');
        final merchantId = store.first['ownerId'] as int;

        // الحد الأقصى = المبيعات النقدية المسجلة (بيع نقدي + الجزء النقدي من
        // المجزأ) − ما أُودع فعلاً — استعلام واحد يمنع التلاعب بالتكرار
        final undepositedRows = await txn.rawQuery('''
          SELECT COALESCE(SUM(cashPart), 0) AS splitCash
          FROM cashier_sales WHERE cashierId = ?''', [cashierId]);
        final splitCash = ((undepositedRows.first['splitCash'] as int?) ?? 0);
        final cashCollected = await txn.rawQuery('''
          SELECT COALESCE(SUM(amount), 0) AS soldCash
          FROM cashier_sales WHERE cashierId = ? AND saleType = 'CASH' ''', [cashierId]);
        final cashSales = ((cashCollected.first['soldCash'] as int?) ?? 0);
        final depositedRows = await txn.rawQuery('''
          SELECT COALESCE(SUM(amount), 0) AS dep
          FROM journal_entries WHERE actorId = ? AND opType = 'CASH_DEPOSIT' AND refType = 'CASH_DEPOSIT' ''', [cashierId]);
        final deposited = ((depositedRows.first['dep'] as int?) ?? 0);
        // المبيعات النقدية = بيع «نقدي» كامل + الجزء النقدي من «مجزأ» (مقدار
        // cashPart نفسه داخل SPLIT؛ عمودا amount/sold تحسب المجموع الكلي فتُستبعد)
        final available = (cashSales + splitCash) - deposited;
        if (available <= 0) {
          throw OpFail('لا يوجد نقد غير مودَع في الدرج — سجّل مبيعات نقدية أولاً');
        }
        if (amount > available) {
          throw OpFail('المبلغ يتجاوز النقد غير المودَع في الدرج (المتاح ${Money.fmt(available, withSymbol: true)})');
        }
        final bank = await txn.query('bank_trust', where: 'currency = ?', whereArgs: ['YER']);
        if (bank.isEmpty) throw OpFail('لا يوجد بنك أمانة مُهيأ');
        await txn.rawUpdate('UPDATE bank_trust SET balance = balance + ? WHERE id = ?', [amount, bank.first['id']]);
        final merchantPocket = await eng.mainPocket(txn, merchantId);
        await Ledger.movePocket(txn, merchantPocket.id, amount);
        await Ledger.entry(txn,
            opType: Ops.cashDeposit,
            note: 'إيداع مبيعات نقدية في بنك الأمانة — ${store.first['name']}',
            currency: 'YER',
            amount: amount,
            actorId: cashierId,
            refType: 'CASH_DEPOSIT',
            refId: storeId,
            at: at,
            lines: [(Acct.trustBanks, 'DEBIT', amount), (Acct.clientCash, 'CREDIT', amount)]);
        await Ledger.notify(txn, merchantId, 'إيداع مبيعات نقدية 🏦', 'أُودع ${Money.fmt(amount, withSymbol: true)} في محفظتك من مبيعات الدرج', type: 'wallet', at: at);
        return OpResult(true, 'أُودع ${Money.fmt(amount, withSymbol: true)} في بنك الأمانة — بقي في الدرج ${Money.fmt(available - amount, withSymbol: true)}');
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (e) {
      return OpResult(false, 'تعذر الإيداع — أعد المحاولة');
    }
  }

  // ==================== الاسترداد بموافقة العميل ====================
  Future<OpResult> requestRefund({required int merchantUserId, required int storeId, required String customerPhone, required int amount, required String note, DateTime? at}) async {
    if (amount <= 0) return OpResult(false, 'المبلغ غير صالح');
    if (note.trim().isEmpty) return OpResult(false, 'اذكر سبب الاسترداد');
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final store = await txn.query('stores', where: 'id = ?', whereArgs: [storeId]);
        if (store.isEmpty || (store.first['ownerId'] as int) != merchantUserId) throw OpFail('لا تملك هذا المتجر');
        final customer = await eng.userByPhone(txn, customerPhone);
        if (customer.role != Roles.client) throw OpFail('المستلم عميل غير صالح');
        await txn.insert('refund_consents', {
          'merchantId': merchantUserId,
          'userId': customer.id,
          'amount': amount,
          'note': note.trim(),
          'status': 'PENDING',
          'createdAt': (at ?? DateTime.now()).toIso8601String(),
        });
        await Ledger.notify(txn, customer.id, 'طلب استرداد ينتظر موافقتك ⏳',
            'يطلب المتجر «${store.first['name']}» إعادة ${Money.fmt(amount, withSymbol: true)} لك — راجع موافقاتي', type: 'refund', at: at);
        return OpResult(true, 'أُرسل طلب الاسترداد — ينتظر موافقة العميل');
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (e) {
      return OpResult(false, 'تعذر إرسال الطلب');
    }
  }

  Future<OpResult> resolveRefund({required int userId, required int consentId, required bool approve, DateTime? at}) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final rows = await txn.query('refund_consents', where: 'id = ?', whereArgs: [consentId]);
        if (rows.isEmpty) throw OpFail('الطلب غير موجود');
        final rc = RefundConsent.fromMap(rows.first);
        if (rc.userId != userId) throw OpFail('هذا الطلب ليس موجهاً لك');
        if (rc.status != 'PENDING') throw OpFail('تمت معالجة الطلب مسبقاً');
        await txn.update('refund_consents', {'status': approve ? 'APPROVED' : 'REJECTED', 'resolvedAt': (at ?? DateTime.now()).toIso8601String()},
            where: 'id = ?', whereArgs: [consentId]);
        if (approve) {
          final merchant = await eng.userById(txn, rc.merchantId);
          final merchantPocket = await eng.mainPocket(txn, rc.merchantId);
          if (merchantPocket.balance < rc.amount) throw OpFail('رصيد التاجر غير كافٍ لتنفيذ الاسترداد');
          final userPocket = await eng.mainPocket(txn, userId);
          await Ledger.movePocket(txn, merchantPocket.id, -rc.amount);
          await Ledger.movePocket(txn, userPocket.id, rc.amount);
          await Ledger.entry(txn,
              opType: Ops.refund,
              note: 'استرداد بموافقة العميل — ${merchant.name}',
              currency: 'YER',
              amount: rc.amount,
              actorId: userId,
              refType: 'REFUND',
              refId: rc.id,
              at: at,
              lines: [(Acct.clientCash, 'DEBIT', rc.amount), (Acct.clientCash, 'CREDIT', rc.amount)]);
          await Ledger.notify(txn, userId, 'تم الاسترداد ✅', 'أُضيف ${Money.fmt(rc.amount, withSymbol: true)} إلى محفظتك من ${merchant.name}', type: 'wallet', at: at);
        }
        await Ledger.notify(txn, rc.merchantId, approve ? 'وافق العميل على الاسترداد ✅' : 'رفض العميل الاسترداد ❌',
            approve ? 'أُعيد ${Money.fmt(rc.amount, withSymbol: true)} إلى العميل من محفظتك' : 'لم يُخصم شيء', type: 'refund', at: at);
        return OpResult(true, approve ? 'نُفذ الاسترداد' : 'رُفض الطلب');
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (e) {
      return OpResult(false, 'تعذر تنفيذ العملية');
    }
  }

  // ==================== العمليات الإدارية ====================
  Future<OpResult> adminApproveMerchant({required int adminId, required int userId, DateTime? at}) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final admin = await eng.userById(txn, adminId);
        if (admin.role != Roles.admin) throw OpFail('للمدير فقط');
        final u = await eng.userById(txn, userId);
        if (u.role != Roles.merchant) throw OpFail('الحساب ليس تاجراً');
        await txn.update('users', {'status': 'ACTIVE'}, where: 'id = ?', whereArgs: [userId]);
        await txn.update('stores', {'status': 'ACTIVE'}, where: 'ownerId = ?', whereArgs: [userId]);
        await Ledger.notify(txn, userId, 'قُبل متجرك 🎉', 'راجعت الإدارة طلبك — متجرك يستقبل الطلبات الآن', type: 'system', at: at);
        return OpResult(true, 'قُبل التاجر ${u.name}');
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (e) {
      return OpResult(false, 'تعذر تنفيذ الموافقة');
    }
  }

  Future<OpResult> adminSetUserStatus({required int adminId, required int userId, required String status}) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final admin = await eng.userById(txn, adminId);
        if (admin.role != Roles.admin) throw OpFail('للمدير فقط');
        final u = await eng.userById(txn, userId);
        if (u.role == Roles.admin) throw OpFail('لا يمكن تعديل حساب مدير');
        if (![UserStatus.active, UserStatus.suspended, UserStatus.pending].contains(status)) throw OpFail('حالة غير صالحة');
        await txn.update('users', {'status': status}, where: 'id = ?', whereArgs: [userId]);
        if (u.role == Roles.merchant) {
          await txn.update('stores', {'status': status == UserStatus.active ? 'ACTIVE' : 'SUSPENDED'}, where: 'ownerId = ?', whereArgs: [userId]);
        }
        await Ledger.notify(txn, userId, status == UserStatus.suspended ? 'أُوقف حسابك' : 'عُود تفعيل حسابك',
            status == UserStatus.suspended ? 'أوقفت الإدارة حسابك — راجع الإدارة' : 'يمكنك استخدام المنصة من جديد',
            type: 'system');
        return OpResult(true, 'حُدثت حالة ${u.name}');
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (e) {
      return OpResult(false, 'تعذر التحديث');
    }
  }

  Future<OpResult> adminVerifyKyc({required int adminId, required int userId}) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final admin = await eng.userById(txn, adminId);
        if (admin.role != Roles.admin) throw OpFail('للمدير فقط');
        final u = await eng.userById(txn, userId);
        await txn.update('users', {'kyc': Kyc.verified}, where: 'id = ?', whereArgs: [userId]);
        await Ledger.notify(txn, userId, 'تم توثيق حسابك ✅', 'ارتفعت حدودك اليومية — أهلاً بمستوى الثقة الأعلى', type: 'system');
        return OpResult(true, 'وُثق حساب ${u.name}');
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (e) {
      return OpResult(false, 'تعذر التوثيق');
    }
  }

  Future<OpResult> adminSetSetting({required int adminId, required String key, required String value}) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final admin = await eng.userById(txn, adminId);
        if (admin.role != Roles.admin) throw OpFail('للمدير فقط');
        if (value.isEmpty) throw OpFail('قيمة فارغة');
        final ex = await txn.query('settings', where: 'key = ?', whereArgs: [key]);
        if (ex.isEmpty) {
          await txn.insert('settings', {'key': key, 'value': value});
        } else {
          await txn.update('settings', {'value': value}, where: 'key = ?', whereArgs: [key]);
        }
        return OpResult(true, 'حُفظ الإعداد');
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (e) {
      return OpResult(false, 'تعذر الحفظ');
    }
  }

  Future<OpResult> adminSanction({required int adminId, required String phone, required String reason, required bool add}) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final admin = await eng.userById(txn, adminId);
        if (admin.role != Roles.admin) throw OpFail('للمدير فقط');
        if (add) {
          await txn.insert('sanctions', {'phone': phone.trim(), 'reason': reason.trim(), 'active': 1, 'createdBy': adminId, 'createdAt': Dates.nowIso()});
        } else {
          await txn.update('sanctions', {'active': 0}, where: 'phone = ?', whereArgs: [phone.trim()]);
        }
        return OpResult(true, add ? 'أُضيف الرقم للعقوبات' : 'رُفع القيد عن الرقم');
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (e) {
      return OpResult(false, 'تعذر التنفيذ');
    }
  }

  /// تسديد المنصة للمزود الحقيقي من أمانة المزودين
  Future<OpResult> adminProviderSettle({required int adminId, required int providerId, required int amount, DateTime? at}) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final admin = await eng.userById(txn, adminId);
        if (admin.role != Roles.admin) throw OpFail('للمدير فقط');
        final prov = await txn.query('bill_providers', where: 'id = ?', whereArgs: [providerId]);
        if (prov.isEmpty) throw OpFail('المزود غير موجود');
        if (amount <= 0) throw OpFail('المبلغ غير صالح');
        final bank = await txn.query('bank_trust', where: 'currency = ?', whereArgs: ['YER']);
        if (bank.isEmpty) throw OpFail('لا يوجد بنك أمانة مُهيأ');
        final n = await txn.rawUpdate('UPDATE bank_trust SET balance = balance - ? WHERE id = ? AND balance - ? >= 0', [amount, bank.first['id'], amount]);
        if (n != 1) throw OpFail('رصيد بنك الأمانة غير كافٍ للتسديد');
        await Ledger.entry(txn,
            opType: Ops.providerSettle,
            note: 'تسديد المنصة للمزود ${prov.first['name']}',
            currency: 'YER',
            amount: amount,
            actorId: adminId,
            refType: 'PROVIDER',
            refId: providerId,
            at: at,
            lines: [(Acct.providerEscrow, 'DEBIT', amount), (Acct.trustBanks, 'CREDIT', amount)]);
        return OpResult(true, 'سُدد للمزود ${prov.first['name']}: ${Money.fmt(amount, withSymbol: true)}');
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (e) {
      return OpResult(false, 'تعذر التسديد');
    }
  }

  // ==================== مراحل التوصيل الذكية (الكابتن) ====================
  Future<OpResult> driverUpdateStage({required int riderId, required int orderId, required String stage, DateTime? at}) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final rows = await txn.query('orders', where: 'id = ?', whereArgs: [orderId]);
        if (rows.isEmpty) throw OpFail('الطلب غير موجود');
        final o = Order.fromMap(rows.first);
        if (o.riderId != riderId) throw OpFail('هذه المهمة مسندة لكابتن آخر');
        if (o.status != OrderStatus.inDelivery) throw OpFail('لا يمكن تحديث رحلة ليست قيد التوصيل');
        const transitions = <String, List<String>>{
          'HEADING_TO_STORE': ['ARRIVED_STORE'],
          'ARRIVED_STORE': ['PICKED_UP'],
          'PICKED_UP': ['HEADING_TO_CLIENT'],
          'HEADING_TO_CLIENT': ['ARRIVED_CLIENT'],
          'ARRIVED_CLIENT': [],
          'ISSUE_REPORTED': ['ARRIVED_CLIENT', 'HEADING_TO_STORE'],
        };
        final currentStage = o.stage.toUpperCase();
        final nextStage = stage.toUpperCase();
        if (!transitions.containsKey(nextStage) ||
            (nextStage != currentStage && !(transitions[currentStage] ?? const <String>[]).contains(nextStage))) {
          throw OpFail('لا يمكن الانتقال من $currentStage إلى $nextStage');
        }

        final updates = <String, Object?>{
          'stage': nextStage,
          'updatedAt': (at ?? DateTime.now()).toIso8601String(),
        };
        if (nextStage == 'PICKED_UP') {
          updates['pickedUpAt'] = (at ?? DateTime.now()).toIso8601String();
        }
        await txn.update('orders', updates, where: 'id = ?', whereArgs: [orderId]);

        String msg = '';
        if (nextStage == 'ARRIVED_STORE') msg = 'وصل الكابتن إلى المتجر لاستلام طلبك 🏪';
        if (nextStage == 'PICKED_UP') msg = 'استلم الكابتن طلبك وهو في الطريق إليك 📦';
        if (nextStage == 'HEADING_TO_CLIENT') msg = 'الكابتن متوجه لموقعك الآن 🛵';
        if (nextStage == 'ARRIVED_CLIENT') msg = 'وصل الكابتن لموقعك! افتح تفاصيل الطلب لعرض رمز الاستلام السري عند استلامك الفعلي. 📍';

        if (msg.isNotEmpty) {
          await Ledger.notify(txn, o.customerId, 'تحديث التوصيل 🛵', msg, type: 'order', at: at);
        }
        return OpResult(true, 'تم تحديث المرحلة بنجاح');
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (_) {
      return OpResult(false, 'تعذر تحديث مرحلة التوصيل');
    }
  }

  // ==================== شاشة المطبخ والتحضير (KDS للتاجر) ====================
  Future<OpResult> merchantSetKitchenStage({required int merchantUserId, required int orderId, required String stage, DateTime? at}) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final rows = await txn.query('orders', where: 'id = ?', whereArgs: [orderId]);
        if (rows.isEmpty) throw OpFail('الطلب غير موجود');
        final o = Order.fromMap(rows.first);
        final isOwner = o.merchantId == merchantUserId;
        final isStaff = (await txn.query('merchant_roles', where: 'storeId = ? AND userId = ?', whereArgs: [o.storeId, merchantUserId])).isNotEmpty;
        if (!isOwner && !isStaff) throw OpFail('لا تملك صلاحية على هذا الطلب');

        await txn.update('orders', {'stage': stage, 'updatedAt': (at ?? DateTime.now()).toIso8601String()}, where: 'id = ?', whereArgs: [orderId]);

        String msg = stage == 'PREPARING' ? 'طلبك قيد التحضير في المطبخ الآن 🍳' : 'طلبك جاهز للتسليم للكابتن 🛍️';
        await Ledger.notify(txn, o.customerId, 'تحديث التحضير', msg, type: 'order', at: at);
        if (o.riderId != null) {
          await Ledger.notify(txn, o.riderId!, 'جاهزية الطلب', 'طلب ${o.code} $msg', type: 'order', at: at);
        }
        return OpResult(true, 'تم تحديث حالة التحضير');
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (_) {
      return OpResult(false, 'تعذر تحديث التحضير');
    }
  }

  // ==================== تقييم الطلب من العميل ====================
  Future<OpResult> clientRateOrder({required int customerId, required int orderId, required double rating, String? review}) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final rows = await txn.query('orders', where: 'id = ?', whereArgs: [orderId]);
        if (rows.isEmpty) throw OpFail('الطلب غير موجود');
        final o = Order.fromMap(rows.first);
        if (o.customerId != customerId) throw OpFail('غير مصرح بتقييم هذا الطلب');
        if (o.status != OrderStatus.delivered) throw OpFail('يمكن تقييم الطلب بعد استلامه فقط');

        await txn.update('orders', {
          'clientRating': rating,
          'clientReview': review?.trim(),
        }, where: 'id = ?', whereArgs: [orderId]);

        // تحديث متوسط تقييم المتجر
        final allRatings = await txn.rawQuery('SELECT AVG(clientRating) as avgR FROM orders WHERE storeId = ? AND clientRating IS NOT NULL', [o.storeId]);
        final avg = (allRatings.first['avgR'] as num?)?.toDouble() ?? rating;
        await txn.update('stores', {'rating': double.parse(avg.toStringAsFixed(1))}, where: 'id = ?', whereArgs: [o.storeId]);

        return OpResult(true, 'شكراً لمشاركتك تقييمك! ⭐');
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (_) {
      return OpResult(false, 'تعذر حفظ التقييم');
    }
  }

  // ==================== إدارة ورديات الكاشير (Shift & Z-Report) ====================
  Future<OpResult> posOpenShift({required int cashierId, required int storeId, required int openingFloat}) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final existing = await txn.query('pos_shifts', where: "cashierId = ? AND status = 'OPEN'", whereArgs: [cashierId]);
        if (existing.isNotEmpty) throw OpFail('لديك وردية مفتوحة بالفعل — أغلقها أولاً');

        final id = await txn.insert('pos_shifts', {
          'cashierId': cashierId,
          'storeId': storeId,
          'openingFloat': openingFloat,
          'status': 'OPEN',
          'openedAt': DateTime.now().toIso8601String(),
        });
        return OpResult(true, 'تم فتح الوردية بنجاح — رصيد الدرج الابتدائي ${Money.fmt(openingFloat, withSymbol: true)}', data: {'shiftId': id});
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (_) {
      return OpResult(false, 'تعذر فتح الوردية');
    }
  }

  Future<OpResult> posCloseShift({required int cashierId, required int shiftId, required int closingCash, String? notes}) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final rows = await txn.query('pos_shifts', where: 'id = ? AND cashierId = ?', whereArgs: [shiftId, cashierId]);
        if (rows.isEmpty) throw OpFail('الوردية غير موجودة');
        final shift = PosShift.fromMap(rows.first);
        if (shift.status == 'CLOSED') throw OpFail('هذه الوردية مغلقة مسبقاً');

        // v16.19 (تدقيق — إصلاح P07): المتوقع = العهدة + بيع «نقدي» (amount) +
        // الجزء النقدي من «مجزأ» (cashPart وحده — amount للمجزأ هو الإجمالي
        // الكلي فيُجمع مرة واحدة لا مرتين). كان يفحص CASH فقط فيظهر عجز وهمي.
        final sales = await txn.rawQuery('''
          SELECT
            COALESCE(SUM(CASE WHEN saleType = 'CASH' THEN amount ELSE 0 END), 0) AS cashTotal,
            COALESCE(SUM(CASE WHEN saleType = 'SPLIT' THEN cashPart ELSE 0 END), 0) AS splitCash
          FROM cashier_sales
          WHERE cashierId = ? AND createdAt >= ?
        ''', [cashierId, shift.openedAt]);
        final cashSales = (sales.first['cashTotal'] as int?) ?? 0;
        final splitCashPart = (sales.first['splitCash'] as int?) ?? 0;
        final expectedCash = shift.openingFloat + cashSales + splitCashPart;
        final variance = closingCash - expectedCash;

        await txn.update('pos_shifts', {
          'closingCash': closingCash,
          'expectedCash': expectedCash,
          'status': 'CLOSED',
          'notes': notes ?? (variance == 0 ? 'ميزان سليم بلا عجز' : (variance > 0 ? 'فائض ${Money.fmt(variance)}' : 'عجز ${Money.fmt(variance.abs())}')),
          'closedAt': DateTime.now().toIso8601String(),
        }, where: 'id = ?', whereArgs: [shiftId]);

        return OpResult(true, 'تم إغلاق الوردية (Z-Report) — النقد المقفل: ${Money.fmt(closingCash, withSymbol: true)}', data: {
          'openingFloat': shift.openingFloat,
          'cashSales': cashSales,
          'splitCashPart': splitCashPart,
          'expectedCash': expectedCash,
          'closingCash': closingCash,
          'variance': variance,
        });
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (_) {
      return OpResult(false, 'تعذر إغلاق الوردية');
    }
  }

  Future<PosShift?> posCurrentShift(int cashierId) async {
    final d = await db;
    final rows = await d.query('pos_shifts', where: "cashierId = ? AND status = 'OPEN'", whereArgs: [cashierId], orderBy: 'id DESC', limit: 1);
    if (rows.isEmpty) return null;
    return PosShift.fromMap(rows.first);
  }

  // ==================== تعليق الطلبات في الكاشير (Park / Hold Orders) ====================
  Future<OpResult> posParkOrder({required int cashierId, required int storeId, String? customerPhone, required String label, required int total, required String itemsJson}) async {
    final d = await db;
    final id = await d.insert('pos_held_orders', {
      'cashierId': cashierId,
      'storeId': storeId,
      'customerPhone': customerPhone,
      'label': label,
      'total': total,
      'itemsJson': itemsJson,
      'createdAt': DateTime.now().toIso8601String(),
    });
    return OpResult(true, 'تم تعليق الطلب «$label» بنجاح', data: {'id': id});
  }

  Future<List<PosHeldOrder>> posHeldOrders(int cashierId) async {
    final d = await db;
    final rows = await d.query('pos_held_orders', where: 'cashierId = ?', whereArgs: [cashierId], orderBy: 'id DESC');
    return rows.map(PosHeldOrder.fromMap).toList();
  }

  Future<void> posDeleteHeldOrder(int id) async {
    final d = await db;
    await d.delete('pos_held_orders', where: 'id = ?', whereArgs: [id]);
  }

  // ==================== كوبونات الخصم ====================
  Future<OpResult> applyCoupon({required String code, required int cartTotal, int? storeId}) async {
    final d = await db;
    final rows = await d.query('coupons', where: 'code = ? AND active = 1', whereArgs: [code.trim().toUpperCase()]);
    if (rows.isEmpty) return OpResult(false, 'كود الخصم غير صحيح أو منتهي الصلاحية');
    final c = Coupon.fromMap(rows.first);
    if (c.storeId != null && storeId != null && c.storeId != storeId) {
      return OpResult(false, 'هذا الكود مخصص لمتجر آخر');
    }
    if (cartTotal < c.minOrder) {
      return OpResult(false, 'الحد الأدنى للطلب لتفعيل هذا الكود هو ${Money.fmt(c.minOrder, withSymbol: true)}');
    }
    int discount = (cartTotal * c.discountPercent ~/ 100);
    if (discount > c.maxDiscount) discount = c.maxDiscount;
    return OpResult(true, 'تم تطبيق الخصم بنجاح! 🎉', data: {'discount': discount, 'percent': c.discountPercent, 'code': c.code});
  }

  Future<OpResult> createCoupon({required String code, int? storeId, required int discountPercent, int maxDiscount = 500000, int minOrder = 0}) async {
    final d = await db;
    try {
      await d.insert('coupons', {
        'code': code.trim().toUpperCase(),
        'storeId': storeId,
        'discountPercent': discountPercent,
        'maxDiscount': maxDiscount,
        'minOrder': minOrder,
        'active': 1,
        'usedCount': 0,
        'createdAt': DateTime.now().toIso8601String(),
      });
      return OpResult(true, 'تم إنشاء الكوبون $code بنجاح');
    } catch (_) {
      return OpResult(false, 'الكود موجود مسبقاً أو غير صالح');
    }
  }

  // ==================== سجل التدقيق الأمني (Audit Logs) ====================
  Future<void> logAudit({DatabaseExecutor? executor, int? actorId, required String action, required String details}) async {
    try {
      final exec = executor ?? (await db);
      await exec.insert('audit_logs', {
        'actorId': actorId,
        'action': action,
        'details': details,
        'createdAt': DateTime.now().toIso8601String(),
      });
    } catch (_) {}
  }

  // ==================== إعادة إسناد السائق (برج المراقبة) ====================
  Future<OpResult> adminReassignDriver({required int adminId, required int orderId, required int newRiderId}) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final admin = await eng.userById(txn, adminId);
        if (admin.role != Roles.admin) throw OpFail('غير مصرح');
        final rider = await eng.userById(txn, newRiderId);
        if (rider.role != Roles.driver) throw OpFail('المستخدم ليس سائقاً');
        final ordRows = await txn.query('orders', where: 'id = ?', whereArgs: [orderId]);
        if (ordRows.isEmpty) throw OpFail('الطلب غير موجود');
        final ord = Order.fromMap(ordRows.first);
        await txn.update('orders', {
          'riderId': newRiderId,
          'status': OrderStatus.inDelivery,
          'stage': 'HEADING_TO_STORE',
          'updatedAt': Dates.nowIso(),
        }, where: 'id = ?', whereArgs: [orderId]);
        await logAudit(executor: txn, actorId: adminId, action: 'REASSIGN_DRIVER', details: 'إعادة إسناد الطلب ${ord.code} للكابتن ${rider.name}');
        await Ledger.notify(txn, newRiderId, 'مهمة توصيل جديدة (إداري) 🛵', 'تم إسناد الطلب ${ord.code} لك بواسطة برج المراقبة', type: 'order');
        return OpResult(true, 'تم إسناد الطلب للكابتن ${rider.name} بنجاح');
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (_) {
      return OpResult(false, 'تعذر إعادة إسناد السائق');
    }
  }

  // ==================== إسناد سائق يدوياً من التاجر ====================
  Future<OpResult> merchantAssignDriver({required int merchantUserId, required int orderId, required int driverUserId, DateTime? at}) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final driver = await eng.userById(txn, driverUserId);
        if (driver.role != Roles.driver) throw OpFail('المستخدم المختار ليس سائقاً مسجلاً');
        final ordRows = await txn.query('orders', where: 'id = ?', whereArgs: [orderId]);
        if (ordRows.isEmpty) throw OpFail('الطلب غير موجود');
        final ord = Order.fromMap(ordRows.first);
        final store = await txn.query('stores', where: 'id = ?', whereArgs: [ord.storeId]);
        if (store.isEmpty || (store.first['ownerId'] as int) != merchantUserId) {
          throw OpFail('لا تملك صلاحية إسناد سائق لهذا الطلب');
        }
        if (ord.status == OrderStatus.delivered || ord.status == OrderStatus.cancelled) {
          throw OpFail('لا يمكن تعيين سائق لطلب مسلَّم أو ملغي');
        }
        await txn.update('orders', {
          'riderId': driverUserId,
          'status': OrderStatus.inDelivery,
          'stage': 'HEADING_TO_STORE',
          'updatedAt': (at ?? DateTime.now()).toIso8601String(),
        }, where: 'id = ?', whereArgs: [orderId]);
        await Ledger.notify(txn, driverUserId, 'مهمة توصيل جديدة 🛵', 'طلب ${ord.code} من متجر ${store.first['name']} بانتظارك للاستلام', type: 'order', at: at);
        await Ledger.notify(txn, ord.customerId, 'طلبك مع السائق 🛵', 'السائق ${driver.name} استلم طلبك ${ord.code} وهو في طريقه إليك', type: 'order', at: at);
        return OpResult(true, 'تم إسناد الطلب ${ord.code} للكابتن ${driver.name}');
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (_) {
      return OpResult(false, 'تعذر إسناد السائق للطلب');
    }
  }

  // ==================== إلغاء واسترداد التاجر للطلب ====================
  Future<OpResult> merchantCancelOrder({required int merchantUserId, required int orderId, DateTime? at}) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final ordRows = await txn.query('orders', where: 'id = ?', whereArgs: [orderId]);
        if (ordRows.isEmpty) throw OpFail('الطلب غير موجود');
        final o = Order.fromMap(ordRows.first);
        final store = await txn.query('stores', where: 'id = ?', whereArgs: [o.storeId]);
        if (store.isEmpty || (store.first['ownerId'] as int) != merchantUserId) {
          throw OpFail('لا تملك صلاحية إلغاء هذا الطلب');
        }
        if (o.status == OrderStatus.delivered) throw OpFail('لا يمكن إلغاء طلب تم تسليمه');
        if (o.status == OrderStatus.cancelled) throw OpFail('الطلب ملغى بالفعل');

        final n = await txn.rawUpdate("UPDATE orders SET status = 'CANCELLED', updatedAt = ? WHERE id = ? AND status != 'DELIVERED' AND status != 'CANCELLED'",
            [(at ?? DateTime.now()).toIso8601String(), orderId]);
        if (n != 1) throw OpFail('تعذر الإلغاء — حالة الطلب تغيرت');

        // إرجاع المخزون
        final items = await txn.query('order_items', where: 'orderId = ?', whereArgs: [orderId]);
        for (final it in items) {
          // v16.23: بند التشكيلة يُرجع لمخزون تشكيلته أيضاً — خصم الدفع أنقص
          // عدّادي التشكيلة والمنتج معاً فالإرجاع يعيدهما معاً، وإلا انكسر
          // ثابت «إجمالي المنتج = مجموع التشكيلات» بعد أول إلغاء
          final vid = (it['variantId'] as int?) ?? 0;
          if (vid > 0) {
            await txn.rawUpdate('UPDATE product_variants SET stockSteps = stockSteps + ? WHERE id = ? AND active = 1', [it['qty'], vid]);
          }
          await txn.rawUpdate('UPDATE products SET stock = stock + ? WHERE id = ?', [it['qty'], it['productId']]);
        }

        if (o.paymentMethod == 'WALLET') {
          // استرداد أموال العميل من أمانات المنصة (2105 -> 2101)
          final pocket = await eng.mainPocket(txn, o.customerId);
          await Ledger.movePocket(txn, pocket.id, o.total + o.deliveryFee);
          await Ledger.entry(txn,
              opType: Ops.refund,
              note: 'استرداد مبلغ الطلب ${o.code} بإلغاء من المتجر',
              currency: 'YER',
              amount: o.total + o.deliveryFee,
              actorId: merchantUserId,
              refType: 'ORDER',
              refId: o.id,
              at: at,
              lines: [
                (Acct.merchantEscrow, 'DEBIT', o.total),
                if (o.deliveryFee > 0) (Acct.logisticsEscrow, 'DEBIT', o.deliveryFee),
                (Acct.clientCash, 'CREDIT', o.total + o.deliveryFee),
              ]);
        }
        await Ledger.notify(txn, o.customerId, 'أُلغي طلبك من المتجر ❌', 'الطلب ${o.code} ألغاه المتجر — استُردت قيمته كاملة إلى محفظتك', type: 'order', at: at);
        return OpResult(true, 'أُلغي الطلب ${o.code} واستُردت قيمته للمشتري وأُعيد المخزون');
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (_) {
      return OpResult(false, 'تعذر إلغاء الطلب');
    }
  }

  // ==================== تزويد المخزون ====================
  Future<OpResult> restockProduct({required int merchantUserId, required int productId, required int addQty}) async {
    if (addQty <= 0) return OpResult(false, 'كمية التوريد غير صالحة');
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final rows = await txn.query('products', where: 'id = ?', whereArgs: [productId]);
        if (rows.isEmpty) throw OpFail('المنتج غير موجود');
        final p = rows.first;
        final storeId = p['storeId'] as int;
        final storeRows = await txn.query('stores', where: 'id = ?', whereArgs: [storeId]);
        if (storeRows.isEmpty || (storeRows.first['ownerId'] as int) != merchantUserId) {
          throw OpFail('غير مصرح لك بتعديل هذا المنتج');
        }
        if ((p['remoteId'] as String?)?.isNotEmpty == true || (storeRows.first['remoteId'] as String?)?.isNotEmpty == true) throw OpFail('استخدم المخزون المتصل');
        await txn.rawUpdate('UPDATE products SET stock = stock + ? WHERE id = ?', [addQty, productId]);
        return OpResult(true, 'تم تزويد المخزون بـ $addQty بنجاح ✅');
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (_) {
      return OpResult(false, 'تعذر تزويد المخزون');
    }
  }

  // ==================== تسوية وتوريد نقد الكابتن للتاجر ====================
  Future<OpResult> driverSettleCash({
    required int driverId,
    required int storeId,
    required int amount,
    int orderCount = 1,
    String? note,
    DateTime? at,
  }) async {
    if (amount <= 0) return OpResult(false, 'المبلغ غير صالح');
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final driver = await eng.userById(txn, driverId);
        final storeRows = await txn.query('stores', where: 'id = ?', whereArgs: [storeId]);
        if (storeRows.isEmpty) throw OpFail('المتجر غير موجود');
        final store = storeRows.first;
        final merchantId = store['ownerId'] as int;

        final now = (at ?? DateTime.now()).toIso8601String();
        await txn.insert('driver_settlements', {
          'driverId': driverId,
          'storeId': storeId,
          'cashAmount': amount,
          'orderCount': orderCount,
          'status': 'CONFIRMED',
          'settledAt': now,
        });

        // إصلاح مطابقة الأمانة: النقد حُقي سلفاً على بنوك الأمانة (1101) في قيد
        // التسليم النقدي نفسه — إقيد توريد الكابتن مرة ثانية كان يضاعف النقد
        // الورقي خارج كل التغطية ويفسد تطابق الأمانة. التوريد هنا تسجيل
        // تعاقدي/إشعاري فقط بلا قيد مالي.

        await Ledger.notify(txn, merchantId, 'توريد نقد توصيل 💵',
            'استلمت المنصة توريد نقد بمبلغ ${Money.fmt(amount, withSymbol: true)} من الكابتن ${driver.name}',
            type: 'driver', at: at);
        await Ledger.notify(txn, driverId, 'تم توريد النقد بنجاح ✅',
            'تم تسجيل توريد ${Money.fmt(amount, withSymbol: true)} لمتجر ${store['name']}',
            type: 'driver', at: at);

        return OpResult(true, 'تم توريد ${Money.fmt(amount, withSymbol: true)} بنجاح وتم تأكيد التسوية ✅');
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (_) {
      return OpResult(false, 'تعذر إتمام التوريد — أعد المحاولة');
    }
  }

  // ==================== بلاغ تعثر التوصيل ====================
  Future<OpResult> reportDeliveryIssue({
    required int riderId,
    required int orderId,
    required String reason,
    DateTime? at,
  }) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final rows = await txn.query('orders', where: 'id = ?', whereArgs: [orderId]);
        if (rows.isEmpty) throw OpFail('الطلب غير موجود');
        final o = Order.fromMap(rows.first);
        if (o.riderId != riderId) throw OpFail('هذا الطلب ليس مسنداً إليك');
        if (o.status != OrderStatus.inDelivery) throw OpFail('الطلب ليس قيد التوصيل');
        if (reason.trim().isEmpty || reason.trim().length > 400) throw OpFail('اكتب سبباً صالحاً للبلاغ');
        if (o.stage == 'ISSUE_REPORTED') return OpResult(true, 'تم تسجيل البلاغ مسبقاً');


        await txn.update('orders', {
          'stage': 'ISSUE_REPORTED',
          'updatedAt': (at ?? DateTime.now()).toIso8601String(),
        }, where: 'id = ?', whereArgs: [orderId]);

        await txn.insert('disputes', {
          'orderId': orderId,
          'complainantUserId': riderId,
          'respondentUserId': o.customerId,
          'reason': 'بلاغ تعثر تسليم: $reason',
          'amount': o.total,
          'status': 'OPEN',
          'createdAt': (at ?? DateTime.now()).toIso8601String(),
        });

        await Ledger.notify(txn, o.merchantId, '⚠️ بلاغ تعثر توصيل',
            'أبلغ الكابتن عن مشكلة في توصيل الطلب ${o.code}: $reason',
            type: 'order', at: at);

        return OpResult(true, 'تم رفع البلاغ لإدارة العمليات والمتجر بنجاح');
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (_) {
      return OpResult(false, 'تعذر رفع البلاغ');
    }
  }

  // ==================== نقطة البيع المتقدمة (دفع مجزأ: كاش + محفظة + كوبون) ====================
  Future<OpResult> posSplitPayment({
    required int cashierId,
    required int storeId,
    required int cashAmount,
    required int walletAmount,
    String? authCode,
    String? customerPhone,
    int? customerId,
    required List<Map<String, dynamic>> items,
    String? couponCode,
    int discountAmount = 0,
    String orderType = 'DINE_IN',
    int? tableNumber,
    DateTime? at,
  }) async {
    final totalPaid = cashAmount + walletAmount + discountAmount;
    if (totalPaid <= 0) return OpResult(false, 'إجمالي الفاتورة غير صالح');
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final cashier = await eng.userById(txn, cashierId);
        final storeRows = await txn.query('stores', where: 'id = ?', whereArgs: [storeId]);
        if (storeRows.isEmpty) throw OpFail('المتجر غير موجود');
        final store = storeRows.first;
        if ((store['remoteId'] as String?)?.isNotEmpty == true) throw OpFail('الفرع الخادمي يتطلب البيع عبر الخادم');
        final roles = await txn.query('merchant_roles', where: 'storeId = ? AND userId = ?', whereArgs: [storeId, cashierId]);
        if (roles.isEmpty && store['ownerId'] != cashierId) throw OpFail('لست كاشيراً في هذا المتجر');
        final merchantId = store['ownerId'] as int;

        User? customer;
        if (walletAmount > 0) {
          if (customerPhone == null && customerId == null) {
            throw OpFail('يرجى تحديد هاتف العميل للدفع من المحفظة');
          }
          if (customerId != null) {
            customer = await eng.userById(txn, customerId);
          } else {
            customer = await eng.userByPhone(txn, customerPhone!);
          }
          if (customer.role != Roles.client) throw OpFail('الخصم من المحفظة لعملاء المنصة فقط');
          if (!customer.isActive) throw OpFail('حساب العميل غير نشط');

          // v16.19 (تدقيق — إصلاح P05): أي خصم من محفظة العميل يتطلب رمز تفويض
          // صالحاً — كان الرمز اختيارياً فإذا غاب خُصم المبلغ بلا موافقة العميل
          // (الواجهة تطلب 6 خانات لكن المحرك كان يقبل الفراغ).
          final cleanCode = (authCode ?? '').trim();
          if (cleanCode.length != 6) {
            throw OpFail('الخصم من المحفظة يتطلب رمز تفويض العميل المكوّن من 6 أرقام');
          }
          final codeRows = await txn.query('pos_auth_codes',
              where: 'userId = ? AND code = ? AND usedAt IS NULL AND expiresAt > ?',
              whereArgs: [customer.id, cleanCode, Dates.nowIso()]);
          if (codeRows.isEmpty) throw OpFail('رمز التفويض غير صالح أو منتهي');
          final authAmount = (codeRows.first['amount'] as int?) ?? 0;
          if (walletAmount > authAmount) throw OpFail('المبلغ يتجاوز سقف التفويض (${Money.fmt(authAmount, withSymbol: true)})');
          await txn.update('pos_auth_codes', {'usedAt': (at ?? DateTime.now()).toIso8601String()}, where: 'id = ?', whereArgs: [codeRows.first['id']]);

          final pocket = await eng.mainPocket(txn, customer.id);
          if (pocket.balance < walletAmount) throw OpFail('رصيد المحفظة غير كافٍ');
          await Ledger.movePocket(txn, pocket.id, -walletAmount);
        }

        // خصم المخزون
        for (final it in items) {
          final pId = it['productId'] as int;
          final qty = (it['qty'] as int?) ?? 1;
          if (qty <= 0) throw OpFail('كمية الصنف غير صالحة');
          final product = await txn.query('products', where: 'id = ? AND storeId = ? AND active = 1', whereArgs: [pId, storeId]);
          if (product.isEmpty || (product.first['remoteId'] as String?)?.isNotEmpty == true) throw OpFail('الصنف غير متاح لهذا الفرع');
          if (!_tracksStock(product.first)) continue;
          final changed = await txn.rawUpdate(
            'UPDATE products SET stock = stock - ? WHERE id = ? AND storeId = ? AND stock >= ? AND (remoteId IS NULL OR remoteId = ?)',
            [qty, pId, storeId, qty, ''],
          );
          if (changed != 1) throw OpFail('الصنف غير متاح أو كميته غير كافية');
        }

        final s = await eng.settings(txn);
        final feeBps = int.tryParse(s[SettingsKeys.posFeeBps] ?? '') ?? 150;
        final fee = (walletAmount > 0) ? (walletAmount * feeBps ~/ 10000) : 0;
        final netMerchant = (walletAmount > 0) ? (walletAmount - fee) : 0;
        final merchantPocket = await eng.mainPocket(txn, merchantId);

        if (netMerchant > 0) {
          await Ledger.movePocket(txn, merchantPocket.id, netMerchant);
          await txn.rawUpdate('UPDATE stores SET balance = balance + ? WHERE id = ?', [netMerchant, storeId]);
        }

        final saleCode = await Ledger.nextCode(txn, SettingsKeys.saleCounter, 'POS');
        final now = (at ?? DateTime.now()).toIso8601String();

        // v16.19 (تدقيق — إصلاح P07): الجزء النقدي من المجزأ يُسجَّل في العمود
        // cashPart بلا أي قيد نقدي لحظة البيع (كما البيع النقدي تماماً) — كان
        // يُقيد فوراً في الدفتر ثم يُقيد مرة ثانية عند إيداع الدرج (ازدواج).
        await txn.insert('cashier_sales', {
          'code': saleCode,
          'cashierId': cashierId,
          'storeId': storeId,
          'customerId': customer?.id,
          'amount': totalPaid,
          'fee': fee,
          'saleType': walletAmount > 0 && cashAmount > 0 ? 'SPLIT' : (walletAmount > 0 ? 'DIGITAL' : 'CASH'),
          'authCodeId': null,
          'cashPart': cashAmount,
          'createdAt': now,
        });

        if (walletAmount > 0) {
          await Ledger.entry(txn,
            opType: Ops.cashierSale,
            note: 'نقطة بيع $saleCode — محفظة: ${Money.fmt(walletAmount, withSymbol: true)}',
            currency: 'YER',
            amount: walletAmount,
            actorId: cashierId,
            refType: 'SALE',
            at: at,
            lines: [
              (Acct.clientCash, 'DEBIT', walletAmount),
              // إصلاح مطابقة الأمانة: نصيب التاجر مباشرة من 2101 (كان يتراكم في 2103 دون تحرير)
              (Acct.clientCash, 'CREDIT', netMerchant),
              if (fee > 0) (Acct.treasury, 'CREDIT', fee),
            ],
          );
        }

        // v16.19 (تدقيق — إصلاح P07): الجزء النقدي من المجزأ لا يُقيد لحظة البيع —
        // النقد يبقى في درج الكاشير (كما البيع النقدي تماماً) ويُقيد مرة واحدة
        // عند إيداعه في بنك الأمانة. كان يُقيد هنا ثم مرة ثانية عند الإيداع فازدوج.

        if (couponCode != null && couponCode.isNotEmpty) {
          await txn.rawUpdate('UPDATE coupons SET usedCount = usedCount + 1 WHERE code = ?', [couponCode.toUpperCase()]);
        }

        return OpResult(true, 'تمت عملية البيع بنجاح — فاتورة #$saleCode', data: {
          'saleCode': saleCode,
          'total': totalPaid,
          'cash': cashAmount,
          'wallet': walletAmount,
          'discount': discountAmount,
          'tableNumber': tableNumber,
          'orderType': orderType,
          'storeName': store['name'],
          'cashierName': cashier.name,
          'date': now,
        });
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (e) {
      return OpResult(false, 'تعذر إتمام عملية البيع — $e');
    }
  }

  // ==================== سحب أرباح التاجر للبنك ====================
  Future<OpResult> requestStorePayout({
    required int merchantId,
    required int storeId,
    required int amountMinor,
    required String bankName,
    required String iban,
    String payoutMethod = 'BANK',
    String currency = 'YER',
    DateTime? at,
  }) async {
    if (amountMinor <= 0) return OpResult(false, 'المبلغ غير صالح');
    if (bankName.trim().isEmpty || iban.trim().isEmpty) return OpResult(false, 'يرجى إدخال اسم البنك ورقم الحساب/الآيبان/المحفظة');
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final sRows = await txn.query('stores', where: 'id = ?', whereArgs: [storeId]);
        if (sRows.isEmpty) throw OpFail('المتجر غير موجود');
        final isOwner = (sRows.first['ownerId'] as int) == merchantId;
        if (!isOwner) {
          final permRows = await txn.query('merchant_roles',
              where: 'storeId = ? AND userId = ?', whereArgs: [storeId, merchantId]);
          final canSettle = permRows.isNotEmpty && (permRows.first['canSettlement'] == 1);
          if (!canSettle) {
            throw OpFail('لست مالكاً للمتجر ولا تملك صلاحية التسوية وسحب الأرباح');
          }
        }
        final storeBal = (sRows.first['balance'] as int?) ?? 0;
        final pocket = await eng.mainPocket(txn, merchantId);
        if (storeBal < amountMinor && pocket.balance < amountMinor) {
          throw OpFail('رصيد الفرع التشغيلي والمحفظة غير كافٍ لسحب هذا المبلغ');
        }

        final now = (at ?? DateTime.now()).toIso8601String();
        final id = await txn.insert('store_payout_requests', {
          'storeId': storeId,
          'merchantUserId': merchantId,
          'amount': amountMinor,
          'currency': currency,
          'bankName': bankName.trim(),
          'accountIban': iban.trim(),
          'payoutMethod': payoutMethod,
          'status': 'PENDING',
          'createdAt': now,
        });

        final methodLabel = payoutMethod == 'WALLET' ? 'المحفظة الإلكترونية' : (payoutMethod == 'AGENT' ? 'وكيل الصرافة' : 'الحساب البنكي');
        await Ledger.notify(txn, merchantId, 'طلب تسوية وسحب أرباح 🏦',
            'تم استلام طلبك لسحب ${Money.fmt(amountMinor, withSymbol: true)} عبر $methodLabel ($bankName)، قيد التدقيق الإداري',
            type: 'payout', at: at);

        return OpResult(true, 'تم تقديم طلب السحب بنجاح برقم #$id', data: {'id': id});
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (_) {
      return OpResult(false, 'تعذر تقديم طلب السحب');
    }
  }

  // ==================== سداد الموردين B2B (تاجر لتاجر) ====================
  Future<OpResult> b2bPay({
    required int fromMerchantId,
    required String toPhone,
    required int amount,
    String? note,
    bool preview = false,
  }) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        if (amount <= 0) throw OpFail('المبلغ يجب أن يكون أكبر من صفر');
        final target = await txn.query('users', where: 'phone = ?', whereArgs: [toPhone.trim()]);
        if (target.isEmpty) throw OpFail('لم يتم العثور على حساب بهذا الرقم');
        final targetUser = User.fromMap(target.first);
        final senderPocket = await eng.mainPocket(txn, fromMerchantId);
        if (senderPocket.balance < amount) throw OpFail('رصيد المحفظة غير كافٍ');

        if (preview) {
          final lines = [
            {'account': Acct.merchantEscrow, 'accountName': 'أمانات تجار (حسابك)', 'side': 'DEBIT', 'amount': Money.fmt(amount), 'currency': 'YER', 'description': 'سداد مورد: ${targetUser.name}'},
            {'account': Acct.merchantEscrow, 'accountName': 'أمانات تجار (حساب المورد)', 'side': 'CREDIT', 'amount': Money.fmt(amount), 'currency': 'YER', 'description': 'استلام سداد من تاجر'},
          ];
          return OpResult(true, 'معاينة القيد', data: {'preview': lines, 'toName': targetUser.name});
        }

        final recPocket = await eng.mainPocket(txn, targetUser.id);
        await Ledger.movePocket(txn, senderPocket.id, -amount);
        await Ledger.movePocket(txn, recPocket.id, amount);
        final entry = await Ledger.entry(txn,
            opType: Ops.transfer,
            note: note ?? 'سداد تجاري لمورد: ${targetUser.name}',
            currency: 'YER',
            amount: amount,
            actorId: fromMerchantId,
            lines: [
              (Acct.merchantEscrow, 'DEBIT', amount),
              (Acct.merchantEscrow, 'CREDIT', amount),
            ]);
        await Ledger.notify(txn, targetUser.id, 'دفعة تجارية جديدة 🤝', 'استلمت ${Money.fmt(amount, withSymbol: true)} من تاجر', type: 'transfer');
        return OpResult(true, 'تم السداد بنجاح للمورد ${targetUser.name}', data: {'entryNumber': 'TX-$entry'});
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (_) {
      return OpResult(false, 'تعذر إتمام عملية السداد للمورد');
    }
  }

  Future<OpResult> adminApproveStorePayout({
    required int adminId,
    required int payoutId,
    required bool approve,
    String? rejectionReason,
    DateTime? at,
  }) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final admin = await eng.userById(txn, adminId);
        if (admin.role != Roles.admin) throw OpFail('غير مصرح — للمدير فقط');

        final rows = await txn.query('store_payout_requests', where: 'id = ?', whereArgs: [payoutId]);
        if (rows.isEmpty) throw OpFail('الطلب غير موجود');
        final req = StorePayoutRequest.fromMap(rows.first);
        if (req.status != 'PENDING') throw OpFail('تمت معالجة الطلب مسبقاً');

        final now = (at ?? DateTime.now()).toIso8601String();
        if (!approve) {
          await txn.update('store_payout_requests', {
            'status': 'REJECTED',
            'resolvedAt': now,
          }, where: 'id = ?', whereArgs: [payoutId]);
          await Ledger.notify(txn, req.merchantUserId, 'رفض طلب السحب ❌',
              'تم رفض طلب السحب بمبلغ ${Money.fmt(req.amount, withSymbol: true)}. السبب: ${rejectionReason ?? "عدم مطابقة البيانات"}',
              type: 'payout', at: at);
          return OpResult(true, 'تم رفض طلب السحب');
        }

        final sRows = await txn.query('stores', where: 'id = ?', whereArgs: [req.storeId]);
        final storeBal = sRows.isNotEmpty ? ((sRows.first['balance'] as int?) ?? 0) : 0;
        if (storeBal >= req.amount) {
          await txn.rawUpdate('UPDATE stores SET balance = balance - ? WHERE id = ?', [req.amount, req.storeId]);
        } else {
          await txn.rawUpdate('UPDATE stores SET balance = 0 WHERE id = ?', [req.storeId]);
        }

        final pocket = await eng.mainPocket(txn, req.merchantUserId);
        if (pocket.balance >= req.amount) {
          await Ledger.movePocket(txn, pocket.id, -req.amount);
        }

        final bank = await txn.query('bank_trust', where: 'currency = ?', whereArgs: [req.currency]);
        if (bank.isNotEmpty) {
          await txn.rawUpdate('UPDATE bank_trust SET balance = MAX(0, balance - ?) WHERE id = ?', [req.amount, bank.first['id']]);
        }

        await Ledger.entry(txn,
          opType: Ops.withdraw,
          note: 'تحويل أرباح متجر لحساب بنكي خارجي (${req.bankName} - ${req.accountIban})',
          currency: req.currency,
          amount: req.amount,
          actorId: adminId,
          refType: 'PAYOUT',
          refId: req.id,
          at: at,
          lines: [
            (Acct.clientCash, 'DEBIT', req.amount),
            (Acct.trustBanks, 'CREDIT', req.amount),
          ],
        );

        await txn.update('store_payout_requests', {
          'status': 'APPROVED',
          'resolvedAt': now,
        }, where: 'id = ?', whereArgs: [payoutId]);

        await Ledger.notify(txn, req.merchantUserId, 'تم اعتماد تحويل الأرباح ✅',
            'تم تحويل ${Money.fmt(req.amount, withSymbol: true)} إلى حسابك في ${req.bankName}',
            type: 'payout', at: at);

        return OpResult(true, 'تم اعتماد وصرف مبلغ السحب بنجاح');
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (_) {
      return OpResult(false, 'تعذر معالجة طلب السحب');
    }
  }

  // ==================== الضمان المالي P2P Escrow ====================
  Future<OpResult> createEscrowLink({
    required int creatorId,
    required int amountMinor,
    required String currency,
    required String title,
    String desc = '',
    int expiresInDays = 5,
    DateTime? at,
  }) async {
    if (amountMinor <= 0) return OpResult(false, 'المبلغ غير صالح');
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final pocket = await eng.mainPocket(txn, creatorId);
        if (pocket.balance < amountMinor) throw OpFail('رصيد المحفظة غير كافٍ لإنشاء الضمان');

        await Ledger.movePocket(txn, pocket.id, -amountMinor);

        final code = 'ESC-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}';
        final nowAt = (at ?? DateTime.now());
        final now = nowAt.toIso8601String();
        // الاسترجاع الآلي REVERSE (نمط جيب/محفظتي/ون كاش): صلاحية افتراضية 5 أيام
        final expireAt = nowAt.add(Duration(days: expiresInDays.clamp(1, 30))).toIso8601String();

        final id = await txn.insert('escrow_links', {
          'code': code,
          'creatorUserId': creatorId,
          'buyerUserId': null,
          'amount': amountMinor,
          'currency': currency,
          'title': title.trim(),
          'desc': desc.trim(),
          'status': 'ACTIVE',
          'createdAt': now,
          'expireAt': expireAt,
        });

        await Ledger.entry(txn,
          opType: Ops.purchase,
          note: 'حجز أمانة ضمان مالي P2P [$code] — $title',
          currency: currency,
          amount: amountMinor,
          actorId: creatorId,
          refType: 'ESCROW',
          refId: id,
          at: at,
          lines: [
            (Acct.clientCash, 'DEBIT', amountMinor),
            (Acct.merchantEscrow, 'CREDIT', amountMinor),
          ],
        );

        return OpResult(true, 'تم إنشاء رابط الضمان المالي بنجاح 🛡️', data: {'code': code, 'id': id});
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (_) {
      return OpResult(false, 'تعذر إنشاء الضمان المالي');
    }
  }

  Future<OpResult> releaseEscrowLink({
    required int escrowId,
    required int actorId,
    required int beneficiaryUserId,
    DateTime? at,
  }) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final rows = await txn.query('escrow_links', where: 'id = ?', whereArgs: [escrowId]);
        if (rows.isEmpty) throw OpFail('الضمان غير موجود');
        final esc = EscrowLink.fromMap(rows.first);
        if (esc.status != 'ACTIVE') throw OpFail('حالة الضمان لا تسمح بالتحرير (${esc.status})');
        if (esc.creatorUserId != actorId) {
          final u = await eng.userById(txn, actorId);
          if (u.role != Roles.admin) throw OpFail('غير مصرح لك بتحرير هذا الضمان');
        }

        final benPocket = await eng.mainPocket(txn, beneficiaryUserId);
        await Ledger.movePocket(txn, benPocket.id, esc.amount);

        final now = (at ?? DateTime.now()).toIso8601String();
        await txn.update('escrow_links', {
          'status': 'COMPLETED',
          'buyerUserId': beneficiaryUserId,
          'completedAt': now,
        }, where: 'id = ?', whereArgs: [escrowId]);

        await Ledger.entry(txn,
          opType: Ops.transfer,
          note: 'تحرير ضمان مالي P2P [${esc.code}] للمستفيد',
          currency: esc.currency,
          amount: esc.amount,
          actorId: actorId,
          refType: 'ESCROW',
          refId: escrowId,
          at: at,
          lines: [
            (Acct.merchantEscrow, 'DEBIT', esc.amount),
            (Acct.clientCash, 'CREDIT', esc.amount),
          ],
        );

        await Ledger.notify(txn, beneficiaryUserId, 'استلام دفعة ضمان مالي 💰',
            'تم تحرير مبلغ الضمان ${Money.fmt(esc.amount, withSymbol: true)} إلى محفظتك بنجاح',
            type: 'wallet', at: at);

        return OpResult(true, 'تم تحرير مبلغ الضمان للمستفيد بنجاح ✅');
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (_) {
      return OpResult(false, 'تعذر تحرير الضمان');
    }
  }

  Future<OpResult> cancelEscrowLink({
    required int escrowId,
    required int actorId,
    DateTime? at,
  }) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final rows = await txn.query('escrow_links', where: 'id = ?', whereArgs: [escrowId]);
        if (rows.isEmpty) throw OpFail('الضمان غير موجود');
        final esc = EscrowLink.fromMap(rows.first);
        if (esc.status != 'ACTIVE') throw OpFail('لا يمكن إلغاء الضمان بحالته الحالية');
        if (esc.creatorUserId != actorId) {
          final u = await eng.userById(txn, actorId);
          if (u.role != Roles.admin) throw OpFail('غير مصرح بإلغاء الضمان');
        }

        final pocket = await eng.mainPocket(txn, esc.creatorUserId);
        await Ledger.movePocket(txn, pocket.id, esc.amount);

        final now = (at ?? DateTime.now()).toIso8601String();
        await txn.update('escrow_links', {
          'status': 'CANCELLED',
          'completedAt': now,
        }, where: 'id = ?', whereArgs: [escrowId]);

        await Ledger.entry(txn,
          opType: Ops.refund,
          note: 'إلغاء واسترداد أمانة ضمان مالي P2P [${esc.code}]',
          currency: esc.currency,
          amount: esc.amount,
          actorId: actorId,
          refType: 'ESCROW',
          refId: escrowId,
          at: at,
          lines: [
            (Acct.merchantEscrow, 'DEBIT', esc.amount),
            (Acct.clientCash, 'CREDIT', esc.amount),
          ],
        );

        return OpResult(true, 'تم إلغاء الضمان واستعادة المبلغ لمحفظتك بنجاح');
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (_) {
      return OpResult(false, 'تعذر إلغاء الضمان');
    }
  }

  // ==================== تقسيم الفاتورة (Split Bill) ====================
  Future<OpResult> createSplitBill({
    required int creatorId,
    required int totalAmountMinor,
    required String currency,
    required String title,
    required List<Map<String, dynamic>> participants,
    int? orderId,
    DateTime? at,
  }) async {
    if (totalAmountMinor <= 0) return OpResult(false, 'المبلغ غير صالح');
    if (participants.isEmpty) return OpResult(false, 'أضف مشاركاً واحداً على الأقل');
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final code = 'SPLIT-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}';
        final now = (at ?? DateTime.now()).toIso8601String();

        final billId = await txn.insert('split_bills', {
          'code': code,
          'orderId': orderId,
          'creatorUserId': creatorId,
          'totalAmount': totalAmountMinor,
          'currency': currency,
          'title': title.trim(),
          'status': 'PENDING',
          'createdAt': now,
        });

        for (final p in participants) {
          await txn.insert('split_bill_participants', {
            'splitBillId': billId,
            'phone': p['phone'],
            'name': p['name'],
            'amount': p['amount'],
            'status': 'PENDING',
          });

          final uRows = await txn.query('users', where: 'phone = ?', whereArgs: [p['phone']]);
          if (uRows.isNotEmpty) {
            await Ledger.notify(txn, uRows.first['id'] as int, 'دعوة لتقسيم فاتورة 🧾',
                'دعاك صديقك لتقسيم فاتورة "$title" بمبلغ ${Money.fmt(p['amount'] as int, withSymbol: true)}',
                type: 'split', at: at);
          }
        }

        return OpResult(true, 'تم إنشاء طلب تقسيم الفاتورة بنجاح 👥', data: {'id': billId, 'code': code});
      });
    } catch (_) {
      return OpResult(false, 'تعذر إنشاء تقسيم الفاتورة');
    }
  }

  Future<OpResult> paySplitBillParticipant({
    required int participantId,
    required int payerUserId,
    DateTime? at,
  }) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final pRows = await txn.query('split_bill_participants', where: 'id = ?', whereArgs: [participantId]);
        if (pRows.isEmpty) throw OpFail('حصة الفاتورة غير موجودة');
        final part = SplitBillParticipant.fromMap(pRows.first);
        if (part.status == 'PAID') throw OpFail('تم دفع هذه الحصة مسبقاً');

        final billRows = await txn.query('split_bills', where: 'id = ?', whereArgs: [part.splitBillId]);
        if (billRows.isEmpty) throw OpFail('الفاتورة غير موجودة');
        final bill = SplitBill.fromMap(billRows.first);

        final payerPocket = await eng.mainPocket(txn, payerUserId);
        if (payerPocket.balance < part.amount) throw OpFail('رصيد المحفظة غير كافٍ');

        final creatorPocket = await eng.mainPocket(txn, bill.creatorUserId);

        await Ledger.movePocket(txn, payerPocket.id, -part.amount);
        await Ledger.movePocket(txn, creatorPocket.id, part.amount);

        final now = (at ?? DateTime.now()).toIso8601String();
        await txn.update('split_bill_participants', {
          'status': 'PAID',
          'paidAt': now,
        }, where: 'id = ?', whereArgs: [participantId]);

        final remaining = await txn.query('split_bill_participants',
            where: "splitBillId = ? AND status = 'PENDING'", whereArgs: [bill.id]);
        if (remaining.isEmpty) {
          await txn.update('split_bills', {'status': 'SETTLED'}, where: 'id = ?', whereArgs: [bill.id]);
        }

        await Ledger.entry(txn,
          opType: Ops.transfer,
          note: 'سداد حصة تقسيم فاتورة [${bill.code}] - ${bill.title}',
          currency: bill.currency,
          amount: part.amount,
          actorId: payerUserId,
          refType: 'SPLIT_BILL',
          refId: bill.id,
          at: at,
          lines: [
            (Acct.clientCash, 'DEBIT', part.amount),
            (Acct.clientCash, 'CREDIT', part.amount),
          ],
        );

        await Ledger.notify(txn, bill.creatorUserId, 'سداد حصة فاتورة 💵',
            'سدّد ${part.name} حصته بمبلغ ${Money.fmt(part.amount, withSymbol: true)} من فاتورة ${bill.title}',
            type: 'split', at: at);

        return OpResult(true, 'تم سداد حصتك من الفاتورة بنجاح 🎉');
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (_) {
      return OpResult(false, 'تعذر سداد الحصة');
    }
  }

  // ==================== الحوالات الدورية ====================
  Future<OpResult> createRecurringPayment({
    required int userId,
    required String recipientPhone,
    required int amountMinor,
    required String currency,
    required String title,
    required String frequency,
    required String nextRunAt,
    DateTime? at,
  }) async {
    if (amountMinor <= 0) return OpResult(false, 'المبلغ غير صالح');
    final d = await db;
    try {
      return await d.transaction((txn) async {
        await txn.insert('recurring_payments', {
          'userId': userId,
          'recipientPhone': recipientPhone.trim(),
          'amount': amountMinor,
          'currency': currency,
          'title': title.trim(),
          'frequency': frequency,
          'nextRunAt': nextRunAt,
          'active': 1,
          'createdAt': (at ?? DateTime.now()).toIso8601String(),
        });
        return OpResult(true, 'تمت جدولة الحوالة الدورية بنجاح 🔄');
      });
    } catch (_) {
      return OpResult(false, 'تعذر إنشاء الحوالة الدورية');
    }
  }

  Future<OpResult> toggleRecurringPayment({
    required int recurringId,
    required int userId,
  }) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final rows = await txn.query('recurring_payments', where: 'id = ? AND userId = ?', whereArgs: [recurringId, userId]);
        if (rows.isEmpty) throw OpFail('الحوالة المجدولة غير موجودة');
        final curr = (rows.first['active'] as int?) ?? 1;
        final next = curr == 1 ? 0 : 1;
        await txn.update('recurring_payments', {'active': next}, where: 'id = ?', whereArgs: [recurringId]);
        return OpResult(true, next == 1 ? 'تم تفعيل الحوالة المجدولة' : 'تم إيقاف الحوالة المجدولة مؤقتاً');
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (_) {
      return OpResult(false, 'تعذر التعديل');
    }
  }

  // ==================== مركز النزاعات والشكاوى ====================
  Future<OpResult> createDispute({
    required int complainantUserId,
    int? respondentUserId,
    int? orderId,
    required String reason,
    required int amount,
    DateTime? at,
  }) async {
    if (reason.trim().isEmpty) return OpResult(false, 'يرجى كتابة سبب النزاع');
    final d = await db;
    try {
      final now = (at ?? DateTime.now()).toIso8601String();
      final id = await d.insert('disputes', {
        'orderId': orderId,
        'complainantUserId': complainantUserId,
        'respondentUserId': respondentUserId,
        'reason': reason.trim(),
        'amount': amount,
        'status': 'OPEN',
        'createdAt': now,
      });
      return OpResult(true, 'تم تسجيل النزاع برقم #$id وسيقوم فريق الوساطة بفحصه ⚖️');
    } catch (_) {
      return OpResult(false, 'تعذر تسجيل النزاع');
    }
  }

  Future<OpResult> resolveDispute({
    required int adminId,
    required int disputeId,
    required String resolution,
    required bool refundComplainant,
    DateTime? at,
  }) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final admin = await eng.userById(txn, adminId);
        if (admin.role != Roles.admin) throw OpFail('للمدير فقط');

        final rows = await txn.query('disputes', where: 'id = ?', whereArgs: [disputeId]);
        if (rows.isEmpty) throw OpFail('النزاع غير موجود');
        final disp = Dispute.fromMap(rows.first);
        if (disp.status != 'OPEN') throw OpFail('تمت تسوية هذا النزاع مسبقاً');

        final now = (at ?? DateTime.now()).toIso8601String();
        if (refundComplainant && disp.amount > 0) {
          final compPocket = await eng.mainPocket(txn, disp.complainantUserId);
          await Ledger.movePocket(txn, compPocket.id, disp.amount);

          await Ledger.entry(txn,
            opType: Ops.refund,
            note: 'تسوية نزاع #${disp.id}: تعويض الشاكي — $resolution',
            currency: 'YER',
            amount: disp.amount,
            actorId: adminId,
            refType: 'DISPUTE',
            refId: disp.id,
            at: at,
            lines: [
              (Acct.treasury, 'DEBIT', disp.amount),
              (Acct.clientCash, 'CREDIT', disp.amount),
            ],
          );
        }

        await txn.update('disputes', {
          'status': refundComplainant ? 'RESOLVED' : 'REJECTED',
          'resolution': resolution.trim(),
          'resolvedAt': now,
        }, where: 'id = ?', whereArgs: [disputeId]);

        await Ledger.notify(txn, disp.complainantUserId, 'نتيجة تسوية النزاع #${disp.id} ⚖️',
            'القرار الإداري: $resolution ${refundComplainant ? "— تم إيداع التعويض في محفظتك" : ""}',
            type: 'dispute', at: at);

        return OpResult(true, 'تمت تسوية النزاع بنجاح');
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (_) {
      return OpResult(false, 'تعذر تسوية النزاع');
    }
  }

  // ==================== العناوين المحفوظة ====================
  Future<OpResult> saveDeliveryAddress({
    required int userId,
    required String label,
    required String street,
    String city = 'صنعاء',
    String details = '',
    String emoji = '📍',
    bool isDefault = false,
  }) async {
    if (street.trim().isEmpty) return OpResult(false, 'يرجى كتابة اسم الشارع أو العنوان');
    final d = await db;
    try {
      return await d.transaction((txn) async {
        if (isDefault) {
          await txn.update('saved_addresses', {'isDefault': 0}, where: 'userId = ?', whereArgs: [userId]);
        }
        final id = await txn.insert('saved_addresses', {
          'userId': userId,
          'label': label.trim(),
          'emoji': emoji,
          'city': city.trim(),
          'street': street.trim(),
          'details': details.trim(),
          'isDefault': isDefault ? 1 : 0,
        });
        return OpResult(true, 'تم حفظ العنوان بنجاح 📍', data: {'id': id});
      });
    } catch (_) {
      return OpResult(false, 'تعذر حفظ العنوان');
    }
  }

  Future<OpResult> deleteSavedAddress({
    required int userId,
    required int addressId,
  }) async {
    final d = await db;
    try {
      await d.delete('saved_addresses', where: 'id = ? AND userId = ?', whereArgs: [addressId, userId]);
      return OpResult(true, 'تم حذف العنوان');
    } catch (_) {
      return OpResult(false, 'تعذر حذف العنوان');
    }
  }

  // ==================== المقاصة الآلية ACH ====================
  Future<OpResult> runAutomatedClearing({
    required int adminId,
    DateTime? at,
  }) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final admin = await eng.userById(txn, adminId);
        if (admin.role != Roles.admin) throw OpFail('غير مصرح — للمدير فقط');

        final stores = await txn.query('stores', where: "status = 'ACTIVE'");
        int clearedStoresCount = 0;
        int totalNetCleared = 0;

        for (final s in stores) {
          final storeId = s['id'] as int;
          final orders = await txn.rawQuery('''
            SELECT SUM(total - commission) as netMerchantTotal
            FROM orders
            WHERE storeId = ? AND status = 'DELIVERED'
          ''', [storeId]);
          final net = (orders.first['netMerchantTotal'] as int?) ?? 0;
          if (net > 0) {
            clearedStoresCount++;
            totalNetCleared += net;
          }
        }

        await logAudit(executor: txn, actorId: adminId, action: 'ACH_NETTING_RUN',
            details: 'تنفيذ دورة المقاصة الآلية ACH: تمت تصفية حسابات $clearedStoresCount متجراً بإجمالي ${Money.fmt(totalNetCleared, withSymbol: true)}');

        return OpResult(true, 'تمت دورة المقاصة اليومية ACH بنجاح لـ $clearedStoresCount متجراً ✅', data: {
          'clearedStores': clearedStoresCount,
          'totalAmount': totalNetCleared,
        });
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (e) {
      return OpResult(false, 'تعذر تنفيذ دورة المقاصة: $e');
    }
  }

  // ==================== استفسارات المتاجر (Store Inquiries) ====================
  Future<OpResult> sendStoreInquiry({
    required int storeId,
    required int userId,
    required String message,
    DateTime? at,
  }) async {
    if (message.trim().isEmpty) return OpResult(false, 'اكتب نص الاستفسار');
    final d = await db;
    try {
      final now = (at ?? DateTime.now()).toIso8601String();
      final id = await d.insert('inquiries', {
        'storeId': storeId,
        'userId': userId,
        'message': message.trim(),
        'status': 'OPEN',
        'createdAt': now,
      });

      // إشعار موظفي المتجر (الكاشير والمالك)
      final storeRows = await d.query('stores', where: 'id = ?', whereArgs: [storeId]);
      if (storeRows.isNotEmpty) {
        final storeName = storeRows.first['name'];
        final ownerId = storeRows.first['ownerId'] as int;
        await Ledger.notify(d, ownerId, 'استفسار جديد من عميل 💬',
            'استفسار جديد موجه لـ $storeName: "${message.trim()}"',
            type: 'inquiry', at: at);
      }

      return OpResult(true, 'تم إرسال استفسارك للمتجر بنجاح 💬', data: {'id': id});
    } catch (_) {
      return OpResult(false, 'تعذر إرسال الاستفسار');
    }
  }

  Future<OpResult> replyStoreInquiry({
    required int inquiryId,
    required int cashierUserId,
    required String reply,
    DateTime? at,
  }) async {
    if (reply.trim().isEmpty) return OpResult(false, 'اكتب الرد على الاستفسار');
    final d = await db;
    try {
      final rows = await d.query('inquiries', where: 'id = ?', whereArgs: [inquiryId]);
      if (rows.isEmpty) return OpResult(false, 'الاستفسار غير موجود');
      final inq = rows.first;
      final customerUserId = inq['userId'] as int;
      final storeId = inq['storeId'] as int;

      final now = (at ?? DateTime.now()).toIso8601String();
      await d.update('inquiries', {
        'reply': reply.trim(),
        'status': 'ANSWERED',
        'repliedByUserId': cashierUserId,
        'repliedAt': now,
      }, where: 'id = ?', whereArgs: [inquiryId]);

      final storeRows = await d.query('stores', where: 'id = ?', whereArgs: [storeId]);
      final storeName = storeRows.isNotEmpty ? storeRows.first['name'] : 'المتجر';

      await Ledger.notify(d, customerUserId, 'رد جديد من $storeName 💬',
          'رد المتجر على استفسارك: "${reply.trim()}"',
          type: 'inquiry', at: at);

      return OpResult(true, 'تم إرسال الرد للعميل بنجاح ✅');
    } catch (_) {
      return OpResult(false, 'تعذر إرسال الرد');
    }
  }

  Future<OpResult> closeStoreInquiry({
    required int inquiryId,
  }) async {
    final d = await db;
    try {
      await d.update('inquiries', {'status': 'CLOSED'}, where: 'id = ?', whereArgs: [inquiryId]);
      return OpResult(true, 'تم إغلاق الاستفسار');
    } catch (_) {
      return OpResult(false, 'تعذر إغلاق الاستفسار');
    }
  }
}

