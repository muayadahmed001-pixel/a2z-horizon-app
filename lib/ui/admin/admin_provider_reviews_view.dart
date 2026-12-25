// ============================================================
// A2Z HORIZON — مراجعات جاهزية المزودين (شاشة إدارية خادمية)
// المصدر: /admin/wifi-readiness(+review-detail,+operation-status)
// + /admin/wifi-fulfillment(+verify,+operation-status)
// + /admin/wifi-checkout-readiness
// + /admin/wifi-imported-sale-authority(+approve)
// + /admin/delivery-readiness(+review,+operation-status)
// كل قرار مراجعة عملية ثنائية الطور بمفتاح idempotency + شريط متابعة.
// ============================================================
import 'package:flutter/material.dart';
import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme.dart';
import '../../data/api/admin_gov_api.dart';
import '../common/server_ui_kit.dart';
import 'admin_gov_shared.dart';

class AdminProviderReviewsView extends StatefulWidget {
  const AdminProviderReviewsView({super.key});

  @override
  State<AdminProviderReviewsView> createState() => _AdminProviderReviewsViewState();
}

class _AdminProviderReviewsViewState extends State<AdminProviderReviewsView>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GovPage(
      title: 'مراجعات جاهزية المزودين',
      body: Column(
        children: [
          Material(
            color: A2Z.surfaceOf(context),
            child: TabBar(
              controller: _tabController,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              indicatorWeight: 3,
              labelStyle: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 12),
              tabs: const [
                Tab(icon: Icon(Icons.wifi_tethering_outlined, size: 15), text: 'جاهزية الشبكات'),
                Tab(icon: Icon(Icons.verified_outlined, size: 15), text: 'تحقق التجهيز'),
                Tab(icon: Icon(Icons.shopping_cart_checkout_outlined, size: 15), text: 'الشراء وصلاحية البيع'),
                Tab(icon: Icon(Icons.local_shipping_outlined, size: 15), text: 'جاهزية التوصيل'),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: const [
                _WifiReadinessTab(),
                _WifiFulfillmentTab(),
                _WifiCheckoutAuthorityTab(),
                _DeliveryReadinessTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// عناصر مشتركة داخل الشاشة
// ============================================================
class _Picker extends StatelessWidget {
  final String label;
  final String? value;
  final List<DropdownMenuItem<String>> items;
  final ValueChanged<String?> onChanged;

  const _Picker({required this.label, required this.value, required this.items, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<String>(
      initialValue: value,
      isExpanded: true,
      menuMaxHeight: 320,
      items: items,
      onChanged: onChanged,
      decoration: InputDecoration(
        labelText: label,
        filled: true,
        fillColor: A2Z.softBgOf(context),
        isDense: true,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
      ),
    );
  }
}

/// مبدّل قرار ثنائي (قبول/رفض) بلا واجهات Radio مهجورة
class _DecisionChips extends StatelessWidget {
  final bool approve;
  final String approveLabel;
  final String rejectLabel;
  final ValueChanged<bool> onChange;

  const _DecisionChips({
    required this.approve,
    required this.approveLabel,
    required this.rejectLabel,
    required this.onChange,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      children: [
        ChoiceChip(
          label: Text(approveLabel, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
          selected: approve,
          onSelected: (v) { if (v) onChange(true); },
          avatar: Icon(Icons.check_circle_outline_rounded, size: 15, color: approve ? A2Z.okOf(context) : A2Z.ink3Of(context)),
        ),
        ChoiceChip(
          label: Text(rejectLabel, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
          selected: !approve,
          onSelected: (v) { if (v) onChange(false); },
          avatar: Icon(Icons.cancel_outlined, size: 15, color: !approve ? A2Z.destructiveOf(context) : A2Z.ink3Of(context)),
        ),
      ],
    );
  }
}

// ============================================================
// تبويب 1: جاهزية شبكات الواي فاي — قراءة + قرار مراجعة مستقل
// ============================================================
class _WifiReadinessTab extends StatefulWidget {
  const _WifiReadinessTab();

  @override
  State<_WifiReadinessTab> createState() => _WifiReadinessTabState();
}

class _WifiReadinessTabState extends State<_WifiReadinessTab> {
  final api = AdminGovApi.instance;
  List<Map<String, dynamic>> _registrations = [];
  String? _selected;
  Map<String, dynamic>? _view;
  String? _error;
  bool _loading = false;
  bool _busy = false;
  String? _actionError;
  String? _actionOk;
  GovOperation? _pending;
  final _noteCtrl = TextEditingController();
  bool _decisionApprove = true;

  @override
  void initState() {
    super.initState();
    _loadRegistrations();
  }

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadRegistrations() async {
    try {
      final res = await api.registryList(kind: 'WIFI_NETWORK', status: 'APPROVED');
      if (!mounted) return;
      setState(() => _registrations = serverRows(res['registrations']));
      final first = _registrations.isEmpty ? null : serverText(_registrations.first, 'id');
      if (first != null && _selected == null) {
        _selected = first;
        _loadView();
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _loadView() async {
    final rid = _selected;
    if (rid == null) return;
    setState(() {
      _loading = true;
      _error = null;
      _actionError = null;
      _actionOk = null;
    });
    try {
      final res = await api.wifiReadiness(rid);
      if (!mounted) return;
      setState(() => _view = res);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _submitDecision() async {
    final view = _view;
    if (view == null) return;
    final latest = serverMap(view['latestReview']);
    if (latest == null) {
      setState(() => _actionError = 'لا طلب مراجعة معلق — لا قرار يُرسل');
      return;
    }
    final note = _noteCtrl.text.trim();
    if (!_decisionApprove && note.isEmpty) {
      setState(() => _actionError = 'الرفض يتطلب سبباً مكتوباً');
      return;
    }
    if (_busy) return;
    final key = ApiClient.generateIdempotencyKey();
    final body = <String, dynamic>{
      'registrationId': serverText(view, 'registrationId'),
      'registrationReviewedAt': serverText(view, 'registrationReviewedAt'),
      'configurationHash': serverText(view, 'configurationHash'),
      'snapshotHash': serverText(latest, 'snapshotHash'),
      'reviewId': serverText(latest, 'id'),
      'expectedRevision': 1,
      'evidenceRef': serverText(latest, 'evidenceRef'),
      'evidenceSha256': serverText(latest, 'evidenceSha256'),
      'evidenceReviewAttested': _decisionApprove,
      'decision': _decisionApprove ? 'APPROVE' : 'REJECT',
      'note': _decisionApprove ? null : note,
    };
    setState(() {
      _busy = true;
      _actionError = null;
      _actionOk = null;
    });
    try {
      await api.wifiReadinessReview(
        registrationId: body['registrationId'] as String,
        registrationReviewedAt: body['registrationReviewedAt'] as String,
        configurationHash: body['configurationHash'] as String,
        snapshotHash: body['snapshotHash'] as String,
        reviewId: body['reviewId'] as String,
        evidenceRef: body['evidenceRef'] as String,
        evidenceSha256: body['evidenceSha256'] as String,
        approve: _decisionApprove,
        note: _decisionApprove ? null : note,
        key: key,
      );
      if (!mounted) return;
      setState(() => _actionOk = _decisionApprove ? 'اعتُمدت التهيئة مع إقرار مراجعة المستند' : 'رُفض طلب المراجعة بالسبب الموثق');
      _noteCtrl.clear();
      await _loadView();
    } catch (e) {
      if (mounted) {
        final uncertain = e is ApiException && e.statusCode == null;
        setState(() {
          if (uncertain) {
            _pending = api.trackFailedOperation(
                key: key,
                action: 'wifi-readiness-review',
                body: body,
                statusPath: AdminGovPaths.wifiReadinessOpStatus,
                label: 'قرار مراجعة جاهزية الشبكة — النتيجة غير مؤكدة');
          }
          _actionError = e.toString();
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_registrations.isEmpty && _error != null) {
      return ListView(padding: const EdgeInsets.all(16), children: [GovErrorCard(message: _error!, onRetry: _loadRegistrations)]);
    }
    if (_registrations.isEmpty) return GovLoading('جارٍ جلب تسجيلات الشبكات المعتمدة…');
    return RefreshIndicator(
      onRefresh: _loadView,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          const GovOfflineNotice(),
          _Picker(
            label: 'شبكة معتمدة (${_registrations.length})',
            value: _selected,
            items: _registrations
                .map((r) => DropdownMenuItem(
                    value: serverText(r, 'id'),
                    child: Text('${serverText(r, 'companyName')} • ${serverText(r, 'city')}',
                        overflow: TextOverflow.ellipsis)))
                .toList(),
            onChanged: (v) {
              setState(() => _selected = v);
              _loadView();
            },
          ),
          const SizedBox(height: 12),
          if (_loading) const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator())),
          if (!_loading && _error != null) GovErrorCard(message: _error!, onRetry: _loadView),
          if (!_loading && _view != null) ..._viewCards(context, _view!),
          if (_pending != null) ...[
            const SizedBox(height: 12),
            GovOpStatusBanner(
              operation: _pending!,
              poller: api.wifiReadinessOpStatus,
              onCompleted: (_) {
                if (mounted) {
                  setState(() {
                    _pending = null;
                    _actionOk = 'اكتمل قرار المراجعة على الخادم';
                  });
                  _loadView();
                }
              },
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _viewCards(BuildContext context, Map<String, dynamic> view) {
    final latest = serverMap(view['latestReview']);
    final history = serverRows(view['history']);
    final blockers = (view['blockers'] as List?)?.whereType<String>().toList() ?? const <String>[];
    final configuration = serverMap(view['configuration']);
    final plans = configuration == null ? const <Map<String, dynamic>>[] : serverRows(configuration['plans']);
    final reviewAvailable = serverBool(view['reviewAvailable']);
    final envelope = <Widget>[
      ServerCard(
        child: Column(
          children: [
            ServerInfoRow(label: 'الشبكة', value: serverText(view, 'registrationId'), icon: Icons.wifi_tethering_outlined),
            ServerInfoRow(label: 'المالك', value: serverText(view, 'ownerUserId')),
            ServerInfoRow(label: 'مراجعة التسجيل', value: serverDate(view['registrationReviewedAt'])),
            ServerInfoRow(
                label: 'التهيئة مكتملة؟',
                value: serverBool(view['configurationReady']) ? 'نعم — بلا عوائق' : 'لا — عوائق موثقة',
                valueColor: serverBool(view['configurationReady']) ? A2Z.okOf(context) : A2Z.warnOf(context)),
            ServerInfoRow(
                label: 'بصمة التهيئة',
                value: serverHashShort(view['configurationHash']),
                icon: Icons.fingerprint_rounded),
            ServerInfoRow(label: 'الخطط', value: '${plans.length}'),
            if (configuration != null && serverBool(configuration['metadataConsistent']))
              const ServerInfoRow(label: 'اتساق المخزون', value: 'بيانات متسقة'),
          ],
        ),
      ),
      if (blockers.isNotEmpty)
        ServerCard(
          color: A2Z.warnSoftOf(context),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('عراقيل التهيئة (${blockers.length})',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: A2Z.warnOf(context))),
              ...blockers.map((b) => Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text('• $b', style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context), height: 1.4)),
                  )),
            ],
          ),
        ),
      const SizedBox(height: 12),
      const ServerSectionHeader(title: 'آخر طلب مراجعة', icon: Icons.rate_review_outlined),
      const SizedBox(height: 10),
    ];
    if (latest == null) {
      envelope.add(const ServerEmpty(
        title: 'لم يقدم المالك تهيئة للمراجعة بعد',
        sub: 'المراجعة تبدأ بعد إرسال المالك snapshot مع مرجع مستند خارجي',
        icon: Icons.rate_review_outlined,
      ));
    } else {
      envelope.add(ServerCard(
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('مراجعة #${serverText(latest, 'sequence')}',
                      style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5, color: A2Z.inkOf(context))),
                ),
                GovStateChip(status: serverText(latest, 'status')),
              ],
            ),
            const SizedBox(height: 5),
            ServerInfoRow(label: 'مرجع المستند', value: serverText(latest, 'evidenceRef'), icon: Icons.description_outlined),
            ServerInfoRow(label: 'بصمة المستند', value: serverHashShort(latest['evidenceSha256'])),
            ServerInfoRow(label: 'تقديم المالك', value: serverDate(latest['submittedAt'])),
            if (latest['reviewedAt'] != null) ServerInfoRow(label: 'قرار الإدارة', value: serverDate(latest['reviewedAt'])),
            if (serverText(latest, 'reviewNote').isNotEmpty)
              ServerInfoRow(label: 'ملاحظة القرار', value: serverText(latest, 'reviewNote')),
            ServerInfoRow(
                label: 'سارية حالياً؟',
                value: serverBool(latest['current']) ? 'نعم — مطابقة للتهيئة الحالية' : 'لا — تهيئة أقدم'),
          ],
        ),
      ));
      // نموذج القرار (متاح فقط لطلب معلق ساري)
      envelope.addAll([
        const SizedBox(height: 12),
        ServerCard(
          child: Column(
            children: [
              Text('قرار المراجعة المستقلة',
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5, color: A2Z.inkOf(context))),
              const SizedBox(height: 8),
              if (!reviewAvailable)
                Text(
                  serverText(latest, 'status') == 'PENDING'
                      ? 'اللقطة لم تعد سارية — اطلب من المالك إرسال تحديث جديد'
                      : 'هذا الطلب بُتّ فيه سابقاً — تُعرض المراجعة للسجل فقط',
                  style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context)),
                )
              else ...[
                _DecisionChips(
                  approve: _decisionApprove,
                  approveLabel: 'قبول مع إقرار مراجعة المستند',
                  rejectLabel: 'رفض بسبب موثق',
                  onChange: (v) => setState(() => _decisionApprove = v),
                ),
                if (!_decisionApprove)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: TextField(
                      controller: _noteCtrl,
                      maxLines: 2,
                      decoration: InputDecoration(
                        labelText: 'سبب الرفض (مطلوب)',
                        filled: true,
                        fillColor: A2Z.softBgOf(context),
                        isDense: true,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                      ),
                    ),
                  ),
                const SizedBox(height: 10),
                ServerPrimaryButton(
                  label: _busy ? 'جارٍ إرسال القرار…' : 'إرسال القرار (wifi-readiness-review)',
                  icon: Icons.gavel_rounded,
                  onPressed: _busy ? null : _submitDecision,
                ),
                if (_actionOk != null) ...[
                  const SizedBox(height: 8),
                  ServerNotice(message: _actionOk!, error: false),
                ],
                if (_actionError != null) ...[
                  const SizedBox(height: 8),
                  ServerNotice(message: _actionError!),
                ],
              ],
            ],
          ),
        ),
      ]);
    }
    envelope.addAll([
      const SizedBox(height: 12),
      ServerSectionHeader(title: 'سجل المراجعات (${history.length})', icon: Icons.history_outlined),
      const SizedBox(height: 10),
      if (history.isEmpty)
        const ServerEmpty(title: 'لا مراجعات بعد', icon: Icons.history_outlined)
      else
        ...history.map((h) => ServerCard(
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text('#${serverText(h, 'sequence')} • ${serverDate(h['submittedAt'])}',
                            style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context))),
                      ),
                      GovStateChip(status: serverText(h, 'status')),
                    ],
                  ),
                  const SizedBox(height: 4),
                  ServerInfoRow(label: 'مرجع المستند', value: serverText(h, 'evidenceRef')),
                  if (serverBool(h['configurationApproved']))
                    ServerInfoRow(label: 'معتمدة كسارية حالية', value: 'نعم'),
                  const SizedBox(height: 8),
                  // GET /admin/wifi-readiness-review-detail — لقطة المراجعة كاملة
                  ServerSecondaryButton(
                    label: 'فتح تفاصيل المراجعة (review-detail)',
                    icon: Icons.plagiarism_outlined,
                    onPressed: () => _openReviewDetail(h),
                  ),
                ],
              ),
            )),
    ]);
    return envelope;
  }

  /// GET /admin/wifi-readiness-review-detail?registrationId=&reviewId=
  void _openReviewDetail(Map<String, dynamic> h) {
    Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => _WifiReviewDetailPage(
              registrationId: _selected ?? serverText(h, 'registrationId'),
              reviewId: serverText(h, 'id'),
              sequence: serverText(h, 'sequence'),
            )));
  }
}

