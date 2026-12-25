// ============================================================
// A2Z HORIZON — الأقسام والفئات الخادمية للتاجر
// تغطي: sections-list/save/delete/reorder و category-list/save/
// toggle/delete — كل الكتابة بحدود الخادم (منع تكرار الأسماء…).
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme.dart';
import '../../data/api/merchant_api.dart';
import '../../state/app_state.dart';
import '../common/server_ui_kit.dart';
import '../common/widgets.dart' show StatusChip;
import '../customer/server_market_view.dart' show serverSelect;
import 'server_merchant_shared.dart';

class MerchantCategoriesView extends StatefulWidget {
  const MerchantCategoriesView({super.key, this.initialStoreId});
  final String? initialStoreId;

  @override
  State<MerchantCategoriesView> createState() => _MerchantCategoriesViewState();
}

class _MerchantCategoriesViewState extends State<MerchantCategoriesView>
    with MerchantServerScreenState {
  final api = MerchantApi.instance;
  List<ServerStoreRow> stores = [];
  ServerStoreRow? store;
  String tab = 'sections'; // sections | categories

  List<Map<String, dynamic>> sections = [], categories = [];
  String? categorySectionFilter; // null = الكل

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => run(load));
  }

  Future<void> load() async {
    final res = await api.myStores();
    if (!sessionValid) return;
    setState(() => stores = merchantStoresOf(res));
    final target = stores.any((s) => s.id == (store?.id ?? widget.initialStoreId))
        ? (store?.id ?? widget.initialStoreId)
        : (stores.isEmpty ? null : stores.first.id);
    store = stores.isEmpty ? null : stores.firstWhere((s) => s.id == target, orElse: () => stores.first);
    if (store != null) await fetchTab();
  }

  Future<void> selectStore(ServerStoreRow? s) async {
    if (s == null || busy) return;
    setState(() {
      store = s;
      sections = [];
      categories = [];
      categorySectionFilter = null;
    });
    await run(fetchTab);
  }

  Future<void> fetchTab() async {
    if (store == null) return;
    if (tab == 'sections') {
      final res = await api.sectionsList(store!.id);
      if (sessionValid) setState(() => sections = serverRows(res['sections']));
    } else {
      final res = await api.categoryList(store!.id, sectionId: categorySectionFilter);
      if (sessionValid) setState(() => categories = serverRows(res['categories']));
    }
  }

  // ===================== أقسام =====================
  Future<void> _editSection([Map<String, dynamic>? section]) async {
    if (store == null) return;
    final name = TextEditingController(text: section == null ? '' : serverText(section, 'name'));
    final emoji = TextEditingController(text: section == null ? '📦' : serverText(section, 'emoji'));
    final isActive = section == null || section['isActive'] == true;
    final id = await showDialog<String>(
      context: context,
      builder: (ctx) => _SectionDialog(
        name: name,
        emoji: emoji,
        isActive: isActive,
        isEdit: section != null,
        productsCount: section == null ? null : serverInt(section['productsCount']),
      ),
    );
    final nameValue = name.text.trim();
    final emojiValue = emoji.text.trim();
    name.dispose();
    emoji.dispose();
    if (id == null || !mounted) return;
    await run(() async {
      if (id == 'delete') {
        await api.sectionDelete(serverText(section!, 'id'));
      } else {
        await api.sectionSave(
          storeId: store!.id,
          name: nameValue,
          emoji: emojiValue.isEmpty ? '📦' : emojiValue,
          isActive: isActive,
          id: section == null ? null : serverText(section, 'id'),
          idempotencyKey: MerchantApi.newKey(),
        );
      }
      await fetchTab();
    });
  }

  Future<void> _moveSection(int oldIndex, int newIndex) async {
    if (store == null || sections.isEmpty) return;
    final list = [...sections];
    if (newIndex > oldIndex) newIndex -= 1;
    final item = list.removeAt(oldIndex);
    list.insert(newIndex, item);
    final ids = list.map((s) => serverText(s, 'id')).toList();
    setState(() => sections = list);
    await run(() async {
      await api.sectionReorder(store!.id, ids);
      await fetchTab();
    });
  }

  // ===================== فئات =====================
  Future<void> _editCategory([Map<String, dynamic>? category]) async {
    if (store == null) return;
    final parentChoices = <String, String>{};
    for (final c in categories.where((c) => serverText(c, 'parentCategoryId').isEmpty)) {
      parentChoices[serverText(c, 'id')] = serverText(c, 'name');
    }
    if (category != null) {
      parentChoices.remove(serverText(category, 'id'));
    }
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => _CategoryDialog(
        sections: sections,
        sectionId: category == null ? null : serverText(category, 'sectionId'),
        parentChoices: parentChoices,
        parentId: category == null ? null : serverText(category, 'parentCategoryId'),
        name: category == null ? '' : serverText(category, 'name'),
        emoji: category == null ? '🏷️' : serverText(category, 'emoji'),
      ),
    );
    if (result == null || !mounted) return;
    await run(() async {
      if (result['delete'] == true) {
        await api.categoryDelete(serverText(category!, 'id'));
      } else {
        await api.categorySave(
          storeId: store!.id,
          name: result['name'] as String,
          emoji: result['emoji'] as String?,
          sectionId: result['sectionId'] as String?,
          parentCategoryId: result['parentCategoryId'] as String?,
          id: category == null ? null : serverText(category, 'id'),
          idempotencyKey: MerchantApi.newKey(),
        );
      }
      await fetchTab();
    });
  }

  Future<void> _toggleCategory(Map<String, dynamic> category) async {
    await run(() async {
      await api.categoryToggle(serverText(category, 'id'));
      await fetchTab();
    });
  }

  @override
  Widget build(BuildContext context) {
    if (context.watch<AppState>().me?.id == null) {
      return const Scaffold(body: Center(child: Text('انتهت جلسة الحساب')));
    }
    return ServerPage(
      title: 'الأقسام والفئات',
      actions: [
        IconButton(
          tooltip: 'تحديث',
          onPressed: busy ? null : () => run(load),
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
      floatingActionButton: store != null
          ? FloatingActionButton.extended(
              onPressed: busy ? null : () => tab == 'sections' ? _editSection() : _editCategory(),
              icon: const Icon(Icons.add_rounded),
              label: Text(tab == 'sections' ? 'قسم جديد' : 'فئة جديدة', style: const TextStyle(fontWeight: FontWeight.w900)),
            )
          : null,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              children: [
                if (busy) const LinearProgressIndicator(),
                if (error != null) ServerNotice(message: error!),
                MerchantStorePicker(stores: stores, selected: store?.id, onChanged: selectStore),
                const SizedBox(height: 12),
                serverSelect(
                  context,
                  'التبويب',
                  tab,
                  const {'sections': 'أقسام المتجر', 'categories': 'فئات المنتجات'},
                  busy ? null : (v) => run(() async {
                        if (v == null) return;
                        setState(() => tab = v);
                        await fetchTab();
                      }),
                  Icons.dashboard_outlined,
                ),
                const SizedBox(height: 14),
                if (store != null) ...(tab == 'sections' ? _sectionsBody() : _categoriesBody()),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _sectionsBody() {
    return [
      const ServerSectionHeader(
        title: 'أقسام متجري',
        icon: Icons.dashboard_rounded,
        subtitle: 'ترتيب القائمة كما يراه الزبون — اسحب لإعادة الترتيب',
      ),
      const SizedBox(height: 6),
      if (sections.isEmpty && !busy)
        const ServerEmpty(title: 'لا توجد أقسام بعد', icon: Icons.dashboard_outlined),
      ReorderableListView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        buildDefaultDragHandles: sections.length > 1,
        itemCount: sections.length,
        onReorder: _moveSection,
        itemBuilder: (context, i) {
          final s = sections[i];
          return Padding(
            key: ValueKey(serverText(s, 'id')),
            padding: const EdgeInsets.only(bottom: 10),
            child: ServerCard(
              margin: EdgeInsets.zero,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Text('${s['emoji'] ?? '📦'} ', style: const TextStyle(fontSize: 18)),
                    Expanded(
                      child: Text(
                        serverText(s, 'name'),
                        style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: A2Z.inkOf(context)),
                      ),
                    ),
                    StatusChip(s['isActive'] == true ? 'مفعل' : 'موقوف', tone: s['isActive'] == true ? 'ok' : 'mute', small: true),
                  ]),
                  const SizedBox(height: 6),
                  ServerInfoRow(label: 'عدد المنتجات', value: '${serverInt(s['productsCount'])}', icon: Icons.inventory_2_outlined),
                  ServerInfoRow(label: 'الترتيب', value: '${serverInt(s['sortIndex'])}', icon: Icons.format_list_numbered_rounded),
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(
                      child: ServerSecondaryButton(label: 'تعديل', icon: Icons.edit_outlined, onPressed: busy ? null : () => _editSection(s)),
                    ),
                    if (serverInt(s['productsCount']) == 0) ...[
                      const SizedBox(width: 8),
                      Expanded(
                        child: ServerSecondaryButton(label: 'حذف', icon: Icons.delete_outline_rounded, onPressed: busy ? null : () => _editSection(s)),
                      ),
                    ],
                  ]),
                ],
              ),
            ),
          );
        },
      ),
    ];
  }

  List<Widget> _categoriesBody() {
    final sectionChoices = <String, String>{
      for (final s in sections) serverText(s, 'id'): '${s['emoji']} ${serverText(s, 'name')}',
    };
    return [
      const ServerSectionHeader(
        title: 'فئات المنتجات',
        icon: Icons.label_rounded,
        subtitle: 'فئة = تقسيم دقيق لمنتجات القسم — فئة فرعية بمستوى واحد',
      ),
      const SizedBox(height: 6),
      if (sectionChoices.isNotEmpty)
        serverSelect(
          context,
          'تصفية بالقسم',
          categorySectionFilter,
          {'__all': 'كل الأقسام', ...sectionChoices},
          busy ? null : (v) => run(() async {
                setState(() => categorySectionFilter = v == '__all' ? null : v);
                await fetchTab();
              }),
          Icons.filter_alt_outlined,
        ),
      const SizedBox(height: 6),
      if (categories.isEmpty && !busy)
        const ServerEmpty(title: 'لا توجد فئات بعد', icon: Icons.label_outline_rounded),
      ...categories.map((c) {
        final parentId = serverText(c, 'parentCategoryId');
        final parentName = parentId.isEmpty ? '' : categories.where((x) => serverText(x, 'id') == parentId).map((x) => serverText(x, 'name')).firstWhereDisplay();
        return ServerCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Text('${c['emoji'] ?? '🏷️'} ', style: const TextStyle(fontSize: 18)),
                Expanded(
                  child: Text(
                    serverText(c, 'name'),
                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: A2Z.inkOf(context)),
                  ),
                ),
                StatusChip(c['isActive'] == true ? 'مفعل' : 'موقوف', tone: c['isActive'] == true ? 'ok' : 'mute', small: true),
              ]),
              const SizedBox(height: 6),
              if (parentName.isNotEmpty) ServerInfoRow(label: 'تابعة لـ', value: parentName, icon: Icons.subdirectory_arrow_right_rounded),
              ServerInfoRow(
                label: 'القسم',
                value: serverText(c, 'sectionId').isEmpty
                    ? 'بلا قسم'
                    : sections.where((s) => serverText(s, 'id') == serverText(c, 'sectionId')).map((s) => serverText(s, 'name')).firstWhereDisplay(),
                icon: Icons.dashboard_outlined,
              ),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(
                  child: ServerSecondaryButton(
                    label: c['isActive'] == true ? 'تعطيل' : 'تفعيل',
                    icon: Icons.toggle_off_outlined,
                    onPressed: busy ? null : () => _toggleCategory(c),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(child: ServerSecondaryButton(label: 'تعديل/حذف', icon: Icons.edit_outlined, onPressed: busy ? null : () => _editCategory(c))),
              ]),
            ],
          ),
        );
      }),
    ];
  }
}

