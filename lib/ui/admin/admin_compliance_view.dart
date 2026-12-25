// ============================================================
// A2Z HORIZON — الامتثال والعقوبات (شاشة خادمية)
// تبويبات: العقوبات (GET/POST sanctions) + سجل التدقيق (audit)
// + صندوق SMS الصادر (sms-outbox مع إحصاءات القناة)
// ============================================================
import 'package:flutter/material.dart';
import '../../core/theme.dart';
import '../../data/api/admin_gov_api.dart';
import '../common/server_ui_kit.dart';
import 'admin_gov_shared.dart';

class AdminComplianceView extends StatefulWidget {
  const AdminComplianceView({super.key});

  @override
  State<AdminComplianceView> createState() => _AdminComplianceViewState();
}

class _AdminComplianceViewState extends State<AdminComplianceView>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GovPage(
      title: 'الامتثال والعقوبات',
      body: Column(
        children: [
          Material(
            color: A2Z.surfaceOf(context),
            child: TabBar(
              controller: _tabController,
              indicatorWeight: 3,
              labelStyle: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 13),
              tabs: const [
                Tab(icon: Icon(Icons.block_outlined, size: 16), text: 'قائمة العقوبات'),
                Tab(icon: Icon(Icons.policy_outlined, size: 16), text: 'سجل التدقيق'),
                Tab(icon: Icon(Icons.sms_outlined, size: 16), text: 'صندوق SMS'),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: const [
                _SanctionsTab(),
                _AuditTab(),
                _SmsOutboxTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// تبويب العقوبات — GET /admin/sanctions + add-sanction + remove-sanction
// ============================================================
class _SanctionsTab extends StatefulWidget {
  const _SanctionsTab();

  @override
  State<_SanctionsTab> createState() => _SanctionsTabState();
}

class _SanctionsTabState extends State<_SanctionsTab> {
  final api = AdminGovApi.instance;
  List<Map<String, dynamic>> _rows = [];
  String? _error;
  bool _loading = true;
  bool _busy = false;
  String? _actionError;

  final _nameCtrl = TextEditingController();
  final _countryCtrl = TextEditingController();
  final _reasonCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _countryCtrl.dispose();
    _reasonCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _rows.isEmpty;
      _error = null;
    });
    try {
      final res = await api.sanctions();
      if (!mounted) return;
      setState(() {
        _rows = serverRows(res['sanctions']);
        _actionError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _add() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      setState(() => _actionError = 'الاسم الكامل مطلوب');
      return;
    }
    if (_busy) return;
    setState(() {
      _busy = true;
      _actionError = null;
    });
    try {
      await api.addSanction(
        fullName: name,
        country: _countryCtrl.text.trim().isEmpty ? null : _countryCtrl.text.trim(),
        reason: _reasonCtrl.text.trim().isEmpty ? null : _reasonCtrl.text.trim(),
      );
      if (!mounted) return;
      _nameCtrl.clear();
      _countryCtrl.clear();
      _reasonCtrl.clear();
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('أُضيف الاسم لقائمة العقوبات')));
      }
    } catch (e) {
      if (mounted) setState(() => _actionError = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove(Map<String, dynamic> row) async {
    if (_busy) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('رفع الحجب؟', style: TextStyle(fontWeight: FontWeight.w900)),
        content: Text('سيُرفع الحجب عن «${serverText(row, 'fullName')}» ويعود بإمكانه التسجيل والاستخدام.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('رفع الحجب')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() {
      _busy = true;
      _actionError = null;
    });
    try {
      await api.removeSanction(serverText(row, 'id'));
      if (!mounted) return;
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('رُفع الحجب عن الاسم')));
      }
    } catch (e) {
      if (mounted) setState(() => _actionError = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _rows.isEmpty) return GovLoading('جارٍ جلب قائمة العقوبات…');
    if (_error != null && _rows.isEmpty) {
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
            message: 'الأرقام المحجوبة لا تدخل التسجيل ولا التنفيذ المالي — القائمة سارية على الخادم فوراً',
            error: false,
          ),
          const ServerSectionHeader(title: 'إضافة اسم للقائمة', icon: Icons.person_add_alt_outlined),
          const SizedBox(height: 10),
          ServerCard(
            child: Column(
              children: [
                TextField(
                  controller: _nameCtrl,
                  decoration: InputDecoration(
                    labelText: 'الاسم الرباعي (مطلوب)',
                    prefixIcon: const Icon(Icons.badge_outlined),
                    filled: true,
                    fillColor: A2Z.softBgOf(context),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _countryCtrl,
                  decoration: InputDecoration(
                    labelText: 'الدولة (اختياري — رمز مثل YE)',
                    prefixIcon: const Icon(Icons.flag_outlined),
                    filled: true,
                    fillColor: A2Z.softBgOf(context),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _reasonCtrl,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: 'السبب (اختياري)',
                    prefixIcon: const Icon(Icons.notes_outlined),
                    filled: true,
                    fillColor: A2Z.softBgOf(context),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                  ),
                ),
                const SizedBox(height: 12),
                ServerPrimaryButton(
                  label: _busy ? 'جارٍ الإضافة…' : 'أضف لقائمة العقوبات',
                  icon: Icons.block_rounded,
                  onPressed: _busy ? null : _add,
                ),
                if (_actionError != null) ...[
                  const SizedBox(height: 8),
                  ServerNotice(message: _actionError!),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
          ServerSectionHeader(
            title: 'القائمة الحالية (${_rows.length})',
            icon: Icons.list_alt_outlined,
          ),
          const SizedBox(height: 10),
          if (_rows.isEmpty)
            const ServerEmpty(title: 'لا أسماء محجوبة', sub: 'القائمة فارغة على الخادم', icon: Icons.block_outlined)
          else
            ..._rows.map((s) => ServerCard(
                  child: Row(
                    children: [
                      Icon(Icons.block_rounded, size: 16, color: A2Z.destructiveOf(context)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(serverText(s, 'fullName'),
                                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5, color: A2Z.inkOf(context))),
                            Text(
                              '${serverText(s, 'country').isEmpty ? 'بلا دولة' : serverText(s, 'country')} • ${serverText(s, 'reason')} • ${serverDate(s['createdAt'])}',
                              style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context)),
                            ),
                          ],
                        ),
                      ),
                      TextButton.icon(
                        onPressed: _busy ? null : () => _remove(s),
                        icon: const Icon(Icons.lock_open_rounded, size: 16),
                        label: const Text('رفع الحجب'),
                      ),
                    ],
                  ),
                )),
        ],
      ),
    );
  }
}

