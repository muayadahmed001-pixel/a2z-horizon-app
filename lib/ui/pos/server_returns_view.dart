// ============================================================
// A2Z HORIZON — مركز المرتجعات المتصل لنقطة البيع
// نقدي كامل/جزئي • رقمي كامل/جزئي • مختلط (نقدي+رقمي) • متتبع
// بالموقع • احتجاز وتسليم النقد (mixed-cash) • المرتجع المختلط
// المتتبع (tracked-mixed) • قرارات الإدارة • استعادة الإيصالات.
// ============================================================
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme.dart';
import '../../state/app_state.dart';
import '../../data/api/pos_market_api.dart';
import '../common/server_ui_kit.dart';
import '../customer/server_market_view.dart' show serverSelect;

/// شاشة مركز المرتجعات: اختيار الفرع ← اختيار الفاتورة ← تدفق المرتجع
class ServerReturnsView extends StatefulWidget {
  const ServerReturnsView({super.key});
  @override
  State<ServerReturnsView> createState() => _ServerReturnsViewState();
}

class _ServerReturnsViewState extends State<ServerReturnsView> {
  final api = PosMarketApi.instance;
  List<Map<String, dynamic>> branches = [];
  String? branchId;
  List<Map<String, dynamic>> invoices = [];
  String? nextCursor;
  bool loading = false;
  String? error;
  Map<String, dynamic>? selected;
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
        final res = await api.posBranches();
        if (!sameAccount) return;
        setState(() {
          branches = serverRows(res['branches']);
          branchId = null;
          invoices = [];
          nextCursor = null;
          selected = null;
        });
      });

  Future<void> loadInvoices() => run(() async {
        if (branchId == null) return;
        final res = await api.posInvoices(branchId!);
        if (!sameAccount) return;
        setState(() {
          invoices = serverRows(res['invoices']);
          nextCursor = res['nextCursor']?.toString();
          selected = null;
        });
      });

  Future<void> loadMore() => run(() async {
        if (branchId == null || nextCursor == null) return;
        final res = await api.posInvoices(branchId!, cursor: nextCursor);
        if (!sameAccount) return;
        setState(() {
          invoices.addAll(serverRows(res['invoices']));
          nextCursor = res['nextCursor']?.toString();
        });
      });

  @override
  Widget build(BuildContext context) {
    final hasSession = context.watch<AppState>().hasServerSession;
    return ServerPage(
      title: 'مرتجعات نقطة البيع',
      actions: [
        IconButton(
            onPressed: loading ? null : () => {load(), loadInvoices()},
            tooltip: 'تحديث',
            icon: const Icon(Icons.refresh)),
      ],
      body: !hasSession
          ? ListView(padding: const EdgeInsets.all(16), children: const [
              ServerNotice(message: 'مرتجعات الخادم تتطلب جلسة خادم نشطة — سجّل الدخول بحسابك المتصل ثم أعد المحاولة.'),
            ])
          : SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 620),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                    children: [
                      if (loading) const LinearProgressIndicator(),
                      const SizedBox(height: 6),
                      ServerSectionHeader(
                        title: 'اختر الفرع ثم الفاتورة المراد إرجاعها',
                        icon: Icons.replay_rounded,
                        subtitle: 'كل المسارات تتحقق من الخادم: معاينة موقعة قبل التنفيذ، وإيصال غير قابل للتكرار بعد التنفيذ.',
                      ),
                      const SizedBox(height: 12),
                      if (branches.isEmpty && !loading && error == null)
                        const ServerEmpty(
                            title: 'لا فروع كاشير مرتبطة بحسابك',
                            sub: 'اطلب من مالك النشاط إضافتك ككاشير للفرع أولاً',
                            icon: Icons.storefront_outlined),
                      if (branches.isNotEmpty)
                        ServerCard(
                          child: serverSelect(
                              context,
                              'الفرع',
                              branchId,
                              {
                                for (final b in branches)
                                  serverText(b, 'id'):
                                      '${b['name'] ?? b['id']} · ${serverMoney(b['currency'])}'
                              },
                              loading ? null : (v) {
                                setState(() {
                                  branchId = v;
                                  selected = null;
                                  invoices = [];
                                  nextCursor = null;
                                });
                                loadInvoices();
                              },
                              Icons.store_outlined),
                        ),
                      if (error != null) ServerNotice(message: error!),
                      if (branchId != null) ...[
                        ServerSectionHeader(
                            title: 'فواتيري في الفرع (${invoices.length})',
                            icon: Icons.receipt_long_outlined,
                            subtitle: 'أحدث الفواتير أولاً — كل فاتورة تعرض حالة المرتجعات المسجلة عليها'),
                        const SizedBox(height: 10),
                        if (invoices.isEmpty && !loading)
                          const ServerEmpty(title: 'لا فواتير بعد في هذا الفرع', icon: Icons.receipt_outlined),
                        ...invoices.map((inv) => _InvoiceTile(
                              invoice: inv,
                              selected: selected?['id'] == inv['id'],
                              onTap: () => setState(() => selected = inv),
                            )),
                        if (nextCursor != null)
                          ServerSecondaryButton(
                              label: 'المزيد من الفواتير',
                              icon: Icons.expand_more,
                              onPressed: loading ? null : loadMore),
                      ],
                      if (selected != null && branchId != null) ...[
                        const SizedBox(height: 12),
                        _ReturnFlowPanel(
                          key: ValueKey('ret-${selected!['id']}'),
                          branchId: branchId!,
                          currency: serverMoney(selected!['currency']),
                          invoice: selected!,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}

/// بطاقة فاتورة واحدة في قائمة الفواتير
class _InvoiceTile extends StatelessWidget {
  final Map<String, dynamic> invoice;
  final bool selected;
  final VoidCallback onTap;
  const _InvoiceTile({required this.invoice, required this.selected, required this.onTap});

  String _methodLabel(String method) => switch (method) {
        'CASH' => 'نقدية',
        'DIGITAL' => 'رقمية',
        'SPLIT' => 'مختلطة',
        _ => method,
      };

  String _stateLabel(Map<String, dynamic> invoice) {
    final digitalPartialState = serverMap(invoice['digitalPartialState']);
    final mixedState = serverMap(invoice['mixedReturnState']);
    if (invoice['cashReturn'] != null) return 'أُرجعت نقداً بالكامل';
    if (invoice['digitalReturn'] != null) return 'أُرجعت رقمياً بالكامل';
    final partial = digitalPartialState?['status']?.toString() ?? '';
    if (partial == 'PARTIALLY_RETURNED') return 'مرتجع جزئي (رقمي)';
    if (partial == 'FULLY_RETURNED') return 'مرتجعة رقمياً بالكامل';
    final mixed = mixedState?['status']?.toString() ?? '';
    if (mixed == 'PARTIALLY_RETURNED') return 'مرتجع جزئي (مختلط)';
    if (mixed == 'FULLY_RETURNED') return 'مرتجعة بالكامل (مختلط)';
    if (invoice['mixedCashActiveIntent'] != null) return 'طلب مرتجع نقدي معلق';
    return 'لم تُرجع بعد';
  }

  Color _stateColor(BuildContext context, Map<String, dynamic> invoice) {
    final label = _stateLabel(invoice);
    if (label.contains('لم تُرجع')) return A2Z.okOf(context);
    if (label.contains('معلق')) return A2Z.warnOf(context);
    return A2Z.ink3Of(context);
  }

  @override
  Widget build(BuildContext context) {
    final payment = serverText(invoice, 'paymentMethod');
    return ServerCard(
      borderColor: selected ? A2Z.gold.withValues(alpha: 0.55) : null,
      child: InkWell(
        borderRadius: BorderRadius.circular(A2ZRadius.lg),
        onTap: onTap,
        child: Column(children: [
          Row(children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(color: A2Z.softBgOf(context), borderRadius: BorderRadius.circular(8)),
              child: Text(_methodLabel(payment),
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 11, color: A2Z.primaryOf(context))),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text('فاتورة ${shortRef(serverText(invoice, 'id'))}',
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.inkOf(context))),
            ),
            Text('${serverMoney(invoice['total'])} ${serverMoney(invoice['currency'])}',
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.inkOf(context))),
          ]),
          const SizedBox(height: 6),
          Row(children: [
            Icon(Icons.payments_outlined, size: 13, color: A2Z.ink3Of(context)),
            const SizedBox(width: 4),
            Text('نقدي ${serverMoney(invoice['cashAmount'])} · رقمي ${serverMoney(invoice['digitalAmount'])}',
                style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context))),
            const Spacer(),
            Flexible(
              child: Text(_stateLabel(invoice),
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: _stateColor(context, invoice))),
            ),
          ]),
        ]),
      ),
    );
  }
}