// ============================================================
// صفحة تفاصيل مراجعة جاهزية شبكة — wifi-readiness-review-detail
// ============================================================
class _WifiReviewDetailPage extends StatefulWidget {
  final String registrationId;
  final String reviewId;
  final String sequence;

  const _WifiReviewDetailPage({
    required this.registrationId,
    required this.reviewId,
    required this.sequence,
  });

  @override
  State<_WifiReviewDetailPage> createState() => _WifiReviewDetailPageState();
}

class _WifiReviewDetailPageState extends State<_WifiReviewDetailPage> {
  final api = AdminGovApi.instance;
  Map<String, dynamic>? _data;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _data == null;
      _error = null;
    });
    try {
      final res = await api.wifiReadinessReviewDetail(
          registrationId: widget.registrationId, reviewId: widget.reviewId);
      if (!mounted) return;
      setState(() => _data = res);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ServerPage(
      title: 'مراجعة #${widget.sequence}',
      actions: [IconButton(icon: const Icon(Icons.refresh_rounded), tooltip: 'تحديث', onPressed: _load)],
      body: Builder(builder: (context) {
        if (_loading && _data == null) return GovLoading('جارٍ جلب لقطة المراجعة…');
        if (_error != null && _data == null) {
          return ListView(padding: const EdgeInsets.all(16), children: [GovErrorCard(message: _error!, onRetry: _load)]);
        }
        if (_data == null) return const SizedBox.shrink();
        final review = serverMap(_data!['review']) ?? const <String, dynamic>{};
        final snapshot = serverMap(review['snapshot']) ?? const <String, dynamic>{};
        final configuration = serverMap(snapshot['configuration']) ?? const <String, dynamic>{};
        final evidence = serverMap(snapshot['evidence']) ?? const <String, dynamic>{};
        final plans = configuration.isEmpty ? const <Map<String, dynamic>>[] : serverRows(configuration['plans']);
        final batches = configuration.isEmpty ? const <Map<String, dynamic>>[] : serverRows(configuration['batches']);
        return RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              ServerCard(
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text('مراجعة #${serverText(review, 'sequence')}',
                              style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.inkOf(context))),
                        ),
                        GovStateChip(status: serverText(review, 'status')),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ServerInfoRow(label: 'الشبكة', value: serverText(review, 'registrationId'), icon: Icons.wifi_tethering_outlined),
                    ServerInfoRow(label: 'المالك', value: serverText(review, 'ownerUserId')),
                    ServerInfoRow(label: 'تقديم المالك', value: serverDate(review['submittedAt'])),
                    if (review['reviewedAt'] != null)
                      ServerInfoRow(label: 'قرار الإدارة', value: serverDate(review['reviewedAt'])),
                    if (serverText(review, 'reviewNote').isNotEmpty)
                      ServerInfoRow(label: 'ملاحظة القرار', value: serverText(review, 'reviewNote')),
                    ServerInfoRow(label: 'إقرار مراجعة المستند', value: serverBool(review['evidenceReviewAttested']) ? 'موثق' : 'غير موثق'),
                    ServerInfoRow(label: 'سارية حالياً؟', value: serverBool(review['current']) ? 'نعم' : 'لا — لقطة أقدم'),
                    ServerInfoRow(label: 'بصمة اللقطة', value: serverHashShort(review['snapshotHash'])),
                    ServerInfoRow(label: 'بصمة التهيئة', value: serverHashShort(review['configurationHash'])),
                    ServerInfoRow(label: 'مرجع المستند', value: serverText(evidence, 'ref'), icon: Icons.description_outlined),
                    ServerInfoRow(label: 'بصمة المستند', value: serverHashShort(evidence['sha256'])),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              ServerSectionHeader(title: 'الخطط في اللقطة (${plans.length})', icon: Icons.wifi_outlined),
              const SizedBox(height: 10),
              if (plans.isEmpty)
                const ServerEmpty(title: 'لا خطط في اللقطة', icon: Icons.wifi_outlined)
              else
                ...plans.map((p) => ServerCard(
                      child: Column(
                        children: [
                          ServerInfoRow(label: serverText(p, 'name'), value: '${serverMoney(p['price'])} ${serverText(p, 'currency')}'),
                          ServerInfoRow(label: 'SKU', value: serverText(p, 'sku')),
                          ServerInfoRow(label: 'حالة الخطة', value: serverText(p, 'status')),
                          ServerInfoRow(label: 'مخزون مؤهل', value: serverTextOf(p['eligibleStockCount'])),
                        ],
                      ),
                    )),
              const SizedBox(height: 12),
              ServerSectionHeader(title: 'دفعات المخزون في اللقطة (${batches.length})', icon: Icons.inventory_2_outlined),
              const SizedBox(height: 10),
              if (batches.isEmpty)
                const ServerEmpty(title: 'لا دفعات مخزون', icon: Icons.inventory_2_outlined)
              else
                ...batches.map((b) => ServerCard(
                      child: Column(
                        children: [
                          ServerInfoRow(label: 'الدفعة', value: serverText(b, 'id')),
                          ServerInfoRow(label: 'عدد الرموز', value: serverText(b, 'tokenCount')),
                          ServerInfoRow(label: 'مؤهلة؟', value: serverBool(b['eligible']) ? 'نعم' : 'لا'),
                          ServerInfoRow(label: 'بصمة العضوية', value: serverHashShort(b['membershipDigest'])),
                        ],
                      ),
                    )),
            ],
          ),
        );
      }),
    );
  }
}

