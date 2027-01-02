// ============================================================
// A2Z HORIZON — واجهة العملات المالية للعميل (وحدة المالية والخدمات)
// كل مسارات الوحدة في ملف واحد: فواتير، الأسرة، الدفعات الدورية،
// تقسيم الفواتير، الضمان، النزاعات، رمز الاسترداد + معايناته، الجلسات،
// نوايا الإيداع، التحويل الشخصي p2p، عرض الصرف، محادثة المتاجر، القسائم.
// المصدر: مسارات الخادم bills/family/recurring/split-bill/escrow/disputes/
// cash-code/cash-code-inspection/finance/auth/tx/wallet — أسماء الحقول
// مطابقة تماماً لـ requireFields في المعالجات الخادمية.
// ============================================================
import 'dart:convert';

import '../../core/network/api_client.dart';

// ==================== مساعدات قراءة استجابات الخادم ====================
// (نفس دلالات serverRows/serverText/serverMoney في server_market_view)

/// حوّل قيمة قائمة من الخادم إلى قائمة خرائط نصية آمنة.
List<Map<String, dynamic>> serverRows(dynamic value) => value is List
    ? value.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList()
    : <Map<String, dynamic>>[];

/// نص آمن من صف الخادم (يسقط إلى سلسلة فارغة).
String serverText(Map<String, dynamic> row, String key) => row[key]?.toString() ?? '';

/// مبلغ من الخادم كسلسلة نصية مع قصّ الأصفار الزائدة.
String serverMoney(dynamic value) {
  final text = value?.toString() ?? '—';
  return text.contains('.')
      ? text.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '')
      : text;
}

/// تفكيك JSON مخزّن كسلسلة (أو تمرير القيمة كما هي).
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

/// تاريخ ISO من الخادم → عرض قصير (yyyy-MM-dd HH:mm) بالتوقيت كما ورد.
String serverDate(String iso) {
  final d = DateTime.tryParse(iso);
  if (d == null) return iso;
  String two(int v) => v.toString().padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
}

/// عملات A2Z المدعومة (YER/SAR/USD + بقية عملات الخادم المدعومة).
const List<String> kFinCurrencies = ['YER', 'SAR', 'USD', 'AED', 'EGP'];

/// علاقات القرابة المسموحة في خدمة الأسرة (مطابقة لقائمة الخادم).
const List<String> kFamilyRelations = ['أخ', 'أخت', 'ابن', 'ابنة', 'زوجة', 'أب', 'أم'];

/// أسباب النزاع المسموحة (مطابقة لقائمة الخادم).
const Map<String, String> kDisputeReasons = {
  'AMOUNT_ISSUE': 'خلل في المبلغ',
  'DUPLICATE_CHARGE': 'خصم مكرر',
  'DELIVERY_ISSUE': 'مشكلة توصيل',
  'SERVICE_ISSUE': 'مشكلة في الخدمة',
  'UNRECOGNIZED': 'عملية غير معروفة',
  'OTHER': 'سبب آخر',
};

/// أنواع موضوع النزاع.
const Map<String, String> kDisputeSubjects = {
  'ORDER': 'طلب',
  'JOURNAL': 'قيد محاسبي',
  'POS_RECEIPT': 'إيصال نقطة بيع',
};

/// أسباب طلب إغلاق الحساب (مطابقة لقائمة الخادم).
const Map<String, String> kClosureReasons = {
  'NO_NEED': 'لا حاجة له',
  'BAD_EXPERIENCE': 'تجربة سيئة',
  'PRIVACY': 'الخصوصية',
  'FEES_HIGH': 'الرسوم مرتفعة',
  'SERVICES_MISSING': 'خدمات ناقصة',
  'DUPLICATE_ACCOUNT': 'حساب مكرر',
  'SWITCHED_APP': 'انتقلت لتطبيق آخر',
  'OTHER': 'سبب آخر',
};

/// نوع عرض حالة عمليات الخادم كاملة.
typedef FinResponse = Map<String, dynamic>;

/// إدارة استدعاءات API وحدة المالية — كل الأغلفة هنا.
class CustomerFinApi {
  CustomerFinApi._();
  static final ApiClient api = ApiClient.instance;

  // ==================== الفواتير (bills) ====================

  /// GET /bills/providers — دليل مزودي الخدمة النشطين + استخدامي.
  static Future<FinResponse> billProviders() => api.get('/bills/providers');

  /// GET /bills/my-bills — سجل الفواتير التاريخية (حتى 50).
  static Future<FinResponse> myBills() => api.get('/bills/my-bills');

  /// GET /bills/favorites — حساباتي المفضلة.
  static Future<FinResponse> billFavorites() => api.get('/bills/favorites');

  /// POST /bills/fav-add — إضافة حساب مفضل {providerId, accountNumber, label?}.
  static Future<FinResponse> billFavAdd({
    required String providerId,
    required String accountNumber,
    String? label,
  }) {
    final data = <String, dynamic>{
      'providerId': providerId,
      'accountNumber': accountNumber,
      if (label != null && label.trim().isNotEmpty) 'label': label.trim(),
    };
    return api.post('/bills/fav-add', data: data);
  }