/// تقصير مرجع طويل للعرض
String shortRef(String ref, [int len = 8]) =>
    ref.length <= len ? ref : '${ref.substring(0, 4)}…${ref.substring(ref.length - 4)}';

/// لوحة تدفق المرتجع لفاتورة واحدة — تكتشف المسار تلقائياً
class _ReturnFlowPanel extends StatefulWidget {
  final String branchId;
  final String currency;
  final Map<String, dynamic> invoice;
  const _ReturnFlowPanel({super.key, required this.branchId, required this.currency, required this.invoice});
  @override
  State<_ReturnFlowPanel> createState() => _ReturnFlowPanelState();
}

class _ReturnFlowPanelState extends State<_ReturnFlowPanel> {
  final api = PosMarketApi.instance;
  List<Map<String, dynamic>> lines = [];
  List<int> qty = [];
  bool busy = false;
  String? error;
  Map<String, dynamic>? preview;
  Map<String, dynamic>? receipt;
  Map<String, dynamic>? pendingOp; // {key, kind}
  Timer? poller;
  bool physicalConfirmed = false;

  String get branchId => widget.branchId;
  String get invoiceId => serverText(widget.invoice, 'id');

  @override
  void initState() {
    super.initState();
    lines = serverRows(widget.invoice['lines']);
    qty = lines.map((l) => 0).toList();
  }

