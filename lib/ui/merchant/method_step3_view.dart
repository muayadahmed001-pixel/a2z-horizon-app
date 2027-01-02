// ============================================================
// A2Z HORIZON — الشاشة (٣) التسعير والتكلفة (التجزئة والجملة) — v16.32
// مطابقة لملف HTML المرجعي المعتمد (renderStep3) مع هوية A2Z:
//  • بحث باسم الصنف أو القسم.
//  • بطاقة لكل صنف: الصورة والاسم والقسم والربح وزر السعر/اضغط للتسعير.
//  • سعر الشراء + 4 مستويات: التجزئة / الجملة /
//    جملة الجملة / سعر خاص.
//  • حسب طريقة البيع:
//      - مقاسات وألوان: سعر كل تشكيلة (يحفظ في product_variants).
//      - مطاعم: أسعار أحجام الوجبة + أسعار وتفعيل الإضافات.
//      - بالكيلو: الحد الأدنى (بالمبلغ أو بالجرام) مع التحويل التلقائي.
//      - بالمتر/باللتر/القطعة: أسعار الوحدات ومعامل المخزون.
//  • زر «حفظ التسعير وتفعيل البيع» مع نفس شروط ورسائل المرجع.
// ============================================================
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/sale_methods.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/server_product_publish.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';
import 'method_flow_shared.dart';
import 'step123_shared.dart';

class MethodStep3View extends StatefulWidget {
  final int? initialStoreId;
  const MethodStep3View({super.key, this.initialStoreId});

  @override
  State<MethodStep3View> createState() => _MethodStep3ViewState();
}

class _MethodStep3ViewState extends State<MethodStep3View> {
  int? _storeId;
  bool _loading = true;
  Object? _error; // دورة 22: فشل التحميل يظهر بطاقة إعادة محاولة بدل سبينر أبد
  List<Product> _products = [];
  final Map<int, List<ProductVariant>> _variants = {};
  final _searchCtrl = TextEditingController();
  String _search = '';
  // دورة 25 (ملاحظة العميل): وحدات الشراء المخصصة الموجودة على منتجات
  // المتجر — تجمع مرة بعد التحميل وتُمرر لبطاقات التسعير (كرتون/باكت
  // + أي وحدة أضافها التاجر على أي منتج).
  List<String> _purchaseUnitOptions = [];

  /// وحدات الشراء الجاهزة بجوار سعر الشراء — كلمة العميل: «كرتون باكت او
  /// اكتب اي واحده يشتيها يضيف اي وحده بعدين».
  static const List<String> _purchaseUnitPresets = [
    'كرتون',
    'باكت',
    'كيس',
    'علبة',
    'درزن',
    'شدة',
    'قرطاس',
  ];

  List<String> _gatherPurchaseUnits(List<Product> products) {
    final out = <String>[];
    for (final p in products) {
      try {
        final pu = ProductMethodInfo.fromProduct(p).purchaseUnit.trim();
        if (pu.isNotEmpty && !out.contains(pu)) out.add(pu);
      } catch (_) {}
    }
    return out;
  }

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
    await _load();
  }

  Future<void> _load() async {
    final sid = _storeId;
    if (sid == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    final app = context.read<AppState>();
    try {
      final list = await app.repo.products(sid, onlyActive: false);
      final vars = <int, List<ProductVariant>>{};
      for (final p in list) {
        // دورة 22: فشل تشكيلة واحدة لا يُسقط الشاشة كلها — مثل شاشة الكميات (٢) الموازية
        try {
          vars[p.id] = await app.repo.variantsOf(p.id);
        } catch (_) {
          vars[p.id] = const [];
        }
      }
      if (!mounted) return;
      setState(() {
        _products = list;
        _variants
          ..clear()
          ..addAll(vars);
        _purchaseUnitOptions = _gatherPurchaseUnits(list);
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

  /// v16.40: حذف المنتج من شاشة التسعير — تحكم كامل من كل شاشة.
  Future<void> deleteProduct(Product p) async {
    final ok = await A2ZDialogs.confirm(
      context,
      title: 'حذف «${p.name}»؟',
      message:
          'سيُحذف المنتج نهائياً مع تشكيلاته وأسعاره. سجلات الطلبات السابقة تحتفظ باسمه وسعره لحظة البيع.',
      confirmLabel: 'حذف نهائي',
      cancelLabel: 'تراجع',
      danger: true,
      icon: Icons.delete_outline_rounded,
    );
    if (!ok || !mounted) return;
    final app = context.read<AppState>();
    final r = await app.repo.deleteProduct(
      ownerId: app.me!.id,
      productId: p.id,
    );
    if (!mounted) return;
    toast(context, r.message, error: !r.ok);
    await _load();
  }

  /// v16.40: مسح الباركود بالكاميرا ثم البحث به — يسهّل تسعير صنف بلا كتابة
  Future<void> _scanBarcode() async {
    final code = await showDialog<String>(
      context: context,
      builder: (_) => const RawBarcodeScannerDialog(),
    );
    final c = code?.trim() ?? '';
    if (c.isEmpty || !mounted) return;
    _searchCtrl.text = c;
    setState(() => _search = c);
    final found = _products.where((p) => p.barcode == c).length;
    toast(
      context,
      found > 0
          ? 'الباركود يطابق $found منتج — سعّره مباشرة'
          : 'لا يوجد منتج بهذا الباركود ($c)',
      warning: found == 0,
    );
  }

  @override
  Widget build(BuildContext context) {
    final q = normalizeArabic(_search);
    final list = _products.where((p) {
      if (q.isEmpty) return true;
      final hay = normalizeArabic('${p.name} ${p.category}');
      return hay.contains(q);
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          '٣. التسعير والتكلفة (التجزئة والجملة)',
          style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
        ),
        // v16.40 (بلاغ العميل): حُذف شريح «واجهة العميل» من الزاوية اليسرى —
        // البحث وزر الباركود بنفس الصف هما إجراء الشاشة، ومعاينة العميل تُفتح
        // من بوابة التاجر.
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          // دورة 22: فشل تحميل منتجات التسعير — بطاقة إعادة المحاولة المعتمدة
          ? ErrorRetryCard(
              label: 'تعذر تحميل منتجات التسعير',
              error: '$_error',
              onRetry: _load,
            )
          : _storeId == null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'لا يوجد متجر تاجر محدد — افتح الشاشة من بوابة التاجر',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: A2Z.ink3Of(context)),
                ),
              ),
            )
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 28),
                children: [
                  // v16.40 (بلاغ العميل): حقل البحث + زر الباركود بنفس الصف — كان البحث
                  // وحده بلا ماسح؛ الآن الكاميرا تملأ البحث فوراً كسائر الشاشات.
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _searchCtrl,
                          style: TextStyle(
                            fontSize: 13,
                            color: A2Z.inkOf(context),
                          ),
                          decoration: methodInputDecoration(
                            context,
                            hint: 'ابحث باسم الصنف أو القسم...',
                            prefixIcon: const Icon(Icons.search_rounded, size: 20),
                            suffixIcon: _search.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(Icons.clear_rounded, size: 18),
                                    onPressed: () {
                                      _searchCtrl.clear();
                                      setState(() => _search = '');
                                    },
                                  )
                                : null,
                          ),
                          onChanged: (v) => setState(() => _search = v),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Tooltip(
                        message: 'مسح الباركود بالكاميرا',
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: _scanBarcode,
                          child: Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: A2Z.royalBlue.withValues(alpha: 0.10),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: A2Z.royalBlue.withValues(alpha: 0.5),
                              ),
                            ),
                            child: const Icon(
                              Icons.qr_code_scanner_rounded,
                              size: 24,
                              color: A2Z.royalBlue,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (list.isEmpty)
                    FlowCard(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 26),
                        child: Column(
                          children: [
                            Icon(
                              Icons.sell_outlined,
                              size: 38,
                              color: A2Z.ink3Of(context),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              _products.isEmpty
                                  ? 'لا توجد أصناف بعد — أضف صنفك من (١) إدخال المنتج'
                                  : 'لا توجد أصناف مطابقة لبحثك',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: A2Z.ink3Of(context),
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    for (final p in list)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _MethodPriceCard(
                          key: ValueKey('price_${p.id}'),
                          product: p,
                          info: ProductMethodInfo.fromProduct(p),
                          variants: _variants[p.id] ?? const <ProductVariant>[],
                          ownerId: context.read<AppState>().me!.id,
                          storeId: _storeId!,
                          initiallyOpen: !(p.active == 1 && p.price > 0),
                          onSaved: _load,
                          purchaseUnitOptions: _purchaseUnitOptions,
                        ),
                      ),
                ],
              ),
            ),
    );
  }
}