  /// POST /bills/fav-remove — حذف مفضلة {id}.
  static Future<FinResponse> billFavRemove(String id) =>
      api.post('/bills/fav-remove', data: {'id': id});

  // ==================== الأسرة (family) ====================

  /// GET /family/groups — مجموعاتي وأعضاؤها + أسعار المخاطر.
  static Future<FinResponse> familyGroups() => api.get('/family/groups');

  /// POST /family/create-group — إنشاء مجموعة {name}.
  static Future<FinResponse> familyCreateGroup(String name,
          {String? idempotencyKey}) =>
      api.post('/family/create-group', data: {'name': name}, idempotencyKey: idempotencyKey);

  /// POST /family/add-member — دعوة عضو مسجل موثق.
  static Future<FinResponse> familyAddMember({
    required String groupId,
    required String phone,
    String? relationship,
    String? reinviteMembershipId,
    String? expectedInvitedAt,
    String? idempotencyKey,
  }) {
    final data = <String, dynamic>{
      'groupId': groupId,
      'phone': phone,
      if (relationship != null && relationship.isNotEmpty) 'relationship': relationship,
      if (reinviteMembershipId != null) 'reinviteMembershipId': reinviteMembershipId,
      if (expectedInvitedAt != null) 'expectedInvitedAt': expectedInvitedAt,
    };
    return api.post('/family/add-member', data: data, idempotencyKey: idempotencyKey);
  }

  /// POST /family/accept-invite | decline-invite | confirm-membership | leave-group.
  static Future<FinResponse> familyRespond({
    required String action,
    required String groupId,
    required String membershipId,
    required String expectedInvitedAt,
    String? idempotencyKey,
  }) {
    const allowed = ['accept-invite', 'decline-invite', 'confirm-membership', 'leave-group'];
    assert(allowed.contains(action), 'action غير مدعوم: $action');
    return api.post('/family/$action',
        data: {
          'groupId': groupId,
          'membershipId': membershipId,
          'expectedInvitedAt': expectedInvitedAt,
        },
        idempotencyKey: idempotencyKey);
  }

  /// POST /family/fund-review — معاينة تغذية عضو (بدون reviewToken).
  static Future<FinResponse> familyFundReview({
    required String groupId,
    required String membershipId,
    required String memberUserId,
    required String fromPocketId,
    required String toPocketId,
    required String currency,
    required String amount,
    required String expectedInvitedAt,
  }) {
    return api.post('/family/fund-review', data: {
      'groupId': groupId,
      'membershipId': membershipId,
      'memberUserId': memberUserId,
      'fromPocketId': fromPocketId,
      'toPocketId': toPocketId,
      'currency': currency,
      'amount': amount,
      'expectedInvitedAt': expectedInvitedAt,
    });
  }

  /// POST /family/fund — تنفيذ التغذية بمعاينة موقعة.
  static Future<FinResponse> familyFund({
    required String groupId,
    required String membershipId,
    required String memberUserId,
    required String fromPocketId,
    required String toPocketId,
    required String currency,
    required String amount,
    required String expectedInvitedAt,
    required String reviewToken,
    String? idempotencyKey,
  }) {
    return api.post('/family/fund',
        data: {
          'groupId': groupId,
          'membershipId': membershipId,
          'memberUserId': memberUserId,
          'fromPocketId': fromPocketId,
          'toPocketId': toPocketId,
          'currency': currency,
          'amount': amount,
          'expectedInvitedAt': expectedInvitedAt,
          'reviewToken': reviewToken,
        },
        idempotencyKey: idempotencyKey);
  }

  /// POST /family/withdrawal-review — معاينة طلب سحب (من جيب العضو إلى جيب رب الأسرة).
  static Future<FinResponse> familyWithdrawalReview({
    required String groupId,
    required String membershipId,
    required String memberUserId,
    required String fromPocketId,
    required String toPocketId,
    required String currency,
    required String amount,
    required String expectedInvitedAt,
  }) {
    return api.post('/family/withdrawal-review', data: {
      'groupId': groupId,
      'membershipId': membershipId,
      'memberUserId': memberUserId,
      'fromPocketId': fromPocketId,
      'toPocketId': toPocketId,
      'currency': currency,
      'amount': amount,
      'expectedInvitedAt': expectedInvitedAt,
    });
  }

  /// POST /family/withdrawal-request — إنشاء طلب السحب (PENDING حتى قرار العضو).
  static Future<FinResponse> familyWithdrawalRequest({
    required String groupId,
    required String membershipId,
    required String memberUserId,
    required String fromPocketId,
    required String toPocketId,
    required String currency,
    required String amount,
    required String expectedInvitedAt,
    required String reviewToken,
    String? idempotencyKey,
  }) {
    return api.post('/family/withdrawal-request',
        data: {
          'groupId': groupId,
          'membershipId': membershipId,
          'memberUserId': memberUserId,
          'fromPocketId': fromPocketId,
          'toPocketId': toPocketId,
          'currency': currency,
          'amount': amount,
          'expectedInvitedAt': expectedInvitedAt,
          'reviewToken': reviewToken,
        },
        idempotencyKey: idempotencyKey);
  }

  /// GET /family/withdrawal-inbox — صندوق طلبات السحب الخاصة بي.
  static Future<FinResponse> familyWithdrawalInbox() =>
      api.get('/family/withdrawal-inbox');