  @override
  void dispose() {
    poller?.cancel();
    super.dispose();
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

  void trackPending(String key, String kind) {
    setState(() => pendingOp = {'key': key, 'kind': kind});
    poller?.cancel();
    poller = Timer.periodic(const Duration(seconds: 6), (_) => pollPending());
  }

  Future<void> pollPending() async {
    if (pendingOp == null) return;
    final key = pendingOp!['key']!.toString();
    try {
      Map<String, dynamic> res;
      switch (pendingOp!['kind']) {
        case 'mixed-cash':
          res = await api.mixedCashOperationStatus(key);
          break;
        case 'tracked-mixed':
          res = await api.trackedMixedOperationStatus(branchWalletId: branchId, invoiceId: invoiceId, key: key);
          break;
        case 'deposited':
          res = await api.depositedCashStatus(key);
          break;
        default:
          res = await api.posOperationStatus(key);
      }
      if (mounted && (res['found'] == true)) {
        setState(() {
          receipt = serverMap(res['receipt']) ?? res;
          pendingOp = null;
        });
        poller?.cancel();
      } else if (mounted && (res['found'] == false)) {
        setState(() => pendingOp!['polled'] = (pendingOp!['polled'] as int? ?? 0) + 1);
      }
    } catch (_) {
      // الشبكة قد تتوقف مؤقتاً — يبقى الاستطلاع يعمل حتى النجاح أو الإلغاء
    }
  }

  /// سطور المتبقي (لا تسمح بكمية أكبر من غير المرتجع سابقاً)
  int remainingOf(int index) {
    final line = lines[index];
    final original = (serverNum(line['quantity']) ?? 0).toInt();
    // المتبقي الحقيقي يعود من معاينة الخادم (remainingLines) أو من فواتير الخادم
    final previewRemaining = serverRows(preview?['remainingLines'])
        .where((l) => (serverNum(l['index']) ?? -1) == index)
        .map((l) => (serverNum(l['remainingQuantity']) ?? 0).toInt());
    if (previewRemaining.isNotEmpty) return previewRemaining.first;
    return original;
  }

  bool get allSelected => lines.isNotEmpty && qty.asMap().entries.every((e) => e.value == remainingOf(e.key));
  bool get noneSelected => qty.every((q) => q == 0);

  String get method => serverText(widget.invoice, 'paymentMethod');

  Future<void> doPreview({bool withFulfillments = false}) => run(() async {
        if (noneSelected) throw Exception('اختر الكميات المراد إرجاعها أولاً');
        final selected = <Map<String, dynamic>>[
          for (var i = 0; i < lines.length; i++)
            if (qty[i] > 0) {'index': i, 'quantity': qty[i]}
        ];
        // المرحلة الأولى بلا إثبات مواقع (استكشاف الخيارات)؛ والثانية بإثبات
        // المواقع نفسها لتحصل المعاينة على الاقتباس الموقّع (quoteToken).
        final fulfillments = withFulfillments ? locationFulfillments() : null;
        Map<String, dynamic> res;
        if (method == 'SPLIT') {
          res = await api.mixedReturnPreview(branchWalletId: branchId, invoiceId: invoiceId, lines: selected, returnLocationFulfillments: fulfillments);
        } else if (method == 'DIGITAL' && !allSelected) {
          res = await api.digitalPartialReturnPreview(branchWalletId: branchId, invoiceId: invoiceId, lines: selected, returnLocationFulfillments: fulfillments);
        } else {
          res = await api.returnPreview(branchWalletId: branchId, invoiceId: invoiceId, lines: selected, returnLocationFulfillments: fulfillments);
        }
        setState(() {
          preview = res;
          receipt = null;
          if (!withFulfillments) physicalConfirmed = false;
        });
      });

  /// بناء إثباتات الموقع من خيارات المعاينة (نفس موقع البيع الأصلي إلزامياً)
  List<Map<String, dynamic>> locationFulfillments() => serverRows(preview?['locationOptions'])
      .map((o) => {
            'index': o['index'],
            'locationId': o['locationId'],
            'expectedAllocationRevision': o['expectedAllocationRevision'],
            'expectedAllocationHash': o['expectedAllocationHash'],
            'expectedCellStock': o['expectedCellStock'],
          })
      .toList();

  /// تنفيذ عملية مالية خادمية: عند فقد الاستجابة (خطأ شبكة بلا كود خادم)
  /// نحفظ المفتاح ونستطلع الإيصال تلقائياً بدل إنشاء عملية جديدة.
  Future<Map<String, dynamic>?> mutate(String kind, String key, Future<Map<String, dynamic>> Function(String k) fn) async {
    try {
      return await fn(key);
    } on ApiException catch (e) {
      if (e.statusCode == null && mounted) {
        trackPending(key, kind);
        return null;
      }
      rethrow;
    }
  }

  Future<void> execute() => run(() async {
        final key = newOperationKey();
        final selected = <Map<String, dynamic>>[
          for (var i = 0; i < lines.length; i++)
            if (qty[i] > 0) {'index': i, 'quantity': qty[i]}
        ];
        final tracked = preview?['locationReturnSupported'] == true;
        final fulfillments = tracked ? locationFulfillments() : null;
        final quoteToken = preview?['quoteToken']?.toString();
        Map<String, dynamic>? res;
        if (method == 'CASH') {
          if (allSelected) {
            res = await mutate('pos', key, (k) => api.cashReturn(
                branchWalletId: branchId,
                invoiceId: invoiceId,
                returnLocationFulfillments: fulfillments,
                physicalReturnConfirmed: tracked ? true : null,
                locationReturnQuoteToken: quoteToken,
                idempotencyKey: k));
          } else {
            res = await mutate('pos', key, (k) => api.cashPartialReturn(
                branchWalletId: branchId,
                invoiceId: invoiceId,
                lines: selected,
                returnLocationFulfillments: fulfillments,
                physicalReturnConfirmed: tracked ? true : null,
                locationReturnQuoteToken: quoteToken,
                idempotencyKey: k));
          }
        } else if (method == 'DIGITAL') {
          if (allSelected) {
            res = await mutate('pos', key, (k) => api.digitalReturn(
                branchWalletId: branchId,
                invoiceId: invoiceId,
                returnLocationFulfillments: fulfillments,
                physicalReturnConfirmed: tracked ? true : null,
                locationReturnQuoteToken: quoteToken,
                idempotencyKey: k));
          } else {
            final expected = (serverNum(preview?['priorSequence']) ?? 0).toInt();
            res = await mutate('pos', key, (k) => api.digitalPartialReturn(
                branchWalletId: branchId,
                invoiceId: invoiceId,
                lines: selected,
                expectedSequence: expected,
                returnLocationFulfillments: fulfillments,
                physicalReturnConfirmed: tracked ? true : null,
                locationReturnQuoteToken: quoteToken,
                idempotencyKey: k));
          }
        } else {
          // مختلط مباشر — بلا جزء نقدي
          final estimate = serverMap(preview?['estimate']) ?? const {};
          res = await mutate('pos', key, (k) => api.mixedReturn(
              branchWalletId: branchId,
              invoiceId: invoiceId,
              lines: selected,
              expectedSequence: (serverNum(preview?['priorSequence']) ?? 0).toInt(),
              expectedCashAmount: serverText(estimate, 'cashAmount'),
              expectedDigitalAmount: serverText(estimate, 'digitalAmount'),
              cashHandedBackConfirmed: false,
              idempotencyKey: k));
        }
        if (res == null) return; // فُقدت الاستجابة — استطلاع تلقائي يعمل بمفتاح العملية
        setState(() {
          receipt = res;
          preview = null;
        });
      });

  @override
  Widget build(BuildContext context) {
    final isTrackedPreview = preview?['locationReturnSupported'] == true || preview?['locationReviewSupported'] == true;
    final needsPreparation = preview?['preparationAvailable'] == true;
    final isTrackedMixed = preview?['returnMethod'] == 'MIXED_LOCATION_REVIEW';
    // المرتجع النقدي لا يتطلب إذن تنفيذ من المعاينة؛ الرقمي الكامل يتطلبه،
    // والجزئي الرقمي يجلب إذنه مع معاينته الخاصة. المتتبع بإثبات موقع يتطلب
    // اقتباساً موقّعاً (المرحلة الثانية من المعاينة) وإقراراً مادياً.
    final quoteReady = !isTrackedPreview || preview!['quoteToken'] != null;
    final canExecute = preview != null &&
        !needsPreparation &&
        !isTrackedMixed &&
        quoteReady &&
        (method == 'CASH' || preview!['executionAvailable'] == true);
    return ServerCard(
      borderColor: A2Z.gold.withValues(alpha: 0.4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ServerSectionHeader(
          title: 'مرتجع فاتورة ${shortRef(invoiceId)} — ${widget.currency}',
          icon: Icons.undo_rounded,
          subtitle: method == 'CASH'
              ? 'مرتجع نقدي: كامل أو جزئي (يُرد النقد من الدرج ويُعاد المخزون)'
              : method == 'DIGITAL'
                  ? 'مرتجع رقمي: كامل بقيود عكسية، أو جزئي تراكمي'
                  : 'مرتجع مختلط: الجزء الرقمي يُرد للمحفظة والنقدي يتطلب تحضيراً وإقراراً',
        ),
        const SizedBox(height: 10),
        ...lines.asMap().entries.map((entry) => _LineQtyRow(
              index: entry.key,
              line: entry.value,
              value: qty[entry.key],
              max: remainingOf(entry.key),
              onChanged: busy
                  ? null
                  : (v) => setState(() {
                        qty[entry.key] = v;
                        preview = null;
                      }),
            )),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
              child: ServerSecondaryButton(
                  label: 'تحديد الكل',
                  icon: Icons.select_all_rounded,
                  onPressed: busy || lines.isEmpty
                      ? null
                      : () => setState(() {
                            qty = [for (var i = 0; i < lines.length; i++) remainingOf(i)];
                            preview = null;
                          }))),
          const SizedBox(width: 8),
          Expanded(
              child: ServerPrimaryButton(
                  label: 'معاينة المرتجع',
                  icon: Icons.visibility_outlined,
                  onPressed: busy ? null : doPreview)),
        ]),
        if (error != null) ServerNotice(message: error!),
        if (preview != null) ...[
          const SizedBox(height: 8),
          _EstimateCard(preview: preview!, currency: widget.currency),
          if (isTrackedPreview) ...[
            const SizedBox(height: 8),
            _LocationOptionsCard(options: serverRows(preview!['locationOptions'])),
          ],
          if (needsPreparation || isTrackedMixed) ...[
            const SizedBox(height: 8),
            ServerNotice(
                error: false,
                message: preview!['reason'] == 'MIXED_CASH_INTENT_PENDING' || preview!['activeIntent'] != null
                    ? 'يوجد طلب مرتجع نقدي معلق على الفاتورة — أكمله أو ارفضه قبل مرتجع جديد.'
                    : 'المرتجع يحتوي جزءاً نقدياً: يتطلب تحضيراً واحتجازاً ثم إقرار تسليم النقد فعلياً قبل التسوية.'),
            if (isTrackedMixed)
              ServerNotice(
                  error: false,
                  message: 'فاتورة متتبعة بالموقع: المراجعة تصدر إثباتاً موقّعاً، ثم تحضير واحتجاز، ثم إقرار مادي موثق، ثم التأكيد.'),
            _MixedCashOrTrackedPanel(
              branchId: branchId,
              invoice: widget.invoice,
              currency: widget.currency,
              preview: preview!,
              fulfillments: locationFulfillments(),
              onReceipt: (r) => setState(() => receipt = r),
            ),
          ] else ...[
            const SizedBox(height: 8),
            if (isTrackedPreview) ...[
              CheckboxListTile(
                value: physicalConfirmed,
                onChanged: busy ? null : (v) => setState(() => physicalConfirmed = v ?? false),
                title: const Text('أكد استلام البضاعة فعلياً في موقع البيع الأصلي قبل تسجيل المرتجع',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                dense: true,
                controlAffinity: ListTileControlAffinity.leading,
              ),
              if (physicalConfirmed && preview!['quoteToken'] == null)
                ServerPrimaryButton(
                  label: 'اعتماد إثبات المواقع للمعاينة',
                  icon: Icons.fact_check_outlined,
                  onPressed: busy ? null : () => doPreview(withFulfillments: true),
                ),
              if (preview!['quoteToken'] != null)
                const ServerNotice(error: false, message: 'صدر اقتباس مرتجع موقّع مرتبط بمواقع البيع الأصلية — نفّذ المرتجع الآن.'),
            ],
            ServerPrimaryButton(
              label: 'تنفيذ المرتجع الآن',
              icon: Icons.check_circle_outline,
              onPressed: (busy || (isTrackedPreview && !physicalConfirmed) || !canExecute) ? null : execute,
            ),
            if (!canExecute && !needsPreparation)
              ServerNotice(
                  message: 'المعاينة غير قابلة للتنفيذ الآن: ${preview!['reason']?.toString() ?? 'راجع الكميات والمتبقي ثم أعد المعاينة'}'),
          ],
        ],
        if (pendingOp != null) _PendingOpBanner(op: pendingOp!, onRefresh: pollPending, onClear: _clearPending),
        if (receipt != null) ...[
          const SizedBox(height: 10),
          _ReceiptCard(receipt: receipt!, currency: widget.currency),
        ],
      ]),
    );
  }

  void _clearPending() {
    poller?.cancel();
    setState(() => pendingOp = null);
  }
}

