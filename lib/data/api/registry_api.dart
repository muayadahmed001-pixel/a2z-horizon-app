// ============================================================
// A2Z HORIZON — طبقة وصول «سجل المزودين» (Registry API)
// مصدر الحقيقة: /api/registry/[action] و /api/wifi-buyer/[action]
// كل المسارات + الدوال المُغلّفة المكتوبة بشدة + مساعدات الصفوف.
// لا تعديل على endpoints.dart — المسارات كلها هنا.
// ============================================================
import 'dart:convert';

import '../../core/network/api_client.dart';

/// قاعدة إجراءات سجل المزودين — GET/POST على /registry/{action}
String registryAction(String action) => '/registry/$action';

/// قاعدة إجراءات مشتري بطاقات الشبكات — POST فقط على /wifi-buyer/{action}
String wifiBuyerAction(String action) => '/wifi-buyer/$action';

/// جيوب المحفظة الشخصية (لاختيار جيب الشراء في مسار العميل)
const String walletPocketsPath = '/wallet/pockets';

// ---------- مساعدات قراءة صفوف الخادم (دلالة server_market_view) ----------
List<Map<String, dynamic>> serverRows(dynamic value) => value is List
    ? value.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList()
    : <Map<String, dynamic>>[];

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

String serverText(Map<String, dynamic> row, String key) =>
    row[key]?.toString() ?? '';

String serverMoney(dynamic value) {
  final text = value?.toString() ?? '—';
  return text.contains('.')
      ? text.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '')
      : text;
}

Map<String, dynamic>? serverMap(dynamic value) =>
    value is Map ? Map<String, dynamic>.from(value) : null;

// ============================================================
// RegistryApi — دوال مكتوبة بشدة لكل إجراء في الخادم
// ============================================================
class RegistryApi {
  RegistryApi._();

  static final ApiClient _api = ApiClient.instance;

  /// مفتاح عملية: يُستخدم المُمرَّر أو يولَّد واحد جديد (يلزم للخادم دائماً)
  static String _key(String? key) => key ?? ApiClient.generateIdempotencyKey();

  // ---------- (1) مساحة العمل: عرض/قوائم ----------
  /// GET /registry/workspaces — كل مساحات العمل المعتمدة للمالك
  static Future<Map<String, dynamic>> workspaces() async =>
      await _api.get(registryAction('workspaces'));

  /// GET /registry/workspace?registrationId=… — مساحة عمل واحدة
  static Future<Map<String, dynamic>> workspace(String registrationId) async =>
      await _api.get(registryAction('workspace'),
          queryParameters: {'registrationId': registrationId});

  /// GET /registry/my — تسجيلات المزود التي قدّمها الحساب
  static Future<Map<String, dynamic>> myRegistrations() async =>
      await _api.get(registryAction('my'));

  /// GET /registry/submit-status?key=… — استرجاع إيصال تسجيل سابق
  static Future<Map<String, dynamic>> submitStatus(String key) async =>
      await _api.get(registryAction('submit-status'),
          queryParameters: {'key': key});

  // ---------- (2) التسجيل ومسودة مساحة العمل ----------
  /// POST /registry/submit — طلب تسجيل مزود جديد
  static Future<Map<String, dynamic>> submit({
    String? key,
    required String kind,
    required String companyName,
    required String contactName,
    required String phone,
    required String city,
    String? area,
    String? details,
  }) async =>
      await _api.post(registryAction('submit'),
          data: {
            'kind': kind,
            'companyName': companyName,
            'contactName': contactName,
            'phone': phone,
            'city': city,
            if (area != null) 'area': area,
            if (details != null) 'details': details,
          },
          idempotencyKey: _key(key));

  /// POST /registry/workspace-draft-save — حفظ مسودة مساحة العمل
  static Future<Map<String, dynamic>> workspaceDraftSave({
    String? key,
    required String registrationId,
    required String reviewedAt,
    required int expectedRevision,
    required String contactName,
    required String contactPhone,
    String? coverageDescription,
    String? operatingHours,
  }) async =>
      await _api.post(registryAction('workspace-draft-save'),
          data: {
            'registrationId': registrationId,
            'reviewedAt': reviewedAt,
            'expectedRevision': expectedRevision,
            'contactName': contactName,
            'contactPhone': contactPhone,
            'coverageDescription': coverageDescription,
            'operatingHours': operatingHours,
          },
          idempotencyKey: _key(key));

