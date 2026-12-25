// ============================================================
// A2Z HORIZON — مواقع المخزون والجرد والتوزيع (خادمية)
// تغطي: inventory-locations / inventory-location-create /
// inventory-location-update / inventory-location-status /
// inventory-stocktake-snapshot / inventory-stocktakes /
// inventory-stocktake-create / -review / -cancel /
// inventory-allocations / inventory-allocation-activate /
// -transfer / -release / inventory-allocation-status.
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

const _kindLabels = {
  'WAREHOUSE': 'مستودع',
  'STOCKROOM': 'غرفة تخزين',
  'SALES_FLOOR': 'صالة البيع',
  'OTHER': 'أخرى',
};

class MerchantInventoryLocationsView extends StatefulWidget {
  const MerchantInventoryLocationsView({super.key, this.initialStoreId});
  final String? initialStoreId;

  @override
  State<MerchantInventoryLocationsView> createState() => _MerchantInventoryLocationsViewState();
}

class _MerchantInventoryLocationsViewState extends State<MerchantInventoryLocationsView>
    with MerchantServerScreenState {
  final api = MerchantApi.instance;
  List<ServerStoreRow> stores = [];
  ServerStoreRow? store;
  String tab = 'locations'; // locations | stocktake | allocations

  Map<String, dynamic>? locationsRes, stocktakesRes, allocationsRes;
  String? opKey;
  bool opIsAllocation = false;

  List<Map<String, dynamic>> get locations =>
      locationsRes == null ? <Map<String, dynamic>>[] : serverRows(locationsRes!['locations']);
  List<Map<String, dynamic>> get stocktakes =>
      stocktakesRes == null ? <Map<String, dynamic>>[] : serverRows(stocktakesRes!['stocktakes']);
  List<Map<String, dynamic>> get allocations =>
      allocationsRes == null ? <Map<String, dynamic>>[] : serverRows(allocationsRes!['allocations']);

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
      locationsRes = null;
      stocktakesRes = null;
      allocationsRes = null;
      opKey = null;
    });
    await run(fetchTab);
  }

  Future<void> fetchTab() async {
    if (store == null) return;
    switch (tab) {
      case 'locations':
        final res = await api.inventoryLocations(store!.id, store!.branchWalletId);
        if (sessionValid) setState(() => locationsRes = res);
        break;
      case 'stocktake':
        final res = await api.inventoryStocktakes(storeId: store!.id, branchWalletId: store!.branchWalletId);
        if (sessionValid) setState(() => stocktakesRes = res);
        break;
      case 'allocations':
        final res = await api.inventoryAllocations(storeId: store!.id, branchWalletId: store!.branchWalletId);
        if (sessionValid) setState(() => allocationsRes = res);
        break;
    }
  }

  // ================== المواقع ==================
  Future<void> _editLocation([Map<String, dynamic>? loc]) async {
    if (store == null || locationsRes == null) return;
    final name = TextEditingController(text: loc == null ? '' : serverText(loc, 'name'));
    final note = TextEditingController(text: loc == null ? '' : serverText(loc, 'note'));
    String kind = loc == null ? 'WAREHOUSE' : serverText(loc, 'kind');
    bool active = loc == null ? true : loc['active'] == true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.xl)),
          title: Text(loc == null ? 'موقع مخزون جديد' : 'تعديل الموقع', style: const TextStyle(fontWeight: FontWeight.w900)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(controller: name, decoration: const InputDecoration(labelText: 'اسم الموقع *', prefixIcon: Icon(Icons.warehouse_outlined))),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: kind,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'النوع', prefixIcon: Icon(Icons.category_outlined)),
                items: _kindLabels.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value))).toList(),
                onChanged: (v) => setD(() => kind = v ?? 'WAREHOUSE'),
              ),
              const SizedBox(height: 8),
              TextField(controller: note, decoration: const InputDecoration(labelText: 'ملاحظة (اختياري)', prefixIcon: Icon(Icons.notes_outlined))),
              if (loc != null) ...[
              const SizedBox(height: 8),
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: const Text('الموقع نشط', style: TextStyle(fontSize: 13)),
                value: active,
                onChanged: (v) => setD(() => active = v),
              ),
              ],
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md))),
              child: const Text('حفظ', style: TextStyle(fontWeight: FontWeight.w900)),
            ),
          ],
        ),
      ),
    );
    final nameValue = name.text.trim();
    final noteValue = note.text.trim();
    name.dispose();
    note.dispose();
    if (ok != true || !mounted || nameValue.isEmpty) return;
    await run(() async {
      final key = MerchantApi.newKey();
      if (loc == null) {
        await api.inventoryLocationCreate(
          storeId: store!.id,
          branchWalletId: store!.branchWalletId,
          expectedRegistryHash: serverText(locationsRes!, 'registryHash'),
          name: nameValue,
          kind: kind,
          note: noteValue.isEmpty ? null : noteValue,
          idempotencyKey: key,
        );
      } else {
        await api.inventoryLocationUpdate(
          storeId: store!.id,
          branchWalletId: store!.branchWalletId,
          expectedRegistryHash: serverText(locationsRes!, 'registryHash'),
          locationId: serverText(loc, 'id'),
          expectedRevision: serverInt(loc['revision']),
          name: nameValue,
          kind: kind,
          note: noteValue.isEmpty ? null : noteValue,
          active: active,
          idempotencyKey: key,
        );
      }
      if (!mounted) return;
      setState(() => opKey = key);
      await fetchTab();
    });
  }

  // ================== الجرد ==================
  Future<void> _newStocktake() async {
    if (store == null) return;
    final productsRes = await api.myProducts(store!.id);
    if (!sessionValid) return;
    final all = serverRows(productsRes['products'])
        .where((p) => ['STOCK', 'PREPARED'].contains(p['stockType']))
        .toList();
    if (all.isEmpty) {
      setState(() => error = 'لا توجد أصناف مادية قابلة للجرد في المتجر');
      return;
    }
    final result = await Navigator.of(context).push<Map<String, dynamic>>(
      MaterialPageRoute(builder: (_) => _StocktakeFlow(store: store!, products: all)),
    );
    if (result == null || !mounted) return;
    setState(() => opKey = result['key'] as String);
    await run(fetchTab);
  }

  Future<void> _stocktakeAction(Map<String, dynamic> take) async {
    if (store == null) return;
    await run(() async {
      final key = MerchantApi.newKey();
      await api.inventoryStocktakeReview(
        storeId: store!.id,
        branchWalletId: store!.branchWalletId,
        stocktakeId: serverText(take, 'id'),
        expectedRevision: serverInt(take['revision']),
        expectedSnapshotHash: serverText(take, 'snapshotHash'),
        idempotencyKey: key,
      );
      if (!mounted) return;
      setState(() => opKey = key);
      await fetchTab();
    });
  }

  Future<void> _stocktakeCancel(Map<String, dynamic> take) async {
    if (store == null) return;
    await run(() async {
      final key = MerchantApi.newKey();
      await api.inventoryStocktakeCancel(
        storeId: store!.id,
        branchWalletId: store!.branchWalletId,
        stocktakeId: serverText(take, 'id'),
        expectedRevision: serverInt(take['revision']),
        expectedSnapshotHash: serverText(take, 'snapshotHash'),
        idempotencyKey: key,
      );
      if (!mounted) return;
      setState(() => opKey = key);
      await fetchTab();
    });
  }

  Future<void> _viewStocktake(Map<String, dynamic> take) async {
    if (store == null) return;
    await run(() async {
      final res = await api.inventoryStocktakes(
        storeId: store!.id,
        branchWalletId: store!.branchWalletId,
        stocktakeId: serverText(take, 'id'),
      );
      if (!sessionValid) return;
      final t = res['stocktake'] is Map ? Map<String, dynamic>.from(res['stocktake'] as Map) : null;
      if (t == null || !mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.xl)),
          title: Text('تفصيل الجرد ${serverText(t, 'evidenceRef')}', style: const TextStyle(fontWeight: FontWeight.w900)),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final d in serverRows(t['differences']))
                    ServerInfoRow(
                      label: serverText(d, 'productId'),
                      value: 'دفتري ${d['bookSteps']} / معدود ${d['countedSteps']} (فرق ${d['differenceSteps']})',
                      icon: Icons.compare_arrows_rounded,
                    ),
                  for (final d in serverRows(t['aggregateDifferences']))
                    ServerInfoRow(
                      label: 'إجمالي ${serverText(d, 'productId')}',
                      value: 'دفتري ${d['bookSteps']} / معدود ${d['countedSteps']}',
                      icon: Icons.functions_rounded,
                    ),
                ],
              ),
            ),
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md))),
              child: const Text('إغلاق', style: TextStyle(fontWeight: FontWeight.w900)),
            ),
          ],
        ),
      );
    });
  }

  // ================== التوزيع ==================
  Future<void> _allocateProduct(Map<String, dynamic> allocRow) async {
    if (store == null) return;
    final productId = serverText(allocRow, 'productId');
    final reviewed = stocktakes.where((t) => serverText(t, 'state') == 'REVIEWED').toList();
    if (reviewed.isEmpty) {
      setState(() => error = 'يلزم جرد تمت مراجعته قبل تفعيل توزيع الصنف');
      return;
    }
    final takeId = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.xl)),
        title: const Text('اختر الجرد المراجع المصدر', style: TextStyle(fontWeight: FontWeight.w900)),
        children: [
          for (final t in reviewed)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, '${serverText(t, 'id')}::${serverText(t, 'snapshotHash')}'),
              child: Text('${serverText(t, 'evidenceRef')} — ${serverText(t, 'createdAt').split('T').first}'),
            ),
        ],
      ),
    );
    if (takeId == null || !takeId.contains('::') || !mounted) return;
    final parts = takeId.split('::');
    await run(() async {
      final key = MerchantApi.newKey();
      await api.inventoryAllocationActivate(
        storeId: store!.id,
        branchWalletId: store!.branchWalletId,
        productId: productId,
        stocktakeId: parts[0],
        expectedStocktakeRevision: 2,
        expectedSnapshotHash: parts[1],
        idempotencyKey: key,
      );
      if (!mounted) return;
      setState(() {
        opKey = key;
        opIsAllocation = true;
      });
      await fetchTab();
    });
  }

  Future<void> _transferAllocation(Map<String, dynamic> allocRow) async {
    if (store == null || locationsRes == null) return;
    final cells = serverRows(allocRow['cells']);
    if (cells.isEmpty) return;
    final locationNames = {for (final l in locations) serverText(l, 'id'): serverText(l, 'name')};
    final variantId = cells.first['variantId'];
    final source = TextEditingController(), destination = TextEditingController(), qty = TextEditingController(), docRef = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.xl)),
          title: const Text('نقل بين موقعين', style: TextStyle(fontWeight: FontWeight.w900)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final c in cells)
                ServerInfoRow(label: locationNames[serverText(c, 'locationId')] ?? serverText(c, 'locationId'), value: '${c['quantitySteps']} خطوة', icon: Icons.inventory_2_outlined),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'من موقع *', prefixIcon: Icon(Icons.outbox_outlined)),
                items: cells.map((c) => DropdownMenuItem(value: serverText(c, 'locationId'), child: Text(locationNames[serverText(c, 'locationId')] ?? serverText(c, 'locationId')))).toList(),
                onChanged: (v) => setD(() => source.text = v ?? ''),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'إلى موقع *', prefixIcon: Icon(Icons.move_to_inbox_rounded)),
                items: locationNames.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value))).toList(),
                onChanged: (v) => setD(() => destination.text = v ?? ''),
              ),
              const SizedBox(height: 8),
              TextField(controller: qty, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'الكمية (خطوات) *', prefixIcon: Icon(Icons.layers_outlined))),
              const SizedBox(height: 8),
              TextField(controller: docRef, decoration: const InputDecoration(labelText: 'مرجع حركة النقل *', prefixIcon: Icon(Icons.receipt_long_rounded))),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md))),
              child: const Text('تنفيذ النقل', style: TextStyle(fontWeight: FontWeight.w900)),
            ),
          ],
        ),
      ),
    );
    final sourceId = source.text.trim();
    final destId = destination.text.trim();
    final qtyText = qty.text.trim();
    final doc = docRef.text.trim();
    source.dispose();
    destination.dispose();
    qty.dispose();
    docRef.dispose();
    if (ok != true || !mounted || sourceId.isEmpty || destId.isEmpty || destId == sourceId) return;
    await run(() async {
      final key = MerchantApi.newKey();
      await api.inventoryAllocationTransfer(
        storeId: store!.id,
        branchWalletId: store!.branchWalletId,
        productId: serverText(allocRow, 'productId'),
        variantId: variantId?.toString(),
        sourceLocationId: sourceId,
        destinationLocationId: destId,
        quantitySteps: int.parse(qtyText),
        documentRef: doc,
        expectedAllocationRevision: serverInt(allocRow['revision']),
        expectedAllocationHash: serverText(allocRow, 'allocationHash'),
        idempotencyKey: key,
      );
      if (!mounted) return;
      setState(() {
        opKey = key;
        opIsAllocation = true;
      });
      await fetchTab();
    });
  }

  Future<void> _releaseAllocation(Map<String, dynamic> allocRow) async {
    if (store == null) return;
    final reason = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.xl)),
        title: const Text('إيقاف تتبع توزيع الصنف', style: TextStyle(fontWeight: FontWeight.w900)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('لن تعتبر المواقع أرصدة مؤكدة بعد ذلك — يبقى المخزون الإجمالي هو المرجع.', style: TextStyle(fontSize: 12.5, height: 1.4)),
            const SizedBox(height: 10),
            TextField(controller: reason, decoration: const InputDecoration(labelText: 'سبب الإيقاف *', prefixIcon: Icon(Icons.help_outline_rounded))),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('رجوع')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md))),
            child: const Text('إيقاف التتبع', style: TextStyle(fontWeight: FontWeight.w900)),
          ),
        ],
      ),
    );
    final reasonText = reason.text.trim();
    reason.dispose();
    if (ok != true || !mounted || reasonText.isEmpty) return;
    await run(() async {
      final key = MerchantApi.newKey();
      await api.inventoryAllocationRelease(
        storeId: store!.id,
        branchWalletId: store!.branchWalletId,
        productId: serverText(allocRow, 'productId'),
        expectedAllocationRevision: serverInt(allocRow['revision']),
        expectedAllocationHash: serverText(allocRow, 'allocationHash'),
        reason: reasonText,
        idempotencyKey: key,
      );
      if (!mounted) return;
      setState(() {
        opKey = key;
        opIsAllocation = true;
      });
      await fetchTab();
    });
  }

  @override
  Widget build(BuildContext context) {
    if (context.watch<AppState>().me?.id == null) {
      return const Scaffold(body: Center(child: Text('انتهت جلسة الحساب')));
    }
    return ServerPage(
      title: 'مواقع المخزون والجرد',
      actions: [
        IconButton(
          tooltip: 'تحديث',
          onPressed: busy ? null : () => run(load),
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
      floatingActionButton: store != null
          ? FloatingActionButton.extended(
              onPressed: busy ? null : (tab == 'locations' ? _editLocation : (tab == 'stocktake' ? _newStocktake : null)),
              icon: const Icon(Icons.add_rounded),
              label: Text(tab == 'locations' ? 'موقع جديد' : 'جرد جديد', style: const TextStyle(fontWeight: FontWeight.w900)),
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
                if (opKey != null)
                  MerchantOpBanner(
                    operationKey: opKey!,
                    statusFn: opIsAllocation ? api.inventoryAllocationStatus : api.inventoryLocationStatus,
                    title: opIsAllocation ? 'عملية توزيع مخزون' : 'عملية موقع/جرد',
                    receiptSummary: (r) => r['location'] is Map
                        ? 'الموقع «${r['location']['name']}» — ${r['location']['active'] == true ? 'نشط' : 'موقوف'} (نسخة ${r['location']['revision']})'
                        : r['stocktake'] is Map
                            ? 'الجرد ${r['stocktake']['state']} — نسخة ${r['stocktake']['revision']}'
                            : 'تمت العملية',
                    onResolved: () {},
                  ),
                MerchantStorePicker(stores: stores, selected: store?.id, onChanged: selectStore),
                const SizedBox(height: 12),
                serverSelect(
                  context,
                  'التبويب',
                  tab,
                  const {'locations': 'سجل المواقع', 'stocktake': 'الجرد الفعلي', 'allocations': 'توزيع المواقع'},
                  busy ? null : (v) => run(() async {
                        if (v == null) return;
                        setState(() => tab = v);
                        await fetchTab();
                      }),
                  Icons.warehouse_rounded,
                ),
                const SizedBox(height: 14),
                if (store != null) ...(switch (tab) {
                  'locations' => _locationsBody(),
                  'stocktake' => _stocktakesBody(),
                  _ => _allocationsBody(),
                }),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _locationsBody() {
    return [
      const ServerSectionHeader(
        title: 'مواقع المخزون المسجلة',
        icon: Icons.warehouse_rounded,
        subtitle: 'تعريف المواقع قبل العد — تغيير السجل يتطلب إيقاف التتبع النشط أولاً',
      ),
      const SizedBox(height: 4),
      if (locations.isEmpty && !busy)
        const ServerEmpty(title: 'لا توجد مواقع مسجلة — أضف مستودعاً أو صالة', icon: Icons.warehouse_outlined),
      ...locations.map((l) {
        return ServerCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(color: A2Z.softBgOf(context), borderRadius: BorderRadius.circular(9)),
                  child: Icon(Icons.warehouse_rounded, size: 16, color: A2Z.primaryOf(context)),
                ),
                const SizedBox(width: 8),
                Expanded(child: Text(serverText(l, 'name'), style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: A2Z.inkOf(context)))),
                StatusChip(_kindLabels[serverText(l, 'kind')] ?? serverText(l, 'kind'), tone: 'info', small: true),
                const SizedBox(width: 6),
                StatusChip(l['active'] == true ? 'نشط' : 'موقوف', tone: l['active'] == true ? 'ok' : 'mute', small: true),
              ]),
              const SizedBox(height: 6),
              if (serverText(l, 'note').isNotEmpty) ServerInfoRow(label: 'ملاحظة', value: serverText(l, 'note'), icon: Icons.notes_outlined),
              ServerInfoRow(label: 'النسخة', value: '${serverInt(l['revision'])}', icon: Icons.history_rounded),
              const SizedBox(height: 8),
              ServerSecondaryButton(
                label: 'تعديل الموقع (بمراجعة السجل)',
                icon: Icons.edit_outlined,
                onPressed: busy ? null : () => _editLocation(l),
              ),
            ],
          ),
        );
      }),
    ];
  }

  List<Widget> _stocktakesBody() {
    return [
      const ServerSectionHeader(
        title: 'جرود المخزون الفعلية',
        icon: Icons.fact_check_outlined,
        subtitle: 'لقطة → عد كل موقع → اعتماد — إثبات عد لا قيد مالي',
      ),
      const SizedBox(height: 4),
      if (stocktakes.isEmpty && !busy)
        const ServerEmpty(title: 'لا توجد جرود بعد', icon: Icons.fact_check_outlined),
      ...stocktakes.map((t) {
        final state = serverText(t, 'state');
        final stateLabel = const {'DRAFT': 'مسودة', 'REVIEWED': 'معتمد', 'CANCELLED': 'ملغي'}[state] ?? state;
        return ServerCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(color: A2Z.softBgOf(context), borderRadius: BorderRadius.circular(9)),
                  child: Icon(Icons.fact_check_outlined, size: 16, color: A2Z.primaryOf(context)),
                ),
                const SizedBox(width: 8),
                Expanded(child: Text('مرجع: ${serverText(t, 'evidenceRef')}', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5, color: A2Z.inkOf(context)))),
                StatusChip(stateLabel, tone: state == 'REVIEWED' ? 'ok' : (state == 'DRAFT' ? 'warn' : 'mute'), small: true),
              ]),
              const SizedBox(height: 6),
              ServerInfoRow(label: 'أُنشئ', value: serverText(t, 'createdAt').split('T').first, icon: Icons.schedule_rounded),
              if (serverText(t, 'reviewedAt').isNotEmpty)
                ServerInfoRow(label: 'اعتُمد', value: serverText(t, 'reviewedAt').split('T').first, icon: Icons.verified_outlined),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(
                  child: ServerSecondaryButton(
                    label: 'تفصيل الفروقات',
                    icon: Icons.compare_arrows_rounded,
                    onPressed: busy ? null : () => _viewStocktake(t),
                  ),
                ),
                const SizedBox(width: 8),
                if (state == 'DRAFT') ...[
                  Expanded(
                    child: ServerSecondaryButton(
                      label: 'اعتماد الجرد',
                      icon: Icons.check_rounded,
                      onPressed: busy ? null : () => _stocktakeAction(t),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ServerSecondaryButton(
                      label: 'إلغاء',
                      icon: Icons.close_rounded,
                      onPressed: busy ? null : () => _stocktakeCancel(t),
                    ),
                  ),
                ],
              ]),
            ],
          ),
        );
      }),
    ];
  }

  List<Widget> _allocationsBody() {
    return [
      const ServerSectionHeader(
        title: 'توزيع الأصناف على المواقع',
        icon: Icons.grid_view_rounded,
        subtitle: 'تقسيم رصيد الصنف على المواقع — لا يضيف مخزوناً إضافياً',
      ),
      const SizedBox(height: 4),
      if (allocations.isEmpty && !busy)
        const ServerEmpty(title: 'لا توجد توزيعات — فعّل من جرد معتمد', icon: Icons.grid_view_outlined),
      ...allocations.map((a) {
        final active = a['active'] == true;
        return ServerCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(color: A2Z.softBgOf(context), borderRadius: BorderRadius.circular(9)),
                  child: Icon(Icons.grid_view_rounded, size: 16, color: A2Z.primaryOf(context)),
                ),
                const SizedBox(width: 8),
                Expanded(child: Text('صنف ${serverText(a, 'productId')}', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5, color: A2Z.inkOf(context)))),
                StatusChip(active ? 'توزيع نشط' : 'متوقف', tone: active ? 'ok' : 'mute', small: true),
              ]),
              const SizedBox(height: 6),
              ServerInfoRow(label: 'الرصيد المرجعي', value: '${a['productStock'] ?? '—'}', icon: Icons.layers_outlined),
              ServerInfoRow(label: 'نسخة التوزيع', value: '${serverInt(a['revision'])}', icon: Icons.history_rounded),
              for (final c in serverRows(a['cells']))
                ServerInfoRow(
                  label: serverText(c, 'locationId'),
                  value: '${c['quantitySteps']} خطوة${c['variantId'] == null ? '' : ' (تشكيلة)'}',
                  icon: Icons.inventory_2_outlined,
                ),
              const SizedBox(height: 8),
              if (!active)
                ServerSecondaryButton(
                  label: 'تفعيل التوزيع (من جرد معتمد)',
                  icon: Icons.play_circle_outline_rounded,
                  onPressed: busy ? null : () => _allocateProduct(a),
                )
              else ...[
                ServerSecondaryButton(
                  label: 'نقل بين موقعين',
                  icon: Icons.swap_horiz_rounded,
                  onPressed: busy ? null : () => _transferAllocation(a),
                ),
                const SizedBox(height: 8),
                ServerSecondaryButton(
                  label: 'إيقاف التتبع',
                  icon: Icons.pause_circle_outline_rounded,
                  onPressed: busy ? null : () => _releaseAllocation(a),
                ),
              ],
            ],
          ),
        );
      }),
    ];
  }
}

