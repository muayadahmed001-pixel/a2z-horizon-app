// ============================================================
// A2Z HORIZON — مزامنة مكان عمل الموظف من الخادم (v16.47.4)
// بلاغ العميل ٠١/٠١: واجهة الكاشير بلا اسم متجر ولا يمكن إضافة أكثر
// من منتج — جذر السبب: أدوار الموظف (الكاشير خاصة) ومتاجرها ومنتجاتها
// المنشورة لم تكن تُسحب من الخادم إلى قاعدة الجهاز إطلاقاً، فكانت بوابة
// POS تقرأ جدول merchant_roles المحلي الفارغ فتظهر «لا متجر مرتبط بك».
// هذه الطبقة تسحب: المتاجر + الدور الفعلي + كتالوج المنتجات المنشورة
// لكل متجر، فيعمل الكاشير (والتاجر) على بيانات الخادم الحقيقية.
// ============================================================
import 'dart:convert';

import 'package:sqflite_common_ffi/sqflite_ffi.dart' show ConflictAlgorithm;

import '../core/network/api_client.dart';
import '../core/network/endpoints.dart';
import 'db.dart';

/// سياق المستخدم اللازم للمزامنة — يمرره AppState (بلا اقتران عكسي).
class WorkplaceSyncContext {
  final int userId;
  final bool serverOnline;
  /// أدوار العمل من /auth/me: {role, walletId, merchantName}
  final List<Map<String, String>> merchantRoles;

  const WorkplaceSyncContext({
    required this.userId,
    required this.serverOnline,
    required this.merchantRoles,
  });
}

class ServerCatalogSync {
  /// تحويل معرف cuid الخادمي إلى معرف صحيح محلي (اتفاقية _withId نفسها).
  static int localId(String rawId) => int.tryParse(rawId) ?? rawId.hashCode.abs();

  /// تحويل سعر الخادم العشري ('750.00' ريال) إلى وحدات المئة المحلية.
  static int money(String? decimal) {
    final v = double.tryParse((decimal ?? '0').trim());
    if (v == null || v < 0) return 0;
    return (v * 100).round();
  }

  /// مزامنة مكان عمل المستخدم: متاجر الأدوار (مالك/مشرف/كاشير) + منتجاتها.
  /// تُستدعى بعد الدخول وكل refresh — فشلها صامت (الوضع المحلي يستمر).
  /// ترجع true إذا أدخلت/حدّثت شيئاً جديداً — يرفعها AppState إلى dataVersion
  /// فتُعيد شاشات POS تحميل بياناتها فور اكتمال المزامنة لا عند حدث لاحق.
  static Future<bool> syncWorkplace(WorkplaceSyncContext ctx) async {
    if (!ctx.serverOnline) return false;
    var changed = false;
    try {
      final res = await ApiClient.instance.get(Endpoints.merchantMyStores);
      if (res['ok'] != true || res['stores'] is! List) return false;
      for (final s in (res['stores'] as List)) {
        if (s is! Map) continue;
        final rawId = (s['id'] ?? '').toString();
        if (rawId.isEmpty) continue;
        final lid = localId(rawId);
        final name = (s['name'] ?? 'متجر').toString();
        final isActive = s['isActive'] != false;
        changed = await _upsertStaffStore(
              ctx: ctx,
              id: lid,
              name: name,
              category: (s['activityType'] ?? '').toString(),
              status: isActive ? 'ACTIVE' : 'SUSPENDED',
              isOpen: isActive ? 1 : 0,
            ) ||
            changed;
        // الدور الفعلي من أدوار /auth/me بمطابقة محفظة الفرع (branchId).
        final role = _roleForBranch(ctx, (s['branchId'] ?? '').toString());
        changed =
            await _upsertStaffRole(ctx: ctx, storeId: lid, confirmedRole: role) ||
            changed;
        changed = await syncStoreProducts(rawId, lid) || changed;
      }
      return changed;
    } catch (_) {
      // الخادم غير متاح؟ الوضع المحلي يعمل كالمعتاد — بلا أي تأثير.
      return changed;
    }
  }

  // v16.53.7 (موافقة العميل 03/01/2027): سقف كتالوج السوق العام للعميل —
  // الخادم لا يقدم ترقيماً على نقطة stores/products العامة (يعيد الكل)،
  // فيُفرض الحد عند العميل: 20 متجراً × 100 منتج لكل متجر.
  static const int _publicStoresLimit = 20;
  static const int _publicProductsPerStoreLimit = 100;

