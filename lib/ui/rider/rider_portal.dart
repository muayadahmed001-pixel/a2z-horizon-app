// ============================================================
// A2Z HORIZON — بوابة الكابتن: الرئيسية • الطابور • مهمتي • الأرباح
// (مطابقة driver-portal.tsx: طابور المهام + تسليم + أتعاب فورية)
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';
import '../notifications_screen.dart';
import '../common/geo_qr_views.dart';
import 'rider_history_earnings_view.dart';

class RiderPortal extends StatefulWidget {
  const RiderPortal({super.key});

  @override
  State<RiderPortal> createState() => _RiderPortalState();
}

class _RiderPortalState extends State<RiderPortal> {
  int tab = 0;

  @override
  Widget build(BuildContext context) {
    final tabs = [
      _RiderHome(onGoTab: (t) => setState(() => tab = t)),
      const _RiderQueue(),
      const _RiderActive(),
      const RiderHistoryEarningsView(),
      const _RiderProfile(),
    ];
    return Scaffold(
      body: SafeArea(child: IndexedStack(index: tab, children: tabs)),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'الرئيسية'),
          NavigationDestination(icon: Icon(Icons.view_agenda_outlined), selectedIcon: Icon(Icons.view_agenda), label: 'الطابور'),
          NavigationDestination(icon: Icon(Icons.delivery_dining_outlined), selectedIcon: Icon(Icons.delivery_dining), label: 'مهمتي'),
          NavigationDestination(icon: Icon(Icons.sports_score_outlined), selectedIcon: Icon(Icons.sports_score), label: 'الأرباح'),
          NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'حسابي'),
        ],
      ),
    );
  }
}

class _RiderHome extends StatelessWidget {
  final ValueChanged<int> onGoTab;
  const _RiderHome({required this.onGoTab});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final me = app.me!;
    return Scaffold(
      appBar: A2ZAppBar(title: 'لوحة الكابتن', actions: [
        IconButton(icon: Badge(isLabelVisible: app.unread > 0, label: Text('${app.unread}'), child: const Icon(Icons.notifications_none)), onPressed: () async {
          await Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationsScreen()));
          app.bump();
        }),
      ]),
      body: RefreshIndicator(
        onRefresh: () async => app.bump(),
        child: FutureBuilder<List<dynamic>>(
          future: Future.wait([app.repo.riderStats(me.id), app.repo.pockets(me.id)]),
          builder: (context, snap) {
            if (!snap.hasData) return const LoadingView();
            final stats = snap.data![0] as Map<String, int>;
            final pockets = snap.data![1] as List<Pocket>;
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(gradient: A2Z.brandGradient, borderRadius: BorderRadius.circular(20)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Row(children: [
                      Text(me.avatar, style: const TextStyle(fontSize: 30)),
                      const SizedBox(width: 10),
                      Expanded(child: Text('أهلاً ${me.name} 🛵', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16))),
                    ]),
                    const SizedBox(height: 14),
                    Text('أتعابك المودعة', style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 12)),
                    Text(Money.fmt(pockets.firstOrNull?.balance ?? 0, withSymbol: true), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 30, fontFamily: 'A2Z')),
                  ]),
                ),
                const SizedBox(height: 16),
                GridView.count(
                  crossAxisCount: 3,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 1.05,
                  children: [
                    StatTile(icon: '🏁', label: 'تسليمات', value: Money.fmtInt(stats['delivered'] ?? 0)),
                    StatTile(icon: '📅', label: 'تسليم اليوم', value: Money.fmtInt(stats['today'] ?? 0)),
                    StatTile(icon: '🏆', label: 'إجمالي الأتعاب', value: Money.fmt(stats['earned'] ?? 0, withSymbol: true), tone: A2Z.ok),
                  ],
                ),
                const SizedBox(height: 16),
                const SectionHead(icon: '⚡', title: 'إجراءات سريعة'),
                Row(children: [
                  Expanded(child: FilledButton.icon(onPressed: () => onGoTab(1), icon: const Icon(Icons.view_agenda), label: const Text('طابور المهام'))),
                  const SizedBox(width: 10),
                  Expanded(child: OutlinedButton.icon(onPressed: () => onGoTab(2), icon: const Icon(Icons.delivery_dining), label: const Text('مهمتي النشطة'))),
                ]),
              ],
            );
          },
        ),
      ),
    );
  }
}

