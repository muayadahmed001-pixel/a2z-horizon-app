// ============================================================
// A2Z HORIZON — استرداد الرصيد إلى بنك أو محفظة + مطالبات الإيداع والاسترداد
// (REQ العميل 30/11)
//  • showRedeemRequestSheet: جيوب الخادم (رصيد + محجوز) → مبلغ → طريقة الاستلام →
//    بيانات الحساب → معاينة رسوم حية (fetchRedeemQuote) → requestRedeem
//    (يُحجز المبلغ فوراً ويُحوَّل بعد اعتماد الإدارة — التحقق البشري آخر خطوة)
//  • RedeemAndDepositsPage: تبويبان — مطالبات الإيداع (حالة/إلغاء المعلق)
//    وطلبات الاسترداد (رسوم/صافي/وجهة الاستلام/ملاحظة الإدارة)
// ============================================================
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../state/app_state.dart';
import '../common/fee_summary.dart';
import '../common/sheets.dart';
import '../common/widgets.dart';
import 'funding_hub.dart';

// ============================================================
// الورقة: استرداد الرصيد إلى بنك أو محفظة إلكترونية
// ============================================================
void showRedeemRequestSheet(BuildContext context) {
  final future = context.read<AppState>().fetchServerPockets();
  A2ZBottomSheet.show(
    context: context,
    title: 'استرداد الرصيد إلى بنك أو محفظة',
    subtitle: 'يُحجز المبلغ من جيبك فوراً ويُحوَّل بعد اعتماد الإدارة',
    titleIcon: Icons.outbox_rounded,
    builder: (ctx) => _RedeemRequestSheet(future: future, host: context),
  );
}

class _RedeemRequestSheet extends StatefulWidget {
  final Future<List<Map<String, dynamic>>> future;

  /// سياق الصفحة الأصلية — يُستخدم للإشعار بعد إغلاق الورقة
  final BuildContext host;
  const _RedeemRequestSheet({required this.future, required this.host});

  @override
  State<_RedeemRequestSheet> createState() => _RedeemRequestSheetState();
}

