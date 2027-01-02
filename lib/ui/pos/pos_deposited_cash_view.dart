// ============================================================
// A2Z HORIZON — دورة مرتجع النقد المودع (deposited-cash)
// الكاشير يطلب مراجعة مرتجع لفاتورة نقدية مودعة ← المالك يعتمد
// (حجز) أو يرفض ← الكاشير يقرر التسليم الفعلي بمستند أو يلغي ←
// المالك يؤكد إعادة البضاعة للمخزون. + استعادة الإيصالات بمفتاح.
// ============================================================
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme.dart';
import '../../state/app_state.dart';
import '../../data/api/pos_market_api.dart';
import 'server_returns_view.dart' show shortRef;
import '../common/server_ui_kit.dart';
import '../customer/server_market_view.dart' show serverSelect;

/// شاشة دورة النقد المودع: استرداد إيصال • مراجعة الكاشير • طلبات المالك
class PosDepositedCashView extends StatefulWidget {
  const PosDepositedCashView({super.key});
  @override
  State<PosDepositedCashView> createState() => _PosDepositedCashViewState();
}

class _PosDepositedCashViewState extends State<PosDepositedCashView> with SingleTickerProviderStateMixin {
  final api = PosMarketApi.instance;
  late final TabController tabs = TabController(length: 3, vsync: this);
  bool get hasSession => context.watch<AppState>().hasServerSession;

  @override
  void dispose() {
    tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ServerPage(
      title: 'مرتجع النقد المودع',
      body: !hasSession
          ? ListView(padding: const EdgeInsets.all(16), children: const [
              ServerNotice(message: 'دورة النقد المودع تتطلب جلسة خادم نشطة — سجّل الدخول ثم أعد المحاولة.'),
            ])
          : Column(children: [
              TabBar(
                controller: tabs,
                labelColor: A2Z.primaryOf(context),
                tabs: const [
                  Tab(icon: Icon(Icons.search_rounded, size: 18), text: 'استرداد إيصال'),
                  Tab(icon: Icon(Icons.support_agent_rounded, size: 18), text: 'طلب كاشير'),
                  Tab(icon: Icon(Icons.admin_panel_settings_outlined, size: 18), text: 'طلبات الفروع'),
                ],
              ),
              Expanded(
                child: TabBarView(
                  controller: tabs,
                  children: const [
                    _StatusRecoveryTab(),
                    _CashierReviewTab(),
                    _OwnerClaimsTab(),
                  ],
                ),
              ),
            ]),
    );
  }
}

/// شريط استرداد إيصال عملية مودعة بمفتاحها
class _StatusRecoveryTab extends StatefulWidget {
  const _StatusRecoveryTab();
  @override
  State<_StatusRecoveryTab> createState() => _StatusRecoveryTabState();
}

class _StatusRecoveryTabState extends State<_StatusRecoveryTab> {
  final api = PosMarketApi.instance;
  final keyCtrl = TextEditingController();
  bool busy = false;
  String? error;
  Map<String, dynamic>? result;

  @override
  void dispose() {
    keyCtrl.dispose();
    super.dispose();
  }

