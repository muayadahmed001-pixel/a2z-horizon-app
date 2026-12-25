// ============================================================
// A2Z HORIZON — رمز الاسترداد النقدي + معاينته (مسارات cash-code
// و cash-code-inspection الخادمية) — دوران: المالك والوكيل.
// التحضير يحجز الرصيد فقط (6 ساعات) ولا يوجد صرف نقدي عبر التطبيق.
// تفويض المعاينة ثنائي الإقرار ولا يثبت تسليم نقد ولا يسمح بصرفه.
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

String _holdStatusAr(String s) => {
      'PREPARED': 'حجز نشط',
      'CANCELLED': 'ملغي',
      'EXPIRED': 'منتهي',
      'EXPIRED_AWAITING_RELEASE': 'منتهٍ بانتظار التحرير',
    }[s] ??
    s;

String _inspectionStatusAr(String s) => {
      'PROPOSED': 'مفوَّض للوكيل',
      'AGENT_ACKNOWLEDGED': 'أقرّ الوكيل',
      'BOTH_ACKNOWLEDGED': 'إقرار الطرفين',
      'REVOKED': 'سحبه المالك',
      'DECLINED': 'رفضه الوكيل',
      'EXPIRED': 'منتهي',
      'PREPARATION_CLOSED': 'أُغلق مع الحجز',
      'EXPIRED_AWAITING_CLOSE': 'منتهٍ بانتظار الإغلاق',
      'PREPARATION_CLOSED_NEEDS_RECONCILIATION': 'يحتاج تسوية',
    }[s] ??
    s;

class CashCodeServerView extends StatefulWidget {
  const CashCodeServerView({super.key});

  @override
  State<CashCodeServerView> createState() => _CashCodeServerViewState();
}

class _CashCodeServerViewState extends State<CashCodeServerView> {
  bool loading = true, busy = false;
  String? error;

  List<Map<String, dynamic>> holds = [], inspections = [], myPockets = [];
  String? myServerUserId, myWalletId;
  String? policyMessage;

