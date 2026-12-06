// ============================================================
// A2Z HORIZON — واجهة إدارة الكميات ومستويات المخزون
// شاشة مستقلة مخصصة لزر "الكميات" في لوحة إدارة التاجر
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';

class MerchantInventoryStockView extends StatefulWidget {
  final int? initialStoreId;
  const MerchantInventoryStockView({super.key, this.initialStoreId});

  @override
  State<MerchantInventoryStockView> createState() => _MerchantInventoryStockViewState();
}

class _MerchantInventoryStockViewState extends State<MerchantInventoryStockView> {
  String _filter = 'all'; // 'all', 'low', 'out', 'good'
  String _searchQ = '';
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  // ---------- إضافة كمية — واعية بنوع التوفر (v16.11) ----------
  // المطعم: «إضافة كمية محضّرة جديدة» تستبدل العداد وتعيد البيع فوراً.
  // البقالة: إضافة مخزون تُجمع على الحالي. الخدمات: بالوقت لا بالكمية.
  void _showAdjustStockDialog(BuildContext context, Product p) {
    final app = context.read<AppState>();
    if (p.isTimeBased || p.isOnDemand) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              const Icon(Icons.schedule_rounded, color: A2Z.royalBlue),
              const SizedBox(width: 8),
              Expanded(child: Text(p.isTimeBased ? 'خدمة — التوفر بالوقت' : 'متوفر عند الطلب', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900))),
            ],
          ),
          content: Text(
            p.isTimeBased
                ? 'الخدمات لا تعتمد على الكمية — عدّل أوقات التوفر من صفحة المنتج عبر زر «تعديل الكمية / الوقت».'
                : 'هذا المنتج بنموذج A2Z للوسيط: لا عداد كمية ولا وقت — يظهر للزبون «متوفر عند الطلب».',
            style: const TextStyle(fontSize: 12.5, height: 1.6),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('فهمت'))],
        ),
      );
      return;
    }
    final isPrepared = p.isPreparedStock;
    final qtyCtrl = TextEditingController(text: isPrepared ? '' : _unitsText(p));
    bool replace = isPrepared;
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              const Icon(Icons.edit_note_rounded, color: A2Z.royalBlue),
              const SizedBox(width: 8),
              Expanded(child: Text(isPrepared ? 'إضافة كمية محضّرة جديدة' : 'إضافة مخزون', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900))),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'الحالي: ${p.stepsLabel(p.stock)} • وحدة البيع: ${p.unit} • خطوة الزيادة: ${p.stepUnits}',
                style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context)),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: qtyCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                autofocus: true,
                decoration: InputDecoration(
                  labelText: isPrepared ? 'كمية اليوم المحضّرة (تستبدل السابقة)' : 'الكمية المضافة',
                  suffixText: p.unit,
                  hintText: isPrepared ? 'مثال: 20' : 'مثال: 10',
                  filled: true,
                  fillColor: const Color(0xFFF8FAFC),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
              if (!isPrepared) ...[
                const SizedBox(height: 8),
                SwitchListTile(
                  value: replace,
                  onChanged: (v) => setDialog(() => replace = v),
                  title: Text('استبدال بدل الإضافة على الحالي', style: TextStyle(fontSize: 11.5, color: A2Z.inkSoftOf(context))),
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                ),
              ],
              if (isPrepared)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    'عند الحفظ يعود المنتج للبيع فوراً — وعندما تصل الكمية لصفر يتوقف الطلب تلقائياً ويظهر للزبون: انتهت الكمية - غير متوفر اليوم',
                    style: TextStyle(fontSize: 10.5, height: 1.5, color: A2Z.warnOf(context)),
                  ),
                ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
            ElevatedButton(
              onPressed: () async {
                final units = double.tryParse(qtyCtrl.text.trim());
                if (units == null || units <= 0) {
                  toast(context, 'الكمية غير صالحة — أدخل رقماً أكبر من صفر', error: true);
                  return;
                }
                final r = isPrepared
                    ? await app.repo.addPreparedQuantity(ownerId: app.me!.id, productId: p.id, quantityUnits: units)
                    : await app.repo.addStockQuantity(ownerId: app.me!.id, productId: p.id, quantityUnits: units, replace: replace);
                if (!ctx.mounted) return;
                Navigator.pop(ctx);
                toast(context, r.message, error: !r.ok);
                setState(() {});
              },
              style: ElevatedButton.styleFrom(backgroundColor: A2Z.royalBlue, foregroundColor: Colors.white),
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
  }

  String _unitsText(Product p) {
    final u = p.stepsToUnits(p.stock);
    return u == u.roundToDouble() ? u.round().toString() : u.toString();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final me = app.me!;

    return Scaffold(
      appBar: A2ZAppBar(title: 'إدارة الكميات ومستويات المخزون'),
      body: FutureBuilder<List<Product>>(
        future: app.repo.allMerchantProducts(me.id).then((list) async {
          if (list.isNotEmpty) return list;
          if (widget.initialStoreId != null) {
            final stList = await app.repo.products(widget.initialStoreId!, onlyActive: false);
            if (stList.isNotEmpty) return stList;
          }
          return app.repo.allMarketProducts();
        }),
        builder: (context, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final allProducts = snap.data!;

          final filtered = allProducts.where((p) {
            if (_searchQ.isNotEmpty) {
              final q = _searchQ.trim().toLowerCase();
              final match = p.displayName.toLowerCase().contains(q) || p.barcode.contains(q) || p.category.toLowerCase().contains(q);
              if (!match) return false;
            }
            // الخدمات وعند الطلب بلا عداد — تصنف «وافر» دائماً لا «نفد»
            if (_filter == 'out') return p.tracksQuantity && p.stock <= 0;
            if (_filter == 'low') return p.tracksQuantity && p.stock > 0 && p.stock <= p.minStockAlert;
            if (_filter == 'good') return !p.tracksQuantity || p.stock > p.minStockAlert;
            return true;
          }).toList();

          final outCount = allProducts.where((p) => p.tracksQuantity && p.stock <= 0).length;
          final lowCount = allProducts.where((p) => p.tracksQuantity && p.stock > 0 && p.stock <= p.minStockAlert).length;
          final goodCount = allProducts.where((p) => !p.tracksQuantity || p.stock > p.minStockAlert).length;

          return Column(
            children: [
              // 1. شريط البحث والتصفية السريعة
              Container(
                color: Colors.white,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Column(
                  children: [
                    TextField(
                      controller: _searchCtrl,
                      decoration: InputDecoration(
                        hintText: 'ابحث باسم السلعة، الباركود، أو الفئة…',
                        prefixIcon: const Icon(Icons.search, size: 20),
                        suffixIcon: _searchQ.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear, size: 18),
                                onPressed: () {
                                  _searchCtrl.clear();
                                  setState(() => _searchQ = '');
                                },
                              )
                            : null,
                        filled: true,
                        fillColor: const Color(0xFFF1F5F9),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                      ),
                      onChanged: (v) => setState(() => _searchQ = v),
                    ),
                    const SizedBox(height: 10),
                    // تبويبات الحالة
                    Row(
                      children: [
                        _buildFilterTab('all', 'الكل (${allProducts.length})'),
                        const SizedBox(width: 6),
                        _buildFilterTab('low', 'منخفض ⚠️ ($lowCount)', color: const Color(0xFFF59E0B)),
                        const SizedBox(width: 6),
                        _buildFilterTab('out', 'نفد ❌ ($outCount)', color: const Color(0xFFEF4444)),
                        const SizedBox(width: 6),
                        _buildFilterTab('good', 'وافر ✅ ($goodCount)', color: const Color(0xFF10B981)),
                      ],
                    ),
                  ],
                ),
              ),

              // 2. قائمة المنتجات والكميات
              Expanded(
                child: filtered.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.inventory_2_outlined, size: 54, color: Colors.grey),
                          const SizedBox(height: 12),
                          Text(_searchQ.isNotEmpty ? 'لا نتائج مطابقة لـ "$_searchQ"' : 'لا توجد منتجات بهذه الفئة', style: const TextStyle(fontWeight: FontWeight.w800)),
                        ],
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: filtered.length,
                      itemBuilder: (ctx, i) {
                        final p = filtered[i];
                        // الخدمات وعند الطلب بلا عداد كمية — لا تلوين نفاد لها
                        final isOut = p.tracksQuantity && p.stock <= 0;
                        final isLow = p.tracksQuantity && p.stock > 0 && p.stock <= p.minStockAlert;

                        return Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: isOut ? const Color(0xFFFCA5A5) : (isLow ? const Color(0xFFFDE68A) : const Color(0xFFE2E8F0)),
                              width: isOut || isLow ? 1.5 : 1.0,
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  color: isOut ? const Color(0xFFFEF2F2) : (isLow ? const Color(0xFFFFFBEB) : const Color(0xFFEFF6FF)),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                alignment: Alignment.center,
                child: Text(p.emoji.isNotEmpty ? p.emoji : '', style: const TextStyle(fontSize: 22)),
                              ),
                              const SizedBox(width: 12),
                                  Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(p.displayName, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5)),
                                    const SizedBox(height: 2),
                                    Text('${p.category} • سعر البيع: ${Money.fmt(p.advertisedUnitPrice)} ر.ي • ${p.stockTypeLabel}', style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context))),
                                    if (p.barcode.isNotEmpty)
                                      Text('الباركود: ${p.barcode}', style: const TextStyle(fontSize: 10, fontFamily: 'monospace', color: Colors.grey)),
                                  ],
                                ),
                              ),

                              // عداد الكمية والتعديل — الخدمات وعند الطلب بلا عداد
                              if (!p.isTimeBased && !p.isOnDemand)
                              Row(
                                children: [
                                  IconButton(
                                    icon: const Icon(Icons.remove_circle_outline, color: Colors.red, size: 22),
                                    onPressed: p.stock > 0
                                        ? () async {
                                            final db = await app.repo.db;
                                            await db.rawUpdate('UPDATE products SET stock = stock - 1 WHERE id = ?', [p.id]);
                                            setState(() {});
                                          }
                                        : null,
                                  ),
                                  InkWell(
                                    onTap: () => _showAdjustStockDialog(context, p),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: isOut ? const Color(0xFFFEE2E2) : (isLow ? const Color(0xFFFEF3C7) : const Color(0xFFEFF6FF)),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Column(
                                        children: [
                                          Text(
                                            _unitsText(p),
                                            style: TextStyle(
                                              fontWeight: FontWeight.w900,
                                              fontSize: 16,
                                              color: isOut ? const Color(0xFFDC2626) : (isLow ? const Color(0xFFB45309) : const Color(0xFF1D4ED8)),
                                            ),
                                          ),
                                          Text(p.unit, style: const TextStyle(fontSize: 9.5, color: Colors.grey)),
                                        ],
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.add_circle_outline, color: A2Z.royalBlue, size: 22),
                                    onPressed: () async {
                                      final db = await app.repo.db;
                                      await db.rawUpdate('UPDATE products SET stock = stock + 1 WHERE id = ?', [p.id]);
                                      setState(() {});
                                    },
                                  ),
                                ],
                              ),
                              if (p.isTimeBased || p.isOnDemand)
                                Text(p.isTimeBased ? '🕒 حسب الوقت' : '🔄 عند الطلب', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: A2Z.okOf(context))),
                            ],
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

  Widget _buildFilterTab(String key, String label, {Color? color}) {
    final active = _filter == key;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _filter = key),
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 6),
          decoration: BoxDecoration(
            color: active ? (color ?? A2Z.royalBlue) : const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: active ? Colors.transparent : const Color(0xFFE2E8F0)),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: active ? FontWeight.w900 : FontWeight.w700,
              color: active ? Colors.white : (color ?? const Color(0xFF64748B)),
            ),
          ),
        ),
      ),
    );
  }
}