  /// GET /family/withdrawal-status?requestId= — حالة طلب واحد.
  static Future<FinResponse> familyWithdrawalStatus(String requestId) =>
      api.get('/family/withdrawal-status', queryParameters: {'requestId': requestId});

  /// POST /family/withdrawal-respond — قرار العضو (ACKNOWLEDGED/DECLINED) أو إلغاء الرب (CANCELLED).
  static Future<FinResponse> familyWithdrawalRespond({
    required String requestId,
    required String decision,
    required String expectedHash,
    String? idempotencyKey,
  }) {
    return api.post('/family/withdrawal-respond',
        data: {
          'requestId': requestId,
          'decision': decision,
          'expectedHash': expectedHash,
        },
        idempotencyKey: idempotencyKey);
  }

  /// GET /family/operation-status?key= — إيصال تاريخي لعملية أسرة.
  static Future<FinResponse> familyOperationStatus(String key) =>
      api.get('/family/operation-status', queryParameters: {'key': key});

  // ==================== الدفعات الدورية (recurring) ====================

  /// GET /recurring/list — تعليماتي الدورية (صفحات بمؤشر).
  static Future<FinResponse> recurringList({String? cursor}) => api.get('/recurring/list',
      queryParameters: cursor == null ? null : {'cursor': cursor});

  /// GET /recurring/detail?instructionId= — تعليمة + دفعاتها.
  static Future<FinResponse> recurringDetail(String instructionId, {String? cursor}) =>
      api.get('/recurring/detail',
          queryParameters: {
            'instructionId': instructionId,
            if (cursor != null) 'cursor': cursor,
          });

  /// POST /recurring/create-review — معاينة إنشاء تعليمة.
  static Future<FinResponse> recurringCreateReview({
    required String sourcePocketId,
    required String targetPocketId,
    required String payeePhone,
    required String currency,
    required String amount,
    required String title,
    required String cadence, // WEEKLY | MONTHLY
    required String anchorAt,
  }) {
    return api.post('/recurring/create-review', data: {
      'sourcePocketId': sourcePocketId,
      'targetPocketId': targetPocketId,
      'payeePhone': payeePhone,
      'currency': currency,
      'amount': amount,
      'title': title,
      'cadence': cadence,
      'anchorAt': anchorAt,
    });
  }

  /// POST /recurring/create — إنشاء التعليمة (confirmCreation + reviewToken).
  static Future<FinResponse> recurringCreate({
    required String sourcePocketId,
    required String targetPocketId,
    required String payeePhone,
    required String currency,
    required String amount,
    required String title,
    required String cadence,
    required String anchorAt,
    required String reviewToken,
    String? idempotencyKey,
  }) {
    return api.post('/recurring/create',
        data: {
          'sourcePocketId': sourcePocketId,
          'targetPocketId': targetPocketId,
          'payeePhone': payeePhone,
          'currency': currency,
          'amount': amount,
          'title': title,
          'cadence': cadence,
          'anchorAt': anchorAt,
          'reviewToken': reviewToken,
          'confirmCreation': true,
        },
        idempotencyKey: idempotencyKey);
  }

  /// POST /recurring/pause | resume | cancel — {instructionId, expectedRevision}.
  static Future<FinResponse> recurringLifecycle({
    required String action,
    required String instructionId,
    required int expectedRevision,
    String? idempotencyKey,
  }) {
    const allowed = ['pause', 'resume', 'cancel'];
    assert(allowed.contains(action), 'action غير مدعوم: $action');
    return api.post('/recurring/$action',
        data: {
          'instructionId': instructionId,
          'expectedRevision': expectedRevision,
        },
        idempotencyKey: idempotencyKey);
  }

  /// POST /recurring/skip — تجاوز الدفعة المستحقة الحالية.
  static Future<FinResponse> recurringSkip({
    required String instructionId,
    required int expectedRevision,
    required int occurrenceIndex,
    required String dueAt,
    String? idempotencyKey,
  }) {
    return api.post('/recurring/skip',
        data: {
          'instructionId': instructionId,
          'expectedRevision': expectedRevision,
          'occurrenceIndex': occurrenceIndex,
          'dueAt': dueAt,
        },
        idempotencyKey: idempotencyKey);
  }

  /// POST /recurring/pay-review — معاينة سداد الدفعة المستحقة.
  static Future<FinResponse> recurringPayReview({
    required String instructionId,
    required int expectedRevision,
    required int occurrenceIndex,
    required String dueAt,
  }) {
    return api.post('/recurring/pay-review', data: {
      'instructionId': instructionId,
      'expectedRevision': expectedRevision,
      'occurrenceIndex': occurrenceIndex,
      'dueAt': dueAt,
    });
  }

  /// POST /recurring/pay — سداد الدفعة الحالية بمعاينة موقعة.
  static Future<FinResponse> recurringPay({
    required String instructionId,
    required int expectedRevision,
    required int occurrenceIndex,
    required String dueAt,
    required String reviewToken,
    String? idempotencyKey,
  }) {
    return api.post('/recurring/pay',
        data: {
          'instructionId': instructionId,
          'expectedRevision': expectedRevision,
          'occurrenceIndex': occurrenceIndex,
          'dueAt': dueAt,
          'reviewToken': reviewToken,
          'confirmPayment': true,
        },
        idempotencyKey: idempotencyKey);
  }

