// ============================================================
// A2Z HORIZON — بوابة الكابتن: الرئيسية • الطابور • مهمتي • الأرباح
// (مطابقة driver-portal.tsx: طابور المهام + تسليم + أتعاب فورية)
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/constants.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';
import '../common/premium.dart';
import '../notifications_screen.dart';
import '../common/geo_qr_views.dart';
import 'rider_history_earnings_view.dart';

class RiderPortal extends StatefulWidget {
  const RiderPortal({super.key});

  @override
  State<RiderPortal> createState() => _RiderPortalState();
}

/// فتح طلب اتصال هاتفي حقيقي عبر تطبيق الهاتف — برسالة عربية عند غياب الرقم أو تعذر الفتح
Future<void> launchPhoneCall(BuildContext context, String? phone) async {
  final digits = (phone ?? '').replaceAll(RegExp(r'\D'), '');
  if (digits.isEmpty) {
    toast(context, 'رقم الهاتف غير متاح', error: true);
    return;
  }
  try {
    final launched = await launchUrl(Uri(scheme: 'tel', path: digits), mode: LaunchMode.externalApplication);
    if (!launched && context.mounted) toast(context, 'لا يوجد تطبيق لفتح هذا الرابط', error: true);
  } catch (_) {
    if (context.mounted) toast(context, 'لا يوجد تطبيق لفتح هذا الرابط', error: true);
  }
}

