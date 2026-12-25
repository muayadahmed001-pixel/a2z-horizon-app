// ============================================================
// A2Z HORIZON — تغذية الحساب عبر بنك / محفظة إلكترونية (REQ العميل 30/11)
// حسابات المنصة (من الخادم) → اختر العملة → الحساب المحوَّل إليه →
// المبلغ + رقم العملية/السند + اسم المُحوِّل (مطابقة حية بالاسم المسجل) + ملاحظة
// → مطالبة إيداع: مطابقة لحظية في السيرفر (الاسم الرباعي + الهاتف + رقم العملية)
// ثم تحقق بشري قبل إصدار الرصيد.
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../state/app_state.dart';
import '../common/fee_summary.dart';
import '../common/picker_sheet.dart';
import '../common/sheets.dart';
import '../common/widgets.dart';
import 'funding_hub.dart';
import 'agent_request_sheets.dart';
import 'redeem_requests_page.dart';

// ============================================================
// الورقة: تغذية عبر بنك (kind = 'BANK') أو محفظة إلكترونية (kind = 'EWALLET')
// ============================================================
void showBankDepositSheet(BuildContext context, {required String kind}) {
  final k = kind.toUpperCase();
  final future = context.read<AppState>().fetchPlatformAccounts();
  A2ZBottomSheet.show(
    context: context,
    title: k == 'BANK'
        ? 'تغذية الحساب عبر بنك'
        : 'تغذية الحساب عبر محفظة إلكترونية',
    subtitle: k == 'BANK'
        ? 'تظهر لك حسابات المنصة داخل البنوك — حوّل من حسابك باسمك ثم أدخل رقم العملية'
        : 'تظهر لك محافظ المنصة — حوّل من محفظتك باسمك ثم أدخل رقم العملية',
    titleIcon: k == 'BANK'
        ? Icons.account_balance_rounded
        : Icons.smartphone_rounded,
    builder: (ctx) => _BankDepositSheet(kind: k, future: future, host: context),
  );
}

class _BankDepositSheet extends StatefulWidget {
  final String kind; // 'BANK' | 'EWALLET'
  final Future<List<Map<String, dynamic>>> future;

  /// سياق الصفحة الأصلية — يُستخدم لحوار النتيجة والانتقال لصفحة المطالبات بعد إغلاق الورقة
  final BuildContext host;
  const _BankDepositSheet({
    required this.kind,
    required this.future,
    required this.host,
  });

  @override
  State<_BankDepositSheet> createState() => _BankDepositSheetState();
}

class _BankDepositSheetState extends State<_BankDepositSheet> {
  late Future<List<Map<String, dynamic>>> _future;
  String? _currency;
  String? _accountId;
  late String _registeredName;
  final _amountCtrl = TextEditingController();
  final _refCtrl = TextEditingController();
  final _senderCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  bool _busy = false;
  String? _error;

  /// مرساة «المبلغ» — بعد اختيار الحساب يُمرَّر تلقائياً إليها (تقنية 1-2-3)
  final GlobalKey _amountKey = GlobalKey();

  bool get _isBank => widget.kind == 'BANK';

  @override
  void initState() {
    super.initState();
    _future = widget.future;
    _registeredName = (context.read<AppState>().me?.name ?? '').trim();
    _senderCtrl.text = _registeredName;
    _senderCtrl.addListener(_refresh);
  }

  void _refresh() => setState(() {});

