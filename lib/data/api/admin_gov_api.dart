// ============================================================
// A2Z HORIZON — طبقة API حوكمة الإدارة (Admin Governance)
// كل مسارات لوحة الإدارة الرقابية + المراجعات ثنائية الطور
// (المصدر: src/app/api/admin/[action]/route.ts + yer-regional-fx/[action])
// قراءة مباشرة عبر ApiClient.instance — لا محاكاة ولا بيانات وهمية.
// ============================================================
import 'dart:convert';
import 'package:crypto/crypto.dart';
import '../../core/network/api_client.dart';

/// مسارات إدارة الحوكمة — كما هي حرفياً على الخادم
class AdminGovPaths {
  // ---------- لوحات القراءة ----------
  static const String overview = '/admin/overview';
  static const String dashboardTrialBalance = '/admin/dashboard-trial-balance';
  static const String dashboardTrust = '/admin/dashboard-trust';
  static const String dashboardClearing = '/admin/dashboard-clearing';
  static const String dashboardMatching = '/admin/dashboard-matching';
  static const String dashboardMerchants = '/admin/dashboard-merchants';
  static const String dashboardMetals = '/admin/dashboard-metals';
  static const String dashboardFamily = '/admin/dashboard-family';

  // ---------- المستخدمون والحسابات ----------
  static const String users = '/admin/users';
  static const String userDetail = '/admin/user-detail';
  static const String orders = '/admin/orders';
  static const String payments = '/admin/payments';
  static const String audit = '/admin/audit';
  static const String recentEntries = '/admin/recent-entries';

  // ---------- إغلاق الحسابات ----------
  static const String closureRequests = '/admin/account-closure-requests';
  static const String closureDetail = '/admin/account-closure-detail';

  // ---------- العقوبات ----------
  static const String sanctions = '/admin/sanctions';
  static const String addSanction = '/admin/add-sanction';
  static const String removeSanction = '/admin/remove-sanction';

  // ---------- العمليات ----------
  static const String smsOutbox = '/admin/sms-outbox';
  static const String idempotencyStats = '/admin/idempotency-stats';
  static const String expireSweep = '/admin/expire-sweep';
  static const String rates = '/admin/rates';
  static const String setRate = '/admin/set-rate';
  static const String setMetalPrice = '/admin/set-metal-price';
  static const String fxQuotes = '/admin/fx-quotes';
  static const String fxQuoteCreate = '/admin/fx-quote-create';

  // ---------- التوقفات ----------
  static const String halts = '/admin/halts';
  static const String haltReview = '/admin/halt-review';
  static const String resolveHalt = '/admin/resolve-halt';

  // ---------- الحجوزات ----------
  static const String reservations = '/admin/reservations';
  static const String reservationRelease = '/admin/reservation-release';

  // ---------- مراجع الريال الإقليمية (YER-N / YER-S) ----------
  static const String yerFxBASE = '/admin/yer-regional-fx';
  static const String yerFxList = '$yerFxBASE/list';
  static const String yerFxStatus = '$yerFxBASE/status';
  static const String yerFxPropose = '$yerFxBASE/propose-v1';
  static const String yerFxApprove = '$yerFxBASE/approve-v1';
  static const String yerFxRevoke = '$yerFxBASE/revoke-v1';
  static const String yerFxVoid = '$yerFxBASE/void-v1';

