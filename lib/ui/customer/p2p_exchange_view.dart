// ============================================================
// A2Z HORIZON — التحويل الشخصي p2p + عرض الصرف (tx الخادمية)
// تحويل/إهداء داخلي بنفس العملة والبلد بمعاينة موقعة قصيرة العمر
// (p2p-review → p2p-transfer-v1 بنفس مفتاحها)، وعرض صرف معلوماتي
// (exchange-quote) — التنفيذ متوقف تشغيلياً حتى عقد تنفيذ موثق.
// ============================================================
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../data/api/customer_fin_api.dart';
import '../../state/app_state.dart';
import '../common/server_ui_kit.dart';

class P2pExchangeView extends StatefulWidget {
  const P2pExchangeView({super.key});

  @override
  State<P2pExchangeView> createState() => _P2pExchangeViewState();
}

class _P2pExchangeViewState extends State<P2pExchangeView> {
  bool loading = true, busy = false;
  String? error;

  List<Map<String, dynamic>> myPockets = [];

  // مراقبة نتيجة عملية غير مؤكدة + مفتاح يدوي
  Timer? _watchTimer;
  String? _watchKey;
  Map<String, dynamic>? _watchStatus;
  final statusKeyCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && context.read<AppState>().hasServerSession) load();
      if (mounted && !context.read<AppState>().hasServerSession) setState(() => loading = false);
    });
  }

  @override
  void dispose() {
    _watchTimer?.cancel();
    statusKeyCtrl.dispose();
    super.dispose();
  }

  Future<void> run(Future<void> Function() body) async {
    if (busy || !mounted) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await body();
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> load() => run(() async {
        final wp = await CustomerFinApi.walletPockets();
        if (!mounted) return;
        final wallet = wp['wallet'] is Map ? Map<String, dynamic>.from(wp['wallet']) : null;
        setState(() {
          myPockets = serverRows(wallet?['pockets']);
          loading = false;
        });
      });

  void _watchOp(String key) {
    setState(() {
      _watchKey = key;
      _watchStatus = null;
    });
    _watchTimer?.cancel();
    _watchTimer = Timer.periodic(const Duration(seconds: 5), (_) => _pollWatch());
    _pollWatch();
  }

  Future<void> _pollWatch() async {
    if (_watchKey == null || _watchKey!.isEmpty || !mounted) return;
    try {
      final st = await CustomerFinApi.p2pOperationStatus(_watchKey!);
      if (!mounted) return;
      setState(() => _watchStatus = st);
      if (st['found'] == true) _watchTimer?.cancel();
    } catch (_) {}
  }

  Future<void> checkManualStatus() async {
    final key = statusKeyCtrl.text.trim();
    if (key.isEmpty) {
      setState(() => error = 'أدخل مفتاح العملية');
      return;
    }
    try {
      final st = await CustomerFinApi.p2pOperationStatus(key);
      if (!mounted) return;
      setState(() {
        _watchKey = key;
        _watchStatus = st;
      });
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    if (!app.hasServerSession) {
      return ServerPage(
        title: 'تحويل وعرض الصرف',
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: const [
            ServerNotice(
                message: 'التحويل الشخصي يعمل بجلسة خادم متصلة — سجّل الدخول بحسابك ثم افتحها من جديد.',
                error: false),
            ServerEmpty(title: 'لا توجد جلسة خادم نشطة', icon: Icons.cloud_off_outlined),
          ],
        ),
      );
    }
    return DefaultTabController(
      length: 2,
      child: ServerPage(
        title: 'تحويل وعرض الصرف',
        body: Column(
          children: [
            const TabBar(
              tabs: [
                Tab(icon: Icon(Icons.swap_horiz_rounded), text: 'تحويل شخصي'),
                Tab(icon: Icon(Icons.currency_exchange_outlined), text: 'عرض الصرف'),
              ],
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: load,
                child: loading
                    ? const Center(child: CircularProgressIndicator())
                    : TabBarView(children: [_p2pTab(context), _exchangeTab(context)]),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _p2pTab(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const ServerSectionHeader(
            title: 'تحويل شخصي داخلي',
            icon: Icons.swap_horiz_rounded,
            subtitle: 'بنفس البلد والعملة — بلا رسوم — معاينة موقعة ثم تنفيذ فوري'),
        const SizedBox(height: 12),
        if (error != null) ServerNotice(message: error!),
        if (myPockets.isEmpty && !loading)
          const ServerEmpty(title: 'لا توجد جيوب شخصية متاحة', icon: Icons.account_balance_wallet_outlined),
        if (myPockets.isNotEmpty)
          _P2pPanel(
            myPockets: myPockets,
            onDone: (key) => _watchOp(key),
          ),
        if (_watchKey != null) _opBanner(context),
        const SizedBox(height: 12),
        const ServerSectionHeader(
            title: 'التحقق من نتيجة تحويل',
            icon: Icons.receipt_long_outlined,
            subtitle: 'أدخل مفتاح عملية لعرض إيصالها التاريخي الموثق'),
        const SizedBox(height: 8),
        ServerCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: statusKeyCtrl,
                      decoration: InputDecoration(
                        labelText: 'مفتاح العملية',
                        prefixIcon: const Icon(Icons.vpn_key_outlined),
                        filled: true,
                        fillColor: A2Z.softBgOf(context),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    tooltip: 'فحص الإيصال',
                    onPressed: checkManualStatus,
                    icon: const Icon(Icons.search_rounded),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _exchangeTab(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const ServerNotice(
            message: 'عرض الصرف معلوماتي فقط — لا تنفيذ مالي حتى عقد تنفيذ موثق مرتبط بالجيبين والمبلغ.',
            error: false),
        const ServerSectionHeader(
            title: 'عرض صرف بين جيبيك',
            icon: Icons.currency_exchange_outlined,
            subtitle: 'اختر جيبين بعملتين مختلفتين (لا يشمل اليمني أو جيب المدخرات/المكافآت)'),
        const SizedBox(height: 12),
        if (error != null) ServerNotice(message: error!),
        if (myPockets.isEmpty && !loading)
          const ServerEmpty(title: 'لا توجد جيوب شخصية متاحة', icon: Icons.account_balance_wallet_outlined),
        if (myPockets.isNotEmpty)
          _ExchangePanel(myPockets: myPockets),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _opBanner(BuildContext context) {
    final st = _watchStatus;
    final found = st?['found'] == true;
    return ServerCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.monitor_heart_outlined, size: 18, color: A2Z.primaryOf(context)),
              const SizedBox(width: 8),
              Expanded(
                child: Text('مراقبة نتيجة العملية',
                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.inkOf(context))),
              ),
              IconButton(tooltip: 'تحديث', onPressed: _pollWatch, icon: const Icon(Icons.refresh_rounded)),
              IconButton(
                tooltip: 'إخفاء',
                onPressed: () {
                  _watchTimer?.cancel();
                  setState(() => _watchKey = null);
                },
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          ServerInfoRow(label: 'مفتاح العملية', value: _watchKey ?? '—', icon: Icons.vpn_key_outlined),
          ServerInfoRow(
              label: 'الحالة',
              value: found ? 'وُجد الإيصال التاريخي' : 'قيد التحقق التلقائي…',
              valueColor: found ? A2Z.okOf(context) : A2Z.warnOf(context)),
          if (found) ...[
            Builder(builder: (context) {
              final receipt = st!['receipt'];
              if (receipt is! Map) return const SizedBox.shrink();
              final r = Map<String, dynamic>.from(receipt);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ServerInfoRow(label: 'رقم القيد', value: serverText(r, 'entryNumber'), valueColor: A2Z.okOf(context)),
                  ServerInfoRow(
                      label: 'المبلغ', value: '${serverMoney(r['amount'])} ${serverText(r, 'currency')}'),
                  ServerInfoRow(label: 'المستلم', value: serverText(r, 'receiverName')),
                  ServerInfoRow(label: 'نوع العملية', value: serverText(r, 'kind')),
                ],
              );
            }),
          ],
        ],
      ),
    );
  }
}

/// لوحة التحويل الشخصي: بحث المستلم ثم معاينة موقعة ثم تنفيذ.
class _P2pPanel extends StatefulWidget {
  const _P2pPanel({required this.myPockets, required this.onDone});

  final List<Map<String, dynamic>> myPockets;
  final void Function(String key) onDone;

  @override
  State<_P2pPanel> createState() => _P2pPanelState();
}

class _P2pPanelState extends State<_P2pPanel> {
  final phoneCtrl = TextEditingController();
  final amountCtrl = TextEditingController();
  final noteCtrl = TextEditingController();

  String? fromPocketSel, toPocketSel;
  String kind = 'TRANSFER';
  Map<String, dynamic>? payee;
  List<Map<String, dynamic>> payeePockets = [];
  Map<String, dynamic>? review;
  String? flowError;
  bool busyFlag = false;

  String get _currency => fromPocketSel == null
      ? ''
      : serverText(widget.myPockets.firstWhere((p) => serverText(p, 'id') == fromPocketSel!), 'currency');

  @override
  void dispose() {
    phoneCtrl.dispose();
    amountCtrl.dispose();
    noteCtrl.dispose();
    super.dispose();
  }

  Future<void> lookupPayee() async {
    setState(() => flowError = null);
    try {
      if (phoneCtrl.text.trim().isEmpty) throw 'أدخل رقم هاتف المستلم';
      final res = await CustomerFinApi.authLookup(phoneCtrl.text.trim());
      final wallet = res['wallet'] is Map ? Map<String, dynamic>.from(res['wallet']) : null;
      if (!mounted) return;
      setState(() {
        payee = res['user'] is Map ? Map<String, dynamic>.from(res['user']) : null;
        payeePockets = serverRows(wallet?['pockets']);
        toPocketSel = null;
        review = null;
      });
    } catch (e) {
      if (mounted) setState(() => flowError = e.toString());
    }
  }

  Future<void> doReview() async {
    setState(() {
      flowError = null;
      busyFlag = true;
    });
    try {
      if (fromPocketSel == null || toPocketSel == null) throw 'اختر جيبك وجيب المستلم';
      if (amountCtrl.text.trim().isEmpty) throw 'أدخل المبلغ';
      final r = await CustomerFinApi.p2pReview(
        fromPocketId: fromPocketSel!,
        toPocketId: toPocketSel!,
        recipientPhone: phoneCtrl.text.trim(),
        kind: kind,
        currency: _currency,
        amount: amountCtrl.text.trim(),
        note: noteCtrl.text.trim().isEmpty ? null : noteCtrl.text.trim(),
      );
      if (!mounted) return;
      setState(() => review = r);
    } catch (e) {
      if (mounted) setState(() => flowError = e.toString());
    } finally {
      if (mounted) setState(() => busyFlag = false);
    }
  }

  Future<void> doTransfer() async {
    setState(() {
      flowError = null;
      busyFlag = true;
    });
    try {
      final key = serverText(review!, 'idempotencyKey');
      await CustomerFinApi.p2pTransfer(
        fromPocketId: fromPocketSel!,
        toPocketId: toPocketSel!,
        recipientPhone: phoneCtrl.text.trim(),
        kind: kind,
        currency: _currency,
        amount: amountCtrl.text.trim(),
        expectedReceiverUserId: serverText(review!, 'receiverUserId'),
        expectedCountryCode: serverText(review!, 'countryCode'),
        reviewToken: serverText(review!, 'reviewToken'),
        note: noteCtrl.text.trim().isEmpty ? null : noteCtrl.text.trim(),
        idempotencyKey: key,
      );
      if (!mounted) return;
      widget.onDone(key);
      setState(() => review = null);
    } catch (e) {
      if (mounted) setState(() => flowError = e.toString());
    } finally {
      if (mounted) setState(() => busyFlag = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final toChoices = {
      for (final p in payeePockets.where((p) => serverText(p, 'currency') == _currency))
        serverText(p, 'id'): 'جيب المستلم · ${serverText(p, 'pocketNumber')} · ${serverText(p, 'currency')}',
    };
    return ServerCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DropdownButtonFormField<String>(
            initialValue: fromPocketSel,
            items: [
              for (final p in widget.myPockets.where((p) => serverText(p, 'currency').isNotEmpty))
                DropdownMenuItem(
                    value: serverText(p, 'id'),
                    child: Text('جيبي · ${serverText(p, 'currency')} · ${serverMoney(p['cashBalance'])}',
                        overflow: TextOverflow.ellipsis)),
            ],
            decoration: InputDecoration(
              labelText: 'جيبك المصدر',
              prefixIcon: const Icon(Icons.account_balance_wallet_outlined),
              filled: true,
              fillColor: A2Z.softBgOf(context),
            ),
            onChanged: (v) => setState(() {
              fromPocketSel = v;
              review = null;
            }),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: InputDecoration(
                    labelText: 'هاتف المستلم',
                    prefixIcon: const Icon(Icons.phone_outlined),
                    filled: true,
                    fillColor: A2Z.softBgOf(context),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                tooltip: 'بحث عن المستلم',
                onPressed: busyFlag ? null : lookupPayee,
                icon: const Icon(Icons.person_search_rounded),
              ),
            ],
          ),
          if (payee != null) ...[
            const SizedBox(height: 6),
            ServerInfoRow(label: 'اسم المستلم', value: serverText(payee!, 'fullName'), icon: Icons.person_outline),
            ServerInfoRow(label: 'الدولة', value: serverText(payee!, 'countryCode'), icon: Icons.public_outlined),
          ],
          if (payeePockets.isNotEmpty) ...[
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: toChoices.containsKey(toPocketSel) ? toPocketSel : null,
              items: [
                for (final e in toChoices.entries)
                  DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis)),
              ],
              decoration: InputDecoration(
                labelText: 'جيب استلام المستلم ($_currency)',
                prefixIcon: const Icon(Icons.south_west_outlined),
                filled: true,
                fillColor: A2Z.softBgOf(context),
              ),
              onChanged: (v) => setState(() {
                toPocketSel = v;
                review = null;
              }),
            ),
          ],
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            initialValue: kind,
            items: const [
              DropdownMenuItem(value: 'TRANSFER', child: Text('تحويل')),
              DropdownMenuItem(value: 'GIFT', child: Text('إهداء')),
            ],
            decoration: InputDecoration(
              labelText: 'نوع العملية',
              prefixIcon: const Icon(Icons.card_giftcard_outlined),
              filled: true,
              fillColor: A2Z.softBgOf(context),
            ),
            onChanged: (v) => setState(() {
              kind = v ?? 'TRANSFER';
              review = null;
            }),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: amountCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'المبلغ ($_currency)',
              prefixIcon: const Icon(Icons.attach_money_outlined),
              filled: true,
              fillColor: A2Z.softBgOf(context),
            ),
            onChanged: (v) => setState(() => review = null),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: noteCtrl,
            decoration: InputDecoration(
              labelText: 'ملاحظة (اختياري، حتى 120 حرفاً)',
              prefixIcon: const Icon(Icons.notes_outlined),
              filled: true,
              fillColor: A2Z.softBgOf(context),
            ),
            onChanged: (v) => setState(() => review = null),
          ),
          const SizedBox(height: 8),
          if (flowError != null) ServerNotice(message: flowError!),
          if (review != null) ...[
            ServerCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ServerInfoRow(
                      label: 'المبلغ', value: '${serverMoney(review!['amount'])} ${serverText(review!, 'currency')}'),
                  ServerInfoRow(label: 'المستلم', value: serverText(review!, 'receiverName')),
                  ServerInfoRow(label: 'الرسوم', value: '${serverMoney(review!['feeAmount'])} ${serverText(review!, 'currency')}'),
                  ServerInfoRow(
                      label: 'الرصيد المتاح في جيبك',
                      value: '${serverMoney(review!['availableFrom'])} ${serverText(review!, 'currency')}'),
                  ServerInfoRow(label: 'تنتهي المعاينة', value: serverDate(serverText(review!, 'expiresAt'))),
                ],
              ),
            ),
            ServerPrimaryButton(
              label: kind == 'GIFT' ? 'تنفيذ الإهداء الآن' : 'تنفيذ التحويل الآن',
              icon: Icons.check_circle_outline,
              onPressed: busyFlag ? null : doTransfer,
            ),
          ] else
            ServerPrimaryButton(
              label: 'معاينة التحويل',
              icon: Icons.fact_check_outlined,
              onPressed: busyFlag ? null : doReview,
            ),
        ],
      ),
    );
  }
}

