// ============================================================
// A2Z HORIZON — طلبات إغلاق الحسابات (مراجعة الالتزامات — خادم)
// المصدر: GET /admin/account-closure-requests (+cursor ترقيم)
// + GET /admin/account-closure-detail?requestId=
// قراءة فقط: مراجعة الالتزامات المعلقة — لا حذف حسابات.
// ============================================================
import 'package:flutter/material.dart';
import '../../core/theme.dart';
import '../../data/api/admin_gov_api.dart';
import '../common/server_ui_kit.dart';
import 'admin_gov_shared.dart';

class AdminAccountClosureView extends StatefulWidget {
  const AdminAccountClosureView({super.key});

  @override
  State<AdminAccountClosureView> createState() => _AdminAccountClosureViewState();
}

class _AdminAccountClosureViewState extends State<AdminAccountClosureView> {
  final api = AdminGovApi.instance;
  List<Map<String, dynamic>> _requests = [];
  String? _nextCursor;
  String? _error;
  bool _loading = true;
  bool _loadingMore = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _requests.isEmpty;
      _error = null;
    });
    try {
      final res = await api.closureRequests();
      if (!mounted) return;
      setState(() {
        _requests = serverRows(res['requests']);
        _nextCursor = res['nextCursor']?.toString();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadMore() async {
    final cursor = _nextCursor;
    if (cursor == null || cursor.isEmpty || _loadingMore) return;
    setState(() => _loadingMore = true);
    try {
      final res = await api.closureRequests(cursor: cursor);
      if (!mounted) return;
      setState(() {
        _requests.addAll(serverRows(res['requests']));
        _nextCursor = res['nextCursor']?.toString();
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return GovPage(
      title: 'طلبات إغلاق الحسابات',
      actions: [
        IconButton(icon: const Icon(Icons.refresh_rounded), tooltip: 'تحديث', onPressed: _load),
      ],
      body: Builder(builder: (context) {
        if (_loading && _requests.isEmpty) return GovLoading('جارٍ جلب طلبات الإغلاق…');
        if (_error != null && _requests.isEmpty) {
          return ListView(padding: const EdgeInsets.all(16), children: [GovErrorCard(message: _error!, onRetry: _load)]);
        }
        return RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              const GovOfflineNotice(),
              ServerNotice(
                message: 'قائمة مراجعة فقط: الطلبات تبقى للتحليل اليدوي — الحسابات لا تُحذف والسجلات المالية محفوظة دائماً',
                error: false,
              ),
              GovKpiGrid(cards: [
                GovKpiCard(
                    label: 'طلبات بانتظار المراجعة',
                    value: '${_requests.length}',
                    icon: Icons.pending_actions_outlined,
                    accent: A2Z.warnOf(context)),
                GovKpiCard(
                    label: 'طلبات بعراقيل موثقة',
                    value: '${_requests.where((r) => _blockers(r).isNotEmpty).length}',
                    icon: Icons.fact_check_outlined,
                    accent: A2Z.primaryOf(context)),
              ]),
              const SizedBox(height: 14),
              const ServerSectionHeader(title: 'الطلبات (الأحدث أولاً)', icon: Icons.list_alt_outlined),
              const SizedBox(height: 10),
              if (_requests.isEmpty)
                const ServerEmpty(
                  title: 'لا طلبات إغلاق بانتظار المراجعة',
                  sub: 'لم يطلب أي عميل إغلاق حسابه حتى الآن',
                  icon: Icons.account_circle_outlined,
                )
              else
                ..._requests.map((r) => _requestCard(context, r)),
              if (_nextCursor != null && _nextCursor!.isNotEmpty)
                ServerSecondaryButton(
                  label: _loadingMore ? 'جارٍ تحميل المزيد…' : 'تحميل المزيد من الطلبات',
                  icon: Icons.expand_more_rounded,
                  onPressed: _loadingMore ? null : _loadMore,
                ),
            ],
          ),
        );
      }),
    );
  }

  List<Map<String, dynamic>> _blockers(Map<String, dynamic> request) {
    final scan = serverMap(request['submittedObligations']);
    if (scan == null) return const <Map<String, dynamic>>[];
    return serverRows(scan['blockers']);
  }

  Widget _requestCard(BuildContext context, Map<String, dynamic> r) {
    final blockers = _blockers(r);
    final reasons = (r['reasonCodes'] as List?)?.whereType<String>().toList() ?? const <String>[];
    return ServerCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.person_remove_outlined, size: 16, color: A2Z.warnOf(context)),
              const SizedBox(width: 7),
              Expanded(
                child: Text('#${serverText(r, 'sequence')} — طلب إغلاق',
                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.inkOf(context))),
              ),
              GovStateChip(status: serverText(r, 'status')),
            ],
          ),
          const SizedBox(height: 6),
          ServerInfoRow(label: 'مستخدم الطلب', value: serverText(r, 'userId'), icon: Icons.badge_outlined),
          ServerInfoRow(label: 'تقديم الطلب', value: serverDate(r['submittedAt'])),
          if (reasons.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Wrap(
                spacing: 6,
                runSpacing: 4,
                children: reasons.map((x) => _reasonChip(context, x)).toList(),
              ),
            ),
          if (blockers.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'عراقيل موثقة: ${blockers.length}',
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, color: A2Z.warnOf(context)),
            ),
            const SizedBox(height: 4),
            ...blockers.take(6).map((b) => ServerInfoRow(
                  label: serverText(b, 'code'),
                  value: '×${serverTextOf(b['count'])}',
                  icon: Icons.report_outlined,
                )),
          ],
          const SizedBox(height: 10),
          ServerPrimaryButton(
            label: 'فتح تفاصيل المراجعة',
            icon: Icons.plagiarism_outlined,
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => _ClosureDetailPage(requestId: serverText(r, 'id'), sequence: serverText(r, 'sequence')))),
          ),
        ],
      ),
    );
  }

  Widget _reasonChip(BuildContext context, String code) {
    const labels = {
      'NO_NEED': 'لا حاجة',
      'BAD_EXPERIENCE': 'تجربة سيئة',
      'PRIVACY': 'الخصوصية',
      'FEES_HIGH': 'رسوم مرتفعة',
      'SERVICES_MISSING': 'خدمات ناقصة',
      'DUPLICATE_ACCOUNT': 'حساب مكرر',
      'SWITCHED_APP': 'انتقل لتطبيق آخر',
      'OTHER': 'أخرى',
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: A2Z.softBgOf(context),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: A2Z.lineOf(context)),
      ),
      child: Text(labels[code] ?? code,
          style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: A2Z.inkOf(context))),
    );
  }
}