  // ---------- مراجعات جاهزية المزودين ----------
  static const String wifiReadiness = '/admin/wifi-readiness';
  static const String wifiReadinessReviewDetail = '/admin/wifi-readiness-review-detail';
  static const String wifiReadinessReview = '/admin/wifi-readiness-review';
  static const String wifiReadinessOpStatus = '/admin/wifi-readiness-operation-status';
  static const String wifiFulfillment = '/admin/wifi-fulfillment';
  static const String wifiFulfillmentOpStatus = '/admin/wifi-fulfillment-operation-status';
  static const String wifiFulfillmentVerify = '/admin/wifi-fulfillment-verify';
  static const String wifiCheckoutReadiness = '/admin/wifi-checkout-readiness';
  static const String wifiSaleAuthority = '/admin/wifi-imported-sale-authority';
  static const String wifiSaleAuthorityApprove = '/admin/wifi-imported-sale-authority-approve';
  static const String deliveryReadiness = '/admin/delivery-readiness';
  static const String deliveryReadinessReview = '/admin/delivery-readiness-review';
  static const String deliveryReadinessOpStatus = '/admin/delivery-readiness-operation-status';

  // ---------- قوائم مساندة (للاختيارات في شاشات المراجعة) ----------
  static const String registryList = '/admin/registry-list';
  static const String deliveryOffices = '/admin/delivery-offices';
}

// ============================================================
// أدوات قراءة استجابات الخادم (نفس دلالات server_market_view.dart)
// ============================================================

/// قائمة خرائط آمنة من حقل خادم (null/ليست قائمة → فارغة)
List<Map<String, dynamic>> serverRows(dynamic value) => value is List
    ? value.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList()
    : <Map<String, dynamic>>[];

/// خريطة آمنة من حقل خادم (null/ليست خريطة → null)
Map<String, dynamic>? serverMap(dynamic value) =>
    value is Map ? Map<String, dynamic>.from(value) : null;

/// نص آمن من حقل خادم
String serverText(Map<String, dynamic> row, String key) => row[key]?.toString() ?? '';

/// نص آمن من قيمة خام
String serverTextOf(dynamic value) => value?.toString() ?? '';

/// مبلغ نصي من الخادم بلا أصفار زائدة (12.5000 → 12.5)
String serverMoney(dynamic value) {
  final text = value?.toString() ?? '—';
  return text.contains('.')
      ? text.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '')
      : text;
}

/// رقم صحيح آمن (int/double/String)
int serverInt(dynamic value, [int fallback = 0]) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse('${value ?? ''}') ?? fallback;
}

/// قيمة منطقية آمنة (bool/1/0/'true')
bool serverBool(dynamic value, [bool fallback = false]) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  if (value is String) return value == 'true' || value == '1';
  return fallback;
}

/// توقيت ISO الخادم بصيغة مقروءة (UTC ثابت — لا تحويل زمني)
String serverDate(dynamic value) {
  final raw = value?.toString() ?? '';
  final dt = DateTime.tryParse(raw);
  if (dt == null) return raw;
  String two(int n) => n.toString().padLeft(2, '0');
  return '${dt.year}-${two(dt.month)}-${two(dt.day)} ${two(dt.hour)}:${two(dt.minute)}';
}

/// القيمة null فعلاً في الخريطة (تمييز null عن '' في حقول مثل note)
bool serverIsNull(Map<String, dynamic> row, String key) => row[key] == null;

// ============================================================
// تجزئة الهدف (intentHash) — مطابقة بايت-ببايت لـ canonical JSON
// في src/lib/checkout-quote.ts على الخادم (مطلوبة لـ void-v1)
// ============================================================
String govCanonical(Object? value) {
  if (value is List) return '[${value.map(govCanonical).join(',')}]';
  if (value is Map<String, dynamic>) {
    final keys = value.keys.toList()..sort();
    return '{${keys.map((k) => '${jsonEncode(k)}:${govCanonical(value[k])}').join(',')}}';
  }
  return jsonEncode(value);
}

/// sha256 سداسي لصورة JSON القياسية — نفس intentHash الخادم
String govIntentHash(Object? value) =>
    sha256.convert(utf8.encode(govCanonical(value))).toString();

/// مفتاح عملية بادئة «yerfx-» (يقبلها void-v1 مع مفاتيح UUID v4)
String govYerFxOperationKey() {
  final uuid = ApiClient.generateIdempotencyKey();
  return uuid.startsWith('yerfx-') ? uuid : 'yerfx-$uuid';
}

