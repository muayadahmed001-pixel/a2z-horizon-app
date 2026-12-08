// ============================================================
// A2Z HORIZON — محرك قوالب إدخال المنتجات متعدد الأنشطة (v16.14)
// طلب العميل: واجهات إدخال متخصصة حسب النشاط — مبنية على دراسة أنظمة
// حقيقية مفتوحة المصدر (WooCommerce/Odoo/Saleor/ERPNext/PrestaShop/
// Magento وuniCenta oPOS وFloreant POS):
//  - «نوع المنتج/مجموعة السمات» يحدد حقول النموذج (Magento: Attribute Set)
//  - السمة ← قيم ← توليد تشكيلات، لكل تشكيلة سعر/كمية/باركود/صورة مستقلة
//    (WooCommerce Variable Product، Odoo product.attribute.*، PrestaShop
//    Combinations)
// المحرك: قالب لكل نشاط تجاري بحقوله ومحاور تشكيلاته وحدود صوره —
// واجهة إدخال واحدة تشتغل بكل القوالب دون تكرار كود، وقابلة للتوسع
// بإضافة أنشطة جديدة كسجل بيانات (وليس كوداً جديداً).
// ============================================================

// ---------- أنواع حقول الإدخال ----------
enum FieldType { text, number, select, multi }

class ProductFieldSpec {
  final String key; // مفتاح التخزين في attributesJson
  final String label; // التسمية العربية
  final FieldType type;
  final List<String> options; // لـ select/multi
  final String unit; // وحدة العرض (مل، سم، وات…)
  final bool required;
  final String hint;

  const ProductFieldSpec({
    required this.key,
    required this.label,
    required this.type,
    this.options = const [],
    this.unit = '',
    this.required = false,
    this.hint = '',
  });
}

/// محور تشكيلات — سمة تتكرر مع كل توليفة (اللون × المقاس مثلاً)
class VariantAxisSpec {
  final String key; // اللون / المقاس / الحجم / القماش…
  final String label;
  final List<String> options; // قيم مقترحة سريعة (التاجر يضيف ما يشاء)
  final bool withImage; // محور يحمل صورة لكل قيمة (اللون غالباً)

  const VariantAxisSpec({required this.key, required this.label, this.options = const [], this.withImage = false});
}

class ProductTemplateSpec {
  final String id; // يطابق store_sections.kind
  final String label;
  final String emoji;
  final int photoLimitDefault; // الافتراضي — يُتجاوز من إعدادات النظام
  final bool photo360; // عرض 360 درجة/صور متعددة (أثاث وأرائك)
  final List<ProductFieldSpec> fields;
  final List<VariantAxisSpec> axes; // محاور التشكيلات (فارغ = منتج بلا تشكيلات)
  final String priceHint; // توجيه التسعير المناسب للنشاط

  const ProductTemplateSpec({
    required this.id,
    required this.label,
    required this.emoji,
    required this.photoLimitDefault,
    this.photo360 = false,
    required this.fields,
    required this.axes,
    this.priceHint = '',
  });
}

// ---------- قيم محاور شائعة ----------
const List<String> kColorValues = ['أسود', 'أبيض', 'كحلي', 'بيج', 'بني', 'رمادي', 'أحمر', 'أزرق', 'ذهبي', 'وردي', 'أخضر', 'بنفسجي'];
const List<String> kClothingSizes = ['S', 'M', 'L', 'XL', 'XXL', '38', '39', '40', '41', '42', '43', '44', 'وسط', 'كبير'];
const List<String> kShoeSizes = ['38', '39', '40', '41', '42', '43', '44', '45', '46'];
const List<String> kFoodSizes = ['صغير', 'وسط', 'كبير', 'نص نفر', 'نفر', 'نفرين', 'عائلي'];
const List<String> kPerfumeSizes = ['30 مل', '50 مل', '75 مل', '100 مل', '150 مل', '200 مل'];
const List<String> kCapacitySizes = ['64GB', '128GB', '256GB', '512GB', '1TB'];
const List<String> kFabricValues = ['قطن', 'قماش خليجي', 'صوف', 'جلد طبيعي', 'جلد صناعي', 'كتان', 'حرير', 'بوليستر'];

