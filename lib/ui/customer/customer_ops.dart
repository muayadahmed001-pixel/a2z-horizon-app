// ============================================================
// A2Z HORIZON — أوراق العمليات المالية للعميل (M3 BottomSheets)
// كل عملية: اختيار جيب → مبلغ → مراجعة (مبلغ/عملة/الجيب) → تأكيد ذري
// REQ العميل 30/11: «سحب نقدي» اسمه «استرداد الرصيد» • YER أرقام صحيحة فقط
// • التحويلات بين العملاء ممنوعة (أُزيلت ورقة التحويل/الإهداء)
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';

/// لوحة مفاتيح المبلغ حسب العملة — YER أرقام صحيحة فقط (لا «سنتات» في الريال)
TextInputType _amountKeyboard(String cur) =>
    Money.inputDecimals(cur) == 0 ? TextInputType.number : const TextInputType.numberWithOptions(decimal: true);

/// قصر الإدخال على الأرقام في YER، أو أرقام وفاصلة عشرية في بقية العملات
List<TextInputFormatter> _amountFormatters(String cur) => [
      FilteringTextInputFormatter.allow(Money.inputDecimals(cur) == 0 ? RegExp(r'\d') : RegExp(r'[\d.,]')),
    ];

// ==================== لوحة اختيار الجيب ====================
class PocketPicker extends StatelessWidget {
  final List<Pocket> pockets;
  final Pocket? selected;
  final ValueChanged<Pocket> onSelect;
  final bool cashOnly;

  const PocketPicker({super.key, required this.pockets, required this.selected, required this.onSelect, this.cashOnly = true});

  @override
  Widget build(BuildContext context) {
    final list = cashOnly ? pockets.where((p) => p.currency != null).toList() : pockets;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('من جيب', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: A2Z.ink3Of(context))),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: list
              .map((p) => ChoiceChip(
                    label: Text('${p.currency ?? 'معادن'} • ${Money.fmt(p.balance, cur: p.currency ?? 'YER')}'),
                    selected: selected?.id == p.id,
                    onSelected: (_) => onSelect(p),
                  ))
              .toList(),
        ),
      ],
    );
  }
}

Future<List<Pocket>> _loadPockets(BuildContext context) async {
  final app = context.read<AppState>();
  return app.repo.pockets(app.me!.id);
}

void _resultToast(BuildContext context, dynamic r) {
  toast(context, r.message, error: !r.ok);
  if (r.ok) context.read<AppState>().bump();
}

/// حالة انتظار/خطأ موحدة لقوائم الجيوب داخل الأوراق — الإعادة تعيد بناء الورقة والاستعلام
Widget? _pocketSheetState(AsyncSnapshot<List<Pocket>> snap, VoidCallback onRetry) {
  if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
    return const SizedBox(height: 220, child: LoadingView());
  }
  if (snap.hasError) {
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [ErrorRetryCard(label: 'تعذر تحميل الجيوب', onRetry: onRetry)],
      ),
    );
  }
  return null;
}

