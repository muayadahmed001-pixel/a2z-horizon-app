// ============================================================
// A2Z HORIZON — طرق البيع الست (من الملف المرجعي المعتمد)
// مطاعم وكافيهات • بالكيلو أو السعر • مقاسات وألوان •
// بالمتر والسعر • باللتر والسعر • بالقطعة والعبوة
//
// تُخزَّن بيانات الطريقة داخل attributesJson تحت المفتاح «_meth»
// (توافق كامل مع قاعدة البيانات والمزامنة دون أعمدة جديدة).
// جميع المبالغ بالوحدات الصغرى (فلس) مثل بقية التطبيق.
// ============================================================
import 'dart:convert';

import '../data/models.dart';

class SaleMethod {
  final String id;
  final String name;
  final String shortName;
  final String summary;
  final String defaultUnit;
  final String pricingMode; // food / measured / variants / unit_multi
  final String? calcType; // weight / meter / liter
  final String? amountUnitName;
  final String? prepLabel;
  final List<String> units;
  final List<int> quickAmounts; // بالريال (أرقام صحيحة)
  final List<String> prepOptions;
  final List<String> sections;
  final List<String> keywords;

  const SaleMethod({
    required this.id,
    required this.name,
    required this.shortName,
    required this.summary,
    required this.defaultUnit,
    required this.pricingMode,
    this.calcType,
    this.amountUnitName,
    this.prepLabel,
    this.units = const [],
    this.quickAmounts = const [],
    this.prepOptions = const [],
    this.sections = const [],
    this.keywords = const [],
  });

  bool get isFood => pricingMode == 'food';
  bool get isMeasured => pricingMode == 'measured';
  bool get isVariants => pricingMode == 'variants';
  bool get isUnitMulti => pricingMode == 'unit_multi';
  bool get isWeight => isMeasured && calcType == 'weight';
}

