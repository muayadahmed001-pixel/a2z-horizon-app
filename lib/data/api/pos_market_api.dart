// ============================================================
// A2Z HORIZON — طبقة API موحدة لوحدة نقطة البيع + السوق + الكابتن
// + نقاط البيع الخارجية (External POS v1).
// كل مسارات الخادم الخاصة بهذه الوحدات + مغلفات مطبوعة تعيش هنا فقط.
// مصدر الحقيقة: handlers الخادم في
//   src/app/api/pos/[action]/route.ts
//   src/app/api/market/[action]/route.ts
//   src/app/api/orders/[action]/route.ts
//   src/app/api/external-pos/v1/**
// العملاء الماليون (POST) يمررون idempotencyKey ويحتفظون بمفاتيحهم
// لإعادة طلب الإيصال بنفس المفتاح عند فقد الاستجابة.
// ============================================================
import 'package:dio/dio.dart';
import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';

// ---------- مساعدات القراءة الموحدة (نفس دلالات شاشات الخادم) ----------
/// قائمة صفوف خادمية موحّدة: أي `List` إلى `List<Map<String, dynamic>>`
List<Map<String, dynamic>> serverRows(dynamic value) => value is List
    ? value.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList()
    : <Map<String, dynamic>>[];

/// نص آمن من صف خادمي (بدون null)
String serverText(Map<String, dynamic> row, String key) => row[key]?.toString() ?? '';

/// رقم آمن من قيمة خادمية (null عند غياب القيمة)
num? serverNum(dynamic value) => value is num ? value : null;

/// منطقي آمن من قيمة خادمية
bool serverBool(dynamic value) => value == true;

/// خريطة خادمية آمنة
Map<String, dynamic>? serverMap(dynamic value) =>
    value is Map ? Map<String, dynamic>.from(value) : null;

/// مبلغ خادمي للعرض: أسقط الأصفار العشرية الزائدة (1250.00 → 1250)
String serverMoney(dynamic value) {
  final text = value?.toString() ?? '—';
  return text.contains('.')
      ? text.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '')
      : text;
}

/// إحداثيات/أرقام كنص إدخال بخدمة ثابتة النقاط (لطلبات التسعير)
String fixedCoord(num v) {
  var t = v.toStringAsFixed(7);
  if (t == '-0.0000000') t = '0.0000000';
  return t;
}

/// مفتاح عملية جديد (idempotency) — نفس مولد عميل الـ API المركزي
String newOperationKey() => ApiClient.generateIdempotencyKey();

/// صيغة الاعتماد المستقل للمحطة الخارجية (ExternalPOSIntent grantId.raw)
const String externalPosIntentAuthPrefix = 'ExternalPOSIntent';

/// فحص مفتاح عملية صالح قبل إرساله للخادم
bool validOperationKey(String key) =>
    RegExp(r'^[A-Za-z0-9_-]{8,128}$').hasMatch(key);

/// عميل نقطة البيع/السوق/الطلبات/المحطات الخارجية — طبقة مطبوعة واحدة
class PosMarketApi {
  PosMarketApi._();
  static final PosMarketApi instance = PosMarketApi._();
  final ApiClient api = ApiClient.instance;

  // ============ فروع الكاشير ============
  /// GET /pos/branches — فروعي ككاشير (id, name, currency, hqName, balance)
  Future<Map<String, dynamic>> posBranches() => api.get('/pos/branches');

  /// GET /pos/invoices — فواتيري في فرع (تدوير الصفحات بـ cursor)
  Future<Map<String, dynamic>> posInvoices(String branchId, {int limit = 20, String? cursor}) =>
      api.get('/pos/invoices', queryParameters: {
        'branchId': branchId,
        if (limit != 20) 'limit': limit.toString(),
        if (cursor != null && cursor.isNotEmpty) 'cursor': cursor,
      });

  /// GET /pos/sales — مبيعات اليوم والنقد غير المودع للفرع
  Future<Map<String, dynamic>> posSales(String branchId) =>
      api.get('/pos/sales', queryParameters: {'branchId': branchId});

  /// GET /pos/products — كتالوج أصناف متجر الفرع
  Future<Map<String, dynamic>> posProducts(String branchId) =>
      api.get('/pos/products', queryParameters: {'branchId': branchId});

  // ============ الاستفسارات (خادمي) ============
  /// GET /pos/inquiries — استفسارات زبائن فروعي (inquiries[], openCount)
  Future<Map<String, dynamic>> posInquiries() => api.get('/pos/inquiries');

  /// POST /pos/inquiry-reply — {inquiryId, reply(1..500)}
  Future<Map<String, dynamic>> posInquiryReply(String inquiryId, String reply) =>
      api.post('/pos/inquiry-reply', data: {'inquiryId': inquiryId, 'reply': reply});

  /// POST /pos/inquiry-close — {inquiryId}
  Future<Map<String, dynamic>> posInquiryClose(String inquiryId) =>
      api.post('/pos/inquiry-close', data: {'inquiryId': inquiryId});