  /// GET /recurring/operation-status?key=.
  static Future<FinResponse> recurringOperationStatus(String key) =>
      api.get('/recurring/operation-status', queryParameters: {'key': key});

  // ==================== تقسيم الفواتير (split-bill) ====================

  /// GET /split-bill/list — فواتيري (كمنشئ) + حصصي (كمشارك).
  static Future<FinResponse> splitList({String? ownedAfter, String? incomingAfter}) =>
      api.get('/split-bill/list', queryParameters: {
        if (ownedAfter != null) 'ownedAfter': ownedAfter,
        if (incomingAfter != null) 'incomingAfter': incomingAfter,
      });

  /// GET /split-bill/detail?billId=.
  static Future<FinResponse> splitDetail(String billId) =>
      api.get('/split-bill/detail', queryParameters: {'billId': billId});

  /// POST /split-bill/create-review — معاينة إنشاء فاتورة مشتركة.
  static Future<FinResponse> splitCreateReview({
    required String destinationPocketId,
    required String currency,
    required String title,
    required String totalAmount,
    required String creatorShareAmount,
    required int durationDays,
    required List<Map<String, dynamic>> participants, // {phone, amount}
  }) {
    return api.post('/split-bill/create-review', data: {
      'destinationPocketId': destinationPocketId,
      'currency': currency,
      'title': title,
      'totalAmount': totalAmount,
      'creatorShareAmount': creatorShareAmount,
      'durationDays': durationDays,
      'participants': participants,
    });
  }

  /// POST /split-bill/create — إنشاء الفاتورة (confirmCreation + reviewToken).
  static Future<FinResponse> splitCreate({
    required String destinationPocketId,
    required String currency,
    required String title,
    required String totalAmount,
    required String creatorShareAmount,
    required int durationDays,
    required List<Map<String, dynamic>> participants,
    required String reviewToken,
    String? idempotencyKey,
  }) {
    return api.post('/split-bill/create',
        data: {
          'destinationPocketId': destinationPocketId,
          'currency': currency,
          'title': title,
          'totalAmount': totalAmount,
          'creatorShareAmount': creatorShareAmount,
          'durationDays': durationDays,
          'participants': participants,
          'reviewToken': reviewToken,
          'confirmCreation': true,
        },
        idempotencyKey: idempotencyKey);
  }

  /// POST /split-bill/collection-create-review — معاينة طلب سداد فردي/جماعي.
  static Future<FinResponse> splitCollectionReview({
    required String kind, // SINGLE | GROUP
    required String destinationPocketId,
    required String currency,
    required String title,
    required String amountPerRecipient,
    required int durationDays,
    required List<String> recipientPhones,
  }) {
    return api.post('/split-bill/collection-create-review', data: {
      'kind': kind,
      'destinationPocketId': destinationPocketId,
      'currency': currency,
      'title': title,
      'amountPerRecipient': amountPerRecipient,
      'durationDays': durationDays,
      'recipientPhones': recipientPhones,
    });
  }

  /// POST /split-bill/collection-create — إنشاء طلب السداد.
  static Future<FinResponse> splitCollectionCreate({
    required String kind,
    required String destinationPocketId,
    required String currency,
    required String title,
    required String amountPerRecipient,
    required int durationDays,
    required List<String> recipientPhones,
    required String reviewToken,
    String? idempotencyKey,
  }) {
    return api.post('/split-bill/collection-create',
        data: {
          'kind': kind,
          'destinationPocketId': destinationPocketId,
          'currency': currency,
          'title': title,
          'amountPerRecipient': amountPerRecipient,
          'durationDays': durationDays,
          'recipientPhones': recipientPhones,
          'reviewToken': reviewToken,
          'confirmCreation': true,
        },
        idempotencyKey: idempotencyKey);
  }

  /// POST /split-bill/pay-review — معاينة سداد حصتي.
  static Future<FinResponse> splitPayReview({
    required String billId,
    required String shareId,
    required String fromPocketId,
  }) {
    return api.post('/split-bill/pay-review', data: {
      'billId': billId,
      'shareId': shareId,
      'fromPocketId': fromPocketId,
    });
  }

  /// POST /split-bill/pay — سداد حصتي.
  static Future<FinResponse> splitPay({
    required String billId,
    required String shareId,
    required String fromPocketId,
    required String reviewToken,
    String? idempotencyKey,
  }) {
    return api.post('/split-bill/pay',
        data: {
          'billId': billId,
          'shareId': shareId,
          'fromPocketId': fromPocketId,
          'reviewToken': reviewToken,
          'confirmPayment': true,
        },
        idempotencyKey: idempotencyKey);
  }

  /// POST /split-bill/decline — رفض حصتي {billId, shareId, confirmDecline}.
  static Future<FinResponse> splitDecline({
    required String billId,
    required String shareId,
    String? idempotencyKey,
  }) {
    return api.post('/split-bill/decline',
        data: {
          'billId': billId,
          'shareId': shareId,
          'confirmDecline': true,
        },
        idempotencyKey: idempotencyKey);
  }

