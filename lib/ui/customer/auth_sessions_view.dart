// ============================================================
// A2Z HORIZON — الجلسات والأمان وإدارة الحساب (auth الخادمية)
// الجلسات النشطة وإنهاؤها، إصدار رمز تحقق جديد، اسم العرض
// والخصوصية والمعرّف البديل، وطلب إغلاق الحساب (مراجعة بشرية).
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

class AuthSessionsView extends StatefulWidget {
  const AuthSessionsView({super.key});

  @override
  State<AuthSessionsView> createState() => _AuthSessionsViewState();
}

class _AuthSessionsViewState extends State<AuthSessionsView> {
  bool loading = true, busy = false;
  String? error;

  List<Map<String, dynamic>> sessions = [];
  Map<String, dynamic>? privacy, closure;

  // إصدار رمز تحقق جديد
  final otpPhoneCtrl = TextEditingController();
  final otpPassCtrl = TextEditingController();
  Map<String, dynamic>? otpResult;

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
    otpPhoneCtrl.dispose();
    otpPassCtrl.dispose();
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
        final s = await CustomerFinApi.authSessions();
        final p = await CustomerFinApi.profilePrivacy();
        final c = await CustomerFinApi.accountClosure();
        if (!mounted) return;
        setState(() {
          sessions = serverRows(s['sessions']);
          privacy = p;
          closure = c;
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
      final st = await CustomerFinApi.profileOperationStatus(_watchKey!);
      if (!mounted) return;
      setState(() => _watchStatus = st);
      if (st['found'] == true) _watchTimer?.cancel();
    } catch (_) {}
  }

  Future<void> revoke(String sessionId) => run(() async {
        await CustomerFinApi.authRevokeSession(sessionId);
        await load();
      });

  Future<void> otpReissue() => run(() async {
        if (otpPhoneCtrl.text.trim().isEmpty || otpPassCtrl.text.isEmpty) {
          throw 'أدخل رقم الهاتف وكلمة المرور';
        }
        final res = await CustomerFinApi.otpReissue(
            phone: otpPhoneCtrl.text.trim(), password: otpPassCtrl.text);
        if (!mounted) return;
        setState(() => otpResult = res);
      });

  Future<void> aliasAction(String action) => run(() async {
        final revision = (privacy?['privacyRevision'] as num?)?.toInt() ?? 0;
        final key = ApiClient.generateIdempotencyKey();
        try {
          await CustomerFinApi.profileAliasUpdate(
              expectedRevision: revision, action: action, idempotencyKey: key);
        } on ApiException catch (e) {
          if (e.statusCode == null) _watchOp(key);
          rethrow;
        }
        _watchOp(key);
        await load();
      });

  Future<void> closureRequest(List<String> reasons) => run(() async {
        final latest = closure?['latestRequest'] is Map
            ? Map<String, dynamic>.from(closure!['latestRequest'])
            : null;
        final key = ApiClient.generateIdempotencyKey();
        try {
          await CustomerFinApi.accountClosureRequest(
            expectedPreviousRequestId: latest == null ? null : serverText(latest, 'id'),
            reasonCodes: reasons,
            idempotencyKey: key,
          );
        } on ApiException catch (e) {
          if (e.statusCode == null) _watchOp(key);
          rethrow;
        }
        _watchOp(key);
        await load();
      });