// ============================================================
// بطاقة تسعير صنف واحدة — تحمل حقولها الخاصة (Controllers) لكل طريقة بيع
// ============================================================
class _MethodPriceCard extends StatefulWidget {
  final Product product;
  final ProductMethodInfo info;
  final List<ProductVariant> variants;
  final int ownerId;
  final int storeId;
  final bool initiallyOpen;
  final Future<void> Function() onSaved;
  // دورة 25 (ملاحظة العميل): خيارات وحدة الشراء — كرتون/باكت/… + أي وحدة
  // أضافها التاجر على منتجات المتجر (تجمعها الشاشة الأم من كل المنتجات).
  final List<String> purchaseUnitOptions;

  const _MethodPriceCard({
    super.key,
    required this.product,
    required this.info,
    required this.variants,
    required this.ownerId,
    required this.storeId,
    required this.initiallyOpen,
    required this.onSaved,
    this.purchaseUnitOptions = const [],
  });

  @override
  State<_MethodPriceCard> createState() => _MethodPriceCardState();
}

class _MethodPriceCardState extends State<_MethodPriceCard> {
  late bool _open;
  bool _saving = false;

  // دورة 25 (ملاحظة العميل): وحدة الشراء المختارة — في حالة البطاقة حتى لا
  // تضيع مع إعادة بناء الشاشة الأم قبل الحفظ، + الوحدات المخصصة المضافة
  // في هذه الجلسة على هذه البطاقة.
  String _purchaseUnit = '';
  final List<String> _extraPurchaseUnits = [];

  late final TextEditingController _costCtrl;
  late final TextEditingController _baseCtrl;
  late final TextEditingController _p2Ctrl;
  late final TextEditingController _p3Ctrl;
  late final TextEditingController _p4Ctrl;
  late final TextEditingController _minAmtCtrl;
  late final TextEditingController _minGramsCtrl;

  final Map<int, TextEditingController> _variantCtrls = {};
  final List<TextEditingController> _mealCtrls = [];
  final List<TextEditingController> _addonCtrls = [];
  final List<TextEditingController> _unitCtrls = [];
  final List<TextEditingController> _factorCtrls = [];

  Product get p => widget.product;
  ProductMethodInfo get info => widget.info;
  SaleMethod get method => info.method;
  bool get _usesDimensionPricing =>
      method.calcType == 'meter' &&
      (info.dimensionMode == 'area' || info.dimensionMode == 'volume');

  @override
  void initState() {
    super.initState();
    _open = widget.initiallyOpen;
    _purchaseUnit = info.purchaseUnit.trim();
    _costCtrl = TextEditingController(
      text: p.costPrice > 0 ? Money.fmt(p.costPrice) : '',
    );
    _baseCtrl = TextEditingController(
      text: p.price > 0 ? Money.fmt(p.price) : '',
    );
    _p2Ctrl = TextEditingController(
      text: p.wholesalePrice > 0 ? Money.fmt(p.wholesalePrice) : '0',
    );
    _p3Ctrl = TextEditingController(
      text: p.bulkPrice > 0 ? Money.fmt(p.bulkPrice) : '0',
    );
    _p4Ctrl = TextEditingController(
      text: info.price4 > 0 ? Money.fmt(info.price4) : '0',
    );
    _minAmtCtrl = TextEditingController(
      text: info.minAmount > 0 ? Money.fmt(info.minAmount) : '',
    );
    _minGramsCtrl = TextEditingController(
      text: info.minGrams > 0 ? '${info.minGrams}' : '',
    );
    _buildDynamicControllers();
  }