/// صف كمية سطر فاتورة
class _LineQtyRow extends StatelessWidget {
  final int index;
  final Map<String, dynamic> line;
  final int value;
  final int max;
  final ValueChanged<int>? onChanged;
  const _LineQtyRow({required this.index, required this.line, required this.value, required this.max, this.onChanged});

  @override
  Widget build(BuildContext context) {
    final original = (serverNum(line['quantity']) ?? 0).toInt();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(children: [
        Container(
          width: 26,
          height: 26,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: A2Z.softBgOf(context), borderRadius: BorderRadius.circular(8)),
          child: Text('${index + 1}', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: A2Z.primaryOf(context))),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${line['name'] ?? 'صنف'}${line['variantLabel'] != null ? ' (${line['variantLabel']})' : ''}',
                maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: A2Z.inkOf(context))),
            Text('الكمية $original · ${serverMoney(line['lineTotal'])} ${serverMoney(line['unitPrice'])}/وحدة',
                style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context))),
          ]),
        ),
        IconButton(
          icon: const Icon(Icons.remove_circle_outline, size: 20),
          onPressed: onChanged == null || value == 0 ? null : () => onChanged!(value - 1),
          tooltip: 'إنقاص',
        ),
        Text('$value', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
        IconButton(
          icon: const Icon(Icons.add_circle_outline, size: 20),
          onPressed: onChanged == null || value >= max ? null : () => onChanged!(value + 1),
          tooltip: 'زيادة',
        ),
      ]),
    );
  }
}

/// بطاقة تقدير المعاينة
class _EstimateCard extends StatelessWidget {
  final Map<String, dynamic> preview;
  final String currency;
  const _EstimateCard({required this.preview, required this.currency});

  @override
  Widget build(BuildContext context) {
    final estimate = serverMap(preview['estimate']) ?? preview;
    final lines = serverRows(estimate['lines']);
    return ServerCard(
      margin: EdgeInsets.zero,
      borderColor: A2Z.primaryOf(context).withValues(alpha: 0.35),
      child: Column(children: [
        Row(children: [
          Icon(Icons.fact_check_outlined, size: 16, color: A2Z.primaryOf(context)),
          const SizedBox(width: 6),
          Text('معاينة المرتجع (غير مُنفّذة)',
              style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.primaryOf(context))),
        ]),
        const SizedBox(height: 8),
        ServerInfoRow(label: 'إجمالي المرتجع', value: '${serverMoney(estimate['amount'])} $currency', icon: Icons.functions),
        ServerInfoRow(label: 'الجزء النقدي', value: '${serverMoney(estimate['cashAmount'])} $currency', icon: Icons.payments_outlined),
        ServerInfoRow(label: 'الجزء الرقمي', value: '${serverMoney(estimate['digitalAmount'])} $currency', icon: Icons.account_balance_wallet_outlined),
        if (estimate['cashbackPoints'] != null)
          ServerInfoRow(label: 'نقاط تُسترد', value: serverText(estimate, 'cashbackPoints'), icon: Icons.stars_outlined),
        if (estimate['terminal'] == true)
          ServerInfoRow(label: 'حالة الفاتورة بعد التنفيذ', value: 'مُرجعة بالكامل', valueColor: A2Z.okOf(context)),
        if (estimate['nextSequence'] != null) ServerInfoRow(label: 'رقم المرتجع التالي', value: serverText(estimate, 'nextSequence')),
        if (preview['priorSequence'] != null) ServerInfoRow(label: 'مرتجعات سابقة', value: '${preview['priorSequence']}'),
        if (preview['remainingAmount'] != null)
          ServerInfoRow(label: 'المتبقي بعد التنفيذ', value: '${serverMoney(preview['remainingAmount'])} $currency'),
        if (lines.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Column(children: [
              for (final l in lines)
                Row(children: [
                  SizedBox(
                      width: 26,
                      child: Text('سطر ${(serverNum(l['index']) ?? 0) + 1}',
                          style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context)))),
                  Expanded(
                      child: Text('كمية ${serverText(l, 'quantity')} · ${serverMoney(l['lineTotal'])} $currency',
                          style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context)))),
                ]),
            ]),
          ),
      ]),
    );
  }
}

