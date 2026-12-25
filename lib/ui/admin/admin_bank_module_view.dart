// ============================================================
// A2Z HORIZON — وحدة التكامل المصرفي (Screen — Bank Module)
// تغطية كاملة لإجراءات /api/bank (المواصفة قسم 9):
//   1) accounts-balance — 9.1 الاستعلام عن رصيد حساب
//   2) payments — 9.2 تعليمة دفع للبنك (أدمن فقط)
//   3) payments-status — 9.3 الاستعلام عن حالة تعليمة دفع
//   4) statements — 9.5 كشف حساب الحركات
//   5) webhooks — 9.4 استقبال إشعار بنكي موقّع HMAC (idempotent)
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

class AdminBankModuleView extends StatefulWidget {
  const AdminBankModuleView({super.key});

  @override
  State<AdminBankModuleView> createState() => _AdminBankModuleViewState();
}

class _AdminBankModuleViewState extends State<AdminBankModuleView> {
  int _activeTab = 0;
  int _reloadTick = 0;

  static const _tabLabels = [
    'رصيد الحساب (9.1)',
    'تعليمة دفع (9.2)',
    'حالة تعليمة (9.3)',
    'كشف الحساب (9.5)',
    'إشعار موقّع (9.4)',
  ];
  static const _tabIcons = [
    Icons.account_balance_wallet_rounded,
    Icons.send_rounded,
    Icons.pending_actions_rounded,
    Icons.receipt_long_rounded,
    Icons.mark_email_read_rounded,
  ];

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    if (app.me == null) {
      return Scaffold(
        appBar: A2ZAppBar(title: 'التكامل المصرفي (Banking API)'),
        body: const Center(
          child: Text('يرجى تسجيل الدخول أولاً — هذه الشاشة تعمل بالخادم فقط',
              style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w800)),
        ),
      );
    }

    return Scaffold(
      appBar: A2ZAppBar(
        title: 'التكامل المصرفي (Banking API)',
        subtitle: 'المواصفة قسم 9 — تكامل صريح مع بنك شريك (Sandbox)',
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
              key: ValueKey('bankmod-tab-$_activeTab'),
              initialValue: _activeTab,
              isExpanded: true,
              borderRadius: BorderRadius.circular(14),
              decoration: InputDecoration(
                labelText: 'تبويب التكامل المصرفي',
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
                _AccountsBalanceTab(key: ValueKey('bankmod-bal-$_reloadTick')),
                _PaymentInstructionTab(key: ValueKey('bankmod-pay-$_reloadTick')),
                _PaymentStatusTab(key: ValueKey('bankmod-st-$_reloadTick')),
                _StatementsTab(key: ValueKey('bankmod-str-$_reloadTick')),
                _WebhooksTab(key: ValueKey('bankmod-wh-$_reloadTick')),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// أداة مشتركة: جلب الحسابات البنكية من /admin/banks
// ============================================================
class _AccountOptions {
  final AdminFinApi api;
  _AccountOptions(this.api);

  Future<List<Map<String, dynamic>>> accounts() async {
    final res = await api.banks();
    return serverRows(res['accounts']);
  }

  static String accountLabel(Map<String, dynamic> a) =>
      '${serverText(serverMap(a['bank']), 'bankName')} (${serverText(a, 'currency')})';
}

// ============================================================
// 1) رصيد الحساب — GET /bank/accounts-balance?id=
// ============================================================
class _AccountsBalanceTab extends StatefulWidget {
  const _AccountsBalanceTab({super.key});

  @override
  State<_AccountsBalanceTab> createState() => _AccountsBalanceTabState();
}

class _AccountsBalanceTabState extends State<_AccountsBalanceTab> {
  final api = AdminFinApi.instance;
  final _options = _AccountOptions(AdminFinApi.instance);
  List<Map<String, dynamic>> accounts = [];
  String? selectedAccountId;
  Map<String, dynamic>? result;
  String? error;
  bool busy = false;
  bool querying = false;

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
      final rows = await _options.accounts();
      if (!mounted) return;
      setState(() {
        accounts = rows;
        selectedAccountId ??= rows.isNotEmpty ? serverText(rows.first, 'id') : null;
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

  Future<void> query() async {
    final acc = _selected;
    if (acc == null) {
      toast(context, 'اختر الحساب البنكي أولاً', error: true);
      return;
    }
    setState(() {
      querying = true;
      error = null;
      result = null;
    });
    try {
      final res = await api.bankAccountsBalance(bankAccountId: serverText(acc, 'id'));
      if (!mounted) return;
      setState(() => result = res);
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => querying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (accounts.isEmpty && error != null) {
      return ErrorRetryCard(label: 'تعذر جلب الحسابات البنكية', error: error, onRetry: load);
    }
    if (accounts.isEmpty && busy) {
      return const LoadingView(label: 'جارٍ جلب الحسابات البنكية من الخادم…');
    }
    if (accounts.isEmpty) {
      return const ServerEmpty(
        title: 'لا توجد حسابات بنكية على الخادم',
        sub: 'الاستعلام عن الرصيد يحتاج حساباً بنكياً نشطاً مسجلاً',
        icon: Icons.account_balance_outlined,
      );
    }

    return RefreshIndicator(
      onRefresh: load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (busy) const LinearProgressIndicator(minHeight: 2),
          if (error != null) ServerNotice(message: error!),
          ServerCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const ServerSectionHeader(
                  title: 'الاستعلام عن رصيد حساب بنكي',
                  icon: Icons.account_balance_wallet_rounded,
                  subtitle: 'المواصفة 9.1 — نتيجة لحظية فقط؛ لا تُعد دليلاً على توفر الأموال في أي لحظة لاحقة',
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: ValueKey('bal-acc-$selectedAccountId'),
                  initialValue: selectedAccountId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'الحساب البنكي',
                    prefixIcon: Icon(Icons.account_balance_rounded, size: 18),
                    border: OutlineInputBorder(),
                  ),
                  selectedItemBuilder: (ctx) => accounts
                      .map((a) => Text(
                            _AccountOptions.accountLabel(a),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ))
                      .toList(),
                  items: accounts
                      .map((a) => DropdownMenuItem(
                            value: serverText(a, 'id'),
                            child: Text(_AccountOptions.accountLabel(a),
                                maxLines: 1, overflow: TextOverflow.ellipsis),
                          ))
                      .toList(),
                  onChanged: (v) => setState(() => selectedAccountId = v),
                ),
                if (_selected != null) ...[
                  const SizedBox(height: 8),
                  ServerInfoRow(
                      label: 'حالة الحساب',
                      value: serverText(_selected!, 'status') == 'ACTIVE' ? 'نشط' : serverText(_selected!, 'status'),
                      icon: Icons.verified_rounded),
                ],
                const SizedBox(height: 14),
                ServerPrimaryButton(
                  label: querying ? 'جارٍ الاستعلام…' : 'استعلام الرصيد من البنك',
                  icon: Icons.search_rounded,
                  onPressed: querying ? null : query,
                ),
              ],
            ),
          ),
          if (result != null)
            ServerCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const ServerSectionHeader(title: 'نتيجة الاستعلام اللحظي', icon: Icons.output_rounded),
                  const SizedBox(height: 6),
                  ServerInfoRow(
                      label: 'البنك (bankReference)', value: serverText(result!, 'bankReference'), icon: Icons.account_balance_rounded),
                  ServerInfoRow(label: 'العملة', value: serverText(result!, 'currency'), icon: Icons.attach_money_rounded),
                  ServerInfoRow(
                      label: 'الرصيد الجاري',
                      value: serverMoney(result!['currentBalance']),
                      icon: Icons.savings_rounded,
                      valueColor: A2Z.primaryOf(context)),
                  ServerInfoRow(
                      label: 'آخر كشف', value: serverText(result!, 'lastStatementAt').isNotEmpty ? serverText(result!, 'lastStatementAt') : '—',
                      icon: Icons.schedule_rounded),
                  ServerInfoRow(label: 'وقت الاستعلام', value: serverText(result!, 'queriedAt'), icon: Icons.access_time_rounded),
                  const SizedBox(height: 8),
                  ServerNotice(message: serverText(result!, 'note'), error: false),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

// ============================================================
// 2) تعليمة دفع — POST /bank/payments
// ============================================================
class _PaymentInstructionTab extends StatefulWidget {
  const _PaymentInstructionTab({super.key});

  @override
  State<_PaymentInstructionTab> createState() => _PaymentInstructionTabState();
}

class _PaymentInstructionTabState extends State<_PaymentInstructionTab> {
  final api = AdminFinApi.instance;
  final _options = _AccountOptions(AdminFinApi.instance);
  final _amountCtrl = TextEditingController();
  final _purposeCtrl = TextEditingController();
  final _beneficiaryCtrl = TextEditingController();
  List<Map<String, dynamic>> accounts = [];
  String? selectedAccountId;
  String direction = 'DEBIT';
  Map<String, dynamic>? result;
  String? error;
  String? notice;
  bool busy = false;
  bool submitting = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _purposeCtrl.dispose();
    _beneficiaryCtrl.dispose();
    super.dispose();
  }

  Future<void> load() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final rows = await _options.accounts();
      if (!mounted) return;
      setState(() {
        accounts = rows;
        selectedAccountId ??= rows.isNotEmpty ? serverText(rows.first, 'id') : null;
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

  Future<void> submit() async {
    final acc = _selected;
    if (acc == null) {
      toast(context, 'اختر الحساب البنكي أولاً', error: true);
      return;
    }
    final amount = _amountCtrl.text.trim().replaceAll(',', '');
    if (amount.isEmpty || double.tryParse(amount) == null || (double.tryParse(amount) ?? 0) <= 0) {
      toast(context, 'أدخل مبلغ التعليمة (أكبر من صفر)', error: true);
      return;
    }
    final purpose = _purposeCtrl.text.trim();
    if (purpose.isEmpty) {
      toast(context, 'أدخل غرض التعليمة (إلزامي)', error: true);
      return;
    }
    setState(() {
      submitting = true;
      error = null;
      notice = null;
      result = null;
    });
    try {
      final res = await api.bankPaymentInstruction(
        bankAccountId: serverText(acc, 'id'),
        direction: direction,
        amount: amount,
        purpose: purpose,
        beneficiaryReference: _beneficiaryCtrl.text.trim(),
      );
      if (!mounted) return;
      setState(() {
        result = res;
        notice = 'قُبلت التعليمة — مرجع البنك ${serverText(res, 'bankReference')} (${serverText(res, 'status')})';
      });
      _amountCtrl.clear();
      _purposeCtrl.clear();
      _beneficiaryCtrl.clear();
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (accounts.isEmpty && error != null) {
      return ErrorRetryCard(label: 'تعذر جلب الحسابات البنكية', error: error, onRetry: load);
    }
    if (accounts.isEmpty && busy) {
      return const LoadingView(label: 'جارٍ جلب الحسابات البنكية من الخادم…');
    }
    if (accounts.isEmpty) {
      return const ServerEmpty(
        title: 'لا توجد حسابات بنكية على الخادم',
        sub: 'تعليمات الدفع تحتاج حساباً بنكياً نشطاً مسجلاً',
        icon: Icons.send_outlined,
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
          ServerCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const ServerSectionHeader(
                  title: 'تعليمة دفع للبنك (Sandbox)',
                  icon: Icons.send_rounded,
                  subtitle: 'المواصفة 9.2 — أدمن فقط؛ فحص كفاية الرصيد وتنفيذ فوري CONFIRMED على الحساب',
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: ValueKey('pay-acc-$selectedAccountId'),
                  initialValue: selectedAccountId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'الحساب البنكي المصدر',
                    prefixIcon: Icon(Icons.account_balance_rounded, size: 18),
                    border: OutlineInputBorder(),
                  ),
                  selectedItemBuilder: (ctx) => accounts
                      .map((a) => Text(
                            _AccountOptions.accountLabel(a),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ))
                      .toList(),
                  items: accounts
                      .map((a) => DropdownMenuItem(
                            value: serverText(a, 'id'),
                            child: Text(_AccountOptions.accountLabel(a),
                                maxLines: 1, overflow: TextOverflow.ellipsis),
                          ))
                      .toList(),
                  onChanged: (v) => setState(() => selectedAccountId = v),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: ValueKey('pay-dir-$direction'),
                  initialValue: direction,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'اتجاه التعليمة',
                    prefixIcon: Icon(Icons.swap_vert_rounded, size: 18),
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'DEBIT', child: Text('خصم من الحساب (DEBIT)')),
                    DropdownMenuItem(value: 'CREDIT', child: Text('إيداع للحساب (CREDIT)')),
                  ],
                  onChanged: (v) => setState(() => direction = v ?? 'DEBIT'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _amountCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  textDirection: TextDirection.ltr,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,8}')),
                  ],
                  decoration: InputDecoration(
                    labelText: 'المبلغ (${_selected != null ? serverText(_selected!, 'currency') : '…'})',
                    prefixIcon: const Icon(Icons.attach_money_rounded, size: 20),
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _purposeCtrl,
                  decoration: const InputDecoration(
                    labelText: 'غرض التعليمة (إلزامي)',
                    prefixIcon: Icon(Icons.description_outlined, size: 20),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _beneficiaryCtrl,
                  decoration: const InputDecoration(
                    labelText: 'مرجع المستفيد (اختياري)',
                    prefixIcon: Icon(Icons.person_outline_rounded, size: 20),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 14),
                ServerPrimaryButton(
                  label: submitting ? 'جارٍ إرسال التعليمة…' : 'إرسال تعليمة الدفع',
                  icon: Icons.bolt_rounded,
                  onPressed: submitting ? null : submit,
                ),
              ],
            ),
          ),
          if (result != null)
            ServerCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const ServerSectionHeader(title: 'قبول البنك للتعليمة', icon: Icons.output_rounded),
                  const SizedBox(height: 6),
                  ServerInfoRow(
                      label: 'مرجع البنك',
                      value: serverText(result!, 'bankReference'),
                      icon: Icons.tag_rounded,
                      valueColor: A2Z.okOf(context)),
                  ServerInfoRow(
                      label: 'حالة التنفيذ', value: serverText(result!, 'status'), icon: Icons.task_alt_rounded),
                  ServerInfoRow(label: 'وقت القبول', value: serverText(result!, 'acceptedAt'), icon: Icons.access_time_rounded),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

// ============================================================
// 3) حالة تعليمة دفع — GET /bank/payments-status?ref=
// ============================================================
class _PaymentStatusTab extends StatefulWidget {
  const _PaymentStatusTab({super.key});

  @override
  State<_PaymentStatusTab> createState() => _PaymentStatusTabState();
}

class _PaymentStatusTabState extends State<_PaymentStatusTab> {
  final api = AdminFinApi.instance;
  final _refCtrl = TextEditingController();
  Map<String, dynamic>? result;
  String? error;
  bool querying = false;

  @override
  void dispose() {
    _refCtrl.dispose();
    super.dispose();
  }

  Future<void> query() async {
    final ref = _refCtrl.text.trim();
    if (ref.isEmpty) {
      toast(context, 'أدخل مرجع البنك للتعليمة', error: true);
      return;
    }
    setState(() {
      querying = true;
      error = null;
      result = null;
    });
    try {
      final res = await api.bankPaymentsStatus(ref: ref);
      if (!mounted) return;
      setState(() => result = res);
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => querying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (error != null) ServerNotice(message: error!),
        ServerCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const ServerSectionHeader(
                title: 'الاستعلام عن حالة تعليمة دفع',
                icon: Icons.pending_actions_rounded,
                subtitle: 'المواصفة 9.3 — بمرجع البنك الفريد الذي عاد من تعليمة الدفع أو الإشعار',
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _refCtrl,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(
                  labelText: 'مرجع البنك (bankReference)',
                  prefixIcon: Icon(Icons.tag_rounded, size: 20),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 14),
              ServerPrimaryButton(
                label: querying ? 'جارٍ الاستعلام…' : 'استعلام الحالة',
                icon: Icons.search_rounded,
                onPressed: querying ? null : query,
              ),
            ],
          ),
        ),
        if (result != null)
          ServerCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const ServerSectionHeader(title: 'حالة التعليمة', icon: Icons.output_rounded),
                const SizedBox(height: 6),
                ServerInfoRow(
                    label: 'مرجع البنك', value: serverText(result!, 'bankReference'), icon: Icons.tag_rounded),
                ServerInfoRow(
                    label: 'حالة البنك',
                    value: serverText(result!, 'status'),
                    icon: Icons.traffic_rounded,
                    valueColor: serverText(result!, 'status') == 'CONFIRMED'
                        ? A2Z.okOf(context)
                        : A2Z.warnOf(context)),
                ServerInfoRow(
                    label: 'الاتجاه',
                    value: serverText(result!, 'direction') == 'DEBIT' ? 'خصم (DEBIT)' : 'إيداع (CREDIT)',
                    icon: Icons.swap_vert_rounded),
                ServerInfoRow(
                    label: 'المبلغ',
                    value: '${serverMoney(result!['amount'])} ${serverText(result!, 'currency')}',
                    icon: Icons.attach_money_rounded,
                    valueColor: A2Z.primaryOf(context)),
                ServerInfoRow(label: 'تاريخ القيمة', value: serverText(result!, 'valueDate'), icon: Icons.calendar_today_rounded),
                ServerInfoRow(label: 'البيان', value: serverText(result!, 'narrative'), icon: Icons.notes_rounded),
                ServerInfoRow(
                    label: 'دفعة التسوية المرتبطة',
                    value: serverText(result!, 'settlementBatchId').isNotEmpty ? serverText(result!, 'settlementBatchId') : '—',
                    icon: Icons.link_rounded),
              ],
            ),
          ),
        if (result == null && !querying)
          const ServerEmpty(
            title: 'لم يُستعلم عن تعليمة بعد',
            sub: 'أدخل مرجع البنك أعلاه — مرجع BNK-… يُعاد من تعليمات الدفع وإشعارات البنك',
            icon: Icons.query_stats_rounded,
          ),
      ],
    );
  }
}

// ============================================================
// 4) كشف حساب الحركات — GET /bank/statements?accountId=&from=&to=
// ============================================================
class _StatementsTab extends StatefulWidget {
  const _StatementsTab({super.key});

  @override
  State<_StatementsTab> createState() => _StatementsTabTabState();
}

class _StatementsTabTabState extends State<_StatementsTab> {
  final api = AdminFinApi.instance;
  final _options = _AccountOptions(AdminFinApi.instance);
  final _fromCtrl = TextEditingController();
  final _toCtrl = TextEditingController();
  List<Map<String, dynamic>> accounts = [];
  String? selectedAccountId;
  Map<String, dynamic>? data;
  String? error;
  bool busy = false;
  bool querying = false;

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
      final rows = await _options.accounts();
      if (!mounted) return;
      setState(() {
        accounts = rows;
        selectedAccountId ??= rows.isNotEmpty ? serverText(rows.first, 'id') : null;
      });
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> query() async {
    if (selectedAccountId == null) {
      toast(context, 'اختر الحساب البنكي أولاً', error: true);
      return;
    }
    setState(() {
      querying = true;
      error = null;
    });
    try {
      final res = await api.bankStatements(
        accountId: selectedAccountId!,
        from: _fromCtrl.text.trim().isNotEmpty ? _fromCtrl.text.trim() : null,
        to: _toCtrl.text.trim().isNotEmpty ? _toCtrl.text.trim() : null,
      );
      if (!mounted) return;
      setState(() => data = res);
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => querying = false);
    }
  }

  static String _trimDate(String raw) =>
      raw.length > 10 ? raw.substring(0, 10) : raw;

  @override
  Widget build(BuildContext context) {
    if (accounts.isEmpty && error != null) {
      return ErrorRetryCard(label: 'تعذر جلب الحسابات البنكية', error: error, onRetry: load);
    }
    if (accounts.isEmpty && busy) {
      return const LoadingView(label: 'جارٍ جلب الحسابات البنكية من الخادم…');
    }
    if (accounts.isEmpty) {
      return const ServerEmpty(
        title: 'لا توجد حسابات بنكية على الخادم',
        sub: 'كشف الحركات يحتاج حساباً بنكياً مسجلاً',
        icon: Icons.receipt_long_outlined,
      );
    }

    final account = serverMap(data?['account']);
    final transactions = serverRows(data?['transactions']);

    return RefreshIndicator(
      onRefresh: load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (busy) const LinearProgressIndicator(minHeight: 2),
          if (error != null) ServerNotice(message: error!),
          ServerCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const ServerSectionHeader(
                  title: 'كشف حركات الحساب البنكي',
                  icon: Icons.receipt_long_rounded,
                  subtitle: 'المواصفة 9.5 — حتى 200 حركة بترتيب تاريخ القيمة تنازلياً',
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: ValueKey('str-acc-$selectedAccountId'),
                  initialValue: selectedAccountId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'الحساب البنكي',
                    prefixIcon: Icon(Icons.account_balance_rounded, size: 18),
                    border: OutlineInputBorder(),
                  ),
                  selectedItemBuilder: (ctx) => accounts
                      .map((a) => Text(
                            _AccountOptions.accountLabel(a),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ))
                      .toList(),
                  items: accounts
                      .map((a) => DropdownMenuItem(
                            value: serverText(a, 'id'),
                            child: Text(_AccountOptions.accountLabel(a),
                                maxLines: 1, overflow: TextOverflow.ellipsis),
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
                        keyboardType: TextInputType.datetime,
                        decoration: const InputDecoration(
                          labelText: 'من تاريخ (YYYY-MM-DD)',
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
                        keyboardType: TextInputType.datetime,
                        decoration: const InputDecoration(
                          labelText: 'إلى تاريخ (YYYY-MM-DD)',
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
                  label: querying ? 'جارٍ جلب الكشف…' : 'جلب كشف الحركات',
                  icon: Icons.download_rounded,
                  onPressed: querying ? null : query,
                ),
              ],
            ),
          ),
          if (account.isNotEmpty) ...[
            ServerCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const ServerSectionHeader(title: 'بيانات الحساب', icon: Icons.credit_card_rounded),
                  const SizedBox(height: 6),
                  ServerInfoRow(label: 'البنك', value: serverText(account, 'bankName'), icon: Icons.account_balance_rounded),
                  ServerInfoRow(label: 'العملة', value: serverText(account, 'currency'), icon: Icons.attach_money_rounded),
                  ServerInfoRow(
                      label: 'الغرض', value: serverText(account, 'purpose'), icon: Icons.category_rounded),
                  ServerInfoRow(
                      label: 'رصيد الكشف الجاري',
                      value: serverMoney(account['currentBalance']),
                      icon: Icons.savings_rounded,
                      valueColor: A2Z.primaryOf(context)),
                  ServerInfoRow(
                      label: 'آخر كشف',
                      value: serverText(account, 'lastStatementAt').isNotEmpty ? serverText(account, 'lastStatementAt') : '—',
                      icon: Icons.schedule_rounded),
                ],
              ),
            ),
            ServerSectionHeader(
                title: 'الحركات (${transactions.length})', icon: Icons.receipt_rounded),
            if (transactions.isEmpty)
              const ServerEmpty(
                title: 'لا حركات في هذه الفترة',
                sub: 'عدّل نطاق التاريخ أو أرسل إشعاراً بنكياً ليظهر هنا',
                icon: Icons.receipt_outlined,
              ),
            if (transactions.isNotEmpty)
              Container(
                constraints: const BoxConstraints(maxHeight: 420),
                decoration: BoxDecoration(
                  color: A2Z.surfaceOf(context),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: A2Z.lineOf(context)),
                ),
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  itemCount: transactions.length,
                  separatorBuilder: (_, __) => Divider(height: 1, color: A2Z.lineOf(context)),
                  itemBuilder: (context, i) {
                    final t = transactions[i];
                    final credit = serverText(t, 'direction') == 'CREDIT';
                    final status = serverText(t, 'bankStatus');
                    return ListTile(
                      dense: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                      leading: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: (credit ? A2Z.okOf(context) : A2Z.destructiveOf(context)).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: Icon(
                          credit ? Icons.south_west_rounded : Icons.north_east_rounded,
                          size: 17,
                          color: credit ? A2Z.okOf(context) : A2Z.destructiveOf(context),
                        ),
                      ),
                      title: Text(
                        '${serverMoney(t['amount'])} ${serverText(t, 'currency')}'
                        '${serverText(t, 'narrative').isNotEmpty ? ' — ${serverText(t, 'narrative')}' : ''}',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: A2Z.inkOf(context)),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        '${_trimDate(serverText(t, 'valueDate'))} • ${serverText(t, 'bankReference')}'
                        '${serverText(t, 'settlementBatchId').isNotEmpty ? ' • دفعة' : ''}',
                        style: TextStyle(fontSize: 10, fontFamily: 'monospace', color: A2Z.ink3Of(context)),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: StatusChip(
                        status == 'CONFIRMED' ? 'مؤكد' : status,
                        tone: status == 'CONFIRMED' ? 'ok' : 'warn',
                        small: true,
                      ),
                    );
                  },
                ),
              ),
          ],
        ],
      ),
    );
  }
}

