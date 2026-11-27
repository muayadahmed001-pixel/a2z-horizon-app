// ============================================================
// A2Z HORIZON — مركز تقسيم الفواتير والدفع الجماعي (Screen 40)
// مطابقة تامة 1:1 مع عمليات الدفع الجماعي وتقسيم الفواتير في النظام
// يدعم التوزيع المتساوي والمخصص، تتبع سداد الحصص، والمقاصة الفورية
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/format.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';

class CustomerSplitBillView extends StatefulWidget {
  final int initialTab;

  const CustomerSplitBillView({super.key, this.initialTab = 0});

  @override
  State<CustomerSplitBillView> createState() => _CustomerSplitBillViewState();
}

class _CustomerSplitBillViewState extends State<CustomerSplitBillView>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  int _refreshKey = 0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this, initialIndex: widget.initialTab);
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
    final app = context.watch<AppState>();
    final me = app.me;

    if (me == null) {
      return const Scaffold(
        body: Center(child: Text('يرجى تسجيل الدخول أولاً', style: TextStyle(fontFamily: 'A2Z'))),
      );
    }

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFFF8FAFC),
        appBar: AppBar(
          elevation: 0,
          backgroundColor: const Color(0xFF0D47A1),
          foregroundColor: Colors.white,
          title: const Row(
            children: [
              Icon(Icons.call_split_rounded, color: Color(0xFFFFD700), size: 22),
              SizedBox(width: 8),
              Text(
                'تقسيم الفواتير والدفع الجماعي',
                style: TextStyle(
                  fontFamily: 'A2Z',
                  fontWeight: FontWeight.w900,
                  fontSize: 16,
                  color: Colors.white,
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
            indicatorColor: const Color(0xFFFFD700),
            indicatorWeight: 3.5,
            labelColor: Colors.white,
            unselectedLabelColor: const Color(0xFFBBDEFB),
            labelStyle: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 13),
            unselectedLabelStyle: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w600, fontSize: 12.5),
            tabs: const [
              Tab(
                icon: Icon(Icons.outbox_rounded, size: 19),
                text: 'فواتيري المشتركة',
              ),
              Tab(
                icon: Icon(Icons.inbox_rounded, size: 19),
                text: 'حصص مطلوب سدادها',
              ),
            ],
          ),
        ),
        floatingActionButton: FloatingActionButton.extended(
          backgroundColor: const Color(0xFF0D47A1),
          foregroundColor: Colors.white,
          elevation: 4,
          icon: const Icon(Icons.add_rounded, color: Color(0xFFFFD700)),
          label: const Text(
            'تقسيم فاتورة جديدة',
            style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 13),
          ),
          onPressed: () => _openCreateBillSheet(context, app, me),
        ),
        body: KeyedSubtree(
          key: ValueKey(_refreshKey),
          child: Column(
            children: [
              _buildTopSummary(app, me),
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    _buildMySplitBillsTab(app, me),
                    _buildPendingSharesTab(app, me),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ----------------------------------------------------------------------
  // ملخص إحصائي علوي
  // ----------------------------------------------------------------------
  Widget _buildTopSummary(AppState app, User me) {
    return FutureBuilder<List<dynamic>>(
      future: Future.wait([
        app.repo.splitBills(userId: me.id),
        app.repo.pendingSharesWithBillDetails(me.phone),
      ]),
      builder: (context, snap) {
        final myBills = (snap.data?[0] as List<SplitBill>?) ?? [];
        final pendingShares = (snap.data?[1] as List<Map<String, dynamic>>?) ?? [];

        final activeBillsCount = myBills.where((b) => b.status == 'PENDING').length;
        final settledBillsCount = myBills.where((b) => b.status == 'SETTLED').length;
        final pendingSharesCount = pendingShares.length;

        return Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xFF0D47A1), Color(0xFF1976D2)],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
          ),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: Row(
            children: [
              Expanded(
                child: _statMiniBox(
                  icon: Icons.pending_actions_rounded,
                  label: 'فواتير نشطة',
                  val: '$activeBillsCount',
                  badgeColor: const Color(0xFFFFB300),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _statMiniBox(
                  icon: Icons.checklist_rtl_rounded,
                  label: 'مكتملة ومقفلة',
                  val: '$settledBillsCount',
                  badgeColor: const Color(0xFF10B981),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _statMiniBox(
                  icon: Icons.assignment_late_rounded,
                  label: 'مطلوبة مني',
                  val: '$pendingSharesCount',
                  badgeColor: const Color(0xFFEF4444),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _statMiniBox({
    required IconData icon,
    required String label,
    required String val,
    required Color badgeColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Icon(icon, color: Colors.white70, size: 16),
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(color: badgeColor, shape: BoxShape.circle),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            val,
            style: const TextStyle(
              fontFamily: 'A2Z',
              fontWeight: FontWeight.w900,
              fontSize: 16,
              color: Colors.white,
            ),
          ),
          Text(
            label,
            style: const TextStyle(
              fontFamily: 'A2Z',
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: Color(0xFFBBDEFB),
            ),
          ),
        ],
      ),
    );
  }

  // ----------------------------------------------------------------------
  // التبويب 1: فواتيري المشتركة
  // ----------------------------------------------------------------------
  Widget _buildMySplitBillsTab(AppState app, User me) {
    return FutureBuilder<List<SplitBill>>(
      future: app.repo.splitBills(userId: me.id),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        final bills = snap.data ?? [];
        if (bills.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 70,
                    height: 70,
                    decoration: BoxDecoration(
                      color: const Color(0xFFE3F2FD),
                      shape: BoxShape.circle,
                      border: Border.all(color: const Color(0xFFBBDEFB)),
                    ),
                    child: const Icon(Icons.call_split_rounded, color: Color(0xFF1976D2), size: 36),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'لا توجد فواتير مشتركة منشأة بعد',
                    style: TextStyle(
                      fontFamily: 'A2Z',
                      fontWeight: FontWeight.w900,
                      fontSize: 15,
                      color: Color(0xFF0A1F44),
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'أنشئ فاتورتك الأولى وقسّم تكلفة الغداء، النزهة، أو الرحلة مع أصدقائك بلمسة واحدة.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontFamily: 'A2Z', fontSize: 12, color: Color(0xFF64748B), height: 1.4),
                  ),
                  const SizedBox(height: 20),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0D47A1),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    icon: const Icon(Icons.add_rounded, color: Color(0xFFFFD700)),
                    label: const Text('إنشاء فاتورة الآن', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900)),
                    onPressed: () => _openCreateBillSheet(context, app, me),
                  ),
                ],
              ),
            ),
          );
        }

        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
          itemCount: bills.length,
          itemBuilder: (context, idx) {
            final b = bills[idx];
            return _buildBillCard(b, app, me);
          },
        );
      },
    );
  }

  Widget _buildBillCard(SplitBill bill, AppState app, User me) {
    final paidCount = bill.participants.where((p) => p.status == 'PAID').length;
    final totalCount = bill.participants.length;
    final paidAmount = bill.participants
        .where((p) => p.status == 'PAID')
        .fold<int>(0, (acc, p) => acc + p.amount);
    final isSettled = bill.status == 'SETTLED' || (totalCount > 0 && paidCount == totalCount);
    final progress = totalCount > 0 ? (paidCount / totalCount) : 0.0;

    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      elevation: 0.5,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: isSettled ? const Color(0xFFA7F3D0) : const Color(0xFFE2E8F0),
          width: isSettled ? 1.5 : 1,
        ),
      ),
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: isSettled ? const Color(0xFFE8F5E9) : const Color(0xFFEFF6FF),
            shape: BoxShape.circle,
            border: Border.all(
              color: isSettled ? const Color(0xFF81C784) : const Color(0xFF90CAF9),
            ),
          ),
          child: Icon(
            isSettled ? Icons.check_circle_rounded : Icons.pending_rounded,
            color: isSettled ? const Color(0xFF2E7D32) : const Color(0xFF1976D2),
            size: 24,
          ),
        ),
        title: Row(
          children: [
            Expanded(
              child: Text(
                bill.title,
                style: const TextStyle(
                  fontFamily: 'A2Z',
                  fontWeight: FontWeight.w900,
                  fontSize: 14.5,
                  color: Color(0xFF0A1F44),
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: isSettled ? const Color(0xFFE8F5E9) : const Color(0xFFFFFBEB),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: isSettled ? const Color(0xFFA7F3D0) : const Color(0xFFFDE68A),
                ),
              ),
              child: Text(
                isSettled ? 'مكتملة ومقفلة ✓' : 'قيد التحصيل ⏳',
                style: TextStyle(
                  fontFamily: 'A2Z',
                  fontWeight: FontWeight.w800,
                  fontSize: 10.5,
                  color: isSettled ? const Color(0xFF065F46) : const Color(0xFFB45309),
                ),
              ),
            ),
          ],
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Text(
                      'الإجمالي: ${Money.fmt(bill.totalAmount)} ${bill.currency}',
                      style: const TextStyle(
                        fontFamily: 'A2Z',
                        fontWeight: FontWeight.w800,
                        fontSize: 12.5,
                        color: Color(0xFF1976D2),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Text(
                    'تم تحصيل: ${Money.fmt(paidAmount)} ${bill.currency}',
                    style: const TextStyle(
                      fontFamily: 'A2Z',
                      fontWeight: FontWeight.w700,
                      fontSize: 11.5,
                      color: Color(0xFF10B981),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 5,
                  backgroundColor: const Color(0xFFE2E8F0),
                  valueColor: AlwaysStoppedAnimation<Color>(
                    isSettled ? const Color(0xFF10B981) : const Color(0xFF0D47A1),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'كود الفاتورة: #${bill.code}',
                    style: const TextStyle(
                      fontFamily: 'A2Z',
                      fontSize: 10.5,
                      color: Color(0xFF94A3B8),
                    ),
                  ),
                  Text(
                    'سدّد $paidCount من أصل $totalCount مشارك',
                    style: const TextStyle(
                      fontFamily: 'A2Z',
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF64748B),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
            decoration: const BoxDecoration(
              color: Color(0xFFF8FAFC),
              borderRadius: BorderRadius.only(
                bottomLeft: Radius.circular(16),
                bottomRight: Radius.circular(16),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Divider(height: 1, color: Color(0xFFE2E8F0)),
                const SizedBox(height: 10),
                const Row(
                  children: [
                    Icon(Icons.people_outline_rounded, size: 16, color: Color(0xFF64748B)),
                    SizedBox(width: 6),
                    Text(
                      'بيانات وحصص المشاركين:',
                      style: TextStyle(
                        fontFamily: 'A2Z',
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                        color: Color(0xFF334155),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ...bill.participants.map((p) {
                  final pPaid = p.status == 'PAID';
                  return Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: pPaid ? const Color(0xFFA7F3D0) : const Color(0xFFE2E8F0),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          pPaid ? Icons.check_circle_rounded : Icons.hourglass_top_rounded,
                          size: 18,
                          color: pPaid ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                p.name,
                                style: const TextStyle(
                                  fontFamily: 'A2Z',
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12.5,
                                  color: Color(0xFF0F172A),
                                ),
                              ),
                              Text(
                                p.phone,
                                style: const TextStyle(
                                  fontFamily: 'A2Z',
                                  fontSize: 10.5,
                                  color: Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              '${Money.fmt(p.amount)} ${bill.currency}',
                              style: const TextStyle(
                                fontFamily: 'A2Z',
                                fontWeight: FontWeight.w900,
                                fontSize: 12,
                                color: Color(0xFF0D47A1),
                              ),
                            ),
                            Text(
                              pPaid ? 'تم السداد ✓' : 'بانتظار السداد',
                              style: TextStyle(
                                fontFamily: 'A2Z',
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: pPaid ? const Color(0xFF10B981) : const Color(0xFFD97706),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                }),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF0D47A1),
                          side: const BorderSide(color: Color(0xFF0D47A1)),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          padding: const EdgeInsets.symmetric(vertical: 8),
                        ),
                        icon: const Icon(Icons.share_rounded, size: 16),
                        label: const Text('مشاركة الفاتورة', style: TextStyle(fontFamily: 'A2Z', fontSize: 11, fontWeight: FontWeight.w800)),
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: 'طلب تقسيم فاتورة [${bill.title}] بقيمة ${Money.fmt(bill.totalAmount)} ${bill.currency} — كود الفاتورة: #${bill.code} عبر تطبيق A2Z'));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('تم نسخ تفاصيل الفاتورة وكود السداد للحافظة ✓', style: TextStyle(fontFamily: 'A2Z'))),
                          );
                        },
                      ),
                    ),
                    if (!isSettled) ...[
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFFD97706),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            padding: const EdgeInsets.symmetric(vertical: 8),
                          ),
                          icon: const Icon(Icons.notifications_active_rounded, size: 16),
                          label: const Text('تذكير بالسداد', style: TextStyle(fontFamily: 'A2Z', fontSize: 11, fontWeight: FontWeight.w800)),
                          onPressed: () => _notifyPendingParticipants(bill, app),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ----------------------------------------------------------------------
  // التبويب 2: حصص مطلوب سدادها مني
  // ----------------------------------------------------------------------
  Widget _buildPendingSharesTab(AppState app, User me) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: app.repo.pendingSharesWithBillDetails(me.phone),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        final shares = snap.data ?? [];
        if (shares.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 70,
                    height: 70,
                    decoration: BoxDecoration(
                      color: const Color(0xFFE8F5E9),
                      shape: BoxShape.circle,
                      border: Border.all(color: const Color(0xFFA7F3D0)),
                    ),
                    child: const Icon(Icons.verified_rounded, color: Color(0xFF10B981), size: 36),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'لا توجد حصص فواتير مستحقة عليك',
                    style: TextStyle(
                      fontFamily: 'A2Z',
                      fontWeight: FontWeight.w900,
                      fontSize: 15,
                      color: Color(0xFF0A1F44),
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'رائع! جميع فواتيرك المشتركة مسددة بالكامل، ولا توجد مطالبات معلقة برقم هاتفك.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontFamily: 'A2Z', fontSize: 12, color: Color(0xFF64748B), height: 1.4),
                  ),
                ],
              ),
            ),
          );
        }

        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
          itemCount: shares.length,
          itemBuilder: (context, idx) {
            final share = shares[idx];
            return _buildPendingShareCard(share, app, me);
          },
        );
      },
    );
  }

  Widget _buildPendingShareCard(Map<String, dynamic> s, AppState app, User me) {
    final partId = s['id'] as int;
    final billTitle = s['billTitle'] as String? ?? 'فاتورة مشتركة';
    final billCode = s['billCode'] as String? ?? '—';
    final currency = s['billCurrency'] as String? ?? 'YER';
    final amount = s['amount'] as int? ?? 0;
    final creatorName = s['creatorName'] as String? ?? 'صديقك';
    final creatorPhone = s['creatorPhone'] as String? ?? '';

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 0.8,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFFCBD5E1)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: const Color(0xFFEFF6FF),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFBFDBFE)),
                  ),
                  alignment: Alignment.center,
                  child: const Icon(Icons.receipt_long_rounded, color: Color(0xFF1E88E5), size: 24),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        billTitle,
                        style: const TextStyle(
                          fontFamily: 'A2Z',
                          fontWeight: FontWeight.w900,
                          fontSize: 14.5,
                          color: Color(0xFF0A1F44),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'منشئ الفاتورة: $creatorName ($creatorPhone)',
                        style: const TextStyle(
                          fontFamily: 'A2Z',
                          fontSize: 11,
                          color: Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF2F2),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFFECACA)),
                  ),
                  child: const Text(
                    'مطلوب السداد',
                    style: TextStyle(
                      fontFamily: 'A2Z',
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFFDC2626),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'حصتك المستحقة:',
                        style: TextStyle(fontFamily: 'A2Z', fontSize: 11, color: Color(0xFF64748B)),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${Money.fmt(amount)} $currency',
                        style: const TextStyle(
                          fontFamily: 'A2Z',
                          fontWeight: FontWeight.w900,
                          fontSize: 16,
                          color: Color(0xFF0D47A1),
                        ),
                      ),
                    ],
                  ),
                  Text(
                    'كود الفاتورة: #$billCode',
                    style: const TextStyle(fontFamily: 'A2Z', fontSize: 11, color: Color(0xFF94A3B8)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF10B981),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 11),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              icon: const Icon(Icons.payment_rounded, size: 18),
              label: const Text(
                'سداد حصتي الآن بنقرة واحدة',
                style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 13),
              ),
              onPressed: () => _payShareDialog(context, app, me, partId, billTitle, amount, currency),
            ),
          ],
        ),
      ),
    );
  }

  // ----------------------------------------------------------------------
  // نافذة تأكيد سداد الحصة
  // ----------------------------------------------------------------------
  void _payShareDialog(
    BuildContext context,
    AppState app,
    User me,
    int participantId,
    String title,
    int amount,
    String currency,
  ) async {
    final pockets = await app.repo.pockets(me.id);
    final curPocket = pockets.where((p) => p.currency == currency).firstOrNull ??
        pockets.where((p) => p.number == 1).firstOrNull;

    if (!context.mounted) return;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: Container(
          padding: const EdgeInsets.all(22),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFCBD5E1),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Row(
                children: [
                  Icon(Icons.check_circle_outline_rounded, color: Color(0xFF10B981), size: 24),
                  SizedBox(width: 8),
                  Text(
                    'تأكيد سداد حصة الفاتورة',
                    style: TextStyle(
                      fontFamily: 'A2Z',
                      fontWeight: FontWeight.w900,
                      fontSize: 16,
                      color: Color(0xFF0A1F44),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'سيتم خصم المبلغ من محفظتك وتحويله مباشرة لمنشئ الفاتورة بقيد يومية محاسبي مزدوج.',
                style: TextStyle(fontFamily: 'A2Z', fontSize: 12, color: Colors.grey[700], height: 1.4),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('الفاتورة:', style: TextStyle(fontFamily: 'A2Z', fontSize: 12, color: Color(0xFF64748B))),
                        Text(title, style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w800, fontSize: 12.5)),
                      ],
                    ),
                    const Divider(height: 16, color: Color(0xFFCBD5E1)),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('المبلغ المطلوب:', style: TextStyle(fontFamily: 'A2Z', fontSize: 12, color: Color(0xFF64748B))),
                        Text(
                          '${Money.fmt(amount)} $currency',
                          style: const TextStyle(
                            fontFamily: 'A2Z',
                            fontWeight: FontWeight.w900,
                            fontSize: 15,
                            color: Color(0xFF0D47A1),
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 16, color: Color(0xFFCBD5E1)),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('رصيدك المتاح:', style: TextStyle(fontFamily: 'A2Z', fontSize: 12, color: Color(0xFF64748B))),
                        Text(
                          curPocket != null ? '${Money.fmt(curPocket.balance)} ${curPocket.currency}' : '0 $currency',
                          style: TextStyle(
                            fontFamily: 'A2Z',
                            fontWeight: FontWeight.w800,
                            fontSize: 12.5,
                            color: (curPocket?.balance ?? 0) >= amount ? const Color(0xFF10B981) : const Color(0xFFEF4444),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF0D47A1),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: ((curPocket?.balance ?? 0) < amount)
                    ? null
                    : () async {
                        Navigator.pop(ctx);
                        final r = await app.orders.paySplitBillParticipant(
                          participantId: participantId,
                          payerUserId: me.id,
                        );

                        if (!context.mounted) return;
                        if (r.ok) {
                          _reload();
                          showDialog(
                            context: context,
                            builder: (dCtx) => Directionality(
                              textDirection: TextDirection.rtl,
                              child: AlertDialog(
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                                title: const Row(
                                  children: [
                                    Icon(Icons.verified_rounded, color: Color(0xFF10B981), size: 26),
                                    SizedBox(width: 8),
                                    Text('تم سداد الحصة بنجاح', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 16)),
                                  ],
                                ),
                                content: Text(
                                  r.message,
                                  style: const TextStyle(fontFamily: 'A2Z', fontSize: 13, height: 1.4),
                                ),
                                actions: [
                                  FilledButton(
                                    style: FilledButton.styleFrom(backgroundColor: const Color(0xFF0D47A1)),
                                    onPressed: () => Navigator.pop(dCtx),
                                    child: const Text('حسناً', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w800)),
                                  ),
                                ],
                              ),
                            ),
                          );
                        } else {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(r.message, style: const TextStyle(fontFamily: 'A2Z')), backgroundColor: Colors.red),
                          );
                        }
                      },
                child: const Text('تأكيد الدفع الفوري', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 14)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ----------------------------------------------------------------------
  // تذكير المشاركين بالسداد
  // ----------------------------------------------------------------------
  void _notifyPendingParticipants(SplitBill bill, AppState app) async {
    final pendingOnes = bill.participants.where((p) => p.status == 'PENDING').toList();
    if (pendingOnes.isEmpty) return;

    for (final p in pendingOnes) {
      final uRows = await app.repo.userByPhone(p.phone);
      if (uRows != null) {
        await app.repo.sendNotification(
          userId: uRows.id,
          title: 'تذكير بسداد فاتورة 🔔',
          body: 'تذكير لطيف بسداد حصتك (${Money.fmt(p.amount)} ${bill.currency}) من فاتورة [${bill.title}].',
          type: 'split',
        );
      }
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('تم إرسال إشعار تذكيري لـ ${pendingOnes.length} من المشاركين ✓', style: const TextStyle(fontFamily: 'A2Z')),
          backgroundColor: const Color(0xFF0D47A1),
        ),
      );
    }
  }

  // ----------------------------------------------------------------------
  // نافذة إنشاء تقسيم فاتورة جديدة
  // ----------------------------------------------------------------------
  void _openCreateBillSheet(BuildContext context, AppState app, User me) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _CreateSplitBillModal(
        app: app,
        me: me,
        onCreated: () {
          _reload();
          _tabController.animateTo(0);
        },
      ),
    );
  }
}