  /// v16.53.7 (موافقة العميل 03/01/2027): مزامنة كتالوج الخادم العام لسوق
  /// العميل — المتاجر النشطة ومنتجاتها من النقطتين العامتين /market/stores
  /// و/market/products (أي مستخدم بجلسة، والعميل لديه توكن دائماً) إلى قاعدة
  /// الجهاز بنفس دوال upsert مكان العمل — فيراها سوق العميل (repo.stores +
  /// repo.allMarketProducts) جنباً إلى جنب مع المتاجر المحلية ويشتري منها
  /// بالمسار القائم: محرك الجهاز ينفذ المال ثم مرآة ServerOrdersSync تحل
  /// المتجر بالاسم على الخادم. مخزون الخادم لا يُخصم بالمرآة (تصميم قائم).
  ///
  /// تُستدعى من refresh() للعميل النقي فقط (CLIENT بلا أدوار عمل تاجر) —
  /// التاجر/الكاشير يغطيهم syncWorkplace بمتاجر أدوارهم. فشلها صامت محكوم
  /// (لا يكسر refresh عند غياب الخادم). المتجر الغائب عن رد لاحق (أوقفه
  /// الخادم) يُخفى محلياً كي لا يبقى متجر زومبي في السوق؛ المتاجر المحلية
  /// والمتاجر الفرعية (BRANCH) لا تُمس.
  /// ترجع true إذا أُدخل/تغيّر شيء فعلاً — يرفعه AppState إلى dataVersion
  /// ويعيد notifyListeners بناء السوق.
  static Future<bool> syncCustomerCatalog(WorkplaceSyncContext ctx) async {
    if (!ctx.serverOnline) return false;
    var changed = false;
    try {
      final res = await ApiClient.instance.get(Endpoints.stores);
      if (res['ok'] != true || res['stores'] is! List) return false;
      final syncedIds = <int>{};
      var syncedCount = 0;
      for (final s in (res['stores'] as List)) {
        if (s is! Map) continue;
        if (syncedCount >= _publicStoresLimit) break;
        final rawId = (s['id'] ?? '').toString();
        if (rawId.isEmpty) continue;
        final lid = localId(rawId);
        // النقطة العامة ترفع أسعار/حدود التوصيل عشرية نصاً بالريال — نفس
        // تحويل money() لمسار التاجر ('150.00' → 15000 هللة).
        final freeDeliveryEnabled = s['freeDeliveryEnabled'] == true;
        final publicFields = <String, Object?>{
          'city': (s['city'] ?? '').toString(),
          'currency': (s['currency'] ?? 'YER').toString(),
          'supportsMerchantDelivery':
              s['supportsMerchantDelivery'] == true ? 1 : 0,
          'supportsPlatformDelivery':
              s['supportsPlatformDelivery'] == true ? 1 : 0,
          'minFreeDelivery':
              freeDeliveryEnabled ? money(s['freeDeliveryMinOrder']?.toString()) : 0,
          'deliveryRadiusKm':
              (double.tryParse((s['deliveryRadiusKm'] ?? '').toString()) ?? 15)
                  .round(),
        };
        final lat = double.tryParse((s['lat'] ?? '').toString());
        final lng = double.tryParse((s['lng'] ?? '').toString());
        if (lat != null) publicFields['lat'] = lat;
        if (lng != null) publicFields['lng'] = lng;
        final isActive = s['isActive'] != false && s['isOpen'] != false;
        changed = await _upsertStaffStore(
              ctx: ctx,
              id: lid,
              name: (s['name'] ?? 'متجر').toString(),
              category: (s['activityType'] ?? '').toString(),
              status: isActive ? 'ACTIVE' : 'SUSPENDED',
              isOpen: isActive ? 1 : 0,
              // مسار العميل: متجر سوق عام — استعلام سوق العميل (repo.stores)
              // يفرز type='HQ' فتظهر المتاجر المزامَنة بجانب المحلية.
              type: 'HQ',
              publicFields: publicFields,
            ) ||
            changed;
        syncedIds.add(lid);
        syncedCount++;
        // جهاز العميل بلا مخزون محلي — الخادم مصدر توفر المنتج (updateStock).
        changed = await syncStoreProducts(
              rawId,
              lid,
              limit: _publicProductsPerStoreLimit,
              updateStock: true,
            ) ||
            changed;
      }
      // الاقتناء: متجر الكتالوج العام غاب عن رد الخادم (أُوقف/حُذف)؟ يُخفى
      // محلياً — لا يبقى متجر زومبي يشتري منه العميل محلياً والمرآة تنشئ
      // له متجر ظل على الخادم. المتاجر المحلية (remoteSynced=0) ومتاجر
      // مكان العمل (BRANCH) خارج النطاق كلياً.
      final d = await Db.instance();
      final publicRows = await d.query(
        'stores',
        where: "remoteSynced = 1 AND type = 'HQ' AND status = 'ACTIVE'",
      );
      for (final row in publicRows) {
        final id = row['id'] as int;
        if (!syncedIds.contains(id)) {
          await d.update(
            'stores',
            {'status': 'SUSPENDED', 'isOpen': 0},
            where: 'id = ?',
            whereArgs: [id],
          );
          changed = true;
        }
      }
      return changed;
    } catch (_) {
      // الخادم غير متاح؟ الوضع المحلي يستمر كالمعتاد — بلا أي تأثير.
      return changed;
    }
  }