  // ---------- (3) التوصيل: الإعداد/المناطق/الكباتن/الجاهزية ----------
  /// GET /registry/delivery-setup?registrationId=… — المناطق والكباتن والمكتب
  static Future<Map<String, dynamic>> deliverySetup(String registrationId) async =>
      await _api.get(registryAction('delivery-setup'),
          queryParameters: {'registrationId': registrationId});

  /// GET /registry/delivery-zone?registrationId=…&zoneId=… — منطقة واحدة
  static Future<Map<String, dynamic>> deliveryZone(
          String registrationId, String zoneId) async =>
      await _api.get(registryAction('delivery-zone'), queryParameters: {
        'registrationId': registrationId,
        'zoneId': zoneId,
      });

  /// GET /registry/delivery-roster-entry?registrationId=…&rosterId=… — سجل كابتن
  static Future<Map<String, dynamic>> deliveryRosterEntry(
          String registrationId, String rosterId) async =>
      await _api.get(registryAction('delivery-roster-entry'),
          queryParameters: {
            'registrationId': registrationId,
            'rosterId': rosterId,
          });

  /// POST /registry/delivery-zone-save — إنشاء/تحديث منطقة توصيل (مسودة)
  static Future<Map<String, dynamic>> deliveryZoneSave({
    String? key,
    required Map<String, dynamic> authority,
    String? zoneId,
    required int expectedRevision,
    required String zoneCode,
    required String city,
    String? subarea,
    String? centerLat,
    String? centerLng,
    String? radiusKm,
    required String currency,
    required String fee,
    required int etaMinMinutes,
    required int etaMaxMinutes,
    required bool draftEnabled,
  }) async {
    // إنشاء منطقة جديدة: لا يُرسل مفتاح zoneId (الخادم يرفب وجوده عند الإنجاز)
    final data = <String, dynamic>{
      'registrationId': authority['registrationId'],
      'officeId': authority['officeId'],
      'reviewedAt': authority['reviewedAt'],
      'expectedRevision': expectedRevision,
      if (zoneId != null) 'zoneId': zoneId,
      'zoneCode': zoneCode,
      'city': city,
      'subarea': subarea,
      'centerLat': centerLat,
      'centerLng': centerLng,
      'radiusKm': radiusKm,
      'currency': currency,
      'fee': fee,
      'etaMinMinutes': etaMinMinutes,
      'etaMaxMinutes': etaMaxMinutes,
      'draftEnabled': draftEnabled,
    };
    return await _api.post(registryAction('delivery-zone-save'),
        data: data, idempotencyKey: _key(key));
  }

  /// POST /registry/delivery-zone-disable — تعطيل منطقة
  static Future<Map<String, dynamic>> deliveryZoneDisable({
    String? key,
    required Map<String, dynamic> authority,
    required String zoneId,
    required int expectedRevision,
  }) async =>
      await _api.post(registryAction('delivery-zone-disable'),
          data: {
            'registrationId': authority['registrationId'],
            'officeId': authority['officeId'],
            'reviewedAt': authority['reviewedAt'],
            'expectedRevision': expectedRevision,
            'zoneId': zoneId,
          },
          idempotencyKey: _key(key));

  /// POST /registry/delivery-roster-save — إضافة/تحديث كابتن في مسودة التسكين
  static Future<Map<String, dynamic>> deliveryRosterSave({
    String? key,
    required Map<String, dynamic> authority,
    String? rosterId,
    required int expectedRevision,
    required String membershipId,
    required int membershipRevision,
    required bool draftAvailable,
    required bool draftEnabled,
  }) async {
    // إضافة كابتن جديد: لا يُرسل مفتاح rosterId عند الإنجاز (الخادم يرفضه)
    final data = <String, dynamic>{
      'registrationId': authority['registrationId'],
      'officeId': authority['officeId'],
      'reviewedAt': authority['reviewedAt'],
      'expectedRevision': expectedRevision,
      if (rosterId != null) 'rosterId': rosterId,
      'membershipId': membershipId,
      'membershipRevision': membershipRevision,
      'draftAvailable': draftAvailable,
      'draftEnabled': draftEnabled,
    };
    return await _api.post(registryAction('delivery-roster-save'),
        data: data, idempotencyKey: _key(key));
  }

