// ============================================================
// A2Z HORIZON — مركز تسوية النزاعات ومنظومة الامتثال AML/CFT
// مطابقة كاملة 1:1 مع Next.js (admin-shared.tsx & admin-portal.tsx)
// قرارات النزاعات والتعويض الفوري من أمانة المنصة + مراقبة مكافحة غسل الأموال
// v16: كل أرقام الامتثال محسوبة الآن من الدفتر (لا «100% طبيعي» ثابتة)
//     + ألوان theme-aware (كانت بطاقات بيضاء بنصوص كحلية تختفي في الوضع الليلي)
// v16.49 (AFIN): تبويب ثالث — موافقات التحصيل (consent) بالمسار الخادمي
//     الكامل: pending → collection-review → resolve-collection-v1 (بمفتاح
//     المعاينة نفسه) → collection-status بمتابعة تلقائية.
// ============================================================
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/api/admin_fin_api.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/server_ui_kit.dart';
import '../common/widgets.dart';

class AdminDisputesAmlView extends StatefulWidget {
  const AdminDisputesAmlView({super.key});

  @override
  State<AdminDisputesAmlView> createState() => _AdminDisputesAmlViewState();
}

class _AdminDisputesAmlViewState extends State<AdminDisputesAmlView> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  String _disputeFilter = 'ALL';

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
    return Scaffold(
      appBar: AppBar(
        title: const Text('النزاعات والامتثال المالي AML', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
        // v15.4.2: وراثة الثيم المركزي (AppBar + TabBar) بدل الألوان الصلبة
        elevation: 0,
        bottom: TabBar(
          controller: _tabController,
          indicatorWeight: 3,
          tabs: const [
            Tab(text: 'تسوية النزاعات'),
            Tab(text: 'الامتثال المالي AML'),
            Tab(text: 'موافقات التحصيل'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildDisputesTab(context),
          _buildAmlComplianceTab(context),
          const _ConsentReviewTab(),
        ],
      ),
    );
  }

  // ==================== تبويب 1: مركز تسوية النزاعات ====================
  Widget _buildDisputesTab(BuildContext context) {
    final app = context.watch<AppState>();
    final cs = Theme.of(context).colorScheme;

    return FutureBuilder<List<AdminDisputeListItem>>(
      future: app.repo.adminDisputesDetailed(status: 'ALL'),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
          return const LoadingView(label: 'جارٍ جلب النزاعات…');
        }
        if (snap.hasError) {
          return ErrorRetryCard(label: 'تعذر جلب النزاعات', onRetry: () => app.bump());
        }
        final allDisputes = snap.data ?? [];

        int openCount = 0;
        int resolvedCount = 0;
        int totalCompensations = 0;

        for (final d in allDisputes) {
          if (d.status == 'OPEN') openCount++;
          if (d.status == 'RESOLVED') {
            resolvedCount++;
            totalCompensations += d.amount;
          }
        }

        final filtered = allDisputes.where((d) {
          if (_disputeFilter == 'ALL') return true;
          return d.status == _disputeFilter;
        }).toList();

        return RefreshIndicator(
          onRefresh: () async => app.bump(),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // بطاقات الإحصاءات الثلاث
              Row(
                children: [
                  Expanded(
                    child: _buildMiniStat(
                      label: 'نزاعات مفتوحة',
                      value: '$openCount',
                      icon: '⚖️',
                      color: A2Z.warnOf(context),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _buildMiniStat(
                      label: 'تمت تسويتها',
                      value: '$resolvedCount',
                      icon: '✅',
                      color: A2Z.okOf(context),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              _buildMiniStat(
                label: 'إجمالي التعويضات المسددة من الضمان',
                value: Money.fmt(totalCompensations, withSymbol: true),
                icon: '💰',
                color: cs.primary,
              ),
              const SizedBox(height: 14),

              // فلاتر الحالة — v16.45 QA: شرائح أفقية → قائمة منسدلة واحدة
              // مع الحفاظ على العدّادات الحية وقيمة الفلتر نفسها
              DropdownButtonFormField<String>(
                key: ValueKey('disputes-filter-$_disputeFilter'),
                initialValue: _disputeFilter,
                isExpanded: true,
                borderRadius: BorderRadius.circular(14),
                decoration: InputDecoration(
                  labelText: 'فلتر حالة النزاع',
                  prefixIcon: const Icon(Icons.filter_list_rounded, size: 18),
                  filled: true,
                  fillColor: A2Z.softBgOf(context),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                ),
                items: [
                  DropdownMenuItem(
                    value: 'ALL',
                    child: Row(children: [
                      const Icon(Icons.list_alt_rounded, size: 17),
                      const SizedBox(width: 8),
                      Expanded(child: Text('الكل (${allDisputes.length})')),
                    ]),
                  ),
                  DropdownMenuItem(
                    value: 'OPEN',
                    child: Row(children: [
                      const Icon(Icons.gavel_rounded, size: 17),
                      const SizedBox(width: 8),
                      Expanded(child: Text('قيد الانتظار ($openCount)')),
                    ]),
                  ),
                  DropdownMenuItem(
                    value: 'RESOLVED',
                    child: Row(children: [
                      const Icon(Icons.check_circle_outline_rounded, size: 17),
                      const SizedBox(width: 8),
                      Expanded(child: Text('مسوى بالتعويض ($resolvedCount)')),
                    ]),
                  ),
                  DropdownMenuItem(
                    value: 'REJECTED',
                    child: Row(children: [
                      const Icon(Icons.cancel_outlined, size: 17),
                      const SizedBox(width: 8),
                      Expanded(child: Text('مردود (${allDisputes.where((d) => d.status == "REJECTED").length})')),
                    ]),
                  ),
                ],
                onChanged: (v) {
                  if (v == null) return;
                  setState(() => _disputeFilter = v);
                },
              ),
              const SizedBox(height: 14),

              // قائمة النزاعات
              if (filtered.isEmpty)
                Container(
                  padding: const EdgeInsets.all(32),
                  decoration: BoxDecoration(
                    color: cs.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: cs.outline.withValues(alpha: 0.5)),
                  ),
                  child: Column(
                    children: [
                      Icon(SectionHead.iconForEmoji('⚖️'), size: 38, color: A2Z.primaryOf(context)),
                      const SizedBox(height: 8),
                      Text('لا توجد نزاعات في هذا التبويب', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: A2Z.inkOf(context))),
                      const SizedBox(height: 4),
                      Text('أي شكوى جديدة ستظهر هنا فور تقديمها', style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context))),
                    ],
                  ),
                )
              else
                ...filtered.map((disp) => _buildDisputeCard(context, app, disp)),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDisputeCard(BuildContext context, AppState app, AdminDisputeListItem disp) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isOpen = disp.status == 'OPEN';
    final isResolved = disp.status == 'RESOLVED';
    final accent = isOpen
        ? A2Z.warnOf(context)
        : (isResolved ? A2Z.okOf(context) : A2Z.destructiveOf(context));

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: isOpen ? accent.withValues(alpha: 0.7) : cs.outline.withValues(alpha: 0.5),
          width: isOpen ? 1.5 : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: isDark ? 0.18 : 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    isOpen ? Icons.gavel : (isResolved ? Icons.check_circle : Icons.cancel),
                    size: 20,
                    color: accent,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'نزاع #${disp.id} ${disp.orderCode != null ? "• طلب ${disp.orderCode}" : ""}',
                        style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5, color: A2Z.inkOf(context)),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'الشاكي: ${disp.complainantName} • ضد: ${disp.respondentName}',
                        style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context)),
                      ),
                    ],
                  ),
                ),
                if (disp.amount > 0)
                  Text(
                    Money.fmt(disp.amount, withSymbol: true),
                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5, color: cs.primary, fontFamily: 'monospace'),
                  ),
              ],
            ),
            const SizedBox(height: 10),

            // سبب النزاع
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: A2Z.softBgOf(context),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: cs.outline.withValues(alpha: 0.4)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('موضوع الشكوى والسبب:', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: A2Z.ink3Of(context))),
                  const SizedBox(height: 2),
                  Text(disp.reason, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: A2Z.inkOf(context))),
                ],
              ),
            ),

            if (disp.resolution != null && disp.resolution!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: (isResolved ? A2Z.okOf(context) : A2Z.destructiveOf(context)).withValues(alpha: isDark ? 0.16 : 0.10),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: (isResolved ? A2Z.okOf(context) : A2Z.destructiveOf(context)).withValues(alpha: 0.4)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isResolved ? 'القرار الإداري (تم التعويض والتسوية):' : 'القرار الإداري (رد الشكوى):',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: isResolved ? A2Z.okOf(context) : A2Z.destructiveOf(context),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(disp.resolution!, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: A2Z.inkOf(context))),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 10),

            // أزرار اتخاذ القرار إن كان مفتوحاً
            if (isOpen)
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: A2Z.inkSoftOf(context),
                        side: BorderSide(color: cs.outline),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        minimumSize: const Size(44, 44),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                      ),
                      onPressed: () async {
                        final ok = await confirmMoney(
                          context,
                          title: 'رد النزاع #${disp.id}',
                          amountLine: 'هل تريد إغلاق النزاع ورد الشكوى دون تعويض مالي؟',
                          confirmLabel: 'رد الشكوى',
                        );
                        if (!ok || !context.mounted) return;
                        final r = await app.orders.resolveDispute(
                          adminId: app.me!.id,
                          disputeId: disp.id,
                          resolution: 'تم فحص الحالة وتقرر رد الشكوى لعدم ثبوت الضرر',
                          refundComplainant: false,
                        );
                        if (!context.mounted) return;
                        toast(context, r.message, error: !r.ok);
                        if (r.ok) {
                          app.bump();
                          setState(() {});
                        }
                      },
                      child: const Text('رد الشكوى', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: A2Z.okOf(context),
                        foregroundColor: Theme.of(context).colorScheme.onPrimary,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        minimumSize: const Size(44, 44),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                      ),
                      onPressed: () async {
                        final ok = await confirmMoney(
                          context,
                          title: 'تسوية النزاع #${disp.id}',
                          amountLine: disp.amount > 0 ? 'صرف تعويض فوري بمبلغ ${Money.fmt(disp.amount, withSymbol: true)} للشاكي؟' : 'تأكيد التسوية الإدارية؟',
                          confirmLabel: 'اعتماد التعويض والتسوية',
                        );
                        if (!ok || !context.mounted) return;
                        final r = await app.orders.resolveDispute(
                          adminId: app.me!.id,
                          disputeId: disp.id,
                          resolution: 'تسوية معتمدة وتعويض الشاكي من حساب الضمان',
                          refundComplainant: true,
                        );
                        if (!context.mounted) return;
                        toast(context, r.message, error: !r.ok);
                        if (r.ok) {
                          app.bump();
                          setState(() {});
                        }
                      },
                      child: const Text('تعويض وتسوية', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
                    ),
                  ),
                ],
              )
            else
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'تاريخ التسوية: ${disp.resolvedAt != null ? Dates.fmtDate(disp.resolvedAt!) : Dates.fmtDate(disp.createdAt)}',
                    style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context)),
                  ),
                  Text('مغلق ومسجل بالدفتر', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: A2Z.inkSoftOf(context))),
                ],
              ),
          ],
        ),
      ),
    );
  }

  // ==================== تبويب 2: منظومة الامتثال ومكافحة غسل الأموال ====================
  Widget _buildAmlComplianceTab(BuildContext context) {
    final app = context.watch<AppState>();
    final cs = Theme.of(context).colorScheme;

    // كل الأرقام محسوبة الآن: الفحوص الرقابية من الدفتر + آخر القيود الكبيرة + قائمة العقوبات
    return RefreshIndicator(
      onRefresh: () async => app.bump(),
      child: FutureBuilder<List<Object?>>(
        future: Future.wait<Object>([
          app.repo.liveSupervisoryChecks(),
          app.repo.entries(limit: 50),
          app.repo.sanctions(),
        ]),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
            return const LoadingView(label: 'جارٍ فحص القيود وحساب مؤشرات الامتثال…');
          }
          if (snap.hasError) {
            return ErrorRetryCard(label: 'تعذر حساب مؤشرات الامتثال', onRetry: () => app.bump());
          }
          final checks = (snap.data?[0] as List<AdminCheck>?) ?? const <AdminCheck>[];
          final entries = (snap.data?[1] as List<JournalEntry>?) ?? const <JournalEntry>[];
          final sanctions = (snap.data?[2] as List<Sanction>?) ?? const <Sanction>[];

          final failed = checks.where((c) => !c.passed).length;
          final allOk = checks.isNotEmpty && failed == 0;
          // عتبة «عملية كبيرة»: مليون ريال (بالوحدات الصغرى) — آخر 50 قيداً
          const bigThresholdMinor = 1000000 * 100;
          final bigEntries = entries.where((e) => e.amount >= bigThresholdMinor).toList();
          final activeSanctions = sanctions.where((s) => s.active == 1).length;

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // 4 إحصاءات امتثال — كلها محسوبة
              Row(
                children: [
                  Expanded(
                    child: _buildMiniStat(
                      label: 'حالة الفحوص الرقابية',
                      value: checks.isEmpty ? 'لا بيانات' : (allOk ? 'سليمة (${checks.length})' : '$failed تحتاج مراجعة'),
                      icon: '🛡️',
                      color: checks.isEmpty
                          ? cs.onSurfaceVariant
                          : (allOk ? A2Z.okOf(context) : A2Z.warnOf(context)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _buildMiniStat(
                      label: 'فحوص منفذة الآن',
                      value: '${checks.length} فحصاً',
                      icon: '⚡',
                      color: cs.primary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _buildMiniStat(
                      label: 'عمليات كبيرة (آخر 50 قيداً)',
                      value: '${bigEntries.length} عملية',
                      icon: '⚠️',
                      color: bigEntries.isEmpty
                          ? A2Z.okOf(context)
                          : A2Z.warnOf(context),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _buildMiniStat(
                      label: 'أرقام محظورة',
                      value: '$activeSanctions رقماً',
                      icon: '🚫',
                      color: A2Z.primaryOf(context),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // لوحة المؤشرات الرقابية (Royal Blue) — نتائج الفحوص الحقيقية
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF0A1F44), Color(0xFF1E3A8A)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: [
                    BoxShadow(color: const Color(0xFF0A1F44).withValues(alpha: 0.15), blurRadius: 10, offset: const Offset(0, 4)),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.security, color: Color(0xFF93C5FD), size: 22),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text('الفحوص الرقابية — محسوبة الآن من الدفتر', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13.5)),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: (allOk ? const Color(0xFF10B981) : A2Z.warnOf(context)).withValues(alpha: 0.2), // v16.42: تحذير الهوية بدل كهرمان F59E0B
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            allOk ? 'كلها سليمة' : '$failed للمراجعة',
                            style: TextStyle(color: allOk ? const Color(0xFF34D399) : const Color(0xFFFBBF24), fontWeight: FontWeight.w800, fontSize: 10),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    if (checks.isEmpty)
                      const Text(
                        'لا توجد قيود لفحصها بعد — تظهر النتائج فور تنفيذ أول عملية',
                        style: TextStyle(color: Colors.white70, fontSize: 11.5, height: 1.5),
                      )
                    else
                      for (int i = 0; i < checks.length; i++) ...[
                        _buildAmlIndicatorRow(checks[i].name, checks[i].passed ? 'سليم' : 'يحتاج مراجعة', checks[i].passed),
                        if (checks[i].details.trim().isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 2, right: 12),
                            child: Text(
                              checks[i].details,
                              style: const TextStyle(color: Colors.white54, fontSize: 10.5, height: 1.4),
                            ),
                          ),
                        if (i < checks.length - 1) const SizedBox(height: 8),
                      ],
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // مراقبة العمليات الكبيرة وفوق العتبة
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: cs.surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: cs.outline.withValues(alpha: 0.5)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(SectionHead.iconForEmoji('📊'), size: 18, color: A2Z.primaryOf(context)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text('العمليات الكبيرة — من آخر 50 قيداً', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5, color: A2Z.inkOf(context))),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text('العمليات التي تتجاوز 1,000,000 ر.ي تُعرض هنا للمراجعة اليدوية', style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context))),
                    const SizedBox(height: 12),
                    if (entries.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text('لا توجد عمليات مسجلة حديثاً', style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context))),
                      )
                    else if (bigEntries.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text('لا توجد عمليات فوق العتبة في آخر ${entries.length} قيداً', style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context))),
                      )
                    else
                      ...bigEntries.take(8).map((e) => Container(
                            margin: const EdgeInsets.only(bottom: 6),
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: A2Z.softBgOf(context),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              children: [
                                Text(
                                  e.code.isNotEmpty ? e.code : '#${e.id}',
                                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 11, color: cs.primary, fontFamily: 'monospace'),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    e.note.isNotEmpty ? e.note : (Ops.labels[e.opType] ?? 'قيد نظام'),
                                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: A2Z.inkOf(context)),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                Text(
                                  Money.fmt(e.amount, withSymbol: true),
                                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 11.5, fontFamily: 'monospace', color: A2Z.inkOf(context)),
                                ),
                              ],
                            ),
                          )),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // بطاقة القواعد الرقابية المعتمدة
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: A2Z.okOf(context).withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: A2Z.okOf(context).withValues(alpha: 0.35)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('السياسات والضوابط الرقابية المطبقة تلقائياً:', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5, color: A2Z.okOf(context))),
                    const SizedBox(height: 6),
                    Text('• يُفحص تطابق الاسم والرقم مع قائمة العقوبات قبل اعتماد أي معاملة في الأستاذ.', style: TextStyle(fontSize: 11, color: A2Z.inkOf(context), height: 1.4)),
                    Text('• يتم تعليق العمليات فوراً في حال تجاوز سقف السحب اليومي للحسابات غير الموثقة.', style: TextStyle(fontSize: 11, color: A2Z.inkOf(context), height: 1.4)),
                    Text('• التحويلات العائلية مشروطة بحد أقصى شهري 2,000\$ (أو 5,000\$ للموثقين كلياً).', style: TextStyle(fontSize: 11, color: A2Z.inkOf(context), height: 1.4)),
                    Text('• كل تسوية لنزاع تُسجل قيداً محاسبياً مع ختم التدقيق.', style: TextStyle(fontSize: 11, color: A2Z.inkOf(context), height: 1.4)),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Center(
                child: Text('المؤشرات أعلاه محسوبة من الدفتر الآن — تُحدَّث مع كل سحب للتحديث', style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context), fontWeight: FontWeight.w700)),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildAmlIndicatorRow(String label, String status, bool ok) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(child: Text(label, style: const TextStyle(color: Colors.white70, fontSize: 11.5, fontWeight: FontWeight.w600))),
          Text(
            status,
            style: TextStyle(
              color: ok ? const Color(0xFF86EFAC) : const Color(0xFFFCA5A5),
              fontWeight: FontWeight.w900,
              fontSize: 11.5,
            ),
          ),
        ],
      ),
    );
  }

  /// بطاقة إحصاء صغيرة theme-aware (كانت خلفية باستيل ثابتة ونص كحلي يختفي ليلاً)
  Widget _buildMiniStat({required String label, required String value, required String icon, required Color color}) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: color)),
                const SizedBox(height: 2),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: A2Z.inkOf(context), fontFamily: 'monospace'),
                ),
              ],
            ),
          ),
          Icon(SectionHead.iconForEmoji(icon), size: 22, color: color), // QA: أيقونة Material بدل إيموجي
        ],
      ),
    );
  }
}

