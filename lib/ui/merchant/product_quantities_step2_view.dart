// ============================================================
// A2Z HORIZON — الشاشة (٢) الكميات — نظام ١-٢-٣ (v16.19)
// شاشة Scaffold مستقلة تماماً تُفتح مباشرة من بطاقة (٢) في الرئيسية:
//  • تعرض جميع المنتجات المضافة (الصورة + الاسم + الرمز + وحدة القياس).
//  • v16.19 من الملف المرجعي المحدّث: منتجات التشكيلات (ملابس/أحذية/
//    أثاث/إلكترونيات) تُدار كميتها لكل تشكيلة (متدرج −/+/ لكل متغير)،
//    وإجمالي المنتج = مجموع التشكيلات.
//  • بحث بالاسم أو الباركود + زر كاميرا لمسح الباركود.
//  • تعديل الكمية المتوفرة مباشرة (− / إدخال رقمي / +) بحفظ فوري مع
//    كل تغيير، وفلاتر (الكل / بدون كمية / متوفر) بعدادات حية.
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/product_symbols.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';
import 'step123_shared.dart';

class ProductQuantitiesStep2View extends StatefulWidget {
  final int? initialStoreId;
  const ProductQuantitiesStep2View({super.key, this.initialStoreId});

  @override
  State<ProductQuantitiesStep2View> createState() => _ProductQuantitiesStep2ViewState();
}

class _ProductQuantitiesStep2ViewState extends State<ProductQuantitiesStep2View> {
  int? _storeId;
  List<Product> _products = [];
  bool _loading = true;
  Object? _error; // دورة 22: فشل التحميل يظهر بطاقة إعادة محاولة بدل سبينر أبد
  String _search = '';
  String _filter = 'all'; // all | zero | instock
  final Map<int, List<ProductVariant>> _variantsByProduct = {}; // v16.19 تشكيلات كل منتج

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
      // v16.19: تحميل تشكيلات كل منتج — الكمية لكل تشكيلة كما في الملف المرجعي
      final byProduct = <int, List<ProductVariant>>{};
      for (final p in list) {
        try {
          byProduct[p.id] = await app.repo.variantsOf(p.id);
        } catch (_) {
          byProduct[p.id] = const [];
        }
      }
      if (!mounted) return;
      setState(() {
        _products = list;
        _variantsByProduct
          ..clear()
          ..addAll(byProduct);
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
      list = list.where((p) => '${p.name} ${p.barcode}'.toLowerCase().contains(q));
    }
    if (_filter == 'zero') list = list.where((p) => p.tracksQuantity && p.stock <= 0);
    if (_filter == 'instock') list = list.where((p) => p.tracksQuantity && p.stock > 0);
    return list.toList();
  }

  /// v16.18.4 (QA): تُعيد القيمة المخزنة فعلاً (بوحدات البيع) ليُعرض نص الحقل كما خُزّن —
  /// إدخال ١٫٥ قد يُخزَّن ٢ حسب دفعات الوحدة، فلا يصح أن يظل الحقل يعرض ١٫٥.
  Future<num?> _setQty(Product p, num qtyUnits, {bool silent = true}) async {
    final app = context.read<AppState>();
    final r = await app.repo.setSymbolProductQty(ownerId: app.me!.id, productId: p.id, qtyUnits: qtyUnits);
    if (!mounted) return null;
    if (!silent || !r.ok) toast(context, r.message, error: !r.ok);
    if (r.ok) await _reload();
    if (!mounted) return null;
    Product? updated;
    for (final x in _products) {
      if (x.id == p.id) {
        updated = x;
        break;
      }
    }
    return updated?.stepsToUnits(updated.stock);
  }

  /// v16.19: كمية تشكيلة واحدة — متدرج −/+/ لكل متغير يحدث stockSteps مباشرة
  Future<void> _setVariantQty(Product p, ProductVariant v, num qtyUnits, {bool silent = true}) async {
    final app = context.read<AppState>();
    final r = await app.repo.setSymbolVariantQty(ownerId: app.me!.id, productId: p.id, variantId: v.id, qtyUnits: qtyUnits);
    if (!mounted) return;
    if (!silent || !r.ok) toast(context, r.message, error: !r.ok);
    if (r.ok) await _reload();
  }

