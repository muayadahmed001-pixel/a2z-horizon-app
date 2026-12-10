// ============================================================
// A2Z HORIZON — خدمة «أقسام إدخال المنتجات» (v16.11)
// طلب العميل 6/12: القسم = طريقة إدخال المنتجات التي تناسب كل الأنشطة،
// والضغط على القسم يفتح منتجاته لإضافتها مباشرة (اسم، صور، فئة، تسعير،
// كمية) — إضافة من كتالوج جاهز أو قسم مخصص، ترتيب بالسحب محفوظ بالقاعدة،
// إخفاء دون حذف المنتجات، وحذف آمن.
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';
import 'food_symbol_view.dart';
import 'merchant_product_wizard.dart';

/// كتالوج أنواع الأقسام الجاهزة — مجموعات من كل الأنشطة.
/// تُعرض كاملة لأي متجر بغضّ النظر عن نشاطه: هذا هو مضمون «قسم ملابس داخل مطعم».
class SectionType {
  final String name;
  final String emoji;
  final String group; // المجموعة العرضية في ورقة الاختيار
  final String kind; // v16.13 نوع نشاط القسم — يحدد سمات الإدخال وحدود الصور
  const SectionType(this.name, this.emoji, this.group, [this.kind = 'GENERIC']);
}

const List<String> kSectionGroups = [
  'مطاعم وكافيهات',
  'بقالة وسوبرماركت',
  'وقود ومحروقات',
  'صيدليات',
  'ملابس وأزياء',
  'جمال وعطور',
  'إلكترونيات وأجهزة',
  'منزل ومكتب',
  'عام',
];

const List<SectionType> kSectionCatalog = [
  // ---------- مطاعم وكافيهات ----------
  SectionType('مشروبات', '🥤', 'مطاعم وكافيهات', kSectionFood),
  SectionType('مقبلات وسلطات', '🥗', 'مطاعم وكافيهات', kSectionFood),
  SectionType('مشاوي ولحوم', '🍢', 'مطاعم وكافيهات', kSectionFood),
  SectionType('وجبات رئيسية', '🍛', 'مطاعم وكافيهات', kSectionFood),
  SectionType('حلويات', '🍰', 'مطاعم وكافيهات', kSectionFood),
  SectionType('مخبوزات ومعجنات', '🥖', 'مطاعم وكافيهات', kSectionFood),
  // ---------- بقالة وسوبرماركت ----------
  SectionType('مواد غذائية', '🛒', 'بقالة وسوبرماركت', kSectionGrocery),
  SectionType('فواكه وخضار', '🍎', 'بقالة وسوبرماركت', kSectionGrocery),
  SectionType('ألبان وأجبان', '🥛', 'بقالة وسوبرماركت', kSectionGrocery),
  SectionType('بقالة ومواد غذائية', '🧺', 'بقالة وسوبرماركت', kSectionGrocery),
  // ---------- وقود ومحروقات (v16.13 — طلب العميل: قسم إدخال وقود) ----------
  SectionType('بنزين 90', '⛽', 'وقود ومحروقات', kSectionFuel),
  SectionType('بنزين 95', '⛽', 'وقود ومحروقات', kSectionFuel),
  SectionType('ديزل وسولار', '🛢️', 'وقود ومحروقات', kSectionFuel),
  SectionType('غاز منزلي', '🔥', 'وقود ومحروقات', kSectionFuel),
  // ---------- صيدليات ----------
  SectionType('أدوية', '💊', 'صيدليات', kSectionPharmacy),
  SectionType('عناية شخصية', '🧴', 'صيدليات', kSectionPharmacy),
  SectionType('مستلزمات طبية', '🩹', 'صيدليات', kSectionPharmacy),
  // ---------- ملابس وأزياء ----------
  SectionType('ملابس وأزياء', '👕', 'ملابس وأزياء', kSectionClothes),
  SectionType('أحذية وحقائب', '👟', 'ملابس وأزياء', kSectionShoes),
  SectionType('إكسسوارات', '💎', 'ملابس وأزياء', kSectionClothes),
  // ---------- جمال وعطور ----------
  SectionType('عطور', '🌸', 'جمال وعطور'),
  SectionType('مستحضرات تجميل', '💄', 'جمال وعطور'),
  // ---------- إلكترونيات وأجهزة ----------
  SectionType('إلكترونيات', '📱', 'إلكترونيات وأجهزة'),
  SectionType('أجهزة وإكسسوارات', '🎧', 'إلكترونيات وأجهزة', kSectionAppliances),
  // ---------- منزل ومكتب ----------
  SectionType('مستلزمات منزلية', '🏠', 'منزل ومكتب'),
  SectionType('أثاث ومفروشات', '🛋️', 'منزل ومكتب', kSectionFurniture),
  // ---------- عام ----------
  SectionType('عام', '📦', 'عام'),
];