// ==================== تغذية من جيب آخر (تبديل فوري بين الجيوب) ====================
void showDepositSheet(BuildContext context) {
  final amount = TextEditingController();
  Pocket? selected;
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: FutureBuilder<List<Pocket>>(
          future: _loadPockets(ctx),
          builder: (ctx, snap) {
            final state = _pocketSheetState(snap, () => setS(() {}));
            if (state != null) return state;
            final pockets = snap.data ?? [];
            if (selected == null && pockets.isNotEmpty) selected = pockets.first;
            final cur = selected?.currency ?? 'YER';
            return Container(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('تغذية الحساب', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18), textAlign: TextAlign.center),
                  const SizedBox(height: 4),
                  Text('تحويل فوري بين جيوبك — يُقيد فوراً في الجيب المختار بلا عمولة', style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context)), textAlign: TextAlign.center),
                  const SizedBox(height: 16),
                  if (pockets.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Text('لا توجد جيوب متاحة بعد', textAlign: TextAlign.center),
                    )
                  else ...[
                    PocketPicker(pockets: pockets, selected: selected, onSelect: (p) => setS(() => selected = p)),
                    const SizedBox(height: 14),
                    TextField(
                      controller: amount,
                      textDirection: TextDirection.ltr,
                      keyboardType: _amountKeyboard(cur),
                      inputFormatters: _amountFormatters(cur),
                      decoration: InputDecoration(labelText: 'المبلغ ($cur)', prefixIcon: const Icon(Icons.add_card)),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final quick in const [5000, 10000, 50000])
                          ActionChip(label: Text(Money.fmtInt(quick)), onPressed: () => amount.text = '$quick'),
                      ],
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () async {
                        final app = ctx.read<AppState>();
                        if (selected == null) {
                          toast(ctx, 'اختر الجيب أولاً', error: true);
                          return;
                        }
                        final amt = Money.parseCur(amount.text, cur: selected!.currency ?? 'YER');
                        if (amt <= 0) {
                          toast(ctx, 'أدخل مبلغاً صحيحاً', error: true);
                          return;
                        }
                        // تأكيد بالمبلغ قبل التنفيذ — الإضافة تتم على محفظة هذا الجهاز
                        final ok = await confirmMoney(ctx, title: 'مراجعة التغذية',
                            amountLine: '${Money.fmt(amt, withSymbol: true, cur: selected!.currency!)} إلى ${selected!.label}',
                            sub: 'يُضاف المبلغ إلى جيبك على هذا الجهاز فور التأكيد — راجع المبلغ والجيب قبل المتابعة', confirmLabel: 'تأكيد التغذية');
                        if (!ok || !ctx.mounted) return;
                        final r = await app.eng.deposit(userId: app.me!.id, pocketId: selected!.id, amount: amt, idemKey: 'dep:${app.me!.id}:${DateTime.now().millisecondsSinceEpoch}');
                        if (!ctx.mounted) return;
                        Navigator.pop(ctx);
                        _resultToast(context, r);
                      },
                      child: const Text('تغذية الآن'),
                    ),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    ),
  );
}

