// ============================================================
// A2Z HORIZON — تسوية رصيدي التاجر (REQ العميل 30/11)
// «أنا تاجر قمت بعمل تسوية 500 ألف — يحسب نسبة العمولة ويطلع له
//  كم بيحصل وكم رسوم التسوية» + «يحجز الرصيد قليلاً وتتم الموافقة
//  عليه بشرياً — وهذا رصيد قابل للتسوية».
//   • طلب تسوية/دفع من محفظة التاجر (مركز أو فرع) بأي جيب نقدي
//   • معاينة الرسوم لحظياً من الخادم (MERCHANT_PAYOUT_PLATFORM_FEE_PCT)
//   • الحجز فوري والاعتماد بشري من الإدارة — سجل الطلبات
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../../state/app_state.dart';
import '../common/fee_summary.dart';
import '../common/widgets.dart';

class MerchantPayoutView extends StatefulWidget {
  const MerchantPayoutView({super.key});

  @override
  State<MerchantPayoutView> createState() => _MerchantPayoutViewState();
}

class _MerchantWalletPick {
  final String walletId;
  final String pocketId;
  final String name;
  final String currency;
  final String balance;
  final bool isHq;
  const _MerchantWalletPick({required this.walletId, required this.pocketId, required this.name, required this.currency, required this.balance, required this.isHq});
}

class _MerchantPayoutViewState extends State<MerchantPayoutView> {
  bool _loadingTree = true;
  String? _treeError;
  List<_MerchantWalletPick> _picks = const [];
  _MerchantWalletPick? _pick;
  String _cur = 'YER';
  String _method = 'BANK';
  final _amountCtrl = TextEditingController();
  final _destCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  Map<String, dynamic>? _quote;
  bool _quoting = false;
  bool _busy = false;
  List<Map<String, dynamic>> _requests = const [];
  bool _loadingRequests = true;