  /// POST /registry/delivery-roster-disable — تعطيل سجل كابتن
  static Future<Map<String, dynamic>> deliveryRosterDisable({
    String? key,
    required Map<String, dynamic> authority,
    required String rosterId,
    required int expectedRevision,
    required String membershipId,
    required int membershipRevision,
  }) async =>
      await _api.post(registryAction('delivery-roster-disable'),
          data: {
            'registrationId': authority['registrationId'],
            'officeId': authority['officeId'],
            'reviewedAt': authority['reviewedAt'],
            'expectedRevision': expectedRevision,
            'rosterId': rosterId,
            'membershipId': membershipId,
            'membershipRevision': membershipRevision,
          },
          idempotencyKey: _key(key));

  /// GET /registry/delivery-readiness?registrationId=… — لقطة جاهزية التوصيل
  static Future<Map<String, dynamic>> deliveryReadiness(
          String registrationId) async =>
      await _api.get(registryAction('delivery-readiness'),
          queryParameters: {'registrationId': registrationId});

  /// POST /registry/delivery-readiness-submit — إرسال لقطة الجاهزية للمراجعة
  static Future<Map<String, dynamic>> deliveryReadinessSubmit({
    String? key,
    required String registrationId,
    required String officeId,
    required String registrationReviewedAt,
    required String snapshotHash,
  }) async =>
      await _api.post(registryAction('delivery-readiness-submit'),
          data: {
            'registrationId': registrationId,
            'officeId': officeId,
            'registrationReviewedAt': registrationReviewedAt,
            'snapshotHash': snapshotHash,
            'confirm': true,
          },
          idempotencyKey: _key(key));

  /// GET /registry/delivery-setup-operation-status?key=… — إيصال عمليات الإعداد
  static Future<Map<String, dynamic>> deliverySetupOperationStatus(
          String key) async =>
      await _api.get(registryAction('delivery-setup-operation-status'),
          queryParameters: {'key': key});

  /// GET /registry/delivery-readiness-operation-status?key=… — إيصال الجاهزية
  static Future<Map<String, dynamic>> deliveryReadinessOperationStatus(
          String key) async =>
      await _api.get(registryAction('delivery-readiness-operation-status'),
          queryParameters: {'key': key});

  // ---------- (4) كتالوج شبكة الواي فاي: الباقات ----------
  /// GET /registry/wifi-catalog?registrationId=… — باقات الشبكة
  static Future<Map<String, dynamic>> wifiCatalog(
          String registrationId) async =>
      await _api.get(registryAction('wifi-catalog'),
          queryParameters: {'registrationId': registrationId});

  /// GET /registry/wifi-plan?registrationId=…&planId=… — باقة واحدة
  static Future<Map<String, dynamic>> wifiPlan(
          String registrationId, String planId) async =>
      await _api.get(registryAction('wifi-plan'),
          queryParameters: {'registrationId': registrationId, 'planId': planId});

  /// POST /registry/wifi-plan-save — إنشاء/تحديث باقة (مسودة أو معطلة)
  static Future<Map<String, dynamic>> wifiPlanSave({
    String? key,
    required String registrationId,
    required String reviewedAt,
    required int expectedRevision,
    String? planId,
    required String sku,
    required String name,
    required String currency,
    required String price,
    required String durationMode,
    int? durationMinutes,
    required String dataMode,
    int? dataMegabytes,
    required bool draftEnabled,
  }) async {
    // باقة جديدة: لا يُرسل مفتاح planId (الخادم يرفض وجوده عند الإنجاز)
    final data = <String, dynamic>{
      'registrationId': registrationId,
      'reviewedAt': reviewedAt,
      'expectedRevision': expectedRevision,
      if (planId != null) 'planId': planId,
      'sku': sku,
      'name': name,
      'currency': currency,
      'price': price,
      'durationMode': durationMode,
      'durationMinutes': durationMinutes,
      'dataMode': dataMode,
      'dataMegabytes': dataMegabytes,
      'draftEnabled': draftEnabled,
    };
    return await _api.post(registryAction('wifi-plan-save'),
        data: data, idempotencyKey: _key(key));
  }

  /// POST /registry/wifi-plan-disable — تعطيل باقة
  static Future<Map<String, dynamic>> wifiPlanDisable({
    String? key,
    required String registrationId,
    required String reviewedAt,
    required String planId,
    required int expectedRevision,
  }) async =>
      await _api.post(registryAction('wifi-plan-disable'),
          data: {
            'registrationId': registrationId,
            'reviewedAt': reviewedAt,
            'planId': planId,
            'expectedRevision': expectedRevision,
          },
          idempotencyKey: _key(key));

