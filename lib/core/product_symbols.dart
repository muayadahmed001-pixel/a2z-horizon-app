// ============================================================
// A2Z HORIZON — رموز المنتجات الـ 12 (نظام ١-٢-٣)
// المصدر المرجعي: ملف العميل «A2Z - نظام إدخال المنتجات والكميات
// والتسعير (١-٢-٣)» — نفس الرموز والوحدات والافتراضيات حرفياً،
// مطبّقة على بنية النظام الحقيقية (products + مستويات البيع الثلاثية).
// كل رمز: وحدة قياس افتراضية + قائمة وحدات للاختيار في التسعير +
// هل يحمل مقاسات وألوان (رموز الموضة: ملابس وأحذية).
// ============================================================

import 'package:flutter/material.dart' show Color;

// ============================================================
// v16.19 — حقول مواصفات الرمز من الملف المرجعي المحدّث
// (A2Z_Horizon_Product_System_Updated.html — SYMBOLS[].fields):
// حقول منفصلة سهلة لكل نشاط: نص حر / رقم / أزرار خيارات (pills).
// تُحفظ في attributesJson وتظهر للزبون في جدول «المواصفات».
// ============================================================
enum SymbolFieldType { text, number, pills }

class SymbolFieldSpec {
  final String key; // مفتاح التخزين في attributesJson
  final String label; // التسمية العربية الظاهرة للتاجر والزبون
  final SymbolFieldType type;
  final List<String> options; // لـ pills
  final String placeholder; // لـ text/number
  final bool half; // true = حقل ثلثي (الأبعاد ٣ في سطر واحد)

  const SymbolFieldSpec({
    required this.key,
    required this.label,
    this.type = SymbolFieldType.text,
    this.options = const [],
    this.placeholder = '',
    this.half = false,
  });
}

class ProductSymbolSpec {
  final String id;
  final String name;
  final String emoji;
  final String defaultUnit;
  final List<String> units;
  final bool hasVariants; // يفعّل بطاقة المقاسات والألوان في الخطوة ①
  final bool isShoes; // مقاسات أحذية (38-45) بدل مقاسات الملابس (S-XXL)
  final String type; // v16.18.4 من الملف المرجعي: food/weight/liquid/fashion/furniture/electric/grocery/pharmacy/tech/general

  // v16.19 من الملف المرجعي المحدّث:
  final List<SymbolFieldSpec> fields; // حقول المواصفات المنفصلة (Step 1)
  final String prepLabel; // عنوان خيارات التجهيز المقدمة للعميل (التقطيع/الطحن/نوع الخدمة)
  final List<String> prepOptions; // خيارات التجهيز الافتراضية لكل رمز
  final String axis1Label; // عنوان المحور الأول عند اختلافه عن «المقاسات المتوفرة»
  final List<String> axis1Options; // قيم المحور الأول (الأثاث: موديل/مقاعد، الإلكترونيات: السعة)
  final String axis3Label; // المحور الثالث (الإلكترونيات: RAM)
  final List<String> axis3Options; // قيم المحور الثالث

  const ProductSymbolSpec({
    required this.id,
    required this.name,
    required this.emoji,
    required this.defaultUnit,
    required this.units,
    this.hasVariants = false,
    this.isShoes = false,
    this.type = 'general',
    this.fields = const [],
    this.prepLabel = '',
    this.prepOptions = const [],
    this.axis1Label = '',
    this.axis1Options = const [],
    this.axis3Label = '',
    this.axis3Options = const [],
  });
}

