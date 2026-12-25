// ============================================================
// A2Z HORIZON — مساحة التوريد المالي الخادمية
// تغطي: branch-supply-workspace / request-supply (v2 بمفتاح) /
// request-supply-status / resolve-supply-v2 / resolve-supply-status /
// void-supply-intent — الطلب لا يحرّك مالاً قبل موافقة مدير صندوق
// الفرع، والقرار المنفّذ يوثّق قيداً مركزياً.
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme.dart';
import '../../data/api/merchant_api.dart';
import '../../state/app_state.dart';
import '../common/server_ui_kit.dart';
import '../common/widgets.dart' show StatusChip;
import 'server_merchant_shared.dart';

const _supplyStateLabels = {
  'PENDING_APPROVAL': 'بانتظار موافقة مدير الصندوق',
  'EXECUTED': 'منفذ (قيد مركزي)',
  'REJECTED': 'مرفوض',
};

class MerchantSupplyWorkspaceView extends StatefulWidget {
  const MerchantSupplyWorkspaceView({super.key});

  @override
  State<MerchantSupplyWorkspaceView> createState() => _MerchantSupplyWorkspaceViewState();
}

class _MerchantSupplyWorkspaceViewState extends State<MerchantSupplyWorkspaceView>
    with MerchantServerScreenState {
  final api = MerchantApi.instance;
  Map<String, dynamic>? workspace;
  String? opKey;
  String? opKind; // request | resolve

  List<Map<String, dynamic>> get routes =>
      workspace == null ? <Map<String, dynamic>>[] : serverRows(workspace!['routes']);
  List<Map<String, dynamic>> get requests =>
      workspace == null ? <Map<String, dynamic>>[] : serverRows(workspace!['requests']);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => run(load));
  }

  Future<void> load() async {
    final res = await api.branchSupplyWorkspace();
    if (sessionValid) setState(() => workspace = res);
  }

  Future<void> _requestSupply(Map<String, dynamic> route) async {
    final amount = TextEditingController();
    final note = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.xl)),
        title: Text('طلب توريد — ${serverText(route, 'branchName')}', style: const TextStyle(fontWeight: FontWeight.w900)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('المركز المستلم: ${serverText(route, 'hqName')} • ${serverText(route, 'currency')}', style: const TextStyle(fontSize: 12.5)),
            const SizedBox(height: 10),
            TextField(controller: amount, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'المبلغ *', prefixIcon: Icon(Icons.payments_outlined))),
            const SizedBox(height: 8),
            TextField(controller: note, decoration: const InputDecoration(labelText: 'ملاحظة (اختياري)', prefixIcon: Icon(Icons.notes_outlined))),
            const SizedBox(height: 8),
            const Text('طلب فقط — لا حركة مالية قبل موافقة مدير صندوق الفرع', style: TextStyle(fontSize: 11, color: Colors.grey)),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md))),
            child: const Text('إرسال الطلب', style: TextStyle(fontWeight: FontWeight.w900)),
          ),
        ],
      ),
    );
    final amountText = amount.text.trim();
    final noteText = note.text.trim();
    amount.dispose();
    note.dispose();
    if (ok != true || !mounted || amountText.isEmpty) return;
    await run(() async {
      final key = MerchantApi.newKey();
      await api.requestSupply(
        branchWalletId: serverText(route, 'branchWalletId'),
        hqWalletId: serverText(route, 'hqWalletId'),
        currency: serverText(route, 'currency'),
        amount: amountText,
        note: noteText.isEmpty ? null : noteText,
        idempotencyKey: key,
      );
      if (!mounted) return;
      setState(() {
        opKey = key;
        opKind = 'request';
      });
      await load();
    });
  }

  Future<void> _resolve(Map<String, dynamic> req, bool approve) async {
    await run(() async {
      final key = MerchantApi.newKey();
      await api.resolveSupplyV2(
        requestId: serverText(req, 'id'),
        branchWalletId: serverText(req, 'branchWalletId'),
        hqWalletId: serverText(req, 'hqWalletId'),
        currency: serverText(req, 'currency'),
        amount: serverText(req, 'amount'),
        approve: approve,
        idempotencyKey: key,
      );
      if (!mounted) return;
      setState(() {
        opKey = key;
        opKind = 'resolve';
      });
      await load();
    });
  }

  /// إبطال نية غير مؤكدة بمفتاح نمط supply-48hex (خيار أمان عند فشل التأكيد).
  Future<void> _voidIntent() async {
    if (opKey == null) return;
    final hash = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.xl)),
        title: const Text('إبطال نية توريد غير مؤكدة', style: TextStyle(fontWeight: FontWeight.w900)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('للنوايا غير المنفذة فقط — العملية المنفذة تُسوّى ولا تُلغى.', style: TextStyle(fontSize: 12.5, height: 1.4)),
            const SizedBox(height: 8),
            TextField(controller: hash, decoration: const InputDecoration(labelText: 'بصمة الطلب (requestHash) *', prefixIcon: Icon(Icons.fingerprint_rounded))),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('رجوع')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md))),
            child: const Text('إبطال النية', style: TextStyle(fontWeight: FontWeight.w900)),
          ),
        ],
      ),
    );
    final hashText = hash.text.trim();
    hash.dispose();
    if (ok != true || !mounted || hashText.isEmpty) return;
    await run(() async {
      await api.voidSupplyIntent(
        action: opKind == 'resolve' ? 'resolve-supply-v2' : 'request-supply',
        requestHash: hashText,
      );
      if (!mounted) return;
      setState(() => opKey = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (context.watch<AppState>().me?.id == null) {
      return const Scaffold(body: Center(child: Text('انتهت جلسة الحساب')));
    }
    return ServerPage(
      title: 'مساحة التوريد المالي',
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
                    statusFn: opKind == 'resolve' ? api.resolveSupplyStatus : api.requestSupplyStatus,
                    title: opKind == 'resolve' ? 'قرار توريد' : 'طلب توريد',
                    receiptSummary: (r) {
                      final req = r['request'];
                      return req is Map<String, dynamic>
                          ? 'الطلب ${req['id']} — ${_supplyStateLabels[serverText(req, 'status')] ?? serverText(req, 'status')} — ${serverMoney(r['amount'])} ${r['currency']}'
                          : 'تمت العملية';
                    },
                    onResolved: () {},
                    onRetry: () => run(load),
                  ),
                const ServerSectionHeader(
                  title: 'مسارات فروعي المؤهلة للتوريد',
                  icon: Icons.alt_route_rounded,
                  subtitle: 'طلب توريد من رصيد الفرع إلى المركز — موافقة مدير صندوق الفرع شرط للتنفيذ',
                ),
                const SizedBox(height: 4),
                if (routes.isEmpty && !busy)
                  const ServerEmpty(title: 'لا توجد مسارات توريد مؤهلة', icon: Icons.alt_route_rounded),
                ...routes.map((r) => ServerCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            Container(
                              width: 30,
                              height: 30,
                              decoration: BoxDecoration(color: A2Z.softBgOf(context), borderRadius: BorderRadius.circular(9)),
                              child: Icon(Icons.account_balance_outlined, size: 16, color: A2Z.primaryOf(context)),
                            ),
                            const SizedBox(width: 8),
                            Expanded(child: Text('${serverText(r, 'branchName')} ← ${serverText(r, 'hqName')}', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5, color: A2Z.inkOf(context)))),
                            StatusChip(serverText(r, 'currency'), tone: 'info', small: true),
                          ]),
                          const SizedBox(height: 6),
                          ServerInfoRow(
                            label: 'الحالة',
                            value: r['canRequest'] == true ? 'جاهز للطلب (له مدير صندوق)' : 'عيّن مدير صندوق أولاً',
                            valueColor: r['canRequest'] == true ? A2Z.okOf(context) : A2Z.warnOf(context),
                            icon: Icons.verified_outlined,
                          ),
                          const SizedBox(height: 8),
                          ServerPrimaryButton(
                            label: 'طلب توريد',
                            icon: Icons.send_rounded,
                            onPressed: busy || r['canRequest'] != true ? null : () => _requestSupply(r),
                          ),
                        ],
                      ),
                    )),
                const SizedBox(height: 14),
                const ServerSectionHeader(title: 'طلبات التوريد (أحدث 50)', icon: Icons.receipt_long_rounded),
                const SizedBox(height: 4),
                if (requests.isEmpty && !busy) const ServerEmpty(title: 'لا توجد طلبات توريد', icon: Icons.receipt_long_outlined),
                ...requests.map((r) {
                  final status = serverText(r, 'status');
                  return ServerCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          Expanded(child: Text('${serverText(r, 'branchName')} ← ${serverText(r, 'hqName')}', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5, color: A2Z.inkOf(context)))),
                          StatusChip(_supplyStateLabels[status] ?? status, tone: status == 'EXECUTED' ? 'ok' : (status == 'REJECTED' ? 'bad' : 'warn'), small: true),
                        ]),
                        const SizedBox(height: 6),
                        Text('${serverMoney(r['amount'])} ${serverText(r, 'currency')}', style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 19, color: A2Z.goldDark)),
                        if (serverText(r, 'note').isNotEmpty) ServerInfoRow(label: 'ملاحظة', value: serverText(r, 'note'), icon: Icons.notes_outlined),
                        if (serverText(r, 'journalEntryId').isNotEmpty)
                          ServerInfoRow(label: 'القيد المنفذ', value: serverText(r, 'journalEntryId'), icon: Icons.book_rounded),
                        ServerInfoRow(label: 'أُنشئ', value: serverText(r, 'createdAt').split('T').first, icon: Icons.schedule_rounded),
                        if (serverText(r, 'resolvedAt').isNotEmpty)
                          ServerInfoRow(label: 'البَت', value: serverText(r, 'resolvedAt').split('T').first, icon: Icons.gavel_rounded),
                        const SizedBox(height: 8),
                        if (r['canApprove'] == true)
                          Row(children: [
                            Expanded(
                              child: FilledButton.icon(
                                onPressed: busy ? null : () => _resolve(r, true),
                                icon: const Icon(Icons.check_rounded, size: 18),
                                label: const Text('اعتماد وتنفيذ', style: TextStyle(fontWeight: FontWeight.w900)),
                                style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md))),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: busy ? null : () => _resolve(r, false),
                                icon: const Icon(Icons.close_rounded, size: 18),
                                label: const Text('رفض', style: TextStyle(fontWeight: FontWeight.w800)),
                                style: OutlinedButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md))),
                              ),
                            ),
                          ]),
                      ],
                    ),
                  );
                }),
                const SizedBox(height: 10),
                ServerSecondaryButton(
                  label: 'إبطال نية غير مؤكدة (أمان)',
                  icon: Icons.block_rounded,
                  onPressed: busy || opKey == null ? null : _voidIntent,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
