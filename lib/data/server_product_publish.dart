// ============================================================
// A2Z HORIZON — نشر منتج التاجر إلى الخادم (v16.47.4)
// دورة المسودة الخادمية نفسها: product-draft-save → quantities →
// pricing → publish — تُستدعى تلقائياً بعد اكتمال (١)+(٢)+(٣) محلياً
// (أي عند التسعير في الخطوة ٣) فيصل المنتج إلى السوق وبوابة الكاشير
// فوراً. فشل النشر لا يمنع الحفظ المحلي أبداً؛ تُعاد null عند النجاح
// أو الحالات الطبيعية (غير متصل/لا متجر خادمياً/الاسم منشور مسبقاً)،
// وتُعاد رسالة السبب حين يرفض الخادم النشر ليطّلع عليها التاجر.
// ============================================================
import 'dart:convert';

import 'package:flutter/foundation.dart' show visibleForTesting;

import '../core/network/api_client.dart';
import '../core/network/endpoints.dart';
import '../core/sale_methods.dart';
import 'db.dart';
import 'models.dart';
import 'server_catalog_sync.dart';

class ServerProductPublish {
  /// دورات قيد التنفيذ لكل منتج — تمنع نشراً مزدوجاً لحفظين سريعين
  /// (كل دورة تنشئ منتجاً خادمياً جديداً؛ الحارس يضمن دورة واحدة).
  static final Set<int> _inFlight = <int>{};

