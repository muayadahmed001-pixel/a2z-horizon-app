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
  const RiderHistoryEarningsView({super.key});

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
      // شريط التطبيق الموحد (زر الثيم/تبديل البوابة كانا يختفيان في هذا التبويب)
      appBar: A2ZAppBar(
        title: 'أرباحي وسجل التوصيلات',
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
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
          // العهدة لكل متجر على حدة (التسوية في المحرك تُسجَّل لمتجر واحد)
          final collectedByStore = <int, int>{};
          final ordersByStore = <int, int>{};
          for (final o in cashDelivered) {
            collectedByStore[o.storeId] = (collectedByStore[o.storeId] ?? 0) + o.totalAmount;
            ordersByStore[o.storeId] = (ordersByStore[o.storeId] ?? 0) + 1;
          }
          for (final s in settlements) {
            final left = (collectedByStore[s.storeId] ?? 0) - s.cashAmount;
            collectedByStore[s.storeId] = left;
          }
          final pendingByStore = <int, int>{
            for (final e in collectedByStore.entries)
              if (e.value > 0) e.key: e.value,
          };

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
                              color: A2Z.okSoftOf(context),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: A2Z.okOf(context).withValues(alpha: 0.40)),
                            ),
                            alignment: Alignment.center,
                            child: Icon(Icons.payments_rounded, color: A2Z.okOf(context), size: 24),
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
                        color: A2Z.infoSoftOf(context),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '${delivered.length} توصيلة',
                        style: TextStyle(
                          fontFamily: 'A2Z',
                          fontWeight: FontWeight.w900,
                          fontSize: 11,
                          color: A2Z.primaryOf(context),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // v16.46.1: قيود أجور التوصيل الدفترية من الخادم — رقم قيد
                // الأجرة الحقيقي (2105) لكل تسليم كما في دفاتر الأنظمة العالمية؛
                // يختفي تلقائياً في الوضع المحلي بلا خادم
                _ServerFeeEntriesCard(),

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
                        color: A2Z.okOf(context).withValues(alpha: 0.25),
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
                            children: [
                              const Icon(Icons.bolt_rounded, color: A2Z.gold, size: 20), // v16.42: ذهب الهوية بدل كهرمان FDE047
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
                      Text(
                        'تُودع في جيبك تلقائياً وبشكل فوري لحظة تأكيد التسليم مع العميل.',
                        style: TextStyle(
                          fontFamily: 'A2Z',
                          color: Colors.white.withValues(alpha: 0.85),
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
                        color: A2Z.primaryOf(context),
                        bgColor: A2Z.infoSoftOf(context),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _buildSmallStatCard(
                        title: 'إجمالي الأرباح',
                        val: formatMoney(totalFees, 'YER'),
                        count: '${delivered.length} توصيلة',
                        icon: Icons.account_balance_wallet_rounded,
                        color: A2Z.warnOf(context),
                        bgColor: A2Z.warnSoftOf(context),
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
                      color: cashInHand > 0 ? A2Z.warnOf(context).withValues(alpha: 0.45) : A2Z.lineOf(context),
                      width: cashInHand > 0 ? 1.6 : 1,
                    ),
                    boxShadow: A2Z.shadowCardOf(context),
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
                              color: cashInHand > 0 ? A2Z.warnSoftOf(context) : A2Z.okSoftOf(context),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            alignment: Alignment.center,
                            child: Icon(
                              Icons.price_check_rounded,
                              color: cashInHand > 0 ? A2Z.warnOf(context) : A2Z.okOf(context),
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'عهدة النقد المحصّل (الدفع عند الاستلام)',
                                  style: TextStyle(
                                    fontFamily: 'A2Z',
                                    fontWeight: FontWeight.w900,
                                    fontSize: 13.5,
                                    color: A2Z.inkOf(context),
                                  ),
                                ),
                                Text(
                                  cashInHand > 0
                                      ? 'مطلوب توريدها للكاشير / المتجر'
                                      : (cashDelivered.isEmpty ? 'لا توجد مبالغ نقدية محصلة لديك' : 'تمت تسوية وتوريد جميع المبالغ بالكامل ✓'),
                                  style: TextStyle(
                                    fontFamily: 'A2Z',
                                    fontSize: 11,
                                    color: cashInHand > 0 ? A2Z.warnOf(context) : A2Z.okOf(context),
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
                          Text(
                            'المبلغ المعلق بيدك:',
                            style: TextStyle(fontFamily: 'A2Z', fontSize: 12, color: A2Z.ink3Of(context)),
                          ),
                          Text(
                            formatMoney(cashInHand, 'YER'),
                            style: TextStyle(
                              fontFamily: 'A2Z',
                              fontWeight: FontWeight.w900,
                              fontSize: 17,
                              color: cashInHand > 0 ? A2Z.warnOf(context) : A2Z.okOf(context),
                            ),
                            textDirection: TextDirection.ltr,
                          ),
                        ],
                      ),
                      if (cashInHand > 0) ...[
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: A2Z.primaryOf(context),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          ),
                          onPressed: () => _openHandoverDialog(context, app, pendingByStore: pendingByStore, ordersByStore: ordersByStore),
                          icon: const Icon(Icons.handshake_outlined, size: 18),
                          label: const Text(
                            'تسجيل توريد النقد للمتجر',
                            style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 13),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // شريط تصفية التوصيلات — دورة 25 (مواصفة التوحيد): كان صف شرائح
                // أفقياً — قائمة منسدلة واحدة بعدادات حية.
                DropdownButtonFormField<String>(
                  key: ValueKey('rider-timefilter-$_timeFilter'),
                  initialValue: _timeFilter,
                  isExpanded: true,
                  borderRadius: BorderRadius.circular(14),
                  decoration: InputDecoration(
                    labelText: 'تصفية التوصيلات',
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
                        Expanded(child: Text('الكل (${delivered.length})')),
                      ]),
                    ),
                    DropdownMenuItem(
                      value: 'TODAY',
                      child: Row(children: [
                        const Icon(Icons.today_rounded, size: 17),
                        const SizedBox(width: 8),
                        Expanded(child: Text('اليوم (${todayOrders.length})')),
                      ]),
                    ),
                    DropdownMenuItem(
                      value: 'WEEK',
                      child: Row(children: [
                        const Icon(Icons.date_range_rounded, size: 17),
                        const SizedBox(width: 8),
                        Expanded(child: Text('هذا الأسبوع (${weekOrders.length})')),
                      ]),
                    ),
                  ],
                  onChanged: (v) {
                    if (v == null) return;
                    setState(() => _timeFilter = v);
                  },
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
                      style: TextStyle(fontFamily: 'A2Z', fontSize: 11, color: A2Z.ink3Of(context)),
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
        boxShadow: A2Z.shadowCardOf(context),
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
            style: TextStyle(
              fontFamily: 'A2Z',
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: A2Z.ink3Of(context),
            ),
          ),
        ],
      ),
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
                          color: A2Z.infoSoftOf(context),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        alignment: Alignment.center,
                        child: Icon(Icons.two_wheeler_rounded, color: A2Z.primaryOf(context), size: 20),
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
                        style: TextStyle(
                          fontFamily: 'A2Z',
                          fontWeight: FontWeight.w900,
                          fontSize: 14,
                          color: A2Z.okOf(context),
                        ),
                        textDirection: TextDirection.ltr,
                      ),
                      Text(
                        'أجرة التوصيل',
                        style: TextStyle(fontFamily: 'A2Z', fontSize: 10, color: A2Z.okOf(context), fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Divider(height: 1, color: A2Z.lineOf(context)),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'العنوان: ${o.deliveryAddress.isNotEmpty ? o.deliveryAddress : "صنعاء — تسليم مباشر"}',
                      style: TextStyle(fontFamily: 'A2Z', fontSize: 11, color: A2Z.inkSoftOf(context)),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                    decoration: BoxDecoration(
                      color: isCash ? A2Z.warnSoftOf(context) : A2Z.infoSoftOf(context),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      isCash ? 'نقدي عند التسليم' : 'دفع رقمي',
                      style: TextStyle(
                        fontFamily: 'A2Z',
                        fontWeight: FontWeight.w800,
                        fontSize: 9.5,
                        color: isCash ? A2Z.warnOf(context) : A2Z.primaryOf(context),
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
              KV('طريقة الدفع', o.isPrepaid ? 'دفع رقمي' : 'نقدي عند التسليم'),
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
  // التسوية في المحرك لكل متجر على حدة: كان كامل العهدة يُورَّد لمتجر أول طلب نقدي
  // ولو توزعت الطلبات على عدة متاجر — الآن يختار الكابتن المتجر بمبلغه المعلق الفعلي
  // ============================================================
  void _openHandoverDialog(BuildContext context, AppState app, {required Map<int, int> pendingByStore, required Map<int, int> ordersByStore}) {
    int? storeId = pendingByStore.keys.isEmpty ? null : pendingByStore.keys.first;
    bool handingOver = false;
    final names = <int, String>{};
    int orderCount = storeId == null ? 0 : (ordersByStore[storeId] ?? 0);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: A2Z.surfaceOf(context),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => A2ZSheetBody(
        title: 'توريد النقد المحصّل للكاشير / المتجر',
        subtitle: 'تسليم المبالغ النقدية المحصلة من عملاء الدفع عند الاستلام — يُسجّل تسوية ويُخصم من عهدتك',
        titleIcon: Icons.handshake_outlined,
        child: StatefulBuilder(
          builder: (ctx, setSheetState) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: A2Z.warnSoftOf(ctx),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: A2Z.warnOf(ctx).withValues(alpha: 0.35)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('المبلغ المسلّم يداً بيد:', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w800, fontSize: 12)),
                    Text(formatMoney(storeId == null ? 0 : (pendingByStore[storeId] ?? 0), 'YER'), style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 16), textDirection: TextDirection.ltr),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              if (storeId == null)
                Text('لا توجد عهدة نقدية معلقة لمتجر محدد — إن أورّدتَ هذه المبالغ سابقاً فلا شيء مطلوب منك', style: TextStyle(fontFamily: 'A2Z', fontSize: 12, color: A2Z.destructiveOf(ctx)))
              else
                FutureBuilder<List<Store>>(
                  future: Future.wait(pendingByStore.keys.map((id) => app.repo.store(id)).toList()),
                  builder: (ctx, snap) {
                    if (snap.hasData) {
                      for (final s in snap.data!) {
                        names[s.id] = s.name;
                      }
                    }
                    final pendingStores = pendingByStore.keys.toList();
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (pendingStores.length > 1)
                          DropdownButtonFormField<int>(
                            initialValue: storeId,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'المتجر المستلم للتوريد *',
                              prefixIcon: Icon(Icons.storefront_outlined),
                              border: OutlineInputBorder(),
                            ),
                            items: pendingStores
                                .map((id) => DropdownMenuItem(
                                      value: id,
                                      child: Text('${names[id] ?? 'متجر #$id'} — ${formatMoney(pendingByStore[id] ?? 0, 'YER')}', style: const TextStyle(fontSize: 12.5)),
                                    ))
                                .toList(),
                            onChanged: handingOver
                                ? null
                                : (v) => setSheetState(() {
                                      storeId = v;
                                      orderCount = ordersByStore[v ?? 0] ?? 0;
                                    }),
                          ),
                        if (pendingStores.length > 1) const SizedBox(height: 8),
                        Text(
                          'يشمل $orderCount طلباً نقدياً مسلّماً لـ «${names[storeId!] ?? 'متجر #$storeId'}» — سيُخصم ${formatMoney(pendingByStore[storeId ?? 0] ?? 0, 'YER')} من «المبلغ المعلق بيدك» ويُبلّغ المتجر.',
                          style: TextStyle(fontFamily: 'A2Z', fontSize: 11.5, color: A2Z.inkSoftOf(ctx), height: 1.5),
                        ),
                      ],
                    );
                  },
                ),
              const SizedBox(height: 18),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: A2Z.primary,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: handingOver || storeId == null
                    ? null
                    : () async {
                        final sid = storeId!;
                        final amount = pendingByStore[sid] ?? 0;
                        final count = ordersByStore[sid] ?? 1;
                        setSheetState(() => handingOver = true);
                        try {
                          final r = await app.orders.driverSettleCash(
                            driverId: app.me!.id,
                            storeId: sid,
                            amount: amount,
                            orderCount: count,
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
                          handingOver = false;
                        }
                      },
                child: Text(handingOver ? 'جارٍ تسجيل التوريد…' : 'تأكيد التسليم والتوريد', style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 14)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ==================== قيود أجور التوصيل من الخادم ====================
/// v16.46.1: آخر التوصيلات المسلَّمة على الخادم مع أرقام قيود الأجرة
/// الدفترية الحقيقية (2105) — إيصال مالي قابل للتدقيق لكل تسليم،
/// كما تعرضه أنظمة التوصيل العالمية لسائقيها. لا تظهر بلا خادم
class _ServerFeeEntriesCard extends StatefulWidget {
  const _ServerFeeEntriesCard();

  @override
  State<_ServerFeeEntriesCard> createState() => _ServerFeeEntriesCardState();
}

class _ServerFeeEntriesCardState extends State<_ServerFeeEntriesCard> {
  List<Map<String, dynamic>>? _orders;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final app = context.read<AppState>();
    final rows = await app.serverDriverHistory();
    if (!mounted) return;
    setState(() {
      _orders = rows;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const SizedBox.shrink();
    final rows = _orders;
    // الوضع المحلي أو لا توصيلات خادمية بعد — البطاقة تختفي بهدوء
    if (rows == null || rows.isEmpty) return const SizedBox.shrink();
    final withEntry = rows.where((o) => o['feeEntryNumber'] != null).take(5).toList();
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: A2Z.softBgOf(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: A2Z.okOf(context).withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.receipt_long_rounded, size: 18, color: A2Z.okOf(context)),
              const SizedBox(width: 8),
              Expanded(
                child: Text('قيود أجورك الدفترية (الخادم)', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.inkOf(context))),
              ),
              Text('${rows.length} تسليم', style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context))),
            ],
          ),
          const SizedBox(height: 8),
          ...withEntry.map((o) {
            final num = '${o['feeEntryNumber'] ?? ''}';
            final fee = Money.parseCur((o['deliveryFee'] ?? '0').toString(), cur: (o['currency'] ?? 'YER').toString());
            final storeName = o['store'] is Map ? ((o['store'] as Map)['name'] ?? '').toString() : '';
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  Text('قيد #$num', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: A2Z.okOf(context), fontFamily: 'A2Z')),
                  const SizedBox(width: 10),
                  Expanded(child: Text(storeName, style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context)), maxLines: 1, overflow: TextOverflow.ellipsis)),
                  Text(Money.fmt(fee, withSymbol: true), style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, color: A2Z.inkOf(context), fontFamily: 'A2Z')),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}
