// ============================================================
// A2Z HORIZON — شاشة المطابقة الشاملة (Reconciliation Center)
// تغطية كاملة لإجراءات الخادم:
//   1) reconcile — تشغيل التسوية اليومية السبعة (POST)
//   2) reconciliation-run — تشغيل مطابقة بنكية لحساب وفترة (POST)
//   3) reconciliation-runs — سجل التشغيلات مع بنود الفروق (GET)
//   4) reconciliation-review — مراجعة وإغلاق فرق بمبرر موثق (POST)
//   5) reconcile-bank — مطابقة بنك حقيقي: تحديث الرصيد الفعلي (POST)
//   6) hold-reconciliation — تقرير مطابقة الأرصدة المحجوزة (GET)
//   7) provider-reconcile — تسوية مزود الدفع التجريبي (GET)
// بيانات حقيقية فقط من AdminFinApi.
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/theme.dart';
import '../../data/api/admin_fin_api.dart';
import '../../state/app_state.dart';
import '../common/server_ui_kit.dart';
import '../common/widgets.dart';

class AdminReconciliationView extends StatefulWidget {
  const AdminReconciliationView({super.key});

  @override
  State<AdminReconciliationView> createState() => _AdminReconciliationViewState();
}

class _AdminReconciliationViewState extends State<AdminReconciliationView> {
  int _activeTab = 0;
  int _reloadTick = 0;

  static const _tabLabels = [
    'الفحوص اليومية السبعة',
    'المطابقة البنكية',
    'مطابقة بنك حقيقي',
    'الأرصدة المحجوزة',
    'تسوية المزود',
  ];
  static const _tabIcons = [
    Icons.rule_rounded,
    Icons.fact_check_rounded,
    Icons.account_balance_rounded,
    Icons.lock_clock_rounded,
    Icons.sync_alt_rounded,
  ];

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    if (app.me == null) {
      return Scaffold(
        appBar: A2ZAppBar(title: 'المطابقة الشاملة'),
        body: const Center(
          child: Text('يرجى تسجيل الدخول أولاً — هذه الشاشة تعمل بالخادم فقط',
              style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w800)),
        ),
      );
    }

    return Scaffold(
      appBar: A2ZAppBar(
        title: 'المطابقة الشاملة',
        subtitle: 'الفحوص السبعة • المطابقة البنكية • الحجوزات • المزود',
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'تحديث البيانات من الخادم',
            onPressed: () => setState(() => _reloadTick++),
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            color: A2Z.surfaceOf(context),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: DropdownButtonFormField<int>(
              key: ValueKey('rec-tab-$_activeTab'),
              initialValue: _activeTab,
              isExpanded: true,
              borderRadius: BorderRadius.circular(14),
              decoration: InputDecoration(
                labelText: 'تبويب المطابقة',
                prefixIcon: Icon(_tabIcons[_activeTab], size: 18),
                filled: true,
                fillColor: A2Z.softBgOf(context),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
              ),
              items: [
                for (var i = 0; i < _tabLabels.length; i++)
                  DropdownMenuItem(
                    value: i,
                    child: Row(children: [
                      Icon(_tabIcons[i], size: 17),
                      const SizedBox(width: 8),
                      Expanded(child: Text(_tabLabels[i])),
                    ]),
                  ),
              ],
              onChanged: (v) {
                if (v == null) return;
                setState(() => _activeTab = v);
              },
            ),
          ),
          Divider(height: 1, color: A2Z.lineOf(context)),
          Expanded(
            child: IndexedStack(
              index: _activeTab,
              children: [
                _DailyChecksTab(key: ValueKey('rec-daily-$_reloadTick')),
                _BankRecRunsTab(key: ValueKey('rec-runs-$_reloadTick')),
                _TrustBankReconcileTab(key: ValueKey('rec-bank-$_reloadTick')),
                _HoldReconciliationTab(key: ValueKey('rec-hold-$_reloadTick')),
                _ProviderReconcileTab(key: ValueKey('rec-prov-$_reloadTick')),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// 1) الفحوص اليومية السبعة — POST /admin/reconcile
// ============================================================
class _DailyChecksTab extends StatefulWidget {
  const _DailyChecksTab({super.key});

  @override
  State<_DailyChecksTab> createState() => _DailyChecksTabState();
}

class _DailyChecksTabState extends State<_DailyChecksTab> {
  final api = AdminFinApi.instance;
  Map<String, dynamic>? lastResult;
  String? error;
  String? notice;
  bool running = false;

  Future<void> run() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('تشغيل التسوية اليومية السبعة', style: TextStyle(fontWeight: FontWeight.w900)),
        content: const Text(
          'الفحوصات الرقابية الإلزامية قبل إغلاق اليوم:\n'
          'تصفير المقاصة • مطابقة أمانة العملاء والتجار • خزائن الذهب والفضة • '
          'سقوف العائلة • القاعدة الذهبية الكبرى • ميزان المراجعة.\n\n'
          'أي فشل يوقف النظام فوراً (قاطع الدائرة) ويُسجل في سجل التوقفات.',
          style: TextStyle(fontSize: 12.5, height: 1.6),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('رجوع')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('تشغيل الفحوص الآن')),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() {
      running = true;
      error = null;
      notice = null;
    });
    try {
      final res = await api.reconcile();
      if (!mounted) return;
      final allPassed = serverBool(res['allPassed']);
      setState(() {
        lastResult = res;
        notice = allPassed ? 'كل الفحوص ناجحة — اليوم مكتمل محاسبياً' : 'فحوص فاشلة — أوقف النظام قاطع الدائرة؛ راجع التفاصيل';
      });
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => running = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final results = serverRows(lastResult?['results']);
    final allPassed = serverBool(lastResult?['allPassed']);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (error != null) ServerNotice(message: error!),
        if (notice != null) ServerNotice(message: notice!, error: !allPassed),
        ServerCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const ServerSectionHeader(
                title: 'تشغيل التسوية اليومية السبعة',
                icon: Icons.rule_rounded,
                subtitle: 'إلزامية قبل إغلاق اليوم — أي فشل يوقف النظام فوراً (قاطع الدائرة) ويُسجل بالسجل الخالد',
              ),
              const SizedBox(height: 14),
              ServerPrimaryButton(
                label: running ? 'جارٍ تشغيل الفحوص…' : 'تشغيل الفحوص السبعة الآن',
                icon: Icons.play_arrow_rounded,
                onPressed: running ? null : run,
              ),
            ],
          ),
        ),
        if (results.isNotEmpty) ...[
          ServerSectionHeader(
              title: 'نتائج آخر تشغيل (${results.length} فحوصاً)', icon: Icons.checklist_rounded),
          for (final r in results)
            ServerCard(
              borderColor: (serverBool(r['passed']) ? A2Z.okOf(context) : A2Z.destructiveOf(context)).withValues(alpha: 0.45),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: (serverBool(r['passed']) ? A2Z.okOf(context) : A2Z.destructiveOf(context))
                              .withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(
                          serverBool(r['passed']) ? Icons.check_rounded : Icons.close_rounded,
                          size: 16,
                          color: serverBool(r['passed']) ? A2Z.okOf(context) : A2Z.destructiveOf(context),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text('${serverInt(r['id']) ?? 0}. ${serverText(r, 'name')}',
                            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5, color: A2Z.inkOf(context))),
                      ),
                      StatusChip(serverBool(r['passed']) ? 'ناجح' : 'فاشل',
                          tone: serverBool(r['passed']) ? 'ok' : 'bad', small: true),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(serverText(r, 'details'),
                      style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context), height: 1.5)),
                ],
              ),
            ),
        ],
        if (results.isEmpty && !running)
          const ServerEmpty(
            title: 'لم تُشغَّل الفحوص في هذه الجلسة',
            sub: 'شغّل الفحوص السبعة أعلاه — النتيجة الكاملة تظهر هنا فوراً من الخادم',
            icon: Icons.rule_outlined,
          ),
      ],
    );
  }
}

