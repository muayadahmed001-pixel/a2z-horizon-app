// ============================================================
// A2Z HORIZON — نوافذ خدمات الوكيل للمستخدم (REQ العميل 28/11 → 30/11)
//  • تغذية الحساب عبر وكيل: قائمة الوكلاء + شارة «المتاح للتغذية» لكل وكيل →
//    العملة (من عملات الوكيل) → المبلغ → طريقة الدفع (نقداً / بنكي / محفظة) →
//    عند البنكي/الإلكتروني: حسابات الوكيل + رقم العملية + اسم المُحوِّل
//    (مطابقة حية بالاسم المسجل) → معاينة الرسوم → إرسال الطلب
//  • استرداد الرصيد عبر وكيل: نفس المسار بحد «المتاح للاسترداد» + رصيدك +
//    بيانات حساب الاستلام + تفصيل الرسوم (المنصة / الوكيل / الصافي نقداً)
//  • طلباتي لدى الوكلاء: متابعة + إلغاء المعلق + سجل الدردشة المحفوظ مع الوكيل
// ============================================================
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/constants.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/fee_summary.dart';
import '../common/picker_sheet.dart';
import '../common/sheets.dart';
import '../common/widgets.dart';
import '../design/a2z_feedback.dart';
import 'funding_hub.dart';

// ============================================================
// ورقتا الطلب: تغذية / استرداد عبر وكيل
// ============================================================
void showAgentFundRequestSheet(BuildContext context) =>
    _showAgentRequestSheet(context, isFund: true);

void showAgentRefundRequestSheet(BuildContext context) =>
    _showAgentRequestSheet(context, isFund: false);

void _showAgentRequestSheet(BuildContext context, {required bool isFund}) {
  final future = context.read<AppState>().fetchAgents();
  A2ZBottomSheet.show(
    context: context,
    title: isFund ? 'تغذية الحساب عبر وكيل' : 'استرداد الرصيد عبر وكيل',
    subtitle: isFund
        ? 'سلّم الوكيل المبلغ نقدياً أو بنكياً أو عبر محفظته — يعتمد الطلب فيُقيد في جيبك'
        : 'حوّل رصيدك إلى نقد من أي وكيل — تصلك قيمة الصافي بعد الرسوم ويُخصم المبلغ من جيبك',
    titleIcon: isFund ? Icons.south_west_rounded : Icons.north_east_rounded,
    builder: (ctx) =>
        _AgentRequestSheet(future: future, isFund: isFund, host: context),
  );
}

class _AgentRequestSheet extends StatefulWidget {
  final Future<List<Map<String, dynamic>>> future;
  final bool isFund;

  /// سياق الصفحة الأصلية — يُستخدم للإشعار بعد إغلاق الورقة
  final BuildContext host;
  const _AgentRequestSheet({
    required this.future,
    required this.isFund,
    required this.host,
  });

  @override
  State<_AgentRequestSheet> createState() => _AgentRequestSheetState();
}

class _AgentRequestSheetState extends State<_AgentRequestSheet> {
  late Future<List<Map<String, dynamic>>> _agentsFuture;
  Map<String, dynamic>? _agent;
  String _currency = '';
  String _method = 'CASH';
  late String _registeredName;
  final _amountCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  final _refCtrl = TextEditingController();
  final _senderCtrl = TextEditingController();
  final _destCtrl = TextEditingController();
  bool _busy = false;
  String? _error;
  Timer? _quoteTimer;
  Map<String, dynamic>? _quote;
  bool _quoteLoading = false;
  String? _quoteError;

