// ============================================================
// A2Z HORIZON — مركز القيادة: نظرة عامة (Screen 13)
// مطابقة كاملة 1:1 مع Next.js (admin-overview.tsx و admin-portal.tsx)
// KPIs حية + الفحوص الرقابية الثمانية + آخر القيود + روابط سريعة
// ============================================================

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/api/admin_gov_api.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';
import '../design/a2z_responsive.dart';

/// سحب مركز القيادة من نقطة الحقيقة الوحيدة: GET /admin/overview
/// ثم تحويلها لنموذج العرض نفسه (الأرقام حية من الخادم مباشرة).
Future<AdminOverviewData> _fetchServerOverview() async {
  final res = await AdminGovApi.instance.overview();
  final kycRaw = serverMap(res['kyc']) ?? const <String, dynamic>{};
  final kyc = <String, int>{
    for (final e in kycRaw.entries) e.key: serverInt(e.value),
  };
  final entries = serverRows(res['recentEntries']);
  final lastEntry = serverMap(res['lastEntry']);
  JournalEntry mapEntry(Map<String, dynamic> e) => JournalEntry(
      id: 0,
      code: serverText(e, 'entryNumber'),
      opType: serverText(e, 'operation'),
      note: serverText(e, 'description'),
      currency: serverText(e, 'currencyFrom'),
      amount: ((double.tryParse(serverTextOf(e['amountFrom'])) ?? 0) * 100).round(),
      actorId: null,
      refType: null,
      refId: null,
      createdAt: serverDate(e['createdAt']));

  return AdminOverviewData(
    usersTotal: serverInt(res['usersTotal']),
    usersNewToday: serverInt(res['usersNewToday']),
    kyc: kyc,
    storesTotal: serverInt(res['storesTotal']),
    storesActive: serverInt(res['storesActive']),
    ordersToday: serverInt(res['ordersToday']),
    ordersTotal: serverInt(res['ordersTotal']),
    entriesToday: serverInt(res['entriesToday']),
    entriesTotal: serverInt(res['entriesTotal']),
    todayVolumeUsd: double.tryParse(serverTextOf(res['todayVolumeUsd'])) ?? 0,
    lastEntry: lastEntry == null ? null : mapEntry(lastEntry),
    recentEntries: entries.map((e) => mapEntry(e)).toList(),
    checks: serverRows(res['checks'])
        .map((c) => AdminCheck(
              id: serverInt(c['id']),
              name: serverText(c, 'name'),
              passed: serverBool(c['passed']),
              details: serverText(c, 'details'),
            ))
        .toList(),
    systemHalted: serverBool(res['systemHalted']),
    haltReason: res['haltReason']?.toString(),
  );
}

class AdminOverviewView extends StatelessWidget {
  final ValueChanged<int> onNavigateTab;
  final VoidCallback? onOpenAmanah;

  const AdminOverviewView({
    super.key,
    required this.onNavigateTab,
    this.onOpenAmanah,
  });

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();

