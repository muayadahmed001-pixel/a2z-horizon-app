// ============================================================
// A2Z HORIZON — خدمة «التسعير» (v16.10)
// مركز إدارة الأسعار: شرائح التسعير الثلاث (تجزئة/جملة/جملة الجملة)
// لكل منتج في مكان واحد — تعديل فرعي سريع + تعديل نسبي جماعي
// (نسبة % على الأسعار المعروضة بعد التصفية) مع تأكيد واعٍ بالعدد.
// تُقرأ وتُكتب عبر نفس مستودع المنتجات الحالي — لا نظام تسعير موازٍ.
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';

class MerchantPricingView extends StatefulWidget {
  final int? initialStoreId;
  const MerchantPricingView({super.key, this.initialStoreId});

  @override
  State<MerchantPricingView> createState() => _MerchantPricingViewState();
}

class _MerchantPricingViewState extends State<MerchantPricingView> {
  int? _storeId;
  int? _sectionFilter; // null = الكل
  String _search = '';
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  bool _matches(Product p) {
    if (_search.trim().isNotEmpty) {
      final q = _search.trim().toLowerCase();
      final hay = '${p.name} ${p.desc} ${p.category} ${p.barcode}'.toLowerCase();
      if (!hay.contains(q)) return false;
    }
    return true;
  }

