// ============================================================
// A2Z HORIZON — العملات الرئيسية: تخصيص وتفعيل منفصلان (v16.9.7 — REQ العميل)
// «هاذيلا مفروض يكونين منفصلات»:
//  1) تخصيص العملات الرئيسية = أي عملات موجودة في محفظتك — تخصص عملة
//     واحدة فقط وتترك البقية فارغة عادي، وتضيف عملات جديدة متى شئت
//     (مثال: تخصص «ريال يمني قديم» فقط)
//  2) تفعيل العملات الرئيسية = من عملاتك المخصصة تختار أيها يُستخدم
//     للدفع منه (مثال: مخصص قديم + جديد + دولار وتفعل الدفع من الدولار
//     أو السعودي)
// التخزين محلي SharedPreferences بنمط JSON كما في CurrencyPrefs.
// الاسم/الرمز المعروض يتكامل مع CurrencyPrefs ليتطبق على كل المبالغ.
// ============================================================
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

/// عملة رئيسية مخصصة في محفظة المستخدم
class MainCurrency {
  final String code;
  final String? customName; // اسم معروض مخصص (اختياري — null = الرسمي)
  final String? customSymbol; // رمز معروض مخصص (اختياري — null = الرسمي)
  final bool activeForPayment; // مفعّلة للدفع منها (تفعيل العملات)

  const MainCurrency({
    required this.code,
    this.customName,
    this.customSymbol,
    this.activeForPayment = false,
  });

  MainCurrency copyWith({String? customName, String? customSymbol, bool? activeForPayment}) => MainCurrency(
        code: code,
        customName: customName,
        customSymbol: customSymbol,
        activeForPayment: activeForPayment ?? this.activeForPayment,
      );

  Map<String, Object> toMap() => {
        'code': code,
        if (customName != null && customName!.trim().isNotEmpty) 'name': customName!.trim(),
        if (customSymbol != null && customSymbol!.trim().isNotEmpty) 'symbol': customSymbol!.trim(),
        'active': activeForPayment,
      };

  static MainCurrency fromMap(Map m) => MainCurrency(
        code: (m['code'] ?? '').toString(),
        customName: m['name']?.toString(),
        customSymbol: m['symbol']?.toString(),
        activeForPayment: (m['active'] ?? false) == true,
      );
}

/// كتالوج العملات المتاحة للتخصيص — يظهر في صفحة «العملات الرئيسية»
class MainCurrencyCatalog {
  MainCurrencyCatalog._();

  static const entries = <({String code, String name, String flag})>[
    (code: 'YER', name: 'ريال يمني قديم', flag: '🇾🇪'),
    (code: 'YER-N', name: 'ريال يمني جديد', flag: '🇾🇪'),
    (code: 'SAR', name: 'ريال سعودي', flag: '🇸🇦'),
    (code: 'USD', name: 'دولار أمريكي', flag: '🇺🇸'),
    (code: 'AED', name: 'درهم إماراتي', flag: '🇦🇪'),
    (code: 'KWD', name: 'دينار كويتي', flag: '🇰🇼'),
    (code: 'EGP', name: 'جنيه مصري', flag: '🇪🇬'),
  ];

  static ({String code, String name, String flag}) entryOf(String code) =>
      entries.firstWhere((e) => e.code == code, orElse: () => (code: code, name: code, flag: '🏳️'));

  static String nameOf(String code) => entryOf(code).name;
  static String flagOf(String code) => entryOf(code).flag;
}

class WalletCurrencyPrefs {
  WalletCurrencyPrefs._();

  static const String _storeKey = 'a2z_main_currencies_v1';

  /// العملات الرئيسية المخصصة بترتيبها — قد تكون واحدة فقط والبقية فارغة
  static List<MainCurrency> _items = _defaults();
  static bool _loaded = false;

  static List<MainCurrency> _defaults() => const [
        MainCurrency(code: 'YER', activeForPayment: true),
        MainCurrency(code: 'SAR', activeForPayment: true),
        MainCurrency(code: 'USD', activeForPayment: true),
      ];