/// v16.13 أنواع النشاط المتاحة للقسم المخصص — الاسم بالعربية لكل نوع
const List<(String, String)> kSectionKindChoices = [
  ('عام', kSectionGeneric),
  ('ملابس وأزياء', kSectionClothes),
  ('أحذية وحقائب', kSectionShoes),
  ('أثاث ومفروشات', kSectionFurniture),
  ('أجهزة منزلية', kSectionAppliances),
  ('وقود ومحروقات', kSectionFuel),
  ('مطاعم وكافيهات', kSectionFood),
  ('بقالة وسوبرماركت', kSectionGrocery),
  ('صيدلية', kSectionPharmacy),
];

/// أيقونات مقترحة للقسم المخصص
const List<String> kCustomEmojiOptions = ['📦', '🛍️', '🏪', '🎁', '⚡', '🔧', '🧸', '📚', '🪴', '⚽', '🎮', '🚲'];

class MerchantSectionsView extends StatefulWidget {
  final int? initialStoreId;
  const MerchantSectionsView({super.key, this.initialStoreId});

  @override
  State<MerchantSectionsView> createState() => _MerchantSectionsViewState();
}

class _MerchantSectionsViewState extends State<MerchantSectionsView> {
  int? _storeId;

  List<Store> _storesOf(List<dynamic> data) => (data[0] as List<Store>);
  List<StoreSection> _sectionsOf(List<dynamic> data) => (data[1] as List<StoreSection>);
  List<Product> _productsOf(List<dynamic> data) => (data[2] as List<Product>);

  Future<void> _reload() async => context.read<AppState>().bump();