  // ============ معاينات وتنفيذ المرتجعات ============
  /// POST /pos/return-preview — {branchWalletId, invoiceId, lines?, returnLocationFulfillments?}
  Future<Map<String, dynamic>> returnPreview({
    required String branchWalletId,
    required String invoiceId,
    List<Map<String, dynamic>>? lines,
    Object? returnLocationFulfillments,
  }) =>
      api.post('/pos/return-preview', data: {
        'branchWalletId': branchWalletId,
        'invoiceId': invoiceId,
        if (lines != null) 'lines': lines,
        if (returnLocationFulfillments != null) 'returnLocationFulfillments': returnLocationFulfillments,
      });

  /// POST /pos/cash-return — مرتجع نقدي كامل (idempotent)
  Future<Map<String, dynamic>> cashReturn({
    required String branchWalletId,
    required String invoiceId,
    Object? returnLocationFulfillments,
    bool? physicalReturnConfirmed,
    String? locationReturnQuoteToken,
    required String idempotencyKey,
  }) =>
      api.post('/pos/cash-return',
          idempotencyKey: idempotencyKey,
          data: {
            'branchWalletId': branchWalletId,
            'invoiceId': invoiceId,
            if (returnLocationFulfillments != null) 'returnLocationFulfillments': returnLocationFulfillments,
            if (physicalReturnConfirmed != null) 'physicalReturnConfirmed': physicalReturnConfirmed,
            if (locationReturnQuoteToken != null) 'locationReturnQuoteToken': locationReturnQuoteToken,
          });

  /// POST /pos/cash-partial-return — مرتجع نقدي جزئي {lines} (idempotent)
  Future<Map<String, dynamic>> cashPartialReturn({
    required String branchWalletId,
    required String invoiceId,
    required List<Map<String, dynamic>> lines,
    Object? returnLocationFulfillments,
    bool? physicalReturnConfirmed,
    String? locationReturnQuoteToken,
    required String idempotencyKey,
  }) =>
      api.post('/pos/cash-partial-return',
          idempotencyKey: idempotencyKey,
          data: {
            'branchWalletId': branchWalletId,
            'invoiceId': invoiceId,
            'lines': lines,
            if (returnLocationFulfillments != null) 'returnLocationFulfillments': returnLocationFulfillments,
            if (physicalReturnConfirmed != null) 'physicalReturnConfirmed': physicalReturnConfirmed,
            if (locationReturnQuoteToken != null) 'locationReturnQuoteToken': locationReturnQuoteToken,
          });

  /// POST /pos/digital-return — مرتجع رقمي كامل (idempotent)
  Future<Map<String, dynamic>> digitalReturn({
    required String branchWalletId,
    required String invoiceId,
    Object? returnLocationFulfillments,
    bool? physicalReturnConfirmed,
    String? locationReturnQuoteToken,
    required String idempotencyKey,
  }) =>
      api.post('/pos/digital-return',
          idempotencyKey: idempotencyKey,
          data: {
            'branchWalletId': branchWalletId,
            'invoiceId': invoiceId,
            if (returnLocationFulfillments != null) 'returnLocationFulfillments': returnLocationFulfillments,
            if (physicalReturnConfirmed != null) 'physicalReturnConfirmed': physicalReturnConfirmed,
            if (locationReturnQuoteToken != null) 'locationReturnQuoteToken': locationReturnQuoteToken,
          });

  /// POST /pos/digital-partial-return-preview — {branchWalletId, invoiceId, lines?, returnLocationFulfillments?}
  Future<Map<String, dynamic>> digitalPartialReturnPreview({
    required String branchWalletId,
    required String invoiceId,
    List<Map<String, dynamic>>? lines,
    Object? returnLocationFulfillments,
  }) =>
      api.post('/pos/digital-partial-return-preview', data: {
        'branchWalletId': branchWalletId,
        'invoiceId': invoiceId,
        if (lines != null) 'lines': lines,
        if (returnLocationFulfillments != null) 'returnLocationFulfillments': returnLocationFulfillments,
      });

  /// POST /pos/digital-partial-return — {…, expectedSequence, physicalReturnConfirmed?, locationReturnQuoteToken?}
  Future<Map<String, dynamic>> digitalPartialReturn({
    required String branchWalletId,
    required String invoiceId,
    required List<Map<String, dynamic>> lines,
    required int expectedSequence,
    Object? returnLocationFulfillments,
    bool? physicalReturnConfirmed,
    String? locationReturnQuoteToken,
    required String idempotencyKey,
  }) =>
      api.post('/pos/digital-partial-return',
          idempotencyKey: idempotencyKey,
          data: {
            'branchWalletId': branchWalletId,
            'invoiceId': invoiceId,
            'lines': lines,
            'expectedSequence': expectedSequence,
            if (returnLocationFulfillments != null) 'returnLocationFulfillments': returnLocationFulfillments,
            if (physicalReturnConfirmed != null) 'physicalReturnConfirmed': physicalReturnConfirmed,
            if (locationReturnQuoteToken != null) 'locationReturnQuoteToken': locationReturnQuoteToken,
          });

  /// POST /pos/mixed-return-preview — {branchWalletId, invoiceId, lines?, returnLocationFulfillments?}
  Future<Map<String, dynamic>> mixedReturnPreview({
    required String branchWalletId,
    required String invoiceId,
    List<Map<String, dynamic>>? lines,
    Object? returnLocationFulfillments,
  }) =>
      api.post('/pos/mixed-return-preview', data: {
        'branchWalletId': branchWalletId,
        'invoiceId': invoiceId,
        if (lines != null) 'lines': lines,
        if (returnLocationFulfillments != null) 'returnLocationFulfillments': returnLocationFulfillments,
      });