// ============================================================
// مسار الجرد: اختيار أصناف ← لقطة ← أعداد كل خلية ← إنشاء ← اعتماد
// ============================================================
class _StocktakeFlow extends StatefulWidget {
  const _StocktakeFlow({required this.store, required this.products});
  final ServerStoreRow store;
  final List<Map<String, dynamic>> products;

  @override
  State<_StocktakeFlow> createState() => _StocktakeFlowState();
}

class _StocktakeFlowState extends State<_StocktakeFlow>
    with MerchantServerScreenState {
  final api = MerchantApi.instance;
  final selected = <String>{};
  Map<String, dynamic>? snapshot;
  final evidenceCtrl = TextEditingController();
  final Map<String, TextEditingController> counters = {};

  @override
  void dispose() {
    evidenceCtrl.dispose();
    for (final c in counters.values) {
      c.dispose();
    }
    super.dispose();
  }

  List<Map<String, dynamic>> get snapshotLocations =>
      snapshot == null ? <Map<String, dynamic>>[] : serverRows(snapshot!['locations']);
  List<Map<String, dynamic>> get snapshotSkus =>
      snapshot == null ? <Map<String, dynamic>>[] : serverRows(snapshot!['skus']);

  Future<void> _takeSnapshot() async {
    if (selected.isEmpty) {
      setState(() => error = 'اختر صنفاً واحداً على الأقل (حتى 25)');
      return;
    }
    await run(() async {
      final res = await api.inventoryStocktakeSnapshot(
        storeId: widget.store.id,
        branchWalletId: widget.store.branchWalletId,
        productIds: selected.toList(),
      );
      if (!sessionValid) return;
      for (final c in counters.values) {
        c.dispose();
      }
      counters.clear();
      setState(() => snapshot = res);
      for (final loc in snapshotLocations) {
        for (final sku in snapshotSkus) {
          counters['${serverText(loc, 'id')}::${serverText(sku, 'productId')}::${sku['variantId'] ?? ''}'] =
              TextEditingController(text: '0');
        }
      }
    });
  }

  Future<void> _create() async {
    if (snapshot == null) return;
    final ref = evidenceCtrl.text.trim();
    if (ref.isEmpty) {
      setState(() => error = 'أدخل مرجع الجرد (مستند العد)');
      return;
    }
    await run(() async {
      final counts = <Map<String, dynamic>>[];
      for (final loc in snapshotLocations) {
        for (final sku in snapshotSkus) {
          final key = '${serverText(loc, 'id')}::${serverText(sku, 'productId')}::${sku['variantId'] ?? ''}';
          final n = int.tryParse(counters[key]?.text ?? '') ?? -1;
          if (n < 0) throw Exception('أدخل عدداً صحيحاً لكل خلية (الصفر مسموح)');
          counts.add({
            'locationId': serverText(loc, 'id'),
            'productId': serverText(sku, 'productId'),
            'variantId': sku['variantId'],
            'countedSteps': n,
          });
        }
      }
      final key = MerchantApi.newKey();
      final res = await api.inventoryStocktakeCreate(
        storeId: widget.store.id,
        branchWalletId: widget.store.branchWalletId,
        productIds: selected.toList(),
        expectedSnapshotHash: serverText(snapshot!, 'snapshotHash'),
        counts: counts,
        evidenceRef: ref,
        idempotencyKey: key,
      );
      if (!mounted) return;
      Navigator.pop(context, {'key': key, 'res': res});
    });
  }

  @override
  Widget build(BuildContext context) {
    if (context.watch<AppState>().me?.id == null) {
      return const Scaffold(body: Center(child: Text('انتهت جلسة الحساب')));
    }
    return ServerPage(
      title: 'جرد فعلي جديد',
      actions: [
        IconButton(
          tooltip: 'تحديث',
          onPressed: busy ? null : _takeSnapshot,
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              children: [
                if (busy) const LinearProgressIndicator(),
                if (error != null) ServerNotice(message: error!),
                if (snapshot == null) ...[
                  const ServerSectionHeader(
                    title: '1) اختر الأصناف (حتى 25)',
                    icon: Icons.inventory_2_outlined,
                    subtitle: 'يجب عد كل موقع نشط لكل صنف — حتى الصفر',
                  ),
                  const SizedBox(height: 4),
                  ...widget.products.take(25).map((p) {
                    final id = serverText(p, 'id');
                    return CheckboxListTile(
                      dense: true,
                      value: selected.contains(id),
                      title: Text(serverText(p, 'displayName'), style: const TextStyle(fontSize: 13)),
                      subtitle: Text('دفتري: ${p['stock']} ${serverText(p, 'unit')}', style: const TextStyle(fontSize: 11)),
                      onChanged: (v) => setState(() => v == true ? selected.add(id) : selected.remove(id)),
                    );
                  }),
                  const SizedBox(height: 10),
                  ServerPrimaryButton(
                    label: 'أخذ لقطة المخزون (${selected.length} صنف)',
                    icon: Icons.camera_outlined,
                    onPressed: busy || selected.isEmpty ? null : _takeSnapshot,
                  ),
                ] else ...[
                  ServerSectionHeader(
                    title: '2) عد كل خلية',
                    icon: Icons.fact_check_outlined,
                    subtitle: 'اللقطة: ${serverText(snapshot!, 'snapshotHash').substring(0, 12)}… — ${snapshotLocations.length} موقع × ${snapshotSkus.length} تشكيلة',
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: evidenceCtrl,
                    decoration: const InputDecoration(
                      labelText: 'مرجع الجرد/مستند العد *',
                      prefixIcon: Icon(Icons.receipt_long_rounded),
                      filled: true,
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  for (final loc in snapshotLocations) ...[
                    ServerSectionHeader(title: serverText(loc, 'name'), icon: Icons.warehouse_outlined),
                    for (final sku in snapshotSkus)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: TextField(
                          controller: counters['${serverText(loc, 'id')}::${serverText(sku, 'productId')}::${sku['variantId'] ?? ''}'],
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: '${serverText(sku, 'name')} دفتري ${sku['stockSteps']}',
                            prefixIcon: const Icon(Icons.inventory_2_outlined),
                            filled: true,
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(A2ZRadius.md)),
                          ),
                        ),
                      ),
                  ],
                  const SizedBox(height: 10),
                  ServerPrimaryButton(
                    label: 'إنشاء الجرد (مسودة)',
                    icon: Icons.save_outlined,
                    onPressed: busy ? null : _create,
                  ),
                  const SizedBox(height: 6),
                  ServerNotice(
                    message: 'بعد الإنشاء يظهر الجرد بالقائمة بمسودة — اعتمده من هناك بعد التحقق من الفروقات، ثم تفعيل التوزيع منه.',
                    error: false,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
