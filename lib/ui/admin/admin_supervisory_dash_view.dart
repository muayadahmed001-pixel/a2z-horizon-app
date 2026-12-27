// ============================================================
// A2Z HORIZON — لوحة الرقابة على محافظ التجار والعائلات عبر الدول
// مطابقة كاملة 1:1 مع معمارية Next.js (admin-portal.tsx: FamilyDash & MerchantsDash)
// المعادلة الرقابية: الداخل = الرصيد + الخارج • سقوف التحويلات العائلية
// ============================================================
import 'package:flutter/material.dart';
import '../../core/theme.dart';
import 'package:provider/provider.dart';
import '../../core/format.dart';
import '../design/a2z_feedback.dart';
import '../common/widgets.dart' show SectionHead;
import '../../data/models.dart';
import '../../state/app_state.dart';

class AdminSupervisoryDashView extends StatefulWidget {
  const AdminSupervisoryDashView({super.key});

  @override
  State<AdminSupervisoryDashView> createState() => _AdminSupervisoryDashViewState();
}

class _AdminSupervisoryDashViewState extends State<AdminSupervisoryDashView> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  /// v16.46.3 (PERF-ROLES): استعلاما التبويبين محفوظان — كان FutureBuilder في
  /// build يعيد الاستعلام مع كل notify (كل ٢٥ ث) ويومض التحميل كل مرة.
  late Future<List<MerchantDashRow>> _merchantsFuture = context.read<AppState>().repo.dashboardMerchantsRows();
  late Future<List<FamilyDashRow>> _familiesFuture = context.read<AppState>().repo.dashboardFamilyRows();

  Future<void> _reloadMerchants() async {
    final Future<List<MerchantDashRow>> next = context.read<AppState>().repo.dashboardMerchantsRows();
    setState(() => _merchantsFuture = next);
    try {
      await next;
    } catch (_) {}
  }

  Future<void> _reloadFamilies() async {
    final Future<List<FamilyDashRow>> next = context.read<AppState>().repo.dashboardFamilyRows();
    setState(() => _familiesFuture = next);
    try {
      await next;
    } catch (_) {}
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

    return FutureBuilder<List<MerchantDashRow>>(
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
                                Text('المعادلة الرقابية لفروع المتاجر والكاشير', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5, color: A2Z.inkOf(context))),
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
                                  'الداخل (مبيعات رقمية + نقدي بالدرج) = الخارج (رصيد الفرع + مسحوب ومورّد)',
                                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12, color: A2Z.primaryOf(context)),
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'تُفحص المعادلة لكل فرع ونقطة بيع لحظياً لضمان عدم وجود عجز نقدي أو مبيعات غير مقيدة بالدفتر',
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
                child: Text(' قراءة فقط — التعديل يتم عبر أقسام التشغيل وبوابات الكاشير', style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context), fontWeight: FontWeight.w700)),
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

  Widget _buildMerchantCard(MerchantDashRow r) {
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
                      Text('تابع لـ ${r.hq}', style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context))),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: r.equationHolds ? A2Z.okSoftOf(context) : A2Z.warnSoftOf(context),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: r.equationHolds ? A2Z.okOf(context).withValues(alpha: 0.40) : A2Z.warnOf(context).withValues(alpha: 0.50)),
                  ),
                  child: Text(
                    r.equationHolds ? 'المعادلة مطابقة ✓' : 'تحقق فوري',
                    style: TextStyle(
                      color: r.equationHolds ? A2Z.okOf(context) : A2Z.warnOf(context),
                      fontWeight: FontWeight.w600,
                      fontSize: 10.5,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // شبكة البنود الأربعة (المبيعات الرقمية / نقدي الدرج / رصيد الفرع / المورد)
            Row(
              children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: A2Z.infoSoftOf(context),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: A2Z.infoOf(context).withValues(alpha: 0.35)),
                    ),
                    child: Column(
                      children: [
                        Text('مبيعات رقمية', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: A2Z.primaryOf(context))),
                        const SizedBox(height: 4),
                        Text(
                          Money.fmt((r.digitalSales * 100).round(), withSymbol: true),
                          style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12, color: A2Z.primaryOf(context), fontFamily: 'monospace'),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: A2Z.warnSoftOf(context),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: A2Z.warnOf(context).withValues(alpha: 0.35)),
                    ),
                    child: Column(
                      children: [
                        Text('نقدي بالدرج', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: A2Z.warnOf(context))),
                        const SizedBox(height: 4),
                        Text(
                          Money.fmt((r.cashPending * 100).round(), withSymbol: true),
                          style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12, color: A2Z.warnOf(context), fontFamily: 'monospace'),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: A2Z.softBgOf(context),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: A2Z.lineOf(context)),
                    ),
                    child: Column(
                      children: [
                        Text('رصيد الفرع', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: A2Z.inkSoftOf(context))),
                        const SizedBox(height: 4),
                        Text(
                          Money.fmt((r.balance * 100).round(), withSymbol: true),
                          style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12, color: A2Z.inkOf(context), fontFamily: 'monospace'),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: A2Z.okSoftOf(context),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: A2Z.okOf(context).withValues(alpha: 0.35)),
                    ),
                    child: Column(
                      children: [
                        Text('مسحوب / مورد', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: A2Z.okOf(context))),
                        const SizedBox(height: 4),
                        Text(
                          Money.fmt((r.suppliedOut * 100).round(), withSymbol: true),
                          style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12, color: A2Z.okOf(context), fontFamily: 'monospace'),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ==================== تبويب 2: العائلات عبر الدول ====================
  Widget _buildFamilyDashTab(BuildContext context) {
    // v16.46.3 (PERF-ROLES): بلا watch — كانت كل notify (كل ٢٥ ث…) تعيد بناء التبويب
    // واستعلام اللوحة من القاعدة؛ الاستعلام الآن محفوظ في الحالة ويعاد عند السحب فقط.

    return FutureBuilder<List<FamilyDashRow>>(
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
                                  Text('سقوف التحويلات العائلية عبر الدول', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5, color: A2Z.inkOf(context))),
                                  SizedBox(height: 2),
                                  Text('الحدود الشهرية: 2,000\$ للحسابات العادية و 5,000\$ للحسابات الموثقة كلياً (KYC)', style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context))),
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
                child: Text(' قراءة فقط — الرقابة على التحويلات العائلية للامتثال المالي الدولي', style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context), fontWeight: FontWeight.w700)),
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

  Widget _buildFamilyCard(FamilyDashRow r) {
    final cap = r.capUsd > 0 ? r.capUsd : 1.0;
    final pct = (r.totalUsd / cap).clamp(0.04, 1.0);
    final exceeded = !r.withinCap;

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
           Text(' ${r.group} • ${r.phone}', style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context))),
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
            const SizedBox(height: 12),

            // شريط التقدم للسقف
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
                Text('${r.opsThisMonth} عملية هذا الشهر', style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context), fontWeight: FontWeight.w700)),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: r.withinCap ? A2Z.okSoftOf(context) : A2Z.badSoftOf(context),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    r.withinCap ? 'ضمن السقف' : 'تجاوز السقف',
                    style: TextStyle(
                      color: r.withinCap ? A2Z.okOf(context) : A2Z.destructiveOf(context),
                      fontWeight: FontWeight.w600,
                      fontSize: 10,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