  Future<void> fetch() async {
    final key = keyCtrl.text.trim();
    if (!validOperationKey(key)) {
      setState(() => error = 'أدخل مفتاح العملية كما استلمته (8-128 حرفاً لاتينياً)');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final res = await api.depositedCashStatus(key);
      setState(() => result = res);
    } catch (e) {
      setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final receipt = serverMap(result?['receipt']);
    final intent = serverMap(receipt?['intent']);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        if (busy) const LinearProgressIndicator(),
        const SizedBox(height: 6),
        ServerSectionHeader(
          title: 'استرداد إيصال عملية مرتجع مودع',
          icon: Icons.receipt_long_outlined,
          subtitle: 'أدخل مفتاح العملية (X-Idempotency-Key) الذي استخدمته في طلب/اعتماد/إقرار/إعادة مخزون',
        ),
        const SizedBox(height: 12),
        ServerCard(
          child: TextField(
            controller: keyCtrl,
            enabled: !busy,
            decoration: const InputDecoration(
              labelText: 'مفتاح العملية',
              prefixIcon: Icon(Icons.vpn_key_outlined),
              helperText: 'يُعيد إيصال العملية المكتملة بنفس تفاصيلها الأصلية',
            ),
          ),
        ),
        if (error != null) ServerNotice(message: error!),
        ServerPrimaryButton(label: 'استرداد الإيصال', icon: Icons.search_rounded, onPressed: busy ? null : fetch),
        if (result != null) ...[
          if (result!['found'] != true)
            const ServerEmpty(title: 'لا إيصال بهذا المفتاح', sub: 'تأكد من المفتاح أو من أن العملية اكتملت فعلاً', icon: Icons.search_off),
          if (intent != null) _ClaimCard(claim: intent, currency: serverMoney(intent['currency'])),
        ],
      ],
    );
  }
}

/// تبويب الكاشير: اختيار الفرع + الفاتورة ← مراجعة ← طلب مرتجع
class _CashierReviewTab extends StatefulWidget {
  const _CashierReviewTab();
  @override
  State<_CashierReviewTab> createState() => _CashierReviewTabState();
}

class _CashierReviewTabState extends State<_CashierReviewTab> {
  final api = PosMarketApi.instance;
  final invoiceCtrl = TextEditingController();
  List<Map<String, dynamic>> branches = [];
  String? branchId;
  bool loading = false;
  String? error;
  Map<String, dynamic>? review;
  int? account;
  bool get sameAccount => mounted && account != null && context.read<AppState>().me?.id == account;

  @override
  void initState() {
    super.initState();
    account = context.read<AppState>().me?.id;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) load();
    });
  }

  @override
  void dispose() {
    invoiceCtrl.dispose();
    super.dispose();
  }

  Future<void> run(Future<void> Function() fn) async {
    if (loading || !sameAccount) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      await fn();
    } on ApiException catch (e) {
      if (sameAccount) setState(() => error = e.toString());
    } catch (e) {
      if (sameAccount) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> load() => run(() async {
        final res = await api.posBranches();
        if (!sameAccount) return;
        setState(() => branches = serverRows(res['branches']));
      });

  Future<void> fetchReview() => run(() async {
        if (branchId == null) throw Exception('اختر الفرع أولاً');
        final invoiceId = invoiceCtrl.text.trim();
        if (invoiceId.isEmpty || invoiceId.length > 191) throw Exception('أدخل معرف الفاتورة الصحيح');
        final res = await api.depositedCashReview(branchWalletId: branchId!, invoiceId: invoiceId, lines: const []);
        if (!sameAccount) return;
        setState(() => review = res);
      });

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        if (loading) const LinearProgressIndicator(),
        const SizedBox(height: 6),
        ServerSectionHeader(
          title: 'طلب مراجعة مرتجع نقد مودع (كاشير)',
          icon: Icons.support_agent_rounded,
          subtitle: 'لفواتير نقدية أُودع نقدها بالكامل: اختر الفرع وأدخل معرف الفاتورة لعرض الحالة والسطور',
        ),
        const SizedBox(height: 12),
        if (branches.isEmpty && !loading && error == null)
          const ServerEmpty(title: 'لا فروع كاشير مرتبطة بحسابك', icon: Icons.storefront_outlined),
        if (branches.isNotEmpty)
          ServerCard(
            child: Column(children: [
              serverSelect(context, 'الفرع', branchId, {
                for (final b in branches) serverText(b, 'id'): '${b['name'] ?? b['id']} · ${serverMoney(b['currency'])}'
              }, loading ? null : (v) => setState(() => branchId = v), Icons.store_outlined),
              const SizedBox(height: 10),
              TextField(
                controller: invoiceCtrl,
                enabled: !loading,
                decoration: const InputDecoration(
                  labelText: 'معرف الفاتورة (PosInvoice ID)',
                  prefixIcon: Icon(Icons.receipt_outlined),
                ),
              ),
              const SizedBox(height: 10),
              ServerPrimaryButton(label: 'عرض مراجعة المرتجع المودع', icon: Icons.visibility_outlined, onPressed: loading ? null : fetchReview),
            ]),
          ),
        if (error != null) ServerNotice(message: error!),
        if (review != null)
          _DepositedReviewPanel(
            key: ValueKey('dep-$branchId-${review!['invoiceId']}'),
            branchWalletId: branchId!,
            review: review!,
            onRefresh: fetchReview,
          ),
      ],
    );
  }
}