class _RedeemRequestSheetState extends State<_RedeemRequestSheet> {
  late Future<List<Map<String, dynamic>>> _future;
  String? _pocketId;
  String _currency = '';
  String _method = 'BANK';
  final _amountCtrl = TextEditingController();
  final _destCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  Timer? _quoteTimer;
  Map<String, dynamic>? _quote;
  bool _quoteLoading = false;
  String? _quoteError;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _future = widget.future;
  }

  @override
  void dispose() {
    _quoteTimer?.cancel();
    _amountCtrl.dispose();
    _destCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  void _retry() =>
      setState(() => _future = context.read<AppState>().fetchServerPockets());

  List<Map<String, dynamic>> _pocketsCache = [];

  Map<String, dynamic>? get _pocket {
    for (final p in _pocketsCache) {
      if ('${p['id']}' == _pocketId) return p;
    }
    return null;
  }

  /// الرصيد المتاح = النقدي − المحجوز (نصوص عشرية من الخادم)
  double _availableOf(Map<String, dynamic> p) {
    final cash =
        double.tryParse('${p['cashBalance'] ?? '0'}'.replaceAll(',', '')) ?? 0;
    final reserved =
        double.tryParse('${p['reservedBalance'] ?? '0'}'.replaceAll(',', '')) ??
        0;
    return cash - reserved;
  }

  bool get _hasAmount => _amountCtrl.text.trim().isNotEmpty;

  String? get _amountError {
    if (!_hasAmount) return null;
    final minor = Money.parseCur(_amountCtrl.text, cur: _currency);
    if (minor <= 0) return 'أدخل مبلغاً صحيحاً أكبر من صفر';
    final p = _pocket;
    if (p == null) return null;
    final avail = _availableOf(p);
    if (minor / 100.0 > avail) {
      return 'المبلغ يتجاوز الرصيد المتاح في الجيب (${feeAmt(p['cashBalance'], _currency)} إجمالاً، المحجوز ${feeAmt(p['reservedBalance'], _currency)})';
    }
    return null;
  }

  void _onAmountChanged(String _) {
    setState(() {});
    _scheduleQuote();
  }

  void _scheduleQuote() {
    _quoteTimer?.cancel();
    final minor = Money.parseCur(_amountCtrl.text, cur: _currency);
    if (_pocketId == null || minor <= 0 || _amountError != null) {
      setState(() {
        _quote = null;
        _quoteError = null;
        _quoteLoading = false;
      });
      return;
    }
    setState(() {
      _quoteLoading = true;
      _quoteError = null;
    });
    final cur = _currency;
    final amountText = amountToSendText(minor, cur);
    _quoteTimer = Timer(const Duration(milliseconds: 450), () async {
      try {
        final q = await context.read<AppState>().fetchRedeemQuote(
          currency: cur,
          amount: amountText,
        );
        if (!mounted || cur != _currency) return;
        setState(() {
          _quote = q;
          _quoteLoading = false;
          _quoteError = null;
        });
      } catch (_) {
        if (!mounted) return;
        setState(() {
          _quoteLoading = false;
          _quoteError = 'تعذر حساب الرسوم الآن — ستُحسب عند الإرسال';
        });
      }
    });
  }

  void _selectPocket(Map<String, dynamic> p) {
    setState(() {
      _pocketId = '${p['id']}';
      _currency = (p['currency'] ?? '').toString();
    });
    _scheduleQuote();
  }

  Future<void> _submit() async {
    final err = _amountError;
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    final minor = Money.parseCur(_amountCtrl.text, cur: _currency);
    if (_pocketId == null || minor <= 0) {
      setState(() => _error = 'أدخل مبلغاً صحيحاً أكبر من صفر واختر الجيب');
      return;
    }
    if (_destCtrl.text.trim().isEmpty) {
      setState(
        () => _error = _method == 'BANK'
            ? 'أدخل بيانات حسابك البنكي للاستلام (الاسم / البنك / IBAN أو رقم الحساب)'
            : 'أدخل رقم محفظتك الإلكترونية للاستلام',
      );
      return;
    }
    final q = _quote;
    final netLine = q == null
        ? amountToSendText(minor, _currency)
        : ServerAmt.withCur('${q['net'] ?? '0'}', _currency);
    final ok = await confirmMoney(
      context,
      title: 'مراجعة الاسترداد',
      amountLine: '$netLine صافياً إلى ${redeemMethodLabelAr(_method)}',
      sub:
          'يُحجز ${feeAmt(amountToSendText(minor, _currency), _currency)} من جيبك $_currency فوراً ويُحوَّل الصافي بعد اعتماد الإدارة',
      confirmLabel: 'تأكيد طلب الاسترداد',
    );
    if (!ok || !mounted) return;
    final app = context.read<AppState>();
    setState(() {
      _busy = true;
      _error = null;
    });
    final r = await app.requestRedeem(
      pocketId: _pocketId!,
      currency: _currency,
      amount: amountToSendText(minor, _currency),
      method: _method,
      destinationInfo: _destCtrl.text.trim(),
      note: _noteCtrl.text.trim(),
    );
    if (!mounted) return;
    if (!r.ok) {
      setState(() {
        _busy = false;
        _error = r.message;
      });
      return;
    }
    Navigator.pop(context);
    final host = widget.host;
    if (host.mounted) toast(host, r.message);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _future,
      builder: (ctx, snap) {
        if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 36),
            child: LoadingView(label: 'جارٍ جلب جيوبك…'),
          );
        }
        if (snap.hasError) {
          return SizedBox(
            height: 300,
            child: ErrorRetryCard(
              label: 'تعذر جلب الجيوب — تحقق من الاتصال',
              error: snap.error,
              onRetry: _retry,
            ),
          );
        }
        final pockets = snap.data ?? [];
        _pocketsCache = pockets;
        if (_pocketId == null && pockets.isNotEmpty) {
          _pocketId = '${pockets.first['id']}';
          _currency = (pockets.first['currency'] ?? '').toString();
        }
        final isBank = _method == 'BANK';

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (pockets.isEmpty)
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: A2Z.softBgOf(context),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: A2Z.lineOf(context)),
                ),
                child: Text(
                  'لا توجد جيوب نقدية في محفظتك بعد — غذِّ حسابك أولاً ثم اطلب الاسترداد',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'A2Z',
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: A2Z.ink3Of(context),
                    height: 1.5,
                  ),
                ),
              )
            else ...[
              // v16.4x: اختيار الجيب وطريقة الاستلام في قائمة منسدلة بدل شرائح
              DropdownButtonFormField<String>(
                key: ValueKey('redeem-pocket-$_pocketId'),
                initialValue: _pocketId,
                isExpanded: true,
                borderRadius: BorderRadius.circular(14),
                decoration: InputDecoration(
                  labelText: 'اختر الجيب — الرصيد المعروض نقدي (المحجوز لا يُصرف)',
                  prefixIcon: const Icon(Icons.account_balance_wallet_outlined, size: 18),
                  filled: true,
                  fillColor: A2Z.softBgOf(context),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                ),
                items: [
                  for (final p in pockets)
                    DropdownMenuItem(
                      value: '${p['id']}',
                      child: Row(children: [
                        Icon(Icons.account_balance_wallet_rounded, size: 17),
                        const SizedBox(width: 8),
                        Expanded(child: Text('${p['currency']} • ${feeAmt(p['cashBalance'], '${p['currency']}')}')),
                      ]),
                    ),
                ],
                onChanged: (v) {
                  if (v == null) return;
                  _selectPocket(pockets.firstWhere((p) => '${p['id']}' == v));
                },
              ),
              const SizedBox(height: 14),
              HubAmountField(
                controller: _amountCtrl,
                currency: _currency,
                label: 'المبلغ ($_currency)',
                hint: Money.inputDecimals(_currency) == 0
                    ? 'أرقام صحيحة فقط'
                    : null,
                helperText: _amountError,
                onChanged: _onAmountChanged,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                key: ValueKey('redeem-method-$_method'),
                initialValue: _method,
                isExpanded: true,
                borderRadius: BorderRadius.circular(14),
                decoration: InputDecoration(
                  labelText: 'طريقة الاستلام',
                  prefixIcon: const Icon(Icons.delivery_dining_rounded, size: 18),
                  filled: true,
                  fillColor: A2Z.softBgOf(context),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                ),
                items: const [
                  DropdownMenuItem(
                    value: 'BANK',
                    child: Row(children: [
                      Icon(Icons.account_balance_rounded, size: 17),
                      SizedBox(width: 8),
                      Expanded(child: Text('بنكي')),
                    ]),
                  ),
                  DropdownMenuItem(
                    value: 'EWALLET',
                    child: Row(children: [
                      Icon(Icons.smartphone_rounded, size: 17),
                      SizedBox(width: 8),
                      Expanded(child: Text('محفظة إلكترونية')),
                    ]),
                  ),
                ],
                onChanged: (v) {
                  if (v == null) return;
                  setState(() => _method = v);
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _destCtrl,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: 'بيانات حساب الاستلام *',
                  hintText: isBank
                      ? 'الاسم الرباعي • اسم البنك • رقم الحساب أو IBAN'
                      : 'رقم المحفظة • اسم المزوّد • الاسم كما في المحفظة',
                  hintMaxLines: 2,
                  prefixIcon: const Icon(Icons.account_balance_wallet_rounded),
                  filled: true,
                  fillColor: A2Z.softBgOf(context),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _noteCtrl,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: 'ملاحظة (اختياري)',
                  prefixIcon: const Icon(Icons.notes_rounded),
                  filled: true,
                  fillColor: A2Z.softBgOf(context),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              _quoteCard(),
              const SizedBox(height: 12),
              HubInfoLine(
                icon: Icons.policy_rounded,
                text:
                    'يُحجز المبلغ من جيبك فوراً ويُحوَّل بعد اعتماد الإدارة — التحقق البشري آخر خطوة قبل صرف أي رصيد',
                tint: A2Z.warnOf(context),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                _InlineError(_error!),
              ],
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: _busy || (_hasAmount && _amountError != null)
                    ? null
                    : _submit,
                style: FilledButton.styleFrom(
                  backgroundColor: A2Z.warnOf(context),
                  foregroundColor: Theme.of(context).brightness == Brightness.dark ? Colors.black : Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: _busy
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Theme.of(context).brightness == Brightness.dark ? Colors.black : Colors.white,
                        ),
                      )
                    : const Icon(Icons.outbox_rounded, size: 18),
                label: Text(
                  _busy ? 'جارٍ الإرسال…' : 'إرسال طلب الاسترداد',
                  style: const TextStyle(
                    fontFamily: 'A2Z',
                    fontWeight: FontWeight.w900,
                    fontSize: 14.5,
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _quoteCard() {
    final cur = _currency;
    if (_quoteLoading && _quote == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 8),
            Text(
              'جارٍ حساب الرسوم…',
              style: TextStyle(
                fontFamily: 'A2Z',
                fontSize: 11,
                color: A2Z.ink3Of(context),
              ),
            ),
          ],
        ),
      );
    }
    final q = _quote;
    if (q == null) {
      if (_quoteError == null) return const SizedBox.shrink();
      return Text(
        _quoteError!,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontFamily: 'A2Z',
          fontSize: 11,
          color: A2Z.ink3Of(context),
        ),
      );
    }
    return FeeBreakdownCard(
      title: 'تفصيل الاسترداد',
      icon: Icons.receipt_long_rounded,
      lines: [
        FeeLine('المبلغ', feeAmt(q['gross'], cur)),
        FeeLine(
          'رسوم المنصة (${pctText(q['platformPct'])}%)',
          '- ${feeAmt(q['platformFee'], cur)}',
          negative: true,
        ),
        FeeLine(
          'الصافي المحوَّل إليك',
          feeAmt(q['net'], cur),
          emphasized: true,
        ),
      ],
      footnote: _quoteLoading ? 'جارٍ تحديث الأرقام…' : null,
    );
  }
}

