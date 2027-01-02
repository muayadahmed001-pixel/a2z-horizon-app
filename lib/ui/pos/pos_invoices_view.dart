// ============================================================
// A2Z HORIZON — سجل فواتير نقطة البيع المتصل (كاشير)
// قائمة فواتير الفرع بترقيم صفحات (cursor) + تفاصيل الفاتورة:
// السطور، المرتجعات المسجلة (نقدي/رقمي/جزئي/مختلط)، تخصيص النقد،
// وطلب المرتجع النشط إن وجد.
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme.dart';
import '../../state/app_state.dart';
import '../../data/api/pos_market_api.dart';
import 'server_returns_view.dart' show shortRef;
import '../common/server_ui_kit.dart';
import '../customer/server_market_view.dart' show serverSelect;

/// شاشة تصفح الفواتير الصادرة من الكاشير في فرع
class PosInvoicesView extends StatefulWidget {
  const PosInvoicesView({super.key});
  @override
  State<PosInvoicesView> createState() => _PosInvoicesViewState();
}

class _PosInvoicesViewState extends State<PosInvoicesView> {
  final api = PosMarketApi.instance;
  List<Map<String, dynamic>> branches = [];
  String? branchId;
  List<Map<String, dynamic>> invoices = [];
  String? nextCursor;
  bool loading = false;
  String? error;
  Map<String, dynamic>? detail;
  int? account;
  bool get sameAccount => mounted && account != null && context.read<AppState>().me?.id == account;

