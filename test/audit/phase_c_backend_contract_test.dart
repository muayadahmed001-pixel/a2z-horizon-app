// ============================================================
// A2Z HORIZON — المرحلة ج: عقد الربط الحي مع الخادم
// (Next.js + MySQL محلي على localhost:3000).
//
// v16.53.4 — أُعيدت كتابة C-API2 و C-API3 ضد عقد الخادم المحصّن الحالي
// (دين موثق من دورة 16ج 29/12: كانت مكتوبة ضد عقد ما قبل تحصين
// v16.46.3). التحصينات مقصودة (لا أعطالاً) وموثقة أدناه بمرجع الملف:السطر:
//   1. تسعير خادمي سلط: طلبات unitPrice/stockUnits من العميل «تلميح قديم
//      مُهمل» (src/lib/cart-pricing.ts:26-27) — السعر والمخزون من الكتالوغ
//      وإعدادات طريقة البيع التي يهيئها التاجر حصراً.
//   2. optionsJson يحمل method لا يطابق إعدادات المنتج → 400
//      «طريقة البيع لم تعد مطابقة لإعدادات المنتج…» (cart-pricing.ts:121-124).
//   3. merchant/pricing-update موقوف 409 عمداً (src/app/api/merchant/[action]/
//      route.ts:854-856) — الكاتب المعتمد الوحيد هو product-published-pricing
//      (src/lib/merchant-published-product.ts) ببصمة توقّع وعمليات ذرّية.
//   4. checkout تنفيذ صارخ بمفتاح عملية من المعاينة نفسها + quoteToken
//      (src/app/api/market/[action]/route.ts:882+، src/lib/checkout-quote.ts).
// التشغيل: flutter test test/audit/phase_c_backend_contract_test.dart
// ============================================================
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_test/flutter_test.dart';

const String kBase = 'http://localhost:3000/api';

