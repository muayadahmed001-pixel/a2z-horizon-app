// ============================================================
// A2Z HORIZON — نوايا الإيداع (العميل — مسارات tx الخادمية)
// بدء نية إيداع مزود تجريبي، تأكيدها بويبهوك موقّع، سجل النوايا،
// وحالة تقرير مطالبة إيداع سابقة (wallet/deposit-claim-status).
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../data/api/customer_fin_api.dart';
import '../../state/app_state.dart';
import '../common/server_ui_kit.dart';

String _intentStatusAr(String s) => {
      'PENDING': 'بانتظار تأكيد المزود',
      'PROCESSING': 'قيد المعالجة',
      'CONFIRMED': 'مؤكدة',
      'FAILED': 'فاشلة',
      'CANCELLED': 'ملغاة',
      'EXPIRED': 'منتهية',
    }[s] ??
    s;

class DepositIntentsView extends StatefulWidget {
  const DepositIntentsView({super.key});

  @override
  State<DepositIntentsView> createState() => _DepositIntentsViewState();
}

class _DepositIntentsViewState extends State<DepositIntentsView> {
  bool loading = true, busy = false;
  String? error;

  List<Map<String, dynamic>> intents = [], myPockets = [];
  final amountCtrl = TextEditingController();

  // نية قيد التأكيد
  Map<String, dynamic>? pendingIntent;
  String? pendingToken;

  // حقل مفتاح تقرير مطالبة إيداع
  final claimKeyCtrl = TextEditingController();
  Map<String, dynamic>? claimStatus;
  String? claimError;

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
    amountCtrl.dispose();
    claimKeyCtrl.dispose();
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
        final res = await CustomerFinApi.depositIntents();
        final wp = await CustomerFinApi.walletPockets();
        if (!mounted) return;
        final wallet = wp['wallet'] is Map ? Map<String, dynamic>.from(wp['wallet']) : null;
        setState(() {
          intents = serverRows(res['intents']);
          myPockets = serverRows(wallet?['pockets']);
          loading = false;
        });
      });

  Future<void> initiate(String pocketId) => run(() async {
        if (amountCtrl.text.trim().isEmpty) throw 'أدخل المبلغ';
        final res = await CustomerFinApi.depositInitiate(
            pocketId: pocketId, amount: amountCtrl.text.trim());
        if (!mounted) return;
        final intent = res['intent'] is Map ? Map<String, dynamic>.from(res['intent']) : null;
        setState(() {
          pendingIntent = intent;
          pendingToken = res['confirmToken']?.toString();
        });
        await load();
      });

  Future<void> confirmPending() => run(() async {
        if (pendingIntent == null || pendingToken == null) throw 'لا توجد نية بانتظار التأكيد';
        await CustomerFinApi.depositConfirm(
          providerRef: serverText(pendingIntent!, 'providerRef'),
          confirmToken: pendingToken!,
        );
        if (!mounted) return;
        setState(() {
          pendingIntent = null;
          pendingToken = null;
        });
        await load();
      });

  Future<void> fetchClaim() async {
    setState(() {
      claimError = null;
      claimStatus = null;
    });
    try {
      final key = claimKeyCtrl.text.trim();
      if (key.isEmpty) throw 'أدخل مفتاح تقرير المطالبة';
      final res = await CustomerFinApi.depositClaimStatus(key);
      if (!mounted) return;
      setState(() => claimStatus = res);
    } catch (e) {
      if (mounted) setState(() => claimError = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    if (!app.hasServerSession) {
      return ServerPage(
        title: 'نوايا الإيداع',
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: const [
            ServerNotice(
                message: 'نوايا الإيداع تعمل بجلسة خادم متصلة — سجّل الدخول بحسابك ثم افتحها من جديد.',
                error: false),
            ServerEmpty(title: 'لا توجد جلسة خادم نشطة', icon: Icons.cloud_off_outlined),
          ],
        ),
      );
    }
    return ServerPage(
      title: 'نوايا الإيداع',
      body: RefreshIndicator(
        onRefresh: load,
        child: loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const ServerNotice(
                      message: 'مسار الإيداع هذا مزود تجريبي (sandbox) — التأكيد يحاكي ويبهوك المزود الموقّع قبل أي قيد.',
                      error: false),
                  const ServerSectionHeader(
                      title: 'بدء نية إيداع',
                      icon: Icons.savings_outlined,
                      subtitle: 'اختر جيباً نقدياً وأدخل المبلغ ثم أكّد النية برمز المزود'),
                  const SizedBox(height: 12),
                  if (error != null) ServerNotice(message: error!),
                  _InitiatePanel(
                    myPockets: myPockets,
                    amountCtrl: amountCtrl,
                    busy: busy,
                    onInitiate: initiate,
                  ),
                  if (pendingIntent != null) ...[
                    const SizedBox(height: 8),
                    ServerCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ServerInfoRow(label: 'مرجع المزود', value: serverText(pendingIntent!, 'providerRef')),
                          ServerInfoRow(
                              label: 'المبلغ',
                              value: '${serverMoney(pendingIntent!['amount'])} ${serverText(pendingIntent!, 'currency')}'),
                          ServerInfoRow(label: 'الحالة', value: _intentStatusAr(serverText(pendingIntent!, 'status'))),
                          const SizedBox(height: 8),
                          ServerPrimaryButton(
                            label: 'تأكيد إيداع المزود (ويبهوك موقّع)',
                            icon: Icons.verified_outlined,
                            onPressed: busy ? null : confirmPending,
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  const ServerSectionHeader(
                      title: 'سجل النوايا (آخر 20)',
                      icon: Icons.receipt_long_outlined,
                      subtitle: 'حالة كل نية إيداع لدى المزود التجريبي'),
                  const SizedBox(height: 8),
                  if (intents.isEmpty && !loading)
                    const ServerEmpty(title: 'لا توجد نوايا إيداع', icon: Icons.receipt_long_outlined),
                  for (final i in intents)
                    ServerCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text('${serverMoney(i['amount'])} ${serverText(i, 'currency')}',
                                    style: TextStyle(
                                        fontFamily: 'A2Z',
                                        fontWeight: FontWeight.w900,
                                        fontSize: 13.5,
                                        color: A2Z.inkOf(context))),
                              ),
                              Text(_intentStatusAr(serverText(i, 'status')),
                                  style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w800,
                                      color: serverText(i, 'status') == 'CONFIRMED'
                                          ? A2Z.okOf(context)
                                          : A2Z.ink3Of(context))),
                            ],
                          ),
                          ServerInfoRow(label: 'مرجع المزود', value: serverText(i, 'providerRef'), icon: Icons.tag_outlined),
                          ServerInfoRow(label: 'التاريخ', value: serverDate(serverText(i, 'createdAt')), icon: Icons.schedule_outlined),
                        ],
                      ),
                    ),
                  const SizedBox(height: 12),
                  const ServerSectionHeader(
                      title: 'حالة تقرير مطالبة إيداع',
                      icon: Icons.search_outlined,
                      subtitle: 'أدخل مفتاح تقرير المطالبة لعرض حالته الحقيقية — التقرير فقط دون إيداع جديد'),
                  const SizedBox(height: 8),
                  ServerCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: claimKeyCtrl,
                                decoration: InputDecoration(
                                  labelText: 'مفتاح التقرير',
                                  prefixIcon: const Icon(Icons.vpn_key_outlined),
                                  filled: true,
                                  fillColor: A2Z.softBgOf(context),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            IconButton.filled(
                              tooltip: 'فحص الحالة',
                              onPressed: fetchClaim,
                              icon: const Icon(Icons.search_rounded),
                            ),
                          ],
                        ),
                        if (claimError != null) ...[
                          const SizedBox(height: 8),
                          ServerNotice(message: claimError!),
                        ],
                        if (claimStatus != null) ...[
                          const SizedBox(height: 8),
                          Builder(builder: (context) {
                            final claim = claimStatus!['claim'];
                            if (claim is! Map) {
                              return const ServerNotice(message: 'لا يوجد تفاصيل مطالبة في هذا التقرير.', error: false);
                            }
                            final c = Map<String, dynamic>.from(claim);
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                ServerInfoRow(label: 'رقم المطالبة', value: serverText(c, 'claimNumber')),
                                ServerInfoRow(
                                    label: 'الحالة', value: serverText(c, 'status'), valueColor: A2Z.primaryOf(context)),
                                ServerInfoRow(
                                    label: 'الحالة الحالية', value: serverText(c, 'currentStatus')),
                                ServerInfoRow(
                                    label: 'المبلغ', value: '${serverMoney(c['amount'])} ${serverText(c, 'currency')}'),
                                ServerInfoRow(label: 'المزود', value: serverText(c, 'providerName')),
                                ServerInfoRow(label: 'المطابقة الاسمية', value: c['nameMatchOk'] == true ? 'مطابقة' : 'غير مؤكدة'),
                                ServerInfoRow(
                                    label: 'يحتاج تسوية', value: c['needsReconciliation'] == true ? 'نعم' : 'لا'),
                              ],
                            );
                          }),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                ],
              ),
      ),
    );
  }
}