const List<SaleMethod> kSaleMethods = [
  SaleMethod(
    id: 'food_cafe',
    name: 'طريقة إدخال المطاعم والكافيتريات (بدون كيلو)',
    shortName: 'مطاعم ووجبات',
    summary:
        'وجبات، بروست، مشويات، مشروبات، حلويات ومخبوزات — البيع بالنفر أو النص أو الربع أو الحبة مع الإضافات فقط (بدون كيلو نهائياً).',
    defaultUnit: 'نفر',
    pricingMode: 'food',
    prepOptions: ['بدون إضافات', 'حار', 'بدون بصل', 'سادة'],
    sections: [
      'وجبات سريعة',
      'مشويات',
      'بحريات',
      'مكرونة وباستا',
      'بيتزا ومعجنات',
      'أرز وأطباق رئيسية',
      'مقبلات وسلطات',
      'حلويات وآيسكريم',
      'مقاهي ومخبوزات',
    ],
    keywords: [
      'مطعم',
      'بروست',
      'باستا',
      'مكرونة',
      'شاورما',
      'كباب',
      'بيتزا',
      'فحسة',
      'سلتة',
      'زربيان',
      'مقلوبة',
      'عريكة',
      'كنافة',
      'تورتة',
      'كيك',
      'آيسكريم',
      'ايسكريم',
      'معصوب',
      'سمبوسة',
      'حنيذ',
      'شواية',
      'قهوة',
      'ساندوتش',
      'خبز',
      'فطور',
      'رز',
      'دجاج',
      'لحم مشوي',
      'شاي',
      'حلوى',
    ],
  ),
  SaleMethod(
    id: 'weight_price',
    name: 'طريقة إدخال بالكيلو أو بالسعر',
    shortName: 'بالكيلو أو السعر',
    summary:
        'للحوم، المفروم والدقة، الأسماك، الفواكه، الخضروات، الأجبان، البهارات والمكسرات — البيع بالوزن أو بالمبلغ أو بالاثنين معاً مع حد أدنى.',
    defaultUnit: 'كيلو',
    pricingMode: 'measured',
    calcType: 'weight',
    amountUnitName: 'كيلو',
    units: [
      'كيلو',
      'نص كيلو',
      'ربع كيلو',
      '500 جم',
      '250 جم',
      '100 جم',
      '50 جم',
    ],
    quickAmounts: [500, 1000, 2000, 3000, 5000],
    prepLabel: 'خيارات التجهيز أو التقطيع (اختياري)',
    prepOptions: ['تنظيف وتجهيز', 'تقطيع عادي', 'شرائح', 'مفروم', 'بدون تجهيز'],
    sections: [
      'لحوم طازجة',
      'أسماك وبحريات',
      'أجبان وألبان',
      'فواكه طازجة',
      'خضروات',
      'بهارات ومكسرات',
    ],
    keywords: [
      'لحم',
      'لحمة',
      'دقة',
      'سمك',
      'عنتق',
      'سلمون',
      'بكاس',
      'صلفيش',
      'بيض سمك',
      'جبن',
      'جبنة',
      'فواكه',
      'تفاح',
      'موز',
      'عنب',
      'خضار',
      'طماطم',
      'بهارات',
      'مكسرات',
      'عشار',
      'عسل',
      'بن',
      'كيلو',
      'جم',
      'جرام',
      'خضروات',
      'بطاطس',
      'بصل',
    ],
  ),
  SaleMethod(
    id: 'variants_color',
    name: 'طريقة إدخال بالمقاسات والألوان',
    shortName: 'مقاسات وألوان',
    summary:
        'للملابس، الأحذية، الإكسسوارات، العبايات، الأثاث، الهواتف والأجهزة — مقاسات أو موديلات مع ألوان متعددة.',
    defaultUnit: 'قطعة',
    pricingMode: 'variants',
    sections: [
      'ملابس رجالية ونسائية',
      'أحذية وحقائب',
      'إكسسوارات',
      'أثاث ومفروشات',
      'هواتف وإلكترونيات',
    ],
    keywords: [
      'ملابس',
      'ثوب',
      'قميص',
      'فستان',
      'بنطلون',
      'جاكيت',
      'عباية',
      'حذاء',
      'جزمة',
      'شبشب',
      'شنطة',
      'إكسسوار',
      'اكسسوار',
      'ساعة',
      'أريكة',
      'كنب',
      'سرير',
      'طاولة',
      'هاتف',
      'جوال',
      'ايفون',
      'سامسونج',
      'لابتوب',
      'سماعة',
      'مقاس',
      'لون',
      'كرسي',
      'خزانة',
      'تيشيرت',
      'حقيبة',
      'نظارة',
    ],
  ),
  SaleMethod(
    id: 'meter_price',
    name: 'طريقة إدخال بالمتر / الطول والسعر',
    shortName: 'بالمتر والسعر',
    summary:
        'للسجاد، الموكيت، الأقمشة، الستائر، البلاط، الأسلاك الكهربائية والحبال — البيع بالمتر أو نص المتر أو اللفة أو بالمبلغ.',
    defaultUnit: 'متر',
    pricingMode: 'measured',
    calcType: 'meter',
    amountUnitName: 'متر',
    units: ['متر', 'نص متر', 'لفة كاملة', 'متر مربع'],
    quickAmounts: [1000, 2000, 5000, 10000],
    prepLabel: 'خيار القص (اختياري)',
    prepOptions: ['قص حسب المقاس', 'لفة كاملة'],
    sections: ['سجاد وموكيت', 'أقمشة وستائر', 'بلاط وسيراميك', 'أسلاك وحبال'],
    keywords: [
      'سجاد',
      'موكيت',
      'قماش',
      'أقمشة',
      'ستارة',
      'ستائر',
      'بلاط',
      'سيراميك',
      'رخام',
      'سلك',
      'أسلاك',
      'حبل',
      'حبال',
      'كيبل',
      'متر',
      'لفة',
      'بورسلان',
    ],
  ),
  SaleMethod(
    id: 'liter_price',
    name: 'طريقة إدخال باللتر أو الدبة والسعر',
    shortName: 'باللتر والسعر',
    summary:
        'لمحطات الوقود والمياه والغاز، والزيوت والعطور المفتوحة والمنظفات السائلة — البيع باللتر / الدبة / القلص أو بالمبلغ. العصائر والمشروبات المعبأة منتجات عامة تُسعّر بالقطعة والعبوة.',
    defaultUnit: 'لتر',
    pricingMode: 'measured',
    calcType: 'liter',
    amountUnitName: 'لتر',
    units: ['قلص', 'دبة', 'لتر', 'نص لتر', 'جالون'],
    quickAmounts: [500, 800, 1000, 2400, 3000],
    prepLabel: 'خيار التعبئة أو التحضير (اختياري)',
    prepOptions: ['تعبئة محكمة', 'طبيعي طازج', 'بدون إضافات'],
    sections: [
      'زيوت طعام',
      'عطور مفتوحة',
      'منظفات سائلة',
      'وقود ومشتقات',
    ],
    keywords: [
      'زيت',
      'زيوت',
      'دبة',
      'قلص',
      'لتر',
      'جالون',
      'عطر مفتوح',
      'منظف',
      'صابون سائل',
      'بترول',
      'ديزل',
      'قاز',
      'غاز',
      'وقود',
      'بنزين',
    ],
  ),
  SaleMethod(
    id: 'unit_general',
    name: 'طريقة إدخال بالقطعة / الدرزن / الكرتون',
    shortName: 'بالقطعة والعبوة',
    summary:
        'للبقالات، السوبرماركت، الصيدليات، العصائر والمشروبات المعبأة، الدجاج المغلف بالأوزان الجاهزة، والمنتجات العامة — حبة / علبة / كيس / درزن / كرتون.',
    defaultUnit: 'حبة',
    pricingMode: 'unit_multi',
    units: ['حبة', 'علبة', 'كيس', 'باكت', 'قرطاس', 'درزن', 'كرتون', 'شدة'],
    sections: [
      'بقالة ومواد غذائية',
      'مشروبات باردة',
      'عصائر وسوائل',
      'مخبوزات مغلفة',
      'أدوية ومستلزمات',
      'أدوات عامة',
    ],
    keywords: [
      'حبة',
      'علبة',
      'كيس',
      'باكت',
      'درزن',
      'قرطاس',
      'كرتون',
      'شدة',
      'ماء',
      'عصير',
      'مشروب',
      'بيبسي',
      'كولا',
      'حليب',
      'سكر',
      'معلبات',
      'دواء',
      'كريم',
      'شامبو',
      'دفتر',
      'قلم',
      'لمبة',
      'شاحن',
      'رغيف',
      'روتي',
      'ملوح',
      'برازيلي',
      'مجمد',
      'سوبرماركت',
      'بقالة',
      'صيدلية',
    ],
  ),
];

