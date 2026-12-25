// ============================================================
// A2Z HORIZON — فواتير الموردين وسدادها (خادمية)
// تغطي: supplier-invoices / supplier-invoice-status /
// supplier-invoice-issue / supplier-invoice-review /
// supplier-invoice-decide / supplier-invoice-withdraw /
// supplier-invoice-payment-review / supplier-invoice-pay /
// supplier-invoice-payment-abandon / supplier-invoice-payment-status.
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

const _invoiceStateLabels = {
  'SUBMITTED': 'مقدمة من المورد',
  'REVIEWED': 'راجعها المشتري',
  'APPROVED': 'معتمدة',
  'REJECTED': 'مرفوضة',
  'WITHDRAWN': 'مسحوبة',
};

class MerchantSupplierInvoicesView extends StatefulWidget {
  const MerchantSupplierInvoicesView({super.key, this.initialStoreId});
  final String? initialStoreId;

  @override
  State<MerchantSupplierInvoicesView> createState() => _MerchantSupplierInvoicesViewState();
}

class _MerchantSupplierInvoicesViewState extends State<MerchantSupplierInvoicesView>
    with MerchantServerScreenState {
  final api = MerchantApi.instance;
  List<ServerStoreRow> stores = [];
  ServerStoreRow? store;
  String tab = 'buyer'; // buyer | supplier

  List<Map<String, dynamic>> orders = [];
  String? selectedOrderId;
  Map<String, dynamic>? workspace;
  String? opKey;
  String? payOpKey;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => run(load));
  }

  List<Map<String, dynamic>> get invoices =>
      workspace == null ? <Map<String, dynamic>>[] : serverRows(workspace!['invoices']);
  List<Map<String, dynamic>> get receiptAvailability =>
      workspace == null ? <Map<String, dynamic>>[] : serverRows(workspace!['receiptAvailability']);

  Future<void> load() async {
    final res = await api.myStores();
    if (!sessionValid) return;
    setState(() => stores = merchantStoresOf(res));
    final target = stores.any((s) => s.id == (store?.id ?? widget.initialStoreId))
        ? (store?.id ?? widget.initialStoreId)
        : (stores.isEmpty ? null : stores.first.id);
    store = stores.isEmpty ? null : stores.firstWhere((s) => s.id == target, orElse: () => stores.first);
    await fetchTab();
  }

  Future<void> selectStore(ServerStoreRow? s) async {
    if (s == null || busy) return;
    setState(() {
      store = s;
      orders = [];
      workspace = null;
      selectedOrderId = null;
      opKey = null;
    });
    await run(fetchTab);
  }

  Future<void> fetchTab() async {
    if (tab == 'buyer' && store != null) {
      final res = await api.purchaseOrders(storeId: store!.id, branchWalletId: store!.branchWalletId);
      if (sessionValid) {
        setState(() => orders = serverRows(res['orders'])
            .where((o) => ['ACCEPTED', 'PARTIALLY_RECEIVED', 'RECEIVED'].contains(serverText(o, 'state')))
            .toList());
      }
    } else if (tab == 'supplier') {
      final tree = await api.client.get('/merchant/my-tree');
      if (!sessionValid) return;
      final hqs = serverRows(tree['hqs']).map((h) => serverText(h, 'id')).toList();
      final all = <Map<String, dynamic>>[];
      for (final hqId in hqs) {
        final res = await api.purchaseOrders(supplierHqWalletId: hqId);
        all.addAll(serverRows(res['orders']).where((o) => ['ACCEPTED', 'PARTIALLY_RECEIVED', 'RECEIVED'].contains(serverText(o, 'state'))));
      }
      if (sessionValid) setState(() => orders = all);
    }
    if (selectedOrderId != null) {
      await fetchWorkspace();
    }
  }

  Future<void> selectOrder(String? orderId) async {
    if (orderId == null) return;
    setState(() {
      selectedOrderId = orderId;
      workspace = null;
    });
    await run(fetchWorkspace);
  }

  Future<void> fetchWorkspace() async {
    if (selectedOrderId == null) return;
    final res = await api.supplierInvoices(orderId: selectedOrderId);
    if (sessionValid) setState(() => workspace = res);
  }

  // ================== إجراءات الفاتورة ==================
  Future<void> _invoiceAction(String action, Map<String, dynamic> invoice) async {
    await run(() async {
      final key = MerchantApi.newKey();
      final invoiceId = serverText(invoice, 'id');
      final revision = serverInt(invoice['revision']);
      final reviewHash = serverText(invoice, 'reviewHash');
      switch (action) {
        case 'review':
          await api.supplierInvoiceReview(
            invoiceId: invoiceId, expectedRevision: revision, reviewHash: reviewHash, idempotencyKey: key);
          break;
        case 'withdraw':
          final reason = await _askText('سبب سحب الفاتورة', 'سحب فاتورة المورد');
          if (reason == null || reason.trim().isEmpty) return;
          await api.supplierInvoiceWithdraw(
            invoiceId: invoiceId, expectedRevision: revision, reviewHash: reviewHash, reason: reason.trim(), idempotencyKey: key);
          break;
        case 'approve':
          await api.supplierInvoiceDecide(
            invoiceId: invoiceId, expectedRevision: revision, reviewHash: reviewHash, approve: true, idempotencyKey: key);
          break;
        case 'reject':
          final reason = await _askText('سبب الرفض', 'رفض فاتورة المورد');
          if (reason == null || reason.trim().isEmpty) return;
          await api.supplierInvoiceDecide(
            invoiceId: invoiceId, expectedRevision: revision, reviewHash: reviewHash, approve: false, reason: reason.trim(), idempotencyKey: key);
          break;
      }
      if (!mounted) return;
      setState(() => opKey = key);
      await fetchWorkspace();
    });
  }

  Future<String?> _askText(String title, String action) async {
    final ctrl = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.xl)),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w900)),
        content: TextField(controller: ctrl, decoration: const InputDecoration(labelText: 'السبب *', prefixIcon: Icon(Icons.notes_outlined))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md))),
            child: Text(action, style: const TextStyle(fontWeight: FontWeight.w900)),
          ),
        ],
      ),
    );
    ctrl.dispose();
    return result;
  }

  // ================== سداد الفاتورة ==================
  Future<void> _payInvoice(Map<String, dynamic> invoice) async {
    await run(() async {
      final review = await api.supplierInvoicePaymentReview(
        invoiceId: serverText(invoice, 'id'),
        expectedRevision: serverInt(invoice['revision']),
        reviewHash: serverText(invoice, 'reviewHash'),
      );
      if (!sessionValid) return;
      final pr = review['paymentReview'] is Map ? Map<String, dynamic>.from(review['paymentReview'] as Map) : <String, dynamic>{};
      final quoteKey = serverText(review, 'idempotencyKey');
      final quoteToken = serverText(review, 'quoteToken');
      final ok = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.xl)),
          title: const Text('معاينة سداد الفاتورة', style: TextStyle(fontWeight: FontWeight.w900)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ServerInfoRow(label: 'المبلغ', value: serverMoney(pr['amount']), valueColor: A2Z.goldDark, icon: Icons.payments_outlined),
              ServerInfoRow(label: 'من', value: serverText(pr, 'fromName'), icon: Icons.account_balance_rounded),
              ServerInfoRow(label: 'إلى', value: serverText(pr, 'toName'), icon: Icons.storefront_outlined),
              ServerInfoRow(label: 'العملة', value: serverText(pr, 'currency'), icon: Icons.attach_money_rounded),
              ServerInfoRow(label: 'مستند الفاتورة', value: serverText(pr, 'documentRef'), icon: Icons.receipt_long_rounded),
              const SizedBox(height: 8),
              Text(serverText(review, 'warning'), style: const TextStyle(fontSize: 11.5, color: Colors.redAccent, height: 1.4)),
              const SizedBox(height: 6),
              const Text('السداد يخص الفاتورة كاملة بقيد مركزي موثق — لا تكرره إن سددت خارجياً.', style: TextStyle(fontSize: 11, color: Colors.grey)),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, 'abandon'), child: const Text('تخلي عن المعاينة')),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, 'yes'),
              style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md))),
              child: const Text('تنفيذ السداد', style: TextStyle(fontWeight: FontWeight.w900)),
            ),
          ],
        ),
      );
      if (ok == 'abandon') {
        await api.supplierInvoicePaymentAbandon(
          invoiceId: serverText(invoice, 'id'),
          expectedRevision: serverInt(invoice['revision']),
          reviewHash: serverText(invoice, 'reviewHash'),
          quoteToken: quoteToken,
          idempotencyKey: quoteKey,
        );
        return;
      }
      if (ok != 'yes') return;
      await api.supplierInvoicePay(
        invoiceId: serverText(invoice, 'id'),
        expectedRevision: serverInt(invoice['revision']),
        reviewHash: serverText(invoice, 'reviewHash'),
        quoteToken: quoteToken,
        idempotencyKey: quoteKey,
      );
      if (!mounted) return;
      setState(() {
        payOpKey = quoteKey;
        opKey = quoteKey;
      });
      await fetchWorkspace();
    });
  }

  // ================== إصدار فاتورة (المورد) ==================
  Future<void> _issueInvoice() async {
    if (workspace == null || selectedOrderId == null) return;
    final available = receiptAvailability.where((r) => (serverInt(r['availableQuantitySteps'])) > 0).toList();
    if (available.isEmpty) {
      setState(() => error = 'لا توجد كميات مستلمة غير مفوترة');
      return;
    }
    final docCtrl = TextEditingController();
    final qtyCtrls = List.generate(available.length, (i) => TextEditingController(text: '${serverInt(available[i]['availableQuantitySteps'])}'));
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.xl)),
        title: const Text('إصدار فاتورة مورد', style: TextStyle(fontWeight: FontWeight.w900)),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(controller: docCtrl, decoration: const InputDecoration(labelText: 'رقم مستند الفاتورة *', prefixIcon: Icon(Icons.receipt_rounded))),
                const SizedBox(height: 8),
                for (var i = 0; i < available.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: TextField(
                      controller: qtyCtrls[i],
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: '${serverText(available[i], 'name')} — متاح ${serverInt(available[i]['availableQuantitySteps'])} × ${serverMoney(available[i]['unitCost'])}',
                        prefixIcon: const Icon(Icons.inventory_2_outlined),
                      ),
                    ),
                  ),
                const Text('المبلغ يُحسب من أسعار أمر الشراء — يجب أن يطابق الكميات', style: TextStyle(fontSize: 11, color: Colors.grey)),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md))),
            child: const Text('إصدار الفاتورة', style: TextStyle(fontWeight: FontWeight.w900)),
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
      final lines = <Map<String, dynamic>>[];
      var total = 0.0;
      for (var i = 0; i < available.length; i++) {
        final n = int.tryParse(values[i]) ?? -1;
        if (n <= 0) continue;
        if (n > serverInt(available[i]['availableQuantitySteps'])) throw Exception('كمية تتجاوز المتاح غير المفوتر');
        lines.add({'receiptId': serverText(available[i], 'receiptId'), 'index': serverInt(available[i]['index']), 'quantitySteps': n});
        total += (double.tryParse(serverMoney(available[i]['unitCost'])) ?? 0) * n;
      }
      if (lines.isEmpty) throw Exception('اختر كمية واحدة على الأقل');
      final declared = total.toStringAsFixed(2).replaceAll(RegExp(r'\.00$'), '');
      final key = MerchantApi.newKey();
      await api.supplierInvoiceIssue(
        orderId: selectedOrderId!,
        orderReviewHash: serverText(workspace!, 'orderReviewHash'),
        documentRef: doc,
        declaredTotal: declared,
        lines: lines,
        idempotencyKey: key,
      );
      if (!mounted) return;
      setState(() => opKey = key);
      await fetchWorkspace();
    });
  }

  @override
  Widget build(BuildContext context) {
    if (context.watch<AppState>().me?.id == null) {
      return const Scaffold(body: Center(child: Text('انتهت جلسة الحساب')));
    }
    return ServerPage(
      title: 'فواتير الموردين (خادمية)',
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
                    statusFn: (k) => payOpKey == k ? api.supplierInvoicePaymentStatus(k) : api.supplierInvoiceStatus(k),
                    title: 'فاتورة مورد',
                    receiptSummary: (r) {
                      final inv = r['invoice'];
                      if (inv is Map<String, dynamic>) {
                        return 'الفاتورة ${_invoiceStateLabels[serverText(inv, 'state')] ?? serverText(inv, 'state')} — ${serverMoney(inv['totalAmount'])} ${serverText(inv, 'currency')}';
                      }
                      final settlement = r['settlement'];
                      if (settlement is Map<String, dynamic>) {
                        return 'السداد: ${settlement['status']} — ${serverMoney(settlement['amount'])}';
                      }
                      return 'تمت العملية';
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
                        setState(() {
                          tab = v;
                          workspace = null;
                          selectedOrderId = null;
                          orders = [];
                        });
                        await fetchTab();
                      }),
                  Icons.receipt_long_rounded,
                ),
                const SizedBox(height: 14),
                if (tab == 'buyer' && store != null) MerchantStorePicker(stores: stores, selected: store?.id, onChanged: selectStore),
                const SizedBox(height: 12),
                if (orders.isNotEmpty) ...[
                  ServerSectionHeader(
                    title: 'أوامر مستلمة قابلة للفوترة',
                    icon: Icons.list_alt_rounded,
                    subtitle: tab == 'buyer' ? 'اختر أمراً لعرض فواتيره وسدادها' : 'اختر أمراً لإصدار فاتورتك عليه',
                  ),
                  const SizedBox(height: 6),
                  ...orders.map((o) {
                    final id = serverText(o, 'id');
                    final selected = selectedOrderId == id;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: ServerCard(
                        margin: EdgeInsets.zero,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(A2ZRadius.lg),
                          onTap: busy ? null : () => selectOrder(id),
                          child: Row(children: [
                            Icon(selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                                color: selected ? A2Z.primaryOf(context) : A2Z.ink3Of(context)),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text('${serverText(o, tab == 'buyer' ? 'supplierName' : 'storeName')} — ${serverMoney(o['totalAmount'])} ${serverText(o, 'currency')}',
                                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900)),
                                Text('${_poStateLabels[serverText(o, 'state')]} • ${serverText(o, 'receivedAt').split('T').first}', style: const TextStyle(fontSize: 11)),
                              ]),
                            ),
                          ]),
                        ),
                      ),
                    );
                  }),
                  const SizedBox(height: 8),
                ],
                if (workspace != null) ..._workspaceBody(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _workspaceBody() {
    final w = workspace!;
    final summary = w['summary'] is Map ? Map<String, dynamic>.from(w['summary'] as Map) : <String, dynamic>{};
    return [
      ServerCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const ServerSectionHeader(title: 'ملخص التسوية', icon: Icons.calculate_outlined),
            const SizedBox(height: 6),
            ServerInfoRow(label: 'قيمة المستلم', value: serverMoney(summary['receivedAmount']), icon: Icons.inventory_2_outlined),
            ServerInfoRow(label: 'التزام معتمد', value: serverMoney(summary['approvedLiabilityAmount']), valueColor: A2Z.okOf(context), icon: Icons.verified_outlined),
            ServerInfoRow(label: 'قيد مراجعة', value: serverMoney(summary['pendingReviewAmount']), valueColor: A2Z.warnOf(context), icon: Icons.hourglass_top_rounded),
            ServerInfoRow(label: 'غير مفوتر', value: serverMoney(summary['unallocatedAmount']), icon: Icons.call_split_rounded),
            ServerInfoRow(
              label: 'حالة السداد',
              value: const {
                'NOT_LINKED': 'لا سداد',
                'SETTLED': 'مسددة كاملة',
                'PARTIALLY_SETTLED': 'مسددة جزئياً',
                'REVIEW_REQUIRED': 'بحاجة مراجعة',
              }[serverText(summary, 'settlementStatus')] ??
                  serverText(summary, 'settlementStatus'),
              icon: Icons.account_balance_wallet_rounded,
            ),
          ],
        ),
      ),
      if (tab == 'supplier') ...[
        const SizedBox(height: 8),
        ServerPrimaryButton(
          label: 'إصدار فاتورة على المستلم غير المفوتر',
          icon: Icons.post_add_rounded,
          onPressed: busy ? null : _issueInvoice,
        ),
      ],
      const SizedBox(height: 12),
      ServerSectionHeader(
        title: 'كميات الاستلام غير المفوترة',
        icon: Icons.inventory_2_outlined,
        subtitle: 'إيصالات الاستلام الفعلية — مصدر أسطر الفاتورة',
      ),
      const SizedBox(height: 4),
      if (receiptAvailability.isEmpty) const ServerEmpty(title: 'كل الاستلام مفوتر', icon: Icons.inventory_2_outlined),
      ...receiptAvailability.map((r) => ServerCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Expanded(child: Text(serverText(r, 'name'), style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5, color: A2Z.inkOf(context)))),
                  Text('${serverInt(r['availableQuantitySteps'])} متاح', style: TextStyle(fontSize: 12, color: A2Z.okOf(context), fontWeight: FontWeight.w900)),
                ]),
                ServerInfoRow(label: 'مستلم', value: '${serverInt(r['quantitySteps'])} × ${serverMoney(r['unitCost'])}', icon: Icons.call_received_rounded),
                ServerInfoRow(label: 'مفوتر سابقاً', value: '${serverInt(r['allocatedQuantitySteps'])}', icon: Icons.receipt_long_rounded),
                if (serverText(r, 'receiptDocumentRef').isNotEmpty)
                  ServerInfoRow(label: 'مستند الاستلام', value: serverText(r, 'receiptDocumentRef'), icon: Icons.description_outlined),
              ],
            ),
          )),
      const SizedBox(height: 12),
      ServerSectionHeader(title: 'فواتير الأمر', icon: Icons.receipt_long_rounded),
      const SizedBox(height: 4),
      if (invoices.isEmpty) const ServerEmpty(title: 'لا توجد فواتير على هذا الأمر', icon: Icons.receipt_outlined),
      ...invoices.map((inv) {
        final state = serverText(inv, 'state');
        final settlement = inv['settlement'] is Map ? Map<String, dynamic>.from(inv['settlement'] as Map) : null;
        final isBuyer = tab == 'buyer';
        return ServerCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(color: A2Z.softBgOf(context), borderRadius: BorderRadius.circular(9)),
                  child: Icon(Icons.receipt_rounded, size: 16, color: A2Z.primaryOf(context)),
                ),
                const SizedBox(width: 8),
                Expanded(child: Text('مستند: ${serverText(inv, 'documentRef')}', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5, color: A2Z.inkOf(context)))),
                StatusChip(_invoiceStateLabels[state] ?? state, tone: state == 'APPROVED' ? 'ok' : (state == 'REJECTED' || state == 'WITHDRAWN' ? 'bad' : 'warn'), small: true),
              ]),
              const SizedBox(height: 6),
              ServerInfoRow(label: 'المبلغ', value: '${serverMoney(inv['totalAmount'])} ${serverText(inv, 'currency')}', valueColor: A2Z.goldDark, icon: Icons.payments_outlined),
              ServerInfoRow(label: 'النسخة', value: '${serverInt(inv['revision'])}', icon: Icons.history_rounded),
              for (final l in serverRows(inv['lines']).take(4))
                ServerInfoRow(label: serverText(l, 'name'), value: '${l['quantitySteps']} × ${serverMoney(l['unitCost'])}', icon: Icons.inventory_2_outlined),
              if (settlement != null)
                ServerInfoRow(
                  label: 'السداد',
                  value: '${settlement['status']} — ${serverMoney(settlement['amount'])} (قيد ${settlement['journalEntryNumber'] ?? '—'})',
                  valueColor: settlement['status'] == 'SETTLED' ? A2Z.okOf(context) : A2Z.warnOf(context),
                  icon: Icons.account_balance_rounded,
                ),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                if (isBuyer && state == 'SUBMITTED')
                  FilledButton.tonal(
                    onPressed: busy ? null : () => _invoiceAction('review', inv),
                    style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md))),
                    child: const Text('مراجعة', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5)),
                  ),
                if (isBuyer && state == 'REVIEWED') ...[
                  FilledButton.tonal(
                    onPressed: busy ? null : () => _invoiceAction('approve', inv),
                    style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md))),
                    child: const Text('اعتماد', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5)),
                  ),
                  OutlinedButton(
                    onPressed: busy ? null : () => _invoiceAction('reject', inv),
                    style: OutlinedButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md))),
                    child: const Text('رفض بسبب', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
                  ),
                ],
                if (isBuyer && state == 'APPROVED' && settlement == null)
                  FilledButton(
                    onPressed: busy ? null : () => _payInvoice(inv),
                    style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md))),
                    child: const Text('سداد الفاتورة', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5)),
                  ),
                if (!isBuyer && (state == 'SUBMITTED' || state == 'REVIEWED'))
                  OutlinedButton(
                    onPressed: busy ? null : () => _invoiceAction('withdraw', inv),
                    style: OutlinedButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md))),
                    child: const Text('سحب الفاتورة', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
                  ),
              ]),
            ],
          ),
        );
      }),
    ];
  }
}

const _poStateLabels = {
  'ACCEPTED': 'مقبول',
  'PARTIALLY_RECEIVED': 'مستلم جزئياً',
  'RECEIVED': 'مستلم كاملاً',
};
