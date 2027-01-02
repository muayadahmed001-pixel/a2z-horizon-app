// ============================================================
// A2Z HORIZON — رفع طلبات محرك الجهاز إلى الخادم (v16.53.0)
// موافقة العميل 02/01/2027: «رفع الطلبات للخادم» — الطلبات كانت تُنفَّذ على
// محرك الجهاز فقط (جدول Order على الخادم = 0) فلا يراها التاجر ولا الكابتن
// من جهاز آخر، وطلباتي تختفي على جهاز جديد.
//
// المعمارية (قرار أمان المال): المحرك المحلي ينفّذ المال (المجرب بسنوات
// قواعده)، والخادم يعكس (mirror) — لا تنفيذ مزدوج:
//  • الرفع idempotent بكود الطلب (upsert على الخادم).
//  • دلتات المحفظة تُطبَّق على الخادم بمراجع فريدة (order-CODE / cancel-CODE)
//    لا تُطبَّق مرتين أبداً ولو أعيد الطلب آلاف المرات.
//  • السحب نازلاً عبر upsertServerOrder القائم (dedupe بكود الطلب).
// ============================================================
import 'dart:async';

import '../core/network/api_client.dart';
import '../core/network/endpoints.dart';
import 'engine_orders.dart';
import 'models.dart';
import 'repos.dart';

/// حالة المحرك المحلي → الحالة على سلك الخادم (CONFIRMED المحلية = ACCEPTED)
String _wireStatus(String s) => s.toUpperCase() == 'CONFIRMED' ? 'ACCEPTED' : s.toUpperCase();

class ServerOrdersSync {
  /// يبني حمولة رفع الطلبات من المحرك المحلي ويرسلها إلى الخادم.
  /// [status] لتجاوز الحالة المرفوعة (إلغاء)، و[refund] لاستبدال قيود
  /// الخصم بقيود الاسترداد (إلغاء عميل قبل انطلاق التوصيل).
  /// يعيد رد الخادم أو null عند التعذر.
  static Future<Map<String, dynamic>?> upload(
    Repo repo, {
    required List<Order> orders,
    required String customerPhone,
    String? status,
    bool refund = false,
  }) async {
    if (orders.isEmpty) return null;
    final out = await buildPayload(repo,
        orders: orders, customerPhone: customerPhone, status: status, refund: refund);
    // مفتاح idempotency حسب (الطلبات + الحدث) — إعادة المحاولة بعد انقطاع
    // تعيد نفس المفتاح فلا يُكرر شيء، بينما الإلغاء لاحقاً مفتاح مختلف
    final key = 'sync-${orders.map((o) => o.code).join('|')}-${status ?? 'LIVE'}-${refund ? 'R' : 'N'}';
    try {
      return await ApiClient.instance
          .post(Endpoints.ordersSync, data: {'orders': out}, idempotencyKey: key);
    } on Exception {
      return null;
    }
  }

  /// يبني حمولة الطلبات (نقية — بلا شبكة) بعقد الخادم: مبالغ صحيحة بالهللة،
  /// مراجع قيود فريدة، أجرة التوصيل مع أول طلب فقط.
  static Future<List<Map<String, dynamic>>> buildPayload(
    Repo repo, {
    required List<Order> orders,
    required String customerPhone,
    String? status,
    bool refund = false,
  }) async {
    final out = <Map<String, dynamic>>[];
    for (var i = 0; i < orders.length; i++) {
      final o = orders[i];
      final items = await repo.orderItems(o.id);
      final store = await repo.store(o.storeId);
      final journals = <Map<String, dynamic>>[];
      if (o.paymentMethod == 'WALLET') {
        // رسم منصة التوصيل (0.5%) يُخصم مع طلب المتجر الواحد فقط (مسار المحرك)
        // ويُسترد كاملاً عند الإلغاء — المرآة تتبع المخصوم الفعلي.
        final platformFee = orders.length == 1
            ? customerDeliveryPlatformFee(o.total,
                isDelivery: o.orderType == 'DELIVERY' && o.deliveryMode != 'SELF_SHOPPING')
            : 0;
        if (!refund) {
          journals.add({
            'ref': 'order-${o.code}',
            'kind': 'ORDER_DEBIT',
            'amount': -o.total,
            'currency': o.currency,
            'note': 'خصم قيمة الطلب',
          });
          // أجرة التوصيل تُخصم مرة واحدة مع أول طلب (قاعدة المحرك)
          if (i == 0 && o.deliveryFee > 0) {
            journals.add({
              'ref': 'order-fee-${o.code}',
              'kind': 'DELIVERY_FEE',
              'amount': -o.deliveryFee,
              'currency': o.currency,
              'note': 'أجرة التوصيل',
            });
          }
          if (platformFee > 0) {
            journals.add({
              'ref': 'order-pfee-${o.code}',
              'kind': 'PLATFORM_FEE',
              'amount': -platformFee,
              'currency': o.currency,
              'note': 'رسم منصة التوصيل',
            });
          }
        } else {
          journals.add({
            'ref': 'cancel-${o.code}',
            'kind': 'ORDER_REFUND',
            'amount': o.total + (i == 0 ? o.deliveryFee : 0) + platformFee,
            'currency': o.currency,
            'note': 'استرداد بعد إلغاء العميل',
          });
        }
      }
      out.add({
        'code': o.code,
        'status': _wireStatus(status ?? o.status),
        'customerPhone': customerPhone,
        'storeName': store.name,
        // المعرف المحلي تجزئة رقمية لا يعني شيئاً للخادم — المطابقة باسم المتجر
        // المزامَن (resolveStore: بالمعرف ثم بالاسم)
        'storeExternalId': null,
        'address': o.address,
        'deliveryMode': o.deliveryMode,
        'paymentMethod': o.paymentMethod,
        'orderType': o.orderType,
        'note': o.note,
        'total': o.total,
        'deliveryFee': o.deliveryFee,
        'currency': o.currency,
        'createdAt': o.createdAt,
        'items': items
            .map((it) => {'name': it.name, 'price': it.price, 'qty': it.qty})
            .toList(),
        'journal': journals,
      });
    }
    return out;
  }
}