  /// POST /pos/mixed-return — تنفيذ مباشر بلا جزء نقدي
  Future<Map<String, dynamic>> mixedReturn({
    required String branchWalletId,
    required String invoiceId,
    required List<Map<String, dynamic>> lines,
    required int expectedSequence,
    required String expectedCashAmount,
    required String expectedDigitalAmount,
    required bool cashHandedBackConfirmed,
    required String idempotencyKey,
  }) =>
      api.post('/pos/mixed-return',
          idempotencyKey: idempotencyKey,
          data: {
            'branchWalletId': branchWalletId,
            'invoiceId': invoiceId,
            'lines': lines,
            'expectedSequence': expectedSequence,
            'expectedCashAmount': expectedCashAmount,
            'expectedDigitalAmount': expectedDigitalAmount,
            'cashHandedBackConfirmed': cashHandedBackConfirmed,
          });

  // ============ المرتجع النقدي المحتجز (mixed-cash) ============
  /// POST /pos/mixed-cash-prepare — احتجاز الجزء الرقمي قبل تسليم النقد
  Future<Map<String, dynamic>> mixedCashPrepare({
    required String branchWalletId,
    required String invoiceId,
    required List<Map<String, dynamic>> lines,
    required int expectedSequence,
    required String expectedCashAmount,
    required String expectedDigitalAmount,
    required String idempotencyKey,
  }) =>
      api.post('/pos/mixed-cash-prepare',
          idempotencyKey: idempotencyKey,
          data: {
            'branchWalletId': branchWalletId,
            'invoiceId': invoiceId,
            'lines': lines,
            'expectedSequence': expectedSequence,
            'expectedCashAmount': expectedCashAmount,
            'expectedDigitalAmount': expectedDigitalAmount,
          });

  /// POST /pos/mixed-cash-report — إقرار تسليم النقد فعلياً
  Future<Map<String, dynamic>> mixedCashReport({
    required String branchWalletId,
    required String invoiceId,
    required String intentId,
    required int expectedRevision,
    required String declaredCashAmount,
    required String idempotencyKey,
  }) =>
      api.post('/pos/mixed-cash-report',
          idempotencyKey: idempotencyKey,
          data: {
            'branchWalletId': branchWalletId,
            'invoiceId': invoiceId,
            'intentId': intentId,
            'expectedRevision': expectedRevision,
            'declaredCashAmount': declaredCashAmount,
          });

  /// POST /pos/mixed-cash-confirm — تسوية المرتجع بعد الإقرار
  Future<Map<String, dynamic>> mixedCashConfirm({
    required String branchWalletId,
    required String invoiceId,
    required String intentId,
    required int expectedRevision,
    required String idempotencyKey,
  }) =>
      api.post('/pos/mixed-cash-confirm',
          idempotencyKey: idempotencyKey,
          data: {
            'branchWalletId': branchWalletId,
            'invoiceId': invoiceId,
            'intentId': intentId,
            'expectedRevision': expectedRevision,
          });

  /// POST /pos/mixed-cash-refuse — إلغاء الطلب بإقرار عدم تسليم نقد
  Future<Map<String, dynamic>> mixedCashRefuse({
    required String branchWalletId,
    required String invoiceId,
    required String intentId,
    required int expectedRevision,
    required String idempotencyKey,
  }) =>
      api.post('/pos/mixed-cash-refuse',
          idempotencyKey: idempotencyKey,
          data: {
            'branchWalletId': branchWalletId,
            'invoiceId': invoiceId,
            'intentId': intentId,
            'expectedRevision': expectedRevision,
            'noCashHandedBack': true,
          });

  /// POST /pos/mixed-cash-review — طلب تسوية/تدقيق من الكاشير (note 10..191)
  Future<Map<String, dynamic>> mixedCashReview({
    required String branchWalletId,
    required String invoiceId,
    required String intentId,
    required int expectedRevision,
    required String note,
    required String idempotencyKey,
  }) =>
      api.post('/pos/mixed-cash-review',
          idempotencyKey: idempotencyKey,
          data: {
            'branchWalletId': branchWalletId,
            'invoiceId': invoiceId,
            'intentId': intentId,
            'expectedRevision': expectedRevision,
            'note': note,
          });

  /// POST /pos/mixed-cash-admin-review — قرار الإدارة (NO_HAND_BACK/HAND_BACK_REPORTED/MARK_UNCERTAIN)
  Future<Map<String, dynamic>> mixedCashAdminReview({
    required String branchWalletId,
    required String invoiceId,
    required String intentId,
    required int expectedRevision,
    required String note,
    required String decision,
    required String idempotencyKey,
  }) =>
      api.post('/pos/mixed-cash-admin-review',
          idempotencyKey: idempotencyKey,
          data: {
            'branchWalletId': branchWalletId,
            'invoiceId': invoiceId,
            'intentId': intentId,
            'expectedRevision': expectedRevision,
            'note': note,
            'decision': decision,
          });