// ==================== الطابور ====================
class _RiderQueue extends StatelessWidget {
  const _RiderQueue();

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return Scaffold(
      appBar: A2ZAppBar(title: 'طابور المهام'),
      body: RefreshIndicator(
        onRefresh: () async => app.bump(),
        child: FutureBuilder<List<Order>>(
          future: app.repo.queueForDrivers(),
          builder: (context, snap) {
            final queue = snap.data ?? [];
            if (queue.isEmpty) return const EmptyState(icon: '📋', title: 'لا مهام في الطابور', sub: 'الطلبات المؤكدة تظهر هنا — أسرع كابتن يقبل يحصل على المهمة');
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const SectionHead(icon: '📋', title: 'مهام جاهزة للقبول', sub: 'الطلبات المؤكدة تُسند تلقائياً إن كنت الكابتن الوحيد'),
                ...queue.map((o) => _TaskCard(o: o, mode: 'queue')),
              ],
            );
          },
        ),
      ),
    );
  }
}

// ==================== مهمتي النشطة ====================
class _RiderActive extends StatelessWidget {
  const _RiderActive();

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return Scaffold(
      appBar: A2ZAppBar(title: 'مهمتي النشطة'),
      body: RefreshIndicator(
        onRefresh: () async => app.bump(),
        child: FutureBuilder<List<Order>>(
          future: app.repo.orders(riderId: app.me!.id, statuses: [OrderStatus.inDelivery]),
          builder: (context, snap) {
            final active = snap.data ?? [];
            if (active.isEmpty) return const EmptyState(icon: '🛵', title: 'لا مهمة نشطة', sub: 'اقبل مهمة من الطابور لتظهر هنا وتتابعها حتى التسليم');
            return ListView(
              padding: const EdgeInsets.all(16),
              children: active.map((o) => _TaskCard(o: o, mode: 'deliver')).toList(),
            );
          },
        ),
      ),
    );
  }
}