// ============================================================
// غلاف الاستجابة لعملية ثنائية الطور (مراجعة → حالة)
// ============================================================
class GovOperation {
  GovOperation({
    required this.key,
    required this.action,
    required this.body,
    required this.statusPath,
    required this.label,
    this.requestHash,
  });

  /// مفتاح idempotency الذي أُرسل مع POST
  final String key;

  /// اسم الإجراء كما في المسار (للعرض)
  final String action;

  /// الجسد الأصلي (للإلغاء void-v1)
  final Map<String, dynamic> body;

  /// مسار حالة العملية المقترن (GET ?key=)
  final String statusPath;

  /// وصف عربي للعملية
  final String label;

  /// بصمة الطلب المحسوبة محلياً
  final String? requestHash;

  GovOperation withHash() => GovOperation(
        key: key,
        action: action,
        body: body,
        statusPath: statusPath,
        label: label,
        requestHash: govIntentHash(body),
      );
}

// ============================================================
// عميل حوكمة الإدارة — كل الأفعال المخصصة لهذه الوحدة
// ============================================================
class AdminGovApi {
  AdminGovApi._();
  static final AdminGovApi instance = AdminGovApi._();

  final ApiClient _api = ApiClient.instance;

  // ---------- لوحات القراءة ----------
  Future<Map<String, dynamic>> overview() => _api.get(AdminGovPaths.overview);
  Future<Map<String, dynamic>> dashboardTrialBalance() => _api.get(AdminGovPaths.dashboardTrialBalance);
  Future<Map<String, dynamic>> dashboardTrust() => _api.get(AdminGovPaths.dashboardTrust);
  Future<Map<String, dynamic>> dashboardClearing() => _api.get(AdminGovPaths.dashboardClearing);
  Future<Map<String, dynamic>> dashboardMatching() => _api.get(AdminGovPaths.dashboardMatching);
  Future<Map<String, dynamic>> dashboardMerchants() => _api.get(AdminGovPaths.dashboardMerchants);
  Future<Map<String, dynamic>> dashboardMetals() => _api.get(AdminGovPaths.dashboardMetals);
  Future<Map<String, dynamic>> dashboardFamily() => _api.get(AdminGovPaths.dashboardFamily);

  // ---------- المستخدمون والحسابات ----------
  Future<Map<String, dynamic>> users() => _api.get(AdminGovPaths.users);

  Future<Map<String, dynamic>> userDetail(String id) =>
      _api.get(AdminGovPaths.userDetail, queryParameters: {'id': id});

  Future<Map<String, dynamic>> orders({String? status, int take = 60}) =>
      _api.get(AdminGovPaths.orders, queryParameters: {
        if (status != null && status != 'ALL') 'status': status,
        'take': take,
      });

  Future<Map<String, dynamic>> payments() => _api.get(AdminGovPaths.payments);

  Future<Map<String, dynamic>> audit() => _api.get(AdminGovPaths.audit);

  Future<Map<String, dynamic>> recentEntries() => _api.get(AdminGovPaths.recentEntries);

  // ---------- إغلاق الحسابات ----------
  Future<Map<String, dynamic>> closureRequests({String? cursor}) => _api.get(
        AdminGovPaths.closureRequests,
        queryParameters: {if (cursor != null && cursor.isNotEmpty) 'cursor': cursor},
      );

  Future<Map<String, dynamic>> closureDetail(String requestId) =>
      _api.get(AdminGovPaths.closureDetail, queryParameters: {'requestId': requestId});

  // ---------- العقوبات ----------
  Future<Map<String, dynamic>> sanctions() => _api.get(AdminGovPaths.sanctions);

  Future<Map<String, dynamic>> addSanction({
    required String fullName,
    String? country,
    String? reason,
  }) =>
      _api.post(AdminGovPaths.addSanction, data: {
        'fullName': fullName,
        if (country != null && country.isNotEmpty) 'country': country,
        if (reason != null && reason.isNotEmpty) 'reason': reason,
      });

