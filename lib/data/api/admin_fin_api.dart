// ============================================================
// A2Z HORIZON — طبقة API العمليات المالية للإدارة
// بنوك وخزينة + مطابقة + تسويات + حجوزات + مرتجعات النقد المودع
// + ضمانات escrow + موافقات التحصيل consent.
//
// المصدر: /api/admin/[action] + /api/bank/[action] +
//         /api/escrow/[action] + /api/consent/[action]
// كل عمليات المال POST ترسل مفتاح Idempotency (X-Idempotency-Key).
// العمليات ثنائية الطور (مراجعة ← تأكيد) تُعيد استخدام مفتاح المعاينة
// الذي أصدره الخادم لأن التوكن موثّق بذلك المفتاح تحديداً.
// ============================================================
import 'dart:convert';

import '../../core/network/api_client.dart';

// ---------- أدوات قراءة ردود الخادم (نمط server_market_view) ----------

/// قائمة صفوف خرائط من قيمة الخادم (بلا استثناء — فراغ عند غير القوائم).
List<Map<String, dynamic>> serverRows(dynamic value) => value is List
    ? value.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList()
    : <Map<String, dynamic>>[];

/// قائمة صفوف من مفتاح داخل جسم الرد.
List<Map<String, dynamic>> serverRowsOf(Map<String, dynamic> body, String key) =>
    serverRows(body[key]);

/// نص حقل من صف الخادم (فراغ عند الغياب — لا null).
String serverText(Map<String, dynamic> row, String key) =>
    row[key]?.toString() ?? '';

/// مبلغ خادم: يزيل الأصفاف الزائدة بعد الفاصلة للعرض النظيف.
String serverMoney(dynamic value) {
  final text = value?.toString() ?? '—';
  return text.contains('.')
      ? text.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '')
      : text;
}

/// خريطة داخلية من قيمة الخادم (فراغ عند غير الخرائط).
Map<String, dynamic> serverMap(dynamic value) =>
    value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};

/// يحل نص JSON مخزّن كعمود (itemsJson / breakdownJson / statusHistory…).
dynamic serverJson(dynamic value) {
  if (value is String && value.trim().isNotEmpty) {
    try {
      return jsonDecode(value);
    } catch (_) {
      return null;
    }
  }
  return value;
}

/// رقم من قيمة الخادم (متسامح مع النصوص الرقمية) — null عند الفشل.
int? serverInt(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '');
}

/// منطقي من قيمة الخادم — false عند الغياب.
bool serverBool(dynamic value) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  final t = value?.toString().toLowerCase();
  return t == 'true' || t == '1' || t == 'yes';
}

class AdminFinApi {
  AdminFinApi._();

  static final AdminFinApi instance = AdminFinApi._();

  final ApiClient api = ApiClient.instance;

  // ===================== المسارات (admin) =====================
  static const String pBanks = '/admin/banks';
  static const String pBankingOverview = '/admin/banking-overview';
  static const String pTrustOverview = '/admin/trust-overview';
  static const String pBankAccountStatement = '/admin/bank-account-statement';
  static const String pBankEvent = '/admin/bank-event';
  static const String pReconcile = '/admin/reconcile';
  static const String pReconcileBank = '/admin/reconcile-bank';
  static const String pReconciliationRuns = '/admin/reconciliation-runs';
  static const String pReconciliationRun = '/admin/reconciliation-run';
  static const String pReconciliationReview = '/admin/reconciliation-review';
  static const String pHoldReconciliation = '/admin/hold-reconciliation';
  static const String pProviderReconcile = '/admin/provider-reconcile';
  static const String pSettlementBatches = '/admin/settlement-batches';
  static const String pSettlementBuild = '/admin/settlement-build';
  static const String pSettlementSubmit = '/admin/settlement-submit';
  static const String pSettlementAcknowledge = '/admin/settlement-acknowledge';
  static const String pSettlementSettle = '/admin/settlement-settle';
  static const String pSettleProvider = '/admin/settle-provider';
  static const String pReservations = '/admin/reservations';
  static const String pReservationRelease = '/admin/reservation-release';
  static const String pDepositedCashClaims = '/admin/deposited-cash-return-claims';

  // ===================== المسارات (bank module) =====================
  static const String pBankAccountsBalance = '/bank/accounts-balance';
  static const String pBankPayments = '/bank/payments';
  static const String pBankPaymentsStatus = '/bank/payments-status';
  static const String pBankStatements = '/bank/statements';
  static const String pBankWebhooks = '/bank/webhooks';