/// تبويب المالك: طلبات مرتجع النقد المودع على فروعه
class _OwnerClaimsTab extends StatefulWidget {
  const _OwnerClaimsTab();
  @override
  State<_OwnerClaimsTab> createState() => _OwnerClaimsTabState();
}

class _OwnerClaimsTabState extends State<_OwnerClaimsTab> {
  final api = PosMarketApi.instance;
  List<Map<String, dynamic>> claims = [];
  String? nextCursor;
  bool loading = false;
  String? error;
  Map<String, dynamic>? openReview;
  int? account;
  bool get sameAccount => mounted && account != null && context.read<AppState>().me?.id == account;

  @override
  void initState() {
    super.initState();
    account = context.read<AppState>().me?.id;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) load();
    });
  }

  Future<void> run(Future<void> Function() fn) async {
    if (loading || !sameAccount) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      await fn();
    } catch (e) {
      if (sameAccount) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> load() => run(() async {
        final res = await api.depositedCashOwnerClaims();
        if (!sameAccount) return;
        setState(() {
          claims = serverRows(res['claims']);
          nextCursor = res['nextCursor']?.toString();
        });
      });

  Future<void> loadMore() => run(() async {
        if (nextCursor == null) return;
        final res = await api.depositedCashOwnerClaims(cursor: nextCursor);
        if (!sameAccount) return;
        setState(() {
          claims.addAll(serverRows(res['claims']));
          nextCursor = res['nextCursor']?.toString();
        });
      });

  Future<void> openClaim(Map<String, dynamic> claim) => run(() async {
        final res = await api.depositedCashReview(
            branchWalletId: serverText(claim, 'branchWalletId'), invoiceId: serverText(claim, 'invoiceId'), lines: const []);
        if (!sameAccount) return;
        setState(() => openReview = res);
      });

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        if (loading) const LinearProgressIndicator(),
        const SizedBox(height: 6),
        ServerSectionHeader(
          title: 'طلبات مرتجع النقد المودع على فروعك',
          icon: Icons.admin_panel_settings_outlined,
          subtitle: 'اعتمد الحجز أو ارفض، وأكّد إعادة البضاعة للمخزون بعد إقرار الكاشير التسليم الفعلي',
        ),
        const SizedBox(height: 12),
        if (claims.isEmpty && !loading && error == null)
          const ServerEmpty(title: 'لا طلبات مرتجع مودع حالياً', sub: 'طلبات الكاشيرين على فروعك ستظهر هنا', icon: Icons.inbox_outlined),
        if (error != null) ServerNotice(message: error!),
        ...claims.map((c) => _ClaimCard(
              claim: c,
              currency: serverMoney(c['currency']),
              onTap: () => openClaim(c),
            )),
        if (nextCursor != null) ServerSecondaryButton(label: 'طلبات أقدم', icon: Icons.expand_more, onPressed: loading ? null : loadMore),
        if (openReview != null)
          _DepositedReviewPanel(
            key: ValueKey('dep-owner-${openReview!['invoiceId']}'),
            branchWalletId: serverText(openReview!, 'branchWalletId'),
            review: openReview!,
            onRefresh: () => openClaim({
              'branchWalletId': openReview!['branchWalletId'],
              'invoiceId': openReview!['invoiceId'],
            }),
          ),
      ],
    );
  }
}