  /// POST /split-bill/cancel — إلغاء الحصص المتبقية (المالك).
  static Future<FinResponse> splitCancel(String billId, {String? idempotencyKey}) =>
      api.post('/split-bill/cancel',
          data: {'billId': billId, 'confirmCancellation': true},
          idempotencyKey: idempotencyKey);

  /// GET /split-bill/operation-status?key=.
  static Future<FinResponse> splitOperationStatus(String key) =>
      api.get('/split-bill/operation-status', queryParameters: {'key': key});

  // ==================== الضمان المالي (escrow) ====================

  /// POST /escrow/review — معاينة تجهيز ضمان شخصي.
  static Future<FinResponse> escrowReview({
    required String fromPocketId,
    required String toPocketId,
    required String recipientPhone,
    required String currency,
    required String amount,
    required String title,
    required int durationDays,
    String? note,
  }) {
    return api.post('/escrow/review', data: {
      'fromPocketId': fromPocketId,
      'toPocketId': toPocketId,
      'recipientPhone': recipientPhone,
      'currency': currency,
      'amount': amount,
      'title': title,
      'durationDays': durationDays,
      if (note != null && note.isNotEmpty) 'note': note,
    });
  }

  /// POST /escrow/prepare — تجهيز الضمان (يحجز الرصيد).
  static Future<FinResponse> escrowPrepare({
    required String fromPocketId,
    required String toPocketId,
    required String recipientPhone,
    required String currency,
    required String amount,
    required String title,
    required int durationDays,
    required String expectedReceiverUserId,
    required String expectedCountryCode,
    required String reviewToken,
    String? note,
    String? idempotencyKey,
  }) {
    return api.post('/escrow/prepare',
        data: {
          'fromPocketId': fromPocketId,
          'toPocketId': toPocketId,
          'recipientPhone': recipientPhone,
          'currency': currency,
          'amount': amount,
          'title': title,
          'durationDays': durationDays,
          'expectedReceiverUserId': expectedReceiverUserId,
          'expectedCountryCode': expectedCountryCode,
          'reviewToken': reviewToken,
          'confirmPreparation': true,
          if (note != null && note.isNotEmpty) 'note': note,
        },
        idempotencyKey: idempotencyKey);
  }

  /// GET /escrow/list — ضماناتي (كمالك أو مستلم).
  static Future<FinResponse> escrowList() => api.get('/escrow/list');

  /// GET /escrow/detail?escrowId=.
  static Future<FinResponse> escrowDetail(String escrowId) =>
      api.get('/escrow/detail', queryParameters: {'escrowId': escrowId});

  /// POST /escrow/release-review — معاينة تحرير الضمان.
  static Future<FinResponse> escrowReleaseReview(String escrowId) =>
      api.post('/escrow/release-review', data: {'escrowId': escrowId});

  /// POST /escrow/release — تحرير الضمان للمستلم.
  static Future<FinResponse> escrowRelease({
    required String escrowId,
    required String reviewToken,
    String? idempotencyKey,
  }) {
    return api.post('/escrow/release',
        data: {
          'escrowId': escrowId,
          'reviewToken': reviewToken,
          'confirmRelease': true,
        },
        idempotencyKey: idempotencyKey);
  }

  /// POST /escrow/cancel — إلغاء الضمان وإعادة الحجز.
  static Future<FinResponse> escrowCancel(String escrowId, {String? idempotencyKey}) =>
      api.post('/escrow/cancel', data: {'escrowId': escrowId}, idempotencyKey: idempotencyKey);

  /// GET /escrow/operation-status?key=.
  static Future<FinResponse> escrowOperationStatus(String key) =>
      api.get('/escrow/operation-status', queryParameters: {'key': key});

  // ==================== النزاعات (disputes) ====================

  /// GET /disputes/list?scope=customer — قائمة نزاعاتي.
  static Future<FinResponse> disputesList({String scope = 'customer', int limit = 20, String? after}) =>
      api.get('/disputes/list', queryParameters: {
        'scope': scope,
        'limit': limit.toString(),
        if (after != null) 'after': after,
      });

  /// GET /disputes/detail?scope=customer&caseId= — الحالة + الأحداث.
  static Future<FinResponse> disputesDetail(String caseId,
          {String scope = 'customer', int limit = 20, int afterRevision = 0}) =>
      api.get('/disputes/detail', queryParameters: {
        'scope': scope,
        'caseId': caseId,
        'limit': limit.toString(),
        'afterRevision': afterRevision.toString(),
      });

  /// POST /disputes/open — فتح نزاع.
  static Future<FinResponse> disputeOpen({
    required String subjectKind,
    required String reference,
    required String reasonCode,
    required String note,
    String? idempotencyKey,
  }) {
    return api.post('/disputes/open',
        data: {
          'subjectKind': subjectKind,
          'reference': reference,
          'reasonCode': reasonCode,
          'note': note,
        },
        idempotencyKey: idempotencyKey);
  }

  /// POST /disputes/customer-note — إضافة ملاحظة العميل.
  static Future<FinResponse> disputeCustomerNote({
    required String caseId,
    required int expectedRevision,
    required String note,
    String? idempotencyKey,
  }) {
    return api.post('/disputes/customer-note',
        data: {
          'caseId': caseId,
          'expectedRevision': expectedRevision,
          'note': note,
        },
        idempotencyKey: idempotencyKey);
  }

