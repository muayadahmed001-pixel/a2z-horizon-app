// ============================================================
// A2Z HORIZON — الدفعات الدورية (العميل — مسارات recurring الخادمية)
// تعليمات يدوية أسبوعية/شهرية: إنشاء بمعاينة موقعة، إدارة الحالة
// (إيقاف/استئناف/إلغاء/تجاوز)، وسداد الدفعة المستحقة بموافقة صريحة.
// لا خصم آلي — كل دفعة تتطلب موافقة المالك الحالية.
// ============================================================
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/network/api_client.dart';
import '../../core/theme.dart';
import '../../data/api/customer_fin_api.dart';
import '../../state/app_state.dart';
import '../common/server_ui_kit.dart';

String _stateAr(String s) => {
      'ACTIVE': 'نشطة',
      'PAUSED': 'موقوفة',
      'CANCELLED': 'ملغاة',
    }[s] ??
    s;

String _occurrenceAr(String s) => {
      'PAID': 'مسددة',
      'SKIPPED': 'متجاوزة',
      'NO_MOVEMENT': 'بلا حركة',
      'POSTED': 'مرحّلة',
      'REVERSED_REVIEW_REQUIRED': 'عكس القيد يحتاج مراجعة',
    }[s] ??
    s;

class RecurringPaymentsView extends StatefulWidget {
  const RecurringPaymentsView({super.key});

  @override
  State<RecurringPaymentsView> createState() => _RecurringPaymentsViewState();
}

class _RecurringPaymentsViewState extends State<RecurringPaymentsView> {
  final api = ApiClient.instance;
  bool loading = true, busy = false;
  String? error;

  List<Map<String, dynamic>> instructions = [];
  String? nextCursor;
  Map<String, List<Map<String, dynamic>>> occurrences = {}; // per instruction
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

