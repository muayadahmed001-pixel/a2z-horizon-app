// ============================================================
// A2Z HORIZON — طلبات المنصة وبرج المراقبة اللوجستي
// مطابقة كاملة 1:1 مع Next.js (admin-orders.tsx)
// جدول احترافي + فلاتر حالة + بحث ذكي + ورقة تفاصيل + إسناد السائق
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';
import '../common/sheets.dart';

class AdminOrdersView extends StatefulWidget {
  const AdminOrdersView({super.key});

  @override
  State<AdminOrdersView> createState() => _AdminOrdersViewState();
}

class _AdminOrdersViewState extends State<AdminOrdersView> {
  String _selectedStatus = 'ALL';
  String _searchQuery = '';
  final TextEditingController _searchCtrl = TextEditingController();

  static const _statusFilters = [
    {'id': 'ALL', 'label': 'الكل'},
    {'id': 'PENDING', 'label': 'بانتظار التأكيد'},
    {'id': 'CONFIRMED', 'label': 'مؤكد'},
    {'id': 'IN_DELIVERY', 'label': 'قيد التوصيل'},
    {'id': 'DELIVERED', 'label': 'تم التسليم'},
    {'id': 'CANCELLED', 'label': 'ملغي'},
  ];

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('طلبات السوق وبرج المراقبة', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
        // v15.4.2: وراثة الثيم المركزي — كانت بيضاء صلبة فتختفي نصوص الوضع الليلي
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'تحديث',
            onPressed: () => setState(() {}),
          ),
        ],
      ),
      body: FutureBuilder<List<AdminOrderListItem>>(
        future: app.repo.adminOrdersDetailed(status: 'ALL'),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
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

          return RefreshIndicator(
            onRefresh: () async => setState(() {}),
            child: ListView(
              padding: const EdgeInsets.all(16),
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
                        color: const Color(0xFF1976D2),
                        bg: const Color(0xFFE3F2FD),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildMiniStat(
                        label: 'طلبات اليوم',
                        value: '$todayCount',
                        icon: Icons.wb_sunny_outlined,
                        context: context,
                        color: const Color(0xFF7C3AED),
                        bg: const Color(0xFFF3E8FF),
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
                        color: const Color(0xFFD97706),
                        bg: const Color(0xFFFEF3C7),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildMiniStat(
                        label: 'تم تسليمها',
                        value: '$deliveredCount',
                        icon: Icons.check_circle_outline_rounded,
                        context: context,
                        color: const Color(0xFF10B981),
                        bg: const Color(0xFFD1FAE5),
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
                        onChanged: (v) => setState(() => _searchQuery = v),
                        decoration: InputDecoration(
                          hintText: 'بحث برقم الطلب أو اسم العميل أو هاتفه أو المتجر…',
                          hintStyle: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                          prefixIcon: const Icon(Icons.search, size: 18, color: Color(0xFF94A3B8)),
                          suffixIcon: _searchQuery.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.clear, size: 16),
                                  onPressed: () {
                                    _searchCtrl.clear();
                                    setState(() => _searchQuery = '');
                                  },
                                )
                              : null,
                          isDense: true,
                          filled: true,
                          fillColor: const Color(0xFFF8FAFC),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        ),
                      ),
                      const SizedBox(height: 10),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: _statusFilters.map((f) {
                            final id = f['id']!;
                            final label = f['label']!;
                            final isSel = _selectedStatus == id;
                            final count = id == 'ALL' ? allOrders.length : allOrders.where((o) => o.status == id).length;
                            return Padding(
                              padding: const EdgeInsets.only(left: 6),
                              child: ChoiceChip(
                                label: Text('$label ($count)'),
                                selected: isSel,
                                selectedColor: const Color(0xFF1976D2),
                                labelStyle: TextStyle(
                                  color: isSel ? Colors.white : A2Z.inkOf(context),
                                  fontWeight: FontWeight.w800,
                                  fontSize: 11,
                                ),
                                onSelected: (_) => setState(() => _selectedStatus = id),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // 3) قائمة الطلبات أو الحالة الفارغة
                if (filtered.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(32),
                    decoration: BoxDecoration(
                      color: A2Z.surfaceOf(context),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: A2Z.lineOf(context)),
                    ),
                    child: Column(
                      children: [
                        const Icon(Icons.inventory_2_outlined, size: 40, color: Color(0xFF1976D2)),
                        const SizedBox(height: 10),
                        Text('لا توجد طلبات مطابقة', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: A2Z.inkOf(context))),
                        const SizedBox(height: 4),
                        const Text('جرّب تغيير عبارة البحث أو اختيار تبويب فلتر آخر', style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                      ],
                    ),
                  )
                else ...[
                  ...filtered.map((order) => _buildOrderCard(context, app, order)),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    alignment: Alignment.center,
                    child: Text(
                      'عرض ${filtered.length} من أصل ${allOrders.length} طلب • للقراءة فقط',
                      style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8), fontWeight: FontWeight.w600),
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
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: color, fontFamily: 'monospace'),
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
        side: const BorderSide(color: Color(0xFFE2E8F0)),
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
                      color: const Color(0xFF0A1F44),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      order.orderNumber,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 12, fontFamily: 'monospace'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${order.storeName} • ${order.storeCategory}',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: A2Z.inkOf(context)),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  _buildStatusBadge(order.status),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  const Icon(Icons.person_outline, size: 15, color: Color(0xFF64748B)),
                  const SizedBox(width: 4),
                  Text(order.customerName, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: A2Z.inkOf(context))),
                  const SizedBox(width: 6),
                  Text('(${order.customerPhone})', style: const TextStyle(fontSize: 11, color: Color(0xFF64748B), fontFamily: 'monospace')),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(6),
                    ),
          child: Text('${order.itemsCount} أصناف ', style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Color(0xFF475569))),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Divider(height: 1, color: Color(0xFFF1F5F9)),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.moped_outlined, size: 15, color: Color(0xFF64748B)),
                      const SizedBox(width: 4),
                      Text(
                        order.driverName != null ? 'كابتن: ${order.driverName}' : 'لم يُعيّن كابتن بعد',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: order.driverName != null ? A2Z.inkOf(context) : const Color(0xFFD97706),
                        ),
                      ),
                    ],
                  ),
                  Text(
                    Money.fmt(order.total, withSymbol: true),
                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: Color(0xFF1976D2), fontFamily: 'monospace'),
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
        bg = const Color(0xFFFEF3C7);
        fg = const Color(0xFF92400E);
        dot = const Color(0xFFF59E0B);
        label = 'بانتظار التأكيد';
        break;
      case 'CONFIRMED':
        bg = const Color(0xFFDBEAFE);
        fg = const Color(0xFF1E40AF);
        dot = const Color(0xFF2563EB);
        label = 'مؤكد';
        break;
      case 'IN_DELIVERY':
        bg = const Color(0xFFE0F2FE);
        fg = const Color(0xFF0369A1);
        dot = const Color(0xFF0284C7);
        label = 'قيد التوصيل';
        break;
      case 'DELIVERED':
        bg = const Color(0xFFD1FAE5);
        fg = const Color(0xFF065F46);
        dot = const Color(0xFF10B981);
        label = 'تم التسليم';
        break;
      case 'CANCELLED':
        bg = const Color(0xFFFFE4E6);
        fg = const Color(0xFF9F1239);
        dot = const Color(0xFFF43F5E);
        label = 'ملغي';
        break;
      default:
        bg = const Color(0xFFF1F5F9);
        fg = const Color(0xFF475569);
        dot = const Color(0xFF94A3B8);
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
          Text(label, style: TextStyle(color: fg, fontWeight: FontWeight.w900, fontSize: 10)),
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
                child: Container(width: 40, height: 4, decoration: BoxDecoration(color: const Color(0xFFCBD5E1), borderRadius: BorderRadius.circular(2))),
              ),
              const SizedBox(height: 16),
              // رأس ورقة الطلب
              Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: const Color(0xFFE3F2FD),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFF90CAF9)),
                    ),
                    child: Center(child: Icon(SectionHead.iconForEmoji('🏪'), size: 22, color: A2Z.primaryOf(context))),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${order.orderNumber} — ${order.storeName}', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: A2Z.inkOf(ctx))),
                        const SizedBox(height: 2),
                        Text('${order.storeCategory} • ${order.storeCity} • ${Dates.fmtDate(order.createdAt)}', style: const TextStyle(fontSize: 11, color: Color(0xFF64748B))),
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
                      color: const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFCBD5E1)),
                    ),
                    child: Text('العملة: ${order.currency}', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 11, color: A2Z.inkOf(ctx))),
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
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(Icons.person, size: 14, color: Color(0xFF64748B)),
                              SizedBox(width: 4),
                              Text('العميل', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF64748B))),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(order.customerName, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5, color: A2Z.inkOf(ctx)), overflow: TextOverflow.ellipsis),
                          const SizedBox(height: 2),
                          Text(order.customerPhone, style: const TextStyle(fontSize: 11, color: Color(0xFF64748B), fontFamily: 'monospace')),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(Icons.moped, size: 14, color: Color(0xFF64748B)),
                              SizedBox(width: 4),
                              Text('الكابتن', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF64748B))),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(order.driverName ?? 'لم يُعيّن بعد', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5, color: order.driverName != null ? A2Z.inkOf(ctx) : const Color(0xFFD97706)), overflow: TextOverflow.ellipsis),
                          const SizedBox(height: 2),
                          Text(order.driverPhone ?? 'PIN: ${order.deliveryPin}', style: const TextStyle(fontSize: 11, color: Color(0xFF64748B), fontFamily: 'monospace')),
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
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.location_on, size: 16, color: Color(0xFF1976D2)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('عنوان التوصيل', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF64748B))),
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
       Text(' الأصناف (${order.items.length})', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.inkOf(ctx))),
              const SizedBox(height: 8),
              Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      color: const Color(0xFFF8FAFC),
                      child: Row(
                        children: const [
                          Expanded(flex: 3, child: Text('الصنف', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF64748B)))),
                          Expanded(child: Text('الكمية', textAlign: TextAlign.center, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF64748B)))),
                          Expanded(flex: 2, child: Text('الإجمالي', textAlign: TextAlign.end, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF64748B)))),
                        ],
                      ),
                    ),
                    const Divider(height: 1, color: Color(0xFFE2E8F0)),
                    if (order.items.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text('${order.storeCategory} — طلب #${order.id}', style: const TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                      )
                    else
                      ...order.items.map((it) => Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            child: Row(
                              children: [
                                Expanded(flex: 3, child: Text(it.name, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: A2Z.inkOf(ctx)))),
                                Expanded(child: Text('×${it.qty}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900, fontFamily: 'monospace'))),
                                Expanded(flex: 2, child: Text(Money.fmt(it.price * it.qty, withSymbol: true), textAlign: TextAlign.end, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, fontFamily: 'monospace', color: A2Z.inkOf(ctx)))),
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
                  gradient: const LinearGradient(colors: [Color(0xFFEBF5FF), Color(0xFFF0FDF4)]),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFBFDBFE)),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('المجموع الفرعي', style: TextStyle(fontSize: 12, color: Color(0xFF64748B), fontWeight: FontWeight.w600)),
                        Text(Money.fmt(order.subtotal, withSymbol: true), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, fontFamily: 'monospace')),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('أجرة التوصيل (تُصرف للكابتن)', style: TextStyle(fontSize: 12, color: Color(0xFF64748B), fontWeight: FontWeight.w600)),
                        Text(Money.fmt(order.deliveryFee, withSymbol: true), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, fontFamily: 'monospace')),
                      ],
                    ),
                    const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Divider(height: 1, color: Color(0xFF93C5FD))),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('الإجمالي المدفوع من جيب العميل', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: A2Z.inkOf(ctx))),
                        Text(Money.fmt(order.total, withSymbol: true), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Color(0xFF1976D2), fontFamily: 'monospace')),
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
                      side: const BorderSide(color: Color(0xFF1976D2)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: () {
                      Navigator.pop(ctx);
                      _showReassignDriverModal(context, app, order.id);
                    },
                    icon: const Icon(Icons.swap_horiz, color: Color(0xFF1976D2)),
          label: const Text('إعادة إسناد السائق اللوجستي ', style: TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF1976D2))),
                  ),
                ),

              const Center(
        child: Text(' قراءة فقط — القيد المحاسبي خالد في سجل التدقيق', style: TextStyle(fontSize: 11, color: Color(0xFF94A3B8), fontWeight: FontWeight.w700)),
              ),
              const SizedBox(height: 12),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: A2Z.primary,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إغلاق', style: TextStyle(fontWeight: FontWeight.w800)),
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
                const Text('اختيار كابتن بديل للطلب', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16), textAlign: TextAlign.center),
                const SizedBox(height: 12),
                if (riders.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(20),
                    child: Text('لا يوجد كباتن مسجلين بالنظام حالياً', textAlign: TextAlign.center),
                  )
                else
                  ...riders.map((r) => ListTile(
                        leading: Icon(SectionHead.iconForEmoji('🛵'), size: 22, color: A2Z.primaryOf(context)),
                        title: Text(r.name, style: const TextStyle(fontWeight: FontWeight.w800)),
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
                            setState(() {});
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