  /// سحب منتجات المتجر المنشورة إلى قاعدة الجهاز (كتالوج الكاشير/التاجر).
  /// ترجع true إذا أُدخل صف جديد (منتج لم يكن موجوداً محلياً).
  /// [limit] سقف عدد المنتجات المسحوبة (مسار العميل العام: 100 لكل متجر) —
  /// null بلا سقف (سلوك مسار التاجر القائم).
  /// [updateStock] هل يحدّث المخزون من الخادم عند التحديث؟ مسار التاجر لا
  /// يفعل (جهاز التاجر مصدر حقيقة المخزون)؛ مسار كتالوج العميل يفعل لأن
  /// جهاز العميل لا يملك مخزوناً محلياً أصلاً — الخادم هو مصدر توفر المنتج.
  static Future<bool> syncStoreProducts(
    String serverStoreId,
    int localStoreId, {
    int? limit,
    bool updateStock = false,
  }) async {
    var inserted = false;
    try {
      final res = await ApiClient.instance
          .get('${Endpoints.products}?storeId=$serverStoreId');
      if (res['ok'] != true || res['products'] is! List) return false;
      var count = 0;
      for (final p in (res['products'] as List)) {
        if (p is! Map) continue;
        if (limit != null && count >= limit) break;
        final isNew = await _upsertServerProduct(p, localStoreId,
            updateStock: updateStock);
        inserted = inserted || isNew;
        count++;
      }
    } catch (_) {}
    return inserted;
  }

  static String _roleForBranch(WorkplaceSyncContext ctx, String branchId) {
    for (final r in ctx.merchantRoles) {
      if ((r['walletId'] ?? '').toString() == branchId) {
        final role = (r['role'] ?? 'CASHIER').toString().toUpperCase();
        return ['OWNER', 'SUPERVISOR', 'CASHIER'].contains(role) ? role : 'CASHIER';
      }
    }
    return 'CASHIER';
  }

