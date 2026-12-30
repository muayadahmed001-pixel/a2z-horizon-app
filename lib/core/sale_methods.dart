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
    // v3 المرجعي: أقسام أوسع + عصائر ومشروبات وحلويات وكيك وآيسكريم
    sections: [
      'وجبات سريعة',
      'مشويات',
      'بحريات',
      'مكرونة وباستا',
      'بيتزا ومعجنات',
      'أرز وأطباق رئيسية',
      'مقبلات وسلطات',
      'عصائر ومشروبات',
      'حلويات وكيك',
      'آيسكريم',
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
      'دجاج ودواجن',
      'أسماك وبحريات',
      'أجبان وألبان',
      'فواكه طازجة',
      'خضروات',
      'بهارات ومكسرات',
      'دقيق وحبوب بالوزن',
      'منتج عام بالوزن',
    ],
    keywords: [
      'لحم',
      'لحمة',
      'دقة',
      'دجاج',
      'دجاجة',
      'دواجن',
      'افخاذ',
      'أفخاذ',
      'صدور دجاج',
      'اجنحة',
      'أجنحة',
      'دبابيس',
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
    // v3 المرجعي: الأثاث انتقل للمتر، وهنا الإلكترونيات والأجهزة
    sections: [
      'ملابس رجالية ونسائية',
      'أحذية وحقائب',
      'إكسسوارات',
      'هواتف وجوالات',
      'لابتوبات وآيبادات',
      'مودمات وشبكات',
      'سماعات وإكسسوارات',
      'شواحن وكوابل',
      'إكسسوارات الجوالات',
      'قطع غيار الجوالات',
      'شاشات التلفزيون',
      'رسيفرات',
      'بطاريات وطاقة شمسية',
      'أجهزة منزلية',
      'أدوات كهربائية',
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
      'هاتف',
      'جوال',
      'ايفون',
      'سامسونج',
      'لابتوب',
      'سماعة',
      'مقاس',
      'لون',
      'كهربائ',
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
    // v3 المرجعي: أضيف «منتج عام بالأطوال» و«أثاث ومفروشات» (انتقلت من المقاسات)
    sections: [
      'منتج عام بالأطوال',
      'أثاث ومفروشات',
      'سجاد وموكيت',
      'أقمشة وستائر',
      'بلاط وسيراميك',
      'أسلاك وحبال',
    ],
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
      'أثاث',
      'أريكة',
      'كنب',
      'سرير',
      'طاولة',
    ],
  ),
  SaleMethod(
    id: 'liter_price',
    name: 'طريقة إدخال باللتر أو الدبة والسعر',
    shortName: 'باللتر والسعر',
    // v3 المرجعي: حُذفت وحدة «قلص»، والقسم «عصائر وسوائل» (المفتوحة) عاد
    // للمسار اللتري؛ العصائر المعبأة منتجات عامة (قاعدة الاستنتاج أدناه).
    summary:
        'للزيوت، العصائر، العطور المفتوحة، المنظفات السائلة، الوقود والسوائل — البيع باللتر / الدبة أو بالمبلغ.',
    defaultUnit: 'لتر',
    pricingMode: 'measured',
    calcType: 'liter',
    amountUnitName: 'لتر',
    units: ['لتر', 'نص لتر', 'دبة', 'جالون'],
    quickAmounts: [500, 800, 1000, 2400, 3000],
    prepLabel: 'خيار التعبئة أو التحضير (اختياري)',
    prepOptions: ['تعبئة محكمة', 'طبيعي طازج', 'بدون إضافات'],
    sections: [
      'عصائر وسوائل',
      'زيوت طعام',
      'عطور مفتوحة',
      'منظفات سائلة',
      'وقود ومشتقات',
    ],
    keywords: [
      'زيت',
      'زيوت',
      'عصير',
      'دبة',
      'لتر',
      'جالون',
      'عطر مفتوح',
      'منظف',
      'صابون سائل',
      'بترول',
      'ديزل',
      'سائل',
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
    // v3 المرجعي: 15 وحدة بيع (أضيفت عبوة/نص كيس/ربع كيس/شريط/طقم/جهاز/
    // قارورة/جالون وحُذف «قرطاس») و14 قسماً تشمل المعلبات والسناكات
    // والتجميل واللوازم والإطارات والمعدات.
    units: [
      'حبة',
      'عبوة',
      'علبة',
      'كيس',
      'نص كيس',
      'ربع كيس',
      'باكت',
      'شريط',
      'درزن',
      'كرتون',
      'شدة',
      'طقم',
      'جهاز',
      'قارورة',
      'جالون',
    ],
    sections: [
      'بقالة ومواد غذائية',
      'معلبات ومئونات',
      'مشروبات ومثلجات',
      'سناكات وتسالي',
      'مشروبات باردة',
      'منظفات منزلية',
      'صيدلية ومستلزمات',
      'مواد تجميل وعناية',
      'لوازم أطفال',
      'إطارات وبطاريات سيارات',
      'قطع غيار ومعدات',
      'معدات صناعية وآلات',
      'مخبوزات مغلفة',
      'أدوات عامة',
    ],
    keywords: [
      'حبة',
      'علبة',
      'كيس',
      'باكت',
      'درزن',
      'كرتون',
      'شدة',
      'ماء',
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
    ],
  ),
];

