// ============================================================
// A2Z HORIZON — لوحة الرقابة على محافظ التجار والعائلات عبر الدول
// المصدر الحقيقي للبيانات: GET /admin/dashboard-merchants
// + GET /admin/dashboard-family (branchSupervision / familySupervision)
// المعادلة الرقابية: الداخل = الرصيد + الخارج • سقوف التحويلات العائلية
// merge(v16.53.1): نموذج بيانات main الخادمي (_Gov*Row + AdminGovApi) داخل بنية
// فرعنا (استعلامان محفوظان يعادان عند السحب فقط + هيكل تحميل + SliverList كسول)
// مع سقوط احتياطي على قاعدة الجهاز في الوضع المحلي بلا خادم
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/api/admin_gov_api.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../design/a2z_feedback.dart';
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

  /// merge(v16.53.1): الصف من بيانات الجهاز (الوضع المحلي بلا خادم — مسار فرعنا)؛
  /// الحقول التي لا يحفظها الجهاز (moneyIn) صفر، والمعادلة من علم المطابقة المحلي
  _GovMerchantRow.fromLocal(MerchantDashRow m)
      : branch = m.branch.isEmpty ? 'فرع غير مسمى' : m.branch,
        hq = m.hq.isEmpty ? 'المركز الرئيسي' : m.hq,
        currency = m.currency,
        available = true,
        issue = null,
        digitalSales = m.digitalSales,
        cashPending = m.cashPending,
        balance = m.balance,
        moneyIn = 0,
        suppliedOut = m.suppliedOut,
        equationHolds = m.equationHolds;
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

  /// merge(v16.53.1): الصف من بيانات الجهاز — السقف اليومي غير محفوظ محلياً (null = مجهول)
  _GovFamilyRow.fromLocal(FamilyDashRow f)
      : group = f.group,
        member = f.member,
        verified = f.verified,
        available = true,
        issue = null,
        capUsd = f.capUsd,
        dailyCapUsd = 0,
        totalUsd = f.totalUsd,
        todayUsd = 0,
        opsThisMonth = f.opsThisMonth,
        withinCap = f.withinCap,
        withinDailyCap = null;
}

class AdminSupervisoryDashView extends StatefulWidget {
  const AdminSupervisoryDashView({super.key});

  @override
  State<AdminSupervisoryDashView> createState() => _AdminSupervisoryDashViewState();
}