extension _FirstDisplay on Iterable<String> {
  String firstWhereDisplay() => isEmpty ? '' : first;
}

// ===================== حوار القسم =====================
class _SectionDialog extends StatefulWidget {
  const _SectionDialog({
    required this.name,
    required this.emoji,
    required this.isActive,
    required this.isEdit,
    this.productsCount,
  });
  final TextEditingController name, emoji;
  final bool isActive, isEdit;
  final int? productsCount;

  @override
  State<_SectionDialog> createState() => _SectionDialogState();
}

class _SectionDialogState extends State<_SectionDialog> {
  late bool active = widget.isActive;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.xl)),
      title: Text(widget.isEdit ? 'تعديل القسم' : 'قسم جديد', style: const TextStyle(fontWeight: FontWeight.w900)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(controller: widget.name, decoration: const InputDecoration(labelText: 'اسم القسم (2-40 حرفاً)', prefixIcon: Icon(Icons.dashboard_outlined))),
          const SizedBox(height: 10),
          TextField(controller: widget.emoji, decoration: const InputDecoration(labelText: 'رمز تعبيري (اختياري)', prefixIcon: Icon(Icons.emoji_emotions_outlined))),
          const SizedBox(height: 10),
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text('القسم مفعل', style: TextStyle(fontSize: 13)),
            value: active,
            onChanged: (v) => setState(() => active = v),
          ),
          if (widget.isEdit && (widget.productsCount ?? 0) == 0)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text('القسم بلا منتجات — يمكن حذفه', style: TextStyle(fontSize: 11, color: Colors.redAccent)),
            ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
        if (widget.isEdit && (widget.productsCount ?? 0) == 0)
          TextButton(
            onPressed: () => Navigator.pop(context, 'delete'),
            child: const Text('حذف القسم', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.w800)),
          ),
        FilledButton(
          onPressed: () {
            if (widget.name.text.trim().length < 2) return;
            Navigator.pop(context, 'save');
          },
          style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md))),
          child: const Text('حفظ', style: TextStyle(fontWeight: FontWeight.w900)),
        ),
      ],
    );
  }
}