/// ألوان التشكيلات — v3 المرجعي: ستة ألوان (حُذف أحمر/وردي/بني/بنفسجي)
const List<({String name, String hex})> kSaleColors = [
  (name: 'أسود', hex: '#141417'),
  (name: 'أبيض', hex: '#F8FAFC'),
  (name: 'بيج', hex: '#D6C7B2'),
  (name: 'رمادي', hex: '#64748B'),
  (name: 'أزرق', hex: '#2563EB'),
  (name: 'أخضر', hex: '#16A34A'),
];

/// قوالب المقاسات — v3 المرجعي: سبعة قوالب (أضيف موديل/شاشة/قدرة)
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
      (
        id: 'model',
        label: 'موديل / إصدار',
        options: ['قياسي', 'برو', 'مطور', 'أصلي'],
      ),
      (
        id: 'screen',
        label: 'مقاس الشاشة',
        options: ['32 بوصة', '43 بوصة', '50 بوصة', '55 بوصة', '65 بوصة'],
      ),
      (
        id: 'power',
        label: 'القدرة / الموديل',
        options: ['موديل قياسي', '500W', '1000W', '1500W', '2000W'],
      ),
    ];

// ============================================================
// v3 المرجعي — قائمة إدخال الأنشطة: عشر مجموعات نشاط تُبنى فوق
// طرق المحرك الست. التاجر يختار مجموعة النشاط ثم رمز المنتج،
// فيُجهَّز القسم وطريقة البيع والوحدات/القوالب تلقائياً.
// ============================================================

/// رمز منتج داخل مجموعة نشاط (مثل: لحوم، جوالات، صيدلية…)
class EntrySymbol {
  final String id;
  final String label;
  /// من المرجع — لا يُعرض في الواجهة (قاعدة استبدال الإيموجي بأيقونات)
  final String emoji;
  final String defaultCategory;
  /// وحدات وجبة افتراضية لرموز المطاعم (طبق/أحجام/جاك/قالب…)
  final List<String> defaultMealOptions;
  /// قالب مقاسات جاهز لرموز المقاسات (storage/model/screen/power…)
  final String? variantPreset;
  /// وحدات بيع مقترحة لرموز القطعة (عبوة/شريط/طقم…)
  final List<String> suggestedUnits;
  /// linear/area/volume لرموز المتر
  final String? defaultDimensionMode;
  /// وزن دقيق (بهارات/مكسرات) — خطوة جرام أدق في التفاصيل
  final bool isFineWeight;

  const EntrySymbol({
    required this.id,
    required this.label,
    required this.emoji,
    required this.defaultCategory,
    this.defaultMealOptions = const [],
    this.variantPreset,
    this.suggestedUnits = const [],
    this.defaultDimensionMode,
    this.isFineWeight = false,
  });
}

/// مجموعة نشاط تجاري (وزن، وجبات، جوالات، بقالة…) تربط بعشرات الرموز
class EntryGroup {
  final String id;
  final String engineMethodId;
  final String title;
  final String shortTitle;
  final String subtitle;
  final String badge;
  final List<EntrySymbol> symbols;

  const EntryGroup({
    required this.id,
    required this.engineMethodId,
    required this.title,
    required this.shortTitle,
    required this.subtitle,
    required this.badge,
    required this.symbols,
  });
}