  void _buildDynamicControllers() {
    for (final c in _variantCtrls.values) {
      c.dispose();
    }
    _variantCtrls.clear();
    for (final c in _mealCtrls) {
      c.dispose();
    }
    _mealCtrls.clear();
    for (final c in _addonCtrls) {
      c.dispose();
    }
    _addonCtrls.clear();
    for (final c in _unitCtrls) {
      c.dispose();
    }
    _unitCtrls.clear();
    for (final c in _factorCtrls) {
      c.dispose();
    }
    _factorCtrls.clear();

    if (method.isVariants) {
      for (final v in widget.variants) {
        final pr = v.price ?? 0;
        _variantCtrls[v.id] = TextEditingController(
          text: pr > 0 ? Money.fmt(pr) : '',
        );
      }
    }
    if (method.isFood) {
      for (final o in info.mealOptions) {
        _mealCtrls.add(
          TextEditingController(text: o.price > 0 ? Money.fmt(o.price) : '0'),
        );
      }
      for (final a in info.addons) {
        _addonCtrls.add(
          TextEditingController(text: a.price > 0 ? Money.fmt(a.price) : '0'),
        );
      }
    }
    if (!method.isFood && !method.isWeight && info.multiUnits.isNotEmpty) {
      for (final u in info.multiUnits) {
        _unitCtrls.add(
          TextEditingController(text: u.price > 0 ? Money.fmt(u.price) : ''),
        );
        if (method.isMeasured) {
          final f = u.stockFactor ?? defaultUnitFactor(method, u.name);
          _factorCtrls.add(
            TextEditingController(
              text: f != null && f > 0 ? _fmtFactor(f) : '',
            ),
          );
        }
      }
    }
  }

  String _fmtFactor(double f) =>
      f == f.roundToDouble() ? f.round().toString() : f.toString();

  @override
  void didUpdateWidget(covariant _MethodPriceCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    // إعادة تحميل البيانات بعد الحفظ: حدّث الحقول من المنتج الجديد دون فقدان حالة الفتح
    if (!identical(oldWidget.product, widget.product)) {
      _purchaseUnit = info.purchaseUnit.trim();
      _costCtrl.text = p.costPrice > 0 ? Money.fmt(p.costPrice) : '';
      _baseCtrl.text = p.price > 0 ? Money.fmt(p.price) : '';
      _p2Ctrl.text = p.wholesalePrice > 0 ? Money.fmt(p.wholesalePrice) : '0';
      _p3Ctrl.text = p.bulkPrice > 0 ? Money.fmt(p.bulkPrice) : '0';
      _p4Ctrl.text = info.price4 > 0 ? Money.fmt(info.price4) : '0';
      _minAmtCtrl.text = info.minAmount > 0 ? Money.fmt(info.minAmount) : '';
      _minGramsCtrl.text = info.minGrams > 0 ? '${info.minGrams}' : '';
      _buildDynamicControllers();
    }
  }

  @override
  void dispose() {
    _costCtrl.dispose();
    _baseCtrl.dispose();
    _p2Ctrl.dispose();
    _p3Ctrl.dispose();
    _p4Ctrl.dispose();
    _minAmtCtrl.dispose();
    _minGramsCtrl.dispose();
    for (final c in _variantCtrls.values) {
      c.dispose();
    }
    for (final c in _mealCtrls) {
      c.dispose();
    }
    for (final c in _addonCtrls) {
      c.dispose();
    }
    for (final c in _unitCtrls) {
      c.dispose();
    }
    for (final c in _factorCtrls) {
      c.dispose();
    }
    super.dispose();
  }

  int _money(TextEditingController c) {
    final v = Money.parseCur(c.text);
    return v < 0 ? 0 : v;
  }

  int _liveKiloPrice() {
    final b = _money(_baseCtrl);
    if (b > 0) return b;
    return p.price > 0 ? p.price : 100; // 1 ر.ي حد أدنى كما في المرجع
  }

  /// معلومات الحد الأدنى للوزن محسوبة من القيم الحية (كالمرجع getWeightMinInfo)
  ({String mode, int minGrams, int minAmount, int kiloPrice}) _weightMin() {
    final kilo = _liveKiloPrice();
    if (info.minMode == 'grams') {
      final g = info.minGrams < 0 ? 0 : info.minGrams;
      final amt = g > 0 ? (g * kilo / 1000).round() : 0;
      return (mode: 'grams', minGrams: g, minAmount: amt, kiloPrice: kilo);
    }
    final amt = _money(_minAmtCtrl);
    final grams = amt > 0 ? (amt * 1000 / kilo).round() : 0;
    return (mode: 'amount', minGrams: grams, minAmount: amt, kiloPrice: kilo);
  }

  int _liveBaseOrMinOption() {
    final base = _money(_baseCtrl);
    if (base > 0) return base;
    if (method.isFood && _mealCtrls.isNotEmpty) {
      final vals = _mealCtrls.map(_money).where((v) => v > 0).toList();
      if (vals.isNotEmpty) return vals.reduce((a, b) => a < b ? a : b);
    }
    return base;
  }

  int _liveSellPrice() {
    if (method.isVariants && _variantCtrls.isNotEmpty) {
      final vals = _variantCtrls.values
          .map(_money)
          .where((v) => v > 0)
          .toList();
      if (vals.isNotEmpty) return vals.reduce((a, b) => a < b ? a : b);
    }
    return _liveBaseOrMinOption();
  }

  String _labelOfVariant(ProductVariant v) {
    if (v.options.isNotEmpty) {
        return v.options.values.where((e) => e.isNotEmpty).join(' • ');
    }
    return v.label;
  }