  /// زر الكاميرا: مسح الباركود ثم البحث به مباشرة
  Future<void> _scanBarcode() async {
    final code = await scanBarcode123(context);
    if (!mounted || code == null || code.isEmpty) return;
    _searchCtrl.text = code;
    setState(() => _search = code);
    final found = _products.where((p) => p.barcode == code).length;
    toast(context, found > 0 ? 'الباركود يطابق $found منتج — عدّل كميته مباشرة' : 'لا يوجد منتج بهذا الباركود ($code)', warning: found == 0);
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
              decoration: const BoxDecoration(color: k123Emerald, shape: BoxShape.circle),
              alignment: Alignment.center,
              child: const Text('٢', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w900)),
            ),
            const SizedBox(width: 8),
            const Text('الكميات', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              // دورة 22: فشل تحميل الكميات — بطاقة إعادة المحاولة المعتمدة
              ? ErrorRetryCard(
                  label: 'تعذر تحميل الكميات والمخزون',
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
    final zeroCount = _products.where((p) => p.tracksQuantity && p.stock <= 0).length;
    final inCount = _products.where((p) => p.tracksQuantity && p.stock > 0).length;
    final list = _filtered;
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
      children: [
        Banner123(
          title: 'حدّد الكمية المتوفرة لكل منتج — وتُحفظ فوراً مع كل تغيير',
          sub: 'ابحث باسم المنتج أو امسح الباركود بالكاميرا، أو استخدم الفلاتر. الكمية بصفر تعني «بدون كمية» ولا يُحذف المنتج.',
          color: k123Emerald,
        ),
        const SizedBox(height: 10),
        // ---------- البحث + الكاميرا ----------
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
            // زر كاميرا لمسح الباركود — كما في الملف المرجعي (48×48 + تسمية v16.18.4)
            Tooltip(
              message: 'مسح الباركود بالكاميرا',
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: _scanBarcode,
                child: Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: k123Emerald.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: k123Emerald.withValues(alpha: 0.5)),
                  ),
                  child: Icon(Icons.qr_code_scanner_rounded, size: 24, color: k123Emerald),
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
            for (final (id, label) in [('all', 'الكل (${_products.length})'), ('zero', 'بدون كمية ($zeroCount)'), ('instock', 'متوفر ($inCount)')])
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => setState(() => _filter = id),
                // v16.18.4 (QA): هدف لمس ≥ 44 (كان ~31)
                child: Container(
                  constraints: const BoxConstraints(minHeight: 44),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    color: _filter == id ? k123Emerald : A2Z.surfaceOf(context),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _filter == id ? k123Emerald : A2Z.lineOf(context)),
                  ),
                  child: Text(label, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: _filter == id ? Colors.white : A2Z.inkSoftOf(context))),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        // ---------- صفوف الكميات ----------
        if (list.isEmpty)
          Banner123(
            title: 'لا توجد منتجات مطابقة',
            sub: _search.isEmpty ? 'أضف منتجات من شاشة (١) «إدخال المنتج» أولاً.' : 'جرّب اسماً آخر أو امسح الباركود الصحيح، أو امسح الفلتر.',
            color: k123Emerald,
          )
        else
          for (final p in list)
            _QtyRow(
              key: ValueKey('qty-${p.id}-${p.stock}-${p.stockType}-${(_variantsByProduct[p.id] ?? const []).map((v) => v.stockSteps).join(',')}'),
              product: p,
              variants: _variantsByProduct[p.id] ?? const [],
              onSetQty: (q, {silent = true}) => _setQty(p, q, silent: silent),
              onSetVariantQty: (v, q, {silent = true}) => _setVariantQty(p, v, q, silent: silent),
            ),
      ],
    );
  }
}

