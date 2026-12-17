// ============================================================
// A2Z HORIZON — نماذج البيانات (مرآة لمخطط Prisma)
// ============================================================
import 'dart:convert' as dart_convert;

class User {
  final int id;
  final String username;
  final String phone;
  final String name;
  final String role;
  final String status;
  final String kyc;
  final String country;
  final String avatar;
  final String createdAt;

  final String? kycDocumentRef;
  final String? kycReviewedAt;
  final String? kycRejectionReason;
  final String? kycSubmittedAt;

  final bool isFamilyRestricted;
  final int? familyHeadId;
  /// اسم العرض الذي يختاره المستخدم من أجزاء اسمه المسجل (REQ العميل 30/11) — null = الاسم الكامل
  final String? displayName;
  /// حساب عائلي مؤقت أنشأه رب الأسرة (لم يوثّق بعد): مصروف/مشتريات فقط، التغذية من رب الأسرة فقط
  final bool provisional;
  /// v16.7: إخفاء الاسم عند التحويل (نمط جوالي وجيب) — يظهر للمستلم «مستخدم مجهول»
  final bool hideName;
  /// v16.9: الرقم البديل (Alias) — نمط كاش ONE: تحويل بلا كشف رقم الهاتف
  final String? alias;
  final bool aliasEnabled;
  /// v16.19 (تدقيق): هل تحقق التطبيق من رمز أُرسل إلى رقم هاتف هذا الحساب؟
  /// حساب محلي جديد يبدأ غير موثَّق ولا يفتح جلسة قبل إدخال الرمز (كما على
  /// الخادم)؛ الحسابات القديمة وظلال حسابات الخادم تُعد موثَّقة افتراضياً.
  final bool phoneVerified;

  User({
    required this.id,
    required this.username,
    required this.phone,
    required this.name,
    required this.role,
    required this.status,
    required this.kyc,
    required this.country,
    required this.avatar,
    required this.createdAt,
    this.kycDocumentRef,
    this.kycReviewedAt,
    this.kycRejectionReason,
    this.kycSubmittedAt,
    this.isFamilyRestricted = false,
    this.familyHeadId,
    this.displayName,
    this.provisional = false,
    this.hideName = false,
    this.alias,
    this.aliasEnabled = false,
    this.phoneVerified = true,
  });

  /// الاسم الذي يُعرض للآخرين — اسم العرض إن اختاره المستخدم وإلا الاسم الكامل
  String get shownName => (displayName != null && displayName!.trim().isNotEmpty) ? displayName!.trim() : name;

  factory User.fromMap(Map<String, Object?> m) => User(
        id: m['id'] as int,
        username: m['username'] as String,
        phone: m['phone'] as String,
        name: m['name'] as String,
        role: m['role'] as String,
        status: m['status'] as String,
        kyc: (m['kyc'] ?? 'UNVERIFIED') as String,
        country: (m['country'] ?? 'YE') as String,
        avatar: (m['avatar'] ?? '👤') as String,
        createdAt: (m['createdAt'] ?? '') as String,
        kycDocumentRef: m['kycDocumentRef'] as String?,
        kycReviewedAt: m['kycReviewedAt'] as String?,
        kycRejectionReason: m['kycRejectionReason'] as String?,
        kycSubmittedAt: m['kycSubmittedAt'] as String?,
        isFamilyRestricted: (m['isFamilyRestricted'] ?? 0) == 1,
        familyHeadId: m['familyHeadId'] as int?,
        displayName: m['displayName']?.toString(),
        provisional: (m['provisional'] ?? 0) == 1 || m['provisional'] == true,
        hideName: (m['hideName'] ?? 0) == 1 || m['hideName'] == true,
        alias: m['alias']?.toString(),
        aliasEnabled: (m['aliasEnabled'] ?? 0) == 1 || m['aliasEnabled'] == true,
        // العمود أُضيف في v16.19 — غيابه في خريطة قديمة يعني موثَّق
        phoneVerified: (m['phoneVerified'] ?? 1) == 1 || m['phoneVerified'] == true,
      );

  bool get isActive => status == 'ACTIVE';
  bool get isVerified => kyc == 'VERIFIED';
  bool get isSubmitted => kyc == 'SUBMITTED';
  bool get isRejected => kyc == 'REJECTED';
  bool get isPending => kyc == 'PENDING' || kyc == 'UNVERIFIED';

  Map<String, Object?> toMap() => {
        'id': id,
        'username': username,
        'phone': phone,
        'name': name,
        'role': role,
        'status': status,
        'kyc': kyc,
        'country': country,
        'avatar': avatar,
        'createdAt': createdAt,
        'kycDocumentRef': kycDocumentRef,
        'kycReviewedAt': kycReviewedAt,
        'kycRejectionReason': kycRejectionReason,
        'kycSubmittedAt': kycSubmittedAt,
        'isFamilyRestricted': isFamilyRestricted ? 1 : 0,
        'familyHeadId': familyHeadId,
        'displayName': displayName,
        'provisional': provisional ? 1 : 0,
      };
}

class StaffMemberInfo {
  final int userId;
  final String name;
  final String phone;
  final String avatar;
  final String roleType;
  final int storeId;
  final String storeName;
  final bool canViewSales;
  final bool canWalletTransfer;
  final bool canWalletWithdraw;
  final bool canSettlement;
  final bool canReplyChat; // v16.18: الرد على دردشات الزبائن — يحددها المالك

  StaffMemberInfo({
    required this.userId,
    required this.name,
    required this.phone,
    required this.avatar,
    required this.roleType,
    required this.storeId,
    required this.storeName,
    required this.canViewSales,
    required this.canWalletTransfer,
    required this.canWalletWithdraw,
    required this.canSettlement,
    this.canReplyChat = false,
  });
}

class Pocket {
  final int id;
  final int userId;
  final int number;
  final String? currency; // null = جيب المعادن (4)
  final int balance; // وحدات صغرى 0.01

  Pocket({required this.id, required this.userId, required this.number, required this.currency, required this.balance});

  factory Pocket.fromMap(Map<String, Object?> m) => Pocket(
        id: m['id'] as int,
        userId: m['userId'] as int,
        number: m['number'] as int,
        currency: m['currency'] as String?,
        balance: (m['balance'] ?? 0) as int,
      );

  String get label => currency ?? 'ذهب وفضة';
  String get pocketNumber => 'POCKET_$number';
}

class MetalHolding {
  final int userId;
  final String metal; // GOLD / SILVER
  final int milliGrams;

  MetalHolding({required this.userId, required this.metal, required this.milliGrams});

  factory MetalHolding.fromMap(Map<String, Object?> m) => MetalHolding(
        userId: m['userId'] as int,
        metal: m['metal'] as String,
        milliGrams: (m['milliGrams'] ?? 0) as int,
      );
}

class JournalEntry {
  final int id;
  final String code;
  final String opType;
  final String note;
  final String currency;
  final int amount;
  final int? actorId;
  final String? refType;
  final int? refId;
  final String createdAt;

  JournalEntry({
    required this.id,
    required this.code,
    required this.opType,
    required this.note,
    required this.currency,
    required this.amount,
    required this.actorId,
    required this.refType,
    required this.refId,
    required this.createdAt,
  });

  factory JournalEntry.fromMap(Map<String, Object?> m) => JournalEntry(
        id: m['id'] as int,
        code: m['code'] as String,
        opType: m['opType'] as String,
        note: (m['note'] ?? '') as String,
        currency: (m['currency'] ?? 'YER') as String,
        amount: (m['amount'] ?? 0) as int,
        actorId: m['actorId'] as int?,
        refType: m['refType'] as String?,
        refId: m['refId'] as int?,
        createdAt: (m['createdAt'] ?? '') as String,
      );
}

class JournalLine {
  final int id;
  final int entryId;
  final String accountCode;
  final String side; // DEBIT / CREDIT
  final int amount;
  final String currency;

  JournalLine({required this.id, required this.entryId, required this.accountCode, required this.side, required this.amount, required this.currency});

  factory JournalLine.fromMap(Map<String, Object?> m) => JournalLine(
        id: m['id'] as int,
        entryId: m['entryId'] as int,
        accountCode: m['accountCode'] as String,
        side: m['side'] as String,
        amount: (m['amount'] ?? 0) as int,
        currency: (m['currency'] ?? 'YER') as String,
      );
}

class Store {
  final int id;
  final int ownerId;
  final String name;
  final String category;
  final String emoji;
  final String type; // HQ / BRANCH
  final int? parentId;
  final String status; // ACTIVE / PENDING / SUSPENDED
  final int isOpen;
  final int minFreeDelivery;
  final double rating;
  final int balance;
  final String createdAt;
  // v16.13 إعدادات المتجر (طلب العميل 8/12): الهاتف + صورة الخلفية + الدوام
  final String phone;
  final String backgroundImage;
  final String hoursJson;
  final String city;
  final String currency;
  final double? lat;
  final double? lng;
  final int deliveryRadiusKm;
  final bool supportsMerchantDelivery;
  final bool supportsPlatformDelivery;

  Store({
    required this.id,
    required this.ownerId,
    required this.name,
    required this.category,
    required this.emoji,
    required this.type,
    required this.parentId,
    required this.status,
    required this.isOpen,
    required this.minFreeDelivery,
    required this.rating,
    this.balance = 0,
    this.phone = '',
    this.backgroundImage = '',
    this.hoursJson = '',
    this.city = 'صنعاء',
    this.currency = 'YER',
    this.lat,
    this.lng,
    this.deliveryRadiusKm = 15,
    this.supportsMerchantDelivery = true,
    this.supportsPlatformDelivery = true,
    required this.createdAt,
  });

  factory Store.fromMap(Map<String, Object?> m) => Store(
        id: m['id'] as int,
        ownerId: m['ownerId'] as int,
        name: m['name'] as String,
        category: (m['category'] ?? '') as String,
        emoji: (m['emoji'] ?? '🏪') as String,
        type: (m['type'] ?? 'HQ') as String,
        parentId: m['parentId'] as int?,
        status: (m['status'] ?? 'ACTIVE') as String,
        isOpen: (m['isOpen'] ?? 1) as int,
        minFreeDelivery: (m['minFreeDelivery'] ?? 0) as int,
        rating: ((m['rating'] ?? 4.5) as num).toDouble(),
        balance: (m['balance'] ?? 0) as int,
        phone: (m['phone'] ?? '') as String,
        backgroundImage: (m['backgroundImage'] ?? '') as String,
        hoursJson: (m['hoursJson'] ?? '') as String,
        city: ((m['city'] ?? '') as String).trim().isEmpty ? 'صنعاء' : (m['city'] as String),
        currency: ((m['currency'] ?? '') as String).trim().isEmpty ? 'YER' : (m['currency'] as String),
        lat: m['lat'] != null ? (m['lat'] as num).toDouble() : 15.3694,
        lng: m['lng'] != null ? (m['lng'] as num).toDouble() : 44.1910,
        deliveryRadiusKm: ((m['deliveryRadiusKm'] ?? 15) as num).toInt(),
        supportsMerchantDelivery: (m['supportsMerchantDelivery'] ?? 1) != 0 && m['supportsMerchantDelivery'] != false,
        supportsPlatformDelivery: (m['supportsPlatformDelivery'] ?? 1) != 0 && m['supportsPlatformDelivery'] != false,
        createdAt: (m['createdAt'] ?? '') as String,
      );

  bool get active => status == 'ACTIVE' && isOpen == 1;
  bool get isBranch => type == 'BRANCH';


  /// v16.13 هل المتجر مفتوح الآن حسب أوقات الدوام؟
  /// بلا دوام محفوظ = مفتوح دائماً. الإغلاق المؤقت (isOpen=0) منفصل عنه.
  bool get openByHours => StoreHours.parse(hoursJson).isOpenNow(DateTime.now());
  StoreHours get hours => StoreHours.parse(hoursJson);
}

/// v16.13 أوقات دوام المتجر — من/إلى + دوام متواصل ليلاً + أيام الأسبوع.
/// hoursJson: '' بلا دوام (مفتوح دائماً) أو
/// {"always":true} أو {"from":"08:00","to":"22:00","days":[0,1,2,3,4,6]}
/// الأيام 0=السبت … 6=الجمعة (تقويم Dart: DateTime.saturday=6? لا —
/// نستخدم ترتيب اليمن: [سبت، أحد، اثنين، ثلاثاء، أربعاء، خميس، جمعة] ←
/// index = (weekday % 7) حيث weekday: السبت=6، الجمعة=7 → %7 = 6, 0؟
/// للتبسيط: نُخزن أيام Dart الرسمية 1=الاثنين…7=الأحد ونعرضها عربياً.
class StoreHours {
  final bool alwaysOpen; // دوام متواصل 24 ساعة
  final String from; // '08:00'
  final String to; // '22:00' — إذا أقل من from يعني دوام يعبر منتصف الليل
  final Set<int> days; // أيام Dart: 1=الاثنين … 6=السبت، 7=الأحد — فارغ = كل الأيام

  const StoreHours({this.alwaysOpen = false, this.from = '08:00', this.to = '22:00', Set<int>? days}) : days = days ?? const {};

  /// v16.28: بلا دوام محفوظ — مفتوح دائماً (hasSchedule=false) لا دوام وهمي
  const StoreHours._unscheduled()
      : alwaysOpen = false,
        from = '',
        to = '',
        days = const {};

  factory StoreHours.parse(String json) {
    // v16.28 إصلاح جوهري (شاشة التسوق بلا منتجات): البذرة/المتاجر بلا دوام
    // محفوظ كانت ترجع دواماً وهمياً 08:00→22:00 فيُخفى المتجر ومنتجاته كله
    // من السوق خارج تلك الساعات — رغم التوثيق «بلا دوام محفوظ = مفتوح دائماً».
    // الحل: فراغ النص = جدول فارغ (from/to فارغان) فيكون hasSchedule=false
    // وisOpenNow يرجع true — والجدول الحقيقي المحفوظ يعمل كما هو.
    if (json.trim().isEmpty) return const StoreHours._unscheduled();
    try {
      final m = (dart_convert.jsonDecode(json) as Map).cast<String, Object?>();
      return StoreHours(
        alwaysOpen: (m['always'] ?? false) as bool,
        from: (m['from'] ?? '08:00') as String,
        to: (m['to'] ?? '22:00') as String,
        days: ((m['days'] as List?) ?? const []).map((e) => (e as num).toInt()).toSet(),
      );
    } catch (_) {
      return const StoreHours._unscheduled();
    }
  }

  String encode() => dart_convert.jsonEncode({'always': alwaysOpen, 'from': from, 'to': to, 'days': days.toList()});

  bool get hasSchedule => alwaysOpen || (from.isNotEmpty && to.isNotEmpty && from != to);

  bool isOpenNow(DateTime now) {
    if (!hasSchedule) return true; // بلا دوام محفوظ = مفتوح
    if (days.isNotEmpty && !days.contains(now.weekday)) return false;
    if (alwaysOpen) return true;
    final cur = now.hour * 60 + now.minute;
    final f = _minutes(from);
    final t = _minutes(to);
    if (f == null || t == null) return true;
    if (t >= f) return cur >= f && cur < t; // دوام نهاري
    return cur >= f || cur < t; // يعبر منتصف الليل
  }

  /// نص مقروء: «يومياً 8:00 ص — 10:00 م» أو «دوام متواصل»
  String get label {
    if (alwaysOpen) return 'دوام متواصل 24 ساعة';
    if (!hasSchedule) return 'يومياً';
    return 'يومياً ${_arTime(from)} — ${_arTime(to)}';
  }

  static int? _minutes(String s) {
    final p = s.split(':');
    if (p.length != 2) return null;
    final h = int.tryParse(p[0].trim());
    final m = int.tryParse(p[1].trim());
    if (h == null || m == null || h < 0 || h > 23 || m < 0 || m > 59) return null;
    return h * 60 + m;
  }

  static String _arTime(String s) {
    final m = _minutes(s);
    if (m == null) return s;
    final h24 = m ~/ 60;
    final mm = (m % 60).toString().padLeft(2, '0');
    final period = h24 < 12 ? 'ص' : 'م';
    var h12 = h24 % 12;
    if (h12 == 0) h12 = 12;
    return '$h12:$mm $period';
  }
}

/// v16.13 تقييم ومراجعة متجر — نجوم 1-5 + تعليق (طلب العميل: «أشتي أعمل
/// تقييم وتعليق أو مراجعة»)
class StoreReview {
  final int id;
  final int storeId;
  final int userId;
  final String userName;
  final int rating; // 1..5
  final String comment;
  final String createdAt;

  const StoreReview({
    required this.id,
    required this.storeId,
    required this.userId,
    required this.userName,
    required this.rating,
    required this.comment,
    required this.createdAt,
  });

  factory StoreReview.fromMap(Map<String, Object?> m) => StoreReview(
        id: m['id'] as int,
        storeId: m['storeId'] as int,
        userId: m['userId'] as int,
        userName: (m['userName'] ?? '') as String,
        rating: (m['rating'] ?? 5) as int,
        comment: (m['comment'] ?? '') as String,
        createdAt: (m['createdAt'] ?? '') as String,
      );
}

/// v16.13 بلاغ عن متجر نصاب — الزبائن يبلّغون ويظهر للبقية تحذير عند
/// تكرار البلاغات من مستخدمين مختلفين
class StoreReport {
  final int id;
  final int storeId;
  final int userId;
  final String reason; // نصاب / لا يرد على الطلبات / منتج مختلف عن الصورة / أخرى
  final String note;
  final String status; // OPEN / RESOLVED
  final String createdAt;

  const StoreReport({
    required this.id,
    required this.storeId,
    required this.userId,
    required this.reason,
    required this.note,
    required this.status,
    required this.createdAt,
  });

  factory StoreReport.fromMap(Map<String, Object?> m) => StoreReport(
        id: m['id'] as int,
        storeId: m['storeId'] as int,
        userId: m['userId'] as int,
        reason: (m['reason'] ?? '') as String,
        note: (m['note'] ?? '') as String,
        status: (m['status'] ?? 'OPEN') as String,
        createdAt: (m['createdAt'] ?? '') as String,
      );
}

