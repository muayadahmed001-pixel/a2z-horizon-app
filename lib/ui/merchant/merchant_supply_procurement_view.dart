// ============================================================
// A2Z HORIZON — إدارة التوريد من الفرع للمركز والمشتريات B2B (Screen 41)
// مطابقة تامة 1:1 لـ SupplyTab في Next.js (merchant-portal.tsx)
// القاعدة الحاكمة: المركز يطلب — ومدير صندوق الفرع هو الوحيد الذي يوافق — بدونه لا يتحرك مبلغ واحد
// ============================================================

import '../common/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/format.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';

class MerchantSupplyProcurementView extends StatefulWidget {
  final int? initialBranchId;

  const MerchantSupplyProcurementView({super.key, this.initialBranchId});

  @override
  State<MerchantSupplyProcurementView> createState() =>
      _MerchantSupplyProcurementViewState();
}

class _MerchantSupplyProcurementViewState
    extends State<MerchantSupplyProcurementView>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  int _refreshKey = 0;
  // إصلاح تدقيق الويب: future مخزن — يُعاد بناؤه صراحة عند التحديث فقط
  Future<List<dynamic>>? _load;
  String _filter = 'ALL'; // ALL, PENDING, EXECUTED, REJECTED
  int? _busyRequestId;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _reload();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _reload() {
    final app = context.read<AppState>();
    _load = Future.wait([
      app.repo.supplyRequests(),
      app.repo.myStoresOf(app.me!.id),
    ]);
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
              Icon(Icons.local_shipping_rounded, color: Color(0xFFFFD700), size: 22),
              SizedBox(width: 8),
              Text(
                'التوريد من الفرع للمركز والمشتريات B2B',
                style: TextStyle(
                  fontFamily: 'A2Z',
                  fontWeight: FontWeight.w900,
                  fontSize: 15,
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
                icon: Icon(Icons.inventory_2_rounded, size: 19),
                text: 'سجل ومتابعة الطلبات',
              ),
              Tab(
                icon: Icon(Icons.add_shopping_cart_rounded, size: 19),
                text: 'طلب توريد جديد',
              ),
            ],
          ),
        ),
        body: KeyedSubtree(
          key: ValueKey(_refreshKey),
          child: FutureBuilder<List<dynamic>>(
            future: _load,
            builder: (context, snap) {
              if (snap.hasError) {
                return ErrorRetryCard(label: 'تعذر تحميل طلبات التوريد', error: '${snap.error}', onRetry: _reload);
              }
              if (snap.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }

              final reqs = (snap.data?[0] as List<SupplyRequest>?) ?? [];
              final stores = (snap.data?[1] as List<Store>?) ?? [];

              final pendingCount = reqs.where((r) => r.status == 'PENDING_APPROVAL').length;
              final executedCount = reqs.where((r) => r.status == 'EXECUTED').length;
              final rejectedCount = reqs.where((r) => r.status == 'REJECTED').length;

              return Column(
                children: [
                  _buildHeroHeader(
                    total: reqs.length,
                    pending: pendingCount,
                    executed: executedCount,
                    rejected: rejectedCount,
                  ),
                  Expanded(
                    child: TabBarView(
                      controller: _tabController,
                      children: [
                        _buildRequestsListTab(reqs, app, me),
                        _buildNewRequestFormTab(stores, app, me),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  // ----------------------------------------------------------------------
  // الهيرو الإحصائي الفاخر (مطابقة لـ Next.js SectionHead & StatTiles)
  // ----------------------------------------------------------------------
  Widget _buildHeroHeader({
    required int total,
    required int pending,
    required int executed,
    required int rejected,
  }) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF0D47A1), Color(0xFF1976D2)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
      ),
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: const Icon(Icons.security_rounded, color: Color(0xFFFFD700), size: 18),
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'نظام التوريد الرقابي الصارم',
                      style: TextStyle(
                        fontFamily: 'A2Z',
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 13,
                      ),
                    ),
                    Text(
                      'المركز يطلب — ومدير صندوق الفرع هو الوحيد الذي يوافق — بدونه لا يتحرك مبلغ واحد',
                      style: TextStyle(
                        fontFamily: 'A2Z',
                        color: Color(0xFFBBDEFB),
                        fontSize: 10.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _heroStatTile(
                  label: 'إجمالي الطلبات',
                  val: '$total',
                  icon: Icons.receipt_long_rounded,
                  badgeColor: const Color(0xFF90CAF9),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _heroStatTile(
                  label: 'بانتظار الموافقة',
                  val: '$pending',
                  icon: Icons.hourglass_top_rounded,
                  badgeColor: const Color(0xFFFFB300),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _heroStatTile(
                  label: 'منفذة ومعتمدة',
                  val: '$executed',
                  icon: Icons.check_circle_rounded,
                  badgeColor: const Color(0xFF10B981),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _heroStatTile(
                  label: 'مرفوضة',
                  val: '$rejected',
                  icon: Icons.cancel_rounded,
                  badgeColor: const Color(0xFFEF4444),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _heroStatTile({
    required String label,
    required String val,
    required IconData icon,
    required Color badgeColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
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
              Icon(icon, color: Colors.white70, size: 14),
              Container(width: 6, height: 6, decoration: BoxDecoration(color: badgeColor, shape: BoxShape.circle)),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            val,
            style: const TextStyle(
              fontFamily: 'A2Z',
              fontWeight: FontWeight.w900,
              fontSize: 15,
              color: Colors.white,
            ),
          ),
          Text(
            label,
            style: const TextStyle(
              fontFamily: 'A2Z',
              fontSize: 9.5,
              fontWeight: FontWeight.w600,
              color: Color(0xFFBBDEFB),
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  // ----------------------------------------------------------------------
  // التبويب 1: سجل ومتابعة طلبات التوريد
  // ----------------------------------------------------------------------
  Widget _buildRequestsListTab(List<SupplyRequest> reqs, AppState app, User me) {
    var filtered = reqs;
    if (_filter == 'PENDING') {
      filtered = reqs.where((r) => r.status == 'PENDING_APPROVAL').toList();
    } else if (_filter == 'EXECUTED') {
      filtered = reqs.where((r) => r.status == 'EXECUTED').toList();
    } else if (_filter == 'REJECTED') {
      filtered = reqs.where((r) => r.status == 'REJECTED').toList();
    }

    return Column(
      children: [
        // فلتر الحالات
        Container(
          color: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _filterChip('الكل (${reqs.length})', 'ALL'),
                const SizedBox(width: 8),
                _filterChip(
                  'بانتظار الموافقة (${reqs.where((r) => r.status == "PENDING_APPROVAL").length})',
                  'PENDING',
                ),
                const SizedBox(width: 8),
                _filterChip(
                  'منفذة (${reqs.where((r) => r.status == "EXECUTED").length})',
                  'EXECUTED',
                ),
                const SizedBox(width: 8),
                _filterChip(
                  'مرفوضة (${reqs.where((r) => r.status == "REJECTED").length})',
                  'REJECTED',
                ),
              ],
            ),
          ),
        ),
        const Divider(height: 1, color: Color(0xFFE2E8F0)),
        Expanded(
          child: filtered.isEmpty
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
                            color: const Color(0xFFEFF6FF),
                            shape: BoxShape.circle,
                            border: Border.all(color: const Color(0xFFBFDBFE)),
                          ),
                          child: const Icon(Icons.outbox_rounded, color: Color(0xFF1976D2), size: 32),
                        ),
                        const SizedBox(height: 14),
                        const Text(
                          'لا توجد طلبات توريد في هذه القائمة',
                          style: TextStyle(
                            fontFamily: 'A2Z',
                            fontWeight: FontWeight.w900,
                            fontSize: 15,
                            color: Color(0xFF0A1F44),
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'أول طلب توريد سيتم تقديمه سيظهر هنا لمتابعته واعتماده دفترياً.',
                          style: TextStyle(fontFamily: 'A2Z', fontSize: 12, color: Color(0xFF64748B)),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: filtered.length,
                  itemBuilder: (context, idx) {
                    final r = filtered[idx];
                    return _buildSupplyRequestCard(r, app, me);
                  },
                ),
        ),
      ],
    );
  }

  Widget _filterChip(String label, String code) {
    final selected = _filter == code;
    return ChoiceChip(
      label: Text(label, style: const TextStyle(fontFamily: 'A2Z', fontSize: 11.5, fontWeight: FontWeight.w800)),
      selected: selected,
      selectedColor: const Color(0xFF0D47A1),
      labelStyle: TextStyle(color: selected ? Colors.white : const Color(0xFF0A1F44)),
      backgroundColor: const Color(0xFFF1F5F9),
      onSelected: (val) {
        if (val) setState(() => _filter = code);
      },
    );
  }

  Widget _buildSupplyRequestCard(SupplyRequest r, AppState app, User me) {
    final isPending = r.status == 'PENDING_APPROVAL';
    final isExecuted = r.status == 'EXECUTED';
    final isBusy = _busyRequestId == r.id;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 0.5,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: isPending
              ? const Color(0xFFFDE68A)
              : (isExecuted ? const Color(0xFFA7F3D0) : const Color(0xFFFECACA)),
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
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: isPending
                        ? const Color(0xFFFFFBEB)
                        : (isExecuted ? const Color(0xFFECFDF5) : const Color(0xFFFEF2F2)),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    isPending
                        ? Icons.hourglass_top_rounded
                        : (isExecuted ? Icons.check_circle_rounded : Icons.cancel_rounded),
                    color: isPending
                        ? const Color(0xFFD97706)
                        : (isExecuted ? const Color(0xFF10B981) : const Color(0xFFEF4444)),
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        r.branchName ?? 'فرع المتجر',
                        style: const TextStyle(
                          fontFamily: 'A2Z',
                          fontWeight: FontWeight.w900,
                          fontSize: 14.5,
                          color: Color(0xFF0A1F44),
                        ),
                      ),
                      Text(
                        '↳ إلى المركز الرئيسي: ${r.hqName ?? "المركز العام"}',
                        style: const TextStyle(fontFamily: 'A2Z', fontSize: 11, color: Color(0xFF64748B)),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${Money.fmt(r.amount)} ${r.currency}',
                      style: const TextStyle(
                        fontFamily: 'A2Z',
                        fontWeight: FontWeight.w900,
                        fontSize: 15,
                        color: Color(0xFF0D47A1),
                      ),
                    ),
                    const SizedBox(height: 2),
                    _statusBadge(r.status),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'تاريخ الطلب: ${r.createdAt.split("T").first}',
                  style: const TextStyle(fontFamily: 'A2Z', fontSize: 10.5, color: Color(0xFF94A3B8)),
                ),
                if (r.resolvedAt != null)
                  Text(
                    'البت: ${r.resolvedAt!.split("T").first}',
                    style: const TextStyle(fontFamily: 'A2Z', fontSize: 10.5, color: Color(0xFF94A3B8)),
                  ),
              ],
            ),
            if (isPending) ...[
              const Divider(height: 20, color: Color(0xFFE2E8F0)),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFFDC2626),
                        side: const BorderSide(color: Color(0xFFFCA5A5)),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                      ),
                      onPressed: isBusy ? null : () => _resolveRequest(r.id, false, app, me),
                      child: const Text('رفض الطلب', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w800, fontSize: 12.5)),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF10B981),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                      ),
                      icon: isBusy
                          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.check_rounded, size: 18),
                      label: const Text('موافقة وتنفيذ (مدير الصندوق)', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 12.5)),
                      onPressed: isBusy ? null : () => _resolveRequest(r.id, true, app, me),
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

  Widget _statusBadge(String status) {
    if (status == 'PENDING_APPROVAL') {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
        decoration: BoxDecoration(
          color: const Color(0xFFFFFBEB),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: const Color(0xFFFDE68A)),
        ),
        child: const Text(
          'بانتظار الموافقة ⏳',
          style: TextStyle(fontFamily: 'A2Z', fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFFB45309)),
        ),
      );
    }
    if (status == 'EXECUTED') {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
        decoration: BoxDecoration(
          color: const Color(0xFFECFDF5),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: const Color(0xFFA7F3D0)),
        ),
        child: const Text(
          'منفذة ومعتمدة ✓',
          style: TextStyle(fontFamily: 'A2Z', fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF065F46)),
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: const Color(0xFFFECACA)),
      ),
      child: const Text(
        'مرفوضة ⛔',
        style: TextStyle(fontFamily: 'A2Z', fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFFDC2626)),
      ),
    );
  }

  Future<void> _resolveRequest(int requestId, bool approve, AppState app, User me) async {
    setState(() => _busyRequestId = requestId);

    final res = await app.repo.resolveSupplyRequest(
      requestId: requestId,
      approve: approve,
      actorId: me.id,
    );

    setState(() => _busyRequestId = null);

    if (!mounted) return;
    if (res.ok) {
      _reload();
      if (approve) {
        final entryNum = res.data['entryNumber'] ?? 'JE-AUTO';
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
                  Text('تم تنفيذ التوريد بنجاح', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 16)),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(res.message, style: const TextStyle(fontFamily: 'A2Z', fontSize: 13, height: 1.4)),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('رقم قيد اليومية المحاسبي:', style: TextStyle(fontFamily: 'A2Z', fontSize: 11, color: Color(0xFF64748B))),
                        const SizedBox(height: 4),
                        Text(
                          '$entryNum',
                          style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 14, color: Color(0xFF0D47A1)),
                          textDirection: TextDirection.ltr,
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'تم قيد حركة الأموال بين حسابات الفرع والمركز تحت الأمانة 2103 وتصفير الفارق فوراً.',
                          style: TextStyle(fontFamily: 'A2Z', fontSize: 10.5, color: Color(0xFF334155)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              actions: [
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: const Color(0xFF0D47A1)),
                  onPressed: () => Navigator.pop(dCtx),
                  child: const Text('إغلاق الإيصال', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w800)),
                ),
              ],
            ),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم رفض طلب التوريد — لم يتحرك أي مبلغ', style: TextStyle(fontFamily: 'A2Z'))),
        );
      }
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(res.message, style: const TextStyle(fontFamily: 'A2Z')), backgroundColor: Colors.red),
      );
    }
  }

  // ----------------------------------------------------------------------
  // التبويب 2: نموذج طلب توريد جديد
  // ----------------------------------------------------------------------
  Widget _buildNewRequestFormTab(List<Store> stores, AppState app, User me) {
    return _NewSupplyRequestForm(
      stores: stores,
      app: app,
      me: me,
      onSuccess: () {
        _reload();
        _tabController.animateTo(0);
      },
    );
  }
}

