// ============================================================
// A2Z HORIZON — تقسيم الفواتير (العميل — مسارات split-bill الخادمية)
// إنشاء فاتورة مشتركة أو طلب سداد (فردي/جماعي) بمعاينة موقعة،
// قائمة فواتيري وحصصي، سداد حصتي بمعاينة، الرفض والإلغاء.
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

String _billStatusAr(String s) => {
      'OPEN': 'مفتوحة',
      'SETTLED': 'مسددة كاملة',
      'INCOMPLETE': 'غير مكتملة',
      'CANCELLED': 'ملغاة',
      'EXPIRED': 'منتهية',
      'REVIEW_REQUIRED': 'تحتاج مراجعة محاسبية',
    }[s] ??
    s;

String _shareStatusAr(String s) => {
      'PENDING': 'معلقة',
      'PAID': 'مسددة',
      'DECLINED': 'مرفوضة',
      'CANCELLED': 'ملغاة',
      'EXPIRED': 'منتهية',
    }[s] ??
    s;

class SplitBillServerView extends StatefulWidget {
  const SplitBillServerView({super.key});

  @override
  State<SplitBillServerView> createState() => _SplitBillServerViewState();
}

class _SplitBillServerViewState extends State<SplitBillServerView> {
  bool loading = true, busy = false;
  String? error;

  List<Map<String, dynamic>> owned = [], incoming = [];
  String? ownedCursor, incomingCursor;
  bool creationAvailable = false;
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
        final res = await CustomerFinApi.splitList(
          ownedAfter: more ? ownedCursor : null,
          incomingAfter: more ? incomingCursor : null,
        );
        final wp = await CustomerFinApi.walletPockets();
        if (!mounted) return;
        final wallet = wp['wallet'] is Map ? Map<String, dynamic>.from(wp['wallet']) : null;
        final o = res['owned'] is Map ? Map<String, dynamic>.from(res['owned']) : null;
        final i = res['incoming'] is Map ? Map<String, dynamic>.from(res['incoming']) : null;
        setState(() {
          final ownedRows = serverRows(o?['items']);
          final incomingRows = serverRows(i?['items']);
          owned = more ? [...owned, ...ownedRows] : ownedRows;
          incoming = more ? [...incoming, ...incomingRows] : incomingRows;
          ownedCursor = o?['nextCursor']?.toString();
          incomingCursor = i?['nextCursor']?.toString();
          creationAvailable = res['creationAvailable'] == true;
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
      final st = await CustomerFinApi.splitOperationStatus(_watchKey!);
      if (!mounted) return;
      setState(() => _watchStatus = st);
      if (st['found'] == true) _watchTimer?.cancel();
    } catch (_) {}
  }

  Future<void> refreshBill(String billId) => run(() async {
        final res = await CustomerFinApi.splitDetail(billId);
        final bill = res['bill'] is Map ? Map<String, dynamic>.from(res['bill']) : null;
        if (!mounted || bill == null) return;
        setState(() {
          final oi = owned.indexWhere((x) => serverText(x, 'id') == billId);
          if (oi >= 0) owned[oi] = bill;
          final ii = incoming.indexWhere((x) => serverText(x, 'id') == billId);
          if (ii >= 0) incoming[ii] = bill;
        });
      });

  Future<void> cancelBill(Map<String, dynamic> b) => run(() async {
        final key = ApiClient.generateIdempotencyKey();
        try {
          await CustomerFinApi.splitCancel(serverText(b, 'id'), idempotencyKey: key);
        } on ApiException catch (e) {
          if (e.statusCode == null) _watchOp(key);
          rethrow;
        }
        _watchOp(key);
        await load();
      });