  /// GET /disputes/operation-status?key=.
  static Future<FinResponse> disputeOperationStatus(String key) =>
      api.get('/disputes/operation-status', queryParameters: {'key': key});

  // ==================== رمز الاسترداد النقدي (cash-code) ====================

  /// POST /cash-code/review — معاينة تحضير رمز (يحجز الرصيد فقط).
  static Future<FinResponse> cashCodeReview({
    required String walletId,
    required String pocketId,
    required String currency,
    required String amount,
  }) {
    return api.post('/cash-code/review', data: {
      'walletId': walletId,
      'pocketId': pocketId,
      'currency': currency,
      'amount': amount,
    });
  }

  /// POST /cash-code/prepare — تحضير الحجز (6 ساعات صلاحية).
  static Future<FinResponse> cashCodePrepare({
    required String walletId,
    required String pocketId,
    required String currency,
    required String amount,
    required String reviewToken,
    String? idempotencyKey,
  }) {
    return api.post('/cash-code/prepare',
        data: {
          'walletId': walletId,
          'pocketId': pocketId,
          'currency': currency,
          'amount': amount,
          'reviewToken': reviewToken,
          'confirmPreparation': true,
        },
        idempotencyKey: idempotencyKey);
  }

  /// GET /cash-code/list — حجوزاتي.
  static Future<FinResponse> cashCodeList() => api.get('/cash-code/list');

  /// GET /cash-code/detail?preparationId=.
  static Future<FinResponse> cashCodeDetail(String preparationId) =>
      api.get('/cash-code/detail', queryParameters: {'preparationId': preparationId});

  /// POST /cash-code/reveal — كشف المرجع الخاص (لمالك الحجز النشط).
  static Future<FinResponse> cashCodeReveal(String preparationId) =>
      api.post('/cash-code/reveal', data: {'preparationId': preparationId});

  /// POST /cash-code/cancel — تحرير الحجز.
  static Future<FinResponse> cashCodeCancel(String preparationId, {String? idempotencyKey}) =>
      api.post('/cash-code/cancel',
          data: {'preparationId': preparationId}, idempotencyKey: idempotencyKey);

  /// GET /cash-code/operation-status?key=.
  static Future<FinResponse> cashCodeOperationStatus(String key) =>
      api.get('/cash-code/operation-status', queryParameters: {'key': key});

  // ==================== معاينة رمز الاسترداد (cash-code-inspection) ====================

  /// GET /cash-code-inspection/eligible-agents?preparationId= — الوكلاء المؤهلون.
  static Future<FinResponse> inspectionEligibleAgents(String preparationId) =>
      api.get('/cash-code-inspection/eligible-agents',
          queryParameters: {'preparationId': preparationId});

  /// GET /cash-code-inspection/list — معايناتي (مالك/وكيل).
  static Future<FinResponse> inspectionList() => api.get('/cash-code-inspection/list');

  /// GET /cash-code-inspection/detail?inspectionId=.
  static Future<FinResponse> inspectionDetail(String inspectionId) =>
      api.get('/cash-code-inspection/detail', queryParameters: {'inspectionId': inspectionId});

  /// GET /cash-code-inspection/operation-status?key=.
  static Future<FinResponse> inspectionOperationStatus(String key) =>
      api.get('/cash-code-inspection/operation-status', queryParameters: {'key': key});

  /// GET /cash-code-inspection/handoff-readiness?inspectionId= — جاهزية التسليم (قراءة).
  static Future<FinResponse> inspectionHandoffReadiness(String inspectionId) =>
      api.get('/cash-code-inspection/handoff-readiness',
          queryParameters: {'inspectionId': inspectionId});

  /// POST /cash-code-inspection/owner-review — معاينة تفويض وكيل للمعاينة.
  static Future<FinResponse> inspectionOwnerReview({
    required String preparationId,
    required String agentWalletId,
    required String agentPocketId,
  }) {
    return api.post('/cash-code-inspection/owner-review', data: {
      'preparationId': preparationId,
      'agentWalletId': agentWalletId,
      'agentPocketId': agentPocketId,
    });
  }

  /// POST /cash-code-inspection/propose — تفويض المعاينة (confirmInspection).
  static Future<FinResponse> inspectionPropose({
    required String preparationId,
    required String agentWalletId,
    required String agentPocketId,
    required String expectedAgentUserId,
    required String reviewToken,
    String? idempotencyKey,
  }) {
    return api.post('/cash-code-inspection/propose',
        data: {
          'preparationId': preparationId,
          'agentWalletId': agentWalletId,
          'agentPocketId': agentPocketId,
          'expectedAgentUserId': expectedAgentUserId,
          'reviewToken': reviewToken,
          'confirmInspection': true,
        },
        idempotencyKey: idempotencyKey);
  }

  /// POST /cash-code-inspection/agent-review | owner-ack-review — معاينة الإقرار.
  static Future<FinResponse> inspectionAckReview({
    required String action, // agent-review | owner-ack-review
    required String inspectionId,
  }) {
    const allowed = ['agent-review', 'owner-ack-review'];
    assert(allowed.contains(action), 'action غير مدعوم: $action');
    return api.post('/cash-code-inspection/$action', data: {'inspectionId': inspectionId});
  }

