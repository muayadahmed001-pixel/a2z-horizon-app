// ============================================================
// A2Z HORIZON — القسائم (REQ العميل 2/12)
// «معك القسائم: إرسال قسيمة عشوائية أو إرسال قسيمة مخصصة برقم
// مستخدم. لكل قسيمة مدة صلاحية معينة ولا تقبل الاسترداد النقدي —
// تُستخدم للدفع والتسوق من خدمات المنصة أو استلام قسيمة.
// القسائم هي الإهداء: تهدي شخص آخر قسيمة. نحن كمنصة ممكن نعمل
// قسائم تسويقية وكذلك أصحاب المتاجر — والقسيمة مقفلة على المتجر
// فلا تقبل الدفع في متجر ثاني»
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';
import 'customer_ops.dart' show PocketPicker;

class VouchersPage extends StatefulWidget {
  const VouchersPage({super.key});

  @override
  State<VouchersPage> createState() => _VouchersPageState();
}

class _VouchersPageState extends State<VouchersPage> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);
  List<Voucher> _items = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final app = context.read<AppState>();
      final items = await app.fin.myVouchers(app.me!.id);
      if (!mounted) return;
      setState(() {
        _items = items;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openSendSheet() async {
    String mode = 'RANDOM';
    final amount = TextEditingController();
    final phone = TextEditingController();
    final note = TextEditingController();
    Pocket? selected;
    int days = 30;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: FutureBuilder<List<Pocket>>(
            future: context.read<AppState>().repo.pockets(context.read<AppState>().me!.id),
            builder: (ctx, snap) {
              final pockets = (snap.data ?? []).where((p) => p.currency != null).toList();
              if (selected == null && pockets.isNotEmpty) selected = pockets.first;
              final cur = selected?.currency ?? 'YER';
              return Container(
                padding: const EdgeInsets.all(20),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text('إرسال قسيمة 🎁', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18), textAlign: TextAlign.center),
                      const SizedBox(height: 4),
                      Text('قسيمة = قيمة مخزنة برمز — للدفع والتسوق فقط ولا تُسترد نقداً',
                          style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(ctx), height: 1.5), textAlign: TextAlign.center),
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          ChoiceChip(
                            label: const Text('عشوائية — رمز تشاركه لأي مستلم'),
                            selected: mode == 'RANDOM',
                            onSelected: (_) => setS(() => mode = 'RANDOM'),
                          ),
                          ChoiceChip(
                            label: const Text('مخصصة — برقم هاتف مستخدم'),
                            selected: mode == 'CUSTOM',
                            onSelected: (_) => setS(() => mode = 'CUSTOM'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (pockets.isNotEmpty) ...[
                        PocketPicker(pockets: pockets, selected: selected, onSelect: (p) => setS(() => selected = p)),
                        const SizedBox(height: 12),
                      ],
                      TextField(
                        controller: amount,
                        textDirection: TextDirection.ltr,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[\d.,]'))],
                        decoration: InputDecoration(labelText: 'قيمة القسيمة ($cur)', prefixIcon: const Icon(Icons.local_offer_rounded)),
                      ),
                      if (mode == 'CUSTOM') ...[
                        const SizedBox(height: 10),
                        TextField(
                          controller: phone,
                          keyboardType: TextInputType.phone,
                          textDirection: TextDirection.ltr,
                          decoration: const InputDecoration(
                            labelText: 'رقم هاتف المستلم (يصل تنبيه فوري)',
                            prefixIcon: Icon(Icons.phone_rounded),
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        children: [
                          for (final d in const [7, 30, 60, 90])
                            ChoiceChip(
                              label: Text('$d يوم'),
                              selected: days == d,
                              onSelected: (_) => setS(() => days = d),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: note,
                        decoration: const InputDecoration(labelText: 'ملاحظة (اختياري — مثلاً: عيدية سعيد)', prefixIcon: Icon(Icons.sticky_note_2_outlined)),
                      ),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        icon: const Icon(Icons.card_giftcard_rounded),
                        label: const Text('إصدار القسيمة'),
                        onPressed: () async {
                          final app = ctx.read<AppState>();
                          final amt = Money.parseCur(amount.text, cur: cur);
                          if (amt <= 0) {
                            toast(ctx, 'أدخل قيمة صحيحة', error: true);
                            return;
                          }
                          final ok = await confirmMoney(ctx,
                              title: 'مراجعة إصدار القسيمة',
                              amountLine: '${Money.fmt(amt, withSymbol: true, cur: cur)} — صالحة $days يوم',
                              sub: 'يُخصم المبلغ من جيبك إلى أمانة القسائم — القسيمة غير قابلة للاسترداد النقدي',
                              confirmLabel: 'إصدار');
                          if (!ok || !ctx.mounted) return;
                          final r = await app.fin.createVoucher(
                            issuerUserId: app.me!.id,
                            mode: mode,
                            amount: amt,
                            pocketId: selected!.id,
                            recipientPhone: mode == 'CUSTOM' ? phone.text : null,
                            expiresInDays: days,
                            note: note.text.trim().isEmpty ? null : note.text.trim(),
                          );
                          if (!ctx.mounted) return;
                          Navigator.pop(ctx);
                          toast(context, r.message, error: !r.ok);
                          if (r.ok) _load();
                        },
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Color _statusColor(BuildContext context, Voucher v) {
    final cs = Theme.of(context).colorScheme;
    if (v.usable) return A2Z.okOf(context);
    if (v.status == 'REDEEMED') return cs.primary;
    return A2Z.destructiveOf(context);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final me = context.watch<AppState>().me;
    final mine = _items.where((v) => v.senderUserId == me?.id).toList();
    final received = _items.where((v) => v.senderUserId != me?.id).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('القسائم', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
        elevation: 0,
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'voucher_add',
        onPressed: _openSendSheet,
        icon: const Icon(Icons.card_giftcard_rounded),
        label: const Text('إرسال قسيمة', style: TextStyle(fontWeight: FontWeight.w900)),
      ),
      body: Column(
        children: [
          Container(
            margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            decoration: BoxDecoration(
              color: cs.surfaceContainerHighest.withValues(alpha: 0.4),
              borderRadius: BorderRadius.circular(14),
            ),
            child: TabBar(
              controller: _tabs,
              dividerColor: Colors.transparent,
              labelStyle: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5),
              tabs: const [
                Tab(text: 'استلمتها', height: 36),
                Tab(text: 'أرسلتها', height: 36),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: LoadingView())
                : TabBarView(
                    controller: _tabs,
                    children: [
                      _buildList(received.isEmpty && mine.isEmpty ? _items.where((v) => v.senderUserId == null).toList() : received, emptyMsg: 'لا توجد قسائم مستلمة — قسائم الإهداء تصلك هنا مع تنبيه'),
                      _buildList(mine, emptyMsg: 'لم تُرسل قسائم بعد — اهدِ شخصاً قسيمة من زر «إرسال قسيمة»'),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildList(List<Voucher> list, {required String emptyMsg}) {
    if (list.isEmpty) {
      return ListView(children: [Padding(padding: const EdgeInsets.symmetric(vertical: 48), child: EmptyState(icon: Icons.local_offer_rounded, title: 'لا قسائم', sub: emptyMsg))]);
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
        children: [
          for (final v in list)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: v.usable ? A2Z.okOf(context).withValues(alpha: 0.5) : Theme.of(context).colorScheme.outline.withValues(alpha: 0.5),
                  width: v.usable ? 1.4 : 1,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: (v.usable ? A2Z.okOf(context) : A2Z.ink3Of(context)).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(v.usable ? Icons.redeem_rounded : Icons.redeem_outlined, color: v.usable ? A2Z.okOf(context) : A2Z.ink3Of(context)),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${Money.fmt(v.amount, withSymbol: true, cur: v.currency)}',
                              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
                            ),
                            Text(
                              '${v.kindLabelAr} • ${v.statusLabelAr} • صالحة حتى ${_dayOnly(v.expiresAt)}',
                              style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context)),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: _statusColor(context, v).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(v.statusLabelAr, style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, color: _statusColor(context, v))),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          decoration: BoxDecoration(
                            color: A2Z.softBgOf(context),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            v.code,
                            style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, letterSpacing: 1.5, fontSize: 13),
                            textDirection: TextDirection.ltr,
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'نسخ الرمز',
                        icon: const Icon(Icons.copy_rounded, size: 18),
                        onPressed: () async {
                          await Clipboard.setData(ClipboardData(text: v.code));
                          if (!mounted) return;
                          toast(context, 'نُسخ رمز القسيمة');
                        },
                      ),
                      if (v.senderUserId == context.watch<AppState>().me?.id && v.status == 'ACTIVE')
                        IconButton(
                          tooltip: 'إلغاء وإرجاع القيمة',
                          icon: Icon(Icons.cancel_outlined, size: 19, color: A2Z.destructiveOf(context)),
                          onPressed: () async {
                            final app = context.read<AppState>();
                            final r = await app.fin.cancelVoucher(userId: app.me!.id, voucherId: v.id);
                            if (!mounted) return;
                            toast(context, r.message, error: !r.ok);
                            if (r.ok) _load();
                          },
                        ),
                    ],
                  ),
                  if (v.storeId != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Row(
                        children: [
                          Icon(Icons.store_rounded, size: 13, color: A2Z.warnOf(context)),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text('مقفلة على متجر #${v.storeId} — لا تُقبل الدفع في متجر آخر',
                                style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: A2Z.warnOf(context))),
                          ),
                        ],
                      ),
                    ),
                  if (v.note != null && v.note!.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text('«${v.note}»', style: TextStyle(fontSize: 10.5, fontStyle: FontStyle.italic, color: A2Z.ink3Of(context))),
                    ),
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text('غير قابلة للاسترداد النقدي — للدفع والتسوق فقط. أدخل الرمز في خانة «قسيمة» عند الدفع',
                        style: TextStyle(fontSize: 9.5, color: A2Z.ink3Of(context), height: 1.5)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  String _dayOnly(String iso) {
    final d = DateTime.tryParse(iso);
    return d == null ? iso : '${d.year}/${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}';
  }
}