// ============================================================
// صندوق خطأ داخلي
// ============================================================
class _InlineError extends StatelessWidget {
  final String text;
  const _InlineError(this.text);

  @override
  Widget build(BuildContext context) {
    final c = A2Z.destructiveOf(context);
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: c.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.warning_amber_rounded, size: 16, color: c),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontFamily: 'A2Z',
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: c,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// صفحة: مطالبات الإيداع والاسترداد (تبويبان + سحب للتحديث)
// ============================================================
class RedeemAndDepositsPage extends StatefulWidget {
  const RedeemAndDepositsPage({super.key});

  @override
  State<RedeemAndDepositsPage> createState() => _RedeemAndDepositsPageState();
}

class _RedeemAndDepositsPageState extends State<RedeemAndDepositsPage> {
  late Future<List<Map<String, dynamic>>> _claimsFuture;
  late Future<List<Map<String, dynamic>>> _redeemFuture;
  // v16.4.7: إعادة تحميل تلقائية مع كل دورة مزامنة من الخادم — حالات
  // المطالبات والاسترداد تتغير من الطرف الآخر (اعتماد الإدارة/الوكيل)
  int _lastGen = -1;

  @override
  void initState() {
    super.initState();
    final app = context.read<AppState>();
    _claimsFuture = app.fetchDepositClaims();
    _redeemFuture = app.fetchRedeemRequests();
    _lastGen = app.serverGeneration;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final gen = context.watch<AppState>().serverGeneration;
    if (_lastGen == -1) {
      _lastGen = gen;
    } else if (gen != _lastGen) {
      _lastGen = gen;
      _reload();
    }
  }

