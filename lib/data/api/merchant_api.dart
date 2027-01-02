// ============================================================
// A2Z HORIZON — طبقة بوابة التاجر المتصلة بالخادم
// كل مسارات /api/merchant/** وكوابها النمطية في ملف واحد.
// القاعدة: القراءة GET بمعلمات الاستعلام، والكتابة POST بجسم JSON دقيق
// يطابق requireFields في route.ts حرفياً؛ العمليات المالية تمر بمفتاح
// Idempotency (يُعاد استخدام مفتاح المعاينة عندما تعيده الخدمة نفسها).
// ============================================================
import 'dart:convert';
import '../../core/network/api_client.dart';

// ---------- مساعدات قراءة استجابات الخادم (نمط server_market_view) ----------
/// حوّل قائمة JSON إلى قائمة خرائط نصية آمنة.
List<Map<String, dynamic>> serverRows(dynamic value) => value is List
    ? value.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList()
    : <Map<String, dynamic>>[];

/// فك نص JSON اختياري (الحقول Json المرسلة كسلسلة).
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

/// قراءة حقل نصي من صف خادمي (فارغ إن غاب).
String serverText(Map<String, dynamic> row, String key) => row[key]?.toString() ?? '';

/// تنسيق مبلغ خادمي: قص الأصفار الزائدة دون تدوير.
String serverMoney(dynamic value) {
  final text = value?.toString() ?? '—';
  return text.contains('.')
      ? text.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '')
      : text;
}

/// مفتاح نية توريد: النمط الوحيد الذي يقبله void-supply-intent.
String supplyIntentKey() {
  final rnd = List<int>.generate(24, (_) => DateTime.now().microsecondsSinceEpoch % 256);
  final hex = rnd.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return 'supply-$hex'; // supply- + 48 حرفاً سداسياً عشرياً
}

/// عدد صحيح آمن من قيمة خادمية.
int serverInt(dynamic value, [int fallback = 0]) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? fallback;
}

/// هل الاستجابة تحمل found:true (نمط حالات العمليات).
bool serverFound(Map<String, dynamic> res) => res['found'] == true;

// ============================================================
// كائن بوابة التاجر — كل نقاط النهاية في مكان واحد
// ============================================================
class MerchantApi {
  final ApiClient client;
  MerchantApi._() : client = ApiClient.instance;
  static final MerchantApi instance = MerchantApi._();

  static const String p = '/merchant';

  // ================== القاعدة/المتاجر ==================
  /// متاجر شجرتي (مركز + فروع) — قارئ المشترك لكل الشاشات الخادمية.
  Future<Map<String, dynamic>> myStores() => client.get('$p/my-stores');

  /// أصناف قائمة متجر (بما فيها سعر التكلفة — مسار التاجر فقط).
  Future<Map<String, dynamic>> myProducts(String storeId) =>
      client.get('$p/my-products', queryParameters: {'storeId': storeId});

  /// قائمة تسعير متجر (شرائح التجزئة/الجملة/جملة الجملة + الكلفة).
  Future<Map<String, dynamic>> pricingList(String storeId) =>
      client.get('$p/pricing-list', queryParameters: {'storeId': storeId});

  // ================== المنتجات المنشورة (المرحلة المعتمدة) ==================
  /// منتجات المتجر المنشورة — صفحات بعدّ afterId.
  Future<Map<String, dynamic>> productsPublished(String storeId, String branchWalletId, {String? afterId}) =>
      client.get('$p/products-published', queryParameters: {
        'storeId': storeId,
        'branchWalletId': branchWalletId,
        if (afterId != null) 'afterId': afterId,
      });

  /// تفصيل منتج منشور (بصمة snapshot قبل أي تعديل).
  Future<Map<String, dynamic>> productPublished(String storeId, String branchWalletId, String productId) =>
      client.get('$p/product-published', queryParameters: {
        'storeId': storeId,
        'branchWalletId': branchWalletId,
        'productId': productId,
      });

  /// تحديث بيانات منتج منشور (اسم/وصف/باركود/فئة/تفعيل).
  Future<Map<String, dynamic>> productPublishedMetadata({
    required String storeId,
    required String branchWalletId,
    required String productId,
    required String expectedSnapshot,
    required Map<String, dynamic> metadata,
    required String idempotencyKey,
  }) =>
      client.post('$p/product-published-metadata', data: {
        'storeId': storeId,
        'branchWalletId': branchWalletId,
        'productId': productId,
        'expectedSnapshot': expectedSnapshot,
        'metadata': metadata,
      }, idempotencyKey: idempotencyKey);

  /// تحديث كميات منتج منشور (تسوية جرد عبر محرك المخزون).
  Future<Map<String, dynamic>> productPublishedQuantities({
    required String storeId,
    required String branchWalletId,
    required String productId,
    required String expectedSnapshot,
    required int baseStock,
    required List<Map<String, dynamic>> variantQuantities,
    required String idempotencyKey,
  }) =>
      client.post('$p/product-published-quantities', data: {
        'storeId': storeId,
        'branchWalletId': branchWalletId,
        'productId': productId,
        'expectedSnapshot': expectedSnapshot,
        'quantities': {
          'baseStock': baseStock,
          'variantQuantities': variantQuantities,
        },
      }, idempotencyKey: idempotencyKey);

  /// تحديث تسعير منتج منشور (تجزئة/جملة/جملة الجملة).
  Future<Map<String, dynamic>> productPublishedPricing({
    required String storeId,
    required String branchWalletId,
    required String productId,
    required String expectedSnapshot,
    required Map<String, dynamic> pricing,
    required String idempotencyKey,
  }) =>
      client.post('$p/product-published-pricing', data: {
        'storeId': storeId,
        'branchWalletId': branchWalletId,
        'productId': productId,
        'expectedSnapshot': expectedSnapshot,
        'pricing': pricing,
      }, idempotencyKey: idempotencyKey);

