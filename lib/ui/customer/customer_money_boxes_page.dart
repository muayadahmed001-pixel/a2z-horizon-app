// ============================================================
// A2Z HORIZON — حصالات الإدخار (v16.7 — ناتج الهندسة العكسية لتطبيق جيب)
// «حدد هدفك وابدأ الادخار خطوة بخطوة حتى تصل إليه»
// — هدف مالي + إدخار يدوي/آلي + نسبة تقدم + سحب برمز تحقق
//   + حصالة بلون تختاره + سجل حركة داخلي
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/constants.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/sheets.dart';
import '../common/widgets.dart';
import 'customer_ops.dart' show PocketPicker;

const _boxColors = {
  'GOLD': Color(0xFFB45309),
  'TEAL': Color(0xFF0F766E),
  'ROSE': Color(0xFFBE185D),
  'VIOLET': Color(0xFF6D28D9),
};

class MoneyBoxesPage extends StatefulWidget {
  const MoneyBoxesPage({super.key});

  @override
  State<MoneyBoxesPage> createState() => _MoneyBoxesPageState();
}

class _MoneyBoxesPageState extends State<MoneyBoxesPage> {
  List<MoneyBox> _boxes = [];
  Map<int, List<MoneyBoxLog>> _logs = {};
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
      final boxes = await app.fin.myMoneyBoxes(app.me!.id);
      final logs = <int, List<MoneyBoxLog>>{};
      for (final b in boxes.take(6)) {
        logs[b.id] = await app.fin.moneyBoxLogs(b.id, limit: 8);
      }
      if (!mounted) return;
      setState(() {
        _boxes = boxes;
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
                icon: Icons.savings_rounded,
                title: 'حصالات الإدخار',
                sub: 'حدد هدفك وادخر خطوة بخطوة — نمط جيب',
                onBack: () => Navigator.pop(context),
              ),
            ),
            Expanded(
              child: _loading
                  ? const LoadingView()
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: _boxes.isEmpty
                          ? ListView(
                              children: [
                                const SizedBox(height: 60),
                                EmptyState(
                                  icon: Icons.savings_rounded,
                                  title: 'لا توجد حصالة بعد',
                                  sub: 'أنشئ حصالة وابدأ الإدخار لهدفك القادم',
                                ),
                              ],
                            )
                          : ListView(
                              padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                              children: [
                                ..._boxes.map((b) => _BoxCard(
                                      box: b,
                                      logs: _logs[b.id] ?? const [],
                                      onChanged: _load,
                                      toast: _toast,
                                    )),
                              ],
                            ),
                    ),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'moneyBoxFab',
        icon: const Icon(Icons.add_rounded),
        label: const Text('حصالة جديدة', style: TextStyle(fontWeight: FontWeight.w800)),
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
    final nameCtrl = TextEditingController();
    final goalCtrl = TextEditingController();
    final autoAmountCtrl = TextEditingController();
    Pocket selected = cash.first;
    String color = 'GOLD';
    String autoMode = 'MANUAL';