const List<EntryGroup> kEntryGroups = [
  EntryGroup(
    id: 'weight_price',
    engineMethodId: 'weight_price',
    title: 'إدخال منتجات بالوزن',
    shortTitle: 'منتجات بالوزن',
    subtitle: 'لحوم، دواجن، أسماك، فواكه، بهارات، أجبان، دقيق، أو عام بالوزن',
    badge: 'كيلو / جرام',
    symbols: [
      EntrySymbol(id: 'sym_meat', label: 'لحوم', emoji: '🥩', defaultCategory: 'لحوم طازجة'),
      EntrySymbol(id: 'sym_poultry', label: 'دواجن', emoji: '🍗', defaultCategory: 'دجاج ودواجن'),
      EntrySymbol(id: 'sym_fish', label: 'أسماك وبحريات', emoji: '🐟', defaultCategory: 'أسماك وبحريات'),
      EntrySymbol(id: 'sym_fruit', label: 'فواكه وخضار', emoji: '🍎', defaultCategory: 'فواكه طازجة'),
      EntrySymbol(id: 'sym_spice', label: 'بهارات ومكسرات', emoji: '🌶️', defaultCategory: 'بهارات ومكسرات', isFineWeight: true),
      EntrySymbol(id: 'sym_cheese', label: 'أجبان وألبان', emoji: '🧀', defaultCategory: 'أجبان وألبان'),
      EntrySymbol(id: 'sym_flour', label: 'دقيق وحبوب', emoji: '🌾', defaultCategory: 'دقيق وحبوب بالوزن'),
      EntrySymbol(id: 'sym_weight_gen', label: 'عام بالوزن', emoji: '⚖️', defaultCategory: 'منتج عام بالوزن'),
    ],
  ),
  EntryGroup(
    id: 'food_cafe',
    engineMethodId: 'food_cafe',
    title: 'وجبات ومطاعم وكافيه',
    shortTitle: 'وجبات ومطاعم',
    subtitle: 'مطاعم، مخبوزات وملوج، عصائر، كافيه، كيك وحلويات، آيسكريم',
    badge: 'أحجام / قطع',
    symbols: [
      EntrySymbol(id: 'sym_food', label: 'طبق بسعر ثابت', emoji: '🥗', defaultCategory: 'أطباق رئيسية', defaultMealOptions: ['طبق']),
      EntrySymbol(id: 'sym_portions', label: 'وحدات بيع', emoji: '🍗', defaultCategory: 'مشويات', defaultMealOptions: ['ربع', 'نصف', 'حبة كاملة', 'نفر']),
      EntrySymbol(id: 'sym_sizes', label: 'طبق بأحجام', emoji: '🍔', defaultCategory: 'وجبات سريعة', defaultMealOptions: ['صغير', 'وسط', 'كبير']),
      EntrySymbol(id: 'sym_bakery', label: 'مخبوزات وملوج', emoji: '🥖', defaultCategory: 'مقاهي ومخبوزات', defaultMealOptions: ['حبة', 'صغير', 'وسط', 'كبير']),
      EntrySymbol(id: 'sym_juice', label: 'عصائر ومشروبات', emoji: '🧃', defaultCategory: 'عصائر ومشروبات', defaultMealOptions: ['صغير', 'وسط', 'كبير', 'جاك']),
      EntrySymbol(id: 'sym_cafe', label: 'كافيه وساخن', emoji: '☕', defaultCategory: 'مقاهي ومخبوزات', defaultMealOptions: ['صغير', 'وسط', 'كبير']),
      EntrySymbol(id: 'sym_sweets', label: 'كيك وحلويات', emoji: '🍰', defaultCategory: 'حلويات وكيك', defaultMealOptions: ['قطعة', 'صغير', 'وسط', 'كبير', 'قالب']),
      EntrySymbol(id: 'sym_icecream', label: 'آيسكريم', emoji: '🍦', defaultCategory: 'آيسكريم', defaultMealOptions: ['كأس', 'كوب', 'صغير', 'وسط', 'كبير']),
    ],
  ),
  EntryGroup(
    id: 'variants_color',
    engineMethodId: 'variants_color',
    title: 'الملابس والأحذية',
    shortTitle: 'ملابس وأحذية',
    subtitle: 'ملابس، أحذية، حقائب وإكسسوارات بمقاسات وألوان مستقلة',
    badge: 'مقاسات وألوان',
    symbols: [
      EntrySymbol(id: 'sym_clothes', label: 'ملابس', emoji: '👕', defaultCategory: 'ملابس رجالية ونسائية', variantPreset: 'clothes'),
      EntrySymbol(id: 'sym_shoes', label: 'أحذية', emoji: '👟', defaultCategory: 'أحذية وحقائب', variantPreset: 'shoes'),
      EntrySymbol(id: 'sym_bags', label: 'حقائب وإكسسوارات', emoji: '👜', defaultCategory: 'إكسسوارات', variantPreset: 'clothes'),
    ],
  ),
  EntryGroup(
    id: 'electronics_card',
    engineMethodId: 'variants_color',
    title: 'الجوالات والإلكترونيات',
    shortTitle: 'جوالات وإلكترونيات',
    subtitle: 'جوالات، لابتوبات وآيبادات، مودمات، سماعات، شواحن، إكسسوارات، قطع غيار، شاشات ورسيفرات',
    badge: 'موديلات وسعات',
    symbols: [
      EntrySymbol(id: 'sym_phones', label: 'جوالات', emoji: '📱', defaultCategory: 'هواتف وجوالات', variantPreset: 'storage'),
      EntrySymbol(id: 'sym_laptops', label: 'لابتوبات وآيبادات', emoji: '💻', defaultCategory: 'لابتوبات وآيبادات', variantPreset: 'storage'),
      EntrySymbol(id: 'sym_modems', label: 'مودمات وشبكات', emoji: '📶', defaultCategory: 'مودمات وشبكات', variantPreset: 'model'),
      EntrySymbol(id: 'sym_headsets', label: 'سماعات', emoji: '🎧', defaultCategory: 'سماعات وإكسسوارات', variantPreset: 'model'),
      EntrySymbol(id: 'sym_chargers', label: 'شواحن وكوابل', emoji: '🔌', defaultCategory: 'شواحن وكوابل', variantPreset: 'model'),
      EntrySymbol(id: 'sym_phone_acc', label: 'إكسسوارات جوالات', emoji: '📲', defaultCategory: 'إكسسوارات الجوالات', variantPreset: 'model'),
      EntrySymbol(id: 'sym_phone_parts', label: 'قطع غيار جوالات', emoji: '🛠️', defaultCategory: 'قطع غيار الجوالات', variantPreset: 'model'),
      EntrySymbol(id: 'sym_tv', label: 'شاشات تلفزيون', emoji: '📺', defaultCategory: 'شاشات التلفزيون', variantPreset: 'screen'),
      EntrySymbol(id: 'sym_receivers', label: 'رسيفرات', emoji: '📡', defaultCategory: 'رسيفرات', variantPreset: 'model'),
    ],
  ),
  EntryGroup(
    id: 'appliances_energy',
    engineMethodId: 'variants_color',
    title: 'الكهربائيات والطاقة',
    shortTitle: 'كهربائيات وطاقة',
    subtitle: 'بطاريات، ألواح شمسية، غسالات، عصارات، أجهزة منزلية وأدوات كهربائية',
    badge: 'قدرة / موديل',
    symbols: [
      EntrySymbol(id: 'sym_batteries', label: 'بطاريات', emoji: '🔋', defaultCategory: 'بطاريات وطاقة شمسية', variantPreset: 'power'),
      EntrySymbol(id: 'sym_solar', label: 'ألواح شمسية', emoji: '☀️', defaultCategory: 'بطاريات وطاقة شمسية', variantPreset: 'power'),
      EntrySymbol(id: 'sym_washers', label: 'غسالات', emoji: '🧺', defaultCategory: 'أجهزة منزلية', variantPreset: 'power'),
      EntrySymbol(id: 'sym_juicers', label: 'عصارات وخلاطات', emoji: '🍹', defaultCategory: 'أجهزة منزلية', variantPreset: 'power'),
      EntrySymbol(id: 'sym_appliances', label: 'أجهزة منزلية', emoji: '🏠', defaultCategory: 'أجهزة منزلية', variantPreset: 'power'),
      EntrySymbol(id: 'sym_electrical', label: 'أدوات كهربائية', emoji: '⚡', defaultCategory: 'أدوات كهربائية', variantPreset: 'power'),
    ],
  ),
  EntryGroup(
    id: 'grocery_card',
    engineMethodId: 'unit_general',
    title: 'البقالة والمواد الغذائية',
    shortTitle: 'بقالة ومواد غذائية',
    subtitle: 'حبة، عبوة، درزن، كرتون، كيس، نص كيس، ربع كيس',
    badge: 'حبة / كرتون / كيس',
    symbols: [
      EntrySymbol(id: 'sym_grocery_general', label: 'منتج عام', emoji: '📦', defaultCategory: 'بقالة ومواد غذائية', suggestedUnits: ['حبة']),
      EntrySymbol(id: 'sym_grocery', label: 'مواد غذائية', emoji: '🛒', defaultCategory: 'بقالة ومواد غذائية', suggestedUnits: ['حبة', 'عبوة', 'درزن', 'كرتون', 'كيس', 'نص كيس', 'ربع كيس']),
      EntrySymbol(id: 'sym_canned', label: 'معلبات ومئونات', emoji: '🥫', defaultCategory: 'معلبات ومئونات', suggestedUnits: ['حبة', 'علبة', 'شدة', 'كرتون']),
      EntrySymbol(id: 'sym_cold_drinks', label: 'مشروبات ومثلجات', emoji: '🥤', defaultCategory: 'مشروبات ومثلجات', suggestedUnits: ['حبة', 'باكت', 'كرتون', 'درزن']),
      EntrySymbol(id: 'sym_snacks', label: 'سناكات وتسالي', emoji: '🍿', defaultCategory: 'سناكات وتسالي', suggestedUnits: ['حبة', 'كيس', 'باكت', 'علبة', 'كرتون']),
      EntrySymbol(id: 'sym_home_clean', label: 'منظفات منزلية', emoji: '🧴', defaultCategory: 'منظفات منزلية', suggestedUnits: ['حبة', 'عبوة', 'جالون', 'كرتون']),
    ],
  ),
  EntryGroup(
    id: 'pharmacy_card',
    engineMethodId: 'unit_general',
    title: 'الصيدلية والتجميل والأطفال',
    shortTitle: 'صيدلية وتجميل',
    subtitle: 'أدوية ومستلزمات طبية، مواد تجميل وعناية، ولوازم أطفال',
    badge: 'عبوة / شريط / حبة',
    symbols: [
      EntrySymbol(id: 'sym_pharmacy', label: 'أدوية ومستلزمات', emoji: '💊', defaultCategory: 'صيدلية ومستلزمات', suggestedUnits: ['عبوة', 'شريط', 'حبة', 'كرتون']),
      EntrySymbol(id: 'sym_cosmetics', label: 'تجميل وعناية', emoji: '💄', defaultCategory: 'مواد تجميل وعناية', suggestedUnits: ['حبة', 'عبوة', 'طقم']),
      EntrySymbol(id: 'sym_baby', label: 'لوازم أطفال', emoji: '🍼', defaultCategory: 'لوازم أطفال', suggestedUnits: ['حبة', 'عبوة', 'باكت', 'كرتون']),
    ],
  ),
  EntryGroup(
    id: 'meter_price',
    engineMethodId: 'meter_price',
    title: 'أطوال وأبعاد (متر)',
    shortTitle: 'أطوال وأبعاد',
    subtitle: 'طولي، طول × عرض، أو طول × عرض × ارتفاع (أثاث، أرائك، أقمشة)',
    badge: 'طول / مساحة / حجم',
    symbols: [
      EntrySymbol(id: 'sym_length_gen', label: 'منتج عام', emoji: '📏', defaultCategory: 'منتج عام بالأطوال'),
      EntrySymbol(id: 'sym_sofa', label: 'أثاث وأرائك', emoji: '🛋️', defaultCategory: 'أثاث ومفروشات', defaultDimensionMode: 'volume'),
      EntrySymbol(id: 'sym_fabric', label: 'أقمشة وستائر', emoji: '🧵', defaultCategory: 'أقمشة وستائر', defaultDimensionMode: 'area'),
      EntrySymbol(id: 'sym_carpet', label: 'سجاد وموكيت', emoji: '🟫', defaultCategory: 'سجاد وموكيت', defaultDimensionMode: 'area'),
      EntrySymbol(id: 'sym_wire', label: 'أسلاك وحبال', emoji: '🪢', defaultCategory: 'أسلاك وحبال', defaultDimensionMode: 'linear'),
    ],
  ),
  EntryGroup(
    id: 'liter_price',
    engineMethodId: 'liter_price',
    title: 'طرمبات ولترات وسوائل',
    shortTitle: 'طرمبات ولترات',
    subtitle: 'وقود، زيوت مفتوحة، منظفات، أو بالمبلغ',
    badge: 'لتر / مبلغ',
    symbols: [
      EntrySymbol(id: 'sym_liter_general', label: 'منتج عام', emoji: '📦', defaultCategory: 'سوائل عامة', suggestedUnits: ['لتر']),
      EntrySymbol(id: 'sym_pump', label: 'طرمبات ووقود', emoji: '⛽', defaultCategory: 'وقود ومشتقات'),
      EntrySymbol(id: 'sym_oil', label: 'زيوت وسوائل مفتوحة', emoji: '🛢️', defaultCategory: 'زيوت طعام'),
      EntrySymbol(id: 'sym_detergent', label: 'منظفات وعطور مفتوحة', emoji: '🧴', defaultCategory: 'منظفات سائلة'),
    ],
  ),
  EntryGroup(
    id: 'auto_industrial',
    engineMethodId: 'unit_general',
    title: 'إطارات وقطع غيار ومعدات',
    shortTitle: 'قطع غيار ومعدات',
    subtitle: 'إطارات وبطاريات، قطع غيار، معدات صناعية وآلات، ومنتج عام',
    badge: 'قابل للتوسع',
    symbols: [
      EntrySymbol(id: 'sym_tires', label: 'إطارات وبطاريات سيارات', emoji: '🛞', defaultCategory: 'إطارات وبطاريات سيارات', suggestedUnits: ['حبة', 'طقم', 'كرتون']),
      EntrySymbol(id: 'sym_spare_parts', label: 'قطع غيار عامة', emoji: '⚙️', defaultCategory: 'قطع غيار ومعدات', suggestedUnits: ['حبة', 'طقم', 'كرتون']),
      EntrySymbol(id: 'sym_industrial', label: 'معدات صناعية وآلات', emoji: '🏭', defaultCategory: 'معدات صناعية وآلات', suggestedUnits: ['جهاز', 'حبة', 'طقم']),
      EntrySymbol(id: 'sym_general', label: 'منتج عام', emoji: '📦', defaultCategory: 'أدوات عامة', suggestedUnits: ['حبة', 'علبة', 'كرتون']),
    ],
  ),
];