  /// حالة عملية منتج منشور (استرجاع إيصال تاريخي بالمفتاح).
  Future<Map<String, dynamic>> productPublishedOperationStatus(String key) =>
      client.get('$p/product-published-operation-status', queryParameters: {'key': key});

  // ================== مسودات المنتجات ==================
  /// قائمة مسودات متجر/فرع.
  Future<Map<String, dynamic>> productDrafts(String storeId, String branchWalletId) =>
      client.get('$p/product-drafts', queryParameters: {
        'storeId': storeId,
        'branchWalletId': branchWalletId,
      });

  /// تفصيل مسودة.
  Future<Map<String, dynamic>> productDraft(String storeId, String branchWalletId, String draftId) =>
      client.get('$p/product-draft', queryParameters: {
        'storeId': storeId,
        'branchWalletId': branchWalletId,
        'draftId': draftId,
      });

  /// إنشاء/تحديث خطوة البيانات (الاسم والفئة والتشكيلات).
  Future<Map<String, dynamic>> productDraftSave({
    required String storeId,
    required String branchWalletId,
    required int expectedRevision,
    required Map<String, dynamic> metadata,
    String? draftId,
    required String idempotencyKey,
  }) =>
      client.post('$p/product-draft-save', data: {
        'storeId': storeId,
        'branchWalletId': branchWalletId,
        'expectedRevision': expectedRevision,
        'metadata': metadata,
        if (draftId != null) 'draftId': draftId,
      }, idempotencyKey: idempotencyKey);

  /// خطوة الكميات (رصيد الصنف أو كميات كل تشكيلة).
  Future<Map<String, dynamic>> productDraftQuantities({
    required String storeId,
    required String branchWalletId,
    required int expectedRevision,
    required String draftId,
    required int baseStock,
    required List<Map<String, dynamic>> variantQuantities,
    required String idempotencyKey,
  }) =>
      client.post('$p/product-draft-quantities', data: {
        'storeId': storeId,
        'branchWalletId': branchWalletId,
        'expectedRevision': expectedRevision,
        'draftId': draftId,
        'baseStock': baseStock,
        'variantQuantities': variantQuantities,
      }, idempotencyKey: idempotencyKey);

  /// خطوة التسعير (عملة الفرع إلزامية مطابقة).
  Future<Map<String, dynamic>> productDraftPricing({
    required String storeId,
    required String branchWalletId,
    required int expectedRevision,
    required String draftId,
    required String currency,
    required String retailPrice,
    required String? wholesalePrice,
    required int wholesaleMinQty,
    required String? bulkPrice,
    required int bulkMinQty,
    required int costPrice,
    required List<Map<String, dynamic>> variantPrices,
    required String idempotencyKey,
  }) =>
      client.post('$p/product-draft-pricing', data: {
        'storeId': storeId,
        'branchWalletId': branchWalletId,
        'expectedRevision': expectedRevision,
        'draftId': draftId,
        'currency': currency,
        'retailPrice': retailPrice,
        'wholesalePrice': wholesalePrice,
        'wholesaleMinQty': wholesaleMinQty,
        'bulkPrice': bulkPrice,
        'bulkMinQty': bulkMinQty,
        'costPrice': costPrice,
        'variantPrices': variantPrices,
      }, idempotencyKey: idempotencyKey);

  /// نشر المسودة (يجتاز فحص الطريقة والكميات والتسعير).
  Future<Map<String, dynamic>> productDraftPublish({
    required String storeId,
    required String branchWalletId,
    required int expectedRevision,
    required String draftId,
    required String idempotencyKey,
  }) =>
      client.post('$p/product-draft-publish', data: {
        'storeId': storeId,
        'branchWalletId': branchWalletId,
        'expectedRevision': expectedRevision,
        'draftId': draftId,
        'confirm': true,
      }, idempotencyKey: idempotencyKey);

  /// حالة عملية مسودة.
  Future<Map<String, dynamic>> productDraftOperationStatus(String key) =>
      client.get('$p/product-draft-operation-status', queryParameters: {'key': key});

  /// البحث بتشكيلة الباركود (الكاشير والزبون).
  Future<Map<String, dynamic>> variantBarcode(String storeId, String code) =>
      client.post('$p/variant-barcode', data: {'storeId': storeId, 'code': code});

  // ================== الأقسام والفئات ==================
  /// أقسام متجر بترتيب التاجر المحفوظ.
  Future<Map<String, dynamic>> sectionsList(String storeId) =>
      client.get('$p/sections-list', queryParameters: {'storeId': storeId});

  /// إنشاء/تحديث قسم (الاسم 2-40 حرفاً، منع التكرار).
  Future<Map<String, dynamic>> sectionSave({
    required String storeId,
    required String name,
    String? id,
    String emoji = '📦',
    bool isActive = true,
    int? sortIndex,
    String? idempotencyKey,
  }) =>
      client.post('$p/section-save', data: {
        'storeId': storeId,
        'name': name,
        'emoji': emoji,
        'isActive': isActive,
        if (sortIndex != null) 'sortIndex': sortIndex,
        if (id != null) 'id': id,
      }, idempotencyKey: idempotencyKey);

  /// حذف قسم — منتجاته تبقى بلا قسم.
  Future<Map<String, dynamic>> sectionDelete(String id) =>
      client.post('$p/section-delete', data: {'id': id});

  /// حفظ ترتيب الأقسام بالسحب.
  Future<Map<String, dynamic>> sectionReorder(String storeId, List<String> orderedIds) =>
      client.post('$p/section-reorder', data: {'storeId': storeId, 'orderedIds': orderedIds});

  /// فئات متجر (تصفية اختيارية بالقسم).
  Future<Map<String, dynamic>> categoryList(String storeId, {String? sectionId}) =>
      client.post('$p/category-list', data: {
        'storeId': storeId,
        if (sectionId != null && sectionId.trim().isNotEmpty) 'sectionId': sectionId,
      });