  // ===================== المسارات (escrow) =====================
  static const String pEscrowList = '/escrow/list';
  static const String pEscrowDetail = '/escrow/detail';
  static const String pEscrowReview = '/escrow/review';
  static const String pEscrowPrepare = '/escrow/prepare';
  static const String pEscrowReleaseReview = '/escrow/release-review';
  static const String pEscrowRelease = '/escrow/release';
  static const String pEscrowCancel = '/escrow/cancel';
  static const String pEscrowOperationStatus = '/escrow/operation-status';

  // ===================== المسارات (consent) =====================
  static const String pConsentPending = '/consent/pending';
  static const String pConsentCollectionReview = '/consent/collection-review';
  static const String pConsentResolveCollection = '/consent/resolve-collection-v1';
  static const String pConsentCollectionStatus = '/consent/collection-status';
  static const String pConsentResolveRefund = '/consent/resolve-refund';

  // ===================== مسارات مساندة (جيوب/بحث مستلم) =====================
  static const String pWalletPockets = '/wallet/pockets';
  static const String pLookup = '/auth/lookup';

  String _freshKey() => ApiClient.generateIdempotencyKey();

  // ============================================================
  // 1) المصرفية والخزينة — طبقة البنوك (admin route)
  // ============================================================

  /// سجل الدول والكيانات والبنوك والحسابات (المواصفة 5.1).
  Future<Map<String, dynamic>> banks() => api.get(pBanks);

  /// المحافظ الرقابية الست (توجيه العميل بشاشات الإدارة).
  Future<Map<String, dynamic>> bankingOverview() => api.get(pBankingOverview);

  /// الأمانة والتغطية بالعامية (الموجة 9) — التغطية + التغذية + المحروق + ختم الشهادة.
  Future<Map<String, dynamic>> trustOverview() => api.get(pTrustOverview);

  /// تحديث رصيد كشف البنك — مدخل المطابقة اليدوي.
  /// requireFields: bankAccountId, balance.
  Future<Map<String, dynamic>> bankAccountStatement({
    required String bankAccountId,
    required String balance,
  }) =>
      api.post(pBankAccountStatement,
          data: {'bankAccountId': bankAccountId, 'balance': balance},
          idempotencyKey: _freshKey());

  /// محاكاة إشعار بنكي وارد (webhook) — لاختبار idempotency والمطابقة.
  /// requireFields: bankAccountId, direction, amount.
  /// اختيارية: bankReference, valueDate, narrative.
  Future<Map<String, dynamic>> bankEvent({
    required String bankAccountId,
    required String direction,
    required String amount,
    String? bankReference,
    String? valueDate,
    String? narrative,
  }) =>
      api.post(pBankEvent, data: {
        'bankAccountId': bankAccountId,
        'direction': direction,
        'amount': amount,
        if (bankReference != null && bankReference.isNotEmpty)
          'bankReference': bankReference,
        if (valueDate != null && valueDate.isNotEmpty) 'valueDate': valueDate,
        if (narrative != null && narrative.isNotEmpty) 'narrative': narrative,
      }, idempotencyKey: _freshKey());

  // ============================================================
  // 2) وحدة التكامل المصرفي (bank route — المواصفة قسم 9)
  // ============================================================

  /// 9.1 الاستعلام عن رصيد حساب: GET /bank/accounts-balance?bankAccountId=
  Future<Map<String, dynamic>> bankAccountsBalance({required String bankAccountId}) =>
      api.get(pBankAccountsBalance, queryParameters: {'id': bankAccountId});

  /// 9.3 الاستعلام عن حالة تعليمة دفع: GET /bank/payments-status?ref=
  Future<Map<String, dynamic>> bankPaymentsStatus({required String ref}) =>
      api.get(pBankPaymentsStatus, queryParameters: {'ref': ref});

  /// 9.5 كشف حساب الحركات: GET /bank/statements?accountId=&from=&to=
  Future<Map<String, dynamic>> bankStatements({
    required String accountId,
    String? from,
    String? to,
  }) =>
      api.get(pBankStatements, queryParameters: {
        'accountId': accountId,
        if (from != null && from.isNotEmpty) 'from': from,
        if (to != null && to.isNotEmpty) 'to': to,
      });

  /// 9.2 تعليمة دفع للبنك (Sandbox) — أدمن فقط.
  /// requireFields: bankAccountId, direction, amount, purpose.
  /// اختيارية: beneficiaryReference.
  Future<Map<String, dynamic>> bankPaymentInstruction({
    required String bankAccountId,
    required String direction,
    required String amount,
    required String purpose,
    String? beneficiaryReference,
  }) =>
      api.post(pBankPayments, data: {
        'bankAccountId': bankAccountId,
        'direction': direction,
        'amount': amount,
        'purpose': purpose,
        if (beneficiaryReference != null && beneficiaryReference.isNotEmpty)
          'beneficiaryReference': beneficiaryReference,
      }, idempotencyKey: _freshKey());