  /// مرساة «المبلغ وطريقة الدفع» — بعد اختيار الوكيل يُمرَّر الشاشة إليها تلقائياً
  /// (تقنية 1-2-3: اختر الوكيل ← المبلغ يصلك مباشرة ← أرسل) — REQ العميل الجديد
  final GlobalKey _amountSectionKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _agentsFuture = widget.future;
    _registeredName = (context.read<AppState>().me?.name ?? '').trim();
    _senderCtrl.text = _registeredName;
    _senderCtrl.addListener(_refresh);
    _amountCtrl.addListener(_onAmountChanged);
  }

  void _refresh() => setState(() {});

  @override
  void dispose() {
    _quoteTimer?.cancel();
    _senderCtrl.removeListener(_refresh);
    _amountCtrl.removeListener(_onAmountChanged);
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    _refCtrl.dispose();
    _senderCtrl.dispose();
    _destCtrl.dispose();
    super.dispose();
  }

  void _retryAgents() =>
      setState(() => _agentsFuture = context.read<AppState>().fetchAgents());

  // ---------- مشتقات من بيانات الوكيل ----------

  static List<String> _currenciesOf(Map<String, dynamic> a) =>
      ((a['currencies'] as List?) ?? [])
          .map((e) => e.toString())
          .where((e) => e.isNotEmpty)
          .toList();

  /// صف «المتاح» لهذا الوكيل بالعملة المختارة (available == null → غير محدود)
  Map<String, dynamic>? _availRow(Map<String, dynamic> a) {
    final list =
        (a[widget.isFund ? 'feedAvailable' : 'refundAvailable'] as List?) ?? [];
    for (final e in list) {
      if (e is Map && e['currency'].toString() == _currency) {
        return Map<String, dynamic>.from(e);
      }
    }
    return null;
  }

  static String? _availableRaw(Map<String, dynamic>? row) {
    if (row == null) return null;
    final v = row['available'];
    if (v == null) return null;
    final s = v.toString();
    return s.isEmpty ? null : s;
  }

  static double? _availableDouble(String? raw) =>
      raw == null ? null : double.tryParse(raw.replaceAll(',', ''));

  /// رصيدي بالعملة المختارة (وحدات صغرى) من جيوب الجهاز — null إن لم يوجد جيب بهذه العملة
  int? get _myBalanceMinor {
    for (final p in context.read<AppState>().userPockets) {
      if (p.currency == _currency) return p.balance;
    }
    return null;
  }

  bool get _hasAmount => _amountCtrl.text.trim().isNotEmpty;
  int get _amountMinor => Money.parseCur(_amountCtrl.text, cur: _currency);
  bool get _nonCash => _method != 'CASH';
  bool get _senderMatches =>
      _registeredName.isNotEmpty && _senderCtrl.text.trim() == _registeredName;

  /// أخطاء المبلغ (الحد المتاح للوكيل + رصيدي) — تُعرض حية وتُعطّل زر الإرسال
  String? get _amountError {
    if (!_hasAmount) return null;
    final minor = _amountMinor;
    if (minor <= 0) return 'أدخل مبلغاً صحيحاً أكبر من صفر';
    final amt = minor / 100.0;
    final a = _agent;
    if (a == null) return null;
    final row = _availRow(a);
    final raw = _availableRaw(row);
    final avail = _availableDouble(raw);
    if (avail != null && amt > avail) {
      final limit = feeAmt(row!['available'], _currency);
      return widget.isFund
          ? 'يتجاوز حد التغذية المتاح لهذا الوكيل ($limit)'
          : 'يتجاوز حد الاسترداد المتاح لهذا الوكيل ($limit)';
    }
    if (!widget.isFund) {
      final bal = _myBalanceMinor;
      if (bal != null && minor > bal) return 'رصيدك لا يكفي';
    }
    return null;
  }

  /// الحقول الإلزامية حسب طريقة الدفع — تُفحص عند الإرسال
  String? get _formError {
    if (_agent == null) return 'اختر الوكيل أولاً';
    if (!_hasAmount || _amountMinor <= 0) {
      return 'أدخل مبلغاً صحيحاً أكبر من صفر';
    }
    if (_nonCash) {
      if (widget.isFund) {
        if (_refCtrl.text.trim().isEmpty) {
          return 'رقم العملية / السند إلزامي عند الدفع بنكياً أو إلكترونياً';
        }
        if (_senderCtrl.text.trim().isEmpty) {
          return 'أدخل اسم المُحوِّل كما في السند';
        }
      } else if (_destCtrl.text.trim().isEmpty) {
        return 'أدخل بيانات حسابك للاستلام';
      }
    }
    return null;
  }

  // ---------- اختيار الوكيل / العملة ----------

  void _selectAgent(Map<String, dynamic> a) {
    setState(() {
      _agent = a;
      final curs = _currenciesOf(a);
      if (curs.isNotEmpty && !curs.contains(_currency)) _currency = curs.first;
    });
    _scheduleQuote();
    _ensureAmountVisible();
  }

  /// ينزل تلقائياً إلى قسم المبلغ بعد الاختيار — العميل لا يتوه ولا يبحث بعينه
  void _ensureAmountVisible() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = _amountSectionKey.currentContext;
      if (c != null && c.mounted) {
        Scrollable.ensureVisible(
          c,
          duration: const Duration(milliseconds: 380),
          curve: Curves.easeOutCubic,
          alignment: 0.04,
        );
      }
    });
  }

  /// المنتقي البحثي للوكلاء: مربع بحث + قائمة بالوكلاء (اسم/هاتف/عملات/شارة دعم العملة)
  Future<void> _openAgentPicker(List<Map<String, dynamic>> list) async {
    final accent = widget.isFund ? A2Z.okOf(context) : A2Z.warnOf(context);
    A2ZPickerItem<Map<String, dynamic>>? current;
    if (_agent != null) {
      current = A2ZPickerItem<Map<String, dynamic>>(
        value: _agent!,
        title: '${_agent!['fullName'] ?? ''}',
      );
    }
    final picked = await A2ZSearchPickerSheet.show<Map<String, dynamic>>(
      context: context,
      title: widget.isFund ? 'اختر وكيل التغذية' : 'اختر وكيل الاسترداد',
      subtitle:
          'ابحث بالاسم أو رقم الهاتف — حد كل وكيل المتاح له مذكور في بطاقته',
      searchHint: 'اسم الوكيل أو رقم هاتفه…',
      emptyText: 'لا يوجد وكيل بهذا البحث — جرّب جزءاً من الاسم أو الرقم',
      selected: current,
      items: [
        for (final a in list)
          A2ZPickerItem<Map<String, dynamic>>(
            value: a,
            title: '${a['fullName'] ?? ''}',
            subtitle:
                '${'${a['countryCode'] ?? ''} ${a['phone'] ?? ''}'.trim()}'
                '${_currenciesOf(a).isEmpty ? '' : ' • ${_currenciesOf(a).join('، ')}'}',
            icon: Icons.storefront_rounded,
            tint: accent,
            badge: _currency.isNotEmpty && _currenciesOf(a).contains(_currency)
                ? (a['kycVerified'] == true ? 'موثق' : null)
                : 'لا يدعم $_currency',
          ),
      ],
    );
    if (picked != null && mounted) _selectAgent(picked.value);
  }

  void _onAmountChanged() {
    setState(() {});
    _scheduleQuote();
  }

  // ---------- معاينة الرسوم (مؤجَّلة 500ms) ----------

  String get _quoteKey =>
      '${_agent?['walletId'] ?? ''}|$_currency|${_amountCtrl.text.trim()}|${widget.isFund}';

  void _scheduleQuote() {
    _quoteTimer?.cancel();
    final minor = _amountMinor;
    if (_agent == null || !_hasAmount || minor <= 0 || _amountError != null) {
      setState(() {
        _quote = null;
        _quoteError = null;
        _quoteLoading = false;
      });
      return;
    }
    final key = _quoteKey;
    setState(() {
      _quoteLoading = true;
      _quoteError = null;
    });
    _quoteTimer = Timer(const Duration(milliseconds: 500), () async {
      if (!mounted) return;
      final app = context.read<AppState>();
      final walletId = '${_agent!['walletId']}';
      try {
        final q = await app.fetchAgentQuote(
          agentWalletId: walletId,
          currency: _currency,
          amount: amountToSendText(minor, _currency),
          isFund: widget.isFund,
        );
        if (!mounted || key != _quoteKey) return;
        setState(() {
          _quote = q;
          _quoteLoading = false;
          _quoteError = null;
        });
      } catch (_) {
        if (!mounted || key != _quoteKey) return;
        setState(() {
          _quoteLoading = false;
          _quoteError = 'تعذر حساب الرسوم الآن — ستُحسب عند الإرسال';
        });
      }
    });
  }

  // ---------- الإرسال ----------

  Future<void> _submit() async {
    final err = _formError ?? _amountError;
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    final app = context.read<AppState>();
    final minor = _amountMinor;
    final note = _noteCtrl.text.trim();
    final dest = _destCtrl.text.trim();
    setState(() {
      _busy = true;
      _error = null;
    });
    final OpResult r;
    if (widget.isFund) {
      r = await app.requestAgentFund(
        agentWalletId: '${_agent!['walletId']}',
        currency: _currency,
        amount: amountToSendText(minor, _currency),
        method: _method,
        note: note.isEmpty ? null : note,
        operationRef: _nonCash ? _refCtrl.text.trim() : null,
        senderName: _nonCash ? _senderCtrl.text.trim() : null,
      );
    } else {
      // بيانات حساب الاستلام تُضمَّن في الملاحظة ليصل إليها الوكيل عند الصرف البنكي/الإلكتروني
      final effectiveNote = (_nonCash && dest.isNotEmpty)
          ? 'بيانات حساب الاستلام: $dest${note.isEmpty ? '' : '\nملاحظة: $note'}'
          : note;
      r = await app.requestAgentRefund(
        agentWalletId: '${_agent!['walletId']}',
        currency: _currency,
        amount: amountToSendText(minor, _currency),
        method: _method,
        note: effectiveNote.isEmpty ? null : effectiveNote,
        senderName: _nonCash && _senderCtrl.text.trim().isNotEmpty
            ? _senderCtrl.text.trim()
            : null,
      );
    }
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

  // ---------- البناء ----------

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _agentsFuture,
      builder: (ctx, snap) {
        if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
          // v16.46.3: هيكل قائمة بدل الدوار (قائمة الوكلاء صفوف معروفة)
          return const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 24),
            child: A2ZSkeletonList(count: 3),
          );
        }
        if (snap.hasError) {
          return SizedBox(
            height: 300,
            child: ErrorRetryCard(
              label: 'تعذر جلب قائمة الوكلاء — تحقق من الاتصال',
              error: snap.error,
              onRetry: _retryAgents,
            ),
          );
        }
        final list = snap.data ?? [];
        // الوكيل الافتراضي = الأول (دون setState أثناء البناء)
        if (_agent != null &&
            list.isNotEmpty &&
            !list.any((a) => '${a['walletId']}' == '${_agent!['walletId']}')) {
          _agent = null;
          _currency = '';
        }
        if (_agent == null && list.isNotEmpty) {
          _agent = list.first;
          final curs = _currenciesOf(list.first);
          if (curs.isNotEmpty && !curs.contains(_currency)) {
            _currency = curs.first;
          }
        }
        final agentCurs = _agent == null
            ? const <String>[]
            : _currenciesOf(_agent!);
        final accent = widget.isFund ? A2Z.okOf(context) : A2Z.warnOf(context);
        final amountErr = _amountError;
        final myBal = widget.isFund ? null : _myBalanceMinor;

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Label(
              'الوكيل — المتاح ${widget.isFund ? 'للتغذية' : 'للاسترداد'} بعملة ${_currency.isEmpty ? '…' : _currency}',
            ),
            const SizedBox(height: 6),
            if (list.isEmpty)
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: A2Z.softBgOf(context),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: A2Z.lineOf(context)),
                ),
                child: Column(
                  children: [
                    Icon(
                      Icons.store_mall_directory_outlined,
                      size: 40,
                      color: A2Z.ink3Of(context),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'لا يوجد وكلاء مفعّلون حالياً — تواصل مع الإدارة',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'A2Z',
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: A2Z.ink3Of(context),
                      ),
                    ),
                  ],
                ),
              )
            else ...[
              // بطاقة الوكيل المختار فقط + زر البحث بدل قائمة كل الوكلاء المفتوحة
              // (لا تشغل مساحة الشاشة — REQ العميل: زر قائمة + مربع بحث)
              _agentTile(_agent!),
              OutlinedButton.icon(
                onPressed: () => _openAgentPicker(list),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 42),
                  side: BorderSide(color: A2Z.lineOf(context)),
                ),
                icon: const Icon(Icons.travel_explore_rounded, size: 17),
                label: Text(
                  list.length > 1
                      ? 'تغيير الوكيل — بحث في ${list.length} وكلاء'
                      : 'عرض الوكلاء',
                  style: const TextStyle(
                    fontFamily: 'A2Z',
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 14),
            Container(
              key: _amountSectionKey,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: _currencyDropdown(agentCurs)),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: HubAmountField(
                      controller: _amountCtrl,
                      currency: _currency.isEmpty ? 'YER' : _currency,
                      label: 'المبلغ (${_currency.isEmpty ? '—' : _currency})',
                      hint:
                          Money.inputDecimals(
                                _currency.isEmpty ? 'YER' : _currency,
                              ) ==
                              0
                          ? 'أرقام صحيحة فقط'
                          : null,
                    ),
                  ),
                ],
              ),
            ),
            if (amountErr != null)
              Padding(
                padding: const EdgeInsets.only(top: 6, right: 4),
                child: Text(
                  amountErr,
                  style: TextStyle(
                    fontFamily: 'A2Z',
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: A2Z.destructiveOf(context),
                    height: 1.4,
                  ),
                ),
              )
            else if (myBal != null)
              Padding(
                padding: const EdgeInsets.only(top: 6, right: 4),
                child: Text(
                  'رصيدك في جيب $_currency: ${Money.fmt(myBal, withSymbol: true, cur: _currency)}',
                  style: TextStyle(
                    fontFamily: 'A2Z',
                    fontSize: 11,
                    color: A2Z.ink3Of(context),
                  ),
                ),
              ),
            const SizedBox(height: 12),
            // v16.4x: طريقة الدفع في قائمة منسدلة بدل شرائح
            DropdownButtonFormField<String>(
              key: ValueKey('agent-method-$_method'),
              initialValue: _method,
              isExpanded: true,
              borderRadius: BorderRadius.circular(14),
              decoration: InputDecoration(
                labelText: 'طريقة الدفع',
                prefixIcon: const Icon(Icons.payments_rounded, size: 18),
                filled: true,
                fillColor: A2Z.softBgOf(context),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
              ),
              items: const [
                DropdownMenuItem(
                  value: 'CASH',
                  child: Row(children: [
                    Icon(Icons.payments_rounded, size: 17),
                    SizedBox(width: 8),
                    Expanded(child: Text('نقداً بيد اليد')),
                  ]),
                ),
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
            const SizedBox(height: 12),
            if (_nonCash) ...[
              if (widget.isFund) ..._fundProofSection() else _destField(),
            ],
            const SizedBox(height: 10),
            TextField(
              controller: _noteCtrl,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: 'ملاحظة للوكيل (اختياري)',
                prefixIcon: const Icon(Icons.notes_rounded),
                filled: true,
                fillColor: A2Z.softBgOf(context),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
            const SizedBox(height: 12),
            _quoteCard(accent),
            if (_error != null) ...[
              const SizedBox(height: 10),
              _InlineError(_error!),
            ],
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: _busy || (_hasAmount && amountErr != null)
                  ? null
                  : _submit,
              style: FilledButton.styleFrom(
                backgroundColor: accent,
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
                        color: Theme.of(context).brightness == Brightness.dark
                            ? Colors.black
                            : Colors.white,
                      ),
                    )
                  : Icon(
                      widget.isFund
                          ? Icons.south_west_rounded
                          : Icons.north_east_rounded,
                      size: 18,
                    ),
              label: Text(
                _busy
                    ? 'جارٍ الإرسال…'
                    : (widget.isFund
                          ? 'إرسال طلب التغذية للوكيل'
                          : 'إرسال طلب الاسترداد للوكيل'),
                style: const TextStyle(
                  fontFamily: 'A2Z',
                  fontWeight: FontWeight.w600,
                  fontSize: 14.5,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _currencyDropdown(List<String> curs) {
    return SizedBox(
      height: 48,
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: 'العملة',
          filled: true,
          fillColor: A2Z.softBgOf(context),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 2,
          ),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            value: curs.contains(_currency) ? _currency : null,
            isDense: false,
            isExpanded: true,
            hint: Text(
              'اختر',
              style: TextStyle(
                fontFamily: 'A2Z',
                fontSize: 13,
                color: A2Z.ink3Of(context),
              ),
            ),
            items: [
              for (final c in curs)
                DropdownMenuItem(
                  value: c,
                  child: Text(
                    '$c — ${Currencies.nameOf(c)}',
                    style: const TextStyle(
                      fontFamily: 'A2Z',
                      fontWeight: FontWeight.w600,
                      fontSize: 12.5,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (v) {
              if (v == null || v == _currency) return;
              setState(() => _currency = v);
              _scheduleQuote();
            },
          ),
        ),
      ),
    );
  }

  Widget _agentTile(Map<String, dynamic> a) {
    final selected =
        _agent != null && '${_agent!['walletId']}' == '${a['walletId']}';
    final accent = widget.isFund ? A2Z.okOf(context) : A2Z.warnOf(context);
    final curs = _currenciesOf(a);
    final kyc = a['kycVerified'] == true;
    final supports = _currency.isNotEmpty && curs.contains(_currency);
    final row = supports ? _availRow(a) : null;
    final raw = _availableRaw(row);
    final avail = _availableDouble(raw);
    final phone = '${a['countryCode'] ?? ''} ${a['phone'] ?? ''}'.trim();
    return GestureDetector(
      onTap: () => _selectAgent(a),
      behavior: HitTestBehavior.opaque,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: selected
              ? accent.withValues(alpha: 0.07)
              : A2Z.softBgOf(context),
          borderRadius: BorderRadius.circular(13),
          border: Border.all(
            color: selected ? accent : A2Z.lineOf(context),
            width: selected ? 1.6 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  selected
                      ? Icons.check_circle_rounded
                      : Icons.storefront_rounded,
                  color: selected ? accent : A2Z.ink3Of(context),
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              '${a['fullName'] ?? ''}',
                              style: TextStyle(
                                fontFamily: 'A2Z',
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                                color: A2Z.inkOf(context),
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (kyc) ...[
                            const SizedBox(width: 6),
                            const _KycBadge(),
                          ],
                        ],
                      ),
                      if (phone.isNotEmpty)
                        Text(
                          phone,
                          textDirection: TextDirection.ltr,
                          textAlign: TextAlign.start,
                          style: TextStyle(
                            fontFamily: 'A2Z',
                            fontSize: 11,
                            color: A2Z.ink3Of(context),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                if (supports)
                  LimitBadge(
                    label: widget.isFund
                        ? 'المتاح للتغذية'
                        : 'المتاح للاسترداد',
                    value: feeAmt(raw ?? '0', _currency),
                    unlimited: raw == null,
                    zero: avail == 0,
                  )
                else if (_currency.isNotEmpty)
                  Text(
                    'لا يدعم $_currency',
                    style: TextStyle(
                      fontFamily: 'A2Z',
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: A2Z.ink3Of(context),
                    ),
                  ),
                const Spacer(),
                Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: [
                    for (final c in curs)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.surface,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: A2Z.lineOf(context)),
                        ),
                        child: Text(
                          c,
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w600,
                            color: A2Z.ink3Of(context),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// قسم إثبات الدفع البنكي/الإلكتروني في ورقة التغذية: حسابات الوكيل + رقم العملية + اسم المُحوِّل
  List<Widget> _fundProofSection() {
    final accs = (_agent?['accounts'] as List?) ?? [];
    final ofKind = accs
        .whereType<Map>()
        .where(
          (e) =>
              (e['kind'] ?? '').toString().toUpperCase() == _method &&
              e['active'] != false,
        )
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    final sameCur = ofKind
        .where((e) => (e['currency'] ?? '').toString() == _currency)
        .toList();
    final shown = sameCur.isNotEmpty ? sameCur : ofKind;
    return [
      _Label(
        'حوّل إلى أحد حسابات الوكيل (${methodLabelAr(_method)})',
        icon: Icons.account_balance_wallet_outlined,
      ),
      const SizedBox(height: 6),
      if (shown.isEmpty)
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: A2Z.warnSoftOf(context),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: A2Z.warnOf(context).withValues(alpha: 0.3),
            ),
          ),
          child: Text(
            'لم يُدرج الوكيل حساباً بهذه الطريقة بعد — اختر «نقداً بيد اليد» أو راجعه من سجل الدردشة',
            style: TextStyle(
              fontFamily: 'A2Z',
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: A2Z.inkSoftOf(context),
              height: 1.45,
            ),
          ),
        )
      else
        for (final a in shown) _AgentAccountRow(a: a),
      const SizedBox(height: 10),
      TextField(
        controller: _refCtrl,
        textDirection: TextDirection.ltr,
        style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w600),
        decoration: InputDecoration(
          labelText: 'رقم العملية / السند *',
          helperText: 'من إيصال التحويل أو رسالة البنك/المحفظة',
          helperMaxLines: 2,
          prefixIcon: const Icon(Icons.receipt_long_rounded),
          filled: true,
          fillColor: A2Z.softBgOf(context),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      const SizedBox(height: 10),
      TextField(
        controller: _senderCtrl,
        decoration: InputDecoration(
          labelText: 'اسم المُحوِّل (الاسم الرباعي كما في السند) *',
          prefixIcon: const Icon(Icons.badge_outlined),
          suffixIcon: _senderCtrl.text.trim().isEmpty
              ? null
              : Icon(
                  _senderMatches
                      ? Icons.check_circle_rounded
                      : Icons.warning_amber_rounded,
                  color: _senderMatches
                      ? A2Z.okOf(context)
                      : A2Z.warnOf(context),
                ),
          filled: true,
          fillColor: A2Z.softBgOf(context),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      _senderIndicator(),
      const SizedBox(height: 8),
      const NameMatchNotice(compact: true),
    ];
  }

  Widget _senderIndicator() {
    final typed = _senderCtrl.text.trim();
    if (typed.isEmpty || _registeredName.isEmpty) {
      return const SizedBox.shrink();
    }
    final ok = _senderMatches;
    final color = ok ? A2Z.okOf(context) : A2Z.warnOf(context);
    return Padding(
      padding: const EdgeInsets.only(top: 6, right: 4),
      child: Row(
        children: [
          Icon(
            ok ? Icons.check_circle_rounded : Icons.warning_amber_rounded,
            size: 15,
            color: color,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              ok
                  ? 'مطابق — اسم المُحوِّل يطابق اسمك المسجل'
                  : 'لا يطابق الاسم المسجل — قد يُرفض الطلب، استخدم حساباً باسمك',
              style: TextStyle(
                fontFamily: 'A2Z',
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: color,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _destField() {
    final isBank = _method == 'BANK';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _destCtrl,
          maxLines: 2,
          decoration: InputDecoration(
            labelText: 'بيانات حسابك للاستلام *',
            hintText: isBank
                ? 'الاسم الرباعي • اسم البنك • رقم الحساب أو IBAN'
                : 'رقم المحفظة • اسم المزوّد • الاسم كما في المحفظة',
            hintMaxLines: 2,
            prefixIcon: const Icon(Icons.account_balance_wallet_rounded),
            filled: true,
            fillColor: A2Z.softBgOf(context),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          ),
        ),
      ],
    );
  }

  Widget _quoteCard(Color accent) {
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
    final platformFee =
        double.tryParse('${q['platformFee'] ?? '0'}'.replaceAll(',', '')) ?? 0;
    final agentFee =
        double.tryParse('${q['agentFee'] ?? '0'}'.replaceAll(',', '')) ?? 0;
    final footnote = _quoteLoading ? 'جارٍ تحديث الأرقام…' : null;
    if (widget.isFund && platformFee == 0 && agentFee == 0) {
      return FeeBreakdownCard(
        title: 'تفصيل التغذية',
        icon: Icons.south_west_rounded,
        lines: [
          FeeLine(
            'لا عمولة على التغذية — يُقيد كامل المبلغ في جيبك',
            feeAmt(q['gross'], cur),
            emphasized: true,
          ),
        ],
        footnote: footnote,
      );
    }
    return FeeBreakdownCard(
      title: widget.isFund ? 'تفصيل التغذية' : 'تفصيل الاسترداد',
      icon: widget.isFund ? Icons.south_west_rounded : Icons.north_east_rounded,
      lines: [
        FeeLine('المبلغ', feeAmt(q['gross'], cur)),
        FeeLine(
          'رسوم المنصة (${pctText(q['platformPct'])}%)',
          '- ${feeAmt(q['platformFee'], cur)}',
          negative: true,
        ),
        FeeLine(
          'عمولة الوكيل (${pctText(q['agentPct'])}%)',
          '- ${feeAmt(q['agentFee'], cur)}',
          negative: true,
        ),
        FeeLine(
          widget.isFund
              ? 'الصافي المُقيَّد في جيبك'
              : 'الصافي الذي ستستلمه نقداً',
          feeAmt(q['net'], cur),
          emphasized: true,
        ),
      ],
      footnote: footnote,
    );
  }
}

// ============================================================
// مكوّنات صغيرة مشتركة بين الورقة والصفحة
// ============================================================

class _Label extends StatelessWidget {
  final String text;
  final IconData? icon;
  const _Label(this.text, {this.icon});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        if (icon != null) ...[
          Icon(icon, size: 15, color: A2Z.ink3Of(context)),
          const SizedBox(width: 6),
        ],
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontFamily: 'A2Z',
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: A2Z.ink3Of(context),
            ),
          ),
        ),
      ],
    );
  }
}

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

class _KycBadge extends StatelessWidget {
  const _KycBadge();

  @override
  Widget build(BuildContext context) {
    final c = A2Z.okOf(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.verified_user_rounded, size: 11, color: c),
          const SizedBox(width: 3),
          Text(
            'موثق',
            style: TextStyle(
              fontFamily: 'A2Z',
              fontSize: 9.5,
              fontWeight: FontWeight.w600,
              color: c,
            ),
          ),
        ],
      ),
    );
  }
}

/// صف حساب الوكيل (بنك/محفظة) مع زر نسخ
class _AgentAccountRow extends StatelessWidget {
  final Map<String, dynamic> a;
  const _AgentAccountRow({required this.a});

  @override
  Widget build(BuildContext context) {
    final isBank = (a['kind'] ?? 'BANK').toString().toUpperCase() == 'BANK';
    final tint = isBank ? A2Z.infoOf(context) : A2Z.warnOf(context);
    final number = (a['accountNumber'] ?? '').toString();
    final iban = (a['iban'] ?? '').toString();
    final wallet = (a['walletNumber'] ?? '').toString();
    final copyValue = number.isNotEmpty
        ? number
        : (wallet.isNotEmpty ? wallet : iban);
    final copyLabel = isBank ? 'رقم الحساب' : 'رقم المحفظة';
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: A2Z.lineOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isBank
                    ? Icons.account_balance_rounded
                    : Icons.smartphone_rounded,
                size: 16,
                color: tint,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${a['providerName'] ?? ''} • ${a['currency'] ?? ''}',
                  style: TextStyle(
                    fontFamily: 'A2Z',
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: A2Z.inkOf(context),
                  ),
                ),
              ),
              if (copyValue.isNotEmpty)
                GestureDetector(
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: copyValue));
                    toast(context, 'نُسخ $copyLabel');
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: Icon(
                      Icons.copy_rounded,
                      size: 16,
                      color: A2Z.primaryOf(context),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'الاسم: ${a['holderName'] ?? ''}',
            style: TextStyle(
              fontFamily: 'A2Z',
              fontSize: 11,
              color: A2Z.ink3Of(context),
            ),
          ),
          if (number.isNotEmpty)
            Text(
              'رقم الحساب: $number',
              textDirection: TextDirection.ltr,
              textAlign: TextAlign.start,
              style: TextStyle(
                fontFamily: 'A2Z',
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: A2Z.inkOf(context),
              ),
            ),
          if (iban.isNotEmpty)
            Text(
              'IBAN: $iban',
              textDirection: TextDirection.ltr,
              textAlign: TextAlign.start,
              style: TextStyle(
                fontFamily: 'A2Z',
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: A2Z.inkOf(context),
              ),
            ),
          if (wallet.isNotEmpty)
            Text(
              'رقم المحفظة: $wallet',
              textDirection: TextDirection.ltr,
              textAlign: TextAlign.start,
              style: TextStyle(
                fontFamily: 'A2Z',
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: A2Z.inkOf(context),
              ),
            ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  final String k;
  final String v;
  final bool mono;
  const _Row(this.k, this.v, {this.mono = false});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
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
              textDirection: mono ? TextDirection.ltr : null,
              textAlign: mono ? TextAlign.start : null,
              style: TextStyle(
                fontFamily: 'A2Z',
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: A2Z.inkOf(context),
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NoteBox extends StatelessWidget {
  final IconData icon;
  final String label;
  final String text;
  final Color? tint;
  const _NoteBox({
    required this.icon,
    required this.label,
    required this.text,
    this.tint,
  });

  @override
  Widget build(BuildContext context) {
    final c = tint ?? A2Z.warnOf(context);
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: c.withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: c),
          const SizedBox(width: 8),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '$label: ',
                    style: TextStyle(fontWeight: FontWeight.w600, color: c),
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

// ============================================================
// صفحة: طلباتي لدى الوكلاء (متابعة + إلغاء المعلق + سجل الدردشة)
// ============================================================
class MyAgentRequestsPage extends StatefulWidget {
  const MyAgentRequestsPage({super.key});

  @override
  State<MyAgentRequestsPage> createState() => _MyAgentRequestsPageState();
}

class _MyAgentRequestsPageState extends State<MyAgentRequestsPage> {
  late Future<List<Map<String, dynamic>>> _future;
  // v16.4.7: إعادة تحميل تلقائية عندما تزدوم دورة مزامنة جديدة من الخادم —
  // كان статус الطلب يبقى «بانتظار الموافقة» حتى السحب اليدوي رغم أن الوكيل
  // اعتمده فعلاً (ونفس الأمر مع الرفض) — الآن تتحدث القائمة وحدها
  int _lastGen = -1;

  @override
  void initState() {
    super.initState();
    _future = context.read<AppState>().fetchAgentRequests(mine: true);
    _lastGen = context.read<AppState>().serverGeneration;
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

  void _reload() => setState(
    () => _future = context.read<AppState>().fetchAgentRequests(mine: true),
  );

  Future<void> _refresh() async {
    _reload();
    await _future.catchError((_) => <Map<String, dynamic>>[]);
  }

  void _openChat(BuildContext context, Map<String, dynamic> r) {
    A2ZBottomSheet.show(
      context: context,
      title: 'سجل الدردشة المحفوظ مع الوكيل',
      subtitle: 'كل رسالة تُحفظ في السجل — بديل الملاحظة',
      titleIcon: Icons.forum_rounded,
      builder: (ctx) => _RequestChatSheet(request: r, onSent: _reload),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const A2ZAppBar(title: 'طلباتي لدى الوكلاء'),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: FutureBuilder<List<Map<String, dynamic>>>(
          future: _future,
          builder: (ctx, snap) {
            if (snap.connectionState == ConnectionState.waiting &&
                !snap.hasData) {
              // v16.46.3: هيكل قائمة بدل الدوار (الطلبات بطاقات معروفة الشكل)
              return const Padding(
                padding: EdgeInsets.fromLTRB(14, 12, 14, 24),
                child: A2ZSkeletonList(count: 4),
              );
            }
            if (snap.hasError) {
              return ErrorRetryCard(
                label: 'تعذر تحميل الطلبات — تحقق من الاتصال',
                error: snap.error,
                onRetry: _reload,
              );
            }
            final list = snap.data ?? [];
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
              children: list.isEmpty
                  ? const [_EmptyRequests()]
                  : [
                      for (final r in list)
                        _AgentRequestCard(
                          r: r,
                          onChanged: _reload,
                          onChat: () => _openChat(context, r),
                        ),
                    ],
            );
          },
        ),
      ),
    );
  }
}

class _EmptyRequests extends StatelessWidget {
  const _EmptyRequests();

  @override
  Widget build(BuildContext context) {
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
            Icons.store_mall_directory_outlined,
            size: 44,
            color: A2Z.ink3Of(context),
          ),
          const SizedBox(height: 12),
          Text(
            'لا توجد طلبات بعد',
            style: TextStyle(
              fontFamily: 'A2Z',
              fontWeight: FontWeight.w600,
              fontSize: 15,
              color: A2Z.inkOf(context),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'اطلب تغذية الحساب عبر وكيل بعد تسليمه المبلغ نقدياً أو بنكياً،\nأو اطلب استرداد رصيدك نقداً من أي وكيل — تظهر الطلبات هنا لمتابعتها.',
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

class _AgentRequestCard extends StatelessWidget {
  final Map<String, dynamic> r;
  final VoidCallback onChanged;
  final VoidCallback onChat;
  const _AgentRequestCard({
    required this.r,
    required this.onChanged,
    required this.onChat,
  });

  @override
  Widget build(BuildContext context) {
    final type = (r['type'] ?? '').toString().toUpperCase() == 'FUND';
    final status = (r['status'] ?? '').toString();
    final cur = (r['currency'] ?? '').toString();
    final entry = (r['entryNumber'] ?? '').toString();
    final agentNote = (r['agentNote'] ?? '').toString();
    final customerNote = (r['customerNote'] ?? '').toString();
    final opRef = (r['operationRef'] ?? '').toString();
    final sender = (r['senderName'] ?? '').toString();
    final nameOk = r['nameMatchOk'];
    final accent = type ? A2Z.okOf(context) : A2Z.warnOf(context);
    final (statusLabel, statusColor) = _statusOf(
      context,
      status,
      entry: entry,
      agentNote: agentNote,
    );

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
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  type ? Icons.south_west_rounded : Icons.north_east_rounded,
                  color: accent,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      type ? 'تغذية عبر وكيل' : 'استرداد الرصيد',
                      style: TextStyle(
                        fontFamily: 'A2Z',
                        fontWeight: FontWeight.w600,
                        fontSize: 13.5,
                        color: A2Z.inkOf(context),
                      ),
                    ),
                    Text(
                      '${methodLabelAr('${r['method'] ?? ''}')} • ${Dates.ago('${r['createdAt'] ?? ''}')}',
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
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                      color: accent,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      statusLabel,
                      textAlign: TextAlign.end,
                      style: TextStyle(
                        fontFamily: 'A2Z',
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: statusColor,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'الوكيل: ${r['agentName'] ?? ''} • ${r['agentPhone'] ?? ''}',
            style: TextStyle(
              fontFamily: 'A2Z',
              fontSize: 11.5,
              color: A2Z.ink3Of(context),
            ),
          ),
          Text(
            'طلب ${r['requestNumber'] ?? ''}',
            style: TextStyle(
              fontFamily: 'A2Z',
              fontSize: 10.5,
              color: A2Z.ink3Of(context),
            ),
          ),
          const SizedBox(height: 6),
          if (opRef.isNotEmpty) _Row('رقم العملية / السند', opRef, mono: true),
          if (sender.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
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
                      sender,
                      style: TextStyle(
                        fontFamily: 'A2Z',
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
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
                            fontWeight: FontWeight.w600,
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
          if (!type && (r['feePlatform'] != null || r['feeAgent'] != null)) ...[
            const SizedBox(height: 6),
            FeeBreakdownCard(
              title: 'تفصيل الاسترداد',
              icon: Icons.north_east_rounded,
              lines: [
                FeeLine('المبلغ', feeAmt(r['amount'], cur)),
                FeeLine(
                  'رسوم المنصة',
                  '- ${feeAmt(r['feePlatform'], cur)}',
                  negative: true,
                ),
                FeeLine(
                  'عمولة الوكيل',
                  '- ${feeAmt(r['feeAgent'], cur)}',
                  negative: true,
                ),
                FeeLine(
                  'الصافي الذي ستستلمه نقداً',
                  feeAmt(r['netAmount'], cur),
                  emphasized: true,
                ),
              ],
            ),
          ],
          if (customerNote.isNotEmpty) ...[
            const SizedBox(height: 6),
            _NoteBox(
              icon: Icons.notes_rounded,
              label: 'ملاحظتك',
              text: customerNote,
              tint: A2Z.ink3Of(context),
            ),
          ],
          if (agentNote.isNotEmpty && status != 'REJECTED') ...[
            const SizedBox(height: 6),
            _NoteBox(
              icon: Icons.storefront_rounded,
              label: 'ملاحظة الوكيل',
              text: agentNote,
            ),
          ],
          if (entry.isNotEmpty) _Row('رقم القيد', entry, mono: true),
          const SizedBox(height: 8),
          Row(
            children: [
              if (status == 'PENDING')
                TextButton.icon(
                  onPressed: () async {
                    final okGo = await confirmMoney(
                      context,
                      title: 'إلغاء الطلب',
                      amountLine:
                          'سيُلغي طلب ${r['requestNumber'] ?? ''} قبل اعتماد الوكيل',
                      confirmLabel: 'إلغاء الطلب',
                      danger: true,
                    );
                    if (!okGo || !context.mounted) return;
                    final rr = await context
                        .read<AppState>()
                        .cancelAgentRequest('${r['id']}');
                    if (!context.mounted) return;
                    toast(context, rr.message, error: !rr.ok);
                    if (rr.ok) onChanged();
                  },
                  style: TextButton.styleFrom(
                    foregroundColor: A2Z.destructiveOf(context),
                  ),
                  icon: const Icon(Icons.close_rounded, size: 15),
                  label: const Text(
                    'إلغاء الطلب',
                    style: TextStyle(
                      fontFamily: 'A2Z',
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                    ),
                  ),
                ),
              const Spacer(),
              TextButton.icon(
                onPressed: onChat,
                style: TextButton.styleFrom(
                  foregroundColor: A2Z.primaryOf(context),
                ),
                icon: const Icon(Icons.forum_outlined, size: 15),
                label: const Text(
                  'سجل الدردشة',
                  style: TextStyle(
                    fontFamily: 'A2Z',
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static (String, Color) _statusOf(
    BuildContext context,
    String status, {
    required String entry,
    required String agentNote,
  }) => switch (status) {
    'PENDING' => ('بانتظار موافقة الوكيل', A2Z.warnOf(context)),
    'APPROVED' => (
      entry.isNotEmpty ? 'نُفذ — قيد $entry' : 'نُفذ',
      A2Z.okOf(context),
    ),
    'REJECTED' => (
      agentNote.isNotEmpty ? 'مرفوض: $agentNote' : 'مرفوض',
      A2Z.destructiveOf(context),
    ),
    'CANCELLED' => ('ألغيته', A2Z.ink3Of(context)),
    _ => (status, A2Z.inkSoftOf(context)),
  };
}

// ============================================================
// ورقة: سجل الدردشة المحفوظ مع الوكيل لطلب محدد
// ============================================================
class _RequestChatSheet extends StatefulWidget {
  final Map<String, dynamic> request;
  final VoidCallback onSent;
  const _RequestChatSheet({required this.request, required this.onSent});

  @override
  State<_RequestChatSheet> createState() => _RequestChatSheetState();
}

class _RequestChatSheetState extends State<_RequestChatSheet> {
  late List<Map<String, dynamic>> _messages;
  late String _myId;
  final _inputCtrl = TextEditingController();
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _myId = (widget.request['customerUserId'] ?? '').toString();
    _messages = ((widget.request['messages'] as List?) ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  @override
  void dispose() {
    _inputCtrl.dispose();
    super.dispose();
  }

  bool _isMine(Map<String, dynamic> m) =>
      _myId.isNotEmpty && '${m['senderUserId'] ?? ''}' == _myId;

  Future<void> _send() async {
    final text = _inputCtrl.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    final r = await context.read<AppState>().sendAgentRequestMessage(
      '${widget.request['id']}',
      text,
    );
    if (!mounted) return;
    if (!r.ok) {
      setState(() => _sending = false);
      toast(context, r.message, error: true);
      return;
    }
    setState(() {
      _messages = [
        ..._messages,
        {
          'id': 'local-${DateTime.now().millisecondsSinceEpoch}',
          'senderUserId': _myId,
          'body': text,
          'createdAt': DateTime.now().toIso8601String(),
        },
      ];
      _sending = false;
    });
    _inputCtrl.clear();
    widget.onSent();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final agentName = '${widget.request['agentName'] ?? 'الوكيل'}';
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 300,
          decoration: BoxDecoration(
            color: A2Z.softBgOf(context),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: A2Z.lineOf(context)),
          ),
          child: _messages.isEmpty
              ? Center(
                  child: Text(
                    'لا رسائل بعد — اكتب أول رسالة للوكيل (تُحفظ في سجل الطلب)',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: 'A2Z',
                      fontSize: 11.5,
                      color: A2Z.ink3Of(context),
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(10),
                  itemCount: _messages.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 6),
                  itemBuilder: (ctx, i) {
                    final m = _messages[i];
                    final mine = _isMine(m);
                    return _Bubble(
                      m: m,
                      mine: mine,
                      neutral: _myId.isEmpty,
                      agentName: agentName,
                    );
                  },
                ),
        ),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: TextField(
                controller: _inputCtrl,
                minLines: 1,
                maxLines: 3,
                textInputAction: TextInputAction.newline,
                decoration: InputDecoration(
                  hintText: 'اكتب رسالة للوكيل…',
                  filled: true,
                  fillColor: A2Z.softBgOf(context),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              height: 46,
              width: 46,
              child: IconButton.filled(
                onPressed: _sending ? null : _send,
                style: IconButton.styleFrom(
                  backgroundColor: cs.primary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: _sending
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Theme.of(context).colorScheme.onPrimary,
                        ),
                      )
                    : Icon(
                        Icons.send_rounded,
                        size: 20,
                        color: Theme.of(context).colorScheme.onPrimary,
                      ),
                tooltip: 'إرسال',
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _Bubble extends StatelessWidget {
  final Map<String, dynamic> m;
  final bool mine;
  final bool neutral; // لا معرّف للعميل في الطلب → عرض محايد
  final String agentName;
  const _Bubble({
    required this.m,
    required this.mine,
    required this.neutral,
    required this.agentName,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isMine = mine && !neutral;
    final bg = isMine ? cs.primary : cs.surface;
    final fg = isMine ? cs.onPrimary : cs.onSurface;
    final sub = isMine
        ? cs.onPrimary.withValues(alpha: 0.78)
        : A2Z.ink3Of(context);
    final radius = BorderRadiusDirectional.only(
      topStart: const Radius.circular(14),
      topEnd: const Radius.circular(14),
      bottomStart: isMine
          ? const Radius.circular(14)
          : const Radius.circular(4),
      bottomEnd: isMine ? const Radius.circular(4) : const Radius.circular(14),
    ).resolve(Directionality.of(context));
    final who = isMine ? 'أنت' : (neutral ? '' : agentName);
    final time = Dates.fmtTime('${m['createdAt'] ?? ''}');
    return Align(
      alignment: neutral
          ? Alignment.center
          : (isMine
                ? AlignmentDirectional.centerEnd
                : AlignmentDirectional.centerStart),
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.78,
        ),
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: radius,
          border: isMine ? null : Border.all(color: A2Z.lineOf(context)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${m['body'] ?? ''}',
              style: TextStyle(
                fontFamily: 'A2Z',
                fontSize: 12.5,
                color: fg,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              [who, time].where((e) => e.isNotEmpty).join(' • '),
              style: TextStyle(fontFamily: 'A2Z', fontSize: 9.5, color: sub),
            ),
          ],
        ),
      ),
    );
  }
}
