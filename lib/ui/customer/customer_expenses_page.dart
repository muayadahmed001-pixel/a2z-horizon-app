// ============================================================
// A2Z HORIZON — إدارة المصروفات (v16.8 — REQ العميل)
// «إدارة المصروفات» — تسجيل مصروف بفئة وملاحظة، ملخص شهري بأعلى
// الفئات، اتجاه آخر 6 شهور، موازنة شهرية بسقف كلي وسقف لكل فئة
// مع تقدم الاستهلاك وتنبيه الاقتراب، وحذف المصروف.
// المستوحى من «مصروفات/دخل + تصدير» في جيب وكاش ONE — محلي كامل
// يعمل دون إنترنت، والمبالغ بوحدات 0.01 بدقة مالية مطلقة.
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

class CustomerExpensesPage extends StatefulWidget {
  const CustomerExpensesPage({super.key});

  @override
  State<CustomerExpensesPage> createState() => _CustomerExpensesPageState();
}

class _CustomerExpensesPageState extends State<CustomerExpensesPage> {
  bool _loading = true;
  Map<String, dynamic> _summary = {};
  List<Map<String, dynamic>> _trend = [];
  List<Expense> _items = [];
  late String _monthKey;
  String _categoryFilter = '';

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _monthKey = '${now.year}${now.month.toString().padLeft(2, '0')}';
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final app = context.read<AppState>();
      final uid = app.me!.id;
      final summary = await app.fin.expenseMonthSummary(uid, monthKey: _monthKey);
      final trend = await app.fin.expenseTrend(uid, months: 6);
      final items = await app.fin.expenseList(uid, monthKey: _monthKey, category: _categoryFilter.isEmpty ? null : _categoryFilter);
      if (!mounted) return;
      setState(() {
        _summary = summary;
        _trend = trend;
        _items = items;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _toast(String msg, {bool ok = true}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg, style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w700)),
      backgroundColor: ok ? const Color(0xFF15803D) : const Color(0xFFB91C1C),
      behavior: SnackBarBehavior.floating,
    ));
  }

  String _monthLabel(String mk) {
    const months = ['يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', 'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'];
    final m = int.tryParse(mk.length >= 6 ? mk.substring(4, 6) : '1') ?? 1;
    final y = int.tryParse(mk.substring(0, 4)) ?? DateTime.now().year;
    return '${months[(m - 1).clamp(0, 11)]} $y';
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final total = (_summary['total'] as int?) ?? 0;
    final count = (_summary['count'] as int?) ?? 0;
    final byCategory = (_summary['byCategory'] as List?)?.cast<Map<String, dynamic>>() ?? const [];
    final budgets = (_summary['budgets'] as Map?)?.cast<String, int>() ?? const {};
    final overallCap = budgets['__ALL__'] ?? 0;
    final budgetProgress = overallCap > 0 ? (total / overallCap).clamp(0.0, 1.0).toDouble() : 0.0;
    final nearBudget = overallCap > 0 && total >= overallCap * 0.8;
    final overBudget = overallCap > 0 && total > overallCap;

    final trendMax = _trend.fold<int>(1, (m, t) => (t['total'] as int) > m ? t['total'] as int : m);

    return Scaffold(
      backgroundColor: cs.surface,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: SubPageHeader(
                icon: Icons.pie_chart_rounded,
                title: 'إدارة المصروفات',
                sub: 'سجّل مصروفك واتبع الموازنة الشهرية',
                onBack: () => Navigator.pop(context),
              ),
            ),
            Expanded(
              child: _loading
                  ? const LoadingView()
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                        children: [
                          // ---------- بطاقة الملخص الشهري ----------
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              gradient: A2Z.balanceCardGradient,
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Icon(Icons.calendar_month_rounded, color: Colors.white70, size: 18),
                                    const SizedBox(width: 6),
                                    Text(
                                      'إجمالي مصروفات ${_monthLabel(_monthKey)}',
                                      style: const TextStyle(color: Colors.white70, fontSize: 12.5, fontWeight: FontWeight.w700),
                                    ),
                                    const Spacer(),
                                    // تبديل الشهر
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      icon: const Icon(Icons.chevron_right_rounded, color: Colors.white, size: 20),
                                      onPressed: () => _shiftMonth(-1),
                                    ),
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      icon: const Icon(Icons.chevron_left_rounded, color: Colors.white, size: 20),
                                      onPressed: () => _shiftMonth(1),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  Money.fmt(total, withSymbol: true),
                                  style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w900, fontFamily: 'A2Z'),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '$count عملية مسجلة هذا الشهر',
                                  style: const TextStyle(color: Colors.white70, fontSize: 11.5),
                                ),

                                // ---------- شريط الموازنة الكلية ----------
                                if (overallCap > 0) ...[
                                  const SizedBox(height: 12),
                                  Row(
                                    children: [
                                      const Expanded(
                                        child: Text('الموازنة الشهرية', style: TextStyle(color: Colors.white70, fontSize: 11.5, fontWeight: FontWeight.w700)),
                                      ),
                                      Text(
                                        '${Money.fmt(total)} / ${Money.fmt(overallCap)}',
                                        style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w800),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(6),
                                    child: LinearProgressIndicator(
                                      value: budgetProgress,
                                      minHeight: 8,
                                      backgroundColor: Colors.white.withValues(alpha: 0.2),
                                      valueColor: AlwaysStoppedAnimation(overBudget ? const Color(0xFFFCA5A5) : nearBudget ? const Color(0xFFFCD34D) : const Color(0xFF6EE7B7)),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    overBudget
                                        ? 'تجاوزت الموازنة بمقدار ${Money.fmt(total - overallCap, withSymbol: true)} — راجع أعلى الفئات'
                                        : nearBudget
                                            ? 'استهلكت ${(budgetProgress * 100).toStringAsFixed(0)}% من موازنتك — اقتربت من السقف'
                                            : 'استهلكت ${(budgetProgress * 100).toStringAsFixed(0)}% من موازنتك',
                                    style: const TextStyle(color: Colors.white70, fontSize: 10.5),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),

                          // ---------- اتجاه آخر 6 شهور ----------
                          if (_trend.any((t) => (t['total'] as int) > 0)) ...[
                            const SectionHead(icon: '📈', title: 'اتجاه المصروفات', sub: 'آخر 6 شهور — ارتفاع وهبوط الإنفاق'),
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: A2Z.softBgOf(context),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.4)),
                              ),
                              child: SizedBox(
                                height: 90,
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    for (final t in _trend)
                                      Expanded(
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(horizontal: 4),
                                          child: Column(
                                            mainAxisAlignment: MainAxisAlignment.end,
                                            children: [
                                              Text(
                                                _shortNum(t['total'] as int),
                                                style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: cs.onSurfaceVariant),
                                              ),
                                              const SizedBox(height: 4),
                                              Flexible(
                                                child: Container(
                                                  width: 18,
                                                  decoration: BoxDecoration(
                                                    color: (t['monthKey'] as String) == _monthKey
                                                        ? cs.primary
                                                        : cs.primary.withValues(alpha: 0.3),
                                                    borderRadius: BorderRadius.circular(6),
                                                  ),
                                                  height: (t['total'] as int) <= 0
                                                      ? 3
                                                      : ((t['total'] as int) / trendMax * 56).clamp(6.0, 56.0).toDouble(),
                                                ),
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                (t['monthKey'] as String).substring(4),
                                                style: TextStyle(fontSize: 9, color: cs.onSurfaceVariant, fontWeight: FontWeight.w700),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 14),
                          ],

                          // ---------- أعلى الفئات ----------
                          const SectionHead(icon: '🏷️', title: 'الفئات', sub: 'اضغط فئة لتصفية السجل — اضغط مطولاً لسقف الموازنة'),
                          const SizedBox(height: 8),
                          if (byCategory.isEmpty)
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: A2Z.softBgOf(context),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: const Text(
                                'لا مصروفات مسجلة هذا الشهر بعد — سجّل أول مصروف بزر «تسجيل مصروف»',
                                style: TextStyle(fontSize: 12, height: 1.5),
                              ),
                            )
                          else
                            ...byCategory.map((c) => _CategoryRow(
                                  category: c['category'] as String,
                                  total: c['total'] as int,
                                  count: c['count'] as int,
                                  monthTotal: total,
                                  cap: budgets[c['category']] ?? 0,
                                  selected: _categoryFilter == c['category'],
                                  onTap: () {
                                    setState(() => _categoryFilter = _categoryFilter == c['category'] ? '' : c['category'] as String);
                                    _load();
                                  },
                                  onLongPress: () => _openBudgetSheet(category: c['category'] as String),
                                )),

                          const SizedBox(height: 6),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton.icon(
                              onPressed: () => _openBudgetSheet(category: null),
                              icon: const Icon(Icons.savings_rounded, size: 16),
                              label: const Text('سقف الموازنة الكلي للشهر', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                            ),
                          ),
                          const SizedBox(height: 10),

                          // ---------- سجل المصروفات ----------
                          SectionHead(icon: '🧾', title: 'سجل المصروفات', sub: _categoryFilter == '' ? 'كل الفئات — اسحب المصروف لحذفه' : 'مصفى بفئة واحدة — إلغاء التصفية من الفئة'),
                          const SizedBox(height: 8),
                          if (_items.isEmpty)
                            const EmptyState(
                              icon: Icons.receipt_long_rounded,
                              title: 'لا مصروفات في هذا العرض',
                              sub: 'سجّل مصروفاً أو غيّر الشهر/الفئة',
                            )
                          else
                            ..._items.map((e) => Dismissible(
                                  key: ValueKey('exp-${e.id}'),
                                  direction: DismissDirection.endToStart,
                                  background: Container(
                                    alignment: Alignment.centerLeft,
                                    padding: const EdgeInsets.only(left: 18),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFB91C1C),
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: const Icon(Icons.delete_rounded, color: Colors.white, size: 22),
                                  ),
                                  confirmDismiss: (_) async => await _confirmDelete(e) == true,
                                  onDismissed: (_) => _deleteExpense(e),
                                  child: _ExpenseTile(expense: e),
                                )),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'expensesFab',
        icon: const Icon(Icons.add_rounded),
        label: const Text('تسجيل مصروف', style: TextStyle(fontWeight: FontWeight.w800)),
        onPressed: _openAddSheet,
      ),
    );
  }

  String _shortNum(int v) {
    if (v >= 1000000) return '${(v / 1000000).toStringAsFixed(1)}م';
    if (v >= 1000) return '${(v / 1000).toStringAsFixed(0)}ك';
    return v.toString();
  }

  void _shiftMonth(int dir) {
    final y = int.parse(_monthKey.substring(0, 4));
    final m = int.parse(_monthKey.substring(4));
    final d = DateTime(y, m + dir);
    setState(() {
      _monthKey = '${d.year}${d.month.toString().padLeft(2, '0')}';
      _categoryFilter = '';
    });
    _load();
  }

  Future<bool?> _confirmDelete(Expense e) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف المصروف؟', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
        content: Text(
          '${ExpenseCategories.iconOf(e.category)} ${ExpenseCategories.labelOf(e.category)} — ${Money.fmt(e.amount, withSymbol: true, cur: e.currency)}\nسيُحذف من الملخص والسجل نهائياً.',
          style: const TextStyle(fontSize: 12.5, height: 1.5),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFB91C1C)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteExpense(Expense e) async {
    final app = context.read<AppState>();
    final res = await app.fin.expenseDelete(userId: app.me!.id, expenseId: e.id);
    _toast(res.message, ok: res.ok);
    _load();
  }

  // ---------- ورقة تسجيل مصروف ----------
  Future<void> _openAddSheet() async {
    final amountCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    String category = 'FOOD_MARKET';
    final now = DateTime.now();
    DateTime spentAt = DateTime(now.year, now.month, now.day);
    final fin = context.read<AppState>().fin;

    await A2ZBottomSheet.show(
      context: context,
      title: 'تسجيل مصروف',
      subtitle: 'المبلغ والفئة والملاحظة — يظهر فوراً في الملخص',
      titleIcon: Icons.add_chart_rounded,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: amountCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: false),
              inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(12)],
              decoration: const InputDecoration(
                labelText: 'المبلغ',
                hintText: 'مثال: 5000',
                suffixText: 'ر.ي',
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final entry in ExpenseCategories.all.entries)
                  ChoiceChip(
                    label: Text(
                      '${entry.value.icon} ${entry.value.label}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: category == entry.key ? Colors.white : null,
                      ),
                    ),
                    selectedColor: Color(ExpenseCategories.colorOf(entry.key)),
                    selected: category == entry.key,
                    onSelected: (_) => setSheet(() => category = entry.key),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: noteCtrl,
              maxLength: 80,
              decoration: const InputDecoration(
                labelText: 'ملاحظة (اختياري)',
                hintText: 'مثال: بنزين الأسبوع، فاتورة كهرباء',
                counterText: '',
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const Icon(Icons.event_rounded, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'تاريخ المصروف: ${spentAt.year}/${spentAt.month.toString().padLeft(2, '0')}/${spentAt.day.toString().padLeft(2, '0')}',
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, fontFamily: 'A2Z'),
                  ),
                ),
                TextButton(
                  onPressed: () async {
                    final picked = await showDatePicker(
                      context: ctx,
                      initialDate: spentAt,
                      firstDate: DateTime(now.year - 2),
                      lastDate: now,
                    );
                    if (picked != null) setSheet(() => spentAt = picked);
                  },
                  child: const Text('تغيير', style: TextStyle(fontSize: 12)),
                ),
              ],
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: () async {
                final minor = Money.parseCur(amountCtrl.text);
                if (minor <= 0) {
                  _toast('أدخل مبلغاً صحيحاً', ok: false);
                  return;
                }
                final app = ctx.read<AppState>();
                final res = await fin.expenseAdd(
                  userId: app.me!.id,
                  category: category,
                  amount: minor,
                  note: noteCtrl.text,
                  spentAt: spentAt.toIso8601String(),
                );
                if (!ctx.mounted) return;
                Navigator.pop(ctx);
                _toast(res.message, ok: res.ok);
                _load();
              },
              icon: const Icon(Icons.check_rounded, size: 18),
              label: const Text('حفظ المصروف', style: TextStyle(fontWeight: FontWeight.w900)),
            ),
          ],
        ),
      ),
    );
  }

  // ---------- ورقة سقف الموازنة ----------
  Future<void> _openBudgetSheet({String? category}) async {
    final capCtrl = TextEditingController();
    final isOverall = category == null;
    final budgets = (_summary['budgets'] as Map?)?.cast<String, int>() ?? {};
    final current = isOverall ? (budgets['__ALL__'] ?? 0) : (budgets[category] ?? 0);
    if (current > 0) capCtrl.text = (current / 100).toStringAsFixed(0);
    final fin = context.read<AppState>().fin;

    await A2ZBottomSheet.show(
      context: context,
      title: isOverall ? 'سقف الموازنة الكلي' : 'سقف موازنة: ${ExpenseCategories.labelOf(category)}',
      subtitle: 'شهر ${_monthLabel(_monthKey)} — نصبه لكامل الشهر، وحذفه يعني بلا سقف',
      titleIcon: Icons.savings_rounded,
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: capCtrl,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(12)],
            decoration: const InputDecoration(
              labelText: 'سقف الموازنة الشهري',
              hintText: 'مثال: 50000 — اتركه فارغاً للإزالة',
              suffixText: 'ر.ي',
            ),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: () async {
              final text = capCtrl.text.replaceAll(',', '').trim();
              final minor = text.isEmpty ? 0 : Money.parseCur(text);
              final app = ctx.read<AppState>();
              final res = await fin.expenseBudgetSet(userId: app.me!.id, monthKey: _monthKey, category: category, cap: minor);
              if (!ctx.mounted) return;
              Navigator.pop(ctx);
              _toast(res.message, ok: res.ok);
              _load();
            },
            icon: const Icon(Icons.check_rounded, size: 18),
            label: const Text('حفظ السقف', style: TextStyle(fontWeight: FontWeight.w900)),
          ),
        ],
      ),
    );
  }
}