    await A2ZBottomSheet.show(
      context: context,
      title: 'حصالة جديدة',
      subtitle: 'ما هو هدفك؟ حدد الاسم والمبلغ',
      titleIcon: Icons.savings_rounded,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'اسم الهدف', hintText: 'مثل: دراجة لولدي، حج، وفرات'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: goalCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(labelText: 'مبلغ الهدف', suffixText: selected.currency ?? 'YER'),
              ),
              const SizedBox(height: 12),
              PocketPicker(pockets: cash, selected: selected, onSelect: (p) => setSheet(() => selected = p)),
              const SizedBox(height: 12),
              Text('اختر لون الحصالة', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: A2Z.ink3Of(context))),
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                children: _boxColors.entries
                    .map((e) => GestureDetector(
                          onTap: () => setSheet(() => color = e.key),
                          child: Container(
                            // هدف لمس 44×44 (الحد الأدنى للمس)
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: e.value,
                              shape: BoxShape.circle,
                              border: Border.all(color: color == e.key ? Colors.black : Colors.transparent, width: 3),
                            ),
                          ),
                        ))
                    .toList(),
              ),
              const SizedBox(height: 12),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'MANUAL', label: Text('يدوي')),
                  ButtonSegment(value: 'DAILY', label: Text('يومي')),
                  ButtonSegment(value: 'WEEKLY', label: Text('أسبوعي')),
                  ButtonSegment(value: 'MONTHLY', label: Text('شهري')),
                ],
                selected: {autoMode},
                onSelectionChanged: (s) => setSheet(() => autoMode = s.first),
              ),
              if (autoMode != 'MANUAL') ...[
                const SizedBox(height: 12),
                TextField(
                  controller: autoAmountCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: InputDecoration(
                      labelText: 'مبلغ الإدخار الآلي (${autoMode == 'DAILY' ? 'كل يوم' : autoMode == 'WEEKLY' ? 'كل أسبوع' : 'كل شهر'})',
                      suffixText: selected.currency ?? 'YER'),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton.icon(
                icon: const Icon(Icons.check_rounded),
                label: const Text('إنشاء الحصالة', style: TextStyle(fontWeight: FontWeight.w800)),
                onPressed: () async {
                  // تحقق قبل الإرسال — المحرك يتعامل بالوحدات الصغرى (0.01)
                  final cur = selected.currency ?? 'YER';
                  final goal = Money.parseCur(goalCtrl.text, cur: cur);
                  final autoAmt = autoMode == 'MANUAL' ? 0 : Money.parseCur(autoAmountCtrl.text, cur: cur);
                  if (nameCtrl.text.trim().isEmpty) {
                    _toast('اكتب اسم الهدف أولاً', ok: false);
                    return;
                  }
                  if (goal <= 0) {
                    _toast('حدد مبلغ الهدف (رقم أكبر من صفر)', ok: false);
                    return;
                  }
                  if (autoMode != 'MANUAL' && autoAmt <= 0) {
                    _toast('حدد مبلغ الإدخار الآلي (رقم أكبر من صفر)', ok: false);
                    return;
                  }
                  final fin = context.read<AppState>().fin;
                  final uid = context.read<AppState>().me!.id;
                  final res = await fin.moneyBoxCreate(
                    userId: uid,
                    pocketId: selected.id,
                    name: nameCtrl.text.trim(),
                    goalAmount: goal,
                    color: color,
                    autoMode: autoMode,
                    autoAmount: autoAmt,
                  );
                  if (!ctx.mounted) return;
                  _toast(res.message, ok: res.ok);
                  if (res.ok) {
                    Navigator.pop(ctx);
                    _load();
                  }
                },
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }
}

class _BoxCard extends StatelessWidget {
  final MoneyBox box;
  final List<MoneyBoxLog> logs;
  final VoidCallback onChanged;
  final void Function(String msg, {bool ok}) toast;

  const _BoxCard({required this.box, required this.logs, required this.onChanged, required this.toast});

  Color get _color => _boxColors[box.color] ?? _boxColors['GOLD']!;

  /// عملة جيب الحصالة (للوحدات الصغرى والرمز المعروض)
  Future<String?> _currencyOf(BuildContext context) async {
    try {
      final app = context.read<AppState>();
      final cached = app.userPockets.where((p) => p.id == box.pocketId);
      if (cached.isNotEmpty) return cached.first.currency;
      final list = await app.repo.pockets(app.me!.id);
      for (final p in list) {
        if (p.id == box.pocketId) return p.currency;
      }
      return 'YER';
    } catch (_) {
      return 'YER';
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final closed = box.status == 'CLOSED';
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: cs.outline.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(color: _color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(14)),
                child: Icon(box.isCompleted ? Icons.emoji_events_rounded : Icons.savings_rounded, color: _color),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(box.name, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: A2Z.inkOf(context)), maxLines: 1, overflow: TextOverflow.ellipsis),
                    Text('${box.statusLabelAr} • إدخار ${box.autoModeLabelAr}',
                        style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context))),
                  ],
                ),
              ),
              StatusChip(closed ? 'مغلقة' : box.isCompleted ? 'مكتملة' : 'مفتوحة', tone: closed ? 'mute' : box.isCompleted ? 'ok' : 'info', small: true),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(Money.fmt(box.savedAmount, withSymbol: true),
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: A2Z.inkOf(context), fontFamily: 'A2Z')),
              Text('الهدف ${Money.fmt(box.goalAmount)}',
                  style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context), fontFamily: 'A2Z')),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: box.progress,
              minHeight: 10,
              backgroundColor: cs.outline.withValues(alpha: 0.25),
              valueColor: AlwaysStoppedAnimation(_color),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('${(box.progress * 100).toStringAsFixed(1)}% مكتمل', style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context))),
              Text('المتبقي ${Money.fmt(box.remaining)}', style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context), fontFamily: 'A2Z')),
            ],
          ),
          if (logs.isNotEmpty) ...[
            const SizedBox(height: 10),
            ...logs.take(3).map((l) => Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    children: [
                      Icon(l.type == 'IN' ? Icons.add_circle_outline_rounded : Icons.remove_circle_outline_rounded,
                          size: 15, color: l.type == 'IN' ? const Color(0xFF15803D) : const Color(0xFFB91C1C)),
                      const SizedBox(width: 6),
                      Expanded(
                          child: Text(l.note ?? (l.type == 'IN' ? 'تغذية' : 'سحب'),
                              style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context)), maxLines: 1, overflow: TextOverflow.ellipsis)),
                      Text('${l.type == 'IN' ? '+' : '-'}${Money.fmt(l.amount)}',
                          style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              fontFamily: 'A2Z',
                              color: l.type == 'IN' ? const Color(0xFF15803D) : const Color(0xFFB91C1C))),
                    ],
                  ),
                )),
          ],
          if (!closed) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: _color),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('تغذية', style: TextStyle(fontWeight: FontWeight.w800)),
                    onPressed: () => _openFundSheet(context),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.lock_open_rounded, size: 18),
                    label: const Text('سحب', style: TextStyle(fontWeight: FontWeight.w800)),
                    onPressed: box.savedAmount <= 0 ? null : () => _openWithdrawSheet(context),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.outlined(
                  tooltip: 'حذف الحصالة',
                  onPressed: () => _confirmDelete(context),
                  icon: const Icon(Icons.delete_outline_rounded, size: 20),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _openFundSheet(BuildContext context) async {
    final amountCtrl = TextEditingController();
    final boxCurrency = await _currencyOf(context);
    if (!context.mounted) return;
    await A2ZBottomSheet.show(
      context: context,
      title: 'تغذية حصالة «${box.name}»',
      subtitle: 'كل فكة تقربك خطوة من هدفك',
      titleIcon: Icons.savings_rounded,
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: amountCtrl,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(labelText: 'المبلغ', suffixText: Currencies.symbolOf(boxCurrency ?? 'YER')),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            icon: const Icon(Icons.add_rounded),
            label: const Text('تغذية الآن', style: TextStyle(fontWeight: FontWeight.w800)),
            onPressed: () async {
              // الوحدات الصغرى (0.01) — النص 1000 يعني 1,000 من عملة الجيب
              final amt = Money.parseCur(amountCtrl.text, cur: boxCurrency ?? 'YER');
              if (amt <= 0) {
                toast('أدخل مبلغاً صحيحاً أكبر من صفر', ok: false);
                return;
              }
              final app = context.read<AppState>();
              final res = await app.fin.moneyBoxFund(userId: app.me!.id, boxId: box.id, amount: amt);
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

  Future<void> _openWithdrawSheet(BuildContext context) async {
    final app = context.read<AppState>();
    final amountCtrl = TextEditingController();
    final otpCtrl = TextEditingController();
    String? otp;
    final boxCurrency = await _currencyOf(context);
    try {
      otp = await app.fin.moneyBoxWithdrawOtp(userId: app.me!.id, boxId: box.id);
    } catch (_) {}
    if (!context.mounted) return;
    await A2ZBottomSheet.show(
      context: context,
      title: 'سحب من حصالة «${box.name}»',
      subtitle: 'نمط جيب: فتح الحصالة يتطلب رمز تحقق',
      titleIcon: Icons.lock_open_rounded,
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (otp != null) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF0F766E).withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF0F766E).withValues(alpha: 0.3)),
              ),
              child: Column(
                children: [
                  const Text('رمز التحقق للسحب', style: TextStyle(fontSize: 11)),
                  const SizedBox(height: 4),
                  Text(otp, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, letterSpacing: 4, fontFamily: 'A2Z')),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: amountCtrl,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(
                labelText: 'المبلغ المسحوب',
                suffixText: Currencies.symbolOf(boxCurrency ?? 'YER'),
                helperText: 'المحفوظ حالياً: ${Money.fmt(box.savedAmount, withSymbol: true, cur: boxCurrency ?? 'YER')}'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: otpCtrl,
            keyboardType: TextInputType.number,
            maxLength: 6,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(labelText: 'أدخل رمز التحقق', counterText: ''),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            icon: const Icon(Icons.lock_open_rounded),
            label: const Text('تأكيد السحب', style: TextStyle(fontWeight: FontWeight.w800)),
            onPressed: () async {
              final cur = boxCurrency ?? 'YER';
              final amt = Money.parseCur(amountCtrl.text, cur: cur);
              if (amt <= 0) {
                toast('أدخل مبلغاً صحيحاً أكبر من صفر', ok: false);
                return;
              }
              if (amt > box.savedAmount) {
                toast('المبلغ يتجاوز المحفوظ في الحصالة (${Money.fmt(box.savedAmount, withSymbol: true, cur: cur)})', ok: false);
                return;
              }
              if (otpCtrl.text.trim().length < 4) {
                toast('أدخل رمز التحقق الظاهر أعلاه', ok: false);
                return;
              }
              final res = await context.read<AppState>().fin.moneyBoxWithdraw(
                    userId: context.read<AppState>().me!.id,
                    boxId: box.id,
                    amount: amt,
                    otp: otpCtrl.text.trim(),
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
        title: const Text('حذف الحصالة؟'),
        content: Text('سيتم حذف «${box.name}» نهائياً. اسحب المدخر أولاً إن وجد.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حذف')),
        ],
      ),
    );
    if (ok != true) return;
    final res = await context.read<AppState>().fin.moneyBoxDelete(userId: context.read<AppState>().me!.id, boxId: box.id);
    toast(res.message, ok: res.ok);
    if (res.ok) onChanged();
  }
}