  // ---------- إضافة قسم: كتالوج كامل للجميع + قسم مخصص ----------
  void _showAddSectionSheet(BuildContext context, List<Store> stores) {
    final app = context.read<AppState>();
    if (stores.isEmpty) {
      toast(context, 'لا يوجد متجر مسجل باسمك بعد — سجّل منشأتك أولاً', error: true);
      return;
    }
    int selectedStoreId = _storeId ?? widget.initialStoreId ?? stores.first.id;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.82,
          maxChildSize: 0.95,
          builder: (ctx, scrollCtrl) => Column(
            children: [
              const SizedBox(height: 10),
              Container(width: 48, height: 5, decoration: BoxDecoration(color: A2Z.lineOf(ctx), borderRadius: BorderRadius.circular(10))),
              const SizedBox(height: 14),
              Text('إضافة قسم جديد', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17, color: A2Z.inkOf(ctx))),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                child: Text(
                  'اختر من الأنواع الجاهزة أو اصنع قسماً باسمك — أي متجر يستطيع فتح أي قسم: مطعم يفتح ملابس بنقرة',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11.5, color: A2Z.inkSoftOf(ctx)),
                ),
              ),
              if (stores.length > 1)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: DropdownButtonFormField<int>(
                    key: ValueKey('add-sheet-store-$selectedStoreId'),
                    initialValue: selectedStoreId,
                    decoration: const InputDecoration(labelText: 'المتجر / الفرع', border: OutlineInputBorder(), isDense: true),
                    items: [for (final s in stores) DropdownMenuItem(value: s.id, child: Text('${s.emoji} ${s.name}', style: const TextStyle(fontSize: 13)))],
                    onChanged: (v) => setSheet(() => selectedStoreId = v!),
                  ),
                ),
              Expanded(
                child: ListView(
                  controller: scrollCtrl,
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  children: [
                    for (final group in kSectionGroups) ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Text(group, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5, color: A2Z.primaryOf(ctx))),
                      ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final t in kSectionCatalog.where((t) => t.group == group))
                            ActionChip(
                              avatar: Text(t.emoji, style: const TextStyle(fontSize: 16)),
                              label: Text(t.name, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: A2Z.inkOf(ctx))),
                              onPressed: () async {
                                Navigator.pop(ctx);
                                // v16.13: نوع النشاط يُحفظ مع القسم — يحدد السمات وحدود الصور
                                final r = await app.repo.upsertSection(ownerId: app.me!.id, storeId: selectedStoreId, name: t.name, emoji: t.emoji, kind: t.kind);
                                if (!ctx.mounted) return;
                                toast(ctx, r.message, error: !r.ok);
                                await _reload();
                              },
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 10),
                    // ---------- قسم مخصص باسم التاجر ----------
                    _CustomSectionCard(
                      storeId: selectedStoreId,
                      onDone: (msg, ok) async {
                        if (ctx.mounted) {
                          Navigator.pop(ctx);
                          toast(ctx, msg, error: !ok);
                        }
                        await _reload();
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------- تعديل قسم (الاسم والأيقونة) ----------
  void _showEditSectionSheet(BuildContext context, StoreSection s) {
    final app = context.read<AppState>();
    final nameCtrl = TextEditingController(text: s.name);
    String emoji = s.emoji;
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              Text(s.emoji, style: const TextStyle(fontSize: 20)),
              const SizedBox(width: 8),
              const Expanded(child: Text('تعديل القسم', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16))),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: nameCtrl,
                maxLength: 40,
                decoration: const InputDecoration(labelText: 'اسم القسم', border: OutlineInputBorder(), counterText: ''),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final e in kCustomEmojiOptions)
                    ChoiceChip(
                      label: Text(e, style: const TextStyle(fontSize: 15)),
                      selected: emoji == e,
                      onSelected: (_) => setDialog(() => emoji = e),
                    ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('تراجع')),
            FilledButton(
              onPressed: () async {
                final r = await app.repo.upsertSection(ownerId: app.me!.id, storeId: s.storeId, sectionId: s.id, name: nameCtrl.text, emoji: emoji);
                if (!ctx.mounted) return;
                Navigator.pop(ctx);
                toast(ctx, r.message, error: !r.ok);
                await _reload();
              },
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
  }

  // ---------- حذف قسم مع تأكيد صريح (منتجات تبقى محفوظة) ----------
  Future<void> _confirmDelete(BuildContext context, StoreSection s, int productsCount) async {
    final ok = await A2ZDialogs.confirm(
      context,
      title: 'حذف القسم «${s.name}»؟',
      message: productsCount > 0
          ? 'يحتوي هذا القسم على $productsCount ${productsCount == 1 ? 'منتج' : 'منتجات'}. ستُحفظ المنتجات كلها وتنقل إلى «بلا قسم» — لا يُحذف أي منتج.'
          : 'القسم فارغ ولا يحتوي منتجات — حذفه لا يمس شيئاً.',
      confirmLabel: 'حذف القسم',
      cancelLabel: 'تراجع',
      danger: true,
      icon: Icons.delete_outline_rounded,
    );
    if (!ok) return;
    final app = context.read<AppState>();
    final r = await app.repo.deleteSection(ownerId: app.me!.id, sectionId: s.id);
    if (!context.mounted) return;
    toast(context, r.message, error: !r.ok);
    await _reload();
  }

  // ---------- ترتيب بالسحب — حفظ فوري في القاعدة ----------
  Future<void> _onReorder(List<StoreSection> sections, int oldIndex, int newIndex) async {
    final app = context.read<AppState>();
    setState(() {
      if (newIndex > oldIndex) newIndex -= 1;
      final moved = sections.removeAt(oldIndex);
      sections.insert(newIndex, moved);
    });
    await app.repo.reorderSections(_storeId ?? widget.initialStoreId ?? 0, sections.map((s) => s.id).toList());
    if (!mounted) return;
    toast(context, 'حُفظ ترتيب الأقسام — سيبقى ثابتاً للعملاء بعد كل فتح ✓');
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final effectiveStoreId = _storeId ?? widget.initialStoreId;
    return Scaffold(
      appBar: A2ZAppBar(
        title: 'أقسام إدخال المنتجات',
        subtitle: 'القسم طريقة إدخال تناسب نشاطك — اضغط القسم وأضف منتجاته',
        actions: [
          IconButton(icon: const Icon(Icons.add_circle_outline_rounded), tooltip: 'إضافة قسم', onPressed: () async {
            final stores = await app.repo.myStores(app.me!.id);
            if (!context.mounted) return;
            _showAddSectionSheet(context, stores);
          }),
        ],
      ),
      body: FutureBuilder<List<dynamic>>(
        future: Future.wait([
          app.repo.myStores(app.me!.id),
          if (effectiveStoreId != null) app.repo.sectionsOfStore(effectiveStoreId) else Future.value(<StoreSection>[]),
          if (effectiveStoreId != null) app.repo.products(effectiveStoreId, onlyActive: false) else Future.value(<Product>[]),
        ]),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
            return const LoadingView(label: 'جارٍ تحميل الأقسام…');
          }
          if (snap.hasError) {
            return ErrorRetryCard(label: 'تعذر تحميل الأقسام', onRetry: () => context.read<AppState>().bump());
          }
          final stores = _storesOf(snap.data!);
          if (stores.isEmpty) {
            return const EmptyState(icon: '🏪', title: 'لا يوجد متجر بعد', sub: 'سجّل منشأتك التجارية أولاً ثم أنشئ أقسامك');
          }
          final sections = _sectionsOf(snap.data!);
          final products = _productsOf(snap.data!);
          final productsInSection = <int?, int>{};
          for (final p in products) {
            productsInSection[p.sectionId] = (productsInSection[p.sectionId] ?? 0) + 1;
          }
          final noSectionCount = productsInSection[null] ?? 0;

          return Column(
            children: [
              // ---------- محدد المتجر ----------
              if (stores.length > 1)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: DropdownButtonFormField<int>(
                    key: ValueKey('sections-store-$effectiveStoreId'),
                    initialValue: effectiveStoreId,
                    decoration: const InputDecoration(labelText: 'المتجر / الفرع', border: OutlineInputBorder(), isDense: true, prefixIcon: Icon(Icons.storefront_rounded)),
                    items: [for (final s in stores) DropdownMenuItem(value: s.id, child: Text('${s.emoji} ${s.name}', style: const TextStyle(fontSize: 13)))],
                    onChanged: (v) => setState(() => _storeId = v!),
                  ),
                ),
              // ---------- ترويسة الشرح ----------
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: A2Z.primaryOf(context).withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: A2Z.primaryOf(context).withValues(alpha: 0.18)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.category_rounded, color: A2Z.primaryOf(context), size: 22),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'اسحب القسم لإعادة ترتيبه — الترتيب يُحفظ ويظهر للعملاء كما رتبته. الإخفاء يبقي المنتجات ويخفي القسم فقط.',
                          style: TextStyle(fontSize: 11.5, height: 1.5, color: A2Z.inkSoftOf(context)),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Row(
                  children: [
                    Text('أقسام ${stores.firstWhere((s) => s.id == effectiveStoreId, orElse: () => stores.first).name}', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5, color: A2Z.inkOf(context))),
                    const Spacer(),
                    if (noSectionCount > 0)
                      Text('منتجات بلا قسم: $noSectionCount', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: A2Z.warnOf(context))),
                  ],
                ),
              ),
              // ---------- قائمة الأقسام القابلة للسحب ----------
              Expanded(
                child: sections.isEmpty
                    ? Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Expanded(
                            child: EmptyState(
                              icon: '🗂️',
                              title: 'لا توجد أقسام بعد',
                              sub: 'أضف أول قسم — مثلاً مطعم يضيف «ملابس وأزياء» بكل سهولة',
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 28),
                            child: FilledButton.icon(
                              icon: const Icon(Icons.add_circle_outline_rounded, size: 18),
                              label: const Text('إضافة قسم'),
                              onPressed: () => _showAddSectionSheet(context, stores),
                            ),
                          ),
                        ],
                      )
                    : ReorderableListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                        buildDefaultDragHandles: false,
                        itemCount: sections.length,
                        onReorder: (oldI, newI) => _onReorder(sections, oldI, newI),
                        itemBuilder: (ctx, i) {
                          final s = sections[i];
                          final count = productsInSection[s.id] ?? 0;
                          return Container(
                            key: ValueKey('section-${s.id}'),
                            margin: const EdgeInsets.only(bottom: 10),
                            decoration: BoxDecoration(
                              color: A2Z.surfaceOf(ctx),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: s.isActive ? A2Z.lineOf(ctx) : A2Z.warnOf(ctx).withValues(alpha: 0.45)),
                              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 8, offset: const Offset(0, 2))],
                            ),
                            // إصلاح عرض الصف (لقطة العميل 6/12): ListTile كان يضغط
                            // العنوان لحرف واحد عمودي عند اتساع أزرار trailing على
                            // الشاشات الضيقة — تخطيط صريح: النص داخل Expanded مضمون،
                            // والأزرار الأربعة مضغوطة 34px بلا اختناق للنص
                            child: InkWell(
                              borderRadius: BorderRadius.circular(16),
                              // الضغط على القسم يفتح منتجاته — الإدخال يبدأ من القسم نفسه
                              onTap: () => _openSectionProducts(ctx, s),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                child: Row(
                                  children: [
                                    ReorderableDragStartListener(
                                      index: i,
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(Icons.drag_indicator_rounded, size: 20, color: A2Z.ink3Of(ctx)),
                                          const SizedBox(width: 4),
                                          Container(
                                            width: 40,
                                            height: 40,
                                            decoration: BoxDecoration(
                                              color: A2Z.primaryOf(ctx).withValues(alpha: 0.08),
                                              borderRadius: BorderRadius.circular(12),
                                            ),
                                            alignment: Alignment.center,
                                            child: Text(s.emoji, style: const TextStyle(fontSize: 20)),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            s.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: s.isActive ? A2Z.inkOf(ctx) : A2Z.ink3Of(ctx)),
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            s.isActive ? '$count ${count == 1 ? 'منتج' : count == 2 ? 'منتجان' : 'منتجات'} • اضغط لإضافة منتجات القسم' : 'مخفي عن العملاء — $count ${count == 1 ? 'منتج' : 'منتجات'} محفوظة',
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(fontSize: 10.5, color: s.isActive ? A2Z.inkSoftOf(ctx) : A2Z.warnOf(ctx)),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    // أزرار القسم الأربعة — قيود مضغوطة ثابتة (34px) حتى
                                    // لا تسرق عرض العنوان على الشاشات الضيقة
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        _sectionActionIcon(
                                          ctx,
                                          icon: Icons.add_shopping_cart_outlined,
                                          color: A2Z.primaryOf(ctx),
                                          tooltip: 'إضافة منتج في هذا القسم',
                                          onPressed: () => _openSectionProducts(ctx, s, addNew: true),
                                        ),
                                        _sectionActionIcon(
                                          ctx,
                                          icon: s.isActive ? Icons.visibility_rounded : Icons.visibility_off_rounded,
                                          color: s.isActive ? A2Z.okOf(ctx) : A2Z.warnOf(ctx),
                                          tooltip: s.isActive ? 'إخفاء عن العملاء' : 'إظهار للعملاء',
                                          onPressed: () async {
                                            final r = await app.repo.setSectionActive(ownerId: app.me!.id, sectionId: s.id, active: !s.isActive);
                                            if (!ctx.mounted) return;
                                            toast(ctx, r.message, error: !r.ok);
                                            await _reload();
                                          },
                                        ),
                                        _sectionActionIcon(
                                          ctx,
                                          icon: Icons.edit_outlined,
                                          color: A2Z.primaryOf(ctx),
                                          tooltip: 'تعديل الاسم والأيقونة',
                                          onPressed: () => _showEditSectionSheet(ctx, s),
                                        ),
                                        _sectionActionIcon(
                                          ctx,
                                          icon: Icons.delete_outline_rounded,
                                          color: A2Z.destructiveOf(ctx),
                                          tooltip: 'حذف القسم',
                                          onPressed: () => _confirmDelete(ctx, s, count),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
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

  // ---------- زر قسم مضغوط ثابت العرض — لا يسرق عرض العنوان ----------
  Widget _sectionActionIcon(BuildContext ctx, {required IconData icon, required Color color, required String tooltip, required VoidCallback onPressed}) {
    return IconButton(
      icon: Icon(icon, size: 18, color: color),
      tooltip: tooltip,
      onPressed: onPressed,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 34, height: 34),
      visualDensity: VisualDensity.compact,
    );
  }

  // ---------- فتح منتجات القسم: عرض + إضافة منتج في القسم مباشرة ----------
  void _openSectionProducts(BuildContext context, StoreSection s, {bool addNew = false}) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => SectionProductsPage(section: s, openAddOnStart: addNew)),
    );
  }
}