/// بطاقة خيارات المواقع (إثبات موقع البيع الأصلي)
class _LocationOptionsCard extends StatelessWidget {
  final List<Map<String, dynamic>> options;
  const _LocationOptionsCard({required this.options});

  @override
  Widget build(BuildContext context) {
    return ServerCard(
      margin: EdgeInsets.zero,
      borderColor: A2Z.warnOf(context).withValues(alpha: 0.4),
      child: Column(children: [
        Row(children: [
          Icon(Icons.warehouse_outlined, size: 16, color: A2Z.warnOf(context)),
          const SizedBox(width: 6),
          Expanded(
              child: Text('مواقع البيع الأصلي (يُلزم إرجاع البضاعة لنفس الموقع)',
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5, color: A2Z.warnOf(context)))),
        ]),
        const SizedBox(height: 6),
        for (final o in options)
          ServerInfoRow(
            label: 'سطر ${(serverNum(o['index']) ?? 0) + 1} · ${serverText(o, 'locationName')}',
            value: 'رصيد متوقع ${serverText(o, 'expectedCellStock')}',
            icon: Icons.place_outlined,
          ),
      ]),
    );
  }
}

/// لوحة احتجاز وتسليم النقد (mixed-cash) أو المسار المتتبع (tracked-mixed)
class _MixedCashOrTrackedPanel extends StatefulWidget {
  final String branchId;
  final Map<String, dynamic> invoice;
  final String currency;
  final Map<String, dynamic> preview;
  final List<Map<String, dynamic>> fulfillments;
  final ValueChanged<Map<String, dynamic>> onReceipt;
  const _MixedCashOrTrackedPanel({
    required this.branchId,
    required this.invoice,
    required this.currency,
    required this.preview,
    required this.fulfillments,
    required this.onReceipt,
  });
  @override
  State<_MixedCashOrTrackedPanel> createState() => _MixedCashOrTrackedPanelState();
}

class _MixedCashOrTrackedPanelState extends State<_MixedCashOrTrackedPanel> {
  final api = PosMarketApi.instance;
  bool busy = false;
  String? error;
  Map<String, dynamic>? intent;
  Map<String, dynamic>? trackedReview;
  Map<String, dynamic>? trackedState;
  final docRefCash = TextEditingController();
  final docRefGoods = TextEditingController();
  final reviewNote = TextEditingController();
  String adminDecision = 'NO_HAND_BACK';

  String get branchId => widget.branchId;
  String get invoiceId => serverText(widget.invoice, 'id');
  bool get isTracked => widget.preview['returnMethod'] == 'MIXED_LOCATION_REVIEW' ||
      widget.preview['locationReviewSupported'] == true;

  @override
  void dispose() {
    docRefCash.dispose();
    docRefGoods.dispose();
    reviewNote.dispose();
    super.dispose();
  }