  @override
  void initState() {
    super.initState();
    _loadTree();
    _loadRequests();
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _destCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadTree() async {
    setState(() {
      _loadingTree = true;
      _treeError = null;
    });
    try {
      final res = await ApiClient.instance.get('/merchant/my-tree');
      final picks = <_MerchantWalletPick>[];
      for (final h in ((res['hqs'] as List?) ?? [])) {
        final m = Map<String, dynamic>.from(h as Map);
        for (final p in ((m['pockets'] as List?) ?? [])) {
          final pm = Map<String, dynamic>.from(p as Map);
          picks.add(_MerchantWalletPick(
            walletId: '${m['id']}',
            pocketId: '${pm['id']}',
            name: '${m['name'] ?? 'مركزي'} — مركز رئيسي',
            currency: '${pm['currency']}',
            balance: '${pm['cashBalance'] ?? '0'}',
            isHq: true,
          ));
        }
        for (final b in ((m['branches'] as List?) ?? [])) {
          final bm = Map<String, dynamic>.from(b as Map);
          for (final p in ((bm['pockets'] as List?) ?? [])) {
            final pm = Map<String, dynamic>.from(p as Map);
            picks.add(_MerchantWalletPick(
              walletId: '${bm['id']}',
              pocketId: '${pm['id']}',
              name: '${bm['name'] ?? 'فرع'} — فرع',
              currency: '${pm['currency']}',
              balance: '${pm['cashBalance'] ?? '0'}',
              isHq: false,
            ));
          }
        }
      }
      if (!mounted) return;
      setState(() {
        _picks = picks;
        _loadingTree = false;
        if (picks.isNotEmpty) {
          _pick = picks.first;
          _cur = picks.first.currency;
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingTree = false;
        _treeError = 'تعذر جلب محافظك من الخادم — تحقق من الاتصال';
      });
    }
  }

  Future<void> _loadRequests() async {
    setState(() => _loadingRequests = true);
    try {
      final list = await context.read<AppState>().fetchPayoutRequests();
      if (!mounted) return;
      setState(() {
        _requests = list;
        _loadingRequests = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingRequests = false);
    }
  }

  Future<void> _refreshQuote() async {
    final amt = _amountCtrl.text.trim().replaceAll(',', '');
    final pick = _pick;
    if (pick == null || amt.isEmpty || double.tryParse(amt) == null || double.parse(amt) <= 0) {
      setState(() => _quote = null);
      return;
    }
    setState(() => _quoting = true);
    try {
      final q = await context.read<AppState>().fetchPayoutQuote(walletId: pick.walletId, currency: _cur, amount: amt);
      if (!mounted) return;
      setState(() {
        _quote = q;
        _quoting = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _quote = null;
        _quoting = false;
      });
      toast(context, e.message, error: true);
    } catch (_) {
      if (mounted) setState(() => _quoting = false);
    }
  }

  double get _balanceMajor {
    final v = double.tryParse(_pick?.balance.replaceAll(',', '') ?? '0') ?? 0;
    return v;
  }

  bool get _amountOk {
    final amt = double.tryParse(_amountCtrl.text.trim().replaceAll(',', ''));
    if (amt == null || amt <= 0) return false;
    if (Money.inputDecimals(_cur) == 0 && !amt.truncateToDouble().toStringAsFixed(0).contains('.')) {
      // YER أرقام صحيحة فقط
    }
    return amt <= _balanceMajor;
  }

  Future<void> _submit() async {
    final pick = _pick;
    if (pick == null) return;
    final amt = _amountCtrl.text.trim().replaceAll(',', '');
    if (!_amountOk) {
      setState(() => '');
      toast(context, 'أدخل مبلغاً صحيحاً لا يتجاوز الرصيد المتاح في هذا الجيب', error: true);
      return;
    }
    if (_destCtrl.text.trim().isEmpty) {
      toast(context, _method == 'BANK' ? 'بيانات الحساب البنكي (IBAN/رقم الحساب/الاسم) إلزامية' : 'رقم المحفظة الإلكترونية إلزامي', error: true);
      return;
    }
    final okGo = await confirmMoney(
      context,
      title: 'طلب تسوية رصيدي',
      amountLine: '${ServerAmt.withCur(amt, _cur)} $_cur — الصافي ${_quote == null ? '' : '${feeAmt(_quote!['net'], _cur)} $_cur'}',
      sub: 'يُحجز المبلغ من محفظتك فوراً ويبقى «رصيداً قابلاً للتسوية» حتى تعتمده الإدارة (تحقق بشري) ثم يُحوَّل الصافي إلى حسابك',
      confirmLabel: 'إرسال الطلب',
    );
    if (!okGo || !mounted) return;
    setState(() => _busy = true);
    final r = await context.read<AppState>().requestPayout(
          walletId: pick.walletId,
          currency: _cur,
          amount: amt,
          method: _method,
          destinationInfo: _destCtrl.text.trim(),
          note: _noteCtrl.text.trim(),
        );
    if (!mounted) return;
    setState(() => _busy = false);
    toast(context, r.message, error: !r.ok);
    if (r.ok) {
      _amountCtrl.clear();
      _noteCtrl.clear();
      await _loadRequests();
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: A2ZAppBar(title: 'تسوية رصيدي', subtitle: 'حجز فوري + اعتماد بشري من الإدارة'),
      body: RefreshIndicator(
        color: cs.primary,
        onRefresh: () async {
          await _loadTree();
          await _loadRequests();
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
          children: [
            // ===== معلومات الحجز =====
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: cs.primary.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: cs.primary.withValues(alpha: 0.35)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.lock_clock_rounded, size: 20, color: cs.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'طلب التسوية يحجز المبلغ من محفظتك فوراً ويبقى «رصيداً قابلاً للتسوية» حتى تعتمده الإدارة (تحقق بشري) — ثم يُحوَّل الصافي بعد رسوم المنصة إلى حسابك البنكي أو محفظتك.',
                      style: TextStyle(fontSize: 11.5, color: cs.onSurface, height: 1.6, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            if (_loadingTree)
              const Padding(padding: EdgeInsets.all(28), child: Center(child: CircularProgressIndicator()))
            else if (_treeError != null)
              ErrorRetryCard(label: _treeError!, onRetry: _loadTree)
            else if (_picks.isEmpty)
              ErrorRetryCard(label: 'لا توجد محافظ تجارية على الخادم — أنشئ مركزك التجاري أولاً', onRetry: _loadTree)
            else ...[
              // ===== المحفظة والجيب =====
              Text('محفظة التسوية', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 12.5, color: cs.onSurface)),
              const SizedBox(height: 8),
              DropdownButtonFormField<_MerchantWalletPick>(
                initialValue: _pick,
                isDense: true,
                decoration: InputDecoration(labelText: 'المركز/الفرع + الجيب', filled: true, fillColor: A2Z.softBgOf(context), border: OutlineInputBorder()),
                items: _picks
                    .map((w) => DropdownMenuItem(
                          value: w,
                          child: Text('${w.name} • ${w.currency} • ${ServerAmt.withCur(w.balance, w.currency)}', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
                        ))
                    .toList(),
                onChanged: (w) {
                  if (w == null) return;
                  setState(() {
                    _pick = w;
                    _cur = w.currency;
                    _quote = null;
                  });
                  _refreshQuote();
                },
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _amountCtrl,
                      keyboardType: TextInputType.numberWithOptions(decimal: Money.inputDecimals(_cur) > 0),
                      textDirection: TextDirection.ltr,
                      onChanged: (_) => _refreshQuote(),
                      decoration: InputDecoration(
                        labelText: 'المبلغ ($_cur)',
                        suffixText: _cur,
                        filled: true,
                        fillColor: A2Z.softBgOf(context),
                        border: const OutlineInputBorder(),
                        helperText: 'المتاح: ${ServerAmt.withCur(_pick?.balance ?? '0', _cur)}',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              // دورة 25 (مواصفة التوحيد): طريقة السحب كانت شرائح اثنتين — قائمة منسدلة.
              DropdownButtonFormField<String>(
                key: ValueKey('payout-method-$_method'),
                initialValue: _method,
                isExpanded: true,
                borderRadius: BorderRadius.circular(14),
                decoration: InputDecoration(
                  labelText: 'طريقة السحب',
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
                      Expanded(child: Text('تحويل بنكي')),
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
              const SizedBox(height: 10),
              TextField(
                controller: _destCtrl,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: _method == 'BANK' ? 'بيانات الحساب البنكي (IBAN/رقم الحساب/الاسم)' : 'رقم المحفظة الإلكترونية',
                  filled: true,
                  fillColor: A2Z.softBgOf(context),
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _noteCtrl,
                maxLines: 2,
                decoration: InputDecoration(labelText: 'ملاحظة للإدارة (اختياري)', filled: true, fillColor: A2Z.softBgOf(context), border: OutlineInputBorder()),
              ),
              const SizedBox(height: 12),

              // ===== معاينة الرسوم لحظياً =====
              if (_quoting)
                const Padding(padding: EdgeInsets.all(14), child: Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))))
              else if (_quote != null) ...[
                FeeBreakdownCard(
                  title: 'تفصيل التسوية',
                  lines: [
                    FeeLine('المبلغ المطلوب', feeAmt(_quote!['gross'], _cur)),
                    FeeLine('رسوم المنصة (${_quote!['platformPct']}%)', feeAmt(_quote!['platformFee'], _cur), negative: true),
                    FeeLine('الصافي الذي يُحوَّل إليك', feeAmt(_quote!['net'], _cur), emphasized: true),
                  ],
                  footnote: 'رسوم المنصة تُقيد في حساب الرسوم المعلقة (2107) ولا تُحوَّل للخزينة إلا بعد المطابقة والفحص',
                ),
                const SizedBox(height: 12),
              ],
              FilledButton(
                onPressed: _busy || !_amountOk || _destCtrl.text.trim().isEmpty ? null : _submit,
                style: FilledButton.styleFrom(
                  backgroundColor: cs.primary,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: _busy
                    ? SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Theme.of(context).brightness == Brightness.dark ? Colors.black : Colors.white))
                    : const Text('إرسال طلب التسوية', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 14.5)),
              ),
            ],
            const SizedBox(height: 20),

            // ===== سجل الطلبات =====
            Text('سجل طلبات التسوية', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 13.5, color: cs.onSurface)),
            const SizedBox(height: 10),
            if (_loadingRequests)
              const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator()))
            else if (_requests.isEmpty)
              Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(color: cs.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: cs.outline.withValues(alpha: 0.6))),
                child: Center(
                  child: Text('لا توجد طلبات تسوية بعد — طلبك الأول يظهر هنا مع حالته', style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                ),
              )
            else
              ..._requests.map(_requestCard),
          ],
        ),
      ),
    );
  }

  Widget _requestCard(Map<String, dynamic> r) {
    final cs = Theme.of(context).colorScheme;
    final status = '${r['status'] ?? ''}';
    final (label, color) = switch (status) {
      'PENDING' => ('محجوز — بانتظار اعتماد الإدارة', A2Z.warnOf(context)),
      'APPROVED' => ('نُفذ — حُوّل الصافي', A2Z.okOf(context)),
      'REJECTED' => ('مرفوض — أُعيد الرصيد', A2Z.destructiveOf(context)),
      'CANCELLED' => ('ملغى', A2Z.inkSoftOf(context)),
      _ => (status, A2Z.inkSoftOf(context)),
    };
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: cs.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: cs.outline.withValues(alpha: 0.6))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('${r['requestNumber'] ?? ''}', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 12.5, color: cs.onSurface)),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
                child: Text(label, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: color)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text('${ServerAmt.withCur('${r['amount'] ?? '0'}', '${r['currency']}')} ${r['currency']}', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 15, color: cs.primary)),
          const SizedBox(height: 6),
          Text('الصافي: ${ServerAmt.withCur('${r['netAmount'] ?? '0'}', '${r['currency']}')} ${r['currency']} • رسوم المنصة: ${ServerAmt.withCur('${r['feePlatform'] ?? '0'}', '${r['currency']}')}', style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant, fontWeight: FontWeight.w700)),
          Text('${(r['method'] ?? 'BANK') == 'BANK' ? 'بنكي' : 'محفظة إلكترونية'} • ${r['destinationInfo'] ?? ''}', style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant), maxLines: 1, overflow: TextOverflow.ellipsis),
          if ((r['reviewNote'] ?? '').toString().isNotEmpty)
            Text('ملاحظة الإدارة: ${r['reviewNote']}', style: TextStyle(fontSize: 10.5, color: A2Z.warnOf(context), fontWeight: FontWeight.w700)),
          if ((r['entryNumber'] ?? '').toString().isNotEmpty)
            Text('قيد: ${r['entryNumber']}', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900, color: cs.primary)),
        ],
      ),
    );
  }
}
