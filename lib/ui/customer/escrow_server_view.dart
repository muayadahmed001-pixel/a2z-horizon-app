// ============================================================
// A2Z HORIZON — الضمان المالي (العميل — مسارات escrow الخادمية)
// تجهيز ضمان شخصي موثق يحجز الرصيد في جيبك، تحريره للمستلم بموافقة
// المالك، أو إلغاؤه لإعادة الحجز — كل خطوة بمعاينة موقعة قصيرة العمر.
// ============================================================
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme.dart';
import '../../data/api/customer_fin_api.dart';
import '../../state/app_state.dart';
import '../common/server_ui_kit.dart';

String _escrowStatusAr(String s) => {
      'HELD': 'محجوز',
      'RELEASED': 'محرر للمستلم',
      'CANCELLED': 'ملغي',
      'EXPIRED': 'منتهي',
      'EXPIRED_AWAITING_RELEASE': 'منتهٍ بانتظار التحرير',
    }[s] ??
    s;

class EscrowServerView extends StatefulWidget {
  const EscrowServerView({super.key});

  @override
  State<EscrowServerView> createState() => _EscrowServerViewState();
}

class _EscrowServerViewState extends State<EscrowServerView> {
  bool loading = true, busy = false;
  String? error;

  List<Map<String, dynamic>> items = [];
  List<Map<String, dynamic>> myPockets = [];

  // مراقبة نتيجة عملية غير مؤكدة
  Timer? _watchTimer;
  String? _watchKey;
  Map<String, dynamic>? _watchStatus;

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
        final res = await CustomerFinApi.escrowList();
        final wp = await CustomerFinApi.walletPockets();
        if (!mounted) return;
        final wallet = wp['wallet'] is Map ? Map<String, dynamic>.from(wp['wallet']) : null;
        setState(() {
          items = serverRows(res['items']);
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
      final st = await CustomerFinApi.escrowOperationStatus(_watchKey!);
      if (!mounted) return;
      setState(() => _watchStatus = st);
      if (st['found'] == true) _watchTimer?.cancel();
    } catch (_) {}
  }

  Future<void> refreshEscrow(String escrowId) => run(() async {
        final res = await CustomerFinApi.escrowDetail(escrowId);
        final current = res['current'] is Map ? Map<String, dynamic>.from(res['current']) : null;
        if (!mounted || current == null) return;
        setState(() {
          final idx = items.indexWhere((x) => serverText(x, 'id') == escrowId);
          if (idx >= 0) items[idx] = current;
        });
      });

  Future<void> cancelEscrow(Map<String, dynamic> e) => run(() async {
        final key = ApiClient.generateIdempotencyKey();
        try {
          await CustomerFinApi.escrowCancel(serverText(e, 'id'), idempotencyKey: key);
        } on ApiException catch (err) {
          if (err.statusCode == null) _watchOp(key);
          rethrow;
        }
        _watchOp(key);
        await load();
      });