/// الرموز الـ 16 — الـ 12 الأصلية بترتيبها + الرموز الأربعة الناقصة من
/// الملف المرجعي للعميل (أثاث/كهربائية/مواد غذائية/صيدلية). الفندق 🏨
/// من الملف المرجعي مستبعد عمداً: خدمة لا منتج — بأمر صريح من العميل
/// «الخدمات لحالهم والمنتجات لحالهم» ولا تُخلط نهائياً.
const List<ProductSymbolSpec> kProductSymbols = [
  // 🍔 مطعم ووجبات — حقل مدة التحضير (pills) كما في الملف المرجعي المحدّث
  ProductSymbolSpec(
    id: 'meals',
    name: 'وجبات ومطاعم',
    emoji: '🍔',
    defaultUnit: 'نفر',
    units: ['نفر', 'حبة', 'وجبة', 'صحن'],
    type: 'food',
    fields: [
      SymbolFieldSpec(key: 'مدة التحضير', label: 'مدة التحضير', type: SymbolFieldType.pills, options: ['10 دقائق', '15 دقيقة', '20 دقيقة', '30 دقيقة']),
    ],
  ),
  // 🥩 جزارة ولحوم — نوع اللحم + القطعة + خيارات التقطيع للعميل
  ProductSymbolSpec(
    id: 'meat',
    name: 'لحوم',
    emoji: '🥩',
    defaultUnit: 'كيلو',
    units: ['كيلو', 'نص كيلو', 'ربع كيلو', 'ذبيحة'],
    type: 'weight',
    prepLabel: 'خيارات التقطيع المتاحة للعميل',
    prepOptions: ['أوصال', 'مفروم', 'شرائح', 'بعظم', 'بدون عظم'],
    fields: [
      SymbolFieldSpec(key: 'نوع اللحم', label: 'نوع اللحم', type: SymbolFieldType.pills, options: ['غنمي بلدي', 'بقري طازج', 'دجاج', 'سمك']),
      SymbolFieldSpec(key: 'القطعة / المصدر', label: 'القطعة / المصدر', placeholder: 'مثال: كتف، فخذ، محلي'),
    ],
  ),
  ProductSymbolSpec(id: 'fish', name: 'أسماك', emoji: '🐟', defaultUnit: 'كيلو', units: ['كيلو', 'نص كيلو', 'ربع كيلو', 'حبة'], type: 'weight'),
  // 🌶️ بهارات — الدرجة/البلد + درجة الطحن + حالة التحضير للعميل
  ProductSymbolSpec(
    id: 'spices',
    name: 'بهارات',
    emoji: '🌶️',
    defaultUnit: 'كيلو',
    units: ['كيلو', 'نص كيلو', 'ربع كيلو', 'أوقية', 'علبة'],
    type: 'weight',
    prepLabel: 'حالة التحضير للعميل',
    prepOptions: ['مطحون ناعم', 'مطحون خشن', 'حب كامل'],
    fields: [
      SymbolFieldSpec(key: 'الدرجة / البلد', label: 'الدرجة / البلد', placeholder: 'مثال: درجة أولى'),
      SymbolFieldSpec(key: 'درجة الطحن', label: 'درجة الطحن', type: SymbolFieldType.pills, options: ['حب كامل', 'ناعم', 'متوسط', 'خشن']),
    ],
  ),
  ProductSymbolSpec(id: 'fruits', name: 'فواكه وخضار', emoji: '🍎', defaultUnit: 'كيلو', units: ['كيلو', 'نص كيلو', 'سلة', 'كرتون'], type: 'weight'),
  ProductSymbolSpec(id: 'bakery', name: 'مخبوزات', emoji: '🥖', defaultUnit: 'حبة', units: ['حبة', 'ربطة', 'كيس', 'كيلو'], type: 'grocery'),
  ProductSymbolSpec(id: 'juice', name: 'عصائر ومشروبات', emoji: '🧃', defaultUnit: 'قلاص', units: ['قلاص', 'حبة', 'جالون', 'لتر', 'كرتون'], type: 'liquid'),
  // ⛽ وقود وطرمبات — نوع الوقود + نوع الخدمة
  ProductSymbolSpec(
    id: 'fuel',
    name: 'طرمبات وسوائل',
    emoji: '⛽',
    defaultUnit: 'لتر',
    units: ['لتر', 'دبة', 'جالون', 'برميل'],
    type: 'liquid',
    prepLabel: 'نوع الخدمة',
    prepOptions: ['تعبئة مباشرة', 'مع دبة / استبدال'],
    fields: [
      SymbolFieldSpec(key: 'نوع الوقود', label: 'نوع الوقود', type: SymbolFieldType.pills, options: ['بترول ممتاز', 'ديزل صافي', 'غاز منزلي']),
    ],
  ),
  // 👕 ملابس — نوع القماش + الفئة + مقاسات S-XXL × الألوان بصورها
  ProductSymbolSpec(
    id: 'clothes',
    name: 'ملابس',
    emoji: '👕',
    defaultUnit: 'حبة',
    units: ['حبة', 'طقم', 'درزن'],
    hasVariants: true,
    type: 'fashion',
    fields: [
      SymbolFieldSpec(key: 'نوع القماش', label: 'نوع القماش', type: SymbolFieldType.pills, options: ['قطن 100%', 'كتان', 'بوليستر', 'مخلوط كوري']),
      SymbolFieldSpec(key: 'الفئة', label: 'الفئة', type: SymbolFieldType.pills, options: ['رجالي', 'نسائي', 'أطفال']),
    ],
  ),
  // 👟 أحذية — الخامة + النمط + مقاسات 38-45 × الألوان بصورها
  ProductSymbolSpec(
    id: 'shoes',
    name: 'أحذية',
    emoji: '👟',
    defaultUnit: 'حبة',
    units: ['حبة', 'زوج', 'كرتون'],
    hasVariants: true,
    isShoes: true,
    type: 'fashion',
    fields: [
      SymbolFieldSpec(key: 'الخامة', label: 'الخامة', type: SymbolFieldType.pills, options: ['جلد طبيعي', 'شبك رياضي', 'قماش']),
      SymbolFieldSpec(key: 'النمط', label: 'النمط', type: SymbolFieldType.pills, options: ['رياضي', 'رسمي', 'كاجوال']),
    ],
  ),
  // 🛋️ أثاث وأرائك — الأبعاد الثلاثية + القماش والخشب والتوصيل والتركيب
  // + محور الموديل/عدد المقاعد × الألوان — كما في الملف المرجعي المحدّث
  ProductSymbolSpec(
    id: 'furniture',
    name: 'أثاث',
    emoji: '🛋️',
    defaultUnit: 'طقم',
    units: ['طقم', 'حبة'],
    hasVariants: true,
    type: 'furniture',
    fields: [
      SymbolFieldSpec(key: 'الطول (سم)', label: 'الطول (سم)', type: SymbolFieldType.number, placeholder: '220', half: true),
      SymbolFieldSpec(key: 'العرض / العمق (سم)', label: 'العرض / العمق (سم)', type: SymbolFieldType.number, placeholder: '90', half: true),
      SymbolFieldSpec(key: 'الارتفاع (سم)', label: 'الارتفاع (سم)', type: SymbolFieldType.number, placeholder: '85', half: true),
      SymbolFieldSpec(key: 'نوع القماش', label: 'نوع القماش', type: SymbolFieldType.pills, options: ['مخمل تركي', 'كتان', 'جلد', 'شانيل']),
      SymbolFieldSpec(key: 'نوع الخشب', label: 'نوع الخشب', type: SymbolFieldType.pills, options: ['خشب زان', 'سويدي', 'MDF مضغوط']),
      SymbolFieldSpec(key: 'التوصيل والتركيب', label: 'التوصيل والتركيب', type: SymbolFieldType.pills, options: ['شامل التوصيل والتركيب', 'توصيل فقط']),
    ],
    axis1Label: 'الموديل / عدد المقاعد',
    axis1Options: ['مقعد فردي', 'مقعدين', '3 مقاعد', 'ركنة زاوية', 'طقم 7 مقاعد'],
  ),
  // 🔌 أدوات كهربائية — الجهد + القدرة/المقاس + الضمان
  ProductSymbolSpec(
    id: 'electric',
    name: 'أدوات كهربائية',
    emoji: '🔌',
    defaultUnit: 'حبة',
    units: ['حبة', 'متر', 'لفة', 'كرتون'],
    type: 'electric',
    fields: [
      SymbolFieldSpec(key: 'الجهد الكهربائي', label: 'الجهد الكهربائي', type: SymbolFieldType.pills, options: ['220V', '110V', '220V / 110V']),
      SymbolFieldSpec(key: 'القدرة / المقاس', label: 'القدرة / المقاس', placeholder: 'مثال: 1500W أو 4 ملم نحاس', half: true),
      SymbolFieldSpec(key: 'الضمان', label: 'الضمان', type: SymbolFieldType.pills, options: ['بدون', 'سنة', '5 سنوات']),
    ],
  ),
  // 🛒 مواد غذائية — الماركة والمنشأ وتاريخ الانتهاء والتشغيلة
  ProductSymbolSpec(
    id: 'grocery',
    name: 'مواد غذائية',
    emoji: '🛒',
    defaultUnit: 'كيلو',
    units: ['كيلو', 'حبة', 'علبة', 'كيس', 'كرتون'],
    type: 'grocery',
    fields: [
      SymbolFieldSpec(key: 'الماركة', label: 'الماركة', placeholder: 'اسم العلامة التجارية'),
      SymbolFieldSpec(key: 'المنشأ', label: 'المنشأ', placeholder: 'بلد / مصدر المنتج'),
      SymbolFieldSpec(key: 'تاريخ الانتهاء (اختياري)', label: 'تاريخ الانتهاء (اختياري)', placeholder: '2027-08'),
      SymbolFieldSpec(key: 'رقم التشغيلة (اختياري)', label: 'رقم التشغيلة (اختياري)', placeholder: 'رقم الدفعة'),
    ],
  ),
  // 💊 صيدلية — الاسم العلمي والتركيز والشكل الدوائي والصلاحية والوصفة
  ProductSymbolSpec(
    id: 'pharmacy',
    name: 'صيدلية',
    emoji: '💊',
    defaultUnit: 'علبة',
    units: ['علبة', 'شريط', 'حبة'],
    type: 'pharmacy',
    fields: [
      SymbolFieldSpec(key: 'الاسم العلمي', label: 'الاسم العلمي', placeholder: 'الاسم العلمي للمادة'),
      SymbolFieldSpec(key: 'الشركة / العلامة', label: 'الشركة / العلامة', placeholder: 'الشركة المصنعة'),
      SymbolFieldSpec(key: 'التركيز', label: 'التركيز', placeholder: 'مثال: 500 ملجم'),
      SymbolFieldSpec(key: 'الشكل الدوائي', label: 'الشكل الدوائي', type: SymbolFieldType.pills, options: ['أقراص', 'شراب', 'كبسولات', 'كريم', 'حقن', 'قطرات']),
      SymbolFieldSpec(key: 'تاريخ الانتهاء', label: 'تاريخ الانتهاء', placeholder: '2027-08'),
      SymbolFieldSpec(key: 'رقم التشغيلة', label: 'رقم التشغيلة', placeholder: 'رقم الدفعة'),
      SymbolFieldSpec(key: 'صرف الدواء', label: 'صرف الدواء', type: SymbolFieldType.pills, options: ['بدون وصفة طبية', 'يتطلب وصفة طبية']),
    ],
  ),
  // 📱 إلكترونيات — قرار العميل ٢٠٢٦/١٢/١٣ (بدقة):
  // الحقول الأربعة الأساس لأي جهاز إلكتروني — نص حر يكتبه التاجر بنفسه
  // (الذاكرة الداخلية / الرام أو المعالج / البطارية والشرائح / الإصدار أو
  // الموديل) تُحفظ في attributesJson وتظهر للزبون في «المواصفات».
  // محور RAM أُلغي (انتقل لحقل النص) — وعند الألوان صار «حالة الجهاز»
  // بدل سعة التخزين: وارد أمريكي/جديد/مستخدم/مطبع/مشروخ/يدعم الألعاب فقط.
  ProductSymbolSpec(
    id: 'electronics',
    name: 'إلكترونيات',
    emoji: '📱',
    defaultUnit: 'حبة',
    units: ['حبة', 'كرتون'],
    hasVariants: true,
    type: 'tech',
    fields: [
      SymbolFieldSpec(key: 'الذاكرة الداخلية', label: 'الذاكرة الداخلية', placeholder: 'مثال: 256GB'),
      SymbolFieldSpec(key: 'الرام أو المعالج', label: 'الرام أو المعالج', placeholder: 'مثال: 8GB / Snapdragon'),
      SymbolFieldSpec(key: 'البطارية والشرائح', label: 'البطارية والشرائح', placeholder: 'مثال: 4500mAh'),
      SymbolFieldSpec(key: 'الإصدار أو الموديل', label: 'الإصدار أو الموديل', placeholder: 'مثال: iPhone 15 Pro'),
    ],
    axis1Label: 'حالة الجهاز',
    axis1Options: ['وارد أمريكي', 'جديد', 'مستخدم', 'مطبع', 'مشروخ', 'يدعم الألعاب فقط'],
  ),
  ProductSymbolSpec(id: 'general', name: 'منتج عام', emoji: '📦', defaultUnit: 'حبة', units: ['حبة', 'كيلو', 'لتر', 'كرتون', 'باكت'], type: 'general'),
];

