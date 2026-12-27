// ============================================================
// A2Z HORIZON — سلفة شحن الرصيد (v16.7 — ناتج الهندسة العكسية
// لتطبيقي جيب وكاش ONE)
// «شحن بالسلفة: اشترِ شحن الرصيد الآن بسقف محدد وسدد من أول تغذية»
// — سلفة حتى 5,000 ر.ي + رسوم 100 ر.ي تُخصم عند السداد
//   + سداد آلي من أول إيداع (مربوط بمحرك الإيداع) + سداد يدوي
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/engine_finance.dart' show FinanceEngine;
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/sheets.dart';
import '../common/widgets.dart';
import '../design/a2z_feedback.dart';
import 'customer_ops.dart' show PocketPicker;

class AirtimeAdvancePage extends StatefulWidget {
  const AirtimeAdvancePage({super.key});

  @override
  State<AirtimeAdvancePage> createState() => _AirtimeAdvancePageState();
}

class _AirtimeAdvancePageState extends State<AirtimeAdvancePage> {
  List<AirtimeAdvance> _advances = [];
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
      final advances = await app.fin.myAdvances(app.me!.id);
      if (!mounted) return;
      setState(() {
        _advances = advances;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _toast(String msg, {bool ok = true}) {
    if (!mounted) return;
    final dark = Theme.of(context).brightness == Brightness.dark;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg, style: TextStyle(color: dark ? Colors.black : Colors.white)),
      backgroundColor: ok ? A2Z.okOf(context) : A2Z.destructiveOf(context),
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
                icon: Icons.bolt_rounded,
                title: 'سلفة الشحن',
                sub: 'اشحن رصيدك الآن وسدد من أول إيداع — نمط جيب وكاش ONE',
                onBack: () => Navigator.pop(context),
              ),
            ),
            Expanded(
              child: _loading
                  // v16.46.3: هيكل قائمة بدل الدوار — السجل قائمة صفوف معروفة
                  ? const Padding(
                      padding: EdgeInsets.fromLTRB(16, 16, 16, 32),
                      child: A2ZSkeletonList(count: 3),
                    )
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                        children: [
                          _buildInfoCard(context),
                          const SizedBox(height: 14),
                          FilledButton.icon(
                            icon: const Icon(Icons.bolt_rounded),
                            label: const Text('اطلب سلفة شحن', style: TextStyle(fontWeight: FontWeight.w600)),
                            onPressed: _openTakeSheet,
                          ),
                          const SizedBox(height: 18),
                          if (_advances.isNotEmpty)
                            Text('سجل السلف', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: A2Z.inkOf(context))),
                          const SizedBox(height: 8),
                          ..._advances.map((a) => _AdvanceCard(adv: a, onChanged: _load, toast: _toast)),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoCard(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        // v16.42: تدرج ذهب الهوية (v16.39 سابقاً في المحفظة) بدل كهرمان 92400E→B45309 الدخيل
        gradient: const LinearGradient(colors: [A2Z.gold, A2Z.goldDark], begin: Alignment.topRight, end: Alignment.bottomLeft),
        borderRadius: BorderRadius.circular(20),
        boxShadow: A2ZShadow.raised(context),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(14)),
                child: const Icon(Icons.bolt_rounded, color: Colors.white, size: 26),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('سلفة فورية بلا تعقيد', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 15)),
                    Text('سقف ${Money.fmt(FinanceEngine.kAdvanceMax, withSymbol: true)} • رسوم ${Money.fmt(FinanceEngine.kAdvanceFee, withSymbol: true)}',
                        style: const TextStyle(color: Color(0xFFFFF8E1), fontSize: 11, fontFamily: 'A2Z')),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text('تُضاف السلفة فوراً لجيبك وتُسدد آلياً من أول إيداع قادم — أو سددها يدوياً متى شئت.',
              style: const TextStyle(color: Colors.white, fontSize: 11.5)),
        ],
      ),
    );
  }

  Future<void> _openTakeSheet() async {
    final app = context.read<AppState>();
    final pockets = await app.repo.pockets(app.me!.id);
    if (!mounted) return;
    final cash = pockets.where((p) => p.currency != null).toList();
    if (cash.isEmpty) return;
    final amountCtrl = TextEditingController();
    Pocket selected = cash.first;
    final openDebt = await app.fin.openAdvancesTotal(app.me!.id);
    if (!mounted) return;

    await A2ZBottomSheet.show(
      context: context,
      title: 'سلفة شحن جديدة',
      subtitle: openDebt > 0 ? 'لديك سلفة قائمة ${Money.fmt(openDebt, withSymbol: true)}' : 'لا توجد سلف قائمة',
      titleIcon: Icons.bolt_rounded,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: amountCtrl,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(labelText: 'مبلغ السلفة', suffixText: 'ر.ي', helperText: 'حتى 5,000 ر.ي'),
            ),
            const SizedBox(height: 12),
            PocketPicker(pockets: cash, selected: selected, onSelect: (p) => setSheet(() => selected = p)),
            const SizedBox(height: 16),
            FilledButton.icon(
              icon: const Icon(Icons.bolt_rounded),
              label: const Text('استلم السلفة الآن', style: TextStyle(fontWeight: FontWeight.w600)),
              onPressed: () async {
                final amt = int.tryParse(amountCtrl.text.trim()) ?? 0;
                final fin = context.read<AppState>().fin;
                final uid = context.read<AppState>().me!.id;
                final res = await fin.airtimeAdvanceTake(userId: uid, pocketId: selected.id, amount: amt);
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

class _AdvanceCard extends StatelessWidget {
  final AirtimeAdvance adv;
  final VoidCallback onChanged;
  final void Function(String msg, {bool ok}) toast;

  const _AdvanceCard({required this.adv, required this.onChanged, required this.toast});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final open = adv.isOpen;
    final accent = open ? A2Z.warnOf(context) : A2Z.okOf(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: cs.outline.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(open ? Icons.hourglass_top_rounded : Icons.check_circle_rounded,
                color: accent, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${Money.fmt(adv.amount, withSymbol: true)} + رسوم ${Money.fmt(adv.fee)}',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5, color: A2Z.inkOf(context), fontFamily: 'A2Z')),
                Text(adv.stateLabelAr, style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context))),
              ],
            ),
          ),
          if (open)
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: A2Z.primaryOf(context),
                foregroundColor: Theme.of(context).colorScheme.onPrimary,
                padding: const EdgeInsets.symmetric(horizontal: 12),
              ),
              icon: const Icon(Icons.payment_rounded, size: 16),
              label: const Text('سدد', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
              onPressed: () async {
                final res = await context.read<AppState>().fin.airtimeAdvanceRepay(userId: context.read<AppState>().me!.id, advanceId: adv.id);
                toast(res.message, ok: res.ok);
                if (res.ok) onChanged();
              },
            ),
        ],
      ),
    );
  }
}