  /// POST /cash-code-inspection/agent-ack | owner-ack — إقرار المعاينة.
  static Future<FinResponse> inspectionAck({
    required String action, // agent-ack | owner-ack
    required String inspectionId,
    required String reviewToken,
    String? idempotencyKey,
  }) {
    const allowed = ['agent-ack', 'owner-ack'];
    assert(allowed.contains(action), 'action غير مدعوم: $action');
    return api.post('/cash-code-inspection/$action',
        data: {
          'inspectionId': inspectionId,
          'reviewToken': reviewToken,
          'acknowledgeInspection': true,
        },
        idempotencyKey: idempotencyKey);
  }

  /// POST /cash-code-inspection/revoke (المالك) | decline (الوكيل) — إنهاء المعاينة.
  static Future<FinResponse> inspectionClose({
    required String action, // revoke | decline
    required String inspectionId,
    String? idempotencyKey,
  }) {
    const allowed = ['revoke', 'decline'];
    assert(allowed.contains(action), 'action غير مدعوم: $action');
    return api.post('/cash-code-inspection/$action',
        data: {'inspectionId': inspectionId, 'confirmClose': true},
        idempotencyKey: idempotencyKey);
  }

  // ==================== المالية: قسائم + محادثة المتاجر (finance) ====================

  /// POST /finance/voucher-claim — مطالبة قسيمة {code}.
  static Future<FinResponse> voucherClaim(String code, {String? idempotencyKey}) =>
      api.post('/finance/voucher-claim', data: {'code': code}, idempotencyKey: idempotencyKey);

  /// GET /finance/operation-status?key= — إيصال عمليات المالية (قسائم/إهداء).
  static Future<FinResponse> financeOperationStatus(String key) =>
      api.get('/finance/operation-status', queryParameters: {'key': key});

  /// GET /finance/store-chat-inbox?storeId= — صندوق ورد المتجر (للمالك).
  static Future<FinResponse> storeChatInbox(String storeId) =>
      api.get('/finance/store-chat-inbox', queryParameters: {'storeId': storeId});

  /// POST /finance/store-chat-send — إرسال رسالة موثقة {storeId, customerId?, body}.
  static Future<FinResponse> storeChatSend({
    required String storeId,
    required String body,
    String? customerId,
    String? idempotencyKey,
  }) {
    return api.post('/finance/store-chat-send',
        data: {
          'storeId': storeId,
          'body': body,
          if (customerId != null) 'customerId': customerId,
        },
        idempotencyKey: idempotencyKey);
  }

  /// GET /finance/store-chat-thread?storeId=&customerId= — الخيط النصي.
  static Future<FinResponse> storeChatThread({required String storeId, String? customerId}) =>
      api.get('/finance/store-chat-thread',
          queryParameters: {
            'storeId': storeId,
            if (customerId != null) 'customerId': customerId,
          });

  /// GET /finance/store-chat-typed-thread — الخيط المطبوع (نص + خصومات مخصصة).
  static Future<FinResponse> storeChatTypedThread({required String storeId, String? customerId}) =>
      api.get('/finance/store-chat-typed-thread',
          queryParameters: {
            'storeId': storeId,
            if (customerId != null) 'customerId': customerId,
          });

  /// GET /finance/store-chat-operation-status?key=.
  static Future<FinResponse> storeChatOperationStatus(String key) =>
      api.get('/finance/store-chat-operation-status', queryParameters: {'key': key});

  // ==================== المصادقة: جلسات/خصوصية/إغلاق (auth) ====================

  /// GET /auth/sessions — جلساتي النشطة.
  static Future<FinResponse> authSessions() => api.get('/auth/sessions');

  /// POST /auth/revoke-session — إنهاء جلسة {sessionId}.
  static Future<FinResponse> authRevokeSession(String sessionId) =>
      api.post('/auth/revoke-session', data: {'sessionId': sessionId});

  /// POST /auth/otp-reissue — إصدار رمز تحقق جديد {phone, password}.
  static Future<FinResponse> otpReissue({required String phone, required String password}) =>
      api.post('/auth/otp-reissue', data: {'phone': phone, 'password': password});

  /// GET /auth/profile-privacy — حالة العرض والمعرّف البديل.
  static Future<FinResponse> profilePrivacy() => api.get('/auth/profile-privacy');

  /// POST /auth/profile-alias-update — تفعيل/تعطيل/تدوير المعرّف البديل.
  static Future<FinResponse> profileAliasUpdate({
    required int expectedRevision,
    required String action, // ENABLE | DISABLE | ROTATE
    String? idempotencyKey,
  }) {
    return api.post('/auth/profile-alias-update',
        data: {
          'expectedRevision': expectedRevision,
          'action': action,
          'confirm': true,
        },
        idempotencyKey: idempotencyKey);
  }

  /// GET /auth/account-closure — التزامات الحساب + آخر طلب إغلاق.
  static Future<FinResponse> accountClosure() => api.get('/auth/account-closure');