  /// GET /registry/wifi-catalog-operation-status?key=… — إيصال عمليات الكتالوج
  static Future<Map<String, dynamic>> wifiCatalogOperationStatus(
          String key) async =>
      await _api.get(registryAction('wifi-catalog-operation-status'),
          queryParameters: {'key': key});

  // ---------- (5) مخزون بطاقات الشبكة ----------
  /// GET /registry/wifi-stock?registrationId=… — ملخص المخزون لكل باقة
  static Future<Map<String, dynamic>> wifiStock(String registrationId) async =>
      await _api.get(registryAction('wifi-stock'),
          queryParameters: {'registrationId': registrationId});

  /// GET /registry/wifi-stock-batches?registrationId=…&planId=… — دفعات باقة
  static Future<Map<String, dynamic>> wifiStockBatches(
          String registrationId, String planId) async =>
      await _api.get(registryAction('wifi-stock-batches'), queryParameters: {
        'registrationId': registrationId,
        'planId': planId,
      });

  /// GET /registry/wifi-stock-batch?registrationId=…&planId=…&batchId=… — دفعة
  static Future<Map<String, dynamic>> wifiStockBatch(
          String registrationId, String planId, String batchId) async =>
      await _api.get(registryAction('wifi-stock-batch'), queryParameters: {
        'registrationId': registrationId,
        'planId': planId,
        'batchId': batchId,
      });

  /// POST /registry/wifi-stock-import — تجهيز دفعة بطاقات مشفّرة
  static Future<Map<String, dynamic>> wifiStockImport({
    String? key,
    required String registrationId,
    required String reviewedAt,
    required String planId,
    required int planRevision,
    required String clientBatchId,
    required List<Map<String, dynamic>> tokens,
  }) async =>
      await _api.post(registryAction('wifi-stock-import'),
          data: {
            'registrationId': registrationId,
            'reviewedAt': reviewedAt,
            'planId': planId,
            'planRevision': planRevision,
            'clientBatchId': clientBatchId,
            'tokens': tokens,
            'confirm': true,
          },
          idempotencyKey: _key(key));

  /// POST /registry/wifi-stock-revoke — إلغاء دفعة غير مصدرة وإتلاف بياناتها
  static Future<Map<String, dynamic>> wifiStockRevoke({
    String? key,
    required String registrationId,
    required String reviewedAt,
    required String planId,
    required int planRevision,
    required int currentPlanRevision,
    required String batchId,
    required int expectedRevision,
    required int expectedTokenCount,
  }) async =>
      await _api.post(registryAction('wifi-stock-revoke'),
          data: {
            'registrationId': registrationId,
            'reviewedAt': reviewedAt,
            'planId': planId,
            'planRevision': planRevision,
            'currentPlanRevision': currentPlanRevision,
            'batchId': batchId,
            'expectedRevision': expectedRevision,
            'expectedTokenCount': expectedTokenCount,
            'confirm': true,
          },
          idempotencyKey: _key(key));

  /// GET /registry/wifi-stock-operation-status?key=… — إيصال عمليات المخزون
  static Future<Map<String, dynamic>> wifiStockOperationStatus(
          String key) async =>
      await _api.get(registryAction('wifi-stock-operation-status'),
          queryParameters: {'key': key});

  // ---------- (6) جاهزية شبكة الواي فاي ----------
  /// GET /registry/wifi-readiness?registrationId=… — تهيئة الشبكة والمانعات
  static Future<Map<String, dynamic>> wifiReadiness(
          String registrationId) async =>
      await _api.get(registryAction('wifi-readiness'),
          queryParameters: {'registrationId': registrationId});

  /// POST /registry/wifi-readiness-submit — إرسال التهيئة للمراجعة
  static Future<Map<String, dynamic>> wifiReadinessSubmit({
    String? key,
    required String registrationId,
    required String registrationReviewedAt,
    required String configurationHash,
    required String evidenceRef,
    required String evidenceSha256,
    required String? expectedPreviousReviewId,
  }) async =>
      await _api.post(registryAction('wifi-readiness-submit'),
          data: {
            'registrationId': registrationId,
            'registrationReviewedAt': registrationReviewedAt,
            'configurationHash': configurationHash,
            'evidenceRef': evidenceRef,
            'evidenceSha256': evidenceSha256,
            'expectedPreviousReviewId': expectedPreviousReviewId,
            'confirm': true,
          },
          idempotencyKey: _key(key));