/// قسم متجر (خدمة الأقسام v16.10) — وحدة تنظيمية دائمة باسم وأيقونة وترتيب
/// وحالة ظهور، يحمل المنتجات ويُرتّب للعميل بترتيب التاجر المحفوظ في القاعدة.
/// يختلف عن حقل category النصي القديم: القسم كيان مستقل يُدار بالسحب والإضافة
/// والحذف دون المساس بالمنتجات.
class StoreSection {
  final int id;
  final int storeId;
  final String name;
  final String emoji;
  final int sortIndex;
  final int active; // 1 ظاهر للعميل، 0 مخفي دون حذف منتجاته
  final String createdAt;
  // v16.13 نوع نشاط القسم — يحدد سمات الإدخال وحدود الصور تلقائياً
  // (ملابس→مقاسات و6 صور، أحذية→مقاسات و4 صور، أثاث→أبعاد وصور متعددة/360°،
  //  أجهزة→قوة/قدرة، وقود→لتر وبالقدر المالي، الباقي عام)
  final String kind;

  StoreSection({
    required this.id,
    required this.storeId,
    required this.name,
    this.emoji = '📦',
    this.sortIndex = 0,
    this.active = 1,
    this.kind = 'GENERIC',
    required this.createdAt,
  });

  factory StoreSection.fromMap(Map<String, Object?> m) => StoreSection(
        id: m['id'] as int,
        storeId: m['storeId'] as int,
        name: (m['name'] ?? '') as String,
        emoji: (m['emoji'] ?? '📦') as String,
        sortIndex: (m['sortIndex'] ?? 0) as int,
        active: (m['active'] ?? 1) as int,
        kind: (m['kind'] ?? 'GENERIC') as String,
        createdAt: (m['createdAt'] ?? '') as String,
      );

  bool get isActive => active == 1;
}

// ============================================================
// v16.13 أنواع نشاط الأقسام — السمات وحدود الصور تتبع النشاط (طلب العميل:
// «الحجم في الملابس تظهر مقاسات، في الأثاث الطول والعرض والارتفاع،
// الأجهزة المنزلية قوة السحب» + ملابس 6 صور، أحذية 4، أثاث متعدد/360°)
// ============================================================
const String kSectionGeneric = 'GENERIC';
const String kSectionClothes = 'CLOTHES';
const String kSectionShoes = 'SHOES';
const String kSectionFurniture = 'FURNITURE';
const String kSectionAppliances = 'APPLIANCES';
const String kSectionFuel = 'FUEL';
const String kSectionFood = 'FOOD';
const String kSectionGrocery = 'GROCERY';
const String kSectionPharmacy = 'PHARMACY';

/// حد عدد صور المنتج حسب نشاط القسم (الحد المتاح للملابس 6، الأحذية 4…)
int sectionPhotoLimit(String kind) {
  switch (kind) {
    case kSectionClothes:
      return 6;
    case kSectionShoes:
      return 4;
    case kSectionFurniture:
      return 8; // أثاث ومراتب: صور متعددة أو صورة 360°
    default:
      return 3; // المنتجات العادية: صورة أو صورتان (الحد 3 للراحة)
  }
}

/// عنوان بطاقة الصور حسب النشاط
String sectionPhotosTitle(String kind) {
  final max = sectionPhotoLimit(kind);
  if (kind == kSectionFurniture) return 'صور المنتج ($max صور — الأثاث يقبل صوراً متعددة أو صورة 360°)';
  if (kind == kSectionClothes) return 'صور المنتج ($max صور — الحد المتاح للملابس)';
  if (kind == kSectionShoes) return 'صور المنتج ($max صور — الحد المتاح للأحذية)';
  return 'صور المنتج (حتى $max صور — الأولى رئيسية)';
}

/// حقول السمات الإضافية حسب النشاط — تُحفظ في سطر السمات مع المقاسات والألوان
List<String> sectionExtraAttributeKeys(String kind) {
  switch (kind) {
    case kSectionFurniture:
      return ['الطول سم', 'العرض سم', 'الارتفاع سم'];
    case kSectionAppliances:
      return ['القدرة/قوة السحب'];
    case kSectionFuel:
      return const []; // الوقود يُسعّر بالوحدة (لتر) — لا سمات إضافية
    default:
      return const [];
  }
}

/// هل النشاط يظهر بطاقة المقاسات (ملابس وأحذية)?
bool sectionShowsSizes(String kind) => kind == kSectionClothes || kind == kSectionShoes;

/// اسم نشاط القسم بالعربية
String sectionKindLabel(String kind) {
  switch (kind) {
    case kSectionClothes:
      return 'ملابس وأزياء';
    case kSectionShoes:
      return 'أحذية وحقائب';
    case kSectionFurniture:
      return 'أثاث ومفروشات';
    case kSectionAppliances:
      return 'أجهزة منزلية';
    case kSectionFuel:
      return 'وقود ومحروقات';
    case kSectionFood:
      return 'مطاعم وكافيهات';
    case kSectionGrocery:
      return 'بقالة وسوبرماركت';
    case kSectionPharmacy:
      return 'صيدلية';
    default:
      return 'عام';
  }
}

class Product {
  final int id;
  final int storeId;
  final int? sectionId; // قسم المتجر المانح للتنظيم (خدمة الأقسام) — قد يكون فارغاً للمنتجات القديمة
  final int? categoryId; // v16.11 الفئة: تقسيم دقيق داخل القسم (فنايل/قمصان/أكوات…) — كيان مستقل
  final String name;
  final String sizeName; // v16.11 الحجم جزء من اسم المنتج: رز بشاور - نص نفر
  final String desc;
  final String category;
  final String productType; // v16.11: READY جاهز / CUSTOMIZABLE قابل للتخصيص / WEIGHT بالوزن / SERVICE خدمة
  final int price; // سعر الخطوة الواحدة (خطوة الزيادة) بالفلس
  final int wholesalePrice;
  final int wholesaleMinQty; // أدنى كمية بالخطوات
  final int bulkPrice;
  final int bulkMinQty;
  final int stock; // بالخطوات (خطوة الزيادة) — للمحضّر والمخزون
  final String unit; // وحدة البيع: نفر / كيلو / قطعة / كوب
  final double unitStep; // v16.11 خطوة الزيادة: 0.5 نفر → 1 نفر → 1.5 نفر
  final String pricingType; // v16.11: FIXED ثابت / OPTIONS حسب الخيارات / WEIGHT حسب الوحدة/الوزن
  final String optionsJson; // v16.11 مجموعات الخيارات للنوع OPTIONS
  final int unitPrice; // v16.11 سعر الوحدة المعلن للنوع WEIGHT (فلس/وحدة)
  final String stockType; // v16.11: PREPARED محضّرة / STOCK مخزون / TIME وقت خدمة / ON_DEMAND عند الطلب
  final String availableTimesJson; // v16.11 أوقات توفر الخدمة
  final int isSpecialPrice; // v16.11 طلب سعر خاص — مقفل حتى سعرين مفعّلين
  final int unitPackQty;
  final String barcode;
  final int minStockAlert;
  final int? supplierId;
  final String supplierName;
  final int costPrice;
  final int reorderLevel;
  final String emoji;
  final int active;
  final String image;
  final String imagesJson; // v16.11 صور المنتج الملتقطة (JSON — الأولى رئيسية)
  final String variants;
  final String variantsJson; // v16.13 صور التشكيلات والألوان الأخرى: [{"c":"أسود","i":"data:…"}]
  final String attributesJson; // v16.14 سمات القالب: {"الماركة":"Zara","الخامة":"قطن",…}
  final int spin360; // v16.15 عارض 360 درجة مفعّل (أثاث/أرائك — صور متعددة حول المنتج)
  final int minOrderSteps; // v16.16 أقل كمية للطلب بالخطوات — 0 = بلا قيد إضافي (المنتجات الحالية بلا تأثير)

  Product({
    required this.id,
    required this.storeId,
    this.sectionId,
    this.categoryId,
    required this.name,
    this.sizeName = '',
    required this.desc,
    this.category = '',
    this.productType = 'READY',
    required this.price,
    this.wholesalePrice = 0,
    this.wholesaleMinQty = 6,
    this.bulkPrice = 0,
    this.bulkMinQty = 24,
    required this.stock,
    this.unit = 'قطعة',
    this.unitStep = 1,
    this.pricingType = 'FIXED',
    this.optionsJson = '',
    this.unitPrice = 0,
    this.stockType = 'STOCK',
    this.availableTimesJson = '',
    this.isSpecialPrice = 0,
    this.unitPackQty = 1,
    this.barcode = '',
    this.minStockAlert = 5,
    this.supplierId,
    this.supplierName = '',
    this.costPrice = 0,
    this.reorderLevel = 10,
    required this.emoji,
    required this.active,
    this.image = '',
    this.imagesJson = '',
    this.variants = '',
    this.variantsJson = '',
    this.attributesJson = '',
    this.spin360 = 0,
    this.minOrderSteps = 0,
  });

  factory Product.fromMap(Map<String, Object?> m) => Product(
        id: m['id'] as int,
        storeId: m['storeId'] as int,
        sectionId: m['sectionId'] as int?,
        categoryId: m['categoryId'] as int?,
        name: m['name'] as String,
        sizeName: (m['sizeName'] ?? '') as String,
        desc: (m['desc'] ?? '') as String,
        category: (m['category'] ?? '') as String,
        productType: (m['productType'] ?? 'READY') as String,
        price: (m['price'] ?? 0) as int,
        wholesalePrice: (m['wholesalePrice'] ?? 0) as int,
        wholesaleMinQty: (m['wholesaleMinQty'] ?? 6) as int,
        bulkPrice: (m['bulkPrice'] ?? 0) as int,
        bulkMinQty: (m['bulkMinQty'] ?? 24) as int,
        stock: (m['stock'] ?? 0) as int,
        unit: (m['unit'] ?? 'قطعة') as String,
        unitStep: ((m['unitStep'] ?? 1) as num).toDouble(),
        pricingType: (m['pricingType'] ?? 'FIXED') as String,
        optionsJson: (m['optionsJson'] ?? '') as String,
        unitPrice: (m['unitPrice'] ?? 0) as int,
        stockType: (m['stockType'] ?? 'STOCK') as String,
        availableTimesJson: (m['availableTimesJson'] ?? '') as String,
        isSpecialPrice: (m['isSpecialPrice'] ?? 0) as int,
        unitPackQty: (m['unitPackQty'] ?? 1) as int,
        barcode: (m['barcode'] ?? '') as String,
        minStockAlert: (m['minStockAlert'] ?? 5) as int,
        supplierId: m['supplierId'] as int?,
        supplierName: (m['supplierName'] ?? '') as String,
        costPrice: (m['costPrice'] ?? 0) as int,
        reorderLevel: (m['reorderLevel'] ?? 10) as int,
        emoji: (m['emoji'] ?? '📦') as String,
        active: (m['active'] ?? 1) as int,
        image: (m['image'] ?? '') as String,
        imagesJson: (m['imagesJson'] ?? '') as String,
        variants: (m['variants'] ?? '') as String,
        variantsJson: (m['variantsJson'] ?? '') as String,
        attributesJson: (m['attributesJson'] ?? '') as String,
        spin360: (m['spin360'] ?? 0) as int,
        minOrderSteps: (m['minOrderSteps'] ?? 0) as int,
      );

  /// v16.14 خريطة سمات المنتج من القالب (خامة، ماركة، ضمان، أبعاد…)
  Map<String, String> get attributes {
    if (attributesJson.trim().isEmpty) return {};
    try {
      final m = (dart_convert.jsonDecode(attributesJson) as Map).cast<String, Object?>();
      return m.map((k, v) => MapEntry(k, '$v'));
    } catch (_) {
      return {};
    }
  }