EntryGroup? entryGroupById(String? id) {
  if (id == null) return null;
  for (final g in kEntryGroups) {
    if (g.id == id) return g;
  }
  return null;
}

EntrySymbol? entrySymbolById(String? id) {
  if (id == null) return null;
  for (final g in kEntryGroups) {
    for (final s in g.symbols) {
      if (s.id == id) return s;
    }
  }
  return null;
}

/// مجموعة النشاط التي تستخدم طريقة محرك معينة (أول مطابقة)
EntryGroup? entryGroupForMethod(String methodId) {
  for (final g in kEntryGroups) {
    if (g.engineMethodId == methodId) return g;
  }
  return null;
}

/// تطبيق رمز نشاط على بيانات الطريقة — مطابق لمنتقي الرموز في المرجع v3:
/// يعيد بناء وحدات الوجبة من افتراضات الرمز (خصم المخزون: ربع 0.25،
/// نصف 0.5، وإلا 1)، ويخصص وحدات اللتر والقوالب ونمط القياس.
void applyEntrySymbol(ProductMethodInfo info, EntrySymbol sym) {
  if (info.method.isFood && sym.defaultMealOptions.isNotEmpty) {
    info.mealOptions = [
      for (var i = 0; i < sym.defaultMealOptions.length; i++)
        MethodOption(
          id: 'o${i}_${DateTime.now().millisecondsSinceEpoch % 100000}',
          name: sym.defaultMealOptions[i],
          price: 0,
          enabled: i == 0,
          stockFactor: sym.defaultMealOptions[i] == 'ربع'
              ? 0.25
              : (sym.defaultMealOptions[i] == 'نصف' ? 0.5 : 1.0),
        ),
    ];
  }
  if (info.method.id == 'liter_price') {
    info.multiUnits = [
      MethodUnit(name: 'لتر', enabled: true, stockFactor: 1),
    ];
    info.prepOptions = [];
  }
  if (sym.suggestedUnits.isNotEmpty) {
    info.multiUnits = [
      for (final u in sym.suggestedUnits)
        MethodUnit(
          name: u,
          enabled: true,
          stockFactor: defaultUnitFactor(info.method, u),
        ),
    ];
  }
  final presetId = sym.variantPreset;
  if (presetId != null && info.method.isVariants) {
    final preset = kVariantPresets.firstWhere(
      (p) => p.id == presetId,
      orElse: () => kVariantPresets.first,
    );
    info.axis1 = preset.options.take(3).toList();
  }
  final dim = sym.defaultDimensionMode;
  if (dim != null && info.method.calcType == 'meter') {
    info.dimensionMode = dim;
  }
}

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
  // v3 المرجعي (قاعدة العميل): العصائر والمشروبات والحساء منتجات عامة
  // تُسعّر بالقطعة والعبوة — تُكتشف من الاسم أو القسم قبل أي استنتاج آخر.
  final juiceName = RegExp('(عصير|شوربه|حساء|مشروب|ليموناده)');
  final juiceCat = RegExp('(عصائر وسوائل|مشروبات بارده)');
  if (juiceName.hasMatch(normalizeArabic(name)) ||
      juiceCat.hasMatch(normalizeArabic(category))) {
    return saleMethodById('unit_general');
  }
  final byName = suggestSaleMethod(name);
  if (byName != null) return byName;
  final cat = normalizeArabic(category);
  for (final m in kSaleMethods) {
    if (m.sections.any((s) => normalizeArabic(s) == cat)) return m;
  }
  return saleMethodById('unit_general');
}