  /// نشر منتج محلي مكتمل التسعير إلى الخادم.
  /// ترجع null عند النجاح أو الحالات الطبيعية بلا نشر، ورسالة سبب
  /// عربية حين يرفض الخادم النشر صراحة (مثل «طريقة البيع تحتاج دعم
  /// محرك التسعير قبل النشر») ليعرف التاجر لماذا لم يصل للسوق.
  static Future<String?> publishIfOnline({required int localStoreId, required int productId}) async {
    if (!ApiClient.serverOnline.value) return null;
    if (!_inFlight.add(productId)) return null; // دورة جارية لنفس المنتج
    try {
      // 0) المنتج طازجاً من قاعدة الجهاز (بعد حفظ الخطوة ٣).
      final d = await Db.instance();
      final rows = await d.query('products',
          where: 'id = ?', whereArgs: [productId], limit: 1);
      if (rows.isEmpty) return null;
      final product = Product.fromMap(rows.first);

      // 1) متاجر المستخدم الخادمية — نطاق النشر (storeId + branchWalletId).
      final meRes = await ApiClient.instance.get(Endpoints.merchantMyStores);
      if (meRes['ok'] != true || meRes['stores'] is! List) return null;
      String? serverStoreId;
      String? branchWalletId;
      String currency = 'YER';
      for (final s in (meRes['stores'] as List)) {
        if (s is! Map) continue;
        final rawId = (s['id'] ?? '').toString();
        if (rawId.isEmpty) continue;
        if (ServerCatalogSync.localId(rawId) == localStoreId) {
          serverStoreId = rawId;
          branchWalletId = (s['branchId'] ?? '').toString();
          currency = (s['currency'] ?? 'YER').toString();
          break;
        }
      }
      if (serverStoreId == null || branchWalletId == null || branchWalletId.isEmpty) {
        return null;
      }

      // 1.5) منع تكرار النشر: منتج بنفس الاسم موجود على الخادم؟ لا تُنشئ
      // نسخة ثانية — دورة النشر تُنشئ منتجاً جديداً دائماً، والتحديث
      // للمنشور يسلك مسار product-published-* (دين دورة قادمة).
      final dupRes = await ApiClient.instance
          .get('${Endpoints.products}?storeId=$serverStoreId');
      if (dupRes['ok'] == true && dupRes['products'] is List) {
        final name = product.name.trim();
        for (final other in (dupRes['products'] as List)) {
          if (other is Map && (other['name'] ?? '').toString().trim() == name) {
            return null;
          }
        }
      }

      // 2) بيانات الطريقة والتشكيلات من قاعدة الجهاز.
      final info = ProductMethodInfo.fromProduct(product);
      final variantRows = await d.query(
        'product_variants',
        where: 'productId = ? AND active = 1',
        whereArgs: [product.id],
      );
      final variants = variantRows.map((r) {
        Map<String, String> options;
        try {
          options = (jsonDecode((r['optionsJson'] ?? '{}').toString())
                  as Map)
              .map((k, v) => MapEntry(k.toString(), v.toString()));
        } catch (_) {
          options = {};
        }
        return {
          'options': options,
          'barcode': (r['barcode'] ?? '').toString(),
          'image': null,
          '_label': (r['label'] ?? '').toString(),
          '_price': (r['price'] as num?)?.toDouble() ?? 0,
          '_stock': (r['stockSteps'] as num?)?.toInt() ?? 0,
        };
      }).toList();

      // 3) دورة المسودة الكاملة: حفظ → كميات → تسعير → نشر.
      final key = 'pub-${product.id}-${product.price}-${product.stock}';
      final common = {
        'storeId': serverStoreId,
        'branchWalletId': branchWalletId,
      };
      final meta = info.toJson();
      final save = await ApiClient.instance.post(
        '/merchant/product-draft-save',
        data: {
          ...common,
          'expectedRevision': 0,
          'metadata': {
            'name': product.name,
            'description': product.desc.isEmpty ? null : product.desc,
            'barcode': product.barcode.isEmpty ? null : product.barcode,
            'category': product.category.isEmpty ? null : product.category,
            'sizeName': product.sizeName.isEmpty ? null : product.sizeName,
            'unit': product.unit.isEmpty ? 'حبة' : product.unit,
            'stockType': product.stockType.isEmpty ? 'STOCK' : product.stockType,
            'unitStep': product.unitStep <= 0 ? 1.0 : product.unitStep,
            'minStockAlert': 5,
            'sectionId': null,
            'categoryId': null,
            'images': const <String>[],
            'methodMeta': meta,
            'variants': [
              for (final v in variants)
                {
                  // ترتيب مفاتيح الخيارات هجائياً — الخادم يبني variantKey
                  // بـ JSON.stringify بنفس ترتيب الإرسال، فيتطابق مع
                  // _variantKey في خطوتي الكميات والتسعير.
                  'options': _sortedMap(v['options'] as Map<String, String>),
                  'barcode': null,
                  'image': null,
                },
            ],
          },
        },
        idempotencyKey: '$key-save',
      );
      final draftId = (((save['draft'] ?? {}) as Map)['id'] ?? '').toString();
      if (save['ok'] != true || draftId.isEmpty) {
        return _reasonOf(save, 'تعذر حفظ بيانات المنتج على الخادم');
      }

      final quantities = await ApiClient.instance.post(
        '/merchant/product-draft-quantities',
        data: {
          ...common,
          'draftId': draftId,
          'expectedRevision': 1,
          'baseStock': variants.isEmpty ? product.stock : 0,
          'variantQuantities': [
            for (final v in variants)
              {
                'variantKey': _variantKey(v['options'] as Map<String, String>),
                'stockSteps': v['_stock'] as int,
              },
          ],
        },
        idempotencyKey: '$key-qty',
      );
      if (quantities['ok'] != true) {
        return _reasonOf(quantities, 'تعذر حفظ كميات المنتج على الخادم');
      }

      final pricing = await ApiClient.instance.post(
        '/merchant/product-draft-pricing',
        data: {
          ...common,
          'draftId': draftId,
          'expectedRevision': 2,
          'currency': currency,
          'retailPrice': _decimalFor(product.price, currency),
          'wholesalePrice': product.wholesalePrice > 0
              ? _decimalFor(product.wholesalePrice, currency)
              : null,
          'wholesaleMinQty': product.wholesaleMinQty > 0 ? product.wholesaleMinQty : 1,
          'bulkPrice': product.bulkPrice > 0 ? _decimalFor(product.bulkPrice, currency) : null,
          'bulkMinQty': product.bulkMinQty > 0 ? product.bulkMinQty : 1,
          // الخادم يتوقع costPrice عدداً صحيحاً بوحدات المئة (int) وليس
          // نصاً عشرياً — كان نصاً فترفض خطوة التسعير دائماً (مراجعة v16.47.4).
          'costPrice': product.costPrice,
          'variantPrices': [
            for (final v in variants)
              {
                'variantKey': _variantKey(v['options'] as Map<String, String>),
                'price': _decimalFor((v['_price'] as num).round(), currency),
              },
          ],
        },
        idempotencyKey: '$key-price',
      );
      if (pricing['ok'] != true) {
        return _reasonOf(pricing, 'تعذر حفظ تسعير المنتج على الخادم');
      }

      final publish = await ApiClient.instance.post(
        '/merchant/product-draft-publish',
        data: {...common, 'draftId': draftId, 'expectedRevision': 3, 'confirm': true},
        idempotencyKey: '$key-pub',
      );
      if (publish['ok'] != true) {
        // سبب حجب النشر إن أرجعه الخادم (مثل طرق البيع غير المدعومة
        // بمحرك التسعير البعيد) — يظهر للتاجر بدل الفشل الصامت.
        return _reasonOf(publish, 'تعذر نشر المنتج إلى السوق');
      }
      // النشر نجح — اسحب كتالوج المتجر فوراً كي يظهر المنتج في السوق
      // وبوابة الكاشير على هذا الجهاز بهوية الخادم (تحديث الصف المحلي
      // مكانه عبر مطابقة الاسم — لا صفان للمنتج نفسه).
      await ServerCatalogSync.syncStoreProducts(serverStoreId, localStoreId);
      return null;
    } catch (_) {
      return null;
    } finally {
      _inFlight.remove(productId);
    }
  }