// ============================================================
// تبويب 2: تحقق تجهيز الشبكة — wifi-fulfillment + verify
// ============================================================
class _WifiFulfillmentTab extends StatefulWidget {
  const _WifiFulfillmentTab();

  @override
  State<_WifiFulfillmentTab> createState() => _WifiFulfillmentTabState();
}

class _WifiFulfillmentTabState extends State<_WifiFulfillmentTab> {
  final api = AdminGovApi.instance;
  List<Map<String, dynamic>> _registrations = [];
  String? _selected;
  Map<String, dynamic>? _view;
  String? _error;
  bool _loading = false;
  bool _busy = false;
  String? _actionError;
  String? _actionOk;
  GovOperation? _pending;

  @override
  void initState() {
    super.initState();
    _loadRegistrations();
  }

  Future<void> _loadRegistrations() async {
    try {
      final res = await api.registryList(kind: 'WIFI_NETWORK', status: 'APPROVED');
      if (!mounted) return;
      setState(() => _registrations = serverRows(res['registrations']));
      final first = _registrations.isEmpty ? null : serverText(_registrations.first, 'id');
      if (first != null && _selected == null) {
        _selected = first;
        _loadView();
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _loadView() async {
    final rid = _selected;
    if (rid == null) return;
    setState(() {
      _loading = true;
      _error = null;
      _actionError = null;
      _actionOk = null;
    });
    try {
      final res = await api.wifiFulfillment(rid);
      if (!mounted) return;
      setState(() => _view = res);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _verify() async {
    final view = _view;
    if (view == null) return;
    final binding = serverMap(view['readinessBinding']);
    final check = serverMap(view['latestCheck']);
    if (binding == null || check == null) {
      setState(() => _actionError = 'لا اقتراح تجهيز معلق — المالك يقدم الاقتراح من تطبيقه');
      return;
    }
    if (_busy) return;
    final key = ApiClient.generateIdempotencyKey();
    final body = <String, dynamic>{
      'registrationId': serverText(view, 'registrationId'),
      'registrationReviewedAt': serverText(view, 'registrationReviewedAt'),
      'readinessReviewId': serverText(binding, 'readinessReviewId'),
      'configurationHash': serverText(binding, 'configurationHash'),
      'readinessSnapshotHash': serverText(binding, 'readinessSnapshotHash'),
      'checkId': serverText(check, 'id'),
      'expectedRevision': 1,
      'settlementScopeHash': serverText(check, 'settlementScopeHash'),
      'proposalHash': serverText(check, 'proposalHash'),
      'confirm': true,
    };
    setState(() {
      _busy = true;
      _actionError = null;
      _actionOk = null;
    });
    try {
      await api.wifiFulfillmentVerify(
        registrationId: body['registrationId'] as String,
        registrationReviewedAt: body['registrationReviewedAt'] as String,
        readinessReviewId: body['readinessReviewId'] as String,
        configurationHash: body['configurationHash'] as String,
        readinessSnapshotHash: body['readinessSnapshotHash'] as String,
        checkId: body['checkId'] as String,
        settlementScopeHash: body['settlementScopeHash'] as String,
        proposalHash: body['proposalHash'] as String,
        key: key,
      );
      if (!mounted) return;
      setState(() => _actionOk = 'تم التحقق من سلامة الغلاف المختوم وعدد الرموز المؤهلة');
      await _loadView();
    } catch (e) {
      if (mounted) {
        final uncertain = e is ApiException && e.statusCode == null;
        setState(() {
          if (uncertain) {
            _pending = api.trackFailedOperation(
                key: key,
                action: 'wifi-fulfillment-verify',
                body: body,
                statusPath: AdminGovPaths.wifiFulfillmentOpStatus,
                label: 'تحقق التجهيز — النتيجة غير مؤكدة');
          }
          _actionError = e.toString();
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_registrations.isEmpty && _error != null) {
      return ListView(padding: const EdgeInsets.all(16), children: [GovErrorCard(message: _error!, onRetry: _loadRegistrations)]);
    }
    if (_registrations.isEmpty) return GovLoading('جارٍ جلب تسجيلات الشبكات المعتمدة…');
    return RefreshIndicator(
      onRefresh: _loadView,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          const GovOfflineNotice(),
          _Picker(
            label: 'شبكة معتمدة (${_registrations.length})',
            value: _selected,
            items: _registrations
                .map((r) => DropdownMenuItem(
                    value: serverText(r, 'id'),
                    child: Text('${serverText(r, 'companyName')} • ${serverText(r, 'city')}',
                        overflow: TextOverflow.ellipsis)))
                .toList(),
            onChanged: (v) {
              setState(() => _selected = v);
              _loadView();
            },
          ),
          const SizedBox(height: 12),
          if (_loading) const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator())),
          if (!_loading && _error != null) GovErrorCard(message: _error!, onRetry: _loadView),
          if (!_loading && _view != null) ..._viewCards(context, _view!),
          if (_pending != null) ...[
            const SizedBox(height: 12),
            GovOpStatusBanner(
              operation: _pending!,
              poller: api.wifiFulfillmentOpStatus,
              onCompleted: (_) {
                if (mounted) {
                  setState(() {
                    _pending = null;
                    _actionOk = 'اكتمل التحقق على الخادم';
                  });
                  _loadView();
                }
              },
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _viewCards(BuildContext context, Map<String, dynamic> view) {
    final blockers = (view['blockers'] as List?)?.whereType<String>().toList() ?? const <String>[];
    final check = serverMap(view['latestCheck']);
    final binding = serverMap(view['readinessBinding']);
    final evidence = serverMap(view['readinessEvidence']);
    final verifyAvailable = serverBool(view['verifyAvailable']);
    final scope = check == null ? null : serverMap(check['settlementScope']);
    return [
      ServerCard(
        child: Column(
          children: [
            ServerInfoRow(label: 'الشبكة', value: serverText(view, 'registrationId'), icon: Icons.wifi_tethering_outlined),
            ServerInfoRow(label: 'العملة الوحيدة', value: serverText(view, 'currency').isEmpty ? '—' : serverText(view, 'currency')),
            ServerInfoRow(
                label: 'المؤهل سارٍ؟',
                value: serverBool(view['qualificationCurrent']) ? 'نعم' : 'لا',
                valueColor: serverBool(view['qualificationCurrent']) ? A2Z.okOf(context) : A2Z.warnOf(context)),
            if (binding != null)
              ServerInfoRow(label: 'مراجعة الجاهزية', value: serverText(binding, 'readinessReviewId')),
            if (evidence != null) ServerInfoRow(label: 'دليل المستند', value: serverText(evidence, 'ref')),
            ServerInfoRow(label: 'حساب التسوية موثق؟', value: serverBool(view['settlementScopeVerified']) ? 'نعم' : 'لا'),
            ServerInfoRow(
                label: 'الغلاف المختوم متحقق؟', value: serverBool(view['sealedPayloadAuthenticationVerified']) ? 'نعم' : 'لا'),
          ],
        ),
      ),
      if (blockers.isNotEmpty)
        ServerCard(
          color: A2Z.warnSoftOf(context),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('عراقيل التأهيل (${blockers.length})',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: A2Z.warnOf(context))),
              ...blockers.map((b) => Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text('• $b', style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context), height: 1.4)),
                  )),
            ],
          ),
        ),
      const SizedBox(height: 12),
      const ServerSectionHeader(title: 'آخر اقتراح تجهيز من المالك', icon: Icons.fact_check_outlined),
      const SizedBox(height: 10),
      if (check == null)
        const ServerEmpty(
          title: 'لا اقتراح تجهيز بعد',
          sub: 'الملك يقدم حساب التسوية المطابق من تطبيقه ثم تتحقق الإدارة',
          icon: Icons.fact_check_outlined,
        )
      else
        ServerCard(
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text('اقتراح #${serverText(check, 'sequence')}',
                        style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5, color: A2Z.inkOf(context))),
                  ),
                  GovStateChip(status: serverText(check, 'status')),
                ],
              ),
              const SizedBox(height: 5),
              if (scope != null) ...[
                ServerInfoRow(label: 'مركز التسوية', value: serverText(scope, 'merchantName'), icon: Icons.storefront_outlined),
                ServerInfoRow(label: 'جيب التسوية', value: serverText(scope, 'pocketNumber')),
                ServerInfoRow(label: 'بلد/عملة', value: '${serverText(scope, 'countryCode')}/${serverText(scope, 'currency')}'),
              ],
              ServerInfoRow(label: 'تقديم المالك', value: serverDate(check['submittedAt'])),
              if (check['verifiedAt'] != null)
                ServerInfoRow(
                    label: 'تحقق الإدارة',
                    value: '${serverDate(check['verifiedAt'])} • رموز مؤهلة ${serverTextOf(check['verifiedEligibleTokenCount'])}'),
              ServerInfoRow(label: 'بصمة الاقتراح', value: serverHashShort(check['proposalHash'])),
            ],
          ),
        ),
      const SizedBox(height: 12),
      ServerCard(
        child: Column(
          children: [
            if (!verifyAvailable)
              Text(
                check != null && serverText(check, 'status') == 'PENDING'
                    ? 'الاقتراح لا يطابق التهيئة السارية — ينتظر اقتراحاً محدثاً'
                    : 'التحقق متاح فقط لاقتراح معلق ساري',
                style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context)),
              )
            else
              ServerPrimaryButton(
                label: _busy ? 'جارٍ التحقق…' : 'تحقق من سلامة التجهيز (wifi-fulfillment-verify)',
                icon: Icons.verified_user_outlined,
                onPressed: _busy ? null : _verify,
              ),
            if (_actionOk != null) ...[
              const SizedBox(height: 8),
              ServerNotice(message: _actionOk!, error: false),
            ],
            if (_actionError != null) ...[
              const SizedBox(height: 8),
              ServerNotice(message: _actionError!),
            ],
          ],
        ),
      ),
    ];
  }
}