/// لوحة المراجعة المشتركة: السطور + الطلبات + الإجراءات المتاحة حسب الدور
class _DepositedReviewPanel extends StatefulWidget {
  final String branchWalletId;
  final Map<String, dynamic> review;
  final Future<void> Function() onRefresh;
  const _DepositedReviewPanel({super.key, required this.branchWalletId, required this.review, required this.onRefresh});
  @override
  State<_DepositedReviewPanel> createState() => _DepositedReviewPanelState();
}

class _DepositedReviewPanelState extends State<_DepositedReviewPanel> {
  final api = PosMarketApi.instance;
  List<int> selectedQty = [];
  bool busy = false;
  String? error;
  Map<String, dynamic>? receipt;
  Map<String, dynamic>? pendingOp;
  Timer? poller;
  final docRefCtrl = TextEditingController();
  final goodsRefCtrl = TextEditingController();

  String get branchWalletId => widget.branchWalletId;
  String get invoiceId => serverText(widget.review, 'invoiceId');
  bool get canRequest => widget.review['canRequest'] == true;
  bool get canOwnerReview => widget.review['canOwnerReview'] == true;

  @override
  void initState() {
    super.initState();
    final lines = serverRows(widget.review['lines']);
    selectedQty = lines.map((l) => 0).toList();
  }

  @override
  void dispose() {
    poller?.cancel();
    docRefCtrl.dispose();
    goodsRefCtrl.dispose();
    super.dispose();
  }

  Future<Map<String, dynamic>?> action(String kind, Map<String, dynamic> body) async {
    final key = newOperationKey();
    try {
      final res = await api.depositedCashAction(kind, body, key);
      setState(() => receipt = res);
      await widget.onRefresh();
      return res;
    } on ApiException catch (e) {
      if (e.statusCode == null) {
        setState(() => pendingOp = {'key': key});
        poller?.cancel();
        poller = Timer.periodic(const Duration(seconds: 6), (_) => pollStatus());
        return null;
      }
      rethrow;
    }
  }

  Future<void> pollStatus() async {
    if (pendingOp == null) return;
    try {
      final res = await api.depositedCashStatus(pendingOp!['key'].toString());
      if (mounted && res['found'] == true) {
        setState(() {
          receipt = serverMap(res['receipt']);
          pendingOp = null;
        });
        poller?.cancel();
        await widget.onRefresh();
      }
    } catch (_) {}
  }

  Future<void> run(Future<void> Function() fn) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await fn();
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> requestClaim() => run(() async {
        final selected = <Map<String, dynamic>>[
          for (var i = 0; i < selectedQty.length; i++)
            if (selectedQty[i] > 0) {'index': i, 'quantity': selectedQty[i]}
        ];
        if (selected.isEmpty) throw Exception('اختر سطور المرتجع أولاً');
        final estimate = serverMap(widget.review['estimate']);
        if (estimate == null) throw Exception('أعد المراجعة أولاً لتحديث المعاينة');
        await action('deposited-cash-request', {
          'branchWalletId': branchWalletId,
          'invoiceId': invoiceId,
          'lines': selected,
          'expectedSequence': widget.review['expectedSequence'],
          'expectedAmount': estimate['amount'],
          'depositSnapshotHash': serverText(widget.review, 'depositSnapshotHash'),
        });
      });