// ============================================================
// صفحة تفاصيل طلب إغلاق — GET /admin/account-closure-detail
// ============================================================
class _ClosureDetailPage extends StatefulWidget {
  final String requestId;
  final String sequence;
  const _ClosureDetailPage({required this.requestId, required this.sequence});

  @override
  State<_ClosureDetailPage> createState() => _ClosureDetailPageState();
}

class _ClosureDetailPageState extends State<_ClosureDetailPage> {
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
      final res = await api.closureDetail(widget.requestId);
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
      title: 'مراجعة طلب #${widget.sequence}',
      actions: [IconButton(icon: const Icon(Icons.refresh_rounded), tooltip: 'تحديث', onPressed: _load)],
      body: Builder(builder: (context) {
        if (_loading && _data == null) return GovLoading('جارٍ فحص الالتزامات الحالية…');
        if (_error != null && _data == null) {
          return ListView(padding: const EdgeInsets.all(16), children: [GovErrorCard(message: _error!, onRetry: _load)]);
        }
        if (_data == null) return const SizedBox.shrink();
        final request = serverMap(_data!['request']) ?? const <String, dynamic>{};
        final scan = serverMap(_data!['currentObligations']) ?? const <String, dynamic>{};
        final blockers = serverRows(scan['blockers']);
        final unavailable = (scan['unavailableChecks'] as List?)?.whereType<String>().toList() ?? const <String>[];
        final scanComplete = serverBool(scan['scanComplete']);
        return RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              ServerNotice(
                message: scanComplete
                    ? 'فحص الالتزامات اكتمل — هذه قراءة فقط لمراجعة القرار اليدوي'
                    : 'فحص الالتزامات غير مكتمل (${unavailable.length} مصادر بيانات لم تستجب) — راجع يدوياً قبل أي قرار',
                error: !scanComplete,
              ),
              ServerCard(
                child: Column(
                  children: [
                    ServerInfoRow(label: 'رقم الطلب', value: '#${serverText(request, 'sequence')}'),
                    ServerInfoRow(label: 'مستخدم الطلب', value: serverText(request, 'userId')),
                    ServerInfoRow(label: 'الحالة', value: govStatusLabel(serverText(request, 'status'))),
                    ServerInfoRow(label: 'المراجعة', value: 'إصدار ${serverText(request, 'revision')}'),
                    ServerInfoRow(label: 'تقديم الطلب', value: serverDate(request['submittedAt'])),
                    if (request['cancelledAt'] != null)
                      ServerInfoRow(label: 'إلغاء العميل', value: serverDate(request['cancelledAt'])),
                    ServerInfoRow(label: 'لحظة الفحص', value: serverDate(scan['checkedAt'])),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              const ServerSectionHeader(title: 'الالتزامات غير المنتهية الآن', icon: Icons.rule_outlined),
              const SizedBox(height: 10),
              if (blockers.isEmpty)
                const ServerEmpty(
                  title: 'لا التزامات معلقة مرصودة الآن',
                  sub: 'لم يرصد الفحص أي عائق — تبقى المراجعة اليدوية إلزامية',
                  icon: Icons.verified_outlined,
                )
              else
                ...blockers.map((b) => ServerCard(
                      child: ServerInfoRow(
                        label: serverText(b, 'code'),
                        value: '×${serverTextOf(b['count'])}',
                        icon: Icons.report_outlined,
                      ),
                    )),
              if (unavailable.isNotEmpty) ...[
                const SizedBox(height: 10),
                ServerSectionHeader(title: 'مصادر لم تكتمل (${unavailable.length})', icon: Icons.cloud_off_outlined),
                const SizedBox(height: 8),
                ...unavailable.map((u) => ServerInfoRow(
                      label: u,
                      value: 'غير متاح',
                      icon: Icons.warning_amber_outlined,
                    )),
              ],
            ],
          ),
        );
      }),
    );
  }
}
