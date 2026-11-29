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
  // التصنيفات مشتقة من منتجات المتجر — مستقبل مخزن يُعاد تشغيله بعد أي إضافة
  late Future<List<dynamic>> _future = _load();

  Future<List<dynamic>> _load() {
    final app = context.read<AppState>();
    return Future.wait([
      app.repo.myStores(app.me!.id),
      app.repo.allMerchantProducts(app.me!.id),
    ]);
  }

  void _showAddCategoryModal(BuildContext context, List<Store> stores) {
    final app = context.read<AppState>();
    final nameCtrl = TextEditingController();
    // التصنيف لا وجود له بدون منتج — لذا يُطلب أول صنف حقيقي يملأه التاجر بنفسه
    final firstItemCtrl = TextEditingController();
    final priceCtrl = TextEditingController();
    final stockCtrl = TextEditingController(text: '0');
    int? selectedStoreId = widget.initialStoreId ?? (stores.isNotEmpty ? stores.first.id : null);

    if (stores.isEmpty) {
      toast(context, 'لا يوجد متجر مسجل باسمك بعد — وافق الإدارة على نشاطك أولاً', error: true);
      return;
    }

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.category_rounded, color: A2Z.royalBlue),
            SizedBox(width: 8),
            Expanded(
              child: Text('إضافة تصنيف جديد', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'التصنيف يظهر في القائمة بإضافة أول صنف حقيقي فيه — لن يُنشر أي صنف وهمي. أكمل بيانات أول منتج في هذا التصنيف:',
                style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context)),
              ),
              const SizedBox(height: 12),
              if (stores.length > 1) ...[
                const Text('اختر الفرع / المتجر:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                DropdownButtonFormField<int>(
                  initialValue: selectedStoreId,
                  isExpanded: true,
                  items: stores.map((s) => DropdownMenuItem(value: s.id, child: Text(s.name, overflow: TextOverflow.ellipsis))).toList(),
                  onChanged: (id) => selectedStoreId = id,
                ),
                const SizedBox(height: 12),
              ],
              TextField(
                controller: nameCtrl,
                decoration: InputDecoration(
                  labelText: 'اسم التصنيف / القسم *',
                  hintText: 'مثال: مشروبات ساخنة، حلويات، لحوم…',
                  filled: true,
                  fillColor: const Color(0xFFF8FAFC),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: firstItemCtrl,
                decoration: InputDecoration(
                  labelText: 'اسم أول صنف في التصنيف *',
                  hintText: 'مثال: شاي أخضر بالنعناع',
                  filled: true,
                  fillColor: const Color(0xFFF8FAFC),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: priceCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: 'السعر (ر.ي) *',
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: stockCtrl,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: 'المخزون',
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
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
              final itemName = firstItemCtrl.text.trim();
              final price = Money.parse(priceCtrl.text);
              if (itemName.length < 2 || price <= 0) {
                toast(context, 'أدخل اسم الصنف الأول وسعره الصحيح', error: true);
                return;
              }
              // إنشاء منتج حقيقي يملأه التاجر (لا يُنشر أي صنف تجريبي وهمي)
              final r = await app.repo.upsertProduct(
                ownerId: app.me!.id,
                storeId: selectedStoreId ?? stores.first.id,
                name: itemName,
                category: cat,
                price: price,
                stock: int.tryParse(stockCtrl.text.trim()) ?? 0,
                emoji: '📦',
                desc: '',
              );
              if (!ctx.mounted) return;
              Navigator.pop(ctx);
              toast(context, r.ok ? 'أُضيف التصنيف «$cat» مع أول صنف فيه ✓' : r.message, error: !r.ok);
              if (r.ok) setState(() => _future = _load());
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
                IconButton(icon: const Icon(Icons.close), tooltip: 'إغلاق', onPressed: () => Navigator.pop(ctx)),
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
    // إعادة البناء عند تحديث الحالة العامة (bump)
    context.watch<AppState>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('إدارة التصنيفات والفئات', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
        backgroundColor: A2Z.navyDark,
        foregroundColor: Colors.white,
        centerTitle: true,
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          final next = _load();
          setState(() => _future = next);
          try {
            await next;
          } catch (_) {
            // الخطأ يعرضه FutureBuilder عبر ErrorRetryCard
          }
        },
        child: FutureBuilder<List<dynamic>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
            return const LoadingView(label: 'جارٍ تحميل التصنيفات…');
          }
          if (snap.hasError) {
            return ErrorRetryCard(label: 'تعذر تحميل التصنيفات', onRetry: () => setState(() => _future = _load()));
          }
          if (snap.data == null) {
            return const LoadingView(label: 'جارٍ تحميل التصنيفات…');
          }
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
      ),
    );
  }
}
