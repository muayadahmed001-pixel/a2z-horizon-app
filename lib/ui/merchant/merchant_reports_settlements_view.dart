import '../../core/theme.dart';
// ============================================================
// A2Z HORIZON — شاشة التقارير الرقابية والتسويات المالية للتاجر
// مطابقة دقيقة 1:1 لـ ReportsTab & Settlements في Next.js (merchant-portal.tsx)
// المعادلات الرقابية: المبيعات الرقمية = رصيد الفرع + المورد للمركز
// تسوية البيع وتغذية حساب المركز + معاينة القيود المحاسبية المزدوجة
// ============================================================

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/format.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';
import 'merchant_payout_view.dart';

class MerchantReportsSettlementsView extends StatefulWidget {
  final VoidCallback? onBack;

  const MerchantReportsSettlementsView({super.key, this.onBack});

  @override
  State<MerchantReportsSettlementsView> createState() => _MerchantReportsSettlementsViewState();
}

class _MerchantReportsSettlementsViewState extends State<MerchantReportsSettlementsView> {
  String _filter = 'ALL'; // ALL, BALANCED, MANUAL

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final me = app.me;

    if (me == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'التقارير الرقابية والتسويات',
          style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 17),
        ),
        leading: widget.onBack != null
            ? IconButton(
                icon: const Icon(Icons.arrow_back),
                tooltip: 'رجوع',
                onPressed: widget.onBack,
              )
            : null,
        actions: [
          // REQ العميل 30/11: تسوية رصيدي — حجز + اعتماد بشري + معاينة الرسوم
          IconButton(
            icon: const Icon(Icons.lock_clock_rounded),
            tooltip: 'تسوية رصيدي (حجز + اعتماد الإدارة)',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const MerchantPayoutView()),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.account_balance_outlined),
            tooltip: 'تسوية البيع وتغذية المركز',
            onPressed: () => _openSettlementSheet(context),
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'تحديث',
            onPressed: () => setState(() {}),
          ),
        ],
      ),
      body: FutureBuilder<List<BranchReport>>(
        future: app.repo.merchantReports(me.id),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
            return const LoadingView(label: 'جارٍ تحميل التقارير الرقابية…');
          }
          if (snap.hasError) {
            return ErrorRetryCard(label: 'تعذر تحميل التقارير الرقابية', onRetry: () => setState(() {}));
          }

          final allRows = snap.data ?? [];
          final filteredRows = allRows.where((r) {
            if (_filter == 'BALANCED') return r.equationHolds;
            if (_filter == 'MANUAL') return !r.equationHolds;
            return true;
          }).toList();

          final holdsCount = allRows.where((r) => r.equationHolds).length;
          final manualCount = allRows.length - holdsCount;

          return RefreshIndicator(
            onRefresh: () async => setState(() {}),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
              children: [
                // رأس القسم
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: const Color(0xFFE3F2FD),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFBBDEFB)),
                      ),
                      alignment: Alignment.center,
                      child: const Icon(Icons.analytics_outlined, color: Color(0xFF0D47A1), size: 24),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'التقارير الرقابية والتسويات',
                            style: TextStyle(
                              fontFamily: 'A2Z',
                              fontWeight: FontWeight.w900,
                              fontSize: 16,
                              color: A2Z.inkOf(context),
                            ),
                          ),
                          Text(
                            'المبيعات الرقمية والنقدية وأرصدة الفروع والمعادلات الرقابية',
                            style: TextStyle(
                              fontFamily: 'A2Z',
                              fontSize: 11,
                              color: Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // بطاقات الإحصاءات الثلاث (Stat Tiles)
                Row(
                  children: [
                    Expanded(
                      child: _buildStatTile(
                        label: 'الفروع المُبلَّغ عنها',
                        val: '${allRows.length}',
                        icon: Icons.storefront_outlined,
                        color: const Color(0xFF0D47A1),
                        bgColor: const Color(0xFFE3F2FD),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildStatTile(
                        label: 'معادلتها مطابقة',
                        val: '$holdsCount',
                        icon: Icons.check_circle_outline,
                        color: const Color(0xFF16A34A),
                        bgColor: const Color(0xFFDCFCE7),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildStatTile(
                        label: 'تحتاج تحققاً يدوياً',
                        val: '$manualCount',
                        icon: Icons.warning_amber_rounded,
                        color: manualCount > 0 ? const Color(0xFFD97706) : const Color(0xFF64748B),
                        bgColor: manualCount > 0 ? const Color(0xFFFEF3C7) : const Color(0xFFF1F5F9),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // لافتة المعادلة الرقابية (The Golden Regulatory Equation)
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEFF6FF),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFBFDBFE)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.calculate_outlined, color: Color(0xFF2563EB), size: 22),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: const [
                            Text(
                              'المعادلة الرقابية لمنصة A2Z:',
                              style: TextStyle(
                                fontFamily: 'A2Z',
                                fontWeight: FontWeight.w900,
                                fontSize: 12,
                                color: Color(0xFF1E40AF),
                              ),
                            ),
                            SizedBox(height: 3),
                            Text(
                              'المبيعات الرقمية = رصيد الفرع + المورد للمركز — أي انحراف يستدعي التحقق اليدوي الفوري لمنع أي تباين مالي.',
                              style: TextStyle(
                                fontFamily: 'A2Z',
                                fontSize: 11,
                                color: Color(0xFF3B82F6),
                                height: 1.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // شريط تصفية الحالات
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _buildFilterChip('ALL', 'الكل (${allRows.length})'),
                      const SizedBox(width: 6),
                      _buildFilterChip('BALANCED', 'مطابقة ($holdsCount)'),
                      const SizedBox(width: 6),
                      _buildFilterChip('MANUAL', 'تحتاج تحققاً ($manualCount)'),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // زر إجراء سريع: تسوية البيع وتغذية المركز
                InkWell(
                  onTap: () => _openSettlementSheet(context),
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF0D47A1), Color(0xFF1976D2)],
                        begin: Alignment.topRight,
                        end: Alignment.bottomLeft,
                      ),
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF0D47A1).withValues(alpha: 0.25),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          alignment: Alignment.center,
                          child: const Icon(Icons.account_balance_rounded, color: Colors.white, size: 24),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: const [
                              Text(
                                'تسوية البيع — سحب باقي الرصيد',
                                style: TextStyle(
                                  fontFamily: 'A2Z',
                                  fontWeight: FontWeight.w900,
                                  fontSize: 14,
                                  color: Colors.white,
                                ),
                              ),
                              SizedBox(height: 2),
                              Text(
                                'اسحب مبيعاتك إلى حسابك البنكي أو قم بتغذية المركز لتمويل فروعك',
                                style: TextStyle(
                                  fontFamily: 'A2Z',
                                  fontSize: 10.5,
                                  color: Color(0xFFBBDEFB),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(Icons.arrow_forward_ios_rounded, color: Colors.white, size: 16),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 18),

                // قائمة الفروع وتقاريرها
                if (filteredRows.isEmpty)
                  _buildEmptyState()
                else
                  ...filteredRows.map((b) => _buildBranchCard(b)),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildStatTile({
    required String label,
    required String val,
    required IconData icon,
    required Color color,
    required Color bgColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: A2Z.lineOf(context)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                val,
                style: TextStyle(
                  fontFamily: 'A2Z',
                  fontWeight: FontWeight.w900,
                  fontSize: 18,
                  color: color,
                ),
              ),
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(color: bgColor, borderRadius: BorderRadius.circular(8)),
                alignment: Alignment.center,
                child: Icon(icon, color: color, size: 16),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: const TextStyle(
              fontFamily: 'A2Z',
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: Color(0xFF64748B),
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String key, String label) {
    final sel = _filter == key;
    // v16.29.1 (QA): شريحة فلتر الحالة بارتفاع ≥44 (كانت 38) وألوان من الثيم (الوضع الليلي)
    return Tooltip(
      message: 'تصفية السجلات: $label',
      child: ChoiceChip(
        selected: sel,
        label: Text(
          label,
          style: TextStyle(
            fontFamily: 'A2Z',
            fontWeight: sel ? FontWeight.w900 : FontWeight.w700,
            fontSize: 11.5,
            color: sel ? Colors.white : A2Z.inkOf(context),
          ),
        ),
        selectedColor: A2Z.primaryOf(context),
        backgroundColor: A2Z.surfaceOf(context),
        side: BorderSide(color: sel ? A2Z.primaryOf(context) : A2Z.lineOf(context)),
        materialTapTargetSize: MaterialTapTargetSize.padded,
        visualDensity: VisualDensity.standard,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
        onSelected: (_) => setState(() => _filter = key),
      ),
    );
  }

  Widget _buildBranchCard(BranchReport b) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: b.equationHolds ? const Color(0xFFE2E8F0) : const Color(0xFFFDE68A),
          width: b.equationHolds ? 1 : 1.6,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // رأس كرت الفرع
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      b.name,
                      style: TextStyle(
                        fontFamily: 'A2Z',
                        fontWeight: FontWeight.w900,
                        fontSize: 14.5,
                        color: A2Z.inkOf(context),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${b.city ?? "المركز الرئيسي"} • العملة: ${b.currency}',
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
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: b.equationHolds ? const Color(0xFFDCFCE7) : const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: b.equationHolds ? const Color(0xFF86EFAC) : const Color(0xFFFDE68A),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      b.equationHolds ? Icons.check_circle_rounded : Icons.warning_rounded,
                      size: 13,
                      color: b.equationHolds ? const Color(0xFF15803D) : const Color(0xFFB45309),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      b.equationHolds ? 'مطابقة' : 'تحقق يدوي',
                      style: TextStyle(
                        fontFamily: 'A2Z',
                        fontWeight: FontWeight.w900,
                        fontSize: 10.5,
                        color: b.equationHolds ? const Color(0xFF15803D) : const Color(0xFFB45309),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(height: 1, color: Color(0xFFF1F5F9)),
          const SizedBox(height: 12),

          // شبكة الأرقام المالية الأربعة
          Row(
            children: [
              Expanded(
                child: _buildMetricItem(
                  label: 'مبيعات رقمية',
                  amount: b.digitalSales,
                  currency: b.currency,
                  color: const Color(0xFF0D47A1),
                ),
              ),
              Expanded(
                child: _buildMetricItem(
                  label: 'نقدي معلق',
                  amount: b.cashPending,
                  currency: b.currency,
                  color: const Color(0xFFD97706),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _buildMetricItem(
                  label: 'رصيد الفرع',
                  amount: b.balance,
                  currency: b.currency,
                  color: A2Z.inkOf(context),
                ),
              ),
              Expanded(
                child: _buildMetricItem(
                  label: 'مورد للمركز',
                  amount: b.suppliedOut,
                  currency: b.currency,
                  color: const Color(0xFF16A34A),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMetricItem({
    required String label,
    required int amount,
    required String currency,
    required Color color,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontFamily: 'A2Z',
            fontSize: 10,
            fontWeight: FontWeight.w700,
            color: Color(0xFF64748B),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          formatMoney(amount, currency),
          style: TextStyle(
            fontFamily: 'A2Z',
            fontWeight: FontWeight.w900,
            fontSize: 13,
            color: color,
          ),
          textDirection: TextDirection.ltr,
        ),
      ],
    );
  }

  Widget _buildEmptyState() {
    return Container(
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: A2Z.lineOf(context)),
      ),
      child: Column(
        children: [
          const Icon(Icons.query_stats_outlined, size: 48, color: Color(0xFF94A3B8)),
          const SizedBox(height: 12),
          Text(
            'لا توجد فروع مسجلة',
            style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 15, color: A2Z.inkOf(context)),
          ),
          const SizedBox(height: 4),
          Text(
            'ستظهر التقارير الرقابية هنا بمجرد إنشاء فروعك الأولى واستقبال المبيعات.',
            textAlign: TextAlign.center,
            style: TextStyle(fontFamily: 'A2Z', fontSize: 11.5, color: Color(0xFF64748B)),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // ورقة تسوية البيع وتغذية المركز
  // ============================================================
  void _openSettlementSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => const _MerchantSettlementModal(),
    );
  }
}

class _MerchantSettlementModal extends StatefulWidget {
  const _MerchantSettlementModal();

  @override
  State<_MerchantSettlementModal> createState() => _MerchantSettlementModalState();
}

class _MerchantSettlementModalState extends State<_MerchantSettlementModal> {
  String _mode = 'SETTLE'; // 'SETTLE' (تسوية البيع) or 'DEPOSIT' (تغذية الحساب)
  final _amountCtrl = TextEditingController();
  final _bankAccountCtrl = TextEditingController();
  final _ibanCtrl = TextEditingController();
  bool _busy = false;
  String _error = '';
  // المتجر الذي تُسوَّى أرباحه (null = المركز الرئيسي)
  int? _selectedStoreId;
  late Future<List<Store>> _storesFuture;

  @override
  void initState() {
    super.initState();
    final app = context.read<AppState>();
    _storesFuture = app.repo.myStores(app.me?.id ?? 0);
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _bankAccountCtrl.dispose();
    _ibanCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(20, 16, 20, bottomInset + 24),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 48,
                height: 5,
                decoration: BoxDecoration(color: const Color(0xFFCFD8DC), borderRadius: BorderRadius.circular(10)),
              ),
            ),
            const SizedBox(height: 14),

            // Header
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE3F2FD),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  alignment: Alignment.center,
                  child: const Icon(Icons.account_balance, color: Color(0xFF0D47A1), size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _mode == 'SETTLE' ? 'تسوية البيع — سحب باقي الرصيد' : 'تغذية حساب المركز',
                        style: TextStyle(
                          fontFamily: 'A2Z',
                          fontWeight: FontWeight.w900,
                          fontSize: 16,
                          color: A2Z.inkOf(context),
                        ),
                      ),
                      Text(
                        _mode == 'SETTLE'
                            ? 'اسحب باقي رصيد المبيعات إلى حسابك البنكي'
                            : 'أودع نقوداً في حساب مركزك لتمويل فروعك ومشترياتك',
                        style: const TextStyle(fontFamily: 'A2Z', fontSize: 11, color: Color(0xFF64748B)),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  tooltip: 'إغلاق',
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Toggle Mode Switch
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: () => setState(() => _mode = 'SETTLE'),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        decoration: BoxDecoration(
                          color: _mode == 'SETTLE' ? Colors.white : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                          boxShadow: _mode == 'SETTLE'
                              ? [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 4)]
                              : null,
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          'تسوية للبيع (سحب)',
                          style: TextStyle(
                            fontFamily: 'A2Z',
                            fontWeight: FontWeight.w900,
                            fontSize: 12,
                            color: _mode == 'SETTLE' ? const Color(0xFF0D47A1) : const Color(0xFF64748B),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: InkWell(
                      onTap: () => setState(() => _mode = 'DEPOSIT'),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        decoration: BoxDecoration(
                          color: _mode == 'DEPOSIT' ? Colors.white : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                          boxShadow: _mode == 'DEPOSIT'
                              ? [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 4)]
                              : null,
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          'تغذية الحساب ＋',
                          style: TextStyle(
                            fontFamily: 'A2Z',
                            fontWeight: FontWeight.w900,
                            fontSize: 12,
                            color: _mode == 'DEPOSIT' ? const Color(0xFF0D47A1) : const Color(0xFF64748B),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            if (_error.isNotEmpty) ...[
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFEBEE),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFFFCDD2)),
                ),
                child: Text(
                  _error,
                  style: const TextStyle(fontFamily: 'A2Z', color: Color(0xFFC62828), fontSize: 11.5, fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(height: 12),
            ],

            // Amount Input
            TextField(
              controller: _amountCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(
                labelText: _mode == 'SETTLE' ? 'مبلغ التسوية *' : 'مبلغ التغذية *',
                hintText: '50000',
                prefixIcon: const Icon(Icons.attach_money, color: Color(0xFF1976D2)),
                suffixText: 'ر.ي',
                filled: true,
                fillColor: const Color(0xFFF8FAFC),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
            const SizedBox(height: 12),

            // Bank Account / Payer Destination
            TextField(
              controller: _bankAccountCtrl,
              decoration: InputDecoration(
                labelText: _mode == 'SETTLE' ? 'اسم البنك المستلم للتسوية *' : 'طريقة الإيداع (تحويل بنكي / وكيل / حاضرة)',
                hintText: _mode == 'SETTLE' ? 'مثال: بنك الكريمي' : null,
                prefixIcon: const Icon(Icons.account_balance_outlined, color: Color(0xFF1976D2)),
                filled: true,
                fillColor: const Color(0xFFF8FAFC),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
            // رقم الحساب / الآيبان — خاص بالسحب فقط (يُتحقق منه قبل إرسال الطلب)
            if (_mode == 'SETTLE') ...[
              const SizedBox(height: 12),
              TextField(
                controller: _ibanCtrl,
                keyboardType: TextInputType.text,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(
                  labelText: 'رقم الحساب / الآيبان *',
                  hintText: '10 أحرف على الأقل',
                  prefixIcon: const Icon(Icons.credit_card_rounded, color: Color(0xFF1976D2)),
                  filled: true,
                  fillColor: const Color(0xFFF8FAFC),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                ),
              ),
            ],
            const SizedBox(height: 12),

            // اختيار المتجر/الفرع الذي تُسوَّى أرباحه
            FutureBuilder<List<Store>>(
              future: _storesFuture,
              builder: (context, snap) {
                if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: LoadingView(),
                  );
                }
                if (snap.hasError) {
                  return const Text('تعذر تحميل متاجرك — أعد المحاولة', style: TextStyle(fontSize: 11.5, color: Color(0xFFC62828)));
                }
                final stores = snap.data ?? [];
                if (stores.isEmpty) {
                  return Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFFBEB),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFFDE68A)),
                    ),
                    child: const Text(
                      'لا يوجد متجر مسجل باسمك بعد — وافق الإدارة على نشاطك أولاً',
                      style: TextStyle(fontFamily: 'A2Z', fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFF92400E)),
                    ),
                  );
                }
                if (stores.length == 1) {
                  return Text(
                    'المتجر: ${stores.first.name} • الرصيد التشغيلي: ${Money.fmt(stores.first.balance, withSymbol: true)}',
                    style: const TextStyle(fontFamily: 'A2Z', fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFF334155)),
                  );
                }
                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final s in stores)
                        Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: ChoiceChip(
                            label: Text('${s.name} • ${Money.fmt(s.balance, withSymbol: true)}', style: const TextStyle(fontSize: 11)),
                            selected: (_selectedStoreId ?? stores.first.id) == s.id,
                            onSelected: (_) => setState(() => _selectedStoreId = s.id),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 16),

            // Ledger preview banner
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF0FDF4),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFBBF7D0)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.verified_outlined, color: Color(0xFF16A34A), size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _mode == 'SETTLE'
                          ? 'يُسجَّل طلب السحب فعلياً برقم متابعة ويُخطر المالية لاعتماد الصرف — لا يُقيد إلا عند الاعتماد'
                          : 'قيد التغذية الفوري: مدين 1101 (بنوك الأمانة) / دائن أمانة العملاء — يظهر في دفتر اليومية',
                      style: const TextStyle(
                        fontFamily: 'A2Z',
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF15803D),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),

            // Action Button
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF0D47A1),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: _busy ? null : _submitSettlement,
              child: _busy
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : Text(
                      _mode == 'SETTLE' ? 'تأكيد التسوية البنكية' : 'تأكيد التغذية الفورية',
                      style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 14),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submitSettlement() async {
    // المبلغ يُدخل بالريال (مثال: 50000) ويُحوَّل إلى وحدات صغرى (0.01)
    final amt = Money.parse(_amountCtrl.text);
    if (amt <= 0) {
      setState(() => _error = 'يرجى إدخال مبلغ صحيح');
      return;
    }
    final app = context.read<AppState>();
    final me = app.me;
    if (me == null) return;

    setState(() {
      _busy = true;
      _error = '';
    });

    try {
      final stores = await _storesFuture;
      Store? store;
      for (final s in stores) {
        if (s.id == _selectedStoreId) {
          store = s;
          break;
        }
      }
      if (store == null && stores.isNotEmpty) {
        store = stores.firstWhere((s) => s.type == 'HQ', orElse: () => stores.first);
      }
      if (store == null) {
        if (!mounted) return;
        setState(() {
          _busy = false;
          _error = 'لا يوجد متجر مسجل باسمك بعد — وافق الإدارة على نشاطك أولاً';
        });
        return;
      }

      if (_mode == 'SETTLE') {
        // تسوية البيع = طلب سحب فعلي يُسجَّل في store_payout_requests ويُخطر المالية
        final bank = _bankAccountCtrl.text.trim();
        final iban = _ibanCtrl.text.trim();
        if (bank.isEmpty || iban.length < 10) {
          if (!mounted) return;
          setState(() {
            _busy = false;
            _error = 'أدخل اسم البنك ورقم الحساب/الآيبان (10 أحرف على الأقل)';
          });
          return;
        }
        final res = await app.orders.requestStorePayout(
          merchantId: me.id,
          storeId: store.id,
          amountMinor: amt,
          bankName: bank,
          iban: iban,
          payoutMethod: 'BANK',
        );
        if (!mounted) return;
        toast(context, res.message, error: !res.ok);
        Navigator.pop(context);
      } else {
        // تغذية الحساب = إيداع فعلي في الجيب الرئيسي للتاجر مع قيد مزدوج
        final pockets = await app.repo.pockets(me.id);
        Pocket? main;
        for (final p in pockets) {
          if (p.number == 1 && p.currency != null) {
            main = p;
            break;
          }
        }
        if (main == null && pockets.isNotEmpty) {
          for (final p in pockets) {
            if (p.currency != null) {
              main = p;
              break;
            }
          }
          main ??= pockets.first;
        }
        if (main == null || main.currency == null) {
          if (!mounted) return;
          setState(() {
            _busy = false;
            _error = 'لا يوجد جيب نقدي رئيسي لتغذيته — تواصل مع الإدارة';
          });
          return;
        }
        final method = _bankAccountCtrl.text.trim();
        final res = await app.eng.deposit(
          userId: me.id,
          pocketId: main.id,
          amount: amt,
          idemKey: 'mdep:${me.id}:${DateTime.now().millisecondsSinceEpoch}',
          method: method.isEmpty ? 'تغذية حساب المركز' : 'تغذية حساب المركز — $method',
        );
        if (!mounted) return;
        toast(context, res.message, error: !res.ok);
        Navigator.pop(context);
      }
      app.bump();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'تعذر تنفيذ العملية — تحقق من البيانات وأعد المحاولة';
      });
    }
  }
}
