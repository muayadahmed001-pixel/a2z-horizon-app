// ============================================================
// A2Z HORIZON — رفع طلبات محرك الجهاز إلى الخادم (v16.53.2)
// موافقة العميل 02/01/2027. المعمارية: المحرك المحلي ينفّذ المال (المجرب)
// والخادم يعكس (mirror) — لا تنفيذ مزدوج:
//  • الرفع idempotent بكود الطلب، وقيود المحفظة بمراجع فريدة لكل حدث
//    تشمل هاتف الحساب (v16.53.2 — مراجعة مستقلة #4: منع تصادم الأجهزة
//    — كود ORD-YYYYMMDD-NNNNNN يبدأ 000001 على كل تثبيت جديد).
//  • حمولة الإلغاء تضمّن قيود الخصم نفسها مع قيود الاسترداد (v16.53.2 —
//    مراجعة مستقلة #1): إن لم يكن الخصم قد وصل الخادم بعدُ، يطبّق الاثنين
//    (صافي صفر)؛ وإن كان قد وصل، يكرّر المرجع فيُتجاهَل ويبقى الاسترداد —
//    لا ائتمان بلا خصم في أي حالة.
// ============================================================
import 'dart:async';

import '../core/network/api_client.dart';
import '../core/network/endpoints.dart';
import 'models.dart';
import 'repos.dart';

class ServerOrdersSync {
  /// يرفع طلبات محلية للخادم. [status]/[refund] لحالة الإلغاء واسترداده.
  /// يعيد رد الخادم أو null عند التعذر (بناء الحمولة داخل الحماية —
  /// لا استثناء يهرب إلى المستدعي فيجمّد الطابور).
  static Future<Map<String, dynamic>?> upload(
    Repo repo, {
    required List<Order> orders,
    required String customerPhone,
    String? status,
    bool refund = false,
  }) async {
    try {
      if (orders.isEmpty) return null;
      final out = await buildPayload(repo,
          orders: orders, customerPhone: customerPhone, status: status, refund: refund);
      // مفتاح idempotency حسب (الحساب + الطلبات + الحدث) — إعادة المحاولة
      // تعيد نفس المفتاح فلا يُكرر شيء، والإلغاء لاحقاً مفتاح مختلف.
      final key = 'sync-$customerPhone-${orders.map((o) => o.code).join('|')}-${status ?? 'LIVE'}-${refund ? 'R' : 'N'}';
      return await ApiClient.instance
          .post(Endpoints.ordersSync, data: {'orders': out}, idempotencyKey: key);
    } on Exception {
      return null;
    } catch (_) {
      return null;
    }
  }

  /// يبني حمولة الطلبات (نقية — بلا شبكة) بعقد الخادم: مبالغ صحيحة بالهللة،
  /// مراجع قيود فريدة تشمل الهاتف، أجرة التوصيل مع أول طلب فقط.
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
        void debitJournals() {
          journals.add({
            'ref': 'order-$customerPhone-${o.code}',
            'kind': 'ORDER_DEBIT',
            'amount': -o.total,
            'currency': o.currency,
            'note': 'خصم قيمة الطلب',
          });
          // أجرة التوصيل تُخصم مرة واحدة مع أول طلب (قاعدة المحرك)
          if (i == 0 && o.deliveryFee > 0) {
            journals.add({
              'ref': 'order-fee-$customerPhone-${o.code}',
              'kind': 'DELIVERY_FEE',
              'amount': -o.deliveryFee,
              'currency': o.currency,
              'note': 'أجرة التوصيل',
            });
          }
        }

        if (!refund) {
          debitJournals();
        } else {
          // v16.53.2 (مراجعة مستقلة #1): الإلغاء يحمل الخصم + الاسترداد معاً —
          // الخادم يكرّر المرجع فيطبّق ما لم يُطبّق فقط. صافي صفر إذا لم يكن
          // الخصم قد وصل، وإلا استرداد صافٍ — لا ائتمان بلا مقابل.
          debitJournals();
          journals.add({
            'ref': 'cancel-$customerPhone-${o.code}',
            'kind': 'ORDER_REFUND',
            'amount': o.total + (i == 0 ? o.deliveryFee : 0),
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
        'storeExternalId': null,
        'address': o.address,
        'deliveryMode': o.deliveryMode,
        'paymentMethod': o.paymentMethod,
        'orderType': o.orderType,
        'note': o.note,
        'total': o.total,
        'deliveryFee': o.deliveryFee,
        'currency': o.currency,
        // v16.53.2 (مراجعة مستقلة #6): رمز تسليم الكابتن يصل للخادم —
        // بدله كان الظل المحلي يكتب 1234 فيفشل تحقق التسليم.
        'deliveryPin': o.deliveryPin,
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

/// حالة المحرك المحلي → الحالة على سلك الخادم (CONFIRMED المحلية = ACCEPTED)
String _wireStatus(String s) => s.toUpperCase() == 'CONFIRMED' ? 'ACCEPTED' : s.toUpperCase();