  Future<Map<String, dynamic>> removeSanction(String id) =>
      _api.post(AdminGovPaths.removeSanction, data: {'id': id});

  // ---------- العمليات ----------
  Future<Map<String, dynamic>> smsOutbox() => _api.get(AdminGovPaths.smsOutbox);

  Future<Map<String, dynamic>> idempotencyStats() => _api.get(AdminGovPaths.idempotencyStats);

  Future<Map<String, dynamic>> expireSweep() =>
      _api.post(AdminGovPaths.expireSweep, idempotencyKey: ApiClient.generateIdempotencyKey());

  Future<Map<String, dynamic>> rates() => _api.get(AdminGovPaths.rates);

  /// تحديث سعر صرف (الاتجاهان معاً) — from/to/rate نص عشري ≤8 منازل
  Future<Map<String, dynamic>> setRate({
    required String from,
    required String to,
    required String rate,
  }) =>
      _api.post(AdminGovPaths.setRate,
          data: {'from': from, 'to': to, 'rate': rate},
          idempotencyKey: ApiClient.generateIdempotencyKey());

  /// تحديث سعر معدن — metalType: GOLD|SILVER
  Future<Map<String, dynamic>> setMetalPrice({
    required String metalType,
    required String currency,
    required String price,
  }) =>
      _api.post(AdminGovPaths.setMetalPrice,
          data: {'metalType': metalType, 'currency': currency, 'price': price},
          idempotencyKey: ApiClient.generateIdempotencyKey());

  Future<Map<String, dynamic>> fxQuotes() => _api.get(AdminGovPaths.fxQuotes);

  /// إنشاء عرض صرف معتمد — صلاحية 1..60 دقيقة
  Future<Map<String, dynamic>> fxQuoteCreate({
    required String fromCurrency,
    required String toCurrency,
    required String rate,
    int validMinutes = 15,
  }) =>
      _api.post(AdminGovPaths.fxQuoteCreate,
          data: {
            'fromCurrency': fromCurrency,
            'toCurrency': toCurrency,
            'rate': rate,
            'validMinutes': validMinutes,
          },
          idempotencyKey: ApiClient.generateIdempotencyKey());

  // ---------- التوقفات ----------
  Future<Map<String, dynamic>> halts() => _api.get(AdminGovPaths.halts);

  Future<Map<String, dynamic>> haltReview(String haltId) =>
      _api.get(AdminGovPaths.haltReview, queryParameters: {'haltId': haltId});

  /// محاولة معالجة توقف — الخادم يرفض التحرير دون إثبات مستقل (409 مقصود)
  Future<Map<String, dynamic>> resolveHalt({
    required String haltId,
    required String reason,
  }) =>
      _api.post(AdminGovPaths.resolveHalt,
          data: {'haltId': haltId, 'reason': reason},
          idempotencyKey: ApiClient.generateIdempotencyKey());

  // ---------- الحجوزات ----------
  Future<Map<String, dynamic>> reservations() => _api.get(AdminGovPaths.reservations);

  Future<Map<String, dynamic>> reservationRelease({
    required String paymentId,
    required String reason,
  }) =>
      _api.post(AdminGovPaths.reservationRelease,
          data: {'paymentId': paymentId, 'reason': reason},
          idempotencyKey: ApiClient.generateIdempotencyKey());

  // ---------- مراجع الريال الإقليمية ----------
  Future<Map<String, dynamic>> yerFxList({String? zone}) => _api.get(
        AdminGovPaths.yerFxList,
        queryParameters: {if (zone != null && zone.isNotEmpty) 'zone': zone},
      );

  Future<Map<String, dynamic>> yerFxStatus(String key) =>
      _api.get(AdminGovPaths.yerFxStatus, queryParameters: {'key': key});