const List<({String name, String hex})> kSaleColors = [
  (name: 'أسود', hex: '#141417'),
  (name: 'أبيض', hex: '#F8FAFC'),
  (name: 'بيج', hex: '#D6C7B2'),
  (name: 'رمادي', hex: '#64748B'),
  (name: 'أزرق', hex: '#2563EB'),
  (name: 'أخضر', hex: '#16A34A'),
  (name: 'أحمر', hex: '#DC2626'),
  (name: 'وردي', hex: '#EC4899'),
  (name: 'بني', hex: '#92400E'),
  (name: 'بنفسجي', hex: '#7C3AED'),
];

const List<({String id, String label, List<String> options})> kVariantPresets =
    [
      (
        id: 'clothes',
        label: 'مقاسات ملابس',
        options: ['S', 'M', 'L', 'XL', 'XXL'],
      ),
      (
        id: 'shoes',
        label: 'مقاسات أحذية',
        options: ['38', '39', '40', '41', '42', '43', '44'],
      ),
      (
        id: 'furniture',
        label: 'مقاعد أثاث',
        options: ['مقعد فردي', 'مقعدين', '3 مقاعد', 'ركنة زاوية'],
      ),
      (
        id: 'storage',
        label: 'سعة تخزين',
        options: ['64GB', '128GB', '256GB', '512GB'],
      ),
    ];

SaleMethod saleMethodById(String? id) =>
    kSaleMethods.firstWhere((m) => m.id == id, orElse: () => kSaleMethods.last);

String normalizeArabic(String value) {
  return value
      .toLowerCase()
      .trim()
      .replaceAll(RegExp(r'[\u064B-\u065F\u0670]'), '')
      .replaceAll('أ', 'ا')
      .replaceAll('إ', 'ا')
      .replaceAll('آ', 'ا')
      .replaceAll('ى', 'ي')
      .replaceAll('ة', 'ه')
      .replaceAll(RegExp(r'[ـ\s\-_/]+'), ' ');
}

