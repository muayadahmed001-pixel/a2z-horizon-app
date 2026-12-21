// ============================================================
// A2Z HORIZON — أوراق العمليات المالية للعميل (M3 BottomSheets)
// كل عملية: اختيار جيب → مبلغ → مراجعة (مبلغ/عملة/الجيب) → تأكيد ذري
// REQ العميل 30/11: «سحب نقدي» اسمه «استرداد الرصيد» • YER أرقام صحيحة فقط
// • التحويلات بين العملاء ممنوعة (أُزيلت ورقة التحويل/الإهداء)
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/network/api_config.dart';
import '../pos/server_pos_view.dart';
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
    // v16.4x: اختيار الجيب في قائمة منسدلة بدل شرائح — القيمة بمعرّف الجيب
    return DropdownButtonFormField<int>(
      key: ValueKey('pocket-${selected?.id}'),
      initialValue: selected?.id,
      isExpanded: true,
      borderRadius: BorderRadius.circular(14),
      decoration: InputDecoration(
        labelText: 'من جيب',
        prefixIcon: const Icon(Icons.account_balance_wallet_outlined, size: 18),
        filled: true,
        fillColor: A2Z.softBgOf(context),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      ),
      items: [
        for (final p in list)
          DropdownMenuItem(
            value: p.id,
            child: Row(children: [
              Icon(Icons.account_balance_wallet_rounded, size: 17),
              const SizedBox(width: 8),
              Expanded(child: Text('${p.currency ?? 'معادن'} • ${Money.fmt(p.balance, cur: p.currency ?? 'YER')}')),
            ]),
          ),
      ],
      onChanged: (v) {
        if (v == null) return;
        onSelect(list.firstWhere((p) => p.id == v));
      },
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
                  const Text('تبديل عملة', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18), textAlign: TextAlign.center),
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
void showPosAuthSheet(BuildContext context) async {
  final prefs = await SharedPreferences.getInstance();
  if (!context.mounted) return;
  if ((prefs.getString(ApiConfig.tokenKey) ?? '').isNotEmpty) {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ServerPosView(cashier: false)));
    return;
  }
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
              const Text('تفويض نقطة البيع', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18), textAlign: TextAlign.center),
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
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(color: A2Z.secondaryContainer, borderRadius: BorderRadius.circular(14)),
                        child: Column(
                          children: [
                            QrVisual(text: code, size: 176),
                            const SizedBox(height: 10),
                            SelectableText(code, style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w900, letterSpacing: 8, color: A2Z.onPrimaryContainer, fontFamily: 'A2Z')),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text('اعرض الرمز للكاشير ليقوم بمسحه. لا تشاركه إلا لإتمام هذه العملية.',
                          style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context)), textAlign: TextAlign.center),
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