// ============================================================
// تبويب 3: موافقات التحصيل — consent بالمسار الخادمي الكامل
//   pending → collection-review → resolve-collection-v1 → collection-status
// التحصيل خصم من جيب العميل لصالح التاجر بموافقته الصريحة —
// ليست إعادة مبلغ إلى العميل أبداً.
// ============================================================
class _ConsentReviewTab extends StatefulWidget {
  const _ConsentReviewTab();

  @override
  State<_ConsentReviewTab> createState() => _ConsentReviewTabState();
}

class _ConsentReviewTabState extends State<_ConsentReviewTab> {
  final api = AdminFinApi.instance;
  final _statusKeyCtrl = TextEditingController();

  List<Map<String, dynamic>> consents = [];
  List<Map<String, dynamic>> pockets = [];
  String? error;
  String? notice;
  bool busy = false;
  bool acting = false;

  // متابعة عملية التحصيل ثنائية الطور (مفتاح + حالة + تحديث تلقائي)
  Timer? _opTimer;
  String? opKey;
  String? opLabel;
  Map<String, dynamic>? opStatus;
  bool polling = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    _opTimer?.cancel();
    _statusKeyCtrl.dispose();
    super.dispose();
  }

  Future<void> load() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final results =
          await Future.wait([api.consentPending(), api.walletPockets()]);
      if (!mounted) return;
      final pending = results[0];
      final walletRes = results[1];
      final wallet = serverMap(walletRes['wallet']);
      setState(() {
        consents = serverRows(pending['consents']);
        pockets = serverRows(wallet['pockets'])
            .where((p) =>
                serverText(p, 'pocketNumber') != 'POCKET_4' &&
                serverText(p, 'currency').isNotEmpty)
            .toList();
      });
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  // ---------- متابعة العملية ----------
  void startTracking(String key, String label) {
    _opTimer?.cancel();
    opKey = key;
    opLabel = label;
    opStatus = null;
    polling = true;
    if (mounted) setState(() {});
    _opTimer = Timer.periodic(const Duration(seconds: 5), (_) => pollStatus());
    pollStatus();
  }

  Future<void> pollStatus() async {
    final k = opKey;
    if (k == null) return;
    try {
      final res = await api.consentCollectionStatus(key: k);
      opStatus = res;
      if (serverBool(res['found'])) {
        _opTimer?.cancel();
        polling = false;
      }
    } catch (_) {
      // يُعاد الفحص في الدورة التالية
    }
    if (mounted) setState(() {});
  }

  void dismissTracking() {
    _opTimer?.cancel();
    _opTimer = null;
    opKey = null;
    opLabel = null;
    opStatus = null;
    polling = false;
    if (mounted) setState(() {});
  }

  // ---------- اختيار جيب الخصم (customerPocketId) ----------
  Future<Map<String, dynamic>?> _pickPocket(String currency) async {
    final candidates =
        pockets.where((p) => serverText(p, 'currency') == currency).toList();
    if (candidates.isEmpty) {
      toast(context, 'لا يوجد جيب نقدي بنفس عملة التحصيل ($currency) في محفظة الجلسة', error: true);
      return null;
    }
    if (candidates.length == 1) return candidates.first;
    return showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => SimpleDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('اختر جيب الخصم ($currency)', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
        children: [
          for (final p in candidates)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, p),
              child: Row(
                children: [
                  Icon(Icons.account_balance_wallet_rounded, size: 18, color: A2Z.primaryOf(ctx)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${serverText(p, 'pocketNumber')} — رصيد ${serverMoney(p['cashBalance'])} (متاح ${serverMoney(p['available'] ?? p['cashBalance'])})',
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  // ---------- دورة التحصيل: معاينة ← تأكيد ----------
  Future<void> collectionFlow(Map<String, dynamic> consent) async {
    final consentId = serverText(consent, 'id');
    final currency = serverText(consent, 'currency');
    final pocket = await _pickPocket(currency);
    if (pocket == null) return;
    final pocketId = serverText(pocket, 'id');

    setState(() {
      acting = true;
      error = null;
      notice = null;
    });
    Map<String, dynamic>? review;
    try {
      review = await api.consentCollectionReview(
          consentId: consentId, customerPocketId: pocketId);
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
      if (mounted) setState(() => acting = false);
      return;
    }
    if (!mounted) return;
    setState(() => acting = false);
    await _confirmCollection(review, pocketId);
  }

  Future<void> _confirmCollection(
      Map<String, dynamic> review, String pocketId) async {
    final key = serverText(review, 'idempotencyKey');
    final token = serverText(review, 'quoteToken');
    final payee = serverMap(review['payee']);
    final source = serverMap(review['source']);
    final destination = serverMap(review['destination']);
    final risk = serverMap(review['riskEvidence']);
    final limits = serverRows(review['limitEvidence']);
    final consentInfo = serverMap(review['consent']);

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('معاينة التحصيل قبل التنفيذ',
            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'خصم من جيبك لصالح التاجر — ليست إعادة مبلغ إليك.',
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: A2Z.warnOf(ctx)),
              ),
              const SizedBox(height: 10),
              ServerInfoRow(label: 'المستفيد', value: serverText(payee, 'hqName'), icon: Icons.storefront_rounded),
              ServerInfoRow(label: 'الفرع', value: serverText(payee, 'branchName'), icon: Icons.call_split_rounded),
              ServerInfoRow(
                  label: 'المبلغ',
                  value: '${serverMoney(review['amount'])} ${serverText(review, 'currency')}',
                  icon: Icons.attach_money_rounded,
                  valueColor: A2Z.warnOf(ctx)),
              ServerInfoRow(label: 'الرسوم', value: serverMoney(review['feeAmount']), icon: Icons.percent_rounded),
              ServerInfoRow(label: 'سعر الصرف', value: serverMoney(review['exchangeRate']), icon: Icons.currency_exchange_rounded),
              ServerInfoRow(
                  label: 'جيب الخصم',
                  value: '${serverText(source, 'pocketNumber')} (متاح ${serverMoney(source['available'])})',
                  icon: Icons.account_balance_wallet_rounded),
              ServerInfoRow(
                  label: 'جيب المستفيد', value: serverText(destination, 'pocketNumber'), icon: Icons.savings_rounded),
              ServerInfoRow(
                  label: 'المكافئ الدولاري للحدود', value: '${serverMoney(risk['usd'])} USD', icon: Icons.public_rounded),
              if (serverText(consentInfo, 'note').isNotEmpty)
                ServerInfoRow(label: 'ملاحظة الطلب', value: serverText(consentInfo, 'note'), icon: Icons.notes_rounded),
              if (limits.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('حدود التحصيل المعتمدة:',
                          style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: A2Z.ink3Of(ctx))),
                      for (final l in limits)
                        Text(
                          '${serverText(l, 'period')}: سقف ${serverMoney(l['capUsd'])} USD — مستهلك ${serverMoney(l['usedUsd'])}',
                          style: TextStyle(fontSize: 10, color: A2Z.inkSoftOf(ctx)),
                        ),
                    ],
                  ),
                ),
              const SizedBox(height: 8),
              ServerInfoRow(label: 'صلاحية المعاينة', value: serverText(review, 'expiresAt'), icon: Icons.timer_outlined),
              ServerInfoRow(label: 'مفتاح العملية', value: key, icon: Icons.vpn_key_rounded),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('رجوع')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('تنفيذ التحصيل')),
        ],
      ),
    );
    if (ok != true) return;

    setState(() => acting = true);
    try {
      final res = await api.consentResolveCollection(
        consentId: serverText(review, 'consentId'),
        customerPocketId: pocketId,
        quoteToken: token,
        idempotencyKey: key,
      );
      if (!mounted) return;
      final entry = serverMap(res['entry']);
      startTracking(key, 'تحصيل ${serverText(payee, 'hqName')}');
      setState(() => notice =
          'نُفّذ التحصيل — القيد ${serverText(entry, 'entryNumber')} (الحالة ${serverText(res, 'consentStatus')})');
      await load();
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => acting = false);
    }
  }

  // ---------- رفض طلب التحصيل ----------
  Future<void> rejectConsent(Map<String, dynamic> consent) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('رفض طلب التحصيل', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
        content: Text(
          'لن يُخصم أي مبلغ من المحفظة — طلب ${serverText(consent, 'merchantName')} بمبلغ '
          '${serverMoney(consent['amount'])} ${serverText(consent, 'currency')} يُرفض نهائياً.',
          style: const TextStyle(fontSize: 12.5, height: 1.5),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('رجوع')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('رفض الطلب')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() {
      acting = true;
      error = null;
    });
    try {
      await api.consentRejectRefund(consentId: serverText(consent, 'id'));
      if (!mounted) return;
      setState(() => notice = 'رُفض طلب التحصيل ${serverText(consent, 'id')}');
      await load();
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => acting = false);
    }
  }

  // ---------- استعلام حالة مفتاح تحصيل ----------
  Future<void> queryStatus() async {
    final key = _statusKeyCtrl.text.trim();
    if (key.isEmpty) {
      toast(context, 'أدخل مفتاح عملية التحصيل', error: true);
      return;
    }
    setState(() => error = null);
    try {
      final res = await api.consentCollectionStatus(key: key);
      if (!mounted) return;
      startTracking(key, 'عملية تحصيل');
      opStatus = res;
      if (mounted) setState(() {});
      if (!serverBool(res['found'])) {
        toast(context, 'لا إيصال مكتمل لهذا المفتاح — بدأت المتابعة التلقائية', warning: true);
      }
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final found = serverBool(opStatus?['found']);
    final receipt = serverMap(opStatus?['receipt']);
    final entry = serverMap(receipt['entry']);
    final consentStatus = serverText(receipt, 'consentStatus');

    return RefreshIndicator(
      onRefresh: load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (busy && consents.isEmpty)
            const LoadingView(label: 'جارٍ جلب طلبات التحصيل من الخادم…'),
          if (error != null) ServerNotice(message: error!),
          if (notice != null) ServerNotice(message: notice!, error: false),

          // شريط متابعة العملية (مفتاح + حالة + تحديث تلقائي كل 5 ثوان)
          if (opKey != null)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: found ? A2Z.okSoftOf(context) : A2Z.infoSoftOf(context),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                    color: (found ? A2Z.okOf(context) : A2Z.infoOf(context)).withValues(alpha: 0.4)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        found ? Icons.verified_rounded : Icons.autorenew_rounded,
                        size: 18,
                        color: found ? A2Z.okOf(context) : A2Z.infoOf(context),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${opLabel ?? 'عملية تحصيل'} — ${found ? 'مكتملة ومسجلة' : 'قيد المتابعة'}',
                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900, color: A2Z.inkOf(context)),
                        ),
                      ),
                      if (polling)
                        const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                      IconButton(
                        tooltip: 'تحديث الحالة الآن',
                        icon: const Icon(Icons.refresh_rounded, size: 18),
                        onPressed: pollStatus,
                      ),
                      IconButton(
                        tooltip: 'إغلاق الشريط',
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: dismissTracking,
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text('مفتاح العملية: $opKey',
                      style: TextStyle(fontSize: 10.5, fontFamily: 'monospace', color: A2Z.inkSoftOf(context))),
                  if (found && consentStatus.isNotEmpty)
                    Text('حالة التحصيل: $consentStatus — القيد ${serverText(entry, 'entryNumber')}',
                        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: A2Z.okOf(context))),
                  if (!found)
                    Text('لا إيصال مكتمل بعد — يُعاد الفحص تلقائياً كل 5 ثوان',
                        style: TextStyle(fontSize: 10, color: A2Z.ink3Of(context))),
                ],
              ),
            ),

          const ServerSectionHeader(
            title: 'طلبات التحصيل المعلقة',
            icon: Icons.policy_outlined,
            subtitle: 'خصم من محفظة العميل لصالح التاجر بموافقته الصريحة — ليست استرداداً',
          ),
          const SizedBox(height: 12),
          if (consents.isEmpty && !busy)
            const ServerEmpty(
              title: 'لا توجد طلبات تحصيل معلقة',
              sub: 'عندما يطلب تاجر تحصيلاً من محفظة صاحب هذه الجلسة يظهر هنا لاعتماده أو رفضه',
              icon: Icons.task_alt_rounded,
            ),
          for (final c in consents) _buildConsentCard(context, c),

          // استعلام حالة مفتاح تحصيل سابق
          const SizedBox(height: 8),
          ServerCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const ServerSectionHeader(
                  title: 'متابعة عملية تحصيل بمفتاحها',
                  icon: Icons.manage_search_rounded,
                  subtitle: 'الإيصال الدائم للمفتاح نفسه بعد اكتمال resolve-collection-v1',
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _statusKeyCtrl,
                  textDirection: TextDirection.ltr,
                  decoration: const InputDecoration(
                    labelText: 'مفتاح العملية (idempotencyKey)',
                    prefixIcon: Icon(Icons.vpn_key_rounded, size: 20),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                ServerSecondaryButton(
                  label: 'استعلام ومتابعة الحالة',
                  icon: Icons.search_rounded,
                  onPressed: queryStatus,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildConsentCard(BuildContext context, Map<String, dynamic> c) {
    return ServerCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                    color: A2Z.warnOf(context).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(9)),
                child: Icon(Icons.storefront_rounded, size: 17, color: A2Z.warnOf(context)),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(serverText(c, 'merchantName'),
                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: A2Z.inkOf(context)),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
              ),
              StatusChip('بانتظار الموافقة', tone: 'warn', small: true),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '${serverMoney(c['amount'])} ${serverText(c, 'currency')}',
            style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 20, color: A2Z.goldDark),
          ),
          const SizedBox(height: 2),
          Text('خصم من الجيب لصالح التاجر — ليس إعادة مبلغ',
              style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context))),
          if (serverText(c, 'note').isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(serverText(c, 'note'),
                style: TextStyle(fontSize: 11.5, color: A2Z.inkSoftOf(context), height: 1.4)),
          ],
          const SizedBox(height: 6),
          ServerInfoRow(label: 'معرف الطلب', value: serverText(c, 'id'), icon: Icons.tag_rounded),
          ServerInfoRow(label: 'أُنشئ', value: serverText(c, 'createdAt'), icon: Icons.schedule_rounded),
          const SizedBox(height: 10),
          if (acting)
            const Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5)))
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: serverText(c, 'direction') == 'CUSTOMER_TO_MERCHANT'
                      ? () => collectionFlow(c)
                      : null,
                  icon: const Icon(Icons.check_rounded, size: 18),
                  style: FilledButton.styleFrom(
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md))),
                  label: const Text('معاينة وتنفيذ التحصيل', style: TextStyle(fontWeight: FontWeight.w900)),
                ),
                OutlinedButton.icon(
                  onPressed: () => rejectConsent(c),
                  icon: const Icon(Icons.close_rounded, size: 18),
                  style: OutlinedButton.styleFrom(
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md))),
                  label: const Text('رفض', style: TextStyle(fontWeight: FontWeight.w800)),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
