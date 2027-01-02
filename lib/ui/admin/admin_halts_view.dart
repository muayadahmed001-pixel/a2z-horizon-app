// ============================================================
// A2Z HORIZON — حوكمة التوقفات الخادمية
// المصدر: GET /admin/halts + GET /admin/halt-review?haltId=
// + POST /admin/resolve-halt (الخادم يرفض التحرير دون إثبات مستقل
// — 409 مقصود: اعرض سياسة التحرير كما يقررها الخادم)
// ============================================================
import 'package:flutter/material.dart';
import '../../core/theme.dart';
import '../../data/api/admin_gov_api.dart';
import '../common/server_ui_kit.dart';
import 'admin_gov_shared.dart';

class AdminHaltsView extends StatefulWidget {
  const AdminHaltsView({super.key});

  @override
  State<AdminHaltsView> createState() => _AdminHaltsViewState();
}

class _AdminHaltsViewState extends State<AdminHaltsView> {
  final api = AdminGovApi.instance;
  List<Map<String, dynamic>> _halts = [];
  Map<String, dynamic>? _release;
  String? _error;
  bool _loading = true;
  int _activeCount = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _halts.isEmpty;
      _error = null;
    });
    try {
      final res = await api.halts();
      if (!mounted) return;
      setState(() {
        _halts = serverRows(res['halts']);
        _activeCount = serverInt(res['activeCount']);
        _release = serverMap(res['release']);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return GovPage(
      title: 'حوكمة التوقفات',
      actions: [
        IconButton(icon: const Icon(Icons.refresh_rounded), tooltip: 'تحديث', onPressed: _load),
      ],
      body: Builder(builder: (context) {
        if (_loading && _halts.isEmpty) return GovLoading('جارٍ جلب سجل التوقفات…');
        if (_error != null && _halts.isEmpty) {
          return ListView(padding: const EdgeInsets.all(16), children: [GovErrorCard(message: _error!, onRetry: _load)]);
        }
        final release = _release ?? const <String, dynamic>{};
        final reasons = (release['reasonCodes'] as List?)?.whereType<String>().toList() ?? const <String>[];
        return RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              const GovOfflineNotice(),
              ServerNotice(
                message: _activeCount > 0
                    ? 'توقفات نشطة: $_activeCount — العمليات المالية موقوفة لحماية الأصول'
                    : 'لا توقفات نشطة — النظام يعمل',
                error: _activeCount > 0,
              ),
              GovKpiGrid(cards: [
                GovKpiCard(
                    label: 'توقفات نشطة',
                    value: '$_activeCount',
                    icon: Icons.flash_on_rounded,
                    accent: _activeCount > 0 ? A2Z.destructiveOf(context) : A2Z.okOf(context)),
                GovKpiCard(
                    label: 'إجمالي السجل (حتى 50)',
                    value: '${_halts.length}',
                    icon: Icons.history_rounded,
                    sub: 'المصدر: ${_halts.isEmpty ? '—' : 'الخادم'}'),
              ]),
              const SizedBox(height: 14),
              // سياسة تحرير التوقف كما يحددها الخادم (release policy)
              ServerCard(
                color: A2Z.warnSoftOf(context),
                borderColor: A2Z.warnOf(context).withValues(alpha: 0.4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.policy_outlined, size: 16, color: A2Z.warnOf(context)),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text('سياسة رفع التوقف',
                              style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5, color: A2Z.inkOf(context))),
                        ),
                        GovStateChip(status: serverBool(release['available']) ? 'APPROVED' : 'UNAVAILABLE'),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ServerInfoRow(
                        label: 'توثيق أدلة بنكية خارجية',
                        value: serverBool(release['externalEvidenceVerified']) ? 'موثق' : 'غير متاح'),
                    ServerInfoRow(
                        label: 'موافقة تحرير مستقلة',
                        value: serverBool(release['independentApprovalVerified']) ? 'موثقة' : 'غير متاحة'),
                    if (reasons.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      ...reasons.map(
                        (r) => Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: Text('• $r',
                              style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context), height: 1.4)),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),
              const ServerSectionHeader(title: 'سجل التوقفات', icon: Icons.list_alt_outlined),
              const SizedBox(height: 10),
              if (_halts.isEmpty)
                const ServerEmpty(
                  title: 'لا حالات توقف مسجلة',
                  sub: 'لم يتفعّل قاطع الدائرة المحاسبي حتى الآن',
                  icon: Icons.flash_off_outlined,
                )
              else
                ..._halts.map((h) => ServerCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                serverBool(h['isResolved']) ? Icons.check_circle_rounded : Icons.flash_on_rounded,
                                size: 16,
                                color: serverBool(h['isResolved']) ? A2Z.okOf(context) : A2Z.destructiveOf(context),
                              ),
                              const SizedBox(width: 7),
                              Expanded(
                                child: Text(serverText(h, 'checkName'),
                                    style: TextStyle(
                                        fontWeight: FontWeight.w900, fontSize: 12.5, color: A2Z.inkOf(context))),
                              ),
                              GovStateChip(status: serverBool(h['isResolved']) ? 'APPROVED' : 'FAIL'),
                            ],
                          ),
                          const SizedBox(height: 5),
                          Text(serverText(h, 'details'),
                              style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context), height: 1.4)),
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 10,
                            children: [
                              Text('توقف: ${serverDate(h['createdAt'])}',
                                  style: TextStyle(fontSize: 10, color: A2Z.ink3Of(context))),
                              if (serverBool(h['isResolved']))
                                Text('حُل: ${serverDate(h['resolvedAt'])} — ${serverText(h, 'resolvedBy')}',
                                    style: TextStyle(fontSize: 10, color: A2Z.ink3Of(context))),
                            ],
                          ),
                          const SizedBox(height: 8),
                          ServerSecondaryButton(
                            label: 'مراجعة الدليل المحاسبي',
                            icon: Icons.plagiarism_outlined,
                            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                                builder: (_) => _HaltReviewPage(
                                    haltId: serverText(h, 'id'), checkName: serverText(h, 'checkName')))),
                          ),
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
// صفحة مراجعة توقف — GET /admin/halt-review?haltId=
// فحوص القيود + ميزان العملات + آخر تسوية داخلية + محاولة الحل
// ============================================================
class _HaltReviewPage extends StatefulWidget {
  final String haltId;
  final String checkName;
  const _HaltReviewPage({required this.haltId, required this.checkName});

