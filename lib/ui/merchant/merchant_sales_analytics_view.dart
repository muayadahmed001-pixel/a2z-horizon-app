// ============================================================
// A2Z HORIZON — واجهة تحليلات وإحصائيات المبيعات والأرباح
// شاشة مستقلة مخصصة لزر "المبيعات" في لوحة إدارة التاجر
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';

class MerchantSalesAnalyticsView extends StatefulWidget {
  final int? initialStoreId;
  const MerchantSalesAnalyticsView({super.key, this.initialStoreId});

  @override
  State<MerchantSalesAnalyticsView> createState() => _MerchantSalesAnalyticsViewState();
}

class _MerchantSalesAnalyticsViewState extends State<MerchantSalesAnalyticsView> {
  int? _selectedStoreId;
  String _timeRange = 'today'; // 'today', 'week', 'month', 'all'
  Future<List<dynamic>>? _loadFuture;

  @override
  void initState() {
    super.initState();
    _selectedStoreId = widget.initialStoreId;
    _reload();
  }

  // إصلاح تدقيق الويب: الـFutureBuilder كان يبني Future.wait جديدًا مع كل
  // setState (فترة/فرع/تحديث) فتُلغى الرحلة السابقة ويبقى الدوّار ظاهرًا،
  // وأي استثناء لا يظهر إطلاقًا لغياب معالجة hasError — الآن الـfuture
  // مخزّن بمتغير ويعاد إنشاؤه صراحةً عند الطلب فقط، مع حالة خطأ واضحة.
  void _reload() {
    final app = context.read<AppState>();
    final me = app.me!;
    _loadFuture = Future.wait([
      app.repo.myStores(me.id),
      app.repo.ordersForMerchantUser(me.id, limit: 300),
      app.repo.allMerchantProducts(me.id),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: A2ZAppBar(
        title: 'إحصائيات وتحليلات المبيعات',
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () => setState(_reload),
            tooltip: 'تحديث البيانات',
          ),
        ],
      ),
      body: FutureBuilder<List<dynamic>>(
        future: _loadFuture,
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.error_outline_rounded, size: 48, color: Color(0xFFEF4444)),
                    const SizedBox(height: 12),
                    const Text('تعذر تحميل بيانات التحليلات', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    const SizedBox(height: 6),
                    Text('${snap.error}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: () => setState(_reload),
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('إعادة المحاولة'),
                    ),
                  ],
                ),
              ),
            );
          }
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final stores = snap.data![0] as List<Store>;
          final allOrders = snap.data![1] as List<Order>;
          final products = snap.data![2] as List<Product>;

          // تصفية حسب الفرع
          final branchOrders = _selectedStoreId != null
              ? allOrders.where((o) => o.storeId == _selectedStoreId).toList()
              : allOrders;

          // تصفية حسب الفترة الزمنية
          final now = DateTime.now();
          final startOfToday = DateTime(now.year, now.month, now.day);
          final startOfWeek = now.subtract(Duration(days: now.weekday % 7));
          final startOfMonth = DateTime(now.year, now.month, 1);

          final filteredOrders = branchOrders.where((o) {
            final dt = DateTime.tryParse(o.createdAt);
            if (dt == null) return false;
            if (o.status == OrderStatus.cancelled) return false;

            if (_timeRange == 'today') return dt.isAfter(startOfToday);
            if (_timeRange == 'week') return dt.isAfter(startOfWeek);
            if (_timeRange == 'month') return dt.isAfter(startOfMonth);
            return true;
          }).toList();

          // الحسابات المالية
          final totalSales = filteredOrders.fold<int>(0, (sum, o) => sum + o.total);
          final completedOrders = filteredOrders.where((o) => o.status == OrderStatus.delivered).toList();
          final avgOrderValue = filteredOrders.isNotEmpty ? (totalSales ~/ filteredOrders.length) : 0;
          final totalCommission = filteredOrders.fold<int>(0, (sum, o) => sum + o.commission);
          final netRevenue = totalSales - totalCommission;

          // مبيعات الدفع الرقمي مقابل النقدي
          final walletSales = filteredOrders.where((o) => o.paymentMethod == 'WALLET').fold<int>(0, (sum, o) => sum + o.total);
          final cashSales = filteredOrders.where((o) => o.paymentMethod == 'CASH').fold<int>(0, (sum, o) => sum + o.total);

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // 1. محدد الفرع والفترة الزمنية
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: A2Z.surfaceOf(context),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (stores.length > 1) ...[
                      Row(
                        children: [
                          const Icon(Icons.storefront_rounded, size: 18, color: A2Z.royalBlue),
                          const SizedBox(width: 8),
                          const Text('عرض بيانات الفرع:', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                          const Spacer(),
                          DropdownButton<int?>(
                            value: _selectedStoreId,
                            underline: const SizedBox(),
                            hint: const Text('كافة الفروع مجمعة'),
                            items: [
                              const DropdownMenuItem<int?>(value: null, child: Text('كافة الفروع والمركز')),
                              ...stores.map((s) => DropdownMenuItem<int?>(
                                    value: s.id,
                                    child: Text(s.name, style: const TextStyle(fontSize: 12.5)),
                                  )),
                            ],
                            onChanged: (id) => setState(() => _selectedStoreId = id),
                          ),
                        ],
                      ),
                      const Divider(height: 16),
                    ],
                    // أزرار الفترات
                    Row(
                      children: [
                        _buildTimeChip('today', 'اليوم'),
                        const SizedBox(width: 6),
                        _buildTimeChip('week', 'هذا الأسبوع'),
                        const SizedBox(width: 6),
                        _buildTimeChip('month', 'هذا الشهر'),
                        const SizedBox(width: 6),
                        _buildTimeChip('all', 'الكل'),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // 2. بطاقات مؤشرات الأداء الرئيسية (KPIs)
              Row(
                children: [
                  Expanded(
                    child: _buildMetricCard(
                      title: 'إجمالي المبيعات',
                      value: '${Money.fmt(totalSales)} ر.ي',
                      subtitle: '${filteredOrders.length} طلبات',
                      icon: Icons.monetization_on_rounded,
                      color: const Color(0xFF0D47A1),
                      bg: const Color(0xFFEFF6FF),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _buildMetricCard(
                      title: 'صافي الأرباح',
                      value: '${Money.fmt(netRevenue)} ر.ي',
                      subtitle: 'بعد خصم العمولة',
                      icon: Icons.account_balance_wallet_rounded,
                      color: const Color(0xFF16A34A),
                      bg: const Color(0xFFF0FDF4),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _buildMetricCard(
                      title: 'متوسط الفاتورة',
                      value: '${Money.fmt(avgOrderValue)} ر.ي',
                      subtitle: 'لكل عملية شراء',
                      icon: Icons.analytics_rounded,
                      color: const Color(0xFF7C3AED),
                      bg: const Color(0xFFF5F3FF),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _buildMetricCard(
                      title: 'الطلبات المسلّمة',
                      value: '${completedOrders.length}',
                      subtitle: 'تم تسليمها بنجاح',
                      icon: Icons.check_circle_rounded,
                      color: const Color(0xFF0284C7),
                      bg: const Color(0xFFF0F9FF),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // 3. تحليل طرق الدفع (محفظة رقمية vs نقدي)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: A2Z.surfaceOf(context),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.pie_chart_rounded, size: 18, color: A2Z.royalBlue),
                        SizedBox(width: 8),
                        Text('توزيع طرق الدفع', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: const Color(0xFFEFF6FF),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0xFFBFDBFE)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Row(
                                  children: [
                                    Icon(Icons.qr_code_2_rounded, size: 14, color: Color(0xFF1E40AF)),
                                    SizedBox(width: 4),
                                    Text('رقمي (المحفظة والأمانة)', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF1E40AF))),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${Money.fmt(walletSales)} ر.ي',
                                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: Color(0xFF0D47A1)),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFEF3C7),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0xFFFDE68A)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Row(
                                  children: [
                                    Icon(Icons.payments_outlined, size: 14, color: Color(0xFFB45309)),
                                    SizedBox(width: 4),
                                    Text('نقدي عند الاستلام', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFFB45309))),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${Money.fmt(cashSales)} ر.ي',
                                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: Color(0xFF92400E)),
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
              const SizedBox(height: 20),

              // 4. الأصناف الأكثر مبيعاً
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: A2Z.surfaceOf(context),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.leaderboard_rounded, size: 18, color: A2Z.royalBlue),
                            SizedBox(width: 8),
                            Text('الأصناف الأعلى نشاطاً', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
                          ],
                        ),
                        Text('حسب المخزون والطلب', style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context))),
                      ],
                    ),
                    const Divider(height: 20),
                    if (products.isEmpty)
                      const Text('لا توجد منتجات مسجلة في المتجر')
                    else
                      ...products.take(5).map((p) => Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Row(
                              children: [
                                Container(
                                  width: 36,
                                  height: 36,
                                  decoration: BoxDecoration(color: const Color(0xFFEFF6FF), borderRadius: BorderRadius.circular(8)),
                                  alignment: Alignment.center,
                 child: Text(p.emoji.isNotEmpty ? p.emoji : '', style: const TextStyle(fontSize: 18)),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(p.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                                      Text('${p.category} • المخزون: ${p.stock}', style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context))),
                                    ],
                                  ),
                                ),
                                Text(
                                  '${Money.fmt(p.price)} ر.ي',
                                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: Color(0xFF0D47A1)),
                                ),
                              ],
                            ),
                          )),
                  ],
                ),
              ),
              const SizedBox(height: 20),
            ],
          );
        },
      ),
    );
  }

  Widget _buildTimeChip(String range, String label) {
    final active = _timeRange == range;
    return Expanded(
      // v16.29.1 (QA): شرائح الفترة بارتفاع ≥44 (كانت 37-39) + tooltip + ألوان من الثيم (الوضع الليلي)
      child: Tooltip(
        message: 'عرض مبيعات: $label',
        child: InkWell(
          onTap: () => setState(() => _timeRange = range),
          borderRadius: BorderRadius.circular(10),
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: active ? A2Z.royalBlue : A2Z.softBgOf(context),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: active ? A2Z.royalBlue : A2Z.lineOf(context)),
            ),
            alignment: Alignment.center,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: active ? FontWeight.w900 : FontWeight.w700,
                color: active ? Colors.white : A2Z.inkOf(context),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMetricCard({
    required String title,
    required String value,
    required String subtitle,
    required IconData icon,
    required Color color,
    required Color bg,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.02), blurRadius: 6, offset: const Offset(0, 2)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF64748B))),
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
                child: Icon(icon, color: color, size: 16),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(value, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: color)),
          const SizedBox(height: 2),
          Text(subtitle, style: const TextStyle(fontSize: 10.5, color: Color(0xFF94A3B8))),
        ],
      ),
    );
  }
}
