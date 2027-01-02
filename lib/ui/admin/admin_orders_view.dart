// ============================================================
// A2Z HORIZON — طلبات المنصة وبرج المراقبة اللوجستي
// مطابقة كاملة 1:1 مع Next.js (admin-orders.tsx)
// جدول احترافي + فلاتر حالة + بحث ذكي + ورقة تفاصيل + إسناد السائق
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/debounce.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/api/admin_gov_api.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';
import '../design/a2z_feedback.dart';
import '../common/sheets.dart';

/// طلبات المنصة من الخادم مباشرة: GET /admin/orders (حتى 200)
/// ثم تحويلها لنموذج العرض نفسه — الأرقام والعملاء من الخادم فقط.
Future<List<AdminOrderListItem>> _fetchServerOrders() async {
  final res = await AdminGovApi.instance.orders(status: 'ALL', take: 200);
  final rows = serverRows(res['orders']);
  return rows.asMap().entries.map((entry) {
    final o = entry.value;
    final store = serverMap(o['store']);
    final customer = serverMap(o['customer']);
    final driver = serverMap(o['driver']);
    final items = serverRows(o['items']);
    return AdminOrderListItem(
      id: entry.key,
      orderNumber: serverText(o, 'orderNumber'),
      status: serverText(o, 'status'),
      subtotal: ((double.tryParse(serverTextOf(o['subtotal'])) ?? 0) * 100).round(),
      deliveryFee: ((double.tryParse(serverTextOf(o['deliveryFee'])) ?? 0) * 100).round(),
      total: ((double.tryParse(serverTextOf(o['total'])) ?? 0) * 100).round(),
      currency: serverText(o, 'currency'),
      address: serverText(o, 'address'),
      createdAt: serverDate(o['createdAt']),
      deliveredAt: o['deliveredAt'] == null ? null : serverDate(o['deliveredAt']),
      deliveryPin: '',
      storeName: store == null ? '—' : serverText(store, 'name'),
      storeCity: store == null ? '' : serverText(store, 'city'),
      storeCategory: store == null ? '' : serverText(store, 'activityType'),
      customerName: customer == null ? 'عميل' : serverText(customer, 'fullName'),
      customerPhone: customer == null ? '' : serverText(customer, 'phone'),
      customerId: 0,
      storeId: 0,
      riderId: null,
      driverName: driver == null ? null : serverText(driver, 'fullName'),
      driverPhone: null,
      itemsCount: serverInt(o['itemsCount']),
      items: items
          .asMap()
          .entries
          .map((it) => OrderItem(
                id: it.key,
                orderId: entry.key,
                productId: 0,
                name: serverText(it.value, 'productName'),
                price: ((double.tryParse(serverTextOf(it.value['unitPrice'])) ?? 0) * 100).round(),
                qty: serverInt(it.value['quantity']),
                serverLineTotal: ((double.tryParse(serverTextOf(it.value['lineTotal'])) ?? 0) * 100).round(),
              ))
          .toList(),
    );
  }).toList();
}


class AdminOrdersView extends StatefulWidget {
  const AdminOrdersView({super.key});

  @override
  State<AdminOrdersView> createState() => _AdminOrdersViewState();
}

class _AdminOrdersViewState extends State<AdminOrdersView> {
  String _selectedStatus = 'ALL';
  String _searchQuery = '';

  /// v16.46.3 (PERF-ROLES): مراوغة ٣٥٠ مللي ثانية على البحث — كان كل حرف
  /// يعيد تصفية كل الطلبات ويعيد بناء القائمة؛ الآن آخر حرف فقط يفلّر.
  final Debouncer _d = Debouncer();
  final TextEditingController _searchCtrl = TextEditingController();

  /// استعلام «طلبات السوق التفصيلي» (كل الطلبات) يُنشأ مرة عند التركيب ويعاد
  /// فقط عند التحديث/السحب/بعد إسناد — كان FutureBuilder في build يعيد
  /// الاستعلام مع كل notify (كل ٢٥ ث) ومع كل حرف بحث (setState).
  // merge(v16.53.1): المستقبل المحفوظ من فرعنا يُغذى الآن بمسار main الخادمي
  // (GET /admin/orders — بيانات الخادم فقط) مع سقوط احتياطي على قاعدة الجهاز
  // عند غياب الخادم/انقطاع الاتصال كي لا تُفرَّغ الشاشة في الوضع المحلي
  late Future<List<AdminOrderListItem>> _ordersFuture = _loadOrders();

