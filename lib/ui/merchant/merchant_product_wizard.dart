// ============================================================
// A2Z HORIZON — معالج إدخال المنتجات (v16.11)
// طلب العميل 6/12: التاجر يدخل المنتج مرة واحدة فقط، والبيانات مفصولة
// عن التسعير والتسعير عن الكمية — بدون حذف وإعادة إدخال.
// الخطوة 1: بيانات فقط (الاسم مع الحجم، صور المنتج، الوصف، القسم والفئة،
//           نوع المنتج، الرقم التسلسلي اختياري، وحدة البيع وخطوة الزيادة)
// الخطوة 2: طريقة التسعير — واحدة فقط (ثابت / خيارات / وزن)
// الخطوة 3: مستويات البيع (تجزئة/جملة/جملة الجملة) + قاعدة قفل السعر الخاص
// الخطوة 4: الكمية والتوفر (محضّرة/مخزون/وقت خدمة/عند الطلب)
// نفس المعالج يخدم أزرار التعديل الثلاثة: تعديل المنتج (خطوة 1)،
// تعديل التسعير (خطوتا 2 و3)، تعديل الكمية/الوقت (خطوة 4) — كلها محفوظة
// بلا حذف، والحقل التسلسلي اختياري لا يجبر التاجر.
// ============================================================
import 'dart:convert';

import 'package:flutter/material.dart';
import '../../core/product_templates.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/image_pick_sheet.dart';
import '../common/widgets.dart';

/// مجموعات خيارات التسعير (نوع OPTIONS): الحجم/الإضافات مع فرق السعر
class PricingOption {
  String name;
  int extraMinor; // فرق السعر بالوحدات الصغرى
  PricingOption({required this.name, this.extraMinor = 0});
}

class PricingOptionGroup {
  String title;
  bool requiredGroup;
  List<PricingOption> options;
  PricingOptionGroup({required this.title, this.requiredGroup = true, List<PricingOption>? options}) : options = options ?? [];
  Map<String, Object?> toMap() => {
        'title': title,
        'required': requiredGroup,
        'options': [for (final o in options) {'name': o.name, 'extra': o.extraMinor}],
      };
  static PricingOptionGroup fromMap(Map<String, Object?> m) => PricingOptionGroup(
        title: (m['title'] ?? '') as String,
        requiredGroup: (m['required'] ?? true) == true,
        options: [
          for (final o in ((m['options'] ?? []) as List))
            PricingOption(name: (o['name'] ?? '') as String, extraMinor: ((o['extra'] ?? 0) as num).toInt()),
        ],
      );
}

String encodeOptionGroups(List<PricingOptionGroup> groups) => jsonEncode([for (final g in groups) g.toMap()]);

List<PricingOptionGroup> decodeOptionGroups(String json) {
  if (json.trim().isEmpty) return [];
  try {
    final list = jsonDecode(json) as List;
    return [for (final g in list) PricingOptionGroup.fromMap((g as Map).cast<String, Object?>())];
  } catch (_) {
    return [];
  }
}

/// أوقات توفر الخدمة — نافذة واحدة بسيطة: أيام + من/إلى
class ServiceAvailability {
  Set<String> days;
  String from;
  String to;
  ServiceAvailability({Set<String>? days, this.from = '09:00', this.to = '21:00'}) : days = days ?? {};

  static ServiceAvailability? parse(String json) {
    if (json.trim().isEmpty) return null;
    try {
      final m = jsonDecode(json) as Map;
      return ServiceAvailability(
        days: Set<String>.from(((m['days'] ?? []) as List).cast<String>()),
        from: (m['from'] ?? '09:00') as String,
        to: (m['to'] ?? '21:00') as String,
      );
    } catch (_) {
      return null;
    }
  }

  String encode() => jsonEncode({'days': days.toList(), 'from': from, 'to': to});

  /// نص مقروء: «متوفر من السبت إلى الخميس — 9:00 صباحاً حتى 9:00 مساءً»
  String humanLabel() {
    if (days.isEmpty) return 'أوقات التوفر غير محددة بعد';
    final order = kServiceDays;
    final chosen = order.where(days.contains).toList();
    if (chosen.length == 7) return 'متوفر كل الأيام — من $from إلى $to';
    return 'متوفر: ${chosen.join('، ')} — من $from إلى $to';
  }
}

const List<String> kServiceDays = ['السبت', 'الأحد', 'الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة'];

const List<String> kProductTypeKeys = ['READY', 'CUSTOMIZABLE', 'WEIGHT', 'SERVICE'];

String productTypeLabel(String t) {
  switch (t) {
    case 'CUSTOMIZABLE':
      return 'منتج قابل للتخصيص';
    case 'WEIGHT':
      return 'منتج بالوزن';
    case 'SERVICE':
      return 'خدمة حسب الطلب';
    default:
      return 'منتج جاهز';
  }
}

String productTypeHint(String t) {
  switch (t) {
    case 'CUSTOMIZABLE':
      return 'مطاعم وكافيهات — الزبون يختار الحجم والإضافات';
    case 'WEIGHT':
      return 'خضار ولحوم وعطارة — التسعير بالكيلو والوزن يحدد السعر';
    case 'SERVICE':
      return 'خياطة وصيانة وحجز — التوفر بالوقت وليس بالكمية';
    default:
      return 'بقالة وصيدلية وإلكترونيات — سعر ثابت وكمية مخزون';
  }
}

/// أيقونات مقترحة للمنتج (احتياط إن لم يلتقط التاجر صورة)
const List<String> kProductEmojiOptions = ['📦', '👕', '👟', '👗', '👠', '💄', '🧴', '🛋️', '📱', '🥘', '🍰', '🥤', '🍎', '💊', '🧺', '🍗'];

class MerchantProductWizard extends StatefulWidget {
  final int storeId;
  final Product? product; // وضع التعديل — تُعبأ كل الحقول منه
  final int initialStep; // 0 بيانات / 1 تسعير / 2 مستويات / 3 كمية ووقت
  final int? presetSectionId; // الإضافة من داخل قسم
  const MerchantProductWizard({super.key, required this.storeId, this.product, this.initialStep = 0, this.presetSectionId});

  @override
  State<MerchantProductWizard> createState() => _MerchantProductWizardState();
}

class _MerchantProductWizardState extends State<MerchantProductWizard> {
  static const List<String> _stepTitles = ['بيانات المنتج', 'طريقة التسعير', 'مستويات البيع', 'الكمية والتوفر'];

  late int _step = widget.initialStep.clamp(0, 3);

  // ---------- الخطوة 1: بيانات ----------
  final _nameCtrl = TextEditingController();
  final _sizeCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _serialCtrl = TextEditingController();
  final _unitCtrl = TextEditingController(text: 'قطعة');
  final _unitStepCtrl = TextEditingController(text: '1');
  final _costCtrl = TextEditingController();
  final List<String> _images = [];
  String _emoji = '📦';
  int? _sectionId;
  int? _categoryId;
  String _productType = 'READY';
  bool _imgBusy = false;
  // v16.14 محرك القوالب متعدد الأنشطة — دراسة WooCommerce/Odoo/PrestaShop:
  // حقول القالب → attributesJson، ومحاور التشكيلات → توليفات بمخزون وسعر
  // وباركود وصورة مستقلة (product_variants). حدود الصور من إعدادات النظام.
  Map<String, String> _attrValues = {}; // قيم حقول القالب
  final Map<String, Set<String>> _axisValues = {}; // قيم كل محور (اللون/المقاس/الحجم…)
  final List<_VariantRow> _combos = []; // التوليفات المولّدة والمعدّلة
  bool _combosBusy = false;
  Map<String, String> _settingsMap = {}; // إعدادات النظام — حدود الصور
  // v16.15 العروض عند الإدخال — السعر قبل/بعد الخصم وتاريخا البداية والنهاية
  MerchantOffer? _existingOffer;
  bool _offerOn = false;
  final _offerPriceCtrl = TextEditingController();
  DateTime _offerStart = DateTime.now();
  DateTime _offerEnd = DateTime.now().add(const Duration(days: 7));
  bool _spin360 = false; // v16.15 عارض 360 درجة (أثاث/أرائك)

  /// نوع نشاط القسم المحدد — يحدد القالب تلقائياً
  String get _sectionKind => _sections.where((s) => s.id == _sectionId).firstOrNull?.kind ?? 'GENERIC';
  ProductTemplateSpec get _template => templateForKind(_sectionKind);
  int get _maxPhotos => photoLimitForTemplate(_sectionKind, _settingsMap);

  // ---------- الخطوة 2: تسعير ----------
  String _pricingType = 'FIXED';
  final _basePriceCtrl = TextEditingController();
  final _unitPriceCtrl = TextEditingController();
  List<PricingOptionGroup> _groups = [];

  // ---------- الخطوة 3: مستويات البيع ----------
  final _wholesalePriceCtrl = TextEditingController();
  final _wholesaleMinCtrl = TextEditingController();
  final _bulkPriceCtrl = TextEditingController();
  final _bulkMinCtrl = TextEditingController();
  bool _specialOn = false;

  // ---------- الخطوة 4: كمية وتوفر ----------
  String _stockType = 'STOCK';
  final _qtyCtrl = TextEditingController();
  final Set<String> _days = {};
  String _fromTime = '09:00';
  String _toTime = '21:00';

  bool _saving = false;
  List<StoreSection> _sections = [];
  List<ProductCategory> _categories = [];