class _TaskCard extends StatelessWidget {
  final Order o;
  final String mode; // queue / deliver
  const _TaskCard({required this.o, required this.mode});

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    return FutureBuilder<List<dynamic>>(
      future: Future.wait([app.repo.store(o.storeId), app.repo.user(o.customerId), app.repo.orderItems(o.id)]),
      builder: (context, snap) {
        final store = snap.hasData ? snap.data![0] as Store : null;
        final customer = snap.hasData ? snap.data![1] as User? : null;
        final items = snap.hasData ? snap.data![2] as List<OrderItem> : <OrderItem>[];

        final currentStage = o.stage;

        return Card(
          margin: const EdgeInsets.only(bottom: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: mode == 'deliver' ? A2Z.primary.withValues(alpha: 0.5) : Colors.transparent, width: 1.5),
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(color: A2Z.royalSoft, borderRadius: BorderRadius.circular(8)),
                  child: Text(o.code, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.primary, fontFamily: 'A2Z')),
                ),
                const Spacer(),
                StatusChip(
                  o.paymentMethod == 'WALLET' ? 'محفظة (مدفوع)' : 'نقداً عند الاستلام',
                  tone: o.paymentMethod == 'WALLET' ? 'ok' : 'warn',
                  small: true,
                ),
              ]),
              const SizedBox(height: 10),

              // مسار التوصيل (متجر -> عميل)
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: Colors.black12, borderRadius: BorderRadius.circular(12)),
                child: Column(children: [
                  Row(children: [
                    const Text('🏪', style: TextStyle(fontSize: 16)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('المتجر: ${store?.name ?? "…"}', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
                      ]),
                    ),
                    IconButton(
                      icon: const Icon(Icons.phone_in_talk, size: 18, color: A2Z.primary),
                      tooltip: 'اتصال بالمتجر',
                      onPressed: () => toast(context, 'جارٍ الاتصال بمتجر ${store?.name ?? ""}…'),
                    ),
                  ]),
                  const Divider(height: 12),
                  Row(children: [
                    const Text('📍', style: TextStyle(fontSize: 16)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('العميل: ${customer?.name ?? "…"}', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
                        Text(o.address, style: const TextStyle(fontSize: 11.5, color: A2Z.ink3), maxLines: 1, overflow: TextOverflow.ellipsis),
                      ]),
                    ),
                    IconButton(
                      icon: const Icon(Icons.phone, size: 18, color: A2Z.ok),
                      tooltip: 'اتصال بالعميل',
                      onPressed: () => toast(context, 'جارٍ الاتصال بالعميل ${customer?.name ?? ""} (${customer?.phone ?? ""})…'),
                    ),
                    IconButton(
                      icon: const Icon(Icons.map, size: 18, color: A2Z.primary),
                      tooltip: 'فتح الخريطة التفاعلية',
                      onPressed: () {
                        showModalBottomSheet(
                          context: context,
                          isScrollControlled: true,
                          shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
                          builder: (ctx) => Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text('خريطة مسار التوصيل — طلب #${o.id}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                                    IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(ctx)),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                A2ZDeliveryMapView(
                                  orderCode: 'ORD-${o.id}',
                                  customerAddress: o.address,
                                  storeName: store?.name,
                                ),
                                const SizedBox(height: 16),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ]),
                ]),
              ),

              const SizedBox(height: 8),
              Text(items.map((i) => '${i.name} ×${i.qty}').join(' • '), style: const TextStyle(fontSize: 11.5, color: A2Z.ink3)),
              if (o.note.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('📝 ملاحظة العميل: ${o.note}', style: const TextStyle(fontSize: 11.5, color: A2Z.warn)),
                ),

              if (mode == 'deliver') ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0D47A1).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF1976D2).withValues(alpha: 0.3)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.gps_fixed, color: A2Z.ok, size: 16),
                          const SizedBox(width: 6),
                          const Text('تتبع GPS المباشر للمسار 🛰️', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12, color: Color(0xFF1976D2))),
                          const Spacer(),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(color: A2Z.okSoft, borderRadius: BorderRadius.circular(6)),
                            child: const Text('حركة السير: سالكة 🟢', style: TextStyle(fontSize: 10, color: A2Z.ok, fontWeight: FontWeight.w800)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          Column(
                            children: const [
                              Text('المسافة المتبقية', style: TextStyle(fontSize: 10, color: A2Z.ink3)),
                              SizedBox(height: 2),
                              Text('2.3 كم 📍', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, fontFamily: 'A2Z')),
                            ],
                          ),
                          Container(width: 1, height: 26, color: A2Z.line),
                          Column(
                            children: const [
                              Text('الوقت التقديري للوصول', style: TextStyle(fontSize: 10, color: A2Z.ink3)),
                              SizedBox(height: 2),
                              Text('11 دقيقة ⏱️', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.primary, fontFamily: 'A2Z')),
                            ],
                          ),
                          Container(width: 1, height: 26, color: A2Z.line),
                          Column(
                            children: const [
                              Text('السرعة المقدرة', style: TextStyle(fontSize: 10, color: A2Z.ink3)),
                              SizedBox(height: 2),
                              Text('35 كم/س 🛵', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, fontFamily: 'A2Z')),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF25D366),
                          side: const BorderSide(color: Color(0xFF25D366)),
                          padding: const EdgeInsets.symmetric(vertical: 8),
                        ),
                        onPressed: () => toast(context, 'جارٍ فتح محادثة واتساب مع العميل (${customer?.phone ?? ""})… 💬'),
                        icon: const Icon(Icons.chat_bubble_outline, size: 16),
                        label: const Text('واتساب العميل', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: A2Z.destructive,
                          side: const BorderSide(color: A2Z.destructive),
                          padding: const EdgeInsets.symmetric(vertical: 8),
                        ),
                        onPressed: () => _showReportIssueDialog(context, app, o),
                        icon: const Icon(Icons.report_problem_outlined, size: 16),
                        label: const Text('إبلاغ عن مشكلة ⚠️', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                      ),
                    ),
                  ],
                ),
              ],

              const SizedBox(height: 8),
              Row(children: [
                Text('أتعابك الصافية: ${Money.fmt(o.deliveryFee, withSymbol: true)}',
                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5, color: A2Z.ok)),
                const Spacer(),
                Text(
                  o.paymentMethod == 'CASH' ? 'حصّل: ${Money.fmt(o.total + o.deliveryFee, withSymbol: true)}' : 'المبلغ محجوز بالأمانة',
                  style: const TextStyle(fontSize: 11, color: A2Z.inkSoft),
                ),
              ]),

              const SizedBox(height: 12),

              if (mode == 'queue')
                FilledButton.icon(
                  onPressed: () async {
                    final ok = await confirmMoney(
                      context,
                      title: 'قبول المهمة',
                      amountLine: '${o.code} — أتعاب ${Money.fmt(o.deliveryFee, withSymbol: true)}',
                      sub: 'تُصرف الأتعاب لمحفظتك فور تسجيل التسليم الصحيح',
                      confirmLabel: 'أقبل المهمة',
                    );
                    if (!ok || !context.mounted) return;
                    final r = await app.orders.driverAccept(riderId: app.me!.id, orderId: o.id);
                    if (!context.mounted) return;
                    toast(context, r.message, error: !r.ok);
                    if (r.ok) app.bump();
                  },
                  icon: const Icon(Icons.two_wheeler),
                  label: const Text('أقبل مهمة التوصيل', style: TextStyle(fontWeight: FontWeight.w800)),
                )
              else ...[
                // شريط مراحل التوصيل التفاعلي
                _buildStageIndicator(currentStage),
                const SizedBox(height: 10),
                _buildStageActionButton(context, app, o, currentStage, customer),
              ],
            ]),
          ),
        );
      },
    );
  }

  Widget _buildStageIndicator(String stage) {
    int activeStep = 0;
    if (stage == 'ARRIVED_STORE') activeStep = 1;
    if (stage == 'PICKED_UP') activeStep = 2;
    if (stage == 'HEADING_TO_CLIENT') activeStep = 3;
    if (stage == 'ARRIVED_CLIENT') activeStep = 4;
    if (stage == 'DELIVERED') activeStep = 5;

    final steps = ['متجه للمتجر', 'بالمتجر', 'استلمت', 'في الطريق', 'وصلت للعميل'];

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.04), borderRadius: BorderRadius.circular(10)),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: List.generate(steps.length, (i) {
          final isDone = i < activeStep;
          final isCurrent = i == activeStep;
          return Expanded(
            child: Column(
              children: [
                Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: isDone ? A2Z.ok : (isCurrent ? A2Z.primary : Colors.grey.shade700),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    isDone ? '✓' : '${i + 1}',
                    style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900, color: Colors.white),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  steps[i],
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: isCurrent ? FontWeight.w900 : FontWeight.w500,
                    color: isCurrent ? A2Z.primary : (isDone ? A2Z.ok : Colors.grey),
                  ),
                  textAlign: TextAlign.center,
                  maxLines: 1,
                ),
              ],
            ),
          );
        }),
      ),
    );
  }

  Widget _buildStageActionButton(BuildContext context, AppState app, Order o, String stage, User? customer) {
    if (stage == 'HEADING_TO_STORE' || stage == 'ACCEPTED') {
      return ElevatedButton.icon(
        style: ElevatedButton.styleFrom(backgroundColor: A2Z.primary, foregroundColor: Colors.white),
        onPressed: () async {
          final r = await app.orders.driverUpdateStage(riderId: app.me!.id, orderId: o.id, stage: 'ARRIVED_STORE');
          if (!context.mounted) return;
          toast(context, r.message, error: !r.ok);
          app.bump();
        },
        icon: const Icon(Icons.store),
        label: const Text('أنا الآن عند المتجر 🏪', style: TextStyle(fontWeight: FontWeight.w800)),
      );
    } else if (stage == 'ARRIVED_STORE') {
      return ElevatedButton.icon(
        style: ElevatedButton.styleFrom(backgroundColor: Colors.blueAccent, foregroundColor: Colors.white),
        onPressed: () async {
          final r = await app.orders.driverUpdateStage(riderId: app.me!.id, orderId: o.id, stage: 'PICKED_UP');
          if (!context.mounted) return;
          toast(context, r.message, error: !r.ok);
          app.bump();
        },
        icon: const Icon(Icons.inventory_2),
        label: const Text('استلمت الأصناف وجاهز للانطلاق 📦', style: TextStyle(fontWeight: FontWeight.w800)),
      );
    } else if (stage == 'PICKED_UP') {
      return ElevatedButton.icon(
        style: ElevatedButton.styleFrom(backgroundColor: A2Z.primary, foregroundColor: Colors.white),
        onPressed: () async {
          final r = await app.orders.driverUpdateStage(riderId: app.me!.id, orderId: o.id, stage: 'HEADING_TO_CLIENT');
          if (!context.mounted) return;
          toast(context, r.message, error: !r.ok);
          app.bump();
        },
        icon: const Icon(Icons.navigation),
        label: const Text('في طريقي إلى العميل 🛵', style: TextStyle(fontWeight: FontWeight.w800)),
      );
    } else if (stage == 'HEADING_TO_CLIENT') {
      return ElevatedButton.icon(
        style: ElevatedButton.styleFrom(backgroundColor: Colors.teal, foregroundColor: Colors.white),
        onPressed: () async {
          final r = await app.orders.driverUpdateStage(riderId: app.me!.id, orderId: o.id, stage: 'ARRIVED_CLIENT');
          if (!context.mounted) return;
          toast(context, r.message, error: !r.ok);
          app.bump();
        },
        icon: const Icon(Icons.pin_drop),
        label: const Text('وصلت لموقع العميل 📍', style: TextStyle(fontWeight: FontWeight.w800)),
      );
    } else {
      // ARRIVED_CLIENT -> التسليم برمز PIN
      return FilledButton.icon(
        style: FilledButton.styleFrom(backgroundColor: A2Z.ok, foregroundColor: Colors.white),
        onPressed: () => _showPinDeliveryDialog(context, app, o, customer),
        icon: const Icon(Icons.verified_user),
        label: const Text('تأكيد التسليم برمز PIN 🔐', style: TextStyle(fontWeight: FontWeight.w900)),
      );
    }
  }

  void _showPinDeliveryDialog(BuildContext context, AppState app, Order o, User? customer) {
    final pinCtrl = TextEditingController();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: Container(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('إثبات التسليم السري (PIN) 🔐', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17), textAlign: TextAlign.center),
              const SizedBox(height: 6),
              Text(
                'اطلب من العميل «${customer?.name ?? "العميل"}» رمز الـ PIN المكون من 4 أرقام من تطبيقه لتأكيد استلامه الفعلي',
                style: const TextStyle(fontSize: 12, color: A2Z.ink3, height: 1.6),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              if (o.paymentMethod == 'CASH')
                Container(
                  padding: const EdgeInsets.all(12),
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(color: A2Z.warnSoft, borderRadius: BorderRadius.circular(12)),
                  child: Row(children: [
                    const Icon(Icons.payments, color: A2Z.warn),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text('تأكد من استلام ${Money.fmt(o.total + o.deliveryFee, withSymbol: true)} نقداً أولاً!',
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: A2Z.warn)),
                    ),
                  ]),
                ),
              TextField(
                controller: pinCtrl,
                keyboardType: TextInputType.number,
                maxLength: 4,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, letterSpacing: 14, fontFamily: 'A2Z'),
                decoration: const InputDecoration(
                  labelText: 'رمز التسليم PIN (4 أرقام)',
                  counterText: '',
                  hintText: '••••',
                ),
              ),
              const SizedBox(height: 18),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: A2Z.ok),
                onPressed: () async {
                  if (pinCtrl.text.trim().length != 4) {
                    toast(ctx, 'أدخل الرمز المكون من 4 أرقام', error: true);
                    return;
                  }
                  final res = await app.orders.deliver(
                    riderId: app.me!.id,
                    orderId: o.id,
                    pin: pinCtrl.text.trim(),
                  );
                  if (!ctx.mounted) return;
                  Navigator.pop(ctx);
                  toast(context, res.message, error: !res.ok);
                  if (res.ok) {
                    app.bump();
                  }
                },
                child: const Text('تحقق وإنهاء الطلب وحصاد الأتعاب 💰', style: TextStyle(fontWeight: FontWeight.w800)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showReportIssueDialog(BuildContext context, AppState app, Order o) {
    final reasonCtrl = TextEditingController();
    final commonReasons = [
      'العميل لا يرد على الهاتف',
      'العنوان غير دقيق أو خارج نطاق التوصيل',
      'العميل طلب إلغاء الطلب عند الوصول',
      'عطل طارئ في مركبة التوصيل',
      'تأخر تسليم الأصناف من المتجر',
    ];
    String selectedReason = commonReasons.first;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: Container(
            padding: const EdgeInsets.all(22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('إبلاغ عن مشكلة تسليم ⚠️', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17), textAlign: TextAlign.center),
                const SizedBox(height: 6),
                Text('طلب رقم ${o.code}', style: const TextStyle(fontSize: 12, color: A2Z.ink3), textAlign: TextAlign.center),
                const SizedBox(height: 14),
                const Text('اختر سبب المشكلة:', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
                const SizedBox(height: 8),
                ...commonReasons.map((r) => ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        selectedReason == r ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                        color: selectedReason == r ? A2Z.destructive : A2Z.ink3,
                        size: 20,
                      ),
                      title: Text(r, style: const TextStyle(fontSize: 12.5)),
                      onTap: () => setDialogState(() => selectedReason = r),
                    )),
                const SizedBox(height: 8),
                TextField(
                  controller: reasonCtrl,
                  decoration: const InputDecoration(labelText: 'ملاحظات وتفاصيل إضافية (اختياري)'),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: A2Z.destructive),
                  onPressed: () async {
                    final finalReason = reasonCtrl.text.trim().isNotEmpty ? '$selectedReason — ${reasonCtrl.text.trim()}' : selectedReason;
                    final r = await app.orders.reportDeliveryIssue(riderId: app.me!.id, orderId: o.id, reason: finalReason);
                    if (!ctx.mounted) return;
                    Navigator.pop(ctx);
                    toast(context, r.message, error: !r.ok);
                    if (r.ok) app.bump();
                  },
                  child: const Text('إرسال البلاغ لغرفة العمليات ⚠️'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// Note: RiderEarnings migrated to dedicated RiderHistoryEarningsView (Screen 35)

// ==================== حساب الكابتن والإعدادات ====================
class _RiderProfile extends StatefulWidget {
  const _RiderProfile();

  @override
  State<_RiderProfile> createState() => _RiderProfileState();
}

class _RiderProfileState extends State<_RiderProfile> {
  bool _isOnline = true;
  String _vehicleType = 'دراجة نارية (Motorcycle)';

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final me = app.me!;

    return Scaffold(
      appBar: A2ZAppBar(
        title: 'حساب الكابتن',
        actions: [
          IconButton(
            icon: Badge(
              isLabelVisible: app.unread > 0,
              label: Text('${app.unread}'),
              child: const Icon(Icons.notifications_none),
            ),
            onPressed: () async {
              await Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationsScreen()));
              app.bump();
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // بطاقة الكابتن
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          color: const Color(0xFFE3F2FD),
                          shape: BoxShape.circle,
                          border: Border.all(color: const Color(0xFF1E88E5), width: 1.5),
                        ),
                        alignment: Alignment.center,
                        child: Text(me.avatar, style: const TextStyle(fontSize: 28)),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(me.name, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                            Text('${me.phone} • كابتن توصيل معتمد 🛵', style: const TextStyle(fontSize: 12, color: A2Z.ink3)),
                          ],
                        ),
                      ),
                      StatusChip(_isOnline ? 'متاح للطلب' : 'غير متاح', tone: _isOnline ? 'ok' : 'muted', small: true),
                    ],
                  ),
                  const Divider(height: 22),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('حالة الاستعداد لاستقبال طلبات التوصيل:', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
                      Switch(
                        value: _isOnline,
                        onChanged: (v) => setState(() => _isOnline = v),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          // بيانات المركبة والتسليم (Fleet Vehicle Selection)
          const SectionHead(icon: '🛵', title: 'بيانات أسطول التوصيل', sub: 'اختر مركبتك الحالية لنظام التوجيه'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('نوع مركبة التوصيل النشطة:', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ChoiceChip(
                        avatar: const Text('🛵'),
                        label: const Text('دراجة نارية'),
                        selected: _vehicleType.contains('دراجة نارية'),
                        onSelected: (s) => setState(() => _vehicleType = 'دراجة نارية (Motorcycle)'),
                      ),
                      ChoiceChip(
                        avatar: const Text('🚗'),
                        label: const Text('سيارة (عائلي/كبير)'),
                        selected: _vehicleType.contains('سيارة'),
                        onSelected: (s) => setState(() => _vehicleType = 'سيارة (Car)'),
                      ),
                      ChoiceChip(
                        avatar: const Text('🚲'),
                        label: const Text('دراجة هوائية'),
                        selected: _vehicleType.contains('دراجة هوائية'),
                        onSelected: (s) => setState(() => _vehicleType = 'دراجة هوائية (Bicycle)'),
                      ),
                      ChoiceChip(
                        avatar: const Text('⚡'),
                        label: const Text('سكوتر كهربائي'),
                        selected: _vehicleType.contains('سكوتر'),
                        onSelected: (s) => setState(() => _vehicleType = 'سكوتر كهربائي (E-Scooter)'),
                      ),
                    ],
                  ),
                  const Divider(height: 20),
                  KV('المركبة الحالية', _vehicleType),
                  const KV('رقم اللوحة', '7421 - صنعاء'),
                  const KV('نطاق التوصيل', 'أمانة العاصمة — محيط 15 كم'),
                  const KV('نظام التحقق', 'رمز سري PIN رباعي عند التسليم'),
                  const KV('أتعاب التوصيل', 'تُصرف فورياً إلى المحفظة عند كل تسليم'),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          // إحصائيات الأداء السريعة
          FutureBuilder<Map<String, int>>(
            future: app.repo.riderStats(me.id),
            builder: (ctx, snap) {
              final s = snap.data ?? {};
              return Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: A2Z.card,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: A2Z.line),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('🏁 المنجزة', style: TextStyle(fontSize: 11, color: A2Z.ink3)),
                          const SizedBox(height: 4),
                          Text('${s['delivered'] ?? 0} طلب', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, fontFamily: 'A2Z')),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: A2Z.card,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: A2Z.line),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('💰 إجمالي الأتعاب', style: TextStyle(fontSize: 11, color: A2Z.ink3)),
                          const SizedBox(height: 4),
                          Text(Money.fmt(s['earned'] ?? 0, withSymbol: true), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: A2Z.ok, fontFamily: 'A2Z')),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
          if (app.availablePortals.length > 1) ...[
            const Text('تبديل البوابة 🔄', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
            const SizedBox(height: 8),
            ...app.availablePortals.where((p) => p != 'driver').map((p) {
              final titles = {
                'client': 'محفظتي الشخصية 👤',
                'merchant': 'بوابة التاجر 🏪',
                'pos': 'نقطة البيع الكاشير ⚡',
                'admin': 'لوحة الإدارة العامة 🛡️',
              };
              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  title: Text(titles[p] ?? p, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5)),
                  trailing: const Icon(Icons.arrow_forward_ios, size: 14),
                  onTap: () => app.setPortal(p),
                ),
              );
            }),
            const SizedBox(height: 14),
          ],

          // زر تسجيل الخروج الصريح والبارز
          FilledButton.icon(
            onPressed: () async {
              final ok = await confirmMoney(
                context,
                title: 'تسجيل الخروج',
                amountLine: 'ستعود إلى شاشة تسجيل الدخول',
                confirmLabel: 'خروج',
                danger: true,
              );
              if (!ok || !context.mounted) return;
              await context.read<AppState>().logout();
            },
            style: FilledButton.styleFrom(
              backgroundColor: A2Z.destructive,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            icon: const Icon(Icons.logout),
            label: const Text('تسجيل الخروج من حساب الكابتن', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}