    return FutureBuilder<AdminOverviewData>(
      future: _fetchServerOverview(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
          return const LoadingView(label: 'جارٍ جلب نبض مركز القيادة…');
        }
        // فشل التحميل: بطاقة خطأ واضحة بزر إعادة محاولة بدل دوّار أبدي
        if (snap.hasError) {
          return ErrorRetryCard(label: 'تعذر تحميل مركز القيادة', onRetry: () => app.bump());
        }
        if (!snap.hasData) {
          return const LoadingView(label: 'جارٍ جلب نبض مركز القيادة…');
        }

        final data = snap.data!;
        final checksPassed = data.checks.where((c) => c.passed).length;
        final allPassed = checksPassed == data.checks.length && data.checks.isNotEmpty;

        return RefreshIndicator(
          onRefresh: () async => app.bump(),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              // ============ 0) شريط واضح: تبديل البوابات + الوضع الليلي ============
              // إصلاح طلب المستخدم: زر بارز دائم للتنقل بين لوحة الإدارة والمحفظة
              Row(
                children: [
                  const PortalSwitchPill(),
                  const Spacer(),
                  // QA: الهدف اللمسي 44×44 صريحاً (افتراضي M3 = 40×40 مرئي ملاصق للحافة)
                  IconButton(
                    icon: Icon(app.isNight ? Icons.wb_sunny_rounded : Icons.nightlight_round, size: 22),
                    tooltip: app.isNight ? 'الوضع الفاتح' : 'الوضع الليلي',
                    onPressed: app.toggleTheme,
                    style: IconButton.styleFrom(
                      fixedSize: const Size(44, 44),
                      minimumSize: const Size(44, 44),
                      maximumSize: const Size(44, 44),
                      padding: const EdgeInsets.all(10),
                      visualDensity: VisualDensity.standard,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
                  const SizedBox(width: 4),
                ],
              ),
              const SizedBox(height: 6),

              // ============ 1) هيرو مركز القيادة ============
              _buildHeroCard(context, data),
              const SizedBox(height: 16),

              // ============ 2) بطاقات KPI الأربعة ============
              _buildKpiGrid(context, data),
              const SizedBox(height: 20),

              // ============ 3) الفحوص الرقابية الثمانية الحية ============
              _buildSupervisoryChecksCard(context, data, allPassed, checksPassed),
              const SizedBox(height: 20),

              // ============ 4) آخر القيود المحاسبية المزدوجة ============
              _buildRecentEntriesCard(context, data),
              const SizedBox(height: 20),

              // ============ 5) روابط سريعة لأقسام الإدارة ============
              _buildQuickNavCard(context),
            ],
          ),
        );
      },
    );
  }

  Widget _buildHeroCard(BuildContext context, AdminOverviewData data) {
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0A1F44), Color(0xFF0D47A1), Color(0xFF1976D2)],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0D47A1).withValues(alpha: 0.35),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      padding: EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // شريط الرأس — v15.4.1 إعادة هيكلة جذرية:
          // كانت عمود الشارة (نص "آخر قيد" الطويل) يستهلك كامل العرض
          // فيخنق عمود العنوان فيلتف النص حرفاً-حرفاً عمودياً.
          // الآن: العنوان Expanded + الشارة Flexible مع لفّ آمن.
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            'مركز القيادة المالي — A2Z',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: const Color(0xFFBBDEFB),
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        SizedBox(width: 6),
                        const Icon(Icons.shield_outlined, color: Color(0xFF90CAF9), size: 16),
                      ],
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'نبض المنصة لحظة بلحظة',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              // الشارة مرنة العرض ولا تدفع العنوان خارج الشاشة
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Container(
                      // شارة الحالة مضغوطة كي لا تخنق عنوان «نبض المنصة» على الشاشات الضيقة
                      constraints: const BoxConstraints(maxWidth: 118),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: data.systemHalted
                            ? Colors.red.withValues(alpha: 0.25)
                            : const Color(0xFF10B981).withValues(alpha: 0.25),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: data.systemHalted ? Colors.redAccent : const Color(0xFF34D399),
                          width: 1.2,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: data.systemHalted ? Colors.redAccent : const Color(0xFF34D399),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              data.systemHalted ? 'النظام متوقف' : 'النظام يعمل ✓',
                              maxLines: 2,
                              softWrap: true,
                              textAlign: TextAlign.end,
                              style: TextStyle(
                                color: data.systemHalted ? Colors.red[100] : const Color(0xFFD1FAE5),
                                fontWeight: FontWeight.w900,
                                fontSize: 10.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // وصف القاعدة الذهبية — بعرض كامل الآن (كان يتلف عمودياً)
          const Text(
            'مؤشرات مجمّعة من الدفتر المحاسبي بقيد مزدوج — القاعدة الذهبية: كل ريال في المحفظة مقابل ريال حقيقي 1:1.',
            style: TextStyle(color: Colors.white70, fontSize: 11, height: 1.4),
          ),
          if (data.lastEntry != null) ...[
            const SizedBox(height: 6),
            Text(
              'آخر قيد: ${data.lastEntry!.code} • ${Ops.labels[data.lastEntry!.opType] ?? data.lastEntry!.opType}',
              textAlign: TextAlign.start,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white60, fontSize: 10.5, fontFamily: 'monospace'),
            ),
          ],

          const SizedBox(height: 16),
          const Divider(color: Colors.white24, height: 1),
          const SizedBox(height: 12),

          // توزيع حالات التوثيق KYC
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text('حالة التوثيق:', style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w700)),
              _buildKycPill('موثّق', data.kyc['VERIFIED'] ?? 0, const Color(0xFF10B981)),
              _buildKycPill('قيد المراجعة', data.kyc['SUBMITTED'] ?? 0, A2Z.warnOf(context)), // v16.42: تحذير الهوية بدل كهرمان F59E0B
              _buildKycPill('بانتظار التوثيق', data.kyc['PENDING'] ?? 0, Colors.white60),
              _buildKycPill('مرفوض', data.kyc['REJECTED'] ?? 0, Colors.redAccent),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildKycPill(String label, int count, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: TextStyle(color: color, fontSize: 10.5, fontWeight: FontWeight.w700)),
          const SizedBox(width: 5),
          Text(
            '$count',
            style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w900, fontFamily: 'monospace'),
          ),
        ],
      ),
    );
  }

  Widget _buildKpiGrid(BuildContext context, AdminOverviewData data) {
    return LayoutBuilder(
      builder: (context, constraints) => GridView.count(
      crossAxisCount: A2ZResponsive.gridColumns(
        constraints.maxWidth,
        compact: 1,
        medium: 2,
        expanded: 3,
        mediumBreakpoint: 380,
        expandedBreakpoint: 900,
      ),
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: 12,
      mainAxisSpacing: 12,
      childAspectRatio: 1.45,
      children: [
        _buildKpiCard(
          context,
          icon: Icons.people_alt_outlined,
          label: 'المستخدمون',
          value: Money.fmtInt(data.usersTotal),
          sub: 'جديد اليوم: ${Money.fmtInt(data.usersNewToday)} • موثق: ${Money.fmtInt(data.kyc['VERIFIED'] ?? 0)}',
          color: A2Z.primaryOf(context),
          onTap: () => onNavigateTab(4), // Users tab
        ),
        _buildKpiCard(
          context,
          icon: Icons.storefront_outlined,
          label: 'المتاجر',
          value: Money.fmtInt(data.storesTotal),
          sub: 'الفعّالة: ${Money.fmtInt(data.storesActive)} من أصل ${Money.fmtInt(data.storesTotal)}',
          color: A2Z.primaryOf(context),
          // المتاجر تُنشأ من طلبات الانضمام التجاري المعتمدة — قسم «الانضمام التجاري»
          // داخل تبويب «المزيد» (لا يوجد تبويب متاجر مستقل)
          onTap: () => onNavigateTab(4),
        ),
        _buildKpiCard(
          context,
          icon: Icons.receipt_long_outlined,
          label: 'طلبات اليوم',
          value: Money.fmtInt(data.ordersToday),
          sub: 'من إجمالي ${Money.fmtInt(data.ordersTotal)} طلباً على المنصة',
          color: A2Z.warnOf(context),
          onTap: () => onNavigateTab(3), // Orders
        ),
        _buildKpiCard(
          context,
          icon: Icons.layers_outlined,
          label: 'قيود اليوم',
          value: Money.fmtInt(data.entriesToday),
          // QA: حجم اليوم بفواصل آلاف (كان 129971$ بلا فواصل)
          sub: data.todayVolumeUsd > 0
              ? 'إجمالي ${Money.fmtInt(data.entriesTotal)} • حجم اليوم ≈ \$${Money.fmtInt(data.todayVolumeUsd.round())}'
              : 'من إجمالي ${Money.fmtInt(data.entriesTotal)} قيداً دفترياً',
          color: A2Z.okOf(context),
          onTap: () => onNavigateTab(1), // Banking
        ),
      ],
    ),
    );
  }

  Widget _buildKpiCard(
    BuildContext context, {
    required IconData icon,
    required String label,
    required String value,
    required String sub,
    required Color color,
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: A2Z.surfaceOf(context),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: A2Z.lineOf(context)),
          boxShadow: [
            BoxShadow(
              color: color.withValues(alpha: 0.05),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: A2Z.inkSoftOf(context)), maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(icon, color: color, size: 18),
                ),
              ],
            ),
            Text(
              value,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w900,
                color: A2Z.inkOf(context),
                fontFamily: 'monospace',
              ),
            ),
            Text(
              sub,
              style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context), fontWeight: FontWeight.w600),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSupervisoryChecksCard(
    BuildContext context,
    AdminOverviewData data,
    bool allPassed,
    int checksPassed,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: A2Z.lineOf(context)),
        boxShadow: A2Z.shadowCardOf(context),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              // العنوان Expanded بلفّ آمن — كان الصف يتجاوز العرض على الشاشات الضيقة
              Expanded(
                child: Row(
                  children: [
                    Icon(SectionHead.iconForEmoji('🧪'), size: 18, color: A2Z.primaryOf(context)),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'الفحوص الرقابية الثمانية — قراءة حية',
                        style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              StatusChip(
                allPassed ? 'الثمانية سليمة ✓' : '${data.checks.length - checksPassed} فحصاً فاشلاً',
                tone: allPassed ? 'ok' : 'bad',
                small: true,
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'محسوبة الآن من الدفتر مباشرة بلا تسجيل — الفحص الرسمي المسجَّل يُشغَّل من قسم الأمانة',
            style: TextStyle(color: A2Z.inkSoftOf(context), fontSize: 11),
          ),
          const SizedBox(height: 14),

          // شبكة الفحوص الثمانية
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
              childAspectRatio: 2.1,
            ),
            itemCount: data.checks.length,
            itemBuilder: (context, idx) {
              final c = data.checks[idx];
              final iconMap = {
                1: '🔗',
                2: '👥',
                3: '🏪',
                4: '🥇',
                5: '🥈',
                6: '👨‍👩‍👧',
                7: '⚖️',
                8: '📊',
              };
              return Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: c.passed ? A2Z.okSoftOf(context) : A2Z.badSoftOf(context),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: (c.passed ? A2Z.okOf(context) : A2Z.destructiveOf(context)).withValues(alpha: 0.30),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Row(
                            children: [
               Icon(SectionHead.iconForEmoji(iconMap[c.id] ?? ''), size: 14, color: c.passed ? A2Z.okOf(context) : A2Z.destructiveOf(context)), // QA: أيقونة Material بدل إيموجي
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  c.name,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 11,
                                    color: A2Z.inkOf(context),
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          c.passed ? '✓' : '✖',
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            color: c.passed ? A2Z.okOf(context) : A2Z.destructiveOf(context),
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      c.details,
                      style: TextStyle(fontSize: 9.5, color: A2Z.inkSoftOf(context)),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              );
            },
          ),

          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: onOpenAmanah ?? () => onNavigateTab(2),
              icon: const Icon(Icons.arrow_back, size: 14),
              label: const Text('تشغيل الفحص الرسمي المسجَّل والأمانة'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecentEntriesCard(BuildContext context, AdminOverviewData data) {
    return Container(
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: A2Z.lineOf(context)),
        boxShadow: A2Z.shadowCardOf(context),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              // عنوان Expanded بلفّ آمن + شارة العدد ثابتة
              Expanded(
                child: Row(
                  children: [
                    Icon(Icons.menu_book_rounded, size: 18, color: A2Z.primaryOf(context)),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'آخر القيود المحاسبية المزدوجة',
                        style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(width: 8),
              Text(
                'أحدث 8 قيود',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (data.recentEntries.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: Text('لا توجد قيود مسجلة بعد — ستظهر القيود المزدوجة فور تنفيذ أول عملية', style: TextStyle(color: A2Z.ink3Of(context), fontSize: 12)),
              ),
            )
          else
            ...data.recentEntries.map((e) {
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: A2Z.softBgOf(context),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: A2Z.lineOf(context)),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.primaryContainer,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        e.code,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onPrimaryContainer,
                          fontWeight: FontWeight.w900,
                          fontSize: 11,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // اسم العملية بالعربية بدل الكود الخام (DEPOSIT → إيداع)
                          Text(
                            Ops.labels[e.opType] ?? e.opType,
                            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12, color: A2Z.inkOf(context)),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            e.note.isEmpty ? 'قيد نظام آلي' : e.note,
                            style: TextStyle(fontSize: 10.5, color: A2Z.inkSoftOf(context)),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          Money.fmt(e.amount, cur: e.currency, withSymbol: true),
                          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12, color: A2Z.inkOf(context)),
                        ),
                        Text(
                          Dates.ago(e.createdAt),
                          style: TextStyle(fontSize: 10, color: A2Z.ink3Of(context)),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildQuickNavCard(BuildContext context) {
    final navItems = [
      {'title': 'الأمانة والتغطية', 'sub': 'الرصيد الحقيقي مقابل الدفتر', 'icon': Icons.shield_outlined, 'tab': 2},
      {'title': 'المصرفية والخزينة', 'sub': 'المحافظ الست والبنوك والتسوية', 'icon': Icons.account_balance_outlined, 'tab': 1},
      {'title': 'طلبات السوق', 'sub': 'مراقبة المبيعات والعمولات', 'icon': Icons.receipt_long_outlined, 'tab': 3},
      {'title': 'إدارة المستخدمين', 'sub': 'العملاء والتوثيق والأنشطة', 'icon': Icons.people_outline, 'tab': 4},
    ];

    return Container(
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: A2Z.lineOf(context)),
        boxShadow: A2Z.shadowCardOf(context),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(SectionHead.iconForEmoji('🧭'), size: 18, color: A2Z.primaryOf(context)),
              SizedBox(width: 8),
              // عنوان Expanded بلفّ آمن بدل صف غير مرن
              Expanded(
                child: Text(
                  'روابط سريعة لأقسام الرقابة والتشغيل',
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              childAspectRatio: 2.3,
            ),
            itemCount: navItems.length,
            itemBuilder: (context, idx) {
              final it = navItems[idx];
              return InkWell(
                onTap: () => onNavigateTab(it['tab'] as int),
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: A2Z.softBgOf(context),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: A2Z.lineOf(context)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(it['icon'] as IconData, color: Theme.of(context).colorScheme.primary, size: 18),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              it['title'] as String,
                              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 11, color: A2Z.inkOf(context)),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              it['sub'] as String,
                              style: TextStyle(fontSize: 9.5, color: A2Z.inkSoftOf(context)),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