/// اقتراح الطريقة من اسم المنتج حسب الكلمات المفتاحية (كما في الملف المرجعي)
SaleMethod? suggestSaleMethod(String name) {
  final q = normalizeArabic(name);
  if (q.length < 2) return null;
  SaleMethod? winner;
  var bestScore = 0;
  for (final m in kSaleMethods) {
    var score = 0;
    for (final keyword in m.keywords) {
      final k = normalizeArabic(keyword);
      if (k.isEmpty) continue;
      if (q.contains(k)) {
        final s = k.length * 10 + (q.startsWith(k) ? 3 : 0);
        if (s > score) score = s;
      }
    }
    if (score > bestScore) {
      winner = m;
      bestScore = score;
    }
  }
  return winner;
}

SaleMethod inferSaleMethod(String name, String category) {
  final byName = suggestSaleMethod(name);
  if (byName != null) return byName;
  final cat = normalizeArabic(category);
  for (final m in kSaleMethods) {
    if (m.sections.any((s) => normalizeArabic(s) == cat)) return m;
  }
  return saleMethodById('unit_general');
}

String inferVariantPreset(String name) {
  final q = name.toLowerCase();
  if (['حذاء', 'جزمة', 'شبشب', 'كوتشي'].any(q.contains)) return 'shoes';
  if (['أثاث', 'كنب', 'أريكة', 'سرير', 'طاولة', 'كرسي'].any(q.contains)) {
      return 'furniture';
  }
  if ([
    'هاتف',
    'جوال',
    'ايفون',
    'آيفون',
    'سامسونج',
    'لابتوب',
    'تابلت',
  ].any(q.contains)) {
      return 'storage';
  }
  return 'clothes';
}

double? defaultUnitFactor(SaleMethod method, String unitName) {
  final u = normalizeArabic(unitName);
  if (method.id == 'unit_general') {
    if (u.contains('درزن')) return 12;
    if (u == 'حبه') return 1;
  }
  if (method.calcType == 'weight') {
    if (u.contains('نص كيلو') || u.contains('500 جم')) return 0.5;
    if (u.contains('ربع كيلو') || u.contains('250 جم')) return 0.25;
    if (u.contains('100 جم')) return 0.1;
    if (u.contains('50 جم')) return 0.05;
    if (u.contains('كيلو')) return 1;
  }
  if (method.calcType == 'meter') {
    if (u.contains('نص متر')) return 0.5;
    if (u == 'متر') return 1;
  }
  if (method.calcType == 'liter') {
    if (u.contains('نص لتر')) return 0.5;
    if (u == 'لتر') return 1;
  }
  return null;
}

String calcApproxQtyLabel(
  int amountMinor,
  int unitPriceMinor,
  String? calcType,
) {
  final ratio = amountMinor / (unitPriceMinor <= 0 ? 1 : unitPriceMinor);
  String n(double v) => v == v.roundToDouble()
      ? v.round().toString()
      : v.toStringAsFixed(2).replaceAll(RegExp(r'\.?0+$'), '');
  if (calcType == 'meter') {
      return ratio >= 1 ? '${n(ratio)} متر' : '${(ratio * 100).round()} سم';
  }
  if (calcType == 'liter') {
      return ratio >= 1
          ? '${n(ratio)} دبة / لتر'
          : '${(ratio * 1000).round()} مل';
  }
  return ratio >= 1 ? '${n(ratio)} كيلو' : '${(ratio * 1000).round()} جرام';
}

/// Computes the sold measure for meter products using the prototype's units.
/// Lengths entered in centimeters are normalized to meters before multiplying.
double meterMeasureValue({
  required String mode,
  required double length,
  double width = 1,
  double height = 1,
  required String unit,
}) {
  final factor = unit == 'سم' ? 0.01 : 1.0;
  final l = (length * factor).clamp(0.01, double.infinity);
  final w = (width * factor).clamp(0.01, double.infinity);
  final h = (height * factor).clamp(0.01, double.infinity);
  if (mode == 'area') return l * w;
  if (mode == 'volume') return l * w * h;
  return l;
}