// ============================================================
// تبويب سجل التدقيق — GET /admin/audit (آخر 100 عملية إدارية)
// ============================================================
class _AuditTab extends StatefulWidget {
  const _AuditTab();

  @override
  State<_AuditTab> createState() => _AuditTabState();
}

class _AuditTabState extends State<_AuditTab> {
  final api = AdminGovApi.instance;
  List<Map<String, dynamic>> _logs = [];
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _logs.isEmpty;
      _error = null;
    });
    try {
      final res = await api.audit();
      if (!mounted) return;
      setState(() => _logs = serverRows(res['logs']));
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _logs.isEmpty) return GovLoading('جارٍ جلب سجل التدقيق…');
    if (_error != null && _logs.isEmpty) {
      return ListView(padding: const EdgeInsets.all(16), children: [GovErrorCard(message: _error!, onRetry: _load)]);
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: _logs.isEmpty
          ? ListView(
              padding: const EdgeInsets.all(16),
              children: const [ServerEmpty(title: 'لا أحداث تدقيق بعد', icon: Icons.policy_outlined)],
            )
          : ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              itemCount: _logs.length,
              separatorBuilder: (_, __) => const SizedBox(height: 0),
              itemBuilder: (context, i) {
                final log = _logs[i];
                final user = serverMap(log['user']);
                return ServerCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.gavel_rounded, size: 14, color: A2Z.primaryOf(context)),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(serverText(log, 'action'),
                                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12, color: A2Z.primaryOf(context))),
                          ),
                          Text(serverDate(log['createdAt']),
                              style: TextStyle(fontSize: 10, color: A2Z.ink3Of(context))),
                        ],
                      ),
                      const SizedBox(height: 4),
                      ServerInfoRow(
                          label: 'الكيان',
                          value: '${serverText(log, 'entity')}${serverText(log, 'entityId').isEmpty ? '' : ' • ${serverText(log, 'entityId')}'}'),
                      ServerInfoRow(
                          label: 'المنفّذ',
                          value: user == null ? '—' : serverText(user, 'fullName')),
                      if (serverText(log, 'details').isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 5),
                          child: Text(
                            serverText(log, 'details'),
                            style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context), height: 1.5),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}