  @override
  State<_HaltReviewPage> createState() => _HaltReviewPageState();
}

class _HaltReviewPageState extends State<_HaltReviewPage> {
  final api = AdminGovApi.instance;
  Map<String, dynamic>? _data;
  String? _error;
  bool _loading = true;
  bool _busy = false;
  String? _actionError;
  final _reasonCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _reasonCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _data == null;
      _error = null;
    });
    try {
      final res = await api.haltReview(widget.haltId);
      if (!mounted) return;
      setState(() => _data = res);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _attemptResolve() async {
    final reason = _reasonCtrl.text.trim();
    if (reason.length < 10) {
      setState(() => _actionError = 'سبب المراجعة مطلوب من 10 إلى 500 حرفاً (سياسة الخادم)');
      return;
    }
    if (_busy) return;
    setState(() {
      _busy = true;
      _actionError = null;
    });
    try {
      // الخادم يرفض التحرير عمداً دون إثبات خارجي مستقل — نعرض رفضه بصراحة
      await api.resolveHalt(haltId: widget.haltId, reason: reason);
      if (!mounted) return;
      setState(() => _actionError = 'تمت معالجة التوقف — حدّث السجل');
      await _load();
    } catch (e) {
      if (mounted) setState(() => _actionError = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ServerPage(
      title: 'مراجعة: ${widget.checkName}',
      actions: [IconButton(icon: const Icon(Icons.refresh_rounded), tooltip: 'تحديث', onPressed: _load)],
      body: Builder(builder: (context) {
        if (_loading && _data == null) return GovLoading('جارٍ قراءة الدليل المحاسبي…');
        if (_error != null && _data == null) {
          return ListView(padding: const EdgeInsets.all(16), children: [GovErrorCard(message: _error!, onRetry: _load)]);
        }
        if (_data == null) return const SizedBox.shrink();
        final halt = serverMap(_data!['halt']) ?? const <String, dynamic>{};
        final checks = serverRows(_data!['checks']);
        final trial = serverRows(_data!['trial']);
        final recon = serverMap(_data!['latestInternalReconciliation']);
        return RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              ServerNotice(
                message: serverBool(halt['isResolved'])
                    ? 'هذا التوقف مغلق — العرض للسجل فقط'
                    : 'التوقف نشط: تُعرض الأدلة الدفترية الداخلية — ليست إثبات حيازة خارجية للتربح',
                error: !serverBool(halt['isResolved']),
              ),
              ServerCard(
                child: Column(
                  children: [
                    ServerInfoRow(label: 'الفحص', value: serverText(halt, 'checkName')),
                    ServerInfoRow(label: 'التفاصيل', value: serverText(halt, 'details')),
                    ServerInfoRow(label: 'توقف عند', value: serverDate(halt['createdAt'])),
                    if (serverBool(halt['isResolved']))
                      ServerInfoRow(label: 'حُل', value: '${serverDate(halt['resolvedAt'])} — ${serverText(halt, 'resolvedBy')}'),
                    ServerInfoRow(label: 'لحظة القراءة', value: serverDate(_data!['snapshotAt'])),
                    if (recon != null) ...[
                      ServerInfoRow(
                          label: 'آخر تسوية داخلية',
                          value: '${serverBool(recon['allPassed']) ? 'ناجحة' : 'بفحوص فاشلة'} • ${serverDate(recon['createdAt'])}'),
                    ] else
                      const ServerInfoRow(label: 'آخر تسوية داخلية', value: 'لا تسوية بعد التوقف'),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              const ServerSectionHeader(title: 'فحوص الدليل الدفتري', icon: Icons.rule_outlined),
              const SizedBox(height: 10),
              if (checks.isEmpty)
                const ServerEmpty(title: 'لا فحوص متاحة', icon: Icons.rule_outlined)
              else
                ...checks.map((c) => ServerCard(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          GovStateChip(status: serverText(c, 'state')),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(serverText(c, 'key'),
                                    style: TextStyle(
                                        fontWeight: FontWeight.w900, fontSize: 12, color: A2Z.inkOf(context))),
                                const SizedBox(height: 3),
                                Text(serverText(c, 'details'),
                                    style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context), height: 1.4)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    )),
              const SizedBox(height: 12),
              const ServerSectionHeader(title: 'ميزان المراجعة لكل عملة', icon: Icons.balance_outlined),
              const SizedBox(height: 10),
              if (trial.isEmpty)
                const ServerEmpty(title: 'لا قيود دفترية للفحص', icon: Icons.balance_outlined)
              else
                ServerCard(
                  padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 10),
                  child: Column(
                    children: [
                      _trialHeader(),
                      ...trial.map((t) => Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                            child: Row(
                              children: [
                                Expanded(
                                    child: Text(serverText(t, 'currency'),
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900))),
                                Expanded(
                                    child: Text(serverMoney(t['debit']),
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800))),
                                Expanded(
                                    child: Text(serverMoney(t['credit']),
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800))),
                                Expanded(
                                    child: Text(serverMoney(t['difference']),
                                        textAlign: TextAlign.center,
                                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800))),
                              ],
                            ),
                          )),
                    ],
                  ),
                ),
              const SizedBox(height: 14),
              const ServerSectionHeader(title: 'محاولة معالجة التوقف', icon: Icons.build_outlined),
              const SizedBox(height: 10),
              ServerCard(
                child: Column(
                  children: [
                    Text(
                      'إرسال سبب مراجعة موثق (10–500 حرفاً) — الخادم يقيّد رفع التوقف دون إثبات بنكي خارجي وموافقة مستقلة موثقة',
                      style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context), height: 1.5),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _reasonCtrl,
                      maxLines: 3,
                      maxLength: 500,
                      decoration: InputDecoration(
                        labelText: 'سبب المراجعة',
                        filled: true,
                        fillColor: A2Z.softBgOf(context),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                      ),
                    ),
                    const SizedBox(height: 10),
                    ServerPrimaryButton(
                      label: _busy ? 'جارٍ الإرسال…' : 'إرسال طلب المعالجة',
                      icon: Icons.send_rounded,
                      onPressed: _busy ? null : _attemptResolve,
                    ),
                    if (_actionError != null) ...[
                      const SizedBox(height: 8),
                      ServerNotice(message: _actionError!),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      }),
    );
  }

  Widget _trialHeader() => Container(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        decoration: BoxDecoration(color: A2Z.softBgOf(context), borderRadius: BorderRadius.circular(8)),
        child: const Row(
          children: [
            Expanded(
                child: Text('العملة',
                    textAlign: TextAlign.center, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900))),
            Expanded(
                child: Text('مدين',
                    textAlign: TextAlign.center, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900))),
            Expanded(
                child: Text('دائن',
                    textAlign: TextAlign.center, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900))),
            Expanded(
                child: Text('الفرق',
                    textAlign: TextAlign.center, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900))),
          ],
        ),
      );
}