  void _reload() {
    final app = context.read<AppState>();
    setState(() {
      _claimsFuture = app.fetchDepositClaims();
      _redeemFuture = app.fetchRedeemRequests();
    });
  }

  Future<void> _refresh() async {
    _reload();
    await Future.wait([
      _claimsFuture.catchError((_) => <Map<String, dynamic>>[]),
      _redeemFuture.catchError((_) => <Map<String, dynamic>>[]),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: const A2ZAppBar(title: 'مطالبات الإيداع والاسترداد'),
      body: DefaultTabController(
        length: 2,
        child: Column(
          children: [
            Material(
              color: cs.surface,
              child: const TabBar(
                tabs: [
                  Tab(text: 'مطالبات الإيداع'),
                  Tab(text: 'طلبات الاسترداد'),
                ],
              ),
            ),
            Expanded(
              child: TabBarView(
                children: [
                  _tab(
                    future: _claimsFuture,
                    onRetry: _reload,
                    empty: const _EmptyClaims(kind: 'deposits'),
                    itemBuilder: (ctx, c) =>
                        _DepositClaimCard(claim: c, onChanged: _reload),
                  ),
                  _tab(
                    future: _redeemFuture,
                    onRetry: _reload,
                    empty: const _EmptyClaims(kind: 'redeem'),
                    itemBuilder: (ctx, r) => _RedeemRequestCard(r: r),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tab({
    required Future<List<Map<String, dynamic>>> future,
    required VoidCallback onRetry,
    required Widget empty,
    required Widget Function(BuildContext, Map<String, dynamic>) itemBuilder,
  }) {
    return RefreshIndicator(
      onRefresh: _refresh,
      child: FutureBuilder<List<Map<String, dynamic>>>(
        future: future,
        builder: (ctx, snap) {
          if (snap.connectionState == ConnectionState.waiting &&
              !snap.hasData) {
            return const LoadingView(label: 'جارٍ التحميل…');
          }
          if (snap.hasError) {
            return ErrorRetryCard(
              label: 'تعذر تحميل القائمة — تحقق من الاتصال',
              error: snap.error,
              onRetry: onRetry,
            );
          }
          final list = snap.data ?? [];
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
            children: list.isEmpty
                ? [empty]
                : list.map((e) => itemBuilder(ctx, e)).toList(),
          );
        },
      ),
    );
  }
}

// ============================================================
// حالة فارغة مع شرح
// ============================================================
class _EmptyClaims extends StatelessWidget {
  final String kind; // deposits | redeem
  const _EmptyClaims({required this.kind});

  @override
  Widget build(BuildContext context) {
    final isDep = kind == 'deposits';
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: A2Z.lineOf(context)),
      ),
      child: Column(
        children: [
          Icon(
            isDep ? Icons.upload_file_outlined : Icons.outbox_outlined,
            size: 44,
            color: A2Z.ink3Of(context),
          ),
          const SizedBox(height: 12),
          Text(
            isDep ? 'لا توجد مطالبات إيداع بعد' : 'لا توجد طلبات استرداد بعد',
            style: TextStyle(
              fontFamily: 'A2Z',
              fontWeight: FontWeight.w900,
              fontSize: 15,
              color: A2Z.inkOf(context),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            isDep
                ? 'حوّل من حسابك باسمك إلى أحد حسابات المنصة (بنك أو محفظة) من «تغذية الحساب»، ثم أدخل رقم العملية — تظهر المطالبة هنا بمتابعة لحظية لحالتها حتى إصدار الرصيد.'
                : 'اطلب استرداد رصيدك إلى بنك أو محفظة إلكترونية من «المزيد ← استرداد الرصيد» — يُحجز المبلغ من جيبك فوراً وتظهر الحالة هنا حتى اعتماد الإدارة وتحويل الصافي.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'A2Z',
              fontSize: 12,
              color: A2Z.ink3Of(context),
              height: 1.6,
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// بطاقة مطالبة إيداع
// ============================================================
class _DepositClaimCard extends StatelessWidget {
  final Map<String, dynamic> claim;
  final VoidCallback onChanged;
  const _DepositClaimCard({required this.claim, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final status = (claim['status'] ?? '').toString();
    final cur = (claim['currency'] ?? '').toString();
    final isBank = (claim['kind'] ?? 'BANK').toString().toUpperCase() == 'BANK';
    final nameOk = claim['nameMatchOk'];
    final entry = (claim['entryNumber'] ?? '').toString();
    final review = (claim['reviewNote'] ?? '').toString();

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: A2Z.lineOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color:
                      (isBank
                              ? A2Z.infoOf(context)
                              : A2Z.warnOf(context))
                          .withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  isBank
                      ? Icons.account_balance_rounded
                      : Icons.smartphone_rounded,
                  size: 20,
                  color: isBank
                      ? A2Z.infoOf(context)
                      : A2Z.warnOf(context),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${claim['providerName']}',
                      style: TextStyle(
                        fontFamily: 'A2Z',
                        fontWeight: FontWeight.w900,
                        fontSize: 13.5,
                        color: A2Z.inkOf(context),
                      ),
                    ),
                    Text(
                      '${isBank ? 'حساب بنكي' : 'محفظة إلكترونية'} • ${Dates.ago('${claim['createdAt'] ?? ''}')}',
                      style: TextStyle(
                        fontFamily: 'A2Z',
                        fontSize: 10.5,
                        color: A2Z.ink3Of(context),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    feeAmt(claim['amount'], cur),
                    textDirection: TextDirection.ltr,
                    style: TextStyle(
                      fontFamily: 'A2Z',
                      fontWeight: FontWeight.w900,
                      fontSize: 14,
                      color: A2Z.inkOf(context),
                    ),
                  ),
                  const SizedBox(height: 3),
                  StatusPill(status),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          _Row('رقم المطالبة', '${claim['claimNumber'] ?? ''}', mono: true),
          _Row(
            'رقم العملية / السند',
            '${claim['operationRef'] ?? ''}',
            mono: true,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              children: [
                Text(
                  'المُحوِّل: ',
                  style: TextStyle(
                    fontFamily: 'A2Z',
                    fontSize: 11.5,
                    color: A2Z.ink3Of(context),
                  ),
                ),
                Expanded(
                  child: Text(
                    '${claim['senderName'] ?? ''}',
                    style: TextStyle(
                      fontFamily: 'A2Z',
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: A2Z.inkOf(context),
                    ),
                  ),
                ),
                if (nameOk != null)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        nameOk == true
                            ? Icons.check_circle_rounded
                            : Icons.warning_amber_rounded,
                        size: 15,
                        color: nameOk == true
                            ? A2Z.okOf(context)
                            : A2Z.warnOf(context),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        nameOk == true ? 'الاسم مطابق' : 'الاسم لا يطابق',
                        style: TextStyle(
                          fontFamily: 'A2Z',
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: nameOk == true
                              ? A2Z.okOf(context)
                              : A2Z.warnOf(context),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
          if (entry.isNotEmpty) _Row('رقم القيد', entry, mono: true),
          if (review.isNotEmpty) ...[
            const SizedBox(height: 6),
            _NoteBox(
              icon: Icons.rate_review_outlined,
              text: review,
              label: 'ملاحظة الإدارة',
            ),
          ],
          if (status == 'PENDING')
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton.icon(
                onPressed: () async {
                  final okGo = await confirmMoney(
                    context,
                    title: 'إلغاء المطالبة',
                    amountLine:
                        'سيُلغى طلب التغذية ${claim['claimNumber'] ?? ''} قبل اعتماده',
                    confirmLabel: 'إلغاء المطالبة',
                    danger: true,
                  );
                  if (!okGo || !context.mounted) return;
                  final r = await context.read<AppState>().cancelDepositClaim(
                    '${claim['id']}',
                  );
                  if (!context.mounted) return;
                  toast(context, r.message, error: !r.ok);
                  if (r.ok) onChanged();
                },
                style: TextButton.styleFrom(
                  foregroundColor: A2Z.destructiveOf(context),
                ),
                icon: const Icon(Icons.close_rounded, size: 15),
                label: const Text(
                  'إلغاء المطالبة',
                  style: TextStyle(
                    fontFamily: 'A2Z',
                    fontWeight: FontWeight.w900,
                    fontSize: 12,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ============================================================
// بطاقة طلب استرداد
// ============================================================
class _RedeemRequestCard extends StatelessWidget {
  final Map<String, dynamic> r;
  const _RedeemRequestCard({required this.r});

  @override
  Widget build(BuildContext context) {
    final status = (r['status'] ?? '').toString();
    final cur = (r['currency'] ?? '').toString();
    final method = (r['method'] ?? '').toString();
    final review = (r['reviewNote'] ?? '').toString();
    final note = (r['note'] ?? '').toString();
    final entry = (r['entryNumber'] ?? '').toString();
    final dest = (r['destinationInfo'] ?? '').toString();
    final isBank = method.toUpperCase() == 'BANK';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: A2Z.lineOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: A2Z.warnOf(context).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  isBank
                      ? Icons.account_balance_rounded
                      : Icons.smartphone_rounded,
                  size: 20,
                  color: A2Z.warnOf(context),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${r['requestNumber'] ?? ''}',
                      textDirection: TextDirection.ltr,
                      textAlign: TextAlign.start,
                      style: TextStyle(
                        fontFamily: 'A2Z',
                        fontWeight: FontWeight.w900,
                        fontSize: 13.5,
                        color: A2Z.inkOf(context),
                      ),
                    ),
                    Text(
                      '${redeemMethodLabelAr(method)} • ${Dates.ago('${r['createdAt'] ?? ''}')}',
                      style: TextStyle(
                        fontFamily: 'A2Z',
                        fontSize: 10.5,
                        color: A2Z.ink3Of(context),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    feeAmt(r['amount'], cur),
                    textDirection: TextDirection.ltr,
                    style: TextStyle(
                      fontFamily: 'A2Z',
                      fontWeight: FontWeight.w900,
                      fontSize: 14,
                      color: A2Z.warnOf(context),
                    ),
                  ),
                  const SizedBox(height: 3),
                  StatusPill(status),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          _Row('المبلغ المحجوز', feeAmt(r['amount'], cur)),
          _Row('رسوم المنصة', feeAmt(r['feePlatform'], cur), negative: true),
          _Row('الصافي المحوَّل إليك', feeAmt(r['netAmount'], cur), bold: true),
          if (dest.isNotEmpty) _Row('بيانات الاستلام', dest, multiline: true),
          if (note.isNotEmpty) _Row('ملاحظتك', note, multiline: true),
          if (entry.isNotEmpty) _Row('رقم القيد', entry, mono: true),
          if (review.isNotEmpty) ...[
            const SizedBox(height: 6),
            _NoteBox(
              icon: Icons.rate_review_outlined,
              text: review,
              label: 'ملاحظة الإدارة',
            ),
          ],
        ],
      ),
    );
  }
}

// ============================================================
// سطر مفتاح/قيمة مضغوط
// ============================================================
class _Row extends StatelessWidget {
  final String k;
  final String v;
  final bool bold;
  final bool negative;
  final bool mono;
  final bool multiline;
  const _Row(
    this.k,
    this.v, {
    this.bold = false,
    this.negative = false,
    this.mono = false,
    this.multiline = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = negative
        ? A2Z.destructiveOf(context)
        : (bold ? A2Z.inkOf(context) : A2Z.inkOf(context));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: multiline
            ? CrossAxisAlignment.start
            : CrossAxisAlignment.center,
        children: [
          Text(
            k,
            style: TextStyle(
              fontFamily: 'A2Z',
              fontSize: 11.5,
              color: A2Z.ink3Of(context),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              v,
              textDirection: (mono || negative || bold)
                  ? TextDirection.ltr
                  : null,
              textAlign: (mono || negative || bold) && multiline
                  ? TextAlign.start
                  : null,
              style: TextStyle(
                fontFamily: 'A2Z',
                fontSize: 12.5,
                fontWeight: bold ? FontWeight.w900 : FontWeight.w700,
                color: color,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// صندوق ملاحظة (الإدارة / الوكيل)
// ============================================================
class _NoteBox extends StatelessWidget {
  final IconData icon;
  final String label;
  final String text;
  const _NoteBox({required this.icon, required this.label, required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: A2Z.warnSoftOf(context),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: A2Z.warnOf(context).withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: A2Z.warnOf(context)),
          const SizedBox(width: 8),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '$label: ',
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      color: A2Z.warnOf(context),
                    ),
                  ),
                  TextSpan(text: text),
                ],
              ),
              style: TextStyle(
                fontFamily: 'A2Z',
                fontSize: 11.5,
                color: A2Z.inkSoftOf(context),
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