  @override
  Widget build(BuildContext context) {
    final lines = serverRows(widget.review['lines']);
    final claims = serverRows(widget.review['claims']);
    final estimate = serverMap(widget.review['estimate']);
    return ServerCard(
      borderColor: A2Z.gold.withValues(alpha: 0.4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ServerSectionHeader(
          title: 'مراجعة مرتجع الفاتورة ${shortRef(invoiceId)}',
          icon: Icons.fact_check_outlined,
          subtitle: 'أصل ${serverMoney(widget.review['originalAmount'])} · مطالب سابقاً ${serverMoney(widget.review['claimedAmount'])} · متبقٍ ${serverMoney(widget.review['remainingAmount'])}',
        ),
        const SizedBox(height: 6),
        if (widget.review['locationReviewRequired'] == true)
          ServerNotice(message: 'هذا المرتجع مرتبط بمخزون متتبع بالموقع — يلزم تسوية موقع مستقلة قبل الحجز أو إعادة المخزون.'),
        ServerInfoRow(label: 'رصيد الفرع المتاح', value: serverMoney(widget.review['availableBranchBalance']), icon: Icons.account_balance_wallet_outlined),
        ServerInfoRow(label: 'قد تطلب ككاشير؟', value: canRequest ? 'نعم' : 'لا'),
        ServerInfoRow(label: 'قد تعتمد كمالك؟', value: canOwnerReview ? 'نعم' : 'لا'),
        if (estimate != null) ServerInfoRow(label: 'معاينة السطور المختارة', value: serverMoney(estimate['amount']), icon: Icons.calculate),
        const SizedBox(height: 8),
        if (canRequest && lines.isNotEmpty) ...[
          Text('سطور الفاتورة (اختر الكميات لطلب المرتجع)', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5, color: A2Z.inkOf(context))),
          const SizedBox(height: 4),
          ...lines.asMap().entries.map((entry) {
            final line = entry.value;
            final remaining = (serverNum(line['remainingQuantity']) ?? 0).toInt();
            return Row(children: [
              Expanded(
                  child: Text('${line['name'] ?? 'صنف'} ×${serverText(line, 'quantity')} (متبقٍ $remaining)',
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: A2Z.inkSoftOf(context)))),
              IconButton(
                  icon: const Icon(Icons.remove_circle_outline, size: 18),
                  onPressed: busy || selectedQty[entry.key] == 0 ? null : () => setState(() => selectedQty[entry.key]--)),
              Text('${selectedQty[entry.key]}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13)),
              IconButton(
                  icon: const Icon(Icons.add_circle_outline, size: 18),
                  onPressed: busy || selectedQty[entry.key] >= remaining ? null : () => setState(() => selectedQty[entry.key]++)),
            ]);
          }),
          ServerPrimaryButton(label: 'طلب مراجعة مرتجع المودع', icon: Icons.send_outlined, onPressed: busy ? null : requestClaim),
          const SizedBox(height: 6),
        ],
        if (claims.isNotEmpty) ...[
          const Divider(height: 18),
          Text('طلبات المرتجع المسجلة (${claims.length})', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5, color: A2Z.inkOf(context))),
          const SizedBox(height: 6),
          ...claims.map((c) => _ClaimCard(
                claim: c,
                currency: serverMoney(c['currency']),
                compact: true,
                actions: _claimActions(c),
              )),
        ],
        if (pendingOp != null)
          Container(
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: A2Z.warnSoftOf(context),
              borderRadius: BorderRadius.circular(A2ZRadius.md),
              border: Border.all(color: A2Z.warnOf(context).withValues(alpha: 0.35)),
            ),
            child: Row(children: [
              Icon(Icons.sync_rounded, size: 18, color: A2Z.warnOf(context)),
              const SizedBox(width: 8),
              Expanded(
                  child: Text('عملية مرسلة بمفتاح ${shortRef(pendingOp!['key'].toString())} — استطلاع تلقائي كل 6 ثوانٍ',
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: A2Z.warnOf(context), height: 1.4))),
              IconButton(onPressed: pollStatus, icon: const Icon(Icons.refresh, size: 18)),
            ]),
          ),
        if (receipt != null && receipt!['intent'] != null)
          ServerNotice(error: false, message: 'آخر إيصال: ${serverText(serverMap(receipt!['intent']) ?? const {}, 'status')} — رقم التدقيق ${serverText(receipt!, 'auditId')}'),
        if (error != null) ServerNotice(message: error!),
      ]),
    );
  }

  /// إجراءات متاحة لكل طلب حسب الحالة والدور (من استجابة المراجعة)
  List<Widget> _claimActions(Map<String, dynamic> claim) {
    final status = serverText(claim, 'status');
    final revision = (serverNum(claim['revision']) ?? 1).toInt();
    final intentId = serverText(claim, 'intentId');
    final actions = <Widget>[];
    if (canOwnerReview && status == 'REQUESTED') {
      actions.add(OutlinedButton.icon(
        style: OutlinedButton.styleFrom(foregroundColor: A2Z.okOf(context)),
        onPressed: busy
            ? null
            : () => run(() => action('deposited-cash-approve', {'branchWalletId': branchWalletId, 'invoiceId': invoiceId, 'intentId': intentId, 'expectedRevision': revision})),
        icon: const Icon(Icons.verified_outlined, size: 16),
        label: const Text('اعتماد وحجز', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
      ));
      actions.add(const SizedBox(width: 6));
      actions.add(OutlinedButton.icon(
        style: OutlinedButton.styleFrom(foregroundColor: A2Z.destructiveOf(context)),
        onPressed: busy
            ? null
            : () => run(() => action('deposited-cash-decline', {'branchWalletId': branchWalletId, 'invoiceId': invoiceId, 'intentId': intentId, 'expectedRevision': revision})),
        icon: const Icon(Icons.block_outlined, size: 16),
        label: const Text('رفض الطلب', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
      ));
    }
    if (canRequest && status == 'REQUESTED') {
      actions.add(OutlinedButton.icon(
        onPressed: busy
            ? null
            : () => run(() => action('deposited-cash-cancel', {
                  'branchWalletId': branchWalletId,
                  'invoiceId': invoiceId,
                  'intentId': intentId,
                  'expectedRevision': revision,
                  'noCashHandedBack': true,
                  'noGoodsReceived': true,
                })),
        icon: const Icon(Icons.undo_outlined, size: 16),
        label: const Text('إلغاء طلبي', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
      ));
    }
    if (canRequest && status == 'HELD') {
      actions.add(OutlinedButton.icon(
        onPressed: busy
            ? null
            : () => run(() async {
                  final docRef = docRefCtrl.text.trim();
                  if (docRef.isEmpty || docRef.length > 128) throw Exception('أدخل مرجع مستند الإقرار (حتى 128 حرفاً)');
                  await action('deposited-cash-report', {
                    'branchWalletId': branchWalletId,
                    'invoiceId': invoiceId,
                    'intentId': intentId,
                    'expectedRevision': revision,
                    'physicalHandbackOccurred': true,
                    'reportedAmount': serverText(claim, 'amount'),
                    'documentRef': docRef,
                  });
                }),
        icon: const Icon(Icons.handshake_outlined, size: 16),
        label: const Text('إقرار تسليم النقد', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
      ));
    }
    if (canOwnerReview && status == 'HELD') {
      actions.add(OutlinedButton.icon(
        onPressed: busy
            ? null
            : () => run(() async {
                  final goodsRef = goodsRefCtrl.text.trim();
                  if (goodsRef.isEmpty || goodsRef.length > 128) throw Exception('أدخل مرجع استلام البضاعة (حتى 128 حرفاً)');
                  await action('deposited-cash-restock', {
                    'branchWalletId': branchWalletId,
                    'invoiceId': invoiceId,
                    'intentId': intentId,
                    'expectedRevision': revision,
                    'goodsReceivedAndSaleable': true,
                    'goodsReceiptRef': goodsRef,
                  });
                }),
        icon: const Icon(Icons.inventory_rounded, size: 16),
        label: const Text('إعادة البضاعة للمخزون', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
      ));
    }
    if (actions.isEmpty) return const [];
    return [
      const SizedBox(height: 6),
      Wrap(spacing: 6, runSpacing: 6, children: actions),
      if (canRequest && status == 'HELD')
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: TextField(
              controller: docRefCtrl,
              enabled: !busy,
              decoration: const InputDecoration(labelText: 'مرجع مستند إقرار التسليم', prefixIcon: Icon(Icons.receipt_outlined), isDense: true)),
        ),
      if (canOwnerReview && status == 'HELD')
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: TextField(
              controller: goodsRefCtrl,
              enabled: !busy,
              decoration: const InputDecoration(labelText: 'مرجع استلام البضاعة', prefixIcon: Icon(Icons.inventory_2_outlined), isDense: true)),
        ),
    ];
  }
}

/// بطاقة طلب مرتجع مودع
class _ClaimCard extends StatelessWidget {
  final Map<String, dynamic> claim;
  final String currency;
  final VoidCallback? onTap;
  final bool compact;
  final List<Widget>? actions;
  const _ClaimCard({required this.claim, required this.currency, this.onTap, this.compact = false, this.actions});

  Color _statusColor(BuildContext context, String status) => switch (status) {
        'REQUESTED' => A2Z.warnOf(context),
        'HELD' => A2Z.primaryOf(context),
        'RECONCILIATION_REQUIRED' => A2Z.destructiveOf(context),
        'DECLINED' => A2Z.ink3Of(context),
        'CANCELLED' => A2Z.ink3Of(context),
        _ => A2Z.inkOf(context),
      };

  String _statusLabel(String status) => switch (status) {
        'REQUESTED' => 'بانتظار اعتماد المالك',
        'HELD' => 'محجوز — بانتظار إقرار الكاشير',
        'RECONCILIATION_REQUIRED' => 'يتطلب تسوية نهائية',
        'DECLINED' => 'مرفوض من المالك',
        'CANCELLED' => 'ملغى',
        _ => status,
      };

  @override
  Widget build(BuildContext context) {
    final status = serverText(claim, 'status');
    return ServerCard(
      margin: const EdgeInsets.only(bottom: 10),
      borderColor: _statusColor(context, status).withValues(alpha: 0.4),
      child: InkWell(
        borderRadius: BorderRadius.circular(A2ZRadius.lg),
        onTap: onTap,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(Icons.savings_outlined, size: 15, color: _statusColor(context, status)),
            const SizedBox(width: 6),
            Expanded(
                child: Text(_statusLabel(status),
                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5, color: _statusColor(context, status)))),
            Text('${serverMoney(claim['amount'])} $currency',
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5, color: A2Z.inkOf(context))),
          ]),
          ServerInfoRow(label: 'الطلب', value: shortRef(serverText(claim, 'intentId')), icon: Icons.tag),
          if (!compact) ServerInfoRow(label: 'الفاتورة', value: shortRef(serverText(claim, 'invoiceId')), icon: Icons.receipt_outlined),
          if (!compact) ServerInfoRow(label: 'الفرع', value: shortRef(serverText(claim, 'branchWalletId')), icon: Icons.store_outlined),
          ServerInfoRow(label: 'المراجعة', value: 'رقم ${serverText(claim, 'revision')} · تسلسل ${serverText(claim, 'sequence')}'),
          if (claim['expiresAt'] != null && claim['held'] == true)
            ServerInfoRow(label: 'ينتهي الحجز', value: serverText(claim, 'expiresAt'), icon: Icons.schedule),
          if (claim['reportedAt'] != null) ServerInfoRow(label: 'أُقرر التسليم', value: serverText(claim, 'reportedAt'), icon: Icons.handshake_outlined),
          if (claim['stockRestoredAt'] != null) ServerInfoRow(label: 'أُعيدت البضاعة', value: serverText(claim, 'stockRestoredAt'), icon: Icons.inventory_rounded),
          if (claim['reviewNote'] != null && claim['reviewNote'].toString().isNotEmpty)
            ServerInfoRow(label: 'ملاحظة التسوية', value: serverText(claim, 'reviewNote')),
          if (onTap != null && !compact)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(children: [
              const Spacer(),
              Text('اضغط لعرض المراجعة الكاملة', style: TextStyle(fontSize: 10.5, color: A2Z.primaryOf(context), fontWeight: FontWeight.w800)),
            ]),
            ),
          ...?actions,
        ]),
      ),
    );
  }
}