// ============================================================
// 2) المطابقة البنكية — reconciliation-run + runs + review
// ============================================================
class _BankRecRunsTab extends StatefulWidget {
  const _BankRecRunsTab({super.key});

  @override
  State<_BankRecRunsTab> createState() => _BankRecRunsTabState();
}

class _BankRecRunsTabState extends State<_BankRecRunsTab> {
  final api = AdminFinApi.instance;
  final _fromCtrl = TextEditingController();
  final _toCtrl = TextEditingController();
  List<Map<String, dynamic>> accounts = [];
  String? selectedAccountId;
  List<Map<String, dynamic>> runs = [];
  Map<String, dynamic>? lastRun;
  String? error;
  String? notice;
  bool busy = false;
  bool running = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    _fromCtrl.dispose();
    _toCtrl.dispose();
    super.dispose();
  }

  Future<void> load() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final banksRes = await api.banks();
      final runsRes = await api.reconciliationRuns();
      if (!mounted) return;
      final rows = serverRows(banksRes['accounts']);
      setState(() {
        accounts = rows;
        selectedAccountId ??= rows.isNotEmpty ? serverText(rows.first, 'id') : null;
        runs = serverRows(runsRes['runs']);
      });
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Map<String, dynamic>? get _selected {
    for (final a in accounts) {
      if (serverText(a, 'id') == selectedAccountId) return a;
    }
    return null;
  }

  Future<void> runReconciliation() async {
    final acc = _selected;
    if (acc == null) {
      toast(context, 'اختر الحساب البنكي أولاً', error: true);
      return;
    }
    setState(() {
      running = true;
      error = null;
      notice = null;
    });
    try {
      final res = await api.reconciliationRun(
        bankAccountId: serverText(acc, 'id'),
        periodStart: _fromCtrl.text.trim().isNotEmpty ? _fromCtrl.text.trim() : null,
        periodEnd: _toCtrl.text.trim().isNotEmpty ? _toCtrl.text.trim() : null,
      );
      if (!mounted) return;
      setState(() {
        lastRun = res;
        notice =
            'التشغيل ${serverText(res, 'runNumber')}: فرق ${serverMoney(res['difference'])} — ${serverText(res, 'runStatus') == 'COMPLETED' ? 'مكتملة ومطابقة' : 'تتطلب مراجعة'}';
      });
      await load();
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => running = false);
    }
  }

  Future<void> reviewRun(Map<String, dynamic> run) async {
    final noteCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('مراجعة فرق المطابقة ${serverText(run, 'runNumber')}',
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'الفرق المرصود: ${serverMoney(run['differenceAmount'])}'
              ' (دفتر ${serverMoney(run['systemBalance'])} مقابل كشف ${serverMoney(run['bankBalance'])})',
              style: const TextStyle(fontSize: 12.5, height: 1.5),
            ),
            const SizedBox(height: 6),
            const Text('لا تصفير صامت — المبرر الموثق إلزامي (5 أحرف على الأقل):',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            TextField(
              controller: noteCtrl,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'سبب ومبرر الفرق (رسوم بنكية/عمليات معلقة…)',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حفظ واعتماد'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final note = noteCtrl.text.trim();
    if (note.length < 5) {
      toast(context, 'المبرر قصير جداً — 5 أحرف على الأقل (شرط الخادم)', error: true);
      return;
    }
    setState(() => error = null);
    try {
      await api.reconciliationReview(runId: serverText(run, 'id'), note: note);
      if (!mounted) return;
      toast(context, 'اعتُمدت المراجعة وأُغلق الفرق');
      await load();
    } catch (e) {
      if (mounted) {
        toast(context, e.toString(), error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (accounts.isEmpty && error != null) {
      return ErrorRetryCard(label: 'تعذر جلب بيانات المطابقة البنكية', error: error, onRetry: load);
    }
    if (accounts.isEmpty && busy) {
      return const LoadingView(label: 'جارٍ جلب الحسابات وسجل التشغيلات…');
    }
    if (accounts.isEmpty) {
      return const ServerEmpty(
        title: 'لا توجد حسابات بنكية على الخادم',
        sub: 'المطابقة البنكية تحتاج حساباً بنكياً مسجلاً على الخادم',
        icon: Icons.fact_check_outlined,
      );
    }

    return RefreshIndicator(
      onRefresh: load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (busy) const LinearProgressIndicator(minHeight: 2),
          if (error != null) ServerNotice(message: error!),
          if (notice != null) ServerNotice(message: notice!, error: false),
          if (lastRun != null)
            ServerCard(
              borderColor: A2Z.infoOf(context).withValues(alpha: 0.4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const ServerSectionHeader(title: 'نتيجة آخر تشغيل', icon: Icons.output_rounded),
                  const SizedBox(height: 6),
                  ServerInfoRow(label: 'رقم التشغيل', value: serverText(lastRun!, 'runNumber'), icon: Icons.tag_rounded),
                  ServerInfoRow(label: 'مطابقة', value: '${serverInt(lastRun!['matchedCount']) ?? 0}', icon: Icons.check_circle_outline_rounded),
                  ServerInfoRow(
                      label: 'غير مطابقة',
                      value: '${serverInt(lastRun!['unmatchedCount']) ?? 0}',
                      icon: Icons.error_outline_rounded,
                      valueColor: (serverInt(lastRun!['unmatchedCount']) ?? 0) > 0 ? A2Z.destructiveOf(context) : null),
                  ServerInfoRow(label: 'الفرق', value: serverMoney(lastRun!['difference']), icon: Icons.compare_arrows_rounded),
                  ServerInfoRow(label: 'الحالة', value: serverText(lastRun!, 'runStatus'), icon: Icons.flag_rounded),
                ],
              ),
            ),
          ServerCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const ServerSectionHeader(
                  title: 'تشغيل مطابقة بنكية',
                  icon: Icons.fact_check_rounded,
                  subtitle: 'المواصفة 11.3 — رصيد الدفتر (1101) مقابل رصيد كشف البنك، وكل فرق يولّد بنداً مصنفاً',
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: ValueKey('rec-acc-$selectedAccountId'),
                  initialValue: selectedAccountId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'الحساب البنكي المراد مطابقته',
                    prefixIcon: Icon(Icons.account_balance_rounded, size: 18),
                    border: OutlineInputBorder(),
                  ),
                  selectedItemBuilder: (ctx) => accounts
                      .map((a) => Text(
                            '${serverText(serverMap(a['bank']), 'bankName')} (${serverText(a, 'currency')})',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ))
                      .toList(),
                  items: accounts
                      .map((a) => DropdownMenuItem(
                            value: serverText(a, 'id'),
                            child: Text(
                              '${serverText(serverMap(a['bank']), 'bankName')} (${serverText(a, 'currency')}) — ${serverText(a, 'countryCode')}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ))
                      .toList(),
                  onChanged: (v) => setState(() => selectedAccountId = v),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _fromCtrl,
                        textDirection: TextDirection.ltr,
                        decoration: const InputDecoration(
                          labelText: 'من (YYYY-MM-DD — افتراضي اليوم)',
                          prefixIcon: Icon(Icons.date_range_rounded, size: 18),
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _toCtrl,
                        textDirection: TextDirection.ltr,
                        decoration: const InputDecoration(
                          labelText: 'إلى (YYYY-MM-DD — افتراضي اليوم)',
                          prefixIcon: Icon(Icons.date_range_rounded, size: 18),
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                ServerPrimaryButton(
                  label: running ? 'جارٍ الفحص والمطابقة…' : 'تشغيل المطابقة البنكية الآن',
                  icon: Icons.manage_search_rounded,
                  onPressed: running ? null : runReconciliation,
                ),
              ],
            ),
          ),
          ServerSectionHeader(
              title: 'سجل التشغيلات (${runs.length})',
              icon: Icons.history_rounded,
              subtitle: 'لا تصفير لفروقات بلا مستند وموافقة وسجل تدقيق'),
          if (runs.isEmpty)
            const ServerEmpty(
              title: 'لا توجد تشغيلات سابقة',
              sub: 'شغّل أول مطابقة أعلاه',
              icon: Icons.history_toggle_off_rounded,
            ),
          for (final r in runs) _buildRunCard(context, r),
        ],
      ),
    );
  }

  Widget _buildRunCard(BuildContext context, Map<String, dynamic> r) {
    final status = serverText(r, 'runStatus');
    final difference = serverMoney(r['differenceAmount']);
    final reviewed = serverText(r, 'reviewedAt').isNotEmpty;
    final bankAccount = serverMap(r['bankAccount']);
    final bank = serverMap(bankAccount['bank']);
    final breakdown = serverRows(r['breakdown']);
    final needsReview = status == 'REVIEW_REQUIRED' && !reviewed;

    return ServerCard(
      borderColor: (needsReview ? A2Z.warnOf(context) : A2Z.okOf(context)).withValues(alpha: 0.45),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(serverText(r, 'runNumber'),
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13, fontFamily: 'monospace')),
              StatusChip(
                reviewed ? 'مكتملة بمراجعة' : (status == 'COMPLETED' ? 'مكتملة ومطابقة' : 'تتطلب مراجعة'),
                tone: reviewed || status == 'COMPLETED' ? 'ok' : 'warn',
                small: true,
              ),
            ],
          ),
          const SizedBox(height: 6),
          ServerInfoRow(label: 'البنك / الحساب', value: serverText(bank, 'bankName'), icon: Icons.account_balance_rounded),
          ServerInfoRow(
              label: 'الفترة', value: '${serverText(r, 'periodStart')} → ${serverText(r, 'periodEnd')}', icon: Icons.date_range_rounded),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                      color: A2Z.softBgOf(context),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: A2Z.lineOf(context))),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('رصيد الدفتر (1101)', style: TextStyle(fontSize: 10, color: A2Z.inkSoftOf(context))),
                      const SizedBox(height: 2),
                      Text(serverMoney(r['systemBalance']),
                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900, color: A2Z.primaryOf(context), fontFamily: 'monospace')),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                      color: A2Z.softBgOf(context),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: A2Z.lineOf(context))),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('رصيد كشف البنك', style: TextStyle(fontSize: 10, color: A2Z.inkSoftOf(context))),
                      const SizedBox(height: 2),
                      Text(serverMoney(r['bankBalance']),
                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900, color: A2Z.inkOf(context), fontFamily: 'monospace')),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('مطابقة ${serverInt(r['matchedCount']) ?? 0} • غير مطابقة ${serverInt(r['unmatchedCount']) ?? 0}',
                  style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context), fontWeight: FontWeight.w700)),
              Text('الفرق: $difference',
                  style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w900,
                      fontFamily: 'monospace',
                      color: difference == '0' ? A2Z.okOf(context) : A2Z.destructiveOf(context))),
            ],
          ),
          if (breakdown.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: A2Z.warnSoftOf(context),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: A2Z.warnOf(context).withValues(alpha: 0.35)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('بنود الفروق المصنفة:', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: A2Z.warnOf(context))),
                  const SizedBox(height: 4),
                  for (final b in breakdown)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${serverText(b, 'label')} — ${serverMoney(b['amount'])}',
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: A2Z.inkOf(context)),
                          ),
                          Text(serverText(b, 'detail'),
                              style: TextStyle(fontSize: 10, color: A2Z.inkSoftOf(context))),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
          if (reviewed)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('اعتُمد بتاريخ ${serverText(r, 'reviewedAt')} — المراجع ${serverText(r, 'reviewedBy')}',
                  style: TextStyle(fontSize: 10.5, color: A2Z.okOf(context), fontWeight: FontWeight.w700)),
            ),
          if (needsReview) ...[
            const SizedBox(height: 10),
            ServerSecondaryButton(
              label: 'إقرار ومراجعة الفرق بمبرر',
              icon: Icons.rate_review_rounded,
              onPressed: () => reviewRun(r),
            ),
          ],
        ],
      ),
    );
  }
}

