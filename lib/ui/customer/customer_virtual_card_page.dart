// ============================================================
// A2Z HORIZON — البطاقة الافتراضية (v16.7 — ناتج الهندسة العكسية
// لتطبيقي محفظتي (تضامن موبايل) وجيب)
// «أصدر بطاقتك الافتراضية لمشترياتك Online — اشحنها وأدرها بذكاء»
// — رقم مولّد 16 خانة + CVV + لون تختاره + تجميد/تفعيل فوري
//   + كشف حركة البطاقة + رسوم إصدار
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/sheets.dart';
import '../common/widgets.dart';
import 'customer_ops.dart' show PocketPicker;

const _cardGradients = {
  'GOLD': [Color(0xFFB45309), Color(0xFF7C2D12)],
  'TEAL': [Color(0xFF0F766E), Color(0xFF134E4A)],
  'ROSE': [Color(0xFFBE185D), Color(0xFF831843)],
  'VIOLET': [Color(0xFF6D28D9), Color(0xFF312E81)],
  'NAVY': [Color(0xFF0F172A), Color(0xFF1E3A8A)],
};

class VirtualCardPage extends StatefulWidget {
  const VirtualCardPage({super.key});

  @override
  State<VirtualCardPage> createState() => _VirtualCardPageState();
}