/// v3: خيارات تجهيز خاصة بنوع اللحم — تظهر للتاجر حسب اسم الصنف
List<String> getProductSpecificPrepOptions(String name, SaleMethod method) {
  if (method.calcType != 'weight') return List<String>.from(method.prepOptions);
  final q = normalizeArabic(name);
  if (RegExp('(دجاج|دجاجه|دواجن|افخاذ|صدور|اجنحه|دبابيس)').hasMatch(q)) {
    return [
      'كامل',
      'نصف دجاجة',
      'ربع دجاجة',
      'صدور',
      'أفخاذ',
      'أجنحة',
      'دبابيس',
      'بدون جلد',
      'تنظيف وتجهيز',
    ];
  }
  if (RegExp('(لحم|لحمه|لحوم|مفروم|دقه|كباب)').hasMatch(q)) {
    return [
      'صافي',
      'عادي',
      'مفروم',
      'مكعبات',
      'شرائح',
      'بدون عظم',
      'تقطيع حسب الطلب',
    ];
  }
  return List<String>.from(method.prepOptions);
}

/// v3: وحدات بيع مقترحة لاسم المنتج — العصائر تكوب/علبة/قارورة
List<String> getSuggestedUnitsForProduct(String name, SaleMethod method) {
  final q = normalizeArabic(name);
  if (method.id == 'unit_general' &&
      RegExp('(عصير|مشروب|ليموناده)').hasMatch(q)) {
    return [
      'كوب صغير',
      'كوب وسط',
      'كوب كبير',
      'علبة',
      'قارورة',
    ].where((u) => method.units.contains(u)).toList();
  }
  return method.units
      .take(method.pricingMode == 'measured' ? 3 : 1)
      .toList();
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
  // v3: تسميات ربع/نص/كيلو إلا ربع قبل الصيغة العشرية
  if (g == 250) return 'ربع كيلو (0.25 كيلو)';
  if (g == 500) return 'نص كيلو (0.5 كيلو)';
  if (g == 750) return 'كيلو إلا ربع (0.75 كيلو)';
  if (g == 1000) return '1 كيلو';
  if (g == 1500) return '1.5 كيلو';
  final kg = formatWeightDecimalKg(g);
  if (g > 1500) return '$kg كيلو';
  return '$kg كيلو ($g جم)';
}