// ============================================================
// نموذج إنشاء طلب توريد نقدية جديد
// ============================================================
class _NewSupplyRequestForm extends StatefulWidget {
  final List<Store> stores;
  final AppState app;
  final User me;
  final VoidCallback onSuccess;

  const _NewSupplyRequestForm({
    required this.stores,
    required this.app,
    required this.me,
    required this.onSuccess,
  });

  @override
  State<_NewSupplyRequestForm> createState() => _NewSupplyRequestFormState();
}

class _NewSupplyRequestFormState extends State<_NewSupplyRequestForm> {
  Store? _selectedBranch;
  Store? _selectedHq;
  final _amountCtrl = TextEditingController();
  final _noteCtrl = TextEditingController(text: 'توريد أسبوعي للمركز الرئيسي');
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (widget.stores.isNotEmpty) {
      _selectedHq = widget.stores.where((s) => s.isBranch == false).firstOrNull ?? widget.stores.first;
      _selectedBranch = widget.stores.where((s) => s.isBranch == true).firstOrNull ?? widget.stores.first;
    }
  }

  @override
  Widget build(BuildContext context) {
    final amount = Money.parse(_amountCtrl.text);
    const currency = 'YER';

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Card(
        elevation: 0.5,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: Color(0xFFE2E8F0)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Row(
                children: [
                  Icon(Icons.edit_note_rounded, color: Color(0xFF0D47A1), size: 24),
                  SizedBox(width: 8),
                  Text(
                    'طلب توريد جديد من الفرع للمركز',
                    style: TextStyle(
                      fontFamily: 'A2Z',
                      fontWeight: FontWeight.w900,
                      fontSize: 16,
                      color: Color(0xFF0A1F44),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              const Text(
                'اختر الفرع وحدّد المبلغ — الرصيد يبقى بالفرع ولا يُخصم إلا بعد موافقة مدير الصندوق الصريحة.',
                style: TextStyle(fontFamily: 'A2Z', fontSize: 11.5, color: Color(0xFF64748B), height: 1.4),
              ),
              const SizedBox(height: 18),

              // اختيار الفرع المصدر
              const Text(
                'الفرع المُورِّد (المصدر):',
                style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w800, fontSize: 12.5, color: Color(0xFF334155)),
              ),
              const SizedBox(height: 6),
              DropdownButtonFormField<Store>(
                initialValue: _selectedBranch,
                decoration: InputDecoration(
                  filled: true,
                  fillColor: const Color(0xFFF8FAFC),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                ),
                items: widget.stores.map((s) {
                  return DropdownMenuItem<Store>(
                    value: s,
                    child: Text(
                      '${s.name} (${s.type == "BRANCH" ? "فرع" : "مركز رئيسي"})',
                      style: const TextStyle(fontFamily: 'A2Z', fontSize: 12.5),
                    ),
                  );
                }).toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _selectedBranch = v);
                },
              ),
              const SizedBox(height: 14),

              // اختيار المركز المستلم
              const Text(
                'المركز الرئيسي (المستلم):',
                style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w800, fontSize: 12.5, color: Color(0xFF334155)),
              ),
              const SizedBox(height: 6),
              DropdownButtonFormField<Store>(
                initialValue: _selectedHq,
                decoration: InputDecoration(
                  filled: true,
                  fillColor: const Color(0xFFF8FAFC),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                ),
                items: widget.stores.map((s) {
                  return DropdownMenuItem<Store>(
                    value: s,
                    child: Text('${s.name} — ${s.category}', style: const TextStyle(fontFamily: 'A2Z', fontSize: 12.5)),
                  );
                }).toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _selectedHq = v);
                },
              ),
              const SizedBox(height: 14),

              // تنبيه الرصيد والمسار
              if (_selectedBranch != null && _selectedHq != null)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEFF6FF),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFBFDBFE)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.info_outline_rounded, color: Color(0xFF1E88E5), size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'من ${_selectedBranch!.name} إلى ${_selectedHq!.name} — مسار التحويل المعتمد لنقدية الفرع',
                          style: const TextStyle(fontFamily: 'A2Z', fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFF1E3A8A)),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 14),

              // حقل المبلغ
              const Text(
                'مبلغ التوريد:',
                style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w800, fontSize: 12.5, color: Color(0xFF334155)),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _amountCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: '0',
                  suffixText: currency,
                  prefixIcon: const Icon(Icons.payments_rounded, color: Color(0xFF0D47A1)),
                  filled: true,
                  fillColor: const Color(0xFFF8FAFC),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                ),
              ),
              const SizedBox(height: 8),

              // شرائح سريعة للمبلغ
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [10000, 50000, 100000, 500000].map((quick) {
                  return ActionChip(
                    label: Text('+${Money.fmt(quick)}', style: const TextStyle(fontFamily: 'A2Z', fontSize: 11, fontWeight: FontWeight.w700)),
                    backgroundColor: const Color(0xFFF1F5F9),
                    side: const BorderSide(color: Color(0xFFE2E8F0)),
                    onPressed: () {
                      final current = Money.parse(_amountCtrl.text);
                      _amountCtrl.text = Money.fmt(current + quick);
                      setState(() {});
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),

              // ملاحظة
              const Text(
                'ملاحظة أو بيان التوريد (اختياري):',
                style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w800, fontSize: 12.5, color: Color(0xFF334155)),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _noteCtrl,
                decoration: InputDecoration(
                  hintText: 'مثال: توريد الإيراد النقدي الأسبوعي',
                  prefixIcon: const Icon(Icons.notes_rounded, color: Color(0xFF64748B)),
                  filled: true,
                  fillColor: const Color(0xFFF8FAFC),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                ),
              ),
              const SizedBox(height: 22),

              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF0D47A1),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: _busy || _selectedBranch == null || _selectedHq == null || amount <= 0
                    ? null
                    : _submitSupplyRequest,
                child: _busy
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Text(
                        'إرسال طلب التوريد للمراجعة',
                        style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 14),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _submitSupplyRequest() async {
    final amount = Money.parse(_amountCtrl.text);
    if (_selectedBranch == null || _selectedHq == null || amount <= 0) return;

    setState(() => _busy = true);

    final res = await widget.app.repo.createSupplyRequest(
      branchStoreId: _selectedBranch!.id,
      hqStoreId: _selectedHq!.id,
      amount: amount,
      currency: 'YER',
    );

    setState(() => _busy = false);

    if (!mounted) return;
    if (res.ok) {
      widget.onSuccess();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('أُرسل طلب التوريد — بانتظار موافقة مدير صندوق الفرع حصراً ✓', style: TextStyle(fontFamily: 'A2Z')),
          backgroundColor: Color(0xFF10B981),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(res.message, style: const TextStyle(fontFamily: 'A2Z')), backgroundColor: Colors.red),
      );
    }
  }
}