/// لوحة بدء نية الإيداع — اختيار الجيب والمبلغ.
class _InitiatePanel extends StatefulWidget {
  const _InitiatePanel({
    required this.myPockets,
    required this.amountCtrl,
    required this.busy,
    required this.onInitiate,
  });

  final List<Map<String, dynamic>> myPockets;
  final TextEditingController amountCtrl;
  final bool busy;
  final Future<void> Function(String pocketId) onInitiate;

  @override
  State<_InitiatePanel> createState() => _InitiatePanelState();
}

class _InitiatePanelState extends State<_InitiatePanel> {
  String? pocketSel;

  @override
  Widget build(BuildContext context) {
    if (widget.myPockets.isEmpty) {
      return const ServerEmpty(title: 'لا توجد جيوب شخصية متاحة', icon: Icons.account_balance_wallet_outlined);
    }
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
                    child: Text('الجيب · ${serverText(p, 'currency')} · ${serverMoney(p['cashBalance'])}',
                        overflow: TextOverflow.ellipsis)),
            ],
            decoration: InputDecoration(
              labelText: 'جيب الإيداع',
              prefixIcon: const Icon(Icons.account_balance_wallet_outlined),
              filled: true,
              fillColor: A2Z.softBgOf(context),
            ),
            onChanged: (v) => setState(() => pocketSel = v),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: widget.amountCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'المبلغ',
              prefixIcon: const Icon(Icons.attach_money_outlined),
              filled: true,
              fillColor: A2Z.softBgOf(context),
            ),
          ),
          const SizedBox(height: 12),
          ServerPrimaryButton(
            label: 'بدء نية الإيداع',
            icon: Icons.savings_outlined,
            onPressed: widget.busy || pocketSel == null ? null : () => widget.onInitiate(pocketSel!),
          ),
        ],
      ),
    );
  }
}