// ==================== استرداد الرصيد (محلي: من جيب إلى بنك الأمانة) ====================
void showWithdrawSheet(BuildContext context) {
  final amount = TextEditingController();
  Pocket? selected;
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: FutureBuilder<List<Pocket>>(
          future: _loadPockets(ctx),
          builder: (ctx, snap) {
            final pockets = (snap.data ?? []).where((p) => p.currency != null).toList();
            if (selected == null && pockets.isNotEmpty) selected = pockets.first;
            final cur = selected?.currency ?? 'YER';
            return Container(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('استرداد الرصيد', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18), textAlign: TextAlign.center),
                  const SizedBox(height: 16),
                  if (pockets.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Text('لا توجد جيوب نقدية متاحة بعد', textAlign: TextAlign.center),
                    )
                  else ...[
                    PocketPicker(pockets: pockets, selected: selected, onSelect: (p) => setS(() => selected = p)),
                    const SizedBox(height: 14),
                    TextField(
                      controller: amount,
                      textDirection: TextDirection.ltr,
                      keyboardType: _amountKeyboard(cur),
                      inputFormatters: _amountFormatters(cur),
                      decoration: InputDecoration(labelText: 'المبلغ ($cur) — المتاح ${Money.fmt(selected?.balance ?? 0, withSymbol: true, cur: cur)}', prefixIcon: const Icon(Icons.local_atm)),
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () async {
                        final app = ctx.read<AppState>();
                        if (selected == null) {
                          toast(ctx, 'اختر الجيب أولاً', error: true);
                          return;
                        }
                        final amt = Money.parseCur(amount.text, cur: selected!.currency ?? 'YER');
                        if (amt <= 0) {
                          toast(ctx, 'أدخل مبلغاً صحيحاً', error: true);
                          return;
                        }
                        final ok = await confirmMoney(ctx, title: 'مراجعة الاسترداد',
                            amountLine: '${Money.fmt(amt, withSymbol: true, cur: selected!.currency!)} من ${selected!.label}',
                            sub: 'مدين أمانة العملاء / دائن بنوك الأمانة', confirmLabel: 'تأكيد الاسترداد', danger: true);
                        if (!ok || !ctx.mounted) return;
                        final r = await app.eng.withdraw(userId: app.me!.id, pocketId: selected!.id, amount: amt, idemKey: 'wd:${app.me!.id}:${DateTime.now().millisecondsSinceEpoch}');
                        if (!ctx.mounted) return;
                        Navigator.pop(ctx);
                        _resultToast(context, r);
                      },
                      child: const Text('استرداد الآن'),
                    ),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    ),
  );
}

// ==================== تبديل عملة ====================
void showExchangeSheet(BuildContext context) {
  Pocket? from;
  Pocket? to;
  final amount = TextEditingController();
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: FutureBuilder<List<Pocket>>(
          future: _loadPockets(ctx),
          builder: (ctx, snap) {
            final state = _pocketSheetState(snap, () => setS(() {}));
            if (state != null) return state;
            final pockets = (snap.data ?? []).where((p) => p.currency != null).toList();
            if (from == null && pockets.isNotEmpty) from = pockets.first;
            if ((to == null || to!.id == from?.id) && pockets.length > 1) to = pockets.last;
            return Container(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('تبديل عملة 💱', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18), textAlign: TextAlign.center),
                  const SizedBox(height: 4),
                  Text('بين جيوبك — يمر عبر مقاصة الأمانة (رصيدها يبقى صفراً)', style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context)), textAlign: TextAlign.center),
                  const SizedBox(height: 16),
                  if (pockets.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Text('لا توجد جيوب نقدية متاحة بعد', textAlign: TextAlign.center),
                    )
                  else ...[
                    Row(children: [
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('من جيب', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: A2Z.ink3Of(context))),
                        DropdownButton<Pocket>(
                          value: from,
                          isExpanded: true,
                          underline: const SizedBox(),
                          items: pockets.map((p) => DropdownMenuItem(value: p, child: Text('${p.currency} • ${Money.fmt(p.balance)}'))).toList(),
                          onChanged: (p) => setS(() => from = p),
                        ),
                      ])),
                      const Padding(padding: EdgeInsets.symmetric(horizontal: 8), child: Icon(Icons.arrow_back, size: 18)),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('إلى جيب', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: A2Z.ink3Of(context))),
                        DropdownButton<Pocket>(
                          value: to,
                          isExpanded: true,
                          underline: const SizedBox(),
                          items: pockets.map((p) => DropdownMenuItem(value: p, child: Text('${p.currency} • ${Money.fmt(p.balance)}'))).toList(),
                          onChanged: (p) => setS(() => to = p),
                        ),
                      ])),
                    ]),
                    const SizedBox(height: 12),
                    TextField(
                      controller: amount,
                      textDirection: TextDirection.ltr,
                      keyboardType: _amountKeyboard(from?.currency ?? 'YER'),
                      inputFormatters: _amountFormatters(from?.currency ?? 'YER'),
                      onChanged: (_) => setS(() {}),
                      decoration: InputDecoration(labelText: 'المبلغ (${from?.currency ?? ''})', prefixIcon: const Icon(Icons.currency_exchange)),
                    ),
                    if (from!.currency != null && to!.currency != null && from!.currency != to!.currency)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text('الأسعار المعتمدة: 1 ${from!.currency} = ${(approvedRate(from!.currency!, to!.currency!)).toStringAsFixed(2)} ${to!.currency}', style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context))),
                      ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () async {
                        final app = ctx.read<AppState>();
                        final amt = Money.parseCur(amount.text, cur: from?.currency ?? 'YER');
                        if (amt <= 0 || from == null || to == null) {
                          toast(ctx, 'أكمل البيانات أولاً', error: true);
                          return;
                        }
                        final ok = await confirmMoney(ctx, title: 'مراجعة التبديل',
                            amountLine: '${Money.fmt(amt, withSymbol: true, cur: from!.currency!)} → جيب ${to!.currency}',
                            sub: 'السعر يُطبق من جدول العملات الإداري عند التنفيذ', confirmLabel: 'تبديل');
                        if (!ok || !ctx.mounted) return;
                        final r = await app.eng.exchange(userId: app.me!.id, fromPocketId: from!.id, toPocketId: to!.id, amount: amt, idemKey: 'ex:${app.me!.id}:${DateTime.now().millisecondsSinceEpoch}');
                        if (!ctx.mounted) return;
                        Navigator.pop(ctx);
                        _resultToast(context, r);
                      },
                      child: const Text('تبديل الآن'),
                    ),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    ),
  );
}

