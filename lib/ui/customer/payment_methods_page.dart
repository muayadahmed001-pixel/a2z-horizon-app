// ============================================================
// A2Z HORIZON — «حساباتي» — الحسابات المحفوظة والمرتبطة (v16.9.7 — REQ العميل)
// «هذي اهم شي»: تضيف حسابك (الكريمي • وان كاش • جيب • جوالي) وتحفظه،
// ثم تربطه بإحدى طريقتين:
//  1) ربط بكود التحقق: المحفظة ترسل كود والمستخدم يلصقه → الحساب مفعّل
//  2) ربط مباشر عبر الـ API: الخادم يرتبط بالمحفظة مباشرة → الحساب مفعّل
// بعد الربط: الدفع والتغذية والاسترداد فوري بضغطة واحدة — السيرفر يرسل
// أمر التحويل إلى المحفظة فتحول العميل من محفظته إلى حساب المنصة وتُصدر
// النقاط فوراً في جيبه — بدون إدخال بيانات الحساب كل مرة.
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';
import '../design/a2z_feedback.dart';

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

  Color _kindTint(BuildContext context, String kind) => switch (kind) {
        'BANK' => A2Z.infoOf(context),
        'CARD' => A2Z.primaryOf(context),
        _ => A2Z.warnOf(context),
      };

  /// v16.9.6: المزودون اليمنيون الأربعة — اختيار سريع يملأ البيانات تلقائياً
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
                  const Text('إضافة حساب', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 18), textAlign: TextAlign.center),
                  const SizedBox(height: 4),
                  Text('حفظ بيانات حسابك ثم اربطه — ليصبح الدفع والتغذية والاسترداد فورياً منه',
                      style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(ctx)), textAlign: TextAlign.center),
                  const SizedBox(height: 14),
                  // المزودون اليمنيون — اختيار واحد يضبط النوع والجهة تلقائياً
                  Text('حساباتك السريعة:', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: A2Z.ink3Of(ctx))),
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
                          label: Text(p.$1, style: const TextStyle(fontWeight: FontWeight.w600)),
                          onPressed: () => setS(() {
                            kind = p.$2;
                            provider.text = p.$3;
                          }),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    key: ValueKey('paymethod-kind-$kind'),
                    initialValue: kind,
                    isExpanded: true,
                    borderRadius: BorderRadius.circular(14),
                    decoration: InputDecoration(
                      labelText: 'أو نوع آخر',
                      prefixIcon: const Icon(Icons.category_rounded, size: 18),
                      filled: true,
                      fillColor: A2Z.softBgOf(ctx),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'EWALLET',
                        child: Row(children: [
                          Icon(Icons.account_balance_wallet_rounded, size: 17),
                          SizedBox(width: 8),
                          Expanded(child: Text('محفظة إلكترونية')),
                        ]),
                      ),
                      DropdownMenuItem(
                        value: 'BANK',
                        child: Row(children: [
                          Icon(Icons.account_balance_rounded, size: 17),
                          SizedBox(width: 8),
                          Expanded(child: Text('حساب بنكي')),
                        ]),
                      ),
                      DropdownMenuItem(
                        value: 'CARD',
                        child: Row(children: [
                          Icon(Icons.credit_card_rounded, size: 17),
                          SizedBox(width: 8),
                          Expanded(child: Text('بطاقة')),
                        ]),
                      ),
                    ],
                    onChanged: (v) {
                      if (v == null) return;
                      setS(() => kind = v);
                    },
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
                  DropdownButtonFormField<String>(
                    key: ValueKey('paymethod-currency-$currency'),
                    initialValue: currency,
                    isExpanded: true,
                    borderRadius: BorderRadius.circular(14),
                    decoration: InputDecoration(
                      labelText: 'العملة',
                      prefixIcon: const Icon(Icons.attach_money_rounded, size: 18),
                      filled: true,
                      fillColor: A2Z.softBgOf(ctx),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'YER',
                        child: Row(children: [
                          Icon(Icons.attach_money_rounded, size: 17),
                          SizedBox(width: 8),
                          Expanded(child: Text('YER')),
                        ]),
                      ),
                      DropdownMenuItem(
                        value: 'SAR',
                        child: Row(children: [
                          Icon(Icons.attach_money_rounded, size: 17),
                          SizedBox(width: 8),
                          Expanded(child: Text('SAR')),
                        ]),
                      ),
                      DropdownMenuItem(
                        value: 'USD',
                        child: Row(children: [
                          Icon(Icons.attach_money_rounded, size: 17),
                          SizedBox(width: 8),
                          Expanded(child: Text('USD')),
                        ]),
                      ),
                    ],
                    onChanged: (v) {
                      if (v == null) return;
                      setS(() => currency = v);
                    },
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('إضافة الحساب'),
                    onPressed: () async {
                      // v16.9.13 (إصلاح P0 «اضاف وافعل انشاء لا يتم انشاء اي شي»):
                      // تحقق فوري قبل الإرسال — الورقة لا تُغلق عند نقص البيانات
                      // ليستطيع العميل إكمالها، وأي فشل حفظ يظهر برسالة عربية
                      if (provider.text.trim().isEmpty) {
                        toast(ctx, 'اكتب اسم المحفظة/البنك أولاً', error: true);
                        return;
                      }
                      if (holder.text.trim().isEmpty) {
                        toast(ctx, 'اكتب اسم صاحب الحساب (الاسم الرباعي)', error: true);
                        return;
                      }
                      if (number.text.trim().length < 4) {
                        toast(ctx, 'رقم المحفظة/الحساب قصير جداً (4 خانات على الأقل)', error: true);
                        return;
                      }
                      try {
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
                        // v16.9.16: التحذير البرتقالي عند الحفظ المحلي — لا نجاح زائف أبداً:
                        // الصف لم يُسجّل في قاعدة بيانات المنصة بعد فيُخبر العميل بذلك صراحةً
                        final serverSaved = r.data['serverSaved'] != false;
                        toast(context, r.message, error: !r.ok, warning: r.ok && !serverSaved);
                        if (r.ok) _load();
                      } catch (_) {
                        if (!ctx.mounted) return;
                        Navigator.pop(ctx);
                        toast(context, 'تعذر إضافة الحساب — أعد المحاولة', error: true);
                      }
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

  // ==================== الربط — طريقة 1: كود التحقق ====================
  Future<void> _linkWithCode(PaymentMethod pm) async {
    final app = context.read<AppState>();
    // طلب الكود من المحفظة
    final r = await app.fin.requestLinkCode(userId: app.me!.id, id: pm.id);
    if (!mounted) return;
    if (!r.ok) {
      toast(context, r.message, error: true);
      return;
    }
    final code = (r.data['code'] ?? '').toString();
    _load();
    // ورقة إدخال الكود — مع عرض رسالة المحفظة (SMS في المحاكاة المحلية)
    final codeCtrl = TextEditingController(text: code);
    bool confirming = false;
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
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.sms_rounded, color: Theme.of(ctx).colorScheme.primary, size: 22),
                      const SizedBox(width: 8),
                      Text('ربط ${pm.providerName} بكود التحقق',
                          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                    ],
                  ),
                  const SizedBox(height: 12),
                  // رسالة المحفظة (كما وصلت لجهازك)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Theme.of(ctx).colorScheme.primary.withValues(alpha: 0.07),
                      borderRadius: BorderRadius.circular(14),
                      border: Border(
                        left: BorderSide(color: Theme.of(ctx).colorScheme.primary, width: 3),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${pm.providerName} • رسالة نصية الآن',
                            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: A2Z.ink3Of(ctx))),
                        const SizedBox(height: 4),
                        Text(
                          'أرسلت ${pm.providerName} كود ربط حسابك بمنصة A2Z: $code — ألصقه في التطبيق ليُفعّل الحساب للدفع الفوري',
                          style: const TextStyle(fontSize: 12.5, height: 1.5, fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: codeCtrl,
                    keyboardType: TextInputType.number,
                    maxLength: 6,
                    textDirection: TextDirection.ltr,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600, letterSpacing: 8),
                    decoration: const InputDecoration(
                      labelText: 'ألصق الكود المرسل من المحفظة',
                      counterText: '',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    icon: confirming
                        ? SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Theme.of(context).colorScheme.onPrimary))
                        : const Icon(Icons.verified_rounded, size: 18),
                    label: const Text('تأكيد الربط وتفعيل الدفع الفوري'),
                    onPressed: confirming
                        ? null
                        : () async {
                            setS(() => confirming = true);
                            final app2 = ctx.read<AppState>();
                            final r2 = await app2.fin.confirmLinkCode(userId: app2.me!.id, id: pm.id, code: codeCtrl.text);
                            if (!ctx.mounted) return;
                            Navigator.pop(ctx);
                            toast(context, r2.message, error: !r2.ok);
                            if (r2.ok) _load();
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

  // ==================== الربط — طريقة 2: مباشر عبر API ====================
  Future<void> _linkViaApi(PaymentMethod pm) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('ربط ${pm.providerName} مباشرة عبر API',
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('كيف يعمل الربط المباشر؟', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5)),
            const SizedBox(height: 8),
            Text('• الخادم يتصل بمحفظة ${pm.providerName} عبر الـ API ويربط حسابك (${pm.maskedNumber})',
                style: const TextStyle(fontSize: 12, height: 1.6)),
            const Text('• بعد الربط: أي دفع أو تغذية أو استرداد يُرسل أمر تحويل لحظي من محفظتك إلى حساب المنصة وتُصدر نقاطك فوراً',
                style: TextStyle(fontSize: 12, height: 1.6)),
            const Text('• بعد الربط لا تحتاج إدخال بيانات الحساب في كل عملية',
                style: TextStyle(fontSize: 12, height: 1.6)),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton.icon(
            onPressed: () => Navigator.pop(ctx, true),
            icon: const Icon(Icons.link_rounded, size: 18),
            label: const Text('اربط الآن'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final app = context.read<AppState>();
    final r = await app.fin.linkViaApi(userId: app.me!.id, id: pm.id);
    if (!mounted) return;
    toast(context, r.message, error: !r.ok);
    if (r.ok) _load();
  }

  Future<void> _unlink(PaymentMethod pm) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إلغاء ربط الحساب؟', style: TextStyle(fontWeight: FontWeight.w600)),
        content: Text('سيُلغى الربط مع ${pm.providerName} — بيانات الحساب تبقى محفوظة ويمكنك ربطه مجدداً في أي وقت.',
            style: const TextStyle(fontSize: 13, height: 1.6)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('تراجع')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: A2Z.destructiveOf(ctx)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('إلغاء الربط'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final app = context.read<AppState>();
    final r = await app.fin.unlinkPaymentMethod(userId: app.me!.id, id: pm.id);
    if (!mounted) return;
    toast(context, r.message, error: !r.ok);
    if (r.ok) _load();
  }

  // ==================== الدفع الفوري من حساب مرتبط ====================
  Future<void> _instantPay(PaymentMethod pm) async {
    final amountCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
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
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.bolt_rounded, color: A2Z.warnOf(context), size: 24),
                      const SizedBox(width: 8),
                      Text('دفع فوري من ${pm.providerName}',
                          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15.5)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text('السيرفر يرسل أمر التحويل إلى ${pm.providerName} لحظياً — تُصدر نقاطك في جيبك فوراً بلا إدخال بيانات',
                      style: TextStyle(fontSize: 11, height: 1.6, color: A2Z.ink3Of(ctx)), textAlign: TextAlign.center),
                  const SizedBox(height: 14),
                  TextField(
                    controller: amountCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: 'المبلغ (${pm.currency})',
                      hintText: '0.00',
                      prefixIcon: const Icon(Icons.payments_rounded),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: noteCtrl,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                      labelText: 'ملاحظة (اختياري — تغذية / دفع / استرداد)',
                      prefixIcon: const Icon(Icons.edit_note_rounded),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: A2Z.okOf(context), foregroundColor: Theme.of(context).brightness == Brightness.dark ? Colors.black : Colors.white),
                    icon: const Icon(Icons.bolt_rounded, size: 18),
                    label: const Text('نفّذ الدفع الفوري الآن'),
                    onPressed: () async {
                      final v = double.tryParse(amountCtrl.text.replaceAll(',', ''));
                      if (v == null || v <= 0) {
                        toast(context, 'أدخل مبلغاً صحيحاً', error: true);
                        return;
                      }
                      final app = ctx.read<AppState>();
                      final r = await app.fin.instantPayViaLinked(
                        userId: app.me!.id,
                        paymentMethodId: pm.id,
                        amount: (v * 100).round(),
                        note: noteCtrl.text,
                      );
                      if (!ctx.mounted) return;
                      Navigator.pop(ctx);
                      toast(context, r.message, error: !r.ok);
                      if (r.ok) context.read<AppState>().bump();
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
    final linkedCount = _items.where((m) => m.isLinked).length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('حساباتي', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
        actions: [
          IconButton(icon: const Icon(Icons.add_rounded), tooltip: 'إضافة حساب', onPressed: _openAddSheet),
        ],
        elevation: 0,
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'pm_add',
        onPressed: _openAddSheet,
        icon: const Icon(Icons.add_card_rounded),
        label: const Text('أضف حسابك', style: TextStyle(fontWeight: FontWeight.w600)),
      ),
      body: _loading
          // v16.46.3: هيكل قائمة بدل الدوار — الحسابات بطاقات معروفة الشكل
          ? const Center(
              child: Padding(
                padding: EdgeInsets.fromLTRB(16, 24, 16, 32),
                child: A2ZSkeletonList(count: 3),
              ),
            )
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
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(Icons.bolt_rounded, size: 18, color: cs.primary),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'حساباتك: الكريمي • وان كاش • جيب • جوالي • بنوك • بطاقات — أضف الحساب مرة واحدة واربطه، ثم يصبح الدفع والتغذية والاسترداد منه مباشرة',
                                    style: TextStyle(fontSize: 11, height: 1.6, color: cs.onSurfaceVariant, fontWeight: FontWeight.w700),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text('طريقتا الربط:',
                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: cs.primary)),
                            const SizedBox(height: 4),
                            Text('• ربط بكود التحقق: المحفظة ترسل كوداً وألصقه هنا',
                                style: TextStyle(fontSize: 11, height: 1.5, color: cs.onSurfaceVariant)),
                            Text('• ربط مباشر عبر API: الخادم يرتبط بالمحفظة مباشرة',
                                style: TextStyle(fontSize: 11, height: 1.5, color: cs.onSurfaceVariant)),
                            if (linkedCount > 0) ...[
                              const SizedBox(height: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                decoration: BoxDecoration(
                                  color: A2Z.okSoftOf(context),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.verified_rounded, size: 15, color: A2Z.okOf(context)),
                                    const SizedBox(width: 6),
                                    Text('$linkedCount حساب مرتبط — الدفع منه فوري',
                                        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: A2Z.okOf(context))),
                                  ],
                                ),
                              ),
                            ],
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
                            sub: 'أضف حسابك في الكريمي أو وان كاش أو جيب أو جوالي ثم اربطه للدفع الفوري',
                          ),
                        )
                      else
                        ..._items.map((pm) => _accountCard(pm)),
                    ],
                  ),
                ),
    );
  }

  Widget _accountCard(PaymentMethod pm) {
    final cs = Theme.of(context).colorScheme;
    final tint = _kindTint(context, pm.kind);
    // v16.9.16: حالة التخزين الحقيقية — remoteId موجود = الصف في MySQL على الخادم
    final bool onServer = pm.remoteId != null && pm.remoteId!.isNotEmpty;
    final badgeColor = pm.isLinked
        ? A2Z.okOf(context)
        : pm.isPendingCode
            ? A2Z.warnOf(context)
            : A2Z.ink3Of(context);
    final badgeBg = pm.isLinked
        ? A2Z.okSoftOf(context)
        : pm.isPendingCode
            ? A2Z.warnSoftOf(context)
            : A2Z.softBgOf(context);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: pm.isLinked ? A2Z.okOf(context).withValues(alpha: 0.45) : cs.outline.withValues(alpha: 0.5),
          width: pm.isLinked ? 1.4 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: tint.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(_kindIcon(pm.kind), color: tint, size: 22),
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
                            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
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
                            child: Text('افتراضي', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w600, color: cs.primary)),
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
            ],
          ),
          // v16.9.16 (REQ العميل «ليس انه يقول تم الحفظ ولم يحفظ»): شارة حالة
          // التخزين بصدق — على خادم المنصة (MySQL) أم على الجهاز فقط بانتظار الرفع
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: onServer ? A2Z.okSoftOf(context) : A2Z.warnSoftOf(context),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  onServer ? Icons.cloud_done_rounded : Icons.cloud_off_rounded,
                  size: 14,
                  color: onServer ? A2Z.okOf(context) : A2Z.warnOf(context),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    onServer
                        ? 'محفوظ في قاعدة بيانات المنصة (MySQL) — متزامن على كل الأجهزة'
                        : 'محفوظ على هذا الجهاز فقط — لم يصل خادم المنصة بعد (يلزم اتصال وجلسة دخول صالحة ليُرفع تلقائياً)',
                    style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: onServer ? A2Z.okOf(context) : A2Z.warnOf(context)),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          // شارة حالة الربط
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(color: badgeBg, borderRadius: BorderRadius.circular(10)),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  pm.isLinked
                      ? Icons.verified_rounded
                      : pm.isPendingCode
                          ? Icons.hourglass_top_rounded
                          : Icons.link_off_rounded,
                  size: 14,
                  color: badgeColor,
                ),
                const SizedBox(width: 6),
                Text(
                  pm.isLinked
                      ? '${pm.linkStatusLabelAr}${pm.linkMethod == 'API' ? ' — ربط API' : ' — بكود التحقق'}${pm.linkRef != null ? ' • ${pm.linkRef}' : ''}'
                      : pm.linkStatusLabelAr,
                  style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: badgeColor),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          // أزرار الحساب حسب حالته
          if (pm.isLinked) ...[
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: A2Z.okOf(context),
                      foregroundColor: Theme.of(context).brightness == Brightness.dark ? Colors.black : Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                    onPressed: () => _instantPay(pm),
                    icon: const Icon(Icons.bolt_rounded, size: 17),
                    label: const Text('دفع فوري الآن', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 10)),
                  onPressed: () => _unlink(pm),
                  child: const Text('إلغاء الربط', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
                ),
              ],
            ),
          ] else if (pm.isPendingCode) ...[
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => _linkWithCode(pm),
                    icon: const Icon(Icons.sms_rounded, size: 17),
                    label: const Text('أدخل الكود المرسل', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 10)),
                  onPressed: () => _linkViaApi(pm),
                  child: const Text('ربط API', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
                ),
              ],
            ),
          ] else ...[
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: pm.kind == 'EWALLET' ? () => _linkWithCode(pm) : null,
                    icon: const Icon(Icons.sms_rounded, size: 17),
                    label: const Text('ربط بكود التحقق', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _linkViaApi(pm),
                    icon: const Icon(Icons.api_rounded, size: 17),
                    label: const Text('ربط API مباشر', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
                  ),
                ),
              ],
            ),
            if (pm.kind != 'EWALLET')
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('كود التحقق يُرسل من المحافظ الإلكترونية فقط — للحساب البنكي استخدم الربط المباشر عبر API',
                    style: TextStyle(fontSize: 10, color: A2Z.ink3Of(context), height: 1.5)),
              ),
          ],
          // الصف الثانوي: افتراضي + حذف
          const SizedBox(height: 8),
          Row(
            children: [
              if (!pm.isDefault)
                TextButton.icon(
                  onPressed: () async {
                    final app = context.read<AppState>();
                    final r = await app.fin.setDefaultPaymentMethod(userId: app.me!.id, id: pm.id);
                    if (!mounted) return;
                    toast(context, r.message, error: !r.ok);
                    if (r.ok) _load();
                  },
                  icon: Icon(Icons.star_outline_rounded, size: 16, color: A2Z.ink3Of(context)),
                  label: Text('تعيين افتراضي', style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context))),
                ),
              const Spacer(),
              TextButton.icon(
                onPressed: () async {
                  final app = context.read<AppState>();
                  final r = await app.fin.deletePaymentMethod(userId: app.me!.id, id: pm.id);
                  if (!mounted) return;
                  toast(context, r.message, error: !r.ok);
                  if (r.ok) _load();
                },
                icon: Icon(Icons.delete_outline_rounded, size: 16, color: A2Z.destructiveOf(context)),
                label: Text('حذف الحساب', style: TextStyle(fontSize: 10.5, color: A2Z.destructiveOf(context))),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