  Future<void> closureCancel() => run(() async {
        final latest = closure?['latestRequest'] is Map
            ? Map<String, dynamic>.from(closure!['latestRequest'])
            : null;
        if (latest == null) throw 'لا يوجد طلب إغلاق معلق';
        final key = ApiClient.generateIdempotencyKey();
        try {
          await CustomerFinApi.accountClosureCancel(
              requestId: serverText(latest, 'id'), idempotencyKey: key);
        } on ApiException catch (e) {
          if (e.statusCode == null) _watchOp(key);
          rethrow;
        }
        _watchOp(key);
        await load();
      });

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    if (!app.hasServerSession) {
      return ServerPage(
        title: 'الجلسات والأمان',
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: const [
            ServerNotice(
                message: 'إدارة الجلسات تعمل بجلسة خادم متصلة — سجّل الدخول بحسابك ثم افتحها من جديد.',
                error: false),
            ServerEmpty(title: 'لا توجد جلسة خادم نشطة', icon: Icons.cloud_off_outlined),
          ],
        ),
      );
    }
    return DefaultTabController(
      length: 3,
      child: ServerPage(
        title: 'الجلسات والأمان',
        body: Column(
          children: [
            const TabBar(
              tabs: [
                Tab(icon: Icon(Icons.devices_outlined), text: 'الجلسات'),
                Tab(icon: Icon(Icons.badge_outlined), text: 'الخصوصية والمعرّف'),
                Tab(icon: Icon(Icons.logout_outlined), text: 'إغلاق الحساب'),
              ],
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: load,
                child: loading
                    ? const Center(child: CircularProgressIndicator())
                    : TabBarView(
                        children: [
                          _sessionsTab(context),
                          _privacyTab(context),
                          _closureTab(context),
                        ],
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sessionsTab(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const ServerSectionHeader(
            title: 'جلساتي النشطة',
            icon: Icons.devices_outlined,
            subtitle: 'إنهاء أي جلسة غير معروفة لك فوراً — إنهاء الجلسة الحالية يسجل خروجك'),
        const SizedBox(height: 12),
        if (error != null) ServerNotice(message: error!),
        if (_watchKey != null) _opBanner(context),
        if (sessions.isEmpty && !loading) const ServerEmpty(title: 'لا توجد جلسات نشطة', icon: Icons.devices_outlined),
        for (final s in sessions)
          ServerCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(s['current'] == true ? Icons.smartphone_rounded : Icons.devices_other_outlined,
                        size: 20, color: A2Z.primaryOf(context)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(s['current'] == true ? 'الجلسة الحالية' : 'جلسة أخرى',
                          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5, color: A2Z.inkOf(context))),
                    ),
                    IconButton(
                      tooltip: 'إنهاء الجلسة',
                      onPressed: busy ? null : () => revoke(serverText(s, 'id')),
                      icon: const Icon(Icons.power_settings_new_outlined),
                    ),
                  ],
                ),
                ServerInfoRow(label: 'المعرّف', value: serverText(s, 'id'), icon: Icons.badge_outlined),
                ServerInfoRow(label: 'بدأت', value: serverDate(serverText(s, 'createdAt')), icon: Icons.schedule_outlined),
                ServerInfoRow(label: 'تنتهي', value: serverDate(serverText(s, 'expiresAt')), icon: Icons.event_outlined),
              ],
            ),
          ),
        const SizedBox(height: 12),
        const ServerSectionHeader(
            title: 'إصدار رمز تحقق جديد',
            icon: Icons.sms_outlined,
            subtitle: 'يحتاج رقم هاتفك وكلمة مرورك — لا تُنشأ جلسة جديدة'),
        const SizedBox(height: 8),
        ServerCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: otpPhoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(
                  labelText: 'رقم الهاتف',
                  prefixIcon: const Icon(Icons.phone_outlined),
                  filled: true,
                  fillColor: A2Z.softBgOf(context),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: otpPassCtrl,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: 'كلمة المرور',
                  prefixIcon: const Icon(Icons.lock_outline),
                  filled: true,
                  fillColor: A2Z.softBgOf(context),
                ),
              ),
              const SizedBox(height: 12),
              ServerPrimaryButton(
                label: 'إصدار رمز جديد',
                icon: Icons.mark_chat_unread_outlined,
                onPressed: busy ? null : otpReissue,
              ),
              if (otpResult != null) ...[
                const SizedBox(height: 8),
                ServerInfoRow(label: 'الهاتف', value: serverText(otpResult!, 'phone')),
                ServerInfoRow(
                    label: 'حالة الإرسال', value: serverText(otpResult!, 'deliveryState')),
                ServerInfoRow(
                    label: 'بانتظار التسليم',
                    value: otpResult!['deliveryPending'] == true ? 'نعم' : 'لا'),
                ServerInfoRow(label: 'إصدار جديد', value: otpResult!['reissue'] == true ? 'نعم' : 'لا'),
                if (otpResult!['devCode'] != null)
                  ServerInfoRow(label: 'رمز التطوير', value: serverText(otpResult!, 'devCode')),
              ],
            ],
          ),
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _privacyTab(BuildContext context) {
    final aliasEnabled = privacy?['aliasEnabled'] == true;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const ServerSectionHeader(
            title: 'اسم العرض والخصوصية',
            icon: Icons.badge_outlined,
            subtitle: 'اسم عرضك من أجزاء اسمك المسجل — والمعرّف البديل بدل إظهار رقمك'),
        const SizedBox(height: 12),
        if (error != null) ServerNotice(message: error!),
        if (_watchKey != null) _opBanner(context),
        if (privacy == null && !loading) const ServerEmpty(title: 'تعذر قراءة إعدادات الخصوصية', icon: Icons.badge_outlined),
        if (privacy != null)
          ServerCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ServerInfoRow(label: 'اسم العرض الحالي', value: privacy!['displayName']?.toString() ?? 'الاسم الكامل'),
                ServerInfoRow(
                    label: 'أجزاء الاسم المسجل',
                    value: privacy!['nameParts'] is List
                        ? (privacy!['nameParts'] as List).map((e) => e.toString()).join(' · ')
                        : '—'),
                ServerInfoRow(label: 'إخفاء الاسم', value: privacy!['hideName'] == true ? 'مفعّل' : 'معطل'),
                ServerInfoRow(label: 'رقم المراجعة', value: serverText(privacy!, 'privacyRevision')),
                ServerInfoRow(
                    label: 'المعرّف البديل',
                    value: serverText(privacy!, 'alias').isEmpty ? 'غير مفعّل' : serverText(privacy!, 'alias')),
                ServerInfoRow(
                    label: 'الهوية موثقة',
                    value: privacy!['legalIdentityVerified'] == true ? 'نعم' : 'لا',
                    valueColor: privacy!['legalIdentityVerified'] == true ? A2Z.okOf(context) : A2Z.warnOf(context)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (privacy!['aliasIssueAvailable'] == true && !aliasEnabled)
                      OutlinedButton.icon(
                        onPressed: busy ? null : () => aliasAction('ENABLE'),
                        icon: const Icon(Icons.badge_outlined, size: 16),
                        label: const Text('تفعيل المعرّف البديل', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md)),
                        ),
                      ),
                    if (aliasEnabled && privacy!['aliasDisableAvailable'] == true)
                      OutlinedButton.icon(
                        onPressed: busy ? null : () => aliasAction('DISABLE'),
                        icon: const Icon(Icons.badge_outlined, size: 16),
                        label: const Text('تعطيل المعرّف البديل', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md)),
                        ),
                      ),
                    if (privacy!['aliasChangeAvailable'] == true)
                      OutlinedButton.icon(
                        onPressed: busy ? null : () => aliasAction('ROTATE'),
                        icon: const Icon(Icons.refresh_rounded, size: 16),
                        label: const Text('تدوير المعرّف البديل', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md)),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        if (privacy != null) ...[
          const SizedBox(height: 6),
          ServerNotice(
              message:
                  'التحويلات تكشف هوية المستلم كما هي (transferIdentityDisclosureUnchanged=true) — المعرّف البديل ليس تحويلاً موجهاً بالمعرّف (aliasTransferAvailable=false).',
              error: false),
        ],
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _closureTab(BuildContext context) {
    final latest = closure?['latestRequest'] is Map ? Map<String, dynamic>.from(closure!['latestRequest']) : null;
    final obligations = closure?['currentObligations'] is Map
        ? Map<String, dynamic>.from(closure!['currentObligations'])
        : null;
    final blockers = obligations == null ? <Map<String, dynamic>>[] : serverRows(obligations['blockers']);
    final unavailable = obligations == null ? <Map<String, dynamic>>[] : serverRows(obligations['unavailableChecks']);
    return _ClosureRequestPanel(
      closure: closure,
      latest: latest,
      blockers: blockers,
      unavailable: unavailable,
      busy: busy,
      onRequest: closureRequest,
      onCancel: closureCancel,
      watchKey: _watchKey,
      watchStatus: _watchStatus,
      onRefreshWatch: _pollWatch,
      onDismissWatch: () {
        _watchTimer?.cancel();
        setState(() => _watchKey = null);
      },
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

/// لوحة طلب إغلاق الحساب — التزامات حقيقية وأسباب ومراجعة بشرية.
class _ClosureRequestPanel extends StatefulWidget {
  const _ClosureRequestPanel({
    required this.closure,
    required this.latest,
    required this.blockers,
    required this.unavailable,
    required this.busy,
    required this.onRequest,
    required this.onCancel,
    required this.watchKey,
    required this.watchStatus,
    required this.onRefreshWatch,
    required this.onDismissWatch,
  });

  final Map<String, dynamic>? closure;
  final Map<String, dynamic>? latest;
  final List<Map<String, dynamic>> blockers;
  final List<Map<String, dynamic>> unavailable;
  final bool busy;
  final Future<void> Function(List<String> reasons) onRequest;
  final Future<void> Function() onCancel;
  final String? watchKey;
  final Map<String, dynamic>? watchStatus;
  final Future<void> Function() onRefreshWatch;
  final VoidCallback onDismissWatch;

  @override
  State<_ClosureRequestPanel> createState() => _ClosureRequestPanelState();
}

class _ClosureRequestPanelState extends State<_ClosureRequestPanel> {
  final Set<String> selected = <String>{};

  @override
  void initState() {
    super.initState();
    selected.add('NO_NEED');
  }

  @override
  Widget build(BuildContext context) {
    final requestAvailable = widget.closure?['requestAvailable'] == true;
    final cancellationAvailable = widget.closure?['cancellationAvailable'] == true;
    final scanComplete = widget.closure == null ? false : (widget.closure!['currentObligations'] is Map
        ? Map<String, dynamic>.from(widget.closure!['currentObligations'])['scanComplete'] == true
        : false);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const ServerNotice(
            message: 'طلب الإغلاق لا يحذف الحساب ولا يسدد الالتزامات — مراجعة بشرية وتظل سجلاتك المالية محفوظة.',
            error: false),
        const ServerSectionHeader(
            title: 'التزامات الحساب الحالية',
            icon: Icons.fact_check_outlined,
            subtitle: 'صورة الالتزامات غير المسوية قبل أي طلب — العدّ فقط بلا أرصدة'),
        const SizedBox(height: 8),
        if (widget.blockers.isEmpty && widget.unavailable.isEmpty && scanComplete)
          const ServerNotice(message: 'لا توجد التزامات مانعة حالياً (scanComplete=true).', error: false),
        if (!scanComplete)
          ServerNotice(message: 'الفحص غير مكتمل (${widget.unavailable.length} فحص غير متاح) — سيطلب مراجعة بشرية.'),
        for (final b in widget.blockers)
          ServerCard(
            child: Row(
              children: [
                Icon(Icons.warning_amber_outlined, size: 18, color: A2Z.warnOf(context)),
                const SizedBox(width: 10),
                Expanded(
                  child: Text('${serverText(b, 'code')} · ${serverText(b, 'count')}',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12, color: A2Z.inkOf(context))),
                ),
              ],
            ),
          ),
        const SizedBox(height: 12),
        if (widget.latest != null) ...[
          const ServerSectionHeader(title: 'آخر طلب إغلاق', icon: Icons.history_outlined),
          const SizedBox(height: 8),
          ServerCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ServerInfoRow(
                    label: 'الحالة',
                    value: serverText(widget.latest!, 'status') == 'PENDING_REVIEW' ? 'قيد المراجعة' : 'ملغي',
                    valueColor: serverText(widget.latest!, 'status') == 'PENDING_REVIEW'
                        ? A2Z.warnOf(context)
                        : A2Z.ink3Of(context)),
                ServerInfoRow(label: 'الرقم التسلسلي', value: serverText(widget.latest!, 'sequence')),
                ServerInfoRow(label: 'قُدم', value: serverDate(serverText(widget.latest!, 'submittedAt'))),
                if (serverText(widget.latest!, 'cancelledAt').isNotEmpty)
                  ServerInfoRow(label: 'أُلغي', value: serverDate(serverText(widget.latest!, 'cancelledAt'))),
                ServerInfoRow(
                    label: 'الأسباب',
                    value: widget.latest!['reasonCodes'] is List
                        ? (widget.latest!['reasonCodes'] as List)
                            .map((r) => kClosureReasons[r.toString()] ?? r.toString())
                            .join('، ')
                        : '—'),
              ],
            ),
          ),
          if (cancellationAvailable) ...[
            const SizedBox(height: 8),
            ServerSecondaryButton(
                label: 'إلغاء طلب الإغلاق المعلق',
                icon: Icons.undo_outlined,
                onPressed: widget.busy ? null : () => widget.onCancel()),
          ],
        ],
        if (requestAvailable) ...[
          const SizedBox(height: 12),
          const ServerSectionHeader(title: 'طلب إغلاق جديد', icon: Icons.logout_outlined, subtitle: 'اختر سبباً واحداً على الأقل'),
          const SizedBox(height: 8),
          ServerCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final e in kClosureReasons.entries)
                      FilterChip(
                        label: Text(e.value, style: const TextStyle(fontSize: 11.5)),
                        selected: selected.contains(e.key),
                        onSelected: (v) => setState(() {
                          v ? selected.add(e.key) : selected.remove(e.key);
                          if (selected.isEmpty) selected.add(e.key);
                        }),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                ServerPrimaryButton(
                  label: 'إرسال طلب الإغلاق (${selected.length} سبب)',
                  icon: Icons.send_outlined,
                  onPressed: widget.busy ? null : () => widget.onRequest(selected.toList()),
                ),
              ],
            ),
          ),
        ],
        if (!requestAvailable && widget.latest == null)
          const ServerNotice(message: 'الطلب غير متاح لحسابك (requestAvailable=false).'),
        const SizedBox(height: 12),
        if (widget.watchKey != null) _watchPanel(context),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _watchPanel(BuildContext context) {
    final st = widget.watchStatus;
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
              IconButton(tooltip: 'تحديث', onPressed: widget.onRefreshWatch, icon: const Icon(Icons.refresh_rounded)),
              IconButton(tooltip: 'إخفاء', onPressed: widget.onDismissWatch, icon: const Icon(Icons.close)),
            ],
          ),
          ServerInfoRow(label: 'مفتاح العملية', value: widget.watchKey ?? '—', icon: Icons.vpn_key_outlined),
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
