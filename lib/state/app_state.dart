// ============================================================
// A2Z HORIZON — حالة التطبيق (الجلسة + السلة + الإشعارات + التحديث)
// متكامل مع الواجهة الخلفية Next.js REST API عبر ApiClient
// ============================================================
import 'dart:convert';
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show WidgetsBinding, WidgetsBindingObserver, AppLifecycleState;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart' show ConflictAlgorithm;
import '../core/constants.dart';
import '../core/app_lock.dart';
import '../core/currency_prefs.dart';
import '../core/wallet_currency_prefs.dart';
import '../core/format.dart';
import '../core/network/api_client.dart';
import '../core/network/api_config.dart';
import '../core/network/api_exception.dart';
import '../core/network/endpoints.dart';
import '../data/server_orders_sync.dart';
import '../core/platform_web.dart';
import '../core/server_meta.dart';
import '../data/db.dart';
import '../data/engine.dart';
import '../data/engine_orders.dart';
import '../data/models.dart';
import '../data/repos.dart';
import '../data/seed.dart';
import '../data/engine_finance.dart';
import '../data/engine_wallet_extra.dart';
import '../data/server_catalog_sync.dart';
import '../core/device_guard.dart';
import '../core/rate_limiter.dart';
import '../core/remote_config.dart';

// ============================================================
// v16.46.5 — بنّاءو أجسام عقد وكيل التغذية الحالي (server contract)
// دوال نقية قابلة للاختبار — مطابقة نصية لتحققات الخادم:
//  - feed-user-review / feed-user-v3 : src/lib/agent-direct-reviewed.ts
//  - approve v2 الذرّي               : src/lib/agent-atomic-approval.ts
// الخادم يرفض أي حقل زائد أو ناقص (exact) — لذلك تُبنى الأجسام حصراً
// بالحقول المذكورة هنا، وكلها نصوص كما تُقارن نصياً في الخادم.
// ============================================================

/// مرجع سند التسليم النقدي: 4–128 حرفاً من [A-Za-z0-9_-] حصراً (proofRef)
final RegExp kAgentCashReceiptRefRx = RegExp(r'^[A-Za-z0-9_-]{4,128}$');

/// نص المبلغ كما يقارنه الخادم: (0|[1-9]…11)(.حتى 8 كسور) — بلا فواصل ولا صفر بادئ
final RegExp kAgentAmountStringRx = RegExp(r'^(0|[1-9]\d{0,11})(\.\d{1,8})?$');

/// رقم هاتف العميل: 4–15 رقماً حصراً (feed-user-review)
final RegExp kAgentPhoneRx = RegExp(r'^\d{4,15}$');

/// الحد الأعلى للتغذية الواحدة على الخادم (2,000,000) — تُسبق الفحوص المحلية
const double kAgentFeedMaxAmount = 2000000;

/// صالح مرجع سند التسليم النقدي؟ (المطابقة النصية لتحقق الخادم)
bool isValidAgentCashReceiptRef(String v) =>
    v.isNotEmpty && kAgentCashReceiptRefRx.hasMatch(v);

/// صالح نص المبلغ (نص خام بلا فواصل، أكبر من صفر، ≤ حد التغذية)؟
bool isValidAgentAmountString(String v, {bool checkMax = true}) {
  if (v.isEmpty || !kAgentAmountStringRx.hasMatch(v)) return false;
  final n = double.tryParse(v);
  if (n == null || !n.isFinite || n <= 0) return false;
  return !checkMax || n <= kAgentFeedMaxAmount;
}

/// صالح رقم هاتف العميل (4–15 رقماً)؟
bool isValidAgentPhone(String v) => kAgentPhoneRx.hasMatch(v);

/// صالحة الملاحظة؟ (اختيارية؛ ≤ 200 حرفاً بلا محارف تحكم — كما يتحقق الخادم)
bool isValidAgentNote(String v) =>
    v.length <= 200 && !RegExp(r'[\x00-\x1f\x7f]').hasMatch(v);

/// جسم المرحلة 1 — معاينة التغذية النقدية (POST /agent/feed-user-review):
/// {agentWalletId, currency, amount, cashReceiptRef, phone, note?} حصراً
Map<String, dynamic> buildAgentFeedReviewBody({
  required String agentWalletId,
  required String phone,
  required String currency,
  required String amount,
  required String cashReceiptRef,
  String? note,
}) => <String, dynamic>{
        'agentWalletId': agentWalletId,
        'currency': currency,
        'amount': amount,
        'cashReceiptRef': cashReceiptRef,
        'phone': phone,
        if (note != null && note.isNotEmpty) 'note': note,
      };

/// جسم المرحلة 2 — تنفيذ التغذية الموثّقة (POST /agent/feed-user-v3):
/// حقول المرحلة 1 نفسها + {reviewToken, confirmCashReceived: true} حصراً؛
/// يُرسل مع ترويسة X-Idempotency-Key نفسها العائدة من المعاينة (ليست مفتاحاً جديداً)
Map<String, dynamic> buildAgentFeedExecuteBody({
  required String agentWalletId,
  required String phone,
  required String currency,
  required String amount,
  required String cashReceiptRef,
  required String reviewToken,
  String? note,
}) => <String, dynamic>{
        'agentWalletId': agentWalletId,
        'currency': currency,
        'amount': amount,
        'cashReceiptRef': cashReceiptRef,
        'phone': phone,
        'reviewToken': reviewToken,
        'confirmCashReceived': true,
        if (note != null && note.isNotEmpty) 'note': note,
      };

/// جسم الاعتماد الذرّي v2 (POST /agent/approve + X-Idempotency-Key):
/// {requestId, expectedAgentWalletId, expectedCustomerUserId, expectedCurrency,
///  expectedAmount, confirmCashReceived, cashReceiptRef, note?} حصراً —
/// expectedAmount يجب أن يكون النص نفسه الموجود في request['amount']
/// (الخادم يقارن سلسلة نصية لا قيمة رقمية)
Map<String, dynamic> buildAgentApproveAtomicBody({
  required String requestId,
  required String expectedAgentWalletId,
  required String expectedCustomerUserId,
  required String expectedCurrency,
  required String expectedAmount,
  required String cashReceiptRef,
  String? note,
}) => <String, dynamic>{
        'requestId': requestId,
        'expectedAgentWalletId': expectedAgentWalletId,
        'expectedCustomerUserId': expectedCustomerUserId,
        'expectedCurrency': expectedCurrency,
        'expectedAmount': expectedAmount,
        'confirmCashReceived': true,
        'cashReceiptRef': cashReceiptRef,
        if (note != null && note.isNotEmpty) 'note': note,
      };

class AppState extends ChangeNotifier with WidgetsBindingObserver {
  final Engine eng;
  final OrderEngine orders;
  final Repo repo;
  late final FinanceEngine fin = FinanceEngine(eng);
  late final WalletExtraEngine wx = WalletExtraEngine(eng);

  // v16.9: حارس الجهاز + حالة الجهاز الحالي (نمط ون كاش: 3 أجهزة + رمز مؤقت)
  DeviceGuardReport? guardReport;
  bool deviceNeedsPin = false;
  String? pendingDeviceName;

  /// v16.8 (REQ العميل): إشعار عام لإعادة بناء الواجهة بعد تغيير حالات
  /// العرض العامة (مثل تخصيص العملة) — يغلف notifyListeners بدل استدعائه
  /// مباشرة من خارج الـ ChangeNotifier (الذي يرفضه المحلل الثابت).
  void notifyUiChanged() => notifyListeners();

  User? me;
  List<Map<String, String>> demoAccounts = [];
  int unread = 0;
  int cartCount = 0;
  bool seeding = true;
  final Completer<void> _seedCompleter = Completer<void>();

  String activePortal = 'client';
  List<String> availablePortals = ['client'];
  bool vpnRequired = false;
  bool vpnAcknowledged = false;

  /// هل الخادم متاح؟ (يُحدَّث من نتائج الاتصال؛ تعرضه الواجهة كشريط «وضع محلي»)
  bool serverOnline = true;

  /// هل لهذه الجلسة رمز خادم حقيقي؟ — يُستخدم لمداخل الشاشات الخادمية
  /// (لافتة السوق المتصل وقائمة نقطة البيع وبطاقة التحصيل) حتى لا تظهر
  /// في الجلسات المحلية/التجريبية مهما كان تصرف مؤشر الاتصال.
  bool _hasServerToken = false;
  bool get hasServerSession => _hasServerToken;

  /// v16.3: آخر رسالة فشل جلب من الخادم (عربية واضحة من ServerErrors) —
  /// دوال الجلب لا ترمي استثناءات تكسر الواجهة؛ الفشل يعيد بنية فارغة
  /// ويسجل سببه هنا لتعرضه الشاشات التي تريد ذلك بجانب الحالة الفارغة
  String? lastServerNotice;

  /// إصلاح P0 (توجيه التاجر): أدوار العمل القادمة من الخادم عبر /auth/me
  /// (OWNER/CASHIER/SUPERVISOR/DRIVER) — الخادم لا يعين دور MERCHANT للمستخدم
  /// بل يسجل أدواره في جدول MerchantRole، ولذلك لا يجوز الاعتماد على قاعدة
  /// SQLite المحلية فقط عند بناء البوابات المتاحة
  List<Map<String, String>> apiMerchantRoles = [];

  /// v16.46.1: ملف الكابتن الخادمي (/orders/driver-profile) — حالة التوفر
  /// والمركبة من مصدر خادمي واحد حتى تسري على كل الأجهزة والطابور نفسه.
  /// null = لا يوجد ملف (غير مسجّل كابتن أو وضع محلي بلا خادم)
  Map<String, dynamic>? apiDriverProfile;

  /// v16.48 (طلب العميل 02/01): تسجيلات مزود الخدمة للجلسة الحالية —
  /// شبكات واي فاي وغرف توصيل. تحدَّث في كل refresh من /registry/my (مع
  /// سقوط محلي) وتفتح بوابة المزود لمن فيه تسجيل معتمد. حقل serverId هو
  /// المعرف الخادمي الفعلي لكل سلسلة عمليات /api/registry.
  List<ProviderReg> providerRegs = const <ProviderReg>[];

  /// آخر إيصال تسليم من الخادم (قيد أجرة التوصيل 2105) — يعرضه سجل الأرباح
  Map<String, dynamic>? lastServerDeliveryReceipt;

  /// توجيه تلقائي مرة واحدة بعد تسجيل الدخول أو استعادة الجلسة، ثم يصبح
  /// التنقل بين البوابات حرًا بدون قفزات عند كل تحديث (إصلاح إحباط التاجر)
  bool _pendingAutoRoute = false;

  // إصلاح زر الثيم: وضع ليلي حقيقي بحالة مركزية وحفظ دائم
  bool isNight = false;

  /// v16.4.7: قفل البصمة — صحيح عند الإقلاع إذا كانت الجلسة محفوظة و
  /// «الدخول بالبصمة» مفعّلاً من الإعدادات ويدعمه الجهاز؛ يُصفّر عند الفتح
  /// بالبصمة (unlockSession) أو عند الخروج/انتهاء الجلسة.
  bool lockPending = false;

  /// فتح جلسة القفل بعد التحقق بالبصمة — يعيد بناء home في MaterialApp
  void unlockSession() {
    lockPending = false;
    notifyListeners();
  }

  String activePocketCurrency = 'YER';
  int activePocketIndex = 0;

  List<Pocket> userPockets = [];
  Map<String, dynamic>? userWallet;

  void setActivePocketCurrency(String cur, {int index = 0}) {
    activePocketCurrency = cur;
    activePocketIndex = index;
    notifyListeners();
  }

  // v16.25: وضع التسوق النشط ومكتب التوصيل المختار ومتجر التسوق الذاتي
  String shoppingMode = 'MERCHANT_DELIVERY'; // MERCHANT_DELIVERY | PLATFORM_DELIVERY | SELF_SHOPPING
  int? selectedDeliveryOfficeId;
  int? selfShoppingStoreId;

  void setShoppingMode(String mode, {int? deliveryOfficeId, int? selfStoreId}) {
    shoppingMode = mode;
    if (deliveryOfficeId != null) selectedDeliveryOfficeId = deliveryOfficeId;
    if (selfStoreId != null) selfShoppingStoreId = selfStoreId;
    if (mode != 'SELF_SHOPPING') selfShoppingStoreId = null;
    notifyListeners();
  }

  void setSelectedDeliveryOffice(int? officeId) {
    selectedDeliveryOfficeId = officeId;
    notifyListeners();
  }

  void setSelfShoppingStore(int? storeId) {
    selfShoppingStoreId = storeId;
    notifyListeners();
  }

  AppState()
      : eng = Engine(Db.instance),
        orders = OrderEngine(Engine(Db.instance)),
        repo = Repo(Db.instance) {
    // إصلاح تدقيق A2: ربط معالج 401 — انتهاء الجلسة على الخادم يفرغ الحالة المحلية فوراً
    ApiClient.configure(onUnauthorized: _handleUnauthorized);
    // v16.4.7: مراقب دورة حياة التطبيق — استئناف الاستطلاع عند العودة وإيقافه عند الخلفية
    WidgetsBinding.instance.addObserver(this);
  }