// ---------- قوالب الأنشطة الـ 15 + العام ----------
const List<ProductTemplateSpec> kProductTemplates = [
  // 1) الملابس والأزياء — WooCommerce Variable Product النموذجي
  ProductTemplateSpec(
    id: 'CLOTHES',
    label: 'ملابس وأزياء',
    emoji: '👕',
    photoLimitDefault: 6,
    fields: [
      ProductFieldSpec(key: 'الماركة', label: 'الماركة', type: FieldType.text, hint: 'مثال: Zara, Adidasi'),
      ProductFieldSpec(key: 'الخامة', label: 'الخامة', type: FieldType.select, options: kFabricValues),
      ProductFieldSpec(key: 'الموديل', label: 'الموديل / رقم الموديل', type: FieldType.text),
      ProductFieldSpec(key: 'الجنس', label: 'الجنس', type: FieldType.select, options: ['رجالي', 'نسائي', 'أطفال', 'للجنسين']),
      ProductFieldSpec(key: 'الفئة العمرية', label: 'الفئة العمرية', type: FieldType.select, options: ['رضّع', 'أطفال', 'مراهقين', 'بالغين', 'كل الأعمار']),
      ProductFieldSpec(key: 'بلد الصنع', label: 'بلد الصنع', type: FieldType.text, hint: 'مثال: تركيا'),
    ],
    axes: [VariantAxisSpec(key: 'اللون', label: 'اللون', options: kColorValues, withImage: true), VariantAxisSpec(key: 'المقاس', label: 'المقاس', options: kClothingSizes)],
    priceHint: 'سعر ثابت — يمكن تعديل سعر كل تشكيلة من مصفوفة التشكيلات',
  ),
  // 2) الأحذية — مخزون لكل مقاس (نمط retail الحقيقي)
  ProductTemplateSpec(
    id: 'SHOES',
    label: 'أحذية وحقائب',
    emoji: '👟',
    photoLimitDefault: 4,
    fields: [
      ProductFieldSpec(key: 'الماركة', label: 'الماركة', type: FieldType.text),
      ProductFieldSpec(key: 'الخامة', label: 'الخامة', type: FieldType.select, options: ['جلد طبيعي', 'جلد صناعي', 'قماش', 'أفار', 'مطاط']),
      ProductFieldSpec(key: 'النوع', label: 'النوع', type: FieldType.select, options: ['كوتشي', 'رسمي', 'صندل', 'نعال', 'بووت', 'حقيبة']),
      ProductFieldSpec(key: 'الجنس', label: 'الجنس', type: FieldType.select, options: ['رجالي', 'نسائي', 'أطفال', 'للجنسين']),
      ProductFieldSpec(key: 'بلد الصنع', label: 'بلد الصنع', type: FieldType.text),
    ],
    axes: [VariantAxisSpec(key: 'اللون', label: 'اللون', options: kColorValues, withImage: true), VariantAxisSpec(key: 'المقاس', label: 'المقاس', options: kShoeSizes)],
    priceHint: 'سعر ثابت — والمخزون يُدار لكل مقاس من مصفوفة التشكيلات',
  ),
  // 3) المطاعم والكافيهات — uniCenta/Floreant: خيارات وأحجام وإضافات
  ProductTemplateSpec(
    id: 'FOOD',
    label: 'مطاعم وكافيهات',
    emoji: '🍽️',
    photoLimitDefault: 3,
    fields: [
      ProductFieldSpec(key: 'المكونات', label: 'المكونات', type: FieldType.text, hint: 'مثال: دجاج، صلصة خاصة، جبن'),
      ProductFieldSpec(key: 'الحرارة', label: 'درجة الحرارة', type: FieldType.select, options: ['ساخن', 'بارد', 'حسب الطلب']),
      ProductFieldSpec(key: 'الوزن/الحجم', label: 'الوزن أو الحجم', type: FieldType.text, hint: 'مثال: 350 غم، 500 مل'),
      ProductFieldSpec(key: 'الحار', label: 'الحار', type: FieldType.select, options: ['بدون', 'وسط', 'حار']),
    ],
    axes: [VariantAxisSpec(key: 'الحجم', label: 'الحجم', options: kFoodSizes)],
    priceHint: 'سعر حسب الخيارات (إضافات وأحجام) — أو سعر ثابت للوجبة الواحدة',
  ),
  // 4) السوبرماركت والبقالة — باركود + وحدة + صلاحية (نمط ERPNext Stock Item)
  ProductTemplateSpec(
    id: 'GROCERY',
    label: 'بقالة وسوبرماركت',
    emoji: '🛒',
    photoLimitDefault: 2,
    fields: [
      ProductFieldSpec(key: 'الماركة', label: 'العلامة التجارية', type: FieldType.text),
      ProductFieldSpec(key: 'بلد الصنع', label: 'بلد الصنع', type: FieldType.text),
      ProductFieldSpec(key: 'الحجم/الوزن', label: 'الحجم أو الوزن', type: FieldType.text, hint: 'مثال: 1 لتر، 500 غم'),
      ProductFieldSpec(key: 'تاريخ الصلاحية', label: 'تاريخ الصلاحية', type: FieldType.text, hint: 'صيغة: 2027-05-30'),
      ProductFieldSpec(key: 'طريقة الحفظ', label: 'طريقة الحفظ', type: FieldType.select, options: ['حرارة الغرفة', 'مبرد', 'مجمد']),
    ],
    axes: [VariantAxisSpec(key: 'الحجم', label: 'الحجم', options: ['صغير', 'وسط', 'كبير', '1 لتر', '2 لتر', '500 غم', '1 كيلو'])],
    priceHint: 'سعر ثابت بالوحدة — أو بالكيلو للمنتجات السائبة',
  ),
  // 5) الإلكترونيات والهواتف — مواصفات تقنية + سعة (نمط Magento Configurable)
  ProductTemplateSpec(
    id: 'ELECTRONICS',
    label: 'إلكترونيات وهواتف',
    emoji: '📱',
    photoLimitDefault: 3,
    fields: [
      ProductFieldSpec(key: 'الماركة', label: 'الماركة', type: FieldType.text),
      ProductFieldSpec(key: 'الموديل', label: 'الموديل', type: FieldType.text, hint: 'مثال: iPhone 15 Pro'),
      ProductFieldSpec(key: 'الذاكرة', label: 'الذاكرة RAM', type: FieldType.select, options: ['4GB', '6GB', '8GB', '12GB', '16GB']),
      ProductFieldSpec(key: 'الشاشة', label: 'الشاشة', type: FieldType.text, hint: 'مثال: 6.1 بوصة OLED'),
      ProductFieldSpec(key: 'المعالج', label: 'المعالج', type: FieldType.text),
      ProductFieldSpec(key: 'الضمان', label: 'الضمان', type: FieldType.select, options: ['بدون ضمان', 'ضمان شهر', 'ضمان 6 أشهر', 'ضمان سنة', 'ضمان سنتين']),
      ProductFieldSpec(key: 'الرقم التسلسلي', label: 'الرقم التسلسلي / IMEI', type: FieldType.text, hint: 'اختياري — يُثبت مع الفاتورة'),
    ],
    axes: [VariantAxisSpec(key: 'اللون', label: 'اللون', options: kColorValues, withImage: true), VariantAxisSpec(key: 'السعة', label: 'السعة', options: kCapacitySizes)],
    priceHint: 'سعر ثابت — وكل تشكيلة سعة/لون لها سعرها وباركودها',
  ),
  // 6) الأجهزة المنزلية — قدرة وسعة واستهلاك (نمط ERPNext Item Specifications)
  ProductTemplateSpec(
    id: 'APPLIANCES',
    label: 'أجهزة منزلية',
    emoji: '🔌',
    photoLimitDefault: 3,
    fields: [
      ProductFieldSpec(key: 'الماركة', label: 'الماركة', type: FieldType.text),
      ProductFieldSpec(key: 'القدرة', label: 'القدرة / قوة السحب', type: FieldType.text, hint: 'مثال: 2000 وات أو 250 بار'),
      ProductFieldSpec(key: 'السعة', label: 'السعة', type: FieldType.text, hint: 'مثال: 7 كيلو غسيل، 300 لتر ثلاجة'),
      ProductFieldSpec(key: 'استهلاك الطاقة', label: 'استهلاك الطاقة', type: FieldType.text, hint: 'مثال: فئة A++'),
      ProductFieldSpec(key: 'الأبعاد', label: 'الأبعاد (ط×ع×ا سم)', type: FieldType.text),
      ProductFieldSpec(key: 'الوزن', label: 'الوزن', type: FieldType.text),
      ProductFieldSpec(key: 'الضمان', label: 'الضمان', type: FieldType.select, options: ['بدون ضمان', 'ضمان 6 أشهر', 'ضمان سنة', 'ضمان سنتين', 'ضمان 5 سنوات']),
    ],
    axes: [VariantAxisSpec(key: 'اللون', label: 'اللون', options: kColorValues, withImage: true)],
    priceHint: 'سعر ثابت — غالباً بلا تشكيلات كثيرة',
  ),
  // 7) الأثاث والمفروشات — أبعاد + صور متعددة/360
  ProductTemplateSpec(
    id: 'FURNITURE',
    label: 'أثاث ومفروشات',
    emoji: '🛋️',
    photoLimitDefault: 8,
    photo360: true,
    fields: [
      ProductFieldSpec(key: 'الخامة', label: 'الخامة', type: FieldType.select, options: ['خشب طبيعي', 'MDF', 'خشب مضغوط', 'معدن', 'رخام', 'قشرة خشبية']),
      ProductFieldSpec(key: 'الطول سم', label: 'الطول (سم)', type: FieldType.number, unit: 'سم'),
      ProductFieldSpec(key: 'العرض سم', label: 'العرض (سم)', type: FieldType.number, unit: 'سم'),
      ProductFieldSpec(key: 'الارتفاع سم', label: 'الارتفاع (سم)', type: FieldType.number, unit: 'سم'),
      ProductFieldSpec(key: 'التصميم', label: 'التصميم', type: FieldType.text, hint: 'مثال: مودرن، كلاسيك'),
      ProductFieldSpec(key: 'بلد الصنع', label: 'بلد الصنع', type: FieldType.text),
      ProductFieldSpec(key: 'الضمان', label: 'الضمان', type: FieldType.select, options: ['بدون ضمان', 'ضمان سنة', 'ضمان سنتين']),
    ],
    axes: [VariantAxisSpec(key: 'اللون', label: 'اللون', options: kColorValues, withImage: true)],
    priceHint: 'سعر ثابت — صور متعددة أو 360° لعرض التصميم',
  ),
  // 8) الأرائك والمجالس — عدد المقاعد + القماش + حشوة (طلب العميل رقم 8)
  ProductTemplateSpec(
    id: 'SOFAS',
    label: 'أرائك ومجالس',
    emoji: '🛋️',
    photoLimitDefault: 8,
    photo360: true,
    fields: [
      ProductFieldSpec(key: 'عدد المقاعد', label: 'عدد المقاعد', type: FieldType.select, options: ['مقعد واحد', 'مقعدان', '3 مقاعد', '4 مقاعد', '6 مقاعد', '8 مقاعد', '10 مقاعد', 'عربي كامل']),
      ProductFieldSpec(key: 'الخامة', label: 'الخامة', type: FieldType.select, options: ['خشب طبيعي', 'معدن', 'جلد', 'قماش حديث']),
      ProductFieldSpec(key: 'القماش', label: 'نوع القماش', type: FieldType.select, options: ['قطيفة', 'كتان', 'صوف', 'شينيل', 'جلد طبيعي', 'جلد صناعي']),
      ProductFieldSpec(key: 'الحشوة', label: 'الحشوة', type: FieldType.select, options: ['إسفنج عالي الكثافة', 'ريش', 'إسفنج + ريش']),
      ProductFieldSpec(key: 'الطول سم', label: 'الطول (سم)', type: FieldType.number, unit: 'سم'),
      ProductFieldSpec(key: 'العرض سم', label: 'العرض (سم)', type: FieldType.number, unit: 'سم'),
      ProductFieldSpec(key: 'الارتفاع سم', label: 'الارتفاع (سم)', type: FieldType.number, unit: 'سم'),
    ],
    axes: [VariantAxisSpec(key: 'اللون', label: 'اللون', options: kColorValues, withImage: true), VariantAxisSpec(key: 'القماش', label: 'القماش', options: ['قطيفة', 'كتان', 'صوف', 'شينيل', 'جلد طبيعي', 'جلد صناعي'])],
    priceHint: 'سعر ثابت — صور متعددة أو 360° لعرض المجلس كاملاً',
  ),
  // 9) العطور ومستحضرات التجميل — حجم وتركيز وعائلة عطرية
  ProductTemplateSpec(
    id: 'PERFUMES',
    label: 'عطور وتجميل',
    emoji: '🌸',
    photoLimitDefault: 3,
    fields: [
      ProductFieldSpec(key: 'الماركة', label: 'الماركة', type: FieldType.text),
      ProductFieldSpec(key: 'التركيز', label: 'التركيز', type: FieldType.select, options: ['Extrait', 'Parfum', 'EDP', 'EDT', 'EDC', 'Body Mist']),
      ProductFieldSpec(key: 'العائلة العطرية', label: 'العائلة العطرية', type: FieldType.select, options: ['شرقي', 'زهري', 'خشبي', 'منعش', 'حلو', 'عود', 'توابل']),
      ProductFieldSpec(key: 'الحجم مل', label: 'الحجم (مل)', type: FieldType.select, options: kPerfumeSizes),
      ProductFieldSpec(key: 'المكونات الرئيسية', label: 'المكونات الرئيسية', type: FieldType.text, hint: 'مثال: عود، عنبر، ياسمين'),
      ProductFieldSpec(key: 'بلد الصنع', label: 'بلد الصنع', type: FieldType.text),
    ],
    axes: [VariantAxisSpec(key: 'الحجم', label: 'الحجم', options: kPerfumeSizes)],
    priceHint: 'سعر ثابت — غالباً سعر مختلف لكل حجم',
  ),
  // 10) الصيدليات — شكل دوائي وتركيز وشركة وصلاحية (نمط pharmacy batch/expiry)
  ProductTemplateSpec(
    id: 'PHARMACY',
    label: 'صيدلية ومنتجات طبية',
    emoji: '💊',
    photoLimitDefault: 2,
    fields: [
      ProductFieldSpec(key: 'التركيز', label: 'التركيز', type: FieldType.text, hint: 'مثال: 500 مغ'),
      ProductFieldSpec(key: 'الشكل الدوائي', label: 'الشكل', type: FieldType.select, options: ['أقراص', 'كبسولات', 'شراب', 'مرهم', 'قطرة', 'تحاميل', 'بخاخ', 'حقن']),
      ProductFieldSpec(key: 'العبوة', label: 'العبوة', type: FieldType.text, hint: 'مثال: 20 قرص، 100 مل'),
      ProductFieldSpec(key: 'الشركة المصنعة', label: 'الشركة المصنعة', type: FieldType.text),
      ProductFieldSpec(key: 'بلد الصنع', label: 'بلد الصنع', type: FieldType.text),
      ProductFieldSpec(key: 'تاريخ الصلاحية', label: 'تاريخ الصلاحية', type: FieldType.text, hint: 'صيغة: 2027-05-30'),
    ],
    axes: const [],
    priceHint: 'سعر ثابت بالعبوة',
  ),
  // 11) مواد البناء والأدوات — مقاس ووزن ومواصفات فنية (نمط UOM متعدد)
  ProductTemplateSpec(
    id: 'BUILDING',
    label: 'مواد بناء وأدوات',
    emoji: '🧱',
    photoLimitDefault: 2,
    fields: [
      ProductFieldSpec(key: 'النوع', label: 'النوع', type: FieldType.text, hint: 'مثال: أسمنت، حديد، مسامير'),
      ProductFieldSpec(key: 'المقاس', label: 'المقاس / المواصفة الفنية', type: FieldType.text, hint: 'مثال: 12 مم، 50 كجم'),
      ProductFieldSpec(key: 'الوزن', label: 'الوزن', type: FieldType.text),
      ProductFieldSpec(key: 'المقاومة', label: 'المقاومة / الجودة', type: FieldType.text, hint: 'مثال: مقاومة 400'),
      ProductFieldSpec(key: 'الماركة', label: 'الماركة', type: FieldType.text),
      ProductFieldSpec(key: 'وحدة البيع', label: 'وحدة البيع', type: FieldType.select, options: ['كيس', 'طن', 'متر', 'م²', 'قطعة', 'كوب', 'مكعب']),
    ],
    axes: [VariantAxisSpec(key: 'المقاس', label: 'المقاس', options: ['8 مم', '10 مم', '12 مم', '14 مم', '16 مم', '18 مم', '20 مم'])],
    priceHint: 'سعر بالوحدة — الكيس/الطن/المتر',
  ),
  // 12) قطع غيار السيارات — رقم القطعة والتوافق (نمط part number/OE/fitment)
  ProductTemplateSpec(
    id: 'AUTOPARTS',
    label: 'قطع غيار سيارات',
    emoji: '🚗',
    photoLimitDefault: 2,
    fields: [
      ProductFieldSpec(key: 'الشركة المصنعة', label: 'الشركة المصنعة', type: FieldType.text),
      ProductFieldSpec(key: 'رقم القطعة', label: 'رقم القطعة (OE/بديل)', type: FieldType.text, required: true, hint: 'مثال: 0445110268'),
      ProductFieldSpec(key: 'الموديل المتوافق', label: 'الموديلات المتوافقة', type: FieldType.text, hint: 'مثال: تويوتا كورولا 2014-2019'),
      ProductFieldSpec(key: 'سنة الصنع', label: 'سنة الصنع المناسبة', type: FieldType.text),
      ProductFieldSpec(key: 'الجودة', label: 'الجودة', type: FieldType.select, options: ['أصلي (Original)', 'بديل (Aftermarket)', 'مستعمل']),
      ProductFieldSpec(key: 'بلد الصنع', label: 'بلد الصنع', type: FieldType.text),
    ],
    axes: const [],
    priceHint: 'سعر ثابت — الباركود غالباً رقم القطعة',
  ),
  // 13) القرطاسية والمكتبات — نوع ومقاس ولون
  ProductTemplateSpec(
    id: 'STATIONERY',
    label: 'قرطاسية ومكتبات',
    emoji: '✏️',
    photoLimitDefault: 2,
    fields: [
      ProductFieldSpec(key: 'النوع', label: 'النوع', type: FieldType.text, hint: 'مثال: أقلام، دفاتر، حافظات'),
      ProductFieldSpec(key: 'المقاس', label: 'المقاس', type: FieldType.select, options: ['A4', 'A5', 'A6', 'B5', 'Foolscap', 'حجم صغير']),
      ProductFieldSpec(key: 'الماركة', label: 'الماركة', type: FieldType.text),
      ProductFieldSpec(key: 'العدد بالعلبة', label: 'العدد بالعلبة', type: FieldType.number),
    ],
    axes: [VariantAxisSpec(key: 'اللون', label: 'اللون', options: kColorValues, withImage: true)],
    priceHint: 'سعر ثابت بالقطعة أو بالعلبة',
  ),
  // 14) الخدمات والحجوزات — مدة وموعد (نمط booking)
  ProductTemplateSpec(
    id: 'SERVICES',
    label: 'خدمات وحجوزات',
    emoji: '🛠️',
    photoLimitDefault: 1,
    fields: [
      ProductFieldSpec(key: 'نوع الخدمة', label: 'نوع الخدمة', type: FieldType.text, hint: 'مثال: خياطة، صيانة، تركيب'),
      ProductFieldSpec(key: 'المدة', label: 'المدة المتوقعة', type: FieldType.text, hint: 'مثال: ساعة، يومان'),
      ProductFieldSpec(key: 'المكان', label: 'مكان تقديم الخدمة', type: FieldType.select, options: ['داخل المتجر', 'في موقع الزبون', 'عن بعد']),
      ProductFieldSpec(key: 'التغطية', label: 'نطاق التغطية / التفاصيل', type: FieldType.text),
    ],
    axes: const [],
    priceHint: 'سعر الخدمة — التوفر بالوقت (حجز مواعيد)',
  ),
  // 15) الوقود — لتر وبالقدر المالي (نمط الوقود الحالي في النظام)
  ProductTemplateSpec(
    id: 'FUEL',
    label: 'وقود ومحروقات',
    emoji: '⛽',
    photoLimitDefault: 1,
    fields: [
      ProductFieldSpec(key: 'نوع الوقود', label: 'نوع الوقود', type: FieldType.select, options: ['بنزين 90', 'بنزين 95', 'ديزل', 'غاز منزلي']),
      ProductFieldSpec(key: 'رقم الأوكتان', label: 'رقم الأوكتان', type: FieldType.text, hint: 'مثال: 90, 95'),
    ],
    axes: const [],
    priceHint: 'سعر بالوحدة (لتر) — الزبون يكتب المبلغ ويُحسب اللتر تلقائياً',
  ),
  // عام — بلا تخصيص قسري
  ProductTemplateSpec(
    id: 'GENERIC',
    label: 'عام',
    emoji: '📦',
    photoLimitDefault: 3,
    fields: [
      ProductFieldSpec(key: 'الماركة', label: 'الماركة', type: FieldType.text),
      ProductFieldSpec(key: 'بلد الصنع', label: 'بلد الصنع', type: FieldType.text),
    ],
    axes: [VariantAxisSpec(key: 'اللون', label: 'اللون', options: kColorValues, withImage: true), VariantAxisSpec(key: 'المقاس', label: 'المقاس', options: kClothingSizes)],
    priceHint: 'سعر ثابت أو بالوزن',
  ),
];