  // مراقبة نتيجة عملية غير مؤكدة (فصل مساري رمز الاسترداد ومعاينته)
  Timer? _watchTimer;
  String? _watchKey;
  Map<String, dynamic>? _watchStatus;
  bool _watchInspection = false;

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
        final c = await CustomerFinApi.cashCodeList();
        final i = await CustomerFinApi.inspectionList();
        final wp = await CustomerFinApi.walletPockets();
        if (!mounted) return;
        final wallet = wp['wallet'] is Map ? Map<String, dynamic>.from(wp['wallet']) : null;
        setState(() {
          holds = serverRows(c['items']);
          policyMessage = c['message']?.toString();
          inspections = serverRows(i['items']);
          myPockets = serverRows(wallet?['pockets']);
          myServerUserId = wallet == null ? null : serverText(wallet, 'userId');
          myWalletId = wallet == null ? null : serverText(wallet, 'id');
          loading = false;
        });
      });

  void _watchOp(String key, {bool inspection = false}) {
    setState(() {
      _watchKey = key;
      _watchStatus = null;
      _watchInspection = inspection;
    });
    _watchTimer?.cancel();
    _watchTimer = Timer.periodic(const Duration(seconds: 5), (_) => _pollWatch());
    _pollWatch();
  }

  Future<void> _pollWatch() async {
    if (_watchKey == null || _watchKey!.isEmpty || !mounted) return;
    try {
      final st = _watchInspection
          ? await CustomerFinApi.inspectionOperationStatus(_watchKey!)
          : await CustomerFinApi.cashCodeOperationStatus(_watchKey!);
      if (!mounted) return;
      setState(() => _watchStatus = st);
      if (st['found'] == true) _watchTimer?.cancel();
    } catch (_) {}
  }

  Future<void> refreshHold(String holdId) => run(() async {
        final res = await CustomerFinApi.cashCodeDetail(holdId);
        final current = res['current'] is Map ? Map<String, dynamic>.from(res['current']) : null;
        if (!mounted || current == null) return;
        setState(() {
          final idx = holds.indexWhere((x) => serverText(x, 'id') == holdId);
          if (idx >= 0) holds[idx] = current;
        });
      });

  Future<void> refreshInspection(String inspectionId) => run(() async {
        final res = await CustomerFinApi.inspectionDetail(inspectionId);
        final current = res['current'] is Map ? Map<String, dynamic>.from(res['current']) : null;
        if (!mounted || current == null) return;
        setState(() {
          final idx = inspections.indexWhere((x) => serverText(x, 'id') == inspectionId);
          if (idx >= 0) inspections[idx] = current;
        });
      });

  Future<void> reveal(Map<String, dynamic> h) async {
    Map<String, dynamic>? res;
    String? flowError;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          title: const Text('مرجع الحجز الخاص', style: TextStyle(fontWeight: FontWeight.w900)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (flowError != null) ServerNotice(message: flowError!),
              if (res != null) ...[
                SelectableText(serverText(res!, 'preparationReference'),
                    style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 16, color: A2Z.primaryOf(ctx))),
                const SizedBox(height: 8),
                const ServerNotice(
                    message: 'المرجع للاستخدام الشخصي فقط — غير قابل للصرف النقدي عبر التطبيق.',
                    error: false),
              ] else
                const Center(child: CircularProgressIndicator()),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إغلاق')),
            if (res == null)
              FilledButton(
                onPressed: () async {
                  try {
                    final r = await CustomerFinApi.cashCodeReveal(serverText(h, 'id'));
                    setDialog(() => res = r);
                  } catch (e) {
                    setDialog(() => flowError = e.toString());
                  }
                },
                child: const Text('كشف المرجع', style: TextStyle(fontWeight: FontWeight.w900)),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> cancelHold(Map<String, dynamic> h) => run(() async {
        final key = ApiClient.generateIdempotencyKey();
        try {
          await CustomerFinApi.cashCodeCancel(serverText(h, 'id'), idempotencyKey: key);
        } on ApiException catch (e) {
          if (e.statusCode == null) _watchOp(key);
          rethrow;
        }
        _watchOp(key);
        await load();
      });

  Future<void> proposeFlow(String preparationId) async {
    Map<String, dynamic>? agentsLoaded, review;
    String? flowError, agentSel;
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
                    title: 'تفويض وكيل لمعاينة الحجز',
                    icon: Icons.policy_outlined,
                    subtitle: 'معاينة فقط — يمنع تسليم أي نقد أو طلب المرجع الخاص'),
                const SizedBox(height: 12),
                if (flowError != null) ServerNotice(message: flowError!),
                if (agentsLoaded == null)
                  ServerPrimaryButton(
                    label: 'جلب الوكلاء المؤهلين',
                    icon: Icons.groups_2_outlined,
                    onPressed: flowBusy
                        ? null
                        : () async {
                            setSheet(() {
                              flowBusy = true;
                              flowError = null;
                            });
                            try {
                              final a = await CustomerFinApi.inspectionEligibleAgents(preparationId);
                              setSheet(() => agentsLoaded = a);
                            } catch (e) {
                              setSheet(() => flowError = e.toString());
                            } finally {
                              setSheet(() => flowBusy = false);
                            }
                          },
                  )
                else ...[
                  if (serverRows(agentsLoaded!['agents']).isEmpty)
                    const ServerEmpty(title: 'لا يوجد وكلاء مؤهلون حالياً لهذا الحجز', icon: Icons.groups_2_outlined),
                  for (final a in serverRows(agentsLoaded!['agents']))
                    Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: A2Z.softBgOf(sheet),
                        borderRadius: BorderRadius.circular(A2ZRadius.md),
                        border: Border.all(
                            color: agentSel == serverText(a, 'agentUserId')
                                ? A2Z.primaryOf(sheet)
                                : A2Z.lineOf(sheet)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          InkWell(
                            onTap: () => setSheet(() {
                              agentSel = serverText(a, 'agentUserId');
                              review = null;
                            }),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text('${serverText(a, 'agentName')} · ****${serverText(a, 'agentPhoneHint')}',
                                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: A2Z.inkOf(sheet))),
                                ),
                                Icon(
                                  agentSel == serverText(a, 'agentUserId')
                                      ? Icons.check_circle_rounded
                                      : Icons.radio_button_unchecked,
                                  size: 20,
                                  color: agentSel == serverText(a, 'agentUserId')
                                      ? A2Z.primaryOf(sheet)
                                      : A2Z.ink3Of(sheet),
                                ),
                              ],
                            ),
                          ),
                          ServerInfoRow(label: 'الجيب', value: serverText(a, 'agentPocketId'), icon: Icons.account_balance_wallet_outlined),
                        ],
                      ),
                    ),
                  if (agentSel != null && review == null)
                    ServerPrimaryButton(
                      label: 'معاينة التفويض',
                      icon: Icons.fact_check_outlined,
                      onPressed: flowBusy
                          ? null
                          : () async {
                              setSheet(() {
                                flowBusy = true;
                                flowError = null;
                              });
                              try {
                                final agent = serverRows(agentsLoaded!['agents'])
                                    .firstWhere((a) => serverText(a, 'agentUserId') == agentSel);
                                final r = await CustomerFinApi.inspectionOwnerReview(
                                  preparationId: preparationId,
                                  agentWalletId: serverText(agent, 'agentWalletId'),
                                  agentPocketId: serverText(agent, 'agentPocketId'),
                                );
                                setSheet(() => review = r);
                              } catch (e) {
                                setSheet(() => flowError = e.toString());
                              } finally {
                                setSheet(() => flowBusy = false);
                              }
                            },
                    ),
                  if (review != null) ...[
                    ServerCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ServerInfoRow(label: 'المبلغ', value: '${serverMoney(review!['amount'])} ${serverText(review!, 'currency')}'),
                          ServerInfoRow(
                              label: 'رسوم إرشادية (غير ملزمة)', value: serverMoney(review!['indicativeNetAmount'])),
                          ServerInfoRow(
                              label: 'تنتهي المعاينة', value: serverDate(serverText(review!, 'expiresAt'))),
                        ],
                      ),
                    ),
                    ServerPrimaryButton(
                      label: 'تفويض المعاينة الآن',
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
                                final agent = serverRows(agentsLoaded!['agents'])
                                    .firstWhere((a) => serverText(a, 'agentUserId') == agentSel);
                                final done = await CustomerFinApi.inspectionPropose(
                                  preparationId: preparationId,
                                  agentWalletId: serverText(agent, 'agentWalletId'),
                                  agentPocketId: serverText(agent, 'agentPocketId'),
                                  expectedAgentUserId: serverText(agent, 'agentUserId'),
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
                  ],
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
      _watchOp(res['key']?.toString() ?? '', inspection: true);
      await load();
    }
  }

  Future<void> ackFlow(Map<String, dynamic> inspection, {required bool ownerSide}) async {
    final action = ownerSide ? 'owner-ack-review' : 'agent-review';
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
                ServerSectionHeader(
                  title: ownerSide ? 'إقرار المالك للمعاينة' : 'إقرار الوكيل للمعاينة',
                  icon: Icons.how_to_reg_outlined,
                  subtitle: 'الإقرار لا يثبت تسليم نقد ولا يسمح بصرفه — تفويض مراقبة فقط',
                ),
                const SizedBox(height: 12),
                if (flowError != null) ServerNotice(message: flowError!),
                if (review == null)
                  ServerPrimaryButton(
                    label: 'معاينة الإقرار',
                    icon: Icons.fact_check_outlined,
                    onPressed: flowBusy
                        ? null
                        : () async {
                            setSheet(() {
                              flowBusy = true;
                              flowError = null;
                            });
                            try {
                              final r = await CustomerFinApi.inspectionAckReview(
                                  action: action, inspectionId: serverText(inspection, 'id'));
                              setSheet(() => review = r);
                            } catch (e) {
                              setSheet(() => flowError = e.toString());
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
                            label: 'الحالة الحالية', value: _inspectionStatusAr(serverText(inspection, 'status'))),
                        ServerInfoRow(
                            label: 'المبلغ', value: '${serverMoney(inspection['amount'])} ${serverText(inspection, 'currency')}'),
                        ServerInfoRow(
                            label: 'تنتهي المعاينة', value: serverDate(serverText(review!, 'expiresAt'))),
                      ],
                    ),
                  ),
                  ServerPrimaryButton(
                    label: 'تنفيذ الإقرار',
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
                              final done = await CustomerFinApi.inspectionAck(
                                action: ownerSide ? 'owner-ack' : 'agent-ack',
                                inspectionId: serverText(inspection, 'id'),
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
      _watchOp(res['key']?.toString() ?? '', inspection: true);
      await load();
    }
  }

  Future<void> closeInspection(Map<String, dynamic> i, {required bool ownerSide}) => run(() async {
        final key = ApiClient.generateIdempotencyKey();
        try {
          await CustomerFinApi.inspectionClose(
            action: ownerSide ? 'revoke' : 'decline',
            inspectionId: serverText(i, 'id'),
            idempotencyKey: key,
          );
        } on ApiException catch (e) {
          if (e.statusCode == null) _watchOp(key, inspection: true);
          rethrow;
        }
        _watchOp(key, inspection: true);
        await load();
      });

  Future<void> showReadiness(Map<String, dynamic> i) async {
    Map<String, dynamic>? res;
    String? flowError;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          title: const Text('جاهزية تسليم النقد (قراءة فقط)', style: TextStyle(fontWeight: FontWeight.w900)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (flowError != null) ServerNotice(message: flowError!),
                if (res == null)
                  const Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator())
                else ...[
                  Builder(builder: (ctx) {
                    final r = res!;
                    final contract = r['evidenceContract'];
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ServerInfoRow(label: 'حالة الجاهزية', value: serverText(r, 'readinessStatus')),
                        ServerInfoRow(
                            label: 'إقرار الطرفين موثق',
                            value: r['bilateralInspectionAuditVerified'] == true ? 'نعم' : 'لا'),
                        ServerInfoRow(label: 'البصمة', value: serverText(r, 'fingerprint')),
                        if (contract is Map)
                          ServerNotice(message: serverText(Map<String, dynamic>.from(contract), 'message'), error: false),
                      ],
                    );
                  }),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إغلاق')),
            if (res == null)
              FilledButton(
                onPressed: () async {
                  try {
                    final r = await CustomerFinApi.inspectionHandoffReadiness(serverText(i, 'id'));
                    setDialog(() => res = r);
                  } catch (e) {
                    setDialog(() => flowError = e.toString());
                  }
                },
                child: const Text('فحص الجاهزية', style: TextStyle(fontWeight: FontWeight.w900)),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    if (!app.hasServerSession) {
      return ServerPage(
        title: 'رمز الاسترداد النقدي',
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: const [
            ServerNotice(
                message: 'خدمة رمز الاسترداد تعمل بجلسة خادم متصلة — سجّل الدخول بحسابك ثم افتحها من جديد.',
                error: false),
            ServerEmpty(title: 'لا توجد جلسة خادم نشطة', icon: Icons.cloud_off_outlined),
          ],
        ),
      );
    }
    return DefaultTabController(
      length: 2,
      child: ServerPage(
        title: 'رمز الاسترداد النقدي',
        body: Column(
          children: [
            const TabBar(
              tabs: [
                Tab(icon: Icon(Icons.qr_code_outlined), text: 'حجوزاتي'),
                Tab(icon: Icon(Icons.policy_outlined), text: 'تفويض المعاينة'),
              ],
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: load,
                child: loading
                    ? const Center(child: CircularProgressIndicator())
                    : TabBarView(children: [_holdsTab(context), _inspectionTab(context)]),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _holdsTab(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (policyMessage != null)
          ServerNotice(message: policyMessage!, error: false),
        const ServerSectionHeader(
            title: 'تحضير حجز استرداد',
            icon: Icons.qr_code_outlined,
            subtitle: 'يُحجز المبلغ في جيبك 6 ساعات — YER أدنى 20 ومن مضاعفات 5'),
        const SizedBox(height: 12),
        if (error != null) ServerNotice(message: error!),
        if (myPockets.isEmpty && !loading)
          const ServerEmpty(title: 'لا توجد جيوب شخصية متاحة', icon: Icons.account_balance_wallet_outlined),
        if (myPockets.isNotEmpty)
          _CashCodePreparePanel(
            myPockets: myPockets,
            walletId: myWalletId,
            onDone: (key) {
              _watchOp(key);
              load();
            },
          ),
        if (_watchKey != null) _opBanner(context),
        const SizedBox(height: 12),
        const ServerSectionHeader(title: 'حجوزاتي', icon: Icons.lock_clock_outlined, subtitle: 'الحجز يحفظ الرصيد فقط — لا صرف نقدي عبر التطبيق'),
        const SizedBox(height: 8),
        if (holds.isEmpty && !loading) const ServerEmpty(title: 'لا توجد حجوزات', icon: Icons.lock_clock_outlined),
        for (final h in holds) _holdCard(context, h),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _holdCard(BuildContext context, Map<String, dynamic> h) {
    final status = serverText(h, 'effectiveStatus');
    final active = h['holdActive'] == true;
    return ServerCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('${serverMoney(h['amount'])} ${serverText(h, 'currency')}',
                    style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 15, color: A2Z.inkOf(context))),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: active ? A2Z.okSoftOf(context) : A2Z.warnSoftOf(context),
                  borderRadius: BorderRadius.circular(A2ZRadius.full),
                ),
                child: Text(_holdStatusAr(status),
                    style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: A2Z.inkOf(context))),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ServerInfoRow(label: 'المرجع', value: serverText(h, 'id'), icon: Icons.tag_outlined),
          ServerInfoRow(label: 'الجيب', value: serverText(h, 'pocketId'), icon: Icons.account_balance_wallet_outlined),
          ServerInfoRow(label: 'من', value: serverDate(serverText(h, 'createdAt')), icon: Icons.schedule_outlined),
          ServerInfoRow(label: 'إلى', value: serverDate(serverText(h, 'expiresAt')), icon: Icons.event_outlined),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: busy ? null : () => refreshHold(serverText(h, 'id')),
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: const Text('تحديث الحجز', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md)),
                ),
              ),
              if (active)
                OutlinedButton.icon(
                  onPressed: busy ? null : () => reveal(h),
                  icon: const Icon(Icons.visibility_outlined, size: 16),
                  label: const Text('كشف المرجع الخاص', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md)),
                  ),
                ),
              if (active)
                OutlinedButton.icon(
                  onPressed: busy ? null : () => proposeFlow(serverText(h, 'id')),
                  icon: const Icon(Icons.policy_outlined, size: 16),
                  label: const Text('تفويض معاينة وكيل', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md)),
                  ),
                ),
              if (active)
                OutlinedButton.icon(
                  onPressed: busy ? null : () => cancelHold(h),
                  icon: const Icon(Icons.lock_open_outlined, size: 16),
                  label: const Text('تحرير الحجز', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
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

  Widget _inspectionTab(BuildContext context) {
    final me = context.read<AppState>().me;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const ServerNotice(
            message: 'المعاينة لا تسمح بتسليم النقد أو صرفه أو طلب المرجع الخاص — إقرار الطرفين تفويض مراقبة فقط.',
            error: false),
        ServerSectionHeader(
          title: 'معايناتي',
          icon: Icons.policy_outlined,
          subtitle: me?.role == 'AGENT'
              ? 'طلبات المعاينة المفوَّضة إليك كوكيل — أقرِر بها أو ارفضها'
              : 'تفويضات المعاينة التي أنشأتها أو الواردة إليك',
        ),
        const SizedBox(height: 12),
        if (error != null) ServerNotice(message: error!),
        if (_watchKey != null) _opBanner(context),
        if (inspections.isEmpty && !loading)
          const ServerEmpty(title: 'لا توجد معاينات', sub: 'أنشئ تفويضاً من حجز نشط', icon: Icons.policy_outlined),
        for (final i in inspections) _inspectionCard(context, i),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _inspectionCard(BuildContext context, Map<String, dynamic> i) {
    final status = serverText(i, 'effectiveStatus');
    final iAmOwner = myServerUserId != null && serverText(i, 'ownerUserId') == myServerUserId;
    final iAmAgent = myServerUserId != null && serverText(i, 'agentUserId') == myServerUserId;
    final bothAck = serverText(i, 'status') == 'BOTH_ACKNOWLEDGED';
    return ServerCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('${serverText(i, 'amount')} ${serverText(i, 'currency')}',
                    style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 14, color: A2Z.inkOf(context))),
              ),
              Text(_inspectionStatusAr(status),
                  style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: A2Z.ink3Of(context))),
            ],
          ),
          const SizedBox(height: 8),
          ServerInfoRow(label: 'المالك', value: serverText(i, 'ownerName'), icon: Icons.person_outline),
          ServerInfoRow(label: 'الوكيل', value: serverText(i, 'agentName'), icon: Icons.support_agent_outlined),
          ServerInfoRow(label: 'جيب الوكيل', value: serverText(i, 'agentPocketId'), icon: Icons.account_balance_wallet_outlined),
          ServerInfoRow(label: 'دوري', value: iAmOwner ? 'المالك' : (iAmAgent ? 'الوكيل' : '—'), icon: Icons.switch_account_outlined),
          ServerInfoRow(
              label: 'رسوم إرشادية',
              value:
                  'منصة ${serverMoney(i['indicativePlatformFee'])} · وكيل ${serverMoney(i['indicativeAgentFee'])} · صافي ${serverMoney(i['indicativeNetAmount'])}'),
          ServerInfoRow(label: 'من', value: serverDate(serverText(i, 'createdAt')), icon: Icons.schedule_outlined),
          ServerInfoRow(label: 'إلى', value: serverDate(serverText(i, 'expiresAt')), icon: Icons.event_outlined),
          if (serverText(i, 'agentAcknowledgedAt').isNotEmpty)
            ServerInfoRow(label: 'إقرار الوكيل', value: serverDate(serverText(i, 'agentAcknowledgedAt'))),
          if (serverText(i, 'ownerAcknowledgedAt').isNotEmpty)
            ServerInfoRow(label: 'إقرار المالك', value: serverDate(serverText(i, 'ownerAcknowledgedAt'))),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: busy ? null : () => refreshInspection(serverText(i, 'id')),
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: const Text('تحديث المعاينة', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md)),
                ),
              ),
              if (iAmAgent && serverText(i, 'status') == 'PROPOSED')
                OutlinedButton.icon(
                  onPressed: busy ? null : () => ackFlow(i, ownerSide: false),
                  icon: const Icon(Icons.how_to_reg_outlined, size: 16),
                  label: const Text('إقرار الوكيل', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md)),
                  ),
                ),
              if (iAmOwner && serverText(i, 'status') == 'AGENT_ACKNOWLEDGED')
                OutlinedButton.icon(
                  onPressed: busy ? null : () => ackFlow(i, ownerSide: true),
                  icon: const Icon(Icons.how_to_reg_outlined, size: 16),
                  label: const Text('إقرار المالك', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md)),
                  ),
                ),
              if (bothAck)
                OutlinedButton.icon(
                  onPressed: busy ? null : () => showReadiness(i),
                  icon: const Icon(Icons.fact_check_outlined, size: 16),
                  label: const Text('جاهزية التسليم (قراءة)', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md)),
                  ),
                ),
              if (iAmOwner && ['PROPOSED', 'AGENT_ACKNOWLEDGED', 'BOTH_ACKNOWLEDGED'].contains(serverText(i, 'status')))
                OutlinedButton.icon(
                  onPressed: busy ? null : () => closeInspection(i, ownerSide: true),
                  icon: const Icon(Icons.back_hand_outlined, size: 16),
                  label: const Text('سحب التفويض', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md)),
                  ),
                ),
              if (iAmAgent && ['PROPOSED', 'AGENT_ACKNOWLEDGED', 'BOTH_ACKNOWLEDGED'].contains(serverText(i, 'status')))
                OutlinedButton.icon(
                  onPressed: busy ? null : () => closeInspection(i, ownerSide: false),
                  icon: const Icon(Icons.block_outlined, size: 16),
                  label: const Text('رفض المعاينة', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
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

/// لوحة تحضير حجز الاسترداد: معاينة موقعة ثم تنفيذ بنفس مفتاحها.
class _CashCodePreparePanel extends StatefulWidget {
  const _CashCodePreparePanel({required this.myPockets, required this.walletId, required this.onDone});

  final List<Map<String, dynamic>> myPockets;
  final String? walletId;
  final void Function(String key) onDone;

  @override
  State<_CashCodePreparePanel> createState() => _CashCodePreparePanelState();
}

class _CashCodePreparePanelState extends State<_CashCodePreparePanel> {
  final amountCtrl = TextEditingController();
  String? pocketSel;
  Map<String, dynamic>? review;
  String? flowError;
  bool busyFlag = false;

  String get _currency => pocketSel == null
      ? ''
      : serverText(widget.myPockets.firstWhere((p) => serverText(p, 'id') == pocketSel!), 'currency');

  @override
  void dispose() {
    amountCtrl.dispose();
    super.dispose();
  }

  Future<void> doReview() async {
    setState(() {
      flowError = null;
      busyFlag = true;
    });
    try {
      if (widget.walletId == null) throw 'محفظتك الشخصية غير متاحة';
      if (pocketSel == null) throw 'اختر الجيب';
      if (amountCtrl.text.trim().isEmpty) throw 'أدخل المبلغ';
      final r = await CustomerFinApi.cashCodeReview(
        walletId: widget.walletId!,
        pocketId: pocketSel!,
        currency: _currency,
        amount: amountCtrl.text.trim(),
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
      await CustomerFinApi.cashCodePrepare(
        walletId: widget.walletId!,
        pocketId: pocketSel!,
        currency: _currency,
        amount: amountCtrl.text.trim(),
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

  @override
  Widget build(BuildContext context) {
    return ServerCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DropdownButtonFormField<String>(
            initialValue: pocketSel,
            items: [
              for (final p in widget.myPockets.where((p) => serverText(p, 'currency').isNotEmpty))
                DropdownMenuItem(
                    value: serverText(p, 'id'),
                    child: Text('الجيب · ${serverText(p, 'currency')} · متاح ${serverMoney(p['cashBalance'])}',
                        overflow: TextOverflow.ellipsis)),
            ],
            decoration: InputDecoration(
              labelText: 'جيب الحجز',
              prefixIcon: const Icon(Icons.account_balance_wallet_outlined),
              filled: true,
              fillColor: A2Z.softBgOf(context),
            ),
            onChanged: (v) => setState(() {
              pocketSel = v;
              review = null;
            }),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: amountCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'المبلغ ($_currency${_currency == 'YER' ? ' — أدنى 20 ومضاعفات 5' : ''})',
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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ServerInfoRow(
                      label: 'المبلغ', value: '${serverMoney(review!['amount'])} ${serverText(review!, 'currency')}'),
                  ServerInfoRow(label: 'الرصيد المتاح', value: '${serverMoney(review!['available'])} ${serverText(review!, 'currency')}'),
                  ServerInfoRow(label: 'المحجوز حالياً', value: '${serverMoney(review!['reserved'])} ${serverText(review!, 'currency')}'),
                  ServerInfoRow(
                      label: 'صلاحية الحجز',
                      value:
                          '${((review!['holdValiditySeconds'] as num? ?? 0) / 3600).toStringAsFixed(0)} ساعات'),
                  ServerInfoRow(label: 'تنتهي المعاينة', value: serverDate(serverText(review!, 'reviewExpiresAt'))),
                ],
              ),
            ),
            ServerPrimaryButton(
              label: 'تأكيد التحضير (حجز الرصيد)',
              icon: Icons.lock_outline,
              onPressed: busyFlag ? null : doPrepare,
            ),
          ] else
            ServerPrimaryButton(
              label: 'معاينة التحضير',
              icon: Icons.fact_check_outlined,
              onPressed: busyFlag ? null : doReview,
            ),
        ],
      ),
    );
  }
}
