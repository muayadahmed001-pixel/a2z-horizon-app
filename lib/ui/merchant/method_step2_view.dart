// ============================================================
// A2Z HORIZON — الشاشة (٢) الكميات والمخزون — مطابقة لملف HTML المرجعي
// (بحث + قائمة تصنيفات منسدلة بعدادات + متدرج كمية لكل منتج أو لكل تشكيلة)
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/sale_methods.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';
import 'method_flow_shared.dart';
import 'step123_shared.dart';

class MethodStep2View extends StatefulWidget {
  final int? initialStoreId;
  const MethodStep2View({super.key, this.initialStoreId});

  @override
  State<MethodStep2View> createState() => _MethodStep2ViewState();
}

class _MethodStep2ViewState extends State<MethodStep2View> {
  int? _storeId;
  bool _loading = true;
  Object? _error; // دورة 22: فشل التحميل يظهر بطاقة إعادة محاولة بدل سبينر أبد
  List<Product> _products = [];
  final Map<int, List<ProductVariant>> _variants = {};
  final _searchCtrl = TextEditingController();
  String _search = '';
  String _filter = 'الكل';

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
        _loading = false;
        _error = null;
      });
    } catch (e) {
      // دورة 22 (معيار إغلاق الدورة): خطأ الشبكة/قاعدة البيانات يظهر بإعادة محاولة
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e;
      });
    }
  }

  num _totalOf(Product p) {
    final vs = _variants[p.id] ?? const <ProductVariant>[];
    if (vs.isNotEmpty) {
      return p.stepsToUnits(vs.fold<int>(0, (s, v) => s + v.stockSteps));
    }
    return p.stepsToUnits(p.stock);
  }

  String _qtyText(num v) =>
      v == v.roundToDouble() ? v.round().toString() : v.toString();

  Future<void> _setProductQty(Product p, num qty) async {
    final app = context.read<AppState>();
    final r = await app.repo.setSymbolProductQty(
      ownerId: app.me!.id,
      productId: p.id,
      qtyUnits: qty,
    );
    if (!mounted) return;
    if (!r.ok) {
      toast(context, r.message, error: true);
    } else {
      // v16.47.4 (ملاحظة وكلاء الموجة الأولى): نجاح الحفظ يبث التحديث حتى
      // تعيش عدادات البوابة (١-٢-٣) فور العودة — لا تظل قديمة حتى حدث آخر.
      app.bump();
    }
    await _load();
  }

  Future<void> _setVariantQty(Product p, ProductVariant v, num qty) async {
    final app = context.read<AppState>();
    final r = await app.repo.setSymbolVariantQty(
      ownerId: app.me!.id,
      productId: p.id,
      variantId: v.id,
      qtyUnits: qty,
    );
    if (!mounted) return;
    if (!r.ok) {
      toast(context, r.message, error: true);
    } else {
      app.bump();
    }
    await _load();
  }

  /// v16.40: حذف المنتج من شاشة الكميات — تحكم كامل من كل شاشة.
  Future<void> _deleteProduct(Product p) async {
    final ok = await A2ZDialogs.confirm(
      context,
      title: 'حذف «${p.name}»؟',
      message:
          'سيُحذف المنتج نهائياً مع تشكيلاته ومخزونه. سجلات الطلبات السابقة تحتفظ باسمه وسعره لحظة البيع.',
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
    if (r.ok) app.bump();
    await _load();
  }

  /// v16.40: مسح الباركود بالكاميرا ثم البحث به مباشرة — نفس محرك الماسح
  /// المستخدم في شاشات الإدخال (RawBarcodeScannerDialog من step123_shared)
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
          ? 'الباركود يطابق $found منتج — عدّل كميته مباشرة'
          : 'لا يوجد منتج بهذا الباركود ($c)',
      warning: found == 0,
    );
  }

  @override
  Widget build(BuildContext context) {
    final categories = <String>{
      for (final p in _products)
        if (p.category.trim().isNotEmpty) p.category.trim(),
    }.toList();
    final q = normalizeArabic(_search);
    // دورة 22: نتاج البحث (قبل تصنيف القائمة) — عدادات المنسدلة كلها من نفس المصدر
    final searchHits = _products.where((p) {
      if (q.isEmpty) return true;
      final hay = normalizeArabic('${p.name} ${p.category} ${p.barcode}');
      return hay.contains(q);
    }).toList();
    int countFor(String c) =>
        c == 'الكل' ? searchHits.length : searchHits.where((p) => p.category == c).length;
    final list = _products.where((p) {
      if (_filter != 'الكل' && p.category != _filter) return false;
      if (q.isEmpty) return true;
      final hay = normalizeArabic('${p.name} ${p.category} ${p.barcode}');
      return hay.contains(q);
    }).toList();
    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 22,
              height: 22,
              decoration: const BoxDecoration(
                color: k123Emerald,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: const Text(
                '٢',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 8),
            const Text(
              'الكميات والمخزون',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
          ],
        ),
        // v16.40 (بلاغ العميل): حُذف شريح «٣. التسعير» من الزاوية اليسرى — التنقل
        // بين الخطوات من بوابة التاجر فقط، وزر الباركود بجانب البحث أدناه هو
        // الإجراء المطلوب في هذه الشاشة.
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          // دورة 22: فشل تحميل الكميات/المخزون — بطاقة إعادة المحاولة المعتمدة
          ? ErrorRetryCard(
              label: 'تعذر تحميل الكميات والمخزون',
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
                  // ---------- البحث + الباركود بنفس الصف (v16.40 بلاغ العميل) ----------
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
                            hint: 'ابحث عن صنف لتعديل كميته...',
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
                      // زر مسح الباركود بالكاميرا — بجانب حقل البحث بنفس الصف
                      // (كاميرا ← بحث فوري) — هدف لمس 48×48 بلون الهوية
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
                  const SizedBox(height: 10),
                  // ---------- تصنيفات القائمة (دورة 22 — مواصفة التوحيد #2) ----------
                  // كانت شرائح أفقياً قابلة للتمرير والقص على الشاشة الضيقة — صارت قائمة
                  // منسدلة واحدة بعدادات حية بنفس نمط فلاتر الطلبات (دورة 21) والفواتير (دورة 20).
                  DropdownButtonFormField<String>(
                    key: ValueKey('step2-cat-filter-$_filter'),
                    initialValue: _filter,
                    isExpanded: true,
                    borderRadius: BorderRadius.circular(14),
                    decoration: InputDecoration(
                      labelText: 'تصفية حسب التصنيف',
                      prefixIcon: const Icon(Icons.category_outlined),
                      filled: true,
                      fillColor: A2Z.softBgOf(context),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    items: [
                      for (final c in ['الكل', ...categories])
                        DropdownMenuItem(
                          value: c,
                          child: Row(
                            children: [
                              const Icon(Icons.label_rounded, size: 17),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(c, maxLines: 1, overflow: TextOverflow.ellipsis),
                              ),
                              Text(
                                '(${countFor(c)})',
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 11.5),
                              ),
                            ],
                          ),
                        ),
                    ],
                    onChanged: (v) => setState(() => _filter = v ?? 'الكل'),
                  ),
                  const SizedBox(height: 12),
                  if (list.isEmpty)
                    FlowCard(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 26),
                        child: Column(
                          children: [
                            Icon(
                              Icons.inventory_rounded,
                              size: 38,
                              color: A2Z.ink3Of(context),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              _products.isEmpty
                                  ? 'لا توجد منتجات بعد — أضف منتجك من (١) إدخال المنتج'
                                  : 'لا توجد أصناف مطابقة للبحث أو التصنيف',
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
                    for (final p in list) _productCard(p),
                ],
              ),
            ),
    );
  }

  Widget _productCard(Product p) {
    final info = ProductMethodInfo.fromProduct(p);
    final vs = _variants[p.id] ?? const <ProductVariant>[];
    final total = _totalOf(p);
    final hasVariants = vs.isNotEmpty;
    final unitLabel =
        info.method.calcType == 'meter' && info.dimensionMode == 'area'
        ? 'م²'
        : info.method.calcType == 'meter' && info.dimensionMode == 'volume'
        ? 'م³'
        : (p.unit.isEmpty ? info.method.defaultUnit : p.unit);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: FlowCard(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                MethodThumb(product: p, size: 48),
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
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              '${p.category.isEmpty ? info.method.shortName : p.category} • المتوفر: ',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                color: A2Z.ink3Of(context),
                              ),
                            ),
                          ),
                          Text(
                            '${_qtyText(total)} $unitLabel',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: total <= 0
                                  ? A2Z.destructiveOf(context)
                                  : k123Emerald,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                // v16.40 (بلاغ العميل «تحكم كامل — حذف من كل شاشة»): حذف
                // المنتج من شاشة الكميات مباشرة — بنفس مسار التأكيد في شاشة
                // الإدخال (حذف نهائي مع تشكيلاته، والسجلات القديمة تبقى).
                IconButton(
                  tooltip: 'حذف «${p.name}»',
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    size: 19,
                    color: A2Z.destructiveOf(context),
                  ),
                  onPressed: () => _deleteProduct(p),
                ),
                if (!hasVariants)
                  _qtyStepper(
                    value: total,
                    onChanged: (v) => _setProductQty(p, v),
                  ),
              ],
            ),
            if (hasVariants) ...[
              const SizedBox(height: 10),
              for (final v in vs)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: A2Z.softBgOf(context),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            v.label.isEmpty
                                ? v.options.values.join(' • ')
                                : v.options.values.join(' • '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: A2Z.inkOf(context),
                            ),
                          ),
                        ),
                        _qtyStepper(
                          value: p.stepsToUnits(v.stockSteps),
                          width: 58,
                          onChanged: (nq) => _setVariantQty(p, v, nq),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _qtyStepper({
    required num value,
    required ValueChanged<num> onChanged,
    double width = 64,
  }) {
    return _QtyStepperBox(value: value, width: width, onChanged: onChanged);
  }
}