  /// إنشاء/تحديث فئة (مع فئة أب بمستوى واحد اختيارياً).
  Future<Map<String, dynamic>> categorySave({
    required String storeId,
    required String name,
    String? id,
    String? emoji,
    String? sectionId,
    String? parentCategoryId,
    String? idempotencyKey,
  }) =>
      client.post('$p/category-save', data: {
        'storeId': storeId,
        'name': name,
        if (emoji != null && emoji.trim().isNotEmpty) 'emoji': emoji,
        if (sectionId != null && sectionId.trim().isNotEmpty) 'sectionId': sectionId,
        if (parentCategoryId != null && parentCategoryId.trim().isNotEmpty) 'parentCategoryId': parentCategoryId,
        if (id != null) 'id': id,
      }, idempotencyKey: idempotencyKey);

  /// تفعيل/تعطيل فئة.
  Future<Map<String, dynamic>> categoryToggle(String id) =>
      client.post('$p/category-toggle', data: {'id': id});

  /// حذف فئة — منتجاتها محفوظة بلا فئة.
  Future<Map<String, dynamic>> categoryDelete(String id) =>
      client.post('$p/category-delete', data: {'id': id});

  // ================== الفريق (الدعوات الموثقة) ==================
  /// فريق الفرع (أعضاء + دعوات) — للمالك فقط.
  Future<Map<String, dynamic>> staffTeam(String branchWalletId) =>
      client.get('$p/staff-team', queryParameters: {'branchWalletId': branchWalletId});

  /// دعواتي الواردة (كموظف مدعو).
  Future<Map<String, dynamic>> staffInvitations() => client.get('$p/staff-invitations');

  /// حالة دعوة سابقة بمفتاح العملية.
  Future<Map<String, dynamic>> staffInvitationStatus(String key) =>
      client.get('$p/staff-invitation-status', queryParameters: {'key': key});

  /// دعوة موظف: invitationId=null و expectedRevision=0 عند أول دعوة،
  /// وعند إعادة دعوة بعد انتهاء/إلغاء تُمرّر الدعوة الأصلية ومراجعتها.
  Future<Map<String, dynamic>> staffInvite({
    required String branchWalletId,
    required String phone,
    required String role,
    required int expectedRevision,
    String? invitationId,
    String? idempotencyKey,
  }) =>
      client.post('$p/staff-invite', data: {
        'branchWalletId': branchWalletId,
        'phone': phone,
        'role': role,
        'expectedRevision': expectedRevision,
        'invitationId': invitationId,
      }, idempotencyKey: idempotencyKey);

  /// رد الموظف على دعوته (ACCEPT / DECLINE).
  Future<Map<String, dynamic>> staffInvitationRespond({
    required String branchWalletId,
    required String invitationId,
    required int expectedRevision,
    required String decision,
    String? idempotencyKey,
  }) =>
      client.post('$p/staff-invitation-respond', data: {
        'branchWalletId': branchWalletId,
        'invitationId': invitationId,
        'expectedRevision': expectedRevision,
        'decision': decision,
      }, idempotencyKey: idempotencyKey);

  /// إلغاء دعوة من المالك.
  Future<Map<String, dynamic>> staffInvitationCancel({
    required String branchWalletId,
    required String invitationId,
    required int expectedRevision,
    String? idempotencyKey,
  }) =>
      client.post('$p/staff-invitation-cancel', data: {
        'branchWalletId': branchWalletId,
        'invitationId': invitationId,
        'expectedRevision': expectedRevision,
      }, idempotencyKey: idempotencyKey);

  /// مراجعة أهلية حساب لإسناد دور (تقرير فقط — الإسناد يحتاج موافقة الموظف).
  Future<Map<String, dynamic>> staffGrantReview({
    required String branchWalletId,
    required String phone,
    required String role,
  }) =>
      client.post('$p/staff-grant-review', data: {
        'branchWalletId': branchWalletId,
        'phone': phone,
        'role': role,
      });

  /// مراجعة سحب إسناد قبل تنفيذه.
  Future<Map<String, dynamic>> staffRevocationReview({
    required String branchWalletId,
    required String staffUserId,
    required String role,
  }) =>
      client.post('$p/staff-revocation-review', data: {
        'branchWalletId': branchWalletId,
        'staffUserId': staffUserId,
        'role': role,
      });

  /// سحب إسناد موظف (atomic، بإقرار صريح).
  Future<Map<String, dynamic>> removeStaff({
    required String branchWalletId,
    required String staffUserId,
    required String role,
    required String? roleEntryId,
    required bool expectedPrimaryCashier,
    required String idempotencyKey,
  }) =>
      client.post('$p/remove-staff', data: {
        'branchWalletId': branchWalletId,
        'staffUserId': staffUserId,
        'role': role,
        'roleEntryId': roleEntryId,
        'expectedPrimaryCashier': expectedPrimaryCashier,
        'confirmRevocation': true,
      }, idempotencyKey: idempotencyKey);

  /// حالة عملية سحب إسناد.
  Future<Map<String, dynamic>> staffRevocationStatus(String branchWalletId, String key) =>
      client.get('$p/staff-revocation-status', queryParameters: {
        'branchWalletId': branchWalletId,
        'key': key,
      });

  // ================== النقاط والإعلانات ==================
  /// محفظة نقاط المتجر + سجل الحركات (متاجر اليمن حصرياً حالياً).
  Future<Map<String, dynamic>> pointsWallet(String storeId) =>
      client.post('$p/points-wallet', data: {'storeId': storeId});

  /// إعلانات المتجر مع حالة التقديم الفعلية.
  Future<Map<String, dynamic>> adsList(String storeId) =>
      client.post('$p/ads-list', data: {'storeId': storeId});

  /// معاينة شراء نقاط (لا حركة مالية — ترجع quoteToken + idempotencyKey).
  Future<Map<String, dynamic>> pointsBuyReview({required String storeId, required int points}) =>
      client.post('$p/points-buy-review', data: {'storeId': storeId, 'points': points});