/// v16.18.4 — رموز الطعام (تظهر محرر الأحجام والإضافات في شاشة ③)
bool isFoodSymbol123(String symbolId) => symbol123ById(symbolId).type == 'food';

/// v16.18.4 — رموز البيع بالوزن/السائل/الجملة الغذائية: تدعم تعدد وحدات
/// البيع بأسعار مستقلة + البيع بالمبلغ المرجعي — كما في «supportsOpenWeight»
/// بالملف المرجعي (weight/liquid/grocery/general).
bool sellsByWeight123(String symbolId) => const ['weight', 'liquid', 'grocery', 'general'].contains(symbol123ById(symbolId).type);

/// مقاسات الملابس (ملابس) ومقاسات الأحذية — كما في الملف المرجعي
const List<String> k123ClothingSizes = ['S', 'M', 'L', 'XL', 'XXL'];
const List<String> k123ShoeSizes = ['38', '39', '40', '41', '42', '43', '44', '45'];

/// ألوان الملف المرجعي المحدّث (٨ ألوان) — بيج وعنابي مضافان
const List<(String, String)> k123Colors = [
  ('أسود', '#111827'),
  ('أبيض', '#F8FAFC'),
  ('بيج', '#D6C7B2'),
  ('رمادي', '#64748B'),
  ('أزرق', '#2563EB'),
  ('أخضر', '#16A34A'),
  ('بني', '#78350F'),
  ('عنابي', '#881337'),
];