  /// اقتراح مرجع إقليمي — التوقيتات UTC بصيغة milliseconds دقيقة
  Future<Map<String, dynamic>> yerFxPropose({
    required String zone,
    required String fromCurrency,
    required String toCurrency,
    required String rate,
    required String sourceLabel,
    required String sourceReference,
    required String evidenceSha256,
    required String observedAt,
    required String validUntil,
    String? key,
  }) =>
      _api.post(AdminGovPaths.yerFxPropose,
          data: {
            'zone': zone,
            'fromCurrency': fromCurrency,
            'toCurrency': toCurrency,
            'rate': rate,
            'sourceLabel': sourceLabel,
            'sourceReference': sourceReference,
            'evidenceSha256': evidenceSha256,
            'observedAt': observedAt,
            'validUntil': validUntil,
          },
          idempotencyKey: key ?? govYerFxOperationKey());

  Future<Map<String, dynamic>> yerFxApprove({
    required String id,
    required String expectedSnapshot,
    String? key,
  }) =>
      _api.post(AdminGovPaths.yerFxApprove,
          data: {'id': id, 'expectedSnapshot': expectedSnapshot, 'confirmReferenceOnly': true},
          idempotencyKey: key ?? govYerFxOperationKey());

  Future<Map<String, dynamic>> yerFxRevoke({
    required String id,
    required String expectedSnapshot,
    required String reason,
    String? key,
  }) =>
      _api.post(AdminGovPaths.yerFxRevoke,
          data: {'id': id, 'expectedSnapshot': expectedSnapshot, 'reason': reason},
          idempotencyKey: key ?? govYerFxOperationKey());

  /// إلغاء نية مرجع مهجورة — نفس مفتاح العملية الأصلي
  Future<Map<String, dynamic>> yerFxVoid({
    required String key,
    required String action,
    required String requestHash,
    required Map<String, dynamic> originalBody,
  }) =>
      _api.post(AdminGovPaths.yerFxVoid,
          data: {
            'action': action,
            'requestHash': requestHash,
            'originalBody': originalBody,
          },
          idempotencyKey: key);

  // ---------- جاهزية شبكات الواي فاي ----------
  Future<Map<String, dynamic>> wifiReadiness(String registrationId) =>
      _api.get(AdminGovPaths.wifiReadiness, queryParameters: {'registrationId': registrationId});

  Future<Map<String, dynamic>> wifiReadinessReviewDetail({
    required String registrationId,
    required String reviewId,
  }) =>
      _api.get(AdminGovPaths.wifiReadinessReviewDetail,
          queryParameters: {'registrationId': registrationId, 'reviewId': reviewId});

  /// قرار مراجعة جاهزية الشبكة — القبول يقرّ مراجعة المستند، الرفض يلزم بسببه
  Future<Map<String, dynamic>> wifiReadinessReview({
    required String registrationId,
    required String registrationReviewedAt,
    required String configurationHash,
    required String snapshotHash,
    required String reviewId,
    required String evidenceRef,
    required String evidenceSha256,
    required bool approve,
    String? note,
    String? key,
  }) =>
      _api.post(AdminGovPaths.wifiReadinessReview,
          data: {
            'registrationId': registrationId,
            'registrationReviewedAt': registrationReviewedAt,
            'configurationHash': configurationHash,
            'snapshotHash': snapshotHash,
            'reviewId': reviewId,
            'expectedRevision': 1,
            'evidenceRef': evidenceRef,
            'evidenceSha256': evidenceSha256,
            'evidenceReviewAttested': approve,
            'decision': approve ? 'APPROVE' : 'REJECT',
            'note': approve ? null : (note ?? '').trim(),
          },
          idempotencyKey: key ?? ApiClient.generateIdempotencyKey());

  Future<Map<String, dynamic>> wifiReadinessOpStatus(String key) =>
      _api.get(AdminGovPaths.wifiReadinessOpStatus, queryParameters: {'key': key});