/// v3: الوزن بالكيلو العشري («1.75» بلا أصفار زائدة)
String formatWeightDecimalKg(int grams) {
  final g = grams < 0 ? 0 : grams;
  return (g / 1000).toStringAsFixed(2).replaceAll(RegExp(r'\.?0+$'), '');
}

/// v3: الزيادة بخطوات ربع كيلو (250 جم) — تصعد لأقرب حد إن كانت القيمة بين خطوتين
int nextQuarterWeightGrams(int currentGrams, {int step = 250}) {
  final g = currentGrams < 0 ? 0 : currentGrams;
  final s = step < 50 ? 50 : step;
  if (g % s != 0) return ((g / s).ceil()) * s;
  return g + s;
}

/// v3: النقصان بخطوات ربع كيلو مع احترام الحد الأدنى للشراء
int prevQuarterWeightGrams(int currentGrams, int minGrams, {int step = 250}) {
  final g = currentGrams < 0 ? 0 : currentGrams;
  final s = step < 50 ? 50 : step;
  final minG = minGrams < 0 ? 0 : minGrams;
  final next = (g % s != 0) ? ((g / s).floor()) * s : (g - s);
  return next < minG ? minG : next;
}

/// عنصر سعر داخل الطريقة (وجبة/إضافة/طبخ) — السعر بالفلس
/// v3: أضيف خصم المخزون (stockFactor) لوحدات الوجبة — كم وحدة مخزون
/// تستهلكها الوحدة الواحدة (ربع دجاجة = 0.25).
class MethodOption {
  String id;
  String name;
  int price;
  bool enabled;
  double stockFactor;
  MethodOption({
    required this.id,
    required this.name,
    this.price = 0,
    this.enabled = true,
    this.stockFactor = 1,
  });