String formatWeightLabel(int grams) {
  final g = grams < 0 ? 0 : grams;
  if (g >= 1000) {
    final kg = (g / 1000).toStringAsFixed(2).replaceAll(RegExp(r'\.?0+$'), '');
    return '$kg كيلو ($g جم)';
  }
  return '$g جرام';
}

/// عنصر سعر داخل الطريقة (وجبة/إضافة/طبخ) — السعر بالفلس
class MethodOption {
  String id;
  String name;
  int price;
  bool enabled;
  MethodOption({
    required this.id,
    required this.name,
    this.price = 0,
    this.enabled = true,
  });

  Map<String, Object?> toJson() => {
    'i': id,
    'n': name,
    'p': price,
    'e': enabled,
  };
  factory MethodOption.fromJson(Map m) => MethodOption(
    id: '${m['i'] ?? ''}',
    name: '${m['n'] ?? ''}',
    price: (m['p'] as num?)?.toInt() ?? 0,
    enabled: m['e'] != false,
  );
  MethodOption copy() =>
      MethodOption(id: id, name: name, price: price, enabled: enabled);
}

/// وحدة بيع مستقلة السعر ومعامل المخزون (كيلو/نص كيلو/حبة/كرتون…)
class MethodUnit {
  String name;
  int price;
  bool enabled;
  double? stockFactor;
  MethodUnit({
    required this.name,
    this.price = 0,
    this.enabled = true,
    this.stockFactor,
  });

  Map<String, Object?> toJson() => {
    'n': name,
    'p': price,
    'e': enabled,
    if (stockFactor != null) 'f': stockFactor,
  };
  factory MethodUnit.fromJson(Map m) => MethodUnit(
    name: '${m['n'] ?? ''}',
    price: (m['p'] as num?)?.toInt() ?? 0,
    enabled: m['e'] != false,
    stockFactor: (m['f'] as num?)?.toDouble(),
  );
  MethodUnit copy() => MethodUnit(
    name: name,
    price: price,
    enabled: enabled,
    stockFactor: stockFactor,
  );
}

/// بيانات طريقة البيع المستخرجة من المنتج (أو المُستنتجة للتوافق الخلفي)
class ProductMethodInfo {
  SaleMethod method;
  bool explicitMethod; // هل للمنتج بيانات طريقة محفوظة في attributesJson؟
  bool priced;
  String sellMode; // unit / amount / both
  String minMode; // amount / grams
  int minAmount; // بالفلس
  int minGrams;
  int price4; // سعر خاص — بالفلس
  String dimensionMode; // linear / area / volume for meter products
  List<MethodOption> mealOptions;
  List<MethodOption> addons;
  List<MethodOption> cookingOptions;
  List<String> prepOptions;
  List<MethodUnit> multiUnits;
  String axis1Name;
  String axis2Name;
  List<String> axis1;
  List<String> axis2;
  Map<String, String> colorHex; // اسم اللون → hex
  // دورة 25 (ملاحظة العميل ٢٠٢٦/١٢/٢١): وحدة الشراء من المورد — كرتون/
  // باكت أو أي وحدة يكتبها التاجر؛ تُحفظ مع بيانات الطريقة وتُعرض بجوار
  // سعر الشراء في شاشة (٣) التسعير والتكلفة.
  String purchaseUnit;

  ProductMethodInfo({
    required this.method,
    this.explicitMethod = true,
    this.priced = false,
    this.sellMode = 'both',
    this.minMode = 'amount',
    this.minAmount = 100000, // 1000 ر.ي
    this.minGrams = 250,
    this.price4 = 0,
    this.dimensionMode = 'linear',
    List<MethodOption>? mealOptions,
    List<MethodOption>? addons,
    List<MethodOption>? cookingOptions,
    List<String>? prepOptions,
    List<MethodUnit>? multiUnits,
    this.axis1Name = 'المقاس',
    this.axis2Name = 'اللون',
    List<String>? axis1,
    List<String>? axis2,
    Map<String, String>? colorHex,
    this.purchaseUnit = '',
  }) : mealOptions = mealOptions ?? [],
       addons = addons ?? [],
       cookingOptions = cookingOptions ?? [],
       prepOptions = prepOptions ?? [],
       multiUnits = multiUnits ?? [],
       axis1 = axis1 ?? [],
       axis2 = axis2 ?? [],
       colorHex = colorHex ?? {};