  /// استخراج رسالة رفض الخادم من جسم الاستجابة (رسالة error أو
  /// publishBlockReason من عرض المسودة) أو رسالة احتياطية.
  static String _reasonOf(Map res, String fallback) {
    final err = res['error'];
    if (err is String && err.trim().isNotEmpty) return err;
    final draft = res['draft'];
    if (draft is Map) {
      final block = draft['publishBlockReason'];
      if (block is String && block.trim().isNotEmpty) return block;
    }
    return fallback;
  }

  /// خيارات بترتيب مفاتيح هجائي (كما يبني الخادم variantKey).
  static Map<String, String> _sortedMap(Map<String, String> options) {
    final m = <String, String>{};
    for (final e in (options.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key)))) {
      m[e.key] = e.value;
    }
    return m;
  }

  /// مفتاح التشكيلة الخادمي: JSON.stringify للخيارات بنفس ترتيب الإرسال.
  static String _variantKey(Map<String, String> options) =>
      jsonEncode(_sortedMap(options));

  /// للاختبارات — مفتاح التشكيلة كما يبنيه الخادم تماماً.
  @visibleForTesting
  static String variantKeyForTest(Map<String, String> options) =>
      _variantKey(options);

  /// وحدات المئة المحلية إلى نص سعري خادمي بدقة عملة الفرع:
  /// الريال اليمني أرقام صحيحة ('4500') والعملات الكسرية منزلتان
  /// ('7.50') — الخادم يرفض كسور YER (amount() بدقة العملة).
  @visibleForTesting
  static String decimalForTest(int minor, String currency) =>
      _decimalFor(minor, currency);

  static String _decimalFor(int minor, String currency) {
    if (currency == 'YER') {
      // YER بلا كسور — تقريب لأقرب ريال كامل.
      return ((minor + 50) ~/ 100).toString();
    }
    return (minor / 100.0).toStringAsFixed(2);
  }
}
