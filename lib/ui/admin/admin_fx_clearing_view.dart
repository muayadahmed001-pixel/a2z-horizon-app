// ============================================================
// A2Z HORIZON — المقاصة متعددة العملات والتسوية البنكية الآلية ACH Netting (Screen 42)
// مطابقة تامة 1:1 مع Next.js (admin-portal.tsx:ClearingDash, admin-banking.tsx:AchNettingAdmin)
// شاشة المقاصة للحساب 1103 (جسر التحويلات الفوري ومطابقة الصفر التام عبر العملات الثلاث)
// دورة التسوية الآلية للشركاء والتجار وشهادة النزاهة الرقمية
// ============================================================

import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';
import '../design/a2z_feedback.dart';

class AdminFxClearingView extends StatefulWidget {
  final int initialTab;

  const AdminFxClearingView({super.key, this.initialTab = 0});

  @override
  State<AdminFxClearingView> createState() => _AdminFxClearingViewState();
}

class _AdminFxClearingViewState extends State<AdminFxClearingView>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  int _refreshKey = 0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this, initialIndex: widget.initialTab);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _reload() {
    setState(() => _refreshKey++);
  }

  @override
  Widget build(BuildContext context) {
    // v16.46.3 (PERF-ROLES): يشاهد me فقط — كانت كل notify (كل ٢٥ ث…) تعيد بناء
    // الشاشة وتعيد استعلامات المقاصة والتسويات والشهادة من القاعدة كل مرة
    // (FutureBuilder كان يُنشئ الاستعلام في build)؛ الآن A2ZMemoFuture يحفظ
    // الاستعلام ويعيده فقط عند تغيّر مفتاح التحديث (سحب/إجراء).
    final app = context.read<AppState>();
    final User? me = context.select<AppState, User?>((AppState s) => s.me);

    if (me == null) {
      return const Scaffold(
        body: Center(child: Text('يرجى تسجيل الدخول أولاً', style: TextStyle(fontFamily: 'A2Z'))),
      );
    }

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          elevation: 0,
          backgroundColor: A2Z.primaryOf(context),
          foregroundColor: Theme.of(context).colorScheme.onPrimary,
          title: Row(
            children: [
              Icon(Icons.currency_exchange_rounded, color: Theme.of(context).colorScheme.onPrimary, size: 22),
              const SizedBox(width: 8),
              Text(
                'المقاصة والتسوية البنكية الآلية (ACH)',
                style: TextStyle(
                  fontFamily: 'A2Z',
                  fontWeight: FontWeight.w600,
                  fontSize: 15.5,
                  color: Theme.of(context).colorScheme.onPrimary,
                ),
              ),
            ],
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.refresh_rounded),
              tooltip: 'تحديث',
              onPressed: _reload,
            ),
          ],
          bottom: TabBar(
            controller: _tabController,
            indicatorColor: Theme.of(context).colorScheme.onPrimary,
            indicatorWeight: 3.5,
            labelColor: Theme.of(context).colorScheme.onPrimary,
            unselectedLabelColor: Theme.of(context).colorScheme.onPrimary.withValues(alpha: 0.8),
            labelStyle: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w600, fontSize: 13),
            unselectedLabelStyle: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w600, fontSize: 12),
            tabs: const [
              Tab(
                icon: Icon(Icons.account_balance_rounded, size: 18),
                text: 'غرفة المقاصة (1103)',
              ),
              Tab(
                icon: Icon(Icons.sync_alt_rounded, size: 18),
                text: 'دورات تسوية ACH',
              ),
              Tab(
                icon: Icon(Icons.verified_user_rounded, size: 18),
                text: 'شهادة النزاهة والرصيد',
              ),
            ],
          ),
        ),
        body: KeyedSubtree(
          key: ValueKey(_refreshKey),
          child: TabBarView(
            controller: _tabController,
            children: [
              _buildClearingDashTab(app),
              _buildAchNettingTab(app, me),
              _buildIntegrityCertificateTab(app),
            ],
          ),
        ),
      ),
    );
  }

  // ----------------------------------------------------------------------
  // التبويب 1: غرفة المقاصة اللحظية للحساب 1103 (مطابقة لـ ClearingDash)
  // ----------------------------------------------------------------------
  Widget _buildClearingDashTab(AppState app) {
    return A2ZMemoFuture<List<Map<String, dynamic>>>(
      reloadToken: _refreshKey,
      loader: () => app.repo.getClearingBalances(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
          // هيكل تحميل بدل دوّار وسط الشاشة
          return ListView(
            padding: const EdgeInsets.all(16),
            children: const <Widget>[
              A2ZSkeleton(height: 72, radius: 14),
              SizedBox(height: 16),
              A2ZSkeletonList(count: 3),
            ],
          );
        }

        final items = snap.data ?? [];
        final allZero = items.every((c) => (c['isZero'] as bool? ?? false));

        return SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // لافتة الحالة العامة (Next.js Banner ok / bad)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: allZero ? A2Z.okSoftOf(context) : A2Z.badSoftOf(context),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: allZero ? A2Z.okOf(context).withValues(alpha: 0.35) : A2Z.destructiveOf(context).withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      allZero ? Icons.check_circle_rounded : Icons.warning_rounded,
                      color: allZero ? A2Z.okOf(context) : A2Z.destructiveOf(context),
                      size: 24,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        allZero
                            ? 'جميع أرصدة المقاصة مصفرة عبر كل العملات — لا وسطاء ولا أرصدة معلقة ✓'
                            : 'يوجد أرصدة مقاصة غير مصفرة — يجب معالجتها فوراً قبل أي عملية جديدة',
                        style: TextStyle(
                          fontFamily: 'A2Z',
                          fontWeight: FontWeight.w600,
                          fontSize: 12.5,
                          color: allZero ? A2Z.okOf(context) : A2Z.destructiveOf(context),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // بطاقات العملات الثلاث (YER, SAR, USD)
              Row(
                children: items.map((c) {
                  final cur = c['currency'] as String;
                  final bal = c['balance'] as int? ?? 0;
                  final isZero = c['isZero'] as bool? ?? false;

                  return Expanded(
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: isZero ? A2Z.surfaceOf(context) : A2Z.badSoftOf(context),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: isZero ? A2Z.lineOf(context) : A2Z.destructiveOf(context).withValues(alpha: 0.40),
                          width: isZero ? 1 : 1.5,
                        ),
                        boxShadow: A2Z.shadowCardOf(context),
                      ),
                      child: Column(
                        children: [
                          _currencyChip(cur),
                          const SizedBox(height: 10),
                          Text(
                            Money.fmt(bal),
                            style: TextStyle(
                              fontFamily: 'A2Z',
                              fontWeight: FontWeight.w600,
                              fontSize: 18,
                              color: isZero ? A2Z.inkOf(context) : A2Z.destructiveOf(context),
                            ),
                            textDirection: TextDirection.ltr,
                          ),
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: isZero ? A2Z.okSoftOf(context) : A2Z.badSoftOf(context),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              isZero ? 'مصفرة' : 'غير مصفرة',
                              style: TextStyle(
                                fontFamily: 'A2Z',
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: isZero ? A2Z.okOf(context) : A2Z.destructiveOf(context),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 20),

              // بطاقة الشرح والمعادلة الدفترية
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: A2Z.infoSoftOf(context),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: A2Z.infoOf(context).withValues(alpha: 0.35)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.info_outline_rounded, color: A2Z.primaryOf(context), size: 20),
                        SizedBox(width: 8),
                        Text(
                          'طبيعة حساب المقاصة 1103 (Trust Clearing)',
                          style: TextStyle(
                            fontFamily: 'A2Z',
                            fontWeight: FontWeight.w600,
                            fontSize: 13.5,
                            color: A2Z.primaryOf(context),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'حساب الأصول 1103 يعمل كجسر تسوية فوري بين البنوك ومحافظ الشركاء. أي حركة دخول تتبعها حركة خروج مطابقة في نفس قيد اليومية (Atomic Journal Entry)، مما يجعل رصيده المحاسبي صفراً في جميع الأوقات.\nإذا ظهر أي رصيد غير صفري، فهذا يعني وجود قيد غير متوازن أو معلق يستوجب التدقيق.',
                      style: TextStyle(
                        fontFamily: 'A2Z',
                        fontSize: 11.5,
                        color: A2Z.inkSoftOf(context),
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // حركات المقاصة الأخيرة في دفتر اليومية
              Row(
                children: [
                  Icon(Icons.history_rounded, size: 20, color: A2Z.primaryOf(context)),
                  SizedBox(width: 8),
                  Text(
                    'آخر قيود اليومية المرتبطة بالمقاصة (1103)',
                    style: TextStyle(
                      fontFamily: 'A2Z',
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                      color: A2Z.inkOf(context),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              A2ZMemoFuture<List<dynamic>>(
                reloadToken: _refreshKey,
                loader: () => app.repo.entries(limit: 10),
                builder: (context, snapJ) {
                  final entries = (snapJ.data as List<JournalEntry>?) ?? [];
                  if (entries.isEmpty) {
                    return Container(
                      padding: const EdgeInsets.all(20),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: A2Z.surfaceOf(context),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: A2Z.lineOf(context)),
                      ),
                      child: Text(
                        'لا توجد قيود مقاصة مسجلة بعد',
                        style: TextStyle(fontFamily: 'A2Z', color: A2Z.inkSoftOf(context), fontSize: 12),
                      ),
                    );
                  }

                  return Column(
                    children: entries.map((e) {
                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(color: A2Z.lineOf(context)),
                        ),
                        child: ListTile(
                          dense: true,
                          title: Row(
                            children: [
                              Text(
                                e.code,
                                style: TextStyle(
                                  fontFamily: 'A2Z',
                                  fontWeight: FontWeight.w600,
                                  fontSize: 12.5,
                                  color: A2Z.primaryOf(context),
                                ),
                                textDirection: TextDirection.ltr,
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: A2Z.softBgOf(context),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  e.opType,
                                  style: const TextStyle(fontFamily: 'A2Z', fontSize: 10, fontWeight: FontWeight.w700),
                                ),
                              ),
                            ],
                          ),
                          subtitle: Text(
                            '${e.note.isNotEmpty ? e.note : "قيد مقاصة فوري"} • ${e.createdAt.split("T").first}',
                            style: TextStyle(fontFamily: 'A2Z', fontSize: 11, color: A2Z.inkSoftOf(context)),
                          ),
                          trailing: Text(
                            '${Money.fmt(e.amount)} ${e.currency}',
                            style: TextStyle(
                              fontFamily: 'A2Z',
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                              color: A2Z.inkOf(context),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _currencyChip(String cur) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: A2Z.infoSoftOf(context),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        cur,
        style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w600, fontSize: 12, color: A2Z.primaryOf(context)),
      ),
    );
  }

  // ----------------------------------------------------------------------
  // التبويب 2: دورات تسوية الشركاء والتجار (ACH Netting Batches)
  // ----------------------------------------------------------------------
  Widget _buildAchNettingTab(AppState app, User me) {
    return A2ZMemoFuture<List<SettlementBatch>>(
      reloadToken: _refreshKey,
      loader: () => app.repo.settlementBatches(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
          // هيكل تحميل بدل دوّار وسط الشاشة
          return ListView(
            padding: const EdgeInsets.all(16),
            children: const <Widget>[
              A2ZSkeleton(height: 64, radius: 14),
              SizedBox(height: 16),
              A2ZSkeletonList(count: 3),
            ],
          );
        }

        final batches = snap.data ?? [];

        return Scaffold(
          backgroundColor: Colors.transparent,
          floatingActionButton: FloatingActionButton.extended(
            backgroundColor: A2Z.primaryOf(context),
            foregroundColor: Theme.of(context).colorScheme.onPrimary,
            icon: Icon(Icons.flash_on_rounded, color: Theme.of(context).colorScheme.onPrimary),
            label: const Text(
              'بدء دورة مقاصة ACH جديدة',
              style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w600, fontSize: 13),
            ),
            onPressed: () => _openBuildBatchDialog(context, app, me),
          ),
          body: batches.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 64,
                          height: 64,
                          decoration: BoxDecoration(
                            color: A2Z.infoSoftOf(context),
                            shape: BoxShape.circle,
                            border: Border.all(color: A2Z.infoOf(context).withValues(alpha: 0.35)),
                          ),
                          child: Icon(Icons.sync_alt_rounded, color: A2Z.primaryOf(context), size: 32),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          'لا توجد دفعات تسوية ACH بعد',
                          style: TextStyle(
                            fontFamily: 'A2Z',
                            fontWeight: FontWeight.w600,
                            fontSize: 15,
                            color: A2Z.inkOf(context),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'يمكنك إطلاق دورة تسوية جديدة لتجميع مستحقات التجار ومطابقة الأرصدة عبر البنوك الشريكة.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontFamily: 'A2Z', fontSize: 12, color: A2Z.inkSoftOf(context)),
                        ),
                        const SizedBox(height: 18),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: A2Z.primaryOf(context),
                            foregroundColor: Theme.of(context).colorScheme.onPrimary,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
                          ),
                          icon: Icon(Icons.flash_on_rounded, color: Theme.of(context).colorScheme.onPrimary, size: 18),
                          label: const Text('إطلاق دورة تسوية الآن', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w600)),
                          onPressed: () => _openBuildBatchDialog(context, app, me),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
                  itemCount: batches.length,
                  itemBuilder: (context, idx) {
                    final b = batches[idx];
                    return _buildBatchCard(b, app, me);
                  },
                ),
        );
      },
    );
  }

  Widget _buildBatchCard(SettlementBatch b, AppState app, User me) {
    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      elevation: 0.5,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: b.status == 'SETTLED' ? A2Z.okOf(context).withValues(alpha: 0.40) : A2Z.lineOf(context),
        ),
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
                  ),
                  alignment: Alignment.center,
                  child: Icon(Icons.account_tree_rounded, color: A2Z.primaryOf(context), size: 22),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        b.batchNumber,
                        style: TextStyle(
                          fontFamily: 'A2Z',
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                          color: A2Z.inkOf(context),
                        ),
                        textDirection: TextDirection.ltr,
                      ),
                      Text(
                        'دولة ${b.countryFrom} • عدد ${b.merchantCount} تاجر • أنشئت ${b.createdAt.split("T").first}',
                        style: TextStyle(fontFamily: 'A2Z', fontSize: 11, color: A2Z.inkSoftOf(context)),
                      ),
                    ],
                  ),
                ),
                _batchStatusBadge(b.status),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: A2Z.softBgOf(context),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: A2Z.lineOf(context)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _statCol('إجمالي المبيعات', '${Money.fmt(b.grossAmount)} ${b.currencyFrom}', A2Z.inkOf(context)),
                  _statCol('عمولة المنصة', '${Money.fmt(b.platformCommission)} ${b.currencyFrom}', A2Z.warnOf(context)),
                  _statCol('صافي التحويل البنكي', '${Money.fmt(b.netAmount)} ${b.currencyFrom}', A2Z.okOf(context)),
                ],
              ),
            ),
            if (b.batchReference != null) ...[
              const SizedBox(height: 8),
              Text(
                'المرجع البنكي المعتمد: ${b.batchReference}',
                style: TextStyle(fontFamily: 'A2Z', fontSize: 11, fontWeight: FontWeight.w700, color: A2Z.primaryOf(context)),
              ),
            ],
            const SizedBox(height: 12),
            // أزرار تقدم دورة الحياة
            Row(
              children: [
                if (b.status == 'PENDING') ...[
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: A2Z.primaryOf(context)),
                      icon: const Icon(Icons.send_rounded, size: 16),
                      label: const Text('تقديم للبنك (Submit)', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w600, fontSize: 12)),
                      onPressed: () => _submitBatch(b.id, app),
                    ),
                  ),
                ] else if (b.status == 'SUBMITTED') ...[
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: A2Z.primaryOf(context)),
                      icon: const Icon(Icons.approval_rounded, size: 16),
                      label: const Text('إقرار استلام البنك (Acknowledge)', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w600, fontSize: 12)),
                      onPressed: () => _acknowledgeBatchDialog(b.id, app),
                    ),
                  ),
                ] else if (b.status == 'ACKNOWLEDGED') ...[
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: A2Z.okOf(context)),
                      icon: const Icon(Icons.verified_rounded, size: 16),
                      label: const Text('تسوية وإقفال دفتري نهائي (Settle)', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w600, fontSize: 12)),
                      onPressed: () => _settleBatch(b.id, app, me),
                    ),
                  ),
                ] else ...[
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: A2Z.okSoftOf(context),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: A2Z.okOf(context).withValues(alpha: 0.35)),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.lock_rounded, color: A2Z.okOf(context), size: 16),
                          SizedBox(width: 6),
                          Text(
                            'تمت التسوية بنجاح وأُقفلت القيود المحاسبية بالكامل',
                            style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w600, fontSize: 11.5, color: A2Z.okOf(context)),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _statCol(String title, String val, Color c) {
    return Column(
      children: [
        Text(title, style: TextStyle(fontFamily: 'A2Z', fontSize: 10, color: A2Z.inkSoftOf(context))),
        const SizedBox(height: 2),
        Text(val, style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w600, fontSize: 12, color: c)),
      ],
    );
  }

  Widget _batchStatusBadge(String status) {
    Color bg = A2Z.warnSoftOf(context);
    Color border = A2Z.warnOf(context).withValues(alpha: 0.35);
    Color text = A2Z.warnOf(context);
    String label = status;

    if (status == 'PENDING') {
      label = 'بانتظار التقديم ⏳';
    } else if (status == 'SUBMITTED') {
      bg = A2Z.infoSoftOf(context);
      border = A2Z.infoOf(context).withValues(alpha: 0.35);
      text = A2Z.primaryOf(context);
      label = 'قُدمت للبنك';
    } else if (status == 'ACKNOWLEDGED') {
      bg = A2Z.primaryOf(context).withValues(alpha: 0.06);
      border = A2Z.primaryOf(context).withValues(alpha: 0.18);
      text = A2Z.primaryOf(context);
      label = 'معتمدة بالبنك';
    } else if (status == 'SETTLED') {
      bg = A2Z.okSoftOf(context);
      border = A2Z.okOf(context).withValues(alpha: 0.35);
      text = A2Z.okOf(context);
      label = 'مكتملة ومقفلة';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8), border: Border.all(color: border)),
      child: Text(label, style: TextStyle(fontFamily: 'A2Z', fontSize: 10.5, fontWeight: FontWeight.w600, color: text)),
    );
  }

  // ----------------------------------------------------------------------
  // التبويب 3: شهادة النزاهة الرقمية ومطابقة القاعدة الذهبية
  // ----------------------------------------------------------------------
  Widget _buildIntegrityCertificateTab(AppState app) {
    // الشهادة تُحسب من الدفتر فعلياً: القاعدة الذهبية + ميزان المراجعة + الفحوص الرقابية
    // — بدل نص «مصفرة تماماً» ثابت وبصمة لا تعتمد على أي بيانات
    return A2ZMemoFuture<List<Object?>>(
      reloadToken: _refreshKey,
      loader: () => Future.wait<Object>([app.repo.goldenRule(), app.repo.trialBalance(), app.repo.liveSupervisoryChecks()]),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
          // هيكل تحميل بدل الدوّار (حساب الشهادة من الدفتر يستغرق لحظة)
          return ListView(
            padding: const EdgeInsets.all(16),
            children: const <Widget>[
              A2ZSkeleton(height: 96, radius: 14),
              SizedBox(height: 16),
              A2ZSkeletonList(count: 2),
            ],
          );
        }
        if (snap.hasError) {
          return ErrorRetryCard(label: 'تعذر حساب شهادة النزاهة', onRetry: _reload);
        }
        final golden = (snap.data?[0] as Map<String, Object?>?) ?? const <String, Object?>{};
        final tb = (snap.data?[1] as List<Map<String, Object?>>?) ?? const <Map<String, Object?>>[];
        final checks = (snap.data?[2] as List<AdminCheck>?) ?? const <AdminCheck>[];
        final nowStr = DateTime.now().toIso8601String();
        // بصمة حقيقية لحالة الدفتر (القاعدة الذهبية + ميزان المراجعة + نتائج الفحوص) + وقت الإصدار
        final hash = sha256.convert(utf8.encode(jsonEncode({
          'golden': golden,
          'trialBalance': tb,
          'checks': [for (final c in checks) {'id': c.id, 'passed': c.passed}],
          'issuedAt': nowStr,
        }))).toString();
        final balanced = golden['balanced'] == true;
        final clearing = checks.where((c) => c.id == 1).toList();
        final clearingOk = clearing.isEmpty ? true : clearing.first.passed;
        final clearingText = clearing.isEmpty ? 'لا توجد قيود مقاصة لفحصها' : clearing.first.details;

        return SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Card(
                elevation: 1,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                  side: BorderSide(color: A2Z.primaryOf(context), width: 1.5),
                ),
                child: Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    gradient: LinearGradient(
                      colors: [A2Z.surfaceOf(context), A2Z.softBgOf(context)],
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                    ),
                  ),
                  child: Column(
                    children: [
                      Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          color: A2Z.infoSoftOf(context),
                          shape: BoxShape.circle,
                          border: Border.all(color: A2Z.primaryOf(context), width: 1.5),
                        ),
                        child: Icon(Icons.verified_rounded, color: A2Z.primaryOf(context), size: 32),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'شهادة التسوية والمقاصة الرقمية المعتمدة',
                        style: TextStyle(
                          fontFamily: 'A2Z',
                          fontWeight: FontWeight.w600,
                          fontSize: 16,
                          color: A2Z.inkOf(context),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'وثيقة إثبات النزاهة المحاسبية ومطابقة القاعدة الذهبية',
                        style: TextStyle(fontFamily: 'A2Z', fontSize: 11.5, color: A2Z.inkSoftOf(context)),
                      ),
                      const SizedBox(height: 16),
                      Divider(height: 1, color: A2Z.lineOf(context)),
                      const SizedBox(height: 16),

                      // معادلة القاعدة الذهبية — بالأسماء لا بأرقام الحسابات
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: A2Z.primaryOf(context).withValues(alpha: 0.04),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: A2Z.infoOf(context).withValues(alpha: 0.35)),
                        ),
                        child: Column(
                          children: [
                            Text(
                              'معادلة التوازن اللحظي الشامل:',
                              style: TextStyle(fontFamily: 'A2Z', fontSize: 11, fontWeight: FontWeight.w700, color: A2Z.primaryOf(context)),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'بنوك الأمانة = أمانة العملاء + المقاصة + خزائن المعادن + أمانة التجار',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontFamily: 'A2Z',
                                fontWeight: FontWeight.w600,
                                fontSize: 13.5,
                                color: A2Z.primaryOf(context),
                                height: 1.4,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'المقاصة: $clearingText',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontFamily: 'A2Z',
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: clearingOk ? A2Z.okOf(context) : A2Z.warnOf(context),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              balanced ? 'ميزان المراجعة: مدين = دائن' : 'ميزان المراجعة: خلل في التوازن المحاسبي',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontFamily: 'A2Z',
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: balanced ? A2Z.okOf(context) : A2Z.destructiveOf(context),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                  // البصمة الرقمية للنزاهة SHA-256
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'بصمة النزاهة الرقمية للدفتر (SHA-256 Hash):',
                        style: TextStyle(fontFamily: 'A2Z', fontSize: 11, fontWeight: FontWeight.w600, color: A2Z.inkSoftOf(context)),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: A2Z.softBgOf(context),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: A2Z.lineOf(context)),
                        ),
                        child: SelectableText(
                          hash,
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: A2Z.inkOf(context),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: A2Z.primaryOf(context),
                            side: BorderSide(color: A2Z.primaryOf(context)),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                          icon: const Icon(Icons.copy_rounded, size: 16),
                          label: const Text('نسخ البصمة الرقمية', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w600, fontSize: 12)),
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: hash));
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('تم نسخ البصمة الرقمية للحافظة', style: TextStyle(fontFamily: 'A2Z'))),
                            );
                          },
                        ),
                      ),
                    ],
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

  // ----------------------------------------------------------------------
  // تشغيل دورة مقاصة جديدة (Build Batch)
  // ----------------------------------------------------------------------
  void _openBuildBatchDialog(BuildContext context, AppState app, User me) {
    String country = 'YE';
    String currency = 'YER';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDState) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            title: Row(
              children: [
                Icon(Icons.flash_on_rounded, color: A2Z.primaryOf(context), size: 24),
                SizedBox(width: 8),
                Text('بدء دورة مقاصة ACH جديدة', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w600, fontSize: 16)),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'سيقوم المحرك بتجميع كافة المبيعات المحققة للشركاء والتجار وحساب صافي التسوية البنكية بعد خصم رسوم المنصة والبنك.',
                  style: TextStyle(fontFamily: 'A2Z', fontSize: 12, color: A2Z.inkSoftOf(context), height: 1.4),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  initialValue: country,
                  decoration: const InputDecoration(labelText: 'دولة التسوية', border: OutlineInputBorder()),
                  items: const [
                    DropdownMenuItem(value: 'YE', child: Text('اليمن (YE)')),
                    DropdownMenuItem(value: 'SA', child: Text('السعودية (SA)')),
                  ],
                  onChanged: (v) {
                    if (v != null) {
                      setDState(() {
                        country = v;
                        currency = v == 'YE' ? 'YER' : 'SAR';
                      });
                    }
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: currency,
                  decoration: const InputDecoration(labelText: 'عملة التسوية', border: OutlineInputBorder()),
                  items: const [
                    DropdownMenuItem(value: 'YER', child: Text('ريال يمني (YER)')),
                    DropdownMenuItem(value: 'SAR', child: Text('ريال سعودي (SAR)')),
                    DropdownMenuItem(value: 'USD', child: Text('دولار أمريكي (USD)')),
                  ],
                  onChanged: (v) {
                    if (v != null) setDState(() => currency = v);
                  },
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إلغاء', style: TextStyle(fontFamily: 'A2Z')),
              ),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: A2Z.primaryOf(context)),
                onPressed: () async {
                  Navigator.pop(ctx);

                  final res = await app.repo.buildSettlementBatch(
                    country: country,
                    currency: currency,
                  );

                  if (!mounted) return;
                  if (res.ok) {
                    _reload();
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(res.message, style: const TextStyle(fontFamily: 'A2Z')), backgroundColor: A2Z.ok),
                    );
                  } else {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(res.message, style: const TextStyle(fontFamily: 'A2Z')), backgroundColor: A2Z.destructive),
                    );
                  }
                },
                child: const Text('تجميع الدفعة الآن', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w600)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _submitBatch(int batchId, AppState app) async {
    final r = await app.repo.submitSettlementBatch(batchId);

    if (!mounted) return;
    if (r.ok) {
      _reload();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(r.message, style: const TextStyle(fontFamily: 'A2Z')), backgroundColor: A2Z.ok),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(r.message, style: const TextStyle(fontFamily: 'A2Z')), backgroundColor: A2Z.destructive),
      );
    }
  }

  void _acknowledgeBatchDialog(int batchId, AppState app) {
    final refCtrl = TextEditingController(text: 'ACH-BNK-${DateTime.now().millisecondsSinceEpoch % 100000}');

    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Text('إقرار استلام البنك للدورة', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w600, fontSize: 15)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('أدخل الرقم المرجعي الصادر من البنك التجاري لإثبات الاستلام:', style: TextStyle(fontFamily: 'A2Z', fontSize: 12)),
              const SizedBox(height: 12),
              TextField(
                controller: refCtrl,
                decoration: const InputDecoration(labelText: 'المرجع البنكي', border: OutlineInputBorder()),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء', style: TextStyle(fontFamily: 'A2Z'))),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: A2Z.primaryOf(context)),
              onPressed: () async {
                final ref = refCtrl.text.trim();
                if (ref.isNotEmpty) {
                  Navigator.pop(ctx);
                  final r = await app.repo.acknowledgeSettlementBatch(batchId, ref);
                  if (mounted) {
                    _reload();
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(r.message, style: const TextStyle(fontFamily: 'A2Z')), backgroundColor: A2Z.ok),
                    );
                  }
                } else {
                  // QA: كان الفراغ يُتجاهل بصمت — رسالة واضحة الآن
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    const SnackBar(content: Text('أدخل المرجع البنكي الصادر من البنك أولاً'), backgroundColor: A2Z.destructive),
                  );
                }
              },
              child: const Text('تأكيد الإقرار', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w600)),
            ),
          ],
        ),
      ),
    );
  }

  void _settleBatch(int batchId, AppState app, User me) async {
    final r = await app.repo.executeSettlementBatch(batchId, me.id);

    if (!mounted) return;
    if (r.ok) {
      _reload();
      showDialog(
        context: context,
        builder: (dCtx) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            title: Row(
              children: [
                Icon(Icons.verified_rounded, color: A2Z.okOf(context), size: 26),
                SizedBox(width: 8),
                Text('تمت التسوية البنكية بنجاح', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w600, fontSize: 16)),
              ],
            ),
            content: Text(
              r.message,
              style: const TextStyle(fontFamily: 'A2Z', fontSize: 13, height: 1.4),
            ),
            actions: [
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: A2Z.primaryOf(context)),
                onPressed: () => Navigator.pop(dCtx),
                child: const Text('إغلاق', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w600)),
              ),
            ],
          ),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(r.message, style: const TextStyle(fontFamily: 'A2Z')), backgroundColor: A2Z.destructive),
      );
    }
  }
}