  Future<void> releaseFlow(Map<String, dynamic> e) async {
    Map<String, dynamic>? review;
    String? flowError;
    bool flowBusy = false;
    final res = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (sheet) => StatefulBuilder(
        builder: (sheet, setSheet) => Padding(
          padding: EdgeInsets.only(
            left: 16, right: 16, top: 16,
            bottom: MediaQuery.of(sheet).viewInsets.bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const ServerSectionHeader(
                    title: 'تحرير الضمان للمستلم',
                    icon: Icons.outbound_outlined,
                    subtitle: 'معاينة موقعة ثم تنفيذ بنفس مفتاحها — تحويل داخلي فوري للمستلم'),
                const SizedBox(height: 12),
                if (flowError != null) ServerNotice(message: flowError!),
                if (review == null)
                  ServerPrimaryButton(
                    label: 'معاينة التحرير',
                    icon: Icons.fact_check_outlined,
                    onPressed: flowBusy
                        ? null
                        : () async {
                            setSheet(() {
                              flowBusy = true;
                              flowError = null;
                            });
                            try {
                              final r = await CustomerFinApi.escrowReleaseReview(serverText(e, 'id'));
                              setSheet(() => review = r);
                            } catch (err) {
                              setSheet(() => flowError = err.toString());
                            } finally {
                              setSheet(() => flowBusy = false);
                            }
                          },
                  )
                else ...[
                  ServerCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ServerInfoRow(
                            label: 'مبلغ التحرير',
                            value: '${serverMoney(review!['releaseAmount'])} ${serverText(e, 'currency')}'),
                        ServerInfoRow(label: 'الرسوم', value: '${serverMoney(review!['feeAmount'])} ${serverText(e, 'currency')}'),
                        ServerInfoRow(
                            label: 'تنتهي المعاينة', value: serverDate(serverText(review!, 'expiresAt'))),
                      ],
                    ),
                  ),
                  ServerPrimaryButton(
                    label: 'تنفيذ التحرير الآن',
                    icon: Icons.check_circle_outline,
                    onPressed: flowBusy
                        ? null
                        : () async {
                            setSheet(() {
                              flowBusy = true;
                              flowError = null;
                            });
                            try {
                              final key = serverText(review!, 'idempotencyKey');
                              final done = await CustomerFinApi.escrowRelease(
                                escrowId: serverText(e, 'id'),
                                reviewToken: serverText(review!, 'reviewToken'),
                                idempotencyKey: key,
                              );
                              Navigator.pop(sheet, {'key': key, 'res': done});
                            } catch (err) {
                              setSheet(() => flowError = err.toString());
                            } finally {
                              if (sheet.mounted) setSheet(() => flowBusy = false);
                            }
                          },
                  ),
                ],
                const SizedBox(height: 8),
                TextButton(
                    onPressed: () => Navigator.pop(sheet),
                    child: const Text('إغلاق', style: TextStyle(fontWeight: FontWeight.w800))),
              ],
            ),
          ),
        ),
      ),
    );
    if (res is Map<String, dynamic>) {
      _watchOp(res['key']?.toString() ?? '');
      await load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    if (!app.hasServerSession) {
      return ServerPage(
        title: 'الضمان المالي',
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: const [
            ServerNotice(
                message: 'الضمان المالي يعمل بجلسة خادم متصلة — سجّل الدخول بحسابك ثم افتحها من جديد.',
                error: false),
            ServerEmpty(title: 'لا توجد جلسة خادم نشطة', icon: Icons.cloud_off_outlined),
          ],
        ),
      );
    }
    return DefaultTabController(
      length: 2,
      child: ServerPage(
        title: 'الضمان المالي',
        body: Column(
          children: [
            const TabBar(
              tabs: [
                Tab(icon: Icon(Icons.verified_user_outlined), text: 'ضماناتي'),
                Tab(icon: Icon(Icons.add_circle_outline), text: 'تجهيز ضمان'),
              ],
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: load,
                child: loading
                    ? const Center(child: CircularProgressIndicator())
                    : TabBarView(children: [_listTab(context), _createTab(context)]),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _listTab(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const ServerSectionHeader(
            title: 'ضماناتي',
            icon: Icons.verified_user_outlined,
            subtitle: 'المالك يحجز رصيده لغاية محددة — التحرير أو الإلغاء بيد المالك فقط'),
        const SizedBox(height: 12),
        if (error != null) ServerNotice(message: error!),
        if (_watchKey != null) _opBanner(context),
        if (items.isEmpty && !loading)
          const ServerEmpty(title: 'لا توجد ضمانات', sub: 'جهّز ضماناً من تبويب التجهيز', icon: Icons.verified_user_outlined),
        for (final e in items) _escrowCard(context, e),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _escrowCard(BuildContext context, Map<String, dynamic> e) {
    final status = serverText(e, 'effectiveStatus');
    final isOwner = e['sourcePocketId'] != null;
    return ServerCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(serverText(e, 'title'),
                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: A2Z.inkOf(context))),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: status == 'HELD' ? A2Z.okSoftOf(context) : A2Z.warnSoftOf(context),
                  borderRadius: BorderRadius.circular(A2ZRadius.full),
                ),
                child: Text(_escrowStatusAr(status),
                    style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: A2Z.inkOf(context))),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ServerInfoRow(
              label: 'المبلغ', value: '${serverMoney(e['amount'])} ${serverText(e, 'currency')}', icon: Icons.attach_money_outlined),
          ServerInfoRow(label: 'المستلم', value: serverText(e, 'recipientName'), icon: Icons.person_outline),
          ServerInfoRow(label: 'هاتف المستلم', value: '****${serverText(e, 'recipientPhoneHint')}', icon: Icons.phone_outlined),
          ServerInfoRow(label: 'دوري', value: isOwner ? 'المالك' : 'المستلم', icon: Icons.switch_account_outlined),
          if (isOwner) ServerInfoRow(label: 'جيب المصدر', value: serverText(e, 'sourcePocketId'), icon: Icons.account_balance_wallet_outlined),
          ServerInfoRow(label: 'جيب الاستلام', value: serverText(e, 'destinationPocketId'), icon: Icons.south_west_outlined),
          ServerInfoRow(label: 'المدة', value: '${e['durationDays']} يوماً', icon: Icons.timer_outlined),
          ServerInfoRow(label: 'من', value: serverDate(serverText(e, 'createdAt')), icon: Icons.schedule_outlined),
          ServerInfoRow(label: 'إلى', value: serverDate(serverText(e, 'expiresAt')), icon: Icons.event_outlined),
          if (serverText(e, 'note').isNotEmpty) ServerInfoRow(label: 'ملاحظة', value: serverText(e, 'note'), icon: Icons.notes_outlined),
          if (e['releaseEntryNumber'] != null && serverText(e, 'releaseEntryNumber').isNotEmpty)
            ServerInfoRow(label: 'قيد التحرير', value: serverText(e, 'releaseEntryNumber')),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: busy ? null : () => refreshEscrow(serverText(e, 'id')),
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: const Text('تحديث التفاصيل', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md)),
                ),
              ),
              if (e['ownerCanRequestRelease'] == true)
                OutlinedButton.icon(
                  onPressed: busy ? null : () => releaseFlow(e),
                  icon: const Icon(Icons.outbound_outlined, size: 16),
                  label: const Text('تحرير الضمان للمستلم', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md)),
                  ),
                ),
              if (e['ownerCanCancel'] == true)
                OutlinedButton.icon(
                  onPressed: busy ? null : () => cancelEscrow(e),
                  icon: const Icon(Icons.cancel_outlined, size: 16),
                  label: const Text('إلغاء الضمان', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md)),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _createTab(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const ServerSectionHeader(
            title: 'تجهيز ضمان شخصي',
            icon: Icons.add_circle_outline,
            subtitle: 'جيبان نقديان شخصيان بنفس العملة والبلد — مدة 1-30 يوماً'),
        const SizedBox(height: 12),
        if (myPockets.isEmpty && !loading)
          const ServerEmpty(title: 'لا توجد جيوب شخصية متاحة', icon: Icons.account_balance_wallet_outlined),
        _EscrowPreparePanel(
          myPockets: myPockets,
          onDone: (key) {
            _watchOp(key);
            load();
            DefaultTabController.maybeOf(context)?.animateTo(0);
          },
        ),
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
          if (found) ServerInfoRow(label: 'العملية', value: serverText(st!, 'operation'), icon: Icons.swap_horiz_rounded),
        ],
      ),
    );
  }
}