/// لوحة عرض الصرف المعلوماتي بين جيبين.
class _ExchangePanel extends StatefulWidget {
  const _ExchangePanel({required this.myPockets});

  final List<Map<String, dynamic>> myPockets;

  @override
  State<_ExchangePanel> createState() => _ExchangePanelState();
}

class _ExchangePanelState extends State<_ExchangePanel> {
  final amountCtrl = TextEditingController();
  String? fromPocketSel, toPocketSel;
  Map<String, dynamic>? quote;
  String? flowError;
  bool busyFlag = false;

  @override
  void dispose() {
    amountCtrl.dispose();
    super.dispose();
  }

  Future<void> fetchQuote() async {
    setState(() {
      flowError = null;
      busyFlag = true;
    });
    try {
      if (fromPocketSel == null || toPocketSel == null) throw 'اختر جيبين مختلفي العملة';
      if (fromPocketSel == toPocketSel) throw 'اختر جيبين مختلفين';
      if (amountCtrl.text.trim().isEmpty) throw 'أدخل المبلغ';
      final res = await CustomerFinApi.exchangeQuote(
        fromPocketId: fromPocketSel!,
        toPocketId: toPocketSel!,
        amount: amountCtrl.text.trim(),
      );
      if (!mounted) return;
      setState(() => quote = res['review'] is Map ? Map<String, dynamic>.from(res['review']) : null);
    } catch (e) {
      if (mounted) setState(() => flowError = e.toString());
    } finally {
      if (mounted) setState(() => busyFlag = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cashPockets = widget.myPockets.where((p) => serverText(p, 'currency').isNotEmpty).toList();
    return ServerCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DropdownButtonFormField<String>(
            initialValue: fromPocketSel,
            items: [
              for (final p in cashPockets)
                DropdownMenuItem(
                    value: serverText(p, 'id'),
                    child: Text('من جيب · ${serverText(p, 'currency')} · ${serverMoney(p['cashBalance'])}',
                        overflow: TextOverflow.ellipsis)),
            ],
            decoration: InputDecoration(
              labelText: 'الجيب المصدر',
              prefixIcon: const Icon(Icons.account_balance_wallet_outlined),
              filled: true,
              fillColor: A2Z.softBgOf(context),
            ),
            onChanged: (v) => setState(() {
              fromPocketSel = v;
              quote = null;
            }),
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            initialValue: toPocketSel,
            items: [
              for (final p in cashPockets)
                DropdownMenuItem(
                    value: serverText(p, 'id'),
                    child: Text('إلى جيب · ${serverText(p, 'currency')} · ${serverMoney(p['cashBalance'])}',
                        overflow: TextOverflow.ellipsis)),
            ],
            decoration: InputDecoration(
              labelText: 'الجيب المستهدف',
              prefixIcon: const Icon(Icons.south_west_outlined),
              filled: true,
              fillColor: A2Z.softBgOf(context),
            ),
            onChanged: (v) => setState(() {
              toPocketSel = v;
              quote = null;
            }),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: amountCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'المبلغ المطلوب صرفه',
              prefixIcon: const Icon(Icons.attach_money_outlined),
              filled: true,
              fillColor: A2Z.softBgOf(context),
            ),
            onChanged: (v) => setState(() => quote = null),
          ),
          const SizedBox(height: 8),
          if (flowError != null) ServerNotice(message: flowError!),
          if (quote != null) ...[
            ServerCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ServerInfoRow(label: 'من عملة', value: serverText(quote!, 'fromCurrency')),
                  ServerInfoRow(label: 'إلى عملة', value: serverText(quote!, 'toCurrency')),
                  ServerInfoRow(label: 'المبلغ', value: serverMoney(quote!['amountFrom'])),
                  ServerInfoRow(label: 'الرصيد المتاح', value: serverMoney(quote!['availableFrom'])),
                  ServerInfoRow(label: 'السعر', value: serverMoney(quote!['rate']), valueColor: A2Z.primaryOf(context)),
                  ServerInfoRow(label: 'الإجمالي التقديري', value: serverMoney(quote!['estimatedGrossTo'])),
                  ServerInfoRow(label: 'الرسوم', value: quote!['feeAmount']?.toString() ?? 'غير محددة'),
                  ServerInfoRow(label: 'نطاق السعر', value: serverText(quote!, 'priceScope')),
                  ServerInfoRow(
                      label: 'التنفيذ متاح', value: quote!['executionAvailable'] == true ? 'نعم' : 'لا'),
                  if (serverText(quote!, 'reason').isNotEmpty)
                    ServerInfoRow(label: 'السبب', value: serverText(quote!, 'reason')),
                  ServerInfoRow(label: 'ينتهي العرض', value: serverDate(serverText(quote!, 'expiresAt'))),
                ],
              ),
            ),
          ],
          ServerPrimaryButton(
            label: 'عرض الصرف',
            icon: Icons.currency_exchange_outlined,
            onPressed: busyFlag ? null : fetchQuote,
          ),
        ],
      ),
    );
  }
}
