// ============================================================
// A2Z HORIZON — أوامر الشراء الخادمية (B2B)
// تغطي: purchase-order-catalog / purchase-order-supplier-lookup /
// purchase-orders / purchase-order-status / purchase-order-create /
// -update / -review / -submit / -decide / -receive / -cancel.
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

const _poStateLabels = {
  'DRAFT': 'مسودة',
  'REVIEWED': 'مراجعة داخلية',
  'SUBMITTED': 'بانتظار قرار المورد',
  'ACCEPTED': 'مقبول من المورد',
  'REJECTED': 'مرفوض من المورد',
  'PARTIALLY_RECEIVED': 'مستلم جزئياً',
  'RECEIVED': 'مستلم كاملاً',
  'CANCELLED': 'ملغي',
};

class MerchantPurchaseOrdersView extends StatefulWidget {
  const MerchantPurchaseOrdersView({super.key, this.initialStoreId});
  final String? initialStoreId;

  @override
  State<MerchantPurchaseOrdersView> createState() => _MerchantPurchaseOrdersViewState();
}

class _MerchantPurchaseOrdersViewState extends State<MerchantPurchaseOrdersView>
    with MerchantServerScreenState {
  final api = MerchantApi.instance;
  List<ServerStoreRow> stores = [];
  ServerStoreRow? store;
  String tab = 'buyer'; // buyer | supplier

  List<Map<String, dynamic>> orders = [], supplierOrders = [], skus = [];
  List<Map<String, dynamic>> receipts = [];
  Map<String, dynamic>? orderDetail;
  Map<String, dynamic>? suppliersLookup;

  Map<String, dynamic>? selectedSupplier;
  final phoneCtrl = TextEditingController();

  final List<Map<String, dynamic>> draftLines = [];

  String? opKey;

  @override
  void dispose() {
    phoneCtrl.dispose();
    super.dispose();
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
      orders = [];
      skus = [];
      suppliersLookup = null;
      selectedSupplier = null;
      draftLines.clear();
      opKey = null;
    });
    await run(fetchTab);
  }

  Future<void> fetchTab() async {
    if (tab == 'buyer' && store != null) {
      final res = await api.purchaseOrders(storeId: store!.id, branchWalletId: store!.branchWalletId);
      if (sessionValid) setState(() => orders = serverRows(res['orders']));
      try {
        final cat = await api.purchaseOrderCatalog(store!.id, store!.branchWalletId);
        if (sessionValid) setState(() => skus = serverRows(cat['skus']));
      } catch (_) {}
    }
  }

  Future<void> _fetchSupplierOrders() async {
    // مراكزي كمورد — أوامر الشراء المرفوعة إليّ (my-tree مغطاة مسبقاً)
    try {
      final tree = await api.client.get('/merchant/my-tree');
      if (!sessionValid) return;
      final hqs = serverRows(tree['hqs']).map((h) => serverText(h, 'id')).toList();
      final all = <Map<String, dynamic>>[];
      for (final hqId in hqs) {
        final res = await api.purchaseOrders(supplierHqWalletId: hqId);
        all.addAll(serverRows(res['orders']));
      }
      if (sessionValid) setState(() => supplierOrders = all);
    } catch (e) {
      if (sessionValid) setState(() => error = serverError(e));
    }
  }

  Future<void> _lookupSupplier() async {
    if (store == null) return;
    await run(() async {
      final res = await api.purchaseOrderSupplierLookup(
        storeId: store!.id,
        branchWalletId: store!.branchWalletId,
        phone: phoneCtrl.text.trim(),
      );
      if (!sessionValid) return;
      setState(() => suppliersLookup = res);
    });
  }

  Future<void> _pickSupplier(Map<String, dynamic> s) async {
    setState(() => selectedSupplier = s);
  }

  void _addLine(Map<String, dynamic> sku) {
    setState(() => draftLines.add({
          'sku': sku,
          'qty': TextEditingController(text: '1'),
          'cost': TextEditingController(text: serverMoney(sku['unitCost'] ?? '0')),
        }));
  }

  Future<void> _createOrder() async {
    if (store == null || selectedSupplier == null || draftLines.isEmpty) return;
    await run(() async {
      final lines = <Map<String, dynamic>>[];
      for (final l in draftLines) {
        final sku = l['sku'] as Map<String, dynamic>;
        final qty = int.tryParse((l['qty'] as TextEditingController).text) ?? 0;
        final cost = (l['cost'] as TextEditingController).text.trim();
        if (qty <= 0 || (double.tryParse(cost) ?? 0) <= 0) throw Exception('أدخل كمية وسعراً صحيحين لكل سطر');
        lines.add({
          'productId': serverText(sku, 'productId'),
          'variantId': sku['variantId'],
          'skuHash': serverText(sku, 'skuHash'),
          'quantitySteps': qty,
          'unitCost': cost,
        });
      }
      final key = MerchantApi.newKey();
      await api.purchaseOrderCreate(
        storeId: store!.id,
        branchWalletId: store!.branchWalletId,
        currency: store!.currency,
        supplierHqWalletId: serverText(selectedSupplier!, 'supplierHqWalletId'),
        note: null,
        lines: lines,
        idempotencyKey: key,
      );
      if (!mounted) return;
      setState(() {
        opKey = key;
        draftLines.clear();
      });
      await fetchTab();
    });
  }

  Future<void> _poSimple(String orderId, int revision, String action, {String? reviewHash, bool? accept}) async {
    await run(() async {
      final key = MerchantApi.newKey();
      switch (action) {
        case 'review':
          await api.purchaseOrderReview(orderId: orderId, expectedRevision: revision, idempotencyKey: key);
          break;
        case 'submit':
          await api.purchaseOrderSubmit(orderId: orderId, expectedRevision: revision, reviewHash: reviewHash!, idempotencyKey: key);
          break;
        case 'cancel':
          await api.purchaseOrderCancel(orderId: orderId, expectedRevision: revision, idempotencyKey: key);
          break;
        case 'decide':
          await api.purchaseOrderDecide(orderId: orderId, expectedRevision: revision, reviewHash: reviewHash!, accept: accept!, idempotencyKey: key);
          break;
      }
      if (!mounted) return;
      setState(() => opKey = key);
      await fetchTab();
      if (tab == 'supplier') await _fetchSupplierOrders();
    });
  }

  Future<void> _receiveOrder(Map<String, dynamic> order) async {
    final lines = serverRows(order['lines']);
    final progress = order['receivedSteps'] is List ? (order['receivedSteps'] as List).map((e) => serverInt(e)).toList() : List<int>.filled(lines.length, 0);
    final docCtrl = TextEditingController();
    final qtyCtrls = List.generate(lines.length, (i) => TextEditingController(text: '${(lines[i]['quantitySteps'] as num? ?? 0).toInt() - progress[i]}'));
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.xl)),
        title: Text('تسجيل استلام — ${serverText(order, 'id')}', style: const TextStyle(fontWeight: FontWeight.w900)),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(controller: docCtrl, decoration: const InputDecoration(labelText: 'مرجع مستند التسليم من المورد *', prefixIcon: Icon(Icons.receipt_long_rounded))),
                const SizedBox(height: 8),
                for (var i = 0; i < lines.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: TextField(
                      controller: qtyCtrls[i],
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(labelText: '${serverText(lines[i], 'name')} — المطلوب ${lines[i]['quantitySteps']} / المتبقي ${(lines[i]['quantitySteps'] as num).toInt() - progress[i]}', prefixIcon: const Icon(Icons.inventory_2_outlined)),
                    ),
                  ),
                const Text('يجب تأكيد الاستلام الفعلي للبضاعة — لا يتضمن تسديد فاتورة', style: TextStyle(fontSize: 11, color: Colors.grey)),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md))),
            child: const Text('تسجيل الاستلام', style: TextStyle(fontWeight: FontWeight.w900)),
          ),
        ],
      ),
    );
    final doc = docCtrl.text.trim();
    final values = qtyCtrls.map((c) => c.text).toList();
    docCtrl.dispose();
    for (final c in qtyCtrls) {
      c.dispose();
    }
    if (ok != true || !mounted || doc.isEmpty) return;
    await run(() async {
      final received = <Map<String, dynamic>>[];
      for (var i = 0; i < lines.length; i++) {
        final n = int.tryParse(values[i]) ?? -1;
        if (n < 0) throw Exception('أدخل كمية صحيحة (0 مسموح)');
        if (n > 0) received.add({'index': i, 'quantitySteps': n});
      }
      if (received.isEmpty) throw Exception('سجّل كمية مستلمة واحدة على الأقل');
      final key = MerchantApi.newKey();
      await api.purchaseOrderReceive(
        orderId: serverText(order, 'id'),
        expectedRevision: serverInt(order['revision']),
        reviewHash: serverText(order, 'reviewHash'),
        documentRef: doc,
        lines: received,
        idempotencyKey: key,
      );
      if (!mounted) return;
      setState(() => opKey = key);
      await fetchTab();
    });
  }

  Future<void> _openDetail(Map<String, dynamic> order) async {
    await run(() async {
      final res = await api.purchaseOrders(orderId: serverText(order, 'id'));
      if (!sessionValid) return;
      setState(() {
        orderDetail = res['order'] is Map ? Map<String, dynamic>.from(res['order'] as Map) : null;
        receipts = serverRows(res['receipts']);
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    if (context.watch<AppState>().me?.id == null) {
      return const Scaffold(body: Center(child: Text('انتهت جلسة الحساب')));
    }
    return ServerPage(
      title: 'أوامر الشراء (خادمية)',
      actions: [
        IconButton(
          tooltip: 'تحديث',
          onPressed: busy ? null : () => run(load),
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
                if (opKey != null)
                  MerchantOpBanner(
                    operationKey: opKey!,
                    statusFn: api.purchaseOrderStatus,
                    title: 'أمر شراء',
                    receiptSummary: (r) {
                      final o = r['order'];
                      return o is Map<String, dynamic>
                          ? 'الأمر ${o['id']} — ${_poStateLabels[serverText(o, 'state')] ?? o['state']} — إجمالي ${serverMoney(o['totalAmount'])}'
                          : 'تمت العملية';
                    },
                    onResolved: () {},
                  ),
                serverSelect(
                  context,
                  'الدور',
                  tab,
                  const {'buyer': 'أنا المشتري', 'supplier': 'أنا المورد'},
                  busy ? null : (v) => run(() async {
                        if (v == null) return;
                        setState(() => tab = v);
                        if (v == 'supplier') await _fetchSupplierOrders();
                        if (v == 'buyer') await fetchTab();
                      }),
                  Icons.swap_horiz_rounded,
                ),
                const SizedBox(height: 14),
                if (tab == 'buyer') _buyerBody() else _supplierBody(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buyerBody() {
    if (store == null) return MerchantStorePicker(stores: stores, selected: null, onChanged: null);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MerchantStorePicker(stores: stores, selected: store?.id, onChanged: selectStore),
        const SizedBox(height: 12),
        const ServerSectionHeader(title: 'المورد', icon: Icons.handshake_outlined, subtitle: 'ابحث عن مركز مورد موثق بنفس البلد والعملة'),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: TextField(
              controller: phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'هاتف المورد', prefixIcon: Icon(Icons.phone_rounded), filled: true, border: OutlineInputBorder()),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: busy ? null : _lookupSupplier,
            style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md))),
            child: const Text('بحث', style: TextStyle(fontWeight: FontWeight.w900)),
          ),
        ]),
        if (suppliersLookup != null) ...[
          const SizedBox(height: 8),
          ...serverRows(suppliersLookup!['suppliers']).map((s) {
            final id = serverText(s, 'supplierHqWalletId');
            final selected = serverText(selectedSupplier!, 'supplierHqWalletId') == id;
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: ServerCard(
                margin: EdgeInsets.zero,
                child: InkWell(
                  borderRadius: BorderRadius.circular(A2ZRadius.lg),
                  onTap: busy ? null : () => _pickSupplier(s),
                  child: Row(children: [
                    Icon(selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                        color: selected ? A2Z.primaryOf(context) : A2Z.ink3Of(context)),
                    const SizedBox(width: 8),
                    Expanded(child: Text('${serverText(s, 'name')} • ${serverText(s, 'currency')}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900))),
                  ]),
                ),
              ),
            );
          }),
        ],
        const SizedBox(height: 12),
        const ServerSectionHeader(title: 'أصناف الاستلام', icon: Icons.inventory_2_outlined, subtitle: 'أضف أسطر الشراء ثم أنشئ المسودة'),
        const SizedBox(height: 4),
        if (skus.isEmpty && !busy) const ServerEmpty(title: 'لا توجد أصناف مخزون نشطة', icon: Icons.inventory_2_outlined),
        ...skus.take(12).map((sku) => ServerCard(
              margin: const EdgeInsets.only(bottom: 8),
              child: Row(children: [
                Expanded(
                  child: Text('${serverText(sku, 'name')}${serverText(sku, 'variantLabel').isEmpty ? '' : ' — ${serverText(sku, 'variantLabel')}'}',
                      style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.inkOf(context))),
                ),
                Text('رصيد ${sku['stockSteps']}', style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context))),
                IconButton(icon: const Icon(Icons.add_circle_outline_rounded), onPressed: busy ? null : () => _addLine(sku)),
              ]),
            )),
        if (draftLines.isNotEmpty) ...[
          const SizedBox(height: 4),
          ...draftLines.asMap().entries.map((e) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(children: [
                  Expanded(child: Text('${serverText(e.value['sku'], 'name')} ${e.key + 1}', style: const TextStyle(fontSize: 12.5))),
                  SizedBox(width: 70, child: TextField(controller: e.value['qty'], keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'كمية', isDense: true))),
                  const SizedBox(width: 6),
                  SizedBox(width: 90, child: TextField(controller: e.value['cost'], keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'سعر', isDense: true))),
                  IconButton(
                    icon: const Icon(Icons.delete_outline_rounded),
                    onPressed: () => setState(() => draftLines.removeAt(e.key)),
                  ),
                ]),
              )),
          ServerPrimaryButton(
            label: 'إنشاء مسودة أمر الشراء',
            icon: Icons.add_shopping_cart_rounded,
            onPressed: busy || selectedSupplier == null ? null : _createOrder,
          ),
          const SizedBox(height: 14),
        ],
        const SizedBox(height: 10),
        ServerSectionHeader(title: 'أوامري (${orders.length})', icon: Icons.list_alt_rounded),
        const SizedBox(height: 4),
        if (orders.isEmpty && !busy) const ServerEmpty(title: 'لا توجد أوامر شراء', icon: Icons.list_alt_outlined),
        ...orders.map((o) => _orderCard(o, isBuyer: true)),
        if (orderDetail != null) _detailCard(),
      ],
    );
  }

  Widget _supplierBody() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const ServerSectionHeader(
          title: 'أوامر شراء موجهة إليّ كمورد',
          icon: Icons.local_shipping_rounded,
          subtitle: 'الطلبات المرفوعة من المشترين — القرار لا يتضمن حجز مخزون أو سداداً',
        ),
        const SizedBox(height: 4),
        if (supplierOrders.isEmpty && !busy) const ServerEmpty(title: 'لا توجد أوامر مرفوعة إليك', icon: Icons.local_shipping_outlined),
        ...supplierOrders.map((o) => _orderCard(o, isBuyer: false)),
      ],
    );
  }

  Widget _orderCard(Map<String, dynamic> o, {required bool isBuyer}) {
    final state = serverText(o, 'state');
    final revision = serverInt(o['revision']);
    final id = serverText(o, 'id');
    final reviewHash = serverText(o, 'reviewHash');
    final canReview = isBuyer && state == 'DRAFT';
    final canSubmit = isBuyer && state == 'REVIEWED' && reviewHash.isNotEmpty;
    final canDecide = !isBuyer && state == 'SUBMITTED' && reviewHash.isNotEmpty;
    final canCancel = isBuyer && ['DRAFT', 'REVIEWED', 'SUBMITTED'].contains(state);
    final canReceive = isBuyer && ['ACCEPTED', 'PARTIALLY_RECEIVED'].contains(state);
    return ServerCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(color: A2Z.softBgOf(context), borderRadius: BorderRadius.circular(9)),
              child: Icon(Icons.list_alt_rounded, size: 16, color: A2Z.primaryOf(context)),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '${isBuyer ? serverText(o, 'supplierName') : serverText(o, 'storeName')} — ${serverText(o, 'currency')}',
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5, color: A2Z.inkOf(context)),
              ),
            ),
            StatusChip(_poStateLabels[state] ?? state, tone: state.contains('RECEIVED') ? 'ok' : (state == 'SUBMITTED' ? 'warn' : 'info'), small: true),
          ]),
          const SizedBox(height: 6),
          ServerInfoRow(label: 'رقم الأمر', value: id, icon: Icons.tag_rounded),
          ServerInfoRow(label: 'الإجمالي', value: serverMoney(o['totalAmount']), valueColor: A2Z.goldDark, icon: Icons.payments_outlined),
          ServerInfoRow(label: 'النسخة', value: '$revision', icon: Icons.history_rounded),
          if (serverText(o, 'note').isNotEmpty) ServerInfoRow(label: 'ملاحظة', value: serverText(o, 'note'), icon: Icons.notes_outlined),
          for (final l in serverRows(o['lines']).take(5))
            ServerInfoRow(
              label: serverText(l, 'name'),
              value: '${l['quantitySteps']} × ${serverMoney(l['unitCost'])} ${serverText(o, 'currency')}',
              icon: Icons.inventory_2_outlined,
            ),
          if (serverRows(o['lines']).length > 5)
            ServerInfoRow(label: 'أسطر إضافية', value: '${serverRows(o['lines']).length - 5}', icon: Icons.more_horiz_rounded),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            if (canReview)
              FilledButton.tonal(
                onPressed: busy ? null : () => _poSimple(id, revision, 'review'),
                style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md))),
                child: const Text('مراجعة', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5)),
              ),
            if (canSubmit)
              FilledButton.tonal(
                onPressed: busy ? null : () => _poSimple(id, revision, 'submit', reviewHash: reviewHash),
                style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md))),
                child: const Text('رفع للمورد', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5)),
              ),
            if (canDecide) ...[
              FilledButton.tonal(
                onPressed: busy ? null : () => _poSimple(id, revision, 'decide', reviewHash: reviewHash, accept: true),
                style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md))),
                child: const Text('قبول', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5)),
              ),
              OutlinedButton(
                onPressed: busy ? null : () => _poSimple(id, revision, 'decide', reviewHash: reviewHash, accept: false),
                style: OutlinedButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md))),
                child: const Text('رفض', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
              ),
            ],
            if (canReceive)
              FilledButton(
                onPressed: busy ? null : () => _receiveOrder(o),
                style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md))),
                child: const Text('تسجيل استلام', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5)),
              ),
            if (canCancel)
              OutlinedButton(
                onPressed: busy ? null : () => _poSimple(id, revision, 'cancel'),
                style: OutlinedButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md))),
                child: const Text('إلغاء', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
              ),
            OutlinedButton(
              onPressed: busy ? null : () => _openDetail(o),
              style: OutlinedButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md))),
              child: const Text('التفصيل والإيصالات', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
            ),
          ]),
        ],
      ),
    );
  }

  Widget _detailCard() {
    final o = orderDetail!;
    final lines = serverRows(o['lines']);
    final received = (o['receivedSteps'] as List?)?.map((e) => serverInt(e)).toList() ?? [];
    return ServerCard(
      borderColor: A2Z.primaryOf(context).withValues(alpha: 0.3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const ServerSectionHeader(title: 'تفصيل آخر أمر مفتوح', icon: Icons.receipt_long_rounded),
          const SizedBox(height: 6),
          ServerInfoRow(label: 'الحالة', value: _poStateLabels[serverText(o, 'state')] ?? serverText(o, 'state'), icon: Icons.info_outline_rounded),
          for (var i = 0; i < lines.length; i++)
            ServerInfoRow(
              label: serverText(lines[i], 'name'),
              value: '${lines[i]['quantitySteps']} × ${serverMoney(lines[i]['unitCost'])} — مستلم ${i < received.length ? received[i] : 0}',
              icon: Icons.inventory_2_outlined,
            ),
          if (receipts.isNotEmpty) ...[
            const SizedBox(height: 8),
            const ServerSectionHeader(title: 'إيصالات الاستلام', icon: Icons.fact_check_outlined),
            for (final r in receipts)
              ServerInfoRow(label: serverText(r, 'documentRef'), value: serverText(r, 'createdAt').split('T').first, icon: Icons.receipt_outlined),
          ],
          const SizedBox(height: 8),
          ServerSecondaryButton(
            label: 'إغلاق التفصيل',
            icon: Icons.close_rounded,
            onPressed: () => setState(() => orderDetail = null),
          ),
        ],
      ),
    );
  }
}
