// ============================================================
// A2Z HORIZON — واجهة إدارة التصنيفات والفئات
// شاشة مستقلة مخصصة لزر "التصنيفات" في لوحة إدارة التاجر
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/media_helpers.dart';
import '../common/widgets.dart';

class MerchantCategoriesView extends StatefulWidget {
  final int? initialStoreId;
  const MerchantCategoriesView({super.key, this.initialStoreId});

  @override
  State<MerchantCategoriesView> createState() => _MerchantCategoriesViewState();
}

class _MerchantCategoriesViewState extends State<MerchantCategoriesView> {
  void _showAddCategoryModal(BuildContext context, List<Store> stores) {
    final app = context.read<AppState>();
    final nameCtrl = TextEditingController();
    int? selectedStoreId = widget.initialStoreId ?? (stores.isNotEmpty ? stores.first.id : null);

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.category_rounded, color: A2Z.royalBlue),
            SizedBox(width: 8),
            Text('إضافة تصنيف جديد', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (stores.length > 1) ...[
              const Text('اختر الفرع / المتجر:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              DropdownButtonFormField<int>(
                initialValue: selectedStoreId,
                items: stores.map((s) => DropdownMenuItem(value: s.id, child: Text(s.name))).toList(),
                onChanged: (id) => selectedStoreId = id,
              ),
              const SizedBox(height: 12),
            ],
            TextField(
              controller: nameCtrl,
              decoration: InputDecoration(
                labelText: 'اسم التصنيف / القسم',
                hintText: 'مثال: مشروبات ساخنة، حلويات، لحوم…',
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
              final cat = nameCtrl.text.trim();
              if (cat.isEmpty) {
                toast(context, 'يرجى كتابة اسم التصنيف', error: true);
                return;
              }
              // يمكن إنشاء منتج تمهيدي أو إدراج التصنيف
              final db = await app.repo.db;
              await db.insert('products', {
                'storeId': selectedStoreId ?? stores.first.id,
                'name': 'صنف تجريبي في $cat',
                'category': cat,
                'price': 100000,
                'stock': 10,
                'unit': 'حبة',
                'active': 1,
              });
              if (!ctx.mounted) return;
              Navigator.pop(ctx);
              toast(context, 'تمت إضافة التصنيف «$cat» بنجاح ✓');
              setState(() {});
            },
            style: ElevatedButton.styleFrom(backgroundColor: A2Z.royalBlue, foregroundColor: Colors.white),
            child: const Text('إضافة التصنيف'),
          ),
        ],
      ),
    );
  }

  void _showCategoryProducts(BuildContext context, String category, List<Product> products) {
    final catProducts = products.where((p) => p.category == category).toList();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        height: MediaQuery.of(ctx).size.height * 0.70,
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(MediaHelpers.getCategoryIcon(category), color: A2Z.royalBlue, size: 22),
                    const SizedBox(width: 8),
                    Text('منتجات قسم «$category»', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                  ],
                ),
                IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(ctx)),
              ],
            ),
            Text('${catProducts.length} منتجات في هذا التصنيف', style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context))),
            const Divider(height: 20),
            Expanded(
              child: catProducts.isEmpty
                  ? const Center(child: Text('لا توجد منتجات مسجلة في هذا القسم'))
                  : ListView.builder(
                      itemCount: catProducts.length,
                      itemBuilder: (ctx, i) {
                        final p = catProducts[i];
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: ProductMediaImage(category: p.category, name: p.name, size: 45),
                          ),
                          title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                          subtitle: Text('المخزون: ${p.stock} ${p.unit}', style: const TextStyle(fontSize: 11)),
                          trailing: Text('${Money.fmt(p.price)} ر.ي', style: const TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF0D47A1))),
                        );
                      },
                    ),
            ),
          ],
        ),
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
        title: const Text('إدارة التصنيفات والفئات', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
        backgroundColor: A2Z.navyDark,
        foregroundColor: Colors.white,
        centerTitle: true,
      ),
      body: FutureBuilder<List<dynamic>>(
        future: Future.wait([
          app.repo.myStores(me.id),
          app.repo.allMerchantProducts(me.id),
        ]),
        builder: (context, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final stores = snap.data![0] as List<Store>;
          final allProducts = snap.data![1] as List<Product>;

          // تجميع التصنيفات مع عدد المنتجات
          final Map<String, int> categoryCounts = {};
          for (final p in allProducts) {
            final cat = p.category.trim().isNotEmpty ? p.category.trim() : 'عام';
            categoryCounts[cat] = (categoryCounts[cat] ?? 0) + 1;
          }

          final categories = categoryCounts.keys.toList();

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // كارت ترويسة
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF0F2038), Color(0xFF153A60)],
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                  ),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.15), shape: BoxShape.circle),
                      child: const Icon(Icons.category_rounded, color: Colors.white, size: 28),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('أقسام وتصنيفات المتجر', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16)),
                          const SizedBox(height: 2),
                          Text('${categories.length} تصنيفات نشطة في القائمة', style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 12)),
                        ],
                      ),
                    ),
                    ElevatedButton.icon(
                      onPressed: () => _showAddCategoryModal(context, stores),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: A2Z.primary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      icon: const Icon(Icons.add, size: 16),
                      label: const Text('تصنيف جديد +', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 11)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // قائمة التصنيفات
              if (categories.isEmpty)
                Container(
                  padding: const EdgeInsets.all(32),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Column(
                    children: [
                      const Icon(Icons.category_outlined, size: 54, color: Colors.grey),
                      const SizedBox(height: 12),
                      const Text('لا توجد تصنيفات مسجلة بعد', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                      const SizedBox(height: 6),
                      const Text('أضف تصنيفات لترتيب منتجاتك وتسهيل تصفح الزبائن', style: TextStyle(fontSize: 12, color: Colors.grey)),
                    ],
                  ),
                )
              else
                ...categories.map((cat) {
                  final count = categoryCounts[cat] ?? 0;
                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: ListTile(
                      onTap: () => _showCategoryProducts(context, cat, allProducts),
                      leading: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(color: const Color(0xFFEFF6FF), borderRadius: BorderRadius.circular(12)),
                        alignment: Alignment.center,
                        child: Icon(MediaHelpers.getCategoryIcon(cat), color: A2Z.royalBlue, size: 22),
                      ),
                      title: Text(cat, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
                      subtitle: Text('$count منتجات متوفرة', style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context))),
                      trailing: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('عرض الأصناف', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: A2Z.royalBlue)),
                          SizedBox(width: 4),
                          Icon(Icons.arrow_forward_ios, size: 12, color: A2Z.royalBlue),
                        ],
                      ),
                    ),
                  );
                }),
            ],
          );
        },
      ),
    );
  }
}