  /// معالجة 401 من الخادم: تفريغ الجلسة بدون استدعاء الخادم (تجنّب حلقة 401).
  /// حارس me == null يمنع التدخل أثناء فشل تسجيل دخول جديد (الخادم يرجع 401 عند كلمة مرور خاطئة).
  // v16.47.2 (تقرير وكلاء الاختبار ٢٠٢٦/١٢/٢٩): صارت Future — حذف التوكن
  // كان يجري fire-and-forget قبل إعادة تحميل صفحة الويب مباشرة، فتسبقه
  // إعادة التحميل أحياناً ويبقى التوكن في التخزين فيعود الدخول تلقائياً
  // بعد الخروج. من يستدعيها بلا انتظار (رد 401 من ApiClient) تعمل كما كانت.
  Future<void> _handleUnauthorized() async {
    if (me == null) return;
    me = null;
    userPockets = [];
    userWallet = null;
    _agentWalletId = null; // v16.46.5: كاش محفظة الوكيل للجلسة حصراً
    apiMerchantRoles = []; // إصلاح P0: تنظيف أدوار العمل عند انتهاء الجلسة
    activePortal = 'client';
    availablePortals = ['client'];
    vpnAcknowledged = false;
    lockPending = false; // v16.4.7: لا قفل بعد انتهاء الجلسة — نعود لشاشة الدخول
    _hasServerToken = false;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(ApiConfig.tokenKey);
      await prefs.remove(ApiConfig.sessionUserIdKey);
    } catch (_) {}
    notifyListeners();
  }

  /// تحويل بيانات المستخدم القادمة من الـ API إلى نموذج User
  User _parseUser(Map<String, dynamic> m) {
    final rawId = m['id'];
    int parsedId;
    if (rawId is int) {
      parsedId = rawId;
    } else if (rawId is String) {
      parsedId = int.tryParse(rawId) ?? rawId.hashCode.abs();
    } else {
      parsedId = 1;
    }

    return User(
      id: parsedId,
      username: (m['username'] ?? m['phone'] ?? '').toString(),
      phone: (m['phone'] ?? '').toString(),
      name: (m['fullName'] ?? m['name'] ?? '').toString(),
      role: (m['role'] ?? Roles.client).toString(),
      status: (m['status'] ?? 'ACTIVE').toString(),
      kyc: (m['kycStatus'] ?? m['kyc'] ?? 'UNVERIFIED').toString(),
      country: (m['countryCode'] ?? m['country'] ?? 'YE').toString(),
      avatar: (m['avatar'] ?? '👤').toString(),
      createdAt: (m['createdAt'] ?? '').toString(),
      kycDocumentRef: m['kycDocumentRef']?.toString(),
      kycReviewedAt: m['kycReviewedAt']?.toString(),
      kycRejectionReason: m['kycRejectionReason']?.toString(),
      kycSubmittedAt: m['kycSubmittedAt']?.toString(),
      isFamilyRestricted: m['isFamilyRestricted'] == true || m['isFamilyRestricted'] == 1 || m['provisional'] == true || m['guardianUserId'] != null,
      familyHeadId: m['familyHeadId'] is int ? m['familyHeadId'] as int : null,
      displayName: m['displayName']?.toString(),
      provisional: m['provisional'] == true || m['provisional'] == 1,
    );
  }

  /// إصلاح P0: تحويل أدوار العمل القادمة من الخادم إلى قائمة موحدة
  /// استجابة /auth/me: merchantRoles: [{role, walletId, merchantName}]
  List<Map<String, String>> _parseApiMerchantRoles(dynamic raw) {
    final list = <Map<String, String>>[];
    if (raw is List) {
      for (final r in raw) {
        if (r is Map) {
          final role = (r['role'] ?? r['roleType'] ?? '').toString().toUpperCase();
          if (role.isNotEmpty) {
            list.add({
              'role': role,
              'merchantName': (r['merchantName'] ?? '').toString(),
              // v16.47.4: محفظة الفرع — تربط الدور بمتجره في مزامنة مكان العمل.
              'walletId': (r['walletId'] ?? '').toString(),
            });
          }
        }
      }
    }
    return list;
  }

  /// تحويل بيانات الجيب القادمة من Next.js API إلى نموذج Pocket
  Pocket _parsePocket(Map<String, dynamic> m) {
    final rawId = m['id'];
    int parsedId;
    if (rawId is int) {
      parsedId = rawId;
    } else if (rawId is String) {
      parsedId = int.tryParse(rawId) ?? rawId.hashCode.abs();
    } else {
      parsedId = 0;
    }

    int numVal = 1;
    if (m['number'] is int) {
      numVal = m['number'] as int;
    } else if (m['pocketNumber'] is String) {
      final pStr = m['pocketNumber'] as String;
      final digit = RegExp(r'\d+').firstMatch(pStr);
      if (digit != null) numVal = int.tryParse(digit.group(0)!) ?? 1;
    }

    int balVal = 0;
    if (m['cashBalance'] != null) {
      balVal = Money.parse(m['cashBalance'].toString());
    } else if (m['balance'] != null) {
      balVal = m['balance'] is int ? m['balance'] as int : Money.parse(m['balance'].toString());
    }

    return Pocket(
      id: parsedId,
      userId: me?.id ?? 0,
      number: numVal,
      currency: m['currency'] as String?,
      balance: balVal < 0 ? 0 : balVal,
    );
  }



  /// في إصدارات الإنتاج لا يُسمح بالدخول المحلي (أوفلاين) بحساب إدارة —
  /// كلمة مرور حساب الإدارة التجريبي معروفة في الكود المصدري، والدخول
  /// المحلي إليه يفتح بوابة الإدارة على أي جهاز دون خادم يتحقق منها.
  static bool _localLoginAllowed(User u) {
    if (kDebugMode) return true;
    return u.role != Roles.admin;
  }

  /// v16.19 (تدقيق): رسالة رفض الدخول عندما يكون الخادم غير متاح ورُفض
  /// الدخول في بيانات الجهاز. كانت رسالة «لا يوجد اتصال بالخادم» تُستبدل
  /// بسبق الرفض الحقيقي، فيظن من أخطأ في كلمة المرور (أو صاحب الحساب
  /// الموقوف) أن الخلل في الشبكة. استثناء واحد: «لا يوجد حساب» لا يُحسم
  /// محلياً — فقد يكون الحساب مسجلاً على الخادم فقط — فيُذكر الأمران معاً.
  static String _localRefusalMessage(String localMessage) {
    if (localMessage.contains('لا يوجد حساب بهذا الرقم')) {
      return 'لا يوجد حساب بهذا الرقم على هذا الجهاز، وتعذر الاتصال بالخادم للتحقق — '
          'تحقق من اتصالك بالإنترنت وأعد المحاولة';
    }
    return '$localMessage (التحقق من بيانات هذا الجهاز — بلا اتصال بالخادم)';
  }

  /// للاختبارات فقط: يفتح جلسة لمستخدم موجود في قاعدة الجهاز بنفس مسار
  /// الدخول المحلي (جلسة + توجيه تلقائي + refresh) دون المرور بشاشة الدخول.
  @visibleForTesting
  Future<void> startLocalSessionForTest(User u) async {
    seeding = false;
    me = u;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(ApiConfig.sessionUserIdKey, me!.id);
    _pendingAutoRoute = true;
    await refresh();
    // جلسة محلية بلا رمز خادم = وضع محلي كما في مسار الدخول المحلي الحقيقي
    final hasToken = (prefs.getString(ApiConfig.tokenKey) ?? '').isNotEmpty;
    _hasServerToken = hasToken;
    serverOnline = hasToken && !ApiClient.isServerSuspectedOffline;
    notifyListeners();
  }

  /// استعادة الجلسة بالـ Token أو بالمعرف المحلي
  Future<void> bootstrap() async {
    // v16.8 (REQ العميل): تخصيص العملة — تحميل الرمز/الاسم المخصص قبل أي عرض للمبالغ
    unawaited(CurrencyPrefs.load());

    // v16.9.7 (REQ العميل): العملات الرئيسية — تخصيص وتفعيل منفصلان —
    // تحميل قائمة العملات المخصصة ومفعّلها قبل أي عرض للجيوب والدفع
    // v16.9.13: بعد اكتمال التحميل نُبلغ الواجهة — وإلا ظهرت شرائح بطاقة
    // الرئيسية بالقائمة الافتراضية لوهلة قبل تطبيق تخصيص المستخدم المحفوظ
    unawaited(WalletCurrencyPrefs.load().then((_) {
      if (WalletCurrencyPrefs.isLoaded) notifyUiChanged();
    }));

    // v16.9: مكتمل تقرير المحافظ — محدد المعدل + التكوين المُدار + حارس الجهاز
    // + مسح الاسترجاع الآلي REVERSE والأكواد المنتهية
    unawaited(_walletExtraInit());

    // v16.47.3 (تقرير وكلاء الهاتف ٣٠/١٢): مهلة قصوى لسلسلة الإقلاع كلها —
    // تحت اختناق موارد البيئة (تحميلات متوازية) كان البذر المحلي يعلق
    // أحياناً فيعلّق معه شاشة «جارٍ تهيئة الخزائن…» للأبد. الآن: مهلة ٢٥
    // ثانية للبذر، وأي استثناء في السلسلة يُبتلع، وseeding تُطفأ في finally
    // دائماً — التطبيق يعمل بخادم حي حتى لو تعثر المسار المحلي.
    try {
    demoAccounts = await Seed.run(Db.instance).timeout(
      const Duration(seconds: 25),
      onTimeout: () => const [],
    );
    if (!_seedCompleter.isCompleted) _seedCompleter.complete();

    // P0 مطابقة الأمانة: يجعل رصيد بنوك الأمانة مطابقاً تماماً للمستحقات لكل
    // عملة ويكتب أي فرق تاريخي قيداً تعويضياً على رأس المال — بعد ذلك تحافظ
    // Ledger.entry على التطابق تلقائياً مع كل حركة على 1101
    try {
      await repo.repairEscrowBanks();
    } catch (_) {}

    // v16.3: كشف إصدار الخادم وميزاته مرة واحدة لكل جلسة (GET /api/meta بحد مهلة
    // 4 ثوان — غير معيق؛ 404/فشل يعني خادماً قديماً والنتيجة مخزنة عبر getServerMeta)
    unawaited(probe(resolve: (p) => p));

    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString(ApiConfig.tokenKey);

    // إصلاح زر الثيم: استرجاع الوضع الليلي المحفوظ قبل أي عرض
    isNight = prefs.getBool('a2z_night_mode') ?? false;

    if (token != null && token.isNotEmpty) {
      try {
        final res = await ApiClient.instance.get(Endpoints.me);
        if (res['ok'] == true && res['user'] != null) {
          final uMap = res['user'] as Map<String, dynamic>;
          me = await _bridgeToLocal(_parseUser(uMap));
          _pendingAutoRoute = true; // إصلاح P0: التوجيه لبوابة الدور عند فتح التطبيق
          await refresh();
        }
      } catch (e) {
        debugPrint('Session restore from token failed: $e');
        final savedId = prefs.getInt(ApiConfig.sessionUserIdKey);
        if (savedId != null) {
          try {
            final u = await repo.user(savedId);
            if (u.isActive) {
              me = u;
              _pendingAutoRoute = true;
              await refresh();
            }
          } catch (_) {}
        }
      }
    } else {
      final savedId = prefs.getInt(ApiConfig.sessionUserIdKey);
      if (savedId != null) {
        // إصلاح تدقيق الويب: على الإقلاع البارد قد تتسابق استعادة الجلسة مع
        // تهيئة قاعدة البيانات (OPFS/sqlite wasm) فيفشل repo.user بصمت هنا
        // (catch فارغ) ويظهر تسجيل الدخول رغم وجود جلسة صالحة — لذا نعيد
        // المحاولة مرة واحدة بعد مهلة قصيرة قبل الاستسلام.
        Future<void> tryRestore() async {
          final u = await repo.user(savedId);
          if (u.isActive) {
            me = u;
            _pendingAutoRoute = true;
            await refresh();
          }
        }
        try {
          await tryRestore();
        } catch (_) {
          try {
            await Future.delayed(const Duration(milliseconds: 1800));
            await tryRestore();
          } catch (e) {
            debugPrint('Session restore failed after retry: $e');
          }
        }
      }
    }
    // v16.4.7: قفل البصمة عند الإقلاع — فقط إن وُجدت جلسة محفوظة
    // وفعّل المستخدم «الدخول بالبصمة» من الإعدادات ويدعمه الجهاز
    if (me != null) {
      try {
        if (await AppLock.shouldLockOnLaunch) lockPending = true;
      } catch (_) {}
    }
    } catch (e) {
      debugPrint('bootstrap failed: $e');
    } finally {
    seeding = false;
    notifyListeners();
    // v16.4.7: تشغيل الاستطلاع الدوري بعد جاهزية الجلسة — يزامن الأرصدة
    // والإشعارات والطلبات تلقائياً (اعتماد الوكيل لطلب التغذية مثلاً)
    _startAutoPoll();
    }
  }

  /// إصلاح زر الثيم: تبديل حقيقي محفوظ — يطبق عبر themeMode في MaterialApp
  void toggleTheme() {
    isNight = !isNight;
    SharedPreferences.getInstance().then((p) => p.setBool('a2z_night_mode', isNight));
    notifyListeners();
  }

  // ============================================================
  // v16.9 — مكتمل تقرير المحافظ اليمنية
  // ============================================================

  /// تهيئة خدمات v16.9: محدد المعدل + التكوين المُدار من الخادم +
  /// حارس الجهاز + مسح الاسترجاع الآلي REVERSE والأكواد المنتهية
  Future<void> _walletExtraInit() async {
    try {
      await RateLimiter.load();
      await RemoteConfig.loadBundled();
      unawaited(RemoteConfig.refreshFromServer().then((ok) {
        if (ok) notifyUiChanged();
      }));
      guardReport = await DeviceGuard.scan();
      notifyUiChanged();
      await wx.reverseExpiredEscrowLinks();
      await wx.sweepExpiredCashCodes();
    } catch (_) {}
  }

  /// تسجيل الجهاز الحالي بعد الدخول — يصدر رمزاً مؤقتاً للجهاز الجديد
  /// (نمط ون كاش: حد 3 أجهزة، الرمز يصل كإشعار نظام محاكياً SMS)
  Future<void> ensureDeviceRegistered() async {
    if (me == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      var fp = prefs.getString('a2z_device_fp');
      if (fp == null || fp.isEmpty) {
        fp = 'FP-${DateTime.now().microsecondsSinceEpoch.toRadixString(36).toUpperCase()}';
        await prefs.setString('a2z_device_fp', fp);
      }
      final name = DeviceGuard.deviceLabel();
      pendingDeviceName = name;
      final res = await wx.deviceRegister(userId: me!.id, fingerprint: fp, deviceName: name);
      deviceNeedsPin = !res.ok || ((res.data['state'] ?? '') == 'NEEDS_PIN');
      notifyUiChanged();
    } catch (_) {}
  }

  /// تأكيد رمز تفعيل الجهاز من صفحة الأجهزة
  Future<OpResult> confirmDevicePin(String pin) async {
    if (me == null) return OpResult(false, 'لا جلسة نشطة');
    final prefs = await SharedPreferences.getInstance();
    final fp = prefs.getString('a2z_device_fp') ?? '';
    final res = await wx.deviceConfirmPin(userId: me!.id, fingerprint: fp, pin: pin);
    if (res.ok) {
      deviceNeedsPin = false;
      notifyUiChanged();
    }
    return res;
  }

  /// تسجيل الدخول عبر Next.js API مع حفظ JWT
  Future<OpResult> login(String phone, String password) async {
    try {
      final res = await ApiClient.instance.post(
        Endpoints.login,
        data: {
          'identifier': phone,
          'password': password,
        },
      );

      if (res['ok'] == true) {
        if (res['needsOtp'] == true) {
          return OpResult(true, 'يرجى إدخال رمز التحقق', data: {'needsOtp': true});
        }

        final token = res['token']?.toString();
        if (token != null && token.isNotEmpty) {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(ApiConfig.tokenKey, token);
          // v16.5: تذكّر الجلسة للدخول السريع بالبصمة/الرمز لاحقاً
          await _rememberSession(token, phone: phone);

          try {
            final meRes = await ApiClient.instance.get(Endpoints.me);
            if (meRes['ok'] == true && meRes['user'] != null) {
              // v16.47.5 (موجة 2 — P1 تعليق الدخول): نجاح التحقق الخادمي يجب
              // ألا يعلق أبداً على قاعدة الجهاز المعطلة (worker المتصفح ميت
              // تحت ضغط الموارد فتعلق كل استعلاماته بلا رد). مهلة 25 ثانية على
              // العمل المحلي؛ مع انقضائها يكتمل الدخول ببيانات الخادم ويعيد
              // التطبيق المزامنة تلقائياً في refresh لاحق — بدل شاشة دخول
              // مجمدة وزر معطل إلى ما لا نهاية.
              try {
                me = await _bridgeToLocal(
                  _parseUser(meRes['user'] as Map<String, dynamic>),
                ).timeout(const Duration(seconds: 25));
              } on TimeoutException {
                me = _parseUser(meRes['user'] as Map<String, dynamic>);
              }
              apiMerchantRoles = _parseApiMerchantRoles(
                (meRes['user'] as Map<String, dynamic>)['merchantRoles'],
              );
              _hasServerToken = true;
              await prefs.setInt(ApiConfig.sessionUserIdKey, me!.id);
              _pendingAutoRoute = true; // إصلاح P0: فتح لوحة الدور مباشرة بعد الدخول
              try {
                await refresh().timeout(const Duration(seconds: 25));
              } on TimeoutException {
                // الجلسة صالحة والتوكن محفوظ — تعيد refresh نفسها لاحقاً.
              }
              notifyListeners();
              return OpResult(true, 'تم تسجيل الدخول بنجاح', data: {'token': token, 'user': meRes['user']});
            }
          } catch (_) {
            // v16.28 إصلاح أمني جوهري (B1): كان هذا السقوط يختلق مستخدماً محلياً
            // بمعرّف 1 — وفي كل قاعدة users.id=1 هو حساب الإدارة المزروع، فكان
            // فشل /auth/me العابر بعد توكن صحيح يفتح بوابة الإدارة محلياً.
            // الآن: بعد توكن خادمي صحيح نحاول الدخول المحلي بنفس بيانات الاعتماد
            // (مطابقة الهاتف+كلمة المرور) — وإن لم يوجد ظل محلي نرفض الدخول برسالة
            // واضحة بدل اختلاق هوية. لا معرّفات مصطنعة أبداً.
            if (seeding) await _seedCompleter.future;
            final localRes = await eng.login(phone, password);
            if (localRes.ok) {
              final u = User.fromMap(localRes.data['user'] as Map<String, Object?>);
              if (!_localLoginAllowed(u)) {
                return OpResult(false, 'دخول الإدارة يتطلب الاتصال بالخادم');
              }
              me = u;
              serverOnline = true; // التوكن الخادمي صحيح — الخادم متصل
              _hasServerToken = true;
              final prefs2 = await SharedPreferences.getInstance();
              await prefs2.setInt(ApiConfig.sessionUserIdKey, me!.id);
              _pendingAutoRoute = true;
              await refresh();
              notifyListeners();
              return OpResult(true, 'تم تسجيل الدخول بنجاح', data: {'token': token});
            }
            return OpResult(false, 'تم التحقق من حسابك لكن تعذر إكمال تحميل الملف — أعد المحاولة');
          }
        }
      }
      return OpResult(false, res['error']?.toString() ?? 'فشل تسجيل الدخول');
    } on ApiException catch (e) {
      // السقوط للمحرك المحلي فقط عند انقطاع الاتصال (statusCode == null) —
      // أما رفض الخادم (كلمة خاطئة 401، حظر 429) فيُعرض سببه كما هو.
      // الاستثناء الوحيد: الحسابات التجريبية المدمجة (تُعرَف برقم هاتفها في البذور)
      // تبقى قابلة للدخول محلياً كي تعمل تجربة الأدوار دون اعتماد على الخادم.
      final isDemoAccount = demoAccounts.any((a) => a['phone'] == phone.trim());
      if (e.statusCode == null || (e.statusCode == 401 && isDemoAccount)) {
        if (seeding) await _seedCompleter.future;
        final localRes = await eng.login(phone, password);
        if (localRes.ok) {
          final u = User.fromMap(localRes.data['user'] as Map<String, Object?>);
          if (!_localLoginAllowed(u)) {
            return OpResult(false, 'دخول الإدارة يتطلب الاتصال بالخادم');
          }
          me = u;
          serverOnline = false;
          _hasServerToken = false;
          final prefs = await SharedPreferences.getInstance();
          await prefs.setInt(ApiConfig.sessionUserIdKey, me!.id);
          _pendingAutoRoute = true; // إصلاح P0: التوجيه يعمل أيضاً في الوضع المحلي
          await refresh();
          notifyListeners();
          return OpResult(true, '${localRes.message} (الوضع المحلي — دون اتصال بالخادم)', data: localRes.data);
        }
        // v16.19 (تدقيق): حساب محلي لم يكتمل تحقق رقمه لا يفتح جلسة — يُعاد
        // إصدار الرمز وتنتقل الشاشة إلى إدخاله (نفس شكل استجابة الخادم needsOtp)
        if (localRes.data['needsOtp'] == true) {
          serverOnline = false;
          return OpResult(true, 'يرجى إدخال رمز التحقق', data: localRes.data);
        }
        // v16.19 (تدقيق): الخادم غير متاح ورُفض الدخول محلياً — سبب الرفض
        // المحلي أصدق من رسالة الاتصال العامة
        if (e.statusCode == null) return OpResult(false, _localRefusalMessage(localRes.message));
      }
      return OpResult(false, ServerErrors.message(e));
    } catch (e) {
      try {
        if (seeding) await _seedCompleter.future;
        final localRes = await eng.login(phone, password);
        if (localRes.ok) {
          final u = User.fromMap(localRes.data['user'] as Map<String, Object?>);
          if (!_localLoginAllowed(u)) {
            return OpResult(false, 'دخول الإدارة يتطلب الاتصال بالخادم');
          }
          me = u;
          serverOnline = false;
          _hasServerToken = false;
          final prefs = await SharedPreferences.getInstance();
          await prefs.setInt(ApiConfig.sessionUserIdKey, me!.id);
          _pendingAutoRoute = true;
          await refresh();
          notifyListeners();
          return OpResult(true, '${localRes.message} (الوضع المحلي — دون اتصال بالخادم)', data: localRes.data);
        }
        // v16.19: الحساب المحلي غير الموثَّق لا يفتح جلسة — رمز جديد وإدخاله
        if (localRes.data['needsOtp'] == true) {
          serverOnline = false;
          return OpResult(true, 'يرجى إدخال رمز التحقق', data: localRes.data);
        }
      } catch (_) {}
      return OpResult(false, 'تعذر تسجيل الدخول — تأكد من اتصالك بالإنترنت وأعد المحاولة');
    }
  }

  /// التحقق من OTP عبر Next.js API وحفظ JWT
  Future<OpResult> verifyOtp(String phone, String otp) async {
    try {
      final res = await ApiClient.instance.post(
        Endpoints.verifyOtp,
        data: {'phone': phone, 'otp': otp},
      );

      if (res['ok'] == true) {
        final token = res['token']?.toString();
        if (token != null && token.isNotEmpty) {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(ApiConfig.tokenKey, token);
          // v16.5: تذكّر الجلسة للدخول السريع بالبصمة/الرمز لاحقاً
          await _rememberSession(token, phone: phone);

          final meRes = await ApiClient.instance.get(Endpoints.me);
          if (meRes['ok'] == true && meRes['user'] != null) {
            me = await _bridgeToLocal(_parseUser(meRes['user'] as Map<String, dynamic>));
            apiMerchantRoles = _parseApiMerchantRoles((meRes['user'] as Map<String, dynamic>)['merchantRoles']);
            await prefs.setInt(ApiConfig.sessionUserIdKey, me!.id);
            _pendingAutoRoute = true; // إصلاح P0: توجيه بعد التحقق من OTP
            await refresh();
            notifyListeners();
            return OpResult(true, 'تم التحقق بنجاح', data: {'token': token, 'user': meRes['user']});
          }
        }
        return OpResult(true, 'تم التحقق بنجاح');
      }
      return OpResult(false, res['error']?.toString() ?? 'رمز التحقق غير صحيح');
    } on ApiException catch (e) {
      // إصلاح P1 (تدقيق الويب): الخادم غير متاح؟ تحقق محلي من الرمز المُصدَر
      // أوفلاين ثم جلسة كاملة (نفس نمط الدخول المحلي)
      if (e.statusCode == null) {
        try {
          final r = await eng.verifyOtpLocal(phone, otp);
          if (r.ok) {
            final uid = (r.data as Map)['userId'] as int;
            me = await repo.user(uid);
            final prefs = await SharedPreferences.getInstance();
            await prefs.setInt(ApiConfig.sessionUserIdKey, uid);
            _pendingAutoRoute = true;
            await refresh();
            notifyListeners();
            return OpResult(true, 'تم التحقق بنجاح');
          }
          return r;
        } catch (_) {}
      }
      return OpResult(false, ServerErrors.message(e));
    } catch (e) {
      return OpResult(false, ServerErrors.message(e));
    }
  }

  /// v16.19: إلغاء تسجيل محلي معلَّق لم يكتمل تحقق رقمه — يستدعيه زر
  /// «رجوع وتغيير الرقم» بعد تسجيل بلا خادم (يحذف حساباً بلا رصيد ولا حركات فقط)
  Future<OpResult> abandonLocalRegistration(String phone) => eng.abandonUnverifiedRegistration(phone);

  /// تسجيل مستخدم جديد
  Future<OpResult> register({
    required String phone,
    required String password,
    required String fullName,
    required String countryCode,
  }) async {
    try {
      final res = await ApiClient.instance.post(
        Endpoints.register,
        data: {
          'phone': phone,
          'password': password,
          'fullName': fullName,
          'countryCode': countryCode,
        },
      );
      if (res['ok'] == true) {
        // تدقيق 04/12: الخادم بلا مزوّد SMS يعيد devCode — الرسالة تصف الحقيقة
        // (الرمز معروض في التطبيق) بدل «أُرسل» رسالة زائفة
        final hasDevCode = res['devCode'] != null &&
            (res['devCode']?.toString().isNotEmpty == true);
        return OpResult(true,
            hasDevCode ? 'تم إنشاء الحساب — أدخل رمز التحقق المعروض أدناه' : 'تم إرسال رمز التحقق بنجاح',
            data: res);
      }
      return OpResult(false, res['error']?.toString() ?? 'فشل إنشاء الحساب');
    } on ApiException catch (e) {
      // إصلاح P1 (تدقيق الويب): فشل الاتصال بالخادم (statusCode == null)
      // كان يُنهي التسجيل فوراً دون تجربة المحرك المحلي — رغم أن فلسفة
      // التطبيق أوفلاين-أولاً (الدخول والعمليات تعمل بلا خادم).
      // الخادم غير متاح؟ أنشئ الحساب محلياً بنفس مسار eng.register.
      if (e.statusCode == null) {
        try {
          final r = await eng.register(
            name: fullName,
            username: 'u_$phone',
            phone: phone,
            password: password,
            asMerchant: false,
            country: countryCode,
          );
          if (r.ok) {
            // وضع أوفلاين: أصدر رمز التحقق محلياً وأمرره للواجهة ليظهر للمستخدم
            // (بديل SMS — الوضع المحلي/التجريبي فقط)
            // v16.19: نُعلم الحالة أننا في الوضع المحلي كما في مسار الدخول —
            // فالشاشة تعتمدها في وصف الرمز (لم تُرسل رسالة)
            serverOnline = false;
            final code = await eng.issueOtp(phone);
            return OpResult(true, r.message, data: {'devCode': code, ...?r.data as Map?});
          }
          return r;
        } catch (_) {}
      }
      return OpResult(false, ServerErrors.message(e));
    } catch (e) {
      try {
        final r = await eng.register(
          name: fullName,
          username: 'u_$phone',
          phone: phone,
          password: password,
          asMerchant: false,
          country: countryCode,
        );
        return r;
      } catch (_) {}
      return OpResult(false, ServerErrors.message(e));
    }
  }

  /// تسجيل الخروج وحذف التوكن
  Future<void> logout() async {
    try {
      await ApiClient.instance.post(Endpoints.logout);
    } catch (_) {}
    // v16.5: توكن الجلسة المُتذكّرة يبقى محفوظاً عمداً — كي يتمكن
    // المستخدم الموثق من العودة بالبصمة أو رمز الدفع بدون كلمة المرور.
    // حذفه الكامل يحدث فقط عند تسجيل الدخول بحساب آخر (forgetRemembered).
    // v16.47.2: ننتظر اكتمال مسح التوكن النشط قبل إعادة التحميل (كان يُسبق).
    await _handleUnauthorized();
    // v16.9.19 (إصلاح P1 تدقيق الويب): انتقال الخروج داخل الجلسة كان يفسد طبقة
    // رسم CanvasKit — شاشة الدخول تعود بشجرة دلالية سليمة لكنها لا تُرسم
    // (إطار يتيم بدوّار). إعادة تحميل الصفحة بعد تنظيف الحالة والتوكن أعلاه
    // تعيد الإقلاع نظيفة مع شاشة دخول كاملة. على أندرويد/iOS بلا أي أثر.
    await Future<void>.delayed(const Duration(milliseconds: 200));
    webReloadPage();
  }

  /// حذف الجلسة المُتذكّرة نهائياً (تسجيل الدخول بحساب آخر)
  Future<void> forgetRememberedSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_rememberedTokenKey);
      await prefs.remove(_rememberedPhoneKey);
    } catch (_) {}
  }

  // ============ v16.5 (REQ العميل): الدخول بالبصمة أو بالرمز السري ============
  // «حاليا أنا كمستخدم موثق مفروض ادخل بالرمز فقط او البصمه» —
  // الجلسة الأخيرة تُحفظ على الجهاز (توكن مُتذكّر)، وشاشة الدخول تعرض
  // زر البصمة وزر الدخول بالرمز السري بدل كتابة كلمة المرور كل مرة.
  static const String _rememberedTokenKey = 'a2z_remembered_token';
  static const String _rememberedPhoneKey = 'a2z_remembered_phone';

  /// هل توجد جلسة محفوظة يمكن فتحها بالبصمة/الرمز؟
  Future<bool> get hasRememberedSession async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return (prefs.getString(_rememberedTokenKey) ?? '').isNotEmpty ||
          (prefs.getInt(ApiConfig.sessionUserIdKey) != null);
    } catch (_) {
      return false;
    }
  }

  /// حفظ التوكن كجلسة مُتذكّرة (تُستدعى بعد كل دخول ناجح بكلمة المرور/OTP)
  Future<void> _rememberSession(String token, {String? phone}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_rememberedTokenKey, token);
      // v16.53.0: هاتف الجلسة المُتذكّرة — لربط رمز الدفع بالحساب الصحيح (إصلاح P0)
      await prefs.setString(_rememberedPhoneKey, phone ?? '');
    } catch (_) {}
  }

  /// رقم هاتف الجلسة المُتذكّرة (للدخول السريع بالرمز من شاشة الدخول)
  Future<String?> get rememberedPhone async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final p = prefs.getString(_rememberedPhoneKey) ?? '';
      if (p.isNotEmpty) return p;
      final savedId = prefs.getInt(ApiConfig.sessionUserIdKey);
      if (savedId != null) return (await repo.user(savedId)).phone;
    } catch (_) {}
    return null;
  }

  /// الدخول السريع: يفتح الجلسة المحفوظة (بعد نجاح البصمة أو الرمز السري)
  Future<OpResult> quickLoginWithRemembered() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString(_rememberedTokenKey) ?? '';
    if (token.isNotEmpty) {
      try {
        await prefs.setString(ApiConfig.tokenKey, token);
        final res = await ApiClient.instance.get(Endpoints.me);
        if (res['ok'] == true && res['user'] != null) {
          me = await _bridgeToLocal(_parseUser(res['user'] as Map<String, dynamic>));
          apiMerchantRoles = _parseApiMerchantRoles((res['user'] as Map<String, dynamic>)['merchantRoles']);
          await prefs.setInt(ApiConfig.sessionUserIdKey, me!.id);
          _pendingAutoRoute = true;
          await refresh();
          notifyListeners();
          return OpResult(true, 'تم استعادة جلستك');
        }
      } catch (_) {
        // الخادم غير متاح؟ جرّب الجلسة المحلية
        try {
          final savedId = prefs.getInt(ApiConfig.sessionUserIdKey);
          if (savedId != null) {
            final u = await repo.user(savedId);
            if (u.isActive) {
              me = u;
              serverOnline = false;
              _pendingAutoRoute = true;
              await refresh();
              notifyListeners();
              return OpResult(true, 'تم استعادة جلستك (الوضع المحلي)');
            }
          }
        } catch (_) {}
        return OpResult(false, 'تعذر استعادة الجلسة — تحقق من اتصالك أو سجّل الدخول بكلمة المرور');
      }
    }
    // بلا توكن مُتذكّر: جلسة محلية فقط (وضع بلا خادم)
    try {
      final savedId = prefs.getInt(ApiConfig.sessionUserIdKey);
      if (savedId != null) {
        final u = await repo.user(savedId);
        if (u.isActive) {
          me = u;
          serverOnline = false;
          _pendingAutoRoute = true;
          await refresh();
          notifyListeners();
          return OpResult(true, 'تم استعادة جلستك (الوضع المحلي)');
        }
      }
    } catch (_) {}
    return OpResult(false, 'لا توجد جلسة محفوظة — سجّل دخولك بكلمة المرور أولاً');
  }

  void setPortal(String p) {
    if (availablePortals.contains(p)) {
      activePortal = p;
      notifyListeners();
    }
  }

  void acknowledgeVpn() {
    vpnAcknowledged = true;
    notifyListeners();
  }

  /// إصلاح P0: تثبيت/تحديث متجر قادم من الخادم في قاعدة الجهاز المحلية
  /// بوابة التاجر تقرأ من SQLite — هذا الجسر الذي يجعل متاجر الخادم ظاهرة
  Future<int> _upsertRemoteStore({
    required String remoteId,
    required int ownerId,
    required String name,
    String category = '',
    String emoji = '🏪',
    String type = 'BRANCH',
    int? parentId,
    String status = 'ACTIVE',
    int isOpen = 1,
    String city = 'صنعاء',
    String currency = 'YER',
    double? lat,
    double? lng,
    int deliveryRadiusKm = 0,
    int minFreeDelivery = 0,
    bool supportsMerchantDelivery = true,
    bool supportsPlatformDelivery = true,
  }) async {
    return repo.upsertRemoteStore(remoteId, {
      'ownerId': ownerId,
      'name': name,
      'category': category,
      'emoji': emoji,
      'type': type,
      'parentId': parentId,
      'status': status,
      'isOpen': isOpen,
      'minFreeDelivery': minFreeDelivery,
      'city': city,
      'currency': currency,
      'lat': lat,
      'lng': lng,
      'deliveryRadiusKm': deliveryRadiusKm,
      'supportsMerchantDelivery': supportsMerchantDelivery ? 1 : 0,
      'supportsPlatformDelivery': supportsPlatformDelivery ? 1 : 0,
    });
  }

  /// يحفظ موقع الفرع على الخادم أولاً ثم يحدّث نسخة SQLite المحلية.
  Future<OpResult> updateRemoteStoreLocation({
    required Store store,
    required double lat,
    required double lng,
  }) async {
    final remoteId = store.remoteId;
    if (remoteId == null || remoteId.isEmpty) {
      return OpResult(false, 'هذا الفرع غير مرتبط بمعرّف متجر خادمي؛ لا يمكن نشر موقعه للتوصيل.');
    }
    if (!lat.isFinite || lat < -90 || lat > 90 || !lng.isFinite || lng < -180 || lng > 180) {
      return OpResult(false, 'إحداثيات الموقع غير صالحة.');
    }
    if (!serverOnline || me == null) return OpResult(false, 'اتصل بالخادم أولاً لحفظ موقع الفرع.');
    try {
      final response = await ApiClient.instance.post(
        Endpoints.merchantStoreUpdate,
        data: {'storeId': remoteId, 'lat': lat, 'lng': lng},
      );
      if (response['ok'] != true) {
        return OpResult(false, (response['message'] ?? response['error'] ?? 'تعذر حفظ الموقع على الخادم').toString());
      }
      await repo.updateStoreCoordinates(ownerId: me!.id, storeId: store.id, lat: lat, lng: lng);
      notifyListeners();
      return OpResult(true, 'تم حفظ موقع الفرع على الخادم والجهاز.');
    } on ApiException catch (e) {
      return OpResult(false, ServerErrors.message(e));
    } catch (_) {
      return OpResult(false, 'تعذر حفظ موقع الفرع؛ لم يتم تغيير النسخة المحلية.');
    }
  }

  /// يحفظ نطاق التوصيل وخياراته في Backend ثم يحدّث SQLite لتتطابق البوابتان.
  Future<OpResult> updateRemoteStoreDeliverySettings({
    required Store store,
    required int minFreeDelivery,
    required bool supportsMerchantDelivery,
    required bool supportsPlatformDelivery,
    required int deliveryRadiusKm,
  }) async {
    final remoteId = store.remoteId;
    if (remoteId == null || remoteId.isEmpty) {
      return OpResult(false, 'هذا الفرع غير مرتبط بمتجر خادمي؛ لم تُحفظ إعدادات التوصيل.');
    }
    if (deliveryRadiusKm < 3 || deliveryRadiusKm > 50) {
      return OpResult(false, 'نطاق التوصيل يجب أن يكون بين 3 و50 كم.');
    }
    if (!supportsMerchantDelivery && !supportsPlatformDelivery) {
      return OpResult(false, 'فعّل طريقة توصيل واحدة على الأقل.');
    }
    if (supportsMerchantDelivery && (store.lat == null || store.lng == null)) {
      return OpResult(false, 'حدد موقع GPS للفرع أولاً قبل تفعيل توصيل المتجر.');
    }
    if (!serverOnline || me == null) return OpResult(false, 'اتصل بالخادم أولاً لحفظ إعدادات التوصيل.');
    try {
      final freeDeliveryMinOrder = (minFreeDelivery / 100).toStringAsFixed(2);
      final response = await ApiClient.instance.post(
        Endpoints.merchantStoreUpdate,
        data: {
          'storeId': remoteId,
          'freeDeliveryEnabled': minFreeDelivery > 0,
          'freeDeliveryMinOrder': freeDeliveryMinOrder,
          'deliveryRadiusKm': deliveryRadiusKm.toString(),
          'supportsMerchantDelivery': supportsMerchantDelivery,
          'supportsPlatformDelivery': supportsPlatformDelivery,
        },
      );
      if (response['ok'] != true) {
        return OpResult(false, (response['message'] ?? response['error'] ?? 'تعذر حفظ إعدادات التوصيل').toString());
      }
      await repo.updateStoreDelivery(
        ownerId: me!.id,
        storeId: store.id,
        minFreeDelivery: minFreeDelivery,
        supportsMerchantDelivery: supportsMerchantDelivery,
        supportsPlatformDelivery: supportsPlatformDelivery,
        deliveryRadiusKm: deliveryRadiusKm,
      );
      notifyListeners();
      return OpResult(true, 'تم حفظ إعدادات التوصيل على الخادم والجهاز.');
    } on ApiException catch (e) {
      return OpResult(false, ServerErrors.message(e));
    } catch (_) {
      return OpResult(false, 'تعذر حفظ إعدادات التوصيل على الخادم.');
    }
  }

  /// إصلاح P0: تثبيت دور العمل محلياً (OWNER/CASHIER/DRIVER/SUPERVISOR)
  /// حتى تعمل بطاقة «أنت مسجل بنشاط تجاري» والتنقل بين البوابات
  Future<void> _upsertMerchantRole({
    required int storeId,
    required int userId,
    required String roleType,
  }) async {
    final d = await Db.instance();
    // v16.47.4: القيد الفريد في الجدول هو (storeId, userId) لا الدور — الفحص
    // القديم كان يشمل roleType فيشرِب إدراجاً ثانياً لصف قائم بدور مختلف
    // فينفجر خطأ 2067 في كل refresh. الموجود يُصحَّح دوره، والغائب يُدرج.
    final exists = await d.query(
      'merchant_roles',
      where: 'storeId = ? AND userId = ?',
      whereArgs: [storeId, userId],
      limit: 1,
    );
    if (exists.isEmpty) {
      await d.insert('merchant_roles', {
        'storeId': storeId,
        'userId': userId,
        'roleType': roleType,
        'canViewSales': 1,
        'canWalletTransfer': 0,
        'canWalletWithdraw': 0,
        'canSettlement': 0,
      });
    } else if (exists.first['roleType'] != roleType) {
      await d.update(
        'merchant_roles',
        {'roleType': roleType},
        where: 'storeId = ? AND userId = ?',
        whereArgs: [storeId, userId],
      );
    }
  }

  // ============================================================
  // v16.53.1 (موافقة العميل 02/01): رفع طلبات محرك الجهاز إلى الخادم.
  // المحرك المحلي ينفّذ المال، والخادم يعكس (مرآة) — الرفع idempotent بكود
  // الطلب وقيود المحفظة بمراجع فريدة لا تُطبَّق مرتين. ما فشل رفعه يبقى في
  // طابور على الجهاز ويُعاد عند عودة الاتصال — لا يضيع قيد مال.
  // ============================================================
  static const String _pendingUploadsKey = 'a2z_orders_pending_upload';

  Future<List<Map<String, dynamic>>> _pendingUploads() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = jsonDecode(prefs.getString(_pendingUploadsKey) ?? '[]');
      return list is List
          ? list.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList()
          : <Map<String, dynamic>>[];
    } catch (_) {
      return <Map<String, dynamic>>[];
    }
  }

  Future<void> _savePendingUploads(List<Map<String, dynamic>> items) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_pendingUploadsKey, jsonEncode(items));
    } catch (_) {}
  }

  /// يرفع طلبات محلية للخادم. [status]/[refund] لحالة الإلغاء واسترداده.
  /// يعيد true فقط حين يؤكد الخادم الاستلام.
  Future<bool> syncOrdersUp(List<Order> orders, {String? status, bool refund = false}) async {
    if (me == null || orders.isEmpty) return false;
    bool ok = false;
    try {
      final res = await ServerOrdersSync.upload(repo,
          orders: orders, customerPhone: me!.phone, status: status, refund: refund);
      ok = res != null && res['ok'] == true;
      if (ok) {
        // خريطة البعيد: إجراءات هذا الطلب (تأكيد/إلغاء/تسليم) تُنفَّذ على الخادم
        for (final e in ((res['orders'] as List?) ?? const [])) {
          if (e is! Map) continue;
          final code = (e['code'] ?? '').toString();
          final rid = (e['orderId'] ?? '').toString();
          if (code.isEmpty || rid.isEmpty) continue;
          final local = await repo.orderByCode(code);
          if (local != null) {
            await repo.linkRemoteOrder(local.id, rid, status: (status ?? local.status).toUpperCase());
          }
        }
      }
    } catch (e) {
      debugPrint('syncOrdersUp error: $e');
    }
    // الطابور: يُفرَّغ منه ما نجح ويُحفظ فيه ما تعذَّر حتى لا يضيع قيد مال
    final pending = (await _pendingUploads())
        .where((m) => !orders.any((o) => o.code == m['code']))
        .toList();
    if (!ok) {
      pending.addAll(orders.map((o) => {'code': o.code, 'status': status, 'refund': refund}));
    }
    await _savePendingUploads(pending);
    return ok;
  }

  Future<void> _flushPendingUploads() async {
    final pending = await _pendingUploads();
    if (pending.isEmpty) return;
    for (final m in List<Map<String, dynamic>>.from(pending)) {
      final local = await repo.orderByCode((m['code'] ?? '').toString());
      if (local == null) {
        pending.remove(m);
        continue;
      }
      final ok = await syncOrdersUp([local], status: m['status'] as String?, refund: m['refund'] == true);
      if (ok) pending.remove(m);
      if (!ok) break; // الخادم يرفض أو غير متاح — تُعاد المحاولة لاحقاً
    }
    await _savePendingUploads(pending);
  }

  /// v16.53.1: قائمة المتجر الجديدة تعيد المبالغ أعداداً صحيحة بالهللة،
  /// بينما يقرأ upsertServerOrder نصوصاً عشرية بوحدات الريال — تحويل موحّد.
  static Map<String, dynamic> _serverOrderHalalasToDecimal(Map<String, dynamic> o) {
    String major(dynamic v) {
      if (v is num) {
        final n = v.round();
        return '${n ~/ 100}.${(n % 100).abs().toString().padLeft(2, '0')}';
      }
      return v.toString();
    }
    final out = Map<String, dynamic>.from(o);
    for (final k in ['total', 'deliveryFee', 'subtotal']) {
      if (out[k] != null) out[k] = major(out[k]);
    }
    if (out['items'] is List) {
      out['items'] = [
        for (final it in (out['items'] as List))
          if (it is Map) {...it, 'price': major(it['price']), 'lineTotal': major(it['lineTotal'])}
      ];
    }
    return out;
  }

  // ============================================================
  // مزامنة طلبات الخادم إلى محرك الجهاز (P0)
  // بوابة التاجر/الكابتن/نقطة البيع تقرأ من SQLite المحلية؛ الطلبات التي
  // يُنشئها الخادم (بوابة الويب أو جهاز آخر) كانت تصل إشعاراتها فقط. الآن
  // تُسحب الطلبات نفسها وتُكتب محلياً بنفس اتفاقية جسر المتاجر/الهويات
  // (معرّف الخادم → صف SQLite مخصص) مع خريطة remote_orders لتنفيذ الإجراءات
  // (تأكيد/إلغاء/تسليم) على الخادم نفسه عند توفر الاتصال.
  // ============================================================
  Future<void> _syncServerOrdersFromApi() async {
    final syncUser = me;
    if (syncUser == null) return;
    if (!serverOnline) return;
    await _flushPendingUploads();
    int changed = 0;
    try {
      // 0) طلبات العميل من الخادم — مصدر موثوق لرمز PIN ورسوم التوصيل والحالة.
      try {
        final customerOrders = await ApiClient.instance.get(Endpoints.customerOrders);
        if (customerOrders['ok'] == true && customerOrders['orders'] is List) {
          for (final o in customerOrders['orders'] as List) {
            if (o is! Map) continue;
            final remoteId = (o['id'] ?? '').toString();
            if (remoteId.isEmpty) continue;
            final storeId = (o['storeId'] ?? '').toString();
            if (me?.id != syncUser.id) return;
            await repo.upsertServerOrder(
              remoteId: remoteId,
              remoteStoreId: storeId,
              merchantUserId: 0,
              customerId: syncUser.id,
              o: Map<String, dynamic>.from(o),
            );
            changed++;
          }
        }
      } catch (e) {
        debugPrint('customer orders sync error: $e');
      }

      // 1) طلبات متاجر التاجر (مالك/مشرف) — عبر معرفات المتاجر البعيدة الحية
      final hasMerchantAccess =
          apiMerchantRoles.any((r) => r['role'] == 'OWNER' || r['role'] == 'SUPERVISOR');
      if (hasMerchantAccess) {
        try {
          final res = await ApiClient.instance.get(Endpoints.merchantMyStores);
          if (res['ok'] == true && res['stores'] is List) {
            for (final s in (res['stores'] as List)) {
              if (s is! Map) continue;
              final remoteStoreId = s['id']?.toString() ?? '';
              if (remoteStoreId.isEmpty) continue;
              final or = await ApiClient.instance.get('${Endpoints.storeOrders}?storeId=$remoteStoreId');
              final list = or['orders'];
              if (or['ok'] == true && list is List) {
                for (final o in list) {
                  if (o is! Map) continue;
                  final remoteOrderId = (o['id'] ?? '').toString();
                  if (remoteOrderId.isEmpty) continue;
                  if (me?.id != syncUser.id) return;
                  await repo.upsertServerOrder(
                    remoteId: remoteOrderId,
                    remoteStoreId: remoteStoreId,
                    merchantUserId: syncUser.id,
                    o: Map<String, dynamic>.from(o),
                  );
                  changed++;
                }
              }
              // v16.53.1: طلبات أجهزة العملاء المرفوعة (مرآة) — قائمة المتجر الجديدة
              try {
                final nr = await ApiClient.instance.get('${Endpoints.marketOrders}?storeId=$remoteStoreId');
                final nList = nr['orders'];
                if (nr['ok'] == true && nList is List) {
                  for (final o in nList) {
                    if (o is! Map) continue;
                    final rid = (o['id'] ?? '').toString();
                    if (rid.isEmpty) continue;
                    if (me?.id != syncUser.id) return;
                    await repo.upsertServerOrder(
                      remoteId: rid,
                      remoteStoreId: remoteStoreId,
                      merchantUserId: syncUser.id,
                      o: _serverOrderHalalasToDecimal(Map<String, dynamic>.from(o)),
                    );
                    changed++;
                  }
                }
              } catch (e) {
                debugPrint('market orders (mirror) sync error: $e');
              }
            }
          }
        } catch (e) {
          debugPrint('merchant orders sync error: $e');
        }
      }

      // 2) طابور الكابتن: مهامي + المتاحة على فروع المسجَّل بها
      final hasDriverAccess = apiMerchantRoles.any((r) => r['role'] == 'DRIVER');
      if (hasDriverAccess) {
        try {
          final q = await ApiClient.instance.get(Endpoints.driverQueue);
          if (q['ok'] == true) {
            final visibleRemoteIds = <String>{};
            for (final o in ((q['myOrders'] as List?) ?? const [])) {
              if (o is! Map) continue;
              final rid = (o['id'] ?? '').toString();
              if (rid.isEmpty) continue;
              if (me?.id != syncUser.id) return;
              await repo.upsertServerOrder(
                remoteId: rid,
                remoteStoreId: (o['storeId'] ?? '').toString(),
                merchantUserId: 0,
                riderId: syncUser.id,
                o: Map<String, dynamic>.from(o),
              );
              visibleRemoteIds.add(rid);
              changed++;
            }
            for (final o in ((q['available'] as List?) ?? const [])) {
              if (o is! Map) continue;
              final rid = (o['id'] ?? '').toString();
              if (rid.isEmpty) continue;
              if (me?.id != syncUser.id) return;
              await repo.upsertServerOrder(
                remoteId: rid,
                remoteStoreId: (o['storeId'] ?? '').toString(),
                merchantUserId: 0,
                availableForDriver: true,
                o: Map<String, dynamic>.from(o),
              );
              visibleRemoteIds.add(rid);
              changed++;
            }
            if (me?.id != syncUser.id) return;
            await repo.replaceRemoteDriverQueue(syncUser.id, visibleRemoteIds);
            changed++; // An empty successful queue also changes visibility.
          }
        } catch (e) {
          debugPrint('driver queue sync error: $e');
        }
      }

      // 3) v16.53.1: طلبات العميل نفسه (orders-my) — تحديث حالات طلبات هذا الجهاز
      //    من الخادم (قبول التاجر من جهاز آخر)، وإظهار طلبات أجهزته الأخرى،
      //    ومعالجة رفض/إلغاء الطرف الآخر: جهاز صاحب المال يسترد محلياً ثم يرفع قيد الاسترداد.
      try {
        final res = await ApiClient.instance.get(Endpoints.myOrders);
        final list = res['orders'];
        if (res['ok'] == true && list is List) {
          for (final o in list) {
            if (o is! Map) continue;
            final rid = (o['id'] ?? '').toString();
            if (rid.isEmpty) continue;
            if (me?.id != syncUser.id) return;
            final code = (o['code'] ?? o['orderNumber'] ?? '').toString();
            final serverStatus = (o['status'] ?? '').toString().toUpperCase();
            if (code.isNotEmpty && serverStatus == 'CANCELLED') {
              final local = await repo.orderByCode(code);
              if (local != null &&
                  local.customerId == syncUser.id &&
                  (local.status == OrderStatus.pending || local.status == OrderStatus.confirmed)) {
                final r = await orders.cancelByCustomer(userId: syncUser.id, orderId: local.id);
                if (r.ok) {
                  if (local.paymentMethod == 'WALLET') {
                    final fresh = await repo.order(local.id);
                    await syncOrdersUp([fresh], status: 'CANCELLED', refund: true);
                  }
                  changed++;
                }
              }
            }
            final sid = (o['storeId'] ?? ((o['store'] is Map) ? (o['store'] as Map)['id'] : '') ?? '').toString();
            if (sid.isNotEmpty) {
              await repo.upsertServerOrder(
                remoteId: rid,
                remoteStoreId: sid,
                merchantUserId: 0,
                customerId: syncUser.id, // رد مالك الطلب الموثَّق — يقبل رمز التسليم منه فقط
                o: Map<String, dynamic>.from(o),
              );
            }
            changed++;
          }
        }
      } catch (e) {
        debugPrint('orders-my sync error: $e');
      }

      if (changed > 0) notifyListeners();
    } catch (e) {
      debugPrint('_syncServerOrdersFromApi error: $e');
    }
  }

  /// تنفيذ إجراء طلب (تأكيد/إلغاء/تسليم/قبول/مرحلة/بلاغ) على الخادم إن كان
  /// الطلب منسوخاً منه — يرجع null إذا كان الطلب محلياً أصيلاً (ليس من
  /// الخادم) ليمرر الاستدعاء للمحرك المحلي، أو عند تعذر الوصول للخادم
  Future<OpResult?> serverOrderAction(int localOrderId, String action, {Map<String, dynamic> extra = const {}}) async {
    String? remoteId;
    try {
      remoteId = await repo.remoteOrderId(localOrderId);
    } catch (_) {
      return OpResult(false, 'تعذر قراءة ربط الطلب بالخادم. أعد المحاولة؛ لم يتم تنفيذ أي تغيير محلي.');
    }
    if (remoteId == null) return null;
    if (me == null) return OpResult(false, 'يجب تسجيل الدخول للخادم لتنفيذ هذا الإجراء.');
    final String endpoint;
    final Map<String, dynamic> payload = {...extra, 'orderId': remoteId};
    // التسليم وبلاغ التعثر عمليتان نقديتان مقيدتان — يلزمهما مفتاح idempotency
    // كي لا يتكرر القيد عند إعادة المحاولة بعد انقطاع الشبكة
    String? idempotencyKey;
    switch (action) {
      case 'confirm':
        endpoint = Endpoints.confirmOrder;
        break;
      case 'cancel':
        endpoint = Endpoints.cancelOrder;
        break;
      case 'deliver':
        endpoint = Endpoints.deliverOrder;
        idempotencyKey = ApiClient.generateIdempotencyKey();
        break;
      case 'driver-accept':
        endpoint = Endpoints.driverAccept;
        break;
      case 'driver-stage':
        endpoint = Endpoints.driverStage;
        break;
      case 'driver-issue':
        endpoint = Endpoints.driverIssue;
        idempotencyKey = ApiClient.generateIdempotencyKey();
        break;
      case 'driver-location':
        endpoint = Endpoints.driverLocation;
        break;
      default:
        return null;
    }
    try {
      final res = await ApiClient.instance.post(endpoint, data: payload, idempotencyKey: idempotencyKey);
      if (res['ok'] == true) {
        final statusByAction = {'confirm': 'CONFIRMED', 'cancel': 'CANCELLED', 'deliver': 'DELIVERED', 'driver-accept': 'IN_DELIVERY'};
        final st = statusByAction[action];
        if (st != null) {
          await repo.setServerOrderStatus(remoteId, st);
          if (st == 'IN_DELIVERY' || st == 'DELIVERED' || st == 'CANCELLED') {
            await _syncServerOrdersFromApi();
          } else if (st == 'CONFIRMED') {
            unawaited(_syncServerOrdersFromApi());
          }
          if (st == 'IN_DELIVERY') {
            // القبول يبدأ الرحلة من المتجر — مطابق deliveryStage الخادم
            await repo.setServerOrderStage(remoteId, 'HEADING_TO_STORE');
          }
        }
        if (action == 'driver-stage') {
          // المرحلة ملك الخادم (تنتقل بين الأجهزة) — ننسخها حرفياً محلياً
          await repo.setServerOrderStage(remoteId, (payload['stage'] ?? '').toString().toUpperCase());
        }
        if (action == 'driver-issue') {
          await repo.setServerOrderStage(remoteId, 'ISSUE_REPORTED');
        }
        if (action == 'deliver') {
          lastServerDeliveryReceipt = (res['feeEntryNumber'] != null || res['payoutEntryNumber'] != null)
              ? Map<String, dynamic>.from(res)
              : null;
        }
        notifyListeners();
        var msg = 'نُفّذ الإجراء على الخادم بنجاح ✅';
        if (action == 'deliver') {
          final fee = res['feeEntryNumber'];
          final payout = res['payoutEntryNumber'];
          if (fee != null) {
            msg = payout != null
                ? 'تم التسليم ✅ — قيد الأجرة #$fee وقيد الصرف #$payout'
                : 'تم التسليم ✅ — قيد الأجرة #$fee';
          }
        }
        return OpResult(true, msg);
      }
      final msg = (res['message'] ?? res['error'] ?? 'تعذر تنفيذ الإجراء على الخادم').toString();
      return OpResult(false, msg);
    } on ApiException catch (e) {
      return OpResult(false, ServerErrors.message(e));
    } catch (_) {
      // الطلب البعيد لا يُنفّذ محلياً عند انقطاع الشبكة؛ هذا يمنع تجاوز تحقق الخادم.
      return OpResult(false, 'تعذر الاتصال بالخادم. أعد المحاولة عند استعادة الاتصال؛ لم يتم تغيير الطلب.');
    }
  }

  Future<Map<String, dynamic>?> fetchServerDriverProfile() async {
    if (!serverOnline) return null;
    try {
      final response = await ApiClient.instance.get(Endpoints.driverProfile);
      if (response['ok'] == true) return Map<String, dynamic>.from(response);
      return null;
    } catch (e) {
      debugPrint('driver profile API error: $e');
      return null;
    }
  }

  Future<OpResult> saveServerDriverProfile({
    required bool available,
    required String vehicleType,
    required String plate,
    required String rangeLabel,
  }) async {
    try {
      final response = await ApiClient.instance.post(Endpoints.driverProfile, data: {
        'available': available,
        'vehicleType': vehicleType,
        'plate': plate,
        'rangeLabel': rangeLabel,
      });
      if (response['ok'] == true) return OpResult(true, 'تمت مزامنة حالة الكابتن مع الخادم');
      return OpResult(false, (response['message'] ?? response['error'] ?? 'تعذر حفظ ملف الكابتن').toString());
    } on ApiException catch (e) {
      return OpResult(false, ServerErrors.message(e));
    } catch (_) {
      return OpResult(false, 'تعذر الاتصال بالخادم؛ حُفظت الإعدادات على الجهاز فقط');
    }
  }

  /// إرسال موقع GPS حديث للكابتن إلى الخادم لطلب معيّن. لا ينفذ محلياً أبداً.
  Future<OpResult?> updateServerDriverLocation({
    required int localOrderId,
    required double latitude,
    required double longitude,
    required double accuracyMeters,
  }) async {
    String? remoteId;
    try {
      remoteId = await repo.remoteOrderId(localOrderId);
    } catch (_) {
      return OpResult(false, 'تعذر قراءة ربط الطلب بالخادم.');
    }
    if (remoteId == null) return null; // مهمة محلية؛ لا نخلطها بتتبع خادمي.
    if (!serverOnline || me == null) return OpResult(false, 'الخادم غير متاح؛ لم يُرسل موقعك.');
    try {
      final response = await ApiClient.instance.post(Endpoints.driverLocation, data: {
        'orderId': remoteId,
        'lat': latitude,
        'lng': longitude,
        'accuracy': accuracyMeters,
      });
      if (response['ok'] == true) return OpResult(true, 'تم تحديث موقع الرحلة');
      return OpResult(false, (response['message'] ?? response['error'] ?? 'تعذر تحديث الموقع').toString());
    } on ApiException catch (e) {
      return OpResult(false, ServerErrors.message(e));
    } catch (_) {
      return OpResult(false, 'تعذر الاتصال بالخادم؛ لم يُرسل موقعك.');
    }
  }

  Future<OpResult?> serverOrderIssueAction(int localOrderId, String reason) async {
    String? remoteId;
    try {
      remoteId = await repo.remoteOrderId(localOrderId);
    } catch (_) {
      return OpResult(false, 'تعذر قراءة ربط الطلب؛ لم يُرسل البلاغ.');
    }
    if (remoteId == null) return null;
    if (me == null || !serverOnline) {
      return OpResult(false, 'اتصل بالخادم أولاً لإرسال بلاغ تعثر الطلب.');
    }
    try {
      final res = await ApiClient.instance.post(Endpoints.driverIssue, data: {
        'orderId': remoteId, 'reason': reason,
      });
      if (res['ok'] == true) {
        await repo.setServerOrderStage(remoteId, 'ISSUE_REPORTED');
        notifyListeners();
        return OpResult(true, 'أُرسل البلاغ وسُجل على الخادم.');
      }
      return OpResult(false, (res['error'] ?? 'تعذر إرسال البلاغ').toString());
    } on ApiException catch (e) {
      return OpResult(false, ServerErrors.message(e));
    } catch (_) {
      return OpResult(false, 'تعذر تأكيد إرسال البلاغ. أعد المحاولة عند استعادة الاتصال.');
    }
  }

  Future<OpResult?> serverOrderStageAction(int localOrderId, String stage) async {
    String? remoteId;
    try {
      remoteId = await repo.remoteOrderId(localOrderId);
    } catch (_) {
      return OpResult(false, 'تعذر قراءة ربط الطلب بالخادم. لم يتم تغيير مرحلة الرحلة.');
    }
    if (remoteId == null) return null;
    if (me == null) return OpResult(false, 'يجب تسجيل الدخول للخادم لتحديث مرحلة الرحلة.');
    try {
      final res = await ApiClient.instance.post(Endpoints.driverStage, data: {'orderId': remoteId, 'stage': stage});
      if (res['ok'] == true) {
        await repo.setServerOrderStage(remoteId, stage);
        notifyListeners();
        return OpResult(true, 'تم تحديث مرحلة الرحلة على الخادم');
      }
      return OpResult(false, (res['message'] ?? res['error'] ?? 'تعذر تحديث مرحلة الرحلة').toString());
    } on ApiException catch (e) {
      return OpResult(false, ServerErrors.message(e));
    } catch (_) {
      return OpResult(false, 'تعذر الاتصال بالخادم. لم يتم تغيير مرحلة الرحلة.');
    }
  }

  /// v16.46.1: نسخة عامة تستدعيها بوابة الكابتن عند فتحها — تحديث ملف
  /// التوفر فور الدخول دون انتظار تحديث الجلسة الكامل
  Future<void> syncDriverProfile() => _syncDriverProfileFromApi();

  /// v16.46.1: سحب ملف الكابتن من الخادم (التوفر/المركبة/النطاق) — يُستدعى
  /// مع كل تحديث للجلسة إن كان للمستخدم دور DRIVER خادمي. فشل الجلب صامت
  /// (المحلي يبقى المرجع الاحتياطي) وليس خطيراً على بقية التطبيق
  Future<void> _syncDriverProfileFromApi() async {
    final isDriver = apiMerchantRoles.any((r) => r['role'] == 'DRIVER');
    if (!isDriver) {
      apiDriverProfile = null;
      return;
    }
    try {
      final res = await ApiClient.instance.get(Endpoints.driverProfile);
      if (res['ok'] == true && res['available'] != null) {
        apiDriverProfile = Map<String, dynamic>.from(res);
        // مطابقة محلية دائمة: إن كان الخادم يراه متاحاً فالمحلي متاح أيضاً —
        // الطابور الخادمي لا يعرض شيئاً لغير المتاح أصلاً
        final localKey = 'rider_online_${me!.id}';
        try {
          final cur = await repo.setting(localKey);
          if ((res['available'] as bool) && cur == null) {
            await repo.saveSetting(localKey, '1');
          } else if (!(res['available'] as bool) && (cur ?? '1') == '1') {
            await repo.saveSetting(localKey, '0');
          }
        } catch (_) {}
      } else {
        apiDriverProfile = null;
      }
    } catch (_) {
      // الخادم غير متاح الآن — يبقى آخر ملف معروف
    }
  }

  /// v16.46.1: حفظ حالة توفر الكابتن ومركبته — على الخادم أولاً (مصدر واحد
  /// لكل الأجهزة والطابور) ثم محلياً؛ null = الخادم غير متاح فالمحلي فقط
  Future<OpResult> setDriverProfile({
    required bool available,
    String? vehicleType,
    String? plate,
    String? rangeLabel,
  }) async {
    // حفظ محلي دائم (وضع بلا خادم)
    final id = me?.id;
    if (id != null) {
      try {
        await repo.saveSetting('rider_online_$id', available ? '1' : '0');
        if (vehicleType != null) await repo.saveSetting('rider_vehicle_$id', vehicleType);
        if (plate != null) await repo.saveSetting('rider_plate_$id', plate);
        if (rangeLabel != null) await repo.saveSetting('rider_range_$id', rangeLabel);
      } catch (_) {}
    }
    // مسار الخادم — إن توفرت جلسة خادمية ودور DRIVER
    final isDriver = apiMerchantRoles.any((r) => r['role'] == 'DRIVER');
    if (!isDriver || !serverOnline) {
      if (apiDriverProfile != null) {
        apiDriverProfile = {...apiDriverProfile!, 'available': available};
      }
      notifyListeners();
      return OpResult(true, available ? 'أنت متاح الآن' : 'تم إيقاف الاستقبال');
    }
    try {
      final body = <String, dynamic>{'available': available};
      final prev = apiDriverProfile;
      body['vehicleType'] = vehicleType ?? prev?['vehicleType'];
      body['plate'] = plate ?? prev?['plate'];
      body['rangeLabel'] = rangeLabel ?? prev?['rangeLabel'];
      final res = await ApiClient.instance.post(Endpoints.driverProfile, data: body);
      if (res['ok'] == true) {
        apiDriverProfile = {...?prev, 'available': res['available'] ?? available};
        notifyListeners();
        return OpResult(true, available ? 'أنت متاح الآن — ظهرت لك مهام فروعك' : 'تم إيقاف استقبال المهام');
      }
      return OpResult(false, (res['message'] ?? 'تعذر حفظ حالة التوفر على الخادم').toString());
    } on ApiException catch (e) {
      return OpResult(false, ServerErrors.message(e));
    } catch (_) {
      return OpResult(true, available ? 'أنت متاح الآن (محلياً — الخادم غير متاح)' : 'تم الإيقاف محلياً');
    }
  }

  /// v16.46.1: سجل توصيلات الكابتن من الخادم (/orders/driver-history) مع
  /// أرقام قيود الأجرة الحقيقية — null يعني: لا خادم/لا دور، استخدم المحلي
  Future<List<Map<String, dynamic>>?> serverDriverHistory() async {
    final isDriver = apiMerchantRoles.any((r) => r['role'] == 'DRIVER');
    if (!isDriver || !serverOnline) return null;
    try {
      final res = await ApiClient.instance.get(Endpoints.driverHistory);
      if (res['ok'] == true && res['orders'] is List) {
        return (res['orders'] as List).whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList();
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// إصلاح P0: مزامنة متاجر التاجر من الخادم (/merchant/my-stores) إلى
  /// قاعدة الجهاز المحلية — بوابة التاجر تقرأ من SQLite المحلية، وبدون
  /// هذه المزامنة يرى التاجر المعتمد عبر الخادم شاشة «لا يوجد متجر» رغم
  /// أن متجره مسجل وموثق على الخادم
  Future<void> _syncMerchantStoresFromApi() async {
    if (me == null) return;
    final hasMerchantAccess = apiMerchantRoles
        .any((r) => r['role'] == 'OWNER' || r['role'] == 'SUPERVISOR');
    if (!hasMerchantAccess) return;
    try {
      final res = await ApiClient.instance.get(Endpoints.merchantMyStores);
      if (res['ok'] == true && res['stores'] is List) {
        for (final s in (res['stores'] as List)) {
          if (s is! Map) continue;
          final rawId = s['id']?.toString() ?? '';
          if (rawId.isEmpty) continue;
          // يحتفظ remoteId بمعرف UUID الأصلي؛ لا نستخدم hashCode غير المستقر عبر إعادة التشغيل.
          final localId = await _upsertRemoteStore(
            remoteId: rawId,
            ownerId: me!.id,
            name: (s['name'] ?? 'متجر').toString(),
            category: (s['activityType'] ?? '').toString(),
            status: (s['isActive'] == true || s['isActive'] == null) ? 'ACTIVE' : 'SUSPENDED',
            isOpen: s['isActive'] == false ? 0 : 1,
            city: (s['city'] ?? 'صنعاء').toString(),
            currency: (s['currency'] ?? 'YER').toString(),
            lat: double.tryParse((s['lat'] ?? '').toString()),
            lng: double.tryParse((s['lng'] ?? '').toString()),
            deliveryRadiusKm: (double.tryParse((s['deliveryRadiusKm'] ?? '').toString()) ?? 0).round(),
            minFreeDelivery: ((double.tryParse((s['freeDeliveryMinOrder'] ?? '').toString()) ?? 0) * 100).round(),
            supportsMerchantDelivery: s['supportsMerchantDelivery'] != false,
            supportsPlatformDelivery: s['supportsPlatformDelivery'] != false,
          );
          await _upsertMerchantRole(storeId: localId, userId: me!.id, roleType: 'OWNER');
        }
        debugPrint('Merchant stores synced: ${(res['stores'] as List).length}');
      }
    } catch (e) {
      debugPrint('Merchant stores sync error: $e');
    }
  }

  // ============================================================
  // جسر الهوية: الخادم ↔ محرك الجهاز
  // مستخدم الخادم معرّفه cuid (نحوله إلى hash) ولا يملك صفاً في SQLite، فكان محرك
  // الجهاز (السوق/الدفع/الطلبات/المحفظة) يردّ «المستخدم غير موجود» ويُنشئ جيوباً
  // فارغة رغم وجود رصيد حقيقي على الخادم — وهذا بالضبط ما رآه المستخدم في ورقة
  // الدفع (0 في كل جيب + «المستخدم غير موجود») بينما الرئيسية تعرض رصيد الخادم.
  // الحل: نتبنى المستخدم المحلي بالهاتف إن وُجد (استمرارية البيانات المحلية)،
  // وإلا نُنشئ له ظلاً محلياً بنفس البيانات؛ ثم نُنشئ جيوبه المحلية من أرصدة
  // الخادم مرة واحدة (أو عند طلب صريح للمزامنة) حتى يعمل المحرك برصيد حقيقي.
  // ============================================================

  User _withId(User u, int id) => User(
        id: id,
        username: u.username,
        phone: u.phone,
        name: u.name,
        role: u.role,
        status: u.status,
        kyc: u.kyc,
        country: u.country,
        avatar: u.avatar,
        createdAt: u.createdAt,
        kycDocumentRef: u.kycDocumentRef,
        kycReviewedAt: u.kycReviewedAt,
        kycRejectionReason: u.kycRejectionReason,
        kycSubmittedAt: u.kycSubmittedAt,
        isFamilyRestricted: u.isFamilyRestricted,
        familyHeadId: u.familyHeadId,
        displayName: u.displayName,
        provisional: u.provisional,
      );

  /// إسقاط مستخدم الخادم على محرك الجهاز وإرجاعه بمعرّف محلي صالح
  Future<User> _bridgeToLocal(User u) async {
    try {
      final d = await Db.instance();
      final byPhone = u.phone.isEmpty
          ? <Map<String, Object?>>[]
          : await d.query('users', where: 'phone = ?', whereArgs: [u.phone], limit: 1);
      int localId;
      if (byPhone.isNotEmpty) {
        localId = byPhone.first['id'] as int;
        // الخادم مصدر الحقيقة للاسم/الدور/التوثيق/الحالة
        await d.update(
          'users',
          {
            'name': u.name,
            'role': u.role,
            'kyc': u.kyc,
            'status': u.status,
            'country': u.country,
            if (u.kycDocumentRef != null) 'kycDocumentRef': u.kycDocumentRef,
          },
          where: 'id = ?',
          whereArgs: [localId],
        );
      } else {
        localId = u.id;
        // كلمة مرور غير قابلة للاستخدام محلياً: الدخول المحلي يقارن بـ hashSHA،
        // والسلسلة الفارغة لا تساوي أي hash — لا يمكن الدخول بهذا الظل دون الخادم
        await d.insert('users', {
          'id': localId,
          'username': 'u_${u.phone}_$localId',
          'phone': u.phone,
          'password': '',
          'name': u.name,
          'role': u.role,
          'status': u.status,
          'kyc': u.kyc,
          'country': u.country,
          'avatar': u.avatar,
          'createdAt': u.createdAt,
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
      }
      return localId == u.id ? u : _withId(u, localId);
    } catch (e) {
      debugPrint('_bridgeToLocal: $e');
      return u;
    }
  }

  /// إنشاء الجيوب المحلية من أرصدة الخادم — فقط للجيوب غير الموجودة محلياً
  /// (لا نكتّب على حركة مالية محلية بخدمة سحابية لم ترَ العملية)
  Future<void> _seedLocalPocketsFromServer(List<Pocket> serverPockets) async {
    if (me == null || serverPockets.isEmpty) return;
    try {
      final d = await Db.instance();
      final local = await d.query('pockets', where: 'userId = ?', whereArgs: [me!.id]);
      final have = local.map((r) => r['number'] as int).toSet();
      final haveCur = local.map((r) => r['currency'] as String?).whereType<String>().toSet();
      for (final sp in serverPockets) {
        final cur = sp.currency;
        if (cur == null || cur.isEmpty || cur == 'POCKET_4') continue;
        if (haveCur.contains(cur)) continue;
        int num = 1;
        while (have.contains(num)) {
          num++;
        }
        await d.insert('pockets', {'userId': me!.id, 'number': num, 'currency': cur, 'balance': sp.balance},
            conflictAlgorithm: ConflictAlgorithm.ignore);
        have.add(num);
        haveCur.add(cur);
      }
    } catch (e) {
      debugPrint('_seedLocalPocketsFromServer: $e');
    }
  }

  /// جيوب الخادم الخام (id/currency/cashBalance/reservedBalance) — لعمليات الخادم التي تتطلب معرّف جيب الخادم
  /// مثل طلب الاسترداد عبر المنصة (حجز + موافقة بشرية)
  Future<List<Map<String, dynamic>>> fetchServerPockets() async {
    try {
      final res = await ApiClient.instance.get(Endpoints.walletPockets);
      const keys = ['pockets', 'items', 'list', 'data', 'results'];
      // يتحمل {wallet:{pockets:[…]}} أو {pockets:[…]} أو قائمة مباشرة
      var raw = ServerResponse.list(res['wallet'], keys: keys, fromJson: ServerResponse.mapItem);
      if (raw.isEmpty) {
        raw = ServerResponse.list(res, keys: keys, fromJson: ServerResponse.mapItem);
      }
      return raw
          .where((p) => ServerResponse.str(p['currency'] ?? p['cur'] ?? p['code']).isNotEmpty)
          .toList();
    } catch (err) {
      // فشل الجلب (انقطاع/خادم قديم/شكل غريب) → قائمة فارغة بلا استثناء يكسر الورقة
      _recordFetchFailure('fetchServerPockets', err);
      return const <Map<String, dynamic>>[];
    }
  }

  /// مزامنة صريحة (بطلب من المستخدم): انسخ أرصدة الخادم إلى جيوب الجهاز
  Future<OpResult> syncPocketsFromServer() async {
    if (me == null) return OpResult(false, 'يرجى تسجيل الدخول أولاً');
    try {
      final res = await ApiClient.instance.get(Endpoints.walletPockets);
      if (res['ok'] != true || res['wallet']?['pockets'] == null) {
        return OpResult(false, 'لم تصل أرصدة من الخادم');
      }
      final list = <Pocket>[];
      for (final p in (res['wallet']['pockets'] as List)) {
        list.add(_parsePocket(p as Map<String, dynamic>));
      }
      final d = await Db.instance();
      final local = await d.query('pockets', where: 'userId = ?', whereArgs: [me!.id]);
      for (final sp in list) {
        if (sp.currency == null || sp.currency == 'POCKET_4') continue;
        final row = local.where((r) => r['currency'] == sp.currency).toList();
        if (row.isEmpty) {
          await _seedLocalPocketsFromServer(list);
        } else {
          await d.update('pockets', {'balance': sp.balance}, where: 'id = ?', whereArgs: [row.first['id']]);
        }
      }
      userPockets = await repo.pockets(me!.id);
      notifyListeners();
      return OpResult(true, 'تم تحديث الأرصدة من الخادم');
    } on ApiException catch (e) {
      return OpResult(false, ServerErrors.message(e));
    } catch (_) {
      return OpResult(false, 'تعذر تحديث الأرصدة');
    }
  }

  /// v16.4.7: مزامنة أرصدة الجيوب الموجودة أصلاً من الخادم إلى قاعدة الجهاز —
  /// القيد الوحيد سابقاً (_seedLocalPocketsFromServer) ينشئ الجيوب الناقصة فقط
  /// ويتخطى الموجودة (haveCur.contains)، فبقيت أرصدة الجهاز جامدة مهما تغير
  /// رصيد الخادم. الخادم هو مصدر الحقيقة للأرصدة عندما يكون متاحاً — كل عمليات
  /// المال تُنفذ عبر API (checkout/تحويل/اعتماد وكيل) وتعاد هنا بعد نجاحها.
  Future<void> _syncLocalPocketBalancesFromServer(List<Pocket> serverPockets) async {
    if (me == null || serverPockets.isEmpty) return;
    try {
      final d = await Db.instance();
      final local = await d.query('pockets', where: 'userId = ?', whereArgs: [me!.id]);
      if (local.isEmpty) return;
      bool changed = false;
      for (final sp in serverPockets) {
        final cur = sp.currency;
        if (cur == null || cur.isEmpty || cur == 'POCKET_4') continue;
        final row = local.where((r) => r['currency'] == cur).toList();
        if (row.isEmpty) continue;
        final localBal = (row.first['balance'] as num?)?.toInt() ?? 0;
        if (localBal != sp.balance) {
          await d.update('pockets', {'balance': sp.balance},
              where: 'id = ?', whereArgs: [row.first['id']]);
          changed = true;
        }
      }
      if (changed) {
        userPockets = await repo.pockets(me!.id);
      }
    } catch (e) {
      debugPrint('_syncLocalPocketBalancesFromServer: $e');
    }
  }

  /// جلب الجيوب الحية من GET /api/wallet/pockets
  Future<List<Pocket>> fetchPockets() async {
    try {
      final res = await ApiClient.instance.get(Endpoints.walletPockets);
      if (res['ok'] == true && res['wallet']?['pockets'] != null) {
        userWallet = res['wallet'] as Map<String, dynamic>;
        final rawPockets = res['wallet']['pockets'] as List;
        final list = <Pocket>[];
        for (final p in rawPockets) {
          final pm = p as Map<String, dynamic>;
          list.add(_parsePocket(pm));
        }
        // الرصيد المعروض = رصيد محرك الجهاز (هو الذي ينفّذ الدفع فعلاً)؛ أرصدة
        // الخادم تُستخدم لإنشاء الجيوب الناقصة فقط — وإلا ظهرت الرئيسية برصيد
        // سحابي لا يطابق ما تخصمه ورقة الدفع من الجهاز.
        await _seedLocalPocketsFromServer(list);
        // v16.4.7 إصلاح جوهري (REQ العميل): مزامنة أرصدة الجيوب الموجودة من
        // الخادم تلقائياً — كان الرصيد يبقى قديماً بعد أي عملية ينفذها الطرف
        // الآخر (اعتماد الوكيل لطلب التغذية، إتمام طلب، تحويل…) ولا يتغير
        // إلا عند الضغط اليدوي على «تحديث الأرصدة من الخادم». الآن كل جلب
        // يطابق أرصدة الجهاز مع الخادم (الخادم هو مصدر الحقيقة عندما يكون متاحاً).
        await _syncLocalPocketBalancesFromServer(list);
        if (me != null) {
          try {
            userPockets = await repo.pockets(me!.id);
            return userPockets;
          } catch (_) {}
        }
        userPockets = list;
        return list;
      }
    } catch (e) {
      debugPrint('ApiClient fetchPockets error: $e');
      if (me != null) {
        try {
          userPockets = await repo.pockets(me!.id);
          return userPockets;
        } catch (_) {}
      }
    }
    return userPockets;
  }

  /// تبديل عملة الجيب عبر POST /api/wallet/switch-currency
  Future<OpResult> switchPocketCurrency({
    required String pocketId,
    required String targetCurrency,
  }) async {
    try {
      final res = await ApiClient.instance.post(
        Endpoints.switchCurrency,
        data: {
          'pocketId': pocketId,
          'currency': targetCurrency,
        },
      );
      if (res['ok'] == true) {
        await refresh();
        return OpResult(true, 'تم تبديل العملة إلى ${res['name'] ?? targetCurrency} بنجاح', data: res);
      }
      return OpResult(false, res['error']?.toString() ?? 'فشل تبديل العملة');
    } on ApiException catch (e) {
      return OpResult(false, ServerErrors.message(e));
    } catch (e) {
      return OpResult(false, ServerErrors.message(e));
    }
  }

  /// Prepare the read-only catalog bridge. Not called automatically until
  /// server checkout and merchant product edits both use remote identity.
  Future<OpResult> refreshRemoteCatalogForStore(Store store) async {
    final remoteId = store.remoteId;
    if (remoteId == null || remoteId.isEmpty || !serverOnline || me == null) {
      return OpResult(false, 'يلزم متجر خادمي واتصال بالخادم لمزامنة الكتالوج.');
    }
    try {
      final res = await ApiClient.instance.get('${Endpoints.products}?storeId=${Uri.encodeQueryComponent(remoteId)}');
      if (res['ok'] != true || res['products'] is! List) {
        return OpResult(false, 'تعذر قراءة كتالوج المتجر.');
      }
      final products = (res['products'] as List).map((p) => Map<String, dynamic>.from(p as Map)).toList();
      final count = await repo.cacheRemoteCatalog(remoteStoreId: remoteId, products: products);
      return OpResult(true, 'تمت مزامنة $count منتج من الخادم.', data: {'count': count});
    } on ApiException catch (e) {
      return OpResult(false, ServerErrors.message(e));
    } catch (_) {
      return OpResult(false, 'تعذر مزامنة الكتالوج؛ احتُفظ بالنسخة السابقة.');
    }
  }

  /// إتمام الطلب عبر POST /api/market/checkout (معاينة أو تنفيذ)
  Future<OpResult> checkoutOrder({
    required bool confirm,
    required String paymentMethod,
    String? pocketId,
    String? address,
    double? deliveryLat,
    double? deliveryLng,
    String? payerName,
    String? quoteToken,
    String? idempotencyKey,
    String? deliveryMode,
    String? deliveryOfficeId,
    String? couponCode,
  }) async {
    if (confirm && (quoteToken == null || idempotencyKey == null)) {
      return OpResult(false, 'راجع الطلب والسعر أولاً');
    }
    try {
      final res = await ApiClient.instance.post(
        Endpoints.checkout,
        idempotencyKey: idempotencyKey,
        data: {
          'confirm': confirm,
          'paymentMethod': paymentMethod,
          if (quoteToken != null) 'quoteToken': quoteToken,
          if (deliveryMode != null) 'deliveryMode': deliveryMode,
          if (deliveryOfficeId != null) 'deliveryOfficeId': deliveryOfficeId,
          if (couponCode != null) 'couponCode': couponCode,
          if (pocketId != null) 'pocketId': pocketId,
          if (address != null) 'address': address,
          if (deliveryLat != null) 'deliveryLat': deliveryLat,
          if (deliveryLng != null) 'deliveryLng': deliveryLng,
          if (payerName != null) 'payerName': payerName,
        },
      );
      if (res['ok'] == true) {
        if (confirm) {
          await refresh();
        }
        return OpResult(true, confirm ? 'تم إتمام الطلب بنجاح' : 'معاينة الطلب جاهزة', data: res);
      }
      return OpResult(false, res['error']?.toString() ?? 'فشل إتمام العملية');
    } on ApiException catch (e) {
      return OpResult(false, ServerErrors.message(e));
    } catch (e) {
      return OpResult(false, ServerErrors.message(e));
    }
  }

  /// جلب قائمة طلباتي من GET /api/market/orders-my
  Future<List<Order>> fetchMyOrders() async {
    final currentUser = me;
    if (currentUser == null) return [];
    await _syncServerOrdersFromApi();
    return repo.orders(customerId: currentUser.id);
  }

  /// طلبات الانضمام التجاري — الخادم أولاً ثم السقوط المحلي (إصلاح فجوة: قائمة طلباتي لم تكن تقرأ من الخادم)
  Future<List<JoinRequest>> fetchMyJoinRequests() async {
    try {
      final res = await ApiClient.instance.get(Endpoints.myJoin);
      if (res['ok'] == true && res['requests'] is List) {
        final list = <JoinRequest>[];
        for (final j in (res['requests'] as List)) {
          final m = j as Map<String, dynamic>;
          list.add(JoinRequest(
            id: int.tryParse('${m['id']}') ?? 0,
            applicantName: '${m['applicantName'] ?? ''}',
            phone: '${m['phone'] ?? ''}',
            username: '${m['username'] ?? ''}',
            passwordHash: '',
            bizName: '${m['bizName'] ?? ''}',
            topCategory: '${m['topCategory'] ?? ''}',
            activityType: '${m['activityType'] ?? ''}',
            city: '${m['city'] ?? ''}',
            street: '${m['street'] ?? ''}',
            mapCoords: m['mapCoords'] as String?,
            licenseImageRef: m['licenseImageRef'] as String?,
            status: '${m['status'] ?? 'PENDING'}',
            reviewNote: m['reviewNote'] as String?,
            createdUserId: null,
            createdStoreId: null,
            createdAt: '${m['createdAt'] ?? ''}',
            resolvedAt: m['resolvedAt'] as String?,
          ));
        }
        return list;
      }
    } catch (e) {
      debugPrint('fetchMyJoinRequests API error: $e');
    }
    if (me != null) {
      return repo.myJoinRequests(me!.id, phone: me!.phone);
    }
    return [];
  }

  /// تسجيلاتي من الغرف (شبكات واي فاي / غرف توصيل) — الخادم أولاً ثم السقوط المحلي
  Future<List<ProviderReg>> fetchMyProviderRegs() async {
    try {
      final res = await ApiClient.instance.get(Endpoints.registryMy);
      if (res['ok'] == true && res['registrations'] is List) {
        final list = (res['registrations'] as List)
            .map((j) => ProviderReg.fromApi(j as Map<String, dynamic>))
            .toList();
        if (list.isNotEmpty) return list;
      }
    } catch (e) {
      debugPrint('fetchMyProviderRegs API error: $e');
    }
    if (me != null) {
      return repo.myProviderRegs(userId: me!.id, phone: me!.phone);
    }
    return [];
  }

  /// تعليم كل الإشعارات مقروءة — الخادم ثم المحلي (v16.1)
  Future<void> markAllNotificationsRead() async {
    if (me == null) return;
    try {
      await ApiClient.instance.post(Endpoints.notifyReadAll);
    } catch (_) {}
    await repo.markAllRead(me!.id);
    unread = 0;
    notifyListeners();
  }

  /// تحديث الحالة العامة
  Future<void> refresh() async {
    if (me == null) return;
    // v16.9: تسجيل الجهاز الحالي (نمط ون كاش) — غير معيق
    unawaited(ensureDeviceRegistered());
    try {
      // بلا توكن لا معنى لسؤال الخادم عن الجلسة (يردّ 401) — جلسة محلية صرفة
      final prefs = await SharedPreferences.getInstance();
      final hasToken = (prefs.getString(ApiConfig.tokenKey) ?? '').isNotEmpty;
      try {
        final meRes = hasToken ? await ApiClient.instance.get(Endpoints.me) : null;
        if (meRes != null && meRes['ok'] == true && meRes['user'] != null) {
          final uMap = meRes['user'] as Map<String, dynamic>;
          me = await _bridgeToLocal(_parseUser(uMap));
          // إصلاح P0: التقاط أدوار العمل من الخادم في كل تحديث
          apiMerchantRoles = _parseApiMerchantRoles(uMap['merchantRoles']);
          if (meRes['security']?['vpnRequired'] != null) {
            vpnRequired = meRes['security']['vpnRequired'] == true;
          }
        }
      } catch (_) {
        try {
          me = await repo.user(me!.id);
          final vpnVal = await repo.setting(SettingsKeys.vpnRequired);
          vpnRequired = vpnVal == '1' || vpnVal == 'true';
        } catch (_) {}
      }
      // 401 بلا توكن لا يعني أن الخادم معطلاً — القرار لقاطع الدائرة وحده:
      // serverOnline = لم يحدث فشل اتصال حقيقي (مهلة/رفض اتصال).
      serverOnline = !ApiClient.isServerSuspectedOffline;

      await fetchPockets();
      // إصلاح P0: جلب متاجر التاجر من الخادم قبل بناء البوابات والشاشات
      await _syncMerchantStoresFromApi();
      // v16.47.4 (بلاغ العميل ٠١/٠١ — واجهة الكاشير بلا متجر ولا منتجات):
      // مزامنة مكان عمل الموظف كاملاً — متاجر الأدوار (الكاشير خاصة) بأدوارها
      // الفعلية وكتالوج منتجاتها المنشورة — قبل بناء بوابة POS.
      // v16.47.6: إذا أدخلت المزامنة بيانات جديدة يُزاد dataVersion فوراً —
      // شاشة POS تُعيد تحميل متاجرها وكتالوجها عند اكتمال المزامنة لا عند
      // أول bump لاحق (المزامنة الأولى على جهاز نظيف كانت تكتمل بعد بناء
      // البوابة فتظل الشاشة على بيانات البذر حتى حدث خارجي).
      final workplaceChanged = await ServerCatalogSync.syncWorkplace(
        WorkplaceSyncContext(
          userId: me!.id,
          serverOnline: serverOnline,
          merchantRoles: apiMerchantRoles,
        ),
      );
      if (workplaceChanged) dataVersion++;

      // إصلاح P0 «إشعار بطلب وبوابة التاجر فارغة»: سحب طلبات الخادم إلى محرك
      // الجهاز — الإشعارات كانت تتزامن من /notify/my لكن الطلبات نفسها لم
      // تكن تُجلب من /orders/store-orders و /orders/driver-queue أبداً، فيرى
      // التاجر/الكابتن إشعاراً بطلب ولا يجد الطلب في القائمة
      unawaited(_syncServerOrdersFromApi());

      // v16.46.1: ملف الكابتن الخادمي (توفر/مركبة) — بعد امتلاك الأدوار
      unawaited(_syncDriverProfileFromApi());

      // v16.1 إصلاح جوهري: سحب إشعارات الخادم إلى التخزين المحلي قبل حساب غير المقروء —
      // إشعارات الخادم (اعتماد الانضمام/التسجيل، تمويل الوكيل، KYC…) لم تكن تصل للتطبيق إطلاقاً
      try {
        final nRes = await ApiClient.instance.get(Endpoints.notifyMy);
        if (nRes['ok'] == true && nRes['notifications'] is List) {
          final rows = <Map<String, Object?>>[];
          for (final x in (nRes['notifications'] as List)) {
            if (x is Map<String, dynamic>) rows.add(Map<String, Object?>.from(x));
          }
          if (rows.isNotEmpty) await repo.upsertServerNotifications(me!.id, rows);
        }
      } catch (_) {}

      try {
        unread = await repo.unreadCount(me!.id);
        if (me!.role == Roles.client) {
          cartCount = await repo.cartCount(me!.id);
        }
      } catch (_) {}

      // ===== بناء البوابات المتاحة (إصلاح P0 لتوجيه التاجر) =====
      if (me!.role == Roles.admin) {
        availablePortals = ['admin', 'client', 'merchant', 'pos', 'driver'];
      } else {
        // أدوار العمل من مصدرين: الخادم (merchantRoles) + قاعدة الجهاز المحلية
        // الخادم يسجل أدوار التاجر في جدول MerchantRole ولا يعين دور MERCHANT —
        // لذا الاعتماد على SQLite المحلية فقط كان يمنع فتح بوابة التاجر نهائياً
        final mRoles = await repo.merchantRoles(me!.id);
        final roleTypes = <String>{
          for (final r in apiMerchantRoles) r['role'] ?? '',
          for (final r in mRoles) (r['roleType'] ?? '').toString().toUpperCase(),
        };

        final list = <String>['client'];
        if (roleTypes.contains('OWNER') ||
            roleTypes.contains('SUPERVISOR') ||
            me!.role == Roles.merchant) {
          list.add('merchant');
        }
        if (roleTypes.contains('CASHIER') || me!.role == Roles.cashier) {
          list.add('pos');
        }
        if (roleTypes.contains('DRIVER') || me!.role == Roles.driver) {
          list.add('driver');
        }
        // بوابة وكيل التغذية — تظهر للوكيل فقط (REQ العميل: الدخول من قائمة الإعدادات)
        if (me!.role == Roles.agent) {
          list.add('agent');
        }
        // v16.51 (طلب العميل): لوحات إدارة الغرف — مدير الشبكة ومدير شركة
        // التوصيل يفتحان لوحتيهما مباشرة بعد الدخول (الاعتماد يرقّي الدور)
        if (me!.role == Roles.network) {
          list.add('network');
        }
        if (me!.role == Roles.delivery) {
          list.add('delivery');
        }
        // v16.48 (طلب العميل 02/01): بوابة المزود — لمالك شبكة واي فاي أو غرفة
        // توصيل معتمدة من الإدارة (تسجيل APPROVED بمراجعة مكتملة). المصدر:
        // /registry/my الخادمي مع سقوط محلي؛ المخزنة في providerRegs للبوابة.
        try {
          providerRegs = await fetchMyProviderRegs();
        } catch (_) {
          providerRegs = const <ProviderReg>[];
        }
        // /registry/my يعيد تسجيلات المستخدم الحالي فقط (فلتر الخادم على
        // submittedByUserId) — يكفي فحص الاعتماد هنا بلا فحص ملكية إضافي.
        if (providerRegs.any((r) => r.status == 'APPROVED')) {
          list.add('provider');
        }
        availablePortals = list;
      }

      // ===== اختيار البوابة النشطة =====
      if (_pendingAutoRoute) {
        // التوجيه التلقائي مرة واحدة فقط بعد الدخول/استعادة الجلسة:
        // كل مستخدم يفتح اللوحة الخاصة بدوره مباشرة (إصلاح طلب التاجر)
        _pendingAutoRoute = false;
        if (me!.role == Roles.admin) {
          activePortal = 'admin';
        } else if (availablePortals.contains('merchant')) {
          activePortal = 'merchant';
        } else if (availablePortals.contains('pos')) {
          activePortal = 'pos';
        } else if (availablePortals.contains('driver')) {
          activePortal = 'driver';
        } else if (availablePortals.contains('agent')) {
          // v16.19 (إصلاح 28 — تدقيق AG1 الحي): الوكيل بعد الدخول كان يُسقط
          // إلى بوابة العميل (agentPortal=0 بالتشخيص الحي) لأن التوجيه التلقائي
          // لا يملك فرعاً للوكيل رغم إضافته إلى availablePortals.
          activePortal = 'agent';
        } else if (availablePortals.contains('network')) {
          // v16.51: مدير شبكة واي فاي — لوحة الشبكة أولاً بعد الدخول
          activePortal = 'network';
        } else if (availablePortals.contains('delivery')) {
          // v16.51: مدير شركة توصيل — لوحة الشركة أولاً بعد الدخول
          activePortal = 'delivery';
        } else if (availablePortals.contains('provider')) {
          // v16.48: مالك شبكة/غرفة توصيل معتمد لا يملك دور تاجر — أول بوابة
          // له هي لوحة المزود، ومحفظته الشخصية تبقى متاحة بجانبها.
          activePortal = 'provider';
        } else {
          activePortal = 'client';
        }
      } else if (!availablePortals.contains(activePortal)) {
        // البوابة الحالية لم تعد متاحة (سُحب الدور مثلاً) — ننتقل لأول متاحة
        activePortal = availablePortals.first;
      }
      // ملاحظة: التنقل اليدوي عبر setPortal يبقى محفوظاً — لا قفزات عند التحديث
    } catch (e, st) {
      debugPrint('AppState.refresh error: $e\n$st');
    }
    serverGeneration++; // v16.4.7: أبلغ الصفحات الحية أن بيانات الخادم دورة جديدة
    notifyListeners();
  }

  // v16.4.7 — الاستطلاع الدوري التلقائي (REQ العميل: «الرصيد لا يتحدث
  // تلقائياً بعد اعتماد الوكيل للطلب، فقط عند التحديث اليدوي»)
  // كل 25 ثانية وهو في المقدمة وجالس بمستخدم وخادم متاح: refresh() كامل
  // يزامن الأرصدة + الإشعارات + الطلبات الجديدة من الخادم.
  // ============================================================
  Timer? _pollTimer;
  bool _pollBusy = false;

  /// عدّاد أجيال المزامنة — يتزايد بعد كل refresh() من الخادم؛ الصفحات التي
  /// تعرض بيانات حية من الخادم (طلباتي لدى الوكلاء…) تعيد التحميل تلقائياً
  /// عندما يتغير العدّاد (بدل البقاء جامدة حتى السحب اليدوي)
  int serverGeneration = 0;

  void _startAutoPoll() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 25), (_) async {
      if (me == null || seeding || _pollBusy || !serverOnline) return;
      _pollBusy = true;
      try {
        await refresh();
      } catch (_) {
        // فشل استطلاع لا يكسر شيئاً — الدورة القادمة تعيد المحاولة
      } finally {
        _pollBusy = false;
      }
    });
  }

  void _stopAutoPoll() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // عند العودة للمقدمة: مزامنة فورية ثم استئناف الاستطلاع الدوري
    if (state == AppLifecycleState.resumed) {
      if (me != null && !_pollBusy) refresh();
      _startAutoPoll();
    } else if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      // في الخلفية نوقف المؤقت — توفير البطارية والبيانات
      _stopAutoPoll();
    }
  }

  @override
  void dispose() {
    _stopAutoPoll();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // ============================================================
  // منظومة وكيل التغذية (REQ العميل 28/11) — API عبر الخادم
  // ============================================================

  bool get isAgent => me?.role == Roles.agent;

  /// v16.46.5: معرف محفظة الوكيل (wallet.id من GET /agent/my-wallet) — يخزَّن
  /// مؤقتاً عند أول جلب ناجح؛ هو حقل إلزامي في أجسام معاينة/تنفيذ التغذية
  /// النقدية (feed-user-review / feed-user-v3) على الخادم الحالي.
  String? _agentWalletId;
  String? get agentWalletId => _agentWalletId;

  /// محفظة الوكيل + جيوبها + عدّادات الطلبات المعلقة
  /// v16.3: فشل الجلب يعيد خريطة دفاعية برسالة عربية بدل استثناء
  /// v16.46.5: يخزّن wallet.id في agentWalletId لعقد التغذية بمرحلتين
  Future<Map<String, dynamic>> fetchAgentWallet() async {
    try {
      final res = await ApiClient.instance.get(Endpoints.agentMyWallet);
      final wid = ServerResponse.str(res['wallet']?['id']);
      if (wid.isNotEmpty) _agentWalletId = wid;
      return ServerResponse.map(res);
    } catch (err) {
      _recordFetchFailure('fetchAgentWallet', err);
      return _failedFetchMap(err);
    }
  }

  /// ضمان توفر معرف محفظة الوكيل (من الكاش أو من جلب my-wallet) —
  /// null يعني تعذر الجلب (فشل الشبكة أو حساب بلا محفظة وكيل)
  Future<String?> _ensureAgentWalletId() async {
    final cached = _agentWalletId;
    if (cached != null && cached.isNotEmpty) return cached;
    await fetchAgentWallet();
    final id = _agentWalletId;
    return (id != null && id.isNotEmpty) ? id : null;
  }

  // ============================================================
  // v16.3 — التحليل الدفاعي لاستجابات الخادم (انظر core/server_meta.dart)
  // القاعدة: دوال الجلب لا ترمي استثناءات تكسر الواجهة — الفشل يعيد
  // بنية فارغة ويُسجل بالرسالة العربية في lastServerNotice.
  // ============================================================

  /// رسالة عربية واضحة لأي فشل: 404 على نقاط v16.3 الجديدة = خادم قديم
  static String _serverFailureMessage(Object err) {
    if (err is ApiException && err.statusCode == 404) {
      return ServerErrors.featureMissing;
    }
    return ServerErrors.message(err);
  }

  /// تسجيل فشل جلب في lastServerNotice + سجل التصحيح — بلا استثناء
  void _recordFetchFailure(String fn, Object err) {
    final msg = _serverFailureMessage(err);
    debugPrint('[$fn] فشل جلب البيانات من الخادم: $msg');
    lastServerNotice = msg;
  }

  /// خريطة دفاعية لميزة غير متوفرة على خادم قديم (404 لنقاط v16.3 الجديدة)
  static Map<String, dynamic> _featureUnavailableMap() => <String, dynamic>{
        'ok': false,
        'available': false,
        'featureMissing': true,
        'message': ServerErrors.featureMissing,
        'error': ServerErrors.featureMissing,
      };

  /// خريطة دفاعية لفشل عام (انقطاع شبكة / 500 / شكل غير متوقع)
  static Map<String, dynamic> _failedFetchMap(Object err) {
    final msg = _serverFailureMessage(err);
    return <String, dynamic>{
      'ok': false,
      'featureMissing': false,
      'message': msg,
      'error': msg,
    };
  }

  /// قائمة الوكلاء النشطين (للمستخدم: اختيار وكيل للتغذية/الاسترداد)
  /// v16.3: تحليل دفاعي — يتحمل {agents:[…]} أو {items/data/results:[…]} أو قائمة مباشرة؛
  /// الفشل (خادم قديم 404 / انقطاع) يعيد قائمة فارغة مع الرسالة في lastServerNotice
  Future<List<Map<String, dynamic>>> fetchAgents() async {
    try {
      final res = await ApiClient.instance.get(Endpoints.agentList);
      return ServerResponse.list(
        res,
        keys: const ['agents', 'items', 'list', 'data', 'results'],
        fromJson: ServerResponse.mapItem,
      );
    } catch (err) {
      _recordFetchFailure('fetchAgents', err);
      return const <Map<String, dynamic>>[];
    }
  }

  /// محفظة الوكيل + جيوبها + عدّادات الطلبات المعلقة موجودة أعلاه
  /// (fetchAgentWallet — تخزّن wallet.id في agentWalletId لعقد التغذية بمرحلتين)

  /// طلبات الوكيل (قائمة الاعتماد) — أو طلبات المستخدم (my=true)
  /// v16.3: تحليل دفاعي للقائمة + فشل بلا استثناء
  Future<List<Map<String, dynamic>>> fetchAgentRequests({bool mine = false}) async {
    try {
      final res = await ApiClient.instance.get(mine ? Endpoints.agentMyRequests : Endpoints.agentRequests);
      return ServerResponse.list(
        res,
        keys: const ['requests', 'items', 'list', 'data', 'results'],
        fromJson: ServerResponse.mapItem,
      );
    } catch (err) {
      _recordFetchFailure('fetchAgentRequests', err);
      return const <Map<String, dynamic>>[];
    }
  }

  /// تسويات الوكيل
  /// v16.3: تحليل دفاعي للقائمة + فشل بلا استثناء
  Future<List<Map<String, dynamic>>> fetchAgentSettlements() async {
    try {
      final res = await ApiClient.instance.get(Endpoints.agentSettlements);
      return ServerResponse.list(
        res,
        keys: const ['settlements', 'items', 'list', 'data', 'results'],
        fromJson: ServerResponse.mapItem,
      );
    } catch (err) {
      _recordFetchFailure('fetchAgentSettlements', err);
      return const <Map<String, dynamic>>[];
    }
  }

  /// سجل قيود محفظة الوكيل
  /// v16.3: تحليل دفاعي للقائمة + فشل بلا استثناء
  Future<List<Map<String, dynamic>>> fetchAgentHistory() async {
    try {
      final res = await ApiClient.instance.get(Endpoints.agentHistory);
      return ServerResponse.list(
        res,
        keys: const ['entries', 'items', 'list', 'data', 'results'],
        fromJson: ServerResponse.mapItem,
      );
    } catch (err) {
      _recordFetchFailure('fetchAgentHistory', err);
      return const <Map<String, dynamic>>[];
    }
  }

  /// المستخدم: طلب تغذية عبر وكيل (سلّم الوكيل نقدياً/بنكياً/إلكترونياً)
  Future<OpResult> requestAgentFund({
    required String agentWalletId,
    required String currency,
    required String amount,
    required String method,
    String? note,
    String? operationRef,
    String? senderName,
  }) async {
    try {
      final res = await ApiClient.instance.post(Endpoints.agentRequestFund, data: {
        'agentWalletId': agentWalletId,
        'currency': currency,
        'amount': amount,
        'method': method,
        if (note != null && note.isNotEmpty) 'note': note,
        if (operationRef != null && operationRef.trim().isNotEmpty) 'operationRef': operationRef.trim(),
        if (senderName != null && senderName.trim().isNotEmpty) 'senderName': senderName.trim(),
      });
      final nameOk = ServerResponse.map(res, key: 'request')['nameMatchOk'];
      final warn = (nameOk == false) ? ' — تنبيه: اسم المُحوِّل لا يطابق اسمك المسجل' : '';
      return OpResult(true, 'أُرسل طلب التغذية إلى الوكيل — بانتظار الموافقة$warn', data: res);
    } on ApiException catch (e) {
      return OpResult(false, ServerErrors.message(e));
    } catch (e) {
      return OpResult(false, ServerErrors.message(e));
    }
  }

  /// المستخدم: طلب استرداد نقدي عبر وكيل
  Future<OpResult> requestAgentRefund({
    required String agentWalletId,
    required String currency,
    required String amount,
    required String method,
    String? note,
    String? operationRef,
    String? senderName,
    String? destinationInfo,
  }) async {
    try {
      final res = await ApiClient.instance.post(Endpoints.agentRequestRefund, data: {
        'agentWalletId': agentWalletId,
        'currency': currency,
        'amount': amount,
        'method': method,
        if (note != null && note.isNotEmpty) 'note': note,
        if (operationRef != null && operationRef.trim().isNotEmpty) 'operationRef': operationRef.trim(),
        if (senderName != null && senderName.trim().isNotEmpty) 'senderName': senderName.trim(),
        if (destinationInfo != null && destinationInfo.trim().isNotEmpty) 'destinationInfo': destinationInfo.trim(),
      });
      return OpResult(true, 'أُرسل طلب الاسترداد إلى الوكيل — بانتظار الموافقة', data: res);
    } on ApiException catch (e) {
      return OpResult(false, ServerErrors.message(e));
    } catch (e) {
      return OpResult(false, ServerErrors.message(e));
    }
  }

  /// المستخدم: إلغاء طلبه المعلق
  Future<OpResult> cancelAgentRequest(String requestId) async {
    try {
      await ApiClient.instance.post(Endpoints.agentCancelRequest, data: {'requestId': requestId});
      return OpResult(true, 'أُلغي الطلب');
    } on ApiException catch (e) {
      return OpResult(false, ServerErrors.message(e));
    } catch (e) {
      return OpResult(false, ServerErrors.message(e));
    }
  }

  /// الوكيل: اعتماد طلب تغذية نقدية — v16.46.5 العقد الذرّي (approve v2)
  /// الجسم كاملاً بترويسة X-Idempotency-Key؛ كل قيم expected* تأتي من صف
  /// الطلب كما أعاده الخادم (requests / my-requests)، وexpectedAmount هو
  /// نص request['amount'] نفسه (مقارنة نصية على الخادم).
  Future<OpResult> agentApprove({
    required String requestId,
    required String expectedAgentWalletId,
    required String expectedCustomerUserId,
    required String expectedCurrency,
    required String expectedAmount,
    required String cashReceiptRef,
    String? note,
  }) async {
    try {
      final res = await ApiClient.instance.post(
        Endpoints.agentApprove,
        data: buildAgentApproveAtomicBody(
          requestId: requestId,
          expectedAgentWalletId: expectedAgentWalletId,
          expectedCustomerUserId: expectedCustomerUserId,
          expectedCurrency: expectedCurrency,
          expectedAmount: expectedAmount,
          cashReceiptRef: cashReceiptRef,
          note: note,
        ),
        idempotencyKey: ApiClient.generateIdempotencyKey(),
      );
      final entry = ServerResponse.str(res['entryNumber']);
      bump();
      return OpResult(true, 'نُفذت العملية — قيد $entry', data: res);
    } on ApiException catch (e) {
      bump();
      return OpResult(false, ServerErrors.message(e));
    } catch (e) {
      return OpResult(false, ServerErrors.message(e));
    }
  }

  /// الوكيل: رفض طلب
  Future<OpResult> agentReject(String requestId, {String? note}) async {
    try {
      await ApiClient.instance.post(Endpoints.agentReject, data: {
        'requestId': requestId,
        if (note != null && note.isNotEmpty) 'note': note,
      });
      bump();
      return OpResult(true, 'رُفض الطلب وأُبلغ المستخدم');
    } on ApiException catch (e) {
      bump();
      return OpResult(false, ServerErrors.message(e));
    } catch (e) {
      return OpResult(false, ServerErrors.message(e));
    }
  }

  /// الوكيل: المرحلة 1 — معاينة التغذية النقدية الموثّقة (POST feed-user-review)
  /// بلا أي قيد مالي؛ تعيد هوية العميل (الاسم + آخر 4 أرقام) والرسوم والصافي
  /// ورصيد جيبتك لحظتها + idempotencyKey وreviewToken وexpiresAt (صلاحية 5 دقائق).
  /// agentWalletId يُحل داخلياً من محفظة الوكيل (my-wallet) — لا يُدخل يدوياً.
  Future<OpResult> agentFeedUserReview({
    required String phone,
    required String currency,
    required String amount,
    required String cashReceiptRef,
    String? note,
  }) async {
    final walletId = await _ensureAgentWalletId();
    if (walletId == null) {
      return OpResult(false, 'تعذر جلب محفظة الوكيل من الخادم — تحقق من الاتصال ثم أعد المعاينة');
    }
    try {
      final res = await ApiClient.instance.post(
        Endpoints.agentFeedUserReview,
        data: buildAgentFeedReviewBody(
          agentWalletId: walletId,
          phone: phone,
          currency: currency,
          amount: amount,
          cashReceiptRef: cashReceiptRef,
          note: note,
        ),
      );
      return OpResult(true, 'المعاينة جاهزة — راجعها ثم نفّذ قبل انتهاء صلاحيتها', data: res);
    } on ApiException catch (e) {
      return OpResult(false, ServerErrors.message(e));
    } catch (e) {
      return OpResult(false, ServerErrors.message(e));
    }
  }

  /// الوكيل: المرحلة 2 — تنفيذ التغذية الموثّقة (POST feed-user-v3) بترويسة
  /// X-Idempotency-Key نفسها العائدة من المعاينة (لا مفتاح جديد) وجسم
  /// المعاينة نفسه + reviewToken + إقرار استلام النقد. 409 يعني تغيرت/انتهت
  /// المعاينة — تُعرض رسالة الخادم ويُعاد التقديم من المرحلة 1.
  Future<OpResult> agentFeedUserExecute({
    required String idempotencyKey,
    required String phone,
    required String currency,
    required String amount,
    required String cashReceiptRef,
    required String reviewToken,
    String? note,
  }) async {
    final walletId = await _ensureAgentWalletId();
    if (walletId == null) {
      return OpResult(false, 'تعذر جلب محفظة الوكيل من الخادم — تحقق من الاتصال ثم أعد المعاينة');
    }
    try {
      final res = await ApiClient.instance.post(
        Endpoints.agentFeedUserV3,
        data: buildAgentFeedExecuteBody(
          agentWalletId: walletId,
          phone: phone,
          currency: currency,
          amount: amount,
          cashReceiptRef: cashReceiptRef,
          reviewToken: reviewToken,
          note: note,
        ),
        idempotencyKey: idempotencyKey,
      );
      final entry = ServerResponse.str(res['entryNumber']);
      bump();
      return OpResult(true, 'تمت التغذية — قيد $entry', data: res);
    } on ApiException catch (e) {
      bump();
      return OpResult(false, ServerErrors.message(e));
    } catch (e) {
      return OpResult(false, ServerErrors.message(e));
    }
  }

  // ملاحظة عقد v16.46.5: مسارا التغذية القديم (feed-user) والاسترداد المباشر
  // (refund-user) موقوفان نهائياً على الخادم (503) — حُذف استدعاؤهما من
  // الواجهة؛ الاسترداد النقدي عبر الوكيل غير متاح حتى إثبات تسليم النقد
  // أو التحويل الخارجي والتسوية (سياسة الخادم refundExecutionAvailable=false).

  /// الوكيل: طلب تسوية مع الإدارة (IN: تسليم سيولة / OUT: صرف سيولة)
  Future<OpResult> agentSettleRequest({
    required String direction,
    required String currency,
    required String amount,
    String? note,
  }) async {
    try {
      await ApiClient.instance.post(Endpoints.agentSettleRequest, data: {
        'direction': direction,
        'currency': currency,
        'amount': amount,
        if (note != null && note.isNotEmpty) 'note': note,
      });
      return OpResult(
        true,
        direction == 'IN'
            ? 'أُرسل طلب رفع الجليبة إلى الإدارة'
            : 'أُرسل طلب صرف السيولة إلى الإدارة',
      );
    } on ApiException catch (e) {
      return OpResult(false, ServerErrors.message(e));
    } catch (e) {
      return OpResult(false, ServerErrors.message(e));
    }
  }

  // ============================================================
  // REQ العميل 30/11 — حدود الوكيل الذاتية + العمولات + الحسابات + سجل الدردشة
  // ============================================================

  /// معاينة الرسوم والمتاح قبل الطلب (بلا كتابة): GET /agent/quote
  /// v16.3: نقطة جديدة — على خادم قديم (404) نعيد خريطة دفاعية برسالة واضحة
  /// «هذه الميزة تتطلب تحديث خادم المنصة إلى إصدار 16.3+» بدل استثناء يكسر الورقة
  Future<Map<String, dynamic>> fetchAgentQuote({
    required String agentWalletId,
    required String currency,
    required String amount,
    required bool isFund,
  }) async {
    try {
      final res = await ApiClient.instance.get(Endpoints.agentQuote, queryParameters: {
        'agentWalletId': agentWalletId,
        'currency': currency,
        'amount': amount,
        'type': isFund ? 'fund' : 'refund',
      });
      // يتحمل شكلين: {quote:{…}} أو حقول الرسوم في الجسم مباشرة
      return ServerResponse.map(res, key: 'quote');
    } catch (err) {
      _recordFetchFailure('fetchAgentQuote', err);
      if (err is ApiException && err.statusCode == 404) return _featureUnavailableMap();
      return _failedFetchMap(err);
    }
  }

  /// رسالة في سجل الدردشة المحفوظ لطلب (العميل ↔ الوكيل)
  Future<OpResult> sendAgentRequestMessage(String requestId, String body) async {
    try {
      await ApiClient.instance.post(Endpoints.agentRequestMessage, data: {'requestId': requestId, 'body': body.trim()});
      bump();
      return OpResult(true, 'أُرسلت الرسالة — سجل الدردشة محفوظ');
    } on ApiException catch (e) {
      return OpResult(false, ServerErrors.message(e));
    } catch (e) {
      return OpResult(false, ServerErrors.message(e));
    }
  }

  /// (الوكيل) حدودي وعمولاتي وحساباتي وأرصدتي
  /// v16.3: نقطة جديدة — على خادم قديم (404) نعيد خريطة دفاعية برسالة واضحة
  /// بدل استثناء (الواجهة تعرض بطاقة حدود فارغة بلا انهيار)
  Future<Map<String, dynamic>> fetchAgentMyLimits() async {
    try {
      final res = await ApiClient.instance.get(Endpoints.agentMyLimits);
      // ملاحظة: AgentLimitsView.parse يقرأ limits/balances/النسب من الجسم الكامل — لا ننزع مفتاحاً
      return ServerResponse.map(res);
    } catch (err) {
      _recordFetchFailure('fetchAgentMyLimits', err);
      if (err is ApiException && err.statusCode == 404) return _featureUnavailableMap();
      return _failedFetchMap(err);
    }
  }

  /// (الوكيل) حفظ الحدود الذاتية لكل عملة + نسب العمولة (≤ 5%)
  Future<OpResult> saveAgentMyLimits({
    required List<Map<String, String>> limits,
    required String feedFeePct,
    required String refundFeePct,
  }) async {
    try {
      await ApiClient.instance.post(Endpoints.agentMyLimits, data: {'limits': limits, 'feedFeePct': feedFeePct, 'refundFeePct': refundFeePct});
      bump();
      return OpResult(true, 'حُفظت حدودك وعمولاتك — تظهر للعملاء فوراً');
    } on ApiException catch (e) {
      return OpResult(false, ServerErrors.message(e));
    } catch (e) {
      return OpResult(false, ServerErrors.message(e));
    }
  }

  /// (الوكيل) حساباتي البنكية والإلكترونية المعروضة للعملاء
  /// v16.3: نقطة جديدة — 404 يعيد قائمة فارغة مع الرسالة في lastServerNotice بدل استثناء
  Future<List<Map<String, dynamic>>> fetchAgentMyAccounts() async {
    try {
      final res = await ApiClient.instance.get(Endpoints.agentMyAccounts);
      return ServerResponse.list(
        res,
        keys: const ['accounts', 'items', 'list', 'data', 'results'],
        fromJson: ServerResponse.mapItem,
      );
    } catch (err) {
      _recordFetchFailure('fetchAgentMyAccounts', err);
      return const <Map<String, dynamic>>[];
    }
  }

  /// (الوكيل) إضافة/تحديث/تعطيل حساب — اسم صاحب الحساب يجب أن يطابق الاسم المسجل
  Future<OpResult> saveAgentMyAccount(Map<String, dynamic> account) async {
    try {
      await ApiClient.instance.post(Endpoints.agentMyAccounts, data: account);
      bump();
      final deactivating = account['active'] == false;
      return OpResult(true, deactivating ? 'عُطّل الحساب' : 'حُفظ الحساب — يظهر للعملاء في صفحة التغذية');
    } on ApiException catch (e) {
      return OpResult(false, ServerErrors.message(e));
    } catch (e) {
      return OpResult(false, ServerErrors.message(e));
    }
  }

  // ============================================================
  // REQ العميل 30/11 — تغذية الحساب عبر بنك/محفظة: حسابات المنصة + مطالبة إيداع
  // (الاسم الرباعي + رقم الهاتف + رقم العملية/السند → مطابقة لحظية → تحقق بشري آخر خطوة)
  // ============================================================

  /// حسابات المنصة البنكية/الإلكترونية للتغذية عبر الإيداع
  /// v16.3: نقطة جديدة — 404 يعيد قائمة فارغة مع الرسالة في lastServerNotice بدل استثناء
  Future<List<Map<String, dynamic>>> fetchPlatformAccounts() async {
    try {
      final res = await ApiClient.instance.get(Endpoints.platformAccounts);
      return ServerResponse.list(
        res,
        keys: const ['accounts', 'items', 'list', 'data', 'results'],
        fromJson: ServerResponse.mapItem,
      );
    } catch (err) {
      _recordFetchFailure('fetchPlatformAccounts', err);
      return const <Map<String, dynamic>>[];
    }
  }

  Future<OpResult> submitDepositClaim({
    required String platformAccountId,
    required String currency,
    required String amount,
    required String operationRef,
    required String senderName,
    String? note,
  }) async {
    try {
      final res = await ApiClient.instance.post(Endpoints.depositClaim, data: {
        'platformAccountId': platformAccountId,
        'currency': currency,
        'amount': amount,
        'operationRef': operationRef.trim(),
        'senderName': senderName.trim(),
        if (note != null && note.isNotEmpty) 'note': note,
      });
      bump();
      final okMsg = ServerResponse.str(res['message']);
      return OpResult(true, okMsg.isEmpty ? 'استُلمت مطالبتك' : okMsg, data: res);
    } on ApiException catch (e) {
      return OpResult(false, ServerErrors.message(e));
    } catch (e) {
      return OpResult(false, ServerErrors.message(e));
    }
  }

  /// مطالبات الإيداع الخاصة بالمستخدم الحالي
  /// v16.3: نقطة جديدة — 404 يعيد قائمة فارغة مع الرسالة في lastServerNotice بدل استثناء
  Future<List<Map<String, dynamic>>> fetchDepositClaims() async {
    try {
      final res = await ApiClient.instance.get(Endpoints.depositClaims);
      return ServerResponse.list(
        res,
        keys: const ['claims', 'items', 'list', 'data', 'results'],
        fromJson: ServerResponse.mapItem,
      );
    } catch (err) {
      _recordFetchFailure('fetchDepositClaims', err);
      return const <Map<String, dynamic>>[];
    }
  }

  Future<OpResult> cancelDepositClaim(String claimId) async {
    try {
      await ApiClient.instance.post(Endpoints.depositClaimCancel, data: {'claimId': claimId});
      bump();
      return OpResult(true, 'أُلغت المطالبة');
    } on ApiException catch (e) {
      return OpResult(false, ServerErrors.message(e));
    } catch (e) {
      return OpResult(false, ServerErrors.message(e));
    }
  }

  // ============================================================
  // REQ العميل 30/11 — استرداد الرصيد عبر المنصة (بنك/محفظة): حجز + موافقة بشرية
  // ============================================================

  /// معاينة رسوم الاسترداد عبر المنصة
  /// v16.3: نقطة جديدة — على خادم قديم (404) نعيد خريطة دفاعية برسالة واضحة بدل استثناء
  Future<Map<String, dynamic>> fetchRedeemQuote({required String currency, required String amount}) async {
    try {
      final res = await ApiClient.instance.get(Endpoints.redeemQuote, queryParameters: {'currency': currency, 'amount': amount});
      // يتحمل شكلين: {quote:{…}} أو حقول المعاينة في الجسم مباشرة
      return ServerResponse.map(res, key: 'quote');
    } catch (err) {
      _recordFetchFailure('fetchRedeemQuote', err);
      if (err is ApiException && err.statusCode == 404) return _featureUnavailableMap();
      return _failedFetchMap(err);
    }
  }

  /// طلب استرداد: يُحجز المبلغ من الجيب فوراً ويبقى بانتظار اعتماد الإدارة (التحقق البشري آخر خطوة)
  Future<OpResult> requestRedeem({
    required String pocketId,
    required String currency,
    required String amount,
    required String method,
    required String destinationInfo,
    String? note,
  }) async {
    try {
      await ApiClient.instance.post(Endpoints.redeemRequest, data: {
        'pocketId': pocketId,
        'currency': currency,
        'amount': amount,
        'method': method,
        'destinationInfo': destinationInfo.trim(),
        if (note != null && note.isNotEmpty) 'note': note,
      });
      bump();
      return OpResult(true, 'حُجز المبلغ وأُرسل طلب الاسترداد — يُحوَّل بعد اعتماد الإدارة');
    } on ApiException catch (e) {
      return OpResult(false, ServerErrors.message(e));
    } catch (e) {
      return OpResult(false, ServerErrors.message(e));
    }
  }

  /// طلبات الاسترداد الخاصة بالمستخدم الحالي
  /// v16.3: نقطة جديدة — 404 يعيد قائمة فارغة مع الرسالة في lastServerNotice بدل استثناء
  Future<List<Map<String, dynamic>>> fetchRedeemRequests() async {
    try {
      final res = await ApiClient.instance.get(Endpoints.redeemRequests);
      return ServerResponse.list(
        res,
        keys: const ['requests', 'items', 'list', 'data', 'results'],
        fromJson: ServerResponse.mapItem,
      );
    } catch (err) {
      _recordFetchFailure('fetchRedeemRequests', err);
      return const <Map<String, dynamic>>[];
    }
  }

  // ============================================================
  // REQ العميل 30/11 — تسوية/دفع التاجر: معاينة رسوم + طلب بحجز وموافقة بشرية
  // ============================================================

  /// معاينة رسوم تسوية/صرف التاجر
  /// v16.3: نقطة جديدة — على خادم قديم (404) نعيد خريطة دفاعية برسالة واضحة بدل استثناء
  Future<Map<String, dynamic>> fetchPayoutQuote({required String walletId, required String currency, required String amount}) async {
    try {
      final res = await ApiClient.instance.get(Endpoints.merchantPayoutQuote, queryParameters: {'walletId': walletId, 'currency': currency, 'amount': amount});
      // يتحمل شكلين: {quote:{…}} أو حقول المعاينة في الجسم مباشرة
      return ServerResponse.map(res, key: 'quote');
    } catch (err) {
      _recordFetchFailure('fetchPayoutQuote', err);
      if (err is ApiException && err.statusCode == 404) return _featureUnavailableMap();
      return _failedFetchMap(err);
    }
  }

  Future<OpResult> requestPayout({
    required String walletId,
    required String currency,
    required String amount,
    required String method,
    required String destinationInfo,
    String? note,
  }) async {
    try {
      await ApiClient.instance.post(Endpoints.merchantPayoutRequest, data: {
        'walletId': walletId,
        'currency': currency,
        'amount': amount,
        'method': method,
        'destinationInfo': destinationInfo.trim(),
        if (note != null && note.isNotEmpty) 'note': note,
      });
      bump();
      return OpResult(true, 'حُجز المبلغ وأُرسل طلب التسوية — يُحوَّل بعد اعتماد الإدارة');
    } on ApiException catch (e) {
      return OpResult(false, ServerErrors.message(e));
    } catch (e) {
      return OpResult(false, ServerErrors.message(e));
    }
  }

  /// طلبات التسوية الخاصة بالتاجر الحالي
  /// v16.3: نقطة جديدة — 404 يعيد قائمة فارغة مع الرسالة في lastServerNotice بدل استثناء
  Future<List<Map<String, dynamic>>> fetchPayoutRequests() async {
    try {
      final res = await ApiClient.instance.get(Endpoints.merchantPayoutRequests);
      return ServerResponse.list(
        res,
        keys: const ['requests', 'items', 'list', 'data', 'results'],
        fromJson: ServerResponse.mapItem,
      );
    } catch (err) {
      _recordFetchFailure('fetchPayoutRequests', err);
      return const <Map<String, dynamic>>[];
    }
  }

  // ============================================================
  // REQ العميل 30/11 — اسم العرض (إظهار/إخفاء أجزاء الاسم — الاسم الرباعي المسجل ثابت)
  // ============================================================

  Future<OpResult> saveDisplayName(String displayName) async {
    try {
      await ApiClient.instance.post(Endpoints.profileDisplayName, data: {'displayName': displayName.trim()});
    } on ApiException catch (e) {
      if (!_isNetworkFailure(e)) return OpResult(false, ServerErrors.message(e));
    } catch (_) {}
    if (me == null) return OpResult(false, 'سجّل الدخول أولاً');
    try {
      await repo.updateUserField(me!.id, 'displayName', displayName.trim());
    } catch (_) {}
    final u = me!;
    me = User(
      id: u.id,
      username: u.username,
      phone: u.phone,
      name: u.name,
      role: u.role,
      status: u.status,
      kyc: u.kyc,
      country: u.country,
      avatar: u.avatar,
      createdAt: u.createdAt,
      kycDocumentRef: u.kycDocumentRef,
      kycReviewedAt: u.kycReviewedAt,
      kycRejectionReason: u.kycRejectionReason,
      kycSubmittedAt: u.kycSubmittedAt,
      isFamilyRestricted: u.isFamilyRestricted,
      familyHeadId: u.familyHeadId,
      displayName: displayName.trim(),
      provisional: u.provisional,
    );
    notifyListeners();
    return OpResult(true, 'حُفظ اسم العرض');
  }

  // ============================================================
  // REQ العميل 30/11 — إدارة: مطالبات الإيداع + طلبات الصرف + الرسوم المعلقة (2107)
  // ============================================================

  /// مطالبات الإيداع (الإدارة)
  /// v16.3: نقطة جديدة — 404 يعيد قائمة فارغة مع الرسالة في lastServerNotice بدل استثناء يكسر FutureBuilder
  Future<List<Map<String, dynamic>>> adminFetchDepositClaims({String status = 'ALL'}) async {
    try {
      final res = await ApiClient.instance.get(Endpoints.adminDepositClaims, queryParameters: {'status': status});
      return ServerResponse.list(
        res,
        keys: const ['claims', 'items', 'list', 'data', 'results'],
        fromJson: ServerResponse.mapItem,
      );
    } catch (err) {
      _recordFetchFailure('adminFetchDepositClaims', err);
      return const <Map<String, dynamic>>[];
    }
  }

  /// اعتماد مطالبة إيداع = إصدار الرصيد (قيد حقيقي) — آخر خطوة بشرية قبل أن يصرف السيرفر أي رصيد
  Future<OpResult> adminReviewDepositClaim(String claimId, {required bool approve, String? note}) async {
    try {
      final res = await ApiClient.instance.post(Endpoints.adminDepositClaimReview, data: {
        'claimId': claimId,
        'approve': approve,
        if (note != null && note.isNotEmpty) 'note': note,
      });
      final entry = ServerResponse.str(res['entryNumber'] ?? ServerResponse.map(res, key: 'entry')['entryNumber']);
      bump();
      return OpResult(true, approve ? ('اعتمدت المطالبة — قُيد الرصيد${entry.isEmpty ? '' : ' (قيد $entry)'}') : 'رُفضت المطالبة', data: res);
    } on ApiException catch (e) {
      return OpResult(false, ServerErrors.message(e));
    } catch (e) {
      return OpResult(false, ServerErrors.message(e));
    }
  }

  /// طلبات الصرف (الإدارة)
  /// v16.3: نقطة جديدة — 404 يعيد قائمة فارغة مع الرسالة في lastServerNotice بدل استثناء يكسر FutureBuilder
  Future<List<Map<String, dynamic>>> adminFetchPayoutRequests({String kind = '', String status = 'ALL'}) async {
    try {
      final res = await ApiClient.instance.get(Endpoints.adminPayoutRequests, queryParameters: {
        if (kind.isNotEmpty) 'kind': kind,
        'status': status,
      });
      return ServerResponse.list(
        res,
        keys: const ['requests', 'items', 'list', 'data', 'results'],
        fromJson: ServerResponse.mapItem,
      );
    } catch (err) {
      _recordFetchFailure('adminFetchPayoutRequests', err);
      return const <Map<String, dynamic>>[];
    }
  }

  Future<OpResult> adminReviewPayoutRequest(String id, {required bool approve, String? note}) async {
    try {
      final res = await ApiClient.instance.post(Endpoints.adminPayoutRequestReview, data: {
        'id': id,
        'approve': approve,
        if (note != null && note.isNotEmpty) 'note': note,
      });
      final entry = ServerResponse.str(res['entryNumber']);
      bump();
      return OpResult(true, approve ? ('نُفذ الصرف${entry.isEmpty ? '' : ' — قيد $entry'}') : 'رُفض الطلب وأُعيد الرصيد المحجوز', data: res);
    } on ApiException catch (e) {
      return OpResult(false, ServerErrors.message(e));
    } catch (e) {
      return OpResult(false, ServerErrors.message(e));
    }
  }

  /// الرسوم المعلقة في 2107 لكل عملة — لا تُحوَّل للخزينة إلا بعد المطابقة والفحص
  Future<Map<String, dynamic>> adminFetchFeesHold() async {
    try {
      final res = await ApiClient.instance.get(Endpoints.adminFeesHold);
      return ServerResponse.map(res);
    } catch (err) {
      _recordFetchFailure('adminFetchFeesHold', err);
      if (err is ApiException && err.statusCode == 404) return _featureUnavailableMap();
      return _failedFetchMap(err);
    }
  }

  Future<OpResult> adminReleaseFees({required String currency, required String amount, String? note}) async {
    try {
      final res = await ApiClient.instance.post(Endpoints.adminFeesRelease, data: {
        'currency': currency,
        'amount': amount,
        if (note != null && note.isNotEmpty) 'note': note,
      });
      final entry = ServerResponse.str(res['entryNumber']);
      bump();
      return OpResult(true, 'حُوّلت الرسوم إلى الخزينة (من حساب الأمانة إلى الحساب التشغيلي)${entry.isEmpty ? '' : ' — قيد $entry'}', data: res);
    } on ApiException catch (e) {
      return OpResult(false, ServerErrors.message(e));
    } catch (e) {
      return OpResult(false, ServerErrors.message(e));
    }
  }

  // ============================================================
  // إدارة الوكلاء (للأدمن عبر الخادم)
  // ============================================================

  /// قائمة الوكلاء مع الجلبيات
  /// v16.3: تحليل دفاعي للقائمة + فشل بلا استثناء يكسر FutureBuilder
  Future<List<Map<String, dynamic>>> adminFetchAgents() async {
    try {
      final res = await ApiClient.instance.get(Endpoints.adminAgentList);
      return ServerResponse.list(
        res,
        keys: const ['agents', 'items', 'list', 'data', 'results'],
        fromJson: ServerResponse.mapItem,
      );
    } catch (err) {
      _recordFetchFailure('adminFetchAgents', err);
      return const <Map<String, dynamic>>[];
    }
  }

  /// إنشاء وكيل (حساب جديد أو ترقية قائم)
  Future<OpResult> adminCreateAgent({
    required String fullName,
    required String phone,
    required String password,
    required String countryCode,
    bool promoteExisting = false,
  }) async {
    try {
      final res = await ApiClient.instance.post(Endpoints.adminAgentCreate, data: {
        'fullName': fullName,
        'phone': phone,
        'password': password,
        'countryCode': countryCode,
        'promoteExisting': promoteExisting,
      });
      return OpResult(true, 'أُنشئ حساب الوكيل ومحفظته بثلاثة جيوب', data: res);
    } on ApiException catch (e) {
      return OpResult(false, ServerErrors.message(e));
    } catch (e) {
      return OpResult(false, ServerErrors.message(e));
    }
  }

  /// تفعيل/إيقاف بوابة وكيل
  Future<OpResult> adminToggleAgent(String userId, bool active) async {
    try {
      await ApiClient.instance.post(Endpoints.adminAgentToggle, data: {'userId': userId, 'agentActive': active});
      return OpResult(true, active ? 'فُعّل الوكيل' : 'أُوقف الوكيل');
    } on ApiException catch (e) {
      return OpResult(false, ServerErrors.message(e));
    } catch (e) {
      return OpResult(false, ServerErrors.message(e));
    }
  }

  /// تمويل جليبة وكيل (تسوية حقيقية — نقدي سلّمه للإدارة)
  Future<OpResult> adminFundAgent({
    required String agentWalletId,
    required String currency,
    required String amount,
    String? note,
  }) async {
    try {
      final res = await ApiClient.instance.post(Endpoints.adminAgentFund, data: {
        'agentWalletId': agentWalletId,
        'currency': currency,
        'amount': amount,
        if (note != null && note.isNotEmpty) 'note': note,
      });
      final entry = ServerResponse.str(res['entryNumber']);
      return OpResult(true, 'رُفعت الجليبة — قيد $entry', data: res);
    } on ApiException catch (e) {
      return OpResult(false, ServerErrors.message(e));
    } catch (e) {
      return OpResult(false, ServerErrors.message(e));
    }
  }

  /// اعتماد/رفض طلب تسوية وكيل
  Future<OpResult> adminResolveAgentSettlement(String settlementId, bool approve, {String? note}) async {
    try {
      final res = await ApiClient.instance.post(Endpoints.adminAgentSettleResolve, data: {
        'settlementId': settlementId,
        'approve': approve,
        if (note != null && note.isNotEmpty) 'note': note,
      });
      final entry = ServerResponse.str(res['entryNumber']);
      return OpResult(true, approve ? (entry.isEmpty ? 'رُفض الطلب' : 'نُفذت التسوية — قيد $entry') : 'رُفض الطلب');
    } on ApiException catch (e) {
      return OpResult(false, ServerErrors.message(e));
    } catch (e) {
      return OpResult(false, ServerErrors.message(e));
    }
  }

  /// طلبات الوكلاء + التسويات (مراقبة الإدارة)
  /// v16.3: تحليل دفاعي + فشل يعيد قائمتين فارغتين بدل استثناء
  Future<Map<String, List<Map<String, dynamic>>>> adminFetchAgentRequests() async {
    try {
      final res = await ApiClient.instance.get(Endpoints.adminAgentRequests);
      const keys = ['requests', 'items', 'list', 'data', 'results'];
      const keys2 = ['settlements', 'items', 'list', 'data', 'results'];
      return {
        'requests': ServerResponse.list(res, keys: keys, fromJson: ServerResponse.mapItem),
        'settlements': ServerResponse.list(res, keys: keys2, fromJson: ServerResponse.mapItem),
      };
    } catch (err) {
      _recordFetchFailure('adminFetchAgentRequests', err);
      return {'requests': const <Map<String, dynamic>>[], 'settlements': const <Map<String, dynamic>>[]};
    }
  }

  // ============================================================
  // حوكمة الجليبة v16 — تحكم الإدارة الكامل في شحن الوكلاء
  // ============================================================

  /// قائمة الوكلاء الكاملة: جلبيات + أمانة الوكلاء + ضوابط كل وكيل
  /// v16.3: فشل الجلب يعيد خريطة دفاعية برسالة عربية بدل استثناء
  Future<Map<String, dynamic>> adminFetchAgentsFull() async {
    try {
      final res = await ApiClient.instance.get(Endpoints.adminAgentList);
      return ServerResponse.map(res);
    } catch (err) {
      _recordFetchFailure('adminFetchAgentsFull', err);
      return _failedFetchMap(err);
    }
  }

  /// خصم إداري من جليبة وكيل — السبب إلزامي (عملة مرآة للتمويل)
  Future<OpResult> adminFundDeductAgent({
    required String agentWalletId,
    required String currency,
    required String amount,
    required String note,
  }) async {
    try {
      final res = await ApiClient.instance.post(Endpoints.adminAgentFundDeduct, data: {
        'agentWalletId': agentWalletId,
        'currency': currency,
        'amount': amount,
        'note': note,
      });
      final entry = ServerResponse.str(res['entryNumber']);
      return OpResult(true, 'خُصمت الجليبة — قيد $entry', data: res);
    } on ApiException catch (e) {
      return OpResult(false, ServerErrors.message(e));
    } catch (e) {
      return OpResult(false, ServerErrors.message(e));
    }
  }

  /// قراءة ضوابط وكيل (سقوف وصلاحيات) — null إن لم تُسجل بعد
  /// v16.3: تحليل متسامح — أي شكل غريب يعامل ك«بلا ضوابط» لا استثناء
  Future<Map<String, dynamic>?> adminFetchAgentControls(String userId) async {
    try {
      final res = await ApiClient.instance.get(Endpoints.adminAgentControls, queryParameters: {'userId': userId});
      final m = ServerResponse.map(res, key: 'controls');
      // إن لم يوجد مفتاح controls يعيد map الجسم كله — نميّز الحالة الأصلية (بلا ضوابط)
      if (res['controls'] == null) return null;
      return m;
    } catch (_) {
      return null;
    }
  }

  /// حفظ ضوابط وكيل — الفرض الفعلي في محرك الخادم
  Future<OpResult> adminSaveAgentControls({
    required String userId,
    String? floatCap,
    String? maxFeedPerTx,
    String? dailyFeedCap,
    required bool canFeed,
    required bool canRefund,
    required bool canRequestSettle,
  }) async {
    try {
      await ApiClient.instance.post(Endpoints.adminAgentControls, data: {
        'userId': userId,
        'floatCap': floatCap ?? '',
        'maxFeedPerTx': maxFeedPerTx ?? '',
        'dailyFeedCap': dailyFeedCap ?? '',
        'canFeed': canFeed,
        'canRefund': canRefund,
        'canRequestSettle': canRequestSettle,
      });
      return OpResult(true, 'حُفظت الضوابط — الفرض فعّال فوراً في محرك الخادم');
    } on ApiException catch (e) {
      return OpResult(false, ServerErrors.message(e));
    } catch (e) {
      return OpResult(false, ServerErrors.message(e));
    }
  }

  /// سجل الوكيل الكامل: قيود + تسويات + أرصدة الجيوب
  /// v16.3: فشل الجلب يعيد خريطة دفاعية برسالة عربية بدل استثناء
  Future<Map<String, dynamic>> adminFetchAgentHistory(String walletId) async {
    try {
      final res = await ApiClient.instance.get(Endpoints.adminAgentHistory, queryParameters: {'walletId': walletId});
      return ServerResponse.map(res);
    } catch (err) {
      _recordFetchFailure('adminFetchAgentHistory', err);
      return _failedFetchMap(err);
    }
  }

  // ============================================================
  // إعدادات وحدود النظام عبر الخادم (v16 — نهاية الإعدادات الشبحية)
  // ============================================================

  /// قراءة إعدادات النظام من الخادم (قاعدة الحقيقة الوحيدة)
  /// v16.3: تحليل دفاعي للقائمة + فشل بلا استثناء
  Future<List<Map<String, dynamic>>> adminFetchServerSettings() async {
    try {
      final res = await ApiClient.instance.get(Endpoints.adminSettings);
      return ServerResponse.list(
        res,
        keys: const ['settings', 'items', 'list', 'data', 'results'],
        fromJson: ServerResponse.mapItem,
      );
    } catch (err) {
      _recordFetchFailure('adminFetchServerSettings', err);
      return const <Map<String, dynamic>>[];
    }
  }

  /// حفظ إعداد على الخادم — يُسجل في التدقيق ويُطبق فوراً على كل الأجهزة
  Future<OpResult> adminSetServerSetting(String key, String value) async {
    try {
      await ApiClient.instance.post(Endpoints.adminSettingsSet, data: {'key': key, 'value': value});
      return OpResult(true, 'حُفظ الإعداد على الخادم وسُجل في التدقيق');
    } on ApiException catch (e) {
      return OpResult(false, ServerErrors.message(e));
    } catch (e) {
      return OpResult(false, ServerErrors.message(e));
    }
  }

  /// قواعد الحدود التشغيلية من الخادم
  /// v16.3: تحليل دفاعي للقائمة + فشل بلا استثناء
  Future<List<Map<String, dynamic>>> adminFetchServerLimits() async {
    try {
      final res = await ApiClient.instance.get(Endpoints.adminLimits);
      return ServerResponse.list(
        res,
        keys: const ['rules', 'items', 'list', 'data', 'results'],
        fromJson: ServerResponse.mapItem,
      );
    } catch (err) {
      _recordFetchFailure('adminFetchServerLimits', err);
      return const <Map<String, dynamic>>[];
    }
  }

  /// تحديث قاعدة حد تشغيلي على الخادم
  Future<OpResult> adminUpdateServerLimit({
    required String id,
    required String maxAmountUsd,
    String? minAmountUsd,
    required bool active,
  }) async {
    try {
      await ApiClient.instance.post(Endpoints.adminLimitUpdate, data: {
        'id': id,
        'maxAmountUsd': maxAmountUsd,
        if (minAmountUsd != null && minAmountUsd.isNotEmpty) 'minAmountUsd': minAmountUsd,
        'active': active,
      });
      return OpResult(true, 'حُدّثت قاعدة الحد على الخادم وسُجلت في التدقيق');
    } on ApiException catch (e) {
      return OpResult(false, ServerErrors.message(e));
    } catch (e) {
      return OpResult(false, ServerErrors.message(e));
    }
  }

  // ============================================================
  // كلمة المرور + التوثيق + مراجعة الانضمام/الغرف + الإشعارات
  // القاعدة: الخادم أولاً؛ السقوط المحلي فقط عند انقطاع الاتصال (statusCode == null)
  // — رفض الخادم (400/401/403/404/409/429) يُعرض سببه ولا يُكلَّل بنجاح محلي زائف.
  // ============================================================

  /// هل الخطأ «انقطاع اتصال» فقط؟ (شرط السقوط المحلي المشترك)
  static bool _isNetworkFailure(ApiException e) => e.statusCode == null;

  /// للمراجعة على عناصر قد تكون محلية فقط (معرّف رقمي من SQLite لا يعرفه الخادم):
  /// انقطاع اتصال أو 404 من الخادم — كلاهما يعني «عالج محلياً». أما 400/403/409
  /// فقرار صريح من الخادم يُعرض كما هو.
  static bool _mayFallbackLocal(ApiException e, String id) =>
      e.statusCode == null || (e.statusCode == 404 && int.tryParse(id) != null);

  Future<OpResult> changePassword({required String currentPassword, required String newPassword}) async {
    if (newPassword.length < 8) return OpResult(false, 'كلمة المرور الجديدة يجب أن تكون 8 أحرف على الأقل');
    var serverDone = false;
    try {
      await ApiClient.instance.post(Endpoints.changePassword, data: {'currentPassword': currentPassword, 'newPassword': newPassword});
      serverDone = true;
    } on ApiException catch (e) {
      if (!_isNetworkFailure(e)) return OpResult(false, ServerErrors.message(e));
    } catch (_) {}
    // المحرك المحلي أيضاً حتى يعمل الدخول الأوفلاين بالكلمة الجديدة
    if (me != null) {
      try {
        final r = await eng.changePassword(userId: me!.id, currentPassword: currentPassword, newPassword: newPassword);
        if (!r.ok && !serverDone) return r;
      } catch (_) {}
    }
    return OpResult(true, serverDone ? 'تم تغيير كلمة المرور بنجاح' : 'تم تغيير كلمة المرور على هذا الجهاز (سيُطبَّق على الحساب السحابي عند الاتصال)');
  }

  Future<OpResult> submitKyc(String? documentRef,
      {String? documentType, String? documentNumber, String? selfieRef, String? frontRef, String? backRef, String? fullName}) async {
    final docRef = (documentRef ?? '').trim();
    // REQ العميل 30/11: بطاقة/جواز/رخصة + سيلفي للتحقق الحيوي
    // v16.9.2 (نمط المحافظ اليمنية): صور المستند أمامي/خلفي + الاسم كما في المستند
    final docNo = (documentNumber ?? '').trim();
    final selfie = (selfieRef ?? '').trim();
    final front = (frontRef ?? '').trim();
    final back = (backRef ?? '').trim();
    final name = (fullName ?? '').trim();
    if (docRef.isEmpty && docNo.isEmpty) return OpResult(false, 'أدخل رقم المستند أولاً');
    if (documentType != null && selfie.isEmpty) return OpResult(false, 'صورة السيلفي إلزامية للتحقق الحيوي');
    final baseData = <String, dynamic>{
      if (docRef.isNotEmpty) 'documentRef': docRef,
      if (documentType != null) 'documentType': documentType,
      if (docNo.isNotEmpty) 'documentNumber': docNo,
      if (selfie.isNotEmpty) 'selfieRef': selfie,
    };
    // حقول صور المستند والاسم — قد لا يدعمها الخادم بعد، يُعاد الإرسال بدونها عند رفض التحقق
    final extraData = <String, dynamic>{
      if (front.isNotEmpty) 'frontRef': front,
      if (back.isNotEmpty) 'backRef': back,
      if (name.isNotEmpty) 'fullName': name,
    };
    var serverDone = false;
    try {
      await ApiClient.instance.post(Endpoints.kycSubmit, data: {...baseData, ...extraData});
      serverDone = true;
    } on ApiException catch (e) {
      if (!_isNetworkFailure(e) && extraData.isNotEmpty) {
        // الخادم قد يرفض حقولاً إضافية — أعد الإرسال بالمفاتيح المعروفة فقط
        try {
          await ApiClient.instance.post(Endpoints.kycSubmit, data: baseData);
          serverDone = true;
        } on ApiException catch (e2) {
          if (!_isNetworkFailure(e2)) return OpResult(false, ServerErrors.message(e2));
        } catch (_) {}
      } else if (!_isNetworkFailure(e)) {
        return OpResult(false, ServerErrors.message(e));
      }
    } catch (_) {}
    if (me != null) {
      try {
        // مرجع محلي غني — الإدارة المحلية ترى ما المرفق في الطلب
        final rich = StringBuffer();
        rich.write(docRef.isNotEmpty ? docRef : (documentType != null ? '$documentType:$docNo' : docNo));
        if (name.isNotEmpty) rich.write(' • الاسم كما في المستند: $name');
        final imgs = <String>[];
        if (front.isNotEmpty) imgs.add('أمامي ✓');
        if (back.isNotEmpty) imgs.add('خلفي ✓');
        if (selfie.isNotEmpty) imgs.add('سيلفي حيوية ✓');
        if (imgs.isNotEmpty) rich.write(' • المرفقات: ${imgs.join('، ')}');
        final r = await repo.submitKyc(userId: me!.id, documentRef: rich.toString());
        if (!r.ok && !serverDone) return OpResult(r.ok, r.message);
      } catch (_) {}
    }
    if (serverDone) await refresh();
    notifyListeners();
    return OpResult(true, serverDone ? 'أُرسل طلب التوثيق إلى الإدارة' : 'حُفظ طلب التوثيق محلياً — سيُرسل عند الاتصال بالخادم');
  }

  /// قائمة طلبات التوثيق (الإدارة) — الخادم أولاً ثم الجهاز
  Future<List<Map<String, dynamic>>> adminFetchKycQueue() async {
    try {
      final res = await ApiClient.instance.get(Endpoints.adminKycQueue);
      final users = ((res['users'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      if (users.isNotEmpty) return users;
    } catch (_) {}
    final local = await repo.kycQueue();
    return local
        .map((u) => <String, dynamic>{
              'id': u.id.toString(),
              'fullName': u.name,
              'phone': u.phone,
              'country': u.country,
              'documentRef': u.kycDocumentRef ?? '',
              'submittedAt': u.kycSubmittedAt ?? '',
              'local': true,
            })
        .toList();
  }

  Future<OpResult> adminReviewKyc({required String userId, required bool approve, String? reason}) async {
    try {
      await ApiClient.instance.post(Endpoints.adminKycReview, data: {
        'userId': userId,
        'approve': approve,
        if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
      });
      final localId = int.tryParse(userId);
      if (localId != null) {
        try {
          await repo.reviewKyc(userId: localId, approve: approve, reason: reason, adminId: me?.id ?? 0);
        } catch (_) {}
      }
      return OpResult(true, approve ? 'تم توثيق الحساب' : 'تم رفض التوثيق');
    } on ApiException catch (e) {
      if (!_mayFallbackLocal(e, userId)) return OpResult(false, ServerErrors.message(e));
    } catch (_) {}
    final localId = int.tryParse(userId);
    if (localId != null) {
      final r = await repo.reviewKyc(userId: localId, approve: approve, reason: reason, adminId: me?.id ?? 0);
      return OpResult(r.ok, r.message);
    }
    return OpResult(false, 'تعذر الاتصال بالخادم');
  }

  /// طلبات الانضمام (الإدارة) — الخادم أولاً ثم الجهاز. الطلبات القادمة من
  /// /join/submit على أجهزة أخرى لم تكن تظهر للإدارة أبداً قبل هذا الجسر.
  Future<List<Map<String, dynamic>>> adminFetchJoinRequests({String? status}) async {
    try {
      final res = await ApiClient.instance.get(Endpoints.adminJoinList, queryParameters: status != null ? {'status': status} : null);
      final reqs = ((res['requests'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      if (reqs.isNotEmpty) return reqs;
    } catch (_) {}
    final local = await repo.allJoinRequests(status: status);
    return local
        .map((r) => <String, dynamic>{
              'id': r.id.toString(),
              'bizName': r.bizName,
              'topCategory': r.topCategory,
              'activityType': r.activityType,
              'city': r.city,
              'street': r.street,
              'mapCoords': r.mapCoords,
              'applicantName': r.applicantName,
              'phone': r.phone,
              'username': r.username,
              'licenseImageRef': r.licenseImageRef,
              'status': r.status,
              'reviewNote': r.reviewNote,
              'createdAt': r.createdAt,
              'resolvedAt': r.resolvedAt,
              'local': true,
            })
        .toList();
  }

  Future<OpResult> adminResolveJoin({required String requestId, required bool approve, String? note}) async {
    try {
      await ApiClient.instance.post(
        approve ? Endpoints.adminJoinApprove : Endpoints.adminJoinReject,
        data: {'requestId': requestId, if (note != null && note.trim().isNotEmpty) 'note': note.trim()},
      );
      final localId = int.tryParse(requestId);
      if (localId != null) {
        try {
          await repo.resolveJoinRequest(requestId: localId, approve: approve, adminId: me?.id ?? 0, note: note);
        } catch (_) {}
      }
      return OpResult(true, approve ? 'تم اعتماد الطلب وإنشاء المتجر' : 'تم رفض الطلب');
    } on ApiException catch (e) {
      if (!_mayFallbackLocal(e, requestId)) return OpResult(false, ServerErrors.message(e));
    } catch (_) {}
    final localId = int.tryParse(requestId);
    if (localId != null) {
      final r = await repo.resolveJoinRequest(requestId: localId, approve: approve, adminId: me?.id ?? 0, note: note);
      return OpResult(r.ok, r.message);
    }
    return OpResult(false, 'تعذر الاتصال بالخادم');
  }

  /// الغرف (الإدارة) — الخادم يقبل POST فقط في registry-list
  Future<List<Map<String, dynamic>>> adminFetchRegistry({String? kind, String? status}) async {
    try {
      final res = await ApiClient.instance.post(Endpoints.adminRegistryList, data: {
        if (kind != null && kind.isNotEmpty) 'kind': kind,
        if (status != null && status.isNotEmpty) 'status': status,
      });
      return ((res['registrations'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } catch (_) {
      return [];
    }
  }

  /// تعليم إشعار واحد مقروءاً — محلياً + الخادم إن كان من الخادم
  Future<void> markNotificationRead(NotificationRow n) async {
    if (n.read == 1 || me == null) return;
    try {
      final serverId = await repo.markRead(me!.id, n.id);
      if (serverId != null && serverId.isNotEmpty) {
        try {
          await ApiClient.instance.post(Endpoints.notifyRead, data: {'id': serverId});
        } catch (_) {}
      }
      unread = await repo.unreadCount(me!.id);
      notifyListeners();
    } catch (_) {}
  }

  /// عدّاد تغيّر البيانات محلياً/على الخادم — يُزاد **متزامناً** في bump() فوراً
  /// (v16.46.5): شاشات المذكرة A2ZMemoFuture تعيد التحميل معه، أما serverGeneration
  /// فلا يزاد إلا بعد اكتمال refresh() المتزامن — في الاختبارات (بلا خادم) لا
  /// يكتمل أبداً فتبقى شاشة نقطة البيع على وردية قديمة (اختبار P02).
  int dataVersion = 0;

  void bump() {
    dataVersion++;
    refresh();
    notifyListeners();
  }

  // ============================================================
  // v16.46.5 (ADMIN-OVERVIEW-SERVER-FIRST) — مركز القيادة: أرقام الخادم
  // توجيه المالك: «ما يجب التحقق من الخادم يجب التحقق من الخادم» — كان مركز
  // القيادة يبني KPIs الرقابة من sqlite الجهاز فحسب (QA r2: 13 مستخدماً
  // محلياً مقابل 9 على الخادم). الآن: GET /admin/overview هو مصدر الأرقام
  // عند الاتصال، وقاعدة الجهاز احتياط عند غيابه (403/404/أوفلاين → null).
  // حدود هذه الدورة (دين موثق): بطاقات الأرقام فقط — المستخدمون/المتاجر/
  // الطلبات/القيود + مجموعات KYC + حجم اليوم. القوائم والتنقل التفصيلي
  // (آخر القيود، الفحوص الرقابية الثمانية، حالة التوقف) يبقى من قاعدة
  // الجهاز؛ ترحيله للخادم دورة منفصلة (انظر parseAdminOverviewServerKpis).
  // ============================================================

  /// آخر استجابة /admin/overview ناجحة (خام كما جاءت من الخادم) — كاش قصير
  /// لأن الاستطلاع الدوري (كل 25 ث) يعيد تنفيذ محمّل اللوحة مع كل جيل مزامنة.
  Map<String, dynamic>? _adminOverviewCache;

  /// لحظة آخر جلب ناجح — بعدها بنافذة الصلاحية يُعاد الجلب لا إعادة الاستخدام.
  DateTime _adminOverviewCacheAt = DateTime.fromMillisecondsSinceEpoch(0);

  /// نافذة صلاحية كاش KPIs (~30 ث) — أقصر قليلاً من الاستطلاع حتى يظل رقم
  /// الخادم طازجاً دون طلب جديد مع كل جيل مزامنة متتالٍ.
  static const Duration _adminOverviewStaleAfter = Duration(seconds: 30);

  /// KPI مركز القيادة من الخادم (raw) مع كاش ~30 ث:
  ///  - بلا جلسة أو خادم غير متاح → null فوراً (كما يحرس _syncServerOrdersFromApi).
  ///  - 403 (ليست صلاحية أدمن) / 404 (خادم قديم بلا نقطة overview) → null بهدوء.
  ///  - فشل اتصال آخر → null ويُسجل السبب في lastServerNotice (نمط دوال الجلب).
  /// الواجهة (admin_overview_view) تسقط عند null لأرقام قاعدة الجهاز بشارة
  /// «بيانات محلية» — لا شيء يُكسر في الوضع المحلي.
  Future<Map<String, dynamic>?> fetchAdminOverview({bool force = false}) async {
    if (me == null) {
      _adminOverviewCache = null; // بلا جلسة: لا كاش أدمن يُترك بعد الخروج
      return null;
    }
    if (!serverOnline) return null;
    if (!force && _adminOverviewCache != null && DateTime.now().difference(_adminOverviewCacheAt) < _adminOverviewStaleAfter) {
      return _adminOverviewCache;
    }
    try {
      final res = await ApiClient.instance.get(Endpoints.adminOverview);
      _adminOverviewCache = res;
      _adminOverviewCacheAt = DateTime.now();
      return res;
    } on ApiException catch (e) {
      // 403: حساب بلا صلاحية أدمن · 404: خادم قبل إضافة overview — حالة
      // متوقعة لا تُسجل إزعاجاً؛ في الحالتين تعمل اللوحة بأرقام الجهاز.
      if (e.statusCode == 403 || e.statusCode == 404) return null;
      _recordFetchFailure('fetchAdminOverview', e);
      return null;
    } catch (err) {
      _recordFetchFailure('fetchAdminOverview', err);
      return null;
    }
  }
}

// ============================================================
// v16.46.5 (ADMIN-OVERVIEW-SERVER-FIRST) — تحليل KPIs الخادم (دوال نقية)
// الحقول حرفياً كما يعيدها معالج الخادم (src/app/api/admin/[action]/route.ts
// · action 'overview' — ok() يبسط البيانات في أعلى الجسم):
//   usersTotal · usersNewToday · kyc{PENDING,SUBMITTED,VERIFIED,REJECTED} ·
//   storesTotal · storesActive · ordersToday · ordersTotal · entriesToday ·
//   entriesTotal · todayVolumeUsd(نص toFixed(2)) · lastEntry · recentEntries ·
//   checks · systemHalted · haltReason
// لا حالة ولا شبكة هنا — قابلة للاختبار مباشرة
// (test/admin_overview_server_v16_46_5_test.dart).
// ============================================================

/// أرقام KPI مركز القيادة كما يبعدها الخادم — الحقيقة الرقابية عند الاتصال.
/// kyc == null يعني أن الخادم لم يبعدها فيُبقى توزيع الجهاز عند الدمج.
class AdminOverviewServerKpis {
  final int usersTotal;
  final int usersNewToday;
  final Map<String, int>? kyc;
  final int storesTotal;
  final int storesActive;
  final int ordersToday;
  final int ordersTotal;
  final int entriesToday;
  final int entriesTotal;
  final double todayVolumeUsd;

  const AdminOverviewServerKpis({
    required this.usersTotal,
    required this.usersNewToday,
    this.kyc,
    required this.storesTotal,
    required this.storesActive,
    required this.ordersToday,
    required this.ordersTotal,
    required this.entriesToday,
    required this.entriesTotal,
    required this.todayVolumeUsd,
  });
}

/// تحليل دفاعي لاستجابة /admin/overview (نمط v16.3: بلا استثناءات):
///  - null (أوفلاين/403/404) أو بلا الأرقام الأساسية → null = استخدم أرقام الجهاز.
///  - «todayVolumeUsd» نص رقمي على الخادم (toFixed) ويُقبل رقماً كذلك.
AdminOverviewServerKpis? parseAdminOverviewServerKpis(Map<String, dynamic>? res) {
  if (res == null) return null;
  final usersTotal = ServerResponse.numv(res['usersTotal'])?.toInt();
  final storesTotal = ServerResponse.numv(res['storesTotal'])?.toInt();
  final ordersTotal = ServerResponse.numv(res['ordersTotal'])?.toInt();
  final entriesTotal = ServerResponse.numv(res['entriesTotal'])?.toInt();
  // الأركان الأربعة: غياب أي منها يعني استجابة ليست نظرة عامة صالحة
  if (usersTotal == null || storesTotal == null || ordersTotal == null || entriesTotal == null) {
    return null;
  }
  Map<String, int>? kyc;
  final rawKyc = res['kyc'];
  if (rawKyc is Map) {
    kyc = <String, int>{
      for (final e in rawKyc.entries) e.key.toString(): ServerResponse.numv(e.value)?.toInt() ?? 0,
    };
  }
  return AdminOverviewServerKpis(
    usersTotal: usersTotal,
    usersNewToday: ServerResponse.numv(res['usersNewToday'])?.toInt() ?? 0,
    kyc: kyc,
    storesTotal: storesTotal,
    storesActive: ServerResponse.numv(res['storesActive'])?.toInt() ?? 0,
    ordersToday: ServerResponse.numv(res['ordersToday'])?.toInt() ?? 0,
    ordersTotal: ordersTotal,
    entriesToday: ServerResponse.numv(res['entriesToday'])?.toInt() ?? 0,
    entriesTotal: entriesTotal,
    todayVolumeUsd: ServerResponse.numv(res['todayVolumeUsd'])?.toDouble() ?? 0.0,
  );
}

/// دمج أرقام الخادم فوق بيانات الجهاز لمركز القيادة:
///  - server == null → local كما هو حرفياً (الوضع المحلي/فشل الجلب).
///  - server != null → بطاقات الأرقام من الخادم؛ القوائم والفحوص الثمانية
///    وحالة التوقف تبقى من local (دين الدورة: الترحيل لاحقاً).
AdminOverviewData applyServerOverviewKpis(AdminOverviewData local, AdminOverviewServerKpis? server) {
  if (server == null) return local;
  return AdminOverviewData(
    usersTotal: server.usersTotal,
    usersNewToday: server.usersNewToday,
    kyc: server.kyc ?? local.kyc,
    storesTotal: server.storesTotal,
    storesActive: server.storesActive,
    ordersToday: server.ordersToday,
    ordersTotal: server.ordersTotal,
    entriesToday: server.entriesToday,
    entriesTotal: server.entriesTotal,
    todayVolumeUsd: server.todayVolumeUsd,
    lastEntry: local.lastEntry,
    recentEntries: local.recentEntries,
    checks: local.checks,
    systemHalted: local.systemHalted,
    haltReason: local.haltReason,
  );
}
