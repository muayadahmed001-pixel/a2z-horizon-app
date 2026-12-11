// ============================================================
// A2Z HORIZON — الشاشة (٢) الكميات — نظام ١-٢-٣ (v16.17.1)
// شاشة Scaffold مستقلة تماماً تُفتح مباشرة من بطاقة (٢) في الرئيسية:
//  • تعرض جميع المنتجات المضافة (الصورة + الاسم + الرمز + وحدة القياس
//    + المقاسات إن وجدت لرموز الموضة).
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
  String _search = '';
  String _filter = 'all'; // all | zero | instock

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
    final list = await app.repo.products(sid, onlyActive: false);
    if (!mounted) return;
    setState(() {
      _products = list;
      _loading = false;
    });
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

  Future<void> _setQty(Product p, num qtyUnits, {bool silent = true}) async {
    final app = context.read<AppState>();
    final r = await app.repo.setSymbolProductQty(ownerId: app.me!.id, productId: p.id, qtyUnits: qtyUnits);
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
            // زر كاميرا لمسح الباركود — كما في الملف المرجعي
            InkWell(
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
                child: Container(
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
              key: ValueKey('qty-${p.id}-${p.stock}-${p.stockType}'),
              product: p,
              onSetQty: (q, {silent = true}) => _setQty(p, q, silent: silent),
            ),
      ],
    );
  }
}

// ============================================================
// صف الكمية — الصورة + الاسم + الرمز + الوحدة + متدرج (− / رقم / +)
// ============================================================
class _QtyRow extends StatefulWidget {
  final Product product;
  final Future<void> Function(num qty, {bool silent}) onSetQty;

  const _QtyRow({super.key, required this.product, required this.onSetQty});

  @override
  State<_QtyRow> createState() => _QtyRowState();
}

class _QtyRowState extends State<_QtyRow> {
  late final TextEditingController _ctrl;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final p = widget.product;
    final u = p.stepsToUnits(p.stock);
    _ctrl = TextEditingController(text: u == u.roundToDouble() ? u.round().toString() : u.toString());
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Product get p => widget.product;

  Future<void> _change(num delta) async {
    if (_busy) return;
    setState(() => _busy = true);
    final cur = p.stepsToUnits(p.stock);
    final next = (cur + delta) < 0 ? 0 : cur + delta;
    await widget.onSetQty(next, silent: true);
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _typed(String v) async {
    if (_busy) return;
    final t = v.trim().replaceAll(',', '.');
    if (t.isEmpty) return;
    final q = double.tryParse(t);
    if (q == null || q < 0) {
      toast(context, 'أدخل رقماً صحيحاً — 0 تعني بدون كمية', error: true);
      _ctrl.text = p.stepsToUnits(p.stock).toString();
      return;
    }
    setState(() => _busy = true);
    await widget.onSetQty(q, silent: false);
    if (mounted) setState(() => _busy = false);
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
      child: Row(
        children: [
          ProductThumb123(product: p),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900)),
                const SizedBox(height: 4),
                Text('${sym.emoji} ${p.category.isNotEmpty ? p.category : sym.name} • الوحدة: ${p.unit}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context))),
                if (sizes != null && sizes.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text('المقاسات: $sizes', style: TextStyle(fontSize: 10, color: k123Blue, fontWeight: FontWeight.w700)),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (p.tracksQuantity)
            Row(
              children: [
                _stepBtn(Icons.remove_rounded, A2Z.softBgOf(context), A2Z.inkOf(context), () => _change(-1)),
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
                      contentPadding: const EdgeInsets.symmetric(vertical: 8),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onSubmitted: _typed,
                    onEditingComplete: () => _typed(_ctrl.text),
                  ),
                ),
                const SizedBox(width: 6),
                _stepBtn(Icons.add_rounded, k123Emerald.withValues(alpha: 0.15), k123Emerald, () => _change(1)),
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
    );
  }

  Widget _stepBtn(IconData icon, Color bg, Color fg, VoidCallback onTap) => InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
          child: Icon(icon, size: 16, color: fg),
        ),
      );
}