  Future<void> _save() async {
    if (_saving) return;
    final app = context.read<AppState>();
    void msgErr(String m) {
      toast(context, m, error: true);
    }

    // ---- قراءة القيم من الحقول ----
    var retail = _money(_baseCtrl);
    if (retail <= 0 && method.isFood && _mealCtrls.isNotEmpty) {
      final vals = _mealCtrls.map(_money).where((v) => v > 0).toList();
      if (vals.isNotEmpty) retail = vals.reduce((a, b) => a < b ? a : b);
    }

    // أسعار الوجبات والإضافات
    final mealPrices = <int>[];
    for (var i = 0; i < info.mealOptions.length; i++) {
      final price = i < _mealCtrls.length
          ? _money(_mealCtrls[i])
          : info.mealOptions[i].price;
      mealPrices.add(price);
    }
    final addonPrices = <int>[];
    for (var i = 0; i < info.addons.length; i++) {
      final price = i < _addonCtrls.length
          ? _money(_addonCtrls[i])
          : info.addons[i].price;
      addonPrices.add(price);
    }

    // أسعار التشكيلات
    final variantPrices = <int, int>{};
    for (final v in widget.variants) {
      final c = _variantCtrls[v.id];
      variantPrices[v.id] = c != null ? _money(c) : (v.price ?? 0);
    }

    // أسعار الوحدات ومعاملات المخزون
    final unitPrices = <int>[];
    final unitFactors = <double?>[];
    for (var i = 0; i < info.multiUnits.length; i++) {
      final u = info.multiUnits[i];
      unitPrices.add(i < _unitCtrls.length ? _money(_unitCtrls[i]) : u.price);
      double? f;
      if (i < _factorCtrls.length) {
        final t = _factorCtrls[i].text.trim();
        final d = double.tryParse(t);
        f = (d != null && d > 0) ? d : null;
      } else {
        f = u.stockFactor;
      }
      unitFactors.add(f ?? defaultUnitFactor(method, u.name));
    }

    // ---- شروط المرجع نفسها ----
    if (method.isVariants) {
      if (widget.variants.isEmpty ||
          variantPrices.values.any((pr) => pr <= 0)) {
        msgErr('أدخل سعراً أكبر من صفر لكل مقاس / لون');
        return;
      }
      retail = variantPrices.values.reduce((a, b) => a < b ? a : b);
    }
    if (method.isFood) {
      if (info.mealOptions.isEmpty || mealPrices.any((pr) => pr <= 0)) {
        msgErr('أدخل سعراً لكل حجم أو خيار بيع مفعّل');
        return;
      }
      retail = mealPrices.reduce((a, b) => a < b ? a : b);
    }
    if (method.isMeasured &&
        !method.isWeight &&
        info.sellMode != 'amount' &&
        !_usesDimensionPricing) {
      final enabledIdx = <int>[];
      for (var i = 0; i < info.multiUnits.length; i++) {
        if (info.multiUnits[i].enabled) enabledIdx.add(i);
      }
      if (enabledIdx.isEmpty || enabledIdx.any((i) => unitPrices[i] <= 0)) {
        msgErr('أدخل سعر كل وحدة بيع مفعّلة');
        return;
      }
      if (enabledIdx.any(
        (i) => !(unitFactors[i] != null && unitFactors[i]! > 0),
      )) {
        msgErr('حدد معامل المخزون لكل وحدة غير قياسية قبل تفعيل البيع');
        return;
      }
    }
    if (retail <= 0) {
      msgErr('يرجى إدخال سعر التجزئة أكبر من صفر');
      return;
    }

    setState(() => _saving = true);

    // ---- حفظ التشكيلات أولاً (إن وُجدت) ----
    if (method.isVariants && widget.variants.isNotEmpty) {
      final rv = await app.repo.saveProductVariants(
        ownerId: widget.ownerId,
        storeId: widget.storeId,
        productId: p.id,
        variants: [
          for (final v in widget.variants)
            (
              options: v.options,
              price: variantPrices[v.id] ?? 0,
              priceDelta: v.priceDelta,
              stockSteps: v.stockSteps,
              barcode: v.barcode,
              image: v.image,
            ),
        ],
      );
      if (!mounted) return;
      if (!rv.ok) {
        setState(() => _saving = false);
        toast(context, rv.message, error: true);
        return;
      }
    }

    // ---- تحديث بيانات الطريقة (الأسعار + الحد الأدنى + معاملات المخزون) ----
    for (var i = 0; i < info.mealOptions.length; i++) {
      if (i < mealPrices.length) info.mealOptions[i].price = mealPrices[i];
    }
    for (var i = 0; i < info.addons.length; i++) {
      if (i < addonPrices.length) info.addons[i].price = addonPrices[i];
    }
    for (var i = 0; i < info.multiUnits.length; i++) {
      if (i < unitPrices.length) info.multiUnits[i].price = unitPrices[i];
      if (i < unitFactors.length && unitFactors[i] != null) {
          info.multiUnits[i].stockFactor = unitFactors[i];
      }
    }
    if (method.isWeight) {
      final g = int.tryParse(_minGramsCtrl.text.trim()) ?? info.minGrams;
      info.minGrams = g < 0 ? 0 : g;
      info.minAmount = _money(_minAmtCtrl);
      if (info.sellMode == 'both') {
        // v16.47.3: في وضع «الاثنان معاً» الحقلان مستقلان — يُشتق الفارغ
        // فقط من المدخل؛ لا يُطمس ما أدخله التاجر في الحقل الآخر.
        if (info.minAmount <= 0 && info.minGrams > 0) {
          info.minAmount = (info.minGrams * _liveKiloPrice() / 1000).round();
        } else if (info.minGrams <= 0 && info.minAmount > 0) {
          info.minGrams = (info.minAmount * 1000 / _liveKiloPrice()).round();
        }
      } else if (info.minMode == 'grams') {
        info.minAmount = info.minGrams > 0
            ? (info.minGrams * _liveKiloPrice() / 1000).round()
            : 0;
      } else {
        info.minGrams = info.minAmount > 0
            ? (info.minAmount * 1000 / _liveKiloPrice()).round()
            : 0;
      }
      // v16.47.3: الحد الأدنى يتبع طريقة البيع عند الحفظ أيضاً.
      info.syncMinMode();
    }
    final price4 = _money(_p4Ctrl);
    info.price4 = price4;
    // دورة 25: وحدة الشراء تُحفظ مع بيانات الطريقة (سعر الشراء كرتون/باكت…)
    info.purchaseUnit = _purchaseUnit;
    info.priced = true;
    final meta = info.toJson();

    final r = await app.repo.saveMethodPricing(
      ownerId: widget.ownerId,
      productId: p.id,
      retailPrice: retail,
      unit: p.unit.trim().isEmpty ? method.defaultUnit : p.unit,
      wholesalePrice: _money(_p2Ctrl),
      wholesaleMinQty: 1,
      bulkPrice: _money(_p3Ctrl),
      bulkMinQty: 1,
      isSpecialPrice: price4 > 0,
      costPrice: _money(_costCtrl),
      methodMeta: meta,
      activate: true,
    );
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (r.ok) _open = false;
    });
    if (!r.ok) {
      toast(context, r.message, error: true);
      return;
    }
    toast(context, 'تم حفظ التسعير ومستويات الأسعار');
    // v16.47.4: تحديث عدادات البوابة (مسعّر/بانتظار السعر) فور النجاح.
    app.bump();
    // v16.47.4: النشر إلى الخادم بعد اكتمال التسعير — يصل المنتج إلى السوق
    // وبوابة الكاشير على بقية الأجهزة. الحفظ المحلي مصدر الحقيقة، وإذا رفض
    // الخادم النشر صراحة (مثل طرق بيع لا يدعمها محرك التسعير البعيد بعد)
    // يظهر سبب الرفض للتاجر بدل فشل صامت.
    final storeId = widget.storeId;
    unawaited(
      ServerProductPublish.publishIfOnline(
              localStoreId: storeId, productId: p.id)
          .then((reason) {
        if (reason == null || !mounted) return;
        toast(context, 'المنتج محفوظ محلياً ولم يُنشر للسوق: $reason');
      }),
    );
    await widget.onSaved();
  }

  @override
  Widget build(BuildContext context) {
    final sell = p.active == 1 && p.price > 0 ? p.price : _liveSellPrice();
    final cost = _money(_costCtrl);
    final int? profit = (cost > 0 && sell > 0) ? sell - cost : null;
    return FlowCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ---------- رأس البطاقة ----------
          Row(
            children: [
              MethodThumb(product: p, size: 44),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      p.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: A2Z.inkOf(context),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: p.category.trim().isEmpty
                                ? method.shortName
                                : p.category.trim(),
                            style: TextStyle(
                              fontSize: 11,
                              color: A2Z.ink3Of(context),
                            ),
                          ),
                          if (profit != null) ...[
                            TextSpan(
                              text: ' • الربح: ',
                              style: TextStyle(
                                fontSize: 11,
                                color: A2Z.ink3Of(context),
                              ),
                            ),
                            TextSpan(
                              text: '${Money.fmt(profit)} ر.ي',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: profit >= 0
                                    ? k123Emerald
                                    : A2Z.destructiveOf(context),
                              ),
                            ),
                          ],
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              // v16.40 (بلاغ العميل «تحكم كامل — حذف من كل شاشة»): حذف
              // المنتج من شاشة التسعير مباشرة — بنفس مسار التأكيد في
              // شاشة الإدخال.
              IconButton(
                tooltip: 'حذف «${p.name}»',
                icon: Icon(
                  Icons.delete_outline_rounded,
                  size: 19,
                  color: A2Z.destructiveOf(context),
                ),
                onPressed: () => context
                    .findAncestorStateOfType<_MethodStep3ViewState>()
                    ?.deleteProduct(p),
              ),
              const SizedBox(width: 6),
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => setState(() => _open = !_open),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: (p.active == 1 && p.price > 0)
                        ? A2Z.okSoftOf(context)
                        : A2Z.warnSoftOf(context),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    (p.active == 1 && p.price > 0)
                        ? '${Money.fmt(p.price)} ر.ي'
                        : 'اضغط للتسعير',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: (p.active == 1 && p.price > 0)
                          ? A2Z.okOf(context)
                          : A2Z.warnOf(context),
                    ),
                  ),
                ),
              ),
            ],
          ),

          // ---------- جسم التسعير ----------
          if (_open) ...[
            const SizedBox(height: 12),
            Divider(height: 1, color: A2Z.lineOf(context)),
            const SizedBox(height: 12),

            // سعر الشراء + وحدة الشراء (ملاحظة العميل) + مستويات الأسعار الأربعة
            Container(
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: A2Z.softBgOf(context),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: A2Z.lineOf(context)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // دورة 25 (ملاحظة العميل ٢٠٢٦/١٢/٢١): «فوق سعر الشراء ضيف
                  // جنبه حقل ثاني وحدة الشراء كرتون باكت او اكتب اي واحده
                  // يشتيها» — الحقلان بجوار بعضهما بنمط صف مستويات الأسعار.
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          children: [
                            Text(
                              'سعر الشراء',
                              textAlign: TextAlign.center,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: A2Z.commerceOf(context),
                              ),
                            ),
                            const SizedBox(height: 4),
                            _numField(
                              controller: _costCtrl,
                              hint: '0',
                              textAlign: TextAlign.center,
                              dense: true,
                              onChanged: (_) => setState(() {}),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Column(
                          children: [
                            Text(
                              'وحدة الشراء',
                              textAlign: TextAlign.center,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: A2Z.ink3Of(context),
                              ),
                            ),
                            const SizedBox(height: 4),
                            _purchaseUnitDropdown(context),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(
                    'سعر شراء الوحدة من المورد — ووحدة الشراء كرتون/باكت أو أي وحدة تكتبها وتضاف بعدين',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 9.5,
                      height: 1.4,
                      color: A2Z.ink3Of(context),
                    ),
                  ),
                  const SizedBox(height: 9),
                  Divider(height: 1, color: A2Z.lineOf(context)),
                  const SizedBox(height: 9),
                  Row(
                    children: [
                      Expanded(
                        child: _tierField(
                          'التجزئة',
                          _baseCtrl,
                          highlight: true,
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _tierField(
                          'الجملة',
                          _p2Ctrl,
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _tierField(
                          'جملة الجملة',
                          _p3Ctrl,
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _tierField(
                          'سعر خاص',
                          _p4Ctrl,
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // ---------- حسب الطريقة ----------
            if (method.isVariants) ..._buildVariantsFields(context),
            if (method.isFood) ..._buildFoodFields(context),
            if (method.isWeight) ..._buildWeightFields(context),
            if (_usesDimensionPricing)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  info.dimensionMode == 'volume'
                      ? 'سعر الشراء وشرائح السعر لكل متر مكعب (م³). أدخل كمية المخزون بالمتر المكعب في الخطوة ٢.'
                      : 'سعر الشراء وشرائح السعر لكل متر مربع (م²). أدخل كمية المخزون بالمتر المربع في الخطوة ٢.',
                  style: TextStyle(
                    fontSize: 10.5,
                    height: 1.5,
                    color: A2Z.commerceDeepOf(context),
                  ),
                ),
              ),
            if (!method.isFood &&
                !method.isWeight &&
                !_usesDimensionPricing &&
                info.multiUnits.isNotEmpty)
              ..._buildUnitFields(context),

            const SizedBox(height: 12),
            SizedBox(
              height: 46,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: A2Z.commerceGradientOf(context),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: _saving ? null : _save,
                    child: Center(
                      child: _saving
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                                color: Colors.white,
                              ),
                            )
                          : const Text(
                              'حفظ التسعير وتفعيل البيع',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ---------- حقول المقاسات والألوان ----------
  List<Widget> _buildVariantsFields(BuildContext context) {
    return [
      Text(
        'سعر كل مقاس / لون',
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: A2Z.inkOf(context),
        ),
      ),
      const SizedBox(height: 8),
      for (final v in widget.variants)
        Padding(
          padding: const EdgeInsets.only(bottom: 7),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
            decoration: BoxDecoration(
              color: A2Z.softBgOf(context),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _labelOfVariant(v),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: A2Z.inkOf(context),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                _numField(
                  controller: _variantCtrls[v.id] ?? TextEditingController(),
                  hint: 'السعر',
                  width: 96,
                  onChanged: (_) => setState(() {}),
                ),
              ],
            ),
          ),
        ),
      if (widget.variants.isEmpty)
        Text(
          'لا توجد تشكيلات لهذا الصنف — أعد إدخاله من (١) مع مقاس ولون.',
          style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context)),
        ),
    ];
  }

  // ---------- حقول المطاعم ----------
  List<Widget> _buildFoodFields(BuildContext context) {
    return [
      Text(
        'أسعار خيارات الكمية:',
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: A2Z.inkOf(context),
        ),
      ),
      const SizedBox(height: 7),
      for (var i = 0; i < info.mealOptions.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
            decoration: BoxDecoration(
              color: A2Z.softBgOf(context),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    info.mealOptions[i].name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: A2Z.inkOf(context),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                _numField(
                  controller: _mealCtrls[i],
                  width: 96,
                  onChanged: (_) => setState(() {}),
                ),
              ],
            ),
          ),
        ),
      if (info.addons.isNotEmpty) ...[
        const SizedBox(height: 6),
        Text(
          'أسعار الإضافات والتوابع:',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: A2Z.inkOf(context),
          ),
        ),
        const SizedBox(height: 7),
        for (var i = 0; i < info.addons.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
              decoration: BoxDecoration(
                color: A2Z.softBgOf(context),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  _MiniToggle(
                    value: info.addons[i].enabled,
                    onChanged: (v) =>
                        setState(() => info.addons[i].enabled = v),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      info.addons[i].name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: A2Z.inkOf(context),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _numField(controller: _addonCtrls[i], width: 96),
                ],
              ),
            ),
          ),
      ],
    ];
  }

  // ---------- حقول الحد الأدنى للوزن ----------
  List<Widget> _buildWeightFields(BuildContext context) {
    final wMin = _weightMin();
    final orange = A2Z.commerceOf(context);
    final darkOrange = A2Z.commerceDeepOf(context);
    final midOrange = A2Z.inkSoftOf(context);
    final softOrange = A2Z.commerceSoftOf(context);
    final borderOrange = A2Z.commerceBorderOf(context);
    return [
      Container(
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          color: softOrange,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: borderOrange),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'الحد الأدنى للبيع',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: darkOrange,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: A2Z.surfaceOf(context),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: borderOrange),
                  ),
                  child: Text(
                    // v16.47.3: الشارة تعكس طريقة البيع المختارة في (١)
                    info.sellMode == 'both'
                        ? 'بالوزن وبالمبلغ'
                        : (info.sellMode == 'unit' ? 'بالوزن' : 'بالمبلغ'),
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w600,
                      color: midOrange,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 9),
            const SizedBox(height: 9),
            // v16.47.3 (ملاحظة العميل ٣٠/١٢/٢٠٢٦): الحقول تتبع «طريقة
            // البيع للزبون» المختارة في (١) — بالمبلغ فقط: حقل المبلغ،
            // بالوزن فقط: حقل الجرام، والاثنان معاً: الحقلان معاً.
            // زال مبدّل «تحديد بالمبلغ/تحديد بالجرام» (كان يكرر الاختيار).
            if (info.sellMode == 'both')
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'الحد الأدنى بالمبلغ (ر.ي)',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: midOrange,
                          ),
                        ),
                        const SizedBox(height: 4),
                        _numField(
                          controller: _minAmtCtrl,
                          textAlign: TextAlign.center,
                          fillColor: A2Z.surfaceOf(context),
                          borderColor: borderOrange,
                          onChanged: (v) {
                            setState(() {
                              info.minAmount = _money(_minAmtCtrl);
                              info.syncMinMode();
                            });
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'الحد الأدنى بالجرام (جم)',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: midOrange,
                          ),
                        ),
                        const SizedBox(height: 4),
                        _numField(
                          controller: _minGramsCtrl,
                          textAlign: TextAlign.center,
                          fillColor: A2Z.surfaceOf(context),
                          borderColor: borderOrange,
                          allowDecimal: false,
                          onChanged: (v) {
                            setState(() {
                              info.minGrams = int.tryParse(v.trim()) ?? 0;
                              if (info.minGrams < 0) info.minGrams = 0;
                              info.syncMinMode();
                            });
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              )
            else
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          info.sellMode == 'unit'
                              ? 'الحد الأدنى بالجرام (جم)'
                              : 'الحد الأدنى بالمبلغ (ر.ي)',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: midOrange,
                          ),
                        ),
                        const SizedBox(height: 4),
                        if (info.sellMode == 'unit')
                          _numField(
                            controller: _minGramsCtrl,
                            textAlign: TextAlign.center,
                            fillColor: A2Z.surfaceOf(context),
                            borderColor: borderOrange,
                            allowDecimal: false,
                            onChanged: (v) {
                              setState(() {
                                info.minGrams = int.tryParse(v.trim()) ?? 0;
                                if (info.minGrams < 0) info.minGrams = 0;
                                info.syncMinMode();
                              });
                            },
                          )
                        else
                          _numField(
                            controller: _minAmtCtrl,
                            textAlign: TextAlign.center,
                            fillColor: A2Z.surfaceOf(context),
                            borderColor: borderOrange,
                            onChanged: (v) {
                              setState(() {
                                info.minAmount = _money(_minAmtCtrl);
                                info.syncMinMode();
                              });
                            },
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: A2Z.surfaceOf(context),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: borderOrange),
                      ),
                      child: Column(
                        children: [
                          Text(
                            info.sellMode == 'unit'
                                ? 'المقابل تلقائياً بالمبلغ'
                                : 'المقابل تلقائياً بالجرام',
                            style: TextStyle(
                              fontSize: 9.5,
                              color: A2Z.ink3Of(context),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            info.sellMode == 'unit'
                                ? (wMin.minAmount > 0
                                      ? '${Money.fmt(wMin.minAmount)} ر.ي'
                                      : 'بدون حد أدنى')
                                : (wMin.minGrams > 0
                                      ? formatWeightLabel(wMin.minGrams)
                                      : 'بدون حد أدنى'),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: orange,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            const SizedBox(height: 8),
            Text(
              info.sellMode == 'both'
                  ? 'يُفعَّل تلقائياً للعميل خيارا المبلغ والجرامات معاً: كلما زاد أو أنقص العميل الجرامات يتحدث المبلغ فوراً، والعكس صحيح.'
                  : 'يتبع هذا الحد طريقة البيع المختارة في نموذج الإدخال (١) — بالمبلغ فقط أو بالوزن فقط.',
              style: TextStyle(fontSize: 10.5, height: 1.5, color: midOrange),
            ),
          ],
        ),
      ),
    ];
  }

  // ---------- حقول الوحدات المتعددة ----------
  List<Widget> _buildUnitFields(BuildContext context) {
    // v16.45: للمنتجات العامة (بالقطعة والعبوة) العنوان «أسعار وحدات البيع» —
    // لا معامل مخزون ولا تحويل باللتر؛ وللمقيسة (كيلو/لتر/متر) يبقى عنوان
    // الوحدات ومعامل المخزون كما هو.
    final unitsTitle = method.isMeasured
        ? 'أسعار الوحدات ومعامل المخزون:'
        : 'أسعار وحدات البيع:';
    return [
      Text(
        unitsTitle,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: A2Z.inkOf(context),
        ),
      ),
      const SizedBox(height: 7),
      // v16.45: تُعرض وحدها المفعّلة فقط — وحدات البيع التي يختارها التاجر في
      // الخطوة (١) هي التي تُسعّر هنا وتظهر للزبون؛ الوحدات غير المفعّلة لا
      // حقول فارغة لها (باقي محاذاة الفهارس مع المتحكمات كما هي).
      for (var i = 0; i < info.multiUnits.length; i++)
        if (info.multiUnits[i].enabled)
        Padding(
          padding: const EdgeInsets.only(bottom: 7),
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: A2Z.softBgOf(context),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  info.multiUnits[i].name,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: A2Z.inkOf(context),
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'سعر الوحدة',
                            style: TextStyle(
                              fontSize: 10,
                              color: A2Z.ink3Of(context),
                            ),
                          ),
                          const SizedBox(height: 3),
                          _numField(
                            controller: _unitCtrls[i],
                            textAlign: TextAlign.center,
                            onChanged: (_) => setState(() {}),
                          ),
                        ],
                      ),
                    ),
                    if (method.isMeasured) ...[
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'تعادل كم من ${method.defaultUnit}؟',
                              style: TextStyle(
                                fontSize: 10,
                                color: A2Z.ink3Of(context),
                              ),
                            ),
                            const SizedBox(height: 3),
                            _numField(
                              controller: _factorCtrls[i],
                              hint: 'مثلاً 0.5',
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      if (info.addons.isNotEmpty) ...[
        const SizedBox(height: 8),
        Text(
          'أسعار الإضافات الاختيارية:',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: A2Z.inkOf(context),
          ),
        ),
        const SizedBox(height: 7),
        for (var i = 0; i < info.addons.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
              decoration: BoxDecoration(
                color: A2Z.softBgOf(context),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  _MiniToggle(
                    value: info.addons[i].enabled,
                    onChanged: (value) =>
                        setState(() => info.addons[i].enabled = value),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      info.addons[i].name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: A2Z.inkOf(context),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _numField(
                    controller: _addonCtrls[i],
                    width: 96,
                    onChanged: (_) => setState(() {}),
                  ),
                ],
              ),
            ),
          ),
      ],
      if (method.isMeasured)
        Text(
          'معامل المخزون مهم للوحدات غير القياسية مثل الدبة واللفة؛ أدخل مقدارها بوحدة المخزون الأساسية حتى يمنع النظام تجاوز الكمية.',
          style: TextStyle(
            fontSize: 10,
            height: 1.5,
            color: A2Z.ink3Of(context),
          ),
        ),
    ];
  }

  // ---------- حقول مساعدة ----------
  /// دورة 25: قائمة منسدلة لوحدة الشراء بجوار سعر الشراء — كلمة العميل:
  /// «كرتون باكت او اكتب اي واحده يشتيها يضيف اي وحده بعدين».
  Widget _purchaseUnitDropdown(BuildContext context) {
    final options = <String>[..._MethodStep3ViewState._purchaseUnitPresets];
    for (final u in widget.purchaseUnitOptions) {
      final t = u.trim();
      if (t.isNotEmpty && !options.contains(t)) options.add(t);
    }
    for (final u in _extraPurchaseUnits) {
      if (!options.contains(u)) options.add(u);
    }
    if (_purchaseUnit.isNotEmpty && !options.contains(_purchaseUnit)) {
      options.add(_purchaseUnit);
    }
    return DropdownButtonFormField<String>(
      key: ValueKey('pu-$_purchaseUnit'),
      initialValue: _purchaseUnit,
      isExpanded: true,
      borderRadius: BorderRadius.circular(10),
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: A2Z.inkOf(context),
      ),
      decoration: InputDecoration(
        hintText: 'بدون',
        hintStyle: TextStyle(fontSize: 12, color: A2Z.ink3Of(context)),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        filled: true,
        fillColor: A2Z.surfaceOf(context),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: A2Z.lineOf(context)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: A2Z.primary, width: 1.5),
        ),
      ),
      menuMaxHeight: 300,
      items: [
        const DropdownMenuItem(value: '', child: Text('بدون')),
        for (final u in options) DropdownMenuItem(value: u, child: Text(u)),
        const DropdownMenuItem(
          value: '__ADD__',
          child: Row(
            children: [
              Icon(Icons.add_circle_outline_rounded, size: 16),
              SizedBox(width: 6),
              Expanded(
                child: Text('إضافة وحدة أخرى…', maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            ],
          ),
        ),
      ],
      onChanged: (v) {
        if (v == '__ADD__') {
          _addPurchaseUnitDialog();
          return;
        }
        if (v == null) return;
        setState(() => _purchaseUnit = v);
      },
    );
  }

  Future<void> _addPurchaseUnitDialog() async {
    final ctrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(
          'إضافة وحدة شراء',
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: InputDecoration(
            hintText: 'اكتب الوحدة التي تشتهيها… (مثال: صندوق، طبق)',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            isDense: true,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('إضافة'),
          ),
        ],
      ),
    );
    // المتحكم لا يُدمَّر فور الإغلاق — حركة خروج الحوار ما زالت تستخدمه
    if (name == null || name.isEmpty || !mounted) return;
    if (!_extraPurchaseUnits.contains(name)) {
      _extraPurchaseUnits.add(name);
    }
    setState(() => _purchaseUnit = name);
  }

  Widget _tierField(
    String label,
    TextEditingController ctrl, {
    bool highlight = false,
    ValueChanged<String>? onChanged,
  }) {
    return Column(
      children: [
        Text(
          label,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 10,
            fontWeight: highlight ? FontWeight.w600 : FontWeight.w700,
            color: highlight ? A2Z.commerceOf(context) : A2Z.ink3Of(context),
          ),
        ),
        const SizedBox(height: 4),
        _numField(
          controller: ctrl,
          hint: highlight ? '' : '0',
          textAlign: TextAlign.center,
          dense: true,
          onChanged: onChanged,
        ),
      ],
    );
  }

  Widget _numField({
    required TextEditingController controller,
    String? hint,
    double? width,
    TextAlign textAlign = TextAlign.start,
    bool dense = false,
    Color? fillColor,
    Color? borderColor,
    bool allowDecimal = true,
    ValueChanged<String>? onChanged,
  }) {
    final field = TextField(
      controller: controller,
      textAlign: textAlign,
      keyboardType: TextInputType.numberWithOptions(decimal: allowDecimal),
      inputFormatters: [
        FilteringTextInputFormatter.allow(
          RegExp(allowDecimal ? r'[0-9.]' : r'[0-9]'),
        ),
      ],
      style: TextStyle(
        fontSize: dense ? 12 : 13,
        fontWeight: FontWeight.w600,
        color: A2Z.inkOf(context),
      ),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(fontSize: 12, color: A2Z.ink3Of(context)),
        isDense: true,
        contentPadding: EdgeInsets.symmetric(
          horizontal: 8,
          vertical: dense ? 8 : 10,
        ),
        filled: true,
        fillColor: fillColor ?? A2Z.surfaceOf(context),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: borderColor ?? A2Z.lineOf(context)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: A2Z.primary, width: 1.5),
        ),
      ),
      onChanged: onChanged,
    );
    return width == null ? field : SizedBox(width: width, child: field);
  }
}

/// مفتاح تبديل صغير (مثل toggle الإضافات في المرجع)
class _MiniToggle extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;
  const _MiniToggle({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => onChanged(!value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        width: 34,
        height: 20,
        padding: const EdgeInsets.all(2),
        alignment: value
            ? AlignmentDirectional.centerStart
            : AlignmentDirectional.centerEnd,
        decoration: BoxDecoration(
          color: value ? A2Z.okOf(context) : A2Z.lineOf(context),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Container(
          width: 16,
          height: 16,
          decoration: const BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
          ),
        ),
      ),
    );
  }
}