  // ---------- تحقق تجهيز الشبكة (السجلات المختومة) ----------
  Future<Map<String, dynamic>> wifiFulfillment(String registrationId) =>
      _api.get(AdminGovPaths.wifiFulfillment, queryParameters: {'registrationId': registrationId});

  Future<Map<String, dynamic>> wifiFulfillmentOpStatus(String key) =>
      _api.get(AdminGovPaths.wifiFulfillmentOpStatus, queryParameters: {'key': key});

  Future<Map<String, dynamic>> wifiFulfillmentVerify({
    required String registrationId,
    required String registrationReviewedAt,
    required String readinessReviewId,
    required String configurationHash,
    required String readinessSnapshotHash,
    required String checkId,
    required String settlementScopeHash,
    required String proposalHash,
    String? key,
  }) =>
      _api.post(AdminGovPaths.wifiFulfillmentVerify,
          data: {
            'registrationId': registrationId,
            'registrationReviewedAt': registrationReviewedAt,
            'readinessReviewId': readinessReviewId,
            'configurationHash': configurationHash,
            'readinessSnapshotHash': readinessSnapshotHash,
            'checkId': checkId,
            'expectedRevision': 1,
            'settlementScopeHash': settlementScopeHash,
            'proposalHash': proposalHash,
            'confirm': true,
          },
          idempotencyKey: key ?? ApiClient.generateIdempotencyKey());

  // ---------- جاهزية شراء خطة ----------
  Future<Map<String, dynamic>> wifiCheckoutReadiness({
    required String registrationId,
    required String planId,
  }) =>
      _api.get(AdminGovPaths.wifiCheckoutReadiness,
          queryParameters: {'registrationId': registrationId, 'planId': planId});

  // ---------- صلاحية بيع الخطة المستوردة ----------
  Future<Map<String, dynamic>> wifiSaleAuthority({
    required String registrationId,
    required String planId,
  }) =>
      _api.get(AdminGovPaths.wifiSaleAuthority,
          queryParameters: {'registrationId': registrationId, 'planId': planId});

  Future<Map<String, dynamic>> wifiSaleAuthorityApprove({
    required String registrationId,
    required String planId,
    required String authorityId,
    required String proposalHash,
    String? key,
  }) =>
      _api.post(AdminGovPaths.wifiSaleAuthorityApprove,
          data: {
            'registrationId': registrationId,
            'planId': planId,
            'authorityId': authorityId,
            'proposalHash': proposalHash,
            'expectedRevision': 1,
            'confirm': true,
            'independentPolicyReviewAttested': true,
          },
          idempotencyKey: key ?? ApiClient.generateIdempotencyKey());

  // ---------- جاهزية مكاتب التوصيل ----------
  Future<Map<String, dynamic>> deliveryReadiness(String officeId) =>
      _api.get(AdminGovPaths.deliveryReadiness, queryParameters: {'officeId': officeId});

  Future<Map<String, dynamic>> deliveryReadinessReview({
    required String registrationId,
    required String officeId,
    required String registrationReviewedAt,
    required String snapshotHash,
    required String reviewId,
    required bool approve,
    String? note,
    String? key,
  }) =>
      _api.post(AdminGovPaths.deliveryReadinessReview,
          data: {
            'registrationId': registrationId,
            'officeId': officeId,
            'registrationReviewedAt': registrationReviewedAt,
            'snapshotHash': snapshotHash,
            'reviewId': reviewId,
            'expectedRevision': 1,
            'decision': approve ? 'APPROVE' : 'REJECT',
            'note': approve ? null : (note ?? '').trim(),
          },
          idempotencyKey: key ?? ApiClient.generateIdempotencyKey());

  Future<Map<String, dynamic>> deliveryReadinessOpStatus(String key) =>
      _api.get(AdminGovPaths.deliveryReadinessOpStatus, queryParameters: {'key': key});