// ===================== حوار الفئة =====================
class _CategoryDialog extends StatefulWidget {
  const _CategoryDialog({
    required this.sections,
    required this.sectionId,
    required this.parentChoices,
    required this.parentId,
    required this.name,
    required this.emoji,
  });
  final List<Map<String, dynamic>> sections;
  final String? sectionId, parentId;
  final Map<String, String> parentChoices;
  final String name, emoji;

  @override
  State<_CategoryDialog> createState() => _CategoryDialogState();
}

class _CategoryDialogState extends State<_CategoryDialog> {
  late String? sectionId = widget.sectionId;
  late String? parentId = widget.parentId;
  late final name = TextEditingController(text: widget.name);
  late final emoji = TextEditingController(text: widget.emoji);

  @override
  void dispose() {
    name.dispose();
    emoji.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sectionChoices = <String, String>{
      for (final s in widget.sections) serverText(s, 'id'): '${s['emoji']} ${serverText(s, 'name')}',
    };
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.xl)),
      title: const Text('فئة المنتجات', style: TextStyle(fontWeight: FontWeight.w900)),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(controller: name, decoration: const InputDecoration(labelText: 'اسم الفئة (2-40 حرفاً)', prefixIcon: Icon(Icons.label_outline_rounded))),
            const SizedBox(height: 10),
            TextField(controller: emoji, decoration: const InputDecoration(labelText: 'رمز تعبيري', prefixIcon: Icon(Icons.emoji_emotions_outlined))),
            const SizedBox(height: 10),
            if (sectionChoices.isNotEmpty)
              DropdownButtonFormField<String>(
                initialValue: sectionChoices.containsKey(sectionId) ? sectionId : null,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'القسم (اختياري)', prefixIcon: Icon(Icons.dashboard_outlined)),
                items: sectionChoices.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis))).toList(),
                onChanged: (v) => setState(() => sectionId = v),
              ),
            const SizedBox(height: 10),
            if (widget.parentChoices.isNotEmpty)
              DropdownButtonFormField<String>(
                initialValue: widget.parentChoices.containsKey(parentId) ? parentId : null,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'فئة أب (اختياري)', prefixIcon: Icon(Icons.subdirectory_arrow_right_rounded)),
                items: widget.parentChoices.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis))).toList(),
                onChanged: (v) => setState(() => parentId = v),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
        if (widget.name.isNotEmpty)
          TextButton(
            onPressed: () => Navigator.pop(context, {'delete': true}),
            child: const Text('حذف الفئة', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.w800)),
          ),
        FilledButton(
          onPressed: () {
            if (name.text.trim().length < 2) return;
            Navigator.pop(context, {
              'name': name.text.trim(),
              'emoji': emoji.text.trim().isEmpty ? '🏷️' : emoji.text.trim(),
              'sectionId': sectionId,
              'parentCategoryId': parentId,
            });
          },
          style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md))),
          child: const Text('حفظ', style: TextStyle(fontWeight: FontWeight.w900)),
        ),
      ],
    );
  }
}