// ============================================================
// تبويب 3: جاهزية شراء خطة + صلاحية بيع مستوردة
// ============================================================
class _WifiCheckoutAuthorityTab extends StatefulWidget {
  const _WifiCheckoutAuthorityTab();

  @override
  State<_WifiCheckoutAuthorityTab> createState() => _WifiCheckoutAuthorityTabState();
}

class _WifiCheckoutAuthorityTabState extends State<_WifiCheckoutAuthorityTab> {
  final api = AdminGovApi.instance;
  List<Map<String, dynamic>> _registrations = [];
  String? _selected;
  List<Map<String, dynamic>> _plans = [];
  String? _planId;
  Map<String, dynamic>? _checkout;
  Map<String, dynamic>? _authority;
  String? _checkoutError;
  String? _authorityError;
  bool _loading = false;
  bool _busy = false;
  String? _actionError;
  String? _actionOk;

  @override
  void initState() {
    super.initState();
    _loadRegistrations();
  }

  Future<void> _loadRegistrations() async {
    try {
      final res = await api.registryList(kind: 'WIFI_NETWORK', status: 'APPROVED');
      if (!mounted) return;
      setState(() => _registrations = serverRows(res['registrations']));
      final first = _registrations.isEmpty ? null : serverText(_registrations.first, 'id');
      if (first != null && _selected == null) {
        _selected = first;
        _loadPlans();
      }
    } catch (e) {
      if (mounted) setState(() => _authorityError = e.toString());
    }
  }