  Future<void> run(Future<void> Function() fn) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await fn();
    } on ApiException catch (e) {
      if (mounted) {
        setState(() => error = e.statusCode == null
            ? 'فُقدت الاستجابة بعد إرسال العملية — اضغط «تحديث حالة الطلب» قبل تكرار أي إجراء'
            : e.toString());
      }
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  /// تحضير المرتجع النقدي العادي (mixed-cash-prepare)
  Future<void> prepareCash() => run(() async {
        final estimate = serverMap(widget.preview['estimate'])!;
        final selected = serverRows(estimate['lines'])
            .map((l) => {'index': l['index'], 'quantity': l['quantity']})
            .toList();
        final key = newOperationKey();
        final res = await api.mixedCashPrepare(
            branchWalletId: branchId,
            invoiceId: invoiceId,
            lines: selected,
            expectedSequence: (serverNum(widget.preview['priorSequence']) ?? 0).toInt(),
            expectedCashAmount: serverText(estimate, 'cashAmount'),
            expectedDigitalAmount: serverText(estimate, 'digitalAmount'),
            idempotencyKey: key);
        setState(() => intent = res);
        widget.onReceipt(res);
      });

  /// إقرار تسليم النقد فعلياً (mixed-cash-report)
  Future<void> reportCash() => run(() async {
        if (intent == null) throw Exception('لا يوجد طلب مرتجع نشط');
        final key = newOperationKey();
        final res = await api.mixedCashReport(
            branchWalletId: branchId,
            invoiceId: invoiceId,
            intentId: serverText(intent!, 'intentId'),
            expectedRevision: (serverNum(intent!['revision']) ?? 1).toInt(),
            declaredCashAmount: serverText(intent!, 'cashAmount'),
            idempotencyKey: key);
        setState(() => intent = res);
        widget.onReceipt(res);
      });

  /// تأكيد التسوية بعد الإقرار (mixed-cash-confirm)
  Future<void> confirmCash() => run(() async {
        if (intent == null) throw Exception('لا يوجد طلب مرتجع مُقرّ');
        final key = newOperationKey();
        final res = await api.mixedCashConfirm(
            branchWalletId: branchId,
            invoiceId: invoiceId,
            intentId: serverText(intent!, 'intentId'),
            expectedRevision: (serverNum(intent!['revision']) ?? 2).toInt(),
            idempotencyKey: key);
        setState(() {
          intent = res;
        });
        widget.onReceipt(res);
      });

  /// رفض الطلب بإقرار عدم تسليم نقد (mixed-cash-refuse)
  Future<void> refuseCash() => run(() async {
        if (intent == null) throw Exception('لا يوجد طلب مرتجع نشط');
        final key = newOperationKey();
        final res = await api.mixedCashRefuse(
            branchWalletId: branchId,
            invoiceId: invoiceId,
            intentId: serverText(intent!, 'intentId'),
            expectedRevision: (serverNum(intent!['revision']) ?? 1).toInt(),
            idempotencyKey: key);
        setState(() => intent = res);
        widget.onReceipt(res);
      });

  /// طلب تسوية/تدقيق (mixed-cash-review)
  Future<void> requestReview() => run(() async {
        if (intent == null) throw Exception('لا يوجد طلب مرتجع نشط');
        final note = reviewNote.text.trim();
        if (note.length < 10 || note.length > 191) throw Exception('ملاحظة التدقيق بين 10 و 191 حرفاً');
        final key = newOperationKey();
        final res = await api.mixedCashReview(
            branchWalletId: branchId,
            invoiceId: invoiceId,
            intentId: serverText(intent!, 'intentId'),
            expectedRevision: (serverNum(intent!['revision']) ?? 1).toInt(),
            note: note,
            idempotencyKey: key);
        setState(() => intent = res);
        widget.onReceipt(res);
      });

  /// قرار الإدارة (mixed-cash-admin-review) — للإدارة
  Future<void> adminReview() => run(() async {
        if (intent == null) throw Exception('لا يوجد طلب مرتجع نشط');
        final note = reviewNote.text.trim();
        if (note.length < 10 || note.length > 191) throw Exception('ملاحظة القرار بين 10 و 191 حرفاً');
        final key = newOperationKey();
        final res = await api.mixedCashAdminReview(
            branchWalletId: branchId,
            invoiceId: invoiceId,
            intentId: serverText(intent!, 'intentId'),
            expectedRevision: (serverNum(intent!['revision']) ?? 1).toInt(),
            note: note,
            decision: adminDecision,
            idempotencyKey: key);
        setState(() => intent = res);
        widget.onReceipt(res);
      });

  /// استرجاع الطلب الحالي من الخادم
  Future<void> refreshIntent() => run(() async {
        final res = await api.mixedCashIntent(branchId, invoiceId);
        setState(() => intent = serverMap(res['activeIntent']));
        if (res['activeIntent'] == null && res['intents'] != null) {
          final rows = serverRows(res['intents']);
          if (rows.isNotEmpty && intent == null) setState(() => intent = rows.first);
        }
      });

  // ---------- المسار المتتبع (tracked-mixed) ----------
  Future<void> trackedMixedReviewStep() => run(() async {
        final estimate = serverMap(widget.preview['estimate'])!;
        final selected = serverRows(estimate['lines'])
            .map((l) => {'index': l['index'], 'quantity': l['quantity']})
            .toList();
        final res = await api.trackedMixedReview(
            branchWalletId: branchId, invoiceId: invoiceId, lines: selected, returnLocationFulfillments: widget.fulfillments);
        if (mounted) setState(() => trackedReview = res);
      });

  Future<void> trackedPrepare() => run(() async {
        if (trackedReview == null) throw Exception('ابدأ بالمراجعة المتتبعة أولاً');
        final review = serverMap(trackedReview!['review'])!;
        final estimate = serverMap(widget.preview['estimate'])!;
        final selected = serverRows(estimate['lines'])
            .map((l) => {'index': l['index'], 'quantity': l['quantity']})
            .toList();
        final key = newOperationKey();
        final res = await api.trackedMixedAction(
            'prepare',
            {
              'branchWalletId': branchId,
              'invoiceId': invoiceId,
              'lines': selected,
              'returnLocationFulfillments': widget.fulfillments,
              'review': {'proofNonce': review['proofNonce'], 'proofToken': review['proofToken']},
            },
            key);
        setState(() {
          trackedState = res;
          trackedReview = null;
        });
        widget.onReceipt(res);
      });

  Future<void> trackedReport() => run(() async {
        final state = trackedState ?? await api.trackedMixedIntent(branchId, invoiceId);
        final current = serverMap(state['currentIntent']);
        if (current == null) throw Exception('لا يوجد طلب متتبع محجوز — ابدأ بالتحضير');
        final goods = serverRows(state['goods']);
        if (goods.isEmpty) throw Exception('لا يمكن قراءة سطور البضاعة المتتبعة؛ حدّث الحالة');
        final cashRef = docRefCash.text.trim();
        final goodsRef = docRefGoods.text.trim();
        if (cashRef.isEmpty || cashRef.length > 128 || goodsRef.isEmpty || goodsRef.length > 128) {
          throw Exception('أدخل مرجعي إيصال النقد واستلام البضاعة (حتى 128 حرفاً)');
        }
        final key = newOperationKey();
        final res = await api.trackedMixedAction(
            'report',
            {
              'branchWalletId': branchId,
              'invoiceId': invoiceId,
              'intentId': serverText(current, 'intentId'),
              'expectedRevision': 1,
              'declaration': {
                'actorUserId': serverText(current, 'cashierUserId'),
                'expectedRevision': 1,
                'cashHandbackConfirmed': true,
                'physicalGoodsReceived': true,
                'declaredCashAmount': serverText(current, 'cashAmount'),
                'cashReceiptRef': cashRef,
                'goodsReceiptRef': goodsRef,
                'goods': goods,
              },
            },
            key);
        setState(() => trackedState = res);
        widget.onReceipt(res);
      });

  Future<void> trackedConfirm() => run(() async {
        final state = trackedState ?? await api.trackedMixedIntent(branchId, invoiceId);
        final current = serverMap(state['currentIntent']);
        if (current == null) throw Exception('لا يوجد طلب متتبع مُقرّ');
        if (state['confirmAvailable'] != true) throw Exception('التأكيد غير متاح في هذه الحالة (${serverText(current, 'status')})');
        final key = newOperationKey();
        final res = await api.trackedMixedAction(
            'confirm',
            {
              'branchWalletId': branchId,
              'invoiceId': invoiceId,
              'intentId': serverText(current, 'intentId'),
              'expectedRevision': (serverNum(current['revision']) ?? 2).toInt(),
            },
            key);
        setState(() => trackedState = res);
        widget.onReceipt(res);
      });

  Future<void> trackedRefuse() => run(() async {
        final state = trackedState ?? await api.trackedMixedIntent(branchId, invoiceId);
        final current = serverMap(state['currentIntent']);
        if (current == null) throw Exception('لا يوجد طلب متتبع نشط');
        final key = newOperationKey();
        final res = await api.trackedMixedAction(
            'refuse',
            {
              'branchWalletId': branchId,
              'invoiceId': invoiceId,
              'intentId': serverText(current, 'intentId'),
              'expectedRevision': (serverNum(current['revision']) ?? 1).toInt(),
              'noCashHandedBack': true,
              'noGoodsReceived': true,
            },
            key);
        setState(() => trackedState = res);
        widget.onReceipt(res);
      });

  Future<void> refreshTracked() => run(() async {
        final res = await api.trackedMixedIntent(branchId, invoiceId);
        setState(() => trackedState = res['found'] == true ? res : null);
      });

  @override
  Widget build(BuildContext context) {
    final isAdmin = context.watch<AppState>().me?.role == 'ADMIN';
    return ServerCard(
      margin: const EdgeInsets.only(top: 8),
      borderColor: A2Z.warnOf(context).withValues(alpha: 0.35),
      child: isTracked ? _buildTracked(context) : _buildOrdinary(context, isAdmin),
    );
  }

  // ---------- المسار المتتبع ----------
  Widget _buildTracked(BuildContext context) {
    final current = serverMap(trackedState?['currentIntent']);
    final canPrepare = trackedReview != null && (trackedReview!['preparationAvailable'] == true);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ServerSectionHeader(
        title: 'المرتجع المختلط المتتبع (سند الموقع)',
        icon: Icons.travel_explore_rounded,
        subtitle: 'مراجعة موقّعة ← تحضير واحتجاز ← إقرار مادي موثق ← تأكيد التسوية. لا تسليم نقد قبل الإقرار.',
      ),
      const SizedBox(height: 8),
      ServerSecondaryButton(label: 'تحديث حالة الطلب المتتبع', icon: Icons.sync_rounded, onPressed: busy ? null : refreshTracked),
      if (trackedReview != null)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: ServerNotice(
              error: false,
              message: 'صدرت مراجعة متتبعة موقّعة (تنتهي ${serverText(trackedReview!, 'expiresAt')}). جهّز الطلب الآن لاحتجاز الجزء الرقمي.'),
        ),
      ServerPrimaryButton(
        label: 'مراجعة إثبات الموقع المتتبع',
        icon: Icons.fact_check_outlined,
        onPressed: busy ? null : trackedMixedReviewStep,
      ),
      const SizedBox(height: 8),
      ServerPrimaryButton(
        label: 'تحضير واحتجاز المرتجع المتتبع',
        icon: Icons.lock_clock,
        onPressed: (busy || !canPrepare) ? null : trackedPrepare,
      ),
      if (trackedState != null && current != null) ...[
        const SizedBox(height: 8),
        _IntentCard(intent: current, currency: widget.currency),
        if (current['status'] == 'PREPARED') ...[
          TextField(
            controller: docRefCash,
            enabled: !busy,
            decoration: const InputDecoration(
                labelText: 'مرجع إيصال استلام النقد (مستند داخلي)',
                prefixIcon: Icon(Icons.receipt_outlined),
                isDense: true),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: docRefGoods,
            enabled: !busy,
            decoration: const InputDecoration(
                labelText: 'مرجع إيصال استلام البضاعة (مستند داخلي)',
                prefixIcon: Icon(Icons.inventory_2_outlined),
                isDense: true),
          ),
          const SizedBox(height: 8),
          ServerPrimaryButton(label: 'إقرار تسليم النقد واستلام البضاعة', icon: Icons.handshake_outlined, onPressed: busy ? null : trackedReport),
          const SizedBox(height: 6),
          ServerSecondaryButton(label: 'رفض المرتجع المتتبع (لم يُسلَّم نقد)', icon: Icons.block_outlined, onPressed: busy ? null : trackedRefuse),
        ],
        if (current['status'] == 'HAND_BACK_REPORTED')
          ServerPrimaryButton(label: 'تأكيد التسوية النهائية', icon: Icons.verified_rounded, onPressed: busy ? null : trackedConfirm),
      ],
      if (error != null) ServerNotice(message: error!),
    ]);
  }

  // ---------- المسار العادي (mixed-cash) ----------
  Widget _buildOrdinary(BuildContext context, bool isAdmin) {
    final active = intent;
    final status = active == null ? '' : serverText(active, 'status');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ServerSectionHeader(
        title: 'احتجاز المرتجع النقدي وإقرار التسليم',
        icon: Icons.lock_clock,
        subtitle: 'التحضير يحجز الجزء الرقمي والنقاط، ثم يُقرر تسليم النقد فعلياً، ثم تُسوّى العملية. لا إيداع نقد أثناء الطلب المعلق.',
      ),
      const SizedBox(height: 8),
      ServerSecondaryButton(label: 'تحديث حالة الطلب الحالي', icon: Icons.sync_rounded, onPressed: busy ? null : refreshIntent),
      const SizedBox(height: 6),
      ServerPrimaryButton(label: 'تحضير واحتجاز المرتجع النقدي', icon: Icons.lock_outline_rounded, onPressed: busy ? null : prepareCash),
      if (active != null) ...[
        const SizedBox(height: 8),
        _IntentCard(intent: active, currency: widget.currency),
        if (status == 'PREPARED') ...[
          ServerPrimaryButton(label: 'إقرار: سلّمت النقد للعميل فعلياً', icon: Icons.handshake_outlined, onPressed: busy ? null : reportCash),
          const SizedBox(height: 6),
          ServerSecondaryButton(label: 'رفض الطلب (لم يُسلَّم أي نقد)', icon: Icons.block_outlined, onPressed: busy ? null : refuseCash),
        ],
        if (status == 'HAND_BACK_REPORTED') ServerPrimaryButton(label: 'تأكيد التسوية النهائية', icon: Icons.verified_rounded, onPressed: busy ? null : confirmCash),
        if (status == 'PREPARED' || status == 'HAND_BACK_REPORTED' || status == 'RECONCILIATION_REQUIRED') ...[
          const SizedBox(height: 8),
          TextField(
            controller: reviewNote,
            enabled: !busy,
            maxLines: 2,
            decoration: const InputDecoration(
                labelText: 'ملاحظة التدقيق (10-191 حرفاً)', prefixIcon: Icon(Icons.rate_review_outlined), isDense: true),
          ),
          const SizedBox(height: 6),
          ServerSecondaryButton(label: 'طلب تسوية ومراجعة', icon: Icons.support_agent_rounded, onPressed: busy ? null : requestReview),
        ],
        if (isAdmin) ...[
          const SizedBox(height: 10),
          ServerSectionHeader(
              title: 'قرار الإدارة على الطلب', icon: Icons.admin_panel_settings_outlined, subtitle: 'متاح لحساب ADMIN فقط'),
          const SizedBox(height: 6),
          DropdownButtonFormField<String>(
            initialValue: adminDecision,
            isExpanded: true,
            borderRadius: BorderRadius.circular(14),
            items: const [
              DropdownMenuItem(value: 'NO_HAND_BACK', child: Text('لم يُسلَّم نقد — إلغاء الطلب')),
              DropdownMenuItem(value: 'HAND_BACK_REPORTED', child: Text('النقد مُسلَّم — إقرار التسليم')),
              DropdownMenuItem(value: 'MARK_UNCERTAIN', child: Text('غير مؤكد — طلب تسوية')),
            ],
            onChanged: busy ? null : (v) => setState(() => adminDecision = v ?? adminDecision),
            decoration: const InputDecoration(labelText: 'قرار الإدارة', prefixIcon: Icon(Icons.gavel_outlined), isDense: true),
          ),
          const SizedBox(height: 6),
          ServerPrimaryButton(label: 'تنفيذ قرار الإدارة', icon: Icons.gavel_rounded, onPressed: busy ? null : adminReview),
        ],
      ],
      if (error != null) ServerNotice(message: error!),
    ]);
  }
}

