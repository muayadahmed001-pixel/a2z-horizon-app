// ============================================================
// A2Z HORIZON — المصرفية والخزينة الرقابية (Screen 14 — طبقة الخادم)
// تغطية كاملة لإجراءات الخادم في /api/admin:
//   1) banking-overview — المحافظ الرقابية الست
//   2) banks — سجل الدول والكيانات والبنوك والحسابات
//   3) bank-account-statement — تحديث رصيد كشف البنك (مدخل المطابقة)
//   4) trust-overview — الأمانة والتغطية بالعامية + ختم الشهادة
//   5) bank-event — محاكي إشعار بنكي وارد
// بيانات حقيقية فقط من AdminFinApi — لا مصدر محلي ولا بيانات وهمية.
// merge(v16.53.1): أُخذت إعادة بناء main الكاملة للشاشة (الخادم هو المصدر الوحيد) — تعديلات
// فرعنا في هذا الملف كانت تمريرة التصميم فقط (أوزان 800/900 ← 600) وطُبّقت على سطور main
// الجديدة كي لا تضيع لغة الواجهة الموحدة؛ لا تغيير في أي منطق مالي
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/theme.dart';
import '../../data/api/admin_fin_api.dart';
import '../../state/app_state.dart';
import '../common/server_ui_kit.dart';
import '../common/widgets.dart';
import 'admin_treasury_view.dart';

class AdminBankingView extends StatefulWidget {
  const AdminBankingView({super.key});

  @override
  State<AdminBankingView> createState() => _AdminBankingViewState();
}

class _AdminBankingViewState extends State<AdminBankingView> {
  int _activeTab = 0;
  int _reloadTick = 0;

  static const _tabLabels = [
    'المحافظ الرقابية الست',
    'سجل البنوك والحسابات',
    'تحديث كشوف البنوك',
    'الأمانة والتغطية',
    'إشعار بنكي وارد',
  ];
  static const _tabIcons = [
    Icons.account_balance_wallet_rounded,
    Icons.account_balance_rounded,
    Icons.receipt_long_rounded,
    Icons.verified_user_outlined,
    Icons.notifications_active_outlined,
  ];

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();