  /// تحميل التخصيص المحفوظ — يُستدعى في bootstrap قبل أي عرض للمبالغ
  static Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_storeKey);
      if (raw == null || raw.isEmpty) {
        _loaded = true;
        return;
      }
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      final list = decoded['items'];
      if (list is! List) return;
      final items = <MainCurrency>[];
      for (final e in list) {
        if (e is! Map) continue;
        final mc = MainCurrency.fromMap(e);
        if (mc.code.isNotEmpty) items.add(mc);
      }
      _items = items;
      _loaded = true;
    } catch (_) {
      _loaded = true;
    }
  }

  static bool get isLoaded => _loaded;

  /// العملات المخصصة (تخصيص العملات الرئيسية)
  static List<MainCurrency> get items => List.unmodifiable(_items);

  /// أكواد العملات المخصصة بترتيبها
  static List<String> get assignedCodes => [for (final i in _items) i.code];

  /// أكواد العملات المفعّلة للدفع منها (تفعيل العملات الرئيسية)
  static List<String> get activeCodes => [for (final i in _items) if (i.activeForPayment) i.code];

  static bool isAssigned(String code) => _items.any((i) => i.code == code);
  static bool isActive(String code) => _items.any((i) => i.code == code && i.activeForPayment);

  static MainCurrency? itemOf(String code) {
    for (final i in _items) {
      if (i.code == code) return i;
    }
    return null;
  }

  /// (تخصيص) إضافة عملة رئيسية جديدة — تُفعّل للدفع افتراضياً
  /// v16.9.13 (REQ العميل «يجب ان استطيع اضافة اي عمله اكتبها مثلا»):
  /// تدعم عملة مخصصة بالكامل — كود حر + اسم ورمز مكتوبان من المستخدم
  static Future<void> assign(
    String code, {
    bool activeForPayment = true,
    String? customName,
    String? customSymbol,
  }) async {
    if (isAssigned(code)) return;
    _items = [
      ..._items,
      MainCurrency(
        code: code,
        customName: customName,
        customSymbol: customSymbol,
        activeForPayment: activeForPayment,
      ),
    ];
    await _persist();
  }

  /// (تخصيص) إزالة عملة — تُلغى تفعيلتها معها
  static Future<void> unassign(String code) async {
    _items = [for (final i in _items) if (i.code != code) i];
    await _persist();
  }

  /// (تخصيص) تحديث الاسم/الرمز المخصص — الفارغ يعيد الرسمي
  static Future<void> updateCustom(String code, {String? customName, String? customSymbol}) async {
    _items = [
      for (final i in _items)
        if (i.code == code)
          i.copyWith(customName: customName, customSymbol: customSymbol)
        else
          i,
    ];
    await _persist();
  }

  /// (تفعيل) تفعيل/إلغاء تفعيل الدفع من عملة مخصصة
  static Future<void> setActive(String code, bool active) async {
    _items = [
      for (final i in _items)
        if (i.code == code) i.copyWith(activeForPayment: active) else i,
    ];
    await _persist();
  }

  static Future<void> _persist() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_storeKey, jsonEncode({
        'items': [for (final i in _items) i.toMap()],
      }));
    } catch (_) {}
  }

  /// تصفية قوائم العملات حسب تخصيص المستخدم:
  /// يوجد تخصيص → تعيد المخصص فقط (المفعّلة أولاً ثم البقية بترتيبها).
  /// لا يوجد تخصيص → تعيد القائمة الأصلية كما هي.
  static List<String> filterAssignedOrAll(List<String> base, {bool activeFirst = false}) {
    if (_items.isEmpty) return base;
    final assigned = [for (final c in base) if (isAssigned(c)) c];
    if (!activeFirst) return assigned;
    final act = [for (final c in assigned) if (isActive(c)) c];
    final rest = [for (final c in assigned) if (!isActive(c)) c];
    return [...act, ...rest];
  }

  /// هل العملة مسموح الدفع منها؟ (بدون تخصيص = الكل مسموح كالسابق)
  static bool payable(String code) {
    if (_items.isEmpty) return true;
    final item = itemOf(code);
    if (item == null) return false;
    return item.activeForPayment;
  }

  /// إعادة الافتراضي (الثلاث العملات الرسمية مفعّلة)
  static Future<void> resetToDefaults() async {
    _items = _defaults();
    await _persist();
  }
}
