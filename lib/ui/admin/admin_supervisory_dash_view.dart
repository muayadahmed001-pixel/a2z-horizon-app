// ============================================================
// A2Z HORIZON — لوحة الرقابة على محافظ التجار والعائلات عبر الدول
// المصدر الحقيقي للبيانات: GET /admin/dashboard-merchants
// + GET /admin/dashboard-family (branchSupervision / familySupervision)
// المعادلة الرقابية: الداخل = الرصيد + الخارج • سقوف التحويلات العائلية
// ============================================================
import 'package:flutter/material.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/api/admin_gov_api.dart';
import '../common/widgets.dart' show SectionHead;
import 'admin_gov_shared.dart';

/// صف تجاري من /admin/dashboard-merchants — القيم نصوص عشرية من الخادم
class _GovMerchantRow {
  final String branch, hq, currency;
  final bool available;
  final String? issue;
  final double digitalSales, cashPending, balance, moneyIn, suppliedOut;
  final bool? equationHolds;

  _GovMerchantRow(Map<String, dynamic> r)
      : branch = serverText(r, 'branch').isEmpty ? 'فرع غير مسمى' : serverText(r, 'branch'),
        hq = serverText(r, 'hq').isEmpty ? 'المركز الرئيسي' : serverText(r, 'hq'),
        currency = serverText(r, 'currency'),
        available = serverBool(r['available']),
        issue = r['issue']?.toString(),
        digitalSales = double.tryParse(serverTextOf(r['digitalSales'])) ?? 0,
        cashPending = double.tryParse(serverTextOf(r['cashPending'])) ?? 0,
        balance = double.tryParse(serverTextOf(r['balance'])) ?? 0,
        moneyIn = double.tryParse(serverTextOf(r['moneyIn'])) ?? 0,
        suppliedOut = double.tryParse(serverTextOf(r['suppliedOut'])) ?? 0,
        equationHolds = r['equationHolds'] == null ? null : serverBool(r['equationHolds']);
}

/// صف عائلي من /admin/dashboard-family — القيم بالمكافئ الدولاري
class _GovFamilyRow {
  final String group, member;
  final bool verified, available;
  final String? issue;
  final double capUsd, dailyCapUsd, totalUsd, todayUsd;
  final int opsThisMonth;
  final bool? withinCap, withinDailyCap;

  _GovFamilyRow(Map<String, dynamic> r)
      : group = serverText(r, 'group'),
        member = serverText(r, 'member'),
        verified = serverBool(r['verified']),
        available = serverBool(r['available']),
        issue = r['issue']?.toString(),
        capUsd = double.tryParse(serverTextOf(r['capUsd'])) ?? 0,
        dailyCapUsd = double.tryParse(serverTextOf(r['dailyCapUsd'])) ?? 0,
        totalUsd = double.tryParse(serverTextOf(r['totalUsd'])) ?? 0,
        todayUsd = double.tryParse(serverTextOf(r['todayUsd'])) ?? 0,
        opsThisMonth = serverInt(r['opsThisMonth']),
        withinCap = r['withinCap'] == null ? null : serverBool(r['withinCap']),
        withinDailyCap = r['withinDailyCap'] == null ? null : serverBool(r['withinDailyCap']);
}

class AdminSupervisoryDashView extends StatefulWidget {
  const AdminSupervisoryDashView({super.key});

  @override
  State<AdminSupervisoryDashView> createState() => _AdminSupervisoryDashViewState();
}