  @override
  void initState() {
    super.initState();
    final p = widget.product;
    if (p != null) {
      _nameCtrl.text = p.name;
      _sizeCtrl.text = p.sizeName;
      _descCtrl.text = p.desc;
      _serialCtrl.text = p.barcode;
      _unitCtrl.text = p.unit;
      _unitStepCtrl.text = _fmtStep(p.unitStep);
      _costCtrl.text = p.costPrice > 0 ? (p.costPrice ~/ 100).toString() : '';
      _images.addAll(p.images);
      if (_images.isEmpty && p.image.startsWith('data:')) _images.add(p.image);
      _emoji = p.emoji;
      for (final part in p.variants.split('|')) {
        final seg = part.trim();
        // v16.14: بيانات الإصدار القديم تهاجر للمحاور الجديدة تلقائياً
        if (seg.startsWith('المقاسات:')) _axisValues['المقاس'] = seg.substring('المقاسات:'.length).split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toSet();
        if (seg.startsWith('الألوان:')) _axisValues['اللون'] = seg.substring('الألوان:'.length).split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toSet();
      }
      _spin360 = p.spin360 == 1;
      // v16.14: سمات القالب المحفوظة (خامة/ماركة/ضمان/أبعاد…) + سمات نصية قديمة
      _attrValues = Map<String, String>.from(p.attributes);
      p.attributeSegments.forEach((k, v) {
        if (k != 'المقاسات' && k != 'الألوان' && !_attrValues.containsKey(k)) _attrValues[k] = v;
      });
      _sectionId = p.sectionId ?? widget.presetSectionId;
      _categoryId = p.categoryId;
      _productType = p.productType;
      _pricingType = p.pricingType;
      _basePriceCtrl.text = p.price > 0 ? (p.price ~/ 100).toString() : '';
      _unitPriceCtrl.text = p.unitPrice > 0 ? (p.unitPrice ~/ 100).toString() : '';
      _groups = decodeOptionGroups(p.optionsJson);
      _wholesalePriceCtrl.text = p.wholesalePrice > 0 ? (p.wholesalePrice ~/ 100).toString() : '';
      // أدنى الكميات تُخزن بالخطوات — تُعرض للتعديل بوحدات التاجر
      _wholesaleMinCtrl.text = p.unitsNumText(p.stepsToUnits(p.wholesaleMinQty));
      _bulkPriceCtrl.text = p.bulkPrice > 0 ? (p.bulkPrice ~/ 100).toString() : '';
      _bulkMinCtrl.text = p.unitsNumText(p.stepsToUnits(p.bulkMinQty));
      _specialOn = p.hasSpecialPrice;
      _stockType = p.stockType;
      _qtyCtrl.text = p.tracksQuantity ? _fmtStep(p.stepsToUnits(p.stock)) : '';
      final av = ServiceAvailability.parse(p.availableTimesJson);
      if (av != null) {
        _days.addAll(av.days);
        _fromTime = av.from;
        _toTime = av.to;
      }
    } else {
      _sectionId = widget.presetSectionId;
      if (widget.presetSectionId == null) _stockType = 'STOCK';
    }
    _loadMeta();
    // v16.14: تحميل تشكيلات المنتج الموجودة في وضع التعديل
    if (p != null) {
      Future.microtask(() async {
        final app = context.read<AppState>();
        final rows = await app.repo.variantsOf(p.id);
        if (!mounted || rows.isEmpty) return;
        setState(() {
          for (final v in rows) {
            _combos.add(_VariantRow(
              options: v.options,
              image: v.image,
              priceCtrl: TextEditingController(text: v.price != null && v.price! > 0 ? (v.price! ~/ 100).toString() : ''),
              qtyCtrl: TextEditingController(text: v.stockSteps > 0 ? _fmtStep(v.stockSteps.toDouble()) : ''),
              barcodeCtrl: TextEditingController(text: v.barcode),
            ));
          }
        });
      });
    }
  }

  String _fmtStep(double v) => v == v.roundToDouble() ? v.round().toString() : v.toString();

  Future<void> _loadMeta() async {
    final app = context.read<AppState>();
    final secs = await app.repo.sectionsOfStore(widget.storeId);
    final cats = await app.repo.categoriesOfStore(widget.storeId);
    final settings = await app.repo.systemSettingsAll();
    // v16.15: العرض الحي الحالي للمنتج (وضع التعديل)
    MerchantOffer? existingOffer;
    if (widget.product != null) {
      final offers = await app.repo.activeOffersByProduct(widget.storeId);
      existingOffer = offers[widget.product!.id];
    }
    if (!mounted) return;
    setState(() {
      _sections = secs;
      _categories = cats;
      _settingsMap = settings;
      if (existingOffer != null) {
        _existingOffer = existingOffer;
        _offerOn = true;
        _offerPriceCtrl.text = ((existingOffer.offerPrice ?? 0) ~/ 100).toString();
        if (existingOffer.startsAt.isNotEmpty) {
          final s0 = DateTime.tryParse(existingOffer.startsAt);
          if (s0 != null) _offerStart = s0;
        }
        if (existingOffer.expiresAt.isNotEmpty) {
          final e0 = DateTime.tryParse(existingOffer.expiresAt);
          if (e0 != null) _offerEnd = e0;
        }
      }
      // القسم المحدد مسبقاً إن كان موجوداً — وإلا أول قسم ظاهر
      if (_sectionId != null && !secs.any((s) => s.id == _sectionId)) _sectionId = null;
    });
  }

  // ============================================================
  // v16.14 المحاور والتشكيلات — نفس منطق مولّد التوليفات في PrestaShop
  // ============================================================

  /// توليد التشكيلات من قيم المحاور (ضرب تبادلي) — يبقي التعديلات السابقة
  void _generateCombos() {
    final axes = <(String, List<String>)>[];
    for (final axis in _template.axes) {
      final vals = _axisValues[axis.key]?.where((v) => v.trim().isNotEmpty).toList() ?? [];
      if (vals.isNotEmpty) axes.add((axis.key, vals));
    }
    final combos = generateVariantCombos(axes);
    final existing = {for (final r in _combos) variantLabel(r.options): r};
    setState(() {
      _combos.clear();
      for (final options in combos) {
        final old = existing[variantLabel(options)];
        _combos.add(_VariantRow(
          options: options,
          image: old?.image ?? '',
          priceCtrl: TextEditingController(text: old?.priceCtrl.text ?? ''),
          qtyCtrl: TextEditingController(text: old?.qtyCtrl.text ?? ''),
          barcodeCtrl: TextEditingController(text: old?.barcodeCtrl.text ?? ''),
        ));
      }
    });
  }

