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

  /// سحب منتجات المتجر المنشورة إلى قاعدة الجهاز (كتالوج الكاشير/التاجر).
  /// ترجع true إذا أُدخل صف جديد (منتج لم يكن موجوداً محلياً).
  static Future<bool> syncStoreProducts(String serverStoreId, int localStoreId) async {
    var inserted = false;
    try {
      final res = await ApiClient.instance
          .get('${Endpoints.products}?storeId=$serverStoreId');
      if (res['ok'] != true || res['products'] is! List) return false;
      for (final p in (res['products'] as List)) {
        if (p is! Map) continue;
        final isNew = await _upsertServerProduct(p, localStoreId);
        inserted = inserted || isNew;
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
  static Future<bool> _upsertStaffStore({
    required WorkplaceSyncContext ctx,
    required int id,
    required String name,
    required String category,
    required String status,
    required int isOpen,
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
        'type': 'BRANCH',
        'parentId': null,
        'status': status,
        'isOpen': isOpen,
        'minFreeDelivery': 0,
        'rating': 4.5,
        'balance': 0,
        'createdAt': DateTime.now().toIso8601String(),
        // v16.47.6: متجر خادمي مؤكد — تتصدر متاجر الخادم الاختيار الافتراضي.
        'remoteSynced': 1,
      });
      return true;
    }
    // موجود؟ حدّث الاسم/الحالة فقط — الملكية والحقول التشغيلية كما هي.
    final old = exists.first;
    final changed = old['name'] != name ||
        old['status'] != status ||
        old['isOpen'] != isOpen ||
        old['remoteSynced'] != 1;
    await d.update(
      'stores',
      {
        'name': name,
        'category': category,
        'status': status,
        'isOpen': isOpen,
        'remoteSynced': 1,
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
  /// ترجع true إذا أُدخل صف جديد (منتج لم يكن في قاعدة الجهاز).
  static Future<bool> _upsertServerProduct(Map p, int localStoreId) async {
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
      final updateFields = <String, Object?>{...serverFields}..remove('stock');
      await d.update('products', updateFields,
          where: 'id = ?', whereArgs: [pid]);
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
      for (final ev in existingVariants) {
        final id = ev['id'] as int;
        if (matched.contains(id)) continue;
        if (_canonicalOptionsJsonOfRow(ev['optionsJson']) == canonical) {
          matchId = id;
          break;
        }
      }
      if (matchId != null) {
        matched.add(matchId);
        await d.update('product_variants', row,
            where: 'id = ?', whereArgs: [matchId]);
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