// ==================== تفويض نقطة البيع (رمز 6 خانات) ====================
void showPosAuthSheet(BuildContext context) {
  final amount = TextEditingController();
  showModalBottomSheet(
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
              const Text('تفويض نقطة البيع 🔐', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18), textAlign: TextAlign.center),
              const SizedBox(height: 4),
              Text('يولّد رمزاً من 6 خانات يعطيه الكاشير — صالح 5 دقائق لمرة واحدة وبسقف مبلغ. بلا رمز صالح لا يجوز الخصم من محفظتك.',
                  style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context), height: 1.7), textAlign: TextAlign.center),
              const SizedBox(height: 14),
              TextField(
                controller: amount,
                textDirection: TextDirection.ltr,
                keyboardType: _amountKeyboard('YER'),
                inputFormatters: _amountFormatters('YER'),
                decoration: const InputDecoration(labelText: 'سقف المبلغ المسموح (ر.ي — أرقام صحيحة)', prefixIcon: Icon(Icons.shield_outlined)),
              ),
              const SizedBox(height: 14),
              FilledButton(
                onPressed: () async {
                  final app = ctx.read<AppState>();
                  final amt = Money.parseCur(amount.text);
                  if (amt <= 0) {
                    toast(ctx, 'أدخل سقفاً صحيحاً', error: true);
                    return;
                  }
                  final r = await app.eng.createPosAuthCode(userId: app.me!.id, amount: amt);
                  if (!ctx.mounted) return;
                  if (!r.ok) {
                    toast(ctx, r.message, error: true);
                    return;
                  }
                  final code = (r.data['code'] ?? '') as String;
                  setS(() {});
                  await showDialog(context: ctx, builder: (dctx) => AlertDialog(
                    title: const Text('رمز التفويض'),
                    content: Column(mainAxisSize: MainAxisSize.min, children: [
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(color: A2Z.secondaryContainer, borderRadius: BorderRadius.circular(14)),
                        child: Text(code, style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900, letterSpacing: 8, color: A2Z.onPrimaryContainer, fontFamily: 'A2Z')),
                      ),
                      const SizedBox(height: 10),
                      Text('سقف ${Money.fmt(amt, withSymbol: true)} — صالح 5 دقائق — لمرة واحدة', style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context))),
                    ]),
                    actions: [FilledButton(onPressed: () => Navigator.pop(dctx), child: const Text('تم'))],
                  ));
                },
                child: const Text('توليد رمز'),
              ),
              const SizedBox(height: 10),
              FutureBuilder<List<Map<String, Object?>>>(
                future: _activeCodes(context),
                builder: (ctx, snap) {
                  if (snap.hasError) {
                    return TextButton.icon(
                      onPressed: () => setS(() {}),
                      icon: const Icon(Icons.refresh, size: 16),
                      label: const Text('تعذر تحميل الرموز النشطة — إعادة المحاولة', style: TextStyle(fontSize: 11)),
                    );
                  }
                  final codes = snap.data ?? [];
                  if (codes.isEmpty) return const SizedBox.shrink();
                  return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('رموز نشطة:', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
                    ...codes.map((c) => ListTile(dense: true, leading: const Icon(Icons.key), title: Text('${c['code']}', style: const TextStyle(fontWeight: FontWeight.w900, letterSpacing: 4)), subtitle: Text('سقف ${Money.fmt((c['amount'] ?? 0) as int, withSymbol: true)}', style: const TextStyle(fontSize: 11)))),
                  ]);
                },
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

Future<List<Map<String, Object?>>> _activeCodes(BuildContext context) async {
  final app = context.read<AppState>();
  return app.repo.activeAuthCodes(app.me!.id);
}

double approvedRate(String fromCur, String toCur) {
  const rates = {'YER': 1.0, 'SAR': 141.33, 'USD': 530.5, 'AED': 144.4, 'EGP': 11.4};
  return (rates[fromCur] ?? 1) / (rates[toCur] ?? 1);
}