  /// GET /pos/mixed-cash-intent — حالة طلبات المرتجع لفاتورة (كاشير)
  Future<Map<String, dynamic>> mixedCashIntent(String branchWalletId, String invoiceId) =>
      api.get('/pos/mixed-cash-intent',
          queryParameters: {'branchWalletId': branchWalletId, 'invoiceId': invoiceId});

  /// GET /pos/mixed-cash-admin-intents — نفس القراءة للإدارة
  Future<Map<String, dynamic>> mixedCashAdminIntents(String branchWalletId, String invoiceId) =>
      api.get('/pos/mixed-cash-admin-intents',
          queryParameters: {'branchWalletId': branchWalletId, 'invoiceId': invoiceId});

  /// GET /pos/mixed-cash-operation-status — إيصال عملية mixed-cash بمفتاحها
  Future<Map<String, dynamic>> mixedCashOperationStatus(String key) =>
      api.get('/pos/mixed-cash-operation-status', queryParameters: {'key': key});

  /// GET /pos/operation-status — إيصال أي عملية نقطة بيع بمفتاحها
  Future<Map<String, dynamic>> posOperationStatus(String key) =>
      api.get('/pos/operation-status', queryParameters: {'key': key});

  // ============ المرتجع المختلط المتتبع (tracked-mixed reviewed) ============
  /// POST /pos/tracked-mixed-review — مراجعة إثبات الموقع الأول
  Future<Map<String, dynamic>> trackedMixedReview({
    required String branchWalletId,
    required String invoiceId,
    required List<Map<String, dynamic>> lines,
    Object? returnLocationFulfillments,
  }) =>
      api.post('/pos/tracked-mixed-review', data: {
        'branchWalletId': branchWalletId,
        'invoiceId': invoiceId,
        'lines': lines,
        if (returnLocationFulfillments != null) 'returnLocationFulfillments': returnLocationFulfillments,
      });

  /// POST /pos/tracked-mixed-{prepare|report|confirm|refuse}
  Future<Map<String, dynamic>> trackedMixedAction(String action, Map<String, dynamic> body, String idempotencyKey) =>
      api.post('/pos/tracked-mixed-$action', idempotencyKey: idempotencyKey, data: body);

  /// GET /pos/tracked-mixed-intent — حالة الطلب الحالي للفاتورة
  Future<Map<String, dynamic>> trackedMixedIntent(String branchWalletId, String invoiceId) =>
      api.get('/pos/tracked-mixed-intent',
          queryParameters: {'branchWalletId': branchWalletId, 'invoiceId': invoiceId});

  /// GET /pos/tracked-mixed-operation-status — إيصال عملية متتبعة بمفتاحها
  Future<Map<String, dynamic>> trackedMixedOperationStatus({
    required String branchWalletId,
    required String invoiceId,
    required String key,
  }) =>
      api.get('/pos/tracked-mixed-operation-status', queryParameters: {
        'branchWalletId': branchWalletId,
        'invoiceId': invoiceId,
        'key': key,
      });

  // ============ دورة النقد المودع (deposited-cash) ============
  /// GET /pos/deposited-cash-status — إيصال عملية مرتجع مودع بمفتاحها
  Future<Map<String, dynamic>> depositedCashStatus(String key) =>
      api.get('/pos/deposited-cash-status', queryParameters: {'key': key});

  /// GET /pos/deposited-cash-owner-claims — طلبات مرتجعات مودعة لفروعي (مالك)
  Future<Map<String, dynamic>> depositedCashOwnerClaims({String? cursor}) =>
      api.get('/pos/deposited-cash-owner-claims',
          queryParameters: (cursor != null && cursor.isNotEmpty) ? {'cursor': cursor} : null);

  /// POST /pos/deposited-cash-review — مراجعة مرتجع نقد مودع (lines = سطور مختارة للمعاينة)
  Future<Map<String, dynamic>> depositedCashReview({
    required String branchWalletId,
    required String invoiceId,
    List<Map<String, dynamic>> lines = const [],
  }) =>
      api.post('/pos/deposited-cash-review', data: {
        'branchWalletId': branchWalletId,
        'invoiceId': invoiceId,
        'lines': lines,
      });

  /// POST /pos/deposited-cash-{request|approve|decline|cancel|report|restock}
  Future<Map<String, dynamic>> depositedCashAction(String action, Map<String, dynamic> body, String idempotencyKey) =>
      api.post('/pos/$action', idempotencyKey: idempotencyKey, data: body);

  // ============ المخزون والمواقع ============
  /// POST /pos/stock-consume — خصم كميات أصناف يدوي بعد بيع خارج السلة
  Future<Map<String, dynamic>> stockConsume({
    required String branchWalletId,
    required List<Map<String, dynamic>> items,
    required String idempotencyKey,
  }) =>
      api.post('/pos/stock-consume',
          idempotencyKey: idempotencyKey,
          data: {'branchWalletId': branchWalletId, 'items': items});

  /// GET /pos/location-allocation — قراءة توزيع مواقع صنف في فرع
  Future<Map<String, dynamic>> locationAllocation(String branchWalletId, String productId) =>
      api.get('/pos/location-allocation',
          queryParameters: {'branchWalletId': branchWalletId, 'productId': productId});

