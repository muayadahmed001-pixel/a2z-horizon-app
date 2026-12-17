// ============================================================
// A2Z HORIZON — الاسترداد النقدي بالكود (v16.9)
// نمط كاش ONE وجوالي: أنشئ كوداً آمناً بمبلغ محدد — يجمّد المبلغ
// فوراً — وشاركه مع الوكيل فقط لصرف النقد، صلاحية 6 ساعات،
// مضاعفات 5، سقف يومي، وإلغاء يعيد المبلغ للمحفظة.
// واجهة الوكيل لصرف الكود مدمجة في بوابة الوكيل.
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';

class CustomerCashCodePage extends StatefulWidget {
  const CustomerCashCodePage({super.key});

  @override
  State<CustomerCashCodePage> createState() => _CustomerCashCodePageState();
}

class _CustomerCashCodePageState extends State<CustomerCashCodePage> {
  bool _loading = true;
  List<CashCode> _codes = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final app = context.read<AppState>();
      final list = await app.wx.cashCodeList(app.me!.id);
      if (!mounted) return;
      setState(() {
        _codes = list;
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

  Future<void> _createCode() async {
    final amountCtrl = TextEditingController();
    String? err; // رسالة الخطأ تحت الحقل — الورقة لا تُغلق عند نقص البيانات
    // رصيد جيب العملة النشطة للتحقق قبل الإرسال (مبلغ > الرصيد)
    int pocketBalance = -1;
    String pocketCur = 'YER';
    try {
      final app0 = context.read<AppState>();
      final pockets = await app0.repo.pockets(app0.me!.id);
      final matches = pockets.where((p) => p.currency == app0.activePocketCurrency && p.currency != null).toList();
      final p = matches.isNotEmpty ? matches[app0.activePocketIndex.clamp(0, matches.length - 1)] : (pockets.isNotEmpty ? pockets.first : null);
      if (p != null) {
        pocketBalance = p.balance;
        pocketCur = p.currency ?? 'YER';
      }
    } catch (_) {}
    if (!mounted) return;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: StatefulBuilder(
          builder: (ctx, setS) => Container(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
          decoration: BoxDecoration(
            color: Theme.of(ctx).colorScheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('كود استرداد نقدي', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: A2Z.inkOf(ctx))),
              const SizedBox(height: 4),
              Text('يجمّد المبلغ فوراً وينشئ كوداً لوكيل التغذية — صالح 6 ساعات، أدنى مبلغ 20، مضاعفات 5، سقف يومي 1,000,000 ر.ي',
                  style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(ctx))),
              if (pocketBalance >= 0) ...[
                const SizedBox(height: 6),
                Text('الرصيد المتاح في الجيب: ${Money.fmt(pocketBalance, withSymbol: true, cur: pocketCur)}',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: A2Z.okOf(ctx))),
              ],
              const SizedBox(height: 14),
              TextField(
                controller: amountCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))],
                textDirection: TextDirection.ltr,
                textAlign: TextAlign.right,
                decoration: InputDecoration(
                  labelText: 'المبلغ (ر.ي)',
                  border: const OutlineInputBorder(),
                  errorText: err,
                  errorMaxLines: 2,
                ),
                onChanged: (_) => setS(() => err = null),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                  icon: const Icon(Icons.key_rounded, size: 18),
                  label: const Text('إنشاء الكود', style: TextStyle(fontWeight: FontWeight.w800)),
                  onPressed: () {
                    final amount = Money.parse(amountCtrl.text);
                    if (amountCtrl.text.trim().isEmpty || amount <= 0) {
                      setS(() => err = 'أدخل مبلغاً أكبر من صفر');
                      return;
                    }
                    if (amount % 500 != 0) {
                      setS(() => err = 'المبلغ يجب أن يكون من مضاعفات 5');
                      return;
                    }
                    if (amount < 2000) {
                      setS(() => err = 'أدنى مبلغ للاسترداد النقدي هو 20 ر.ي');
                      return;
                    }
                    if (pocketBalance >= 0 && amount > pocketBalance) {
                      setS(() => err = 'المبلغ يتجاوز رصيد الجيب المتاح (${Money.fmt(pocketBalance, withSymbol: true, cur: pocketCur)})');
                      return;
                    }
                    Navigator.pop(ctx, true);
                    _submitCreate(amount);
                  },
                ),
              ),
            ],
          ),
        ),
        ),
      ),
    );
    if (ok != null) return;
  }

  Future<void> _submitCreate(int amount) async {
    final app = context.read<AppState>();
    // جيب العملة النشطة من جيوب المستخدم
    int pocketId = 0;
    try {
      final pockets = await app.repo.pockets(app.me!.id);
      final matches = pockets.where((p) => p.currency == app.activePocketCurrency && p.currency != null).toList();
      if (matches.isNotEmpty) {
        final idx = app.activePocketIndex.clamp(0, matches.length - 1);
        pocketId = matches[idx].id;
      } else if (pockets.isNotEmpty) {
        pocketId = pockets.first.id;
      }
    } catch (_) {}
    final res = await app.wx.cashCodeCreate(userId: app.me!.id, pocketId: pocketId, amount: amount);
    _toast(res.message, ok: res.ok);
    if (res.ok && mounted) {
      final code = (res.data['code'] ?? '') as String;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: Theme.of(ctx).colorScheme.surface,
          title: Row(children: [Icon(Icons.key_rounded, color: A2Z.okOf(ctx), size: 20), const SizedBox(width: 8), Text('كودك جاهز', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: A2Z.inkOf(ctx)))]),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                decoration: BoxDecoration(color: A2Z.softBgOf(ctx), borderRadius: BorderRadius.circular(14)),
                child: Text(code, style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900, letterSpacing: 6, color: Theme.of(ctx).colorScheme.primary)),
              ),
              const SizedBox(height: 10),
              Text('شاركه مع الوكيل فقط — يعطيك النقد بعد التأكد من هويتك', style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(ctx)), textAlign: TextAlign.center),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: code));
                Navigator.pop(ctx);
                _toast('نُسخ الكود — الصقه في تطبيق المشاركة');
              },
              child: const Text('نسخ'),
            ),
            FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('تم')),
          ],
        ),
      );
    }
    await _load();
  }

  Future<void> _cancelCode(CashCode cc) async {
    final app = context.read<AppState>();
    // تأكيد قبل إلغاء كود مفتوح — إجراء مالي يُجمّد مبلغاً ويعيده
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(ctx).colorScheme.surface,
        title: Text('إلغاء الكود؟', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: A2Z.inkOf(ctx))),
        content: Text(
          'سيُلغى الكود #${cc.code} بمبلغ ${Money.fmt(cc.amount, withSymbol: true, cur: cc.currency)} ويعود المبلغ إلى جيبك فوراً.',
          style: TextStyle(fontSize: 13, color: A2Z.inkSoftOf(ctx), height: 1.5),
        ),
        actions: [
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('تراجع'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: A2Z.destructiveOf(ctx), minimumSize: const Size(0, 44)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('نعم، ألغِ الكود'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final res = await app.wx.cashCodeCancel(userId: app.me!.id, codeId: cc.id);
    _toast(res.message, ok: res.ok);
    await _load();
  }

  String _statusLabel(String s) {
    switch (s) {
      case 'OPEN':
        return 'مفتوح — بانتظار الصرف';
      case 'REDEEMED':
        return 'مصروف نقداً';
      case 'CANCELLED':
        return 'ملغى — عاد المبلغ';
      case 'EXPIRED':
        return 'منتهي — عاد المبلغ';
      default:
        return s;
    }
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
                icon: Icons.local_atm_rounded,
                title: 'الاسترداد النقدي بالكود',
                sub: 'كود آمن يُشارك مع الوكيل فقط — نمط كاش ONE',
                onBack: () => Navigator.pop(context),
              ),
            ),
            Expanded(
              child: _loading
                  ? const LoadingView()
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                        children: [
                          FilledButton.tonalIcon(
                            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                            icon: const Icon(Icons.add_circle_outline_rounded, size: 18),
                            label: const Text('إنشاء كود جديد', style: TextStyle(fontWeight: FontWeight.w800)),
                            onPressed: _createCode,
                          ),
                          const SizedBox(height: 12),
                          if (_codes.isEmpty)
                            const EmptyState(
                              icon: Icons.key_off_rounded,
                              title: 'لا أكواد بعد',
                              sub: 'أنشئ كوداً واذهب للوكيل لاستلام نقدك دون تحويل',
                            )
                          else
                            ..._codes.map((cc) {
                              final open = cc.status == 'OPEN';
                              return Container(
                                margin: const EdgeInsets.only(bottom: 10),
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: cs.surface,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: open ? A2Z.warnOf(context).withValues(alpha: 0.5) : A2Z.lineOf(context)),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Text('#${cc.code}', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, letterSpacing: 3, color: cs.primary)),
                                        const Spacer(),
                                        Text(Money.fmt(cc.amount, withSymbol: true, cur: cc.currency), style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5, color: A2Z.inkOf(context))),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(_statusLabel(cc.status), style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: A2Z.ink3Of(context))),
                                    Text('انتهى في ${_fmtTime(cc.expiresAt)}', style: TextStyle(fontSize: 10.5, color: A2Z.mutedOf(context))),
                                    if (open) ...[
                                      const SizedBox(height: 10),
                                      Align(
                                        alignment: AlignmentDirectional.centerEnd,
                                        child: TextButton.icon(
                                          style: TextButton.styleFrom(minimumSize: const Size(0, 44)),
                                          icon: Icon(Icons.close_rounded, size: 16, color: A2Z.destructiveOf(context)),
                                          label: Text('إلغاء واستعادة المبلغ', style: TextStyle(color: A2Z.destructiveOf(context), fontSize: 12, fontWeight: FontWeight.w700)),
                                          onPressed: () => _cancelCode(cc),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              );
                            }),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  String _fmtTime(String iso) {
    final t = DateTime.tryParse(iso);
    if (t == null) return iso;
    // يوم/شهر • ساعة:دقيقة بنظام 24 ساعة بتوقيت الجهاز — صيغة قصيرة تناسب بطاقة الكود
    return '${t.day.toString().padLeft(2, '0')}/${t.month.toString().padLeft(2, '0')} • ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  }
}