/// فتح محادثة واتساب حقيقية مع الرقم (9 أرقام تبدأ بـ 7 → تُسبق بـ 967)
Future<void> launchWhatsApp(BuildContext context, String? phone, {String? message}) async {
  var digits = (phone ?? '').replaceAll(RegExp(r'\D'), '');
  if (digits.isEmpty) {
    toast(context, 'رقم الهاتف غير متاح', error: true);
    return;
  }
  if (digits.length == 9 && digits.startsWith('7')) digits = '967$digits';
  try {
    final uri = Uri.parse('https://wa.me/$digits${message == null ? '' : '?text=${Uri.encodeComponent(message)}'}');
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && context.mounted) toast(context, 'لا يوجد تطبيق لفتح هذا الرابط', error: true);
  } catch (_) {
    if (context.mounted) toast(context, 'لا يوجد تطبيق لفتح هذا الرابط', error: true);
  }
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
      // bottom: false — شريط التنقل السفلي يحمي الحافة بنفسه (تجنّب حشوة مزدوجة)
      body: SafeArea(bottom: false, child: IndexedStack(index: tab, children: tabs)),
      // v15.4: شريط التنقل الفاخر الموحد — متسق مع كل البوابات
      bottomNavigationBar: PremiumNavBar(
        currentIndex: tab,
        onTap: (i) => setState(() => tab = i),
        destinations: const [
          PremiumNavDestination(icon: Icons.home_outlined, activeIcon: Icons.home_rounded, label: 'الرئيسية'),
          PremiumNavDestination(icon: Icons.view_agenda_outlined, activeIcon: Icons.view_agenda_rounded, label: 'الطابور'),
          PremiumNavDestination(icon: Icons.delivery_dining_outlined, activeIcon: Icons.delivery_dining_rounded, label: 'مهمتي'),
          PremiumNavDestination(icon: Icons.sports_score_outlined, activeIcon: Icons.sports_score_rounded, label: 'الأرباح'),
          PremiumNavDestination(icon: Icons.person_outline_rounded, activeIcon: Icons.person_rounded, label: 'حسابي'),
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
        IconButton(
          icon: Badge(isLabelVisible: app.unread > 0, label: Text('${app.unread}'), child: const Icon(Icons.notifications_none)),
          tooltip: 'الإشعارات',
          onPressed: () async {
            await Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationsScreen()));
            app.bump();
          },
        ),
      ]),
      body: RefreshIndicator(
        onRefresh: () async => app.bump(),
        child: FutureBuilder<List<dynamic>>(
          future: Future.wait([app.repo.riderStats(me.id), app.repo.pockets(me.id)]),
          builder: (context, snap) {
            if (snap.connectionState == ConnectionState.waiting && !snap.hasData) return const LoadingView();
            if (snap.hasError) return ErrorRetryCard(label: 'تعذر تحميل لوحة الكابتن', onRetry: () => app.bump());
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
                    StatTile(icon: '🏆', label: 'إجمالي الأتعاب', value: Money.fmt(stats['earned'] ?? 0, withSymbol: true), tone: A2Z.okOf(context)),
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
            if (snap.connectionState == ConnectionState.waiting && !snap.hasData) return const LoadingView();
            if (snap.hasError) return ErrorRetryCard(label: 'تعذر تحميل طابور المهام', onRetry: () => app.bump());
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
            if (snap.connectionState == ConnectionState.waiting && !snap.hasData) return const LoadingView();
            if (snap.hasError) return ErrorRetryCard(label: 'تعذر تحميل المهمة النشطة', onRetry: () => app.bump());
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
                  o.isPrepaid ? 'محفظة (مدفوع)' : 'نقداً عند الاستلام',
                  tone: o.isPrepaid ? 'ok' : 'warn',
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
                      // هاتف المتجر = هاتف مالكه (نموذج Store بلا حقل هاتف)
                      onPressed: () async {
                        final owner = store == null ? null : await app.repo.userById(store.ownerId);
                        if (!context.mounted) return;
                        await launchPhoneCall(context, owner?.phone);
                      },
                    ),
                  ]),
                  const Divider(height: 12),
                  Row(children: [
                    const Text('📍', style: TextStyle(fontSize: 16)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('العميل: ${customer?.name ?? "…"}', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
                        Text(o.address, style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context)), maxLines: 1, overflow: TextOverflow.ellipsis),
                      ]),
                    ),
                    IconButton(
                      icon: Icon(Icons.phone, size: 18, color: A2Z.okOf(context)),
                      tooltip: 'اتصال بالعميل',
                      onPressed: () => launchPhoneCall(context, customer?.phone),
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
                                    IconButton(icon: const Icon(Icons.close), tooltip: 'إغلاق', onPressed: () => Navigator.pop(ctx)),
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
              Text(items.map((i) => '${i.name} ×${i.qty}').join(' • '), style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context))),
              if (o.note.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('📝 ملاحظة العميل: ${o.note}', style: TextStyle(fontSize: 11.5, color: A2Z.warnOf(context))),
                ),

              if (mode == 'deliver') ...[
                const SizedBox(height: 10),
                // بيانات التوصيل الحقيقية فقط (المتجر + العنوان + الأتعاب) — بلا قياسات GPS وهمية
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: A2Z.primary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: A2Z.primary.withValues(alpha: 0.3)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.route_outlined, color: A2Z.primary, size: 16),
                          SizedBox(width: 6),
                          Expanded(child: Text('بيانات التوصيل 📍', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12, color: A2Z.primary))),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          const Text('🏪', style: TextStyle(fontSize: 14)),
                          const SizedBox(width: 8),
                          Expanded(child: Text('من: ${store?.name ?? "…"}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700))),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          const Text('📍', style: TextStyle(fontSize: 14)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text('إلى: ${o.address}', style: TextStyle(fontSize: 12, color: A2Z.inkSoftOf(context)), maxLines: 2, overflow: TextOverflow.ellipsis),
                          ),
                        ],
                      ),
                      const Divider(height: 16),
                      Row(
                        children: [
                          const Text('أتعاب المهمة', style: TextStyle(fontSize: 11, color: Color(0xFF64748B))),
                          const Spacer(),
                          Text(Money.fmt(o.deliveryFee, withSymbol: true), style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.okOf(context), fontFamily: 'A2Z')),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text('المسار المباشر يتوفر عند تفعيل تحديد الموقع', style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context))),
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
                        onPressed: () => launchWhatsApp(context, customer?.phone, message: 'مرحباً ${customer?.name ?? ""}، معك كابتن توصيل A2Z بخصوص الطلب ${o.code} 🛵'),
                        icon: const Icon(Icons.chat_bubble_outline, size: 16),
                        label: const Text('واتساب العميل', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: A2Z.destructiveOf(context),
                          side: BorderSide(color: A2Z.destructiveOf(context)),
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
                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5, color: A2Z.okOf(context))),
                const Spacer(),
                Text(
                  !o.isPrepaid ? 'حصّل: ${Money.fmt(o.grandTotal, withSymbol: true)}' : 'المبلغ محجوز بالأمانة',
                  style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context)),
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
                _buildStageIndicator(context, currentStage),
                const SizedBox(height: 10),
                _buildStageActionButton(context, app, o, currentStage, customer),
              ],
            ]),
          ),
        );
      },
    );
  }

  Widget _buildStageIndicator(BuildContext context, String stage) {
    int activeStep = 0;
    if (stage == 'ARRIVED_STORE') activeStep = 1;
    if (stage == 'PICKED_UP') activeStep = 2;
    if (stage == 'HEADING_TO_CLIENT') activeStep = 3;
    if (stage == 'ARRIVED_CLIENT') activeStep = 4;
    if (stage == 'DELIVERED') activeStep = 5;

    final steps = ['متجه للمتجر', 'بالمتجر', 'استلمت', 'في الطريق', 'وصلت للعميل'];
    // ألوان سمة (كانت خلفة بيضاء 4% غير مرئية في الوضع الفاتح ونقاط رمادية ثابتة)
    final cs = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
      decoration: BoxDecoration(color: cs.surfaceContainerHighest, borderRadius: BorderRadius.circular(10)),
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
                    color: isDone ? A2Z.okOf(context) : (isCurrent ? cs.primary : cs.onSurfaceVariant),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    isDone ? '✓' : '${i + 1}',
                    style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900, color: Colors.white),
                  ),
                ),
                const SizedBox(height: 4),
                // FittedBox يمنع تجاوز النص في الشاشات الضيقة
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    steps[i],
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: isCurrent ? FontWeight.w900 : FontWeight.w500,
                      color: isCurrent ? cs.primary : (isDone ? A2Z.okOf(context) : cs.onSurfaceVariant),
                    ),
                    textAlign: TextAlign.center,
                    maxLines: 1,
                  ),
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
        style: FilledButton.styleFrom(backgroundColor: A2Z.okOf(context), foregroundColor: Colors.white),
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
                style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context), height: 1.6),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              if (!o.isPrepaid)
                Container(
                  padding: const EdgeInsets.all(12),
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(color: A2Z.warnSoftOf(context), borderRadius: BorderRadius.circular(12)),
                  child: Row(children: [
                    Icon(Icons.payments, color: A2Z.warnOf(context)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text('تأكد من استلام ${Money.fmt(o.grandTotal, withSymbol: true)} نقداً أولاً!',
                          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: A2Z.warnOf(context))),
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
                style: FilledButton.styleFrom(backgroundColor: A2Z.okOf(context)),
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
                Text('طلب رقم ${o.code}', style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context)), textAlign: TextAlign.center),
                const SizedBox(height: 14),
                const Text('اختر سبب المشكلة:', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
                const SizedBox(height: 8),
                ...commonReasons.map((r) => ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        selectedReason == r ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                        color: selectedReason == r ? A2Z.destructiveOf(context) : A2Z.ink3Of(context),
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
                  style: FilledButton.styleFrom(backgroundColor: A2Z.destructiveOf(context)),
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
  String _plate = '';
  String _range = '';

  @override
  void initState() {
    super.initState();
    _loadLocalSettings();
  }

  /// استرجاع الإعدادات المحفوظة (الاتصال / المركبة / اللوحة / النطاق) — كانت حالة محلية تُفقد عند الإغلاق
  Future<void> _loadLocalSettings() async {
    final app = context.read<AppState>();
    final id = app.me?.id;
    if (id == null) return;
    final repo = app.repo;
    final results = await Future.wait([
      repo.setting('rider_online_$id'),
      repo.setting('rider_vehicle_$id'),
      repo.setting('rider_plate_$id'),
      repo.setting('rider_range_$id'),
    ]);
    if (!mounted) return;
    setState(() {
      final online = results[0];
      final vehicle = results[1];
      final plate = results[2];
      final range = results[3];
      if (online != null) _isOnline = online == '1';
      if (vehicle != null && vehicle.isNotEmpty) _vehicleType = vehicle;
      if (plate != null) _plate = plate;
      if (range != null) _range = range;
    });
  }

  Future<void> _saveLocalSetting(String key, String value) async {
    final app = context.read<AppState>();
    final id = app.me?.id;
    if (id == null) return;
    try {
      await app.repo.saveSetting('rider_${key}_$id', value);
    } catch (_) {
      // حفظ محلي بأفضل جهد — لا نعطّل الواجهة
    }
  }

  void _setOnline(bool v) {
    setState(() => _isOnline = v);
    _saveLocalSetting('online', v ? '1' : '0');
  }

  void _setVehicle(String v) {
    setState(() => _vehicleType = v);
    _saveLocalSetting('vehicle', v);
  }

  /// تحرير رقم اللوحة ونطاق التوصيل (كانا نصين ثابتين «7421 - صنعاء» / «أمانة العاصمة — 15 كم»)
  void _editVehicleDetails() {
    final plateCtrl = TextEditingController(text: _plate);
    final rangeCtrl = TextEditingController(text: _range);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('بيانات المركبة'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: plateCtrl, autofocus: true, decoration: const InputDecoration(labelText: 'رقم اللوحة (مثال: 7421 - صنعاء)', prefixIcon: Icon(Icons.pin_outlined))),
            const SizedBox(height: 10),
            TextField(controller: rangeCtrl, decoration: const InputDecoration(labelText: 'نطاق التوصيل (مثال: أمانة العاصمة — 15 كم)', prefixIcon: Icon(Icons.map_outlined))),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              setState(() {
                _plate = plateCtrl.text.trim();
                _range = rangeCtrl.text.trim();
              });
              _saveLocalSetting('plate', _plate);
              _saveLocalSetting('range', _range);
              toast(context, 'تم حفظ بيانات المركبة');
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
  }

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
            tooltip: 'الإشعارات',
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
                            Text('${me.phone} • كابتن توصيل معتمد 🛵', style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context))),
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
                        onChanged: _setOnline,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          // بيانات المركبة والتسليم (Fleet Vehicle Selection)
          const SectionHead(icon: '🛵', title: 'بيانات أسطول التوصيل', sub: 'اختر مركبتك الحالية لنظام التوجيه — تُحفظ محلياً'),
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
                        onSelected: (s) => _setVehicle('دراجة نارية (Motorcycle)'),
                      ),
                      ChoiceChip(
                        avatar: const Text('🚗'),
                        label: const Text('سيارة (عائلي/كبير)'),
                        selected: _vehicleType.contains('سيارة'),
                        onSelected: (s) => _setVehicle('سيارة (Car)'),
                      ),
                      ChoiceChip(
                        avatar: const Text('🚲'),
                        label: const Text('دراجة هوائية'),
                        selected: _vehicleType.contains('دراجة هوائية'),
                        onSelected: (s) => _setVehicle('دراجة هوائية (Bicycle)'),
                      ),
                      ChoiceChip(
                        avatar: const Text('⚡'),
                        label: const Text('سكوتر كهربائي'),
                        selected: _vehicleType.contains('سكوتر'),
                        onSelected: (s) => _setVehicle('سكوتر كهربائي (E-Scooter)'),
                      ),
                    ],
                  ),
                  const Divider(height: 20),
                  Row(
                    children: [
                      const Expanded(child: Text('اللوحة ونطاق التوصيل:', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5))),
                      TextButton.icon(
                        style: TextButton.styleFrom(visualDensity: VisualDensity.compact, foregroundColor: A2Z.primary),
                        onPressed: _editVehicleDetails,
                        icon: const Icon(Icons.edit_outlined, size: 16),
                        label: const Text('تعديل'),
                      ),
                    ],
                  ),
                  KV('المركبة الحالية', _vehicleType),
                  KV('رقم اللوحة', _plate.isEmpty ? 'غير محدد — اضغط تعديل' : _plate),
                  KV('نطاق التوصيل', _range.isEmpty ? 'غير محدد — اضغط تعديل' : _range),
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
                        color: A2Z.surfaceOf(context),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: A2Z.lineOf(context)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('🏁 المنجزة', style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context))),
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
                        color: A2Z.surfaceOf(context),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: A2Z.lineOf(context)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('💰 إجمالي الأتعاب', style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context))),
                          const SizedBox(height: 4),
                          Text(Money.fmt(s['earned'] ?? 0, withSymbol: true), style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: A2Z.okOf(context), fontFamily: 'A2Z')),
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
              backgroundColor: A2Z.destructiveOf(context),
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