  /// 9.4 استقبال إشعار بنكي موقّع HMAC — نقطة عامة (البنك لا يملك جلسة أدمن).
  /// requireFields: bankAccountId, bankReference, direction, amount, valueDate,
  /// signature. اختيارية: narrative.
  Future<Map<String, dynamic>> bankWebhook({
    required String bankAccountId,
    required String bankReference,
    required String direction,
    required String amount,
    required String valueDate,
    required String signature,
    String? narrative,
  }) =>
      api.post(pBankWebhooks, data: {
        'bankAccountId': bankAccountId,
        'bankReference': bankReference,
        'direction': direction,
        'amount': amount,
        'valueDate': valueDate,
        'signature': signature,
        if (narrative != null && narrative.isNotEmpty) 'narrative': narrative,
      }, idempotencyKey: _freshKey());

  // ============================================================
  // 3) المطابقة (admin route)
  // ============================================================

  /// تشغيل التسوية اليومية السبعة — يسجل النتيجة ويوقف النظام عند أي فشل.
  Future<Map<String, dynamic>> reconcile() =>
      api.post(pReconcile, data: const <String, dynamic>{}, idempotencyKey: _freshKey());

  /// مطابقة بنك حقيقي (تحديث الرصيد الفعلي بعد كشف بنكي).
  /// requireFields: bankId (TrustBank), actualBalance.
  Future<Map<String, dynamic>> reconcileBank({
    required String bankId,
    required String actualBalance,
  }) =>
      api.post(pReconcileBank, data: {
        'bankId': bankId,
        'actualBalance': actualBalance,
      }, idempotencyKey: _freshKey());

  /// تشغيلات المطابقة البنكية مع بنود الفروق (المواصفة 11.3).
  Future<Map<String, dynamic>> reconciliationRuns() => api.get(pReconciliationRuns);

  /// تشغيل مطابقة بنكية لحساب وفترة.
  /// requireFields: bankAccountId. اختيارية: periodStart, periodEnd (YYYY-MM-DD).
  Future<Map<String, dynamic>> reconciliationRun({
    required String bankAccountId,
    String? periodStart,
    String? periodEnd,
  }) =>
      api.post(pReconciliationRun, data: {
        'bankAccountId': bankAccountId,
        if (periodStart != null && periodStart.isNotEmpty) 'periodStart': periodStart,
        if (periodEnd != null && periodEnd.isNotEmpty) 'periodEnd': periodEnd,
      }, idempotencyKey: _freshKey());

  /// مراجعة وإغلاق فرق مطابقة — بشرط المبرر الموثق (5 أحرف على الأقل).
  /// requireFields: runId, note.
  Future<Map<String, dynamic>> reconciliationReview({
    required String runId,
    required String note,
  }) =>
      api.post(pReconciliationReview, data: {
        'runId': runId,
        'note': note,
      }, idempotencyKey: _freshKey());

  /// تقرير مطابقة الأرصدة المحجوزة (hold) — قراءة فقط.
  Future<Map<String, dynamic>> holdReconciliation() => api.get(pHoldReconciliation);

  /// تسوية مزود الدفع التجريبي — مطابقة النوايا مع القيود.
  Future<Map<String, dynamic>> providerReconcile() => api.get(pProviderReconcile);

  // ============================================================
  // 4) التسويات (admin route)
  // ============================================================

  /// دفعات التسوية مع الربط التفصيلي لكل تاجر (المواصفة 11.1).
  Future<Map<String, dynamic>> settlementBatches() => api.get(pSettlementBatches);

  /// بناء دفعة تسوية تجار.
  /// requireFields: countryCode, currency. اختيارية: bankFeeBps, walletIds.
  Future<Map<String, dynamic>> settlementBuild({
    required String countryCode,
    required String currency,
    int? bankFeeBps,
    List<String>? walletIds,
  }) =>
      api.post(pSettlementBuild, data: {
        'countryCode': countryCode,
        'currency': currency,
        if (bankFeeBps != null) 'bankFeeBps': bankFeeBps,
        if (walletIds != null && walletIds.isNotEmpty) 'walletIds': walletIds,
      }, idempotencyKey: _freshKey());

