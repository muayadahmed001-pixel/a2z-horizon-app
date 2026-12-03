// ============================================================
// A2Z HORIZON — «حساباتي» — الحسابات المحفوظة (REQ العميل v16.9.6 — الخيار الأول)
// «تدخل بيانات حسابك في بنك الكريمي أو وان كاش أو جيب أو جوالي وتحفظها
// لتستخدمها في الدفع أو التغذية أو الاسترداد — العملية فورية عبر الـ API
// بدون ما تحتاج كل مرة تدخل بيانات حسابك»
// (الصفحة نفسها كانت «وسائل الدفع» — أعيدت تسميتها وأضيف المزودون اليمنيون)
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';

class PaymentMethodsPage extends StatefulWidget {
  const PaymentMethodsPage({super.key});

  @override
  State<PaymentMethodsPage> createState() => _PaymentMethodsPageState();
}

class _PaymentMethodsPageState extends State<PaymentMethodsPage> {
  List<PaymentMethod> _items = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final app = context.read<AppState>();
      final items = await app.fin.listPaymentMethods(app.me!.id);
      if (!mounted) return;
      setState(() {
        _items = items;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'تعذر تحميل حساباتك المحفوظة';
        _loading = false;
      });
    }
  }

  IconData _kindIcon(String kind) => switch (kind) {
        'BANK' => Icons.account_balance_rounded,
        'CARD' => Icons.credit_card_rounded,
        _ => Icons.account_balance_wallet_rounded,
      };

  Color _kindTint(String kind) => switch (kind) {
        'BANK' => const Color(0xFF0F766E),
        'CARD' => const Color(0xFF7C3AED),
        _ => const Color(0xFFB45309),
      };

  /// v16.9.6 (REQ العميل): المزودون اليمنيون الأربعة — اختيار سريع يملأ
  /// البيانات تلقائياً فلا تكتب إلا رقم حسابك واسمك
  static const _yemeniProviders = <(String, String, String)>{
    ('كريمي', 'BANK', 'بنك الكريمي'),
    ('وان كاش', 'EWALLET', 'وان كاش ONE Cash'),
    ('جيب', 'EWALLET', 'محفظة جيب Jaib'),
    ('جوالي', 'EWALLET', 'محفظة جوالي Jawali'),
  };

  Future<void> _openAddSheet() async {
    String kind = 'EWALLET';
    final provider = TextEditingController();
    final holder = TextEditingController();
    final number = TextEditingController();
    final phone = TextEditingController();
    String currency = 'YER';

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: Container(
            padding: const EdgeInsets.all(20),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('إضافة حساب', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18), textAlign: TextAlign.center),
                  const SizedBox(height: 4),
                  Text('حفظ بيانات حسابك لاستخدامها فوراً في التغذية والدفع والاسترداد',
                      style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(ctx)), textAlign: TextAlign.center),
                  const SizedBox(height: 14),
                  // v16.9.6: المزودون اليمنيون — اختيار واحد يضبط النوع والجهة تلقائياً
                  Text('حساباتك السريعة:', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: A2Z.ink3Of(ctx))),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final p in _yemeniProviders)
                        ActionChip(
                          avatar: Icon(
                            p.$2 == 'BANK' ? Icons.account_balance_rounded : Icons.account_balance_wallet_rounded,
                            size: 16,
                          ),
                          label: Text(p.$1, style: const TextStyle(fontWeight: FontWeight.w900)),
                          onPressed: () => setS(() {
                            kind = p.$2;
                            provider.text = p.$3;
                          }),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text('أو نوع آخر:', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: A2Z.ink3Of(ctx))),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final k in const [
                        ('EWALLET', 'محفظة إلكترونية', Icons.account_balance_wallet_rounded),
                        ('BANK', 'حساب بنكي', Icons.account_balance_rounded),
                        ('CARD', 'بطاقة', Icons.credit_card_rounded),
                      ])
                        ChoiceChip(
                          label: Text(k.$2),
                          selected: kind == k.$1,
                          avatar: Icon(k.$3, size: 16),
                          onSelected: (_) => setS(() => kind = k.$1),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: provider,
                    decoration: InputDecoration(
                      labelText: kind == 'BANK' ? 'اسم البنك' : kind == 'CARD' ? 'جهة إصدار البطاقة' : 'اسم المحفظة (جوالي / ون كاش / جيب...)',
                      prefixIcon: Icon(_kindIcon(kind)),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: holder,
                    decoration: const InputDecoration(labelText: 'اسم صاحب الحساب (الاسم الرباعي)', prefixIcon: Icon(Icons.person_outline)),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: number,
                    keyboardType: TextInputType.number,
                    textDirection: TextDirection.ltr,
                    decoration: InputDecoration(
                      labelText: kind == 'CARD' ? 'رقم البطاقة' : kind == 'BANK' ? 'رقم الحساب / الآيبان' : 'رقم المحفظة',
                      prefixIcon: const Icon(Icons.numbers_rounded),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: phone,
                    keyboardType: TextInputType.phone,
                    textDirection: TextDirection.ltr,
                    decoration: const InputDecoration(labelText: 'رقم الهاتف المرتبط (اختياري)', prefixIcon: Icon(Icons.phone_outlined)),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final c in const ['YER', 'SAR', 'USD'])
                        ChoiceChip(
                          label: Text(c),
                          selected: currency == c,
                          onSelected: (_) => setS(() => currency = c),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('إضافة الوسيلة'),
                    onPressed: () async {
                      final app = ctx.read<AppState>();
                      final r = await app.fin.addPaymentMethod(
                        userId: app.me!.id,
                        kind: kind,
                        providerName: provider.text,
                        holderName: holder.text,
                        accountNumber: number.text,
                        phone: phone.text.trim().isEmpty ? null : phone.text.trim(),
                        currency: currency,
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
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('حساباتي', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
        actions: [
          IconButton(icon: const Icon(Icons.add_rounded), tooltip: 'إضافة وسيلة', onPressed: _openAddSheet),
        ],
        elevation: 0,
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'pm_add',
        onPressed: _openAddSheet,
        icon: const Icon(Icons.add_card_rounded),
        label: const Text('أضف حسابك', style: TextStyle(fontWeight: FontWeight.w900)),
      ),
      body: _loading
          ? const Center(child: LoadingView())
          : _error != null
              ? ErrorRetryCard(label: _error!, onRetry: _load)
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: cs.primary.withValues(alpha: 0.07),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: cs.primary.withValues(alpha: 0.25)),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.bolt_rounded, size: 18, color: cs.primary),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'حساباتك المحفوظة: بنك الكريمي • وان كاش • جيب • جوالي • بنوك • بطاقات — عند التغذية أو الدفع أو الاسترداد اختر «الدفع من حسابي» فتُستخدم بياناتك فوراً عبر الـ API بدون إدخالها كل مرة',
                                style: TextStyle(fontSize: 11, height: 1.6, color: cs.onSurfaceVariant, fontWeight: FontWeight.w700),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      if (_items.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 40),
                          child: EmptyState(
                            icon: Icons.credit_card_off_rounded,
                            title: 'لا توجد حسابات محفوظة بعد',
                            sub: 'أضف حسابك في الكريمي أو وان كاش أو جيب أو جوالي للدفع الفوري',
                          ),
                        )
                      else
                        ..._items.map((pm) => Container(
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
                                    width: 44,
                                    height: 44,
                                    decoration: BoxDecoration(
                                      color: _kindTint(pm.kind).withValues(alpha: 0.13),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Icon(_kindIcon(pm.kind), color: _kindTint(pm.kind), size: 22),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Flexible(
                                              child: Text(
                                                pm.providerName,
                                                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5),
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                            if (pm.isDefault) ...[
                                              const SizedBox(width: 6),
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                decoration: BoxDecoration(
                                                  color: cs.primary.withValues(alpha: 0.12),
                                                  borderRadius: BorderRadius.circular(6),
                                                ),
                                                child: Text('افتراضية', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: cs.primary)),
                                              ),
                                            ],
                                          ],
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          '${pm.kindLabelAr} • ${pm.maskedNumber} • ${pm.currency}',
                                          style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context)),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        Text(
                                          'باسم ${pm.holderName}',
                                          style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context)),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (!pm.isDefault)
                                    IconButton(
                                      tooltip: 'تعيين افتراضية',
                                      icon: Icon(Icons.star_outline_rounded, size: 20, color: A2Z.ink3Of(context)),
                                      onPressed: () async {
                                        final app = context.read<AppState>();
                                        final r = await app.fin.setDefaultPaymentMethod(userId: app.me!.id, id: pm.id);
                                        if (!mounted) return;
                                        toast(context, r.message, error: !r.ok);
                                        if (r.ok) _load();
                                      },
                                    ),
                                  IconButton(
                                    tooltip: 'حذف',
                                    icon: Icon(Icons.delete_outline_rounded, size: 20, color: A2Z.destructiveOf(context)),
                                    onPressed: () async {
                                      final app = context.read<AppState>();
                                      final r = await app.fin.deletePaymentMethod(userId: app.me!.id, id: pm.id);
                                      if (!mounted) return;
                                      toast(context, r.message, error: !r.ok);
                                      if (r.ok) _load();
                                    },
                                  ),
                                ],
                              ),
                            )),
                    ],
                  ),
                ),
    );
  }
}