class _AdminSupervisoryDashViewState extends State<AdminSupervisoryDashView>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  /// v16.46.3 (PERF-ROLES): استعلاما التبويبين محفوظان — كان FutureBuilder في
  /// build يعيد الاستعلام مع كل notify (كل ٢٥ ث) ويومض التحميل كل مرة.
  // merge(v16.53.1): المستقبلا المحفوظان من فرعنا يُغذّيان بمسار main الخادمي أولاً
  // ثم قاعدة الجهاز عند غياب جلسة الخادم/الاتصال (الوضع المحلي لفرعنا)
  late Future<List<_GovMerchantRow>> _merchantsFuture = _loadMerchants();
  late Future<List<_GovFamilyRow>> _familiesFuture = _loadFamilies();

  Future<void> _reloadMerchants() async {
    final Future<List<_GovMerchantRow>> next = _loadMerchants();
    setState(() => _merchantsFuture = next);
    try {
      await next;
    } catch (_) {}
  }

  Future<void> _reloadFamilies() async {
    final Future<List<_GovFamilyRow>> next = _loadFamilies();
    setState(() => _familiesFuture = next);
    try {
      await next;
    } catch (_) {}
  }

  /// الخادم مصدر الحقيقة عند الاتصال (أخطاؤه تظهر ببطاقة GovErrorCard — لوحة رقابة)
  /// وقاعدة الجهاز هي المصدر في الوضع المحلي بلا خادم
  Future<List<_GovMerchantRow>> _loadMerchants() async {
    final app = context.read<AppState>();
    if (app.hasServerSession && app.serverOnline) return _fetchMerchants();
    return (await app.repo.dashboardMerchantsRows()).map(_GovMerchantRow.fromLocal).toList();
  }

  Future<List<_GovFamilyRow>> _loadFamilies() async {
    final app = context.read<AppState>();
    if (app.hasServerSession && app.serverOnline) return _fetchFamily();
    return (await app.repo.dashboardFamilyRows()).map(_GovFamilyRow.fromLocal).toList();
  }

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
        title: const Text('الرقابة التجارية والعائلية', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
        // v15.4.2: وراثة الثيم المركزي (AppBar + TabBar) بدل الألوان الصلبة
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
    // v16.46.3 (PERF-ROLES): بلا watch — كانت كل notify (كل ٢٥ ث…) تعيد بناء التبويب
    // واستعلام اللوحة من القاعدة؛ الاستعلام الآن محفوظ في الحالة ويعاد عند السحب فقط.

    return FutureBuilder<List<_GovMerchantRow>>(
      future: _merchantsFuture,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
          // هيكل تحميل يشبه بنية التبويب بدل دوّار وسط الشاشة
          return ListView(
            padding: const EdgeInsets.all(16),
            children: const <Widget>[
              A2ZSkeleton(height: 120, radius: 18),
              SizedBox(height: 14),
              A2ZSkeletonList(count: 3),
            ],
          );
        }
        if (snap.hasError) {
          // merge(v16.53.1): إعادة المحاولة تعيد الاستعلام المحفوظ (لا setState فارغ)
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [GovErrorCard(message: snap.error.toString(), onRetry: _reloadMerchants)],
          );
        }
        final rows = snap.data ?? [];

        return RefreshIndicator(
          onRefresh: _reloadMerchants,
          // v16.46.3 (PERF-ROLES): CustomScrollView + SliverList.builder بدل
          // ListView(children: [...rows.map(…)]) — البطاقات تُبنى كسلاسل كسولة.
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.all(16),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // بطاقة المعادلة الرقابية الكبرى
                      // merge(v16.53.1): نص المعادلة من main (يصف معادلة الخادم 2103 بعملة الفرع)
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
                                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5, color: A2Z.inkOf(context))),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              decoration: BoxDecoration(
                                color: A2Z.surfaceOf(context), // QA: أبيض ثابت كان يكسر الوضع الليلي
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: A2Z.infoOf(context).withValues(alpha: 0.35)),
                              ),
                              child: Center(
                                child: Text(
                                  'داخل (2103) − خارج (مدفوع) = رصيد الجيب — بعملة الفرع وجيبه فقط',
                                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12, color: A2Z.primaryOf(context)),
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
                    ],
                  ),
                ),
              ),
              if (rows.isEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Container(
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
                          Text('لا توجد فروع تجارية بعد', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: A2Z.inkOf(context))),
                          SizedBox(height: 4),
                          Text('ستظهر هنا معادلة كل فرع كاشير لحظة إنشائه واعتماده', style: TextStyle(fontSize: 12, color: A2Z.inkSoftOf(context))),
                        ],
                      ),
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  sliver: SliverList.builder(
                    itemCount: rows.length,
                    itemBuilder: (BuildContext context, int i) => _buildMerchantCard(rows[i]),
                  ),
                ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: Column(
                    children: [
                      const SizedBox(height: 8),
                      Center(
                        child: Text('قراءة فقط — التعديل يتم عبر أقسام التشغيل وبوابات الكاشير',
                            style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context), fontWeight: FontWeight.w700)),
                      ),
                    ],
                  ),
                ),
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
                      Text(r.branch, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: A2Z.inkOf(context))),
                      const SizedBox(height: 2),
                      Text('تابع لـ ${r.hq} • ${r.currency}', style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context))),
                    ],
                  ),
                ),
                // merge(v16.53.1): شارة المعادلة تظهر للفرع المتاح فقط (منطق main) + وزن خط فرعنا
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
                      holds ? 'المعادلة مطابقة ✓' : 'تحقق فوري',
                      style: TextStyle(
                        color: holds ? A2Z.okOf(context) : A2Z.warnOf(context),
                        fontWeight: FontWeight.w600,
                        fontSize: 10.5,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            // merge(v16.53.1): حالة «غير متاح» مع سببها من main + شبكة البنود الأربعة
            // بترتيب main (مبيعات/نقدي غير مودع ثم رصيد الجيب/خارج مدفوع) بأوزان فرعنا
            if (!r.available)
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: A2Z.warnSoftOf(context),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: A2Z.warnOf(context).withValues(alpha: 0.35)),
                ),
                child: Text(r.issue ?? 'معادلة الفرع غير متاحة للفحص الآن',
                    style: TextStyle(fontSize: 11.5, color: A2Z.warnOf(context), fontWeight: FontWeight.w700, height: 1.4)),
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
          // بلا رمز العملة: عملة الفرع تظهر في ترويسة البطاقة (من main)
          Text(
            Money.fmt((value * 100).round(), withSymbol: false),
            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12, color: fg, fontFamily: 'monospace'),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  // ==================== تبويب 2: العائلات عبر الدول ====================
  Widget _buildFamilyDashTab(BuildContext context) {
    // v16.46.3 (PERF-ROLES): بلا watch — كانت كل notify (كل ٢٥ ث…) تعيد بناء التبويب
    // واستعلام اللوحة من القاعدة؛ الاستعلام الآن محفوظ في الحالة ويعاد عند السحب فقط.

    return FutureBuilder<List<_GovFamilyRow>>(
      future: _familiesFuture,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
          // هيكل تحميل يشبه بنية التبويب بدل دوّار وسط الشاشة
          return ListView(
            padding: const EdgeInsets.all(16),
            children: const <Widget>[
              A2ZSkeleton(height: 100, radius: 18),
              SizedBox(height: 14),
              A2ZSkeletonList(count: 3),
            ],
          );
        }
        if (snap.hasError) {
          // merge(v16.53.1): إعادة المحاولة تعيد الاستعلام المحفوظ (لا setState فارغ)
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [GovErrorCard(message: snap.error.toString(), onRetry: _reloadFamilies)],
          );
        }
        final rows = snap.data ?? [];

        return RefreshIndicator(
          onRefresh: _reloadFamilies,
          // v16.46.3 (PERF-ROLES): CustomScrollView + SliverList.builder بدل
          // ListView(children: [...rows.map(…)]) — البطاقات تُبنى كسلاسل كسولة.
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.all(16),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // لافتة الشرح وسقوف التحويل — نص main (السقف يأتي من الخادم حسب التوثيق)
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
                                      style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5, color: A2Z.inkOf(context))),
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
                    ],
                  ),
                ),
              ),
              if (rows.isEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Container(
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
                          Text('لا توجد مجموعات عائلية بعد', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: A2Z.inkOf(context))),
                          SizedBox(height: 4),
                          Text('ستظهر هنا سقوف التحويلات العائلية عبر الدول فور تكوين المجموعات', style: TextStyle(fontSize: 12, color: A2Z.inkSoftOf(context))),
                        ],
                      ),
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  sliver: SliverList.builder(
                    itemCount: rows.length,
                    itemBuilder: (BuildContext context, int i) => _buildFamilyCard(rows[i]),
                  ),
                ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: Column(
                    children: [
                      const SizedBox(height: 8),
                      Center(
                        child: Text('قراءة فقط — الرقابة على التحويلات العائلية للامتثال المالي الدولي',
                            style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context), fontWeight: FontWeight.w700)),
                      ),
                    ],
                  ),
                ),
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
    // merge(v16.53.1): «ضمن السقوف» يتطلب السقف الشهري واليومي معاً (منطق main)؛
    // السقف اليومي المجهول (null — لم يبعده الخادم أو صف محلي) لا يُحتسب تجاوزاً
    final withinAll = r.withinCap == true && r.withinDailyCap != false;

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
                      Text(r.member, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: A2Z.inkOf(context))),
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
                    r.verified ? '✓ موثق' : 'غير موثق',
                    style: TextStyle(
                      color: r.verified ? A2Z.okOf(context) : A2Z.warnOf(context),
                      fontWeight: FontWeight.w600,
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
                    style: TextStyle(fontSize: 11.5, color: A2Z.warnOf(context), fontWeight: FontWeight.w700, height: 1.4)),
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
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                      color: exceeded ? A2Z.destructiveOf(context) : A2Z.inkOf(context),
                      fontFamily: 'monospace',
                    ),
                  ),
                  Text(
                    'السقف: ${Money.fmt((r.capUsd * 100).round(), cur: 'USD')}\$',
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: A2Z.inkSoftOf(context), fontFamily: 'monospace'),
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
                      color: withinAll ? A2Z.okSoftOf(context) : A2Z.badSoftOf(context),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      withinAll ? 'ضمن السقوف' : 'تجاوز السقف',
                      style: TextStyle(
                        color: withinAll ? A2Z.okOf(context) : A2Z.destructiveOf(context),
                        fontWeight: FontWeight.w600,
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