  Future<void> _pickComboImage(int index) async {
    if (_combosBusy) return;
    setState(() => _combosBusy = true);
    try {
      // v16.16.1: ورقة اختيار المصدر — الكاميرا أو المعرض (طلب العميل)
      final f = await A2ZImagePick.pick(context, maxWidth: 800, imageQuality: 65);
      if (f == null) {
        if (mounted) setState(() => _combosBusy = false);
        return;
      }
      final bytes = await f.readAsBytes();
      if (bytes.length > 220 * 1024) {
        if (mounted) {
          setState(() => _combosBusy = false);
          toast(context, 'حجم الصورة كبير — اختر صورة أصغر أو صوّر بإضاءة أفضل', error: true);
        }
        return;
      }
      if (mounted) {
        setState(() {
          _combos[index].image = 'data:image/jpeg;base64,${base64Encode(bytes)}';
          _combosBusy = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _combosBusy = false);
    }
  }

  @override
  void dispose() {
    for (final c in [_nameCtrl, _sizeCtrl, _descCtrl, _serialCtrl, _unitCtrl, _unitStepCtrl, _costCtrl, _basePriceCtrl, _unitPriceCtrl, _wholesalePriceCtrl, _wholesaleMinCtrl, _bulkPriceCtrl, _bulkMinCtrl, _qtyCtrl]) {
      c.dispose();
    }
    _offerPriceCtrl.dispose();
    // v16.14: متحكمات صفوف التشكيلات + حقول القالب + إضافة المحاور
    for (final r in _combos) {
      r.dispose();
    }
    for (final c in _attrFieldCtrlMap.values) {
      c.dispose();
    }
    for (final c in _axisAddCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  // ---------- التقاط صور المنتج: ورقة اختيار المصدر (كاميرا أو معرض) — الحد حسب نشاط القسم ----------
  Future<void> _pickImage() async {
    if (_imgBusy || _images.length >= _maxPhotos) {
      if (_images.length >= _maxPhotos) toast(context, 'الحد الأقصى $_maxPhotos صور لهذا النشاط', warning: true);
      return;
    }
    setState(() => _imgBusy = true);
    try {
      // v16.16.1: ورقة اختيار المصدر — الكاميرا أو المعرض (طلب العميل)
      final f = await A2ZImagePick.pick(context, maxWidth: 800, imageQuality: 65);
      if (f == null) {
        if (mounted) setState(() => _imgBusy = false);
        return;
      }
      final bytes = await f.readAsBytes();
      if (bytes.length > 220 * 1024) {
        if (mounted) {
          setState(() => _imgBusy = false);
          toast(context, 'حجم الصورة كبير — اختر صورة أصغر أو صوّر بإضاءة أفضل', error: true);
        }
        return;
      }
      if (mounted) {
        setState(() {
          _images.add('data:image/jpeg;base64,${base64Encode(bytes)}');
          _imgBusy = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _imgBusy = false);
    }
  }

  // ---------- v16.13 إضافة فئة جديدة من داخل المعالج مباشرة ----------
  Future<void> _quickAddCategory() async {
    final app = context.read<AppState>();
    final nameCtrl = TextEditingController();
    String emoji = '🏷️';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('فئة جديدة', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'اسم الفئة — مثل: عروض اليوم، فنايل، قمصان', border: OutlineInputBorder(), isDense: true),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                children: ['🏷️', '⚡', '🔥', '👗', '👟', '🛋️', '📱', '🍞', '⛽'].map((e) {
                  return InkWell(
                    onTap: () => setD(() => emoji = e),
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: emoji == e ? A2Z.primaryOf(ctx).withValues(alpha: 0.12) : Colors.transparent,
                        shape: BoxShape.circle,
                        border: Border.all(color: emoji == e ? A2Z.primaryOf(ctx) : A2Z.lineOf(ctx)),
                      ),
                      child: Text(e, style: const TextStyle(fontSize: 16)),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('تراجع')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('إضافة الفئة')),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    final name = nameCtrl.text.trim();
    if (name.length < 2) {
      toast(context, 'اسم الفئة قصير جداً', error: true);
      return;
    }
    final r = await app.repo.upsertCategory(ownerId: app.me!.id, storeId: widget.storeId, sectionId: _sectionId, name: name, emoji: emoji);
    if (!mounted) return;
    toast(context, r.message, error: !r.ok);
    if (!r.ok) return;
    await _loadMeta();
    if (!mounted) return;
    // تحديد الفئة الجديدة تلقائياً (نبحث بها بالاسم داخل القسم)
    setState(() {
      _categoryId = _categories.where((c) => c.name == name && (c.sectionId == _sectionId || c.sectionId == null)).firstOrNull?.id;
    });
  }

  // ---------- التحقق لكل خطوة ----------
  /// P3-9 (UX): خطأ اسم المنتج يظهر عند الحقل فور فشل التحقق — لا ينتظر
  String? _nameError;

  String? _validateStep(int s) {
    switch (s) {
      case 0:
        if (_nameCtrl.text.trim().length < 2) {
          _nameError = 'اكتب اسم المنتج (حرفان على الأقل)';
          return _nameError;
        }
        _nameError = null;
        if (_unitCtrl.text.trim().isEmpty) return 'وحدة البيع مطلوبة — مثال: نفر، كيلو، قطعة';
        final step = double.tryParse(_unitStepCtrl.text.trim());
        if (step == null || step <= 0) return 'خطوة الزيادة يجب أن تكون رقماً أكبر من صفر — مثال: 0.5';
        return null;
      case 1:
        if (_pricingType == 'FIXED') {
          if (Money.parse(_basePriceCtrl.text) <= 0) return 'أدخل السعر الثابت — مثال: علبة حليب = 2000';
        } else if (_pricingType == 'OPTIONS') {
          if (Money.parse(_basePriceCtrl.text) <= 0) return 'أدخل السعر الأساسي — مثال: برجر = 3000';
          if (_groups.isEmpty) return 'أضف مجموعة خيارات واحدة على الأقل — مثل: الحجم أو الإضافات';
          for (final g in _groups) {
            if (g.title.trim().isEmpty) return 'اكتب عنوان كل مجموعة خيارات';
            if (g.options.isEmpty) return 'المجموعة «${g.title}» بلا خيارات — أضف خياراً واحداً على الأقل';
            for (final o in g.options) {
              if (o.name.trim().isEmpty) return 'اكتب اسم كل خيار داخل «${g.title}»';
            }
          }
        } else {
          if (Money.parse(_unitPriceCtrl.text) <= 0) return 'أدخل سعر الوحدة — مثال: الكيلو = 1500';
          final st = double.tryParse(_unitStepCtrl.text.trim());
          if (st == null || st <= 0) return 'خطوة الزيادة مطلوبة للتسعير بالوزن — مثال: 0.5 كيلو';
        }
        return null;
      case 2:
        if (Money.parse(_basePriceCtrl.text) <= 0 && _pricingType != 'WEIGHT') return 'سعر التجزئة مطلوب — عد لخطوة التسعير';
        if (_pricingType == 'WEIGHT' && Money.parse(_unitPriceCtrl.text) <= 0) return 'سعر الوحدة مطلوب — عد لخطوة التسعير';
        final wsOn = _wholesalePriceCtrl.text.trim().isNotEmpty || Money.parse(_wholesalePriceCtrl.text) > 0;
        final bkOn = _bulkPriceCtrl.text.trim().isNotEmpty || Money.parse(_bulkPriceCtrl.text) > 0;
        if (Money.parse(_wholesalePriceCtrl.text) > 0) {
          final minQty = int.tryParse(_wholesaleMinCtrl.text.trim());
          if (minQty == null || minQty < 1) return 'أدنى كمية للجملة يجب أن تكون 1 على الأقل — مثال: من 12 فأكثر';
        }
        if (Money.parse(_bulkPriceCtrl.text) > 0) {
          final minQty = int.tryParse(_bulkMinCtrl.text.trim());
          if (minQty == null || minQty < 1) return 'أدنى كمية جملة الجملة يجب أن تكون 1 على الأقل — مثال: من 100 فأكثر';
          if (wsOn && minQty < (int.tryParse(_wholesaleMinCtrl.text.trim()) ?? 1)) {
            return 'أدنى كمية جملة الجملة يجب أن تكون ≥ أدنى كمية الجملة';
          }
        }
        if (_specialOn) {
          final tiers = (_pricingType == 'WEIGHT' && Money.parse(_unitPriceCtrl.text) > 0 ? 1 : Money.parse(_basePriceCtrl.text) > 0 ? 1 : 0) + (wsOn ? 1 : 0) + (bkOn ? 1 : 0);
          if (tiers < 2) return 'فعّل سعراً ثانياً لتتمكن من تفعيل السعر الخاص — قاعدة المنصة';
        }
        return null;
      case 3:
        if (_productType == 'SERVICE' || _stockType == 'TIME') {
          if (_days.isEmpty) return 'اختر أيام توفر الخدمة — مثال: من السبت إلى الخميس';
          return null;
        }
        if (_stockType == 'ON_DEMAND') return null;
        // v16.15: التحقق من صحة العرض الترويجي
        if (_offerOn) {
          final offerP = Money.parse(_offerPriceCtrl.text);
          final baseP = _pricingType == 'WEIGHT' ? Money.parse(_unitPriceCtrl.text) : Money.parse(_basePriceCtrl.text);
          if (offerP <= 0) return 'سعر العرض إجباري عند تفعيل العرض — مثال: 1500';
          if (baseP > 0 && offerP >= baseP) return 'سعر العرض يجب أن يكون أقل من السعر الأساسي';
          if (_offerEnd.isBefore(_offerStart)) return 'تاريخ نهاية العرض يجب أن يكون بعد البداية';
        }
        // v16.14: مع مصفوفة تشكيلات فيها كميات، مخزون المنتج = مجموع التشكيلات
        final hasComboQty = _combos.any((c) => (double.tryParse(c.qtyCtrl.text.trim()) ?? 0) > 0);
        if (hasComboQty) return null;
        final units = double.tryParse(_qtyCtrl.text.trim());
        if (units == null || units <= 0) {
          return _stockType == 'PREPARED' ? 'الكمية المحضّرة إجبارية — مثال: كبسة لحم حضّرت 20 صحن' : 'الكمية إجبارية — مثال: علبة حليب = 50 علبة';
        }
        return null;
    }
    return null;
  }

  Future<void> _next() async {
    final err = _validateStep(_step);
    if (err != null) {
      setState(() {}); // P3-9 (UX): الخطأ يظهر عند الحقل فوراً مع الإشعار
      toast(context, err, error: true);
      return;
    }
    if (_step < 3) {
      setState(() => _step += 1);
    } else {
      await _save();
    }
  }

  // ---------- الحفظ النهائي: كل المجموعات تُكتب معاً بلا حذف ----------
  Future<void> _save() async {
    for (int s = 0; s <= 3; s++) {
      final err = _validateStep(s);
      if (err != null) {
        setState(() => _step = s);
        toast(context, err, error: true);
        return;
      }
    }
    final app = context.read<AppState>();
    setState(() => _saving = true);
    final step = double.tryParse(_unitStepCtrl.text.trim()) ?? 1.0;
    final units = double.tryParse(_qtyCtrl.text.trim()) ?? 0;
    final isServiceTime = _productType == 'SERVICE' || _stockType == 'TIME';
    final tracksQty = (_stockType == 'PREPARED' || _stockType == 'STOCK') && !isServiceTime;
    final retailMinor = _pricingType == 'WEIGHT' ? 1 : Money.parse(_basePriceCtrl.text);
    final unitPriceMinor = _pricingType == 'WEIGHT' ? Money.parse(_unitPriceCtrl.text) : 0;
    // v16.14: مع تشكيلات مولّدة، مخزون المنتج = مجموع مخزون التشكيلات (نمط WooCommerce)
    final combosWithQty = _combos.where((c) => double.tryParse(c.qtyCtrl.text.trim()) != null && (double.tryParse(c.qtyCtrl.text.trim()) ?? 0) > 0).toList();
    final useVariantEngine = combosWithQty.isNotEmpty;
    final combosSumSteps = useVariantEngine
        ? combosWithQty.fold<int>(0, (sum, c) {
            final q = double.tryParse(c.qtyCtrl.text.trim()) ?? 0;
            return sum + (unitStep0 <= 0 ? q.round() : (q / step).round());
          })
        : 0;
    // stock بالخطوات: خطوات = الكمية ÷ خطوة الزيادة
    final stockSteps = useVariantEngine
        ? combosSumSteps.clamp(0, 1 << 30)
        : tracksQty
            ? (unitStep0 <= 0 ? units.round().clamp(1, 1 << 30) : (units / step).round().clamp(1, 1 << 30))
            : 0;
    // نص السمات المتوافق مع العروض القديمة — من قيم المحاور (اللون/المقاس)
    String segFor(String key, String legacy) {
      final vals = _axisValues[key]?.where((v) => v.trim().isNotEmpty).toList() ?? [];
      return vals.isEmpty ? '' : '$legacy: ${vals.join(", ")}';
    }

    final baseVariants = [segFor('المقاس', 'المقاسات'), segFor('اللون', 'الألوان'), segFor('الحجم', 'الأحجام'), segFor('القماش', 'الأقمشة')].where((s) => s.isNotEmpty).join(' | ');
    // سمات القالب تُحفظ في attributesJson (بنية معيارية) — لا حاجة لنصها في variants
    final variantsJsonText = '';
    // اسم الفئة النصي للتوافق مع الفلاتر القديمة
    final catName = _categoryId != null ? _categories.where((c) => c.id == _categoryId).firstOrNull?.name ?? '' : '';
    final attributesJsonText = _attrValues.isEmpty ? '' : jsonEncode(_attrValues);
    final r = await app.repo.upsertProduct(
      ownerId: app.me!.id,
      storeId: widget.storeId,
      productId: widget.product?.id,
      name: _nameCtrl.text,
      sizeName: _sizeCtrl.text,
      desc: _descCtrl.text,
      category: catName.isNotEmpty ? catName : (widget.product?.category ?? ''),
      price: retailMinor <= 0 ? 1 : retailMinor,
      wholesalePrice: Money.parse(_wholesalePriceCtrl.text) < 0 ? 0 : Money.parse(_wholesalePriceCtrl.text),
      // أدنى كمية الجملة يدخلها التاجر بوحدة البيع (من 12 وحدة فأكثر) —
      // تُخزن بالخطوات لتتطابق مع عداد السلة: 12 نفر × خطوة 0.5 = 24 خطوة
      wholesaleMinQty: _minUnitsToSteps(_wholesaleMinCtrl.text),
      bulkPrice: Money.parse(_bulkPriceCtrl.text) < 0 ? 0 : Money.parse(_bulkPriceCtrl.text),
      bulkMinQty: _minUnitsToSteps(_bulkMinCtrl.text),
      stock: stockSteps,
      emoji: _emoji,
      sectionId: _sectionId,
      unit: _unitCtrl.text,
      unitStep: step,
      barcode: _serialCtrl.text,
      costPrice: Money.parse(_costCtrl.text) < 0 ? 0 : Money.parse(_costCtrl.text),
      categoryId: _categoryId,
      productType: _productType,
      pricingType: _pricingType,
      optionsJson: _pricingType == 'OPTIONS' ? encodeOptionGroups(_groups) : '',
      unitPrice: unitPriceMinor,
      stockType: isServiceTime ? 'TIME' : _stockType,
      availableTimesJson: isServiceTime ? ServiceAvailability(days: _days, from: _fromTime, to: _toTime).encode() : '',
      isSpecialPrice: _specialOn ? 1 : 0,
      imagesJson: _images.isNotEmpty ? jsonEncode(_images) : '',
      variants: baseVariants,
      variantsJson: variantsJsonText,
      attributesJson: attributesJsonText,
      spin360: _spin360 ? 1 : 0,
    );
    // v16.14: حفظ التشكيلات المستقلة (سعر/كمية/باركود/صورة) بعد نجاح المنتج
    final productId = r.entityId ?? widget.product?.id;
    if (r.ok && productId != null) {
      if (useVariantEngine) {
        final variantsPayload = [for (final c in combosWithQty) (
          options: c.options,
          price: Money.parse(c.priceCtrl.text) > 0 ? Money.parse(c.priceCtrl.text) : null,
          priceDelta: 0,
          stockSteps: () {
            final q = double.tryParse(c.qtyCtrl.text.trim()) ?? 0;
            return (unitStep0 <= 0 ? q.round() : (q / step).round()).clamp(0, 1 << 30);
          }(),
          barcode: c.barcodeCtrl.text.trim(),
          image: c.image,
        )];
        final vr = await app.repo.saveProductVariants(ownerId: app.me!.id, storeId: widget.storeId, productId: productId, variants: variantsPayload);
        if (!mounted) return;
        if (!vr.ok) {
          // v16.15: مزامنة العرض الترويجي — إنشاء/تحديث/إلغاء حسب مفتاح التاجر
    final basePriceForOffer = _pricingType == 'WEIGHT' ? unitPriceMinor : retailMinor;
    if (r.ok && _offerOn) {
      final offerPriceMinor = Money.parse(_offerPriceCtrl.text);
      if (offerPriceMinor > 0 && offerPriceMinor < basePriceForOffer) {
        await app.repo.upsertProductOffer(
          ownerId: app.me!.id,
          storeId: widget.storeId,
          productId: productId,
          offerPrice: offerPriceMinor,
          startsAt: _offerStart.toIso8601String(),
          expiresAt: _offerEnd.toIso8601String(),
        );
      }
    } else if (r.ok && widget.product != null && !_offerOn && _existingOffer != null) {
      await app.repo.upsertProductOffer(
        ownerId: app.me!.id,
        storeId: widget.storeId,
        productId: widget.product!.id,
        offerPrice: 0,
        startsAt: '',
        expiresAt: '',
        remove: true,
      );
    }
    setState(() => _saving = false);
          toast(context, 'حُفظ المنتج لكن تعذر حفظ التشكيلات: ${vr.message}', error: true);
          return;
        }
      } else if (widget.product != null) {
        // تاجر حذف كل التوليدات — تفرّغ التشكيلات القديمة
        final rows = await app.repo.variantsOf(widget.product!.id);
        if (rows.isNotEmpty) {
          await app.repo.saveProductVariants(ownerId: app.me!.id, storeId: widget.storeId, productId: widget.product!.id, variants: const []);
        }
      }
    }
    setState(() => _saving = false);
    if (!mounted) return;
    toast(context, r.message, error: !r.ok);
    if (r.ok) Navigator.pop(context);
  }

  double get unitStep0 => double.tryParse(_unitStepCtrl.text.trim()) ?? 1.0;

  /// تحويل أدنى كمية الجملة من وحدات التاجر إلى خطوات العداد
  int _minUnitsToSteps(String text) {
    final units = double.tryParse(text.trim());
    if (units == null || units <= 0) return 1;
    final s = (units / unitStep0).round();
    return s < 1 ? 1 : s;
  }

  // ============================================================
  // الواجهة
  // ============================================================
  @override
  Widget build(BuildContext context) {
    final isEdit = widget.product != null;
    return Scaffold(
      appBar: A2ZAppBar(
        title: isEdit ? 'تعديل: ${widget.product!.name}' : 'إضافة منتج جديد',
        subtitle: isEdit ? 'عدّل ما تريد واحفظ — لا حاجة لإعادة إدخال المنتج' : '4 خطوات: بيانات ← تسعير ← مستويات بيع ← كمية وتوفر',
      ),
      body: Column(
        children: [
          _buildStepHeader(context),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                if (_step == 0) _buildStepData(context),
                if (_step == 1) _buildStepPricing(context),
                if (_step == 2) _buildStepLevels(context),
                if (_step == 3) _buildStepStock(context),
              ],
            ),
          ),
          _buildBottomBar(context),
        ],
      ),
    );
  }

  // ---------- ترويسة الخطوات ----------
  Widget _buildStepHeader(BuildContext context) {
    final icons = [Icons.info_outline_rounded, Icons.sell_outlined, Icons.layers_outlined, Icons.inventory_2_outlined];
    return Container(
      color: A2Z.primaryOf(context).withValues(alpha: 0.05),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          for (int i = 0; i < 4; i++) ...[
            Expanded(
              child: InkWell(
                onTap: i <= _step ? () => setState(() => _step = i) : null,
                borderRadius: BorderRadius.circular(12),
                child: Column(
                  children: [
                    CircleAvatar(
                      radius: 15,
                      backgroundColor: i == _step ? A2Z.primaryOf(context) : (i < _step ? A2Z.okOf(context).withValues(alpha: 0.2) : A2Z.lineOf(context)),
                      child: i < _step
                          ? Icon(Icons.check_rounded, size: 15, color: A2Z.okOf(context))
                          : Icon(icons[i], size: 15, color: i == _step ? Theme.of(context).colorScheme.onPrimary : A2Z.ink3Of(context)),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      _stepTitles[i],
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w600,
                        color: i == _step ? A2Z.primaryOf(context) : A2Z.ink3Of(context),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ),
            if (i < 3) Container(width: 16, height: 2, color: i < _step ? A2Z.okOf(context) : A2Z.lineOf(context)),
          ],
        ],
      ),
    );
  }

  // ---------- الخطوة 1: بيانات المنتج — بدون سعر وبدون كمية ----------
  Widget _buildStepData(BuildContext context) {
    // فئات القسم المحدد + الفئات العامة — التاجر يختار أقرب فئة لمنتجه
    final catsForSection = _categories.where((c) => c.sectionId == _sectionId || c.sectionId == null).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _infoCard(context, 'ابدأ بالقسم ثم الفئة ثم نوع المنتج — القسم يحدد السمات وحدود الصور تلقائياً', 'القسم = طريقة الإدخال المناسبة لنشاطك، والفئة = تقسيم دقيق لمنتجات القسم (فنايل، قمصان، عروض اليوم…)'),
        const SizedBox(height: 12),

        // ---------- القسم والفئة — في المقدمة (طلب العميل: القسم أول حاجة وبعدين الفئة) ----------
        Builder(builder: (ctx) {
          final kind = _sectionKind;
          return _sectionCard(
            ctx,
            title: 'القسم (طريقة الإدخال) والفئة (تقسيم المنتجات)',
            icon: Icons.category_outlined,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<int>(
                  initialValue: _sectionId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'القسم — أقسام إدخال المنتجات', border: OutlineInputBorder(), isDense: true),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('بلا قسم (يظهر في عام)', style: TextStyle(fontSize: 13))),
                    for (final s in _sections) DropdownMenuItem(value: s.id, child: Text('${s.emoji} ${s.name} — ${sectionKindLabel(s.kind)}', style: const TextStyle(fontSize: 13))),
                  ],
                  onChanged: (v) => setState(() {
                    _sectionId = v;
                    // الفئة مرتبطة بالقسم — تُصفَّر عند تغييره
                    if (_categoryId != null && !_categories.any((c) => c.id == _categoryId && c.sectionId == v)) _categoryId = null;
                    // الوقود: وحدة البيع لتر تلقائياً للمنتج الجديد
                    final newKind = _sections.where((s) => s.id == v).firstOrNull?.kind ?? 'GENERIC';
                    if (newKind == kSectionFuel && widget.product == null && _unitCtrl.text == 'قطعة') _unitCtrl.text = 'لتر';
                  }),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<int>(
                  initialValue: _categoryId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'فئة المنتج — مثل: فنايل، قمصان، عروض اليوم', border: OutlineInputBorder(), isDense: true),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('بلا فئة', style: TextStyle(fontSize: 13))),
                    for (final c in catsForSection.where((c) => c.isActive)) DropdownMenuItem(value: c.id, child: Text('${c.emoji} ${c.name}', style: const TextStyle(fontSize: 13))),
                  ],
                  onChanged: (v) => setState(() => _categoryId = v),
                ),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        catsForSection.isEmpty
                            ? 'لا توجد فئات لهذا القسم بعد — أضف فئة الآن أو اتركه بلا فئة'
                            : 'القسم الحالي: ${sectionKindLabel(kind)} — الصور حتى $_maxPhotos والسمات تظهر تلقائياً',
                        style: TextStyle(fontSize: 10.5, color: catsForSection.isEmpty ? A2Z.warnOf(ctx) : A2Z.ink3Of(ctx)),
                      ),
                    ),
                    const SizedBox(width: 6),
                    TextButton.icon(
                      onPressed: _quickAddCategory,
                      icon: const Icon(Icons.add_circle_outline_rounded, size: 16),
                      label: const Text('فئة جديدة', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                    ),
                  ],
                ),
              ],
            ),
          );
        }),
        const SizedBox(height: 12),

        // ---------- نوع المنتج — يحدد طريقة الإدخال والتوفر ----------
        _sectionCard(
          context,
          title: 'نوع المنتج — يحدد طريقة الإدخال والتوفر',
          icon: Icons.widgets_outlined,
          child: Column(
            children: [
              for (final t in kProductTypeKeys)
                ListTile(
                  onTap: () => setState(() {
                    _productType = t;
                    if (t == 'SERVICE') {
                      _stockType = 'TIME';
                    } else if (_stockType == 'TIME') {
                      _stockType = 'STOCK';
                    }
                  }),
                  leading: Icon(
                    _productType == t ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                    color: _productType == t ? A2Z.primaryOf(context) : A2Z.ink3Of(context),
                    size: 20,
                  ),
                  title: Text(productTypeLabel(t), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  subtitle: Text(productTypeHint(t), style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context))),
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _labeledField('اسم المنتج *', _nameCtrl, hint: 'مثال: رز بشاور', icon: Icons.shopping_bag_outlined, errorText: (_nameError != null && _nameCtrl.text.trim().length < 2) ? _nameError : null),
        const SizedBox(height: 10),
        _labeledField('الحجم / المقاس', _sizeCtrl, hint: 'مثال: نص نفر، نفر، كبير، 1 لتر — يظهر مع الاسم للزبون'),
        const SizedBox(height: 10),
        _labeledField('وصف ومواصفات المنتج', _descCtrl, hint: 'الماركة، الخامة، الاستخدام…', maxLines: 2),
        const SizedBox(height: 12),

        // ---------- صور المنتج (بدل رمز المنتج — طلب العميل) ----------
        _sectionCard(
          context,
          title: sectionPhotosTitle(_sectionKind),
          icon: Icons.add_a_photo_outlined,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  for (int i = 0; i < _images.length; i++)
                    Stack(
                      children: [
                        Container(
                          width: 74,
                          height: 74,
                          margin: const EdgeInsets.only(left: 8),
                          decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: A2Z.lineOf(context))),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(11),
                            child: ProductImage.memory(_images[i], fit: BoxFit.cover),
                          ),
                        ),
                        if (i == 0)
                          Positioned(
                            bottom: 2,
                            right: 10,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                              decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(6)),
                              child: const Text('رئيسية', style: TextStyle(fontSize: 8, color: Colors.white)),
                            ),
                          ),
                        Positioned(
                          top: -6,
                          left: 2,
                          child: InkWell(
                            onTap: () => setState(() => _images.removeAt(i)),
                            child: CircleAvatar(radius: 10, backgroundColor: A2Z.destructiveOf(context), child: Icon(Icons.close, size: 12, color: Theme.of(context).brightness == Brightness.dark ? Colors.black : Colors.white)),
                          ),
                        ),
                      ],
                    ),
                  if (_images.length < _maxPhotos)
                    InkWell(
                      onTap: _imgBusy ? null : _pickImage,
                      child: Container(
                        width: 74,
                        height: 74,
                        decoration: BoxDecoration(
                          color: A2Z.primaryOf(context).withValues(alpha: 0.06),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: A2Z.primaryOf(context).withValues(alpha: 0.4), width: 1.2),
                        ),
                        child: _imgBusy
                            ? const Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)))
                            : Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.camera_alt_outlined, color: A2Z.primaryOf(context)),
                                  const SizedBox(height: 2),
                                  Text('التقاط/اختيار', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: A2Z.primaryOf(context))),
                                ],
                              ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text('إن لم تلتقط صورة يُستخدم الرمز أدناه — الصور لا تظهر في فاتورة الكاشير المطبوعة', style: TextStyle(fontSize: 10, color: A2Z.ink3Of(context))),
            ],
          ),
        ),
        // ---------- v16.15 مفتاح عارض 360 درجة — الأثاث والأرائك ----------
        if (_template.photo360)
          Container(
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: A2Z.lineOf(context)), color: A2Z.surfaceOf(context)),
            child: Row(
              children: [
                Icon(Icons.view_in_ar_rounded, size: 20, color: A2Z.primaryOf(context)),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('عرض 360 درجة في صفحة المنتج', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: A2Z.inkOf(context))),
                      Text('صوّر المنتج من 4 زوايا فأكثر — يمر الزبون عليها بدوّار تلقائي وسحب بالإصبع', style: TextStyle(fontSize: 10, color: A2Z.ink3Of(context))),
                    ],
                  ),
                ),
                Switch(value: _spin360, onChanged: (v) => setState(() => _spin360 = v)),
              ],
            ),
          ),
        const SizedBox(height: 12),

        // ---------- v16.14 حقول القالب المتخصصة — تتغير حسب النشاط ----------
        if (_template.fields.isNotEmpty)
          _sectionCard(
            context,
            title: 'مواصفات ${_template.emoji} ${_template.label} — حقول متخصصة للنشاط',
            icon: Icons.rule_outlined,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final f in _template.fields) ...[
                  if (f.type == FieldType.text || f.type == FieldType.number)
                    TextField(
                      controller: _attrFieldCtrl(f.key),
                      keyboardType: f.type == FieldType.number ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text,
                      onChanged: (v) => _attrValues[f.key] = v,
                      decoration: InputDecoration(
                        labelText: f.required ? '${f.label} *' : '${f.label}${f.unit.isEmpty ? '' : ' (${f.unit})'}',
                        hintText: f.hint.isEmpty ? null : f.hint,
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                      style: const TextStyle(fontSize: 12.5),
                    ),
                  if (f.type == FieldType.select)
                    DropdownButtonFormField<String>(
                      initialValue: (_attrValues[f.key]?.isEmpty ?? true) ? null : _attrValues[f.key],
                      decoration: InputDecoration(labelText: f.label, border: const OutlineInputBorder(), isDense: true),
                      items: [
                        const DropdownMenuItem<String>(value: null, child: Text('— اختر —', style: TextStyle(fontSize: 12.5))),
                        for (final o in f.options) DropdownMenuItem<String>(value: o, child: Text(o, style: const TextStyle(fontSize: 12.5))),
                      ],
                      onChanged: (v) => setState(() => _attrValues[f.key] = v ?? ''),
                    ),
                  if (f.type == FieldType.multi)
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final o in f.options)
                          FilterChip(
                            label: Text(o, style: const TextStyle(fontSize: 11)),
                            selected: (_attrValues[f.key] ?? '').split(',').contains(o),
                            onSelected: (sel) => setState(() {
                              final cur = (_attrValues[f.key] ?? '').split(',')..removeWhere((e) => e.trim().isEmpty);
                              if (sel) {
                                cur.add(o);
                              } else {
                                cur.remove(o);
                              }
                              _attrValues[f.key] = cur.join(',');
                            }),
                          ),
                      ],
                    ),
                  const SizedBox(height: 8),
                ],
              ],
            ),
          ),
        if (_template.fields.isNotEmpty) const SizedBox(height: 12),

        // ---------- v16.14 محاور التشكيلات — اللون × المقاس… حسب النشاط ----------
        if (_template.axes.isNotEmpty)
          _sectionCard(
            context,
            title: 'محاور التشكيلات — كل توليفة لها سعر وكمية وباركود وصورة',
            icon: Icons.format_shapes_outlined,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('أضف قيم كل محور (ألوان: أسود، أبيض — مقاسات: M، L) ثم اضغط توليد التشكيلات', style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context))),
                const SizedBox(height: 8),
                for (final axis in _template.axes) ...[
                  Row(
                    children: [
                      Text('${axis.label}:', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: A2Z.inkOf(context))),
                      const Spacer(),
                      if (axis.withImage) Text('لكل قيمة صورة', style: TextStyle(fontSize: 9.5, color: A2Z.ink3Of(context))),
                    ],
                  ),
                  const SizedBox(height: 6),
                  _axisChips(axis),
                  const SizedBox(height: 10),
                ],
                FilledButton.icon(
                  onPressed: _generateCombos,
                  icon: const Icon(Icons.auto_awesome_rounded, size: 16),
                  label: const Text('توليد التشكيلات', style: TextStyle(fontWeight: FontWeight.w600)),
                ),
              ],
            ),
          ),

        // ---------- v16.14 مصفوفة التشكيلات المولّدة ----------
        if (_combos.isNotEmpty) ...[
          const SizedBox(height: 12),
          _sectionCard(
            context,
            title: 'مصفوفة التشكيلات (${_combos.length}) — املأ ما تحتاجه فقط',
            icon: Icons.grid_view_outlined,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('الكمية اختيارية لكل توليفة (المجموع = مخزون المنتج)، سعر التشكيلة يعوّض السعر الأساسي، والباركود يعمل في الكاشير وزر الزبون', style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context))),
                const SizedBox(height: 8),
                for (int i = 0; i < _combos.length; i++)
                  Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: A2Z.lineOf(context)), color: A2Z.softBgOf(context)),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            if (_combos[i].image.isNotEmpty)
                              InkWell(
                                onTap: _combosBusy ? null : () => _pickComboImage(i),
                                child: Container(
                                  width: 44,
                                  height: 44,
                                  clipBehavior: Clip.antiAlias,
                                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), border: Border.all(color: A2Z.lineOf(context))),
                                  child: ProductImage.memory(_combos[i].image, fit: BoxFit.cover),
                                ),
                              )
                            else if (_template.axes.any((a) => a.withImage))
                              InkWell(
                                onTap: _combosBusy ? null : () => _pickComboImage(i),
                                child: Container(
                                  width: 44,
                                  height: 44,
                                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), border: Border.all(color: A2Z.lineOf(context)), color: A2Z.surfaceOf(context)),
                                  child: Icon(Icons.add_a_photo_outlined, size: 16, color: A2Z.ink3Of(context)),
                                ),
                              ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(variantLabel(_combos[i].options), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                            ),
                            InkWell(
                              onTap: () => setState(() {
                                _combos[i].dispose();
                                _combos.removeAt(i);
                              }),
                              child: Icon(Icons.delete_outline_rounded, size: 18, color: A2Z.destructiveOf(context)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _combos[i].qtyCtrl,
                                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                decoration: InputDecoration(labelText: 'الكمية (${_unitCtrl.text})', border: const OutlineInputBorder(), isDense: true),
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: TextField(
                                controller: _combos[i].priceCtrl,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(labelText: 'سعر التشكيلة', border: OutlineInputBorder(), isDense: true),
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        TextField(
                          controller: _combos[i].barcodeCtrl,
                          decoration: const InputDecoration(labelText: 'باركود التشكيلة (اختياري — يعمل في الكاشير)', border: OutlineInputBorder(), isDense: true),
                          style: const TextStyle(fontSize: 12),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 12),
        _sectionCard(
          context,
          title: 'رمز احتياطي للمنتج',
          icon: Icons.emoji_emotions_outlined,
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final e in kProductEmojiOptions)
                InkWell(
                  onTap: () => setState(() => _emoji = e),
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: _emoji == e ? A2Z.primaryOf(context).withValues(alpha: 0.12) : Colors.transparent,
                      shape: BoxShape.circle,
                      border: Border.all(color: _emoji == e ? A2Z.primaryOf(context) : A2Z.lineOf(context)),
                    ),
                    child: Text(e, style: const TextStyle(fontSize: 17)),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // ---------- الرقم التسلسلي + الوحدة + التكلفة ----------
        _labeledField('الرقم التسلسلي / الباركود — إن وجد (اختياري)', _serialCtrl, hint: 'جوال، سماعة، دواء، علبة حليب… اتركه فارغاً لمن لا رقم له — التكرار يُرفض تلقائياً', icon: Icons.qr_code_scanner),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(child: _labeledField('وحدة البيع *', _unitCtrl, hint: 'نفر / كيلو / قطعة / كوب')),
            const SizedBox(width: 10),
            Expanded(child: _labeledField('خطوة الزيادة *', _unitStepCtrl, hint: 'مثال: 0.5 (نص نفر)')),
          ],
        ),
        const SizedBox(height: 6),
        _infoCard(
          context,
          'وحدة البيع ثابتة عند الإضافة ويمكن تغييرها عند التعديل',
          'مثال رز بشاور: وحدة «نفر» وخطوة 0.5 → الزبون يبدأ من نص نفر ويزيد: نص نفر ← 1 نفر ← 1.5 نفر، والسعر يزيد تلقائياً',
          small: true,
        ),
        const SizedBox(height: 10),
        _labeledField('سعر الشراء (اختياري — لحساب هامش الربح)', _costCtrl, hint: 'مثال: 1200', icon: Icons.payments_outlined),
        const SizedBox(height: 12),
        // توجيه التسعير المناسب للنشاط (من القالب — v16.14)
        if (_template.priceHint.isNotEmpty)
          _infoCard(context, 'تسعير ${_template.emoji} ${_template.label}', _template.priceHint),
        const SizedBox(height: 12),
        // وقود: تذكير التسعير بالوحدة (لتر) — الزبون يكتب المبلغ ويُحسب اللتر
        if (_sectionKind == kSectionFuel)
          _infoCard(
            context,
            'قسم وقود — سعّر المنتج بالوحدة (لتر) في خطوة التسعير',
            'مثال: بنزين 95 — سعر اللتر 1150، والزبون يكتب المبلغ (5000) فيُحسب اللتر تلقائياً في السلة',
          ),
        const SizedBox(height: 12),

        // ---------- v16.15 بطاقة العروض — السعر قبل/بعد الخصم وتواريخ العرض ----------
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _offerOn ? A2Z.warnOf(context).withValues(alpha: 0.45) : A2Z.lineOf(context)),
            color: _offerOn ? A2Z.warnSoftOf(context) : A2Z.surfaceOf(context),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.local_fire_department_rounded, size: 20, color: A2Z.warnOf(context)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text('عرض ترويجي على هذا المنتج', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: A2Z.inkOf(context))),
                  ),
                  Switch(value: _offerOn, onChanged: (v) => setState(() => _offerOn = v)),
                ],
              ),
              Text('السعر قبل الخصم يظهر مشطوباً والزبون يرى سعر العرض فقط — بفئة «عروض اليوم» في السوق', style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context))),
              if (_offerOn) ...[
                const SizedBox(height: 8),
                _labeledField('السعر بعد الخصم *', _offerPriceCtrl, hint: 'مثال: 1500', icon: Icons.sell_outlined),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () async {
                          final d = await showDatePicker(
                            context: context,
                            initialDate: _offerStart,
                            firstDate: DateTime.now().subtract(const Duration(days: 1)),
                            lastDate: DateTime.now().add(const Duration(days: 365)),
                          );
                          if (d != null) setState(() => _offerStart = d);
                        },
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: A2Z.lineOf(context))),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('بداية العرض', style: TextStyle(fontSize: 9.5, color: A2Z.ink3Of(context))),
                              Text('${_offerStart.year}-${_offerStart.month}-${_offerStart.day}', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: A2Z.inkOf(context))),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () async {
                          final d = await showDatePicker(
                            context: context,
                            initialDate: _offerEnd.isAfter(_offerStart) ? _offerEnd : _offerStart.add(const Duration(days: 7)),
                            firstDate: _offerStart,
                            lastDate: DateTime.now().add(const Duration(days: 730)),
                          );
                          if (d != null) setState(() => _offerEnd = DateTime(d.year, d.month, d.day, 23, 59));
                        },
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: A2Z.lineOf(context))),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('نهاية العرض', style: TextStyle(fontSize: 9.5, color: A2Z.ink3Of(context))),
                              Text('${_offerEnd.year}-${_offerEnd.month}-${_offerEnd.day}', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: A2Z.inkOf(context))),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  // ============================================================
  // v16.14 مساعدات محاور التشكيلات — شرائح قيم + إضافة حرية
  // ============================================================

  final Map<String, TextEditingController> _axisAddCtrls = {};
  final Map<String, TextEditingController> _attrFieldCtrlMap = {};

  /// متحكم حقل سمة القالب — يُنشأ مرة واحدة لكل مفتاح (لا يُعاد في كل بناء)
  TextEditingController _attrFieldCtrl(String key) {
    return _attrFieldCtrlMap.putIfAbsent(key, () {
      final c = TextEditingController(text: _attrValues[key] ?? '');
      c.addListener(() => _attrValues[key] = c.text);
      return c;
    });
  }

  Widget _axisChips(VariantAxisSpec axis) {
    final values = _axisValues[axis.key] ?? <String>{};
    final addCtrl = _axisAddCtrls.putIfAbsent(axis.key, () => TextEditingController());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final v in values)
              FilterChip(
                label: Text(v, style: TextStyle(fontSize: 11.5, color: Theme.of(context).colorScheme.onPrimary, fontWeight: FontWeight.w600)),
                selected: true,
                onSelected: (_) => setState(() => values.remove(v)),
                backgroundColor: A2Z.primaryOf(context),
                deleteIconColor: Theme.of(context).colorScheme.onPrimary.withValues(alpha: 0.7),
                onDeleted: () => setState(() => values.remove(v)),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: addCtrl,
                decoration: InputDecoration(
                  hintText: 'أضف قيمة للمحور ${axis.label}…',
                  border: const OutlineInputBorder(),
                  isDense: true,
                  suffixIcon: IconButton(
                    icon: Icon(Icons.add_circle_outline_rounded, size: 18, color: A2Z.primaryOf(context)),
                    onPressed: () {
                      final v = addCtrl.text.trim();
                      if (v.isEmpty) return;
                      setState(() {
                        _axisValues.putIfAbsent(axis.key, () => <String>{}).add(v);
                        addCtrl.clear();
                      });
                    },
                  ),
                ),
                style: const TextStyle(fontSize: 12.5),
                onSubmitted: (v) {
                  final val = v.trim();
                  if (val.isEmpty) return;
                  setState(() {
                    _axisValues.putIfAbsent(axis.key, () => <String>{}).add(val);
                    addCtrl.clear();
                  });
                },
              ),
            ),
            const SizedBox(width: 8),
            TextButton.icon(
              onPressed: () => setState(() {
                // القيم المقترحة من القالب — تُضاف كل دفعة واحدة
                _axisValues.putIfAbsent(axis.key, () => <String>{}).addAll(axis.options);
              }),
              icon: const Icon(Icons.bolt_rounded, size: 16),
              label: const Text('المقترحة', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
            ),
          ],
        ),
      ],
    );
  }

  // ---------- الخطوة 2: طريقة التسعير — واحدة فقط ----------
  Widget _buildStepPricing(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _infoCard(context, 'كيف تريد تسعير هذا المنتج؟ — فعّل طريقة واحدة فقط', 'عند تفعيل طريقة تنطفئ الطريقتان الأخريان تلقائياً'),
        const SizedBox(height: 12),
        _pricingCard(context, 'FIXED', 'سعر ثابت', 'للبقالة والصيدلية والملابس الجاهزة', 'علبة حليب = 2000', Icons.sell_outlined),
        _pricingCard(context, 'OPTIONS', 'سعر حسب الخيارات', 'للمطاعم والكافيهات', 'برجر أساسي 3000 + وسط 1000 + جبن 500', Icons.tune_outlined),
        _pricingCard(context, 'WEIGHT', 'سعر حسب الوحدة / الوزن', 'للخضار واللحوم والعطارة', 'طماطم: الكيلو 1500 — السعر = الكمية × سعر الوحدة', Icons.scale_outlined),
        const SizedBox(height: 12),
        if (_pricingType == 'FIXED') ...[
          _labeledField('السعر الثابت للخطوة (${_unitCtrl.text}) *', _basePriceCtrl, hint: 'مثال: 2000', icon: Icons.sell_outlined),
          const SizedBox(height: 8),
          Text('سعر «${_unitStepCtrl.text} ${_unitCtrl.text}» — مستويات البيع (جملة/جملة الجملة) تُضاف في الخطوة التالية', style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context))),
        ],
        if (_pricingType == 'OPTIONS') ...[
          _labeledField('السعر الأساسي *', _basePriceCtrl, hint: 'مثال: 3000', icon: Icons.sell_outlined),
          const SizedBox(height: 6),
          Text('السعر النهائي للزبون = الأساسي + مجموع الخيارات المختارة', style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context))),
          const SizedBox(height: 12),
          for (int gi = 0; gi < _groups.length; gi++) _groupEditor(context, gi),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('إضافة مجموعة خيارات (الحجم، الإضافات…)'),
            onPressed: () => setState(() => _groups.add(PricingOptionGroup(title: ''))),
          ),
        ],
        if (_pricingType == 'WEIGHT') ...[
          _labeledField('سعر الوحدة *', _unitPriceCtrl, hint: 'مثال: الكيلو = 1500', icon: Icons.scale_outlined),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: A2Z.primaryOf(context).withValues(alpha: 0.06), borderRadius: BorderRadius.circular(12)),
            child: Text(
              'أقل كمية يبيعها = ${_unitStepCtrl.text} ${_unitCtrl.text} (خطوة الزيادة من شاشة البيانات) — السعر يحسب تلقائياً: الكمية × سعر الوحدة.\nنصيحة: الزبون يستطيع الشراء بالمبلغ («بالفين سمك» يحسبها النظام كمية) — اختر خطوة صغيرة مثل 0.1 لبيع دقيق بالجرام للسمك والفواكه',
              style: TextStyle(fontSize: 11.5, height: 1.6, color: A2Z.inkSoftOf(context)),
            ),
          ),
        ],
      ],
    );
  }

  Widget _pricingCard(BuildContext context, String key, String title, String audience, String example, IconData icon) {
    final sel = _pricingType == key;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => setState(() => _pricingType = key),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: sel ? A2Z.primaryOf(context).withValues(alpha: 0.07) : A2Z.surfaceOf(context),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: sel ? A2Z.primaryOf(context) : A2Z.lineOf(context), width: sel ? 1.6 : 1),
          ),
          child: Row(
            children: [
              Icon(
                sel ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                color: sel ? A2Z.primaryOf(context) : A2Z.ink3Of(context),
                size: 22,
              ),
              Icon(icon, color: sel ? A2Z.primaryOf(context) : A2Z.ink3Of(context)),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: sel ? A2Z.primaryOf(context) : A2Z.inkOf(context))),
                    Text(audience, style: TextStyle(fontSize: 10.5, color: A2Z.inkSoftOf(context))),
                    Text(example, style: TextStyle(fontSize: 10, color: A2Z.ink3Of(context))),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _groupEditor(BuildContext context, int gi) {
    final g = _groups[gi];
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: A2Z.lineOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: TextEditingController(text: g.title),
                  onChanged: (v) => g.title = v,
                  decoration: const InputDecoration(labelText: 'عنوان المجموعة * (مثال: الحجم، الإضافات)', border: OutlineInputBorder(), isDense: true),
                ),
              ),
              IconButton(icon: Icon(Icons.delete_outline_rounded, color: A2Z.destructiveOf(context), size: 20), tooltip: 'حذف المجموعة', onPressed: () => setState(() => _groups.removeAt(gi))),
            ],
          ),
          SwitchListTile(
            value: g.requiredGroup,
            onChanged: (v) => setState(() => g.requiredGroup = v),
            title: Text('خيار إجباري — الزبون لا يضيف للسلة قبل اختياره', style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context))),
            dense: true,
            contentPadding: EdgeInsets.zero,
          ),
          for (int oi = 0; oi < g.options.length; oi++)
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: TextField(
                    controller: TextEditingController(text: g.options[oi].name),
                    onChanged: (v) => g.options[oi].name = v,
                    decoration: InputDecoration(labelText: 'الخيار ${oi + 1} (وسط، جبن…)', border: const OutlineInputBorder(), isDense: true),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: TextEditingController(text: g.options[oi].extraMinor > 0 ? (g.options[oi].extraMinor ~/ 100).toString() : ''),
                    onChanged: (v) => g.options[oi].extraMinor = Money.parse(v) < 0 ? 0 : Money.parse(v),
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'فرق السعر', border: OutlineInputBorder(), isDense: true),
                  ),
                ),
                IconButton(icon: const Icon(Icons.close, size: 16), onPressed: () => setState(() => g.options.removeAt(oi))),
              ],
            ),
          TextButton.icon(
            icon: const Icon(Icons.add, size: 16),
            label: const Text('إضافة خيار', style: TextStyle(fontSize: 12)),
            onPressed: () => setState(() => g.options.add(PricingOption(name: ''))),
          ),
        ],
      ),
    );
  }

  // ---------- الخطوة 3: مستويات البيع ----------
  Widget _buildStepLevels(BuildContext context) {
    final enabledTiers = (_pricingType == 'WEIGHT' ? (Money.parse(_unitPriceCtrl.text) > 0 ? 1 : 0) : (Money.parse(_basePriceCtrl.text) > 0 ? 1 : 0)) +
        (Money.parse(_wholesalePriceCtrl.text) > 0 ? 1 : 0) +
        (Money.parse(_bulkPriceCtrl.text) > 0 ? 1 : 0);
    final specialUnlocked = enabledTiers >= 2;
    final unitName = _unitCtrl.text.trim().isEmpty ? 'وحدة' : _unitCtrl.text.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _infoCard(context, 'كل طريقة تسعير تحتوي على 3 مستويات بيع — ولكل مستوى سعره وأقل كمية', 'الزبون لا يختار المستوى — الكمية هي التي تختاره: يطلب 1 بسعر التجزئة، ويزيد إلى 12 فيتحول تلقائياً لسعر الجملة'),
        const SizedBox(height: 12),
        _levelCard(
          context,
          title: 'تجزئة',
          icon: Icons.person_outline,
          requiredLevel: true,
          locked: true,
          priceCtrl: _pricingType == 'WEIGHT' ? _unitPriceCtrl : _basePriceCtrl,
          priceLabel: _pricingType == 'WEIGHT' ? 'سعر الوحدة (الكيلو) *' : 'سعر التجزئة *',
          minCtrl: null,
          note: 'أقل كمية: 1 ${unitStep0 == 1 ? unitName : '$unitStep0 $unitName'} — مفعّل دائماً (يُدخل في خطوة التسعير)',
        ),
        _levelCard(
          context,
          title: 'جملة',
          icon: Icons.storefront_outlined,
          priceCtrl: _wholesalePriceCtrl,
          priceLabel: 'سعر الجملة (أرخص من التجزئة)',
          minCtrl: _wholesaleMinCtrl,
          minLabel: 'أقل كمية — مثال: من 12 $unitName فأكثر',
          note: 'اترك السعر فارغاً لتعطيل المستوى',
        ),
        _levelCard(
          context,
          title: 'جملة الجملة',
          icon: Icons.local_shipping_outlined,
          priceCtrl: _bulkPriceCtrl,
          priceLabel: 'سعر جملة الجملة (أرخص سعر)',
          minCtrl: _bulkMinCtrl,
          minLabel: 'أقل كمية — مثال: من 100 $unitName فأكثر',
          note: 'اترك السعر فارغاً لتعطيل المستوى',
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: specialUnlocked ? A2Z.okOf(context).withValues(alpha: 0.06) : A2Z.warnOf(context).withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: specialUnlocked ? A2Z.okOf(context).withValues(alpha: 0.4) : A2Z.warnOf(context).withValues(alpha: 0.4)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(specialUnlocked ? Icons.lock_open_rounded : Icons.lock_rounded, size: 18, color: specialUnlocked ? A2Z.okOf(context) : A2Z.warnOf(context)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'طلب سعر خاص حسب الطلب — للتفاوض مع تجار الجملة الكبار',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: A2Z.inkOf(context)),
                    ),
                  ),
                  Switch(
                    value: _specialOn && specialUnlocked,
                    onChanged: specialUnlocked ? (v) => setState(() => _specialOn = v) : null,
                  ),
                ],
              ),
              Text(
                specialUnlocked
                    ? 'مفتوح — فعّلت $enabledTiers أسعار. الزبون يرى زر «اطلب سعر خاص» ويرسل الكمية والتاجر يرد بسعره'
                    : 'فعّل سعراً ثانياً لتتمكن من تفعيل السعر الخاص — التاجر الذي عنده سعر واحد فقط لا يحتاج تفاوضاً',
                style: TextStyle(fontSize: 10.5, height: 1.5, color: specialUnlocked ? A2Z.okOf(context) : A2Z.warnOf(context)),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _levelCard(
    BuildContext context, {
    required String title,
    required IconData icon,
    required TextEditingController priceCtrl,
    required String priceLabel,
    TextEditingController? minCtrl,
    String? minLabel,
    String? note,
    bool requiredLevel = false,
    bool locked = false,
  }) {
    final enabled = requiredLevel || priceCtrl.text.trim().isNotEmpty;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: enabled ? A2Z.primaryOf(context).withValues(alpha: 0.5) : A2Z.lineOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: enabled ? A2Z.primaryOf(context) : A2Z.ink3Of(context)),
              const SizedBox(width: 8),
              Text(title, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
              if (locked) ...[
                const SizedBox(width: 6),
                Icon(Icons.lock_rounded, size: 13, color: A2Z.ink3Of(context)),
              ],
              const Spacer(),
              if (note != null)
                Flexible(child: Text(note, textAlign: TextAlign.left, style: TextStyle(fontSize: 9.5, color: A2Z.ink3Of(context)))),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            controller: priceCtrl,
            readOnly: locked,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(labelText: priceLabel, border: const OutlineInputBorder(), isDense: true, suffixIcon: locked ? const Icon(Icons.lock_outline, size: 16) : null),
          ),
          if (minCtrl != null) ...[
            const SizedBox(height: 8),
            TextField(
              controller: minCtrl,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: minLabel, border: const OutlineInputBorder(), isDense: true, hintText: 'مثال: 12'),
            ),
          ],
        ],
      ),
    );
  }

  // ---------- الخطوة 4: الكمية والتوفر ----------
  Widget _buildStepStock(BuildContext context) {
    final unitName = _unitCtrl.text.trim().isEmpty ? 'وحدة' : _unitCtrl.text.trim();
    if (_productType == 'SERVICE') {
      return _buildServiceTimeEditor(context);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _infoCard(context, 'اختر نموذج التوفر المناسب لنشاطك — النظام يجبرك على الإدخال الصحيح', 'لا يوجد «متوفر دائماً» للمطاعم: الكمية المحضّرة إجبارية وعند 0 يتوقف الطلب تلقائياً'),
        const SizedBox(height: 12),
        _stockTypeCard(context, 'PREPARED', 'كمية محضّرة — إجباري', 'للمطاعم والكافيهات', 'مثال: كبسة لحم حضّرت اليوم 20 صحن — تنقص مع كل طلب وعند 0 يظهر: انتهت الكمية - غير متوفر اليوم، ولا تعود إلا بإضافة كمية جديدة', Icons.restaurant_outlined),
        _stockTypeCard(context, 'STOCK', 'كمية مخزون — إجباري', 'للبقالة والصيدلية والملابس', 'مثال: علبة حليب = 50 علبة — تنقص مع كل طلب وعند 0 تتوقف، وتضيف جديداً عند شراء بضاعة', Icons.inventory_2_outlined),
        _stockTypeCard(context, 'ON_DEMAND', 'متوفر عند الطلب — نموذج A2Z', 'للوسيط الذي لا يملك بضاعة', 'لا عداد ولا وقت — يظهر للزبون: متوفر عند الطلب', Icons.autorenew_outlined),
        const SizedBox(height: 12),
        if (_stockType != 'ON_DEMAND')
          _labeledField(
            _stockType == 'PREPARED' ? 'الكمية المحضّرة * (تستبدل السابقة عند التعديل)' : 'الكمية المتاحة للبيع *',
            _qtyCtrl,
            hint: 'مثال: 20',
            icon: Icons.format_list_numbered,
          ),
        if (_stockType != 'ON_DEMAND')
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'بالوحدة: $unitName — الزبون يطلب بخطوة الزيادة (${_unitStepCtrl.text} $unitName) والعداد ينقص تلقائياً مع كل طلب',
              style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context)),
            ),
          ),
      ],
    );
  }

  Widget _buildServiceTimeEditor(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _infoCard(context, 'الخدمات تعتمد على الوقت — وليست على الكمية', 'لا عداد كمية للخدمات: الزبون يرى «احجز موعد» ويختار من أوقات التوفر فقط، وعند انتهاء الوقت يختفي الحجز'),
        const SizedBox(height: 12),
        _sectionCard(
          context,
          title: 'أيام التوفر',
          icon: Icons.event_outlined,
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final d in kServiceDays)
                FilterChip(
                  label: Text(d, style: TextStyle(fontSize: 11.5, color: _days.contains(d) ? Theme.of(context).colorScheme.onPrimary : A2Z.inkOf(context), fontWeight: FontWeight.w600)),
                  selected: _days.contains(d),
                  onSelected: (v) => setState(() => v ? _days.add(d) : _days.remove(d)),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _sectionCard(
          context,
          title: 'ساعات العمل',
          icon: Icons.schedule_outlined,
          child: Row(
            children: [
              Expanded(child: _timeDropdown('من', _fromTime, (v) => setState(() => _fromTime = v!))),
              const SizedBox(width: 10),
              Expanded(child: _timeDropdown('إلى', _toTime, (v) => setState(() => _toTime = v!))),
            ],
          ),
        ),
        const SizedBox(height: 10),
        _infoCard(
          context,
          'مثال: خياط متوفر من السبت إلى الخميس 9 صباحاً – 9 مساءً',
          'الزبون يختار اليوم والساعة المتاحة فقط — لا يستطيع الحجز في وقت منتهٍ',
          small: true,
        ),
      ],
    );
  }

  List<String> _timeSlots() {
    final out = <String>[];
    for (int h = 0; h < 24; h++) {
      out.add('${h.toString().padLeft(2, '0')}:00');
      out.add('${h.toString().padLeft(2, '0')}:30');
    }
    return out;
  }

  Widget _timeDropdown(String label, String value, ValueChanged<String?> onChanged) {
    final slots = _timeSlots();
    if (!slots.contains(value)) slots.add(value);
    return DropdownButtonFormField<String>(
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(labelText: label, border: const OutlineInputBorder(), isDense: true),
      items: [for (final s in slots) DropdownMenuItem(value: s, child: Text(s, style: const TextStyle(fontSize: 12)))],
      onChanged: onChanged,
    );
  }

  Widget _stockTypeCard(BuildContext context, String key, String title, String audience, String example, IconData icon) {
    final sel = _stockType == key;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => setState(() => _stockType = key),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: sel ? A2Z.primaryOf(context).withValues(alpha: 0.07) : A2Z.surfaceOf(context),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: sel ? A2Z.primaryOf(context) : A2Z.lineOf(context), width: sel ? 1.6 : 1),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                sel ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                color: sel ? A2Z.primaryOf(context) : A2Z.ink3Of(context),
                size: 22,
              ),
              Icon(icon, color: sel ? A2Z.primaryOf(context) : A2Z.ink3Of(context)),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: sel ? A2Z.primaryOf(context) : A2Z.inkOf(context))),
                    Text(audience, style: TextStyle(fontSize: 10.5, color: A2Z.inkSoftOf(context))),
                    const SizedBox(height: 2),
                    Text(example, style: TextStyle(fontSize: 10, height: 1.4, color: A2Z.ink3Of(context))),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------- الشريط السفلي ----------
  Widget _buildBottomBar(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16 + 8),
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        border: Border(top: BorderSide(color: A2Z.lineOf(context))),
      ),
      child: Row(
        children: [
          if (_step > 0)
            OutlinedButton.icon(
              icon: const Icon(Icons.arrow_forward_rounded, size: 18),
              label: const Text('السابق'),
              onPressed: _saving ? null : () => setState(() => _step -= 1),
            ),
          const Spacer(),
          FilledButton.icon(
            icon: _saving
                ? SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Theme.of(context).colorScheme.onPrimary))
                : Icon(_step == 3 ? Icons.save_rounded : Icons.arrow_back_rounded, size: 18),
            label: Text(_step == 3 ? (widget.product != null ? 'حفظ التعديلات' : 'حفظ المنتج ونشره') : 'التالي'),
            onPressed: _saving ? null : _next,
          ),
        ],
      ),
    );
  }

  // ---------- عناصر مشتركة ----------
  Widget _infoCard(BuildContext context, String title, String sub, {bool small = false}) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: A2Z.primaryOf(context).withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: A2Z.primaryOf(context).withValues(alpha: 0.18)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: TextStyle(fontSize: small ? 11.5 : 12.5, fontWeight: FontWeight.w600, color: A2Z.primaryOf(context))),
          if (sub.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(sub, style: TextStyle(fontSize: small ? 10 : 11, height: 1.5, color: A2Z.inkSoftOf(context))),
          ],
        ],
      ),
    );
  }

  Widget _sectionCard(BuildContext context, {required String title, required IconData icon, required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: A2Z.lineOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 17, color: A2Z.primaryOf(context)),
              const SizedBox(width: 6),
              Expanded(child: Text(title, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: A2Z.inkOf(context)))),
            ],
          ),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }

  Widget _labeledField(String label, TextEditingController ctrl, {String hint = '', IconData? icon, int maxLines = 1, String? errorText}) {
    return TextField(
      controller: ctrl,
      maxLines: maxLines,
      keyboardType: label.contains('سعر') || label.contains('الكمية') || label.contains('خطوة') || label.contains('التكلفة')
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.text,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        errorText: errorText,
        prefixIcon: icon != null ? Icon(icon, size: 19) : null,
        border: const OutlineInputBorder(),
        isDense: true,
      ),
    );
  }
}

