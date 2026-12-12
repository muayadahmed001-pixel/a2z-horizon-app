// ============================================================
// A2Z HORIZON — الشاشة (٣) التسعير والبيع — نظام ١-٢-٣ (v16.17.1)
// شاشة Scaffold مستقلة تماماً تُفتح مباشرة من بطاقة (٣) في الرئيسية:
//  • تعرض جميع المنتجات مع كميتها الحالية وفلاتر (الكل / غير مسعّر / مسعّر).
//  • اختيار وحدة البيع من وحدات الرمز (كيلو، نص كيلو، ربع كيلو، نفر،
//    حبة، قلاص، لتر…) وإدخال مستويات الأسعار: سعر التجزئة (إجباري)،
//    سعر الجملة (اختياري)، جملة الجملة (اختياري)، سعر خاص / كميات
//    خاصة (اختياري — بقاعدة القفل الحالية: سعران مفعّلان على الأقل).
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
              child: const Text('٣', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w900)),
            ),
            const SizedBox(width: 8),
            const Text('التسعير والبيع', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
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
    final unpriced = _products.where((p) => p.price <= 0).length;
    final priced = _products.where((p) => p.price > 0).length;
    final list = _filtered;
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
      children: [
        Banner123(
          title: 'سعّر كل منتج بوحدة البيع — والحفظ يُفعّل البيع ويظهر المنتج للزبائن',
          sub: 'سعر التجزئة إجباري، والجملة وجملة الجملة اختيارية بمستوياتها الحالية، وطلب السعر الخاص بقاعدة القفل (سعران مفعّلان على الأقل).',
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
            // زر كاميرا لمسح الباركود — كما في شاشة الكميات (٢)
            InkWell(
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
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    color: _filter == id ? k123Amber : A2Z.surfaceOf(context),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _filter == id ? k123Amber : A2Z.lineOf(context)),
                  ),
                  child: Text(label, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: _filter == id ? Colors.white : A2Z.inkSoftOf(context))),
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
              key: ValueKey('price123-${p.id}-${p.price}-${p.wholesalePrice}-${p.bulkPrice}-${p.isSpecialPrice}-${p.active}-${p.unit}'),
              product: p,
              onSave: ({required unit, required retailText, required wholesaleText, required bulkText, required special, costText}) =>
                  _savePricing(p, unit: unit, retailText: retailText, wholesaleText: wholesaleText, bulkText: bulkText, special: special, costText: costText),
            ),
      ],
    );
  }
}

// ============================================================
// بطاقة التسعير — وحدة البيع من وحدات الرمز + الأسعار + تفعيل البيع
// ============================================================
class _PricingCard extends StatefulWidget {
  final Product product;
  final Future<void> Function({
    required String unit,
    required String retailText,
    required String wholesaleText,
    required String bulkText,
    required bool special,
    String? costText,
  }) onSave;

  const _PricingCard({super.key, required this.product, required this.onSave});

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
    // غير المسعّر يُفتح تلقائياً للتسعير الفوري — كما في الملف المرجعي
    _expanded = p.price <= 0;
  }

  @override
  void dispose() {
    _retailCtrl.dispose();
    _wholesaleCtrl.dispose();
    _bulkCtrl.dispose();
    _costCtrl.dispose();
    super.dispose();
  }

  Product get p => widget.product;

  Future<void> _save() async {
    if (_busy) return;
    setState(() => _busy = true);
    await widget.onSave(unit: _unit, retailText: _retailCtrl.text, wholesaleText: _wholesaleCtrl.text, bulkText: _bulkCtrl.text, special: _special, costText: _costCtrl.text);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (p.price > 0) _expanded = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final sym = symbol123ForProduct(p.emoji);
    final units = units123ForProduct(p.emoji, p.unit);
    final priced = p.price > 0;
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
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => setState(() => _expanded = !_expanded),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: priced ? k123Emerald.withValues(alpha: 0.10) : k123Amber.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        priced ? '${Money.fmt(p.price)} ر.ي ✅' : 'اضغط للتسعير',
                        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900, color: priced ? k123Emerald : k123Amber),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          // ---------- التفاصيل: وحدة البيع + الأسعار الأربعة ----------
          if (_expanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Divider(height: 18),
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
                  // v16.18.3: سعر التكلفة — تعديل من هنا، يُحفظ مع التسعير، للتاجر فقط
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
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _retailCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                          decoration: const InputDecoration(labelText: 'سعر التجزئة *', hintText: 'مثال: 2500', border: OutlineInputBorder(), isDense: true),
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
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: k123Blue, minimumSize: const Size(0, 44)),
                      onPressed: _busy ? null : _save,
                      icon: _busy ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.verified_rounded, size: 18),
                      label: const Text('حفظ التسعير وتفعيل البيع', style: TextStyle(fontSize: 13)),
                    ),
                  ),
                  Text('المنتج المسعّر يظهر مباشرة في تبويب «القائمة» ويصبح متاحاً للزبائن', style: TextStyle(fontSize: 9.5, height: 1.5, color: A2Z.ink3Of(context))),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