  Future<void> declineShare(Map<String, dynamic> b) => run(() async {
        final shares = serverRows(b['shares']);
        final mine = shares.isEmpty ? b : shares.first;
        final key = ApiClient.generateIdempotencyKey();
        try {
          await CustomerFinApi.splitDecline(
            billId: serverText(b, 'id'),
            shareId: serverText(mine, 'id'),
            idempotencyKey: key,
          );
        } on ApiException catch (e) {
          if (e.statusCode == null) _watchOp(key);
          rethrow;
        }
        _watchOp(key);
        await load();
      });

  Future<void> payShare(Map<String, dynamic> b) async {
    Map<String, dynamic>? review;
    String? flowError;
    bool flowBusy = false;
    String? fromPocketSel;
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
                    title: 'سداد حصتي',
                    icon: Icons.payments_outlined,
                    subtitle: 'موافقة صريحة على حصتك فقط — لا دفع بالنيابة عن أحد'),
                const SizedBox(height: 12),
                if (flowError != null) ServerNotice(message: flowError!),
                if (review == null) ...[
                  DropdownButtonFormField<String>(
                    initialValue: fromPocketSel,
                    items: [
                      for (final p in myPockets.where((p) => serverText(p, 'currency') == serverText(b, 'currency')))
                        DropdownMenuItem(
                            value: serverText(p, 'id'),
                            child: Text('جيبي · ${serverText(p, 'currency')} · ${serverMoney(p['cashBalance'])}',
                                overflow: TextOverflow.ellipsis)),
                    ],
                    decoration: InputDecoration(
                      labelText: 'جيب السداد (${serverText(b, 'currency')})',
                      prefixIcon: const Icon(Icons.account_balance_wallet_outlined),
                      filled: true,
                      fillColor: A2Z.softBgOf(sheet),
                    ),
                    onChanged: (v) => setSheet(() => fromPocketSel = v),
                  ),
                  ServerPrimaryButton(
                    label: 'معاينة السداد',
                    icon: Icons.fact_check_outlined,
                    onPressed: flowBusy
                        ? null
                        : () async {
                            setSheet(() {
                              flowBusy = true;
                              flowError = null;
                            });
                            try {
                              if (fromPocketSel == null) throw 'اختر جيب السداد';
                              final shares = serverRows(b['shares']);
                              final mine = shares.isEmpty ? b : shares.first;
                              final r = await CustomerFinApi.splitPayReview(
                                billId: serverText(b, 'id'),
                                shareId: serverText(mine, 'id'),
                                fromPocketId: fromPocketSel!,
                              );
                              setSheet(() => review = r);
                            } catch (e) {
                              setSheet(() => flowError = e.toString());
                            } finally {
                              setSheet(() => flowBusy = false);
                            }
                          },
                  ),
                ] else ...[
                  ServerCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ServerInfoRow(
                            label: 'الحصة',
                            value: '${serverMoney(review!['amount'])} ${serverText(review!, 'currency')}'),
                        ServerInfoRow(label: 'المستلم (مالك الفاتورة)', value: serverText(review!, 'ownerName')),
                        ServerInfoRow(
                            label: 'الرصيد المتاح في جيبك',
                            value: '${serverMoney(review!['availableFrom'])} ${serverText(review!, 'currency')}'),
                        ServerInfoRow(
                            label: 'تنتهي المعاينة', value: serverDate(serverText(review!, 'expiresAt'))),
                      ],
                    ),
                  ),
                  ServerPrimaryButton(
                    label: 'تنفيذ السداد الآن',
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
                              final shares = serverRows(b['shares']);
                              final mine = shares.isEmpty ? b : shares.first;
                              final done = await CustomerFinApi.splitPay(
                                billId: serverText(b, 'id'),
                                shareId: serverText(mine, 'id'),
                                fromPocketId: serverText(review!, 'sourcePocketId'),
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
      _watchOp(res['key']?.toString() ?? '');
      await load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    if (!app.hasServerSession) {
      return ServerPage(
        title: 'تقسيم الفواتير',
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: const [
            ServerNotice(
                message: 'تقسيم الفواتير يعمل بجلسة خادم متصلة — سجّل الدخول بحسابك ثم افتحها من جديد.',
                error: false),
            ServerEmpty(title: 'لا توجد جلسة خادم نشطة', icon: Icons.cloud_off_outlined),
          ],
        ),
      );
    }
    return DefaultTabController(
      length: 2,
      child: ServerPage(
        title: 'تقسيم الفواتير',
        body: Column(
          children: [
            const TabBar(
              tabs: [
                Tab(icon: Icon(Icons.call_split_outlined), text: 'فواتيري وحصصي'),
                Tab(icon: Icon(Icons.add_circle_outline), text: 'إنشاء'),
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
            title: 'الفواتير التي أنشأتها',
            icon: Icons.call_split_outlined,
            subtitle: 'حصص المشاركين وحالة التحصيل — إلغاء المتبقي بيدك'),
        const SizedBox(height: 12),
        if (error != null) ServerNotice(message: error!),
        if (_watchKey != null) _opBanner(context),
        if (owned.isEmpty && !loading)
          const ServerEmpty(title: 'لم تنشئ فواتير مشتركة بعد', icon: Icons.call_split_outlined),
        for (final b in owned) _billCard(context, b, isOwned: true),
        if (ownedCursor != null && ownedCursor!.isNotEmpty)
          ServerSecondaryButton(
              label: 'المزيد من فواتيري',
              icon: Icons.expand_more_rounded,
              onPressed: busy ? null : () => load(more: true)),
        const SizedBox(height: 12),
        const ServerSectionHeader(
            title: 'الحصص المطلوبة مني',
            icon: Icons.inbox_outlined,
            subtitle: 'سدد حصتك أو ارفضها صراحة قبل انتهاء مدة الفاتورة'),
        const SizedBox(height: 12),
        if (incoming.isEmpty && !loading) const ServerEmpty(title: 'لا توجد حصص مطلوبة منك', icon: Icons.inbox_outlined),
        for (final b in incoming) _billCard(context, b, isOwned: false),
        if (incomingCursor != null && incomingCursor!.isNotEmpty)
          ServerSecondaryButton(
              label: 'المزيد من حصصي',
              icon: Icons.expand_more_rounded,
              onPressed: busy ? null : () => load(more: true)),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _billCard(BuildContext context, Map<String, dynamic> b, {required bool isOwned}) {
    final shares = serverRows(b['shares']);
    return ServerCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(serverText(b, 'title'),
                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: A2Z.inkOf(context))),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: serverText(b, 'effectiveStatus') == 'OPEN' ? A2Z.okSoftOf(context) : A2Z.warnSoftOf(context),
                  borderRadius: BorderRadius.circular(A2ZRadius.full),
                ),
                child: Text(_billStatusAr(serverText(b, 'effectiveStatus')),
                    style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: A2Z.inkOf(context))),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ServerInfoRow(
              label: 'الإجمالي', value: '${serverMoney(b['totalAmount'])} ${serverText(b, 'currency')}', icon: Icons.functions_outlined),
          if (isOwned)
            ServerInfoRow(
                label: 'حصتي (المنشئ)', value: serverMoney(b['creatorShareAmount']), icon: Icons.person_outline),
          ServerInfoRow(label: 'المسدد', value: serverMoney(b['paidAmount']), valueColor: A2Z.okOf(context)),
          ServerInfoRow(label: 'المتبقي غير المحصل', value: serverMoney(b['uncollectedAmount'])),
          ServerInfoRow(
              label: 'الحصص',
              value: '${(b['shareCount'] as num? ?? 0).toInt()} · مسدد ${(b['paidCount'] as num? ?? 0).toInt()} · معلق ${(b['pendingCount'] as num? ?? 0).toInt()} · مرفوض ${(b['declinedCount'] as num? ?? 0).toInt()}',
              icon: Icons.pie_chart_outline),
          ServerInfoRow(label: 'مالك الفاتورة', value: serverText(b, 'ownerName'), icon: Icons.workspace_premium_outlined),
          ServerInfoRow(
              label: 'دوري', value: serverText(b, 'role') == 'OWNER' ? 'منشئ' : 'مشارك', icon: Icons.switch_account_outlined),
          ServerInfoRow(label: 'تنتهي', value: serverDate(serverText(b, 'expiresAt')), icon: Icons.schedule_outlined),
          if (shares.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('الحصص', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12, color: A2Z.inkOf(context))),
            for (final s in shares)
              Container(
                margin: const EdgeInsets.only(top: 6),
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
                          child: Text('${serverText(s, 'payerName')} · ****${serverText(s, 'payerPhoneHint')}',
                              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 11.5, color: A2Z.inkOf(context))),
                        ),
                        Text(_shareStatusAr(serverText(s, 'effectiveStatus')),
                            style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                color: serverText(s, 'effectiveStatus') == 'PAID' ? A2Z.okOf(context) : A2Z.ink3Of(context))),
                      ],
                    ),
                    ServerInfoRow(label: 'قيمة الحصة', value: '${serverMoney(s['amount'])} ${serverText(b, 'currency')}'),
                    if (serverText(s, 'paidEntryNumber').isNotEmpty)
                      ServerInfoRow(label: 'رقم القيد', value: serverText(s, 'paidEntryNumber')),
                  ],
                ),
              ),
          ],
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: busy ? null : () => refreshBill(serverText(b, 'id')),
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: const Text('تحديث الفاتورة', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md)),
                ),
              ),
              if (b['ownerCanCancel'] == true)
                OutlinedButton.icon(
                  onPressed: busy ? null : () => cancelBill(b),
                  icon: const Icon(Icons.cancel_outlined, size: 16),
                  label: const Text('إلغاء المساهمات المتبقية', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md)),
                  ),
                ),
              if (b['participantCanDecline'] == true)
                OutlinedButton.icon(
                  onPressed: busy ? null : () => declineShare(b),
                  icon: const Icon(Icons.block_outlined, size: 16),
                  label: const Text('رفض حصتي', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md)),
                  ),
                ),
              if (b['paymentReviewAvailable'] == true)
                OutlinedButton.icon(
                  onPressed: busy ? null : () => payShare(b),
                  icon: const Icon(Icons.payments_outlined, size: 16),
                  label: const Text('سداد حصتي', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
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
    if (myPockets.isEmpty && !loading) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: const [
          ServerEmpty(title: 'لا توجد جيوب شخصية متاحة', sub: 'تحتاج جيباً نقدياً لاستقبال المساهمات', icon: Icons.account_balance_wallet_outlined),
        ],
      );
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (!creationAvailable)
          const ServerNotice(
              message: 'إنشاء الفواتير غير متاح لهذا الحساب حالياً — راجع حالة توثيق حسابك.'),
        _SplitCreatePanel(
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

/// لوحة الإنشاء: فاتورة مشتركة أو طلب سداد فردي/جماعي.
class _SplitCreatePanel extends StatefulWidget {
  const _SplitCreatePanel({required this.myPockets, required this.onDone});

  final List<Map<String, dynamic>> myPockets;
  final void Function(String key) onDone;

  @override
  State<_SplitCreatePanel> createState() => _SplitCreatePanelState();
}

class _SplitCreatePanelState extends State<_SplitCreatePanel> {
  final titleCtrl = TextEditingController();
  final totalCtrl = TextEditingController();
  final creatorShareCtrl = TextEditingController();
  final amountPerCtrl = TextEditingController();
  final phoneCtrl = TextEditingController();

  bool collection = false;
  String kind = 'GROUP';
  String? pocketSel;
  int durationDays = 7;
  final List<Map<String, TextEditingController>> participantRows = [];
  final List<String> recipients = [];
  Map<String, dynamic>? review;
  String? flowError;
  bool busyFlag = false;

  String get _currency => pocketSel == null
      ? ''
      : serverText(widget.myPockets.firstWhere((p) => serverText(p, 'id') == pocketSel!), 'currency');

  @override
  void dispose() {
    titleCtrl.dispose();
    totalCtrl.dispose();
    creatorShareCtrl.dispose();
    amountPerCtrl.dispose();
    phoneCtrl.dispose();
    for (final r in participantRows) {
      for (final c in r.values) {
        c.dispose();
      }
    }
    super.dispose();
  }

  void _addParticipantRow() {
    setState(() {
      participantRows.add({'phone': TextEditingController(), 'amount': TextEditingController()});
      review = null;
    });
  }

  void _removeParticipantRow(int i) {
    setState(() {
      final row = participantRows.removeAt(i);
      for (final c in row.values) {
        c.dispose();
      }
      review = null;
    });
  }

  void _addRecipient() {
    final p = phoneCtrl.text.trim();
    if (p.isEmpty || recipients.contains(p)) return;
    setState(() {
      recipients.add(p);
      phoneCtrl.clear();
      review = null;
    });
  }

  Future<void> doReview() async {
    setState(() {
      flowError = null;
      busyFlag = true;
    });
    try {
      if (titleCtrl.text.trim().isEmpty) throw 'أدخل عنوان الفاتورة';
      if (pocketSel == null) throw 'اختر جيب استقبال المساهمات';
      if (collection) {
        if (amountPerCtrl.text.trim().isEmpty) throw 'أدخل مبلغ كل مستلم';
        if (recipients.isEmpty) throw 'أضف مستلماً واحداً على الأقل';
        final r = await CustomerFinApi.splitCollectionReview(
          kind: kind,
          destinationPocketId: pocketSel!,
          currency: _currency,
          title: titleCtrl.text.trim(),
          amountPerRecipient: amountPerCtrl.text.trim(),
          durationDays: durationDays,
          recipientPhones: recipients,
        );
        if (!mounted) return;
        setState(() => review = r);
      } else {
        if (totalCtrl.text.trim().isEmpty) throw 'أدخل إجمالي الفاتورة';
        if (participantRows.isEmpty) throw 'أضف مشاركاً واحداً على الأقل';
        final participants = <Map<String, dynamic>>[
          for (final row in participantRows)
            {
              'phone': (row['phone'] as TextEditingController).text.trim(),
              'amount': (row['amount'] as TextEditingController).text.trim(),
            },
        ];
        if (participants.any((p) => p['phone'].toString().isEmpty || p['amount'].toString().isEmpty)) {
          throw 'أكمل أرقام ومبالغ كل المشاركين';
        }
        final r = await CustomerFinApi.splitCreateReview(
          destinationPocketId: pocketSel!,
          currency: _currency,
          title: titleCtrl.text.trim(),
          totalAmount: totalCtrl.text.trim(),
          creatorShareAmount: creatorShareCtrl.text.trim().isEmpty ? '0' : creatorShareCtrl.text.trim(),
          durationDays: durationDays,
          participants: participants,
        );
        if (!mounted) return;
        setState(() => review = r);
      }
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
      if (collection) {
        await CustomerFinApi.splitCollectionCreate(
          kind: kind,
          destinationPocketId: pocketSel!,
          currency: _currency,
          title: titleCtrl.text.trim(),
          amountPerRecipient: amountPerCtrl.text.trim(),
          durationDays: durationDays,
          recipientPhones: recipients,
          reviewToken: serverText(review!, 'reviewToken'),
          idempotencyKey: key,
        );
      } else {
        final participants = <Map<String, dynamic>>[
          for (final row in participantRows)
            {
              'phone': (row['phone'] as TextEditingController).text.trim(),
              'amount': (row['amount'] as TextEditingController).text.trim(),
            },
        ];
        await CustomerFinApi.splitCreate(
          destinationPocketId: pocketSel!,
          currency: _currency,
          title: titleCtrl.text.trim(),
          totalAmount: totalCtrl.text.trim(),
          creatorShareAmount: creatorShareCtrl.text.trim().isEmpty ? '0' : creatorShareCtrl.text.trim(),
          durationDays: durationDays,
          participants: participants,
          reviewToken: serverText(review!, 'reviewToken'),
          idempotencyKey: key,
        );
      }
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
    final participantsSum = participantRows.fold<num>(
        0,
        (sum, row) =>
            sum + (num.tryParse((row['amount'] as TextEditingController).text.trim()) ?? 0));
    final totalNum = num.tryParse(totalCtrl.text.trim()) ?? 0;
    final creatorNum = num.tryParse(creatorShareCtrl.text.trim()) ?? 0;
    final balanced = !collection && participantsSum + creatorNum == totalNum && totalNum > 0;
    return ServerCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(collection ? 'طلب سداد (فردي/جماعي)' : 'فاتورة مشتركة',
                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5, color: A2Z.inkOf(context))),
              ),
              Switch(
                value: collection,
                onChanged: (v) => setState(() {
                  collection = v;
                  review = null;
                }),
              ),
            ],
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            initialValue: pocketSel,
            items: [
              for (final p in widget.myPockets.where((p) => serverText(p, 'currency').isNotEmpty))
                DropdownMenuItem(
                    value: serverText(p, 'id'),
                    child: Text('جيب الاستقبال · ${serverText(p, 'currency')} · ${serverMoney(p['cashBalance'])}',
                        overflow: TextOverflow.ellipsis)),
            ],
            decoration: InputDecoration(
              labelText: 'جيب استقبال المساهمات',
              prefixIcon: const Icon(Icons.south_west_outlined),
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
            controller: titleCtrl,
            decoration: InputDecoration(
              labelText: 'عنوان الفاتورة',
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
              labelText: 'مدة التحصيل (1-30 يوماً)',
              prefixIcon: const Icon(Icons.timer_outlined),
              filled: true,
              fillColor: A2Z.softBgOf(context),
            ),
            onChanged: (v) => setState(() {
              durationDays = v ?? 7;
              review = null;
            }),
          ),
          if (collection) ...[
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: kind,
              items: const [
                DropdownMenuItem(value: 'SINGLE', child: Text('طلب فردي (مستلم واحد)')),
                DropdownMenuItem(value: 'GROUP', child: Text('طلب جماعي (2-20 مستلماً)')),
              ],
              decoration: InputDecoration(
                labelText: 'نوع طلب السداد',
                prefixIcon: const Icon(Icons.switch_account_outlined),
                filled: true,
                fillColor: A2Z.softBgOf(context),
              ),
              onChanged: (v) => setState(() {
                kind = v ?? 'GROUP';
                review = null;
              }),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: amountPerCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: 'مبلغ كل مستلم ($_currency)',
                prefixIcon: const Icon(Icons.attach_money_outlined),
                filled: true,
                fillColor: A2Z.softBgOf(context),
              ),
              onChanged: (v) => setState(() => review = null),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: phoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: InputDecoration(
                      labelText: 'هاتف مستلم',
                      prefixIcon: const Icon(Icons.phone_outlined),
                      filled: true,
                      fillColor: A2Z.softBgOf(context),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  tooltip: 'إضافة مستلم',
                  onPressed: _addRecipient,
                  icon: const Icon(Icons.person_add_alt_outlined),
                ),
              ],
            ),
            if (recipients.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final r in recipients)
                    InputChip(
                      label: Text(r, style: const TextStyle(fontSize: 11.5)),
                      onDeleted: () => setState(() {
                        recipients.remove(r);
                        review = null;
                      }),
                    ),
                ],
              ),
              ServerInfoRow(
                  label: 'الإجمالي المحسوب',
                  value:
                      '${((num.tryParse(amountPerCtrl.text.trim()) ?? 0) * recipients.length).toStringAsFixed(2)} $_currency'),
            ],
          ] else ...[
            const SizedBox(height: 10),
            TextField(
              controller: totalCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: 'إجمالي الفاتورة ($_currency)',
                prefixIcon: const Icon(Icons.functions_outlined),
                filled: true,
                fillColor: A2Z.softBgOf(context),
              ),
              onChanged: (v) => setState(() => review = null),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: creatorShareCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: 'حصة المنشئ (يمكن 0)',
                prefixIcon: const Icon(Icons.person_outline),
                filled: true,
                fillColor: A2Z.softBgOf(context),
              ),
              onChanged: (v) => setState(() => review = null),
            ),
            const SizedBox(height: 12),
            Text('المشاركون', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12, color: A2Z.inkOf(context))),
            for (final i in Iterable<int>.generate(participantRows.length))
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: TextField(
                        controller: participantRows[i]['phone'] as TextEditingController,
                        keyboardType: TextInputType.phone,
                        decoration: InputDecoration(
                          labelText: 'هاتف المشارك ${i + 1}',
                          filled: true,
                          fillColor: A2Z.softBgOf(context),
                        ),
                        onChanged: (v) => setState(() => review = null),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: participantRows[i]['amount'] as TextEditingController,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: InputDecoration(
                          labelText: 'حصته',
                          filled: true,
                          fillColor: A2Z.softBgOf(context),
                        ),
                        onChanged: (v) => setState(() => review = null),
                      ),
                    ),
                    IconButton(
                      tooltip: 'حذف المشارك',
                      onPressed: () => _removeParticipantRow(i),
                      icon: const Icon(Icons.remove_circle_outline),
                    ),
                  ],
                ),
              ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: OutlinedButton.icon(
                onPressed: _addParticipantRow,
                icon: const Icon(Icons.person_add_alt_outlined, size: 16),
                label: const Text('إضافة مشارك', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
              ),
            ),
            const SizedBox(height: 6),
            ServerInfoRow(
              label: 'مجموع الحصص + حصة المنشئ',
              value: '${participantsSum + creatorNum} $_currency',
              valueColor: balanced ? A2Z.okOf(context) : A2Z.warnOf(context),
            ),
            ServerInfoRow(label: 'الإجمالي المطلوب', value: '$totalNum $_currency'),
            if (!balanced && totalNum > 0)
              const ServerNotice(message: 'يجب أن يساوي مجموع حصص المشاركين + حصة المنشئ الإجمالي بالضبط.'),
          ],
          const SizedBox(height: 8),
          if (flowError != null) ServerNotice(message: flowError!),
          if (review != null) ...[
            ServerCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ServerInfoRow(label: 'الإجمالي', value: '${serverMoney(review!['totalAmount'])} ${serverText(review!, 'currency')}'),
                  ServerInfoRow(label: 'عدد الحصص', value: serverText(review!, 'shareCount')),
                  ServerInfoRow(label: 'حصة المنشئ', value: serverMoney(review!['creatorShareAmount'])),
                  ServerInfoRow(label: 'مساهمات المشاركين', value: serverMoney(review!['contributionAmount'])),
                  ServerInfoRow(label: 'تنتهي المعاينة', value: serverDate(serverText(review!, 'expiresAt'))),
                  const ServerNotice(message: 'إنشاء التخصيص دعوة فقط — لا خصم لأي حساب قبل موافقة كل مشارك.', error: false),
                ],
              ),
            ),
            ServerPrimaryButton(
              label: 'تأكيد الإنشاء',
              icon: Icons.check_circle_outline,
              onPressed: busyFlag ? null : doCreate,
            ),
          ] else
            ServerPrimaryButton(
              label: 'معاينة الإنشاء',
              icon: Icons.fact_check_outlined,
              onPressed: busyFlag ? null : doReview,
            ),
        ],
      ),
    );
  }
}