  static const String attrKey = '_meth';

  /// بناء بيانات افتراضية لطريقة مختارة — مطابق لـ blankStep1/switchStep1Method
  factory ProductMethodInfo.blank(SaleMethod m, {String name = ''}) {
    final info = ProductMethodInfo(method: m, explicitMethod: true);
    info.resetForMethod(m, name: name);
    return info;
  }

  void resetForMethod(SaleMethod m, {String name = ''}) {
    method = m;
    dimensionMode = m.calcType == 'meter' ? 'linear' : '';
    explicitMethod = true;
    sellMode = m.isMeasured ? 'both' : 'unit';
    minMode = 'amount';
    minAmount = m.isWeight
        ? 100000
        : 50000; // 1000 ر.ي للوزن، 500 لغيرها (كما في HTML)
    minGrams = 250;
    price4 = 0;
    mealOptions = [];
    addons = [];
    cookingOptions = [];
    prepOptions = List<String>.from(m.prepOptions);
    multiUnits = [];
    axis1 = [];
    axis2 = [];
    colorHex = {};
    purchaseUnit = '';
    switch (m.id) {
      case 'food_cafe':
        mealOptions = [
          MethodOption(id: 'o1', name: 'ربع', price: 0),
          MethodOption(id: 'o2', name: 'نص', price: 0),
          MethodOption(id: 'o3', name: 'نفر / كامل', price: 0),
        ];
        break;
      case 'variants_color':
        axis1Name = 'المقاس';
        axis2Name = 'اللون';
        final preset = kVariantPresets.firstWhere(
          (p) => p.id == inferVariantPreset(name),
        );
        axis1 = preset.options.take(3).toList();
        axis2 = ['أسود', 'أبيض'];
        for (final c in kSaleColors) {
          colorHex[c.name] = c.hex;
        }
        break;
      case 'meter_price':
      case 'liter_price':
      case 'unit_general':
      case 'weight_price':
        final take = m.isMeasured ? 3 : 1;
        for (var i = 0; i < m.units.length; i++) {
          final u = m.units[i];
          multiUnits.add(
            MethodUnit(
              name: u,
              enabled: i < take,
              stockFactor: m.isMeasured ? defaultUnitFactor(m, u) : null,
            ),
          );
        }
        break;
    }
  }

  /// قراءة بيانات الطريقة من المنتج — مع توافق خلفي كامل للمنتجات القديمة
  factory ProductMethodInfo.fromProduct(Product p) {
    final raw = p.attributes[attrKey];
    if (raw != null && raw.trim().isNotEmpty) {
      try {
        final m = jsonDecode(raw);
        if (m is Map) return _fromMap(m, p);
      } catch (_) {}
    }
    return _legacy(p);
  }