// ============================================================
// 3) مطابقة بنك حقيقي — POST /admin/reconcile-bank
// ============================================================
class _TrustBankReconcileTab extends StatefulWidget {
  const _TrustBankReconcileTab({super.key});

  @override
  State<_TrustBankReconcileTab> createState() => _TrustBankReconcileTabState();
}

class _TrustBankReconcileTabState extends State<_TrustBankReconcileTab> {
  final api = AdminFinApi.instance;
  final _bankIdCtrl = TextEditingController();
  final _balanceCtrl = TextEditingController();
  String? error;
  String? notice;
  bool submitting = false;

  @override
  void dispose() {
    _bankIdCtrl.dispose();
    _balanceCtrl.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    final bankId = _bankIdCtrl.text.trim();
    if (bankId.isEmpty) {
      toast(context, 'أدخل معرف سجل البنك المساعد (TrustBank)', error: true);
      return;
    }
    final balance = _balanceCtrl.text.trim().replaceAll(',', '');
    if (balance.isEmpty || double.tryParse(balance) == null) {
      toast(context, 'أدخل الرصيد الفعلي رقمياً', error: true);
      return;
    }
    setState(() {
      submitting = true;
      error = null;
      notice = null;
    });
    try {
      await api.reconcileBank(bankId: bankId, actualBalance: balance);
      if (!mounted) return;
      setState(() => notice = 'حُدّث الرصيد الفعلي للبنك وخُتم وقت المطابقة');
      _bankIdCtrl.clear();
      _balanceCtrl.clear();
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (error != null) ServerNotice(message: error!),
        if (notice != null) ServerNotice(message: notice!, error: false),
        ServerCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const ServerSectionHeader(
                title: 'مطابقة بنك حقيقي (TrustBank)',
                icon: Icons.account_balance_rounded,
                subtitle:
                    'تحديث الرصيد الفعلي لسجل البنك المساعد (دولة/عملة) بعد ورود كشف بنكي — يقارنه الفحص السابع بالدفتر (1101)',
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _bankIdCtrl,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(
                  labelText: 'معرف سجل البنك المساعد (TrustBank id)',
                  prefixIcon: Icon(Icons.tag_rounded, size: 20),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'سجل البنك المساعد يُعرَّف بزوج (الدولة/العملة) — المعرف يظهر في شاشة القاعدة الذهبية بمركز القيادة',
                style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context)),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _balanceCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                textDirection: TextDirection.ltr,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'^-?\d*\.?\d{0,8}')),
                ],
                decoration: const InputDecoration(
                  labelText: 'الرصيد الفعلي من كشف البنك',
                  prefixIcon: Icon(Icons.savings_outlined, size: 20),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 14),
              ServerPrimaryButton(
                label: submitting ? 'جارٍ التحديث…' : 'تحديث الرصيد الفعلي وختم المطابقة',
                icon: Icons.save_rounded,
                onPressed: submitting ? null : submit,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ============================================================
// 4) تقرير الأرصدة المحجوزة — GET /admin/hold-reconciliation
// ============================================================
class _HoldReconciliationTab extends StatefulWidget {
  const _HoldReconciliationTab({super.key});

  @override
  State<_HoldReconciliationTab> createState() => _HoldReconciliationTabState();
}

class _HoldReconciliationTabState extends State<_HoldReconciliationTab> {
  final api = AdminFinApi.instance;
  Map<String, dynamic>? data;
  String? error;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final res = await api.holdReconciliation();
      if (!mounted) return;
      setState(() => data = res);
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  static const _sourceLabels = {
    'fundReservation': 'حجوزات الدفع',
    'payoutRequest': 'طلبات الصرف',
    'cashCode': 'أكواد النقد',
    'escrow': 'الضمانات',
    'deliveryFee': 'أجور التوصيل',
    'posMixedDigital': 'مرتجعات POS المختلطة',
    'posDepositedCashRefund': 'مرتجعات النقد المودع',
  };

  @override
  Widget build(BuildContext context) {
    if (data == null && error != null) {
      return ErrorRetryCard(label: 'تعذر قراءة تقرير مطابقة الحجوزات', error: error, onRetry: load);
    }
    if (data == null) {
      return const LoadingView(label: 'جارٍ مسح الحجوزات ومطابقتها بالدفتر…');
    }

    final status = serverText(data!, 'status');
    final currencies = serverRows(data!['currencies']);
    final issues = serverRows(data!['issues']);
    final reward = serverMap(data!['rewardPoints']);
    final unbound = serverInt(data!['unboundPosAuthorizations']) ?? 0;

    return RefreshIndicator(
      onRefresh: load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (busy) const LinearProgressIndicator(minHeight: 2),
          ServerCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                          color: (status == 'MATCHED' ? A2Z.okOf(context) : A2Z.warnOf(context)).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(9)),
                      child: Icon(
                          status == 'MATCHED' ? Icons.verified_rounded : Icons.gpp_maybe_rounded,
                          size: 18,
                          color: status == 'MATCHED' ? A2Z.okOf(context) : A2Z.warnOf(context)),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        status == 'MATCHED' ? 'كل الحجوزات متطابقة مع الرصيد المحجوز' : 'حجوزات تحتاج مطابقة ($status)',
                        style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: A2Z.inkOf(context)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ServerInfoRow(
                    label: 'اكتمال مسح الرصيد المحجوز الفعلي',
                    value: serverBool(data!['actualHeldComplete']) ? 'مكتمل' : 'غير مكتمل',
                    icon: Icons.search_rounded,
                    valueColor: serverBool(data!['actualHeldComplete']) ? A2Z.okOf(context) : A2Z.warnOf(context)),
                ServerInfoRow(
                    label: 'اكتمال لقطة المصادر',
                    value: serverBool(data!['snapshotComplete']) ? 'مكتملة' : 'مبتورة',
                    icon: Icons.camera_alt_outlined,
                    valueColor: serverBool(data!['snapshotComplete']) ? A2Z.okOf(context) : A2Z.warnOf(context)),
                ServerInfoRow(
                    label: 'الحجوزات مجموعة فرعية من النقد (لا دين إضافي)',
                    value: serverBool(data!['holdsAreSubsetOfCash']) ? 'نعم' : 'لا',
                    icon: Icons.layers_rounded),
                ServerInfoRow(
                    label: 'توثيق خارجي للنقد الفعلي',
                    value: serverBool(data!['physicalCashVerified']) ? 'موثق' : 'غير موثق',
                    icon: Icons.shield_outlined,
                    valueColor: serverBool(data!['physicalCashVerified']) ? A2Z.okOf(context) : A2Z.ink3Of(context)),
                ServerInfoRow(label: 'وقت التقرير', value: serverText(data!, 'generatedAt'), icon: Icons.schedule_rounded),
              ],
            ),
          ),
          if (issues.isNotEmpty)
            ServerCard(
              borderColor: A2Z.warnOf(context).withValues(alpha: 0.4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const ServerSectionHeader(title: 'رموز الملاحظات العامة', icon: Icons.bug_report_rounded),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final i in issues)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: A2Z.warnSoftOf(context),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: A2Z.warnOf(context).withValues(alpha: 0.35)),
                          ),
                          child: Text('${serverText(i, 'code')} ×${serverInt(i['count']) ?? 0}',
                              style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: A2Z.warnOf(context))),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ServerCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const ServerSectionHeader(title: 'نقاط المكافآت المحجوزة (ليست نقداً)', icon: Icons.stars_rounded),
                const SizedBox(height: 6),
                ServerInfoRow(label: 'الوحدة', value: serverText(reward, 'unit'), icon: Icons.category_outlined),
                ServerInfoRow(
                    label: 'محجوز فعلياً', value: serverMoney(reward['actualReserved']), icon: Icons.lock_rounded),
                ServerInfoRow(
                    label: 'موثّق بالمصادر', value: serverMoney(reward['documentedReserved']), icon: Icons.description_outlined),
                ServerInfoRow(
                    label: 'غير مفسر / مفقود',
                    value: '${serverMoney(reward['unexplained'])} / ${serverMoney(reward['missing'])}',
                    icon: Icons.help_outline_rounded,
                    valueColor: A2Z.warnOf(context)),
                ServerInfoRow(
                    label: 'حسابات متضاربة', value: '${serverInt(reward['mismatchedAccounts']) ?? 0}', icon: Icons.warning_amber_rounded),
                ServerInfoRow(
                    label: 'تفويضات POS غير مربوطة',
                    value: '$unbound',
                    icon: Icons.link_off_rounded,
                    valueColor: unbound > 0 ? A2Z.warnOf(context) : null),
              ],
            ),
          ),
          ServerSectionHeader(title: 'المطابقة لكل عملة (${currencies.length})', icon: Icons.currency_exchange_rounded),
          if (currencies.isEmpty)
            const ServerEmpty(title: 'لا جيوب نقدية بعد', sub: 'تظهر العملات فور أول عملية', icon: Icons.money_off_rounded),
          for (final c in currencies) _buildCurrencyCard(context, c),
          const SizedBox(height: 8),
          Center(
            child: Text('قراءة فقط — الحجوزات مجموعة فرعية من الالتزامات النقدية وليست ديناً إضافياً',
                style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context), fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  Widget _buildCurrencyCard(BuildContext context, Map<String, dynamic> c) {
    final status = serverText(c, 'status');
    final issues = serverRows(c['issues']);
    final sources = serverMap(c['sources']);
    final accent = status == 'MATCHED' ? A2Z.okOf(context) : (status == 'UNKNOWN' ? A2Z.destructiveOf(context) : A2Z.warnOf(context));
    final auth = serverMap(c['posAuthorizationNotHold']);

    return ServerCard(
      borderColor: accent.withValues(alpha: 0.4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(serverText(c, 'currency'),
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: A2Z.inkOf(context))),
              const Spacer(),
              StatusChip(
                status == 'MATCHED' ? 'متطابقة' : (status == 'UNKNOWN' ? 'غير معروفة' : 'تحتاج تسوية'),
                tone: status == 'MATCHED' ? 'ok' : (status == 'UNKNOWN' ? 'bad' : 'warn'),
                small: true,
              ),
            ],
          ),
          const Divider(height: 14),
          ServerInfoRow(label: 'الجيوب / المحجوزة منها', value: '${serverInt(c['pockets']) ?? 0} / ${serverInt(c['heldPockets']) ?? 0}', icon: Icons.account_balance_wallet_rounded),
          ServerInfoRow(label: 'نقد الجيوب (رصيد)', value: serverMoney(c['pocketCash']), icon: Icons.savings_rounded),
          ServerInfoRow(
              label: 'نقد الدفتر',
              value: serverMoney(c['ledgerCash']),
              icon: Icons.menu_book_rounded,
              valueColor: serverMoney(c['pocketCash']) == serverMoney(c['ledgerCash']) ? A2Z.okOf(context) : A2Z.destructiveOf(context)),
          ServerInfoRow(label: 'محجوز فعلياً', value: serverMoney(c['actualReserved']), icon: Icons.lock_rounded),
          ServerInfoRow(
              label: 'محجوز موثّق بالمصادر',
              value: serverMoney(c['documentedReserved']),
              icon: Icons.description_outlined,
              valueColor: serverMoney(c['actualReserved']) == serverMoney(c['documentedReserved']) ? A2Z.okOf(context) : A2Z.warnOf(context)),
          ServerInfoRow(
              label: 'غير مفسر / مفقود',
              value: '${serverMoney(c['unexplainedReserved'])} / ${serverMoney(c['missingReserved'])}',
              icon: Icons.help_outline_rounded,
              valueColor: (serverMoney(c['unexplainedReserved']) != '0' || serverMoney(c['missingReserved']) != '0')
                  ? A2Z.warnOf(context)
                  : null),
          ServerInfoRow(
              label: 'جيوب بفروق حجز / دفتر',
              value: '${serverInt(c['holdMismatchPockets']) ?? 0} / ${serverInt(c['ledgerMismatchPockets']) ?? 0}',
              icon: Icons.report_rounded),
          ServerInfoRow(
              label: 'تفويضات POS (معلقة/منتهية/مستهلكة)',
              value: '${serverInt(auth['pending']) ?? 0}/${serverInt(auth['expired']) ?? 0}/${serverInt(auth['used']) ?? 0}',
              icon: Icons.password_rounded),
          if (issues.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final i in issues)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: A2Z.warnSoftOf(context),
                      borderRadius: BorderRadius.circular(7),
                      border: Border.all(color: A2Z.warnOf(context).withValues(alpha: 0.3)),
                    ),
                    child: Text('${serverText(i, 'code')} ×${serverInt(i['count']) ?? 0}',
                        style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: A2Z.warnOf(context))),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 10),
          Theme(
            data: Theme.of(context).copyWith(dividerColor: A2Z.lineOf(context)),
            child: ExpansionTile(
              dense: true,
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(top: 4),
              title: Text('توزيع الحجوزات حسب المصدر',
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, color: A2Z.primaryOf(context))),
              children: [
                for (final entry in sources.entries)
                  if (_summedHeld(serverMap(entry.value)) || _hasTerminal(serverMap(entry.value)))
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(_sourceLabels[entry.key] ?? entry.key,
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: A2Z.inkOf(context))),
                          const SizedBox(height: 2),
                          Text(_sourceSummary(serverMap(entry.value)),
                              style: TextStyle(fontSize: 10, color: A2Z.inkSoftOf(context), height: 1.5)),
                        ],
                      ),
                    ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static bool _summedHeld(Map<String, dynamic> source) {
    for (final bucket in ['pending', 'expiredHeld', 'reconciliationHeld', 'invalidHoldSource']) {
      if ((serverInt(serverMap(source[bucket])['count']) ?? 0) > 0) return true;
    }
    return false;
  }

  static bool _hasTerminal(Map<String, dynamic> source) {
    for (final bucket in ['settledRecorded', 'closedWithoutSettlement', 'terminalUnverified']) {
      if ((serverInt(serverMap(source[bucket])['count']) ?? 0) > 0) return true;
    }
    return false;
  }

  static String _sourceSummary(Map<String, dynamic> source) {
    final parts = <String>[];
    void add(String key, String label) {
      final bucket = serverMap(source[key]);
      final count = serverInt(bucket['count']) ?? 0;
      if (count > 0) parts.add('$label: ${serverMoney(bucket['amount'])} ($count)');
    }

    add('pending', 'قائم');
    add('expiredHeld', 'منتهٍ ومايزال محتجزاً');
    add('reconciliationHeld', 'محجوز للتسوية');
    add('settledRecorded', 'مُسدّد وموثق');
    add('closedWithoutSettlement', 'مغلق بلا تسوية');
    add('terminalUnverified', 'دليل نهائي غير موثق');
    add('invalidHoldSource', 'مصدر حجز غير صالح');
    return parts.isEmpty ? 'لا حجوزات مسجلة لهذا المصدر' : parts.join(' • ');
  }
}

