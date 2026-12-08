// ============================================================
// A2Z HORIZON — واجهة كتالوج المنتجات والتسعير (v16.11)
// طلب العميل 6/12: بدل رمز المنتج التاجر يضيف صورته، والمنتج يظهر
// باسمه مع الحجم وطريقة تسعيره ونوع توفره. الإضافة عبر معالج 4 خطوات
// (بيانات ← تسعير ← مستويات بيع ← كمية/وقت)، والتعديل من 3 أزرار
// منفصلة داخل شريط إجراءات المنتج — بدون حذف وإعادة إدخال.
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/media_helpers.dart';
import '../common/widgets.dart';
import 'merchant_product_wizard.dart';

class MerchantProductsCatalogView extends StatefulWidget {
  final int? initialStoreId;
  const MerchantProductsCatalogView({super.key, this.initialStoreId});

  @override
  State<MerchantProductsCatalogView> createState() => _MerchantProductsCatalogViewState();
}

class _MerchantProductsCatalogViewState extends State<MerchantProductsCatalogView> {
  int? _storeId;
  int? _sectionFilter;
  int? _categoryFilter;
  String _searchQ = '';
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _openWizard(BuildContext context, {required Product product}) {
    showProductActionsSheet(context, product, onChanged: () => context.read<AppState>().bump());
  }