    // حارس الجلسة: شاشة إدارية خادمية — بلا جلسة لا معنى لأي طلب
    if (app.me == null) {
      return Scaffold(
        appBar: A2ZAppBar(title: 'المصرفية والخزينة الرقابية'),
        body: const Center(
          child: Text('يرجى تسجيل الدخول أولاً — هذه الشاشة تعمل بالخادم فقط',
              style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w600)),
        ),
      );
    }

    return Scaffold(
      appBar: A2ZAppBar(
        title: 'المصرفية والخزينة الرقابية',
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
          // مدخل خزينة الرسوم والمطالبات (مطالبات الإيداع/طلبات الصرف/الرسوم المعلقة)
          _TreasuryEntryCard(
            onTap: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const AdminTreasuryView())),
          ),
          // شريط التبويبات — قائمة منسدلة واحدة (نمط v16.45 QA)
          Container(
            color: A2Z.surfaceOf(context),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: DropdownButtonFormField<int>(
              key: ValueKey('banking-tab-$_activeTab'),
              initialValue: _activeTab,
              isExpanded: true,
              borderRadius: BorderRadius.circular(14),
              decoration: InputDecoration(
                labelText: 'تبويب طبقة المصرفية',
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
                _MonitoringWalletsTab(key: ValueKey('banking-mon-$_reloadTick')),
                _BanksRegistryTab(key: ValueKey('banking-reg-$_reloadTick')),
                _StatementUpdateTab(key: ValueKey('banking-stmt-$_reloadTick')),
                _TrustOverviewTab(key: ValueKey('banking-trust-$_reloadTick')),
                _BankEventTab(key: ValueKey('banking-evt-$_reloadTick')),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// مدخل خزينة الرسوم والمطالبات — بطاقة تنقل واحدة أعلى طبقة المصرفية
// ============================================================
class _TreasuryEntryCard extends StatelessWidget {
  final VoidCallback onTap;
  const _TreasuryEntryCard({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tint = cs.primary;
    return Semantics(
      button: true,
      label: 'خزينة الرسوم والمطالبات',
      child: Material(
        color: A2Z.surfaceOf(context),
        child: InkWell(
          onTap: onTap,
          child: Container(
            margin: const EdgeInsets.fromLTRB(16, 12, 16, 10),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            constraints: const BoxConstraints(minHeight: 56),
            decoration: BoxDecoration(
              color: tint.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: tint.withValues(alpha: 0.35)),
            ),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration:
                      BoxDecoration(color: tint.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(10)),
                  child: Icon(Icons.volunteer_activism_rounded, color: tint, size: 19),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('خزينة الرسوم والمطالبات',
                          style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w600, fontSize: 13, color: A2Z.inkOf(context))),
                      Text(
                        'مطالبات الإيداع وطلبات الصرف والرسوم المعلقة',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontFamily: 'A2Z', fontSize: 10.5, color: A2Z.ink3Of(context)),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_left_rounded, color: cs.onSurfaceVariant, size: 22),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ============================================================
// تبويب مشترك: أداة جلب الحسابات البنكية من /admin/banks
// ============================================================
class _BankRegistryLoader {
  final AdminFinApi api;
  _BankRegistryLoader(this.api);

  /// الحسابات البنكية (بنكها مضمّن) من رد /admin/banks
  Future<List<Map<String, dynamic>>> accounts() async {
    final res = await api.banks();
    return serverRows(res['accounts']);
  }
}

// ============================================================
// 1) المحافظ الرقابية الست — GET /admin/banking-overview
// ============================================================
class _MonitoringWalletsTab extends StatefulWidget {
  const _MonitoringWalletsTab({super.key});

  @override
  State<_MonitoringWalletsTab> createState() => _MonitoringWalletsTabState();
}

class _MonitoringWalletsTabState extends State<_MonitoringWalletsTab> {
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
      final res = await api.bankingOverview();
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
      return ErrorRetryCard(
          label: 'تعذر تجميع أرصدة المحافظ الرقابية', error: error, onRetry: load);
    }
    if (data == null) {
      return const LoadingView(label: 'جارٍ تجميع أرصدة المحافظ الرقابية من الخادم…');
    }

    final settleable = serverRows(data!['merchantSettleable']);
    final providers = serverRows(data!['providerBalances']);
    final settled = serverRows(data!['totalSettled']);
    final depWith = serverRows(data!['totalDepositWithdraw']);
    final exchanged = serverRows(data!['exchangedSpent']);
    final reserved = serverRows(data!['reservedTotal']);
    final savings = serverMap(data!['savingsGrams']);

    return RefreshIndicator(
      onRefresh: load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (busy) const LinearProgressIndicator(minHeight: 2),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF0A1F44), Color(0xFF1565C0)],
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
              ),
              borderRadius: BorderRadius.circular(18),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('المحافظ الرقابية الست — عين الإدارة على كل ريال',
                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 15)),
                SizedBox(height: 4),
                Text(
                  'شاشات منفصلة تكشف أي خلل فوراً دون أن يمس ميزان المراجعة — مجمَّعة من الدفتر مباشرة على الخادم',
                  style: TextStyle(color: Colors.white70, fontSize: 11),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          _PocketCard(
            icon: Icons.storefront_rounded,
            title: 'رصيد قابل للتسوية — التجار',
            emptyText: 'لا مستحقات حالياً',
            rows: [
              for (final m in settleable)
                _CurrencyRow(
                  label: '${serverInt(m['wallets']) ?? 0} مركز تاجر',
                  amount: serverMoney(m['amount']),
                  currency: serverText(m, 'currency'),
                  color: A2Z.okOf(context),
                ),
            ],
          ),
          _PocketCard(
            icon: Icons.account_balance_rounded,
            title: 'رصيد مزودي الخدمات (قابل للتسديد / محجوز)',
            emptyText: 'لا أرصدة مزودين',
            rows: [
              for (final p in providers)
                _CurrencyRow(
                  label:
                      'قابل للتسديد ${serverMoney(p['settleable'])} • محجوز ${serverMoney(p['reserved'])}',
                  amount: serverMoney(p['settleable']),
                  currency: serverText(p, 'currency'),
                  color: A2Z.primaryOf(context),
                ),
            ],
          ),
          _PocketCard(
            icon: Icons.check_circle_outline_rounded,
            title: 'إجمالي التسويات المنفذة (المحروقة)',
            emptyText: 'لا تسويات منفذة بعد',
            rows: [
              for (final s in settled)
                _CurrencyRow(
                  label: '${serverInt(s['batches']) ?? 0} دفعة بنكية',
                  amount: serverMoney(s['amount']),
                  currency: serverText(s, 'currency'),
                  color: A2Z.okOf(context),
                ),
            ],
          ),
          _PocketCard(
            icon: Icons.swap_vert_rounded,
            title: 'إجمالي التغذية والاسترداد (دائن مقابل مدين)',
            emptyText: 'لا حركات بعد',
            rows: [
              for (final d in depWith)
                _DualRow(
                  currency: serverText(d, 'currency'),
                  firstLabel: 'تغذية (دائن)',
                  firstValue: serverMoney(d['deposits']),
                  secondLabel: 'استرداد (مدين)',
                  secondValue: serverMoney(d['withdraws']),
                ),
            ],
          ),
          _PocketCard(
            icon: Icons.currency_exchange_rounded,
            title: 'المبدَّل والمصروف من الجيوب',
            emptyText: 'لا حركات بعد',
            rows: [
              for (final e in exchanged)
                _DualRow(
                  currency: serverText(e, 'currency'),
                  firstLabel: 'تبديل',
                  firstValue: serverMoney(e['exchanged']),
                  secondLabel: 'صرف',
                  secondValue: serverMoney(e['spent']),
                ),
            ],
          ),
          _SavingsCard(savings: savings),
          if (reserved.isNotEmpty) ...[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: A2Z.infoSoftOf(context),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: A2Z.infoOf(context).withValues(alpha: 0.35)),
              ),
              child: Row(
                children: [
                  Icon(Icons.lock_clock_rounded, size: 16, color: A2Z.primaryOf(context)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'الأموال المحجوزة حالياً لخدمات قيد الإغلاق: ${reserved.map((r) => "${serverMoney(r['amount'])} ${serverText(r, 'currency')} (${serverInt(r['count']) ?? 0} حجز)").join(' • ')} — محمية من أي صرف آخر',
                      style: TextStyle(fontSize: 11, color: A2Z.primaryOf(context), fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          Center(
            child: Text('أرصدة مجمَّعة من الدفتر المحاسبي على الخادم مباشرة — لا مصدر ثاني',
                style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context), fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// 2) سجل البنوك والحسابات — GET /admin/banks
// ============================================================
class _BanksRegistryTab extends StatefulWidget {
  const _BanksRegistryTab({super.key});

  @override
  State<_BanksRegistryTab> createState() => _BanksRegistryTabState();
}

class _BanksRegistryTabState extends State<_BanksRegistryTab> {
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
      final res = await api.banks();
      if (!mounted) return;
      setState(() => data = res);
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  static const _purposeNames = {
    'TRUST': 'أمانة العملاء',
    'LOCAL_SETTLEMENT': 'تسوية محلي',
    'CROSS_BORDER_SETTLEMENT': 'تسوية عابر للحدود',
    'OPERATING': 'تشغيل الشركة',
  };

  static const _integrationNames = {
    'API': 'تكامل API',
    'FILES': 'ملفات كشوف',
    'SANDBOX': 'بنك تجريبي',
    'MANUAL': 'يدوي',
  };

  @override
  Widget build(BuildContext context) {
    if (data == null && error != null) {
      return ErrorRetryCard(label: 'تعذر جلب سجل البنوك والحسابات', error: error, onRetry: load);
    }
    if (data == null) {
      return const LoadingView(label: 'جارٍ جلب سجل البنوك والحسابات…');
    }

    final countries = serverRows(data!['countries']);
    final banks = serverRows(data!['banks']);
    final accounts = serverRows(data!['accounts']);
    final entities = serverRows(data!['legalEntities']);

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
                const ServerSectionHeader(
                  title: 'سجل الدول والبنوك والحسابات',
                  icon: Icons.account_balance_rounded,
                  subtitle: 'المواصفة 5.1 — الحسابات البنكية بالأغراض المعتمدة وأرقام مقنعة فقط',
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final c in countries)
                      InputChip(
                        backgroundColor: A2Z.softBgOf(context),
                        side: BorderSide(color: A2Z.lineOf(context)),
                        label: Text(
                          '${serverText(c, 'isoCode')} — ${serverText(c, 'name')}'
                          ' (${serverInt(serverMap(c['_count'])['banks']) ?? 0} بنك)',
                          style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: A2Z.inkOf(context)),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                ServerInfoRow(
                    label: 'عدد البنوك المسجلة', value: '${banks.length}', icon: Icons.account_balance_outlined),
                ServerInfoRow(
                    label: 'عدد الحسابات البنكية', value: '${accounts.length}', icon: Icons.credit_card_rounded),
                ServerInfoRow(
                    label: 'عدد الكيانات القانونية', value: '${entities.length}', icon: Icons.business_rounded),
              ],
            ),
          ),

          const ServerSectionHeader(title: 'الحسابات البنكية بالأغراض المعتمدة', icon: Icons.credit_card_rounded),
          if (accounts.isEmpty)
            const ServerEmpty(
              title: 'لا توجد حسابات بنكية مسجلة',
              sub: 'سجل البنوك يُدار من الخادم — عند تسجيل أول حساب سيظهر هنا',
              icon: Icons.account_balance_outlined,
            ),
          for (final a in accounts) _buildAccountCard(context, a),

          if (entities.isNotEmpty) ...[
            const SizedBox(height: 8),
            const ServerSectionHeader(title: 'الكيانات القانونية المالكة', icon: Icons.business_rounded),
            for (final e in entities)
              ServerCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(serverText(e, 'legalName'),
                              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: A2Z.inkOf(context))),
                        ),
                        StatusChip(
                          serverText(e, 'regulatoryStatus') == 'APPROVED' ? 'معتمد' : 'قيد التقييم',
                          tone: serverText(e, 'regulatoryStatus') == 'APPROVED' ? 'ok' : 'warn',
                          small: true,
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ServerInfoRow(
                        label: 'الدولة', value: serverText(serverMap(e['country']), 'isoCode'), icon: Icons.public_rounded),
                    ServerInfoRow(
                        label: 'رقم التسجيل', value: serverText(e, 'registrationNumber'), icon: Icons.numbers_rounded),
                    if (serverText(e, 'licenseType').isNotEmpty)
                      ServerInfoRow(
                          label: 'نوع الترخيص', value: serverText(e, 'licenseType'), icon: Icons.workspace_premium_outlined),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildAccountCard(BuildContext context, Map<String, dynamic> a) {
    final bank = serverMap(a['bank']);
    final bankCountry = serverMap(bank['country']);
    final purpose = serverText(a, 'accountPurpose');
    final purposeColor = switch (purpose) {
      'TRUST' => A2Z.okOf(context),
      'LOCAL_SETTLEMENT' => A2Z.primaryOf(context),
      'CROSS_BORDER_SETTLEMENT' => A2Z.primaryOf(context),
      'OPERATING' => A2Z.warnOf(context),
      _ => A2Z.inkSoftOf(context),
    };
    final integration = serverText(bank, 'integrationType');

    return ServerCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Icon(Icons.account_balance_rounded, color: A2Z.primaryOf(context), size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        serverText(bank, 'bankName'),
                        style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5, color: A2Z.inkOf(context)),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: purposeColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: purposeColor.withValues(alpha: 0.3)),
                ),
                child: Text(_purposeNames[purpose] ?? purpose,
                    style: TextStyle(color: purposeColor, fontSize: 10, fontWeight: FontWeight.w600)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ServerInfoRow(
              label: 'الدولة',
              value: '${serverText(bankCountry, 'isoCode')} / ${serverText(a, 'countryCode')}',
              icon: Icons.public_rounded),
          ServerInfoRow(
              label: 'العملة', value: serverText(a, 'currency'), icon: Icons.attach_money_rounded),
          ServerInfoRow(
              label: 'رقم الحساب (مقنّع)',
              value: serverText(a, 'maskedAccountNumber').isNotEmpty ? serverText(a, 'maskedAccountNumber') : '—',
              icon: Icons.pin_rounded),
          ServerInfoRow(
              label: 'حالة الحساب',
              value: serverText(a, 'status') == 'ACTIVE' ? 'نشط' : serverText(a, 'status'),
              icon: Icons.verified_rounded),
          ServerInfoRow(
              label: 'نوع التكامل', value: _integrationNames[integration] ?? integration, icon: Icons.api_rounded),
          ServerInfoRow(
              label: 'اتصال البنك',
              value: serverText(bank, 'connectionStatus') == 'CONNECTED' ? 'متصل' : serverText(bank, 'connectionStatus'),
              icon: Icons.router_rounded),
          const Divider(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('رصيد كشف البنك الرسمي', style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context))),
                  Text(
                    '${serverMoney(a['currentBalance'])} ${serverText(a, 'currency')}',
                    style: TextStyle(
                        fontWeight: FontWeight.w600, fontSize: 15, color: A2Z.inkOf(context), fontFamily: 'monospace'),
                  ),
                ],
              ),
              Text(
                serverText(a, 'lastStatementAt').isNotEmpty
                    ? 'آخر كشف: ${serverText(a, 'lastStatementAt').substring(0, serverText(a, 'lastStatementAt').length > 10 ? 10 : serverText(a, 'lastStatementAt').length)}'
                    : 'لا كشف سابق',
                style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ============================================================
// 3) تحديث رصيد كشف البنك — POST /admin/bank-account-statement
// ============================================================
class _StatementUpdateTab extends StatefulWidget {
  const _StatementUpdateTab({super.key});

  @override
  State<_StatementUpdateTab> createState() => _StatementUpdateTabState();
}

class _StatementUpdateTabState extends State<_StatementUpdateTab> {
  final api = AdminFinApi.instance;
  final _balanceCtrl = TextEditingController();
  final _loader = _BankRegistryLoader(AdminFinApi.instance);
  List<Map<String, dynamic>> accounts = [];
  String? selectedAccountId;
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
    _balanceCtrl.dispose();
    super.dispose();
  }

  Future<void> load() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final rows = await _loader.accounts();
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
    final balance = _balanceCtrl.text.trim().replaceAll(',', '');
    if (balance.isEmpty || double.tryParse(balance) == null || (double.tryParse(balance) ?? 0) < 0) {
      toast(context, 'أدخل رصيد كشف رقمياً صحيحاً غير سالب', error: true);
      return;
    }
    setState(() {
      submitting = true;
      notice = null;
    });
    try {
      await api.bankAccountStatement(
          bankAccountId: serverText(acc, 'id'), balance: balance);
      if (!mounted) return;
      setState(() => notice = 'تم تحديث رصيد كشف ${serverText(serverMap(acc['bank']), 'bankName')} إلى $balance ${serverText(acc, 'currency')}');
      await load();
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
        sub: 'تحديث رصيد الكشف يحتاج حساباً بنكياً مسجلاً — سجله من إدارة البنوك على الخادم',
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
          if (notice != null) ServerNotice(message: notice!, error: false),
          ServerCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const ServerSectionHeader(
                  title: 'تحديث رصيد كشف البنك',
                  icon: Icons.receipt_long_rounded,
                  subtitle: 'المواصفة 9.5 — الرصيد من كشف البنك الرسمي يُستخدم مدخلاً للمطابقة البنكية، ولا يعدل أي قيد دفتري',
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: ValueKey('stmt-acc-$selectedAccountId'),
                  initialValue: selectedAccountId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'الحساب البنكي',
                    prefixIcon: Icon(Icons.account_balance_rounded, size: 18),
                    border: OutlineInputBorder(),
                  ),
                  selectedItemBuilder: (ctx) => accounts
                      .map((a) => Text(
                            '${serverText(serverMap(a['bank']), 'bankName')} (${serverText(a, 'currency')})',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ))
                      .toList(),
                  items: accounts
                      .map((a) => DropdownMenuItem(
                            value: serverText(a, 'id'),
                            child: Text(
                              '${serverText(serverMap(a['bank']), 'bankName')} (${serverText(a, 'currency')}) — ${_BanksRegistryTabState._purposeNames[serverText(a, 'accountPurpose')] ?? serverText(a, 'accountPurpose')}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ))
                      .toList(),
                  onChanged: (v) => setState(() => selectedAccountId = v),
                ),
                const SizedBox(height: 12),
                if (_selected != null) ...[
                  ServerInfoRow(
                      label: 'الرصيد الحالي بالكشف',
                      value: '${serverMoney(_selected!['currentBalance'])} ${serverText(_selected!, 'currency')}',
                      icon: Icons.savings_outlined),
                  ServerInfoRow(
                      label: 'آخر تحديث للكشف',
                      value: serverText(_selected!, 'lastStatementAt').isNotEmpty
                          ? serverText(_selected!, 'lastStatementAt')
                          : 'لا كشف سابق',
                      icon: Icons.schedule_rounded),
                  const SizedBox(height: 12),
                ],
                TextField(
                  controller: _balanceCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  textDirection: TextDirection.ltr,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,8}')),
                  ],
                  decoration: InputDecoration(
                    labelText: 'رصيد الكشف الجديد (${_selected != null ? serverText(_selected!, 'currency') : '…'})',
                    prefixIcon: const Icon(Icons.edit_note_rounded, size: 20),
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 14),
                ServerPrimaryButton(
                  label: submitting ? 'جارٍ الحفظ…' : 'حفظ رصيد الكشف',
                  icon: Icons.save_rounded,
                  onPressed: submitting ? null : submit,
                ),
              ],
            ),
          ),
          ServerCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const ServerSectionHeader(
                  title: 'أرصدة الكشوف الحالية',
                  icon: Icons.list_alt_rounded,
                ),
                const SizedBox(height: 6),
                for (final a in accounts)
                  ServerInfoRow(
                    label:
                        '${serverText(serverMap(a['bank']), 'bankName')} • ${_BanksRegistryTabState._purposeNames[serverText(a, 'accountPurpose')] ?? serverText(a, 'accountPurpose')}',
                    value: '${serverMoney(a['currentBalance'])} ${serverText(a, 'currency')}',
                    icon: Icons.credit_card_rounded,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// 4) الأمانة والتغطية بالعامية — GET /admin/trust-overview
// ============================================================
class _TrustOverviewTab extends StatefulWidget {
  const _TrustOverviewTab({super.key});

  @override
  State<_TrustOverviewTab> createState() => _TrustOverviewTabState();
}

class _TrustOverviewTabState extends State<_TrustOverviewTab> {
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
      final res = await api.trustOverview();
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
      return ErrorRetryCard(label: 'تعذر حساب عرض الأمانة والتغطية', error: error, onRetry: load);
    }
    if (data == null) {
      return const LoadingView(label: 'جارٍ حساب الأمانة والتغطية من الدفتر…');
    }

    final allCovered = serverBool(data!['allCovered']);
    final allReconciled = serverBool(data!['allOperationallyReconciled']);
    final currencies = serverRows(data!['currencies']);
    final fedToday = serverRows(data!['fedToday']);
    final before = serverRows(data!['beforeSettlement']);
    final burned = serverRows(data!['burned']);
    final reservedNow = serverRows(data!['reservedNow']);
    final reward = serverMap(data!['rewardPoints']);
    final metals = serverMap(data!['metals']);
    final hold = serverMap(data!['holdReconciliation']);

    return RefreshIndicator(
      onRefresh: load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (busy) const LinearProgressIndicator(minHeight: 2),
          // بطاقة الحالة العامة + ختم الشهادة
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: allCovered
                    ? const [Color(0xFF1B5E20), Color(0xFF2E7D32)]
                    : const [Color(0xFF7A1F1F), Color(0xFFB26A00)],
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
              ),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      allCovered ? Icons.verified_user_rounded : Icons.gpp_maybe_rounded,
                      color: Colors.white,
                      size: 24,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        allCovered ? 'كل رصيد رقمي مغطى بفلوس حقيقية' : 'انكسار تغطية — راجع العملات أدناه',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 15),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'الرصيد الرقمي نفس الرصيد اللي بين المحافظ والبنوك — حسابياً في الدفتر فقط، وليس تحققاً من البنك'
                  ' (bankEvidenceVerified: ${serverBool(data!['bankEvidenceVerified'])}).',
                  style: const TextStyle(color: Colors.white70, fontSize: 11, height: 1.5),
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.white38),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.fingerprint_rounded, color: Colors.white70, size: 15),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'ختم الشهادة: ${serverText(data!, 'verificationSeal')} • أُنشئ ${serverText(data!, 'generatedAt')}',
                          style: const TextStyle(color: Colors.white70, fontSize: 10.5, fontFamily: 'monospace'),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // التغذية اليوم + قبل التسوية + المحروق
          ServerCard(
            child: Column(
              children: [
                const ServerSectionHeader(
                    title: 'التغذية اليوم — كم دخل اليوم من الشحن',
                    icon: Icons.south_west_rounded),
                const SizedBox(height: 6),
                if (fedToday.isEmpty)
                  Text('لا تغذية اليوم بعد', style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context)))
                else
                  for (final f in fedToday)
                    ServerInfoRow(
                      label: '${serverText(f, 'currency')} • ${serverInt(f['count']) ?? 0} عملية',
                      value: serverMoney(f['amount']),
                      icon: Icons.trending_up_rounded,
                      valueColor: A2Z.okOf(context),
                    ),
                ServerInfoRow(
                    label: 'إجمالي عمليات تغذية اليوم',
                    value: '${serverInt(data!['fedTodayCount']) ?? 0} عملية',
                    icon: Icons.calculate_rounded),
              ],
            ),
          ),
          ServerCard(
            child: Column(
              children: [
                const ServerSectionHeader(
                    title: 'القاعد قبل التسوية — مستحقات التجار الآن', icon: Icons.storefront_rounded),
                const SizedBox(height: 6),
                if (before.isEmpty)
                  Text('لا مستحقات قابلة للتسوية الآن', style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context)))
                else
                  for (final b in before)
                    ServerInfoRow(
                      label: '${serverText(b, 'currency')} • ${serverInt(b['merchants']) ?? 0} تاجر',
                      value: serverMoney(b['amount']),
                      icon: Icons.pending_actions_rounded,
                      valueColor: A2Z.primaryOf(context),
                    ),
              ],
            ),
          ),
          ServerCard(
            child: Column(
              children: [
                const ServerSectionHeader(
                    title: 'اللي انحرق بالتسويات — خرج للتجار فلوس حقيقية', icon: Icons.local_fire_department_rounded),
                const SizedBox(height: 6),
                if (burned.isEmpty)
                  Text('لا تسويات منفذة بعد', style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context)))
                else
                  for (final b in burned)
                    ServerInfoRow(
                      label: '${serverText(b, 'currency')} • ${serverInt(b['batches']) ?? 0} دفعة • اليوم ${serverMoney(b['today'])}',
                      value: serverMoney(b['total']),
                      icon: Icons.whatshot_rounded,
                      valueColor: A2Z.warnOf(context),
                    ),
              ],
            ),
          ),

          // تفصيل كل عملة
          const ServerSectionHeader(title: 'تفصيل التغطية لكل عملة', icon: Icons.currency_exchange_rounded),
          if (currencies.isEmpty)
            const ServerEmpty(
                title: 'لا عملات في الدفتر بعد', sub: 'تظهر العملات فور أول قيد محاسبي', icon: Icons.money_off_rounded),
          for (final c in currencies)
            _buildCurrencyCoverageCard(context, c),

          // المحجوز الآن + المكافآت + المعادن
          if (reservedNow.isNotEmpty)
            ServerCard(
              child: Column(
                children: [
                  const ServerSectionHeader(title: 'المحجوز الآن لأعمال قيد الإغلاق', icon: Icons.lock_clock_rounded),
                  const SizedBox(height: 6),
                  for (final r in reservedNow)
                    ServerInfoRow(
                      label: '${serverText(r, 'currency')} • ${serverInt(r['count']) ?? 0} جيب محجوز',
                      value: serverMoney(r['amount']),
                      icon: Icons.lock_rounded,
                    ),
                ],
              ),
            ),
          ServerCard(
            child: Column(
              children: [
                const ServerSectionHeader(title: 'نقاط المكافآت المستحقة وقيمتها', icon: Icons.stars_rounded),
                const SizedBox(height: 6),
                ServerInfoRow(
                    label: 'النقاط (1 نقطة = 0.01 دولار)',
                    value: serverMoney(reward['points']),
                    icon: Icons.star_rounded),
                ServerInfoRow(
                    label: 'القيمة الدولارية', value: '${serverMoney(reward['valueUsd'])} USD', icon: Icons.attach_money_rounded),
                ServerInfoRow(
                    label: 'حاملو النقاط', value: '${serverInt(reward['holders']) ?? 0}', icon: Icons.people_alt_rounded),
              ],
            ),
          ),
          ServerCard(
            child: Column(
              children: [
                const ServerSectionHeader(title: 'المعادن الموجودة أمانة مقابل خزائن المنصة', icon: Icons.savings_rounded),
                const SizedBox(height: 6),
                ServerInfoRow(label: 'ذهب العملاء (غرام)', value: serverMoney(metals['goldGrams']), icon: Icons.circle_rounded),
                ServerInfoRow(label: 'خزنة الذهب (غرام)', value: serverMoney(metals['vaultGoldGrams']), icon: Icons.inventory_2_rounded),
                ServerInfoRow(label: 'فضة العملاء (غرام)', value: serverMoney(metals['silverGrams']), icon: Icons.circle_outlined),
                ServerInfoRow(label: 'خزنة الفضة (غرام)', value: serverMoney(metals['vaultSilverGrams']), icon: Icons.inventory_2_outlined),
              ],
            ),
          ),
          ServerCard(
            child: Column(
              children: [
                const ServerSectionHeader(title: 'مطابقة الحجوزات المدمجة بالعرض', icon: Icons.fact_check_rounded),
                const SizedBox(height: 6),
                ServerInfoRow(
                    label: 'حالة المطابقة الحجوزية',
                    value: serverText(hold, 'status'),
                    icon: Icons.rule_rounded,
                    valueColor: serverText(hold, 'status') == 'MATCHED' ? A2Z.okOf(context) : A2Z.warnOf(context)),
                ServerInfoRow(
                    label: 'كل الحجوزات متطابقة',
                    value: serverBool(hold['allMatched']) ? 'نعم' : 'لا',
                    icon: Icons.verified_rounded,
                    valueColor: serverBool(hold['allMatched']) ? A2Z.okOf(context) : A2Z.warnOf(context)),
                ServerInfoRow(
                    label: 'الرصيد محجوز فعلياً مكتمل المسح',
                    value: serverBool(hold['actualHeldComplete']) ? 'نعم' : 'لا',
                    icon: Icons.search_rounded,
                    valueColor: serverBool(hold['actualHeldComplete']) ? A2Z.okOf(context) : A2Z.warnOf(context)),
                ServerInfoRow(
                    label: 'تطابق تشغيلي شامل',
                    value: allReconciled ? 'نعم' : 'لا',
                    icon: Icons.done_all_rounded,
                    valueColor: allReconciled ? A2Z.okOf(context) : A2Z.warnOf(context)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCurrencyCoverageCard(BuildContext context, Map<String, dynamic> c) {
    final covered = serverBool(c['covered']);
    final breakdown = serverMap(c['owedBreakdown']);
    final accent = covered ? A2Z.okOf(context) : A2Z.destructiveOf(context);
    return ServerCard(
      borderColor: accent.withValues(alpha: 0.45),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(9)),
                child: Icon(covered ? Icons.verified_rounded : Icons.warning_amber_rounded, color: accent, size: 17),
              ),
              const SizedBox(width: 8),
              Text(serverText(c, 'currency'),
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15, color: A2Z.inkOf(context))),
              const Spacer(),
              StatusChip(covered ? 'مغطاة' : 'غير مغطاة', tone: covered ? 'ok' : 'bad', small: true),
            ],
          ),
          const Divider(height: 14),
          ServerInfoRow(
              label: 'اللي علينا للناس (التزامات غير معدنية)',
              value: serverMoney(c['owedToPeople']),
              icon: Icons.groups_rounded,
              valueColor: A2Z.inkOf(context)),
          ServerInfoRow(
              label: 'الفلوس الحقيقية عند البنك (1101)',
              value: serverMoney(c['realMoneyAtBanks']),
              icon: Icons.account_balance_rounded,
              valueColor: A2Z.primaryOf(context)),
          ServerInfoRow(
              label: 'حصتنا نحن (أرباح المنصة)',
              value: serverMoney(c['ourOwnShare']),
              icon: Icons.workspace_premium_outlined),
          ServerInfoRow(
              label: 'ثمن الذهب والفضة الموجود بالخزائن', value: serverMoney(c['goldCostHeld']), icon: Icons.savings_outlined),
          ServerInfoRow(
              label: 'المتاح المغطي للناس = بنك − حصتنا − ثمن المعادن',
              value: serverMoney(c['coveringPeople']),
              icon: Icons.shield_outlined,
              valueColor: accent),
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: A2Z.softBgOf(context),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(
              children: [
                Text('توزيع الالتزامات:',
                    style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: A2Z.ink3Of(context))),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _OwedChip(label: 'عملاء', value: serverMoney(breakdown['users'])),
                    _OwedChip(label: 'تجار', value: serverMoney(breakdown['merchants'])),
                    _OwedChip(label: 'مزودون', value: serverMoney(breakdown['providers'])),
                    _OwedChip(label: 'توصيل', value: serverMoney(breakdown['delivery'])),
                    _OwedChip(label: 'وكلاء', value: serverMoney(breakdown['agents'])),
                    _OwedChip(label: 'رسوم معلقة', value: serverMoney(breakdown['feesHeld'])),
                    _OwedChip(label: 'قسائم', value: serverMoney(breakdown['vouchers'])),
                    _OwedChip(label: 'سلال هدايا', value: serverMoney(breakdown['giftBaskets'])),
                    _OwedChip(label: 'تجار معلق', value: serverMoney(breakdown['merchantPending'])),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// 5) إشعار بنكي وارد — POST /admin/bank-event
// ============================================================
class _BankEventTab extends StatefulWidget {
  const _BankEventTab({super.key});

  @override
  State<_BankEventTab> createState() => _BankEventTabState();
}

class _BankEventTabState extends State<_BankEventTab> {
  final api = AdminFinApi.instance;
  final _amountCtrl = TextEditingController();
  final _referenceCtrl = TextEditingController();
  final _narrativeCtrl = TextEditingController();
  final _loader = _BankRegistryLoader(AdminFinApi.instance);
  List<Map<String, dynamic>> accounts = [];
  String? selectedAccountId;
  String direction = 'CREDIT';
  String? error;
  String? notice;
  Map<String, dynamic>? result;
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
    _referenceCtrl.dispose();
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
      final rows = await _loader.accounts();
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
    setState(() {
      submitting = true;
      error = null;
      notice = null;
      result = null;
    });
    try {
      final res = await api.bankEvent(
        bankAccountId: serverText(acc, 'id'),
        direction: direction,
        amount: amount,
        bankReference: _referenceCtrl.text.trim().isNotEmpty ? _referenceCtrl.text.trim() : null,
        narrative: _narrativeCtrl.text.trim().isNotEmpty ? _narrativeCtrl.text.trim() : null,
      );
      if (!mounted) return;
      final created = serverBool(res['created']);
      final matched = serverRows(res['matchedClaimIds']);
      setState(() {
        result = res;
        notice = created
            ? 'سُجّل إشعار بنكي جديد${matched.isNotEmpty ? ' — طابق ${matched.length} مطالبة إيداع معلقة (MATCHED بانتظار اعتماد الإدارة)' : ''}'
            : 'إشعار مكرر — المعاملة موجودة سابقاً بذلك المرجع (idempotent)';
      });
      await load();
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
        sub: 'محاكي الإشعار يحتاج حساباً بنكياً مسجلاً على الخادم',
        icon: Icons.notifications_off_outlined,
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
                  title: 'محاكي إشعار بنكي وارد (webhook)',
                  icon: Icons.notifications_active_outlined,
                  subtitle:
                      'اختبار idempotency والمطابقة — الإشعار التجريبي لا يُعد دليلاً على إيداع ولا يُصدر رصيداً تلقائياً',
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: ValueKey('evt-acc-$selectedAccountId'),
                  initialValue: selectedAccountId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'الحساب البنكي المستقبل',
                    prefixIcon: Icon(Icons.account_balance_rounded, size: 18),
                    border: OutlineInputBorder(),
                  ),
                  selectedItemBuilder: (ctx) => accounts
                      .map((a) => Text(
                            '${serverText(serverMap(a['bank']), 'bankName')} (${serverText(a, 'currency')})',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ))
                      .toList(),
                  items: accounts
                      .map((a) => DropdownMenuItem(
                            value: serverText(a, 'id'),
                            child: Text(
                              '${serverText(serverMap(a['bank']), 'bankName')} (${serverText(a, 'currency')})',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ))
                      .toList(),
                  onChanged: (v) => setState(() => selectedAccountId = v),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: ValueKey('evt-dir-$direction'),
                  initialValue: direction,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'اتجاه الحركة',
                    prefixIcon: Icon(Icons.swap_vert_rounded, size: 18),
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(
                        value: 'CREDIT',
                        child: Text('وارد (CREDIT) — زيادة رصيد الكشف')),
                    DropdownMenuItem(
                        value: 'DEBIT', child: Text('صادر (DEBIT) — نقص رصيد الكشف')),
                  ],
                  onChanged: (v) => setState(() => direction = v ?? 'CREDIT'),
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
                  controller: _referenceCtrl,
                  textDirection: TextDirection.ltr,
                  decoration: const InputDecoration(
                    labelText: 'مرجع البنك (اختياري — يُولَّد تلقائياً عند الفراغ)',
                    prefixIcon: Icon(Icons.tag_rounded, size: 20),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _narrativeCtrl,
                  decoration: const InputDecoration(
                    labelText: 'الوصف/البيان (اختياري — اسم المُحوِّل يطابق مطالبات الإيداع)',
                    prefixIcon: Icon(Icons.notes_rounded, size: 20),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 14),
                ServerPrimaryButton(
                  label: submitting ? 'جارٍ إرسال الإشعار…' : 'إرسال الإشعار البنكي',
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
                  const ServerSectionHeader(title: 'نتيجة الإشعار', icon: Icons.output_rounded),
                  const SizedBox(height: 6),
                  ServerInfoRow(
                      label: 'أنشئ معاملة جديدة',
                      value: serverBool(result!['created']) ? 'نعم' : 'لا — مكرر',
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

// ============================================================
// عناصر عرض مساعدة
// ============================================================

/// بطاقة جيب رقابي عامة (نمط الشاشات الست).
class _PocketCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String emptyText;
  final List<Widget> rows;

  const _PocketCard({
    required this.icon,
    required this.title,
    required this.emptyText,
    required this.rows,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: A2Z.lineOf(context)),
        boxShadow: A2Z.shadowCardOf(context),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                    color: A2Z.primaryOf(context).withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
                child: Icon(icon, color: A2Z.primaryOf(context), size: 18),
              ),
              const SizedBox(width: 8),
              Expanded(
                  child: Text(title,
                      style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: A2Z.inkOf(context)))),
            ],
          ),
          const SizedBox(height: 10),
          const Divider(height: 1),
          const SizedBox(height: 8),
          if (rows.isEmpty)
            Text(emptyText, style: TextStyle(color: A2Z.ink3Of(context), fontSize: 11))
          else
            ...rows,
        ],
      ),
    );
  }
}