/// لون كود hex ← لون Flutter (لدائرة اللون في بطاقة الألوان)

Color color123FromHex(String hex) {
  final clean = hex.replaceFirst('#', '');
  final v = int.tryParse(clean, radix: 16);
  if (v == null) return const Color(0xFF64748B);
  return Color(0xFF000000 | v);
}

/// الرمز الافتراضي عند الغياب (منتج عام) — دائماً الأخير في القائمة
final ProductSymbolSpec kDefaultSymbol123 = kProductSymbols.last;

ProductSymbolSpec symbol123ById(String id) {
  for (final s in kProductSymbols) {
    if (s.id == id) return s;
  }
  return kDefaultSymbol123;
}

/// مطابقة منتج قائم برمزه — عبر رمز المنتج (emoji) المُثبّت عند الإنشاء،
/// والمنتجات القديمة التي بلا تطابق تعود إلى «منتج عام».
/// رموز الطعام القديمة (🍔/🍽️) تعود إلى «وجبات ومطاعم» ليعمل نظامها نفسه.
ProductSymbolSpec symbol123ForProduct(String emoji) {
  for (final s in kProductSymbols) {
    if (s.emoji == emoji) return s;
  }
  if (emoji == '🍽️' || emoji == '🥘' || emoji == '🍕') return kProductSymbols[0]; // وجبات
  return kDefaultSymbol123;
}

/// وحدات الاختيار لمنتج قائم: وحدات رمزه + وحدته الحالية إن كانت مخصصة
List<String> units123ForProduct(String emoji, String currentUnit) {
  final units = [...symbol123ForProduct(emoji).units];
  final u = currentUnit.trim();
  if (u.isNotEmpty && !units.contains(u)) units.add(u);
  return units;
}

/// بناء سطر المتغيرات (المقاسات والألوان) بصيغة النظام القائمة:
/// «المقاس: M, L | اللون: أسود, أبيض» — تُقرأ بـ Product.attributeSegments
/// وتظهر في صفحة المنتج وقوائم الكاشير دون أي تغيير في القرّاء الحاليين.
String buildVariants123(List<String> sizes, List<String> colors) {
  final parts = <String>[];
  final sz = sizes.where((e) => e.trim().isNotEmpty).toList();
  final cl = colors.where((e) => e.trim().isNotEmpty).toList();
  if (sz.isNotEmpty) parts.add('المقاس: ${sz.join(', ')}');
  if (cl.isNotEmpty) parts.add('اللون: ${cl.join(', ')}');
  return parts.join(' | ');
}