  // ============ السوق المتصل ============
  /// GET /market/live-ads — إعلانات مدفوعة حية لبلد المستخدم
  Future<Map<String, dynamic>> liveAds() => api.get('/market/live-ads');

  /// GET /market/sections — أقسام متجر (sections[]: id, name, emoji, productsCount)
  Future<Map<String, dynamic>> marketSections(String storeId) =>
      api.get('/market/sections', queryParameters: {'storeId': storeId});

  /// POST /market/inquiry-send — {storeId, message(2..500)}
  Future<Map<String, dynamic>> marketInquirySend(String storeId, String message) =>
      api.post('/market/inquiry-send', data: {'storeId': storeId, 'message': message});

  /// POST /market/delivery-office-quote — تسعير معلوماتي لمكتب توصيل
  Future<Map<String, dynamic>> deliveryOfficeQuote({
    required String storeId,
    required String deliveryLat,
    required String deliveryLng,
    String? officeId,
  }) =>
      api.post('/market/delivery-office-quote', data: {
        'storeId': storeId,
        'officeId': officeId,
        'deliveryLat': deliveryLat,
        'deliveryLng': deliveryLng,
      });

  /// POST /market/office-dispatch-evidence — تحدي/تحقق إثبات مزود التوصيل
  Future<Map<String, dynamic>> officeDispatchEvidence(Map<String, dynamic> body) =>
      api.post('/market/office-dispatch-evidence', data: body);

  /// POST /market/tracked-location-request — طلب مراجعة موقع مخزون متتبع
  Future<Map<String, dynamic>> trackedLocationRequest({
    required String storeId,
    required String branchWalletId,
    required String productId,
    String? variantId,
    required int quantitySteps,
  }) =>
      api.post('/market/tracked-location-request', data: {
        'storeId': storeId,
        'branchWalletId': branchWalletId,
        'productId': productId,
        'variantId': variantId,
        'quantitySteps': quantitySteps,
      });

  /// POST /market/tracked-location-owner-review — اختيار المالك للموقع
  Future<Map<String, dynamic>> trackedLocationOwnerReview(Map<String, dynamic> body) =>
      api.post('/market/tracked-location-owner-review', data: body);

  /// POST /market/tracked-location-verify — تحقق المشتري من إثبات الموقع
  Future<Map<String, dynamic>> trackedLocationVerify(Map<String, dynamic> body) =>
      api.post('/market/tracked-location-verify', data: body);

  /// POST /market/tracked-checkout-review — معاينة شراء متتبع موقعة
  Future<Map<String, dynamic>> trackedCheckoutReview({
    required Map<String, dynamic> handoff,
    required String pocketId,
  }) =>
      api.post('/market/tracked-checkout-review', data: {'handoff': handoff, 'pocketId': pocketId});

  /// POST /market/tracked-checkout-confirm — تنفيذ الشراء المتتبع (المفتاح = ownerReviewNonce)
  Future<Map<String, dynamic>> trackedCheckoutConfirm({
    required Map<String, dynamic> handoff,
    required String pocketId,
    required String quoteNonce,
    required String quoteProof,
    required String idempotencyKey,
  }) =>
      api.post('/market/tracked-checkout-confirm',
          idempotencyKey: idempotencyKey,
          data: {
            'handoff': handoff,
            'pocketId': pocketId,
            'quoteNonce': quoteNonce,
            'quoteProof': quoteProof,
          });

  /// GET /market/tracked-checkout-purchase-receipt-status — استعادة إيصال الشراء المتتبع
  /// (المفتاح يُمرَّر في ترويسة X-Idempotency-Key كما في الخادم)
  Future<Map<String, dynamic>> trackedCheckoutPurchaseReceiptStatus(String key, String requestHash) =>
      api.get('/market/tracked-checkout-purchase-receipt-status',
          queryParameters: {'requestHash': requestHash},
          options: Options(headers: {'X-Idempotency-Key': key}));

  // ============ الكابتن/الطلبات ============
  /// POST /orders/complete-pickup — استلام ذاتي {orderId, pin} (idempotent)
  Future<Map<String, dynamic>> completePickup({
    required String orderId,
    required String pin,
    required String idempotencyKey,
  }) =>
      api.post('/orders/complete-pickup',
          idempotencyKey: idempotencyKey, data: {'orderId': orderId, 'pin': pin});

  /// GET /orders/handoff-receipt — استرداد إيصال تسليم/استلام ذاتي (المفتاح في الترويسة)
  Future<Map<String, dynamic>> handoffReceipt(String orderId, String operation, String key) =>
      api.get('/orders/handoff-receipt',
          queryParameters: {'orderId': orderId, 'operation': operation},
          options: Options(headers: {'X-Idempotency-Key': key}));

  /// GET /orders/cancel-receipt — استرداد إيصال إلغاء متتبع (المفتاح في الترويسة)
  Future<Map<String, dynamic>> cancelReceipt(String orderId, String key) =>
      api.get('/orders/cancel-receipt',
          queryParameters: {'orderId': orderId},
          options: Options(headers: {'X-Idempotency-Key': key}));