  Future<List<AdminOrderListItem>> _loadOrders() async {
    final app = context.read<AppState>();
    if (app.hasServerSession && app.serverOnline) {
      try {
        return await _fetchServerOrders();
      } catch (_) {
        // الخادم غير متاح الآن → قاعدة الجهاز (المرآة المحلية)
      }
    }
    return app.repo.adminOrdersDetailed(status: 'ALL');
  }

  Future<void> _reload() async {
    final Future<List<AdminOrderListItem>> next = _loadOrders();
    setState(() => _ordersFuture = next);
    try {
      await next;
    } catch (_) {}
  }

  @override
  void dispose() {
    _d.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // v16.46.3 (PERF-ROLES): app يُقرأ بلا مشاهدة — الشاشة تعتمد على استعلامها
    // المحفوظ لا على كل خانات الحالة.
    final app = context.read<AppState>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('طلبات السوق وبرج المراقبة', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
        // v15.4.2: وراثة الثيم المركزي — كانت بيضاء صلبة فتختفي نصوص الوضع الليلي
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'تحديث',
            onPressed: _reload,
          ),
        ],
      ),
      body: FutureBuilder<List<AdminOrderListItem>>(
        future: _ordersFuture,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
            // هيكل تحميل يشبه بنية الشاشة (إحصاءات + بطاقات) بدل دوّار
            return ListView(
              padding: const EdgeInsets.all(16),
              children: const <Widget>[
                A2ZSkeleton(height: 64, radius: 16),
                SizedBox(height: 12),
                A2ZSkeleton(height: 64, radius: 16),
                SizedBox(height: 16),
                A2ZSkeletonList(count: 4),
              ],
            );
          }
          final allOrders = snap.data ?? [];

          // حساب الإحصاءات الحية (stats)
          final today = DateTime.now();
          final todayStart = DateTime(today.year, today.month, today.day);

          int todayCount = 0;
          int activeCount = 0;
          int deliveredCount = 0;

          for (final o in allOrders) {
            final dt = DateTime.tryParse(o.createdAt);
            if (dt != null && dt.isAfter(todayStart)) todayCount++;
            if (o.status == 'PENDING' || o.status == 'CONFIRMED' || o.status == 'IN_DELIVERY') activeCount++;
            if (o.status == 'DELIVERED') deliveredCount++;
          }

          // التصفية بحسب الحالة والبحث
          final q = _searchQuery.trim().toLowerCase();
          final filtered = allOrders.where((o) {
            if (_selectedStatus != 'ALL' && o.status != _selectedStatus) return false;
            if (q.isEmpty) return true;
            return o.orderNumber.toLowerCase().contains(q) ||
                o.customerName.toLowerCase().contains(q) ||
                o.customerPhone.contains(q) ||
                o.storeName.toLowerCase().contains(q);
          }).toList();

          // v16.46.3 (PERF-ROLES): CustomScrollView + SliverList.builder — كانت
          // ListView(children: filtered.map(…)) تبني كل بطاقات الطلبات مع كل
          // حرف بحث وكل تحديث؛ الآن يُبنى المرئي فقط.
          return RefreshIndicator(
            onRefresh: _reload,
            child: CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.all(16),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // 1) بطاقات الإحصاءات الأربع (MiniStats)
                        Row(
                          children: [
                            Expanded(
                              child: _buildMiniStat(
                                label: 'إجمالي الطلبات',
                                value: '${allOrders.length}',
                                icon: Icons.inventory_2_outlined,
                                context: context,
                                color: A2Z.primaryOf(context),
                                bg: A2Z.infoSoftOf(context),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _buildMiniStat(
                                label: 'طلبات اليوم',
                                value: '$todayCount',
                                icon: Icons.wb_sunny_outlined,
                                context: context,
                                color: A2Z.primaryOf(context),
                                bg: A2Z.primaryOf(context).withValues(alpha: 0.12),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: _buildMiniStat(
                                label: 'نشطة الآن',
                                value: '$activeCount',
                                icon: Icons.timer_outlined,
                                context: context,
                                color: A2Z.warnOf(context),
                                bg: A2Z.warnSoftOf(context),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _buildMiniStat(
                                label: 'تم تسليمها',
                                value: '$deliveredCount',
                                icon: Icons.check_circle_outline_rounded,
                                context: context,
                                color: A2Z.okOf(context),
                                bg: A2Z.okSoftOf(context),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),

                        // 2) شريط البحث وفلاتر الحالة
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: A2Z.surfaceOf(context), // QA: أبيض ثابت كان يكسر الوضع الليلي
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: A2Z.lineOf(context)),
                          ),
                          child: Column(
                            children: [
                              TextField(
                                controller: _searchCtrl,
                                onChanged: (v) {
                                  // المسح فوري — لا ينتظر فترة الهدوء
                                  if (v.trim().isEmpty) {
                                    _d.cancel();
                                    if (mounted) setState(() => _searchQuery = '');
                                    return;
                                  }
                                  _d(() {
                                    if (mounted) setState(() => _searchQuery = v);
                                  });
                                },
                                decoration: InputDecoration(
                                  hintText: 'بحث برقم الطلب أو اسم العميل أو هاتفه أو المتجر…',
                                  hintStyle: TextStyle(fontSize: 12, color: A2Z.ink3Of(context)),
                                  prefixIcon: Icon(Icons.search, size: 18, color: A2Z.ink3Of(context)),
                                  suffixIcon: _searchQuery.isNotEmpty
                                      ? IconButton(
                                          icon: const Icon(Icons.clear, size: 16),
                                          onPressed: () {
                                            _searchCtrl.clear();
                                            _d.cancel();
                                    setState(() => _searchQuery = '');
                                          },
                                        )
                                      : null,
                                  isDense: true,
                                  filled: true,
                                  fillColor: A2Z.softBgOf(context),
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                ),
                              ),
                              const SizedBox(height: 10),
                              // v16.45 QA: فلاتر الحالة كشرائح أفقية تستهلك العرض → قائمة منسدلة واحدة
                              // تحافظ على العدّادات الحية وعلى قيمة الفلتر نفسها
                              DropdownButtonFormField<String>(
                                key: ValueKey('orders-status-$_selectedStatus'),
                                initialValue: _selectedStatus,
                                isExpanded: true,
                                borderRadius: BorderRadius.circular(14),
                                decoration: InputDecoration(
                                  labelText: 'فلتر حالة الطلب',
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
                                      Expanded(child: Text('الكل (${allOrders.length})')),
                                    ]),
                                  ),
                                  DropdownMenuItem(
                                    value: 'PENDING',
                                    child: Row(children: [
                                      const Icon(Icons.schedule_rounded, size: 17),
                                      const SizedBox(width: 8),
                                      Expanded(child: Text('بانتظار التأكيد (${allOrders.where((o) => o.status == 'PENDING').length})')),
                                    ]),
                                  ),
                                  DropdownMenuItem(
                                    value: 'CONFIRMED',
                                    child: Row(children: [
                                      const Icon(Icons.check_circle_outline_rounded, size: 17),
                                      const SizedBox(width: 8),
                                      Expanded(child: Text('مؤكد (${allOrders.where((o) => o.status == 'CONFIRMED').length})')),
                                    ]),
                                  ),
                                  DropdownMenuItem(
                                    value: 'IN_DELIVERY',
                                    child: Row(children: [
                                      const Icon(Icons.local_shipping_outlined, size: 17),
                                      const SizedBox(width: 8),
                                      Expanded(child: Text('قيد التوصيل (${allOrders.where((o) => o.status == 'IN_DELIVERY').length})')),
                                    ]),
                                  ),
                                  DropdownMenuItem(
                                    value: 'DELIVERED',
                                    child: Row(children: [
                                      const Icon(Icons.task_alt_rounded, size: 17),
                                      const SizedBox(width: 8),
                                      Expanded(child: Text('تم التسليم (${allOrders.where((o) => o.status == 'DELIVERED').length})')),
                                    ]),
                                  ),
                                  DropdownMenuItem(
                                    value: 'CANCELLED',
                                    child: Row(children: [
                                      const Icon(Icons.cancel_outlined, size: 17),
                                      const SizedBox(width: 8),
                                      Expanded(child: Text('ملغي (${allOrders.where((o) => o.status == 'CANCELLED').length})')),
                                    ]),
                                  ),
                                ],
                                onChanged: (v) {
                                  if (v == null) return;
                                  setState(() => _selectedStatus = v);
                                },
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                      ],
                    ),
                  ),
                ),
              // 3) قائمة الطلبات أو الحالة الفارغة
              if (filtered.isEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Container(
                      padding: const EdgeInsets.all(32),
                      decoration: BoxDecoration(
                        color: A2Z.surfaceOf(context),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: A2Z.lineOf(context)),
                      ),
                      child: Column(
                        children: [
                          Icon(Icons.inventory_2_outlined, size: 40, color: A2Z.primaryOf(context)),
                          const SizedBox(height: 10),
                          Text('لا توجد طلبات مطابقة', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15, color: A2Z.inkOf(context))),
                          const SizedBox(height: 4),
                          Text('جرّب تغيير عبارة البحث أو اختيار تبويب فلتر آخر', style: TextStyle(fontSize: 12, color: A2Z.inkSoftOf(context))),
                        ],
                      ),
                    ),
                  ),
                )
              else ...[
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  sliver: SliverList.builder(
                    itemCount: filtered.length,
                    itemBuilder: (BuildContext context, int i) => _buildOrderCard(context, app, filtered[i]),
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      alignment: Alignment.center,
                      child: Text(
                        'عرض ${filtered.length} من أصل ${allOrders.length} طلب • للقراءة فقط',
                        style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context), fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                ),
              ],
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildMiniStat({
    required BuildContext context,
    required String label,
    required String value,
    required IconData icon,
    required Color color,
    required Color bg,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.2)),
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
                  // QA: لون الإحصاء بدل inkOf — الخلفية пастيلية ثابتة فتضيع في الوضع الليلي
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: color, fontFamily: 'monospace'),
                ),
              ],
            ),
          ),
          Icon(icon, size: 22, color: color),
        ],
      ),
    );
  }

  Widget _buildOrderCard(BuildContext context, AppState app, AdminOrderListItem order) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: A2Z.lineOf(context)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _showOrderDetailSheet(context, app, order),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: A2Z.inkOf(context),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      order.orderNumber,
                      style: TextStyle(color: A2Z.surfaceOf(context), fontWeight: FontWeight.w600, fontSize: 12, fontFamily: 'monospace'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${order.storeName} • ${order.storeCategory}',
                      style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: A2Z.inkOf(context)),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  _buildStatusBadge(order.status),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Icon(Icons.person_outline, size: 15, color: A2Z.inkSoftOf(context)),
                  const SizedBox(width: 4),
                  Text(order.customerName, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: A2Z.inkOf(context))),
                  const SizedBox(width: 6),
                  Text('(${order.customerPhone})', style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context), fontFamily: 'monospace')),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: A2Z.softBgOf(context),
                      borderRadius: BorderRadius.circular(6),
                    ),
          child: Text('${order.itemsCount} أصناف ', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: A2Z.inkSoftOf(context))),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Divider(height: 1, color: A2Z.softBgOf(context)),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Icon(Icons.moped_outlined, size: 15, color: A2Z.inkSoftOf(context)),
                      const SizedBox(width: 4),
                      Text(
                        order.driverName != null ? 'كابتن: ${order.driverName}' : 'لم يُعيّن كابتن بعد',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: order.driverName != null ? A2Z.inkOf(context) : A2Z.warnOf(context),
                        ),
                      ),
                    ],
                  ),
                  Text(
                    Money.fmt(order.total, withSymbol: true),
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: A2Z.primaryOf(context), fontFamily: 'monospace'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatusBadge(String status) {
    Color bg;
    Color fg;
    Color dot;
    String label;

    switch (status) {
      case 'PENDING':
        bg = A2Z.warnSoftOf(context);
        fg = A2Z.warnOf(context);
        dot = A2Z.warnOf(context);
        label = 'بانتظار التأكيد';
        break;
      case 'CONFIRMED':
        bg = A2Z.infoSoftOf(context);
        fg = A2Z.primaryOf(context);
        dot = A2Z.primaryOf(context);
        label = 'مؤكد';
        break;
      case 'IN_DELIVERY':
        bg = A2Z.infoSoftOf(context);
        fg = A2Z.infoOf(context);
        dot = A2Z.infoOf(context);
        label = 'قيد التوصيل';
        break;
      case 'DELIVERED':
        bg = A2Z.okSoftOf(context);
        fg = A2Z.okOf(context);
        dot = A2Z.okOf(context);
        label = 'تم التسليم';
        break;
      case 'CANCELLED':
        bg = A2Z.badSoftOf(context);
        fg = A2Z.destructiveOf(context);
        dot = A2Z.destructiveOf(context);
        label = 'ملغي';
        break;
      default:
        bg = A2Z.softBgOf(context);
        fg = A2Z.inkSoftOf(context);
        dot = A2Z.ink3Of(context);
        label = status;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20), border: Border.all(color: dot.withValues(alpha: 0.3))),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 6, height: 6, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
          const SizedBox(width: 5),
          Text(label, style: TextStyle(color: fg, fontWeight: FontWeight.w600, fontSize: 10)),
        ],
      ),
    );
  }

  void _showOrderDetailSheet(BuildContext context, AppState app, AdminOrderListItem order) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.85,
        maxChildSize: 0.95,
        minChildSize: 0.5,
        builder: (_, scroll) => Container(
          decoration: BoxDecoration(
            color: A2Z.surfaceOf(ctx),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: ListView(
            controller: scroll,
            padding: const EdgeInsets.all(20),
            children: [
              Center(
                child: Container(width: 40, height: 4, decoration: BoxDecoration(color: A2Z.lineOf(context), borderRadius: BorderRadius.circular(2))),
              ),
              const SizedBox(height: 16),
              // رأس ورقة الطلب
              Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: A2Z.infoSoftOf(context),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: A2Z.infoOf(context).withValues(alpha: 0.45)),
                    ),
                    child: Center(child: Icon(SectionHead.iconForEmoji('🏪'), size: 22, color: A2Z.primaryOf(context))),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${order.orderNumber} — ${order.storeName}', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15, color: A2Z.inkOf(ctx))),
                        const SizedBox(height: 2),
                        Text('${order.storeCategory} • ${order.storeCity} • ${Dates.fmtDate(order.createdAt)}', style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context))),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 20),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // الشارات والعملة
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _buildStatusBadge(order.status),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: A2Z.softBgOf(context),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: A2Z.lineOf(context)),
                    ),
                    child: Text('العملة: ${order.currency}', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 11, color: A2Z.inkOf(ctx))),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // بطاقتي العميل والكابتن
              Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: A2Z.softBgOf(context),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: A2Z.lineOf(context)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.person, size: 14, color: A2Z.inkSoftOf(context)),
                              SizedBox(width: 4),
                              Text('العميل', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: A2Z.inkSoftOf(context))),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(order.customerName, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5, color: A2Z.inkOf(ctx)), overflow: TextOverflow.ellipsis),
                          const SizedBox(height: 2),
                          Text(order.customerPhone, style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context), fontFamily: 'monospace')),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: A2Z.softBgOf(context),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: A2Z.lineOf(context)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.moped, size: 14, color: A2Z.inkSoftOf(context)),
                              SizedBox(width: 4),
                              Text('الكابتن', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: A2Z.inkSoftOf(context))),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(order.driverName ?? 'لم يُعيّن بعد', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5, color: order.driverName != null ? A2Z.inkOf(ctx) : A2Z.warnOf(context)), overflow: TextOverflow.ellipsis),
                          const SizedBox(height: 2),
                          // الخادم يحجب رمز التسليم المشفر — يُعرض رقم الكابتن فقط إن وُجد
                          Text(order.driverPhone ?? (order.driverName ?? 'بدون كابتن مسند'),
                              style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context), fontFamily: 'monospace')),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // العنوان إن وجد
              if (order.address.isNotEmpty)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: A2Z.softBgOf(context),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: A2Z.lineOf(context)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.location_on, size: 16, color: A2Z.primaryOf(context)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('عنوان التوصيل', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: A2Z.inkSoftOf(context))),
                            const SizedBox(height: 2),
                            Text(order.address, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: A2Z.inkOf(ctx))),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 14),

              // جدول الأصناف
       Text(' الأصناف (${order.items.length})', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: A2Z.inkOf(ctx))),
              SizedBox(height: 8),
              Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: A2Z.lineOf(context)),
                ),
                child: Column(
                  children: [
                    Container(
                      padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      color: A2Z.softBgOf(context),
                      child: Row(
                        children: [
                          Expanded(flex: 3, child: Text('الصنف', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: A2Z.inkSoftOf(context)))),
                          Expanded(child: Text('الكمية', textAlign: TextAlign.center, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: A2Z.inkSoftOf(context)))),
                          Expanded(flex: 2, child: Text('الإجمالي', textAlign: TextAlign.end, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: A2Z.inkSoftOf(context)))),
                        ],
                      ),
                    ),
                    Divider(height: 1, color: A2Z.lineOf(context)),
                    if (order.items.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text('${order.storeCategory} — طلب #${order.id}', style: TextStyle(fontSize: 12, color: A2Z.inkSoftOf(context))),
                      )
                    else
                      ...order.items.map((it) => Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            child: Row(
                              children: [
                                // merge(v16.53.1): إجمالي السطر الموثوق من الخادم (lineTotal) وعملة الطلب من main
                                // + أوزان خط فرعنا — عرض فقط لا يغيّر أي مبلغ محسوب
                                Expanded(flex: 3, child: Text(it.name, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: A2Z.inkOf(ctx)))),
                                Expanded(child: Text('×${it.qty}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, fontFamily: 'monospace'))),
                                Expanded(flex: 2, child: Text(Money.fmt(it.lineTotal, withSymbol: true, cur: order.currency), textAlign: TextAlign.end, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, fontFamily: 'monospace', color: A2Z.inkOf(ctx)))),
                              ],
                            ),
                          )),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // بطاقة المجاميع المالية
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: [A2Z.infoSoftOf(context), A2Z.okSoftOf(context)]),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: A2Z.infoOf(context).withValues(alpha: 0.35)),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('المجموع الفرعي', style: TextStyle(fontSize: 12, color: A2Z.inkSoftOf(context), fontWeight: FontWeight.w600)),
                        Text(Money.fmt(order.subtotal, withSymbol: true), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, fontFamily: 'monospace')),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('أجرة التوصيل (تُصرف للكابتن)', style: TextStyle(fontSize: 12, color: A2Z.inkSoftOf(context), fontWeight: FontWeight.w600)),
                        Text(Money.fmt(order.deliveryFee, withSymbol: true), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, fontFamily: 'monospace')),
                      ],
                    ),
                    Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Divider(height: 1, color: A2Z.infoOf(context))),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('الإجمالي المدفوع من جيب العميل', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: A2Z.inkOf(ctx))),
                        Text(Money.fmt(order.total, withSymbol: true), style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: A2Z.primaryOf(context), fontFamily: 'monospace')),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // زر إعادة إسناد السائق إن كان الطلب نشطاً
              if (order.status == 'PENDING' || order.status == 'CONFIRMED' || order.status == 'IN_DELIVERY')
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      side: BorderSide(color: A2Z.primaryOf(context)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: () {
                      Navigator.pop(ctx);
                      _showReassignDriverModal(context, app, order.id);
                    },
                    icon: Icon(Icons.swap_horiz, color: A2Z.primaryOf(context)),
          label: Text('إعادة إسناد السائق اللوجستي ', style: TextStyle(fontWeight: FontWeight.w600, color: A2Z.primaryOf(context))),
                  ),
                ),

              Center(
        child: Text(' قراءة فقط — القيد المحاسبي خالد في سجل التدقيق', style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context), fontWeight: FontWeight.w700)),
              ),
              const SizedBox(height: 12),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: A2Z.primary,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إغلاق', style: TextStyle(fontWeight: FontWeight.w600)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showReassignDriverModal(BuildContext context, AppState app, int orderId) {
    // v15.4.2: عقد الورقة الموحد — قائمة الكباتن تُمرر ولا تُقص
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => FutureBuilder<List<User>>(
        future: app.repo.riders(),
        builder: (ctx, snap) {
          final riders = snap.data ?? [];
          return A2ZSheetBody(
            scrollPaddingHorizontal: 20,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('اختيار كابتن بديل للطلب', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16), textAlign: TextAlign.center),
                const SizedBox(height: 12),
                if (riders.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(20),
                    child: Text('لا يوجد كباتن مسجلين بالنظام حالياً', textAlign: TextAlign.center),
                  )
                else
                  ...riders.map((r) => ListTile(
                        leading: Icon(SectionHead.iconForEmoji('🛵'), size: 22, color: A2Z.primaryOf(context)),
                        title: Text(r.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text(r.phone),
                        onTap: () async {
                          final res = await app.orders.adminReassignDriver(
                            adminId: app.me!.id,
                            orderId: orderId,
                            newRiderId: r.id,
                          );
                          if (!ctx.mounted) return;
                          Navigator.pop(ctx);
                          toast(context, res.message, error: !res.ok);
                          if (res.ok) {
                            app.bump();
                            _reload();
                          }
                        },
                      )),
              ],
            ),
          );
        },
      ),
    );
  }
}
