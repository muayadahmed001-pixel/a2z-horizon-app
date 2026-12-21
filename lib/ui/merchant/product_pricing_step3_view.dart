// ============================================================
// A2Z HORIZON — الشاشة (٣) التسعير والبيع — نظام ١-٢-٣ (v16.18.4)
// شاشة Scaffold مستقلة تماماً تُفتح مباشرة من بطاقة (٣) في الرئيسية:
//  • تعرض جميع المنتجات مع كميتها الحالية وفلاتر (الكل / غير مسعّر / مسعّر).
//  • التسعير الذكي حسب رمز المنتج — حرفياً من الملف المرجعي HTML:
//     – رمز الوجبات 🍔: «السعر الأساسي والأحجام» (صغير/وسط/كبير بأسعارها)
//       + «الإضافات والخيارات» (مجانية ومدفوعة مع مفتاح توفّر سريع)
//       → تُحفظ مجموعة خيارات «الحجم» + «الإضافات» (نوع OPTIONS).
//     – رموز الوزن/البقالة 🥩🐟🌶️🍎⛽🛒📦: «تفعيل البيع بالمبلغ» بسعر
//       الكيلو/اللتر المرجعي (الزبون يكتب المبلغ فيحسب النظام الكمية →
//       نوع WEIGHT) و/أو «تعدد وحدات البيع» بأسعار مستقلة (كيلو 4000
//       + ربع كيلو 1000 → مجموعة خيارات «وحدة البيع»).
//     – بقية الرموز: وحدة البيع من وحدات الرمز + مستويات الأسعار
//       (تجزئة إجباري / جملة / جملة الجملة / طلب السعر الخاص بقاعدة
//       القفل: سعران مفعّلان على الأقل).
//  • سطر سعر التكلفة بنفس حجم سطر الكمية (للتاجر فقط — لا يُرسل للعميل)،
//    يُدخل من الخطوة (١) ويُعدَّل من هنا مع التسعير.
//  • عند الحفظ يتفعّل المنتج ويظهر في تبويب «القائمة» فوراً.
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/product_symbols.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';
import 'merchant_product_wizard.dart' show PricingOption, PricingOptionGroup, decodeOptionGroups, encodeOptionGroups;
import 'step123_shared.dart';

class ProductPricingStep3View extends StatefulWidget {
  final int? initialStoreId;
  const ProductPricingStep3View({super.key, this.initialStoreId});

  @override
  State<ProductPricingStep3View> createState() => _ProductPricingStep3ViewState();
}

class _ProductPricingStep3ViewState extends State<ProductPricingStep3View> {
  int? _storeId;
  List<Product> _products = [];
  bool _loading = true;
  Object? _error; // دورة 22: فشل التحميل يظهر بطاقة إعادة محاولة بدل سبينر أبد
  String _search = '';
  String _filter = 'all'; // all | unpriced | priced

  final _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _bootstrap() async {
    final app = context.read<AppState>();
    int? sid = widget.initialStoreId;
    if (sid == null) {
      try {
        final stores = await app.repo.myStores(app.me!.id);
        if (stores.isNotEmpty) sid = stores.first.id;
      } catch (_) {}
    }
    if (!mounted) return;
    _storeId = sid;
    await _reload();
  }

  Future<void> _reload() async {
    final sid = _storeId;
    if (sid == null) return;
    final app = context.read<AppState>();
    try {
      final list = await app.repo.products(sid, onlyActive: false);
      if (!mounted) return;
      setState(() {
        _products = list;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      // دورة 22 (معيار إغلاق الدورة): خطأ التحميل يظهر بإعادة محاولة بدل سبينر أبد
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e;
      });
    }
  }

  List<Product> get _filtered {
    Iterable<Product> list = _products;
    final q = _search.trim().toLowerCase();
    if (q.isNotEmpty) {
      list = list.where((p) => '${p.name} ${p.desc} ${p.barcode}'.toLowerCase().contains(q));
    }
    if (_filter == 'unpriced') list = list.where((p) => p.price <= 0);
    if (_filter == 'priced') list = list.where((p) => p.price > 0);
    return list.toList();
  }

  /// زر الكاميرا: مسح الباركود ثم البحث به مباشرة —
  /// نفس نمط شاشة الكميات (٢) بتلوين هذه الشاشة (k123Amber)
  Future<void> _scanBarcode() async {
    final code = await scanBarcode123(context);
    if (!mounted || code == null || code.isEmpty) return;
    _searchCtrl.text = code;
    setState(() => _search = code);
    final found = _products.where((p) => p.barcode == code).length;
    toast(context, found > 0 ? 'الباركود يطابق $found منتج — سعّره مباشرة' : 'لا يوجد منتج بهذا الباركود ($code)', warning: found == 0);
  }