  /// تنفيذ شراء النقاط (يُعاد استخدام idempotencyKey من المعاينة).
  Future<Map<String, dynamic>> pointsBuyV1({
    required String storeId,
    required int points,
    required String quoteToken,
    required String idempotencyKey,
  }) =>
      client.post('$p/points-buy-v1', data: {
        'storeId': storeId,
        'points': points,
        'quoteToken': quoteToken,
      }, idempotencyKey: idempotencyKey);

  /// معاينة إنشاء إعلان (استهداف الدولة حصراً؛ مدة 1/3/7/30).
  Future<Map<String, dynamic>> adSaveReview({
    required String storeId,
    required String title,
    required String body,
    required int durationDays,
  }) =>
      client.post('$p/ad-save-review', data: {
        'storeId': storeId,
        'title': title,
        'body': body,
        'scopeType': 'COUNTRY',
        'durationDays': durationDays,
      });

  /// تنفيذ إنشاء الإعلان (يُعاد استخدام idempotencyKey من المعاينة).
  Future<Map<String, dynamic>> adSaveV1({
    required String storeId,
    required String title,
    required String body,
    required int durationDays,
    required String quoteToken,
    required String idempotencyKey,
  }) =>
      client.post('$p/ad-save-v1', data: {
        'storeId': storeId,
        'title': title,
        'body': body,
        'scopeType': 'COUNTRY',
        'durationDays': durationDays,
        'quoteToken': quoteToken,
      }, idempotencyKey: idempotencyKey);

  /// إيقاف إعلان نشط.
  Future<Map<String, dynamic>> adPause({required String id, required String storeId, required String idempotencyKey}) =>
      client.post('$p/ad-pause', data: {'id': id, 'storeId': storeId}, idempotencyKey: idempotencyKey);

  /// حالة عملية نقاط/إعلان (إيصال تاريخي بالمفتاح).
  Future<Map<String, dynamic>> adOperationStatus(String key) =>
      client.get('$p/ad-operation-status', queryParameters: {'key': key});

  // ================== الكوبونات ==================
  /// قائمة كوبونات المتجر (أكواد المحادثات تظهر مموهة).
  Future<Map<String, dynamic>> couponsList(String storeId) =>
      client.post('$p/coupons-list', data: {'storeId': storeId});

  /// إنشاء كود خصم (نسبة أو مبلغ، حدود ومدة اختيارية).
  Future<Map<String, dynamic>> couponSave({
    required String storeId,
    required String code,
    String? title,
    int? discountPercent,
    String? discountAmount,
    String? maxDiscount,
    String? minOrder,
    int? maxUses,
    int? perUserLimit,
    int? expiresDays,
    String? idempotencyKey,
  }) =>
      client.post('$p/coupon-save', data: {
        'storeId': storeId,
        'code': code,
        if (title != null && title.trim().isNotEmpty) 'title': title,
        if (discountPercent != null && discountPercent > 0) 'discountPercent': discountPercent,
        if (discountAmount != null && discountAmount.trim().isNotEmpty) 'discountAmount': discountAmount,
        if (maxDiscount != null && maxDiscount.trim().isNotEmpty) 'maxDiscount': maxDiscount,
        if (minOrder != null && minOrder.trim().isNotEmpty) 'minOrder': minOrder,
        if (maxUses != null && maxUses > 0) 'maxUses': maxUses,
        if (perUserLimit != null && perUserLimit > 0) 'perUserLimit': perUserLimit,
        if (expiresDays != null && expiresDays > 0) 'expiresDays': expiresDays,
      }, idempotencyKey: idempotencyKey);

  /// حذف كوبون (أكواد المحادثات الموثقة لا تُحذف).
  Future<Map<String, dynamic>> couponDelete({required String id, required String storeId, String? idempotencyKey}) =>
      client.post('$p/coupon-delete', data: {'id': id, 'storeId': storeId}, idempotencyKey: idempotencyKey);

  // ================== العروض (مراجعة موقعة ثم كتابة) ==================
  /// قائمة عروض المتجر + إمكانيات الكتابة الحالية.
  Future<Map<String, dynamic>> offersList({required String storeId, String? branchWalletId}) =>
      client.post('$p/offers-list', data: {
        'storeId': storeId,
        if (branchWalletId != null) 'branchWalletId': branchWalletId,
      });

  /// معاينة عرض (SAVE لمنتج واحد أو REMOVE لإيقاف عرض) — ترجع proposal وquoteToken.
  Future<Map<String, dynamic>> offerReview(Map<String, dynamic> request) =>
      client.post('$p/offer-review', data: request);

  /// تنفيذ العرض المعاين — request كما أعادته المعاينة حرفياً.
  Future<Map<String, dynamic>> offerWrite({
    required Map<String, dynamic> request,
    required String quoteToken,
    required String idempotencyKey,
  }) =>
      client.post('$p/offer-write', data: {
        'request': request,
        'quoteToken': quoteToken,
        'confirm': true,
      }, idempotencyKey: idempotencyKey);

  /// حالة عملية عرض.
  Future<Map<String, dynamic>> offerOperationStatus(String key) =>
      client.get('$p/offer-operation-status', queryParameters: {'key': key});

  // ================== فواتير الموردين ==================
  /// مساحة فواتير أمر شراء (orderId) أو فاتورة بعينها (invoiceId).
  Future<Map<String, dynamic>> supplierInvoices({String? orderId, String? invoiceId, String? cursor, String? receiptCursor}) =>
      client.get('$p/supplier-invoices', queryParameters: {
        if (orderId != null) 'orderId': orderId,
        if (invoiceId != null) 'invoiceId': invoiceId,
        if (cursor != null) 'cursor': cursor,
        if (receiptCursor != null) 'receiptCursor': receiptCursor,
      });

  /// حالة عملية فاتورة (issue/review/decide/withdraw).
  Future<Map<String, dynamic>> supplierInvoiceStatus(String key) =>
      client.get('$p/supplier-invoice-status', queryParameters: {'key': key});