  @override
  void initState() {
    super.initState();
    account = context.read<AppState>().me?.id;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) load();
    });
  }

  Future<void> run(Future<void> Function() fn) async {
    if (loading || !sameAccount) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      await fn();
    } catch (e) {
      if (sameAccount) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> load() => run(() async {
        final res = await api.posBranches();
        if (!sameAccount) return;
        setState(() => branches = serverRows(res['branches']));
      });

  Future<void> loadInvoices() => run(() async {
        if (branchId == null) return;
        final res = await api.posInvoices(branchId!);
        if (!sameAccount) return;
        setState(() {
          invoices = serverRows(res['invoices']);
          nextCursor = res['nextCursor']?.toString();
          detail = null;
        });
      });

  Future<void> loadMore() => run(() async {
        if (branchId == null || nextCursor == null) return;
        final res = await api.posInvoices(branchId!, cursor: nextCursor);
        if (!sameAccount) return;
        setState(() {
          invoices.addAll(serverRows(res['invoices']));
          nextCursor = res['nextCursor']?.toString();
        });
      });

  @override
  Widget build(BuildContext context) {
    final hasSession = context.watch<AppState>().hasServerSession;
    return ServerPage(
      title: 'فواتير نقطة البيع',
      actions: [IconButton(onPressed: loading ? null : load, tooltip: 'تحديث', icon: const Icon(Icons.refresh))],
      body: !hasSession
          ? ListView(padding: const EdgeInsets.all(16), children: const [
              ServerNotice(message: 'سجل الفواتير المتصل يتطلب جلسة خادم نشطة — سجّل الدخول ثم أعد المحاولة.'),
            ])
          : SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 620),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                    children: [
                      if (loading) const LinearProgressIndicator(),
                      const SizedBox(height: 6),
                      ServerSectionHeader(
                        title: 'فواتير الفرع الصادرة عنك',
                        icon: Icons.receipt_long_outlined,
                        subtitle: 'كل فاتورة تُعرض بسطورها ومرتجعاتها المسجلة وتخصيص النقد غير المودع',
                      ),
                      const SizedBox(height: 12),
                      if (branches.isEmpty && !loading && error == null)
                        const ServerEmpty(title: 'لا فروع كاشير مرتبطة بحسابك', icon: Icons.storefront_outlined),
                      if (branches.isNotEmpty)
                        ServerCard(
                          child: serverSelect(context, 'الفرع', branchId, {
                            for (final b in branches) serverText(b, 'id'): '${b['name'] ?? b['id']} · ${serverMoney(b['currency'])}'
                          }, loading ? null : (v) {
                            setState(() {
                              branchId = v;
                              invoices = [];
                              detail = null;
                              nextCursor = null;
                            });
                            loadInvoices();
                          }, Icons.store_outlined),
                        ),
                      if (error != null) ServerNotice(message: error!),
                      if (branchId != null) ...[
                        if (invoices.isEmpty && !loading) const ServerEmpty(title: 'لا فواتير بعد في هذا الفرع', icon: Icons.receipt_outlined),
                        ...invoices.map((inv) => _InvoiceTile(
                              invoice: inv,
                              expanded: detail?['id'] == inv['id'],
                              onTap: () => setState(() => detail = detail?['id'] == inv['id'] ? null : inv),
                            )),
                        if (nextCursor != null) ServerSecondaryButton(label: 'صفحة أحدث', icon: Icons.expand_more, onPressed: loading ? null : loadMore),
                      ],
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}

/// بطاقة فاتورة قابلة للتوسيع مع التفاصيل الكاملة
class _InvoiceTile extends StatelessWidget {
  final Map<String, dynamic> invoice;
  final bool expanded;
  final VoidCallback onTap;
  const _InvoiceTile({required this.invoice, required this.expanded, required this.onTap});

  String _methodLabel(String method) => switch (method) {
        'CASH' => 'نقدية',
        'DIGITAL' => 'رقمية',
        'SPLIT' => 'مختلطة',
        _ => method,
      };

  @override
  Widget build(BuildContext context) {
    final lines = serverRows(invoice['lines']);
    final cashReturn = serverMap(invoice['cashReturn']);
    final digitalReturn = serverMap(invoice['digitalReturn']);
    final partialReturns = serverRows(invoice['digitalPartialReturns']);
    final mixedReturns = serverRows(invoice['mixedReturns']);
    final activeIntent = serverMap(invoice['mixedCashActiveIntent']);
    final cashAllocation = serverMap(invoice['cashAllocation']);
    return ServerCard(
      borderColor: expanded ? A2Z.gold.withValues(alpha: 0.55) : null,
      child: InkWell(
        borderRadius: BorderRadius.circular(A2ZRadius.lg),
        onTap: onTap,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(color: A2Z.softBgOf(context), borderRadius: BorderRadius.circular(8)),
              child: Text(_methodLabel(serverText(invoice, 'paymentMethod')),
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 11, color: A2Z.primaryOf(context))),
            ),
            const SizedBox(width: 8),
            Expanded(child: Text('فاتورة ${shortRef(serverText(invoice, 'id'))}', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.inkOf(context)))),
            Text('${serverMoney(invoice['total'])} ${serverMoney(invoice['currency'])}',
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.inkOf(context))),
            Icon(expanded ? Icons.expand_less : Icons.expand_more, size: 20, color: A2Z.ink3Of(context)),
          ]),
          const SizedBox(height: 4),
          Text('${invoice['createdAt'] ?? ''}',
              style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context))),
          if (expanded) ...[
            const Divider(height: 16),
            ServerInfoRow(label: 'الإجمالي', value: '${serverMoney(invoice['total'])} ${serverMoney(invoice['currency'])}'),
            ServerInfoRow(label: 'النقدي', value: '${serverMoney(invoice['cashAmount'])} ${serverMoney(invoice['currency'])}', icon: Icons.payments_outlined),
            ServerInfoRow(label: 'الرقمي', value: '${serverMoney(invoice['digitalAmount'])} ${serverMoney(invoice['currency'])}', icon: Icons.account_balance_wallet_outlined),
            ServerInfoRow(label: 'عدد السطور', value: '${lines.length}'),
            const SizedBox(height: 6),
            for (final l in lines)
              Row(children: [
                SizedBox(
                    width: 26,
                    child: Text('سطر ${(serverNum(l['index']) ?? 0) + 1}', style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context)))),
                Expanded(
                    child: Text('${l['name'] ?? 'صنف'}${l['variantLabel'] != null ? ' (${l['variantLabel']})' : ''} ×${serverText(l, 'quantity')}',
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: A2Z.inkSoftOf(context)))),
                Text(serverMoney(l['lineTotal']),
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: A2Z.inkOf(context))),
              ]),
            if (cashReturn != null) ...[
              const Divider(height: 16),
              Text('مرتجع نقدي مسجل',
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12, color: A2Z.okOf(context))),
              ServerInfoRow(label: 'المبلغ', value: '${serverMoney(cashReturn['amount'])} ${serverMoney(invoice['currency'])}'),
              ServerInfoRow(label: 'السند', value: shortRef(serverText(cashReturn, 'id'))),
            ],
            if (digitalReturn != null) ...[
              const Divider(height: 16),
              Text('مرتجع رقمي كامل مسجل',
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12, color: A2Z.okOf(context))),
              ServerInfoRow(label: 'المبلغ', value: '${serverMoney(digitalReturn['amount'])} ${serverMoney(invoice['currency'])}'),
              ServerInfoRow(label: 'نقاط مستردة', value: serverText(digitalReturn, 'cashbackPoints')),
            ],
            if (partialReturns.isNotEmpty) ...[
              const Divider(height: 16),
              Text('مرتجعات رقمية جزئية (${partialReturns.length})',
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12, color: A2Z.okOf(context))),
              for (final r in partialReturns)
                ServerInfoRow(
                    label: '#${serverText(r, 'sequence')}',
                    value: '${serverMoney(r['amount'])} ${serverMoney(invoice['currency'])} · متبقٍ ${serverMoney(r['remainingAmount'])}'),
            ],
            if (mixedReturns.isNotEmpty) ...[
              const Divider(height: 16),
              Text('مرتجعات مختلطة (${mixedReturns.length})',
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12, color: A2Z.okOf(context))),
              for (final r in mixedReturns)
                ServerInfoRow(
                    label: '#${serverText(r, 'sequence')}',
                    value: 'نقدي ${serverMoney(r['cashAmount'])} · رقمي ${serverMoney(r['digitalAmount'])} ${serverMoney(invoice['currency'])}'),
            ],
            if (activeIntent != null) ...[
              const Divider(height: 16),
              Text('طلب مرتجع نقدي نشط: ${serverText(activeIntent, 'status')}',
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12, color: A2Z.warnOf(context))),
              ServerInfoRow(label: 'الجزء النقدي', value: '${serverMoney(activeIntent['cashAmount'])} ${serverMoney(invoice['currency'])}'),
              ServerInfoRow(label: 'الجزء الرقمي', value: '${serverMoney(activeIntent['digitalAmount'])} ${serverMoney(invoice['currency'])}'),
            ],
            if (cashAllocation != null) ...[
              const Divider(height: 16),
              Text('تخصيص النقد', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12, color: A2Z.inkOf(context))),
              ServerInfoRow(label: 'الحالة', value: serverText(cashAllocation, 'state')),
              ServerInfoRow(label: 'مودع', value: serverMoney(cashAllocation['deposited'] ?? '0')),
              ServerInfoRow(label: 'معلق', value: serverMoney(cashAllocation['pending'] ?? '0')),
            ],
          ],
        ]),
      ),
    );
  }
}