// ============================================================
// صف الكمية — الصورة + الاسم + الرمز + الوحدة + متدرج (− / رقم / +)
// v16.19: للمنتجات ذات التشكيلات — سطر لكل تشكيلة بمتدرجه الخاص
// (المقاس/الموديل/السعة • اللون • RAM) وإجمالي = مجموع التشكيلات.
// ============================================================
class _QtyRow extends StatefulWidget {
  final Product product;
  final List<ProductVariant> variants; // v16.19 تشكيلات المنتج
  final Future<num?> Function(num qty, {bool silent}) onSetQty;
  final Future<void> Function(ProductVariant v, num qty, {bool silent}) onSetVariantQty;

  const _QtyRow({
    super.key,
    required this.product,
    this.variants = const [],
    required this.onSetQty,
    required this.onSetVariantQty,
  });

  @override
  State<_QtyRow> createState() => _QtyRowState();
}

class _QtyRowState extends State<_QtyRow> {
  late final TextEditingController _ctrl;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: _fmtUnits(widget.product.stepsToUnits(widget.product.stock)));
  }

  /// v16.18.4 (QA): صياغة موحّدة لرقم الكمية — الصحيح بلا كسور والكسري كما هو (١٫٥)
  static String _fmtUnits(num u) => u == u.roundToDouble() ? u.round().toString() : u.toString();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Product get p => widget.product;
  List<ProductVariant> get _vars => widget.variants;
  bool get _hasVariants => _vars.isNotEmpty;
  int get _variantsTotal => _vars.fold(0, (s, v) => s + v.stockSteps);

  Future<void> _change(num delta) async {
    if (_busy) return;
    setState(() => _busy = true);
    final cur = p.stepsToUnits(p.stock);
    final next = (cur + delta) < 0 ? 0 : cur + delta;
    await widget.onSetQty(next, silent: true);
    if (mounted) setState(() => _busy = false);
  }

  /// v16.19: متدرج التشكيلة — −/+/ يحفظ stockSteps فورياً كما في الملف المرجعي
  Future<void> _variantChange(ProductVariant v, int delta) async {
    if (_busy) return;
    setState(() => _busy = true);
    final next = v.stockSteps + delta;
    await widget.onSetVariantQty(v, next < 0 ? 0 : next, silent: true);
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _typed(String v) async {
    if (_busy) return;
    final t = v.trim().replaceAll(',', '.');
    if (t.isEmpty) return;
    final q = double.tryParse(t);
    if (q == null || q < 0) {
      toast(context, 'أدخل رقماً صحيحاً — 0 تعني بدون كمية', error: true);
      _ctrl.text = _fmtUnits(p.stepsToUnits(p.stock));
      return;
    }
    setState(() => _busy = true);
    final stored = await widget.onSetQty(q, silent: false);
    if (!mounted) return;
    setState(() {
      _busy = false;
      // v16.18.4 (QA): الحقل يعرض القيمة المخزنة فعلاً — إدخال ١٫٥ يُخزَّن ٢ فيظهر ٢
      if (stored != null) _ctrl.text = _fmtUnits(stored);
    });
  }

  @override
  Widget build(BuildContext context) {
    final sym = symbol123ForProduct(p.emoji);
    final sizes = p.attributeSegments['المقاس'];
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: A2Z.lineOf(context)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              ProductThumb123(product: p),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900)),
                    const SizedBox(height: 4),
                    Text(
                      '${sym.emoji} ${p.category.isNotEmpty ? p.category : sym.name} • الوحدة: ${p.unit}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context)),
                    ),
                    if (sizes != null && sizes.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text('المقاسات: $sizes', style: TextStyle(fontSize: 10, color: k123Blue, fontWeight: FontWeight.w700)),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              // v16.19: منتج تشكيلات — الإجمالي = مجموع التشكيلات (الكمية لكل تشكيلة أدناه)
              if (_hasVariants)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: _variantsTotal > 0 ? k123Emerald.withValues(alpha: 0.1) : A2Z.destructiveOf(context).withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    children: [
                      Text('الإجمالي', style: TextStyle(fontSize: 9, color: A2Z.ink3Of(context), fontWeight: FontWeight.w800)),
                      Text(
                        '$_variantsTotal',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: _variantsTotal > 0 ? k123Emerald : A2Z.destructiveOf(context)),
                      ),
                    ],
                  ),
                )
              else if (p.tracksQuantity)
                Row(
                  children: [
                    _stepBtn(Icons.remove_rounded, A2Z.softBgOf(context), A2Z.inkOf(context), 'خصم وحدة واحدة من الكمية', () => _change(-1)),
                    const SizedBox(width: 6),
                    SizedBox(
                      width: 56,
                      child: TextField(
                        controller: _ctrl,
                        enabled: !_busy,
                        textAlign: TextAlign.center,
                        keyboardType: const TextInputType.numberWithOptions(),
                        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900),
                        decoration: InputDecoration(
                          isDense: true,
                          // v16.18.4 (QA): تسمية للحقل (كان بلا تسمية) — تظهر كتلميح عند الفراغ وتُقرأ في شجرة الدلالات
                          hintText: 'الكمية',
                          contentPadding: const EdgeInsets.symmetric(vertical: 8),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        onSubmitted: _typed,
                        onEditingComplete: () => _typed(_ctrl.text),
                      ),
                    ),
                    const SizedBox(width: 6),
                    _stepBtn(Icons.add_rounded, k123Emerald.withValues(alpha: 0.15), k123Emerald, 'إضافة وحدة واحدة للكمية', () => _change(1)),
                  ],
                )
              else
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: A2Z.okOf(context).withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(p.stockTypeLabel, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: A2Z.okOf(context))),
                ),
            ],
          ),
          // v16.19: صفوف التشكيلات — متدرج لكل متغير كما في الملف المرجعي (renderStep2)
          if (_hasVariants)
            Container(
              margin: const EdgeInsets.only(top: 8),
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
              decoration: BoxDecoration(
                color: A2Z.softBgOf(context),
                borderRadius: BorderRadius.circular(12),
                border: Border(top: BorderSide(color: A2Z.lineOf(context))),
              ),
              child: Column(
                children: [
                  for (final v in _vars)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3, horizontal: 4),
                      child: Row(
                        children: [
                          // دائرة اللون إن وجدت — كما في الملف المرجعي
                          if ((v.options['اللون'] ?? '').isNotEmpty)
                            Padding(
                              padding: const EdgeInsetsDirectional.only(end: 6),
                              child: Container(
                                width: 14,
                                height: 14,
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
                              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: v.stockSteps > 0 ? A2Z.inkOf(context) : A2Z.ink3Of(context)),
                            ),
                          ),
                          _stepBtn(Icons.remove_rounded, A2Z.surfaceOf(context), A2Z.inkOf(context), 'خصم وحدة من تشكيلة «${v.label.isEmpty ? 'قياسي' : v.label}»', () => _variantChange(v, -1)),
                          SizedBox(
                            width: 40,
                            child: Text(
                              '${v.stockSteps}',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900, color: v.stockSteps > 0 ? k123Emerald : A2Z.destructiveOf(context)),
                            ),
                          ),
                          _stepBtn(Icons.add_rounded, k123Emerald.withValues(alpha: 0.15), k123Emerald, 'إضافة وحدة لتشكيلة «${v.label.isEmpty ? 'قياسي' : v.label}»', () => _variantChange(v, 1)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// hex اللون بالاسم — من قائمة ألوان الملف المرجعي
  String _hexOfColorName(String name) {
    for (final (n, h) in k123Colors) {
      if (n == name) return h;
    }
    return '#64748B';
  }

  /// v16.18.4 (QA): هدف لمس 44×44 (كان 32×32) + تسمية tooltip — الشكل المرئي مضغوط 38×38 داخل الهدف
  Widget _stepBtn(IconData icon, Color bg, Color fg, String tooltip, VoidCallback onTap) => Tooltip(
        message: tooltip,
        child: SizedBox(
          width: 44,
          height: 44,
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onTap,
            child: Center(
              child: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
                child: Icon(icon, size: 18, color: fg),
              ),
            ),
          ),
        ),
      );
}