/// لوحة تجهيز الضمان: معاينة موقعة ثم تنفيذ بنفس مفتاحها.
class _EscrowPreparePanel extends StatefulWidget {
  const _EscrowPreparePanel({required this.myPockets, required this.onDone});

  final List<Map<String, dynamic>> myPockets;
  final void Function(String key) onDone;

  @override
  State<_EscrowPreparePanel> createState() => _EscrowPreparePanelState();
}

class _EscrowPreparePanelState extends State<_EscrowPreparePanel> {
  final titleCtrl = TextEditingController();
  final amountCtrl = TextEditingController();
  final noteCtrl = TextEditingController();
  final phoneCtrl = TextEditingController();

  String? fromPocketSel, toPocketSel;
  int durationDays = 7;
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
    titleCtrl.dispose();
    amountCtrl.dispose();
    noteCtrl.dispose();
    phoneCtrl.dispose();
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
      if (fromPocketSel == null || toPocketSel == null) throw 'اختر جيب المصدر وجيب المستلم';
      if (titleCtrl.text.trim().isEmpty) throw 'أدخل عنوان الضمان';
      if (amountCtrl.text.trim().isEmpty) throw 'أدخل المبلغ';
      final r = await CustomerFinApi.escrowReview(
        fromPocketId: fromPocketSel!,
        toPocketId: toPocketSel!,
        recipientPhone: phoneCtrl.text.trim(),
        currency: _currency,
        amount: amountCtrl.text.trim(),
        title: titleCtrl.text.trim(),
        durationDays: durationDays,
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

  Future<void> doPrepare() async {
    setState(() {
      flowError = null;
      busyFlag = true;
    });
    try {
      final key = serverText(review!, 'idempotencyKey');
      await CustomerFinApi.escrowPrepare(
        fromPocketId: fromPocketSel!,
        toPocketId: toPocketSel!,
        recipientPhone: phoneCtrl.text.trim(),
        currency: _currency,
        amount: amountCtrl.text.trim(),
        title: titleCtrl.text.trim(),
        durationDays: durationDays,
        expectedReceiverUserId: serverText(review!, 'receiverUserId'),
        expectedCountryCode: serverText(review!, 'countryCode'),
        reviewToken: serverText(review!, 'reviewToken'),
        note: noteCtrl.text.trim().isEmpty ? null : noteCtrl.text.trim(),
        idempotencyKey: key,
      );
      if (!mounted) return;
      widget.onDone(key);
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
                    child: Text('جيب مصدري · ${serverText(p, 'currency')} · ${serverMoney(p['cashBalance'])}',
                        overflow: TextOverflow.ellipsis)),
            ],
            decoration: InputDecoration(
              labelText: 'جيب المصدر (لديك)',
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
                labelText: 'جيب استلام المستلم',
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
          TextField(
            controller: titleCtrl,
            decoration: InputDecoration(
              labelText: 'عنوان الضمان',
              prefixIcon: const Icon(Icons.label_outline),
              filled: true,
              fillColor: A2Z.softBgOf(context),
            ),
            onChanged: (v) => setState(() => review = null),
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<int>(
            initialValue: durationDays,
            items: [
              for (final d in [1, 3, 7, 14, 30])
                DropdownMenuItem(value: d, child: Text('$d ${d == 1 ? 'يوم' : 'أيام'}')),
            ],
            decoration: InputDecoration(
              labelText: 'مدة الضمان (1-30 يوماً)',
              prefixIcon: const Icon(Icons.timer_outlined),
              filled: true,
              fillColor: A2Z.softBgOf(context),
            ),
            onChanged: (v) => setState(() {
              durationDays = v ?? 7;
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
              labelText: 'ملاحظة (اختياري)',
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
                      ServerInfoRow(
                          label: 'الرصيد المتاح في جيبك',
                          value: '${serverMoney(review!['availableFrom'])} ${serverText(review!, 'currency')}'),
                  ServerInfoRow(
                      label: 'المكافئ بالدولار (حدود فقط)', value: serverMoney(review!['riskAmountUsd'])),
                  ServerInfoRow(label: 'نمط العملية', value: review!['holdOnly'] == true ? 'حجز فقط دون تحويل' : 'تحويل'),
                  ServerInfoRow(label: 'تنتهي المعاينة', value: serverDate(serverText(review!, 'expiresAt'))),
                ],
              ),
            ),
            ServerPrimaryButton(
              label: 'تأكيد تجهيز الضمان (حجز الرصيد)',
              icon: Icons.lock_outline,
              onPressed: busyFlag ? null : doPrepare,
            ),
          ] else
            ServerPrimaryButton(
              label: 'معاينة تجهيز الضمان',
              icon: Icons.fact_check_outlined,
              onPressed: busyFlag ? null : doReview,
            ),
        ],
      ),
    );
  }
}