  /// إصدار فاتورة من المورد على أمر شراء مقبول ومستلم.
  Future<Map<String, dynamic>> supplierInvoiceIssue({
    required String orderId,
    required String orderReviewHash,
    required String documentRef,
    required String declaredTotal,
    required List<Map<String, dynamic>> lines,
    required String idempotencyKey,
  }) =>
      client.post('$p/supplier-invoice-issue', data: {
        'orderId': orderId,
        'orderReviewHash': orderReviewHash,
        'documentRef': documentRef,
        'declaredTotal': declaredTotal,
        'lines': lines,
      }, idempotencyKey: idempotencyKey);

  /// مراجعة فاتورة من المشتري (SUBMITTED → REVIEWED).
  Future<Map<String, dynamic>> supplierInvoiceReview({
    required String invoiceId,
    required int expectedRevision,
    required String reviewHash,
    required String idempotencyKey,
  }) =>
      client.post('$p/supplier-invoice-review', data: {
        'invoiceId': invoiceId,
        'expectedRevision': expectedRevision,
        'reviewHash': reviewHash,
      }, idempotencyKey: idempotencyKey);

  /// قرار المشتري على فاتورة مراجعة (اعتماد/رفض بسبب).
  Future<Map<String, dynamic>> supplierInvoiceDecide({
    required String invoiceId,
    required int expectedRevision,
    required String reviewHash,
    required bool approve,
    String? reason,
    required String idempotencyKey,
  }) =>
      client.post('$p/supplier-invoice-decide', data: {
        'invoiceId': invoiceId,
        'expectedRevision': expectedRevision,
        'reviewHash': reviewHash,
        'approve': approve,
        'reason': approve ? null : reason,
      }, idempotencyKey: idempotencyKey);

  /// سحب فاتورة من المورد قبل قرار المشتري.
  Future<Map<String, dynamic>> supplierInvoiceWithdraw({
    required String invoiceId,
    required int expectedRevision,
    required String reviewHash,
    required String reason,
    required String idempotencyKey,
  }) =>
      client.post('$p/supplier-invoice-withdraw', data: {
        'invoiceId': invoiceId,
        'expectedRevision': expectedRevision,
        'reviewHash': reviewHash,
        'reason': reason,
      }, idempotencyKey: idempotencyKey);

  /// معاينة سداد فاتورة معتمدة (ترجع quoteToken + idempotencyKey خاصاً بها).
  Future<Map<String, dynamic>> supplierInvoicePaymentReview({
    required String invoiceId,
    required int expectedRevision,
    required String reviewHash,
  }) =>
      client.post('$p/supplier-invoice-payment-review', data: {
        'invoiceId': invoiceId,
        'expectedRevision': expectedRevision,
        'reviewHash': reviewHash,
      });

  /// تنفيذ السداد (مفتاح المعاينة نفسه إلزامي).
  Future<Map<String, dynamic>> supplierInvoicePay({
    required String invoiceId,
    required int expectedRevision,
    required String reviewHash,
    required String quoteToken,
    required String idempotencyKey,
  }) =>
      client.post('$p/supplier-invoice-pay', data: {
        'invoiceId': invoiceId,
        'expectedRevision': expectedRevision,
        'reviewHash': reviewHash,
        'quoteToken': quoteToken,
        'confirmPayment': true,
      }, idempotencyKey: idempotencyKey);

  /// التخلي عن معاينة سداد (يحجز مفتاحها من إعادة الاستخدام).
  Future<Map<String, dynamic>> supplierInvoicePaymentAbandon({
    required String invoiceId,
    required int expectedRevision,
    required String reviewHash,
    required String quoteToken,
    required String idempotencyKey,
  }) =>
      client.post('$p/supplier-invoice-payment-abandon', data: {
        'invoiceId': invoiceId,
        'expectedRevision': expectedRevision,
        'reviewHash': reviewHash,
        'quoteToken': quoteToken,
      }, idempotencyKey: idempotencyKey);

  /// حالة عملية سداد فاتورة.
  Future<Map<String, dynamic>> supplierInvoicePaymentStatus(String key) =>
      client.get('$p/supplier-invoice-payment-status', queryParameters: {'key': key});

  // ================== أوامر الشراء ==================
  /// كتالوج أصناف الاستلام (SKU جاهزة للطلب).
  Future<Map<String, dynamic>> purchaseOrderCatalog(String storeId, String branchWalletId, {String? cursor}) =>
      client.get('$p/purchase-order-catalog', queryParameters: {
        'storeId': storeId,
        'branchWalletId': branchWalletId,
        if (cursor != null) 'cursor': cursor,
      });

  /// البحث عن مركز مورد بالهاتف (نفس البلد والعملة) — ثلاثة حقول حرفياً.
  Future<Map<String, dynamic>> purchaseOrderSupplierLookup({
    required String storeId,
    required String branchWalletId,
    required String phone,
  }) =>
      client.post('$p/purchase-order-supplier-lookup', data: {
        'storeId': storeId,
        'branchWalletId': branchWalletId,
        'phone': phone,
      });

  /// أوامر الشراء: بمتجر استلام، أو كمورد بمركزي، أو أمر بعينه.
  Future<Map<String, dynamic>> purchaseOrders({
    String? storeId,
    String? branchWalletId,
    String? supplierHqWalletId,
    String? orderId,
    String? cursor,
  }) =>
      client.get('$p/purchase-orders', queryParameters: {
        if (storeId != null) 'storeId': storeId,
        if (branchWalletId != null) 'branchWalletId': branchWalletId,
        if (supplierHqWalletId != null) 'supplierHqWalletId': supplierHqWalletId,
        if (orderId != null) 'orderId': orderId,
        if (cursor != null) 'cursor': cursor,
      });

  /// حالة عملية أمر شراء.
  Future<Map<String, dynamic>> purchaseOrderStatus(String key) =>
      client.get('$p/purchase-order-status', queryParameters: {'key': key});