ProductTemplateSpec templateForKind(String kind) {
  for (final t in kProductTemplates) {
    if (t.id == kind) return t;
  }
  return kProductTemplates.last; // عام
}

/// حد عدد الصور لنشاط معين — من إعدادات النظام إن وُجد، وإلا الافتراضي
int photoLimitForTemplate(String kind, Map<String, String> settingsOverrides) {
  final override = settingsOverrides['photos.$kind'];
  final n = int.tryParse(override ?? '');
  if (n != null && n >= 1 && n <= 12) return n;
  return templateForKind(kind).photoLimitDefault;
}

/// توليد التشكيلات: محوران → الضرب التبادلي، محور واحد → قيمه مباشرة
/// (نفس منطق مولّد التشكيلات في PrestaShop/WooCommerce)
List<Map<String, String>> generateVariantCombos(List<(String, List<String>)> axesValues) {
  final axes = axesValues.where((a) => a.$2.isNotEmpty).toList();
  if (axes.isEmpty) return const [];
  var combos = [for (final v in axes.first.$2) {axes.first.$1: v}];
  for (final axis in axes.skip(1)) {
    final next = <Map<String, String>>[];
    for (final combo in combos) {
      for (final v in axis.$2) {
        next.add({...combo, axis.$1: v});
      }
    }
    combos = next;
  }
  return combos;
}

/// تسمية نصية للتشكيلة — تظهر للزبون والتاجر: «أسود / M»
String variantLabel(Map<String, String> options) => options.entries.where((e) => e.value.isNotEmpty).map((e) => e.value).join(' / ');