  static ProductMethodInfo _fromMap(Map m, Product p) {
    final method = saleMethodById('${m['id'] ?? ''}');
    // v16.45 (قرار العميل ٢٠٢٦/١٢/٢١): «عصائر وسوائل» منتجات عامة —
    // قسم العصائر والمشروبات المعبأة انتقل من مسار «باللتر والسعر» (المخصص
    // لمحطات الوقود والمياه والغاز) إلى مسار «بالقطعة والعبوة». المنتجات
    // المحفوظة سابقاً بالطريقة اللترية داخل هذا القسم تُقرأ اليوم كمنتج
    // عام بوحدات البيع (حبة/علبة/كيس...) بلا حقول التحويل باللتر — سعر
    // التجزئة المحفوظ يبقى سعر أول وحدة بيع مفعّلة.
    if (method.id == 'liter_price' &&
        normalizeArabic(p.category) == normalizeArabic('عصائر وسوائل')) {
      return _asGeneralProduct(p);
    }
    final info = ProductMethodInfo(
      method: method,
      explicitMethod: true,
      priced:
          m['priced'] == true ||
          (m['priced'] == null && p.active == 1 && p.price > 0),
      sellMode: '${m['sellMode'] ?? 'both'}',
      minMode: '${m['minMode'] ?? 'amount'}',
      minAmount: (m['minAmount'] as num?)?.toInt() ?? 100000,
      minGrams: (m['minGrams'] as num?)?.toInt() ?? 250,
      price4: (m['price4'] as num?)?.toInt() ?? 0,
      dimensionMode:
          '${m['dimensionMode'] ?? (method.calcType == 'meter' ? 'linear' : '')}',
      prepOptions: [
        for (final e in (m['prepOptions'] as List? ?? const [])) '$e',
      ],
      axis1Name: '${m['axis1Name'] ?? 'المقاس'}',
      axis2Name: '${m['axis2Name'] ?? 'اللون'}',
      axis1: [for (final e in (m['axis1'] as List? ?? const [])) '$e'],
      axis2: [for (final e in (m['axis2'] as List? ?? const [])) '$e'],
      purchaseUnit: '${m['pu'] ?? ''}',
    );
    info.mealOptions = [
      for (final e in (m['mealOptions'] as List? ?? const []))
        if (e is Map) MethodOption.fromJson(e),
    ];
    info.addons = [
      for (final e in (m['addons'] as List? ?? const []))
        if (e is Map) MethodOption.fromJson(e),
    ];
    info.cookingOptions = [
      for (final e in (m['cookingOptions'] as List? ?? const []))
        if (e is Map) MethodOption.fromJson(e),
    ];
    info.multiUnits = [
      for (final e in (m['multiUnits'] as List? ?? const []))
        if (e is Map) MethodUnit.fromJson(e),
    ];
    final hex = m['colorHex'];
    if (hex is Map) {
      info.colorHex = {for (final e in hex.entries) '${e.key}': '${e.value}'};
    }
    for (final c in kSaleColors) {
      info.colorHex.putIfAbsent(c.name, () => c.hex);
    }
    // مزامنة الأسعار الأساسية مع أعمدة المنتج (retailPrice) إن كانت فارغة
    if (info.mealOptions.isNotEmpty &&
        info.mealOptions.every((o) => o.price == 0) &&
        p.price > 0) {
      info.mealOptions.first.price = p.price;
    }
    if (info.multiUnits.isEmpty &&
        method.isMeasured &&
        p.pricingType == 'WEIGHT') {
      info.sellMode = 'amount';
    }
    return info;
  }

  /// إعادة تصنيف منتج لتري قديم داخل قسم «عصائر وسوائل» إلى منتج عام
  /// (بالقطعة والعبوة) — يُحفظ سعر التجزئة الحالي كسعر أول وحدة بيع.
  static ProductMethodInfo _asGeneralProduct(Product p) {
    final general = saleMethodById('unit_general');
    final info = ProductMethodInfo.blank(general);
    info.priced = p.active == 1 && p.price > 0;
    info.sellMode = 'unit';
    if (info.multiUnits.isNotEmpty && p.price > 0) {
      info.multiUnits.first.price = p.price;
    }
    return info;
  }

  static ProductMethodInfo _legacy(Product p) {
    final method = inferSaleMethod(p.name, p.category);
    final info = ProductMethodInfo(
      method: method,
      explicitMethod: false,
      priced: p.active == 1 && p.price > 0,
      sellMode: p.pricingType == 'WEIGHT' ? 'amount' : 'both',
      prepOptions: [for (final s in p.attributeSegments.values) s],
    );
    if (method.isFood) {
      info.mealOptions = [
        MethodOption(id: 'o1', name: 'عادي', price: p.price, enabled: true),
      ];
    }
    if (method.isVariants) {
      final seg = p.attributeSegments;
      info.axis1Name = seg.keys.firstWhere(
        (k) => k.contains('مقاس') || k.contains('موديل') || k.contains('سعة'),
        orElse: () => 'المقاس',
      );
      info.axis2Name = seg.keys.firstWhere(
        (k) => k.contains('لون'),
        orElse: () => 'اللون',
      );
      info.axis1 = [
        for (final e in (seg[info.axis1Name] ?? '').split(', '))
          if (e.trim().isNotEmpty) e.trim(),
      ];
      info.axis2 = [
        for (final e in (seg[info.axis2Name] ?? '').split(', '))
          if (e.trim().isNotEmpty) e.trim(),
      ];
    }
    if (method.isUnitMulti || (method.isMeasured && !method.isWeight)) {
      info.multiUnits = [
        MethodUnit(
          name: p.unit,
          price: p.price,
          stockFactor: defaultUnitFactor(method, p.unit),
        ),
      ];
    }
    if (method.isWeight) {
      info.multiUnits = [
        MethodUnit(
          name: p.unit,
          price: p.price,
          stockFactor: defaultUnitFactor(method, p.unit),
        ),
      ];
    }
    for (final c in kSaleColors) {
      info.colorHex[c.name] = c.hex;
    }
    return info;
  }