  /// إنشاء مسودة أمر شراء.
  Future<Map<String, dynamic>> purchaseOrderCreate({
    required String storeId,
    required String branchWalletId,
    required String currency,
    required String supplierHqWalletId,
    required String? note,
    required List<Map<String, dynamic>> lines,
    required String idempotencyKey,
  }) =>
      client.post('$p/purchase-order-create', data: {
        'storeId': storeId,
        'branchWalletId': branchWalletId,
        'currency': currency,
        'supplierHqWalletId': supplierHqWalletId,
        'note': note,
        'lines': lines,
      }, idempotencyKey: idempotencyKey);

  /// تعديل مسودة أمر شراء (DRAFT/REVIEWED).
  Future<Map<String, dynamic>> purchaseOrderUpdate({
    required String orderId,
    required int expectedRevision,
    required String supplierHqWalletId,
    required String? note,
    required List<Map<String, dynamic>> lines,
    required String idempotencyKey,
  }) =>
      client.post('$p/purchase-order-update', data: {
        'orderId': orderId,
        'expectedRevision': expectedRevision,
        'supplierHqWalletId': supplierHqWalletId,
        'note': note,
        'lines': lines,
      }, idempotencyKey: idempotencyKey);

  /// مراجعة مسودة (تثبت بصمة reviewHash للاعتماد لاحقاً).
  Future<Map<String, dynamic>> purchaseOrderReview({
    required String orderId,
    required int expectedRevision,
    required String idempotencyKey,
  }) =>
      client.post('$p/purchase-order-review', data: {
        'orderId': orderId,
        'expectedRevision': expectedRevision,
      }, idempotencyKey: idempotencyKey);

  /// رفع الأمر للمورد.
  Future<Map<String, dynamic>> purchaseOrderSubmit({
    required String orderId,
    required int expectedRevision,
    required String reviewHash,
    required String idempotencyKey,
  }) =>
      client.post('$p/purchase-order-submit', data: {
        'orderId': orderId,
        'expectedRevision': expectedRevision,
        'reviewHash': reviewHash,
      }, idempotencyKey: idempotencyKey);

  /// قرار المورد على أمر مرفوع.
  Future<Map<String, dynamic>> purchaseOrderDecide({
    required String orderId,
    required int expectedRevision,
    required String reviewHash,
    required bool accept,
    required String idempotencyKey,
  }) =>
      client.post('$p/purchase-order-decide', data: {
        'orderId': orderId,
        'expectedRevision': expectedRevision,
        'reviewHash': reviewHash,
        'accept': accept,
      }, idempotencyKey: idempotencyKey);

  /// تسجيل استلام بضاعة فعلي (بإيصال مستند).
  Future<Map<String, dynamic>> purchaseOrderReceive({
    required String orderId,
    required int expectedRevision,
    required String reviewHash,
    required String documentRef,
    required List<Map<String, dynamic>> lines,
    required String idempotencyKey,
  }) =>
      client.post('$p/purchase-order-receive', data: {
        'orderId': orderId,
        'expectedRevision': expectedRevision,
        'reviewHash': reviewHash,
        'documentRef': documentRef,
        'physicalReceiptConfirmed': true,
        'lines': lines,
      }, idempotencyKey: idempotencyKey);

  /// إلغاء أمر شراء (قبل/بعد الترفيع بحسب الحالة).
  Future<Map<String, dynamic>> purchaseOrderCancel({
    required String orderId,
    required int expectedRevision,
    required String idempotencyKey,
  }) =>
      client.post('$p/purchase-order-cancel', data: {
        'orderId': orderId,
        'expectedRevision': expectedRevision,
      }, idempotencyKey: idempotencyKey);

  // ================== التوريد المالي ==================
  /// مساحة التوريد: مسارات الفروع المؤهلة + الطلبات الحالية.
  Future<Map<String, dynamic>> branchSupplyWorkspace({String? requestId, String? cursor}) =>
      client.get('$p/branch-supply-workspace', queryParameters: {
        if (requestId != null) 'requestId': requestId,
        if (cursor != null) 'cursor': cursor,
      });

  /// حالة عملية طلب توريد.
  Future<Map<String, dynamic>> requestSupplyStatus(String key) =>
      client.get('$p/request-supply-status', queryParameters: {'key': key});

  /// حالة عملية قرار توريد.
  Future<Map<String, dynamic>> resolveSupplyStatus(String key) =>
      client.get('$p/resolve-supply-status', queryParameters: {'key': key});

  /// طلب توريد من الفرع للمركز (لا حركة مالية قبل موافقة مدير الصندوق).
  Future<Map<String, dynamic>> requestSupply({
    required String branchWalletId,
    required String hqWalletId,
    required String currency,
    required String amount,
    required String? note,
    required String idempotencyKey,
  }) =>
      client.post('$p/request-supply', data: {
        'branchWalletId': branchWalletId,
        'hqWalletId': hqWalletId,
        'currency': currency,
        'amount': amount,
        'note': note,
      }, idempotencyKey: idempotencyKey);

  /// قرار مدير صندوق الفرع على طلب توريد (المعتمدة v2).
  Future<Map<String, dynamic>> resolveSupplyV2({
    required String requestId,
    required String branchWalletId,
    required String hqWalletId,
    required String currency,
    required String amount,
    required bool approve,
    required String idempotencyKey,
  }) =>
      client.post('$p/resolve-supply-v2', data: {
        'requestId': requestId,
        'branchWalletId': branchWalletId,
        'hqWalletId': hqWalletId,
        'currency': currency,
        'amount': amount,
        'approve': approve,
      }, idempotencyKey: idempotencyKey);

  /// إبطال نية توريد غير مؤكدة (مفتاح بنمط supply-48hex حصراً).
  Future<Map<String, dynamic>> voidSupplyIntent({
    required String action,
    required String requestHash,
    String? idempotencyKey,
  }) =>
      client.post('$p/void-supply-intent', data: {
        'action': action,
        'requestHash': requestHash,
      }, idempotencyKey: idempotencyKey ?? supplyIntentKey());