class _AdminSupervisoryDashViewState extends State<AdminSupervisoryDashView>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('الرقابة التجارية والعائلية', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
        elevation: 0,
        bottom: TabBar(
          controller: _tabController,
          indicatorWeight: 3,
          tabs: const [
            Tab(text: 'محافظ التجار والكاشير'),
            Tab(text: 'العائلات عبر الدول'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildMerchantsDashTab(context),
          _buildFamilyDashTab(context),
        ],
      ),
    );
  }

  // ==================== تبويب 1: معادلة التجار والكاشير ====================
  Widget _buildMerchantsDashTab(BuildContext context) {
    return FutureBuilder<List<_GovMerchantRow>>(
      future: _fetchMerchants(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) {
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [GovErrorCard(message: snap.error.toString(), onRetry: () => setState(() {}))],
          );
        }
        final rows = snap.data ?? [];

        return RefreshIndicator(
          onRefresh: () async => setState(() {}),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // بطاقة المعادلة الرقابية الكبرى
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [A2Z.infoSoftOf(context), A2Z.okSoftOf(context)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: A2Z.lineOf(context)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(SectionHead.iconForEmoji('⚖️'), size: 20, color: A2Z.primaryOf(context)),
                        SizedBox(width: 8),
                        Text('المعادلة الرقابية لفروع المتاجر والكاشير',
                            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5, color: A2Z.inkOf(context))),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: A2Z.surfaceOf(context),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: A2Z.infoOf(context).withValues(alpha: 0.35)),
                      ),
                      child: Center(
                        child: Text(
                          'داخل (2103) − خارج (مدفوع) = رصيد الجيب — بعملة الفرع وجيبه فقط',
                          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12, color: A2Z.primaryOf(context)),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'تُفحص المعادلة لكل فرع لحظياً — أي فرق يستوجب توقفاً تشغيلياً',
                      style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context)),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              if (rows.isEmpty)
                Container(
                  padding: const EdgeInsets.all(32),
                  decoration: BoxDecoration(
                    color: A2Z.surfaceOf(context),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: A2Z.lineOf(context)),
                  ),
                  child: Column(
                    children: [
                      Icon(SectionHead.iconForEmoji('🏪'), size: 38, color: A2Z.primaryOf(context)),
                      SizedBox(height: 8),
                      Text('لا توجد فروع تجارية بعد',
                          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: A2Z.inkOf(context))),
                      SizedBox(height: 4),
                      Text('ستظهر هنا معادلة كل فرع كاشير لحظة إنشائه واعتماده',
                          style: TextStyle(fontSize: 12, color: A2Z.inkSoftOf(context))),
                    ],
                  ),
                )
              else
                ...rows.map((r) => _buildMerchantCard(r)),

              const SizedBox(height: 8),
              Center(
                child: Text('قراءة فقط — التعديل يتم عبر أقسام التشغيل وبوابات الكاشير',
                    style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context), fontWeight: FontWeight.w700)),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<List<_GovMerchantRow>> _fetchMerchants() async {
    final res = await AdminGovApi.instance.dashboardMerchants();
    return serverRows(res['rows']).map(_GovMerchantRow.new).toList();
  }

  Widget _buildMerchantCard(_GovMerchantRow r) {
    final holds = r.equationHolds == true;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: A2Z.lineOf(context)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: A2Z.infoSoftOf(context),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: A2Z.primaryOf(context).withValues(alpha: 0.35)),
                  ),
                  child: Center(child: Icon(SectionHead.iconForEmoji('🏪'), size: 20, color: A2Z.primaryOf(context))),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(r.branch, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: A2Z.inkOf(context))),
                      const SizedBox(height: 2),
                      Text('تابع لـ ${r.hq} • ${r.currency}', style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context))),
                    ],
                  ),
                ),
                if (r.available)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: holds ? A2Z.okSoftOf(context) : A2Z.warnSoftOf(context),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                          color: holds
                              ? A2Z.okOf(context).withValues(alpha: 0.40)
                              : A2Z.warnOf(context).withValues(alpha: 0.50)),
                    ),
                    child: Text(
                      holds ? 'المعادلة مطابقة ✓' : 'تحقق فوري!',
                      style: TextStyle(
                        color: holds ? A2Z.okOf(context) : A2Z.warnOf(context),
                        fontWeight: FontWeight.w900,
                        fontSize: 10.5,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (!r.available)
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: A2Z.warnSoftOf(context),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: A2Z.warnOf(context).withValues(alpha: 0.35)),
                ),
                child: Text(r.issue ?? 'معادلة الفرع غير متاحة للفحص الآن',
                    style: TextStyle(fontSize: 11.5, color: A2Z.warnOf(context), fontWeight: FontWeight.w800, height: 1.4)),
              )
            else ...[
              Row(
                children: [
                  Expanded(
                    child: _metricTile('مبيعات رقمية', r.digitalSales, A2Z.primaryOf(context), A2Z.infoSoftOf(context)),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _metricTile('نقدي غير مودع', r.cashPending, A2Z.warnOf(context), A2Z.warnSoftOf(context)),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _metricTile('رصيد الجيب', r.balance, A2Z.inkOf(context), A2Z.softBgOf(context)),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _metricTile('خارج (مدفوع)', r.suppliedOut, A2Z.okOf(context), A2Z.okSoftOf(context)),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _metricTile(String label, double value, Color fg, Color bg) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: fg.withValues(alpha: 0.35)),
      ),
      child: Column(
        children: [
          Text(label, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: fg)),
          const SizedBox(height: 4),
          Text(
            Money.fmt((value * 100).round(), withSymbol: false),
            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12, color: fg, fontFamily: 'monospace'),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  // ==================== تبويب 2: العائلات عبر الدول ====================
  Widget _buildFamilyDashTab(BuildContext context) {
    return FutureBuilder<List<_GovFamilyRow>>(
      future: _fetchFamily(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) {
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [GovErrorCard(message: snap.error.toString(), onRetry: () => setState(() {}))],
          );
        }
        final rows = snap.data ?? [];

        return RefreshIndicator(
          onRefresh: () async => setState(() {}),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // لافتة الشرح وسقوف التحويل
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: A2Z.surfaceOf(context),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: A2Z.lineOf(context)),
                ),
                child: Row(
                  children: [
                    Icon(SectionHead.iconForEmoji('👨‍👩‍👧'), size: 24, color: A2Z.primaryOf(context)),
                    SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('سقوف التحويلات العائلية عبر الدول',
                              style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5, color: A2Z.inkOf(context))),
                          SizedBox(height: 2),
                          Text('السقف من الخادم لكل عضو حسب توثيقه — والمراقبة بالمكافئ الدولاري',
                              style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context))),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              if (rows.isEmpty)
                Container(
                  padding: const EdgeInsets.all(32),
                  decoration: BoxDecoration(
                    color: A2Z.surfaceOf(context),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: A2Z.lineOf(context)),
                  ),
                  child: Column(
                    children: [
                      Icon(SectionHead.iconForEmoji('👨‍👩‍👧'), size: 38, color: A2Z.primaryOf(context)),
                      SizedBox(height: 8),
                      Text('لا توجد مجموعات عائلية بعد',
                          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: A2Z.inkOf(context))),
                      SizedBox(height: 4),
                      Text('ستظهر هنا سقوف التحويلات العائلية عبر الدول فور تكوين المجموعات',
                          style: TextStyle(fontSize: 12, color: A2Z.inkSoftOf(context))),
                    ],
                  ),
                )
              else
                ...rows.map((r) => _buildFamilyCard(r)),

              const SizedBox(height: 8),
              Center(
                child: Text('قراءة فقط — الرقابة على التحويلات العائلية للامتثال المالي الدولي',
                    style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context), fontWeight: FontWeight.w700)),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<List<_GovFamilyRow>> _fetchFamily() async {
    final res = await AdminGovApi.instance.dashboardFamily();
    return serverRows(res['rows']).map(_GovFamilyRow.new).toList();
  }

  Widget _buildFamilyCard(_GovFamilyRow r) {
    final cap = r.capUsd > 0 ? r.capUsd : 1.0;
    final pct = (r.totalUsd / cap).clamp(0.04, 1.0);
    final exceeded = r.withinCap == false;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: exceeded ? A2Z.destructiveOf(context).withValues(alpha: 0.40) : A2Z.lineOf(context),
          width: exceeded ? 1.5 : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(r.member, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: A2Z.inkOf(context))),
                      const SizedBox(height: 2),
                      Text('مجموعة ${r.group}', style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context))),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: r.verified ? A2Z.okSoftOf(context) : A2Z.warnSoftOf(context),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    r.verified ? '✔ موثق' : '⏳ غير موثق',
                    style: TextStyle(
                      color: r.verified ? A2Z.okOf(context) : A2Z.warnOf(context),
                      fontWeight: FontWeight.w900,
                      fontSize: 10.5,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (!r.available)
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: A2Z.warnSoftOf(context),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: A2Z.warnOf(context).withValues(alpha: 0.35)),
                ),
                child: Text(r.issue ?? 'مراقبة العضو غير متاحة الآن',
                    style: TextStyle(fontSize: 11.5, color: A2Z.warnOf(context), fontWeight: FontWeight.w800, height: 1.4)),
              )
            else ...[
              // شريط التقدم للسقف الشهري
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: pct,
                  minHeight: 8,
                  backgroundColor: A2Z.softBgOf(context),
                  valueColor: AlwaysStoppedAnimation<Color>(
                    exceeded ? A2Z.destructiveOf(context) : A2Z.primaryOf(context),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '${Money.fmt((r.totalUsd * 100).round(), cur: 'USD')}\$',
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 13,
                      color: exceeded ? A2Z.destructiveOf(context) : A2Z.inkOf(context),
                      fontFamily: 'monospace',
                    ),
                  ),
                  Text(
                    'السقف: ${Money.fmt((r.capUsd * 100).round(), cur: 'USD')}\$',
                    style: TextStyle(
                        fontSize: 11.5, fontWeight: FontWeight.w800, color: A2Z.inkSoftOf(context), fontFamily: 'monospace'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Divider(height: 1, color: A2Z.softBgOf(context)),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('${r.opsThisMonth} عملية هذا الشهر • اليوم ${Money.fmt((r.todayUsd * 100).round(), cur: 'USD')}\$',
                      style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context), fontWeight: FontWeight.w700)),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: (r.withinCap == true && r.withinDailyCap == true) ? A2Z.okSoftOf(context) : A2Z.badSoftOf(context),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      (r.withinCap == true && r.withinDailyCap == true) ? 'ضمن السقوف' : 'تجاوز السقف!',
                      style: TextStyle(
                        color: (r.withinCap == true && r.withinDailyCap == true)
                            ? A2Z.okOf(context)
                            : A2Z.destructiveOf(context),
                        fontWeight: FontWeight.w900,
                        fontSize: 10,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