  Future<void> load({bool more = false}) => run(() async {
        final res = await CustomerFinApi.recurringList(cursor: more ? nextCursor : null);
        final wp = await CustomerFinApi.walletPockets();
        if (!mounted) return;
        final wallet = wp['wallet'] is Map ? Map<String, dynamic>.from(wp['wallet']) : null;
        setState(() {
          final rows = serverRows(res['instructions']);
          instructions = more ? [...instructions, ...rows] : rows;
          nextCursor = res['nextCursor']?.toString();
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
      final st = await CustomerFinApi.recurringOperationStatus(_watchKey!);
      if (!mounted) return;
      setState(() => _watchStatus = st);
      if (st['found'] == true) _watchTimer?.cancel();
    } catch (_) {}
  }

  Future<void> loadDetail(String id) => run(() async {
        final res = await CustomerFinApi.recurringDetail(id);
        if (!mounted) return;
        setState(() => occurrences[id] = serverRows(res['occurrences']));
      });

  Future<void> lifecycle(String action, Map<String, dynamic> i) => run(() async {
        await CustomerFinApi.recurringLifecycle(
          action: action,
          instructionId: serverText(i, 'id'),
          expectedRevision: (i['revision'] as num?)?.toInt() ?? 0,
          idempotencyKey: ApiClient.generateIdempotencyKey(),
        );
        await load();
      });

  Future<void> skipDue(Map<String, dynamic> i) => run(() async {
        await CustomerFinApi.recurringSkip(
          instructionId: serverText(i, 'id'),
          expectedRevision: (i['revision'] as num?)?.toInt() ?? 0,
          occurrenceIndex: (i['nextIndex'] as num?)?.toInt() ?? 0,
          dueAt: serverText(i, 'nextDueAt'),
          idempotencyKey: ApiClient.generateIdempotencyKey(),
        );
        await load();
      });

  Future<void> payFlow(Map<String, dynamic> i) async {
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
                    title: 'سداد الدفعة المستحقة',
                    icon: Icons.payments_outlined,
                    subtitle: 'موافقة صريحة على هذه الدفعة فقط — لا خصم آلي'),
                const SizedBox(height: 12),
                if (flowError != null) ServerNotice(message: flowError!),
                if (review != null) ...[
                  ServerCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ServerInfoRow(
                            label: 'المبلغ',
                            value: '${serverMoney(review!['amount'])} ${serverText(review!, 'currency')}'),
                        ServerInfoRow(
                            label: 'المستلم', value: serverText(review!, 'receiverName')),
                        ServerInfoRow(
                            label: 'الرصيد المتاح في جيبك',
                            value: '${serverMoney(review!['availableFrom'])} ${serverText(review!, 'currency')}'),
                        ServerInfoRow(
                            label: 'تاريخ الاستحقاق', value: serverDate(serverText(i, 'nextDueAt'))),
                        ServerInfoRow(
                            label: 'تنتهي المعاينة', value: serverDate(serverText(review!, 'expiresAt'))),
                      ],
                    ),
                  ),
                  ServerPrimaryButton(
                    label: 'تنفيذ الدفع الآن',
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
                              final done = await CustomerFinApi.recurringPay(
                                instructionId: serverText(i, 'id'),
                                expectedRevision: (i['revision'] as num?)?.toInt() ?? 0,
                                occurrenceIndex: (i['nextIndex'] as num?)?.toInt() ?? 0,
                                dueAt: serverText(i, 'nextDueAt'),
                                reviewToken: serverText(review!, 'reviewToken'),
                                idempotencyKey: key,
                              );
                              Navigator.pop(sheet, {'key': key, 'res': done});
                            } catch (e) {
                              setSheet(() => flowError = e.toString());
                            } finally {
                              if (sheet.mounted) setSheet(() => flowBusy = false);
                            }
                          },
                  ),
                ] else
                  ServerPrimaryButton(
                    label: 'معاينة الدفع الحالي',
                    icon: Icons.fact_check_outlined,
                    onPressed: flowBusy
                        ? null
                        : () async {
                            setSheet(() {
                              flowBusy = true;
                              flowError = null;
                            });
                            try {
                              final r = await CustomerFinApi.recurringPayReview(
                                instructionId: serverText(i, 'id'),
                                expectedRevision: (i['revision'] as num?)?.toInt() ?? 0,
                                occurrenceIndex: (i['nextIndex'] as num?)?.toInt() ?? 0,
                                dueAt: serverText(i, 'nextDueAt'),
                              );
                              setSheet(() => review = r);
                            } catch (e) {
                              setSheet(() => flowError = e.toString());
                            } finally {
                              setSheet(() => flowBusy = false);
                            }
                          },
                  ),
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
        title: 'الدفعات الدورية',
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: const [
            ServerNotice(
                message: 'الدفعات الدورية تعمل بجلسة خادم متصلة — سجّل الدخول بحسابك ثم افتحها من جديد.',
                error: false),
            ServerEmpty(title: 'لا توجد جلسة خادم نشطة', icon: Icons.cloud_off_outlined),
          ],
        ),
      );
    }
    return DefaultTabController(
      length: 2,
      child: ServerPage(
        title: 'الدفعات الدورية',
        body: Column(
          children: [
            const TabBar(
              tabs: [
                Tab(icon: Icon(Icons.event_repeat_outlined), text: 'تعليماتي'),
                Tab(icon: Icon(Icons.add_circle_outline), text: 'إنشاء تعليمة'),
              ],
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: () => load(),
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
            title: 'تعليمات الدفع الدوري',
            icon: Icons.event_repeat_outlined,
            subtitle: 'كل دفعة مستحقة تحتاج موافقتك الصريحة — لا خصم آلي'),
        const SizedBox(height: 12),
        if (error != null) ServerNotice(message: error!),
        if (_watchKey != null) _opBanner(context),
        if (instructions.isEmpty && !loading)
          const ServerEmpty(title: 'لا توجد تعليمات دورية', sub: 'أنشئ تعليمة من تبويب الإنشاء', icon: Icons.event_repeat_outlined),
        for (final i in instructions) _instructionCard(context, i),
        if (nextCursor != null && nextCursor!.isNotEmpty)
          ServerSecondaryButton(
              label: 'تحميل المزيد', icon: Icons.expand_more_rounded, onPressed: busy ? null : () => load(more: true)),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _instructionCard(BuildContext context, Map<String, dynamic> i) {
    final id = serverText(i, 'id');
    final state = serverText(i, 'state');
    final due = i['due'] == true;
    final occ = occurrences[id];
    return ServerCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(serverText(i, 'title'),
                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: A2Z.inkOf(context))),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: state == 'ACTIVE' ? A2Z.okSoftOf(context) : A2Z.warnSoftOf(context),
                  borderRadius: BorderRadius.circular(A2ZRadius.full),
                ),
                child: Text(_stateAr(state),
                    style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: A2Z.inkOf(context))),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ServerInfoRow(
              label: 'المبلغ', value: '${serverMoney(i['amount'])} ${serverText(i, 'currency')}', icon: Icons.payments_outlined),
          ServerInfoRow(
              label: 'التكرار', value: serverText(i, 'cadence') == 'WEEKLY' ? 'أسبوعي' : 'شهري', icon: Icons.calendar_month_outlined),
          ServerInfoRow(label: 'المستلم', value: serverText(i, 'payeeName'), icon: Icons.person_outline),
          ServerInfoRow(
              label: 'الدفعة القادمة',
              value: '${serverDate(serverText(i, 'nextDueAt'))} · رقم ${(i['nextIndex'] as num? ?? 0).toInt()}',
              valueColor: due ? A2Z.warnOf(context) : null,
              icon: Icons.schedule_outlined),
          ServerInfoRow(label: 'المراجعة', value: serverText(i, 'revision'), icon: Icons.history_outlined),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (due)
                OutlinedButton.icon(
                  onPressed: busy ? null : () => payFlow(i),
                  icon: const Icon(Icons.payments_outlined, size: 16),
                  label: const Text('سداد الدفعة المستحقة', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md)),
                  ),
                ),
              if (due)
                OutlinedButton.icon(
                  onPressed: busy ? null : () => skipDue(i),
                  icon: const Icon(Icons.skip_next_outlined, size: 16),
                  label: const Text('تجاوز الدفعة', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md)),
                  ),
                ),
              if (state == 'ACTIVE')
                OutlinedButton.icon(
                  onPressed: busy ? null : () => lifecycle('pause', i),
                  icon: const Icon(Icons.pause_circle_outline, size: 16),
                  label: const Text('إيقاف مؤقت', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md)),
                  ),
                ),
              if (state == 'PAUSED')
                OutlinedButton.icon(
                  onPressed: busy ? null : () => lifecycle('resume', i),
                  icon: const Icon(Icons.play_circle_outline, size: 16),
                  label: const Text('استئناف', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md)),
                  ),
                ),
              if (state != 'CANCELLED')
                OutlinedButton.icon(
                  onPressed: busy ? null : () => lifecycle('cancel', i),
                  icon: const Icon(Icons.cancel_outlined, size: 16),
                  label: const Text('إلغاء التعليمة', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md)),
                  ),
                ),
              OutlinedButton.icon(
                onPressed: busy ? null : () => occ == null ? loadDetail(id) : setState(() => occurrences.remove(id)),
                icon: Icon(occ == null ? Icons.unfold_more_rounded : Icons.unfold_less_rounded, size: 16),
                label: Text(occ == null ? 'سجل الدفعات' : 'إخفاء السجل', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md)),
                ),
              ),
            ],
          ),
          if (occ != null) ...[
            const SizedBox(height: 8),
            if (occ.isEmpty)
              Text('لا توجد دفعات مسجلة بعد', style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context))),
            for (final o in occ)
              Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: A2Z.softBgOf(context),
                  borderRadius: BorderRadius.circular(A2ZRadius.md),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text('دفعة رقم ${(o['occurrenceIndex'] as num? ?? 0).toInt()}',
                              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 11.5, color: A2Z.inkOf(context))),
                        ),
                        Text(_occurrenceAr(serverText(o, 'state')),
                            style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                color: serverText(o, 'state') == 'PAID' ? A2Z.okOf(context) : A2Z.ink3Of(context))),
                      ],
                    ),
                    ServerInfoRow(label: 'الاستحقاق', value: serverDate(serverText(o, 'dueAt'))),
                    if (serverText(o, 'entryNumber').isNotEmpty)
                      ServerInfoRow(label: 'رقم القيد', value: serverText(o, 'entryNumber')),
                    if (serverText(o, 'riskAmountUsd').isNotEmpty)
                      ServerInfoRow(label: 'المكافئ USD', value: serverMoney(o['riskAmountUsd'])),
                    ServerInfoRow(label: 'حالة القيد', value: serverText(o, 'journalState')),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _createTab(BuildContext context) {
    final create = _RecurringCreatePanel(
      myPockets: myPockets,
      onDone: (key) {
        _watchOp(key);
        load();
        DefaultTabController.maybeOf(context)?.animateTo(0);
      },
    );
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const ServerSectionHeader(
            title: 'إنشاء تعليمة دورية',
            icon: Icons.add_circle_outline,
            subtitle: 'جيبان نقديان شخصيان بنفس البلد والعملة — وموعد أول خلال سنة'),
        const SizedBox(height: 12),
        if (myPockets.isEmpty && !loading)
          const ServerEmpty(title: 'لا توجد جيوب شخصية متاحة', icon: Icons.account_balance_wallet_outlined),
        create,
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

/// لوحة إنشاء التعليمة الدورية (معاينة → تأكيد بنفس مفتاح المعاينة).
class _RecurringCreatePanel extends StatefulWidget {
  const _RecurringCreatePanel({required this.myPockets, required this.onDone});

  final List<Map<String, dynamic>> myPockets;
  final void Function(String key) onDone;

  @override
  State<_RecurringCreatePanel> createState() => _RecurringCreatePanelState();
}

class _RecurringCreatePanelState extends State<_RecurringCreatePanel> {
  final titleCtrl = TextEditingController();
  final phoneCtrl = TextEditingController();
  final amountCtrl = TextEditingController();
  final noteCtrl = TextEditingController();

  String? sourcePocketSel, targetPocketSel;
  String cadence = 'WEEKLY';
  DateTime? anchor;
  Map<String, dynamic>? payee;
  List<Map<String, dynamic>> payeePockets = [];
  Map<String, dynamic>? review;
  String? flowError;
  bool busyFlag = false;

  @override
  void dispose() {
    titleCtrl.dispose();
    phoneCtrl.dispose();
    amountCtrl.dispose();
    noteCtrl.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> get _cashPockets =>
      widget.myPockets.where((p) => serverText(p, 'currency').isNotEmpty).toList();

  String get _currency =>
      sourcePocketSel == null ? '' : (serverText(_cashPockets.firstWhere((p) => serverText(p, 'id') == sourcePocketSel!), 'currency'));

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
        targetPocketSel = null;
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
      if (sourcePocketSel == null || targetPocketSel == null) throw 'اختر جيب المصدر وجيب المستلم';
      if (titleCtrl.text.trim().isEmpty) throw 'أدخل عنوان الدفعة';
      if (amountCtrl.text.trim().isEmpty) throw 'أدخل المبلغ';
      if (anchor == null) throw 'اختر موعد أول دفعة مستقبلياً';
      final r = await CustomerFinApi.recurringCreateReview(
        sourcePocketId: sourcePocketSel!,
        targetPocketId: targetPocketSel!,
        payeePhone: phoneCtrl.text.trim(),
        currency: _currency,
        amount: amountCtrl.text.trim(),
        title: titleCtrl.text.trim(),
        cadence: cadence,
        anchorAt: anchor!.toUtc().toIso8601String(),
      );
      if (!mounted) return;
      setState(() => review = r);
    } catch (e) {
      if (mounted) setState(() => flowError = e.toString());
    } finally {
      if (mounted) setState(() => busyFlag = false);
    }
  }

  Future<void> doCreate() async {
    setState(() {
      flowError = null;
      busyFlag = true;
    });
    try {
      final key = serverText(review!, 'idempotencyKey');
      await CustomerFinApi.recurringCreate(
        sourcePocketId: sourcePocketSel!,
        targetPocketId: targetPocketSel!,
        payeePhone: phoneCtrl.text.trim(),
        currency: _currency,
        amount: amountCtrl.text.trim(),
        title: titleCtrl.text.trim(),
        cadence: cadence,
        anchorAt: anchor!.toUtc().toIso8601String(),
        reviewToken: serverText(review!, 'reviewToken'),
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

  Future<void> pickAnchor() async {
    final d = await showDatePicker(
      context: context,
      initialDate: DateTime.now().add(const Duration(days: 1)),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (d == null) return;
    // موعد الظهر UTC لضمان مستقبلية القيمة بغض النظر عن المنطقة الزمنية.
    final noon = DateTime.utc(d.year, d.month, d.day, 12);
    setState(() {
      anchor = noon;
      review = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final targetChoices = {
      for (final p in payeePockets.where((p) => serverText(p, 'currency') == _currency))
        serverText(p, 'id'): 'جيب المستلم · ${serverText(p, 'pocketNumber')} · ${serverText(p, 'currency')}',
    };
    return ServerCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DropdownButtonFormField<String>(
            initialValue: sourcePocketSel,
            items: [
              for (final p in _cashPockets)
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
              sourcePocketSel = v;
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
              initialValue: targetChoices.containsKey(targetPocketSel) ? targetPocketSel : null,
              items: [
                for (final e in targetChoices.entries)
                  DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis)),
              ],
              decoration: InputDecoration(
                labelText: 'جيب استلام المستلم',
                prefixIcon: const Icon(Icons.south_west_outlined),
                filled: true,
                fillColor: A2Z.softBgOf(context),
              ),
              onChanged: (v) => setState(() {
                targetPocketSel = v;
                review = null;
              }),
            ),
          ],
          const SizedBox(height: 10),
          TextField(
            controller: titleCtrl,
            decoration: InputDecoration(
              labelText: 'عنوان الدفعة (حتى 120 حرفاً)',
              prefixIcon: const Icon(Icons.label_outline),
              filled: true,
              fillColor: A2Z.softBgOf(context),
            ),
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            initialValue: cadence,
            items: const [
              DropdownMenuItem(value: 'WEEKLY', child: Text('أسبوعي')),
              DropdownMenuItem(value: 'MONTHLY', child: Text('شهري')),
            ],
            decoration: InputDecoration(
              labelText: 'التكرار',
              prefixIcon: const Icon(Icons.calendar_month_outlined),
              filled: true,
              fillColor: A2Z.softBgOf(context),
            ),
            onChanged: (v) => setState(() {
              cadence = v ?? 'WEEKLY';
              review = null;
            }),
          ),
          const SizedBox(height: 10),
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: busyFlag ? null : pickAnchor,
            child: InputDecorator(
              decoration: InputDecoration(
                labelText: 'أول موعد استحقاق',
                prefixIcon: const Icon(Icons.event_outlined),
                filled: true,
                fillColor: A2Z.softBgOf(context),
              ),
              child: Text(anchor == null ? 'اختر تاريخاً مستقبلياً' : serverDate(anchor!.toIso8601String())),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: amountCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'المبلغ لكل دفعة ($_currency)',
              prefixIcon: const Icon(Icons.attach_money_outlined),
              filled: true,
              fillColor: A2Z.softBgOf(context),
            ),
            onChanged: (v) => setState(() => review = null),
          ),
          const SizedBox(height: 8),
          if (flowError != null) ServerNotice(message: flowError!),
          if (review != null) ...[
            ServerCard(
              child: Builder(builder: (context) {
                final termsRaw = review!['terms'];
                final terms = termsRaw is Map ? Map<String, dynamic>.from(termsRaw) : null;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (terms != null) ...[
                      ServerInfoRow(label: 'المستلم', value: serverText(terms, 'payeeName')),
                      ServerInfoRow(
                          label: 'المبلغ', value: '${serverMoney(terms['amount'])} ${serverText(terms, 'currency')}'),
                      ServerInfoRow(label: 'أول استحقاق', value: serverDate(serverText(terms, 'anchorAt'))),
                      ServerInfoRow(label: 'الدولة', value: serverText(terms, 'countryCode')),
                    ],
                    ServerInfoRow(label: 'الغرض', value: serverText(review!, 'reviewPurpose')),
                    ServerInfoRow(label: 'تنتهي المعاينة', value: serverDate(serverText(review!, 'expiresAt'))),
                  ],
                );
              }),
            ),
            ServerPrimaryButton(
              label: 'تأكيد إنشاء التعليمة',
              icon: Icons.check_circle_outline,
              onPressed: busyFlag ? null : doCreate,
            ),
          ] else
            ServerPrimaryButton(
              label: 'معاينة إنشاء التعليمة',
              icon: Icons.fact_check_outlined,
              onPressed: busyFlag ? null : doReview,
            ),
        ],
      ),
    );
  }
}