  @override
  void dispose() {
    _senderCtrl.removeListener(_refresh);
    _amountCtrl.dispose();
    _refCtrl.dispose();
    _senderCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  void _retry() => setState(
    () => _future = context.read<AppState>().fetchPlatformAccounts(),
  );

  bool get _senderMatches =>
      _registeredName.isNotEmpty && _senderCtrl.text.trim() == _registeredName;

  /// ينزل تلقائياً إلى حقل المبلغ بعد اختيار الحساب — العميل يكمل العملية فوراً
  void _ensureAmountVisible() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = _amountKey.currentContext;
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

  /// المنتقي البحثي لحسابات المنصة: كل البنوك/المحافظ مع مربع بحث
  /// (الاختيار يعيّن العملة والحساب معاً ثم ينزل للمبلغ تلقائياً)
  Future<void> _openAccountPicker(List<Map<String, dynamic>> all) async {
    final tint = _isBank
        ? A2Z.infoOf(context)
        : A2Z.warnOf(context);
    final picked = await A2ZSearchPickerSheet.show<String>(
      context: context,
      title: _isBank
          ? 'اختر حساب المنصة البنكي'
          : 'اختر محفظة المنصة',
      subtitle:
          'ابحث باسم البنك أو المحفظة أو رقم الحساب — بعد الاختيار تظهر لك بيانات التحويل كاملة',
      searchHint: 'اسم البنك/المحفظة أو رقم الحساب…',
      emptyText: 'لا يوجد حساب بهذا البحث',
      selected: _accountId == null
          ? null
          : A2ZPickerItem<String>(
              value: _accountId!, title: _accountId!, icon: _isBank ? Icons.account_balance_rounded : Icons.wallet_rounded),
      items: [
        for (final a in all)
          A2ZPickerItem<String>(
            value: '${a['id']}',
            title: '${a['providerName'] ?? ''}',
            subtitle: _isBank
                ? 'حساب بنكي • ${a['accountNumber'] ?? ''}'
                : 'محفظة إلكترونية • ${a['walletNumber'] ?? a['accountNumber'] ?? ''}',
            icon: _isBank
                ? Icons.account_balance_rounded
                : Icons.wallet_rounded,
            tint: tint,
            badge: '${a['currency'] ?? ''}',
          ),
      ],
    );
    if (picked == null || !mounted) return;
    setState(() {
      _accountId = picked.value;
      // العملة تتبع الحساب المختار — خطوة أقل في الطريق
      final match = all.firstWhere(
        (e) => '${e['id']}' == picked.value,
        orElse: () => const <String, dynamic>{},
      );
      final c = (match['currency'] ?? '').toString();
      if (c.isNotEmpty) _currency = c;
    });
    _ensureAmountVisible();
  }

  Future<void> _submit() async {
    final cur = _currency ?? '';
    final minor = Money.parseCur(_amountCtrl.text, cur: cur);
    String? err;
    if (_accountId == null) {
      err = 'اختر حساب المنصة الذي حوّلت إليه';
    } else if (minor <= 0) {
      err = 'أدخل مبلغاً صحيحاً أكبر من صفر';
    } else if (_refCtrl.text.trim().isEmpty) {
      err = 'أدخل رقم العملية / السند كما يظهر في إيصال التحويل';
    } else if (_senderCtrl.text.trim().isEmpty) {
      err = 'أدخل اسم المُحوِّل كما في السند';
    }
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    final app = context.read<AppState>();
    setState(() {
      _busy = true;
      _error = null;
    });
    final r = await app.submitDepositClaim(
      platformAccountId: _accountId!,
      currency: cur,
      amount: amountToSendText(minor, cur),
      operationRef: _refCtrl.text.trim(),
      senderName: _senderCtrl.text.trim(),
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
    setState(() => _busy = false);
    // دفاعية: الرد دائماً خريطة (OpResult.data) — المطالبة قد تكون مفقودة في
    // أي شكل غير متوقع من الخادم، فتُعامل كخريطة فارغة بدل استثناء يعلّق الورقة
    final claim = r.data['claim'];
    final host = widget.host;
    Navigator.pop(context); // إغلاق الورقة
    if (!host.mounted) return;
    await _showResultDialog(
      host,
      claim is Map ? Map<String, dynamic>.from(claim) : const <String, dynamic>{},
      r.message,
    );
  }

  Future<void> _showResultDialog(
    BuildContext host,
    Map<String, dynamic> claim,
    String message,
  ) async {
    final cs = Theme.of(host).colorScheme;
    final status = (claim['status'] ?? 'PENDING').toString();
    final number = (claim['claimNumber'] ?? '').toString();
    final nameOk = claim['nameMatchOk'];
    final goTrack = await showDialog<bool>(
      context: host,
      barrierDismissible: false,
      builder: (dctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        contentPadding: const EdgeInsets.fromLTRB(22, 20, 22, 8),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: A2Z.okSoftOf(host),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.mark_email_read_rounded,
                  color: A2Z.okOf(host),
                  size: 28,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'استُلمت مطالبة التغذية',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'A2Z',
                fontWeight: FontWeight.w900,
                fontSize: 16.5,
                color: A2Z.inkOf(host),
              ),
            ),
            const SizedBox(height: 10),
            if (number.isNotEmpty) ...[
              Text(
                'رقم المطالبة',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'A2Z',
                  fontSize: 11,
                  color: A2Z.ink3Of(host),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                number,
                textAlign: TextAlign.center,
                textDirection: TextDirection.ltr,
                style: TextStyle(
                  fontFamily: 'A2Z',
                  fontWeight: FontWeight.w900,
                  fontSize: 20,
                  color: A2Z.inkOf(host),
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(height: 8),
            ],
            Center(child: StatusPill(status)),
            const SizedBox(height: 10),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'A2Z',
                fontSize: 12.5,
                color: cs.onSurfaceVariant,
                height: 1.55,
              ),
            ),
            if (nameOk == false) ...[
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.warning_amber_rounded,
                    size: 15,
                    color: A2Z.warnOf(host),
                  ),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      'اسم المُحوِّل لا يطابق اسمك المسجل — قد تُرفض المطالبة',
                      style: TextStyle(
                        fontFamily: 'A2Z',
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: A2Z.warnOf(host),
                      ),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 6),
            Text(
              'الرصيد يُقيد بعد مطابقة التحويل والتحقق البشري — تابع الحالة من مطالباتك',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'A2Z',
                fontSize: 10.5,
                color: A2Z.ink3Of(host),
                height: 1.4,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dctx, false),
            child: const Text('لاحقاً'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(dctx, true),
            icon: const Icon(Icons.receipt_long_rounded, size: 17),
            label: const Text(
              'متابعة مطالباتي',
              style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900),
            ),
          ),
        ],
      ),
    );
    if (goTrack == true && host.mounted) {
      Navigator.push(
        host,
        MaterialPageRoute(builder: (_) => const RedeemAndDepositsPage()),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _future,
      builder: (ctx, snap) {
        if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 36),
            child: LoadingView(label: 'جارٍ جلب حسابات المنصة…'),
          );
        }
        if (snap.hasError) {
          return SizedBox(
            height: 300,
            child: ErrorRetryCard(
              label: 'تعذر جلب حسابات المنصة — تحقق من الاتصال',
              error: snap.error,
              onRetry: _retry,
            ),
          );
        }

        // حسابات المنصة لهذه القناة فقط + العملات المتميزة منها
        final all = (snap.data ?? [])
            .where(
              (a) =>
                  (a['kind'] ?? 'BANK').toString().toUpperCase() == widget.kind,
            )
            .toList();
        final currencies = <String>[];
        for (final a in all) {
          final c = (a['currency'] ?? '').toString();
          if (c.isNotEmpty && !currencies.contains(c)) currencies.add(c);
        }
        if (_currency == null || !currencies.contains(_currency)) {
          _currency = currencies.isNotEmpty ? currencies.first : null;
        }
        final accounts = all
            .where((a) => (a['currency'] ?? '').toString() == _currency)
            .toList();
        if (_accountId == null ||
            !accounts.any((a) => '${a['id']}' == _accountId)) {
          _accountId = accounts.isNotEmpty ? '${accounts.first['id']}' : null;
        }
        final cur = _currency ?? '';
        final channelName = _isBank ? 'بنكية' : 'إلكترونية';

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _DepositStepper(),
            const SizedBox(height: 16),
            if (all.isEmpty)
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
                      _isBank
                          ? Icons.account_balance_outlined
                          : Icons.wallet_outlined,
                      size: 36,
                      color: A2Z.ink3Of(context),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _isBank
                          ? 'لا توجد حسابات منصة بنكية مفعّلة حالياً — تواصل مع الإدارة أو جرّب قناة الوكيل'
                          : 'لا توجد محافظ منصة مفعّلة حالياً — تواصل مع الإدارة أو جرّب قناة الوكيل',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'A2Z',
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: A2Z.ink3Of(context),
                        height: 1.5,
                      ),
                    ),
                    // v16.52 (طلب العميل): الحالة الفارغة لم تعد طريقاً مسدوداً —
                    // زر التغذية عبر الوكيل (القناة البديلة) + إعادة المحاولة
                    const SizedBox(height: 14),
                    FilledButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        showAgentFundRequestSheet(widget.host);
                      },
                      icon: const Icon(Icons.support_agent_rounded, size: 18),
                      label: const Text(
                        'التغذية عبر وكيل بدلاً من ذلك',
                        style: TextStyle(fontWeight: FontWeight.w900),
                      ),
                      style: FilledButton.styleFrom(
                        backgroundColor: Theme.of(context).colorScheme.primary,
                        foregroundColor: Colors.white,
                        minimumSize: const Size.fromHeight(44),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextButton.icon(
                      onPressed: _retry,
                      icon: const Icon(Icons.refresh_rounded, size: 16),
                      label: const Text('إعادة المحاولة'),
                    ),
                  ],
                ),
              )
            else ...[
              // v16.4x: اختيار العملة في قائمة منسدلة بدل شرائح
              DropdownButtonFormField<String>(
                key: ValueKey('deposit-currency-$_currency'),
                initialValue: _currency,
                isExpanded: true,
                borderRadius: BorderRadius.circular(14),
                decoration: InputDecoration(
                  labelText: 'العملة',
                  prefixIcon: const Icon(Icons.monetization_on_outlined, size: 18),
                  filled: true,
                  fillColor: A2Z.softBgOf(context),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                ),
                items: [
                  for (final c in currencies)
                    DropdownMenuItem(
                      value: c,
                      child: Row(children: [
                        Icon(Icons.monetization_on_rounded, size: 17),
                        const SizedBox(width: 8),
                        Expanded(child: Text('${Currencies.nameOf(c)} ($c)')),
                      ]),
                    ),
                ],
                onChanged: (v) {
                  if (v == null) return;
                  setState(() => _currency = v);
                },
              ),
              const SizedBox(height: 14),
              _FieldLabel(
                'حساب التحويل $channelName — ابحث واختر الذي حوّلت إليه',
                icon: _isBank
                    ? Icons.account_balance_rounded
                    : Icons.wallet_rounded,
              ),
              const SizedBox(height: 6),
              // بطاقة الحساب المختار فقط (بيانات التحويل الكاملة مع النسخ)
              // + زر بحث في كل الحسابات بدل قائمة مفتوحة تشغل الشاشة
              PlatformAccountCard(
                a: accounts.firstWhere(
                  (e) => '${e['id']}' == _accountId,
                  orElse: () => accounts.first,
                ),
                selected: true,
                currency: cur,
              ),
              OutlinedButton.icon(
                onPressed: () => _openAccountPicker(all),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 42),
                  side: BorderSide(color: A2Z.lineOf(context)),
                ),
                icon: const Icon(Icons.travel_explore_rounded, size: 17),
                label: Text(
                  all.length > 1
                      ? 'تغيير الحساب — بحث في ${all.length} حسابات المنصة'
                      : 'عرض الحسابات',
                  style: const TextStyle(
                    fontFamily: 'A2Z',
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Container(
                key: _amountKey,
                child: HubAmountField(
                  controller: _amountCtrl,
                  currency: cur,
                  label: 'المبلغ المحوَّل ($cur)',
                  hint: Money.inputDecimals(cur) == 0 ? 'أرقام صحيحة فقط' : null,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _refCtrl,
                textDirection: TextDirection.ltr,
                style: const TextStyle(
                  fontFamily: 'A2Z',
                  fontWeight: FontWeight.w800,
                ),
                decoration: InputDecoration(
                  labelText: 'رقم العملية / السند *',
                  helperText: 'من إيصال التحويل أو رسالة البنك/المحفظة',
                  helperMaxLines: 2,
                  prefixIcon: const Icon(Icons.receipt_long_rounded),
                  filled: true,
                  fillColor: A2Z.softBgOf(context),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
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
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              _senderIndicator(),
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
              const NameMatchNotice(),
              if (_error != null) ...[
                const SizedBox(height: 10),
                _InlineError(_error!),
              ],
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: _busy ? null : _submit,
                style: FilledButton.styleFrom(
                  backgroundColor: A2Z.okOf(context),
                  foregroundColor: Theme.of(context).brightness == Brightness.dark ? Colors.black : Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: _busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.send_rounded, size: 18),
                label: Text(
                  _busy ? 'جارٍ الإرسال…' : 'إرسال مطالبة التغذية',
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
                  : 'لا يطابق الاسم المسجل — قد تُرفض المطالبة، استخدم حساباً باسمك',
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
}

// ============================================================
// عنوان حقل صغير داخل الورقة
// ============================================================
class _FieldLabel extends StatelessWidget {
  final String text;
  final IconData? icon;
  const _FieldLabel(this.text, {this.icon});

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
              fontWeight: FontWeight.w800,
              color: A2Z.ink3Of(context),
            ),
          ),
        ),
      ],
    );
  }
}