  void _openAddWizard(BuildContext context, int storeId) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => MerchantProductWizard(storeId: storeId, presetSectionId: _sectionFilter)),
    ).then((_) => context.read<AppState>().bump());
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final me = app.me!;
    final effectiveStoreId = _storeId ?? widget.initialStoreId;

    return Scaffold(
      appBar: A2ZAppBar(
        title: 'المنتجات',
        subtitle: 'الاسم مع الحجم، الصور، التسعير والتوفر — في مكان واحد',
      ),
      floatingActionButton: effectiveStoreId != null
          ? FloatingActionButton.extended(
              heroTag: 'catalog-add-fab',
              backgroundColor: A2Z.royalBlue,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add_rounded),
              label: const Text('منتج جديد', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5)),
              onPressed: () => _openAddWizard(context, effectiveStoreId),
            )
          : null,
      body: FutureBuilder<List<dynamic>>(
        future: Future.wait([
          app.repo.myStores(me.id),
          if (effectiveStoreId != null) app.repo.products(effectiveStoreId, onlyActive: false) else Future.value(<Product>[]),
          if (effectiveStoreId != null) app.repo.sectionsOfStore(effectiveStoreId) else Future.value(<StoreSection>[]),
          if (effectiveStoreId != null) app.repo.categoriesOfStore(effectiveStoreId) else Future.value(<ProductCategory>[]),
        ]),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
            return const LoadingView(label: 'جارٍ تحميل المنتجات…');
          }
          if (snap.hasError) {
            return ErrorRetryCard(label: 'تعذر تحميل المنتجات', onRetry: () => context.read<AppState>().bump());
          }
          final stores = snap.data![0] as List<Store>;
          if (stores.isEmpty) {
            return const EmptyState(icon: '🏪', title: 'لا يوجد متجر بعد', sub: 'سجّل منشأتك التجارية أولاً ثم أضف منتجاتك');
          }
          final products = snap.data![1] as List<Product>;
          final sections = snap.data![2] as List<StoreSection>;
          final categories = snap.data![3] as List<ProductCategory>;

          final filtered = products.where((p) {
            if (_sectionFilter != null && p.sectionId != _sectionFilter) return false;
            if (_categoryFilter != null && p.categoryId != _categoryFilter) return false;
            if (_searchQ.isNotEmpty) {
              final q = _searchQ.trim().toLowerCase();
              final match = p.displayName.toLowerCase().contains(q) || p.barcode.contains(q) || p.desc.toLowerCase().contains(q);
              if (!match) return false;
            }
            return true;
          }).toList();

          // فئات الفلترة: فئات القسم المحدد + العامة
          final filterCategories = categories.where((c) => _sectionFilter == null || c.sectionId == _sectionFilter || c.sectionId == null).toList();

          return Column(
            children: [
              // ---------- البحث والمتجر ----------
              Container(
                color: Colors.white,
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _searchCtrl,
                            decoration: InputDecoration(
                              hintText: 'ابحث بالاسم أو الرقم التسلسلي أو الوصف…',
                              prefixIcon: const Icon(Icons.search, size: 20),
                              filled: true,
                              fillColor: const Color(0xFFF1F5F9),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                            ),
                            onChanged: (v) => setState(() => _searchQ = v),
                          ),
                        ),
                      ],
                    ),
                    if (stores.length > 1) ...[
                      const SizedBox(height: 8),
                      DropdownButtonFormField<int>(
                        key: ValueKey('catalog-store-$effectiveStoreId'),
                        initialValue: effectiveStoreId,
                        isDense: true,
                        decoration: const InputDecoration(labelText: 'المتجر / الفرع', border: OutlineInputBorder(), prefixIcon: Icon(Icons.storefront_rounded, size: 18)),
                        items: [for (final s in stores) DropdownMenuItem(value: s.id, child: Text('${s.emoji} ${s.name}', style: const TextStyle(fontSize: 12.5)))],
                        onChanged: (v) => setState(() {
                          _storeId = v!;
                          _sectionFilter = null;
                          _categoryFilter = null;
                        }),
                      ),
                    ],
                    const SizedBox(height: 8),
                    // ---------- تصفية الأقسام ----------
                    SizedBox(
                      height: 34,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(left: 6),
                            child: ChoiceChip(
                              label: const Text('كل الأقسام', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                              selected: _sectionFilter == null,
                              onSelected: (_) => setState(() {
                                _sectionFilter = null;
                                _categoryFilter = null;
                              }),
                            ),
                          ),
                          for (final s in sections)
                            Padding(
                              padding: const EdgeInsets.only(left: 6),
                              child: ChoiceChip(
                                avatar: Text(s.emoji, style: const TextStyle(fontSize: 11)),
                                label: Text(s.name, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                                selected: _sectionFilter == s.id,
                                onSelected: (_) => setState(() {
                                  _sectionFilter = s.id;
                                  _categoryFilter = null;
                                }),
                              ),
                            ),
                        ],
                      ),
                    ),
                    // ---------- تصفية الفئات ----------
                    if (filterCategories.isNotEmpty)
                      SizedBox(
                        height: 34,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(left: 6),
                              child: ChoiceChip(
                                label: const Text('كل الفئات', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                                selected: _categoryFilter == null,
                                onSelected: (_) => setState(() => _categoryFilter = null),
                              ),
                            ),
                            for (final c in filterCategories)
                              Padding(
                                padding: const EdgeInsets.only(left: 6),
                                child: ChoiceChip(
                                  avatar: Text(c.emoji, style: const TextStyle(fontSize: 11)),
                                  label: Text(c.name, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                                  selected: _categoryFilter == c.id,
                                  onSelected: (_) => setState(() => _categoryFilter = c.id),
                                ),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Text('${filtered.length} ${filtered.length == 1 ? 'منتج' : 'منتجات'}', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: A2Z.ink3Of(context))),
                ),
              ),
              // ---------- قائمة المنتجات ----------
              Expanded(
                child: filtered.isEmpty
                    ? Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Expanded(
                            child: EmptyState(
                              icon: '🛒',
                              title: 'لا توجد منتجات مطابقة',
                              sub: 'أضف أول منتج بمعالج 4 خطوات: بيانات ← تسعير ← مستويات بيع ← كمية وتوفر',
                            ),
                          ),
                          if (effectiveStoreId != null)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 28),
                              child: FilledButton.icon(
                                icon: const Icon(Icons.add_circle_outline_rounded, size: 18),
                                label: const Text('إضافة منتج الآن'),
                                onPressed: () => _openAddWizard(context, effectiveStoreId),
                              ),
                            ),
                        ],
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 90),
                        itemCount: filtered.length,
                        itemBuilder: (ctx, i) {
                          final p = filtered[i];
                          return _CatalogProductCard(
                            product: p,
                            sections: sections,
                            categories: categories,
                            onActions: () => _openWizard(context, product: p),
                            onToggle: (v) async {
                              final db = await app.repo.db;
                              await db.rawUpdate('UPDATE products SET active = ? WHERE id = ?', [v ? 1 : 0, p.id]);
                              app.bump();
                            },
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

/// بطاقة منتج الكتالوج — صورة ملتقطة أو رمز، الاسم مع الحجم، الفئة، التسعير، التوفر
class _CatalogProductCard extends StatelessWidget {
  final Product product;
  final List<StoreSection> sections;
  final List<ProductCategory> categories;
  final VoidCallback onActions;
  final ValueChanged<bool> onToggle;
  const _CatalogProductCard({required this.product, required this.sections, required this.categories, required this.onActions, required this.onToggle});

  @override
  Widget build(BuildContext context) {
    final p = product;
    final hasImg = p.displayImage.startsWith('data:') || p.displayImage.startsWith('http');
    final sec = p.sectionId != null ? sections.where((s) => s.id == p.sectionId).firstOrNull : null;
    final cat = p.categoryId != null ? categories.where((c) => c.id == p.categoryId).firstOrNull : null;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: p.active == 1 ? const Color(0xFFE2E8F0) : A2Z.warnOf(context).withValues(alpha: 0.4)),
      ),
      child: ListTile(
        onTap: onActions,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        leading: hasImg
            ? ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(width: 56, height: 56, child: ProductImage.memory(p.displayImage)),
              )
            : ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  width: 56,
                  height: 56,
                  child: ProductMediaImage(category: p.category, name: p.name, size: 56, borderRadius: 12),
                ),
              ),
        title: Row(
          children: [
            Expanded(
              child: Text(
                p.displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5),
              ),
            ),
            Switch(value: p.active == 1, activeThumbColor: A2Z.royalBlue, onChanged: onToggle),
          ],
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 3),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 3,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (sec != null) Text('${sec.emoji} ${sec.name}', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: A2Z.primaryOf(context))),
                  if (cat != null) Text('${cat.emoji} ${cat.name}', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: A2Z.inkSoftOf(context))),
                  Text(p.productTypeLabel, style: TextStyle(fontSize: 10, color: A2Z.ink3Of(context))),
                ],
              ),
              const SizedBox(height: 3),
              Row(
                children: [
                  Text('${Money.fmt(p.advertisedUnitPrice)} ر.ي', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5, color: Color(0xFF0D47A1))),
                  if (p.hasWholesale) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                      decoration: BoxDecoration(color: const Color(0xFFF0FDF4), borderRadius: BorderRadius.circular(4)),
                      child: Text('جملة ≥${p.minWholesaleUnitsText}', style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Color(0xFF166534))),
                    ),
                  ],
                  if (p.hasBulk) ...[
                    const SizedBox(width: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                      decoration: BoxDecoration(color: const Color(0xFFEFF6FF), borderRadius: BorderRadius.circular(4)),
                      child: Text('جملة الجملة ≥${p.minBulkUnitsText}', style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Color(0xFF1E40AF))),
                    ),
                  ],
                  if (p.hasSpecialPrice) ...[
                    const SizedBox(width: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                      decoration: BoxDecoration(color: const Color(0xFFFFFBEB), borderRadius: BorderRadius.circular(4)),
                      child: const Text('سعر خاص', style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Color(0xFFB45309))),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 3),
              Text(
                p.isTimeBased
                    ? '🕒 خدمة — حجز موعد بالوقت'
                    : p.isOnDemand
                        ? '🔄 متوفر عند الطلب'
                        : p.isOutOfStock
                            ? '⛔ انتهت الكمية - غير متوفر اليوم'
                            : '${p.stockTypeLabel}: ${p.stepsLabel(p.stock)}',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: p.isOutOfStock ? FontWeight.w900 : FontWeight.w600,
                  color: p.isOutOfStock ? A2Z.destructiveOf(context) : (p.isTimeBased || p.isOnDemand ? A2Z.okOf(context) : A2Z.ink3Of(context)),
                ),
              ),
            ],
          ),
        ),
        trailing: Icon(Icons.more_vert_rounded, size: 20, color: A2Z.ink3Of(context)),
      ),
    );
  }
}