  Future<void> _loadPlans() async {
    final rid = _selected;
    if (rid == null) return;
    setState(() {
      _loading = true;
      _checkout = null;
      _authority = null;
      _checkoutError = null;
      _authorityError = null;
      _actionError = null;
      _actionOk = null;
    });
    try {
      final res = await api.wifiReadiness(rid);
      if (!mounted) return;
      final configuration = serverMap(res['configuration']);
      setState(() {
        _plans = configuration == null ? <Map<String, dynamic>>[] : serverRows(configuration['plans']);
        _planId = _plans.isEmpty ? null : serverText(_plans.first, 'id');
      });
    } catch (e) {
      if (mounted) setState(() => _checkoutError = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _readBoth() async {
    final rid = _selected;
    final pid = _planId;
    if (rid == null || pid == null) return;
    setState(() {
      _checkout = null;
      _authority = null;
      _checkoutError = null;
      _authorityError = null;
    });
    // قراءتان منفصلتان — كل منهما تعرض خطأها الخاص
    try {
      final res = await api.wifiCheckoutReadiness(registrationId: rid, planId: pid);
      if (mounted) setState(() => _checkout = res);
    } catch (e) {
      if (mounted) setState(() => _checkoutError = e.toString());
    }
    try {
      final res = await api.wifiSaleAuthority(registrationId: rid, planId: pid);
      if (mounted) setState(() => _authority = res);
    } catch (e) {
      if (mounted) setState(() => _authorityError = e.toString());
    }
  }

  Future<void> _approveAuthority() async {
    final rid = _selected;
    final pid = _planId;
    final authority = _authority;
    if (rid == null || pid == null || authority == null) return;
    final latest = serverMap(authority['latest']);
    if (latest == null || serverText(latest, 'status') != 'PENDING') {
      setState(() => _actionError = 'لا صلاحية بيع معلقة — المالك يقدمها من تطبيقه');
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('اعتماد صلاحية بيع؟', style: TextStyle(fontWeight: FontWeight.w900)),
        content: const Text(
          'أقرّ المراجعة المستقلة لسياسات البيع (الشروط/الحقوق/التسوية/الاسترداد) — لا تفعيل مبيعات ولا كشف بيانات اعتماد.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('تراجع')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('أقرّ واعتمد')),
        ],
      ),
    );
    if (ok != true) return;
    if (_busy) return;
    setState(() {
      _busy = true;
      _actionError = null;
      _actionOk = null;
    });
    try {
      await api.wifiSaleAuthorityApprove(
        registrationId: rid,
        planId: pid,
        authorityId: serverText(latest, 'authorityId'),
        proposalHash: serverText(latest, 'proposalHash'),
      );
      if (!mounted) return;
      setState(() => _actionOk = 'اعتُمدت صلاحية البيع المستوردة (إقرار مستقل موثق)');
      await _readBoth();
    } catch (e) {
      if (mounted) setState(() => _actionError = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_registrations.isEmpty) return GovLoading('جارٍ جلب تسجيلات الشبكات المعتمدة…');
    return RefreshIndicator(
      onRefresh: _loadPlans,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          const GovOfflineNotice(),
          _Picker(
            label: 'شبكة معتمدة (${_registrations.length})',
            value: _selected,
            items: _registrations
                .map((r) => DropdownMenuItem(
                    value: serverText(r, 'id'),
                    child: Text('${serverText(r, 'companyName')} • ${serverText(r, 'city')}',
                        overflow: TextOverflow.ellipsis)))
                .toList(),
            onChanged: (v) {
              setState(() => _selected = v);
              _loadPlans();
            },
          ),
          if (_plans.isNotEmpty) ...[
            const SizedBox(height: 10),
            _Picker(
              label: 'الخطة (${_plans.length})',
              value: _planId,
              items: _plans
                  .map((p) => DropdownMenuItem(
                      value: serverText(p, 'id'),
                      child: Text(
                          '${serverText(p, 'name')} • ${serverMoney(p['price'])} ${serverText(p, 'currency')}',
                          overflow: TextOverflow.ellipsis)))
                  .toList(),
              onChanged: (v) => setState(() => _planId = v),
            ),
          ],
          const SizedBox(height: 12),
          ServerPrimaryButton(
            label: 'قراءة جاهزية الشراء وصلاحية البيع',
            icon: Icons.plagiarism_outlined,
            onPressed: _selected == null || _planId == null ? null : _readBoth,
          ),
          const SizedBox(height: 12),
          if (_loading) const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator())),
          if (_checkoutError != null) ServerNotice(message: 'جاهزية الشراء: $_checkoutError'),
          if (_checkout != null) _checkoutCard(context, _checkout!),
          if (_authorityError != null) ServerNotice(message: 'صلاحية البيع: $_authorityError'),
          if (_authority != null) _authorityCard(context, _authority!),
          if (_actionOk != null) ServerNotice(message: _actionOk!, error: false),
          if (_actionError != null) ServerNotice(message: _actionError!),
        ],
      ),
    );
  }

  Widget _checkoutCard(BuildContext context, Map<String, dynamic> c) {
    final plan = serverMap(c['plan']) ?? const <String, dynamic>{};
    final ledger = serverMap(c['ledgerEvidence']) ?? const <String, dynamic>{};
    final reservation = serverMap(c['reservationEvidence']) ?? const <String, dynamic>{};
    final blockers = (c['blockers'] as List?)?.whereType<String>().toList() ?? const <String>[];
    return ServerCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const ServerSectionHeader(title: 'جاهزية شراء الخطة', icon: Icons.shopping_cart_checkout_outlined),
          const SizedBox(height: 8),
          ServerInfoRow(label: 'الخطة', value: serverText(plan, 'id'), icon: Icons.wifi_outlined),
          ServerInfoRow(label: 'السعر', value: '${serverMoney(plan['price'])} ${serverText(plan, 'currency')}'),
          ServerInfoRow(
              label: 'الخطة سارية؟', value: serverBool(plan['current']) ? 'نعم' : 'لا'),
          ServerInfoRow(
              label: 'مخزون مؤهل',
              value: serverTextOf(plan['qualifiedPreparedStockCount']).isEmpty ? '—' : serverTextOf(plan['qualifiedPreparedStockCount'])),
          ServerInfoRow(label: 'الأدلة المحلية سارية؟', value: serverBool(c['localEvidenceCurrent']) ? 'نعم' : 'لا'),
          ServerInfoRow(label: 'النظام يعمل؟', value: serverBool(c['systemRunning']) ? 'نعم' : 'موقوف'),
          ServerInfoRow(label: 'دليل الدفتر', value: serverText(ledger, 'status')),
          ServerInfoRow(label: 'التزام مطابق؟', value: serverBool(ledger['liabilityMatches']) ? 'نعم' : 'لا'),
          ServerInfoRow(label: 'حجوزات على الجيب؟', value: serverBool(ledger['reservedBalanceZero']) ? 'لا' : 'نعم'),
          ServerInfoRow(label: 'دليل مصادر الحجز', value: serverText(reservation, 'status')),
          ServerInfoRow(label: 'قيود النطاق', value: serverTextOf(ledger['scopedLineCount'])),
          Text('البيع غير متاح للعملاء: تنفيذ الشراء وحجز الرموز وكشف البيانات غير مدمجة على الخادم',
              style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context), height: 1.4)),
          _blockersText(context, blockers),
        ],
      ),
    );
  }

  Widget _authorityCard(BuildContext context, Map<String, dynamic> a) {
    final latest = serverMap(a['latest']);
    final scope = serverMap(a['scope']);
    final policies = latest == null ? null : serverMap(latest['policies']);
    return ServerCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const ServerSectionHeader(title: 'صلاحية بيع الخطة المستوردة', icon: Icons.sell_outlined),
          const SizedBox(height: 8),
          ServerInfoRow(label: 'الصلاحية سارية؟', value: serverBool(a['authorityCurrent']) ? 'نعم' : 'لا'),
          if (scope != null) ServerInfoRow(label: 'الخطة/المراجعة', value: serverText(scope, 'planId')),
          if (latest == null)
            const ServerEmpty(
              title: 'لا صلاحية بيع مقدمة',
              sub: 'المالك يقدم السياسات الأربع بصماتها من تطبيقه أولاً',
              icon: Icons.sell_outlined,
            )
          else ...[
            ServerInfoRow(label: 'حالة الصلاحية', value: govStatusLabel(serverText(latest, 'status'))),
            ServerInfoRow(label: 'تقديم المالك', value: serverDate(latest['submittedAt'])),
            if (latest['approvedAt'] != null)
              ServerInfoRow(label: 'اعتماد الإدارة', value: serverDate(latest['approvedAt'])),
            ServerInfoRow(label: 'صلاحية حتى', value: serverDate(latest['validUntil'])),
            if (policies != null) ...[
              ServerInfoRow(label: 'بصمة الشروط', value: serverHashShort(policies['termsSha256'])),
              ServerInfoRow(label: 'بصمة حقوق البيع', value: serverHashShort(policies['salesRightsSha256'])),
              ServerInfoRow(label: 'بصمة التسوية', value: serverHashShort(policies['settlementPolicySha256'])),
              ServerInfoRow(label: 'بصمة الاسترداد', value: serverHashShort(policies['refundPolicySha256'])),
            ],
            if (serverText(latest, 'status') == 'PENDING') ...[
              const SizedBox(height: 10),
              ServerPrimaryButton(
                label: _busy ? 'جارٍ الاعتماد…' : 'اعتماد الصلاحية (إقرار مستقل)',
                icon: Icons.verified_outlined,
                onPressed: _busy ? null : _approveAuthority,
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _blockersText(BuildContext context, List<String> blockers) {
    if (blockers.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 6),
        Text('عراقيل (${blockers.length})',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: A2Z.warnOf(context))),
        ...blockers.map((b) => Text('• $b', style: TextStyle(fontSize: 10, color: A2Z.ink3Of(context)))),
      ],
    );
  }
}