  Future<void> _savePricing(
    Product p, {
    required String unit,
    required String retailText,
    required String wholesaleText,
    required String bulkText,
    required bool special,
    String? costText,
    String? pricingType,
    int? unitPrice,
    String? optionsJson,
  }) async {
    // v16.18.3: سعر التكلفة — يُحلل إن وُجد ويُحفظ مع التسعير (للتاجر فقط)
    var effCost = -1; // -1 = لا تغيير
    final costTrim = (costText ?? '').trim();
    if (costTrim.isNotEmpty) {
      final c = Money.parseCur(costTrim);
      if (c <= 0) {
        if (mounted) toast(context, 'سعر التكلفة: أدخل رقماً صحيحاً أكبر من صفر أو اتركه فارغاً', error: true);
        return;
      }
      effCost = c;
    }
    final app = context.read<AppState>();
    final sid = _storeId;
    if (sid == null) return;
    final retail = Money.parseCur(retailText);
    if (retail <= 0) {
      toast(context, 'سعر التجزئة مطلوب ويجب أن يكون أكبر من صفر', error: true);
      return;
    }
    var wholesale = 0;
    if (wholesaleText.trim().isNotEmpty) {
      wholesale = Money.parseCur(wholesaleText);
      if (wholesale <= 0) {
        toast(context, 'سعر الجملة: أدخل رقماً صحيحاً أو اتركه فارغاً', error: true);
        return;
      }
    }
    var bulk = 0;
    if (bulkText.trim().isNotEmpty) {
      bulk = Money.parseCur(bulkText);
      if (bulk <= 0) {
        toast(context, 'سعر جملة الجملة: أدخل رقماً صحيحاً أو اتركه فارغاً', error: true);
        return;
      }
    }
    final r = await app.repo.saveSymbolProductPricing(
      ownerId: app.me!.id,
      storeId: sid,
      productId: p.id,
      unit: unit,
      retailPrice: retail,
      wholesalePrice: wholesale,
      wholesaleMinQty: p.wholesaleMinQty,
      bulkPrice: bulk,
      bulkMinQty: p.bulkMinQty,
      isSpecialPrice: special,
      costPrice: effCost,
      pricingType: pricingType,
      unitPrice: unitPrice,
      optionsJson: optionsJson,
    );
    if (!mounted) return;
    toast(context, r.message, error: !r.ok);
    if (r.ok) await _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 22,
              height: 22,
              decoration: const BoxDecoration(color: k123Amber, shape: BoxShape.circle),
              alignment: Alignment.center,
              child: const Text('٣', style: TextStyle(color: A2Z.ink, fontSize: 11, fontWeight: FontWeight.w900)),
            ),
            const SizedBox(width: 8),
            const Text('التسعير والبيع', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              // دورة 22: فشل تحميل منتجات التسعير — بطاقة إعادة المحاولة المعتمدة
              ? ErrorRetryCard(
                  label: 'تعذر تحميل منتجات التسعير',
                  error: '$_error',
                  onRetry: _reload,
                )
              : _storeId == null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text('لا يوجد متجر تاجر محدد — افتح الشاشة من بوابة التاجر',
                        textAlign: TextAlign.center, style: TextStyle(color: A2Z.ink3Of(context))),
                  ),
                )
              : _buildBody(),
    );
  }

  Widget _buildBody() {
    final unpriced = _products.where((p) => p.price <= 0).length;
    final priced = _products.where((p) => p.price > 0).length;
    final list = _filtered;
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
      children: [
        Banner123(
          title: 'سعّر كل منتج بوحدة البيع — والحفظ يُفعّل البيع ويظهر المنتج للزبائن',
          sub: 'الوجبات تُسعّر بأحجامها وإضافاتها، ورموز الوزن والبقالة بوحدات متعددة أو بالمبلغ المرجعي، وسعر التجزئة إجباري لبقية الرموز.',
          color: k123Amber,
        ),
        const SizedBox(height: 10),
        // ---------- البحث + الكاميرا (نفس نمط شاشة الكميات ٢) ----------
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _searchCtrl,
                onChanged: (v) => setState(() => _search = v),
                decoration: InputDecoration(
                  labelText: 'ابحث باسم المنتج أو اكتب الباركود…',
                  border: const OutlineInputBorder(),
                  isDense: true,
                  prefixIcon: const Icon(Icons.search_rounded, size: 20),
                  suffixIcon: _search.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'مسح البحث',
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() => _search = '');
                          },
                        ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            // زر كاميرا لمسح الباركود — كما في شاشة الكميات (٢) (+ تسمية v16.18.4)
            Tooltip(
              message: 'مسح الباركود بالكاميرا',
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: _scanBarcode,
                child: Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: k123Amber.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: k123Amber.withValues(alpha: 0.5)),
                  ),
                  child: Icon(Icons.qr_code_scanner_rounded, size: 24, color: k123Amber),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        // ---------- الفلاتر ----------
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final (id, label) in [('all', 'الكل (${_products.length})'), ('unpriced', 'غير مسعّر ($unpriced)'), ('priced', 'مسعّر ($priced)')])
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => setState(() => _filter = id),
                child: Container(
                  // v16.18.4 (QA): هدف لمس ≥ 44 (كان ~31)
                  constraints: const BoxConstraints(minHeight: 44),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    color: _filter == id ? k123Amber : A2Z.surfaceOf(context),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _filter == id ? k123Amber : A2Z.lineOf(context)),
                  ),
                  child: Text(label, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: _filter == id ? A2Z.ink : A2Z.inkSoftOf(context))),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        // ---------- بطاقات التسعير ----------
        if (list.isEmpty)
          Banner123(
            title: 'لا توجد منتجات مطابقة',
            sub: _search.isEmpty ? 'أضف منتجات من شاشة (١) «إدخال المنتج» أولاً.' : 'جرّب اسماً آخر أو امسح كلمة البحث.',
            color: k123Amber,
          )
        else
          for (final p in list)
            _PricingCard(
              key: ValueKey('price123-${p.id}-${p.price}-${p.wholesalePrice}-${p.bulkPrice}-${p.isSpecialPrice}-${p.active}-${p.unit}-${p.pricingType}-${p.unitPrice}-${p.optionsJson.length}'),
              product: p,
              reload: _reload,
              onSave: ({
                required unit,
                required retailText,
                required wholesaleText,
                required bulkText,
                required special,
                costText,
                pricingType,
                unitPrice,
                optionsJson,
              }) =>
                  _savePricing(p,
                      unit: unit,
                      retailText: retailText,
                      wholesaleText: wholesaleText,
                      bulkText: bulkText,
                      special: special,
                      costText: costText,
                      pricingType: pricingType,
                      unitPrice: unitPrice,
                      optionsJson: optionsJson),
            ),
      ],
    );
  }
}

/// مواصفة الحفظ الموسّعة التي تمررها البطاقة للأعلى
typedef _PricingSave = Future<void> Function({
  required String unit,
  required String retailText,
  required String wholesaleText,
  required String bulkText,
  required bool special,
  String? costText,
  String? pricingType,
  int? unitPrice,
  String? optionsJson,
});

// ============================================================
// بطاقة التسعير — التسعير الذكي حسب رمز المنتج (من الملف المرجعي):
//  • الوجبات 🍔 → محرر الأحجام + محرر الإضافات (مفتاح توفّر سريع)
//  • الوزن/البقالة → تفعيل البيع بالمبلغ + تعدد وحدات البيع بأسعارها
//  • البقية → وحدة البيع من وحدات الرمز + الأسعار الأربعة
// ============================================================
class _PricingCard extends StatefulWidget {
  final Product product;
  final _PricingSave onSave;
  final Future<void> Function() reload; // v16.19 إعادة تحميل بعد حفظ أسعار التشكيلات

  const _PricingCard({super.key, required this.product, required this.onSave, required this.reload});

  @override
  State<_PricingCard> createState() => _PricingCardState();
}