  Map<String, Object?> toJson() => {
    'id': method.id,
    'priced': priced,
    'sellMode': sellMode,
    'minMode': minMode,
    'minAmount': minAmount,
    'minGrams': minGrams,
    'price4': price4,
    'dimensionMode': dimensionMode,
    'mealOptions': [for (final o in mealOptions) o.toJson()],
    'addons': [for (final o in addons) o.toJson()],
    'cookingOptions': [for (final o in cookingOptions) o.toJson()],
    'prepOptions': prepOptions,
    'multiUnits': [for (final u in multiUnits) u.toJson()],
    'axis1Name': axis1Name,
    'axis2Name': axis2Name,
    'axis1': axis1,
    'axis2': axis2,
    'colorHex': colorHex,
    'pu': purchaseUnit,
  };

  String encode() => jsonEncode(toJson());

  /// دمج بيانات الطريقة مع سمات المنتج القائمة (دون فقدان أي سمة قديمة)
  static Map<String, String> mergeAttributes(
    Map<String, String> base,
    ProductMethodInfo info,
  ) {
    final out = Map<String, String>.from(base);
    out[attrKey] = info.encode();
    return out;
  }

  /// السعر المبدئي المعروض للزبون: أقل خيار/تشكيلة/وحدة مفعّلة، أو سعر التجزئة
  int customerStartingPrice(Product p, {List<ProductVariant>? variants}) {
    final values = <int>[];
    if (method.isFood) {
      values.addAll(
        mealOptions.where((o) => o.enabled && o.price > 0).map((o) => o.price),
      );
    } else if (method.isVariants) {
      if (variants != null && variants.isNotEmpty) {
        values.addAll(
          variants.where((v) => v.stockSteps > 0).map((v) => v.price ?? 0),
        );
      }
      values.addAll(axis1.isEmpty && axis2.isEmpty ? [p.price] : const []);
    } else if ((method.isUnitMulti ||
            (method.isMeasured && !method.isWeight && sellMode != 'amount')) &&
        !(method.calcType == 'meter' &&
            (dimensionMode == 'area' || dimensionMode == 'volume'))) {
      values.addAll(
        multiUnits.where((u) => u.enabled && u.price > 0).map((u) => u.price),
      );
    }
    final pos = values.where((v) => v > 0).toList();
    if (pos.isNotEmpty) return pos.reduce((a, b) => a < b ? a : b);
    return p.price;
  }

  /// معلومات الحد الأدنى للوزن (كما في getWeightMinInfo بالمرجع)
  ({String mode, int minGrams, int minAmount, int kiloPrice}) weightMinInfo(
    Product p,
  ) {
    final kiloPrice = p.price > 0 ? p.price : 100;
    if (minMode == 'grams') {
      final g = minGrams < 0 ? 0 : minGrams;
      return (
        mode: 'grams',
        minGrams: g,
        minAmount: g > 0 ? (g * kiloPrice / 1000).round() : 0,
        kiloPrice: kiloPrice,
      );
    }
    final amt = minAmount < 0 ? 0 : minAmount;
    return (
      mode: 'amount',
      minGrams: amt > 0 ? (amt * 1000 / kiloPrice).round() : 0,
      minAmount: amt,
      kiloPrice: kiloPrice,
    );
  }

  int get totalStockOfUnits {
    // المعاملات الافتراضية للوحدات غير المعرفة
    var sum = 0.0;
    for (final u in multiUnits.where((u) => u.enabled)) {
      sum += u.stockFactor ?? defaultUnitFactor(method, u.name) ?? 1;
    }
    return sum <= 1 ? 1 : sum.round();
  }
}