  /// تقديم الدفعة للبنك (PENDING → SUBMITTED). requireFields: batchId.
  Future<Map<String, dynamic>> settlementSubmit({required String batchId}) =>
      api.post(pSettlementSubmit, data: {'batchId': batchId}, idempotencyKey: _freshKey());

  /// إقرار البنك بالاستلام (SUBMITTED → ACKNOWLEDGED).
  /// requireFields: batchId, bankReference.
  Future<Map<String, dynamic>> settlementAcknowledge({
    required String batchId,
    required String bankReference,
  }) =>
      api.post(pSettlementAcknowledge, data: {
        'batchId': batchId,
        'bankReference': bankReference,
      }, idempotencyKey: _freshKey());

  /// تنفيذ التسوية النهائية عبر المحرك (ACKNOWLEDGED → SETTLED).
  /// requireFields: batchId.
  Future<Map<String, dynamic>> settlementSettle({required String batchId}) =>
      api.post(pSettlementSettle, data: {'batchId': batchId}, idempotencyKey: _freshKey());

  /// تسديد مزود (من أمانة 2104 إلى البنك).
  /// requireFields: amount, currency, providerName, providerCountry, billId.
  Future<Map<String, dynamic>> settleProvider({
    required String amount,
    required String currency,
    required String providerName,
    required String providerCountry,
    required String billId,
  }) =>
      api.post(pSettleProvider, data: {
        'amount': amount,
        'currency': currency,
        'providerName': providerName,
        'providerCountry': providerCountry,
        'billId': billId,
      }, idempotencyKey: _freshKey());

  // ============================================================
  // 5) الحجوزات (admin route — fund_reservations)
  // ============================================================

  /// الحجوزات النشطة والمنتهية (المواصفة 5.1).
  Future<Map<String, dynamic>> reservations() => api.get(pReservations);

  /// تحرير حجز يدوي (إدارة) — بشرط المبرر.
  /// requireFields: paymentId, reason.
  Future<Map<String, dynamic>> reservationRelease({
    required String paymentId,
    required String reason,
  }) =>
      api.post(pReservationRelease, data: {
        'paymentId': paymentId,
        'reason': reason,
      }, idempotencyKey: _freshKey());

  // ============================================================
  // 6) مرتجعات النقد المودع (admin route — قراءة فقط)
  // ============================================================

  /// تقرير إدارة لمطالبات مرتجع النقد المودع (POS) — تقرير قراءة فقط.
  /// معلم استعلام اختياري: cursor (ترقيم صفحات لكل 50).
  Future<Map<String, dynamic>> depositedCashReturnClaims({String? cursor}) =>
      api.get(pDepositedCashClaims,
          queryParameters:
              cursor != null && cursor.isNotEmpty ? {'cursor': cursor} : null);

  // ============================================================
  // 7) الضمانات المالية (escrow route)
  // ============================================================

  /// ضماناتي (أنا مالك أو مستلم) — قائمة.
  Future<Map<String, dynamic>> escrowList() => api.get(pEscrowList);

  /// تفصيل ضمان: GET /escrow/detail?escrowId=
  Future<Map<String, dynamic>> escrowDetail({required String escrowId}) =>
      api.get(pEscrowDetail, queryParameters: {'escrowId': escrowId});

  /// معاينة ضمان (الطور الأول): fromPocketId, toPocketId, recipientPhone,
  /// currency, amount, note, title, durationDays (1..30).
  /// الرد يحمل idempotencyKey + reviewToken + receiverUserId + countryCode.
  Future<Map<String, dynamic>> escrowReview({
    required String fromPocketId,
    required String toPocketId,
    required String recipientPhone,
    required String currency,
    required String amount,
    required String note,
    required String title,
    required int durationDays,
  }) =>
      api.post(pEscrowReview, data: {
        'fromPocketId': fromPocketId,
        'toPocketId': toPocketId,
        'recipientPhone': recipientPhone,
        'currency': currency,
        'amount': amount,
        'note': note,
        'title': title,
        'durationDays': durationDays,
      });

  /// تنفيذ الحجز (الطور الثاني) — نفس حقول المعاينة +
  /// expectedReceiverUserId + expectedCountryCode + reviewToken + confirmPreparation:true.
  /// مفتاح Idempotency = مفتاح المعاينة الذي أعاده الخادم.
  Future<Map<String, dynamic>> escrowPrepare({
    required String fromPocketId,
    required String toPocketId,
    required String recipientPhone,
    required String currency,
    required String amount,
    required String note,
    required String title,
    required int durationDays,
    required String expectedReceiverUserId,
    required String expectedCountryCode,
    required String reviewToken,
    required String idempotencyKey,
  }) =>
      api.post(pEscrowPrepare, data: {
        'fromPocketId': fromPocketId,
        'toPocketId': toPocketId,
        'recipientPhone': recipientPhone,
        'currency': currency,
        'amount': amount,
        'note': note,
        'title': title,
        'durationDays': durationDays,
        'expectedReceiverUserId': expectedReceiverUserId,
        'expectedCountryCode': expectedCountryCode,
        'reviewToken': reviewToken,
        'confirmPreparation': true,
      }, idempotencyKey: idempotencyKey);