/// بطاقة إنشاء قسم مخصص داخل ورقة الإضافة — اسم حر + أيقونة مقترحة
class _CustomSectionCard extends StatefulWidget {
  final int storeId;
  final void Function(String msg, bool ok) onDone;
  const _CustomSectionCard({required this.storeId, required this.onDone});

  @override
  State<_CustomSectionCard> createState() => _CustomSectionCardState();
}

class _CustomSectionCardState extends State<_CustomSectionCard> {
  final _nameCtrl = TextEditingController();
  String _emoji = '🛍️';
  String _kind = 'GENERIC'; // v16.13 نوع نشاط القسم المخصص

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: A2Z.lineOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('قسم باسمك الخاص', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.inkOf(context))),
          const SizedBox(height: 10),
          TextField(
            controller: _nameCtrl,
            maxLength: 40,
            decoration: const InputDecoration(labelText: 'اسم القسم المخصص', border: OutlineInputBorder(), isDense: true, counterText: '', hintText: 'مثال: قسم العطور الفاخرة'),
          ),
          const SizedBox(height: 8),
          // v16.13: نوع النشاط — يحدد سمات الإدخال وحدود الصور تلقائياً
          Text('نوع النشاط — يحدد السمات (مقاسات/أبعاد/قدرة) وحدود الصور تلقائياً', style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context))),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final (label, kind) in kSectionKindChoices)
                ChoiceChip(
                  label: Text(label, style: TextStyle(fontSize: 11, fontWeight: _kind == kind ? FontWeight.w900 : FontWeight.w600)),
                  selected: _kind == kind,
                  onSelected: (_) => setState(() => _kind = kind),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final e in kCustomEmojiOptions)
                ChoiceChip(
                  label: Text(e, style: const TextStyle(fontSize: 15)),
                  selected: _emoji == e,
                  onSelected: (_) => setState(() => _emoji = e),
                ),
            ],
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('إنشاء القسم المخصص'),
            onPressed: () async {
              final r = await app.repo.upsertSection(ownerId: app.me!.id, storeId: widget.storeId, name: _nameCtrl.text, emoji: _emoji, kind: _kind);
              widget.onDone(r.message, r.ok);
            },
          ),
        ],
      ),
    );
  }
}