  // ---------- قوائم مساندة ----------
  Future<Map<String, dynamic>> registryList({String? kind, String? status}) => _api.get(
        AdminGovPaths.registryList,
        queryParameters: {
          if (kind != null) 'kind': kind,
          if (status != null) 'status': status,
        },
      );

  Future<Map<String, dynamic>> deliveryOffices() => _api.get(AdminGovPaths.deliveryOffices);

  // ============================================================
  // حالة العملية العامة — تغليف موحّد لأشرطة المتابعة ثنائية الطور
  // ============================================================
  Future<Map<String, dynamic>> operationStatus(String statusPath, String key) =>
      _api.get(statusPath, queryParameters: {'key': key});

  /// إنشاء GovOperation بعد فشل شبكة غير مؤكد لعملية POST — للمتابعة/الإلغاء.
  /// يستعمل فقط عند انقطاع الشبكة (statusCode == null) حيث لا نعرف إن نُفذت العملية.
  GovOperation trackFailedOperation({
    required String key,
    required String action,
    required Map<String, dynamic> body,
    required String statusPath,
    required String label,
  }) =>
      GovOperation(
        key: key,
        action: action,
        body: body,
        statusPath: statusPath,
        label: label,
        requestHash: govIntentHash(body),
      );
}

/// وسم عربي مختصر لحالة عمليات الخادم الشائعة
const Map<String, String> govStatusLabels = {
  'PENDING': 'معلق',
  'PENDING_REVIEW': 'بانتظار المراجعة',
  'ACCEPTED': 'مقبول لدى المزود',
  'SENT': 'مرسل (قديم غير موثق)',
  'FAILED': 'فاشل',
  'UNKNOWN': 'غير معروف',
  'COMPLETED': 'مكتمل',
  'APPROVED': 'معتمد',
  'REJECTED': 'مرفوض',
  'CANCELLED': 'ملغى',
  'REVOKED': 'مسحوب',
  'SUPERSEDED': 'مستبدل',
  'VERIFIED': 'متحقق',
  'CREATED': 'منشأ',
  'VALIDATING': 'قيد التحقق',
  'AUTHORIZED': 'مؤكد الهوية',
  'RESERVED': 'محجوز',
  'CAPTURED': 'منفذ',
  'EXPIRED': 'منتهي',
  'REFUND_PENDING': 'استرداد معلّق',
  'REFUNDED': 'مسترد',
  'DISPUTED': 'نزاع',
  'ACTIVE': 'نشط',
  'RELEASED': 'محرر',
  'PASS': 'ناجح',
  'FAIL': 'راسب',
  'UNAVAILABLE': 'غير متاح',
};

/// وسم عربي لحالة — يرجع الأصل إن لم يعرف
String govStatusLabel(String? raw) {
  final s = (raw ?? '').toString();
  return govStatusLabels[s] ?? s;
}

/// تصنيف لوني للحالة — للرقائق في الشاشات
enum GovStateKind { ok, warn, bad, idle }

GovStateKind govStateOf(String? raw) {
  switch ((raw ?? '').toString()) {
    case 'APPROVED':
    case 'VERIFIED':
    case 'COMPLETED':
    case 'PASS':
    case 'CAPTURED':
    case 'ACTIVE':
      return GovStateKind.ok;
    case 'PENDING':
    case 'PENDING_REVIEW':
    case 'ACCEPTED':
    case 'CREATED':
    case 'VALIDATING':
    case 'AUTHORIZED':
    case 'RESERVED':
    case 'UNKNOWN':
    case 'UNAVAILABLE':
      return GovStateKind.warn;
    case 'REJECTED':
    case 'FAILED':
    case 'REVOKED':
    case 'EXPIRED':
    case 'DISPUTED':
    case 'CANCELLED':
    case 'REFUND_PENDING':
      return GovStateKind.bad;
    default:
      return GovStateKind.idle;
  }
}