  // ============ نقاط البيع الخارجية v1 — التسجيل والربط ============
  /// GET /external-pos/v1/connections — اتصالات مالك النشاط
  Future<Map<String, dynamic>> externalConnections() => api.get('/external-pos/v1/connections');

  /// GET /external-pos/v1/connection-detail — اتصال + محطاته
  Future<Map<String, dynamic>> externalConnectionDetail(String connectionId) =>
      api.get('/external-pos/v1/connection-detail', queryParameters: {'connectionId': connectionId});

  /// GET /external-pos/v1/terminal-detail — محطة واحدة
  Future<Map<String, dynamic>> externalTerminalDetail(String terminalId) =>
      api.get('/external-pos/v1/terminal-detail', queryParameters: {'terminalId': terminalId});

  /// GET /external-pos/v1/terminal-status — حالة المحطة باعتمادها (ExternalPOS id.version.raw)
  Future<Map<String, dynamic>> externalTerminalStatus(String terminalCredential) async {
    final res = await _plainExternalDio(credential: terminalCredential, scheme: 'ExternalPOS')
        .get<dynamic>('/external-pos/v1/terminal-status');
    return _unwrapPlain(res, 'تعذر قراءة حالة المحطة');
  }

  /// GET /external-pos/v1/operation-status — إيصال عملية تسجيل بمفتاحها
  Future<Map<String, dynamic>> externalOperationStatus(String key) =>
      api.get('/external-pos/v1/operation-status', queryParameters: {'key': key});

  /// POST /external-pos/v1/connection-review — معاينة موقعة لربط مركز
  Future<Map<String, dynamic>> connectionReview({
    required String hqWalletId,
    required String softwareName,
    required String softwareVersion,
    required String externalInstallationId,
  }) =>
      api.post('/external-pos/v1/connection-review', data: {
        'hqWalletId': hqWalletId,
        'providerCode': 'GENERIC',
        'softwareName': softwareName,
        'softwareVersion': softwareVersion,
        'externalInstallationId': externalInstallationId,
      });

  /// POST /external-pos/v1/connection-create — إنشاء اتصال (idempotent)
  Future<Map<String, dynamic>> connectionCreate({
    required String hqWalletId,
    required String softwareName,
    required String softwareVersion,
    required String externalInstallationId,
    required String reviewToken,
    required String idempotencyKey,
  }) =>
      api.post('/external-pos/v1/connection-create',
          idempotencyKey: idempotencyKey,
          data: {
            'hqWalletId': hqWalletId,
            'providerCode': 'GENERIC',
            'softwareName': softwareName,
            'softwareVersion': softwareVersion,
            'externalInstallationId': externalInstallationId,
            'reviewToken': reviewToken,
            'confirmEnrollment': true,
          });

  /// POST /external-pos/v1/terminal-review — معاينة موقعة لتسجيل محطة
  Future<Map<String, dynamic>> terminalReview({
    required String connectionId,
    required String branchWalletId,
    required String externalTerminalId,
  }) =>
      api.post('/external-pos/v1/terminal-review', data: {
        'connectionId': connectionId,
        'branchWalletId': branchWalletId,
        'externalTerminalId': externalTerminalId,
      });

  /// POST /external-pos/v1/terminal-enroll — تسجيل محطة (idempotent)
  Future<Map<String, dynamic>> terminalEnroll({
    required String connectionId,
    required String branchWalletId,
    required String externalTerminalId,
    required String reviewToken,
    required String idempotencyKey,
  }) =>
      api.post('/external-pos/v1/terminal-enroll',
          idempotencyKey: idempotencyKey,
          data: {
            'connectionId': connectionId,
            'branchWalletId': branchWalletId,
            'externalTerminalId': externalTerminalId,
            'reviewToken': reviewToken,
            'confirmEnrollment': true,
          });

  /// POST /external-pos/v1/pairing-challenge — قراءة دعوة الربط الحية
  Future<Map<String, dynamic>> pairingChallenge(String terminalId) =>
      api.post('/external-pos/v1/pairing-challenge', data: {'terminalId': terminalId});

  /// POST /external-pos/v1/pair — ربط المحطة بالدعوة
  /// (مسار بلا جلسة: الخادم يرفض أي ترويسة Authorization، لذا يُرسل عبر
  /// Dio خالٍ بلا معترض المصادقة مع نفس العنوان الأساسي للعميل)
  Future<Map<String, dynamic>> pairTerminal(String terminalId, String pairingChallenge) async {
    final res = await _plainExternalDio().post<dynamic>('/external-pos/v1/pair', data: {
      'terminalId': terminalId,
      'pairingChallenge': pairingChallenge,
    });
    return _unwrapPlain(res, 'تعذر ربط المحطة');
  }

  /// POST /external-pos/v1/rotation-review — معاينة تدوير اعتماد المحطة
  Future<Map<String, dynamic>> rotationReview(String terminalId) =>
      api.post('/external-pos/v1/rotation-review', data: {'terminalId': terminalId});

  /// POST /external-pos/v1/rotate — تدوير اعتماد المحطة (idempotent)
  Future<Map<String, dynamic>> rotateTerminal({
    required String terminalId,
    required String reviewToken,
    required String idempotencyKey,
  }) =>
      api.post('/external-pos/v1/rotate',
          idempotencyKey: idempotencyKey,
          data: {'terminalId': terminalId, 'reviewToken': reviewToken, 'confirmRotation': true});