// ============================================================
// صندوق خطأ داخلي (تحقق الحقول / رسالة الخادم)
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
// سلالم الخطوات الأربع المصغّرة: تحويل باسمك → رقم العملية → مطابقة لحظية → تحقق بشري
// ============================================================
class _DepositStepper extends StatelessWidget {
  const _DepositStepper();

  static const _steps = [
    'حوّل من حسابك باسمك',
    'أدخل رقم العملية',
    'مطابقة لحظية في السيرفر',
    'تحقق بشري ثم يُقيد الرصيد',
  ];

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    Widget line() => Expanded(
      child: Container(height: 2, color: cs.outline.withValues(alpha: 0.6)),
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 12, 10, 12),
      decoration: BoxDecoration(
        color: cs.primary.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: cs.primary.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < _steps.length; i++)
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      if (i > 0) line() else const SizedBox(width: 14),
                      Container(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                          color: cs.primary,
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          '${i + 1}',
                          textDirection: TextDirection.ltr,
                          style: const TextStyle(
                            fontFamily: 'A2Z',
                            fontWeight: FontWeight.w900,
                            fontSize: 12,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      if (i < _steps.length - 1)
                        line()
                      else
                        const SizedBox(width: 14),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _steps[i],
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: 'A2Z',
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      color: cs.onSurfaceVariant,
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