// ============================================================
// 5) تسوية مزود الدفع التجريبي — GET /admin/provider-reconcile
// ============================================================
class _ProviderReconcileTab extends StatefulWidget {
  const _ProviderReconcileTab({super.key});

  @override
  State<_ProviderReconcileTab> createState() => _ProviderReconcileTabState();
}

class _ProviderReconcileTabState extends State<_ProviderReconcileTab> {
  final api = AdminFinApi.instance;
  Map<String, dynamic>? data;
  String? error;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final res = await api.providerReconcile();
      if (!mounted) return;
      setState(() => data = res);
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (data == null && error != null) {
      return ErrorRetryCard(label: 'تعذر تنفيذ مطابقة المزود', error: error, onRetry: load);
    }
    if (data == null) {
      return const LoadingView(label: 'جارٍ مطابقة نوايا الإيداع مع القيود…');
    }

    final matched = serverBool(data!['matched']);
    final intentsCount = serverInt(data!['confirmedIntentsCount']) ?? 0;
    final confirmed = serverMap(data!['confirmedTotal']);
    final journal = serverMap(data!['journalTotal']);
    final rawMismatches = data!['mismatches'];
    final mismatches = rawMismatches is List
        ? rawMismatches.map((m) => m.toString()).where((s) => s.isNotEmpty).toList()
        : <String>[];
    final currencies = {...confirmed.keys, ...journal.keys}.toList()..sort();

