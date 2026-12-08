// ============================================================
// A2Z HORIZON — واجهة إدارة فئات المنتجات (v16.11)
// طلب العميل 6/12: القسم طريقة إدخال تناسب النشاط (مثل: الملابس)،
// والفئة تقسيم دقيق لمنتجات القسم (فنايل/قمصان/أكوات/ملابس أطفال).
// الفئة كيان مستقل: إضافة وتعديل وتفعيل/إلغاء وحذف آمن — الإلغاء
// يخفيها من شاشة الإدخال ويبقي منتجاتها كما هي.
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';

class MerchantCategoriesView extends StatefulWidget {
  final int? initialStoreId;
  const MerchantCategoriesView({super.key, this.initialStoreId});

  @override
  State<MerchantCategoriesView> createState() => _MerchantCategoriesViewState();
}

class _MerchantCategoriesViewState extends State<MerchantCategoriesView> {
  int? _storeId;
  int? _sectionFilter; // null = كل الأقسام

  late Future<List<dynamic>> _future = _load();

  Future<List<dynamic>> _load() {
    final app = context.read<AppState>();
    final storeId = _storeId ?? widget.initialStoreId;
    return Future.wait([
      app.repo.myStores(app.me!.id),
      if (storeId != null) app.repo.sectionsOfStore(storeId) else Future.value(<StoreSection>[]),
      if (storeId != null) app.repo.categoriesOfStore(storeId) else Future.value(<ProductCategory>[]),
      if (storeId != null) app.repo.products(storeId, onlyActive: false) else Future.value(<Product>[]),
    ]);
  }

  void _reload() => setState(() => _future = _load());