class _VirtualCardPageState extends State<VirtualCardPage> {
  List<VirtualCard> _cards = [];
  Map<int, List<VirtualCardLog>> _logs = {};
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
      final cards = await app.fin.myVirtualCards(app.me!.id);
      final logs = <int, List<VirtualCardLog>>{};
      for (final c in cards.take(4)) {
        logs[c.id] = await app.fin.virtualCardLogs(c.id, limit: 10);
      }
      if (!mounted) return;
      setState(() {
        _cards = cards;
        _logs = logs;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _toast(String msg, {bool ok = true}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: ok ? const Color(0xFF15803D) : const Color(0xFFB91C1C),
      behavior: SnackBarBehavior.floating,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: cs.surface,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: SubPageHeader(
                icon: Icons.credit_card_rounded,
                title: 'البطاقة الافتراضية',
                sub: 'أصدر بطاقتك للشراء والسداد — نمط محفظتي وجيب',
                onBack: () => Navigator.pop(context),
              ),
            ),
            Expanded(
              child: _loading
                  ? const LoadingView()
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: _cards.isEmpty
                          ? ListView(
                              children: [
                                const SizedBox(height: 40),
                                EmptyState(
                                  icon: Icons.credit_card_off_rounded,
                                  title: 'لا توجد بطاقة بعد',
                                  sub: 'أنشئ بطاقتك الافتراضية الأولى أو اربط بطاقتك للبدء',
                                ),
                              ],
                            )
                          : ListView(
                              padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                              children: _cards.map((c) => _CardBlock(card: c, logs: _logs[c.id] ?? const [], onChanged: _load, toast: _toast)).toList(),
                            ),
                    ),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'vcardFab',
        icon: const Icon(Icons.add_card_rounded),
        label: const Text('إنشاء بطاقة', style: TextStyle(fontWeight: FontWeight.w800)),
        onPressed: _openCreateSheet,
      ),
    );
  }

  Future<void> _openCreateSheet() async {
    final app = context.read<AppState>();
    final pockets = await app.repo.pockets(app.me!.id);
    if (!mounted) return;
    final cash = pockets.where((p) => p.currency != null).toList();
    if (cash.isEmpty) return;
    final holderCtrl = TextEditingController(text: app.me?.name ?? '');
    Pocket selected = cash.first;
    String color = 'GOLD';

    await A2ZBottomSheet.show(
      context: context,
      title: 'إنشاء بطاقة افتراضية',
      subtitle: 'ستُربط البطاقة بجيبك — الشحن والسحب من الجيب مباشرة',
      titleIcon: Icons.credit_card_rounded,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: holderCtrl,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(labelText: 'اسم المالك على البطاقة (بالإنجليزية)'),
            ),
            const SizedBox(height: 12),
            PocketPicker(pockets: cash, selected: selected, onSelect: (p) => setSheet(() => selected = p)),
            const SizedBox(height: 12),
            Text('اختر خلفية البطاقة', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: A2Z.ink3Of(context))),
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              children: _cardGradients.entries
                  .map((e) => GestureDetector(
                        onTap: () => setSheet(() => color = e.key),
                        child: Container(
                          width: 56,
                          height: 36,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(colors: e.value),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: color == e.key ? Colors.black : Colors.transparent, width: 2.5),
                          ),
                        ),
                      ))
                  .toList(),
            ),
            const SizedBox(height: 8),
            Text('رسوم الإصدار: مجاناً في أصدار المنصة الأول (نمط محفظتي: رسوم إصدار فقط)',
                style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context))),
            const SizedBox(height: 14),
            FilledButton.icon(
              icon: const Icon(Icons.credit_card_rounded),
              label: const Text('إنشاء البطاقة الآن', style: TextStyle(fontWeight: FontWeight.w800)),
              onPressed: () async {
                final fin = context.read<AppState>().fin;
                final uid = context.read<AppState>().me!.id;
                final res = await fin.virtualCardCreate(
                  userId: uid,
                  pocketId: selected.id,
                  holderName: holderCtrl.text.trim(),
                  color: color,
                  issueFee: 0,
                );
                if (!ctx.mounted) return;
                Navigator.pop(ctx);
                _toast(res.message, ok: res.ok);
                if (res.ok) _load();
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

class _CardBlock extends StatelessWidget {
  final VirtualCard card;
  final List<VirtualCardLog> logs;
  final VoidCallback onChanged;
  final void Function(String msg, {bool ok}) toast;

  const _CardBlock({required this.card, required this.logs, required this.onChanged, required this.toast});

  List<Color> get _grad => _cardGradients[card.color] ?? _cardGradients['GOLD']!;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final grouped = <String>[];
    final n = card.cardNumber;
    for (int i = 0; i < n.length; i += 4) {
      grouped.add(n.substring(i, (i + 4).clamp(0, n.length)));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ===== البطاقة المرئية =====
        Container(
          height: 190,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: _grad, begin: Alignment.topRight, end: Alignment.bottomLeft),
            borderRadius: BorderRadius.circular(20),
            boxShadow: [BoxShadow(color: _grad.first.withValues(alpha: 0.35), blurRadius: 18, offset: const Offset(0, 8))],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Icon(Icons.nfc_rounded, color: Colors.white70, size: 20),
                  Text(card.isFrozen ? 'مجمّدة ❄️' : 'A2Z VIRTUAL',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 12, letterSpacing: 1.5)),
                ],
              ),
              const Spacer(),
              Text(grouped.join('  '),
                  style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w900, letterSpacing: 2.2, fontFamily: 'A2Z')),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('HOLDER', style: TextStyle(color: Colors.white60, fontSize: 8.5, letterSpacing: 1)),
                        Text(card.holderName, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w800), maxLines: 1, overflow: TextOverflow.ellipsis),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('CVV', style: TextStyle(color: Colors.white60, fontSize: 8.5, letterSpacing: 1)),
                      Text(card.cvv, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w900, fontFamily: 'A2Z')),
                    ],
                  ),
                  const SizedBox(width: 20),
                  const Icon(Icons.wifi_rounded, color: Colors.white70, size: 22),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: _grad.first),
                icon: const Icon(Icons.qr_code_2_rounded, size: 18),
                label: const Text('دفع بالبطاقة', style: TextStyle(fontWeight: FontWeight.w800)),
                onPressed: card.isFrozen ? null : () => _openPaySheet(context),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                icon: Icon(card.isFrozen ? Icons.play_circle_rounded : Icons.pause_circle_rounded, size: 18),
                label: Text(card.isFrozen ? 'إعادة التفعيل' : 'تجميد البطاقة', style: const TextStyle(fontWeight: FontWeight.w800)),
                onPressed: () async {
                  final res = await context.read<AppState>().fin.virtualCardToggle(userId: context.read<AppState>().me!.id, cardId: card.id);
                  toast(res.message, ok: res.ok);
                  if (res.ok) onChanged();
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.delete_outline_rounded, size: 18),
                label: const Text('حذف', style: TextStyle(fontWeight: FontWeight.w800)),
                onPressed: () => _confirmDelete(context),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        // ===== كشف حركة البطاقة =====
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: cs.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: cs.outline.withValues(alpha: 0.5)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('كشف حركة البطاقة', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5, color: A2Z.inkOf(context))),
              const SizedBox(height: 8),
              if (logs.isEmpty)
                Text('لا توجد حركات بعد — استخدم البطاقة لرؤية العمليات', style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context)))
              else
                ...logs.map((l) => Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        children: [
                          Icon(
                            l.type == 'RELOAD' ? Icons.add_circle_outline_rounded : l.type == 'PAY' ? Icons.shopping_bag_outlined : Icons.lock_outline_rounded,
                            size: 16,
                            color: l.type == 'PAY' ? const Color(0xFFB91C1C) : const Color(0xFF15803D),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(l.note ?? l.typeLabelAr, style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context)), maxLines: 1, overflow: TextOverflow.ellipsis),
                          ),
                          if (l.amount > 0)
                            Text('${l.type == 'PAY' ? '-' : '+'}${Money.fmt(l.amount)}',
                                style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    fontFamily: 'A2Z',
                                    color: l.type == 'PAY' ? const Color(0xFFB91C1C) : const Color(0xFF15803D))),
                        ],
                      ),
                    )),
            ],
          ),
        ),
        const SizedBox(height: 20),
      ],
    );
  }

  /// دفع بالبطاقة (نمط «توليد كود للتجارة الإلكترونية» في جيب ومحفظتي):
  /// أدخل المبلغ والوصف — يخصم من الجيب المرتبط ويسجل في كشف البطاقة
  /// ويعيد مرجع عملية يستخدم في الإثبات.
  Future<void> _openPaySheet(BuildContext context) async {
    final amountCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    await A2ZBottomSheet.show(
      context: context,
      title: 'دفع بالبطاقة الافتراضية',
      subtitle: 'المبلغ يُخصم من الجيب المرتبط ويُسجل في كشف البطاقة',
      titleIcon: Icons.qr_code_2_rounded,
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: amountCtrl,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(labelText: 'المبلغ', suffixText: 'ر.ي'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: noteCtrl,
            decoration: const InputDecoration(labelText: 'الوصف (اختياري)', hintText: 'مثل: اشتراك أو شراء أونلاين'),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            icon: const Icon(Icons.check_rounded),
            label: const Text('تأكيد الدفع', style: TextStyle(fontWeight: FontWeight.w800)),
            onPressed: () async {
              final amt = int.tryParse(amountCtrl.text.trim()) ?? 0;
              final res = await context.read<AppState>().fin.virtualCardPay(
                    userId: context.read<AppState>().me!.id,
                    cardId: card.id,
                    amount: amt,
                    note: noteCtrl.text.trim().isEmpty ? null : noteCtrl.text.trim(),
                  );
              if (!ctx.mounted) return;
              Navigator.pop(ctx);
              toast(res.message, ok: res.ok);
              if (res.ok) onChanged();
            },
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف البطاقة؟'),
        content: const Text('سيتم حذف البطاقة الافتراضية وسجلها نهائياً.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حذف')),
        ],
      ),
    );
    if (ok != true) return;
    final res = await context.read<AppState>().fin.virtualCardDelete(userId: context.read<AppState>().me!.id, cardId: card.id);
    toast(res.message, ok: res.ok);
    if (res.ok) onChanged();
  }
}