  /// POST /auth/account-closure-request — طلب إغلاق (مراجعة بشرية).
  static Future<FinResponse> accountClosureRequest({
    required String? expectedPreviousRequestId,
    required List<String> reasonCodes,
    String? idempotencyKey,
  }) {
    return api.post('/auth/account-closure-request',
        data: {
          'expectedPreviousRequestId': expectedPreviousRequestId,
          'reasonCodes': reasonCodes,
          'confirm': true,
        },
        idempotencyKey: idempotencyKey);
  }

  /// POST /auth/account-closure-cancel — إلغاء طلب الإغلاق المعلق.
  static Future<FinResponse> accountClosureCancel({
    required String requestId,
    String? idempotencyKey,
  }) {
    return api.post('/auth/account-closure-cancel',
        data: {
          'requestId': requestId,
          'expectedRevision': 1,
          'confirm': true,
        },
        idempotencyKey: idempotencyKey);
  }

  /// GET /auth/profile-operation-status?key= — إيصال عمليات الحساب.
  static Future<FinResponse> profileOperationStatus(String key) =>
      api.get('/auth/profile-operation-status', queryParameters: {'key': key});

  /// POST /auth/lookup — بحث مستلم بالهاتف (جيوب استلامه بلا أرصدة).
  static Future<FinResponse> authLookup(String phone) =>
      api.post('/auth/lookup', data: {'phone': phone});

  // ==================== التحويل الشخصي + الصرف (tx) ====================

  /// POST /tx/p2p-review — معاينة تحويل شخصي.
  static Future<FinResponse> p2pReview({
    required String fromPocketId,
    required String toPocketId,
    required String recipientPhone,
    required String kind, // TRANSFER | GIFT
    required String currency,
    required String amount,
    String? note,
  }) {
    return api.post('/tx/p2p-review', data: {
      'fromPocketId': fromPocketId,
      'toPocketId': toPocketId,
      'recipientPhone': recipientPhone,
      'kind': kind,
      'currency': currency,
      'amount': amount,
      if (note != null && note.isNotEmpty) 'note': note,
    });
  }

  /// POST /tx/p2p-transfer-v1 — تنفيذ التحويل بمعاينة موقعة.
  static Future<FinResponse> p2pTransfer({
    required String fromPocketId,
    required String toPocketId,
    required String recipientPhone,
    required String kind,
    required String currency,
    required String amount,
    required String expectedReceiverUserId,
    required String expectedCountryCode,
    required String reviewToken,
    String? note,
    String? idempotencyKey,
  }) {
    return api.post('/tx/p2p-transfer-v1',
        data: {
          'fromPocketId': fromPocketId,
          'toPocketId': toPocketId,
          'recipientPhone': recipientPhone,
          'kind': kind,
          'currency': currency,
          'amount': amount,
          'expectedReceiverUserId': expectedReceiverUserId,
          'expectedCountryCode': expectedCountryCode,
          'reviewToken': reviewToken,
          if (note != null && note.isNotEmpty) 'note': note,
        },
        idempotencyKey: idempotencyKey);
  }

  /// GET /tx/p2p-operation-status?key=.
  static Future<FinResponse> p2pOperationStatus(String key) =>
      api.get('/tx/p2p-operation-status', queryParameters: {'key': key});

  /// POST /tx/exchange-quote — عرض صرف معلوماتي (لا تنفيذ).
  static Future<FinResponse> exchangeQuote({
    required String fromPocketId,
    required String toPocketId,
    required String amount,
  }) {
    return api.post('/tx/exchange-quote', data: {
      'fromPocketId': fromPocketId,
      'toPocketId': toPocketId,
      'amount': amount,
    });
  }

  /// POST /tx/deposit-initiate — نية إيداع مزود تجريبي {pocketId, amount}.
  static Future<FinResponse> depositInitiate({
    required String pocketId,
    required String amount,
    String? idempotencyKey,
  }) {
    return api.post('/tx/deposit-initiate',
        data: {'pocketId': pocketId, 'amount': amount}, idempotencyKey: idempotencyKey);
  }

  /// POST /tx/deposit-intents — سجل نوايا الإيداع (آخر 20).
  static Future<FinResponse> depositIntents() => api.post('/tx/deposit-intents', data: {});

  /// POST /tx/deposit-confirm — تأكيد ويبهوك المزود {providerRef, confirmToken}.
  static Future<FinResponse> depositConfirm({
    required String providerRef,
    required String confirmToken,
    String? idempotencyKey,
  }) {
    return api.post('/tx/deposit-confirm',
        data: {'providerRef': providerRef, 'confirmToken': confirmToken},
        idempotencyKey: idempotencyKey);
  }

  // ==================== المحفظة: الجيوب + مطالبات الإيداع (wallet) ====================

  /// GET /wallet/pockets — جيوب محفظتي الشخصية (معرفات الخادم + الأرصدة).
  static Future<FinResponse> walletPockets() => api.get('/wallet/pockets');

  /// GET /wallet/deposit-claim-status?key= — تقرير مطالبة إيداع سابقة.
  static Future<FinResponse> depositClaimStatus(String key) =>
      api.get('/wallet/deposit-claim-status', queryParameters: {'key': key});

  /// GET /market/stores — قائمة المتاجر العامة (لاختيار متجر المحادثة).
  static Future<FinResponse> marketStores() => api.get('/market/stores');
}