  /// v16.13 صور التشكيلات (لون + صورة) — تُعرض كصور مصغرة في صفحة المنتج،
  /// والضغط على تشكيلة يستبدل الصورة الرئيسية المؤقتة للعرض.
  List<({String color, String image})> get variantPhotos {
    if (variantsJson.trim().isEmpty) return const [];
    try {
      final list = (dart_convert.jsonDecode(variantsJson) as List).cast<Map>();
      return list
          .map((e) => (color: (e['c'] ?? '') as String, image: (e['i'] ?? '') as String))
          .where((e) => e.image.isNotEmpty)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  /// سطور السمات من نص variants القديم: المقاسات/الألوان/الأبعاد/القدرة
  Map<String, String> get attributeSegments {
    final out = <String, String>{};
    for (final part in variants.split('|')) {
      final seg = part.trim();
      final i = seg.indexOf(':');
      if (i <= 0) continue;
      final k = seg.substring(0, i).trim();
      final v = seg.substring(i + 1).trim();
      if (k.isNotEmpty && v.isNotEmpty) out[k] = v;
    }
    return out;
  }

  // ============================================================
  // v16.11 مساعدات نظام إدخال المنتجات الجديد
  // ============================================================

  /// اسم المنتج مع الحجم — كما يراه الزبون: «رز بشاور - نص نفر»
  String get displayName => sizeName.trim().isEmpty ? name : '$name - ${sizeName.trim()}';

  /// خطوة الزيادة الفعلية — حماية من صفر وقيم سالبة
  double get stepUnits => unitStep <= 0 ? 1 : unitStep;

  /// تحويل خطوات السلة/المخزون إلى كمية بوحدة البيع: خطوتان × 0.5 = 1 نفر
  double stepsToUnits(int steps) => steps * stepUnits;

  /// تحويل كمية بوحدة البيع إلى خطوات صحيحة (أقل خطوة واحدة)
  int unitsToSteps(num units) {
    if (stepUnits <= 0) return units.round().clamp(1, 1 << 31);
    final s = (units / stepUnits).round();
    return s < 1 ? 1 : s;
  }

  /// نص الكمية بوحدة البيع: «نص نفر» / «1.5 كيلو» / «3 قطع»
  String stepsLabel(int steps) {
    final u = stepsToUnits(steps);
    final txt = u == u.roundToDouble() ? u.round().toString() : u.toString();
    return '$txt $unit';
  }

  /// نص رقم بلا وحدة: 12 أو 1.5 — لشارات «من 12 فأكثر»
  String unitsNumText(num u) => u == u.roundToDouble() ? u.round().toString() : u.toString();

  /// أدنى كمية الجملة بوحدة البيع (المخزن خطوات — العرض بوحدات التاجر)
  String get minWholesaleUnitsText => unitsNumText(stepsToUnits(wholesaleMinQty));

  /// أدنى كمية جملة الجملة بوحدة البيع
  String get minBulkUnitsText => unitsNumText(stepsToUnits(bulkMinQty));

  /// v16.16 نص أقل كمية للطلب بوحدة البيع — null يعني بلا قيد إضافي (الحد الطبيعي وحدة واحدة)
  String? get minOrderText =>
      minOrderSteps > 0 ? 'من ${unitsNumText(stepsToUnits(minOrderSteps))} $unit' : null;

  /// سعر الوحدة المعلن للعرض: للوزن سعر الكيلو، وغيره سعر الخطوة
  int get advertisedUnitPrice => pricingType == 'WEIGHT' && unitPrice > 0 ? unitPrice : price;

  bool get hasWholesale => wholesalePrice > 0;
  bool get hasBulk => bulkPrice > 0;

  /// عدد مستويات البيع المفعّلة (القاعدة: السعر الخاص يحتاج سعرين على الأقل)
  int get enabledTierCount => (price > 0 ? 1 : 0) + (wholesalePrice > 0 ? 1 : 0) + (bulkPrice > 0 ? 1 : 0);

  /// قاعدة قفل «طلب سعر خاص»: مقفل إلا إذا فعّل التاجر سعرين على الأقل
  bool get canUseSpecialPrice => enabledTierCount >= 2;
  bool get hasSpecialPrice => isSpecialPrice == 1 && canUseSpecialPrice;

  /// نوع التوفر
  bool get isPreparedStock => stockType == 'PREPARED';
  bool get isStockManaged => stockType == 'STOCK';
  bool get isTimeBased => stockType == 'TIME';
  bool get isOnDemand => stockType == 'ON_DEMAND';

  /// المنتجات المعدّة مسبقاً (المطاعم) والمخزون تعتمد عدّاد كمية؛ الخدمات وعند الطلب لا
  bool get tracksQuantity => isPreparedStock || isStockManaged;

  /// انتهت الكمية؟ (للمحضّر: «انتهت الكمية - غير متوفر اليوم»، للمخزون: نفد المخزون)
  bool get isOutOfStock => tracksQuantity && stock <= 0;

  /// شارة نوع التوفر للعرض
  String get stockTypeLabel {
    switch (stockType) {
      case 'PREPARED':
        return 'كمية محضّرة';
      case 'TIME':
        return 'حسب وقت الخدمة';
      case 'ON_DEMAND':
        return 'متوفر عند الطلب';
      default:
        return 'مخزون';
    }
  }

  /// شارة طريقة التسعير للعرض
  String get pricingTypeLabel {
    switch (pricingType) {
      case 'OPTIONS':
        return 'سعر حسب الخيارات';
      case 'WEIGHT':
        return 'سعر حسب الوحدة/الوزن';
      default:
        return 'سعر ثابت';
    }
  }

  /// شارة نوع المنتج للعرض
  String get productTypeLabel {
    switch (productType) {
      case 'CUSTOMIZABLE':
        return 'قابل للتخصيص';
      case 'WEIGHT':
        return 'بالوزن';
      case 'SERVICE':
        return 'خدمة حسب الطلب';
      default:
        return 'منتج جاهز';
    }
  }

  /// الصور الملتقطة — الأولى رئيسية
  List<String> get images {
    if (imagesJson.trim().isEmpty) return const [];
    try {
      final list = (dart_convert.jsonDecode(imagesJson) as List).cast<String>();
      return list;
    } catch (_) {
      return const [];
    }
  }

  /// الصورة المعروضة: الملتقطة إن وجدت وإلا فارغة (تُستكمل بالرمز في الواجهة)
  String get displayImage {
    final imgs = images;
    if (imgs.isNotEmpty) return imgs.first;
    return image;
  }

  bool get isLowStock => tracksQuantity && stock <= minStockAlert;
  bool get needsReorder => tracksQuantity && stock <= reorderLevel;
  String? get description => desc.isNotEmpty ? desc : null;

  /// سعر الخطوة الفعّال حسب كمية الخطوات — تحويل الجملة تلقائي: الزبون لا يختار المستوى، الكمية هي التي تختاره
  int effectivePriceForQty(int qty) {
    if (bulkPrice > 0 && bulkMinQty > 0 && qty >= bulkMinQty) {
      return bulkPrice;
    }
    if (wholesalePrice > 0 && wholesaleMinQty > 0 && qty >= wholesaleMinQty) {
      return wholesalePrice;
    }
    return price;
  }

  String tierLabelForQty(int qty) {
    if (bulkPrice > 0 && bulkMinQty > 0 && qty >= bulkMinQty) {
      return 'جملة الجملة';
    }
    if (wholesalePrice > 0 && wholesaleMinQty > 0 && qty >= wholesaleMinQty) {
      return 'جملة';
    }
    return 'تجزئة';
  }
}

/// فئة المنتجات (v16.11) — كيان مستقل: تقسيم دقيق لمنتجات القسم
/// مثل: قسم «ملابس وأزياء» فئاته فنايل/قمصان/أكوات/ملابس أطفال.
/// التفعيل/الإلغاء يتحكم بظهورها في شاشة الإدخال دون حذف منتجاتها.
class ProductCategory {
  final int id;
  final int storeId;
  final int? sectionId; // مرتبطة بقسم إدخال — قد تكون عامة بلا قسم
  final String name;
  final String emoji;
  final int sortIndex;
  final int active;
  final int? parentCategoryId; // v16.14 الفئة الفرعية — أب الفئة (null = فئة رئيسية)
  final String createdAt;

  ProductCategory({
    required this.id,
    required this.storeId,
    this.sectionId,
    required this.name,
    this.emoji = '🏷️',
    this.sortIndex = 0,
    this.active = 1,
    this.parentCategoryId,
    required this.createdAt,
  });

  factory ProductCategory.fromMap(Map<String, Object?> m) => ProductCategory(
        id: m['id'] as int,
        storeId: m['storeId'] as int,
        sectionId: m['sectionId'] as int?,
        name: (m['name'] ?? '') as String,
        emoji: (m['emoji'] ?? '🏷️') as String,
        sortIndex: (m['sortIndex'] ?? 0) as int,
        active: (m['active'] ?? 1) as int,
        parentCategoryId: m['parentCategoryId'] as int?,
        createdAt: (m['createdAt'] ?? '') as String,
      );

  bool get isActive => active == 1;
  bool get isChild => parentCategoryId != null;
}

/// v16.14 تشكيلة منتج مستقلة — نمط WooCommerce Variable Product /
/// PrestaShop Combination: توليفة (لون × مقاس ×…) لها سعر وكمية وباركود
/// وصورة خاصة، وتُدار مخزونياً ومبيعاتياً كوحدة مستقلة.
class ProductVariant {
  final int id;
  final int productId;
  final int storeId;
  final Map<String, String> options; // {"اللون":"أسود","المقاس":"M"}
  final String label; // «أسود / M»
  final int? price; // سعر صريح للتشكيلة (null = السعر الأساسي + الفرق)
  final int priceDelta; // فرق عن السعر الأساسي (يُضاف/يُخصم)
  final int stockSteps; // مخزون التشكيلة بالخطوات
  final String barcode; // باركود التشكيلة — يعمل في الكاشير والزبون
  final String image; // صورة التشكيلة
  final int active;

  const ProductVariant({
    required this.id,
    required this.productId,
    required this.storeId,
    required this.options,
    required this.label,
    this.price,
    this.priceDelta = 0,
    required this.stockSteps,
    this.barcode = '',
    this.image = '',
    this.active = 1,
  });

  factory ProductVariant.fromMap(Map<String, Object?> m) {
    Map<String, String> opts = {};
    try {
      final raw = (m['optionsJson'] ?? '') as String;
      if (raw.isNotEmpty) {
        opts = (dart_convert.jsonDecode(raw) as Map).cast<String, Object?>().map((k, v) => MapEntry(k, '$v'));
      }
    } catch (_) {}
    return ProductVariant(
      id: m['id'] as int,
      productId: m['productId'] as int,
      storeId: m['storeId'] as int,
      options: opts,
      label: (m['label'] ?? '') as String,
      price: m['price'] as int?,
      priceDelta: (m['priceDelta'] ?? 0) as int,
      stockSteps: (m['stockSteps'] ?? 0) as int,
      barcode: (m['barcode'] ?? '') as String,
      image: (m['image'] ?? '') as String,
      active: (m['active'] ?? 1) as int,
    );
  }

  bool get inStock => stockSteps > 0;
  bool get hasBarcode => barcode.trim().isNotEmpty;
}

class CartItem {
  final int id;
  final int userId;
  final int productId;
  final int qty;

  CartItem({required this.id, required this.userId, required this.productId, required this.qty});

  factory CartItem.fromMap(Map<String, Object?> m) => CartItem(
        id: m['id'] as int,
        userId: m['userId'] as int,
        productId: m['productId'] as int,
        qty: (m['qty'] ?? 1) as int,
      );
}

class Order {
  final int id;
  final String code;
  final int customerId;
  final int storeId;
  final int merchantId;
  final int? riderId;
  final int total;
  final int deliveryFee;
  final int commission;
  final String paymentMethod; // WALLET / CASH
  final String status;
  final String stage;
  final String deliveryPin;
  final String orderType; // DELIVERY, DINE_IN, TAKEAWAY
  final int? tableNumber;
  final double? clientRating;
  final String? clientReview;
  final String? pickedUpAt;
  final String address;
  final String note;
  final String deliveryMode;
  final int? deliveryOfficeId;
  final String createdAt;
  final String updatedAt;

  final String currency;

  Order({
    required this.id,
    required this.code,
    required this.customerId,
    required this.storeId,
    required this.merchantId,
    required this.riderId,
    required this.total,
    required this.deliveryFee,
    required this.commission,
    this.currency = 'YER',
    required this.paymentMethod,
    required this.status,
    this.stage = 'PENDING',
    this.deliveryPin = '1234',
    this.orderType = 'DELIVERY',
    this.tableNumber,
    this.clientRating,
    this.clientReview,
    this.pickedUpAt,
    required this.address,
    required this.note,
    this.deliveryMode = 'PLATFORM_DELIVERY',
    this.deliveryOfficeId,
    required this.createdAt,
    required this.updatedAt,
  });

  factory Order.fromMap(Map<String, Object?> m) => Order(
        id: m['id'] as int,
        code: m['code'] as String,
        customerId: m['customerId'] as int,
        storeId: m['storeId'] as int,
        merchantId: m['merchantId'] as int,
        riderId: m['riderId'] as int?,
        total: (m['total'] ?? 0) as int,
        deliveryFee: (m['deliveryFee'] ?? 0) as int,
        commission: (m['commission'] ?? 0) as int,
        currency: (m['currency'] ?? 'YER') as String,
        // توحيد طريقة الدفع: الخادم يرسل DIGITAL والمحرك المحلي WALLET — كلاهما
        // «مدفوع من المحفظة». بدون هذا التوحيد ظهرت الطلبات المدفوعة كـ«نقداً».
        paymentMethod: _normalizePay(m['paymentMethod']),
        status: m['status'] as String,
        stage: (m['stage'] ?? m['status'] ?? 'PENDING') as String,
        deliveryPin: (m['deliveryPin'] ?? '1234') as String,
        orderType: (m['orderType'] ?? 'DELIVERY') as String,
        tableNumber: m['tableNumber'] as int?,
        clientRating: m['clientRating'] != null ? (m['clientRating'] as num).toDouble() : null,
        clientReview: m['clientReview'] as String?,
        pickedUpAt: m['pickedUpAt'] as String?,
        address: (m['address'] ?? '') as String,
        note: (m['note'] ?? '') as String,
        deliveryMode: (m['deliveryMode'] ?? 'PLATFORM_DELIVERY') as String,
        deliveryOfficeId: m['deliveryOfficeId'] as int?,
        createdAt: (m['createdAt'] ?? '') as String,
        updatedAt: (m['updatedAt'] ?? '') as String,
      );

  String get orderCode => code;
  int get totalAmount => total;
  String get deliveryAddress => address;

  /// مدفوع مسبقاً من المحفظة (أمانة المنصة) — عكس الدفع نقداً عند الاستلام
  bool get isPrepaid => paymentMethod != 'CASH';

  /// المبلغ الإجمالي شامل أجور التوصيل
  int get grandTotal => total + deliveryFee;

  static String _normalizePay(dynamic raw) {
    final v = (raw ?? 'WALLET').toString().toUpperCase();
    if (v == 'CASH' || v == 'COD') return 'CASH';
    return 'WALLET';
  }
}

class PosShift {
  final int id;
  final int cashierId;
  final int storeId;
  final int openingFloat;
  final int? closingCash;
  final int? expectedCash;
  final String status; // OPEN / CLOSED
  final String? notes;
  final String openedAt;
  final String? closedAt;

  PosShift({
    required this.id,
    required this.cashierId,
    required this.storeId,
    required this.openingFloat,
    this.closingCash,
    this.expectedCash,
    required this.status,
    this.notes,
    required this.openedAt,
    this.closedAt,
  });

  factory PosShift.fromMap(Map<String, Object?> m) => PosShift(
        id: m['id'] as int,
        cashierId: m['cashierId'] as int,
        storeId: m['storeId'] as int,
        openingFloat: (m['openingFloat'] ?? 0) as int,
        closingCash: m['closingCash'] as int?,
        expectedCash: m['expectedCash'] as int?,
        status: (m['status'] ?? 'OPEN') as String,
        notes: m['notes'] as String?,
        openedAt: (m['openedAt'] ?? '') as String,
        closedAt: m['closedAt'] as String?,
      );
}

class PosHeldOrder {
  final int id;
  final int cashierId;
  final int storeId;
  final String? customerPhone;
  final String label;
  final int total;
  final String itemsJson;
  final String createdAt;

  PosHeldOrder({
    required this.id,
    required this.cashierId,
    required this.storeId,
    this.customerPhone,
    required this.label,
    required this.total,
    required this.itemsJson,
    required this.createdAt,
  });

  factory PosHeldOrder.fromMap(Map<String, Object?> m) => PosHeldOrder(
        id: m['id'] as int,
        cashierId: m['cashierId'] as int,
        storeId: m['storeId'] as int,
        customerPhone: m['customerPhone'] as String?,
        label: (m['label'] ?? '') as String,
        total: (m['total'] ?? 0) as int,
        itemsJson: (m['itemsJson'] ?? '[]') as String,
        createdAt: (m['createdAt'] ?? '') as String,
      );
}

class Coupon {
  final int id;
  final String code;
  final String title;
  final int? storeId;
  final int discountPercent;
  final int discountAmount;
  final int maxDiscount;
  final int minOrder;
  final int active;
  final int usedCount;
  final String createdAt;
  // v16.20 — قواعد كود الخصم الكاملة (مرآة الخادم)
  final int maxUses; // 0 = بلا حد كلي
  final int perUserLimit; // 0 = بلا حد لكل زبون
  final int? boundUserId; // كود شخصي من الدردشة — زبون واحد فقط
  final String? expiresAt; // null = لا تنتهي صلاحيته أبداً

  Coupon({
    required this.id,
    required this.code,
    this.title = '',
    this.storeId,
    required this.discountPercent,
    this.discountAmount = 0,
    required this.maxDiscount,
    required this.minOrder,
    required this.active,
    required this.usedCount,
    required this.createdAt,
    this.maxUses = 0,
    this.perUserLimit = 0,
    this.boundUserId,
    this.expiresAt,
  });

  factory Coupon.fromMap(Map<String, Object?> m) => Coupon(
        id: m['id'] as int,
        code: m['code'] as String,
        title: (m['title'] ?? '') as String,
        storeId: m['storeId'] as int?,
        discountPercent: (m['discountPercent'] ?? 10) as int,
        discountAmount: (m['discountAmount'] ?? 0) as int,
        maxDiscount: (m['maxDiscount'] ?? 500000) as int,
        minOrder: (m['minOrder'] ?? 0) as int,
        active: (m['active'] ?? 1) as int,
        usedCount: (m['usedCount'] ?? 0) as int,
        createdAt: (m['createdAt'] ?? '') as String,
        maxUses: (m['maxUses'] ?? 0) as int,
        perUserLimit: (m['perUserLimit'] ?? 0) as int,
        boundUserId: m['boundUserId'] as int?,
        expiresAt: m['expiresAt'] as String?,
      );

  /// صلاحية الكود الآن — انتهت أو لم تنتهِ بعد
  bool get isExpired =>
      expiresAt != null && DateTime.tryParse(expiresAt!) != null && DateTime.parse(expiresAt!).isBefore(DateTime.now());

  /// نوع الخصم للعرض
  String get kindLabel => discountAmount > 0 ? 'مبلغ ثابت' : 'نسبة $discountPercent%';
}

class MerchantOffer {
  final int id;
  final int storeId;
  final String title;
  final String desc;
  final int? productId;
  final int discountPercent;
  final int? offerPrice;
  final String badgeText;
  final int active;
  final String startsAt;
  final String expiresAt;
  final String createdAt;
  // v16.20 — حد الكمية: نفادها يوقف العرض ويرجع السعر الأصلي
  final int? quantityLimit; // null = بلا حد
  final int soldCount;
  final String offerMode;
  final String? bundleProductIds;

  MerchantOffer({
    required this.id,
    required this.storeId,
    required this.title,
    required this.desc,
    this.productId,
    required this.discountPercent,
    this.offerPrice,
    this.badgeText = 'عرض خاص 🔥',
    required this.active,
    required this.startsAt,
    required this.expiresAt,
    required this.createdAt,
    this.quantityLimit,
    this.soldCount = 0,
    this.offerMode = 'SINGLE',
    this.bundleProductIds,
  });

  factory MerchantOffer.fromMap(Map<String, Object?> m) => MerchantOffer(
        id: m['id'] as int,
        storeId: m['storeId'] as int,
        title: (m['title'] ?? '') as String,
        desc: (m['desc'] ?? '') as String,
        productId: m['productId'] as int?,
        discountPercent: (m['discountPercent'] ?? 0) as int,
        offerPrice: m['offerPrice'] as int?,
        badgeText: (m['badgeText'] ?? 'عرض خاص 🔥') as String,
        active: (m['active'] ?? 1) as int,
        startsAt: (m['startsAt'] ?? '') as String,
        expiresAt: (m['expiresAt'] ?? '') as String,
        createdAt: (m['createdAt'] ?? '') as String,
        quantityLimit: m['quantityLimit'] as int?,
        soldCount: (m['soldCount'] ?? 0) as int,
        offerMode: (m['offerMode'] ?? 'SINGLE') as String,
        bundleProductIds: m['bundleProductIds'] as String?,
      );
  bool get isBundle => offerMode == 'BUNDLE';
  List<int> get bundleIdsList {
    if (bundleProductIds == null || bundleProductIds!.trim().isEmpty) return const [];
    try {
      final raw = dart_convert.jsonDecode(bundleProductIds!) as List;
      return raw.map((e) => (e as num).toInt()).toList();
    } catch (_) {
      return const [];
    }
  }

  /// العرض حي الآن (الموعد يسمح + لم تنفد الكمية إن وُجد حد)
  bool get liveNow {
    final now = DateTime.now();
    final s = DateTime.tryParse(startsAt);
    final e = DateTime.tryParse(expiresAt);
    final inWindow = s != null && e != null && !now.isBefore(s) && now.isBefore(e);
    final qtyOk = quantityLimit == null || soldCount < quantityLimit!;
    return active == 1 && inWindow && qtyOk;
  }

  /// الأيام المتبقية للعرض (لعرضها للزبون)
  int get daysLeft {
    final e = DateTime.tryParse(expiresAt);
    if (e == null) return 0;
    final diff = e.difference(DateTime.now());
    return diff.isNegative ? 0 : diff.inDays + (diff.inSeconds % 86400 == 0 ? 0 : 1);
  }
}

// ============================================================
// v16.20 — الإعلانات بالنقاط + محفظة النقاط (مرآة الخادم)
// ============================================================
class AdCampaign {
  final int id;
  final int storeId;
  final String title;
  final String body;
  final String? mediaPath;
  final String mediaKind; // image | video
  final String linkKind; // STORE | PRODUCT
  final String? linkRef;
  final String scopeType; // DISTRICT | CITY | GOVERNORATE | COUNTRY | RADIUS
  final String scopeName;
  final double? radiusKm;
  final int durationDays; // 1 | 3 | 7 | 30
  final int costPoints;
  final String startsAt;
  final String endsAt;
  final String status; // PENDING | ACTIVE | ENDED | REJECTED | PAUSED
  final int viewsCount;
  final int clicksCount;
  final int storeVisitsCount;
  final String createdAt;

  AdCampaign({
    required this.id,
    required this.storeId,
    required this.title,
    this.body = '',
    this.mediaPath,
    this.mediaKind = 'image',
    this.linkKind = 'STORE',
    this.linkRef,
    this.scopeType = 'CITY',
    this.scopeName = '',
    this.radiusKm,
    required this.durationDays,
    required this.costPoints,
    required this.startsAt,
    required this.endsAt,
    this.status = 'ACTIVE',
    this.viewsCount = 0,
    this.clicksCount = 0,
    this.storeVisitsCount = 0,
    required this.createdAt,
  });

  factory AdCampaign.fromMap(Map<String, Object?> m) => AdCampaign(
        id: m['id'] as int,
        storeId: m['storeId'] as int,
        title: (m['title'] ?? '') as String,
        body: (m['body'] ?? '') as String,
        mediaPath: m['mediaPath'] as String?,
        mediaKind: (m['mediaKind'] ?? 'image') as String,
        linkKind: (m['linkKind'] ?? 'STORE') as String,
        linkRef: m['linkRef'] as String?,
        scopeType: (m['scopeType'] ?? 'CITY') as String,
        scopeName: (m['scopeName'] ?? '') as String,
        radiusKm: m['radiusKm'] as double?,
        durationDays: (m['durationDays'] ?? 1) as int,
        costPoints: (m['costPoints'] ?? 0) as int,
        startsAt: (m['startsAt'] ?? '') as String,
        endsAt: (m['endsAt'] ?? '') as String,
        status: (m['status'] ?? 'ACTIVE') as String,
        viewsCount: (m['viewsCount'] ?? 0) as int,
        clicksCount: (m['clicksCount'] ?? 0) as int,
        storeVisitsCount: (m['storeVisitsCount'] ?? 0) as int,
        createdAt: (m['createdAt'] ?? '') as String,
      );

  bool get isRunning =>
      status == 'ACTIVE' &&
      !DateTime.now().isBefore(DateTime.tryParse(startsAt) ?? DateTime.now()) &&
      DateTime.now().isBefore(DateTime.tryParse(endsAt) ?? DateTime.now());

  String get scopeLabel {
    switch (scopeType) {
      case 'DISTRICT':
        return 'حي $scopeName';
      case 'CITY':
        return 'مدينة $scopeName';
      case 'GOVERNORATE':
        return 'محافظة $scopeName';
      case 'COUNTRY':
        return 'كل اليمن';
      case 'RADIUS':
        return 'نطاق ${radiusKm?.toStringAsFixed(0)} كم حول $scopeName';
      default:
        return scopeName;
    }
  }

  String get statusLabel {
    switch (status) {
      case 'PENDING':
        return 'قيد المراجعة';
      case 'ACTIVE':
        return 'يعمل الآن';
      case 'ENDED':
        return 'منتهي';
      case 'REJECTED':
        return 'مرفوض';
      case 'PAUSED':
        return 'موقوف مؤقتاً';
      default:
        return status;
    }
  }
}

/// ثمن النطاق بالنقاط لليوم — التكلفة = سعر النطاق × المدة (مرآة الخادم)
const Map<String, int> kAdScopePricePerDay = {
  'DISTRICT': 30,
  'CITY': 100,
  'GOVERNORATE': 250,
  'COUNTRY': 500,
  'RADIUS': 80,
};

const Map<String, String> kAdScopeLabelAr = {
  'DISTRICT': 'حي (شارع/حي محدد)',
  'CITY': 'مدينة',
  'GOVERNORATE': 'محافظة',
  'COUNTRY': 'كل اليمن (وطني)',
  'RADIUS': 'نطاق دائري بالخريطة',
};

const List<int> kAdDurations = [1, 3, 7, 30];

class PointsWallet {
  final int id;
  final int ownerId;
  final int storeId;
  final int balancePoints;
  final int totalBought;
  final int totalSpent;
  final String updatedAt;
  final String createdAt;

  PointsWallet({
    required this.id,
    required this.ownerId,
    required this.storeId,
    this.balancePoints = 0,
    this.totalBought = 0,
    this.totalSpent = 0,
    required this.updatedAt,
    required this.createdAt,
  });

  factory PointsWallet.fromMap(Map<String, Object?> m) => PointsWallet(
        id: m['id'] as int,
        ownerId: m['ownerId'] as int,
        storeId: m['storeId'] as int,
        balancePoints: (m['balancePoints'] ?? 0) as int,
        totalBought: (m['totalBought'] ?? 0) as int,
        totalSpent: (m['totalSpent'] ?? 0) as int,
        updatedAt: (m['updatedAt'] ?? '') as String,
        createdAt: (m['createdAt'] ?? '') as String,
      );
}

class PointsLog {
  final int id;
  final int ownerId;
  final int storeId;
  final int delta;
  final String kind; // BUY | AD
  final int? refId;
  final String? note;
  final String createdAt;

  PointsLog({
    required this.id,
    required this.ownerId,
    required this.storeId,
    required this.delta,
    required this.kind,
    this.refId,
    this.note,
    required this.createdAt,
  });

  factory PointsLog.fromMap(Map<String, Object?> m) => PointsLog(
        id: m['id'] as int,
        ownerId: m['ownerId'] as int,
        storeId: m['storeId'] as int,
        delta: (m['delta'] ?? 0) as int,
        kind: (m['kind'] ?? '') as String,
        refId: m['refId'] as int?,
        note: m['note'] as String?,
        createdAt: (m['createdAt'] ?? '') as String,
      );
}

class ProductModifier {
  final int id;
  final int storeId;
  final String title;
  final int extraPrice;
  final String category;
  final int active;
  final String createdAt;

  ProductModifier({
    required this.id,
    required this.storeId,
    required this.title,
    required this.extraPrice,
    this.category = 'عام',
    required this.active,
    required this.createdAt,
  });

  factory ProductModifier.fromMap(Map<String, Object?> m) => ProductModifier(
        id: m['id'] as int,
        storeId: m['storeId'] as int,
        title: (m['title'] ?? '') as String,
        extraPrice: (m['extraPrice'] ?? 0) as int,
        category: (m['category'] ?? 'عام') as String,
        active: (m['active'] ?? 1) as int,
        createdAt: (m['createdAt'] ?? '') as String,
      );
}

class AuditLog {
  final int id;
  final int? actorId;
  final String action;
  final String details;
  final String createdAt;

  AuditLog({
    required this.id,
    this.actorId,
    required this.action,
    required this.details,
    required this.createdAt,
  });

  factory AuditLog.fromMap(Map<String, Object?> m) => AuditLog(
        id: m['id'] as int,
        actorId: m['actorId'] as int?,
        action: (m['action'] ?? '') as String,
        details: (m['details'] ?? '') as String,
        createdAt: (m['createdAt'] ?? '') as String,
      );
}

class OrderItem {
  final int id;
  final int orderId;
  final int productId;
  final String name;
  final int price;
  final int qty;
  final String note; // v16.12 أمر الزبون الكتابي/الصوتي على المنتج (بالفين سمك…)

  OrderItem({required this.id, required this.orderId, required this.productId, required this.name, required this.price, required this.qty, this.note = ''});

  factory OrderItem.fromMap(Map<String, Object?> m) => OrderItem(
        id: m['id'] as int,
        orderId: m['orderId'] as int,
        productId: (m['productId'] ?? 0) as int,
        name: m['name'] as String,
        price: (m['price'] ?? 0) as int,
        qty: (m['qty'] ?? 1) as int,
        note: (m['note'] ?? '') as String,
      );
}

class NotificationRow {
  final int id;
  final int userId;
  final String title;
  final String body;
  final String type;
  final int read;
  final String createdAt;
  /// معرّف الإشعار على الخادم (null للإشعارات المحلية) — لمزامنة حالة القراءة
  final String? serverId;

  NotificationRow({required this.id, required this.userId, required this.title, required this.body, required this.type, required this.read, required this.createdAt, this.serverId});

  factory NotificationRow.fromMap(Map<String, Object?> m) => NotificationRow(
        id: m['id'] as int,
        userId: m['userId'] as int,
        title: m['title'] as String,
        body: m['body'] as String,
        type: (m['type'] ?? 'system') as String,
        read: (m['read'] ?? 0) as int,
        createdAt: (m['createdAt'] ?? '') as String,
        serverId: m['serverId']?.toString(),
      );
}

class BillProvider {
  final int id;
  final String name;
  final String category;
  final String emoji;
  final String countryCode;
  final String currency;
  final int myUsage;

  BillProvider({
    required this.id,
    required this.name,
    required this.category,
    required this.emoji,
    this.countryCode = 'YE',
    this.currency = 'YER',
    this.myUsage = 0,
  });

  factory BillProvider.fromMap(Map<String, Object?> m, {int myUsage = 0}) => BillProvider(
        id: m['id'] as int,
        name: m['name'] as String,
        category: (m['category'] ?? '') as String,
        emoji: (m['emoji'] ?? '🧾') as String,
        countryCode: (m['countryCode'] ?? 'YE') as String,
        currency: (m['currency'] ?? 'YER') as String,
        myUsage: myUsage > 0 ? myUsage : ((m['myUsage'] as int?) ?? 0),
      );
}

class BillFavorite {
  final int id;
  final int userId;
  final int providerId;
  final String providerName;
  final String category;
  final String emoji;
  final String currency;
  final String accountNumber;
  final String? label;
  final String createdAt;

  BillFavorite({
    required this.id,
    required this.userId,
    required this.providerId,
    required this.providerName,
    required this.category,
    required this.emoji,
    required this.currency,
    required this.accountNumber,
    this.label,
    required this.createdAt,
  });

  factory BillFavorite.fromMap(Map<String, Object?> m) => BillFavorite(
        id: m['id'] as int,
        userId: m['userId'] as int,
        providerId: m['providerId'] as int,
        providerName: (m['providerName'] ?? '') as String,
        category: (m['category'] ?? '') as String,
        emoji: (m['emoji'] ?? '🧾') as String,
        currency: (m['currency'] ?? 'YER') as String,
        accountNumber: (m['accountNumber'] ?? '') as String,
        label: m['label'] as String?,
        createdAt: (m['createdAt'] ?? '') as String,
      );
}

class FamilyMemberView {
  final int memberId;
  final int userId;
  final String name;
  final String phone;
  final String country;
  final bool isVerified;
  final bool isFamilyRestricted;
  /// صلة القرابة: أخ/أخت/ابن/ابنة/زوجة/أب/أم (REQ العميل 30/11)
  final String? relationship;
  final String avatar;
  final double monthlyUsd;
  final double dailyLimitUsd;
  final double monthlyLimitUsd;

  FamilyMemberView({
    required this.memberId,
    this.relationship,
    required this.userId,
    required this.name,
    required this.phone,
    required this.country,
    required this.isVerified,
    this.isFamilyRestricted = false,
    required this.avatar,
    required this.monthlyUsd,
    required this.dailyLimitUsd,
    required this.monthlyLimitUsd,
  });
}

class CashierSale {
  final int id;
  final String code;
  final int cashierId;
  final int storeId;
  final int? customerId;
  final int amount;
  final int fee;
  final String saleType; // DIGITAL / CASH / SPLIT
  // v16.19 (تدقيق): الجزء النقدي من البيع المجزأ — 0 لغير المجزأ
  final int cashPart;
  final String createdAt;

  CashierSale({required this.id, required this.code, required this.cashierId, required this.storeId, required this.customerId, required this.amount, required this.fee, required this.saleType, this.cashPart = 0, required this.createdAt});

  factory CashierSale.fromMap(Map<String, Object?> m) => CashierSale(
        id: m['id'] as int,
        code: m['code'] as String,
        cashierId: m['cashierId'] as int,
        storeId: m['storeId'] as int,
        customerId: m['customerId'] as int?,
        amount: (m['amount'] ?? 0) as int,
        fee: (m['fee'] ?? 0) as int,
        saleType: (m['saleType'] ?? 'DIGITAL') as String,
        cashPart: (m['cashPart'] ?? 0) as int,
        createdAt: (m['createdAt'] ?? '') as String,
      );
}

class FamilyGroup {
  final int id;
  final int headUserId;
  final String name;
  final String createdAt;

  FamilyGroup({required this.id, required this.headUserId, required this.name, required this.createdAt});

  factory FamilyGroup.fromMap(Map<String, Object?> m) => FamilyGroup(
        id: m['id'] as int,
        headUserId: m['headUserId'] as int,
        name: m['name'] as String,
        createdAt: (m['createdAt'] ?? '') as String,
      );
}

class RewardState {
  final int userId;
  final int points;

  RewardState({required this.userId, required this.points});

  factory RewardState.fromMap(Map<String, Object?> m) => RewardState(userId: m['userId'] as int, points: (m['points'] ?? 0) as int);
}

class Sanction {
  final int id;
  final String phone;
  final String fullName;
  final String country;
  final String reason;
  final int active;
  final String createdAt;

  Sanction({
    required this.id,
    required this.phone,
    this.fullName = '',
    this.country = 'YE',
    required this.reason,
    required this.active,
    required this.createdAt,
  });

  factory Sanction.fromMap(Map<String, Object?> m) => Sanction(
        id: m['id'] as int,
        phone: (m['phone'] ?? '') as String,
        fullName: (m['fullName'] ?? m['phone'] ?? '') as String,
        country: (m['country'] ?? 'YE') as String,
        reason: (m['reason'] ?? '') as String,
        active: (m['active'] ?? 1) as int,
        createdAt: (m['createdAt'] ?? '') as String,
      );
}

class RefundConsent {
  final int id;
  final int merchantId;
  final int userId;
  final int amount;
  final String note;
  final String status; // PENDING / APPROVED / REJECTED
  final String createdAt;
  final String? resolvedAt;

  RefundConsent({required this.id, required this.merchantId, required this.userId, required this.amount, required this.note, required this.status, required this.createdAt, required this.resolvedAt});

  factory RefundConsent.fromMap(Map<String, Object?> m) => RefundConsent(
        id: m['id'] as int,
        merchantId: m['merchantId'] as int,
        userId: m['userId'] as int,
        amount: (m['amount'] ?? 0) as int,
        note: (m['note'] ?? '') as String,
        status: m['status'] as String,
        createdAt: (m['createdAt'] ?? '') as String,
        resolvedAt: m['resolvedAt'] as String?,
      );
}

class JoinRequest {
  final int id;
  final int? submittedByUserId;
  final String applicantName;
  final String phone;
  final String username;
  final String passwordHash;
  final String bizName;
  final String topCategory;
  final String activityType;
  final String city;
  final String street;
  final String status; // PENDING / APPROVED / REJECTED
  final String? mapCoords;
  final String? licenseImageRef;
  final String? reviewNote;
  final int? createdUserId;
  final int? createdStoreId;
  final String createdAt;
  final String? resolvedAt;

  JoinRequest({
    required this.id,
    this.submittedByUserId,
    required this.applicantName,
    required this.phone,
    required this.username,
    required this.passwordHash,
    required this.bizName,
    required this.topCategory,
    required this.activityType,
    required this.city,
    required this.street,
    this.mapCoords,
    this.licenseImageRef,
    required this.status,
    this.reviewNote,
    this.createdUserId,
    this.createdStoreId,
    required this.createdAt,
    this.resolvedAt,
  });

  factory JoinRequest.fromMap(Map<String, Object?> m) => JoinRequest(
        id: m['id'] as int,
        submittedByUserId: m['submittedByUserId'] as int?,
        applicantName: (m['applicantName'] ?? '') as String,
        phone: (m['phone'] ?? '') as String,
        username: (m['username'] ?? '') as String,
        passwordHash: (m['passwordHash'] ?? '') as String,
        bizName: (m['bizName'] ?? '') as String,
        topCategory: (m['topCategory'] ?? '') as String,
        activityType: (m['activityType'] ?? '') as String,
        city: (m['city'] ?? '') as String,
        street: (m['street'] ?? '') as String,
        mapCoords: m['mapCoords'] as String?,
        licenseImageRef: m['licenseImageRef'] as String?,
        status: (m['status'] ?? 'PENDING') as String,
        reviewNote: m['reviewNote'] as String?,
        createdUserId: m['createdUserId'] as int?,
        createdStoreId: m['createdStoreId'] as int?,
        createdAt: (m['createdAt'] ?? '') as String,
        resolvedAt: m['resolvedAt'] as String?,
      );
}

/// الغرف — تسجيل مزود خدمة ذاتي (REQ العميل 29/11)
/// شبكة واي فاي محلية أو غرفة شركة توصيل — الاعتماد للإدارة حصراً
class ProviderReg {
  static const kindWifi = 'WIFI_NETWORK';
  static const kindDelivery = 'DELIVERY_COMPANY';

  final String id;
  final String kind;
  final int? submittedByUserId;
  final String companyName;
  final String contactName;
  final String phone;
  final String city;
  final String? area;
  final String? details;
  final String? licenseImageRef;
  final String status; // PENDING / APPROVED / REJECTED
  final String? reviewNote;
  final String createdAt;
  final String? resolvedAt;

  ProviderReg({
    required this.id,
    required this.kind,
    this.submittedByUserId,
    required this.companyName,
    required this.contactName,
    required this.phone,
    required this.city,
    this.area,
    this.details,
    this.licenseImageRef,
    required this.status,
    this.reviewNote,
    required this.createdAt,
    this.resolvedAt,
  });

  bool get isWifi => kind == kindWifi;
  String get kindLabel => isWifi ? 'شبكة واي فاي' : 'شركة توصيل';

  factory ProviderReg.fromMap(Map<String, Object?> m) => ProviderReg(
        // الخادم يعيد id نصياً (uuid) والمحلي رقمياً — نوحّدها كنص
        id: m['id']?.toString() ?? '',
        kind: (m['kind'] ?? kindWifi) as String,
        submittedByUserId: m['submittedByUserId'] is int ? m['submittedByUserId'] as int : int.tryParse('${m['submittedByUserId']}'),
        companyName: (m['companyName'] ?? '') as String,
        contactName: (m['contactName'] ?? '') as String,
        phone: (m['phone'] ?? '') as String,
        city: (m['city'] ?? '') as String,
        area: m['area'] as String?,
        details: m['details'] as String?,
        licenseImageRef: m['licenseImageRef'] as String?,
        status: (m['status'] ?? 'PENDING') as String,
        reviewNote: m['reviewNote'] as String?,
        createdAt: (m['createdAt'] ?? '') as String,
        resolvedAt: m['resolvedAt'] as String?,
      );

  factory ProviderReg.fromApi(Map<String, dynamic> j) => ProviderReg(
        id: (j['id'] ?? '') as String,
        kind: (j['kind'] ?? kindWifi) as String,
        submittedByUserId: null,
        companyName: (j['companyName'] ?? '') as String,
        contactName: (j['contactName'] ?? '') as String,
        phone: (j['phone'] ?? '') as String,
        city: (j['city'] ?? '') as String,
        area: j['area'] as String?,
        details: j['details'] as String?,
        licenseImageRef: null,
        status: (j['status'] ?? 'PENDING') as String,
        reviewNote: j['reviewNote'] as String?,
        createdAt: (j['createdAt'] ?? '') as String,
        resolvedAt: j['resolvedAt'] as String?,
      );
}

/// نتيجة عملية مالية موحّدة
class OpResult {
  final bool ok;
  final String message;
  final Map<String, Object?> data;

  OpResult(this.ok, this.message, {this.data = const {}});

  @override
  String toString() => message;
}

/// رابط الدفع المعلق والضمان المالي (P2P Escrow)
class EscrowLink {
  final int id;
  final String code;
  final int creatorUserId;
  final int? buyerUserId;
  final int amount;
  final String currency;
  final String title;
  final String desc;
  final String status; // ACTIVE, FUNDED, COMPLETED, CANCELLED
  final String createdAt;
  final String? completedAt;

  EscrowLink({
    required this.id,
    required this.code,
    required this.creatorUserId,
    this.buyerUserId,
    required this.amount,
    required this.currency,
    required this.title,
    required this.desc,
    required this.status,
    required this.createdAt,
    this.completedAt,
  });

  factory EscrowLink.fromMap(Map<String, Object?> m) => EscrowLink(
        id: m['id'] as int,
        code: m['code'] as String,
        creatorUserId: m['creatorUserId'] as int,
        buyerUserId: m['buyerUserId'] as int?,
        amount: m['amount'] as int,
        currency: (m['currency'] ?? 'YER') as String,
        title: (m['title'] ?? '') as String,
        desc: (m['desc'] ?? '') as String,
        status: (m['status'] ?? 'ACTIVE') as String,
        createdAt: (m['createdAt'] ?? '') as String,
        completedAt: m['completedAt'] as String?,
      );
}

/// فاتورة مقسمة مع الأصدقاء
class SplitBill {
  final int id;
  final String code;
  final int? orderId;
  final int creatorUserId;
  final int totalAmount;
  final String currency;
  final String title;
  final String status;
  final String createdAt;
  final List<SplitBillParticipant> participants;

  SplitBill({
    required this.id,
    required this.code,
    this.orderId,
    required this.creatorUserId,
    required this.totalAmount,
    required this.currency,
    required this.title,
    required this.status,
    required this.createdAt,
    this.participants = const [],
  });

  factory SplitBill.fromMap(Map<String, Object?> m, [List<SplitBillParticipant> parts = const []]) => SplitBill(
        id: m['id'] as int,
        code: m['code'] as String,
        orderId: m['orderId'] as int?,
        creatorUserId: m['creatorUserId'] as int,
        totalAmount: m['totalAmount'] as int,
        currency: (m['currency'] ?? 'YER') as String,
        title: (m['title'] ?? 'تقسيم فاتورة') as String,
        status: (m['status'] ?? 'PENDING') as String,
        createdAt: (m['createdAt'] ?? '') as String,
        participants: parts,
      );
}

class SplitBillParticipant {
  final int id;
  final int splitBillId;
  final String phone;
  final String name;
  final int amount;
  final String status; // PENDING, PAID
  final String? paidAt;

  SplitBillParticipant({
    required this.id,
    required this.splitBillId,
    required this.phone,
    required this.name,
    required this.amount,
    required this.status,
    this.paidAt,
  });

  factory SplitBillParticipant.fromMap(Map<String, Object?> m) => SplitBillParticipant(
        id: m['id'] as int,
        splitBillId: m['splitBillId'] as int,
        phone: (m['phone'] ?? '') as String,
        name: (m['name'] ?? '') as String,
        amount: m['amount'] as int,
        status: (m['status'] ?? 'PENDING') as String,
        paidAt: m['paidAt'] as String?,
      );
}

/// حوالة دورية مجدولة
class RecurringPayment {
  final int id;
  final int userId;
  final String recipientPhone;
  final int amount;
  final String currency;
  final String title;
  final String frequency; // WEEKLY, MONTHLY
  final String nextRunAt;
  final bool active;
  final String createdAt;

  RecurringPayment({
    required this.id,
    required this.userId,
    required this.recipientPhone,
    required this.amount,
    required this.currency,
    required this.title,
    required this.frequency,
    required this.nextRunAt,
    required this.active,
    required this.createdAt,
  });

  factory RecurringPayment.fromMap(Map<String, Object?> m) => RecurringPayment(
        id: m['id'] as int,
        userId: m['userId'] as int,
        recipientPhone: (m['recipientPhone'] ?? '') as String,
        amount: m['amount'] as int,
        currency: (m['currency'] ?? 'YER') as String,
        title: (m['title'] ?? '') as String,
        frequency: (m['frequency'] ?? 'MONTHLY') as String,
        nextRunAt: (m['nextRunAt'] ?? '') as String,
        active: (m['active'] ?? 1) == 1,
        createdAt: (m['createdAt'] ?? '') as String,
      );
}

/// عنوان توصيل محفوظ
class SavedAddress {
  final int id;
  final int userId;
  final String label;
  final String emoji;
  final String city;
  final String street;
  final String details;
  final bool isDefault;

  SavedAddress({
    required this.id,
    required this.userId,
    required this.label,
    required this.emoji,
    required this.city,
    required this.street,
    required this.details,
    required this.isDefault,
  });

  factory SavedAddress.fromMap(Map<String, Object?> m) => SavedAddress(
        id: m['id'] as int,
        userId: m['userId'] as int,
        label: (m['label'] ?? '') as String,
        emoji: (m['emoji'] ?? '🏠') as String,
        city: (m['city'] ?? 'صنعاء') as String,
        street: (m['street'] ?? '') as String,
        details: (m['details'] ?? '') as String,
        isDefault: (m['isDefault'] ?? 0) == 1,
      );
}

/// توريد نقد الكابتن للتاجر/الكاشير
class DriverSettlement {
  final int id;
  final int driverId;
  final int storeId;
  final int cashAmount;
  final int orderCount;
  final String status;
  final String settledAt;

  DriverSettlement({
    required this.id,
    required this.driverId,
    required this.storeId,
    required this.cashAmount,
    required this.orderCount,
    required this.status,
    required this.settledAt,
  });

  factory DriverSettlement.fromMap(Map<String, Object?> m) => DriverSettlement(
        id: m['id'] as int,
        driverId: m['driverId'] as int,
        storeId: m['storeId'] as int,
        cashAmount: m['cashAmount'] as int,
        orderCount: (m['orderCount'] ?? 1) as int,
        status: (m['status'] ?? 'CONFIRMED') as String,
        settledAt: (m['settledAt'] ?? '') as String,
      );
}

/// نزاع مالي أو شكوى طلب
class Dispute {
  final int id;
  final int? orderId;
  final int complainantUserId;
  final int? respondentUserId;
  final String reason;
  final int amount;
  final String status; // OPEN, RESOLVED, REJECTED
  final String? resolution;
  final String createdAt;
  final String? resolvedAt;

  Dispute({
    required this.id,
    this.orderId,
    required this.complainantUserId,
    this.respondentUserId,
    required this.reason,
    required this.amount,
    required this.status,
    this.resolution,
    required this.createdAt,
    this.resolvedAt,
  });

  factory Dispute.fromMap(Map<String, Object?> m) => Dispute(
        id: m['id'] as int,
        orderId: m['orderId'] as int?,
        complainantUserId: m['complainantUserId'] as int,
        respondentUserId: m['respondentUserId'] as int?,
        reason: (m['reason'] ?? '') as String,
        amount: (m['amount'] ?? 0) as int,
        status: (m['status'] ?? 'OPEN') as String,
        resolution: m['resolution'] as String?,
        createdAt: (m['createdAt'] ?? '') as String,
        resolvedAt: m['resolvedAt'] as String?,
      );
}

/// طلب سحب أرباح المتجر للحساب البنكي أو المحفظة أو الوكيل
class StorePayoutRequest {
  final int id;
  final int storeId;
  final int merchantUserId;
  final int amount;
  final String currency;
  final String bankName;
  final String accountIban;
  final String payoutMethod; // BANK, WALLET, AGENT
  final String status; // PENDING, APPROVED, REJECTED
  final String createdAt;
  final String? resolvedAt;

  StorePayoutRequest({
    required this.id,
    required this.storeId,
    required this.merchantUserId,
    required this.amount,
    required this.currency,
    required this.bankName,
    required this.accountIban,
    this.payoutMethod = 'BANK',
    required this.status,
    required this.createdAt,
    this.resolvedAt,
  });

  factory StorePayoutRequest.fromMap(Map<String, Object?> m) => StorePayoutRequest(
        id: m['id'] as int,
        storeId: m['storeId'] as int,
        merchantUserId: m['merchantUserId'] as int,
        amount: m['amount'] as int,
        currency: (m['currency'] ?? 'YER') as String,
        bankName: (m['bankName'] ?? '') as String,
        accountIban: (m['accountIban'] ?? '') as String,
        payoutMethod: (m['payoutMethod'] ?? 'BANK') as String,
        status: (m['status'] ?? 'PENDING') as String,
        createdAt: (m['createdAt'] ?? '') as String,
        resolvedAt: m['resolvedAt'] as String?,
      );
}

/// باقة مكافآت الإحالة
class ReferralPack {
  final int id;
  final int userId;
  final int targetCount;
  final int rewardPoints;
  final int currentCount;
  final String status; // IN_PROGRESS, COMPLETED
  final String createdAt;
  final String? completedAt;

  ReferralPack({
    required this.id,
    required this.userId,
    required this.targetCount,
    required this.rewardPoints,
    required this.currentCount,
    required this.status,
    required this.createdAt,
    this.completedAt,
  });

  factory ReferralPack.fromMap(Map<String, Object?> m) => ReferralPack(
        id: m['id'] as int,
        userId: m['userId'] as int,
        targetCount: (m['targetCount'] ?? 5) as int,
        rewardPoints: (m['rewardPoints'] ?? 500) as int,
        currentCount: (m['currentCount'] ?? 0) as int,
        status: (m['status'] ?? 'IN_PROGRESS') as String,
        createdAt: (m['createdAt'] ?? '') as String,
        completedAt: m['completedAt'] as String?,
      );

  bool get isCompleted => status == 'COMPLETED';
  double get progress => targetCount > 0 ? (currentCount / targetCount).clamp(0.0, 1.0) : 0.0;
}

/// طلب توريد نقدية من الفرع للمركز الرئيسي
class SupplyRequest {
  final int id;
  final int branchStoreId;
  final int hqStoreId;
  final int amount;
  final String currency;
  final String status; // PENDING_APPROVAL, EXECUTED, REJECTED
  final String createdAt;
  final String? resolvedAt;
  final String? branchName;
  final String? hqName;

  SupplyRequest({
    required this.id,
    required this.branchStoreId,
    required this.hqStoreId,
    required this.amount,
    required this.currency,
    required this.status,
    required this.createdAt,
    this.resolvedAt,
    this.branchName,
    this.hqName,
  });

  factory SupplyRequest.fromMap(Map<String, Object?> m) => SupplyRequest(
        id: m['id'] as int,
        branchStoreId: m['branchStoreId'] as int,
        hqStoreId: m['hqStoreId'] as int,
        amount: m['amount'] as int,
        currency: (m['currency'] ?? 'YER') as String,
        status: (m['status'] ?? 'PENDING_APPROVAL') as String,
        createdAt: (m['createdAt'] ?? '') as String,
        resolvedAt: m['resolvedAt'] as String?,
        branchName: m['branchName'] as String?,
        hqName: m['hqName'] as String?,
      );
}

/// استفسار العميل الموجه للمتجر أو الكاشير (مطابقة client-market.tsx و pos-portal.tsx)
class StoreInquiry {
  final int id;
  final int storeId;
  final int userId;
  final String message;
  final String? reply;
  final String status; // OPEN, ANSWERED, CLOSED
  final int? repliedByUserId;
  final String createdAt;
  final String? repliedAt;
  final String? userName;
  final String? userPhone;
  final String? storeName;

  StoreInquiry({
    required this.id,
    required this.storeId,
    required this.userId,
    required this.message,
    this.reply,
    required this.status,
    this.repliedByUserId,
    required this.createdAt,
    this.repliedAt,
    this.userName,
    this.userPhone,
    this.storeName,
  });

  factory StoreInquiry.fromMap(Map<String, Object?> m) => StoreInquiry(
        id: m['id'] as int,
        storeId: m['storeId'] as int,
        userId: m['userId'] as int,
        message: (m['message'] ?? '') as String,
        reply: m['reply'] as String?,
        status: (m['status'] ?? 'OPEN') as String,
        repliedByUserId: m['repliedByUserId'] as int?,
        createdAt: (m['createdAt'] ?? '') as String,
        repliedAt: m['repliedAt'] as String?,
        userName: m['userName'] as String?,
        userPhone: m['userPhone'] as String?,
        storeName: m['storeName'] as String?,
      );
}

/// فحص رقابي مصغر في مركز القيادة
class AdminCheck {
  final int id;
  final String name;
  final bool passed;
  final String details;

  AdminCheck({required this.id, required this.name, required this.passed, required this.details});
}

/// بيانات مركز القيادة الشاملة (مطابقة admin-overview.tsx)
class AdminOverviewData {
  final int usersTotal;
  final int usersNewToday;
  final Map<String, int> kyc;
  final int storesTotal;
  final int storesActive;
  final int ordersToday;
  final int ordersTotal;
  final int entriesToday;
  final int entriesTotal;
  final double todayVolumeUsd;
  final JournalEntry? lastEntry;
  final List<JournalEntry> recentEntries;
  final List<AdminCheck> checks;
  final bool systemHalted;
  final String? haltReason;

  AdminOverviewData({
    required this.usersTotal,
    required this.usersNewToday,
    required this.kyc,
    required this.storesTotal,
    required this.storesActive,
    required this.ordersToday,
    required this.ordersTotal,
    required this.entriesToday,
    required this.entriesTotal,
    required this.todayVolumeUsd,
    this.lastEntry,
    required this.recentEntries,
    required this.checks,
    required this.systemHalted,
    this.haltReason,
  });
}

/// حساب بنكي معتمد (مطابقة سجل البنوك admin-banking.tsx)
class BankAccount {
  final int id;
  final String bankName;
  final String countryCode;
  final String currency;
  final String accountPurpose; // TRUST, LOCAL_SETTLEMENT, CROSS_BORDER_SETTLEMENT, OPERATING
  final String maskedAccountNumber;
  final int currentBalance;
  final String? lastStatementAt;
  final String status;
  final String connectionStatus;

  BankAccount({
    required this.id,
    required this.bankName,
    required this.countryCode,
    required this.currency,
    required this.accountPurpose,
    required this.maskedAccountNumber,
    required this.currentBalance,
    this.lastStatementAt,
    required this.status,
    required this.connectionStatus,
  });

  factory BankAccount.fromMap(Map<String, Object?> m) => BankAccount(
        id: m['id'] as int,
        bankName: (m['bankName'] ?? '') as String,
        countryCode: (m['countryCode'] ?? 'YE') as String,
        currency: (m['currency'] ?? 'YER') as String,
        accountPurpose: (m['accountPurpose'] ?? 'TRUST') as String,
        maskedAccountNumber: (m['maskedAccountNumber'] ?? '') as String,
        currentBalance: (m['currentBalance'] ?? 0) as int,
        lastStatementAt: m['lastStatementAt'] as String?,
        status: (m['status'] ?? 'ACTIVE') as String,
        connectionStatus: (m['connectionStatus'] ?? 'CONNECTED') as String,
      );
}

/// بند تاجر داخل دفعة تسوية
class SettlementItem {
  final int merchantId;
  final String merchantName;
  final int grossAmount;
  final int bankFee;
  final int netAmount;

  SettlementItem({
    required this.merchantId,
    required this.merchantName,
    required this.grossAmount,
    required this.bankFee,
    required this.netAmount,
  });

  factory SettlementItem.fromMap(Map<String, Object?> m) => SettlementItem(
        merchantId: (m['merchantId'] ?? 0) as int,
        merchantName: (m['merchantName'] ?? '') as String,
        grossAmount: (m['grossAmount'] ?? 0) as int,
        bankFee: (m['bankFee'] ?? 0) as int,
        netAmount: (m['netAmount'] ?? 0) as int,
      );

  Map<String, Object?> toMap() => {
        'merchantId': merchantId,
        'merchantName': merchantName,
        'grossAmount': grossAmount,
        'bankFee': bankFee,
        'netAmount': netAmount,
      };
}

/// دفعة تسوية للتجار (دورة الحياة PENDING -> SUBMITTED -> ACKNOWLEDGED -> SETTLED)
class SettlementBatch {
  final int id;
  final String batchNumber;
  final String countryFrom;
  final String currencyFrom;
  final int merchantCount;
  final int grossAmount;
  final int platformCommission;
  final int bankFeeAmount;
  final int netAmount;
  final String status;
  final String? batchReference;
  final List<SettlementItem> items;
  final String createdAt;
  final String? submittedAt;
  final String? settledAt;

  SettlementBatch({
    required this.id,
    required this.batchNumber,
    required this.countryFrom,
    required this.currencyFrom,
    required this.merchantCount,
    required this.grossAmount,
    required this.platformCommission,
    required this.bankFeeAmount,
    required this.netAmount,
    required this.status,
    this.batchReference,
    required this.items,
    required this.createdAt,
    this.submittedAt,
    this.settledAt,
  });

  factory SettlementBatch.fromMap(Map<String, Object?> m, List<SettlementItem> items) => SettlementBatch(
        id: m['id'] as int,
        batchNumber: (m['batchNumber'] ?? '') as String,
        countryFrom: (m['countryFrom'] ?? 'YE') as String,
        currencyFrom: (m['currencyFrom'] ?? 'YER') as String,
        merchantCount: (m['merchantCount'] ?? 0) as int,
        grossAmount: (m['grossAmount'] ?? 0) as int,
        platformCommission: (m['platformCommission'] ?? 0) as int,
        bankFeeAmount: (m['bankFeeAmount'] ?? 0) as int,
        netAmount: (m['netAmount'] ?? 0) as int,
        status: (m['status'] ?? 'PENDING') as String,
        batchReference: m['batchReference'] as String?,
        items: items,
        createdAt: (m['createdAt'] ?? '') as String,
        submittedAt: m['submittedAt'] as String?,
        settledAt: m['settledAt'] as String?,
      );
}

/// تشغيلة مطابقة بنكية (المواصفة 11.3)
class ReconciliationRun {
  final int id;
  final String runNumber;
  final int bankAccountId;
  final String bankName;
  final String currency;
  final String accountPurpose;
  final String periodStart;
  final String periodEnd;
  final String runStatus; // COMPLETED, REVIEW_REQUIRED
  final int matchedCount;
  final int unmatchedCount;
  final int systemBalance;
  final int bankBalance;
  final int differenceAmount;
  final String? reviewedBy;
  final String? reviewNote;
  final String triggeredBy;
  final List<Map<String, String>> breakdown;
  final String createdAt;

  ReconciliationRun({
    required this.id,
    required this.runNumber,
    required this.bankAccountId,
    required this.bankName,
    required this.currency,
    required this.accountPurpose,
    required this.periodStart,
    required this.periodEnd,
    required this.runStatus,
    required this.matchedCount,
    required this.unmatchedCount,
    required this.systemBalance,
    required this.bankBalance,
    required this.differenceAmount,
    this.reviewedBy,
    this.reviewNote,
    required this.triggeredBy,
    required this.breakdown,
    required this.createdAt,
  });

  factory ReconciliationRun.fromMap(Map<String, Object?> m, List<Map<String, String>> breakdown) => ReconciliationRun(
        id: m['id'] as int,
        runNumber: (m['runNumber'] ?? '') as String,
        bankAccountId: (m['bankAccountId'] ?? 0) as int,
        bankName: (m['bankName'] ?? '') as String,
        currency: (m['currency'] ?? 'YER') as String,
        accountPurpose: (m['accountPurpose'] ?? 'TRUST') as String,
        periodStart: (m['periodStart'] ?? '') as String,
        periodEnd: (m['periodEnd'] ?? '') as String,
        runStatus: (m['runStatus'] ?? 'COMPLETED') as String,
        matchedCount: (m['matchedCount'] ?? 0) as int,
        unmatchedCount: (m['unmatchedCount'] ?? 0) as int,
        systemBalance: (m['systemBalance'] ?? 0) as int,
        bankBalance: (m['bankBalance'] ?? 0) as int,
        differenceAmount: (m['differenceAmount'] ?? 0) as int,
        reviewedBy: m['reviewedBy'] as String?,
        reviewNote: m['reviewNote'] as String?,
        triggeredBy: (m['triggeredBy'] ?? 'ADMIN') as String,
        breakdown: breakdown,
        createdAt: (m['createdAt'] ?? '') as String,
      );
}

/// المحافظ الرقابية الست (توجيه العميل الحرفي)
class MonitoringWallets {
  final List<Map<String, Object?>> merchantSettleable;
  final List<Map<String, Object?>> providerBalances;
  final List<Map<String, Object?>> totalSettled;
  final List<Map<String, Object?>> totalDepositWithdraw;
  final List<Map<String, Object?>> exchangedSpent;
  final Map<String, Object?> savingsGrams;
  final List<Map<String, Object?>> reservedTotal;

  MonitoringWallets({
    required this.merchantSettleable,
    required this.providerBalances,
    required this.totalSettled,
    required this.totalDepositWithdraw,
    required this.exchangedSpent,
    required this.savingsGrams,
    required this.reservedTotal,
  });
}

/// تفصيل مطابقة عملة بالأمانة والتغطية
class TrustCurrencyData {
  final String currency;
  final int owedToPeople;
  final int users;
  final int merchants;
  final int providers;
  final int pendingEscrow;
  final int delivery;
  final int realMoneyAtBanks;
  final int ourOwnShare;
  final int goldCostHeld;
  final int agentFloat;
  final int coveringPeople;
  final bool covered;

  TrustCurrencyData({
    required this.currency,
    required this.owedToPeople,
    required this.users,
    required this.merchants,
    required this.providers,
    this.pendingEscrow = 0,
    required this.delivery,
    required this.realMoneyAtBanks,
    required this.ourOwnShare,
    required this.goldCostHeld,
    this.agentFloat = 0,
    required this.coveringPeople,
    required this.covered,
  });
}

/// الأمانة والتغطية بالعامية (الموجة 9)
class TrustOverviewData {
  final String generatedAt;
  final bool allCovered;
  final List<TrustCurrencyData> currencies;
  final List<Map<String, Object?>> fedToday;
  final int fedTodayCount;
  final List<Map<String, Object?>> beforeSettlement;
  final List<Map<String, Object?>> burned;
  final List<Map<String, Object?>> reservedNow;
  final Map<String, Object?> rewardPoints;
  final Map<String, Object?> metals;
  final String verificationSeal;

  TrustOverviewData({
    required this.generatedAt,
    required this.allCovered,
    required this.currencies,
    required this.fedToday,
    required this.fedTodayCount,
    required this.beforeSettlement,
    required this.burned,
    required this.reservedNow,
    required this.rewardPoints,
    required this.metals,
    required this.verificationSeal,
  });
}

/// قواعد الحدود التشغيلية (Next.js LimitsAdmin)
class LimitRule {
  final int id;
  final String operationType;
  final String operationLabel;
  final String period; // DAILY, MONTHLY, PER_TX
  final String? kycStatus;
  final String? subjectType; // CLIENT, MERCHANT
  final double maxAmountUsd;
  final double minAmountUsd;
  final bool active;

  LimitRule({
    required this.id,
    required this.operationType,
    required this.operationLabel,
    required this.period,
    this.kycStatus,
    this.subjectType,
    required this.maxAmountUsd,
    this.minAmountUsd = 0.0,
    required this.active,
  });

  factory LimitRule.fromMap(Map<String, Object?> m) => LimitRule(
        id: m['id'] as int,
        operationType: m['operationType'] as String,
        operationLabel: m['operationLabel'] as String,
        period: (m['period'] ?? 'DAILY') as String,
        kycStatus: m['kycStatus'] as String?,
        subjectType: m['subjectType'] as String?,
        maxAmountUsd: (m['maxAmountUsd'] as num).toDouble(),
        minAmountUsd: ((m['minAmountUsd'] ?? 0.0) as num).toDouble(),
        active: (m['active'] as int? ?? 1) == 1,
      );
}

/// ملف المستخدم الإداري المفصل (Next.js UserDetailSheet)
class AdminUserDetail {
  final User user;
  final int ordersCount;
  final List<Map<String, Object?>> wallets;
  final List<Map<String, Object?>> entries;
  final List<Map<String, Object?>> merchantRoles;

  AdminUserDetail({
    required this.user,
    required this.ordersCount,
    required this.wallets,
    required this.entries,
    required this.merchantRoles,
  });
}

/// أسعار الصرف (Next.js RatesAdmin)
class RateRow {
  final String fromCurrency;
  final String toCurrency;
  final double rate;

  RateRow({
    required this.fromCurrency,
    required this.toCurrency,
    required this.rate,
  });
}

/// أسعار المعادن الرسمية (Next.js RatesAdmin)
class MetalPriceRow {
  final String metalType; // GOLD, SILVER
  final String currency;
  final double pricePerGram;

  MetalPriceRow({
    required this.metalType,
    required this.currency,
    required this.pricePerGram,
  });
}

/// طلبات المنصة المفصلة (Next.js admin-orders.tsx)
class AdminOrderListItem {
  final int id;
  final String orderNumber;
  final String status;
  final int subtotal;
  final int deliveryFee;
  final int total;
  final String currency;
  final String address;
  final String createdAt;
  final String? deliveredAt;
  final String deliveryPin;
  final String storeName;
  final String storeCity;
  final String storeCategory;
  final String customerName;
  final String customerPhone;
  final int customerId;
  final int storeId;
  final int? riderId;
  final String? driverName;
  final String? driverPhone;
  final int itemsCount;
  final List<OrderItem> items;

  AdminOrderListItem({
    required this.id,
    required this.orderNumber,
    required this.status,
    required this.subtotal,
    required this.deliveryFee,
    required this.total,
    required this.currency,
    required this.address,
    required this.createdAt,
    this.deliveredAt,
    required this.deliveryPin,
    required this.storeName,
    required this.storeCity,
    required this.storeCategory,
    required this.customerName,
    required this.customerPhone,
    required this.customerId,
    required this.storeId,
    this.riderId,
    this.driverName,
    this.driverPhone,
    required this.itemsCount,
    required this.items,
  });
}

/// نزاع تفصيلي لمركز تسوية النزاعات الإدارية (Next.js DisputesAdmin)
class AdminDisputeListItem {
  final int id;
  final int? orderId;
  final String? orderCode;
  final int complainantUserId;
  final String complainantName;
  final String complainantPhone;
  final int? respondentUserId;
  final String respondentName;
  final String reason;
  final int amount;
  final String status; // OPEN, RESOLVED, REJECTED
  final String? resolution;
  final String createdAt;
  final String? resolvedAt;

  AdminDisputeListItem({
    required this.id,
    this.orderId,
    this.orderCode,
    required this.complainantUserId,
    required this.complainantName,
    required this.complainantPhone,
    this.respondentUserId,
    required this.respondentName,
    required this.reason,
    required this.amount,
    required this.status,
    this.resolution,
    required this.createdAt,
    this.resolvedAt,
  });
}

/// بيانات شاشة العائلات عبر الدول (Next.js FamilyDash)
class FamilyDashRow {
  final String group;
  final String member;
  final String phone;
  final bool verified;
  final int opsThisMonth;
  final double totalUsd;
  final double capUsd;
  final bool withinCap;

  FamilyDashRow({
    required this.group,
    required this.member,
    required this.phone,
    required this.verified,
    required this.opsThisMonth,
    required this.totalUsd,
    required this.capUsd,
    required this.withinCap,
  });
}

/// بيانات شاشة الكاشير والتجار (Next.js MerchantsDash)
class MerchantDashRow {
  final String branch;
  final String hq;
  final String currency;
  final double digitalSales;
  final double cashPending;
  final double balance;
  final double suppliedOut;
  final bool equationHolds;

  MerchantDashRow({
    required this.branch,
    required this.hq,
    required this.currency,
    required this.digitalSales,
    required this.cashPending,
    required this.balance,
    required this.suppliedOut,
    required this.equationHolds,
  });
}

/// تقرير فروع التاجر والمعادلات الرقابية (Next.js ReportsTab)
class BranchReport {
  final int branchId;
  final String name;
  final String? city;
  final String currency;
  final int digitalSales;
  final int cashPending;
  final int balance;
  final int suppliedOut;
  final bool equationHolds;
  final int storesCount;

  BranchReport({
    required this.branchId,
    required this.name,
    this.city,
    required this.currency,
    required this.digitalSales,
    required this.cashPending,
    required this.balance,
    required this.suppliedOut,
    required this.equationHolds,
    this.storesCount = 1,
  });
}


// ============================================================
// النظام المالي الموسع (REQ العميل 2/12) — نماذج البيانات
// ============================================================

/// وسيلة دفع مضافة للمستخدم: محفظة إلكترونية (جوالي/ون كاش/جيب...) أو حساب بنكي أو بطاقة
class PaymentMethod {
  final int id;
  final int userId;
  final String kind; // EWALLET | BANK | CARD
  final String providerName;
  final String holderName;
  final String accountNumber;
  final String? phone;
  final String currency;
  final bool isDefault;
  // v16.9.7 (REQ العميل): ربط الحساب — كود تحقق أو مباشر عبر API
  final String linkStatus; // SAVED | PENDING_CODE | LINKED
  final String? linkMethod; // CODE | API
  final String? linkRef; // مرجع الربط LNK-...
  final String? linkedAt;
  // v16.9.14 (REQ العميل «كل الخدمات الجديدة تُخزن في قاعدة بيانات MySQL»):
  // معرف الصف على الخادم — الحسابات تُخزَّن في MySQL وتتزامن على كل الأجهزة.
  final String? remoteId;

  PaymentMethod({
    required this.id,
    required this.userId,
    required this.kind,
    required this.providerName,
    required this.holderName,
    required this.accountNumber,
    this.phone,
    required this.currency,
    required this.isDefault,
    this.linkStatus = 'SAVED',
    this.linkMethod,
    this.linkRef,
    this.linkedAt,
    this.remoteId,
  });

  String get kindLabelAr => switch (kind) {
        'BANK' => 'حساب بنكي',
        'CARD' => 'بطاقة',
        _ => 'محفظة إلكترونية',
      };

  /// الحساب مرتبط ومفعّل — الدفع منه فوري عبر الـ API بدون إدخال بيانات
  bool get isLinked => linkStatus == 'LINKED';

  /// بانتظار إدخال كود التحقق المرسل من المحفظة
  bool get isPendingCode => linkStatus == 'PENDING_CODE';

  String get linkStatusLabelAr => switch (linkStatus) {
        'LINKED' => 'مرتبط ومفعّل',
        'PENDING_CODE' => 'بانتظار كود التحقق',
        _ => 'محفوظ — غير مرتبط',
      };

  String get linkMethodLabelAr => switch (linkMethod) {
        'CODE' => 'ربط بكود تحقق',
        'API' => 'ربط مباشر عبر API',
        _ => '',
      };

  String get maskedNumber {
    final n = accountNumber.trim();
    // v16.9.14: صفوف الخادم تصل مقنّعة أصلاً (تحوي •) — لا تُقنَّع مرة ثانية
    if (n.contains('•')) return n;
    if (n.length <= 4) return n;
    return '${n.substring(0, 3)}••••${n.substring(n.length - 3)}';
  }

  factory PaymentMethod.fromMap(Map<String, Object?> m) => PaymentMethod(
        id: m['id'] as int,
        userId: m['userId'] as int,
        kind: (m['kind'] ?? 'EWALLET') as String,
        providerName: (m['providerName'] ?? '') as String,
        holderName: (m['holderName'] ?? '') as String,
        accountNumber: (m['accountNumber'] ?? '') as String,
        phone: m['phone'] as String?,
        currency: (m['currency'] ?? 'YER') as String,
        isDefault: ((m['isDefault'] ?? 0) as int) == 1,
        linkStatus: (m['linkStatus'] ?? 'SAVED') as String,
        linkMethod: m['linkMethod'] as String?,
        linkRef: m['linkRef'] as String?,
        linkedAt: m['linkedAt'] as String?,
        remoteId: m['remoteId'] as String?,
      );
}

/// قسيمة: قيمة مخزنة برمز — غير قابلة للاسترداد النقدي، تُستخدم للدفع والتسوق فقط
class Voucher {
  final int id;
  final String code;
  final String kind; // RANDOM | CUSTOM | MARKETING
  final int? senderUserId;
  final int? recipientUserId;
  final String? recipientPhone;
  final int amount;
  final String currency;
  final int? storeId; // مرتبطة بمتجر — لا تُقبل في متجر آخر
  final String? sourceLabel;
  final String? note;
  final String status; // ACTIVE | REDEEMED | CANCELLED | EXPIRED
  final String expiresAt;
  final String? redeemedAt;
  final int? redeemedUserId;
  final int? redeemedOrderId;
  final String createdAt;
  // v16.9.14: مزامنة الخادم — remoteId معرف الصف في MySQL وownerUserId صاحب القائمة محلياً
  final String? remoteId;
  final int? ownerUserId;
  // v16.20 — الاستخدام الجزئي: المبلغ المستخدم والباقي يبقى رصيداً للزبون
  final int usedAmount;

  Voucher({
    required this.id,
    required this.code,
    required this.kind,
    this.senderUserId,
    this.recipientUserId,
    this.recipientPhone,
    required this.amount,
    required this.currency,
    this.storeId,
    this.sourceLabel,
    this.note,
    required this.status,
    required this.expiresAt,
    this.redeemedAt,
    this.redeemedUserId,
    this.redeemedOrderId,
    required this.createdAt,
    this.remoteId,
    this.ownerUserId,
    this.usedAmount = 0,
  });

  /// الباقي من القسيمة (بصيغة عملتها) — الاستخدام الجزئي
  int get remainingAmount => (amount - usedAmount).clamp(0, amount);

  bool get isExpired {
    final e = DateTime.tryParse(expiresAt);
    return e != null && e.isBefore(DateTime.now());
  }

  /// v16.20: النشطة والجزئية قابلتان للاستخدام ما دام فيها باقٍ
  bool get usable => (status == 'ACTIVE' || status == 'PARTIAL') && !isExpired && remainingAmount > 0;

  String get kindLabelAr => switch (kind) {
        'RANDOM' => 'عشوائية',
        'MARKETING' => 'تسويقية',
        _ => 'مخصصة',
      };

  String get statusLabelAr => switch (status) {
        'ACTIVE' => 'نشطة',
        'PARTIAL' => 'مستخدمة جزئياً — باقٍ فيها رصيد',
        'REDEEMED' => 'مستعملة',
        'CANCELLED' => 'ملغاة',
        'EXPIRED' => 'منتهية',
        _ => status,
      };

  factory Voucher.fromMap(Map<String, Object?> m) => Voucher(
        id: m['id'] as int,
        code: (m['code'] ?? '') as String,
        kind: (m['kind'] ?? 'CUSTOM') as String,
        senderUserId: m['senderUserId'] as int?,
        recipientUserId: m['recipientUserId'] as int?,
        recipientPhone: m['recipientPhone'] as String?,
        amount: ((m['amount'] ?? 0) as num).toInt(),
        currency: (m['currency'] ?? 'YER') as String,
        storeId: m['storeId'] as int?,
        sourceLabel: m['sourceLabel'] as String?,
        note: m['note'] as String?,
        status: (m['status'] ?? 'ACTIVE') as String,
        expiresAt: (m['expiresAt'] ?? '') as String,
        redeemedAt: m['redeemedAt'] as String?,
        redeemedUserId: m['redeemedUserId'] as int?,
        redeemedOrderId: m['redeemedOrderId'] as int?,
        createdAt: (m['createdAt'] ?? '') as String,
        remoteId: m['remoteId'] as String?,
        ownerUserId: m['ownerUserId'] as int?,
        usedAmount: ((m['usedAmount'] ?? 0) as num).toInt(),
      );
}

/// إهداء سلة مشتريات: المرسل يحجز رصيداً باسم المستلم — يتسوق ويدفع من السلة
class GiftBasket {
  final int id;
  final String giftNumber;
  final int senderUserId;
  final int? recipientUserId;
  final String recipientName;
  final String recipientPhone;
  final String recipientAddress;
  final double? recipientLat;
  final double? recipientLng;
  final int pocketId;
  final int amount;
  final String currency;
  final String deliveryMode; // SINGLE_STORE | PLATFORM
  final String status; // ACTIVE | PARTIAL | COMPLETED | CANCELLED | EXPIRED
  final int spentAmount;
  final String? note;
  final String expiresAt;
  final String createdAt;
  // v16.9.14: مزامنة الخادم — remoteId معرف الصف في MySQL وownerUserId صاحب القائمة محلياً
  final String? remoteId;
  final int? ownerUserId;

  GiftBasket({
    required this.id,
    required this.giftNumber,
    required this.senderUserId,
    this.recipientUserId,
    required this.recipientName,
    required this.recipientPhone,
    required this.recipientAddress,
    this.recipientLat,
    this.recipientLng,
    required this.pocketId,
    required this.amount,
    required this.currency,
    required this.deliveryMode,
    required this.status,
    required this.spentAmount,
    this.note,
    required this.expiresAt,
    required this.createdAt,
    this.remoteId,
    this.ownerUserId,
  });

  int get remaining => amount - spentAmount;

  bool get usable {
    final e = DateTime.tryParse(expiresAt);
    return (status == 'ACTIVE' || status == 'PARTIAL') &&
        remaining > 0 &&
        (e == null || e.isAfter(DateTime.now()));
  }

  String get statusLabelAr => switch (status) {
        'ACTIVE' => 'نشطة — لم تُستخدم',
        'PARTIAL' => 'مستخدمة جزئياً',
        'COMPLETED' => 'مكتملة',
        'CANCELLED' => 'ملغاة',
        'EXPIRED' => 'منتهية',
        _ => status,
      };

  String get deliveryModeLabelAr =>
      deliveryMode == 'PLATFORM' ? 'توصيل المنصة (عدة متاجر)' : 'توصيل المتجر (متجر واحد)';

  factory GiftBasket.fromMap(Map<String, Object?> m) => GiftBasket(
        id: m['id'] as int,
        giftNumber: (m['giftNumber'] ?? '') as String,
        senderUserId: m['senderUserId'] as int,
        recipientUserId: m['recipientUserId'] as int?,
        recipientName: (m['recipientName'] ?? '') as String,
        recipientPhone: (m['recipientPhone'] ?? '') as String,
        recipientAddress: (m['recipientAddress'] ?? '') as String,
        recipientLat: (m['recipientLat'] as num?)?.toDouble(),
        recipientLng: (m['recipientLng'] as num?)?.toDouble(),
        pocketId: m['pocketId'] as int,
        amount: ((m['amount'] ?? 0) as num).toInt(),
        currency: (m['currency'] ?? 'YER') as String,
        deliveryMode: (m['deliveryMode'] ?? 'SINGLE_STORE') as String,
        status: (m['status'] ?? 'ACTIVE') as String,
        spentAmount: ((m['spentAmount'] ?? 0) as num).toInt(),
        note: m['note'] as String?,
        expiresAt: (m['expiresAt'] ?? '') as String,
        createdAt: (m['createdAt'] ?? '') as String,
        remoteId: m['remoteId'] as String?,
        ownerUserId: m['ownerUserId'] as int?,
      );
}

/// الرصيد المستحق للتاجر — بند واحد قابل للتسوية في أي وقت
class MerchantPendingItem {
  final int id;
  final int merchantUserId;
  final int storeId;
  final int? orderId;
  final String? orderCode;
  final int amount;
  final String currency;
  final String kind; // CREDIT | DEBIT
  final String? sourceLabel;
  final String status; // PENDING | SETTLED
  final String? settledAt;
  final String createdAt;
  // v16.9.14: مزامنة الخادم
  final String? remoteId;
  final int? ownerUserId;

  MerchantPendingItem({
    required this.id,
    required this.merchantUserId,
    required this.storeId,
    this.orderId,
    this.orderCode,
    required this.amount,
    required this.currency,
    required this.kind,
    this.sourceLabel,
    required this.status,
    this.settledAt,
    required this.createdAt,
    this.remoteId,
    this.ownerUserId,
  });

  factory MerchantPendingItem.fromMap(Map<String, Object?> m) => MerchantPendingItem(
        id: m['id'] as int,
        merchantUserId: m['merchantUserId'] as int,
        storeId: m['storeId'] as int,
        orderId: m['orderId'] as int?,
        orderCode: m['orderCode'] as String?,
        amount: ((m['amount'] ?? 0) as num).toInt(),
        currency: (m['currency'] ?? 'YER') as String,
        kind: (m['kind'] ?? 'CREDIT') as String,
        sourceLabel: m['sourceLabel'] as String?,
        status: (m['status'] ?? 'PENDING') as String,
        settledAt: m['settledAt'] as String?,
        createdAt: (m['createdAt'] ?? '') as String,
        remoteId: m['remoteId'] as String?,
        ownerUserId: m['ownerUserId'] as int?,
      );
}

/// نية الدفع المباشر: يودع من محفظته/بنكه إلى حساب المنصة — رمز للهاتف يؤكد الدفع
class DirectPayIntent {
  final int id;
  final String dpNumber;
  final int userId;
  final int? paymentMethodId;
  final String kind; // EWALLET | BANK
  final String? providerName;
  final String? platformAccountLabel;
  final int amount;
  final String currency;
  final String status; // WAITING_DEPOSIT | ARRIVED | CODE_ISSUED | CONFIRMED | CANCELLED | EXPIRED
  final String? claimRef;
  final String? confirmCode;
  final String? codeExpiresAt;
  final int? orderId;
  final String? orderCode;
  final int? storeId;
  final String createdAt;
  // v16.9.14: مزامنة الخادم
  final String? remoteId;

  DirectPayIntent({
    required this.id,
    required this.dpNumber,
    required this.userId,
    this.paymentMethodId,
    required this.kind,
    this.providerName,
    this.platformAccountLabel,
    required this.amount,
    required this.currency,
    required this.status,
    this.claimRef,
    this.confirmCode,
    this.codeExpiresAt,
    this.orderId,
    this.orderCode,
    this.storeId,
    required this.createdAt,
    this.remoteId,
  });

  String get statusLabelAr => switch (status) {
        'WAITING_DEPOSIT' => 'بانتظار إيداعك',
        'ARRIVED' => 'وصل الدفع — بانتظار الرمز',
        'CODE_ISSUED' => 'الرمز صُدر إلى هاتفك',
        'CONFIRMED' => 'مؤكد — الدفع وصل للتاجر',
        'CANCELLED' => 'ملغي',
        'EXPIRED' => 'منتهي',
        _ => status,
      };

  factory DirectPayIntent.fromMap(Map<String, Object?> m) => DirectPayIntent(
        id: m['id'] as int,
        dpNumber: (m['dpNumber'] ?? '') as String,
        userId: m['userId'] as int,
        paymentMethodId: m['paymentMethodId'] as int?,
        kind: (m['kind'] ?? 'EWALLET') as String,
        providerName: m['providerName'] as String?,
        platformAccountLabel: m['platformAccountLabel'] as String?,
        amount: ((m['amount'] ?? 0) as num).toInt(),
        currency: (m['currency'] ?? 'YER') as String,
        status: (m['status'] ?? 'WAITING_DEPOSIT') as String,
        claimRef: m['claimRef'] as String?,
        confirmCode: m['confirmCode'] as String?,
        codeExpiresAt: m['codeExpiresAt'] as String?,
        orderId: m['orderId'] as int?,
        orderCode: m['orderCode'] as String?,
        storeId: m['storeId'] as int?,
        createdAt: (m['createdAt'] ?? '') as String,
        remoteId: m['remoteId'] as String?,
      );
}

/// شخص مسموح له بطلب الدفع عني
class PfoAllowee {
  final int id;
  final int ownerUserId;
  final int allowedUserId;
  final int capPerRequest;
  final int capDaily;
  final String createdAt;
  // v16.9.14: مزامنة الخادم — اسم وهاتف المسموح له يأتيان من الخادم مباشرة
  final String? remoteId;
  final String? allowedName;
  final String? allowedPhone;

  PfoAllowee({
    required this.id,
    required this.ownerUserId,
    required this.allowedUserId,
    required this.capPerRequest,
    required this.capDaily,
    required this.createdAt,
    this.remoteId,
    this.allowedName,
    this.allowedPhone,
  });

  factory PfoAllowee.fromMap(Map<String, Object?> m) => PfoAllowee(
        id: m['id'] as int,
        ownerUserId: m['ownerUserId'] as int,
        allowedUserId: m['allowedUserId'] as int,
        capPerRequest: ((m['capPerRequest'] ?? 0) as num).toInt(),
        capDaily: ((m['capDaily'] ?? 0) as num).toInt(),
        createdAt: (m['createdAt'] ?? '') as String,
        remoteId: m['remoteId'] as String?,
        allowedName: m['allowedName'] as String?,
        allowedPhone: m['allowedPhone'] as String?,
      );
}

/// طلب دفع عن شخص — الطلب يُرسل للمالك فيوافق ويدفع
class PfoRequest {
  final int id;
  final String requestNumber;
  final int requesterUserId;
  final int ownerUserId;
  final int amount;
  final String currency;
  final String? purpose;
  final String status; // PENDING | APPROVED | REJECTED | PAID | CANCELLED
  final String? decidedAt;
  final String? paidAt;
  final int? paidOrderId;
  final String createdAt;
  // v16.9.14: مزامنة الخادم — اسم الطرف الآخر يأتي من الخادم مباشرة
  final String? remoteId;
  final String? peerName;

  PfoRequest({
    required this.id,
    required this.requestNumber,
    required this.requesterUserId,
    required this.ownerUserId,
    required this.amount,
    required this.currency,
    this.purpose,
    required this.status,
    this.decidedAt,
    this.paidAt,
    this.paidOrderId,
    required this.createdAt,
    this.remoteId,
    this.peerName,
  });

  String get statusLabelAr => switch (status) {
        'PENDING' => 'بانتظار الموافقة',
        'APPROVED' => 'موافق عليه — بانتظار الدفع',
        'REJECTED' => 'مرفوض',
        'PAID' => 'مدفوع',
        'CANCELLED' => 'ملغي',
        _ => status,
      };

  factory PfoRequest.fromMap(Map<String, Object?> m) => PfoRequest(
        id: m['id'] as int,
        requestNumber: (m['requestNumber'] ?? '') as String,
        requesterUserId: m['requesterUserId'] as int,
        ownerUserId: m['ownerUserId'] as int,
        amount: ((m['amount'] ?? 0) as num).toInt(),
        currency: (m['currency'] ?? 'YER') as String,
        purpose: m['purpose'] as String?,
        status: (m['status'] ?? 'PENDING') as String,
        decidedAt: m['decidedAt'] as String?,
        paidAt: m['paidAt'] as String?,
        paidOrderId: m['paidOrderId'] as int?,
        createdAt: (m['createdAt'] ?? '') as String,
        remoteId: m['remoteId'] as String?,
        peerName: m['peerName'] as String?,
      );
}

/// رسالة دردشة محفوظة — تُحذف تلقائياً بعد مدة الاحتفاظ
class ChatMessage {
  final int id;
  final String threadKey;
  final int fromUserId;
  final int? toUserId;
  final int? storeId;
  final String body;
  final String createdAt;
  final String expiresAt;
  // v16.9.14: مزامنة الخادم
  final String? remoteId;
  // v16.18: المرفقات (صورة/صوت) + دور واسم المرسل + ختم القراءة
  final String kind; // text | image | voice
  final String? attachment; // data-URL (base64) للصورة أو مقطع الصوت
  final int? audioMs; // مدة المقطع الصوتي بالمللي ثانية
  final String? senderRole; // CUSTOMER / MERCHANT / CASHIER / DELIVERY_CAPTAIN / GENERAL_MANAGER / SUPERVISOR
  final String? senderName; // اسم ظاهر للطرف الآخر (مثلاً: «الكاشير — أحمد»)
  final String? readAt; // وقت قراءة الرسالة من الطرف الآخر

  ChatMessage({
    required this.id,
    required this.threadKey,
    required this.fromUserId,
    this.toUserId,
    this.storeId,
    required this.body,
    required this.createdAt,
    required this.expiresAt,
    this.remoteId,
    this.kind = 'text',
    this.attachment,
    this.audioMs,
    this.senderRole,
    this.senderName,
    this.readAt,
  });

  factory ChatMessage.fromMap(Map<String, Object?> m) => ChatMessage(
        id: m['id'] as int,
        threadKey: (m['threadKey'] ?? '') as String,
        fromUserId: m['fromUserId'] as int,
        toUserId: m['toUserId'] as int?,
        storeId: m['storeId'] as int?,
        body: (m['body'] ?? '') as String,
        createdAt: (m['createdAt'] ?? '') as String,
        expiresAt: (m['expiresAt'] ?? '') as String,
        remoteId: m['remoteId'] as String?,
        kind: (m['kind'] ?? 'text') as String,
        attachment: m['attachment'] as String?,
        audioMs: m['audioMs'] as int?,
        senderRole: m['senderRole'] as String?,
        senderName: m['senderName'] as String?,
        readAt: m['readAt'] as String?,
      );

  bool get isImage => kind == 'image';
  bool get isVoice => kind == 'voice';
  // v16.20: كود خصم شخصي مُرسل من الدردشة — body يحمل الكود
  bool get isDiscount => kind == 'discount';
  bool get hasAttachment => attachment != null && attachment!.isNotEmpty;
}

/// عنصر مفضلة (v16.18) — منتج أو محل — مخزَّن في قاعدة البيانات لكل مستخدم
class Favorite {
  final int id;
  final int userId;
  final String kind; // PRODUCT | STORE
  final int refId; // معرف المنتج أو المتجر
  final String createdAt;

  Favorite({required this.id, required this.userId, required this.kind, required this.refId, required this.createdAt});

  factory Favorite.fromMap(Map<String, Object?> m) => Favorite(
        id: m['id'] as int,
        userId: m['userId'] as int,
        kind: (m['kind'] ?? 'PRODUCT') as String,
        refId: m['refId'] as int,
        createdAt: (m['createdAt'] ?? '') as String,
      );
}

// ============================================================
// v16.7 — خدمات مستوحاة من الهندسة العكسية للمحافظ اليمنية
// (جيب، محفظتي، كاش ONE، جوالي، موبايل موني)
// ============================================================

/// حصالة إدخار (نمط جيب) — هدف مالي مع تقدم وإدخار آلي/يدوي
class MoneyBox {
  final int id;
  final int userId;
  final int pocketId;
  final String name;
  final int goalAmount;
  final int savedAmount;
  final String color; // GOLD | TEAL | ROSE | VIOLET
  final String status; // OPEN | COMPLETED | CLOSED
  final String autoMode; // MANUAL | DAILY | WEEKLY | MONTHLY
  final int autoAmount;
  final String? targetDate;
  final String createdAt;
  final String? closedAt;

  MoneyBox({
    required this.id,
    required this.userId,
    required this.pocketId,
    required this.name,
    required this.goalAmount,
    required this.savedAmount,
    required this.color,
    required this.status,
    required this.autoMode,
    required this.autoAmount,
    this.targetDate,
    required this.createdAt,
    this.closedAt,
  });

  double get progress => goalAmount <= 0 ? 0 : (savedAmount / goalAmount).clamp(0.0, 1.0);
  int get remaining => (goalAmount - savedAmount).clamp(0, 1 << 62);
  bool get isCompleted => savedAmount >= goalAmount;

  String get statusLabelAr => switch (status) {
        'OPEN' => 'مفتوحة',
        'COMPLETED' => 'مكتملة',
        'CLOSED' => 'مغلقة',
        _ => status,
      };

  String get autoModeLabelAr => switch (autoMode) {
        'MANUAL' => 'يدوي',
        'DAILY' => 'يومي',
        'WEEKLY' => 'أسبوعي',
        'MONTHLY' => 'شهري',
        _ => autoMode,
      };

  factory MoneyBox.fromMap(Map<String, Object?> m) => MoneyBox(
        id: m['id'] as int,
        userId: m['userId'] as int,
        pocketId: m['pocketId'] as int,
        name: (m['name'] ?? '') as String,
        goalAmount: m['goalAmount'] as int,
        savedAmount: m['savedAmount'] as int,
        color: (m['color'] ?? 'GOLD') as String,
        status: (m['status'] ?? 'OPEN') as String,
        autoMode: (m['autoMode'] ?? 'MANUAL') as String,
        autoAmount: m['autoAmount'] as int,
        targetDate: m['targetDate'] as String?,
        createdAt: (m['createdAt'] ?? '') as String,
        closedAt: m['closedAt'] as String?,
      );
}

/// سجل حركة داخل حصالة
class MoneyBoxLog {
  final int id;
  final int boxId;
  final int amount;
  final String type; // IN | OUT
  final String? note;
  final String createdAt;

  MoneyBoxLog({
    required this.id,
    required this.boxId,
    required this.amount,
    required this.type,
    this.note,
    required this.createdAt,
  });

  factory MoneyBoxLog.fromMap(Map<String, Object?> m) => MoneyBoxLog(
        id: m['id'] as int,
        boxId: m['boxId'] as int,
        amount: m['amount'] as int,
        type: (m['type'] ?? '') as String,
        note: m['note'] as String?,
        createdAt: (m['createdAt'] ?? '') as String,
      );
}

/// البطاقة الافتراضية (نمط محفظتي وجيب) — رقم مولّد + تجميد/تفعيل + كشف
class VirtualCard {
  final int id;
  final int userId;
  final int pocketId;
  final String cardNumber;
  final String cvv;
  final String holderName;
  final String color;
  final String status; // ACTIVE | FROZEN
  final String createdAt;

  VirtualCard({
    required this.id,
    required this.userId,
    required this.pocketId,
    required this.cardNumber,
    required this.cvv,
    required this.holderName,
    required this.color,
    required this.status,
    required this.createdAt,
  });

  String get maskedNumber => '**** **** **** ${cardNumber.substring(cardNumber.length - 4)}';
  bool get isFrozen => status == 'FROZEN';

  String get statusLabelAr => status == 'FROZEN' ? 'مجمّدة' : 'نشطة';

  factory VirtualCard.fromMap(Map<String, Object?> m) => VirtualCard(
        id: m['id'] as int,
        userId: m['userId'] as int,
        pocketId: m['pocketId'] as int,
        cardNumber: (m['cardNumber'] ?? '') as String,
        cvv: (m['cvv'] ?? '') as String,
        holderName: (m['holderName'] ?? '') as String,
        color: (m['color'] ?? 'GOLD') as String,
        status: (m['status'] ?? 'ACTIVE') as String,
        createdAt: (m['createdAt'] ?? '') as String,
      );
}

/// سجل حركة بطاقة افتراضية
class VirtualCardLog {
  final int id;
  final int cardId;
  final int amount;
  final String type; // RELOAD | PAY | FREEZE | UNFREEZE
  final String? note;
  final String createdAt;

  VirtualCardLog({
    required this.id,
    required this.cardId,
    required this.amount,
    required this.type,
    this.note,
    required this.createdAt,
  });

  String get typeLabelAr => switch (type) {
        'RELOAD' => 'شحن',
        'PAY' => 'دفع',
        'FREEZE' => 'تجميد',
        'UNFREEZE' => 'تفعيل',
        _ => type,
      };

  factory VirtualCardLog.fromMap(Map<String, Object?> m) => VirtualCardLog(
        id: m['id'] as int,
        cardId: m['cardId'] as int,
        amount: m['amount'] as int,
        type: (m['type'] ?? '') as String,
        note: m['note'] as String?,
        createdAt: (m['createdAt'] ?? '') as String,
      );
}

/// سلفة شحن (نمط جيب وكاش ONE) — اشترِ الآن بسقف محدد وسدد من أول تغذية
class AirtimeAdvance {
  final int id;
  final int userId;
  final int pocketId;
  final int amount;
  final int fee;
  final String state; // OPEN | REPAID
  final String createdAt;
  final String? repaidAt;

  AirtimeAdvance({
    required this.id,
    required this.userId,
    required this.pocketId,
    required this.amount,
    required this.fee,
    required this.state,
    required this.createdAt,
    this.repaidAt,
  });

  bool get isOpen => state == 'OPEN';

  String get stateLabelAr => state == 'OPEN' ? 'قيد السداد' : 'مسددة';

  factory AirtimeAdvance.fromMap(Map<String, Object?> m) => AirtimeAdvance(
        id: m['id'] as int,
        userId: m['userId'] as int,
        pocketId: m['pocketId'] as int,
        amount: m['amount'] as int,
        fee: m['fee'] as int,
        state: (m['state'] ?? 'OPEN') as String,
        createdAt: (m['createdAt'] ?? '') as String,
        repaidAt: m['repaidAt'] as String?,
      );
}

/// معلومات مستويات الولاء (نمط كاش ONE) — برونزي/فضي/ذهبي/بلاتيني
class LoyaltyInfo {
  final int points;
  final String tier; // BRONZE | SILVER | GOLD | PLATINUM
  final int tierFloor;
  final String? nextTier;
  final int? nextTierFloor;
  final int lifetimePoints;

  LoyaltyInfo({
    required this.points,
    required this.tier,
    required this.tierFloor,
    this.nextTier,
    this.nextTierFloor,
    required this.lifetimePoints,
  });

  String get tierLabelAr => switch (tier) {
        'BRONZE' => 'برونزي',
        'SILVER' => 'فضي',
        'GOLD' => 'ذهبي',
        'PLATINUM' => 'بلاتيني',
        _ => tier,
      };

  String get nextTierLabelAr => nextTier == null
      ? 'أعلى مستوى'
      : switch (nextTier) {
          'SILVER' => 'فضي',
          'GOLD' => 'ذهبي',
          'PLATINUM' => 'بلاتيني',
          _ => nextTier!,
        };

  double get tierProgress => (nextTierFloor == null || nextTierFloor! <= tierFloor)
      ? 1.0
      : ((points - tierFloor) / (nextTierFloor! - tierFloor)).clamp(0.0, 1.0);

  factory LoyaltyInfo.fromMap(Map<String, Object?> m) => LoyaltyInfo(
        points: m['points'] as int,
        tier: (m['tier'] ?? 'BRONZE') as String,
        tierFloor: m['tierFloor'] as int,
        nextTier: m['nextTier'] as String?,
        nextTierFloor: m['nextTierFloor'] as int?,
        lifetimePoints: m['lifetimePoints'] as int,
      );
}

// ============================================================
// v16.8: إدارة المصروفات (REQ العميل) — تسجيل وتصنيف وميزانية شهرية
// المستوحى من «مصروفات/دخل + تصدير» في جيب وكاش ONE: تسجيل مصروف
// بفئة، وميزانية شهرية بكل فئة، وملخص بأعلى الفئات والاتجاه الشهري.
// ============================================================
class Expense {
  final int id;
  final int userId;
  final String category; // مفتاح الفئة (ExpenseCategories.keys)
  final int amount; // بوحدات 0.01
  final String currency;
  final String? note;
  final String spentAt; // ISO
  final String createdAt;

  Expense({
    required this.id,
    required this.userId,
    required this.category,
    required this.amount,
    required this.currency,
    this.note,
    required this.spentAt,
    required this.createdAt,
  });

  factory Expense.fromMap(Map<String, Object?> m) => Expense(
        id: (m['id'] as num).toInt(),
        userId: (m['userId'] as num).toInt(),
        category: (m['category'] ?? 'OTHER') as String,
        amount: (m['amount'] as num).toInt(),
        currency: (m['currency'] ?? 'YER') as String,
        note: m['note'] as String?,
        spentAt: (m['spentAt'] ?? '') as String,
        createdAt: (m['createdAt'] ?? '') as String,
      );
}

/// فئات المصروفات — أيقونة ولون ولقب عربي (سياق يمني)
class ExpenseCategories {
  ExpenseCategories._();

  static const Map<String, ({String label, String icon, int color})> all = {
    'FUEL_TRANSPORT': (label: 'بنزين ومواصلات', icon: '⛽', color: 0xFF2E7D32),
    'FOOD_MARKET': (label: 'أكل ومشتريات', icon: '🛒', color: 0xFFB45309),
    'BILLS_UTILITIES': (label: 'كهرباء ومياه', icon: '💡', color: 0xFF0E7490),
    'TELECOM_INTERNET': (label: 'اتصالات وإنترنت', icon: '📱', color: 0xFF7C3AED),
    'RENT_HOUSING': (label: 'أجار وسكن', icon: '🏠', color: 0xFFB26A00),
    'EDUCATION': (label: 'مدرسة وتعليم', icon: '🎓', color: 0xFF1D4ED8),
    'HEALTH_MEDICINE': (label: 'صحة وأدوية', icon: '💊', color: 0xFFBE123C),
    'CHARITY_ZAKAT': (label: 'زكاة وتبرعات', icon: '🤲', color: 0xFF15803D),
    'FAMILY_SUPPORT': (label: 'مصروف العائلة', icon: '👨‍👩‍👧', color: 0xFF9333EA),
    'OTHER': (label: 'أخرى', icon: '📌', color: 0xFF475569),
  };

  static String labelOf(String key) => all[key]?.label ?? 'أخرى';
  static String iconOf(String key) => all[key]?.icon ?? '📌';
  static int colorOf(String key) => all[key]?.color ?? 0xFF475569;
}

// ============================================================
// v16.9 — نماذج مكتمل تقرير المحافظ اليمنية
// ============================================================

/// طلب سداد — جمع أموال فردي أو جماعي (نمط جوالي ومحفظتي)
class SadaRequest {
  final int id;
  final int creatorId;
  final String title;
  final int amount; // لكل عضو في الجماعي، أو المبلغ الكلي في الفردي
  final String currency;
  final String kind; // SINGLE / GROUP
  final String status; // OPEN / PAID / CANCELLED / CLOSED
  final String? note;
  final String? dueDate;
  final String createdAt;
  final String? closedAt;

  SadaRequest({
    required this.id,
    required this.creatorId,
    required this.title,
    required this.amount,
    required this.currency,
    required this.kind,
    required this.status,
    this.note,
    this.dueDate,
    required this.createdAt,
    this.closedAt,
  });

  factory SadaRequest.fromMap(Map<String, Object?> m) => SadaRequest(
        id: m['id'] as int,
        creatorId: m['creatorId'] as int,
        title: (m['title'] ?? '') as String,
        amount: (m['amount'] as num).toInt(),
        currency: (m['currency'] ?? 'YER') as String,
        kind: (m['kind'] ?? 'SINGLE') as String,
        status: (m['status'] ?? 'OPEN') as String,
        note: m['note'] as String?,
        dueDate: m['dueDate'] as String?,
        createdAt: (m['createdAt'] ?? '') as String,
        closedAt: m['closedAt'] as String?,
      );
}

/// عضو في طلب سداد جماعي — حالته: PENDING / PAID / DECLINED
class SadaMember {
  final int id;
  final int requestId;
  final int userId;
  final String phone;
  final int amount;
  final String status;
  final String? paidAt;

  SadaMember({
    required this.id,
    required this.requestId,
    required this.userId,
    required this.phone,
    required this.amount,
    required this.status,
    this.paidAt,
  });

  factory SadaMember.fromMap(Map<String, Object?> m) => SadaMember(
        id: m['id'] as int,
        requestId: m['requestId'] as int,
        userId: m['userId'] as int,
        phone: (m['phone'] ?? '') as String,
        amount: (m['amount'] as num).toInt(),
        status: (m['status'] ?? 'PENDING') as String,
        paidAt: m['paidAt'] as String?,
      );
}

/// جهاز مسجل — حد 3 أجهزة مع رمز مؤقت وقفل بعد المحاولات الخاطئة (نمط ون كاش)
class RegisteredDevice {
  final int id;
  final int userId;
  final String fingerprint;
  final String deviceName;
  final String status; // ACTIVE / BLOCKED / REMOVED
  final String? tempPin;
  final String? tempPinExpiresAt;
  final int wrongAttempts;
  final String registeredAt;
  final String? lastSeenAt;

  RegisteredDevice({
    required this.id,
    required this.userId,
    required this.fingerprint,
    required this.deviceName,
    required this.status,
    this.tempPin,
    this.tempPinExpiresAt,
    required this.wrongAttempts,
    required this.registeredAt,
    this.lastSeenAt,
  });

  bool get pinValidNow {
    final exp = DateTime.tryParse(tempPinExpiresAt ?? '');
    return tempPin != null && exp != null && exp.isAfter(DateTime.now());
  }

  factory RegisteredDevice.fromMap(Map<String, Object?> m) => RegisteredDevice(
        id: m['id'] as int,
        userId: m['userId'] as int,
        fingerprint: (m['fingerprint'] ?? '') as String,
        deviceName: (m['deviceName'] ?? '') as String,
        status: (m['status'] ?? 'ACTIVE') as String,
        tempPin: m['tempPin'] as String?,
        tempPinExpiresAt: m['tempPinExpiresAt'] as String?,
        wrongAttempts: (m['wrongAttempts'] as num?)?.toInt() ?? 0,
        registeredAt: (m['registeredAt'] ?? '') as String,
        lastSeenAt: m['lastSeenAt'] as String?,
      );
}

/// كود استرداد نقدي لدى الوكيل — نمط كاش ONE وجوالي
class CashCode {
  final int id;
  final int userId;
  final int pocketId;
  final String code;
  final int amount;
  final String currency;
  final String status; // OPEN / REDEEMED / CANCELLED / EXPIRED
  final int? agentId;
  final String expiresAt;
  final String createdAt;
  final String? redeemedAt;

  CashCode({
    required this.id,
    required this.userId,
    required this.pocketId,
    required this.code,
    required this.amount,
    required this.currency,
    required this.status,
    this.agentId,
    required this.expiresAt,
    required this.createdAt,
    this.redeemedAt,
  });

  bool get isOpen => status == 'OPEN';
  bool get expiredNow => DateTime.tryParse(expiresAt)?.isBefore(DateTime.now()) ?? false;

  factory CashCode.fromMap(Map<String, Object?> m) => CashCode(
        id: m['id'] as int,
        userId: m['userId'] as int,
        pocketId: m['pocketId'] as int,
        code: (m['code'] ?? '') as String,
        amount: (m['amount'] as num).toInt(),
        currency: (m['currency'] ?? 'YER') as String,
        status: (m['status'] ?? 'OPEN') as String,
        agentId: m['agentId'] as int?,
        expiresAt: (m['expiresAt'] ?? '') as String,
        createdAt: (m['createdAt'] ?? '') as String,
        redeemedAt: m['redeemedAt'] as String?,
      );
}

/// طلب حذف حساب بأسباب — بشرط صفر الرصيد (نمط كاش ONE)
class DeletionRequest {
  final int id;
  final int userId;
  final String reasons; // مفصولة بفواصل من كتالوج الأسباب
  final String? otherReason;
  final String status; // PENDING / APPROVED / REJECTED
  final String createdAt;

  DeletionRequest({
    required this.id,
    required this.userId,
    required this.reasons,
    this.otherReason,
    required this.status,
    required this.createdAt,
  });

  List<String> get reasonList => reasons.split(',').where((e) => e.trim().isNotEmpty).toList();

  factory DeletionRequest.fromMap(Map<String, Object?> m) => DeletionRequest(
        id: m['id'] as int,
        userId: m['userId'] as int,
        reasons: (m['reasons'] ?? '') as String,
        otherReason: m['otherReason'] as String?,
        status: (m['status'] ?? 'PENDING') as String,
        createdAt: (m['createdAt'] ?? '') as String,
      );
}

/// كتالوج أسباب حذف الحساب — ذهب منتجي (نمط كاش ONE)
class DeletionReasons {
  DeletionReasons._();

  static const List<(String, String)> all = [
    ('NO_NEED', 'لم أعد أحتاج التطبيق'),
    ('BAD_EXPERIENCE', 'تجربة استخدام سيئة'),
    ('PRIVACY', 'مخاوف تتعلق بالخصوصية'),
    ('FEES_HIGH', 'الرسوم مرتفعة'),
    ('SERVICES_MISSING', 'الخدمات التي أحتاجها غير متوفرة'),
    ('DUPLICATE_ACCOUNT', 'لدي حساب آخر'),
    ('SWITCHED_APP', 'انتقلت لتطبيق آخر'),
    ('OTHER', 'سبب آخر'),
  ];

  static String labelOf(String key) {
    for (final r in all) {
      if (r.$1 == key) return r.$2;
    }
    return 'سبب آخر';
  }
}

/// قوالب بطاقات الإهداء — الكرم بالبطاقات (نمط كاش ONE: عيد/زواج/ميلاد)
class GiftCardTemplate {
  final String key;
  final String title;
  final String icon;
  final String message;
  final int color;

  const GiftCardTemplate(this.key, this.title, this.icon, this.message, this.color);

  static const List<GiftCardTemplate> all = [
    GiftCardTemplate('EID', 'عيدية', '🌙', 'عيد مبارك — تقبل الله طاعتكم، هذه عيدية من القلب 🌙', 0xFF0E7490),
    GiftCardTemplate('WEDDING', 'زواج', '💐', 'مبروك الزواج — رحمكما الله وبارك فيكما 💐', 0xFFB45309),
    GiftCardTemplate('BIRTHDAY', 'عيد ميلاد', '🎂', 'كل عام وأنت بخير — عيد ميلاد سعيد 🎂', 0xFF7C3AED),
    GiftCardTemplate('THANKS', 'شكر', '🤍', 'شكراً من القلب — عرفانك جميل 🤍', 0xFF15803D),
    GiftCardTemplate('GRADUATION', 'تخرج', '🎓', 'مبروك التخرج — وظيفة موفقة إن شاء الله 🎓', 0xFF1D4ED8),
    GiftCardTemplate('BABY', 'مولود جديد', '👶', 'مبروك المولود — بارك الله فيه ونمّاه على خير 👶', 0xFFBE185D),
  ];

  static GiftCardTemplate? byKey(String key) {
    for (final t in all) {
      if (t.key == key) return t;
    }
    return null;
  }
}

/// مكاتب التوصيل المعتمدة في المنصة (للطلبات متعددة المتاجر برسوم التوصيل)
/// v16.31 (طلب العميل): منطقة توصيل خاصة بالمتجر — التوصيل بالمحافظات
/// والمناطق: الرسوم (٠ = مجاني)، حد الطلب الذي يُصبح عنده التوصيل مجانياً،
/// والوقت التقريبي للتوصيل بالدقائق.
class DeliveryZone {
  final int id;
  final int storeId;
  final String name; // المنطقة / المحافظة
  final int fee; // 0 = توصيل مجاني
  final int minFree; // حد الطلب الذي يجعل التوصيل مجانياً (0 = بلا حد)
  final int etaMinutes; // الوقت التقريبي للتوصيل
  final bool isActive;
  final String createdAt;

  DeliveryZone({
    required this.id,
    required this.storeId,
    required this.name,
    this.fee = 0,
    this.minFree = 0,
    this.etaMinutes = 30,
    this.isActive = true,
    this.createdAt = '',
  });

  factory DeliveryZone.fromMap(Map<String, Object?> m) => DeliveryZone(
        id: (m['id'] as num).toInt(),
        storeId: (m['storeId'] as num).toInt(),
        name: (m['name'] ?? '') as String,
        fee: ((m['fee'] ?? 0) as num).toInt(),
        minFree: ((m['minFree'] ?? 0) as num).toInt(),
        etaMinutes: ((m['etaMinutes'] ?? 30) as num).toInt(),
        isActive: (m['isActive'] ?? 1) != 0 && m['isActive'] != false,
        createdAt: (m['createdAt'] ?? '') as String,
      );

  bool get isFree => fee <= 0;
}

class DeliveryOffice {
  final int id;
  final String name;
  final String city;
  final String phone;
  final int fee;
  final String estimatedTime;
  final double rating;
  final bool isActive;
  final String createdAt;

  DeliveryOffice({
    required this.id,
    required this.name,
    this.city = 'صنعاء',
    this.phone = '',
    this.fee = 100000,
    this.estimatedTime = '30-45 دقيقة',
    this.rating = 4.8,
    this.isActive = true,
    this.createdAt = '',
  });

  factory DeliveryOffice.fromMap(Map<String, Object?> m) => DeliveryOffice(
        id: (m['id'] as num).toInt(),
        name: (m['name'] ?? '') as String,
        city: (m['city'] ?? 'صنعاء') as String,
        phone: (m['phone'] ?? '') as String,
        fee: ((m['fee'] ?? 100000) as num).toInt(),
        estimatedTime: (m['estimatedTime'] ?? '30-45 دقيقة') as String,
        rating: ((m['rating'] ?? 4.8) as num).toDouble(),
        isActive: (m['isActive'] ?? 1) != 0 && m['isActive'] != false,
        createdAt: (m['createdAt'] ?? '') as String,
      );
}