  /// GET /registry/wifi-readiness-operation-status?key=… — إيصال الإرسال
  static Future<Map<String, dynamic>> wifiReadinessOperationStatus(
          String key) async =>
      await _api.get(registryAction('wifi-readiness-operation-status'),
          queryParameters: {'key': key});

  // ---------- (7) تجهيز التسوية وجاهزية الشراء وصلاحية البيع ----------
  /// GET /registry/wifi-fulfillment?registrationId=… — حساب التسوية المُقترح
  static Future<Map<String, dynamic>> wifiFulfillment(
          String registrationId) async =>
      await _api.get(registryAction('wifi-fulfillment'),
          queryParameters: {'registrationId': registrationId});

  /// POST /registry/wifi-fulfillment-propose — تقديم حساب تسوية للتحقق
  static Future<Map<String, dynamic>> wifiFulfillmentPropose({
    String? key,
    required String registrationId,
    required String registrationReviewedAt,
    required String readinessReviewId,
    required String configurationHash,
    required String readinessSnapshotHash,
    required String settlementWalletId,
    required String settlementPocketId,
    required String settlementScopeHash,
    required String? expectedPreviousCheckId,
  }) async =>
      await _api.post(registryAction('wifi-fulfillment-propose'),
          data: {
            'registrationId': registrationId,
            'registrationReviewedAt': registrationReviewedAt,
            'readinessReviewId': readinessReviewId,
            'configurationHash': configurationHash,
            'readinessSnapshotHash': readinessSnapshotHash,
            'settlementWalletId': settlementWalletId,
            'settlementPocketId': settlementPocketId,
            'settlementScopeHash': settlementScopeHash,
            'expectedPreviousCheckId': expectedPreviousCheckId,
            'confirm': true,
          },
          idempotencyKey: _key(key));

  /// GET /registry/wifi-fulfillment-operation-status?key=… — إيصال التقديم
  static Future<Map<String, dynamic>> wifiFulfillmentOperationStatus(
          String key) async =>
      await _api.get(registryAction('wifi-fulfillment-operation-status'),
          queryParameters: {'key': key});

  /// GET /registry/wifi-checkout-readiness?registrationId=…&planId=… —
  /// جاهزية شراء باقة (للاستطلاع فقط، لا تنفيذ)
  static Future<Map<String, dynamic>> wifiCheckoutReadiness(
          String registrationId, String planId) async =>
      await _api.get(registryAction('wifi-checkout-readiness'),
          queryParameters: {
            'registrationId': registrationId,
            'planId': planId,
          });

  /// GET /registry/wifi-imported-sale-authority?registrationId=…&planId=… —
  /// صلاحية البيع المستوردة لخطة
  static Future<Map<String, dynamic>> wifiSaleAuthority(
          String registrationId, String planId) async =>
      await _api.get(registryAction('wifi-imported-sale-authority'),
          queryParameters: {
            'registrationId': registrationId,
            'planId': planId,
          });

  /// POST /registry/wifi-imported-sale-authority-submit — طلب صلاحية بيع
  static Future<Map<String, dynamic>> wifiSaleAuthoritySubmit({
    String? key,
    required String registrationId,
    required String planId,
    required String scopeHash,
    required String? expectedPreviousAuthorityId,
    required String validUntil,
    required String termsSha256,
    required String salesRightsSha256,
    required String settlementPolicySha256,
    required String refundPolicySha256,
  }) async =>
      await _api.post(registryAction('wifi-imported-sale-authority-submit'),
          data: {
            'registrationId': registrationId,
            'planId': planId,
            'scopeHash': scopeHash,
            'expectedPreviousAuthorityId': expectedPreviousAuthorityId,
            'validUntil': validUntil,
            'termsSha256': termsSha256,
            'salesRightsSha256': salesRightsSha256,
            'settlementPolicySha256': settlementPolicySha256,
            'refundPolicySha256': refundPolicySha256,
            'confirm': true,
          },
          idempotencyKey: _key(key));

  // ---------- (8) فريق المزود والدعوات ----------
  /// GET /registry/team?registrationId=… — أعضاء الفريق والأدوار المسموحة
  static Future<Map<String, dynamic>> team(String registrationId) async =>
      await _api.get(registryAction('team'),
          queryParameters: {'registrationId': registrationId});

  /// GET /registry/team-invitations — دعواتي الواردة (بصفتي عضو مدعو)
  static Future<Map<String, dynamic>> teamInvitations() async =>
      await _api.get(registryAction('team-invitations'));