// ============================================================
// تبويب صندوق SMS — GET /admin/sms-outbox (200 رسالة + إحصاءات)
// ============================================================
class _SmsOutboxTab extends StatefulWidget {
  const _SmsOutboxTab();

  @override
  State<_SmsOutboxTab> createState() => _SmsOutboxTabState();
}

class _SmsOutboxTabState extends State<_SmsOutboxTab> {
  final api = AdminGovApi.instance;
  List<Map<String, dynamic>> _rows = [];
  Map<String, dynamic>? _stats;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _rows.isEmpty;
      _error = null;
    });
    try {
      final res = await api.smsOutbox();
      if (!mounted) return;
      setState(() {
        _rows = serverRows(res['outbox']);
        _stats = serverMap(res['stats']);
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
    if (_loading && _rows.isEmpty) return GovLoading('جارٍ جلب صندوق الرسائل…');
    if (_error != null && _rows.isEmpty) {
      return ListView(padding: const EdgeInsets.all(16), children: [GovErrorCard(message: _error!, onRetry: _load)]);
    }
    final stats = _stats ?? const <String, dynamic>{};
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          const GovOfflineNotice(),
          GovKpiGrid(cards: [
            GovKpiCard(
                label: 'إجمالي المعروض',
                value: serverTextOf(stats['total']),
                icon: Icons.sms_outlined,
                sub: 'آخر 200 رسالة'),
            GovKpiCard(
                label: 'معلقة',
                value: serverTextOf(stats['pending']),
                icon: Icons.hourglass_top_outlined,
                accent: A2Z.warnOf(context)),
            GovKpiCard(
                label: 'مقبولة لدى المزود',
                value: serverTextOf(stats['accepted']),
                icon: Icons.done_all_outlined,
                accent: A2Z.okOf(context)),
            GovKpiCard(
                label: 'فاشلة',
                value: serverTextOf(stats['failed']),
                icon: Icons.error_outline,
                accent: A2Z.destructiveOf(context)),
          ]),
          const SizedBox(height: 10),
          ServerNotice(
            message: serverBool(stats['providerConfigured'])
                ? 'قناة الرسائل مُهيأة — قبول المزود ليس إثبات تسليم للجهاز (handsetDeliveryVerified=${serverBool(stats['handsetDeliveryVerified'])})'
                : 'قناة الرسائل غير مُهيأة على الخادم',
            error: !serverBool(stats['providerConfigured']),
          ),
          const SizedBox(height: 10),
          const ServerSectionHeader(title: 'الرسائل الصادرة', icon: Icons.mark_email_read_outlined),
          const SizedBox(height: 10),
          if (_rows.isEmpty)
            const ServerEmpty(title: 'لا رسائل صادرة بعد', icon: Icons.mark_email_read_outlined)
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 560),
              child: ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _rows.length,
                separatorBuilder: (_, __) => const SizedBox(height: 0),
                itemBuilder: (context, i) {
                  final m = _rows[i];
                  return ServerCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.sms_outlined, size: 14, color: A2Z.ink3Of(context)),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(serverText(m, 'phone'),
                                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5, color: A2Z.inkOf(context))),
                            ),
                            GovStateChip(status: serverText(m, 'status')),
                          ],
                        ),
                        const SizedBox(height: 5),
                        Text(serverText(m, 'body'),
                            style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context), height: 1.4)),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 10,
                          children: [
                            Text('المزود: ${serverText(m, 'provider')}',
                                style: TextStyle(fontSize: 10, color: A2Z.ink3Of(context))),
                            if (serverText(m, 'error').isNotEmpty)
                              Text('خطأ: ${serverText(m, 'error')}',
                                  style: TextStyle(fontSize: 10, color: A2Z.destructiveOf(context))),
                            Text(serverDate(m['createdAt']),
                                style: TextStyle(fontSize: 10, color: A2Z.ink3Of(context))),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