class _PricingCardState extends State<_PricingCard> {
  bool _expanded = false;
  bool _busy = false;
  late String _unit;
  late bool _special;
  late final TextEditingController _retailCtrl;
  late final TextEditingController _wholesaleCtrl;
  late final TextEditingController _bulkCtrl;
  // v16.18.3: تعديل سعر التكلفة من شاشة التسعير — يُحفظ مع الأسعار
  late final TextEditingController _costCtrl;

  // ---------- v16.19: أسعار التشكيلات (ملابس/أحذية/أثاث/إلكترونيات) ----------
  List<ProductVariant> _variants = [];
  final Map<int, TextEditingController> _variantPriceCtrls = {};
  bool _savedVariantPrices = false; // إعادة تحميل القائمة حتى لو فشل الحفظ الرئيسي لاحقاً

  // ---------- v16.18.4: محرر الوجبات (الأحجام + الإضافات) ----------
  final List<_SzRow> _sizes = [];
  final List<_AdRow> _addons = [];
  final _newAdNameCtrl = TextEditingController();
  final _newAdPriceCtrl = TextEditingController();

  // ---------- v16.18.4: محرر الوزن/البقالة (المبلغ + تعدد الوحدات) ----------
  bool _amountOn = false;
  late final TextEditingController _refPriceCtrl; // سعر الكيلو/اللتر المرجعي
  final List<_UnitRow> _unitRows = [];
  final _newUnitNameCtrl = TextEditingController();
  final _newUnitPriceCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    final p = widget.product;
    _unit = p.unit;
    _special = p.isSpecialPrice == 1;
    _retailCtrl = TextEditingController(text: p.price > 0 ? Money.fmt(p.price) : '');
    _wholesaleCtrl = TextEditingController(text: p.wholesalePrice > 0 ? Money.fmt(p.wholesalePrice) : '');
    _bulkCtrl = TextEditingController(text: p.bulkPrice > 0 ? Money.fmt(p.bulkPrice) : '');
    _costCtrl = TextEditingController(text: p.costPrice > 0 ? Money.fmt(p.costPrice) : '');
    _refPriceCtrl = TextEditingController();
    // غير المسعّر يُفتح تلقائياً للتسعير الفوري — كما في الملف المرجعي
    _expanded = p.price <= 0;
    _prefillSmartEditors();
    _loadVariants();
  }

  /// v16.19: تحميل تشكيلات المنتج — محرر أسعار المتغيرات كما في الملف
  /// المرجعي المحدّث (data-vprice + حفظ أسعار المتغيرات)
  Future<void> _loadVariants() async {
    try {
      final app = context.read<AppState>();
      final rows = await app.repo.variantsOf(widget.product.id);
      if (!mounted) return;
      setState(() {
        _variants = rows;
        for (final v in rows) {
          _variantPriceCtrls[v.id]?.dispose();
          final eff = (v.price != null && v.price! > 0) ? v.price! : (widget.product.price + v.priceDelta);
          _variantPriceCtrls[v.id] = TextEditingController(text: eff > 0 ? Money.fmt(eff) : '');
        }
      });
    } catch (_) {}
  }

  /// v16.18.4: تعبئة محررات التسعير الذكي من حالة المنتج الحالية —
  /// الأحجام/الإضافات من مجموعات الخيارات القائمة، والوحدات من مجموعة
  /// «وحدة البيع» أو من وحدات الرمز، والمبلغ المرجعي من نوع WEIGHT.
  void _prefillSmartEditors() {
    final p = widget.product;
    final groups = decodeOptionGroups(p.optionsJson);
    PricingOptionGroup? groupBy(String title) {
      for (final g in groups) {
        if (g.title.trim() == title) return g;
      }
      return null;
    }

    if (_isMeal) {
      // الأحجام: من مجموعة «الحجم» أو الأسماء الافتراضية (صغير/وسط/كبير)
      final g = groupBy('الحجم');
      if (g != null && g.options.isNotEmpty) {
        for (final o in g.options) {
          _sizes.add(_SzRow(o.name, Money.fmt(p.price + o.extraMinor)));
        }
      } else {
        for (final n in ['صغير', 'وسط', 'كبير']) {
          _sizes.add(_SzRow(n, ''));
        }
        if (p.price > 0) _sizes.first.price.text = Money.fmt(p.price);
      }
      // الإضافات: من مجموعة «الإضافات» أو الافتراضية (شطة/ثوم مجاناً)
      final ga = groupBy('الإضافات');
      if (ga != null && ga.options.isNotEmpty) {
        for (final o in ga.options) {
          _addons.add(_AdRow(o.name, Money.fmt(o.extraMinor), true));
        }
      } else {
        _addons.add(_AdRow('شطة', '0', true));
        _addons.add(_AdRow('ثوم', '0', true));
      }
    } else if (_sellsByWeight) {
      _amountOn = p.pricingType == 'WEIGHT';
      // وحدات البيع: من مجموعة «وحدة البيع» أو وحدات الرمز (الأولى = الحالية)
      final gu = groupBy('وحدة البيع');
      if (gu != null && gu.options.isNotEmpty) {
        for (final o in gu.options) {
          _unitRows.add(_UnitRow(o.name, Money.fmt(p.price + o.extraMinor), true));
        }
        if (_unitRows.isNotEmpty) _unit = _unitRows.first.name;
      } else {
        for (final u in units123ForProduct(p.emoji, p.unit)) {
          final isCur = u == p.unit;
          _unitRows.add(_UnitRow(u, isCur && p.price > 0 ? Money.fmt(p.price) : '', isCur));
        }
      }
      // المبلغ المرجعي: من unitPrice (نوع WEIGHT) أو سعر التجزئة الحالي
      _refPriceCtrl.text = p.unitPrice > 0
          ? Money.fmt(p.unitPrice)
          : (p.price > 0 ? Money.fmt(p.price) : '');
    }
  }

  @override
  void dispose() {
    _retailCtrl.dispose();
    _wholesaleCtrl.dispose();
    _bulkCtrl.dispose();
    _costCtrl.dispose();
    for (final c in _variantPriceCtrls.values) {
      c.dispose();
    }
    _refPriceCtrl.dispose();
    _newAdNameCtrl.dispose();
    _newAdPriceCtrl.dispose();
    _newUnitNameCtrl.dispose();
    _newUnitPriceCtrl.dispose();
    for (final r in _sizes) {
      r.dispose();
    }
    for (final r in _addons) {
      r.dispose();
    }
    for (final r in _unitRows) {
      r.dispose();
    }
    super.dispose();
  }

  Product get p => widget.product;
  bool get _isMeal => isFoodSymbol123(symbol123ForProduct(p.emoji).id);
  bool get _sellsByWeight => sellsByWeight123(symbol123ForProduct(p.emoji).id);

  /// hex اللون بالاسم — من قائمة ألوان الملف المرجعي
  String _hexOfColorName(String name) {
    for (final (n, h) in k123Colors) {
      if (n == name) return h;
    }
    return '#64748B';
  }

  Future<void> _save() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      // v16.19: منتجات التشكيلات — أسعار المتغيرات أولاً (سعر التجزئة =
      // أقل سعر تشكيلة كما في الملف المرجعي) ثم التسعير الأساسي
      if (_variants.isNotEmpty) {
        final ok = await _saveVariantPrices();
        if (!ok) return;
      }
      if (_isMeal) {
        await _saveMeal();
      } else if (_sellsByWeight) {
        await _saveWeight();
      } else {
        await _saveSimple();
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          if (p.price > 0) _expanded = false;
        });
      }
      // v16.19: أسعار التشكيلات حُفظت فعلاً — حدّث القائمة دائماً كي تعكس
      // الحالة الجديدة حتى لو تعطل الحفظ الرئيسي بعدها
      if (_savedVariantPrices) {
        await widget.reload();
      }
    }
  }

  /// v16.19: حفظ أسعار المتغيرات — كما في الملف المرجعي المحدّث
  /// («حفظ أسعار المتغيرات»: retailPrice = min(أسعار التشكيلات)) —
  /// يُحفظ لكل تشكيلة سعرها الصريح مع الإبقاء على مخزونها وصورتها،
  /// ويعيد false عند غياب أي سعر صالح.
  Future<bool> _saveVariantPrices() async {
    final priced = <int>{};
    for (final v in _variants) {
      final t = (_variantPriceCtrls[v.id]?.text ?? '').trim();
      final val = t.isEmpty ? 0 : Money.parseCur(t);
      if (val > 0) priced.add(v.id);
    }
    if (priced.isEmpty) {
      toast(context, 'أدخل سعراً واحداً على الأقل لتشكيلات المنتج (المقاس/اللون…)', error: true);
      return false;
    }
    final app = context.read<AppState>();
    final r = await app.repo.saveProductVariants(
      ownerId: app.me!.id,
      storeId: widget.product.storeId,
      productId: widget.product.id,
      variants: [
        for (final v in _variants)
          (
            options: v.options,
            price: priced.contains(v.id) ? Money.parseCur(_variantPriceCtrls[v.id]!.text) : null,
            priceDelta: v.priceDelta,
            stockSteps: v.stockSteps,
            barcode: v.barcode,
            image: v.image,
          ),
      ],
    );
    if (!mounted) return false;
    if (!r.ok) {
      toast(context, r.message, error: true);
      return false;
    }
    // سعر التجزئة = أقل سعر تشكيلة صالح — كما في الملف المرجعي حرفياً
    var minPrice = 1 << 62;
    for (final id in priced) {
      final pv = Money.parseCur(_variantPriceCtrls[id]!.text);
      if (pv > 0 && pv < minPrice) minPrice = pv;
    }
    _retailCtrl.text = Money.fmt(minPrice);
    _savedVariantPrices = true;
    // v16.18.4 (QA): صياغة عربية سليمة للعدد بلا إيموجي (١ تشكيلة، ٢ تشكيلتان، ٣–١٠ تشكيلات، غير ذلك تشكيلة)
    final n = priced.length;
    final word = n == 1 ? 'تشكيلة واحدة' : (n == 2 ? 'تشكيلتان' : (n >= 3 && n <= 10 ? 'تشكيلات' : 'تشكيلة'));
    toast(context, n == 1 || n == 2 ? 'حُفظت أسعار $word — سعر البيع = الأقل' : 'حُفظت أسعار ${Money.fmtInt(n)} $word — سعر البيع = الأقل');
    return true;
  }

  /// حفظ الوجبات 🍔 — الأحجام بأسعارها المطلقة → مجموعة «الحجم» (إجبارية)،
  /// والإضافات المفعّلة → مجموعة «الإضافات» (اختيارية). السعر الأساسي =
  /// أول حجم (كما في الملف المرجعي: retailPrice = mealSizes[0].price).
  /// المجموعات الأخرى المنشأة من نموذج التاجر الكامل تُحفظ كما هي.
  Future<void> _saveMeal() async {
    final sizes = _sizes.where((r) => r.name.text.trim().isNotEmpty).toList();
    final pricedSizes = sizes.where((r) => Money.parseCur(r.price.text) > 0).toList();
    if (pricedSizes.isEmpty) {
      toast(context, 'أدخل سعر حجم واحد على الأقل (صغير/وسط/كبير)', error: true);
      return;
    }
    final base = Money.parseCur(pricedSizes.first.price.text);
    final sizeGroup = PricingOptionGroup(title: 'الحجم', requiredGroup: true, options: [
      for (final s in pricedSizes) PricingOption(name: s.name.text.trim(), extraMinor: Money.parseCur(s.price.text) - base),
    ]);
    final activeAddons = _addons.where((a) => a.enabled && a.name.text.trim().isNotEmpty).toList();
    // الحفاظ على أي مجموعات أخرى صنعها التاجر من نموذج التاجر الكامل
    final preserved = decodeOptionGroups(p.optionsJson)
        .where((g) {
          final t = g.title.trim();
          return t != 'الحجم' && t != 'الإضافات';
        })
        .toList();
    final groups = <PricingOptionGroup>[...preserved, sizeGroup];
    if (activeAddons.isNotEmpty) {
      // سعر الإضافة: 0 = مجانية؛ سالب يُرفع إلى صفر (لا خصومات على الإضافات)
      final addonOptions = <PricingOption>[
        for (final a in activeAddons)
          PricingOption(
            name: a.name.text.trim(),
            extraMinor: () {
              final v = Money.parseCur(a.price.text);
              return v < 0 ? 0 : v;
            }(),
          ),
      ];
      groups.add(PricingOptionGroup(title: 'الإضافات', requiredGroup: false, options: addonOptions));
    }
    _retailCtrl.text = Money.fmt(base); // السعر الأساسي = أول حجم — كالملف المرجعي
    await widget.onSave(
      unit: _unit,
      retailText: _retailCtrl.text,
      wholesaleText: _wholesaleCtrl.text,
      bulkText: _bulkCtrl.text,
      special: _special,
      costText: _costCtrl.text,
      pricingType: 'OPTIONS',
      optionsJson: encodeOptionGroups(groups),
    );
  }

  /// حفظ الوزن/البقالة — إما «البيع بالمبلغ» (WEIGHT بسعر مرجعي)،
  /// أو «تعدد وحدات البيع» بأسعار مستقلة (OPTIONS بمجموعة «وحدة البيع»)،
  /// أو وحدة واحدة ببساطة (FIXED). كالملف المرجعي حرفياً في السلوك.
  Future<void> _saveWeight() async {
    if (_amountOn) {
      final ref = Money.parseCur(_refPriceCtrl.text);
      if (ref <= 0) {
        toast(context, 'البيع بالمبلغ يتطلب سعر الوحدة المرجعي (سعر الكيلو/اللتر) أكبر من صفر', error: true);
        return;
      }
      _retailCtrl.text = Money.fmt(ref);
      // v16.19: الإبقاء على مجموعات أخرى (التجهيز…) — لا تُمسح عند البيع بالمبلغ
      final preserved = encodeOptionGroups(
        decodeOptionGroups(p.optionsJson).where((g) => g.title.trim() != 'وحدة البيع').toList(),
      );
      await widget.onSave(
        unit: _unit,
        retailText: _retailCtrl.text,
        wholesaleText: _wholesaleCtrl.text,
        bulkText: _bulkCtrl.text,
        special: _special,
        costText: _costCtrl.text,
        pricingType: 'WEIGHT',
        unitPrice: ref,
        optionsJson: preserved,
      );
      return;
    }
    final rows = _unitRows.where((r) => r.enabled && r.name.trim().isNotEmpty).toList();
    final priced = rows.where((r) => Money.parseCur(r.price.text) > 0).toList();
    if (priced.isEmpty) {
      toast(context, 'فعّل وحدة بيع واحدة على الأقل مع سعرها (أو فعّل البيع بالمبلغ)', error: true);
      return;
    }
    final base = Money.parseCur(priced.first.price.text);
    _unit = priced.first.name.trim();
    // v16.19: الإبقاء على مجموعات أخرى (التجهيز…) في مسار الوحدة الواحدة أيضاً
    final preservedSingle = encodeOptionGroups(
      decodeOptionGroups(p.optionsJson).where((g) => g.title.trim() != 'وحدة البيع').toList(),
    );
    if (priced.length == 1) {
      _retailCtrl.text = Money.fmt(base);
      await widget.onSave(
        unit: _unit,
        retailText: _retailCtrl.text,
        wholesaleText: _wholesaleCtrl.text,
        bulkText: _bulkCtrl.text,
        special: _special,
        costText: _costCtrl.text,
        pricingType: 'FIXED',
        optionsJson: preservedSingle,
      );
      return;
    }
    final unitGroup = PricingOptionGroup(title: 'وحدة البيع', requiredGroup: true, options: [
      for (final r in priced) PricingOption(name: r.name.trim(), extraMinor: Money.parseCur(r.price.text) - base),
    ]);
    // الحفاظ على أي مجموعات أخرى صنعها التاجر من نموذج التاجر الكامل
    final preserved = decodeOptionGroups(p.optionsJson)
        .where((g) => g.title.trim() != 'وحدة البيع')
        .toList();
    _retailCtrl.text = Money.fmt(base);
    await widget.onSave(
      unit: _unit,
      retailText: _retailCtrl.text,
      wholesaleText: _wholesaleCtrl.text,
      bulkText: _bulkCtrl.text,
      special: _special,
      costText: _costCtrl.text,
      pricingType: 'OPTIONS',
      optionsJson: encodeOptionGroups([...preserved, unitGroup]),
    );
  }

  /// حفظ الرموز البسيطة (ملابس/أحذية/أثاث/كهربائية/صيدلية/إلكترونيات…) —
  /// نفس مسار الشاشة الأصلي: وحدة + الأسعار، مع الإبقاء على نوع التسعير الحالي.
  Future<void> _saveSimple() async {
    await widget.onSave(
      unit: _unit,
      retailText: _retailCtrl.text,
      wholesaleText: _wholesaleCtrl.text,
      bulkText: _bulkCtrl.text,
      special: _special,
      costText: _costCtrl.text,
    );
  }

  @override
  Widget build(BuildContext context) {
    final sym = symbol123ForProduct(p.emoji);
    final units = units123ForProduct(p.emoji, p.unit);
    final priced = p.price > 0;
    final typeBadge = p.pricingType == 'WEIGHT'
        ? ' • بالمبلغ'
        : p.pricingType == 'OPTIONS'
            ? (p.optionsJson.contains('الحجم') ? ' • أحجام وإضافات' : ' • وحدات متعددة')
            : '';
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _expanded ? k123Amber.withValues(alpha: 0.6) : A2Z.lineOf(context)),
      ),
      child: Column(
        children: [
          // ---------- رأس البطاقة: الصورة + الاسم + الكمية + الحالة ----------
          InkWell(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  ProductThumb123(product: p, size: 44),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900)),
                        const SizedBox(height: 4),
                        Text(
                          p.tracksQuantity ? 'الكمية: ${p.stepsLabel(p.stock)}' : p.stockTypeLabel,
                          style: TextStyle(fontSize: 10.5, color: p.tracksQuantity && p.stock > 0 ? k123Emerald : A2Z.ink3Of(context), fontWeight: FontWeight.w700),
                        ),
                        // v16.18.3: التكلفة بنفس حجم سطر الكمية — طلب العميل من الصورة المرجعية؛
                        // للتاجر فقط ولا تُرسل أبداً إلى واجهة العميل (لا حقل costPrice في مسارات market)
                        if (p.costPrice > 0)
                          Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: Text(
                              'التكلفة (للتاجر فقط): ${Money.fmt(p.costPrice)} ر.ي',
                              style: TextStyle(fontSize: 10.5, color: k123Blue, fontWeight: FontWeight.w700),
                            ),
                          ),
                        // v16.19 من الملف المرجعي المحدّث: الربح التقديري = سعر البيع − التكلفة
                        // (أخضر إن ربحاً وأحمر إن خسارة) — يظهر فقط عند توفر الاثنين
                        if (p.costPrice > 0 && p.price > 0)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              'الربح التقديري: ${Money.fmt(p.price - p.costPrice)} ر.ي',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: p.price - p.costPrice >= 0 ? k123Emerald : A2Z.destructiveOf(context),
                              ),
                            ),
                          ),
                        if (typeBadge.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: Text(
                              'طريقة البيع${typeBadge.replaceAll(' • ', ': ')}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: A2Z.infoOf(context)),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  // v16.18.4 (QA): شريحة السعر أصبحت ≥ 44 (كانت ~28) وبلا إيموجي — اللون الأخضر يدل على «مسعّر»
                  InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => setState(() => _expanded = !_expanded),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 44),
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: priced ? k123Emerald.withValues(alpha: 0.10) : k123Amber.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        priced ? '${Money.fmt(p.price)} ر.ي' : 'اضغط للتسعير',
                        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900, color: priced ? k123Emerald : k123Amber),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          // ---------- التفاصيل: التسعير الذكي حسب الرمز ----------
          if (_expanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Divider(height: 18),
                  if (_isMeal) ..._buildMealEditor(context, sym),
                  if (_sellsByWeight) ..._buildWeightEditor(context, sym),
                  if (!_isMeal && !_sellsByWeight) ..._buildSimpleEditor(context, sym, units),
                  // v16.19: محرر أسعار التشكيلات — كما في الملف المرجعي المحدّث
                  // (سطر لكل تشكيلة بحقل سعرها + سعر التجزئة = الأقل)
                  if (_variants.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text('أسعار التشكيلات (${_variants.length}) — سعر البيع الأساسي = أقل سعر تشكيلة:', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, color: k123Purple)),
                    const SizedBox(height: 6),
                    for (final v in _variants)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Row(
                          children: [
                            if ((v.options['اللون'] ?? '').isNotEmpty)
                              Padding(
                                padding: const EdgeInsetsDirectional.only(end: 6),
                                child: Container(
                                  width: 12,
                                  height: 12,
                                  decoration: BoxDecoration(
                                    color: color123FromHex(_hexOfColorName(v.options['اللون']!)),
                                    shape: BoxShape.circle,
                                    border: Border.all(color: A2Z.lineOf(context)),
                                  ),
                                ),
                              ),
                            Expanded(
                              child: Text(
                                v.label.isEmpty ? 'قياسي' : v.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: A2Z.inkOf(context)),
                              ),
                            ),
                            SizedBox(
                              width: 110,
                              child: TextField(
                                controller: _variantPriceCtrls[v.id],
                                enabled: !_busy,
                                textAlign: TextAlign.center,
                                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900),
                                decoration: InputDecoration(
                                  hintText: 'سعر التشكيلة',
                                  isDense: true,
                                  contentPadding: const EdgeInsets.symmetric(vertical: 8),
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 8),
                  ],
                  // v16.18.3: سعر التكلفة — تعديل من هنا، يُحفظ مع التسعير، للتاجر فقط
                  const SizedBox(height: 8),
                  TextField(
                    controller: _costCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: k123Blue),
                    decoration: const InputDecoration(
                      labelText: 'سعر التكلفة (للتاجر فقط — لا يظهر للعميل)',
                      hintText: 'اختياري',
                      border: OutlineInputBorder(),
                      isDense: true,
                      prefixIcon: Icon(Icons.payments_outlined, size: 18),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: k123Blue, minimumSize: const Size(0, 44)),
                      onPressed: _busy ? null : _save,
                      icon: _busy ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.verified_rounded, size: 18),
                      label: Text(_isMeal ? 'حفظ وتحديث القائمة' : 'حفظ التسعير وتفعيل البيع', style: const TextStyle(fontSize: 13)),
                    ),
                  ),
                  Text(
                    _isMeal
                        ? 'الزبون يختار الحجم والإضافات من واجهته — السعر النهائي = الأساسي + الإضافات المدفوعة'
                        : 'المنتج المسعّر يظهر مباشرة في تبويب «القائمة» ويصبح متاحاً للزبائن',
                    style: TextStyle(fontSize: 9.5, height: 1.5, color: A2Z.ink3Of(context))),
                ],
              ),
            ),
        ],
      ),
    );
  }

  // ============================================================
  // محرر الوجبات 🍔 — «السعر الأساسي والأحجام» + «الإضافات والخيارات
  // (توفّر سريع)» — بنية الشاشة المرجعية حرفياً
  // ============================================================
  List<Widget> _buildMealEditor(BuildContext context, ProductSymbolSpec sym) {
    return [
      Text('السعر الأساسي والأحجام', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, color: A2Z.inkOf(context))),
      const SizedBox(height: 4),
      Text('السعر الأساسي = سعر أول حجم — يُحسب تلقائياً', style: TextStyle(fontSize: 9.5, color: A2Z.ink3Of(context))),
      const SizedBox(height: 6),
      for (var i = 0; i < _sizes.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            children: [
              Expanded(
                flex: 2,
                child: TextField(
                  controller: _sizes[i].name,
                  decoration: InputDecoration(
                    labelText: 'الحجم ${i + 1}',
                    hintText: 'صغير / وسط / كبير / دبل',
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                flex: 2,
                child: TextField(
                  controller: _sizes[i].price,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'السعر (ر.ي)', border: OutlineInputBorder(), isDense: true),
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                ),
              ),
              IconButton(
                tooltip: 'حذف الحجم',
                icon: Icon(Icons.delete_outline_rounded, size: 18, color: A2Z.destructiveOf(context)),
                onPressed: () => setState(() {
                  _sizes[i].dispose();
                  _sizes.removeAt(i);
                }),
              ),
            ],
          ),
        ),
      // v16.18.4 (QA): ارتفاع ≥ 44 (كان 38)
      OutlinedButton.icon(
        style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44), textStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
        onPressed: () => setState(() => _sizes.add(_SzRow('', ''))),
        icon: const Icon(Icons.add_rounded, size: 16),
        label: const Text('إضافة حجم'),
      ),
      const SizedBox(height: 14),
      Text('الإضافات والخيارات (توفّر سريع)', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, color: A2Z.inkOf(context))),
      const SizedBox(height: 4),
      Text('مفتاح كل إضافة يوقفها عند نفادها — السعر 0 = مجانية', style: TextStyle(fontSize: 9.5, color: A2Z.ink3Of(context))),
      const SizedBox(height: 6),
      for (var i = 0; i < _addons.length; i++)
        Container(
          margin: const EdgeInsets.only(bottom: 6),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: _addons[i].enabled ? A2Z.surfaceOf(context) : A2Z.softBgOf(context),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: _addons[i].enabled ? A2Z.lineOf(context) : A2Z.lineOf(context).withValues(alpha: 0.5)),
          ),
          child: Row(
            children: [
              Switch(
                value: _addons[i].enabled,
                activeThumbColor: k123Emerald,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                onChanged: (v) => setState(() => _addons[i].enabled = v),
              ),
              Expanded(
                child: TextField(
                  controller: _addons[i].name,
                  decoration: const InputDecoration(isDense: true, border: InputBorder.none, hintText: 'اسم الإضافة'),
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: _addons[i].enabled ? A2Z.inkOf(context) : A2Z.ink3Of(context)),
                ),
              ),
              SizedBox(
                width: 76,
                child: TextField(
                  controller: _addons[i].price,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  textAlign: TextAlign.center,
                  decoration: const InputDecoration(labelText: 'ر.ي', isDense: true, border: OutlineInputBorder()),
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                ),
              ),
              IconButton(
                tooltip: 'حذف الإضافة',
                icon: Icon(Icons.delete_outline_rounded, size: 18, color: A2Z.destructiveOf(context)),
                onPressed: () => setState(() {
                  _addons[i].dispose();
                  _addons.removeAt(i);
                }),
              ),
            ],
          ),
        ),
      Row(
        children: [
          Expanded(
            flex: 2,
            child: TextField(
              controller: _newAdNameCtrl,
              decoration: const InputDecoration(labelText: 'اسم إضافة جديدة', hintText: 'مثال: جبن، كاتشب', border: OutlineInputBorder(), isDense: true),
              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            flex: 1,
            child: TextField(
              controller: _newAdPriceCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'السعر (0=مجاني)', border: OutlineInputBorder(), isDense: true),
              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(width: 6),
          // v16.18.4 (QA): «+ إضافة» ← أيقونة + نص «إضافة»، وارتفاع ≥ 44 (كان 40)
          FilledButton.tonalIcon(
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 44),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              backgroundColor: k123Blue.withValues(alpha: 0.10),
            ),
            onPressed: () {
              final n = _newAdNameCtrl.text.trim();
              if (n.isEmpty) {
                toast(context, 'اكتب اسم الإضافة أولاً', warning: true);
                return;
              }
              setState(() {
                _addons.add(_AdRow(n, _newAdPriceCtrl.text.trim().isEmpty ? '0' : _newAdPriceCtrl.text.trim(), true));
                _newAdNameCtrl.clear();
                _newAdPriceCtrl.clear();
              });
            },
            icon: const Icon(Icons.add_rounded, size: 16, color: k123Blue),
            label: const Text('إضافة', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: k123Blue)),
          ),
        ],
      ),
      const SizedBox(height: 12),
      _tierFields(context, hideRetail: true),
      const SizedBox(height: 4),
    ];
  }

  // ============================================================
  // محرر الوزن/البقالة — «تفعيل البيع بالمبلغ (ر.ي)» + «تعدد وحدات
  // البيع» بأسعار مستقلة — بنية الشاشة المرجعية حرفياً
  // ============================================================
  List<Widget> _buildWeightEditor(BuildContext context, ProductSymbolSpec sym) {
    return [
      // ---------- تفعيل البيع بالمبلغ ----------
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: k123Blue.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: k123Blue.withValues(alpha: 0.3)),
        ),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(child: Text('تفعيل البيع بالمبلغ (ر.ي)', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, color: A2Z.inkOf(context)))),
                Switch(
                  value: _amountOn,
                  activeThumbColor: k123Blue,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  onChanged: (v) => setState(() => _amountOn = v),
                ),
              ],
            ),
            if (_amountOn) ...[
              Text('الزبون يكتب المبلغ الذي يدفعه فيحسب النظام الكمية فوراً — «بالفين جبن»', style: TextStyle(fontSize: 9.5, height: 1.5, color: A2Z.ink3Of(context))),
              const SizedBox(height: 8),
              TextField(
                controller: _refPriceCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: 'سعر الوحدة المرجعي * (${sym.defaultUnit})',
                  hintText: 'مثال: 4000',
                  border: const OutlineInputBorder(),
                  isDense: true,
                  prefixIcon: const Icon(Icons.scale_rounded, size: 18),
                ),
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
            ],
          ],
        ),
      ),
      const SizedBox(height: 12),
      // ---------- تعدد وحدات البيع ----------
      if (!_amountOn) ...[
        Text('تعدد وحدات البيع (فعّل أكثر من وحدة بأسعارها)', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, color: A2Z.inkOf(context))),
        const SizedBox(height: 4),
        Text('أول وحدة مفعّلة تصبح الوحدة الأساسية — مثال: كيلو 4000 + ربع كيلو 1000', style: TextStyle(fontSize: 9.5, color: A2Z.ink3Of(context))),
        const SizedBox(height: 6),
        for (var i = 0; i < _unitRows.length; i++)
          Container(
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: _unitRows[i].enabled ? A2Z.surfaceOf(context) : A2Z.softBgOf(context),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _unitRows[i].enabled ? k123Emerald.withValues(alpha: 0.6) : A2Z.lineOf(context).withValues(alpha: 0.5)),
            ),
            child: Row(
              children: [
                Switch(
                  value: _unitRows[i].enabled,
                  activeThumbColor: k123Emerald,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  onChanged: (v) => setState(() => _unitRows[i].enabled = v),
                ),
                Expanded(
                  child: Text(_unitRows[i].name, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: _unitRows[i].enabled ? A2Z.inkOf(context) : A2Z.ink3Of(context))),
                ),
                SizedBox(
                  width: 90,
                  child: TextField(
                    controller: _unitRows[i].price,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    textAlign: TextAlign.center,
                    decoration: const InputDecoration(labelText: 'ر.ي', isDense: true, border: OutlineInputBorder()),
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ),
        Row(
          children: [
            Expanded(
              flex: 2,
              child: TextField(
                controller: _newUnitNameCtrl,
                decoration: const InputDecoration(labelText: 'وحدة جديدة', hintText: 'مثل: علبة، ربطة', border: OutlineInputBorder(), isDense: true),
                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              flex: 1,
              child: TextField(
                controller: _newUnitPriceCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'السعر', border: OutlineInputBorder(), isDense: true),
                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(width: 6),
            // v16.18.4 (QA): «+ وحدة» ← أيقونة + نص «وحدة»، وارتفاع ≥ 44 (كان 40)
            FilledButton.tonalIcon(
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 44),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                backgroundColor: k123Blue.withValues(alpha: 0.10),
              ),
              onPressed: () {
                final n = _newUnitNameCtrl.text.trim();
                final priceTxt = _newUnitPriceCtrl.text.trim();
                if (n.isEmpty || Money.parseCur(priceTxt) <= 0) {
                  toast(context, 'أدخل اسم الوحدة وسعرها', warning: true);
                  return;
                }
                setState(() {
                  _unitRows.add(_UnitRow(n, priceTxt, true));
                  _newUnitNameCtrl.clear();
                  _newUnitPriceCtrl.clear();
                });
              },
              icon: const Icon(Icons.add_rounded, size: 16, color: k123Blue),
              label: const Text('وحدة', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: k123Blue)),
            ),
          ],
        ),
        const SizedBox(height: 12),
      ],
      _tierFields(context, hideRetail: _amountOn),
      const SizedBox(height: 4),
    ];
  }

  // ============================================================
  // محرر الرموز البسيطة — وحدة البيع من وحدات الرمز (المسار الأصلي)
  // ============================================================
  List<Widget> _buildSimpleEditor(BuildContext context, ProductSymbolSpec sym, List<String> units) {
    return [
      Text('وحدة البيع:', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, color: A2Z.inkOf(context))),
      const SizedBox(height: 2),
      Text('وحدات رمز «${sym.name}» — تغيير الوحدة يعني أن الأسعار الجديدة تُحسب بالوحدة الجديدة', style: TextStyle(fontSize: 9.5, color: A2Z.ink3Of(context))),
      const SizedBox(height: 6),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final u in units)
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => setState(() => _unit = u),
              child: Container(
                // v16.18.4 (QA): ارتفاع الشرائح ≥ 44 (كان 37)
                constraints: const BoxConstraints(minHeight: 44),
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: _unit == u ? k123Blue : A2Z.surfaceOf(context),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _unit == u ? k123Blue : A2Z.lineOf(context)),
                ),
                child: Text(u, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: _unit == u ? Colors.white : A2Z.inkSoftOf(context))),
              ),
            ),
        ],
      ),
      const SizedBox(height: 12),
      _tierFields(context),
      const SizedBox(height: 4),
    ];
  }

  /// حقول مستويات البيع (تجزئة/جملة/جملة الجملة + السعر الخاص)
  /// hideRetail: الوجبات والوزن يحسبان الأساسي تلقائياً من المحرر الذكي
  Widget _tierFields(BuildContext context, {bool hideRetail = false}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (hideRetail)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: k123Emerald.withValues(alpha: 0.07), borderRadius: BorderRadius.circular(10)),
              child: Text(
                'السعر الأساسي يُحسب تلقائياً من المحرر أعلاه عند الحفظ',
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: k123Emerald),
              ),
            ),
          ),
        Row(
          children: [
            if (!hideRetail)
              Expanded(
                child: TextField(
                  controller: _retailCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                  decoration: const InputDecoration(labelText: 'سعر التجزئة *', hintText: 'مثال: 2500', border: OutlineInputBorder(), isDense: true),
                ),
              )
            else
              Expanded(
                child: TextField(
                  controller: _retailCtrl,
                  enabled: false,
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: k123Emerald),
                  decoration: const InputDecoration(labelText: 'السعر الأساسي (تلقائي)', border: OutlineInputBorder(), isDense: true),
                ),
              ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _wholesaleCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                decoration: InputDecoration(labelText: 'سعر الجملة', hintText: 'اختياري — من ${p.minWholesaleUnitsText} ${p.unit}', border: const OutlineInputBorder(), isDense: true),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _bulkCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                decoration: InputDecoration(labelText: 'جملة الجملة', hintText: 'اختياري — من ${p.minBulkUnitsText} ${p.unit}', border: const OutlineInputBorder(), isDense: true),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: p.canUseSpecialPrice ? () => setState(() => _special = !_special) : null,
                child: Container(
                  height: 44,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: _special ? k123Amber.withValues(alpha: 0.12) : A2Z.softBgOf(context),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: _special ? k123Amber : A2Z.lineOf(context)),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _special ? Icons.check_circle_rounded : Icons.workspace_premium_outlined,
                        size: 16,
                        color: p.canUseSpecialPrice ? (_special ? k123Amber : A2Z.ink3Of(context)) : A2Z.mutedOf(context),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          p.canUseSpecialPrice ? 'سعر خاص / كميات خاصة' : 'السعر خاص مقفل (سعران مطلوبان)',
                          maxLines: 2,
                          style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: p.canUseSpecialPrice ? A2Z.inkOf(context) : A2Z.mutedOf(context)),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// ============================================================
// صفوف محررات التسعير الذكي — متحكمات نصية تُدار وتُدمّر مع البطاقة
// ============================================================
class _SzRow {
  final TextEditingController name = TextEditingController();
  final TextEditingController price = TextEditingController();
  _SzRow(String nameText, String priceText) {
    name.text = nameText;
    price.text = priceText;
  }
  void dispose() {
    name.dispose();
    price.dispose();
  }
}

class _AdRow {
  final TextEditingController name = TextEditingController();
  final TextEditingController price = TextEditingController();
  bool enabled;
  _AdRow(String nameText, String priceText, this.enabled) {
    name.text = nameText;
    price.text = priceText;
  }
  void dispose() {
    name.dispose();
    price.dispose();
  }
}

class _UnitRow {
  final String name;
  final TextEditingController price = TextEditingController();
  bool enabled;
  _UnitRow(this.name, String priceText, this.enabled) {
    price.text = priceText;
  }
  void dispose() {
    price.dispose();
  }
}
