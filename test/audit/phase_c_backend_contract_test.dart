// ============================================================
// A2Z HORIZON — المرحلة ج (19 ديسمبر 2026): عقد الربط الحي مع الخادم
// (Next.js + MySQL محلي على localhost:3000).
// يتحقق من: /api/meta، /api/settings/public، تسجيل الدخول، السلة بتسعير
// السطر المثبت (unitPrice/stockUnits/optionsJson)، فصل الأسطر بالخيارات،
// شرائح الجملة/جملة الجملة، الحفظ في الطلب، وخصم المخزون الفعلي.
// التشغيل: flutter test test/audit/phase_c_backend_contract_test.dart
// ============================================================
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const String kBase = 'http://localhost:3000/api';

Future<Map<String, dynamic>> _api(
  String method,
  String path, {
  Map<String, dynamic>? body,
  String? token,
}) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
  try {
    final req = await client.openUrl(method, Uri.parse('$kBase$path'));
    req.headers.set('content-type', 'application/json');
    if (token != null) req.headers.set('authorization', 'Bearer $token');
    if (body != null) req.add(utf8.encode(jsonEncode(body)));
    final res = await req.close();
    final txt = await utf8.decoder.bind(res).join();
    Map<String, dynamic> data;
    try {
      data = jsonDecode(txt) as Map<String, dynamic>;
    } catch (_) {
      data = {'ok': false, 'raw': txt.length > 300 ? txt.substring(0, 300) : txt};
    }
    data['_status'] = res.statusCode;
    return data;
  } finally {
    client.close(force: true);
  }
}

Future<String> _login(String phone, String password) async {
  final res = await _api('POST', '/auth/login', body: {'phone': phone, 'password': password});
  expect(res['ok'], isTrue, reason: 'تسجيل دخول $phone: $res');
  final token = res['token']?.toString() ?? '';
  expect(token, isNotEmpty);
  return token;
}

Future<Map<String, dynamic>> _findProduct(String token, String barcode) async {
  final storesRes = await _api('GET', '/market/stores', token: token);
  expect(storesRes['ok'], isTrue, reason: 'المتاجر: $storesRes');
  for (final s in (storesRes['stores'] as List? ?? const [])) {
    final sid = (s as Map)['id'].toString();
    final prodsRes = await _api('GET', '/market/products?storeId=${Uri.encodeQueryComponent(sid)}', token: token);
    if (prodsRes['ok'] != true) continue;
    for (final raw in (prodsRes['products'] as List? ?? const [])) {
      final p = Map<String, dynamic>.from(raw as Map);
      if (p['barcode'] == barcode) return p;
    }
  }
  throw StateError('لم يُعثر على المنتج ذي الباركود $barcode في الخادم');
}

Future<int> _stockOf(String token, String barcode) async {
  final p = await _findProduct(token, barcode);
  final v = p['stock'];
  return v is num ? v.toInt() : int.parse(v.toString());
}

/// فحص سريع لتوفر الخادم الحي (localhost:3000) — إذا لم يكن مشغّلاً
/// (كما في بيئة CI) تُتخطى اختبارات العقد الحي بدل أن تفشل.
Future<bool> _backendLive() async {
  HttpClient? probe;
  try {
    probe = HttpClient()..connectionTimeout = const Duration(seconds: 3);
    final req = await probe.openUrl('GET', Uri.parse('$kBase/meta'));
    final res = await req.close();
    final code = res.statusCode;
    probe.close(force: true);
    return code > 0;
  } catch (_) {
    probe?.close(force: true);
    return false;
  }
}