  // ================== المخزون: المواقع والجرد والتوزيع ==================
  /// سجل مواقع المخزون للمتجر.
  Future<Map<String, dynamic>> inventoryLocations(String storeId, String branchWalletId) =>
      client.get('$p/inventory-locations', queryParameters: {
        'storeId': storeId,
        'branchWalletId': branchWalletId,
      });

  /// حالة عملية موقع/جرد.
  Future<Map<String, dynamic>> inventoryLocationStatus(String key) =>
      client.get('$p/inventory-location-status', queryParameters: {'key': key});

  /// لقطة جرد (أرصدة موثقة قبل العد).
  Future<Map<String, dynamic>> inventoryStocktakeSnapshot({
    required String storeId,
    required String branchWalletId,
    required List<String> productIds,
  }) =>
      client.post('$p/inventory-stocktake-snapshot', data: {
        'storeId': storeId,
        'branchWalletId': branchWalletId,
        'productIds': productIds,
      });

  /// قائمة الجرود أو تفصيل جرد بعينه.
  Future<Map<String, dynamic>> inventoryStocktakes({
    required String storeId,
    required String branchWalletId,
    String? stocktakeId,
    String? cursor,
  }) =>
      client.get('$p/inventory-stocktakes', queryParameters: {
        'storeId': storeId,
        'branchWalletId': branchWalletId,
        if (stocktakeId != null) 'stocktakeId': stocktakeId,
        if (cursor != null) 'cursor': cursor,
      });

  /// إنشاء موقع مخزون (WAREHOUSE/STOCKROOM/SALES_FLOOR/OTHER).
  Future<Map<String, dynamic>> inventoryLocationCreate({
    required String storeId,
    required String branchWalletId,
    required String expectedRegistryHash,
    required String name,
    required String kind,
    required String? note,
    required String idempotencyKey,
  }) =>
      client.post('$p/inventory-location-create', data: {
        'storeId': storeId,
        'branchWalletId': branchWalletId,
        'expectedRegistryHash': expectedRegistryHash,
        'name': name,
        'kind': kind,
        'note': note,
        'active': true,
      }, idempotencyKey: idempotencyKey);

  /// تحديث موقع (تعطيل/تفعيل/تسمية) بمراجعة السجل.
  Future<Map<String, dynamic>> inventoryLocationUpdate({
    required String storeId,
    required String branchWalletId,
    required String expectedRegistryHash,
    required String locationId,
    required int expectedRevision,
    required String name,
    required String kind,
    required String? note,
    required bool active,
    required String idempotencyKey,
  }) =>
      client.post('$p/inventory-location-update', data: {
        'storeId': storeId,
        'branchWalletId': branchWalletId,
        'expectedRegistryHash': expectedRegistryHash,
        'locationId': locationId,
        'expectedRevision': expectedRevision,
        'name': name,
        'kind': kind,
        'note': note,
        'active': active,
      }, idempotencyKey: idempotencyKey);

  /// تسجيل جرد فعلي (أعداد لكل صنف/تشكيلة في كل موقع نشط).
  Future<Map<String, dynamic>> inventoryStocktakeCreate({
    required String storeId,
    required String branchWalletId,
    required List<String> productIds,
    required String expectedSnapshotHash,
    required List<Map<String, dynamic>> counts,
    required String evidenceRef,
    required String idempotencyKey,
  }) =>
      client.post('$p/inventory-stocktake-create', data: {
        'storeId': storeId,
        'branchWalletId': branchWalletId,
        'productIds': productIds,
        'expectedSnapshotHash': expectedSnapshotHash,
        'counts': counts,
        'evidenceRef': evidenceRef,
        'allPhysicalLocationsCounted': true,
      }, idempotencyKey: idempotencyKey);

  /// اعتماد جرد (DRAFT → REVIEWED) بعد تطابق الأرصدة.
  Future<Map<String, dynamic>> inventoryStocktakeReview({
    required String storeId,
    required String branchWalletId,
    required String stocktakeId,
    required int expectedRevision,
    required String expectedSnapshotHash,
    required String idempotencyKey,
  }) =>
      client.post('$p/inventory-stocktake-review', data: {
        'storeId': storeId,
        'branchWalletId': branchWalletId,
        'stocktakeId': stocktakeId,
        'expectedRevision': expectedRevision,
        'expectedSnapshotHash': expectedSnapshotHash,
      }, idempotencyKey: idempotencyKey);

  /// إلغاء جرد مسودة.
  Future<Map<String, dynamic>> inventoryStocktakeCancel({
    required String storeId,
    required String branchWalletId,
    required String stocktakeId,
    required int expectedRevision,
    required String expectedSnapshotHash,
    required String idempotencyKey,
  }) =>
      client.post('$p/inventory-stocktake-cancel', data: {
        'storeId': storeId,
        'branchWalletId': branchWalletId,
        'stocktakeId': stocktakeId,
        'expectedRevision': expectedRevision,
        'expectedSnapshotHash': expectedSnapshotHash,
      }, idempotencyKey: idempotencyKey);

  /// قائمة توزيعات المخزون على المواقع (أو توزيع صنف بعينه).
  Future<Map<String, dynamic>> inventoryAllocations({
    required String storeId,
    required String branchWalletId,
    String? productId,
    String? cursor,
  }) =>
      client.get('$p/inventory-allocations', queryParameters: {
        'storeId': storeId,
        'branchWalletId': branchWalletId,
        if (productId != null) 'productId': productId,
        if (cursor != null) 'cursor': cursor,
      });

  /// حالة عملية توزيع مخزون.
  Future<Map<String, dynamic>> inventoryAllocationStatus(String key) =>
      client.get('$p/inventory-allocation-status', queryParameters: {'key': key});