  Map<String, Object?> toJson() => {
    'i': id,
    'n': name,
    'p': price,
    'e': enabled,
    'sf': stockFactor,
  };
  factory MethodOption.fromJson(Map m) => MethodOption(
    id: '${m['i'] ?? ''}',
    name: '${m['n'] ?? ''}',
    price: (m['p'] as num?)?.toInt() ?? 0,
    enabled: m['e'] != false,
    stockFactor: (m['sf'] as num?)?.toDouble() ?? 1,
  );
  MethodOption copy() => MethodOption(
    id: id,
    name: name,
    price: price,
    enabled: enabled,
    stockFactor: stockFactor,
  );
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
  // v3: رمز النشاط ومجموعته من قائمة الإدخال — يُستعادان في وضع التعديل
  String symbolId;
  String groupId;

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
    this.symbolId = '',
    this.groupId = '',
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
    // v3 (ملاحظة العميل WA0096): أصناف الوزن تبقى بسيطة — لا خيارات تجهيز
    // مفعّلة افتراضياً (تُفتح اختيارياً عند الحاجة).
    prepOptions = m.isWeight ? <String>[] : List<String>.from(m.prepOptions);
    multiUnits = [];
    axis1 = [];
    axis2 = [];
    colorHex = {};
    purchaseUnit = '';
    symbolId = '';
    groupId = '';
    switch (m.id) {
      case 'food_cafe':
        // v3: الافتراض قبل اختيار رمز النشاط (طبق/أحجام/وحدات بيع…)
        mealOptions = [
          MethodOption(id: 'o1', name: 'صغير', price: 0),
          MethodOption(id: 'o2', name: 'وسط', price: 0),
          MethodOption(id: 'o3', name: 'كبير', price: 0),
          MethodOption(id: 'o4', name: 'نفر / كامل', price: 0),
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
        // v3: ترحيل وحدة «قلص» المحذوفة إلى «كوب» (كما في المرجع)
        final m = jsonDecode(raw.replaceAll('قلص', 'كوب'));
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
      symbolId: '${m['sym'] ?? ''}',
      groupId: '${m['grp'] ?? ''}',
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
    'sym': symbolId,
    'grp': groupId,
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

  /// v16.47.3 (ملاحظة العميل ٣٠/١٢/٢٠٢٦): الحد الأدنى يتبع طريقة البيع —
  /// زالت قائمة «الحد الأدنى للبيع» المنسدلة الثانية من النموذج؛ sellMode
  /// هو مصدر الحقيقة: بالمبلغ فقط → حد بالمبلغ، بالوزن فقط → حد بالجرام،
  /// والاثنان معاً تحسمه أول قيمة مدخلة (المبلغ ثم الجرام).
  void syncMinMode() {
    if (sellMode == 'unit') {
      minMode = 'grams';
      return;
    }
    if (sellMode == 'amount') {
      minMode = 'amount';
      return;
    }
    minMode = minAmount > 0 ? 'amount' : 'grams';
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

// ============================================================
// v3 المرجعي — الإضافة السريعة من بطاقة المنتج (quickOffer):
// يحسب أفضل خيار شراء جاهز بدون فتح صفحة التفاصيل: أرخص وحدة
// وجبة متاحة، أرخص تشكيلة متوفرة، الحد الأدنى لأصناف الوزن، أو
// أرخص وحدة بيع مفعّلة — مع استهلاك المخزون الصحيح لكل طريقة.
// ============================================================

/// سطر الإضافة السريعة — الأسعار بالفلس
class QuickOfferLine {
  final String summary;
  final int unitPrice;
  final int? variantId;
  /// استهلاك المخزون الأساسي للطرق المقاسة (كيلو/متر/لتر × المعامل)
  final double? stockUnits;
  /// استهلاك مخزون الوجبة لكل وحدة (خصم المخزون) للطرق المطعمية
  final double? foodStock;

  const QuickOfferLine({
    required this.summary,
    required this.unitPrice,
    this.variantId,
    this.stockUnits,
    this.foodStock,
  });
}

QuickOfferLine? quickOfferLine(
  Product p,
  ProductMethodInfo info, {
  List<ProductVariant>? variants,
}) {
  // غير المسعّر أو غير المفعّل أو النافد لا يُضاف بضغطة واحدة
  if (!info.priced || p.active != 1) return null;
  final int totalQty;
  if (info.method.isVariants) {
    final vs = variants ?? const <ProductVariant>[];
    totalQty = vs.fold<int>(0, (s, v) => s + v.stockSteps);
  } else {
    totalQty = p.stock;
  }
  if (totalQty <= 0) return null;

  var summary = p.unit.trim().isNotEmpty ? p.unit : info.method.defaultUnit;
  var unitPrice = p.price;
  int? variantId;
  double? stockUnits;
  double? foodStock;

  T? cheapest<T>(List<T> rows, bool Function(T) enabled, num Function(T) price) {
    final list = rows.where(enabled).toList()
      ..sort((a, b) => price(a).compareTo(price(b)));
    return list.isEmpty ? null : list.first;
  }

  if (info.method.isFood) {
    final options = info.mealOptions
        .where((o) => o.enabled && o.price > 0 && o.stockFactor <= p.stock)
        .toList()
      ..sort((a, b) => a.price.compareTo(b.price));
    if (options.isNotEmpty) {
      final option = options.first;
      summary = option.name;
      unitPrice = option.price;
      foodStock = option.stockFactor;
    } else if (info.mealOptions.isNotEmpty) {
      return null; // وحدات موجودة لكن لا يفي المخزون بأي واحدة منها
    }
  } else if (info.method.isVariants) {
    final vs = (variants ?? const <ProductVariant>[])
        .where((v) => v.stockSteps > 0)
        .toList()
      ..sort((a, b) =>
          (a.price ?? p.price).compareTo(b.price ?? p.price));
    if (vs.isEmpty) return null;
    final v = vs.first;
    variantId = v.id;
    final joined = v.options.values
        .where((e) => e.toString().trim().isNotEmpty)
        .join(' • ');
    summary = joined.trim().isNotEmpty ? joined : v.label;
    unitPrice = v.price ?? p.price;
  } else if (info.method.isWeight) {
    if (unitPrice <= 0) return null;
    final minimum = info.weightMinInfo(p);
    stockUnits = minimum.mode == 'amount' && minimum.minAmount > 0
        ? minimum.minAmount / unitPrice
        : (minimum.minGrams > 0 ? minimum.minGrams : 1000) / 1000;
    unitPrice = minimum.minAmount > 0
        ? minimum.minAmount
        : (stockUnits * unitPrice).round();
    summary = formatWeightLabel((stockUnits * 1000).round());
  } else if (info.method.isMeasured && info.sellMode == 'amount') {
    if (unitPrice <= 0) return null;
    final amount = info.minAmount > 0 ? info.minAmount : unitPrice;
    stockUnits = amount / unitPrice;
    summary = calcApproxQtyLabel(amount, unitPrice, info.method.calcType);
    unitPrice = amount;
  } else if (info.method.calcType == 'meter' &&
      (info.dimensionMode == 'area' || info.dimensionMode == 'volume')) {
    summary = info.dimensionMode == 'area' ? '١ م²' : '١ م³';
    stockUnits = 1;
  } else {
    final unit = cheapest<MethodUnit>(
      info.multiUnits,
      (u) => u.enabled && u.price > 0,
      (u) => u.price,
    );
    if (unit != null) {
      summary = unit.name;
      unitPrice = unit.price;
    } else if (info.multiUnits.isNotEmpty) {
      return null; // وحدات موجودة لكن لا وحدة مفعّلة بسعر
    }
    if (info.method.isMeasured) {
      final su = unit?.stockFactor ?? defaultUnitFactor(info.method, summary);
      if (su == null || su <= 0) return null;
      stockUnits = su;
    }
  }
  if (unitPrice <= 0) return null;
  return QuickOfferLine(
    summary: summary,
    unitPrice: unitPrice,
    variantId: variantId,
    stockUnits: stockUnits,
    foodStock: foodStock,
  );
}