  /// معاينة تحرير ضمان محتجز (الطور الأول). requireFields: escrowId.
  /// الرد يحمل current + releaseAmount + idempotencyKey + reviewToken.
  Future<Map<String, dynamic>> escrowReleaseReview({required String escrowId}) =>
      api.post(pEscrowReleaseReview, data: {'escrowId': escrowId});

  /// تحرير الضمان (الطور الثاني): escrowId + reviewToken + confirmRelease:true.
  /// مفتاح Idempotency = مفتاح معاينة التحرير.
  Future<Map<String, dynamic>> escrowRelease({
    required String escrowId,
    required String reviewToken,
    required String idempotencyKey,
  }) =>
      api.post(pEscrowRelease, data: {
        'escrowId': escrowId,
        'reviewToken': reviewToken,
        'confirmRelease': true,
      }, idempotencyKey: idempotencyKey);

  /// إلغاء ضمان محتجز (المالك). requireFields: escrowId.
  Future<Map<String, dynamic>> escrowCancel({required String escrowId}) =>
      api.post(pEscrowCancel, data: {'escrowId': escrowId}, idempotencyKey: _freshKey());

  /// حالة عملية ضمان مؤرشفة: GET /escrow/operation-status?key=
  Future<Map<String, dynamic>> escrowOperationStatus({required String key}) =>
      api.get(pEscrowOperationStatus, queryParameters: {'key': key});

  // ============================================================
  // 8) موافقات التحصيل (consent route)
  // ============================================================

  /// موافقاتي المعلقة (استرداد/تحصيل).
  Future<Map<String, dynamic>> consentPending() => api.get(pConsentPending);

  /// معاينة تحصيل تاجر بموافقة العميل (الطور الأول):
  /// requireFields: consentId, customerPocketId.
  /// الرد يحمل idempotencyKey + quoteToken + كل أدلة الحدود والملكية.
  Future<Map<String, dynamic>> consentCollectionReview({
    required String consentId,
    required String customerPocketId,
  }) =>
      api.post(pConsentCollectionReview, data: {
        'consentId': consentId,
        'customerPocketId': customerPocketId,
      });

  /// تنفيذ التحصيل (الطور الثاني):
  /// consentId + customerPocketId + quoteToken + confirm:true.
  /// مفتاح Idempotency = مفتاح المعاينة الذي أعاده الخادم.
  Future<Map<String, dynamic>> consentResolveCollection({
    required String consentId,
    required String customerPocketId,
    required String quoteToken,
    required String idempotencyKey,
  }) =>
      api.post(pConsentResolveCollection, data: {
        'consentId': consentId,
        'customerPocketId': customerPocketId,
        'quoteToken': quoteToken,
        'confirm': true,
      }, idempotencyKey: idempotencyKey);

  /// حالة عملية تحصيل مؤرشفة: GET /consent/collection-status?key=
  Future<Map<String, dynamic>> consentCollectionStatus({required String key}) =>
      api.get(pConsentCollectionStatus, queryParameters: {'key': key});

  /// رفض طلب تحصيل معلق (الرفض فقط — الموافقة عبر معاينة التحصيل المعتمدة).
  /// requireFields: consentId, approve:false.
  Future<Map<String, dynamic>> consentRejectRefund({required String consentId}) =>
      api.post(pConsentResolveRefund,
          data: {'consentId': consentId, 'approve': false});

  // ============================================================
  // 9) مساندة: جيوب الجلسة + بحث مستلم بالهاتف
  // ============================================================

  /// جيوب محفظة الجلسة الشخصية (لأجل اختيار جيب المصدر في الضمان/التحصيل).
  Future<Map<String, dynamic>> walletPockets() => api.get(pWalletPockets);

  /// بحث مستلم بالهاتف — يعيد الاسم وجيوب الاستلام بمعرفاتها (سرية مصرفية).
  Future<Map<String, dynamic>> lookupByPhone({required String phone}) =>
      api.post(pLookup, data: {'phone': phone});
}