  /// تفعيل توزيع صنف على المواقع (من جرد مراجَع).
  Future<Map<String, dynamic>> inventoryAllocationActivate({
    required String storeId,
    required String branchWalletId,
    required String productId,
    required String stocktakeId,
    required int expectedStocktakeRevision,
    required String expectedSnapshotHash,
    required String idempotencyKey,
  }) =>
      client.post('$p/inventory-allocation-activate', data: {
        'storeId': storeId,
        'branchWalletId': branchWalletId,
        'productId': productId,
        'stocktakeId': stocktakeId,
        'expectedStocktakeRevision': expectedStocktakeRevision,
        'expectedSnapshotHash': expectedSnapshotHash,
        'physicalCountsConfirmed': true,
      }, idempotencyKey: idempotencyKey);

  /// نقل كمية بين موقعين لصنف موزع.
  Future<Map<String, dynamic>> inventoryAllocationTransfer({
    required String storeId,
    required String branchWalletId,
    required String productId,
    required String? variantId,
    required String sourceLocationId,
    required String destinationLocationId,
    required int quantitySteps,
    required String documentRef,
    required int expectedAllocationRevision,
    required String expectedAllocationHash,
    required String idempotencyKey,
  }) =>
      client.post('$p/inventory-allocation-transfer', data: {
        'storeId': storeId,
        'branchWalletId': branchWalletId,
        'productId': productId,
        'variantId': variantId,
        'sourceLocationId': sourceLocationId,
        'destinationLocationId': destinationLocationId,
        'quantitySteps': quantitySteps,
        'documentRef': documentRef,
        'expectedAllocationRevision': expectedAllocationRevision,
        'expectedAllocationHash': expectedAllocationHash,
        'physicalTransferConfirmed': true,
      }, idempotencyKey: idempotencyKey);

  /// إيقاف تتبع توزيع صنف.
  Future<Map<String, dynamic>> inventoryAllocationRelease({
    required String storeId,
    required String branchWalletId,
    required String productId,
    required int expectedAllocationRevision,
    required String expectedAllocationHash,
    required String reason,
    required String idempotencyKey,
  }) =>
      client.post('$p/inventory-allocation-release', data: {
        'storeId': storeId,
        'branchWalletId': branchWalletId,
        'productId': productId,
        'expectedAllocationRevision': expectedAllocationRevision,
        'expectedAllocationHash': expectedAllocationHash,
        'confirmTrackingRelease': true,
        'reason': reason,
      }, idempotencyKey: idempotencyKey);

  // ================== الفروع ==================
  /// فتح فرع جديد تحت مركز قائم (تأثيره ذري كامل).
  Future<Map<String, dynamic>> createBranch({
    required String hqWalletId,
    required String activityType,
    required String countryCode,
    String? city,
    String? street,
    String? branchName,
    String? idempotencyKey,
  }) =>
      client.post('$p/create-branch', data: {
        'hqWalletId': hqWalletId,
        'activityType': activityType,
        'countryCode': countryCode,
        if (city != null) 'city': city,
        if (street != null) 'street': street,
        if (branchName != null) 'branchName': branchName,
      }, idempotencyKey: idempotencyKey);

  // ================== خصم المحادثة ==================
  /// إنشاء خصم شخصي موثق لزبون (سعر خاص عبر الدردشة).
  Future<Map<String, dynamic>> chatDiscountCreate({
    required String storeId,
    required String customerId,
    required String currency,
    required String amount,
    required String idempotencyKey,
  }) =>
      client.post('$p/chat-discount-create', data: {
        'storeId': storeId,
        'customerId': customerId,
        'currency': currency,
        'amount': amount,
      }, idempotencyKey: idempotencyKey);

  /// إلغاء خصم محادثة غير مستعمل.
  Future<Map<String, dynamic>> chatDiscountRevoke({
    required String storeId,
    required String customerId,
    required String couponId,
    required String currency,
    required String idempotencyKey,
  }) =>
      client.post('$p/chat-discount-revoke', data: {
        'storeId': storeId,
        'customerId': customerId,
        'couponId': couponId,
        'currency': currency,
      }, idempotencyKey: idempotencyKey);

  /// حالة عملية خصم محادثة.
  Future<Map<String, dynamic>> chatDiscountOperationStatus(String key) =>
      client.get('$p/chat-discount-operation-status', queryParameters: {'key': key});

  // ================== المال: الاسترداد والتغذية والتقارير ==================
  /// طلب تحصيل/استرداد من زبون (يتطلب موافقته الصريحة).
  Future<Map<String, dynamic>> requestRefund({
    required String branchWalletId,
    required String customerPhone,
    required String amount,
    String? note,
    String? idempotencyKey,
  }) =>
      client.post('$p/request-refund', data: {
        'branchWalletId': branchWalletId,
        'customerPhone': customerPhone,
        'amount': amount,
        if (note != null && note.trim().isNotEmpty) 'note': note,
      }, idempotencyKey: idempotencyKey);

  /// طلبات الاسترداد الصادرة من فروعي.
  Future<Map<String, dynamic>> refundRequests() => client.get('$p/refund-requests');

  /// تغذية جيب مستخدم من فرع (الفرع يدفع من رصيده).
  Future<Map<String, dynamic>> fundUser({
    required String branchWalletId,
    required String toPocketId,
    required String amount,
    String? note,
    required String idempotencyKey,
  }) =>
      client.post('$p/fund-user', data: {
        'branchWalletId': branchWalletId,
        'toPocketId': toPocketId,
        'amount': amount,
        if (note != null && note.trim().isNotEmpty) 'note': note,
      }, idempotencyKey: idempotencyKey);

  /// التقارير الرقابية للمعادلتين (مبيعات رقمية/نقد معلق/مورد للمركز).
  Future<Map<String, dynamic>> reports() => client.get('$p/reports');

  // ================== أدوات مشتركة ==================
  /// مفتاح عملية جديد (UUID) لطلبات الكتابة المالية.
  static String newKey() => ApiClient.generateIdempotencyKey();
}
