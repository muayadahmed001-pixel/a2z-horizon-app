// ============================================================
// A2Z HORIZON — الرصيد المستحق للتاجر (REQ العميل 2/12)
// «السرفر يصدر رصيد مستحق للتاجر فقط وقابل للتسوية بأي وقت»
// — يُصدر عن الدفع المباشر من المحفظة/البنك والقسائم وسلات
// الإهداء: يظهر هنا بنداً بنداً ويسويه التاجر جزئياً أو كلياً
// في أي وقت ليُودع في جيبه فوراً.
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';

class MerchantPendingView extends StatefulWidget {
  const MerchantPendingView({super.key});

  @override
  State<MerchantPendingView> createState() => _MerchantPendingViewState();
}

class _MerchantPendingViewState extends State<MerchantPendingView> {
  Map<String, Object?>? _summary;
  List<MerchantPendingItem> _items = [];
  bool _loading = true;
  bool _settling = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final app = context.read<AppState>();
      final summary = await app.fin.merchantPendingSummary(app.me!.id);
      final items = await app.fin.merchantPendingItems(app.me!.id);
      if (!mounted) return;
      setState(() {
        _summary = summary;
        _items = items;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _settle(String currency, int available) async {
    final ctrl = TextEditingController(text: (available ~/ 100).toString());
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: Container(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('تسوية الرصيد المستحق ($currency)', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17), textAlign: TextAlign.center),
                const SizedBox(height: 4),
                Text('المتاح ${Money.fmt(available, withSymbol: true, cur: currency)} — اتركه فارغاً أو اكتب المبلغ الكلي للتسوية الكلية، أو أدخل مبلغاً جزئياً',
                    style: TextStyle(fontSize: 11, color: A2Z.ink3Of(ctx), height: 1.5), textAlign: TextAlign.center),
                const SizedBox(height: 14),
                TextField(
                  controller: ctrl,
                  textDirection: TextDirection.ltr,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'المبلغ المراد تسويته ($currency) — فارغ = الكل',
                    prefixIcon: const Icon(Icons.local_atm_rounded),
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  icon: _settling
                      ? SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Theme.of(context).colorScheme.onPrimary))
                      : const Icon(Icons.done_all_rounded),
                  label: const Text('تسوية وإيداع في جيبي الآن', style: TextStyle(fontWeight: FontWeight.w900)),
                  onPressed: _settling
                      ? null
                      : () async {
                          final app = ctx.read<AppState>();
                          final raw = ctrl.text.trim().replaceAll(',', '');
                          final amt = raw.isEmpty ? null : Money.parseCur(raw, cur: currency);
                          setS(() => _settling = true);
                          final r = await app.fin.merchantPendingSettle(
                            merchantUserId: app.me!.id,
                            currency: currency,
                            amount: amt,
                          );
                          if (!ctx.mounted) return;
                          setS(() => _settling = false);
                          Navigator.pop(ctx);
                          if (!mounted) return;
                          toast(context, r.message, error: !r.ok);
                          if (r.ok) _load();
                        },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final totals = (_summary?['totals'] as Map<String, int>?) ?? const {};
    return Scaffold(
      appBar: AppBar(
        title: const Text('الرصيد المستحق', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
        elevation: 0,
      ),
      body: _loading
          ? const Center(child: LoadingView())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: cs.primary.withValues(alpha: 0.07),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: cs.primary.withValues(alpha: 0.3)),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.account_balance_wallet_rounded, color: cs.primary, size: 22),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'المبالغ التي دفعها العملاء مباشرة (محفظة إلكترونية/بنك/قسيمة/سلة إهداء) تبقى هنا «رصيداً مستحقاً» لك — وتسويها في أي وقت لتُودع في جيبك',
                            style: TextStyle(fontSize: 11, height: 1.6, fontWeight: FontWeight.w800, color: cs.onSurfaceVariant),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (totals.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 40),
                      child: EmptyState(
                        icon: Icons.inbox_rounded,
                        title: 'لا يوجد رصيد مستحق',
                        sub: 'عندما يدفع أحد العملاء مباشرة (محفظة/بنك/قسيمة/إهداء) يظهر المبلغ هنا',
                      ),
                    )
                  else ...[
                    for (final e in totals.entries)
                      Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: cs.surface,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: A2Z.okOf(context).withValues(alpha: 0.5), width: 1.4),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 46,
                              height: 46,
                              decoration: BoxDecoration(
                                color: A2Z.okOf(context).withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(13),
                              ),
                              child: Icon(Icons.pending_actions_rounded, color: A2Z.okOf(context)),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(Money.fmt(e.value, withSymbol: true, cur: e.key), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                                  Text('مستحق لك الآن — ${e.key}', style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context))),
                                ],
                              ),
                            ),
                            FilledButton.icon(
                              icon: const Icon(Icons.done_all_rounded, size: 16),
                              label: const Text('تسوية', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 11.5)),
                              onPressed: () => _settle(e.key, e.value),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 6),
                    Text('بنود الرصيد المستحق', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.inkOf(context))),
                    const SizedBox(height: 8),
                    ..._items.map((it) => Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: cs.surface,
                            borderRadius: BorderRadius.circular(13),
                            border: Border.all(color: cs.outline.withValues(alpha: 0.5)),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                it.status == 'PENDING'
                                    ? (it.kind == 'CREDIT' ? Icons.add_circle_outline_rounded : Icons.remove_circle_outline_rounded)
                                    : Icons.check_circle_outline_rounded,
                                size: 18,
                                color: it.status == 'PENDING'
                                    ? (it.kind == 'CREDIT' ? A2Z.okOf(context) : A2Z.destructiveOf(context))
                                    : A2Z.ink3Of(context),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      it.orderCode != null ? 'الطلب ${it.orderCode}' : (it.sourceLabel ?? 'بند'),
                                      style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12),
                                    ),
                                    Text(
                                      '${it.sourceLabel ?? ''} • ${_day(it.createdAt)}${it.status == 'SETTLED' ? ' • مسوّى' : ''}',
                                      style: TextStyle(fontSize: 10, color: A2Z.ink3Of(context)),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                '${it.kind == 'CREDIT' ? '+' : '−'}${Money.fmt(it.amount, withSymbol: true, cur: it.currency)}',
                                style: TextStyle(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 12,
                                  color: it.kind == 'CREDIT' ? A2Z.okOf(context) : A2Z.destructiveOf(context),
                                ),
                              ),
                            ],
                          ),
                        )),
                  ],
                ],
              ),
            ),
    );
  }

  String _day(String iso) {
    final d = DateTime.tryParse(iso);
    return d == null ? iso : '${d.year}/${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}';
  }
}