  /// POST /external-pos/v1/revoke-terminal — إبطال محطة (idempotent)
  Future<Map<String, dynamic>> revokeTerminal(String terminalId, String idempotencyKey) =>
      api.post('/external-pos/v1/revoke-terminal',
          idempotencyKey: idempotencyKey, data: {'terminalId': terminalId, 'confirmRevoke': true});

  /// POST /external-pos/v1/revoke-connection — إبطال اتصال وكل محطاته (idempotent)
  Future<Map<String, dynamic>> revokeConnection(String connectionId, String idempotencyKey) =>
      api.post('/external-pos/v1/revoke-connection',
          idempotencyKey: idempotencyKey, data: {'connectionId': connectionId, 'confirmRevoke': true});

  // ============ نقاط البيع الخارجية v1/intents — فواتير المحطات ============
  /// POST /external-pos/v1/intents/grant-review — مراجعة صلاحية محطة مستقلة
  Future<Map<String, dynamic>> grantReview(String terminalId) =>
      api.post('/external-pos/v1/intents/grant-review', data: {'terminalId': terminalId});

  /// POST /external-pos/v1/intents/grant-create — إصدار صلاحية (idempotent)
  Future<Map<String, dynamic>> grantCreate({
    required String terminalId,
    required String reviewToken,
    required String idempotencyKey,
  }) =>
      api.post('/external-pos/v1/intents/grant-create',
          idempotencyKey: idempotencyKey,
          data: {'terminalId': terminalId, 'reviewToken': reviewToken, 'confirmScope': true});

  /// GET /external-pos/v1/intents/grant-status — حالة صلاحية
  Future<Map<String, dynamic>> grantStatus(String grantId) =>
      api.get('/external-pos/v1/intents/grant-status', queryParameters: {'grantId': grantId});

  /// POST /external-pos/v1/intents/grant-revoke — إبطال صلاحية (idempotent)
  Future<Map<String, dynamic>> grantRevoke(String grantId, String idempotencyKey) =>
      api.post('/external-pos/v1/intents/grant-revoke',
          idempotencyKey: idempotencyKey, data: {'grantId': grantId, 'confirmRevoke': true});

  /// GET /external-pos/v1/intents/owner-status — حالة طلب فاتورة
  Future<Map<String, dynamic>> intentOwnerStatus(String intentId) =>
      api.get('/external-pos/v1/intents/owner-status', queryParameters: {'intentId': intentId});

  /// POST /external-pos/v1/intents/owner-revoke — إبطال طلب فاتورة (idempotent)
  Future<Map<String, dynamic>> intentOwnerRevoke(String intentId, String idempotencyKey) =>
      api.post('/external-pos/v1/intents/owner-revoke',
          idempotencyKey: idempotencyKey, data: {'intentId': intentId, 'confirmRevoke': true});

  /// POST /external-pos/v1/intents/customer-preview — معاينة الزبون لفاتورة خارجية
  Future<Map<String, dynamic>> intentCustomerPreview(String reviewCode) =>
      api.post('/external-pos/v1/intents/customer-preview', data: {'reviewCode': reviewCode});

  /// GET /external-pos/v1/intents/terminal-status — حالة طلب من المحطة (اعتماد ExternalPOSIntent)
  Future<Map<String, dynamic>> intentTerminalStatus(String intentId, String intentCredential) async {
    final res = await _plainExternalDio(credential: intentCredential)
        .get<dynamic>('/external-pos/v1/intents/terminal-status', queryParameters: {'intentId': intentId});
    return _unwrapPlain(res, 'تعذر قراءة حالة الطلب من المحطة');
  }

  /// POST /external-pos/v1/intents/prepare — تجهيز فاتورة من المحطة (اعتماد المحطة)
  Future<Map<String, dynamic>> intentPrepare({
    required String intentCredential,
    required String externalInvoiceId,
    required String amount,
    required String currency,
    required String idempotencyKey,
  }) async {
    final res = await _plainExternalDio(credential: intentCredential, idempotencyKey: idempotencyKey).post<dynamic>(
      '/external-pos/v1/intents/prepare',
      data: {'externalInvoiceId': externalInvoiceId, 'amount': amount, 'currency': currency},
    );
    return _unwrapPlain(res, 'تعذر تجهيز الفاتورة من المحطة');
  }

  /// POST /external-pos/v1/intents/terminal-revoke — إبطال طلب من المحطة
  Future<Map<String, dynamic>> intentTerminalRevoke({
    required String intentCredential,
    required String intentId,
    required String idempotencyKey,
  }) async {
    final res = await _plainExternalDio(credential: intentCredential, idempotencyKey: idempotencyKey).post<dynamic>(
      '/external-pos/v1/intents/terminal-revoke',
      data: {'intentId': intentId, 'confirmRevoke': true},
    );
    return _unwrapPlain(res, 'تعذر إبطال الطلب من المحطة');
  }

