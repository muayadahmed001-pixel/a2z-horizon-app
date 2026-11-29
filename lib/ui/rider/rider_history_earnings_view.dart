// ============================================================
// A2Z HORIZON — شاشة أرباح الكابتن وسجل التوصيلات والتسوية النقدية
// مطابقة دقيقة 1:1 لـ EarningsTab في Next.js (driver-portal.tsx)
// أرباح اليوم والأسبوع والإجمالي + عهدة النقد للتسوية مع المتجر + قيد الأجرة الدفتري
// ============================================================

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';
import '../common/sheets.dart';

class RiderHistoryEarningsView extends StatefulWidget {
  final VoidCallback? onBack;

  const RiderHistoryEarningsView({super.key, this.onBack});

  @override
  State<RiderHistoryEarningsView> createState() => _RiderHistoryEarningsViewState();
}

class _RiderHistoryEarningsViewState extends State<RiderHistoryEarningsView> {
  String _timeFilter = 'ALL'; // ALL, TODAY, WEEK
  bool _handingOver = false; // قفل الازدواج أثناء تسجيل توريد النقد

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
          'أرباحي وسجل التوصيلات',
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
          if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
            return const LoadingView();
          }
          if (snap.hasError) {
            return ErrorRetryCard(label: 'تعذر تحميل سجل التوصيلات والأرباح', onRetry: () => setState(() {}));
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
          final cashDelivered = delivered.where((o) => !o.isPrepaid).toList();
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
                // رأس القسم — النص داخل Expanded مع قصّ (كان يفيض Row على الشاشات الضيقة)
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Row(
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
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'أرباحي والتوصيلات',
                                  style: TextStyle(
                                    fontFamily: 'A2Z',
                                    fontWeight: FontWeight.w900,
                                    fontSize: 16,
                                    color: A2Z.inkOf(context),
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                Text(
                                  'مجاميع محسوبة من سجل توصيلاتك الفعلي — وتُصرف فوراً إلى جيبك',
                                  style: TextStyle(fontFamily: 'A2Z', fontSize: 11, color: A2Z.ink3Of(context)),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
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
                    color: A2Z.surfaceOf(context),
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
                                    color: Color(0xFF0F2038),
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
                          onPressed: () => _openHandoverDialog(context, app, amount: cashInHand, cashDelivered: cashDelivered),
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
                    Text(
                      'سجل التوصيلات المكتملة',
                      style: TextStyle(
                        fontFamily: 'A2Z',
                        fontWeight: FontWeight.w900,
                        fontSize: 15,
                        color: A2Z.inkOf(context),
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
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(18),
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
                title,
                style: TextStyle(
                  fontFamily: 'A2Z',
                  fontWeight: FontWeight.w800,
                  fontSize: 11.5,
                  color: A2Z.ink3Of(context),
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
      backgroundColor: A2Z.surfaceOf(context),
      side: BorderSide(color: sel ? const Color(0xFF0D47A1) : A2Z.lineOf(context)),
      onSelected: (_) => setState(() => _timeFilter = key),
    );
  }

  Widget _buildTripCard(BuildContext context, Order o) {
    final isCash = !o.isPrepaid;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: A2Z.lineOf(context)),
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
                            style: TextStyle(
                              fontFamily: 'A2Z',
                              fontWeight: FontWeight.w900,
                              fontSize: 13.5,
                              color: A2Z.inkOf(context),
                            ),
                          ),
                          Text(
                            Dates.fmtFull(o.createdAt),
                            style: TextStyle(fontFamily: 'A2Z', fontSize: 10.5, color: A2Z.ink3Of(context)),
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
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: A2Z.lineOf(context)),
      ),
      child: Column(
        children: [
          Icon(Icons.two_wheeler_outlined, size: 48, color: A2Z.ink3Of(context)),
          const SizedBox(height: 10),
          Text(
            'لا توجد توصيلات في هذه الفترة',
            style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 14.5, color: A2Z.inkOf(context)),
          ),
          const SizedBox(height: 4),
          Text(
            'ستظهر مهامك المكتملة بأتعابها وقيدها المالي هنا فور تسليمها.',
            textAlign: TextAlign.center,
            style: TextStyle(fontFamily: 'A2Z', fontSize: 11, color: A2Z.ink3Of(context)),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // ورقة تفاصيل المهمة — القيود الفعلية من journal_entries المرتبطة بالطلب
  // (بدل مقبض سحب مزدوج وسطور محاسبية مفبركة بخلفية بيضاء ثابتة)
  // ============================================================
  void _showTripLedgerSheet(BuildContext context, Order o) {
    final app = context.read<AppState>();
    final riderId = app.me!.id;
    final orderLabel = o.orderCode.isNotEmpty ? o.orderCode : '#ORD-${o.id}';
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: A2Z.surfaceOf(context),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => A2ZSheetBody(
          title: 'تفاصيل المهمة $orderLabel',
          subtitle: 'أجرة التوصيل ${formatMoney(o.deliveryFee, o.currency)} — القيود من سجل الدفتر الفعلي',
          titleIcon: Icons.receipt_long,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              KV('التاريخ', Dates.fmtFull(o.createdAt)),
              KV('العنوان', o.deliveryAddress.isNotEmpty ? o.deliveryAddress : 'صنعاء — تسليم مباشر'),
              KV('طريقة الدفع', o.isPrepaid ? 'دفع رقمي 💳' : 'نقدي عند التسليم 💵'),
              KV('إجمالي المبلغ', formatMoney(o.grandTotal, o.currency), bold: true),
              KV('أجرة التوصيل (أتعابك)', formatMoney(o.deliveryFee, o.currency), bold: true),
              const SizedBox(height: 14),
              Text('القيود المرتبطة بهذا الطلب:', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 12.5, color: A2Z.inkOf(context))),
              const SizedBox(height: 8),
              FutureBuilder<List<JournalEntry>>(
                future: app.repo.entries(actorId: riderId, limit: 300),
                builder: (ctx, snap) {
                  if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
                    return const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: LoadingView());
                  }
                  if (snap.hasError) {
                    return ErrorRetryCard(label: 'تعذر تحميل قيود الطلب', onRetry: () => setSheetState(() {}));
                  }
                  final rows = (snap.data ?? <JournalEntry>[]).where((e) => e.refType == 'ORDER' && e.refId == o.id).toList();
                  if (rows.isEmpty) {
                    return Text('لا توجد قيود محلية مسجّلة لهذه المهمة بعد', style: TextStyle(fontFamily: 'A2Z', fontSize: 12, color: A2Z.ink3Of(context)));
                  }
                  return Column(
                    children: [
                      for (final e in rows) _buildLedgerRow(context, e),
                    ],
                  );
                },
              ),
              const SizedBox(height: 16),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: A2Z.primary,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: () => Navigator.pop(ctx),
                child: const Text('حسناً — إغلاق', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 13.5)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// صف قيد حقيقي من سجل القيود (نوع العملية + الملاحظة + التاريخ + المبلغ)
  Widget _buildLedgerRow(BuildContext context, JournalEntry e) {
    final cs = Theme.of(context).colorScheme;
    final isPayout = e.opType == Ops.driverPayout;
    final color = isPayout ? A2Z.okOf(context) : cs.primary;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: A2Z.lineOf(context)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(6)),
            child: Text(Ops.labels[e.opType] ?? e.opType, style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 10, color: color)),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(e.note, style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w800, fontSize: 11.5, color: A2Z.inkOf(context))),
                Text(Dates.fmtFull(e.createdAt), style: TextStyle(fontFamily: 'A2Z', fontSize: 10, color: A2Z.ink3Of(context))),
              ],
            ),
          ),
          Text(
            formatMoney(e.amount, e.currency),
            style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 12, color: color),
            textDirection: TextDirection.ltr,
          ),
        ],
      ),
    );
  }

  // ============================================================
  // توريد النقد المحصّل للكاشير / المتجر — يُسجّل تسوية حقيقية (driver_settlements + قيد)
  // ============================================================
  void _openHandoverDialog(BuildContext context, AppState app, {required int amount, required List<Order> cashDelivered}) {
    // متجر أول طلب نقدي غير مسوّى — العهدة تُورَّد لمتجر واحد في كل عملية
    final storeId = cashDelivered.isNotEmpty ? cashDelivered.first.storeId : null;
    final orderCount = cashDelivered.length;
    final storeName = cashDelivered.isNotEmpty ? 'طلب #${cashDelivered.first.id}' : '';
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: A2Z.surfaceOf(context),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => A2ZSheetBody(
        title: 'توريد النقد المحصّل للكاشير / المتجر',
        subtitle: 'تسليم المبالغ النقدية المحصلة من عملاء الدفع عند الاستلام — يُسجّل تسوية ويُخصم من عهدتك',
        titleIcon: Icons.handshake_outlined,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: A2Z.warnSoftOf(context),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: A2Z.warnOf(context).withValues(alpha: 0.35)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('المبلغ المسلّم يداً بيد:', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w800, fontSize: 12)),
                  Text(formatMoney(amount, 'YER'), style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 16), textDirection: TextDirection.ltr),
                ],
              ),
            ),
            const SizedBox(height: 8),
            if (storeId == null)
              Text('لا يوجد طلب نقدي مرتبط بهذه العهدة', style: TextStyle(fontFamily: 'A2Z', fontSize: 12, color: A2Z.destructiveOf(context)))
            else
              Text(
                'يشمل $orderCount طلباً نقدياً مسلّما ($storeName) — سيُخصم المبلغ من «المبلغ المعلق بيدك» ويُبلّغ المتجر.',
                style: TextStyle(fontFamily: 'A2Z', fontSize: 11.5, color: A2Z.inkSoftOf(context)),
              ),
            const SizedBox(height: 18),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: A2Z.primary,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: _handingOver || storeId == null
                  ? null
                  : () async {
                      setState(() => _handingOver = true);
                      try {
                        final r = await app.orders.driverSettleCash(
                          driverId: app.me!.id,
                          storeId: storeId,
                          amount: amount,
                          orderCount: orderCount,
                          note: 'توريد نقد الدفع عند الاستلام من شاشة الأرباح',
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (!context.mounted) return;
                        toast(context, r.message, error: !r.ok);
                        if (r.ok) setState(() {}); // تحديث العهدة والتسويات فوراً
                      } catch (_) {
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (!context.mounted) return;
                        toast(context, 'تعذر تسجيل التوريد — حاول مرة أخرى', error: true);
                      } finally {
                        if (mounted) setState(() => _handingOver = false);
                      }
                    },
              child: Text(_handingOver ? 'جارٍ تسجيل التوريد…' : 'تأكيد التسليم والتوريد', style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 14)),
            ),
          ],
        ),
      ),
    );
  }
}