/// متدرج كمية (− / إدخال رقمي / +) — يحفظ فوراً عند كل تغيير
class _QtyStepperBox extends StatefulWidget {
  final num value;
  final double width;
  final ValueChanged<num> onChanged;
  const _QtyStepperBox({
    required this.value,
    required this.width,
    required this.onChanged,
  });

  @override
  State<_QtyStepperBox> createState() => _QtyStepperBoxState();
}

class _QtyStepperBoxState extends State<_QtyStepperBox> {
  late final TextEditingController _ctrl;
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: _fmt(widget.value));
    _focus.addListener(() {
      if (!_focus.hasFocus) _submit();
    });
  }

  @override
  void didUpdateWidget(covariant _QtyStepperBox oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_focus.hasFocus && oldWidget.value != widget.value) {
      _ctrl.text = _fmt(widget.value);
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    _ctrl.dispose();
    super.dispose();
  }

  String _fmt(num v) =>
      v == v.roundToDouble() ? v.round().toString() : v.toString();

  num _parse() {
    final t = _ctrl.text.trim();
    final d = double.tryParse(t);
    if (d == null || d < 0) return 0;
    return d == d.roundToDouble() ? d.round() : d;
  }

  void _submit() {
    final v = _parse();
    if (v != widget.value) widget.onChanged(v);
  }

  void _bump(int dir) {
    final cur = _parse();
    final next = cur + dir;
    if (next < 0) return;
    _ctrl.text = _fmt(next);
    widget.onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: A2Z.lineOf(context)),
      ),
      padding: const EdgeInsets.all(3),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => _bump(-1),
            child: Container(
              width: 28,
              height: 28,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: A2Z.softBgOf(context),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '−',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: A2Z.inkOf(context),
                ),
              ),
            ),
          ),
          SizedBox(
            width: widget.width,
            child: TextField(
              controller: _ctrl,
              focusNode: _focus,
              textAlign: TextAlign.center,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
              ],
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: A2Z.inkOf(context),
              ),
              decoration: const InputDecoration(
                isDense: true,
                border: InputBorder.none,
                contentPadding: EdgeInsets.symmetric(
                  vertical: 7,
                  horizontal: 2,
                ),
              ),
              onSubmitted: (_) => _submit(),
            ),
          ),
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => _bump(1),
            child: Container(
              width: 28,
              height: 28,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: A2Z.okSoftOf(context),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '+',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: A2Z.okOf(context),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