// ============================================================
// 5) إشعار بنكي موقّع — POST /bank/webhooks
// ============================================================
class _WebhooksTab extends StatefulWidget {
  const _WebhooksTab({super.key});

  @override
  State<_WebhooksTab> createState() => _WebhooksTabState();
}

class _WebhooksTabState extends State<_WebhooksTab> {
  final api = AdminFinApi.instance;
  final _options = _AccountOptions(AdminFinApi.instance);
  final _referenceCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _valueDateCtrl = TextEditingController();
  final _signatureCtrl = TextEditingController();
  final _narrativeCtrl = TextEditingController();
  List<Map<String, dynamic>> accounts = [];
  String? selectedAccountId;
  String direction = 'CREDIT';
  Map<String, dynamic>? result;
  String? error;
  String? notice;
  bool busy = false;
  bool submitting = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    _referenceCtrl.dispose();
    _amountCtrl.dispose();
    _valueDateCtrl.dispose();
    _signatureCtrl.dispose();
    _narrativeCtrl.dispose();
    super.dispose();
  }

  Future<void> load() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final rows = await _options.accounts();
      if (!mounted) return;
      setState(() {
        accounts = rows;
        selectedAccountId ??= rows.isNotEmpty ? serverText(rows.first, 'id') : null;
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

  Future<void> submit() async {
    final acc = _selected;
    if (acc == null) {
      toast(context, 'اختر الحساب البنكي أولاً', error: true);
      return;
    }
    final amount = _amountCtrl.text.trim().replaceAll(',', '');
    if (amount.isEmpty || double.tryParse(amount) == null || (double.tryParse(amount) ?? 0) <= 0) {
      toast(context, 'أدخل مبلغ الإشعار (أكبر من صفر)', error: true);
      return;
    }
    final reference = _referenceCtrl.text.trim();
    if (reference.isEmpty) {
      toast(context, 'مرجع البنك إلزامي لهذا الإشعار', error: true);
      return;
    }
    final valueDate = _valueDateCtrl.text.trim();
    if (valueDate.isEmpty) {
      toast(context, 'تاريخ القيمة إلزامي (YYYY-MM-DD)', error: true);
      return;
    }
    final signature = _signatureCtrl.text.trim();
    if (signature.isEmpty) {
      toast(context, 'التوقيع الرقمي (HMAC) إلزامي — الخادم يتحقق منه فوراً', error: true);
      return;
    }
    setState(() {
      submitting = true;
      error = null;
      notice = null;
      result = null;
    });
    try {
      final res = await api.bankWebhook(
        bankAccountId: serverText(acc, 'id'),
        bankReference: reference,
        direction: direction,
        amount: amount,
        valueDate: valueDate,
        signature: signature,
        narrative: _narrativeCtrl.text.trim(),
      );
      if (!mounted) return;
      final created = serverBool(res['created']);
      final matched = serverRows(res['matchedClaimIds']);
      setState(() {
        result = res;
        notice = created
            ? 'قُبل الإشعار الموقّع وسُجّل${matched.isNotEmpty ? ' — طابق ${matched.length} مطالبة إيداع معلقة' : ''}'
            : 'إشعار مكرر — المعاملة موجودة سابقاً بذلك المرجع (idempotent)';
      });
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (accounts.isEmpty && error != null) {
      return ErrorRetryCard(label: 'تعذر جلب الحسابات البنكية', error: error, onRetry: load);
    }
    if (accounts.isEmpty && busy) {
      return const LoadingView(label: 'جارٍ جلب الحسابات البنكية من الخادم…');
    }
    if (accounts.isEmpty) {
      return const ServerEmpty(
        title: 'لا توجد حسابات بنكية على الخادم',
        sub: 'استقبال الإشعارات الموقّعة يحتاج حساباً بنكياً نشطاً',
        icon: Icons.mark_email_unread_outlined,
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
          ServerCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const ServerSectionHeader(
                  title: 'إشعار بنكي موقّع (Webhook)',
                  icon: Icons.mark_email_read_rounded,
                  subtitle:
                      'المواصفة 9.4 — نقطة عامة للبنك الشريك (بلا جلسة أدمن): الأمان من التوقيع الرقمي HMAC-SHA256 الذي ينتجه البنك',
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: ValueKey('wh-acc-$selectedAccountId'),
                  initialValue: selectedAccountId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'الحساب البنكي المستقبل',
                    prefixIcon: Icon(Icons.account_balance_rounded, size: 18),
                    border: OutlineInputBorder(),
                  ),
                  selectedItemBuilder: (ctx) => accounts
                      .map((a) => Text(
                            _AccountOptions.accountLabel(a),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ))
                      .toList(),
                  items: accounts
                      .map((a) => DropdownMenuItem(
                            value: serverText(a, 'id'),
                            child: Text(_AccountOptions.accountLabel(a),
                                maxLines: 1, overflow: TextOverflow.ellipsis),
                          ))
                      .toList(),
                  onChanged: (v) => setState(() => selectedAccountId = v),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: ValueKey('wh-dir-$direction'),
                  initialValue: direction,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'اتجاه الحركة',
                    prefixIcon: Icon(Icons.swap_vert_rounded, size: 18),
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'CREDIT', child: Text('وارد (CREDIT)')),
                    DropdownMenuItem(value: 'DEBIT', child: Text('صادر (DEBIT)')),
                  ],
                  onChanged: (v) => setState(() => direction = v ?? 'CREDIT'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _referenceCtrl,
                  textDirection: TextDirection.ltr,
                  decoration: const InputDecoration(
                    labelText: 'مرجع البنك (bankReference — إلزامي)',
                    prefixIcon: Icon(Icons.tag_rounded, size: 20),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _amountCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  textDirection: TextDirection.ltr,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,8}')),
                  ],
                  decoration: InputDecoration(
                    labelText: 'المبلغ (${_selected != null ? serverText(_selected!, 'currency') : '…'})',
                    prefixIcon: const Icon(Icons.attach_money_rounded, size: 20),
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _valueDateCtrl,
                  textDirection: TextDirection.ltr,
                  decoration: const InputDecoration(
                    labelText: 'تاريخ القيمة (YYYY-MM-DD — إلزامي)',
                    prefixIcon: Icon(Icons.calendar_today_rounded, size: 20),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _signatureCtrl,
                  textDirection: TextDirection.ltr,
                  decoration: const InputDecoration(
                    labelText: 'التوقيع الرقمي HMAC (hex — إلزامي)',
                    prefixIcon: Icon(Icons.key_rounded, size: 20),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _narrativeCtrl,
                  decoration: const InputDecoration(
                    labelText: 'البيان/اسم المُحوِّل (اختياري — يطابق مطالبات الإيداع)',
                    prefixIcon: Icon(Icons.notes_rounded, size: 20),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 14),
                ServerPrimaryButton(
                  label: submitting ? 'جارٍ إرسال الإشعار…' : 'إرسال الإشعار الموقّع',
                  icon: Icons.vpn_key_rounded,
                  onPressed: submitting ? null : submit,
                ),
              ],
            ),
          ),
          if (result != null)
            ServerCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const ServerSectionHeader(title: 'نتيجة معالجة الإشعار', icon: Icons.output_rounded),
                  const SizedBox(height: 6),
                  ServerInfoRow(
                      label: 'سُجّل إشعار جديد',
                      value: serverBool(result!['created']) ? 'نعم' : 'لا — مكرر بالمرجع',
                      icon: Icons.fiber_new_rounded,
                      valueColor: serverBool(result!['created']) ? A2Z.okOf(context) : A2Z.warnOf(context)),
                  if (serverText(result!, 'transactionId').isNotEmpty)
                    ServerInfoRow(
                        label: 'معرف المعاملة البنكية',
                        value: serverText(result!, 'transactionId'),
                        icon: Icons.numbers_rounded),
                  ServerInfoRow(
                      label: 'مطالبات إيداع مطابقة',
                      value: '${serverRows(result!['matchedClaimIds']).length} مطالبة',
                      icon: Icons.link_rounded),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