/// بطاقة طلب مرتجع (intent) — نقدية أو متتبعة
class _IntentCard extends StatelessWidget {
  final Map<String, dynamic> intent;
  final String currency;
  const _IntentCard({required this.intent, required this.currency});

  Color _statusColor(BuildContext context, String status) => switch (status) {
        'PREPARED' => A2Z.warnOf(context),
        'HAND_BACK_REPORTED' => A2Z.primaryOf(context),
        'RECONCILIATION_REQUIRED' => A2Z.destructiveOf(context),
        'COMPLETED' => A2Z.okOf(context),
        'REFUSED' => A2Z.ink3Of(context),
        _ => A2Z.inkOf(context),
      };

  String _statusLabel(String status) => switch (status) {
        'PREPARED' => 'محجوز — بانتظار إقرار النقد',
        'HAND_BACK_REPORTED' => 'أُقرر تسليم النقد',
        'RECONCILIATION_REQUIRED' => 'يتطلب تسوية',
        'COMPLETED' => 'مكتمل',
        'REFUSED' => 'مرفوض',
        _ => status,
      };

  @override
  Widget build(BuildContext context) {
    final status = serverText(intent, 'status');
    return ServerCard(
      margin: EdgeInsets.zero,
      borderColor: _statusColor(context, status).withValues(alpha: 0.4),
      child: Column(children: [
        Row(children: [
          Icon(Icons.lock_clock, size: 15, color: _statusColor(context, status)),
          const SizedBox(width: 6),
          Expanded(
              child: Text(_statusLabel(status),
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: _statusColor(context, status)))),
          Text('مراجعة ${serverText(intent, 'revision')}',
              style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context))),
        ]),
        ServerInfoRow(label: 'الطلب', value: shortRef(serverText(intent, 'intentId')), icon: Icons.tag),
        ServerInfoRow(label: 'إجمالي المرتجع', value: '${serverMoney(intent['amount'])} $currency', icon: Icons.functions),
        ServerInfoRow(label: 'الجزء النقدي', value: '${serverMoney(intent['cashAmount'])} $currency', icon: Icons.payments_outlined),
        ServerInfoRow(label: 'الجزء الرقمي', value: '${serverMoney(intent['digitalAmount'])} $currency', icon: Icons.account_balance_wallet_outlined),
        if (intent['rewardPoints'] != null)
          ServerInfoRow(label: 'نقاط محجوزة', value: serverText(intent, 'rewardPoints'), icon: Icons.stars_outlined),
      ]),
    );
  }
}