  // ============ نقاط البيع الخارجية v1/payments — الدفع الداخلي ============
  /// POST /external-pos/v1/payments/payment-review — معاينة دفع داخلي تجريبي
  Future<Map<String, dynamic>> paymentReview({
    required String reviewCode,
    required String customerPocketId,
  }) =>
      api.post('/external-pos/v1/payments/payment-review',
          data: {'reviewCode': reviewCode, 'customerPocketId': customerPocketId});

  /// POST /external-pos/v1/payments/payment-confirm — تنفيذ الدفع (idempotent)
  Future<Map<String, dynamic>> paymentConfirm({
    required String reviewCode,
    required String customerPocketId,
    required String reviewToken,
    required String idempotencyKey,
  }) =>
      api.post('/external-pos/v1/payments/payment-confirm',
          idempotencyKey: idempotencyKey,
          data: {
            'reviewCode': reviewCode,
            'customerPocketId': customerPocketId,
            'reviewToken': reviewToken,
            'confirmPayment': true,
          });

  /// GET /external-pos/v1/payments/customer-status — إيصال دفع للزبين
  Future<Map<String, dynamic>> paymentCustomerStatus(String paymentId) =>
      api.get('/external-pos/v1/payments/customer-status', queryParameters: {'paymentId': paymentId});

  /// GET /external-pos/v1/payments/owner-status — إيصال دفع للمالك
  Future<Map<String, dynamic>> paymentOwnerStatus(String paymentId) =>
      api.get('/external-pos/v1/payments/owner-status', queryParameters: {'paymentId': paymentId});

  /// GET /external-pos/v1/payments/customer-operation-status — إيصال دفع بمفتاح العملية
  Future<Map<String, dynamic>> paymentCustomerOperationStatus(String key) =>
      api.get('/external-pos/v1/payments/customer-operation-status', queryParameters: {'key': key});

  /// POST /external-pos/v1/payments/refund-review — معاينة مرتجع كامل
  Future<Map<String, dynamic>> refundReview(String paymentId) =>
      api.post('/external-pos/v1/payments/refund-review', data: {'paymentId': paymentId});

  /// POST /external-pos/v1/payments/refund-confirm — تنفيذ المرتجع الكامل (idempotent)
  Future<Map<String, dynamic>> refundConfirm({
    required String paymentId,
    required String reviewToken,
    required String idempotencyKey,
  }) =>
      api.post('/external-pos/v1/payments/refund-confirm',
          idempotencyKey: idempotencyKey,
          data: {'paymentId': paymentId, 'reviewToken': reviewToken, 'confirmRefund': true});

  /// GET /external-pos/v1/payments/terminal-status — حالة دفع من المحطة (اعتماد المحطة)
  Future<Map<String, dynamic>> paymentTerminalStatus(String intentId, String intentCredential) async {
    final res = await _plainExternalDio(credential: intentCredential)
        .get<dynamic>('/external-pos/v1/payments/terminal-status', queryParameters: {'intentId': intentId});
    return _unwrapPlain(res, 'تعذر قراءة حالة الدفع من المحطة');
  }
}


/// عميل Dio خالٍ بلا معترض المصادقة — لمسارات اعتماد المحطة الخارجية
/// (الخادم يرفض JWT فيها، ومعترض المصادقة يستبدل أي ترويسة Authorization).
Dio _plainExternalDio({String? credential, String? idempotencyKey, String scheme = externalPosIntentAuthPrefix}) {
  final dio = Dio(BaseOptions(
    baseUrl: ApiClient.instance.baseUrl,
    connectTimeout: const Duration(seconds: 10),
    receiveTimeout: const Duration(seconds: 20),
    sendTimeout: const Duration(seconds: 20),
    responseType: ResponseType.json,
  ));
  dio.interceptors.add(InterceptorsWrapper(
    onRequest: (options, handler) {
      options.headers['Accept'] = 'application/json';
      if (options.data != null) options.headers['Content-Type'] = 'application/json';
      if (credential != null && credential.trim().isNotEmpty) {
        options.headers['Authorization'] = '$scheme $credential';
      }
      if (idempotencyKey != null && idempotencyKey.isNotEmpty && options.method.toUpperCase() != 'GET') {
        options.headers['X-Idempotency-Key'] = idempotencyKey;
      }
      handler.next(options);
    },
  ));
  return dio;
}

/// فك استجابة مسارات الاعتماد الخالصة: {ok:true,...} أو خطأ عربي
Map<String, dynamic> _unwrapPlain(Response<dynamic> res, String fallbackError) {
  final body = res.data;
  if (body is! Map) throw ApiException('استجابة غير متوقعة من مسار المحطة الخارجية', statusCode: res.statusCode);
  if (body['ok'] == false) {
    throw ApiException(body['error']?.toString() ?? body['message']?.toString() ?? fallbackError, statusCode: res.statusCode);
  }
  return Map<String, dynamic>.from(body);
}

/// العمليات المتاحة لدورة النقد المودع (deposited-cash-*)
const List<String> depositedCashActions = [
  'deposited-cash-request',
  'deposited-cash-approve',
  'deposited-cash-decline',
  'deposited-cash-cancel',
  'deposited-cash-report',
  'deposited-cash-restock',
];

/// عمليات المرتجع المختلط المتتبع (tracked-mixed-*)
const List<String> trackedMixedActions = ['prepare', 'report', 'confirm', 'refuse'];