  /// POST /registry/team-invite — دعوة عضو برقم الهاتف
  static Future<Map<String, dynamic>> teamInvite({
    String? key,
    required String registrationId,
    required String reviewedAt,
    required String staffPhone,
    required String role,
    required int expectedRevision,
    required String? membershipId,
  }) async {
    // دعوة جديدة: لا يُرسل مفتاح membershipId (الخادم يرفض وجوده عند الدعوة الجديدة)
    final data = <String, dynamic>{
      'registrationId': registrationId,
      'reviewedAt': reviewedAt,
      'staffPhone': staffPhone,
      'role': role,
      'expectedRevision': expectedRevision,
      if (membershipId != null) 'membershipId': membershipId,
    };
    return await _api.post(registryAction('team-invite'),
        data: data, idempotencyKey: _key(key));
  }

  /// POST /registry/team-respond — رد على دعوة (قبول/رفض)
  static Future<Map<String, dynamic>> teamRespond({
    String? key,
    required String membershipId,
    required String registrationId,
    required String reviewedAt,
    required int expectedRevision,
    required String decision,
  }) async =>
      await _api.post(registryAction('team-respond'),
          data: {
            'membershipId': membershipId,
            'registrationId': registrationId,
            'reviewedAt': reviewedAt,
            'expectedRevision': expectedRevision,
            'decision': decision,
          },
          idempotencyKey: _key(key));

  /// POST /registry/team-change-role — تغيير دور عضو
  static Future<Map<String, dynamic>> teamChangeRole({
    String? key,
    required String membershipId,
    required String registrationId,
    required String reviewedAt,
    required int expectedRevision,
    required String role,
  }) async =>
      await _api.post(registryAction('team-change-role'),
          data: {
            'membershipId': membershipId,
            'registrationId': registrationId,
            'reviewedAt': reviewedAt,
            'expectedRevision': expectedRevision,
            'role': role,
          },
          idempotencyKey: _key(key));

  /// POST /registry/team-revoke — إلغاء عضوية
  static Future<Map<String, dynamic>> teamRevoke({
    String? key,
    required String membershipId,
    required String registrationId,
    required String reviewedAt,
    required int expectedRevision,
  }) async =>
      await _api.post(registryAction('team-revoke'),
          data: {
            'membershipId': membershipId,
            'registrationId': registrationId,
            'reviewedAt': reviewedAt,
            'expectedRevision': expectedRevision,
          },
          idempotencyKey: _key(key));

  /// GET /registry/team-operation-status?key=… — إيصال عمليات الفريق
  static Future<Map<String, dynamic>> teamOperationStatus(String key) async =>
      await _api.get(registryAction('team-operation-status'),
          queryParameters: {'key': key});

  // ---------- (9) مسار العميل: بطاقات الشبكات (مراجعة فقط) ----------
  /// POST /wifi-buyer/catalog {pocketId} — باقات معروضة للبيع لعميل موثق
  static Future<Map<String, dynamic>> wifiBuyerCatalog(String pocketId) async =>
      await _api.post(wifiBuyerAction('catalog'), data: {'pocketId': pocketId});

  /// POST /wifi-buyer/review {registrationId, planId, pocketId} — مراجعة شراء
  static Future<Map<String, dynamic>> wifiBuyerReview(
          {required String registrationId,
          required String planId,
          required String pocketId}) async =>
      await _api.post(wifiBuyerAction('review'),
          data: {'registrationId': registrationId, 'planId': planId, 'pocketId': pocketId});

  /// POST /wifi-buyer/signed-review — توقيع مراجعة غير قابلة للتنفيذ
  static Future<Map<String, dynamic>> wifiBuyerSignedReview({
    required String registrationId,
    required String planId,
    required String pocketId,
    required String reviewDigest,
  }) async =>
      await _api.post(wifiBuyerAction('signed-review'),
          data: {
            'registrationId': registrationId,
            'planId': planId,
            'pocketId': pocketId,
            'reviewDigest': reviewDigest,
            'confirmReview': true,
          });

  // ---------- (10) جيوب المحفظة الشخصية (لمسار العميل) ----------
  static Future<List<Map<String, dynamic>>> personalPockets() async {
    final res = await _api.get(walletPocketsPath);
    final wallet = serverMap(res['wallet']);
    return serverRows(wallet?['pockets'])
        .where((p) =>
            p['currency'] != null &&
            const ['POCKET_1', 'POCKET_2', 'POCKET_3']
                .contains(p['pocketNumber']))
        .toList();
  }
}