/// عرض صورة المنتج من Data URI (Base64) مع احتياط شبكة
class ProductImage extends StatelessWidget {
  final String src;
  final BoxFit fit;
  const ProductImage.memory(this.src, {super.key, this.fit = BoxFit.cover});

  @override
  Widget build(BuildContext context) {
    try {
      if (src.startsWith('data:')) {
        final b64 = src.substring(src.indexOf(',') + 1);
        return Image.memory(base64Decode(b64), fit: fit, gaplessPlayback: true, errorBuilder: (_, __, ___) => const SizedBox.shrink());
      }
      return Image.network(src, fit: fit, errorBuilder: (_, __, ___) => const SizedBox.shrink());
    } catch (_) {
      return const SizedBox.shrink();
    }
  }
}

// ============================================================
// شريط إجراءات المنتج — طلب العميل: 3 أزرار تعديل منفصلة
// [تعديل المنتج] البيانات والصور والوحدة — [تعديل التسعير] الطريقة
// والمستويات والسعر الخاص — [تعديل الكمية/الوقت] المحضّر/المخزون/الأوقات
// ============================================================
Future<void> showProductActionsSheet(BuildContext context, Product p, {required VoidCallback onChanged}) async {
  final app = context.read<AppState>();
  await showModalBottomSheet(
    context: context,
    backgroundColor: Theme.of(context).colorScheme.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 48, height: 5, margin: const EdgeInsets.only(bottom: 12), alignment: Alignment.center, decoration: BoxDecoration(color: A2Z.lineOf(ctx), borderRadius: BorderRadius.circular(10))),
            Row(
              children: [
                if (p.displayImage.startsWith('data:') || p.displayImage.startsWith('http'))
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: SizedBox(width: 44, height: 44, child: ProductImage.memory(p.displayImage)),
                  )
                else
                  Text(p.emoji, style: const TextStyle(fontSize: 26)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(p.displayName, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15, color: A2Z.inkOf(ctx))),
                      Text('${p.pricingTypeLabel} • ${p.stockTypeLabel}', style: TextStyle(fontSize: 11, color: A2Z.ink3Of(ctx))),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            _ActionTile(
              icon: Icons.edit_outlined,
              color: A2Z.primaryOf(ctx),
              title: 'تعديل المنتج',
              sub: 'الاسم مع الحجم، الصور، الوصف، القسم والفئة، الرقم التسلسلي، وحدة البيع',
              onTap: () async {
                Navigator.pop(ctx);
                await Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => MerchantProductWizard(storeId: p.storeId, product: p, initialStep: 0)),
                );
                onChanged();
              },
            ),
            _ActionTile(
              icon: Icons.sell_outlined,
              color: A2Z.royalBlue,
              title: 'تعديل التسعير',
              sub: 'طريقة التسعير، مستويات البيع الثلاثة، السعر الخاص',
              onTap: () async {
                Navigator.pop(ctx);
                await Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => MerchantProductWizard(storeId: p.storeId, product: p, initialStep: 1)),
                );
                onChanged();
              },
            ),
            _ActionTile(
              icon: Icons.inventory_2_outlined,
              color: A2Z.okOf(ctx),
              title: p.isTimeBased ? 'تعديل أوقات التوفر' : 'تعديل الكمية / الوقت',
              sub: p.isPreparedStock
                  ? 'إضافة كمية محضّرة جديدة — تعيد المنتج للبيع فوراً'
                  : p.isStockManaged
                      ? 'إضافة مخزون جديد أو تعديل الكمية'
                      : p.isTimeBased
                          ? 'أيام وساعات توفر الخدمة'
                          : 'نموذج التوفر عند الطلب',
              onTap: () async {
                Navigator.pop(ctx);
                await Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => MerchantProductWizard(storeId: p.storeId, product: p, initialStep: 3)),
                );
                onChanged();
              },
            ),
            const Divider(height: 18),
            _ActionTile(
              icon: p.active == 1 ? Icons.visibility_off_outlined : Icons.visibility_outlined,
              color: A2Z.warnOf(ctx),
              title: p.active == 1 ? 'إخفاء المنتج عن العملاء' : 'إظهار المنتج للعملاء',
              sub: 'الإخفاء يحفظ بيانات وأسعار المنتج دون حذف',
              onTap: () async {
                Navigator.pop(ctx);
                final db = await app.repo.db;
                await db.rawUpdate('UPDATE products SET active = ? WHERE id = ?', [p.active == 1 ? 0 : 1, p.id]);
                toast(context, p.active == 1 ? 'أُخفي المنتج عن العملاء' : 'أُظهر المنتج للعملاء');
                onChanged();
              },
            ),
            _ActionTile(
              icon: Icons.delete_outline_rounded,
              color: A2Z.destructiveOf(ctx),
              title: 'حذف المنتج نهائياً',
              sub: 'سجل الطلبات يحتفظ باسم المنتج وسعره لحظة البيع',
              onTap: () async {
                Navigator.pop(ctx);
                final ok = await A2ZDialogs.confirm(
                  context,
                  title: 'حذف «${p.displayName}»؟',
                  message: 'سيُحذف المنتج من القائمة والسلة نهائياً — سجل الطلبات القديمة يبقى محفوظاً.',
                  confirmLabel: 'حذف المنتج',
                  cancelLabel: 'تراجع',
                  danger: true,
                  icon: Icons.delete_outline_rounded,
                );
                if (!ok || !context.mounted) return;
                final r = await app.repo.deleteProduct(ownerId: app.me!.id, productId: p.id);
                toast(context, r.message, error: !r.ok);
                onChanged();
              },
            ),
          ],
        ),
      ),
    ),
  );
}

class _ActionTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String sub;
  final VoidCallback onTap;
  const _ActionTile({required this.icon, required this.color, required this.title, required this.sub, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        margin: const EdgeInsets.only(bottom: 6),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: A2Z.lineOf(context))),
        child: Row(
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: color)),
                  Text(sub, style: TextStyle(fontSize: 10, color: A2Z.ink3Of(context))),
                ],
              ),
            ),
            Icon(Icons.chevron_left_rounded, size: 18, color: A2Z.ink3Of(context)),
          ],
        ),
      ),
    );
  }
}

/// v16.14 صف في مصفوفة التشكيلات — توليفة بمخزون وسعر وباركود وصورة
class _VariantRow {
  final Map<String, String> options;
  String image;
  final TextEditingController priceCtrl;
  final TextEditingController qtyCtrl;
  final TextEditingController barcodeCtrl;

  _VariantRow({
    required this.options,
    this.image = '',
    required this.priceCtrl,
    required this.qtyCtrl,
    required this.barcodeCtrl,
  });

  void dispose() {
    priceCtrl.dispose();
    qtyCtrl.dispose();
    barcodeCtrl.dispose();
  }
}