Future<void> main() async {
  // اختبار العقد الحي يُنفَّذ فقط مع خادم مشغّل على localhost:3000؛
  // في CI (بلا خادم) تُتخطى الاختبارات الأربعة بتوثيق واضح — لا فشلاً زائفاً.
  final live = await _backendLive();
  final String? skipWhy = live
      ? null
      : 'الخادم الحي غير متاح على localhost:3000 — اختبار عقد حي يُنفَّذ فقط مع خادم مشغّل محلياً';
  group('عقد الخادم الحي (localhost:3000)', () {
  test('C-API1: نقاط الصحة والمصادقة الأساسية على الخادم الحي', () async {
    final meta = await _api('GET', '/meta');
    expect(meta['ok'], isTrue, reason: 'meta: $meta');
    expect(meta['name']?.toString() ?? '', contains('a2z'));

    final pub = await _api('GET', '/settings/public');
    expect(pub['ok'], isTrue, reason: 'settings/public: $pub');

    final token = await _login('770000001', 'Ziad@2026');
    final me = await _api('GET', '/auth/me', token: token);
    expect(me['ok'], isTrue, reason: 'auth/me: $me');
  });

  test('C-API2: سلة الخادم — سعر السطر المثبت والخيارات وstockUnits وطلب نقدي', () async {
    final token = await _login('770000001', 'Ziad@2026');
    const barcode = '1000000007'; // خبز تنور — سعره الأساسي 500
    final product = await _findProduct(token, barcode);
    final pid = product['id'].toString();
    final stockBefore = (product['stock'] as num).toInt();

    await _api('POST', '/market/cart-clear', body: {}, token: token);
    final optsA = jsonEncode({'v': 1, 'method': 'unit_general', 'summary': 'درزن', 'qty': 1, 'unitPrice': 75000});
    final optsB = jsonEncode({'v': 1, 'method': 'unit_general', 'summary': 'حبة', 'qty': 1, 'unitPrice': 60000});

    // سطر 1: سعر مثبت 750 + خصم مخزون 12 (درزن)
    var res = await _api('POST', '/market/cart-add', token: token, body: {
      'productId': pid,
      'quantity': 1,
      'unitPrice': '750.00',
      'stockUnits': 12,
      'optionsJson': optsA,
      'note': 'تجربة العقد — درزن',
      'deliveryMode': 'SELF_SHOPPING',
    });
    expect(res['ok'], isTrue, reason: 'cart-add سطر 1: $res');

    // سطر 2: نفس المنتج بخيارات مختلفة — يجب أن يبقى سطراً مستقلاً
    res = await _api('POST', '/market/cart-add', token: token, body: {
      'productId': pid,
      'quantity': 1,
      'unitPrice': '600.00',
      'stockUnits': 1,
      'optionsJson': optsB,
      'deliveryMode': 'SELF_SHOPPING',
    });
    expect(res['ok'], isTrue, reason: 'cart-add سطر 2: $res');

    var cart = await _api('GET', '/market/cart', token: token);
    expect(cart['ok'], isTrue, reason: 'cart: $cart');
    expect((cart['items'] as List).length, 2, reason: 'خيارات مختلفة = سطران');
    final items = (cart['items'] as List).cast<Map>();
    final lineA = items.firstWhere((e) => e['optionsJson'] == optsA);
    final lineB = items.firstWhere((e) => e['optionsJson'] == optsB);
    expect(lineA['price'].toString(), '750.00', reason: 'السعر المثبت يتقدم على سعر المنتج 500');
    expect(lineB['price'].toString(), '600.00');
    expect((lineA['stockUnits'] as num).toDouble(), 12.0);
    expect(lineA['note'].toString(), contains('درزن'));
    expect(cart['subtotal'].toString(), '1350.00');

    // تعديل كمية السطر المحدد بالـ cartId — يحافظ على تسعيرته ويضاعف stockUnits
    final lineAId = lineA['id'].toString();
    res = await _api('POST', '/market/cart-update', token: token, body: {
      'productId': pid,
      'cartId': lineAId,
      'quantity': 2,
    });
    expect(res['ok'], isTrue, reason: 'cart-update: $res');
    final lineBId = lineB['id'].toString();
    res = await _api('POST', '/market/cart-update', token: token, body: {
      'productId': pid,
      'cartId': lineBId,
      'quantity': 0,
    });
    expect(res['ok'], isTrue, reason: 'حذف السطر الثاني: $res');

    cart = await _api('GET', '/market/cart', token: token);
    expect((cart['items'] as List).length, 1);
    var only = (cart['items'] as List).first as Map;
    expect(only['price'].toString(), '750.00');
    expect((only['stockUnits'] as num).toDouble(), 24.0, reason: 'stockUnits يتضاعف مع الكمية');
    expect(cart['subtotal'].toString(), '1500.00');

    // إعادة الكمية إلى 1 لاختبار خصم 12 وحدة عند الإتمام
    res = await _api('POST', '/market/cart-update', token: token, body: {
      'productId': pid,
      'cartId': lineAId,
      'quantity': 1,
    });
    expect(res['ok'], isTrue, reason: 'cart-update رجوع لـ1: $res');
    cart = await _api('GET', '/market/cart', token: token);
    only = (cart['items'] as List).first as Map;
    expect((only['stockUnits'] as num).toDouble(), 12.0);
    expect(cart['subtotal'].toString(), '750.00');

    // معاينة الدفع النقدي — المجموع مطابق لسعر السطر المثبت
    final prev = await _api('POST', '/market/checkout', token: token, body: {
      'confirm': false,
      'paymentMethod': 'CASH',
      'deliveryMode': 'SELF_SHOPPING',
      'address': 'استلام',
    });
    expect(prev['ok'], isTrue, reason: 'preview: $prev');
    expect(prev['subtotal'].toString(), '750.00');
    expect(prev['total'].toString(), '750.00');

    // تأكيد الطلب — خصم 12 وحدة مخزون فعلية وإفراغ السلة وحفظ الخيارات في البند
    final conf = await _api('POST', '/market/checkout', token: token, body: {
      'confirm': true,
      'paymentMethod': 'CASH',
      'deliveryMode': 'SELF_SHOPPING',
      'address': 'استلام',
    });
    expect(conf['ok'], isTrue, reason: 'checkout: $conf');
    final orderNumber = ((conf['order'] as Map?)?['orderNumber'] ?? '').toString();
    expect(orderNumber, isNotEmpty);
    expect(((conf['order'] as Map?)?['total'] ?? '').toString(), '750.00');

    final stockAfter = await _stockOf(token, barcode);
    expect(stockBefore - stockAfter, 12, reason: 'خصم مخزون الدرزن 12 وحدة');

    final cartAfter = await _api('GET', '/market/cart', token: token);
    expect((cartAfter['items'] as List?) ?? const [], isEmpty, reason: 'السلة أُفرغت بعد الطلب');

    final myOrders = await _api('GET', '/market/orders-my', token: token);
    expect(myOrders['ok'], isTrue, reason: 'orders-my: $myOrders');
    final ord = (myOrders['orders'] as List).cast<Map>().firstWhere(
          (o) => o['orderNumber'] == orderNumber,
          orElse: () => throw StateError('الطلب $orderNumber غير موجود في orders-my'),
        );
    final oi = (ord['items'] as List).first as Map;
    expect(oi['note'].toString(), contains('درزن'), reason: 'ملاحظة السطر محفوظة في البند');
    expect(oi['optionsJson'].toString(), contains('unit_general'), reason: 'خيارات السطر محفوظة في البند');
  });

  test('C-API3: شرائح الجملة وجملة الجملة على الخادم + حفظ الحدود من لوحة التاجر', () async {
    final ziad = await _login('770000001', 'Ziad@2026');
    final khalid = await _login('770000005', 'Khalid@2026');
    const barcode = '1000000007';
    final product = await _findProduct(ziad, barcode);
    final pid = product['id'].toString();

    await _api('POST', '/market/cart-clear', body: {}, token: ziad);
    try {
      final upd = await _api('POST', '/merchant/pricing-update', token: khalid, body: {
        'id': pid,
        'price': '500',
        'wholesalePrice': '400',
        'wholesaleMinQty': 6,
        'bulkPrice': '300',
        'bulkMinQty': 24,
      });
      expect(upd['ok'], isTrue, reason: 'pricing-update: $upd');
      final p = upd['product'] as Map;
      expect(p['wholesalePrice'].toString(), '400.00');
      expect(p['bulkPrice'].toString(), '300.00');
      expect((p['wholesaleMinQty'] as num).toInt(), 6);
      expect((p['bulkMinQty'] as num).toInt(), 24);

      // كمية 6 → شريحة الجملة 400
      var res = await _api('POST', '/market/cart-add', token: ziad, body: {
        'productId': pid,
        'quantity': 6,
        'deliveryMode': 'SELF_SHOPPING',
      });
      expect(res['ok'], isTrue, reason: 'add qty6: $res');
      var cart = await _api('GET', '/market/cart', token: ziad);
      expect(((cart['items'] as List).first as Map)['price'].toString(), '400.00');
      expect(cart['subtotal'].toString(), '2400.00');

      // كمية 24 → شريحة جملة الجملة 300
      await _api('POST', '/market/cart-clear', body: {}, token: ziad);
      res = await _api('POST', '/market/cart-add', token: ziad, body: {
        'productId': pid,
        'quantity': 24,
        'deliveryMode': 'SELF_SHOPPING',
      });
      expect(res['ok'], isTrue, reason: 'add qty24: $res');
      cart = await _api('GET', '/market/cart', token: ziad);
      expect(((cart['items'] as List).first as Map)['price'].toString(), '300.00');
      expect(cart['subtotal'].toString(), '7200.00');

      // سعر سطر مثبت يتقدم على الشريحة حتى مع كمية 24
      await _api('POST', '/market/cart-clear', body: {}, token: ziad);
      res = await _api('POST', '/market/cart-add', token: ziad, body: {
        'productId': pid,
        'quantity': 24,
        'unitPrice': '350.00',
        'optionsJson': jsonEncode({'v': 1, 'method': 'unit_general', 'summary': 'عرض خاص'}),
        'deliveryMode': 'SELF_SHOPPING',
      });
      expect(res['ok'], isTrue, reason: 'add مع سعر مثبت: $res');
      cart = await _api('GET', '/market/cart', token: ziad);
      expect(((cart['items'] as List).first as Map)['price'].toString(), '350.00');
    } finally {
      // استعادة المنتج المزروع إلى حالته الأصلية (بلا شريحتي جملة)
      await _api('POST', '/merchant/pricing-update', token: khalid, body: {
        'id': pid,
        'price': '500',
        'wholesalePrice': null,
        'bulkPrice': null,
        'wholesaleMinQty': 6,
        'bulkMinQty': 24,
      });
      await _api('POST', '/market/cart-clear', body: {}, token: ziad);
    }
  });

  test('C-API4: رفض خيارات السطر غير الصالحة واستمرار توافق العملاء القدامى', () async {
    final ziad = await _login('770000001', 'Ziad@2026');
    final product = await _findProduct(ziad, '1000000007');
    final pid = product['id'].toString();
    await _api('POST', '/market/cart-clear', body: {}, token: ziad);

    // optionsJson غير كائن JSON → رفض واضح
    final bad = await _api('POST', '/market/cart-add', token: ziad, body: {
      'productId': pid,
      'quantity': 1,
      'optionsJson': '[1,2,3]',
      'deliveryMode': 'SELF_SHOPPING',
    });
    expect(bad['ok'], isNot(true), reason: 'خيارات غير صالحة يجب أن تُرفض: $bad');

    // عميل قديم: بلا unitPrice/stockUnits/optionsJson — يعمل بالسعر الأساسي
    final legacy = await _api('POST', '/market/cart-add', token: ziad, body: {
      'productId': pid,
      'quantity': 1,
      'deliveryMode': 'SELF_SHOPPING',
    });
    expect(legacy['ok'], isTrue, reason: 'توافق خلفي: $legacy');
    final cart = await _api('GET', '/market/cart', token: ziad);
    final it = (cart['items'] as List).first as Map;
    expect(it['price'].toString(), '500.00');
    await _api('POST', '/market/cart-clear', body: {}, token: ziad);
  });
  }, skip: skipWhy);
}