// ---------- صف فئة ----------
class _CategoryRow extends StatelessWidget {
  final String category;
  final int total;
  final int count;
  final int monthTotal;
  final int cap;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  const _CategoryRow({
    required this.category,
    required this.total,
    required this.count,
    required this.monthTotal,
    required this.cap,
    required this.selected,
    required this.onTap,
    required this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final color = Color(ExpenseCategories.colorOf(category));
    final share = monthTotal > 0 ? total / monthTotal : 0.0;
    final capProgress = cap > 0 ? (total / cap).clamp(0.0, 1.0).toDouble() : 0.0;
    final overCap = cap > 0 && total > cap;

    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selected ? color.withValues(alpha: 0.10) : A2Z.softBgOf(context),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? color.withValues(alpha: 0.5) : cs.outlineVariant.withValues(alpha: 0.4),
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: color.withValues(alpha: 0.14), shape: BoxShape.circle),
              alignment: Alignment.center,
              child: Text(ExpenseCategories.iconOf(category), style: const TextStyle(fontSize: 18)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          ExpenseCategories.labelOf(category),
                          style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 13),
                        ),
                      ),
                      Text(
                        Money.fmt(total, withSymbol: true),
                        style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 12.5, color: overCap ? const Color(0xFFB91C1C) : null),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: cap > 0 ? capProgress : share,
                      minHeight: 6,
                      backgroundColor: cs.outlineVariant.withValues(alpha: 0.35),
                      valueColor: AlwaysStoppedAnimation(overCap ? const Color(0xFFB91C1C) : color),
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    '$count عملية • ${(share * 100).toStringAsFixed(0)}% من الشهر${cap > 0 ? (overCap ? ' • تجاوز السقف!' : ' • ${(capProgress * 100).toStringAsFixed(0)}% من السقف') : ''}',
                    style: TextStyle(
                      fontSize: 10.5,
                      color: overCap ? const Color(0xFFB91C1C) : cs.onSurfaceVariant,
                      fontWeight: overCap ? FontWeight.w900 : FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------- بلاط مصروف ----------
class _ExpenseTile extends StatelessWidget {
  final Expense expense;
  const _ExpenseTile({required this.expense});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final color = Color(ExpenseCategories.colorOf(expense.category));
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: A2Z.softBgOf(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(color: color.withValues(alpha: 0.14), shape: BoxShape.circle),
            alignment: Alignment.center,
            child: Text(ExpenseCategories.iconOf(expense.category), style: const TextStyle(fontSize: 16)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  ExpenseCategories.labelOf(expense.category),
                  style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w800, fontSize: 12.5),
                ),
                if (expense.note != null && expense.note!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      expense.note!,
                      style: TextStyle(fontSize: 10.5, color: cs.onSurfaceVariant),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    Dates.fmtFull(expense.spentAt),
                    style: TextStyle(fontSize: 10, color: cs.onSurfaceVariant),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '-${Money.fmt(expense.amount, withSymbol: true, cur: expense.currency)}',
            style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 12.5, color: Color(0xFFB91C1C)),
          ),
        ],
      ),
    );
  }
}