  // ---------- إضافة/تعديل فئة ----------
  void _showCategorySheet(BuildContext context, {ProductCategory? category, List<StoreSection> sections = const [], List<ProductCategory> categories = const []}) {
    final app = context.read<AppState>();
    final storeId = _storeId ?? widget.initialStoreId;
    if (storeId == null) {
      toast(context, 'اختر المتجر أولاً', error: true);
      return;
    }
    final nameCtrl = TextEditingController(text: category?.name ?? '');
    String emoji = category?.emoji ?? '🏷️';
    int? sectionId = category?.sectionId;
    int? parentId = category?.parentCategoryId; // v16.14 الفئة الفرعية
    final emojis = ['🏷️', '👔', '👕', '🥼', '👗', '👖', '🧥', '🧦', '🍱', '🥤', '🍰', '🧺', '💊', '📱', '🛋️', '🎁'];
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              Icon(category == null ? Icons.add_circle_outline_rounded : Icons.edit_outlined, color: A2Z.primaryOf(ctx), size: 22),
              const SizedBox(width: 8),
              Expanded(child: Text(category == null ? 'إضافة فئة منتجات' : 'تعديل الفئة', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16))),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  category == null
                      ? 'الفئة تقسيم دقيق لمنتجات القسم — مثال: قسم «ملابس وأزياء» فئاته: فنايل، قمصان، أكوات، ملابس أطفال'
                      : 'التعديل لا يمس منتجات الفئة — تعديل الاسم والأيقونة والقسم فقط',
                  style: TextStyle(fontSize: 11.5, height: 1.5, color: A2Z.ink3Of(ctx)),
                ),
                const SizedBox(height: 12),
                // v16.13 فئات سريعة جاهزة — من ضمنها «عروض اليوم» (طلب العميل)
                if (category == null)
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final (name, e) in [('عروض اليوم', '⚡'), ('عروض', '🔥'), ('الأكثر مبيعاً', '⭐'), ('وصل حديثاً', '🆕')])
                        ActionChip(
                          avatar: Text(e, style: const TextStyle(fontSize: 13)),
                          label: Text(name, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                          onPressed: () => setDialog(() {
                            nameCtrl.text = name;
                            emoji = e;
                          }),
                        ),
                    ],
                  ),
                if (category == null) const SizedBox(height: 10),
                TextField(
                  controller: nameCtrl,
                  maxLength: 40,
                  decoration: const InputDecoration(labelText: 'اسم الفئة *', hintText: 'مثال: فنايل', border: OutlineInputBorder(), counterText: ''),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<int>(
                  initialValue: sectionId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'القسم المنتمية له (اختياري)', border: OutlineInputBorder(), isDense: true),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('عامة — تظهر في كل الأقسام', style: TextStyle(fontSize: 12.5))),
                    for (final s in sections) DropdownMenuItem(value: s.id, child: Text('${s.emoji} ${s.name}', style: const TextStyle(fontSize: 12.5))),
                  ],
                  onChanged: (v) => setDialog(() => sectionId = v),
                ),
                const SizedBox(height: 10),
                // v16.14: الفئة الأب — فئة فرعية داخل فئة رئيسية (مستوى واحد)
                DropdownButtonFormField<int>(
                  initialValue: parentId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'الفئة الأب (اختياري — تصبح فئة فرعية)', border: OutlineInputBorder(), isDense: true),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('فئة رئيسية', style: TextStyle(fontSize: 12.5))),
                    for (final pc in categories.where((c) => !c.isChild && c.isActive && c.id != category?.id))
                      DropdownMenuItem(value: pc.id, child: Text('${pc.emoji} ${pc.name}', style: TextStyle(fontSize: 12.5))),
                  ],
                  onChanged: (v) => setDialog(() => parentId = v),
                ),
                const SizedBox(height: 10),
                Text('أيقونة الفئة:', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: A2Z.inkSoftOf(ctx))),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final e in emojis)
                      InkWell(
                        onTap: () => setDialog(() => emoji = e),
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: emoji == e ? A2Z.primaryOf(ctx).withValues(alpha: 0.12) : Colors.transparent,
                            shape: BoxShape.circle,
                            border: Border.all(color: emoji == e ? A2Z.primaryOf(ctx) : A2Z.lineOf(ctx)),
                          ),
                          child: Text(e, style: const TextStyle(fontSize: 16)),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('تراجع')),
            FilledButton.icon(
              icon: const Icon(Icons.save_rounded, size: 17),
              label: Text(category == null ? 'إضافة الفئة' : 'حفظ التعديل'),
              onPressed: () async {
                final r = await app.repo.upsertCategory(
                  parentCategoryId: parentId,
                  ownerId: app.me!.id,
                  storeId: storeId,
                  categoryId: category?.id,
                  sectionId: sectionId,
                  name: nameCtrl.text,
                  emoji: emoji,
                );
                if (!ctx.mounted) return;
                Navigator.pop(ctx);
                toast(ctx, r.message, error: !r.ok);
                if (r.ok) _reload();
              },
            ),
          ],
        ),
      ),
    );
  }

  // ---------- حذف فئة مع تأكيد صريح ----------
  Future<void> _confirmDelete(BuildContext context, ProductCategory c, int productsCount) async {
    final ok = await A2ZDialogs.confirm(
      context,
      title: 'حذف الفئة «${c.name}»؟',
      message: productsCount > 0
          ? 'تحتوي هذه الفئة على $productsCount منتجات. ستُحفظ المنتجات كلها وتصبح بلا فئة — لا يُحذف أي منتج.'
          : 'الفئة لا تحتوي منتجات — حذفها لا يمس شيئاً.',
      confirmLabel: 'حذف الفئة',
      cancelLabel: 'تراجع',
      danger: true,
      icon: Icons.delete_outline_rounded,
    );
    if (!ok) return;
    final app = context.read<AppState>();
    final r = await app.repo.deleteCategory(ownerId: app.me!.id, categoryId: c.id);
    if (!context.mounted) return;
    toast(context, r.message, error: !r.ok);
    if (r.ok) _reload();
  }

  @override
  Widget build(BuildContext context) {
    final effectiveStoreId = _storeId ?? widget.initialStoreId;
    return Scaffold(
      appBar: A2ZAppBar(
        title: 'فئات المنتجات',
        subtitle: 'الفئة تقسيم دقيق داخل القسم: فنايل، قمصان، أكوات…',
        actions: [
          IconButton(
            icon: const Icon(Icons.add_circle_outline_rounded),
            tooltip: 'إضافة فئة',
            onPressed: () async {
              final app = context.read<AppState>();
              final sections = effectiveStoreId != null ? await app.repo.sectionsOfStore(effectiveStoreId) : <StoreSection>[];
              final cats = effectiveStoreId != null ? await app.repo.categoriesOfStore(effectiveStoreId) : <ProductCategory>[];
              if (!context.mounted) return;
              _showCategorySheet(context, sections: sections, categories: cats);
            },
          ),
        ],
      ),
      body: FutureBuilder<List<dynamic>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
            return const LoadingView(label: 'جارٍ تحميل الفئات…');
          }
          if (snap.hasError) {
            return ErrorRetryCard(label: 'تعذر تحميل الفئات', onRetry: _reload);
          }
          final stores = snap.data![0] as List<Store>;
          if (stores.isEmpty) {
            return const EmptyState(icon: '🏪', title: 'لا يوجد متجر بعد', sub: 'سجّل منشأتك التجارية أولاً ثم أنشئ فئاتك');
          }
          final sections = snap.data![1] as List<StoreSection>;
          final categories = snap.data![2] as List<ProductCategory>;
          final products = snap.data![3] as List<Product>;

          // عدد منتجات كل فئة + المنتجات بلا فئة
          final productsInCategory = <int?, int>{};
          for (final p in products) {
            productsInCategory[p.categoryId] = (productsInCategory[p.categoryId] ?? 0) + 1;
          }
          final noCategoryCount = productsInCategory[null] ?? 0;

          // الفلترة بالقسم: تعرض فئات القسم + الفئات العامة
          final visible = categories.where((c) => _sectionFilter == null || c.sectionId == _sectionFilter || c.sectionId == null).toList();

          return Column(
            children: [
              // ---------- محدد المتجر ----------
              if (stores.length > 1)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: DropdownButtonFormField<int>(
                    key: ValueKey('categories-store-$effectiveStoreId'),
                    initialValue: effectiveStoreId,
                    decoration: const InputDecoration(labelText: 'المتجر / الفرع', border: OutlineInputBorder(), isDense: true, prefixIcon: Icon(Icons.storefront_rounded)),
                    items: [for (final s in stores) DropdownMenuItem(value: s.id, child: Text('${s.emoji} ${s.name}', style: const TextStyle(fontSize: 13)))],
                    onChanged: (v) => setState(() {
                      _storeId = v!;
                      _sectionFilter = null;
                      _future = _load();
                    }),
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
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Row(
                  children: [
                    Text('فئات المتجر', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5, color: A2Z.inkOf(context))),
                    const Spacer(),
                    if (noCategoryCount > 0)
                      Text('منتجات بلا فئة: $noCategoryCount', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: A2Z.warnOf(context))),
                  ],
                ),
              ),
              // ---------- قائمة الفئات ----------
              Expanded(
                child: visible.isEmpty
                    ? Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Expanded(
                            child: EmptyState(
                              icon: '🏷️',
                              title: 'لا توجد فئات بعد',
                              sub: 'الفئة تقسيم منتجات القسم — مثال: قسم الملابس فئاته فنايل وقمصان وأكوات',
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 28),
                            child: FilledButton.icon(
                              icon: const Icon(Icons.add_circle_outline_rounded, size: 18),
                              label: const Text('إضافة فئة'),
                              onPressed: () async {
                                final app = context.read<AppState>();
                                final sections2 = effectiveStoreId != null ? await app.repo.sectionsOfStore(effectiveStoreId) : <StoreSection>[];
                                final cats2 = effectiveStoreId != null ? await app.repo.categoriesOfStore(effectiveStoreId) : <ProductCategory>[];
                                if (!context.mounted) return;
                                _showCategorySheet(context, sections: sections2, categories: cats2);
                              },
                            ),
                          ),
                        ],
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                        itemCount: visible.length,
                        itemBuilder: (ctx, i) {
                          final c = visible[i];
                          final count = productsInCategory[c.id] ?? 0;
                          final sectionName = c.sectionId != null ? sections.where((s) => s.id == c.sectionId).firstOrNull?.name : null;
                          return Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            decoration: BoxDecoration(
                              color: A2Z.surfaceOf(ctx),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: c.isActive ? A2Z.lineOf(ctx) : A2Z.warnOf(ctx).withValues(alpha: 0.45)),
                            ),
                            child: ListTile(
                              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                              leading: Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(color: A2Z.primaryOf(ctx).withValues(alpha: 0.08), borderRadius: BorderRadius.circular(12)),
                                alignment: Alignment.center,
                                child: Text(c.emoji, style: const TextStyle(fontSize: 20)),
                              ),
                              title: Text(
                                c.name,
                                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: c.isActive ? A2Z.inkOf(ctx) : A2Z.ink3Of(ctx)),
                              ),
                              subtitle: Text(
                                '${count == 0 ? 'بلا منتجات' : '$count ${count == 1 ? 'منتج' : 'منتجات'}'}'
                                '${sectionName != null ? ' • $sectionName' : ' • عامة'}'
                                ' • ${c.isActive ? 'مفعّلة في الإدخال' : 'ملغاة — مخفية عن الإدخال'}',
                                style: TextStyle(fontSize: 11, color: c.isActive ? A2Z.inkSoftOf(ctx) : A2Z.warnOf(ctx)),
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    icon: Icon(c.isActive ? Icons.toggle_on_rounded : Icons.toggle_off_rounded, size: 24, color: c.isActive ? A2Z.okOf(ctx) : A2Z.ink3Of(ctx)),
                                    tooltip: c.isActive ? 'إلغاء التفعيل — تختفي من شاشة الإدخال' : 'تفعيل — تظهر في شاشة الإدخال',
                                    onPressed: () async {
                                      final app = ctx.read<AppState>();
                                      final r = await app.repo.setCategoryActive(ownerId: app.me!.id, categoryId: c.id, active: !c.isActive);
                                      if (!ctx.mounted) return;
                                      toast(ctx, r.message, error: !r.ok);
                                      if (r.ok) _reload();
                                    },
                                  ),
                                  IconButton(
                                    icon: Icon(Icons.edit_outlined, size: 19, color: A2Z.primaryOf(ctx)),
                                    tooltip: 'تعديل الفئة',
                                    onPressed: () => _showCategorySheet(ctx, category: c, sections: sections, categories: categories),
                                  ),
                                  IconButton(
                                    icon: Icon(Icons.delete_outline_rounded, size: 19, color: A2Z.destructiveOf(ctx)),
                                    tooltip: 'حذف الفئة',
                                    onPressed: () => _confirmDelete(ctx, c, count),
                                  ),
                                ],
                              ),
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