  /// إدخال/تحديث متجر موظف دون المساس بملكية صف موجود (ownerId لصاحبه).
  /// ترجع true إذا أُدخل متجر جديد أو تغيّر اسم/حالة/علامة المزامنة.
  /// [type] نوع الصف محلياً: BRANCH لمتاجر مكان عمل الموظف (الافتراضي —
  /// يبقى مسار التاجر كما هو)، HQ لمتاجر كتالوج السوق العام للعميل
  /// (استعلام سوق العميل repo.stores يفرز type='HQ').
  /// [publicFields] حقول سوق إضافية من نقطة العميل العامة (مدينة/عملة/
  /// دعم التوصيل/حد التوصيل المجاني…) — تُكتب مع الإدراج والتحديث وتدخل
  /// في كشف التغيير؛ null يترك مسار الموظف بلا أي أثر.
  static Future<bool> _upsertStaffStore({
    required WorkplaceSyncContext ctx,
    required int id,
    required String name,
    required String category,
    required String status,
    required int isOpen,
    String type = 'BRANCH',
    Map<String, Object?>? publicFields,
  }) async {
    final d = await Db.instance();
    final exists = await d.query('stores', where: 'id = ?', whereArgs: [id], limit: 1);
    if (exists.isEmpty) {
      await d.insert('stores', {
        'id': id,
        'ownerId': ctx.userId,
        'name': name,
        'category': category,
        'emoji': '🏪',
        'type': type,
        'parentId': null,
        'status': status,
        'isOpen': isOpen,
        'minFreeDelivery': 0,
        'rating': 4.5,
        'balance': 0,
        'createdAt': DateTime.now().toIso8601String(),
        // v16.47.6: متجر خادمي مؤكد — تتصدر متاجر الخادم الاختيار الافتراضي.
        'remoteSynced': 1,
        ...?publicFields,
      });
      return true;
    }
    // موجود؟ حدّث الاسم/الحالة فقط — الملكية والحقول التشغيلية كما هي.
    final old = exists.first;
    var changed = old['name'] != name ||
        old['status'] != status ||
        old['isOpen'] != isOpen ||
        old['remoteSynced'] != 1 ||
        old['type'] != type;
    if (publicFields != null) {
      for (final e in publicFields.entries) {
        if (old[e.key] != e.value) changed = true;
      }
    }
    await d.update(
      'stores',
      {
        'name': name,
        'category': category,
        'status': status,
        'isOpen': isOpen,
        'remoteSynced': 1,
        'type': type,
        ...?publicFields,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
    return changed;
  }

  static Future<bool> _upsertStaffRole({
    required WorkplaceSyncContext ctx,
    required int storeId,
    /// الدور المؤكد من أدوار /auth/me — null حين لا مطابقة walletId
    /// (لا يُلمس الصف القائم إذ لا دليل خادمياً يخالفه).
    required String? confirmedRole,
  }) async {
    // v16.47.4: بلا دور خادمي مؤكد لا نُنشئ صفاً إطلاقاً — القيمة الافتراضية
    // «CASHIER» السابقة كانت تُدرج دوراً خاطئاً للمالك (محفظته على مستوى
    // المنشأة لا تطابق محفظة أي فرع) ثم يفشل إدراج دور OWNER الصحيح بقيد
    // (storeId, userId) الفريد في كل refresh. دور المالك يثبّته جسر
    // _syncMerchantStoresFromApi، ودور الموظف يثبّته التطابق المؤكد أعلاه.
    if (confirmedRole == null) return false;
    final d = await Db.instance();
    final exists = await d.query(
      'merchant_roles',
      where: 'storeId = ? AND userId = ?',
      whereArgs: [storeId, ctx.userId],
      limit: 1,
    );
    if (exists.isEmpty) {
      // v16.47.6 (الجذر الحقيقي لبلاغ الكاشير): جدول merchant_roles المحلي لا
      // يملك عمود createdAt — إدراجه كان يرمي "no column named createdAt"
      // فيبتلع الاستثناء في syncWorkplace وينهار المسار كله بعد أول متجر:
      // لا أدوار ولا منتجات ولا متجر ثانٍ — لهذا لم تكتمل المزامنة أبداً.
      await d.insert('merchant_roles', {
        'storeId': storeId,
        'userId': ctx.userId,
        'roleType': confirmedRole,
        'canViewSales': 1,
        'canWalletTransfer': 0,
        'canWalletWithdraw': 0,
      });
      return true;
    }
    // دور خادمي مؤكد يصحّح الصف القائم (قد كُتب محلياً OWNER عاماً
    // من مزامنة المتاجر بينما الخادم يقول CASHIER لهذا الفرع).
    if (exists.first['roleType'] != confirmedRole) {
      await d.update(
        'merchant_roles',
        {'roleType': confirmedRole},
        where: 'storeId = ? AND userId = ?',
        whereArgs: [storeId, ctx.userId],
      );
      return true;
    }
    return false;
  }

  /// إدخال/تحديث منتج خادمي في جدول المنتجات المحلي بمعرف محلي ثابت.
  /// مطابقة الاسم داخل المتجر أولاً: صف محلي (من دورة الإدخال) لنفس
  /// المنتج يُحدَّث مكانه — هوية محلية ثابتة بلا صف مكرر. التحديث
  /// انتقائي لحقول الخادم فقط؛ حقول التاجر المحلية (القسم/الفئة/
  /// التكلفة/المورّد) لا تُمس، والتشكيلات تُحدَّث بمعرفاتها القائمة
  /// (لا حذف يعيد إدراجها فينقطع ربط سلال وطلبات قائمة بها).
  /// [updateStock] (مسار كتالوج العميل): يحدّث المخزون من الخادم — جهاز
  /// العميل بلا مخزون محلي فالخادم مصدر توفر المنتج. مسار التاجر يبقى
  /// لا يمس المخزون (جهازه هو مصدر الحقيقة).
  /// ترجع true إذا أُدخل صف جديد (منتج لم يكن في قاعدة الجهاز).
  static Future<bool> _upsertServerProduct(Map p, int localStoreId,
      {bool updateStock = false}) async {
    final d = await Db.instance();
    final rawId = (p['id'] ?? '').toString();
    if (rawId.isEmpty) return false;
    final name = (p['name'] ?? '').toString().trim();
    int pid;
    List<Map<String, Object?>> existing;
    if (name.isEmpty) {
      existing = const [];
    } else {
      existing = await d.query(
        'products',
        where: 'storeId = ? AND TRIM(name) = ? AND active = 1',
        whereArgs: [localStoreId, name],
        limit: 1,
      );
    }
    if (existing.isEmpty) {
      pid = localId(rawId);
      existing = await d.query('products',
          where: 'id = ?', whereArgs: [pid], limit: 1);
    } else {
      pid = existing.first['id'] as int;
    }

    final images = <String>[];
    final imageUrl = (p['imageUrl'] ?? '').toString();
    if (imageUrl.startsWith('/')) {
      images.add(imageUrl);
    }

    // الحقول الخادمية — الحقيقة للمحتوى المنشور.
    final serverFields = <String, Object?>{
      'name': (p['name'] ?? '').toString(),
      'sizeName': (p['sizeName'] ?? '').toString(),
      'desc': (p['description'] ?? '').toString(),
      'category': (p['category'] ?? '').toString(),
      'productType': (p['productType'] ?? 'READY').toString(),
      'price': money(p['price']?.toString()),
      'wholesalePrice': money(p['wholesalePrice']?.toString()),
      'wholesaleMinQty':
          (p['wholesaleMinQty'] is num) ? (p['wholesaleMinQty'] as num).toInt() : 6,
      'bulkPrice': money(p['bulkPrice']?.toString()),
      'bulkMinQty': (p['bulkMinQty'] is num) ? (p['bulkMinQty'] as num).toInt() : 24,
      'stock': (p['stock'] is num) ? (p['stock'] as num).toInt() : 0,
      'unit': (p['unit'] ?? 'حبة').toString(),
      'unitStep': (p['unitStep'] is num) ? (p['unitStep'] as num).toDouble() : 1.0,
      'pricingType': (p['pricingType'] ?? 'FIXED').toString(),
      'stockType': (p['stockType'] ?? 'STOCK').toString(),
      'imagesJson': images.isEmpty ? '' : jsonEncode(images),
      'image': images.isEmpty ? ((p['emoji'] ?? '').toString()) : images.first,
      'attributesJson': (p['attributesJson'] ?? '').toString(),
      'optionsJson': (p['optionsJson'] ?? '').toString(),
      'emoji': (p['emoji'] ?? '').toString(),
      'active': 1,
    };

    bool wasNew;
    if (existing.isEmpty) {
      // صف جديد كامل — القيم المحلية الافتراضية لما لا يرسله الخادم.
      await d.insert(
        'products',
        {
          'id': pid,
          'storeId': localStoreId,
          ...serverFields,
          'sectionId': null,
          'categoryId': null,
          'unitPrice': 0,
          'availableTimesJson': '',
          'isSpecialPrice': 0,
          'variants': '',
          'variantsJson': '',
          'spin360': 0,
          'unitPackQty': 1,
          'barcode': '',
          'minStockAlert': 5,
          'supplierId': null,
          'supplierName': '',
          'costPrice': 0,
          'reorderLevel': 10,
          'minOrderSteps': 0,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      wasNew = true;
    } else {
      // v16.47.6: التحديث لا يمس المخزون المحلي — جهاز التاجر هو مصدر حقيقة
      // المخزون (الخطوة ٢ والنشر يرفعانه للخادم) وبيع الكاشير يخصمه محلياً؛
      // إعادة كتابة المخزون الخادمي فوق الصف القائم كانت تمحو أثر المبيعات
      // المحلية عند كل إقلاع. المحتوى (أسعار/وصف/تشكيلات) يظل خادمياً.
      // v16.53.7 (كتالوج العميل العام): جهاز العميل بلا مخزون محلي أصلاً —
      // الخادم مصدر توفر المنتج عنده فيسحب مخزونه أيضاً (updateStock).
      final updateFields = <String, Object?>{...serverFields}..remove('stock');
      if (updateStock) updateFields['stock'] = serverFields['stock'];
      // عُرفية الكتابة: تشغيل متكرر (استطلاع refresh كل ٢٥ ثانية) بآلاف صفوف
      // الكتالوج كان يعيد كتابة القيم نفسها في كل دورة — لا تحديث بلا فرق.
      final row = existing.first;
      var differs = false;
      for (final e in updateFields.entries) {
        final oldVal = row[e.key];
        final newVal = e.value;
        if (oldVal is num && newVal is num) {
          if (oldVal.toDouble() != newVal.toDouble()) {
            differs = true;
            break;
          }
        } else if (oldVal != newVal) {
          differs = true;
          break;
        }
      }
      if (differs) {
        await d.update('products', updateFields,
            where: 'id = ?', whereArgs: [pid]);
      }
      wasNew = false;
    }

    // التشكيلات — مطابقة بالخيارات المعيارية (مفاتيح مرتبة) وتحديث
    // الصف القائم بمعرفه؛ الغائب يُعطَّل تعطيلاً ليناً (لا حذف) حفاظاً
    // على مراجع السلال والطلبات القائمة.
    if (p['variants'] is! List) return wasNew;
    final existingVariants = await d.query('product_variants',
        where: 'productId = ?', whereArgs: [pid]);
    final matched = <int>{};
    for (final v in (p['variants'] as List)) {
      if (v is! Map) continue;
      final canonical = _canonicalOptionsJson(v['options']);
      final row = <String, Object?>{
        'optionsJson': canonical,
        'label': (v['label'] ?? '').toString(),
        'price': v['price'] != null ? money(v['price'].toString()) : null,
        'priceDelta': money(v['priceDelta']?.toString()),
        'stockSteps':
            (v['stockSteps'] is num) ? (v['stockSteps'] as num).toInt() : 0,
        'barcode': (v['barcode'] ?? '').toString(),
        'image': (v['image'] ?? '').toString(),
        'active': 1,
      };
      int? matchId;
      Map<String, Object?>? matchRow;
      for (final ev in existingVariants) {
        final id = ev['id'] as int;
        if (matched.contains(id)) continue;
        if (_canonicalOptionsJsonOfRow(ev['optionsJson']) == canonical) {
          matchId = id;
          matchRow = ev;
          break;
        }
      }
      if (matchId != null) {
        matched.add(matchId);
        // عُرفية الكتابة نفسها: تشكيلة بلا فرق فعلي لا تُكتب من جديد
        var variantDiffers = false;
        if (matchRow != null) {
          for (final e in row.entries) {
            final oldVal = matchRow[e.key];
            final newVal = e.value;
            if (oldVal is num && newVal is num) {
              if (oldVal.toDouble() != newVal.toDouble()) {
                variantDiffers = true;
                break;
              }
            } else if (oldVal != newVal) {
              variantDiffers = true;
              break;
            }
          }
        }
        if (variantDiffers) {
          await d.update('product_variants', row,
              where: 'id = ?', whereArgs: [matchId]);
        }
      } else {
        final newId = await d.insert('product_variants', {
          'productId': pid,
          'storeId': localStoreId,
          ...row,
          'createdAt': DateTime.now().toIso8601String(),
        });
        matched.add(newId);
      }
    }
    for (final ev in existingVariants) {
      final id = ev['id'] as int;
      if (!matched.contains(id) && ev['active'] == 1) {
        await d.update('product_variants', {'active': 0},
            where: 'id = ?', whereArgs: [id]);
      }
    }
    return wasNew;
  }

  /// JSON معياري للخيارات — مفاتيح مرتبة هجائياً؛ يطابق بناء الخادم
  /// (JSON.stringify) فيتساوى تشكيلتان مختلفتا ترتيب المفاتيح.
  static String _canonicalOptionsJson(Object? options) {
    Map<String, String> m;
    if (options is Map) {
      m = options.map((k, v) => MapEntry(k.toString(), v.toString()));
    } else {
      try {
        m = (jsonDecode((options ?? '{}').toString()) as Map)
            .map((k, v) => MapEntry(k.toString(), v.toString()));
      } catch (_) {
        m = {};
      }
    }
    final sorted = <String, String>{};
    final entries = m.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    for (final e in entries) {
      sorted[e.key] = e.value;
    }
    return jsonEncode(sorted);
  }

  static String _canonicalOptionsJsonOfRow(Object? stored) =>
      _canonicalOptionsJson(stored);
}