// ============================================================
// تبويب 4: جاهزية مكاتب التوصيل — delivery-readiness + review
// ============================================================
class _DeliveryReadinessTab extends StatefulWidget {
  const _DeliveryReadinessTab();

  @override
  State<_DeliveryReadinessTab> createState() => _DeliveryReadinessTabState();
}

class _DeliveryReadinessTabState extends State<_DeliveryReadinessTab> {
  final api = AdminGovApi.instance;
  List<Map<String, dynamic>> _offices = [];
  String? _selected;
  Map<String, dynamic>? _view;
  String? _error;
  bool _loading = false;
  bool _busy = false;
  String? _actionError;
  String? _actionOk;
  GovOperation? _pending;
  final _noteCtrl = TextEditingController();
  bool _decisionApprove = true;

  @override
  void initState() {
    super.initState();
    _loadOffices();
  }

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadOffices() async {
    try {
      final res = await api.deliveryOffices();
      if (!mounted) return;
      setState(() => _offices = serverRows(res['offices']));
      final linked = _offices.where((o) => serverText(o, 'registrationId').isNotEmpty).toList();
      final first = linked.isEmpty ? null : serverText(linked.first, 'id');
      if (first != null && _selected == null) {
        _selected = first;
        _loadView();
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _loadView() async {
    final officeId = _selected;
    if (officeId == null) return;
    setState(() {
      _loading = true;
      _error = null;
      _actionError = null;
      _actionOk = null;
    });
    try {
      final res = await api.deliveryReadiness(officeId);
      if (!mounted) return;
      setState(() => _view = res);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _submitDecision() async {
    final view = _view;
    if (view == null) return;
    final review = serverMap(view['currentReview']);
    if (review == null) {
      setState(() => _actionError = 'لا طلب مراجعة معلق لهذا المكتب');
      return;
    }
    final note = _noteCtrl.text.trim();
    if (!_decisionApprove && note.isEmpty) {
      setState(() => _actionError = 'الرفض يتطلب سبباً مكتوباً');
      return;
    }
    if (_busy) return;
    final key = ApiClient.generateIdempotencyKey();
    final body = <String, dynamic>{
      'registrationId': serverText(view, 'registrationId'),
      'officeId': serverText(view, 'officeId'),
      'registrationReviewedAt': serverText(view, 'registrationReviewedAt'),
      'snapshotHash': serverText(view, 'snapshotHash'),
      'reviewId': serverText(review, 'id'),
      'expectedRevision': 1,
      'decision': _decisionApprove ? 'APPROVE' : 'REJECT',
      'note': _decisionApprove ? null : note,
    };
    setState(() {
      _busy = true;
      _actionError = null;
      _actionOk = null;
    });
    try {
      await api.deliveryReadinessReview(
        registrationId: body['registrationId'] as String,
        officeId: body['officeId'] as String,
        registrationReviewedAt: body['registrationReviewedAt'] as String,
        snapshotHash: body['snapshotHash'] as String,
        reviewId: body['reviewId'] as String,
        approve: _decisionApprove,
        note: _decisionApprove ? null : note,
        key: key,
      );
      if (!mounted) return;
      setState(() => _actionOk = _decisionApprove ? 'اعتُمدت جاهزية المكتب' : 'رُفض طلب الجاهزية بالسبب الموثق');
      _noteCtrl.clear();
      await _loadView();
    } catch (e) {
      if (mounted) {
        final uncertain = e is ApiException && e.statusCode == null;
        setState(() {
          if (uncertain) {
            _pending = api.trackFailedOperation(
                key: key,
                action: 'delivery-readiness-review',
                body: body,
                statusPath: AdminGovPaths.deliveryReadinessOpStatus,
                label: 'قرار جاهزية التوصيل — النتيجة غير مؤكدة');
          }
          _actionError = e.toString();
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_offices.isEmpty && _error != null) {
      return ListView(padding: const EdgeInsets.all(16), children: [GovErrorCard(message: _error!, onRetry: _loadOffices)]);
    }
    if (_offices.isEmpty) return GovLoading('جارٍ جلب مكاتب التوصيل…');
    return RefreshIndicator(
      onRefresh: _loadView,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          const GovOfflineNotice(),
          _Picker(
            label: 'مكتب توصيل (${_offices.length})',
            value: _selected,
            items: _offices
                .map((o) => DropdownMenuItem(
                    value: serverText(o, 'id'),
                    child: Text('${serverText(o, 'name')} • ${serverText(o, 'city')}',
                        overflow: TextOverflow.ellipsis)))
                .toList(),
            onChanged: (v) {
              setState(() => _selected = v);
              _loadView();
            },
          ),
          const SizedBox(height: 12),
          if (_loading) const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator())),
          if (!_loading && _error != null) GovErrorCard(message: _error!, onRetry: _loadView),
          if (!_loading && _view != null) ..._viewCards(context, _view!),
          if (_pending != null) ...[
            const SizedBox(height: 12),
            GovOpStatusBanner(
              operation: _pending!,
              poller: api.deliveryReadinessOpStatus,
              onCompleted: (_) {
                if (mounted) {
                  setState(() {
                    _pending = null;
                    _actionOk = 'اكتمل قرار الجاهزية على الخادم';
                  });
                  _loadView();
                }
              },
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _viewCards(BuildContext context, Map<String, dynamic> view) {
    final snapshot = serverMap(view['snapshot']) ?? const <String, dynamic>{};
    final zones = serverRows(snapshot['zones']);
    final roster = serverRows(snapshot['roster']);
    final blockers = (view['blockers'] as List?)?.whereType<String>().toList() ?? const <String>[];
    final review = serverMap(view['currentReview']);
    final reviewAvailable = serverBool(view['reviewAvailable']);
    return [
      ServerCard(
        child: Column(
          children: [
            ServerInfoRow(label: 'المكتب', value: serverText(view, 'officeId'), icon: Icons.local_shipping_outlined),
            ServerInfoRow(label: 'الشركة', value: serverText(snapshot, 'companyName')),
            ServerInfoRow(label: 'العملة', value: serverText(snapshot, 'currency')),
            ServerInfoRow(label: 'أجرة المكتب', value: serverMoney(snapshot['officeFee'])),
            ServerInfoRow(label: 'مناطق التغطية المفعلة', value: '${zones.length}'),
            ServerInfoRow(
                label: 'السائقون المجندون',
                value: '${roster.where((r) => serverBool(r['effectiveDraftAvailability'])).length} متاح / ${roster.length}'),
            ServerInfoRow(
                label: 'التهيئة مكتملة؟',
                value: serverBool(view['configurationReady']) ? 'نعم' : 'لا — عوائق موثقة',
                valueColor: serverBool(view['configurationReady']) ? A2Z.okOf(context) : A2Z.warnOf(context)),
            ServerInfoRow(label: 'بصمة اللقطة', value: serverHashShort(view['snapshotHash'])),
          ],
        ),
      ),
      if (blockers.isNotEmpty)
        ServerCard(
          color: A2Z.warnSoftOf(context),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('عراقيل الجاهزية (${blockers.length})',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: A2Z.warnOf(context))),
              ...blockers.map((b) => Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text('• $b', style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context), height: 1.4)),
                  )),
            ],
          ),
        ),
      const SizedBox(height: 12),
      const ServerSectionHeader(title: 'طلب المراجعة الساري', icon: Icons.rate_review_outlined),
      const SizedBox(height: 10),
      if (review == null)
        const ServerEmpty(
          title: 'لا طلب مراجعة معلق',
          sub: 'مالك الشركة يرسل لقطة الجاهزية من تطبيقه أولاً',
          icon: Icons.rate_review_outlined,
        )
      else
        ServerCard(
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text('مراجعة ${serverDate(review['submittedAt'])}',
                        style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context))),
                  ),
                  GovStateChip(status: serverText(review, 'status')),
                ],
              ),
              const SizedBox(height: 5),
              ServerInfoRow(
                  label: 'سارية حالياً؟',
                  value: serverBool(review['current']) ? 'نعم' : 'لا — لقطة أقدم'),
              if (serverText(review, 'reviewNote').isNotEmpty)
                ServerInfoRow(label: 'ملاحظة القرار', value: serverText(review, 'reviewNote')),
              if (review['reviewedAt'] != null)
                ServerInfoRow(label: 'قرار الإدارة', value: serverDate(review['reviewedAt'])),
            ],
          ),
        ),
      const SizedBox(height: 12),
      ServerCard(
        child: Column(
          children: [
            Text('قرار مراجعة الجاهزية',
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5, color: A2Z.inkOf(context))),
            const SizedBox(height: 8),
            if (!reviewAvailable)
              Text(
                review != null && serverText(review, 'status') == 'PENDING'
                    ? 'اللقطة لم تعد سارية — ينتظر لقطة محدثة من المالك'
                    : 'لا قرار متاح الآن — يُعرض السجل فقط',
                style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context)),
              )
            else ...[
              _DecisionChips(
                approve: _decisionApprove,
                approveLabel: 'اعتماد اللقطة السارية',
                rejectLabel: 'رفض بسبب موثق',
                onChange: (v) => setState(() => _decisionApprove = v),
              ),
              if (!_decisionApprove)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: TextField(
                    controller: _noteCtrl,
                    maxLines: 2,
                    decoration: InputDecoration(
                      labelText: 'سبب الرفض (مطلوب)',
                      filled: true,
                      fillColor: A2Z.softBgOf(context),
                      isDense: true,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                    ),
                  ),
                ),
              const SizedBox(height: 10),
              ServerPrimaryButton(
                label: _busy ? 'جارٍ الإرسال…' : 'إرسال قرار الجاهزية (delivery-readiness-review)',
                icon: Icons.gavel_rounded,
                onPressed: _busy ? null : _submitDecision,
              ),
            ],
            if (_actionOk != null) ...[
              const SizedBox(height: 8),
              ServerNotice(message: _actionOk!, error: false),
            ],
            if (_actionError != null) ...[
              const SizedBox(height: 8),
              ServerNotice(message: _actionError!),
            ],
          ],
        ),
      ),
    ];
  }
}