    return RefreshIndicator(
      onRefresh: load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (busy) const LinearProgressIndicator(minHeight: 2),
          ServerCard(
            borderColor: (matched ? A2Z.okOf(context) : A2Z.warnOf(context)).withValues(alpha: 0.45),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                          color: (matched ? A2Z.okOf(context) : A2Z.warnOf(context)).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(9)),
                      child: Icon(
                          matched ? Icons.verified_rounded : Icons.report_rounded,
                          size: 18,
                          color: matched ? A2Z.okOf(context) : A2Z.warnOf(context)),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        matched ? 'المزود متطابق مع الدفتر' : 'فرق يحتاج مراجعة صريحة',
                        style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: A2Z.inkOf(context)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ServerInfoRow(
                    label: 'نوايا الإيداع المؤكدة', value: '$intentsCount نية', icon: Icons.fact_check_rounded),
                for (final cur in currencies)
                  ServerInfoRow(
                      label: '$cur — نوايا مقابل قيود',
                      value: '${serverMoney(confirmed[cur])} ↔ ${serverMoney(journal[cur])}',
                      icon: Icons.currency_exchange_rounded,
                      valueColor: serverMoney(confirmed[cur]) == serverMoney(journal[cur])
                          ? A2Z.okOf(context)
                          : A2Z.destructiveOf(context)),
                const SizedBox(height: 6),
                Text(
                  'أي فرق يُسجَّل صراحة للمراجعة (لا قيود تصحيحية عشوائية) — مزود الدفع التجريبي محاكاة صريحة لبنك شريك.',
                  style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context), height: 1.5),
                ),
              ],
            ),
          ),
          if (mismatches.isNotEmpty) ...[
            const ServerSectionHeader(title: 'سجل الملاحظات', icon: Icons.bug_report_rounded),
            ServerCard(
              borderColor: A2Z.destructiveOf(context).withValues(alpha: 0.4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final m in mismatches)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(
                        children: [
                          Icon(Icons.error_outline_rounded, size: 14, color: A2Z.destructiveOf(context)),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(m,
                                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: A2Z.inkOf(context)),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