// ============================================================
// Modal لإنشاء فاتورة مشتركة جديدة
// ============================================================
class _CreateSplitBillModal extends StatefulWidget {
  final AppState app;
  final User me;
  final VoidCallback onCreated;

  const _CreateSplitBillModal({
    required this.app,
    required this.me,
    required this.onCreated,
  });

  @override
  State<_CreateSplitBillModal> createState() => _CreateSplitBillModalState();
}

class _CreateSplitBillModalState extends State<_CreateSplitBillModal> {
  final _titleCtrl = TextEditingController(text: 'غداء الأصدقاء');
  final _amountCtrl = TextEditingController();
  String _currency = 'YER';
  String _splitMode = 'EQUAL'; // EQUAL or CUSTOM
  bool _includeMe = true;
  bool _busy = false;

  final List<Map<String, dynamic>> _participants = [];

  @override
  void initState() {
    super.initState();
    // Default demo friends
    _participants.add({'name': 'أحمد العولقي', 'phone': '777000111', 'amount': 0});
    _participants.add({'name': 'سارة الحبيشي', 'phone': '777000222', 'amount': 0});
  }

  void _recalcShares() {
    if (_splitMode != 'EQUAL') return;
    final total = Money.parse(_amountCtrl.text);
    final count = _participants.length + (_includeMe ? 1 : 0);
    if (count <= 0 || total <= 0) return;

    final share = total ~/ count;
    for (final p in _participants) {
      p['amount'] = share;
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final total = Money.parse(_amountCtrl.text);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.88),
        padding: EdgeInsets.fromLTRB(20, 16, 20, 16 + bottomInset),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(color: const Color(0xFFCBD5E1), borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: 12),
            const Row(
              children: [
                Icon(Icons.call_split_rounded, color: Color(0xFF0D47A1), size: 22),
                SizedBox(width: 8),
                Text(
                  'إنشاء وتوزيع فاتورة مشتركة جديدة',
                  style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 16, color: Color(0xFF0A1F44)),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: _titleCtrl,
                      decoration: InputDecoration(
                        labelText: 'عنوان الفاتورة أو المناسبة',
                        hintText: 'مثال: وجبة عشاء في مطعم عدن',
                        prefixIcon: const Icon(Icons.title_rounded, color: Color(0xFF0D47A1)),
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: TextField(
                            controller: _amountCtrl,
                            keyboardType: TextInputType.number,
                            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                            onChanged: (_) => _recalcShares(),
                            decoration: InputDecoration(
                              labelText: 'المبلغ الإجمالي للفاتورة',
                              hintText: '0',
                              prefixIcon: const Icon(Icons.attach_money_rounded, color: Color(0xFF0D47A1)),
                              filled: true,
                              fillColor: const Color(0xFFF8FAFC),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 2,
                          child: DropdownButtonFormField<String>(
                            initialValue: _currency,
                            decoration: InputDecoration(
                              labelText: 'العملة',
                              filled: true,
                              fillColor: const Color(0xFFF8FAFC),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                            ),
                            items: const [
                              DropdownMenuItem(value: 'YER', child: Text('ريال يمني')),
                              DropdownMenuItem(value: 'SAR', child: Text('ريال سعودي')),
                              DropdownMenuItem(value: 'USD', child: Text('دولار')),
                            ],
                            onChanged: (v) {
                              if (v != null) setState(() => _currency = v);
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    // نوع التقسيم
                    Row(
                      children: [
                        Expanded(
                          child: ChoiceChip(
                            label: const Center(child: Text('بالتساوي (Equal)', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w800, fontSize: 12))),
                            selected: _splitMode == 'EQUAL',
                            selectedColor: const Color(0xFF0D47A1),
                            labelStyle: TextStyle(color: _splitMode == 'EQUAL' ? Colors.white : const Color(0xFF0A1F44)),
                            onSelected: (val) {
                              if (val) {
                                setState(() => _splitMode = 'EQUAL');
                                _recalcShares();
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: ChoiceChip(
                            label: const Center(child: Text('مخصص (Custom)', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w800, fontSize: 12))),
                            selected: _splitMode == 'CUSTOM',
                            selectedColor: const Color(0xFF0D47A1),
                            labelStyle: TextStyle(color: _splitMode == 'CUSTOM' ? Colors.white : const Color(0xFF0A1F44)),
                            onSelected: (val) {
                              if (val) setState(() => _splitMode = 'CUSTOM');
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    // خيار تضمين نفسي
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'تضميني في دفع حصة من الفاتورة',
                        style: TextStyle(fontFamily: 'A2Z', fontSize: 12.5, fontWeight: FontWeight.w800),
                      ),
                      subtitle: const Text(
                        'عند التفعيل، تقسم الفاتورة بينك وبين أصدقائك',
                        style: TextStyle(fontFamily: 'A2Z', fontSize: 11, color: Color(0xFF64748B)),
                      ),
                      value: _includeMe,
                      activeThumbColor: const Color(0xFF0D47A1),
                      onChanged: (v) {
                        setState(() => _includeMe = v);
                        _recalcShares();
                      },
                    ),
                    const Divider(height: 16, color: Color(0xFFE2E8F0)),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'المشاركون في الفاتورة:',
                          style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 13, color: Color(0xFF0A1F44)),
                        ),
                        TextButton.icon(
                          icon: const Icon(Icons.person_add_rounded, size: 16),
                          label: const Text('إضافة صديق', style: TextStyle(fontFamily: 'A2Z', fontSize: 11.5, fontWeight: FontWeight.w800)),
                          onPressed: _addParticipantDialog,
                        ),
                      ],
                    ),
                    ..._participants.asMap().entries.map((entry) {
                      final idx = entry.key;
                      final p = entry.value;
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 32,
                              height: 32,
                              decoration: BoxDecoration(color: const Color(0xFFE3F2FD), borderRadius: BorderRadius.circular(8)),
                              alignment: Alignment.center,
                              child: Text('${idx + 1}', style: const TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF0D47A1))),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(p['name'] as String, style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w800, fontSize: 12.5)),
                                  Text(p['phone'] as String, style: const TextStyle(fontFamily: 'A2Z', fontSize: 10.5, color: Color(0xFF64748B))),
                                ],
                              ),
                            ),
                            if (_splitMode == 'EQUAL') ...[
                              Text(
                                '${Money.fmt(p['amount'] as int)} $_currency',
                                style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 12, color: Color(0xFF0D47A1)),
                              ),
                            ] else ...[
                              SizedBox(
                                width: 90,
                                child: TextField(
                                  keyboardType: TextInputType.number,
                                  textAlign: TextAlign.center,
                                  decoration: const InputDecoration(
                                    isDense: true,
                                    hintText: 'الحصة',
                                    border: UnderlineInputBorder(),
                                  ),
                                  onChanged: (v) {
                                    p['amount'] = Money.parse(v);
                                  },
                                ),
                              ),
                            ],
                            IconButton(
                              icon: const Icon(Icons.remove_circle_outline_rounded, color: Colors.red, size: 20),
                              onPressed: () {
                                setState(() => _participants.removeAt(idx));
                                _recalcShares();
                              },
                            ),
                          ],
                        ),
                      );
                    }),
                    const SizedBox(height: 14),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF0D47A1),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: _busy || _participants.isEmpty || total <= 0 ? null : _createBill,
              child: _busy
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : Text('إنشاء وتوزيع الفاتورة الآن (${Money.fmt(total)} $_currency)', style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 14)),
            ),
          ],
        ),
      ),
    );
  }

  void _addParticipantDialog() {
    final nameC = TextEditingController();
    final phoneC = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Text('إضافة مشارك للفاتورة', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 15)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameC,
                decoration: const InputDecoration(labelText: 'الاسم', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: phoneC,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'رقم الهاتف', border: OutlineInputBorder()),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء', style: TextStyle(fontFamily: 'A2Z')),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFF0D47A1)),
              onPressed: () {
                final n = nameC.text.trim();
                final p = phoneC.text.trim();
                if (n.isNotEmpty && p.isNotEmpty) {
                  setState(() {
                    _participants.add({'name': n, 'phone': p, 'amount': 0});
                  });
                  _recalcShares();
                  Navigator.pop(ctx);
                }
              },
              child: const Text('إضافة', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w800)),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _createBill() async {
    final title = _titleCtrl.text.trim();
    final total = Money.parse(_amountCtrl.text);
    if (title.isEmpty || total <= 0 || _participants.isEmpty) return;

    setState(() => _busy = true);

    final r = await widget.app.orders.createSplitBill(
      creatorId: widget.me.id,
      title: title,
      totalAmountMinor: total,
      currency: _currency,
      participants: _participants,
    );

    setState(() => _busy = false);

    if (!mounted) return;
    if (r.ok) {
      widget.onCreated();
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(r.message, style: const TextStyle(fontFamily: 'A2Z')), backgroundColor: const Color(0xFF10B981)),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(r.message, style: const TextStyle(fontFamily: 'A2Z')), backgroundColor: Colors.red),
      );
    }
  }
}
