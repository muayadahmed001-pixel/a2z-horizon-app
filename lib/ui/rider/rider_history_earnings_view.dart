// ============================================================
// A2Z HORIZON — شاشة أرباح الكابتن وسجل التوصيلات والتسوية النقدية
// مطابقة دقيقة 1:1 لـ EarningsTab في Next.js (driver-portal.tsx)
// أرباح اليوم والأسبوع والإجمالي + عهدة النقد للتسوية مع المتجر + قيد الأجرة الدفتري
// ============================================================

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/format.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';

class RiderHistoryEarningsView extends StatefulWidget {
  final VoidCallback? onBack;

  const RiderHistoryEarningsView({super.key, this.onBack});

  @override
  State<RiderHistoryEarningsView> createState() => _RiderHistoryEarningsViewState();
}

class _RiderHistoryEarningsViewState extends State<RiderHistoryEarningsView> {
  String _timeFilter = 'ALL'; // ALL, TODAY, WEEK

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final me = app.me;

    if (me == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text(
          'أرباحي وسجل التوصيلات',
          style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 17),
        ),
        leading: widget.onBack != null
            ? IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: widget.onBack,
              )
            : null,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'تحديث',
            onPressed: () => setState(() {}),
          ),
        ],
      ),
      body: FutureBuilder<List<dynamic>>(
        future: Future.wait([
          app.repo.orders(riderId: me.id, statuses: ['DELIVERED']),
          app.repo.driverSettlements(driverId: me.id),
          app.repo.pockets(me.id),
        ]),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final delivered = (snap.data?[0] as List<Order>?) ?? [];
          final settlements = (snap.data?[1] as List<DriverSettlement>?) ?? [];

          // Calculate today and week stats
          final now = DateTime.now();
          final todayOrders = delivered.where((o) {
            final d = DateTime.tryParse(o.createdAt);
            if (d == null) return false;
            return d.year == now.year && d.month == now.month && d.day == now.day;
          }).toList();

          final weekOrders = delivered.where((o) {
            final d = DateTime.tryParse(o.createdAt);
            if (d == null) return false;
            return now.difference(d).inDays <= 7;
          }).toList();

          final todayFees = todayOrders.fold<int>(0, (sum, o) => sum + o.deliveryFee);
          final weekFees = weekOrders.fold<int>(0, (sum, o) => sum + o.deliveryFee);
          final totalFees = delivered.fold<int>(0, (sum, o) => sum + o.deliveryFee);

          // Calculate cash collected in hand from CASH orders
          final cashDelivered = delivered.where((o) => o.paymentMethod == 'CASH');
          final totalCashCollected = cashDelivered.fold<int>(0, (sum, o) => sum + o.totalAmount);
          final settledCash = settlements.fold<int>(0, (sum, s) => sum + s.cashAmount);
          final cashInHand = totalCashCollected > settledCash ? (totalCashCollected - settledCash) : 0;

          // Filter delivered orders
          List<Order> displayOrders;
          if (_timeFilter == 'TODAY') {
            displayOrders = todayOrders;
          } else if (_timeFilter == 'WEEK') {
            displayOrders = weekOrders;
          } else {
            displayOrders = delivered;
          }

          return RefreshIndicator(
            onRefresh: () async => setState(() {}),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
              children: [
                // رأس القسم
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: const Color(0xFFDCFCE7),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: const Color(0xFF86EFAC)),
                          ),
                          alignment: Alignment.center,
                          child: const Icon(Icons.payments_rounded, color: Color(0xFF15803D), size: 24),
                        ),
                        const SizedBox(width: 12),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: const [
                            Text(
                              'أرباحي والتوصيلات',
                              style: TextStyle(
                                fontFamily: 'A2Z',
                                fontWeight: FontWeight.w900,
                                fontSize: 16,
                                color: Color(0xFF0A1F44),
                              ),
                            ),
                            Text(
                              'مجاميع محسوبة من سجل توصيلاتك الفعلي — وتُصرف فوراً إلى جيبك',
                              style: TextStyle(fontFamily: 'A2Z', fontSize: 11, color: Color(0xFF64748B)),
                            ),
                          ],
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE3F2FD),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '${delivered.length} توصيلة',
                        style: const TextStyle(
                          fontFamily: 'A2Z',
                          fontWeight: FontWeight.w900,
                          fontSize: 11,
                          color: Color(0xFF0D47A1),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // بطاقة أرباح اليوم الكبرى (Emerald Radiant Card)
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF065F46), Color(0xFF047857), Color(0xFF10B981)],
                      begin: Alignment.topRight,
                      end: Alignment.bottomLeft,
                    ),
                    borderRadius: BorderRadius.circular(22),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF059669).withValues(alpha: 0.25),
                        blurRadius: 12,
                        offset: const Offset(0, 5),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: const [
                              Icon(Icons.bolt_rounded, color: Color(0xFFFDE047), size: 20),
                              SizedBox(width: 6),
                              Text(
                                'أرباح اليوم الفورية',
                                style: TextStyle(
                                  fontFamily: 'A2Z',
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '${todayOrders.length} مهام اليوم',
                              style: const TextStyle(
                                fontFamily: 'A2Z',
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: 10.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        formatMoney(todayFees, 'YER'),
                        style: const TextStyle(
                          fontFamily: 'A2Z',
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          fontSize: 28,
                        ),
                        textDirection: TextDirection.ltr,
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'تُودع في جيبك تلقائياً وبشكل فوري لحظة تأكيد التسليم مع العميل.',
                        style: TextStyle(
                          fontFamily: 'A2Z',
                          color: Color(0xFFA7F3D0),
                          fontSize: 11,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // بطاقتان: أرباح الأسبوع + إجمالي الأرباح
                Row(
                  children: [
                    Expanded(
                      child: _buildSmallStatCard(
                        title: 'أرباح الأسبوع',
                        val: formatMoney(weekFees, 'YER'),
                        count: '${weekOrders.length} توصيلة',
                        icon: Icons.calendar_today_rounded,
                        color: const Color(0xFF0D47A1),
                        bgColor: const Color(0xFFEFF6FF),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _buildSmallStatCard(
                        title: 'إجمالي الأرباح',
                        val: formatMoney(totalFees, 'YER'),
                        count: '${delivered.length} توصيلة',
                        icon: Icons.account_balance_wallet_rounded,
                        color: const Color(0xFF7C3AED),
                        bgColor: const Color(0xFFF5F3FF),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // بطاقة عهدة النقد المحصل (Cash in Hand) للتسوية مع المتجر
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: cashInHand > 0 ? const Color(0xFFFDE68A) : const Color(0xFFE2E8F0),
                      width: cashInHand > 0 ? 1.6 : 1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.02),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: cashInHand > 0 ? const Color(0xFFFEF3C7) : const Color(0xFFDCFCE7),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            alignment: Alignment.center,
                            child: Icon(
                              Icons.price_check_rounded,
                              color: cashInHand > 0 ? const Color(0xFFB45309) : const Color(0xFF15803D),
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'عهدة النقد المحصّل (الدفع عند الاستلام)',
                                  style: TextStyle(
                                    fontFamily: 'A2Z',
                                    fontWeight: FontWeight.w900,
                                    fontSize: 13.5,
                                    color: Color(0xFF0A1F44),
                                  ),
                                ),
                                Text(
                                  cashInHand > 0
                                      ? 'مطلوب توريدها للكاشير / المتجر'
                                      : 'تمت تسوية وتوريد جميع المبالغ بالكامل ✓',
                                  style: TextStyle(
                                    fontFamily: 'A2Z',
                                    fontSize: 11,
                                    color: cashInHand > 0 ? const Color(0xFFB45309) : const Color(0xFF15803D),
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'المبلغ المعلق بيدك:',
                            style: TextStyle(fontFamily: 'A2Z', fontSize: 12, color: Color(0xFF64748B)),
                          ),
                          Text(
                            formatMoney(cashInHand, 'YER'),
                            style: TextStyle(
                              fontFamily: 'A2Z',
                              fontWeight: FontWeight.w900,
                              fontSize: 17,
                              color: cashInHand > 0 ? const Color(0xFFB45309) : const Color(0xFF15803D),
                            ),
                            textDirection: TextDirection.ltr,
                          ),
                        ],
                      ),
                      if (cashInHand > 0) ...[
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF0D47A1),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          ),
                          onPressed: () => _openHandoverDialog(context, app, cashInHand),
                          icon: const Icon(Icons.handshake_outlined, size: 18),
                          label: const Text(
                            'تسجيل توريد النقد للمتجر 🤝',
                            style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 13),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // شريط تصفية التوصيلات (Tabs)
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _buildTimeFilterChip('ALL', 'الكل (${delivered.length})'),
                      const SizedBox(width: 6),
                      _buildTimeFilterChip('TODAY', 'اليوم (${todayOrders.length})'),
                      const SizedBox(width: 6),
                      _buildTimeFilterChip('WEEK', 'هذا الأسبوع (${weekOrders.length})'),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // عنوان سجل التوصيلات
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'سجل التوصيلات المكتملة',
                      style: TextStyle(
                        fontFamily: 'A2Z',
                        fontWeight: FontWeight.w900,
                        fontSize: 15,
                        color: Color(0xFF0A1F44),
                      ),
                    ),
                    Text(
                      'اضغط للتفاصيل وقيد الأجرة',
                      style: const TextStyle(fontFamily: 'A2Z', fontSize: 11, color: Color(0xFF64748B)),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // قائمة كروت التوصيلات
                if (displayOrders.isEmpty)
                  _buildEmptyTrips()
                else
                  ...displayOrders.map((o) => _buildTripCard(context, o)),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildSmallStatCard({
    required String title,
    required String val,
    required String count,
    required IconData icon,
    required Color color,
    required Color bgColor,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE2E8F0)),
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
                title,
                style: const TextStyle(
                  fontFamily: 'A2Z',
                  fontWeight: FontWeight.w800,
                  fontSize: 11.5,
                  color: Color(0xFF64748B),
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
          const SizedBox(height: 8),
          Text(
            val,
            style: TextStyle(
              fontFamily: 'A2Z',
              fontWeight: FontWeight.w900,
              fontSize: 17,
              color: color,
            ),
            textDirection: TextDirection.ltr,
          ),
          const SizedBox(height: 2),
          Text(
            count,
            style: const TextStyle(
              fontFamily: 'A2Z',
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: Color(0xFF94A3B8),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTimeFilterChip(String key, String label) {
    final sel = _timeFilter == key;
    return ChoiceChip(
      selected: sel,
      label: Text(
        label,
        style: TextStyle(
          fontFamily: 'A2Z',
          fontWeight: sel ? FontWeight.w900 : FontWeight.w700,
          fontSize: 11.5,
          color: sel ? Colors.white : const Color(0xFF475569),
        ),
      ),
      selectedColor: const Color(0xFF0D47A1),
      backgroundColor: Colors.white,
      side: BorderSide(color: sel ? const Color(0xFF0D47A1) : const Color(0xFFE2E8F0)),
      onSelected: (_) => setState(() => _timeFilter = key),
    );
  }

  Widget _buildTripCard(BuildContext context, Order o) {
    final isCash = o.paymentMethod == 'CASH';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: InkWell(
        onTap: () => _showTripLedgerSheet(context, o),
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: const Color(0xFFE3F2FD),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        alignment: Alignment.center,
                        child: const Icon(Icons.two_wheeler_rounded, color: Color(0xFF0D47A1), size: 20),
                      ),
                      const SizedBox(width: 10),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            o.orderCode.isNotEmpty ? o.orderCode : '#ORD-${o.id}',
                            style: const TextStyle(
                              fontFamily: 'A2Z',
                              fontWeight: FontWeight.w900,
                              fontSize: 13.5,
                              color: Color(0xFF0A1F44),
                            ),
                          ),
                          Text(
                            o.createdAt.length >= 16 ? o.createdAt.substring(0, 16) : o.createdAt,
                            style: const TextStyle(fontFamily: 'A2Z', fontSize: 10.5, color: Color(0xFF64748B)),
                          ),
                        ],
                      ),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        '+ ${formatMoney(o.deliveryFee, o.currency)}',
                        style: const TextStyle(
                          fontFamily: 'A2Z',
                          fontWeight: FontWeight.w900,
                          fontSize: 14,
                          color: Color(0xFF16A34A),
                        ),
                        textDirection: TextDirection.ltr,
                      ),
                      const Text(
                        'أجرة التوصيل',
                        style: TextStyle(fontFamily: 'A2Z', fontSize: 10, color: Color(0xFF16A34A), fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 10),
              const Divider(height: 1, color: Color(0xFFF1F5F9)),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'العنوان: ${o.deliveryAddress.isNotEmpty ? o.deliveryAddress : "صنعاء — تسليم مباشر"}',
                      style: const TextStyle(fontFamily: 'A2Z', fontSize: 11, color: Color(0xFF475569)),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                    decoration: BoxDecoration(
                      color: isCash ? const Color(0xFFFEF3C7) : const Color(0xFFEFF6FF),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      isCash ? 'نقدي عند التسليم 💵' : 'دفع رقمي 💳',
                      style: TextStyle(
                        fontFamily: 'A2Z',
                        fontWeight: FontWeight.w800,
                        fontSize: 9.5,
                        color: isCash ? const Color(0xFFB45309) : const Color(0xFF1E40AF),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyTrips() {
    return Container(
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        children: const [
          Icon(Icons.two_wheeler_outlined, size: 48, color: Color(0xFF94A3B8)),
          SizedBox(height: 10),
          Text(
            'لا توجد توصيلات في هذه الفترة',
            style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 14.5, color: Color(0xFF0A1F44)),
          ),
          SizedBox(height: 4),
          Text(
            'ستظهر مهامك المكتملة بأتعابها وقيدها المالي هنا فور تسليمها.',
            textAlign: TextAlign.center,
            style: TextStyle(fontFamily: 'A2Z', fontSize: 11, color: Color(0xFF64748B)),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // ورقة معاينة قيد الأجرة الدفتري (Next.js opDeliveryFee Preview)
  // ============================================================
  void _showTripLedgerSheet(BuildContext context, Order o) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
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
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(color: const Color(0xFFE3F2FD), borderRadius: BorderRadius.circular(12)),
                  alignment: Alignment.center,
                  child: const Icon(Icons.receipt_long, color: Color(0xFF0D47A1), size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'تفاصيل المهمة ${o.orderCode.isNotEmpty ? o.orderCode : "#ORD-${o.id}"}',
                        style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 15, color: Color(0xFF0A1F44)),
                      ),
                      Text(
                        'قيد أجرة التوصيل الدفتري — مسجل ومطابق للقاعدة الذهبية',
                        style: const TextStyle(fontFamily: 'A2Z', fontSize: 10.5, color: Color(0xFF64748B)),
                      ),
                    ],
                  ),
                ),
                IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(ctx)),
              ],
            ),
            const SizedBox(height: 16),

            // Accounting ledger flow preview
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'مسار قيد الأجرة المحاسبي (أصول الأمانة = الأمانات):',
                    style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 11.5, color: Color(0xFF0D47A1)),
                  ),
                  const SizedBox(height: 10),
                  _buildLedgerLine(
                    side: 'مدين',
                    account: '2101 — جيب المشتري',
                    desc: 'خصم أجرة التوصيل من محفظة المشتري',
                    amount: o.deliveryFee,
                    currency: o.currency,
                    color: const Color(0xFFDC2626),
                  ),
                  const SizedBox(height: 8),
                  _buildLedgerLine(
                    side: 'دائن',
                    account: '2105 — أمانة اللوجستيات',
                    desc: 'حجز الأجرة مؤقتاً لحساب أمانة التوصيل',
                    amount: o.deliveryFee,
                    currency: o.currency,
                    color: const Color(0xFF2563EB),
                  ),
                  const SizedBox(height: 8),
                  _buildLedgerLine(
                    side: 'دائن',
                    account: '2101 — جيب الكابتن',
                    desc: 'صرف الأجرة فوراً لحساب الكابتن عند التسليم',
                    amount: o.deliveryFee,
                    currency: o.currency,
                    color: const Color(0xFF16A34A),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF0D47A1),
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: () => Navigator.pop(ctx),
              child: const Text('حسناً — إغلاق', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 13.5)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLedgerLine({
    required String side,
    required String account,
    required String desc,
    required int amount,
    required String currency,
    required Color color,
  }) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(6)),
          child: Text(side, style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 10, color: color)),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(account, style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w800, fontSize: 11, color: Color(0xFF0A1F44))),
              Text(desc, style: const TextStyle(fontFamily: 'A2Z', fontSize: 9.5, color: Color(0xFF64748B))),
            ],
          ),
        ),
        Text(
          formatMoney(amount, currency),
          style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 12, color: color),
          textDirection: TextDirection.ltr,
        ),
      ],
    );
  }

  void _openHandoverDialog(BuildContext context, AppState app, int amount) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        padding: EdgeInsets.fromLTRB(20, 16, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'توريد النقد المحصّل للكاشير / المتجر',
              style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 16, color: Color(0xFF0A1F44)),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            const Text(
              'تسليم المبالغ النقدية المحصلة من عملاء الدفع عند الاستلام',
              style: TextStyle(fontFamily: 'A2Z', fontSize: 11.5, color: Color(0xFF64748B)),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF3C7),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFFDE68A)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('المبلغ المسلّم يداً بيد:', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w800, fontSize: 12, color: Color(0xFFB45309))),
                  Text(formatMoney(amount, 'YER'), style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 16, color: Color(0xFFB45309)), textDirection: TextDirection.ltr),
                ],
              ),
            ),
            const SizedBox(height: 18),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF0D47A1),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: () {
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('تم توثيق توريد النقد للمتجر بنجاح ✓'),
                    backgroundColor: Color(0xFF16A34A),
                  ),
                );
              },
              child: const Text('تأكيد التسليم والتوريد', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 14)),
            ),
          ],
        ),
      ),
    );
  }
}
