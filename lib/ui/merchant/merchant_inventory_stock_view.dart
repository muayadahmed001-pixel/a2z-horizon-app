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

  void _showAdjustStockDialog(BuildContext context, Product p) {
    final app = context.read<AppState>();
    final qtyCtrl = TextEditingController(text: '${p.stock}');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            const Icon(Icons.edit_note_rounded, color: A2Z.royalBlue),
            const SizedBox(width: 8),
            Text('تعديل كمية «${p.name}»', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('المخزون الحالي: ${p.stock} ${p.unit}', style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context))),
            const SizedBox(height: 12),
            TextField(
              controller: qtyCtrl,
              keyboardType: TextInputType.number,
              autofocus: true,
              decoration: InputDecoration(
                labelText: 'الكمية الفعلية الجديدة',
                suffixText: p.unit,
                filled: true,
                fillColor: const Color(0xFFF8FAFC),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          ElevatedButton(
            onPressed: () async {
              final newStock = int.tryParse(qtyCtrl.text.trim());
              if (newStock == null || newStock < 0) {
                toast(context, 'الكمية غير صالحة', error: true);
                return;
              }
              final db = await app.repo.db;
              await db.rawUpdate('UPDATE products SET stock = ? WHERE id = ?', [newStock, p.id]);
              if (!ctx.mounted) return;
              Navigator.pop(ctx);
              toast(context, 'تم تحديث كمية المخزون إلى $newStock ${p.unit} بنجاح ✓');
              setState(() {});
            },
            style: ElevatedButton.styleFrom(backgroundColor: A2Z.royalBlue, foregroundColor: Colors.white),
            child: const Text('حفظ التعديل'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final me = app.me!;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text('إدارة الكميات ومستويات المخزون', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
        backgroundColor: A2Z.navyDark,
        foregroundColor: Colors.white,
        centerTitle: true,
      ),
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
              final match = p.name.toLowerCase().contains(q) || p.barcode.contains(q) || p.category.toLowerCase().contains(q);
              if (!match) return false;
            }
            if (_filter == 'out') return p.stock <= 0;
            if (_filter == 'low') return p.stock > 0 && p.stock <= p.minStockAlert;
            if (_filter == 'good') return p.stock > p.minStockAlert;
            return true;
          }).toList();

          final outCount = allProducts.where((p) => p.stock <= 0).length;
          final lowCount = allProducts.where((p) => p.stock > 0 && p.stock <= p.minStockAlert).length;
          final goodCount = allProducts.where((p) => p.stock > p.minStockAlert).length;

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
                        final isOut = p.stock <= 0;
                        final isLow = p.stock > 0 && p.stock <= p.minStockAlert;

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
                                child: Text(p.emoji.isNotEmpty ? p.emoji : '📦', style: const TextStyle(fontSize: 22)),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(p.name, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5)),
                                    const SizedBox(height: 2),
                                    Text('${p.category} • سعر البيع: ${Money.fmt(p.price)} ر.ي', style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context))),
                                    if (p.barcode.isNotEmpty)
                                      Text('الباركود: ${p.barcode}', style: const TextStyle(fontSize: 10, fontFamily: 'monospace', color: Colors.grey)),
                                  ],
                                ),
                              ),

                              // عداد الكمية والتعديل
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
                                            '${p.stock}',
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