class _CurrencyRow extends StatelessWidget {
  final String label;
  final String amount;
  final String currency;
  final Color color;

  const _CurrencyRow({
    required this.label,
    required this.amount,
    required this.currency,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(label,
                style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context), fontWeight: FontWeight.w700),
                maxLines: 1,
                overflow: TextOverflow.ellipsis),
          ),
          Text(
            '$amount $currency',
            style: TextStyle(
                fontSize: 13, fontWeight: FontWeight.w600, color: color, fontFamily: 'monospace'),
          ),
        ],
      ),
    );
  }
}

class _DualRow extends StatelessWidget {
  final String currency;
  final String firstLabel;
  final String firstValue;
  final String secondLabel;
  final String secondValue;

  const _DualRow({
    required this.currency,
    required this.firstLabel,
    required this.firstValue,
    required this.secondLabel,
    required this.secondValue,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('$firstLabel ($currency)',
                  style: TextStyle(fontSize: 11, color: A2Z.okOf(context), fontWeight: FontWeight.w700)),
              Text('+$firstValue',
                  style: TextStyle(
                      fontSize: 12.5, fontWeight: FontWeight.w600, color: A2Z.okOf(context), fontFamily: 'monospace')),
            ],
          ),
          const SizedBox(height: 2),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('$secondLabel ($currency)',
                  style: TextStyle(fontSize: 11, color: A2Z.destructiveOf(context), fontWeight: FontWeight.w700)),
              Text('-$secondValue',
                  style: TextStyle(
                      fontSize: 12.5, fontWeight: FontWeight.w600, color: A2Z.destructiveOf(context), fontFamily: 'monospace')),
            ],
          ),
        ],
      ),
    );
  }
}