  // ---------- تعديل شرائح سعر منتج واحد ----------
  void _showEditPriceSheet(BuildContext context, Product p) {
    final app = context.read<AppState>();
    final priceCtrl = TextEditingController(text: p.price > 0 ? (p.price ~/ 100).toString() : '');
    final wholesaleCtrl = TextEditingController(text: p.wholesalePrice > 0 ? (p.wholesalePrice ~/ 100).toString() : '');
    final wholesaleMinCtrl = TextEditingController(text: p.wholesaleMinQty.toString());
    final bulkCtrl = TextEditingController(text: p.bulkPrice > 0 ? (p.bulkPrice ~/ 100).toString() : '');
    final bulkMinCtrl = TextEditingController(text: p.bulkMinQty.toString());
    bool specialOn = p.hasSpecialPrice;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          // ---------- قاعدة قفل «طلب سعر خاص»: سعران مفعّلان على الأقل ----------
          final tierCount = (p.price > 0 ? 1 : 0) + (Money.parse(wholesaleCtrl.text) > 0 ? 1 : 0) + (Money.parse(bulkCtrl.text) > 0 ? 1 : 0);
          final specialUnlocked = tierCount >= 2;
          return Padding(
        padding: EdgeInsets.fromLTRB(20, 16, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 48, height: 5, margin: const EdgeInsets.only(bottom: 14), decoration: BoxDecoration(color: A2Z.lineOf(ctx), borderRadius: BorderRadius.circular(10))),
            Row(
              children: [
                Text(p.emoji, style: const TextStyle(fontSize: 20)),
                const SizedBox(width: 8),
                Expanded(child: Text('تسعير: ${p.displayName}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: A2Z.inkOf(ctx)))),
              ],
            ),
            const SizedBox(height: 4),
            Text('${p.pricingTypeLabel} • شرائح التسعير تتغير حسب كمية طلب الزبون — اتركها فارغة لتعطيل الشريحة', style: TextStyle(fontSize: 11, color: A2Z.ink3Of(ctx))),
            const SizedBox(height: 14),
            _PriceField(ctrl: priceCtrl, label: p.pricingType == 'WEIGHT' ? 'سعر الوحدة (الكيلو) *' : 'سعر التجزئة (للوحدة) *', hint: 'مثال: 2500', requiredField: true),
            const Divider(height: 22),
            _PriceField(ctrl: wholesaleCtrl, label: 'سعر الجملة', hint: 'اختياري'),
            const SizedBox(height: 8),
            _PriceField(ctrl: wholesaleMinCtrl, label: 'أدنى كمية للجملة', hint: 'مثال: 6'),
            const Divider(height: 22),
            _PriceField(ctrl: bulkCtrl, label: 'سعر جملة الجملة', hint: 'اختياري'),
            const SizedBox(height: 8),
            _PriceField(ctrl: bulkMinCtrl, label: 'أدنى كمية لجملة الجملة', hint: 'مثال: 24'),
            const SizedBox(height: 14),
            // ---------- طلب سعر خاص — مقفل حتى سعرين مفعّلين ----------
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: specialUnlocked ? A2Z.okOf(ctx).withValues(alpha: 0.06) : A2Z.warnOf(ctx).withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: specialUnlocked ? A2Z.okOf(ctx).withValues(alpha: 0.4) : A2Z.warnOf(ctx).withValues(alpha: 0.4)),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Icon(specialUnlocked ? Icons.lock_open_rounded : Icons.lock_rounded, size: 17, color: specialUnlocked ? A2Z.okOf(ctx) : A2Z.warnOf(ctx)),
                      const SizedBox(width: 8),
                      Expanded(child: Text('طلب سعر خاص حسب الطلب', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: A2Z.inkOf(ctx)))),
                      Switch(
                        value: specialOn && specialUnlocked,
                        onChanged: specialUnlocked ? (v) => setSheet(() => specialOn = v) : null,
                      ),
                    ],
                  ),
                  Text(
                    specialUnlocked
                        ? 'مفتوح — فعّلت سعرين على الأقل، الزبون يرسل طلب السعر وترد عليه بسعرك'
                        : 'فعّل سعراً ثانياً (جملة أو جملة الجملة) لتتمكن من تفعيل السعر الخاص',
                    style: TextStyle(fontSize: 10, color: specialUnlocked ? A2Z.okOf(ctx) : A2Z.warnOf(ctx)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              icon: const Icon(Icons.save_rounded, size: 18),
              label: const Text('حفظ التسعير'),
              onPressed: () async {
                final price = Money.parse(priceCtrl.text);
                final wholesale = Money.parse(wholesaleCtrl.text);
                final bulk = Money.parse(bulkCtrl.text);
                if (price <= 0) {
                  toast(ctx, 'سعر التجزئة مطلوب ويجب أن يكون أكبر من صفر', error: true);
                  return;
                }
                if (wholesale > 0 && wholesale >= price) {
                  toast(ctx, 'تنبيه: سعر الجملة أعلى من سعر التجزئة — تأكد أن هذا مقصود', warning: true);
                }
                final r = await app.repo.upsertProduct(
                  ownerId: app.me!.id,
                  storeId: p.storeId,
                  productId: p.id,
                  name: p.name,
                  price: price,
                  wholesalePrice: wholesale,
                  wholesaleMinQty: int.tryParse(wholesaleMinCtrl.text.trim()) ?? p.wholesaleMinQty,
                  bulkPrice: bulk,
                  bulkMinQty: int.tryParse(bulkMinCtrl.text.trim()) ?? p.bulkMinQty,
                  stock: p.stock,
                  emoji: p.emoji,
                  desc: p.desc,
                  category: p.category,
                  sectionId: p.sectionId,
                  unit: p.unit,
                  unitPackQty: p.unitPackQty,
                  barcode: p.barcode,
                  minStockAlert: p.minStockAlert,
                  supplierId: p.supplierId,
                  supplierName: p.supplierName,
                  costPrice: p.costPrice,
                  reorderLevel: p.reorderLevel,
                  isSpecialPrice: specialOn ? 1 : 0,
                );
                if (!ctx.mounted) return;
                Navigator.pop(ctx);
                toast(ctx, r.message, error: !r.ok);
                app.bump();
              },
            ),
          ],
        ),
          );
        },
      ),
    );
  }

  // ---------- تعديل نسبي جماعي على الأسعار المعروضة بعد التصفية ----------
  Future<void> _showBatchAdjustDialog(BuildContext context, List<Product> visible) async {
    if (visible.isEmpty) {
      toast(context, 'لا توجد منتجات مطابقة للتصفية', error: true);
      return;
    }
    final pctCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(Icons.percent_rounded, color: A2Z.primaryOf(ctx), size: 22),
            const SizedBox(width: 8),
            const Expanded(child: Text('تعديل نسبي جماعي', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16))),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('سيُطبَّق على سعر التجزئة لـ ${visible.length} ${visible.length == 1 ? 'منتج' : 'منتجات'} المعروضة حالياً بعد التصفية.', style: TextStyle(fontSize: 12, height: 1.6, color: A2Z.inkSoftOf(ctx))),
            const SizedBox(height: 12),
            TextField(
              controller: pctCtrl,
              keyboardType: const TextInputType.numberWithOptions(signed: true),
              decoration: const InputDecoration(labelText: 'نسبة التغيير %', border: OutlineInputBorder(), hintText: 'مثال: 10 زيادة أو -5 تخفيض'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('تراجع')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('متابعة')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final pct = double.tryParse(pctCtrl.text.trim());
    if (pct == null || pct == 0 || pct.abs() > 90) {
      toast(context, 'نسبة غير صالحة — أدخل قيمة بين -90 و 90 غير الصفر', error: true);
      return;
    }
    final confirm = await A2ZDialogs.confirm(
      context,
      title: 'تأكيد التعديل الجماعي',
      message: 'سيُغيَّر سعر التجزئة لـ ${visible.length} ${visible.length == 1 ? 'منتج' : 'منتجات'} بنسبة ${pct > 0 ? '+' : ''}$pct% نهائياً. لا يمكن التراجع بضغطة واحدة.',
      confirmLabel: 'تطبيق على ${visible.length} منتج',
      danger: pct < 0,
      icon: Icons.percent_rounded,
    );
    if (!confirm || !context.mounted) return;
    final app = context.read<AppState>();
    int done = 0, failed = 0;
    for (final p in visible) {
      final newPrice = (p.price * (1 + pct / 100)).round();
      if (newPrice <= 0) {
        failed++;
        continue;
      }
      final r = await app.repo.upsertProduct(
        ownerId: app.me!.id,
        storeId: p.storeId,
        productId: p.id,
        name: p.name,
        price: newPrice,
        wholesalePrice: p.wholesalePrice,
        wholesaleMinQty: p.wholesaleMinQty,
        bulkPrice: p.bulkPrice,
        bulkMinQty: p.bulkMinQty,
        stock: p.stock,
        emoji: p.emoji,
        desc: p.desc,
        category: p.category,
        sectionId: p.sectionId,
        unit: p.unit,
        unitPackQty: p.unitPackQty,
        barcode: p.barcode,
        minStockAlert: p.minStockAlert,
        supplierId: p.supplierId,
        supplierName: p.supplierName,
        costPrice: p.costPrice,
        reorderLevel: p.reorderLevel,
      );
      r.ok ? done++ : failed++;
    }
    if (!context.mounted) return;
    toast(context, failed == 0 ? 'حُدِّث سعر $done ${done == 1 ? 'منتج' : 'منتجات'} بنجاح ✓' : 'حُدِّث $done وفشل $failed — أعد المحاولة للفاشلة', error: failed > 0);
    context.read<AppState>().bump();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final effectiveStoreId = _storeId ?? widget.initialStoreId;
    return Scaffold(
      appBar: A2ZAppBar(title: 'التسعير', subtitle: 'شرائح التجزئة والجملة وجملة الجملة في مكان واحد'),
      body: FutureBuilder<List<dynamic>>(
        future: Future.wait([
          app.repo.myStores(app.me!.id),
          if (effectiveStoreId != null) app.repo.products(effectiveStoreId, onlyActive: false) else Future.value(<Product>[]),
          if (effectiveStoreId != null) app.repo.sectionsOfStore(effectiveStoreId) else Future.value(<StoreSection>[]),
        ]),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
            return const LoadingView(label: 'جارٍ تحميل قائمة التسعير…');
          }
          if (snap.hasError) {
            return ErrorRetryCard(label: 'تعذر تحميل الأسعار', onRetry: () => context.read<AppState>().bump());
          }
          final stores = snap.data![0] as List<Store>;
          if (stores.isEmpty) {
            return const EmptyState(icon: '🏪', title: 'لا يوجد متجر بعد', sub: 'سجّل منشأتك التجارية أولاً');
          }
          final allProducts = snap.data![1] as List<Product>;
          final sections = snap.data![2] as List<StoreSection>;
          final products = allProducts.where(_matches).where((p) => _sectionFilter == null || p.sectionId == _sectionFilter).toList();

          return Column(
            children: [
              // ---------- محدد المتجر ----------
              if (stores.length > 1)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: DropdownButtonFormField<int>(
                    key: ValueKey('pricing-store-$effectiveStoreId'),
                    initialValue: effectiveStoreId,
                    decoration: const InputDecoration(labelText: 'المتجر / الفرع', border: OutlineInputBorder(), isDense: true, prefixIcon: Icon(Icons.storefront_rounded)),
                    items: [for (final s in stores) DropdownMenuItem(value: s.id, child: Text('${s.emoji} ${s.name}', style: const TextStyle(fontSize: 13)))],
                    onChanged: (v) => setState(() {
                      _storeId = v!;
                      _sectionFilter = null;
                    }),
                  ),
                ),
              // ---------- البحث + التعديل الجماعي ----------
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _searchCtrl,
                        onChanged: (v) => setState(() => _search = v),
                        decoration: const InputDecoration(labelText: 'بحث بالاسم أو الباركود', border: OutlineInputBorder(), isDense: true, prefixIcon: Icon(Icons.search_rounded)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Tooltip(
                      message: 'تعديل نسبي جماعي على المعروض',
                      child: OutlinedButton.icon(
                        icon: Icon(Icons.percent_rounded, size: 18, color: A2Z.primaryOf(context)),
                        label: const Text('جماعي'),
                        onPressed: () => _showBatchAdjustDialog(context, products),
                      ),
                    ),
                  ],
                ),
              ),
              // ---------- شرائح تصفية بالأقسام ----------
              if (sections.isNotEmpty)
                SizedBox(
                  height: 46,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: ChoiceChip(
                          label: const Text('كل الأقسام', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                          selected: _sectionFilter == null,
                          onSelected: (_) => setState(() => _sectionFilter = null),
                        ),
                      ),
                      for (final s in sections)
                        Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: ChoiceChip(
                            avatar: Text(s.emoji, style: const TextStyle(fontSize: 12)),
                            label: Text(s.name, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                            selected: _sectionFilter == s.id,
                            onSelected: (_) => setState(() => _sectionFilter = s.id),
                          ),
                        ),
                    ],
                  ),
                ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Text('${products.length} ${products.length == 1 ? 'منتج' : 'منتجات'}', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: A2Z.ink3Of(context))),
                ),
              ),
              // ---------- قائمة التسعير ----------
              Expanded(
                child: products.isEmpty
                    ? EmptyState(icon: '🏷️', title: 'لا توجد منتجات مطابقة', sub: 'أضف منتجات من خدمة «المنتجات» ثم عدّل أسعارها من هنا')
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                        itemCount: products.length,
                        itemBuilder: (ctx, i) {
                          final p = products[i];
                          final margin = p.costPrice > 0 && p.price > 0 ? p.price - p.costPrice : null;
                          final marginPct = margin != null && p.price > 0 ? (margin * 100 / p.price).round() : null;
                          final sec = p.sectionId != null ? sections.where((s) => s.id == p.sectionId).firstOrNull : null;
                          return Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            decoration: BoxDecoration(
                              color: A2Z.surfaceOf(ctx),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: A2Z.lineOf(ctx)),
                              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 8, offset: const Offset(0, 2))],
                            ),
                            child: ListTile(
                              onTap: () => _showEditPriceSheet(ctx, p),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              leading: Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(color: A2Z.primaryOf(ctx).withValues(alpha: 0.08), borderRadius: BorderRadius.circular(12)),
                                alignment: Alignment.center,
                                child: Text(p.emoji, style: const TextStyle(fontSize: 20)),
                              ),
                              title: Text(p.displayName, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5, color: A2Z.inkOf(ctx))),
                              subtitle: Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(p.pricingTypeLabel, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: A2Z.primaryOf(ctx))),
                                    _TierPill(label: 'تجزئة', value: p.price, highlight: true),
                                    if (p.wholesalePrice > 0) _TierPill(label: 'جملة ≥${p.minWholesaleUnitsText}', value: p.wholesalePrice),
                                    if (p.bulkPrice > 0) _TierPill(label: 'جملة الجملة ≥${p.minBulkUnitsText}', value: p.bulkPrice),
                                    if (p.hasSpecialPrice) _TierPill(label: 'سعر خاص', value: p.price),
                                    if (sec != null) Text('${sec.emoji} ${sec.name}', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: A2Z.primaryOf(ctx))),
                                    if (marginPct != null)
                                      Text('هامش $marginPct%', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: marginPct >= 20 ? A2Z.okOf(ctx) : A2Z.warnOf(ctx))),
                                  ],
                                ),
                              ),
                              trailing: Icon(Icons.chevron_left_rounded, color: A2Z.ink3Of(ctx)),
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// شريحة سعر مصغرة داخل بطاقة المنتج
class _TierPill extends StatelessWidget {
  final String label;
  final int value;
  final bool highlight;
  const _TierPill({required this.label, required this.value, this.highlight = false});

  @override
  Widget build(BuildContext context) {
    final color = highlight ? A2Z.primaryOf(context) : A2Z.inkSoftOf(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        '$label: ${Money.fmt(value)}',
        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: color),
      ),
    );
  }
}

/// حقل مبلغ رقمي موحد
class _PriceField extends StatelessWidget {
  final TextEditingController ctrl;
  final String label;
  final String hint;
  final bool requiredField;
  const _PriceField({required this.ctrl, required this.label, this.hint = '', this.requiredField = false});

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: ctrl,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        border: const OutlineInputBorder(),
        isDense: true,
      ),
    );
  }
}