/// شريط عملية معلقة مع استطلاع تلقائي
class _PendingOpBanner extends StatelessWidget {
  final Map<String, dynamic> op;
  final Future<void> Function() onRefresh;
  final VoidCallback onClear;
  const _PendingOpBanner({required this.op, required this.onRefresh, required this.onClear});

  @override
  Widget build(BuildContext context) {
    final polled = (op['polled'] as int? ?? 0);
    return Container(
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
          child: Text(
            'عملية مرسلة بمفتاح ${shortRef(op['key'].toString())} — بانتظار الإيصال ($polled محاولة). يُستطلع تلقائياً كل 6 ثوان.',
            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: A2Z.warnOf(context), height: 1.4),
          ),
        ),
        IconButton(onPressed: onRefresh, tooltip: 'استعلام فوري', icon: const Icon(Icons.refresh, size: 18)),
        IconButton(onPressed: onClear, tooltip: 'إخفاء', icon: const Icon(Icons.close, size: 18)),
      ]),
    );
  }
}

/// بطاقة إيصال مرتجع نهائي
class _ReceiptCard extends StatelessWidget {
  final Map<String, dynamic> receipt;
  final String currency;
  const _ReceiptCard({required this.receipt, required this.currency});

  @override
  Widget build(BuildContext context) {
    final id = receipt['returnId'] ?? receipt['receiptId'] ?? receipt['intentId'] ?? receipt['entry']?['entryId'] ?? '';
    return ServerCard(
      borderColor: A2Z.okOf(context).withValues(alpha: 0.5),
      child: Column(children: [
        Row(children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: A2Z.okSoftOf(context), shape: BoxShape.circle),
            child: Icon(Icons.check_circle_outline, color: A2Z.okOf(context), size: 24),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text('سُجّل المرتجع بنجاح',
                style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 15, color: A2Z.inkOf(context))),
          ),
        ]),
        const SizedBox(height: 8),
        if (id.toString().isNotEmpty) ServerInfoRow(label: 'رقم السند', value: shortRef(id.toString()), icon: Icons.tag),
        if (receipt['amount'] != null) ServerInfoRow(label: 'المبلغ', value: '${serverMoney(receipt['amount'])} $currency'),
        if (receipt['cashAmount'] != null)
          ServerInfoRow(label: 'الجزء النقدي', value: '${serverMoney(receipt['cashAmount'])} $currency'),
        if (receipt['digitalAmount'] != null)
          ServerInfoRow(label: 'الجزء الرقمي', value: '${serverMoney(receipt['digitalAmount'])} $currency'),
        if (receipt['pending'] != null) ServerInfoRow(label: 'المتبقي بالدرج', value: '${serverMoney(receipt['pending'])} $currency'),
        if (receipt['cashbackPoints'] != null) ServerInfoRow(label: 'نقاط مستردة', value: serverText(receipt, 'cashbackPoints')),
        if (receipt['returnEntryNumber'] != null)
          ServerInfoRow(label: 'رقم قيد المرتجع', value: serverText(receipt, 'returnEntryNumber'), icon: Icons.menu_book),
        if (receipt['cumulativeRefundedAmount'] != null)
          ServerInfoRow(label: 'الإجمالي المسترد تراكمياً', value: '${serverMoney(receipt['cumulativeRefundedAmount'])} $currency'),
        if (receipt['remainingAmount'] != null)
          ServerInfoRow(label: 'المتبقي من الفاتورة', value: '${serverMoney(receipt['remainingAmount'])} $currency'),
        if (receipt['terminal'] == true) ServerInfoRow(label: 'اكتمال الفاتورة', value: 'مُرجعة بالكامل', valueColor: A2Z.okOf(context)),
        if (receipt['returnMethod'] != null) ServerInfoRow(label: 'المسار', value: serverText(receipt, 'returnMethod')),
      ]),
    );
  }
}