Future<Map<String, dynamic>> _api(
  String method,
  String path, {
  Map<String, dynamic>? body,
  String? token,
  Map<String, String>? headers,
}) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 30);
  try {
    final req = await client.openUrl(method, Uri.parse('$kBase$path'));
    req.headers.set('content-type', 'application/json');
    if (token != null) req.headers.set('authorization', 'Bearer $token');
    headers?.forEach((k, v) => req.headers.set(k, v));
    if (body != null) req.add(utf8.encode(jsonEncode(body)));
    // مهلة إجمالية للطلب (لا يوفرها HttpClient افتراضياً): تعليق الخادم يوقف
    // الاختبار كله بعد 10 دقائق بلا تشخيص — الآن يفشل خلال دقيقة برسالة واضحة
    final res = await req.close().timeout(const Duration(seconds: 60));
    final txt = await utf8.decoder.bind(res).join().timeout(const Duration(seconds: 60));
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

/// مفتاح عملية فريد يطابق ^[a-zA-Z0-9_-]{8,128}$ (atomicOperation.ts:11)
String _opKey(String tag) => '$tag-${DateTime.now().millisecondsSinceEpoch}-${DateTime.now().microsecondsSinceEpoch % 1000}';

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

  test('C-API2: سلة الخادم — تسعير خادمي سلط وتجاهل تلميحات العميل وفصل الأسطر بالخيارات وطلب نقدي', () async {
    final token = await _login('770000001', 'Ziad@2026');
    const barcode = '1000000007'; // خبز تنور — سعره الأساسي 500 (منتج بذرة بلا طريقة بيع مهيأة)
    final product = await _findProduct(token, barcode);
    final pid = product['id'].toString();
    final stockBefore = (product['stock'] as num).toInt();

    await _api('POST', '/market/cart-clear', body: {}, token: token);
    final optsA = jsonEncode({'v': 1, 'summary': 'سطر العقد أ'});
    final optsB = jsonEncode({'v': 1, 'summary': 'سطر العقد ب'});

    // سطر 1: مع تلميحات التسعير القديمة (unitPrice/stockUnits) — العقد المحصّن
    // يقبلهما كحقول متوافقة خلفياً لكنه يتجاهلهما كلياً (cart-pricing.ts:26-27):
    // السعر من الكتالوغ (500) وخصم المخزون = الكمية (1) لا 12.
    var res = await _api('POST', '/market/cart-add', token: token, body: {
      'productId': pid,
      'quantity': 1,
      'unitPrice': '750.00',
      'stockUnits': 12,
      'optionsJson': optsA,
      'note': 'تجربة العقد — سطر أ',
      'deliveryMode': 'SELF_SHOPPING',
    });
    expect(res['ok'], isTrue, reason: 'cart-add سطر 1: $res');
    expect(res['unitPrice'].toString(), '500.00000000',
        reason: 'التسعير خادمي سلط: تلميح unitPrice القديم يُتجاهل (cart-pricing.ts:26-27)');
    expect((res['stockUnits'] as num).toDouble(), 1.0,
        reason: 'تلميح stockUnits القديم يُتجاهل — خصم المخزون من الخادم = الكمية');

    // سطر 2: نفس المنتج بخيارات مختلفة — يجب أن يبقى سطراً مستقلاً (تفرد
    // optionsJson على المستخدم/المنتج/التشكيلة ما زال عقد السوق القائم)
    res = await _api('POST', '/market/cart-add', token: token, body: {
      'productId': pid,
      'quantity': 1,
      'optionsJson': optsB,
      'deliveryMode': 'SELF_SHOPPING',
    });
    expect(res['ok'], isTrue, reason: 'cart-add سطر 2: $res');

    // التحصين المقصود: optionsJson يحمل method لا تطابق إعدادات المنتج → 400
    // برسالة الخادم الحرفية (cart-pricing.ts:121-124). كان هذا سبب فشل الدورة
    // السابقة — الآن يُختبر بوصفه السلوك الصحيح.
    final rejected = await _api('POST', '/market/cart-add', token: token, body: {
      'productId': pid,
      'quantity': 1,
      'optionsJson': jsonEncode({'v': 1, 'method': 'unit_general', 'summary': 'درزن', 'qty': 1}),
      'deliveryMode': 'SELF_SHOPPING',
    });
    expect(rejected['ok'], isNot(true), reason: 'طريقة بيع غير مهيأة للمنتج يجب أن تُرفض: $rejected');
    expect(rejected['_status'], 400);
    expect(rejected['error'].toString(), contains('طريقة البيع لم تعد مطابقة'),
        reason: 'رسالة التحصين الموثقة (cart-pricing.ts:123)');

    var cart = await _api('GET', '/market/cart', token: token);
    expect(cart['ok'], isTrue, reason: 'cart: $cart');
    expect((cart['items'] as List).length, 2, reason: 'خيارات مختلفة = سطران');
    final items = (cart['items'] as List).cast<Map>();
    final lineA = items.firstWhere((e) => (e['optionsJson'] ?? '').toString().contains('سطر العقد أ'));
    final lineB = items.firstWhere((e) => (e['optionsJson'] ?? '').toString().contains('سطر العقد ب'));
    expect(lineA['price'].toString(), '500.00', reason: 'سعر الكتالوغ الخادمي يتقدم على أي تلميح من العميل');
    expect(lineB['price'].toString(), '500.00');
    expect((lineA['stockUnits'] as num).toDouble(), 1.0, reason: 'stockUnits خادمي = الكمية لمنتج بلا طريقة بيع قياسية');
    expect(lineA['note'].toString(), contains('تجربة العقد'));
    expect(cart['subtotal'].toString(), '1000.00');

    // تعديل كمية السطر المحدد بالـ cartId — يحافظ على خياراته ويضاعف stockUnits
    final lineAId = lineA['id'].toString();
    res = await _api('POST', '/market/cart-update', token: token, body: {
      'productId': pid,
      'cartId': lineAId,
      'quantity': 2,
    });
    expect(res['ok'], isTrue, reason: 'cart-update: $res');
    expect(res['unitPrice'].toString(), '500.00000000');
    expect((res['stockUnits'] as num).toDouble(), 2.0, reason: 'stockUnits يتضاعف مع الكمية');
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
    expect(only['price'].toString(), '500.00');
    expect((only['stockUnits'] as num).toDouble(), 2.0);
    expect(cart['subtotal'].toString(), '1000.00');

    // إعادة الكمية إلى 1 لاختبار خصم وحدة واحدة عند الإتمام
    res = await _api('POST', '/market/cart-update', token: token, body: {
      'productId': pid,
      'cartId': lineAId,
      'quantity': 1,
    });
    expect(res['ok'], isTrue, reason: 'cart-update رجوع لـ1: $res');
    cart = await _api('GET', '/market/cart', token: token);
    only = (cart['items'] as List).first as Map;
    expect((only['stockUnits'] as num).toDouble(), 1.0);
    expect(cart['subtotal'].toString(), '500.00');

    // معاينة الدفع النقدي — إلزامية قبل التأكيد: تعيد quoteToken وidempotencyKey
    // مرتبطين ببصمة السلة (checkout-quote.ts) بصلاحية 5 دقائق
    final prev = await _api('POST', '/market/checkout', token: token, body: {
      'confirm': false,
      'paymentMethod': 'CASH',
      'deliveryMode': 'SELF_SHOPPING',
      'address': 'استلام',
    });
    expect(prev['ok'], isTrue, reason: 'preview: $prev');
    expect(prev['subtotal'].toString(), '500.00000000');
    expect(prev['total'].toString(), '500.00000000');
    final quoteToken = prev['quoteToken']?.toString() ?? '';
    final idemKey = prev['idempotencyKey']?.toString() ?? '';
    expect(quoteToken, isNotEmpty, reason: 'المعاينة يجب أن تعيد quoteToken لعقد التنفيذ الحالي');
    expect(idemKey, isNotEmpty, reason: 'المعاينة يجب أن تعيد idempotencyKey يُستخدم ترويسةً عند التأكيد');

    // تأكيد الطلب — بمفتاح المعاينة نفسه + quoteToken: خصم مخزون فعلي وإفراغ
    // السلة وحفظ الخيارات والملاحظة في البند
    final conf = await _api('POST', '/market/checkout', token: token, headers: {
      'x-idempotency-key': idemKey,
    }, body: {
      'confirm': true,
      'paymentMethod': 'CASH',
      'deliveryMode': 'SELF_SHOPPING',
      'address': 'استلام',
      'quoteToken': quoteToken,
    });
    expect(conf['ok'], isTrue, reason: 'checkout: $conf');
    final orderNumber = ((conf['order'] as Map?)?['orderNumber'] ?? '').toString();
    expect(orderNumber, isNotEmpty);
    expect(((conf['order'] as Map?)?['total'] ?? '').toString(), '500.00000000');

    final stockAfter = await _stockOf(token, barcode);
    expect(stockBefore - stockAfter, 1,
        reason: 'خصم المخزون خادمي: كمية السطر (1). خصم درزن كامل 12 يتطلب اليوم '
            'تهيئة طريقة بيع unit_general من التاجر عبر مسودة النشر المعتمدة — '
            'لا تلميح عميل');

    final cartAfter = await _api('GET', '/market/cart', token: token);
    expect((cartAfter['items'] as List?) ?? const [], isEmpty, reason: 'السلة أُفرغت بعد الطلب');

    final myOrders = await _api('GET', '/market/orders-my', token: token);
    expect(myOrders['ok'], isTrue, reason: 'orders-my: $myOrders');
    final ord = (myOrders['orders'] as List).cast<Map>().firstWhere(
          (o) => o['orderNumber'] == orderNumber,
          orElse: () => throw StateError('الطلب $orderNumber غير موجود في orders-my'),
        );
    final oi = (ord['items'] as List).first as Map;
    expect(oi['note'].toString(), contains('تجربة العقد'), reason: 'ملاحظة السطر محفوظة في البند');
    expect(oi['optionsJson'].toString(), contains('سطر العقد أ'), reason: 'خيارات السطر محفوظة في البند');
  });

  test('C-API3: شرائح الجملة وجملة الجملة عبر خطوة التسعير المعتمدة ورفض الكتابة القديمة', () async {
    final ziad = await _login('770000001', 'Ziad@2026');
    final khalid = await _login('770000005', 'Khalid@2026');
    const barcode = '1000000007';
    final product = await _findProduct(ziad, barcode);
    final pid = product['id'].toString();
    final storeId = product['storeId'].toString();

    // معرّف فرع المحفظة (branchId) من شجرة التاجر — خطوة التسعير المعتمدة تتطلبه
    final myStores = await _api('GET', '/merchant/my-stores', token: khalid);
    expect(myStores['ok'], isTrue, reason: 'my-stores: $myStores');
    final store = (myStores['stores'] as List).cast<Map>().firstWhere(
          (s) => s['id'].toString() == storeId,
          orElse: () => throw StateError('متجر المنتج ليس ضمن شجرة خالد التجارية'),
        );
    final branchWalletId = store['branchId'].toString();

    await _api('POST', '/market/cart-clear', body: {}, token: ziad);
    try {
      // (1) التحصين المقصود: الكتابة القديمة pricing-update مرفوضة 409 برسالة
      // الخادم الحرفية (merchant/[action]/route.ts:854-856). كان هذا سبب فشل
      // الدورة السابقة — الآن يُختبر بوصفه السلوك الصحيح.
      final legacy = await _api('POST', '/merchant/pricing-update', token: khalid, body: {
        'id': pid,
        'price': '500',
        'wholesalePrice': '400',
        'wholesaleMinQty': 6,
        'bulkPrice': '300',
        'bulkMinQty': 24,
      });
      expect(legacy['ok'], isNot(true), reason: 'الكتابة القديمة غير المُوثقة يجب أن تُرفض: $legacy');
      expect(legacy['_status'], 409);
      expect(legacy['error'].toString(), contains('خطوات إدارة المنتجات المعتمدة'),
          reason: 'رسالة التحصين الموثقة (merchant/[action]/route.ts:855)');

      // (2) القراءة الموثقة: product-published يعيد المنتج + بصمة التزامن
      final readUri = '/merchant/product-published?storeId=$storeId'
          '&branchWalletId=$branchWalletId&productId=$pid';
      final read1 = await _api('GET', readUri, token: khalid);
      expect(read1['ok'], isTrue, reason: 'product-published: $read1');
      expect((read1['product'] as Map)['pricingAvailable'], isTrue,
          reason: 'منتج بذرة FIXED قابل للتسعير المعتمد: ${(read1['product'] as Map)['pricingBlockReason']}');
      final snap1 = (read1['product'] as Map)['snapshot'].toString();
      expect(snap1, isNotEmpty, reason: 'بصمة التزامن مطلوبة لكل كتابة تسعير معتمدة');

      // (3) الخطوة المعتمدة: حفظ شرائح الجملة/جملة الجملة عبر
      // product-published-pricing (عملية ذرّية بمفتاح إيدمبوتنسي وبصمة توقّع)
      final upd = await _api('POST', '/merchant/product-published-pricing', token: khalid, headers: {
        'x-idempotency-key': _opKey('capi3'),
      }, body: {
        'storeId': storeId,
        'branchWalletId': branchWalletId,
        'productId': pid,
        'expectedSnapshot': snap1,
        'pricing': {
          'currency': 'YER',
          'retailPrice': '500',
          'wholesalePrice': '400',
          'wholesaleMinQty': 6,
          'bulkPrice': '300',
          'bulkMinQty': 24,
          'unitWholesale': null,
          'costPrice': 0,
          'isSpecialPrice': false,
          'variantPrices': [],
        },
      });
      expect(upd['ok'], isTrue, reason: 'product-published-pricing: $upd');
      final p = upd['product'] as Map;
      expect(p['wholesalePrice'].toString(), '400.00000000');
      expect(p['bulkPrice'].toString(), '300.00000000');
      expect((p['wholesaleMinQty'] as num).toInt(), 6);
      expect((p['bulkMinQty'] as num).toInt(), 24);

      // كمية 6 → شريحة الجملة 400 (cart-pricing.ts:76-77)
      var res = await _api('POST', '/market/cart-add', token: ziad, body: {
        'productId': pid,
        'quantity': 6,
        'deliveryMode': 'SELF_SHOPPING',
      });
      expect(res['ok'], isTrue, reason: 'add qty6: $res');
      var cart = await _api('GET', '/market/cart', token: ziad);
      expect(((cart['items'] as List).first as Map)['price'].toString(), '400.00');
      expect(cart['subtotal'].toString(), '2400.00');

      // كمية 24 → شريحة جملة الجملة 300 (cart-pricing.ts:74-75)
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

      // العقد المحصّن: تلميح unitPrice من العميل لم يعد يتقدم على الشريحة —
      // يُتجاهل كلياً (cart-pricing.ts:26-27). القيمة المتوقعة تغيّرت من
      // '350.00' (عقد ما قبل التحصين) إلى سعر الشريحة '300.00' لأن التسعير
      // صار خادمياً سلطاً بلا استثناءات.
      await _api('POST', '/market/cart-clear', body: {}, token: ziad);
      res = await _api('POST', '/market/cart-add', token: ziad, body: {
        'productId': pid,
        'quantity': 24,
        'unitPrice': '350.00',
        'deliveryMode': 'SELF_SHOPPING',
      });
      expect(res['ok'], isTrue, reason: 'add مع تلميح قديم: $res');
      expect(res['unitPrice'].toString(), '300.00000000',
          reason: 'تلميح unitPrice يُتجاهل — سعر شريحة جملة الجملة من الكتالوج');
      cart = await _api('GET', '/market/cart', token: ziad);
      expect(((cart['items'] as List).first as Map)['price'].toString(), '300.00');
    } finally {
      // استعادة المنتج إلى بلا شريحتي جملة — عبر الكاتب المعتمد نفسه
      // (بصمة جديدة: التسعير الأول غيّر صف المنتج)
      try {
        final readUri = '/merchant/product-published?storeId=$storeId'
            '&branchWalletId=$branchWalletId&productId=$pid';
        final read2 = await _api('GET', readUri, token: khalid);
        final snap2 = ((read2['product'] as Map)['snapshot'] ?? '').toString();
        if (snap2.isNotEmpty) {
          await _api('POST', '/merchant/product-published-pricing', token: khalid, headers: {
            'x-idempotency-key': _opKey('capi3r'),
          }, body: {
            'storeId': storeId,
            'branchWalletId': branchWalletId,
            'productId': pid,
            'expectedSnapshot': snap2,
            'pricing': {
              'currency': 'YER',
              'retailPrice': '500',
              'wholesalePrice': null,
              'wholesaleMinQty': 6,
              'bulkPrice': null,
              'bulkMinQty': 24,
              'unitWholesale': null,
              'costPrice': 0,
              'isSpecialPrice': false,
              'variantPrices': [],
            },
          });
        }
      } catch (e) {
        // الاستعادة أفضل جهد — فشلها لا يخفي نتيجة السيناريو الأصلية
        debugPrint('C-API3 restore failed: $e');
      }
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