// ============================================================
// صفحة منتجات القسم — طلب العميل: «مفروض أضغط على القسم وأضيف منتجات
// القسم: اسم المنتج، صورة أو صور، المقاسات، الرقم التسلسلي، سعر
// التكلفة والكمية المتاحة» — من هنا يبدأ معالج الإدخال المخصص للقسم.
// ============================================================
class SectionProductsPage extends StatefulWidget {
  final StoreSection section;
  final bool openAddOnStart;
  const SectionProductsPage({super.key, required this.section, this.openAddOnStart = false});

  @override
  State<SectionProductsPage> createState() => _SectionProductsPageState();
}

class _SectionProductsPageState extends State<SectionProductsPage> {
  String _search = '';
  bool _handledStartAdd = false;

  Future<List<Product>> _load() async {
    final app = context.read<AppState>();
    return app.repo.productsBySection(widget.section.storeId, widget.section.id);
  }

  void _openWizard({Product? product, int initialStep = 0}) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => MerchantProductWizard(storeId: widget.section.storeId, presetSectionId: widget.section.id, product: product, initialStep: initialStep),
      ),
    );
    if (mounted) setState(() {});
  }

  /// v16.16.2 — إضافة منتج حسب نوع نشاط القسم (الاتفاق 10/12):
  /// القسم الغذائي 🍔 → تدفق رمز الطعام الثلاثي (بيانات ← كميات وفئات ← تسعير)
  /// بنفس القسم المحدد، وغيره → المعالج الرسمي رباعي الخطوات
  bool get _isFoodSection => widget.section.kind == 'FOOD';

  void _openAdd() async {
    if (_isFoodSection) {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => FoodSymbolView(initialStoreId: widget.section.storeId, presetSectionId: widget.section.id),
        ),
      );
      if (mounted) setState(() {});
      return;
    }
    _openWizard();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.openAddOnStart && !_handledStartAdd && mounted) {
      // إضافة منتج مباشرة عند فتح الصفحة من زر «+» داخل القسم — مرة واحدة فقط
      _handledStartAdd = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openAdd();
      });
    }
    final app = context.watch<AppState>();
    return Scaffold(
      appBar: A2ZAppBar(
        title: '${widget.section.emoji} منتجات ${widget.section.name}',
        subtitle: _isFoodSection
            ? 'القسم الغذائي 🍔 — الإدخال الثلاثي: بيانات المنتج ← الكميات والفئات ← التسعير'
            : 'القسم = طريقة إدخال — أضف منتجات هذا القسم بمعالج 4 خطوات',
        actions: [
          IconButton(
            icon: const Icon(Icons.add_circle_outline_rounded),
            tooltip: 'إضافة منتج في هذا القسم',
            onPressed: () => _openAdd(),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'section-products-fab-${widget.section.id}',
        icon: const Icon(Icons.add_rounded),
        label: const Text('إضافة منتج في هذا القسم', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5)),
        onPressed: () => _openAdd(),
      ),
      body: FutureBuilder<List<Product>>(
        future: _load(),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
            return const LoadingView(label: 'جارٍ تحميل منتجات القسم…');
          }
          final products = (snap.data ?? <Product>[]).where((p) {
            if (_search.trim().isEmpty) return true;
            final q = _search.trim().toLowerCase();
            return p.displayName.toLowerCase().contains(q) || p.barcode.contains(q);
          }).toList();
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: TextField(
                  onChanged: (v) => setState(() => _search = v),
                  decoration: const InputDecoration(
                    labelText: 'بحث بالاسم أو الرقم التسلسلي',
                    prefixIcon: Icon(Icons.search_rounded),
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Text('${products.length} ${products.length == 1 ? 'منتج' : 'منتجات'} في «${widget.section.name}»', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: A2Z.ink3Of(context))),
                ),
              ),
              Expanded(
                child: products.isEmpty
                    ? EmptyState(
                        icon: '🛒',
                        title: 'لا توجد منتجات في هذا القسم بعد',
                        sub: 'اضغط «إضافة منتج في هذا القسم» — أدخل الاسم والصور ثم التسعير ثم الكمية',
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 90),
                        itemCount: products.length,
                        itemBuilder: (ctx, i) {
                          final p = products[i];
                          return _SectionProductCard(
                            product: p,
                            onOpen: () => _openWizard(product: p, initialStep: 0),
                            onActions: () async {
                              await showProductActionsSheet(context, p, onChanged: () {
                                if (mounted) setState(() {});
                                app.bump();
                              });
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

/// بطاقة منتج داخل القسم — صورة ملتقطة أو رمز، الاسم مع الحجم، التسعير، والتوفر
class _SectionProductCard extends StatelessWidget {
  final Product product;
  final VoidCallback onOpen;
  final VoidCallback onActions;
  const _SectionProductCard({required this.product, required this.onOpen, required this.onActions});

  @override
  Widget build(BuildContext context) {
    final p = product;
    final hasImg = p.displayImage.startsWith('data:') || p.displayImage.startsWith('http');
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: p.active == 1 ? A2Z.lineOf(context) : A2Z.warnOf(context).withValues(alpha: 0.4)),
      ),
      child: ListTile(
        onTap: onOpen,
        onLongPress: onActions,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        leading: hasImg
            ? ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(width: 48, height: 48, child: ProductImage.memory(p.displayImage)),
              )
            : Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(color: A2Z.primaryOf(context).withValues(alpha: 0.08), borderRadius: BorderRadius.circular(12)),
                alignment: Alignment.center,
                child: Text(p.emoji, style: const TextStyle(fontSize: 22)),
              ),
        title: Text(
          p.displayName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5, color: p.active == 1 ? A2Z.inkOf(context) : A2Z.ink3Of(context)),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 3),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                p.isTimeBased
                    ? 'خدمة — حجز موعد بالوقت'
                    : p.isOnDemand
                        ? 'متوفر عند الطلب'
                        : '${p.stockTypeLabel}: ${p.stepsLabel(p.stock)}',
                style: TextStyle(fontSize: 10.5, color: p.isOutOfStock ? A2Z.destructiveOf(context) : A2Z.inkSoftOf(context)),
              ),
              const SizedBox(height: 3),
              Wrap(
                spacing: 6,
                runSpacing: 3,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text('${Money.fmt(p.advertisedUnitPrice)} ر.ي', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, color: Color(0xFF0D47A1))),
                  if (p.hasWholesale) Text('جملة ≥${p.minWholesaleUnitsText}', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: A2Z.okOf(context))),
                  if (p.hasSpecialPrice) Text('سعر خاص ✓', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: A2Z.warnOf(context))),
                  if (p.isOutOfStock) Text('انتهت الكمية - غير متوفر اليوم', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, color: A2Z.destructiveOf(context))),
                ],
              ),
            ],
          ),
        ),
        trailing: IconButton(
          icon: Icon(Icons.more_vert_rounded, size: 20, color: A2Z.ink3Of(context)),
          tooltip: 'أزرار التعديل الثلاثة',
          onPressed: onActions,
        ),
      ),
    );
  }
}