class _SavingsCard extends StatelessWidget {
  final Map<String, dynamic> savings;

  const _SavingsCard({required this.savings});

  @override
  Widget build(BuildContext context) {
    final goldVals = serverRows(savings['goldValueByCurrency']);
    final silVals = serverRows(savings['silverValueByCurrency']);
    return _PocketCard(
      icon: Icons.savings_outlined,
      title: 'رصيد المدخرات — جرامات وقيمة حية',
      emptyText: 'لا مدخرات بعد',
      rows: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: A2Z.warnSoftOf(context),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: A2Z.warnOf(context).withValues(alpha: 0.35)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('ذهب العملاء',
                      style: TextStyle(fontWeight: FontWeight.w600, color: A2Z.warnOf(context), fontSize: 12)),
                  Text('${serverMoney(savings['goldGrams'])} غ',
                      style: TextStyle(
                          fontWeight: FontWeight.w600, fontSize: 14, color: A2Z.warnOf(context), fontFamily: 'monospace')),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  for (final v in goldVals)
                    Text('${serverMoney(v['value'])} ${serverText(v, 'currency')}',
                        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: A2Z.warnOf(context))),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: A2Z.softBgOf(context),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: A2Z.lineOf(context)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('فضة العملاء',
                      style: TextStyle(fontWeight: FontWeight.w600, color: A2Z.inkSoftOf(context), fontSize: 12)),
                  Text('${serverMoney(savings['silverGrams'])} غ',
                      style: TextStyle(
                          fontWeight: FontWeight.w600, fontSize: 14, color: A2Z.inkSoftOf(context), fontFamily: 'monospace')),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  for (final v in silVals)
                    Text('${serverMoney(v['value'])} ${serverText(v, 'currency')}',
                        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: A2Z.inkSoftOf(context))),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _OwedChip extends StatelessWidget {
  final String label;
  final String value;

  const _OwedChip({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: A2Z.softBgOf(context),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: A2Z.lineOf(context)),
      ),
      child: Text('$label: $value',
          style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: A2Z.inkSoftOf(context))),
    );
  }
}
