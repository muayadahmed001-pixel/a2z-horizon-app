// ============================================================
// A2Z HORIZON — لوحة الرقابة على محافظ التجار والعائلات عبر الدول
// مطابقة كاملة 1:1 مع معمارية Next.js (admin-portal.tsx: FamilyDash & MerchantsDash)
// المعادلة الرقابية: الداخل = الرصيد + الخارج • سقوف التحويلات العائلية
// ============================================================
import 'package:flutter/material.dart';
import '../../core/theme.dart';
import 'package:provider/provider.dart';
import '../../core/format.dart';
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
    final app = context.watch<AppState>();

    return FutureBuilder<List<MerchantDashRow>>(
      future: app.repo.dashboardMerchantsRows(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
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
                  gradient: const LinearGradient(
                    colors: [Color(0xFFE3F2FD), Color(0xFFF0FDF4)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: const Color(0xFF90CAF9)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(SectionHead.iconForEmoji('⚖️'), size: 20, color: A2Z.primaryOf(context)),
                        SizedBox(width: 8),
                        Text('المعادلة الرقابية لفروع المتاجر والكاشير', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5, color: Color(0xFF0A1F44))),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: A2Z.surfaceOf(context), // QA: أبيض ثابت كان يكسر الوضع الليلي
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFBFDBFE)),
                      ),
                      child: const Center(
                        child: Text(
                          'الداخل (مبيعات رقمية + نقدي بالدرج) = الخارج (رصيد الفرع + مسحوب ومورّد)',
                          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12, color: Color(0xFF1976D2)),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'تُفحص المعادلة لكل فرع ونقطة بيع لحظياً لضمان عدم وجود عجز نقدي أو مبيعات غير مقيدة بالدفتر',
                      style: TextStyle(fontSize: 11, color: Color(0xFF64748B)),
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
                      Text('لا توجد فروع تجارية بعد', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: A2Z.inkOf(context))),
                      SizedBox(height: 4),
                      Text('ستظهر هنا معادلة كل فرع كاشير لحظة إنشائه واعتماده', style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                    ],
                  ),
                )
              else
                ...rows.map((r) => _buildMerchantCard(r)),

              const SizedBox(height: 8),
              const Center(
        child: Text(' قراءة فقط — التعديل يتم عبر أقسام التشغيل وبوابات الكاشير', style: TextStyle(fontSize: 11, color: Color(0xFF94A3B8), fontWeight: FontWeight.w700)),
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
        side: const BorderSide(color: Color(0xFFE2E8F0)),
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
                    color: const Color(0xFFE3F2FD),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF90CAF9)),
                  ),
                  child: Center(child: Icon(SectionHead.iconForEmoji('🏪'), size: 20, color: A2Z.primaryOf(context))),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(r.branch, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: Color(0xFF0A1F44))),
                      const SizedBox(height: 2),
                      Text('تابع لـ ${r.hq}', style: const TextStyle(fontSize: 11, color: Color(0xFF64748B))),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: r.equationHolds ? const Color(0xFFD1FAE5) : const Color(0xFFFEF3C7),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: r.equationHolds ? const Color(0xFF34D399) : const Color(0xFFFBBF24)),
                  ),
                  child: Text(
                    r.equationHolds ? 'المعادلة مطابقة ✓' : 'تحقق فوري!',
                    style: TextStyle(
                      color: r.equationHolds ? const Color(0xFF065F46) : const Color(0xFF92400E),
                      fontWeight: FontWeight.w900,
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
                      color: const Color(0xFFEFF6FF),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFBFDBFE)),
                    ),
                    child: Column(
                      children: [
                        const Text('مبيعات رقمية', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Color(0xFF1E40AF))),
                        const SizedBox(height: 4),
                        Text(
                          Money.fmt((r.digitalSales * 100).round(), withSymbol: true),
                          style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12, color: Color(0xFF1D4ED8), fontFamily: 'monospace'),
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
                      color: const Color(0xFFFFFBEB),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFFDE68A)),
                    ),
                    child: Column(
                      children: [
                        const Text('نقدي بالدرج', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Color(0xFF92400E))),
                        const SizedBox(height: 4),
                        Text(
                          Money.fmt((r.cashPending * 100).round(), withSymbol: true),
                          style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12, color: Color(0xFFB45309), fontFamily: 'monospace'),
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
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFCBD5E1)),
                    ),
                    child: Column(
                      children: [
                        const Text('رصيد الفرع', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Color(0xFF475569))),
                        const SizedBox(height: 4),
                        Text(
                          Money.fmt((r.balance * 100).round(), withSymbol: true),
                          style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12, color: Color(0xFF0A1F44), fontFamily: 'monospace'),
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
                      color: const Color(0xFFF0FDF4),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFBBF7D0)),
                    ),
                    child: Column(
                      children: [
                        const Text('مسحوب / مورد', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Color(0xFF166534))),
                        const SizedBox(height: 4),
                        Text(
                          Money.fmt((r.suppliedOut * 100).round(), withSymbol: true),
                          style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12, color: Color(0xFF15803D), fontFamily: 'monospace'),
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
    final app = context.watch<AppState>();

    return FutureBuilder<List<FamilyDashRow>>(
      future: app.repo.dashboardFamilyRows(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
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
                          Text('سقوف التحويلات العائلية عبر الدول', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5, color: Color(0xFF0A1F44))),
                          SizedBox(height: 2),
                          Text('الحدود الشهرية: 2,000\$ للحسابات العادية و 5,000\$ للحسابات الموثقة كلياً (KYC)', style: TextStyle(fontSize: 11, color: Color(0xFF64748B))),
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
                      Text('لا توجد مجموعات عائلية بعد', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: A2Z.inkOf(context))),
                      SizedBox(height: 4),
                      Text('ستظهر هنا سقوف التحويلات العائلية عبر الدول فور تكوين المجموعات', style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                    ],
                  ),
                )
              else
                ...rows.map((r) => _buildFamilyCard(r)),

              const SizedBox(height: 8),
              const Center(
        child: Text(' قراءة فقط — الرقابة على التحويلات العائلية للامتثال المالي الدولي', style: TextStyle(fontSize: 11, color: Color(0xFF94A3B8), fontWeight: FontWeight.w700)),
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
          color: exceeded ? const Color(0xFFFCA5A5) : const Color(0xFFE2E8F0),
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
                      Text(r.member, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: Color(0xFF0A1F44))),
                      const SizedBox(height: 2),
           Text(' ${r.group} • ${r.phone}', style: const TextStyle(fontSize: 11, color: Color(0xFF64748B))),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: r.verified ? const Color(0xFFD1FAE5) : const Color(0xFFFEF3C7),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    r.verified ? '✔ موثق' : '⏳ غير موثق',
                    style: TextStyle(
                      color: r.verified ? const Color(0xFF065F46) : const Color(0xFF92400E),
                      fontWeight: FontWeight.w900,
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
                backgroundColor: const Color(0xFFF1F5F9),
                valueColor: AlwaysStoppedAnimation<Color>(
                  exceeded ? const Color(0xFFDC2626) : const Color(0xFF1976D2),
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
                    color: exceeded ? const Color(0xFFDC2626) : const Color(0xFF0A1F44),
                    fontFamily: 'monospace',
                  ),
                ),
                Text(
                  'السقف: ${Money.fmt((r.capUsd * 100).round(), cur: 'USD')}\$',
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Color(0xFF64748B), fontFamily: 'monospace'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Divider(height: 1, color: Color(0xFFF1F5F9)),
            const SizedBox(height: 8),

            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('${r.opsThisMonth} عملية هذا الشهر', style: const TextStyle(fontSize: 11, color: Color(0xFF64748B), fontWeight: FontWeight.w700)),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: r.withinCap ? const Color(0xFFD1FAE5) : const Color(0xFFFFE4E6),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    r.withinCap ? 'ضمن السقف' : 'تجاوز السقف!',
                    style: TextStyle(
                      color: r.withinCap ? const Color(0xFF065F46) : const Color(0xFF9F1239),
                      fontWeight: FontWeight.w900,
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
