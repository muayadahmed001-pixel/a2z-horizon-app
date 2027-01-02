// ============================================================
// A2Z HORIZON — لوحات الإدارة الرقابية الخادمية (8 لوحات)
// المصدر: GET /admin/overview + /admin/dashboard-{trial-balance|trust|
// clearing|matching|merchants|metals|family}
// كل رقم يُقرأ من الخادم مباشرة — لا بيانات محلية إطلاقاً.
// ============================================================
import 'package:flutter/material.dart';
import '../../core/theme.dart';
import '../../data/api/admin_gov_api.dart';
import '../common/server_ui_kit.dart';
import 'admin_gov_shared.dart';

class AdminServerDashboardsView extends StatefulWidget {
  const AdminServerDashboardsView({super.key});

  @override
  State<AdminServerDashboardsView> createState() => _AdminServerDashboardsViewState();
}

class _AdminServerDashboardsViewState extends State<AdminServerDashboardsView>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final api = AdminGovApi.instance;

  static const _tabs = [
    ('نظرة عامة', Icons.space_dashboard_outlined),
    ('ميزان المراجعة', Icons.balance_outlined),
    ('الأمانة اليومية', Icons.account_balance_wallet_outlined),
    ('المقاصة', Icons.swap_horiz_outlined),
    ('مطابقة المستخدمين', Icons.fact_check_outlined),
    ('التجار والكاشير', Icons.storefront_outlined),
    ('الذهب والفضة', Icons.auto_awesome_outlined),
    ('العائلات عبر الدول', Icons.family_restroom_outlined),
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _tabs.length, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GovPage(
      title: 'اللوحات الرقابية الخادمية',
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
              tabs: [for (final t in _tabs) Tab(icon: Icon(t.$2, size: 15), text: t.$1)],
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _GovFetchTab(fetch: api.overview, build: _buildOverview),
                _GovFetchTab(fetch: api.dashboardTrialBalance, build: _buildTrialBalance),
                _GovFetchTab(fetch: api.dashboardTrust, build: _buildTrust),
                _GovFetchTab(fetch: api.dashboardClearing, build: _buildClearing),
                _GovFetchTab(fetch: api.dashboardMatching, build: _buildMatching),
                _GovFetchTab(fetch: api.dashboardMerchants, build: _buildMerchants),
                _GovFetchTab(fetch: api.dashboardMetals, build: _buildMetals),
                _GovFetchTab(fetch: api.dashboardFamily, build: _buildFamily),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ==================== 1) نظرة عامة ====================
  List<Widget> _buildOverview(Map<String, dynamic> data) {
    final kyc = serverMap(data['kyc']) ?? const <String, dynamic>{};
    final checks = serverRows(data['checks']);
    final recent = serverRows(data['recentEntries']);
    final lastEntry = serverMap(data['lastEntry']);
    final halted = serverBool(data['systemHalted']);
    final kycVerified = serverInt(kyc['VERIFIED']);
    final kycSubmitted = serverInt(kyc['SUBMITTED']);
    final kycPending = serverInt(kyc['PENDING']);
    final kycRejected = serverInt(kyc['REJECTED']);
    final passedChecks = checks.where((c) => serverBool(c['passed'])).length;

    return [
      const GovOfflineNotice(),
      if (halted)
        ServerNotice(message: 'النظام موقوف: ${serverTextOf(data['haltReason'] ?? '—')}')
      else
        ServerNotice(message: 'النظام يعمل — لا توقفات نشطة', error: false),
      GovKpiGrid(cards: [
        GovKpiCard(
            label: 'إجمالي المستخدمين',
            value: serverTextOf(data['usersTotal']),
            icon: Icons.groups_outlined,
            sub: 'اليوم +${serverTextOf(data['usersNewToday'])}'),
        GovKpiCard(
            label: 'المتاجر',
            value: serverTextOf(data['storesTotal']),
            icon: Icons.storefront_outlined,
            sub: 'نشطة ${serverTextOf(data['storesActive'])}'),
        GovKpiCard(
            label: 'طلبات اليوم',
            value: serverTextOf(data['ordersToday']),
            icon: Icons.receipt_long_outlined,
            sub: 'الإجمالي ${serverTextOf(data['ordersTotal'])}'),
        GovKpiCard(
            label: 'قيود اليوم',
            value: serverTextOf(data['entriesToday']),
            icon: Icons.menu_book_outlined,
            sub: 'الإجمالي ${serverTextOf(data['entriesTotal'])}'),
        GovKpiCard(
            label: 'حجم اليوم (دولار)',
            value: serverMoney(data['todayVolumeUsd']),
            icon: Icons.trending_up_rounded,
            accent: A2Z.okOf(context)),
        GovKpiCard(
            label: 'توثيق مكتمل',
            value: '$kycVerified',
            icon: Icons.verified_outlined,
            accent: A2Z.okOf(context),
            sub: 'مقدم $kycSubmitted • معلق $kycPending • مرفوض $kycRejected'),
        GovKpiCard(
            label: 'فحوص رقابية ناجحة',
            value: '$passedChecks/${checks.length}',
            icon: Icons.rule_outlined,
            accent: passedChecks == checks.length ? A2Z.okOf(context) : A2Z.warnOf(context)),
        GovKpiCard(
            label: 'آخر قيد',
            value: lastEntry == null ? '—' : serverText(lastEntry, 'entryNumber'),
            icon: Icons.history_edu_outlined,
            sub: lastEntry == null
                ? 'لا قيود بعد'
                : '${serverText(lastEntry, 'operation')} • ${serverDate(lastEntry['createdAt'])}'),
      ]),
      const SizedBox(height: 18),
      const ServerSectionHeader(title: 'الفحوص الرقابية الحية', icon: Icons.health_and_safety_outlined),
      const SizedBox(height: 10),
      if (checks.isEmpty)
        const ServerEmpty(title: 'لا فحوص متاحة حالياً', icon: Icons.rule_outlined)
      else
        ...checks.map((c) => ServerCard(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    serverBool(c['passed']) ? Icons.check_circle_rounded : Icons.cancel_rounded,
                    size: 19,
                    color: serverBool(c['passed']) ? A2Z.okOf(context) : A2Z.destructiveOf(context),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('#${serverText(c, 'id')} ${serverText(c, 'name')}',
                            style: TextStyle(
                                fontWeight: FontWeight.w900, fontSize: 12.5, color: A2Z.inkOf(context))),
                        const SizedBox(height: 3),
                        Text(serverText(c, 'details'),
                            style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context), height: 1.5)),
                      ],
                    ),
                  ),
                ],
              ),
            )),
      const SizedBox(height: 14),
      const ServerSectionHeader(title: 'آخر 8 قيود مزدوجة', icon: Icons.receipt_outlined),
      const SizedBox(height: 10),
      if (recent.isEmpty)
        const ServerEmpty(title: 'لا قيود بعد', icon: Icons.receipt_outlined)
      else
        ...recent.map((e) => ServerCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(serverText(e, 'operation'),
                            style: TextStyle(
                                fontWeight: FontWeight.w900, fontSize: 12.5, color: A2Z.primaryOf(context))),
                      ),
                      Text(serverText(e, 'entryNumber'),
                          style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context))),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(serverText(e, 'description'),
                      style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context), height: 1.4)),
                  const SizedBox(height: 5),
                  Wrap(
                    spacing: 10,
                    runSpacing: 3,
                    children: [
                      Text(
                        '${serverMoney(e['amountFrom'])} ${serverText(e, 'currencyFrom')} → ${serverMoney(e['amountTo'])} ${serverText(e, 'currencyTo')}',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: A2Z.inkOf(context)),
                      ),
                      if (serverBool(e['crossBorder']))
                        Text('عبر الدول',
                            style: TextStyle(fontSize: 10.5, color: A2Z.warnOf(context), fontWeight: FontWeight.w800)),
                      Text('${serverText(e, 'linesCount')} سطر',
                          style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context))),
                      Text(serverDate(e['createdAt']),
                          style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context))),
                    ],
                  ),
                ],
              ),
            )),
    ];
  }

  // ==================== 2) ميزان المراجعة ====================
  List<Widget> _buildTrialBalance(Map<String, dynamic> data) {
    final rows = serverRows(data['byAccount']);
    final balanced = serverBool(data['balanced']);
    return [
      ServerNotice(
        message: balanced
            ? 'الميزان متوازن: المدين ${serverMoney(data['totalDebit'])} = الدائن ${serverMoney(data['totalCredit'])}'
            : 'الميزان مختل — تحقق فوري (مدين ${serverMoney(data['totalDebit'])} / دائن ${serverMoney(data['totalCredit'])})',
        error: !balanced,
      ),
      GovKpiGrid(cards: [
        GovKpiCard(
            label: 'إجمالي المدين',
            value: serverMoney(data['totalDebit']),
            icon: Icons.add_circle_outline,
            accent: A2Z.primaryOf(context)),
        GovKpiCard(
            label: 'إجمالي الدائن',
            value: serverMoney(data['totalCredit']),
            icon: Icons.remove_circle_outline,
            accent: A2Z.primaryOf(context)),
      ]),
      const SizedBox(height: 14),
      const ServerSectionHeader(title: 'أرصدة الحسابات (1101–2105)', icon: Icons.table_chart_outlined),
      const SizedBox(height: 10),
      if (rows.isEmpty)
        const ServerEmpty(title: 'لا قيود في الدفتر بعد', icon: Icons.table_chart_outlined)
      else
        ServerCard(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 10),
          child: Column(
            children: [
              _tableHeader(const ['الحساب', 'مدين', 'دائن', 'الرصيد']),
              ...rows.map((r) => _tableRow(cells: [
                    '${serverText(r, 'account')} — ${serverText(r, 'name')}',
                    serverMoney(r['debit']),
                    serverMoney(r['credit']),
                    serverMoney(r['balance']),
                  ])),
            ],
          ),
        ),
    ];
  }

  // ==================== 3) الأمانة اليومية ====================
  List<Widget> _buildTrust(Map<String, dynamic> data) {
    final perCurrency = serverRows(data['perCurrency']);
    final banks = serverRows(data['banks']);
    return [
      const GovOfflineNotice(),
      ServerNotice(
        message: 'القاعدة الذهبية: البنك = الأمانة + الخزينة لكل عملة — أي فرق يستوجب توقفاً',
        error: false,
      ),
      const SizedBox(height: 10),
      const ServerSectionHeader(title: 'الأمانة لكل عملة', icon: Icons.account_balance_outlined),
      const SizedBox(height: 10),
      if (perCurrency.isEmpty)
        const ServerEmpty(title: 'لا أرصدة دفترية بعد', icon: Icons.account_balance_outlined)
      else
        ...perCurrency.map((c) {
          final diff = serverMoney(c['diff']);
          final ok = double.tryParse(diff) == 0;
          return ServerCard(
            child: Column(
              children: [
                Row(
                  children: [
                    Text(serverText(c, 'currency'),
                        style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: A2Z.primaryOf(context))),
                    const Spacer(),
                    GovStateChip(status: ok ? 'PASS' : 'FAIL'),
                  ],
                ),
                const SizedBox(height: 6),
                ServerInfoRow(label: 'رصيد البنك (1101)', value: serverMoney(c['bank']), icon: Icons.account_balance),
                ServerInfoRow(label: 'الأمانة (الالتزامات)', value: serverMoney(c['trust']), icon: Icons.savings_outlined),
                ServerInfoRow(label: 'الخزينة (1201)', value: serverMoney(c['treasury']), icon: Icons.inventory_2_outlined),
                ServerInfoRow(label: 'الفرق', value: diff, valueColor: ok ? A2Z.okOf(context) : A2Z.destructiveOf(context)),
              ],
            ),
          );
        }),
      const SizedBox(height: 12),
      const ServerSectionHeader(title: 'سجل البنوك الموثقة', icon: Icons.account_balance_wallet_outlined),
      const SizedBox(height: 10),
      if (banks.isEmpty)
        const ServerEmpty(title: 'لا بنوك مسجلة', icon: Icons.account_balance_wallet_outlined)
      else
        ServerCard(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 10),
          child: Column(
            children: [
              _tableHeader(const ['الدولة/العملة', 'دفتري', 'فعلي (مطابق يدوي)', 'آخر مطابقة']),
              ...banks.map((b) => _tableRow(cells: [
                    '${serverText(b, 'countryCode')}/${serverText(b, 'currency')}',
                    serverMoney(b['systemBalance']),
                    serverMoney(b['actualBalance']),
                    serverDate(b['lastReconciledAt']),
                  ])),
            ],
          ),
        ),
    ];
  }

  // ==================== 4) المقاصة ====================
  List<Widget> _buildClearing(Map<String, dynamic> data) {
    final clearing = serverRows(data['clearing']);
    final allZero = clearing.isNotEmpty && clearing.every((c) => serverBool(c['isZero']));
    return [
      ServerNotice(
        message: allZero ? 'حساب المقاصة (1103) مصفّر لكل العملات — التسوية سليمة' : 'أرصدة مقاصة غير مصفرة — راجع التسوية',
        error: !allZero,
      ),
      const SizedBox(height: 10),
      if (clearing.isEmpty)
        const ServerEmpty(title: 'لا عملات في المقاصة', icon: Icons.swap_horiz_outlined)
      else
        ServerCard(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 10),
          child: Column(
            children: [
              _tableHeader(const ['العملة', 'رصيد 1103', 'مصفّر؟']),
              ...clearing.map((c) => _tableRow(cells: [
                    serverText(c, 'currency'),
                    serverMoney(c['balance']),
                    serverBool(c['isZero']) ? 'نعم' : 'لا',
                  ])),
            ],
          ),
        ),
    ];
  }

  // ==================== 5) مطابقة المستخدمين ====================
  List<Widget> _buildMatching(Map<String, dynamic> data) {
    final mismatches = serverRows(data['mismatches']);
    final checked = serverInt(data['checked']);
    final allMatch = serverBool(data['allMatch']);
    return [
      GovKpiGrid(cards: [
        GovKpiCard(label: 'جيوب مفحوصة', value: '$checked', icon: Icons.fact_check_outlined),
        GovKpiCard(
            label: 'فروق مطابقة',
            value: '${mismatches.length}',
            icon: Icons.warning_amber_outlined,
            accent: allMatch ? A2Z.okOf(context) : A2Z.destructiveOf(context)),
      ]),
      const SizedBox(height: 14),
      if (mismatches.isEmpty)
        const ServerEmpty(
          title: 'تطابق تام بين الدفتر والجيوب',
          sub: 'رصيد كل جيب (1–3) يساوي أمانته الدفترية رقم برقم',
          icon: Icons.verified_outlined,
        )
      else
        ...mismatches.map((m) => ServerCard(
              color: A2Z.badSoftOf(context),
              borderColor: A2Z.destructiveOf(context).withValues(alpha: 0.35),
              child: Column(
                children: [
                  ServerInfoRow(label: 'نوع المحفظة', value: serverText(m, 'walletType'), icon: Icons.wallet_outlined),
                  ServerInfoRow(label: 'العملة', value: serverText(m, 'currency'), icon: Icons.attach_money_rounded),
                  ServerInfoRow(label: 'الدفتر (2101/2103)', value: serverMoney(m['ledger'])),
                  ServerInfoRow(
                      label: 'الرصيد الفعلي', value: serverMoney(m['balance']), valueColor: A2Z.destructiveOf(context)),
                ],
              ),
            )),
    ];
  }

  // ==================== 6) التجار والكاشير ====================
  List<Widget> _buildMerchants(Map<String, dynamic> data) {
    final rows = serverRows(data['rows']);
    return [
      ServerNotice(
        message: 'المعادلة الرقابية لكل فرع: الداخل (2103) − الخارج = الرصيد — المبيعات بعملة الفرع وجيبه فقط',
        error: false,
      ),
      const SizedBox(height: 6),
      Text('لحظة الرصد: ${serverDate(data['observedAt'])}',
          style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context))),
      const SizedBox(height: 10),
      if (rows.isEmpty)
        const ServerEmpty(title: 'لا فروع تجار بعد', icon: Icons.storefront_outlined)
      else
        ...rows.map((r) {
          final available = serverBool(r['available']);
          final equation = serverBool(r['equationHolds']);
          return ServerCard(
            child: Column(
              children: [
                Row(
                  children: [
                    Icon(Icons.storefront_outlined, size: 16, color: A2Z.primaryOf(context)),
                    const SizedBox(width: 6),
                    Expanded(
                        child: Text(serverText(r, 'branch'),
                            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.inkOf(context)))),
                    if (available) GovStateChip(status: equation ? 'PASS' : 'FAIL'),
                  ],
                ),
                const SizedBox(height: 5),
                ServerInfoRow(
                    label: 'المركز',
                    value: serverText(r, 'hq').isEmpty ? 'المركز الرئيسي' : serverText(r, 'hq'),
                    icon: Icons.corporate_fare_rounded),
                ServerInfoRow(label: 'العملة', value: serverText(r, 'currency'), icon: Icons.attach_money_rounded),
                if (!available)
                  ServerInfoRow(label: 'المعادلة', value: serverText(r, 'issue'), valueColor: A2Z.warnOf(context))
                else ...[
                  ServerInfoRow(label: 'مبيعات رقمية', value: serverMoney(r['digitalSales'])),
                  ServerInfoRow(label: 'نقد غير مودع', value: serverMoney(r['cashPending'])),
                  ServerInfoRow(label: 'رصيد الجيب', value: serverMoney(r['balance'])),
                  ServerInfoRow(label: 'داخل (2103)', value: serverMoney(r['moneyIn'])),
                  ServerInfoRow(label: 'خارج (مدفوع)', value: serverMoney(r['suppliedOut'])),
                  ServerInfoRow(
                      label: 'المعادلة تحقق؟',
                      value: equation ? 'نعم' : 'لا',
                      valueColor: equation ? A2Z.okOf(context) : A2Z.destructiveOf(context)),
                ],
              ],
            ),
          );
        }),
    ];
  }

  // ==================== 7) الذهب والفضة والخزنة ====================
  List<Widget> _buildMetals(Map<String, dynamic> data) {
    final gold = serverMap(data['gold']) ?? const <String, dynamic>{};
    final silver = serverMap(data['silver']) ?? const <String, dynamic>{};
    return [
      _metalCard(context, 'الذهب — جيوب 4 مقابل الخزائن الفيزيائية', gold, Icons.monetization_on_outlined),
      const SizedBox(height: 12),
      _metalCard(context, 'الفضة — جيوب 4 مقابل الخزائن الفيزيائية', silver, Icons.workspaces_outlined),
    ];
  }

  Widget _metalCard(BuildContext context, String title, Map<String, dynamic> metal, IconData icon) {
    final match = serverBool(metal['match']);
    final byCountry = serverRows(metal['byCountry']);
    return ServerCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: A2Z.primaryOf(context)),
              const SizedBox(width: 7),
              Expanded(
                  child: Text(title,
                      style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.inkOf(context)))),
              GovStateChip(status: match ? 'PASS' : 'FAIL'),
            ],
          ),
          const SizedBox(height: 8),
          ServerInfoRow(label: 'إجمالي جيوب العملاء (غ)', value: serverMoney(metal['pockets'])),
          ServerInfoRow(label: 'الخزائن الفيزيائية (غ)', value: serverMoney(metal['vaults'])),
          if (byCountry.isNotEmpty) ...[
            const SizedBox(height: 6),
            const ServerSectionHeader(title: 'الخزائن حسب الدولة', icon: Icons.flag_outlined),
            ...byCountry.map((c) => ServerInfoRow(
                  label: serverText(c, 'country'),
                  value: '${serverMoney(c['grams'])} غ',
                  icon: Icons.place_outlined,
                )),
          ],
        ],
      ),
    );
  }

  // ==================== 8) العائلات عبر الدول ====================
  List<Widget> _buildFamily(Map<String, dynamic> data) {
    final rows = serverRows(data['rows']);
    final capAny = rows.any((r) => serverBool(r['available']) && !(serverBool(r['withinCap'])));
    return [
      ServerNotice(
        message: capAny
            ? 'هناك أعضاء تجاوزوا سقوف التحويلات العائلية الشهرية/اليومية'
            : 'كل التحويلات العائلية ضمن السقوف (شهري ويومي) — المبالغ بالمكافئ الدولاري',
        error: capAny,
      ),
      const SizedBox(height: 6),
      Text('بداية الشهر: ${serverDate(data['monthStart'])} • بداية اليوم: ${serverDate(data['dayStart'])}',
          style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context))),
      const SizedBox(height: 10),
      if (rows.isEmpty)
        const ServerEmpty(title: 'لا مجموعات عائلية بعد', icon: Icons.family_restroom_outlined)
      else
        ...rows.map((r) {
          final available = serverBool(r['available']);
          final withinBoth = serverBool(r['withinCap']) && serverBool(r['withinDailyCap']);
          return ServerCard(
            child: Column(
              children: [
                Row(
                  children: [
                    Icon(Icons.family_restroom_outlined, size: 17, color: A2Z.primaryOf(context)),
                    const SizedBox(width: 6),
                    Expanded(
                        child: Text('${serverText(r, 'group')} — ${serverText(r, 'member')}',
                            style: TextStyle(
                                fontWeight: FontWeight.w900, fontSize: 12.5, color: A2Z.inkOf(context)))),
                    GovStateChip(status: serverBool(r['verified']) ? 'APPROVED' : 'PENDING_REVIEW'),
                  ],
                ),
                const SizedBox(height: 5),
                ServerInfoRow(
                    label: 'السقف الشهري (موثق)', value: '${serverMoney(r['capUsd'])} \$', icon: Icons.speed_rounded),
                ServerInfoRow(label: 'السقف اليومي', value: '${serverMoney(r['dailyCapUsd'])} \$'),
                if (!available)
                  ServerInfoRow(label: 'الرصد', value: serverText(r, 'issue'), valueColor: A2Z.warnOf(context))
                else ...[
                  ServerInfoRow(label: 'عمليات هذا الشهر', value: serverTextOf(r['opsThisMonth'])),
                  ServerInfoRow(label: 'إجمالي الشهر', value: '${serverMoney(r['totalUsd'])} \$'),
                  ServerInfoRow(label: 'اليوم', value: '${serverMoney(r['todayUsd'])} \$'),
                  ServerInfoRow(
                      label: 'ضمن السقوف؟',
                      value: withinBoth ? 'نعم' : 'لا',
                      valueColor: withinBoth ? A2Z.okOf(context) : A2Z.destructiveOf(context)),
                ],
              ],
            ),
          );
        }),
    ];
  }

  // ==================== أدوات جدول بسيطة داخل البطاقات ====================
  Widget _tableHeader(List<String> titles) => Container(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        decoration: BoxDecoration(
          color: A2Z.softBgOf(context),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: titles
              .map((t) => Expanded(
                    child: Text(t,
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900, color: A2Z.ink3Of(context))),
                  ))
              .toList(),
        ),
      );

  Widget _tableRow({required List<String> cells}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        child: Row(
          children: cells
              .map((c) => Expanded(
                    child: Text(c,
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: A2Z.inkOf(context))),
                  ))
              .toList(),
        ),
      );
}

// ============================================================
// لسان تحميل موحّد لكل تبويب لوحة — تحميل/خطأ/فراغ + سحب للتحديث
// ============================================================
class _GovFetchTab extends StatefulWidget {
  final Future<Map<String, dynamic>> Function() fetch;
  final List<Widget> Function(Map<String, dynamic> data) build;

  const _GovFetchTab({required this.fetch, required this.build});

  @override
  State<_GovFetchTab> createState() => _GovFetchTabState();
}

class _GovFetchTabState extends State<_GovFetchTab> {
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
      final data = await widget.fetch();
      if (!mounted) return;
      setState(() => _data = data);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _data == null) return GovLoading('جارٍ قراءة اللوحة من الخادم…');
    if (_error != null && _data == null) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [GovErrorCard(message: _error!, onRetry: _load)],
      );
    }
    if (_data == null) return const SizedBox.shrink();
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          if (_error != null) ServerNotice(message: 'فشل التحديث الأخير: $_error'),
          ...widget.build(_data!),
        ],
      ),
    );
  }
}
