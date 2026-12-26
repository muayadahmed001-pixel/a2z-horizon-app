// ============================================================
// A2Z HORIZON — بوابة الكابتن: الرئيسية • الطابور • مهمتي • الأرباح
// v16.46.1: عقد التوصيل الخادمي الكامل (ccb3aea) — التوفر والمركبة من
// /orders/driver-profile، المراحل من /orders/driver-stage، البلاغ من
// /orders/driver-issue، موقع GPS الحي من /orders/driver-location، والتسليم
// برمز PIN مع مفتاح idempotency — بنمط أنظمة التوصيل العالمية
// ============================================================
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/constants.dart';
import '../../core/driver_location.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';
import '../design/a2z_responsive.dart';
import '../common/premium.dart';
import '../common/settings.dart';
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
  void initState() {
    super.initState();
    // v16.46.1: تحديث ملف الكابتن الخادمي عند فتح البوابة — حالة التوفر
    // والمركبة آخر نسخة من الخادم قبل رسم البطاقة الأولى
    unawaited(context.read<AppState>().syncDriverProfile());
  }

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
                      // أفاتار حرفي (كان إيموجي من بيانات الحساب)
                      Container(
                        width: 44,
                        height: 44,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), shape: BoxShape.circle),
                        child: Text(me.name.isNotEmpty ? me.name.characters.first : 'ك', style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900)),
                      ),
                      const SizedBox(width: 10),
           Expanded(child: Text('أهلاً ${me.name} ', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16))),
                    ]),
                    const SizedBox(height: 14),
                    Text('أتعابك المودعة', style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 12)),
                    Text(Money.fmt(pockets.firstOrNull?.balance ?? 0, withSymbol: true), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 30, fontFamily: 'A2Z')),
                  ]),
                ),
                const SizedBox(height: 16),
                // v16.46.1: بطاقة التوفر — نقطة ارتكاز أنظمة التوصيل العالمية
                // (Uber/Deliveroo/DoorDash): مفتاح واحد يفتح استقبال المهام،
                // متزامن مع الخادم فيسري على كل الأجهزة وعلى الطابور نفسه
                const _DriverAvailabilityCard(),
                const SizedBox(height: 16),
                LayoutBuilder(
                  builder: (context, constraints) => GridView.count(
                  crossAxisCount: A2ZResponsive.gridColumns(
                    constraints.maxWidth,
                    compact: 2,
                    medium: 3,
                    expanded: 3,
                  ),
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 0.95,
                  children: [
                    StatTile(icon: Icons.flag_rounded, label: 'تسليمات', value: Money.fmtInt(stats['delivered'] ?? 0)),
                    StatTile(icon: Icons.today_rounded, label: 'تسليم اليوم', value: Money.fmtInt(stats['today'] ?? 0)),
                    StatTile(icon: Icons.payments_rounded, label: 'إجمالي الأتعاب', value: Money.fmt(stats['earned'] ?? 0, withSymbol: true), tone: A2Z.okOf(context)),
                  ],
                ),
                ),
                const SizedBox(height: 16),
        const SectionHead(icon: '', title: 'إجراءات سريعة'),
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

// ==================== بطاقة التوفر (النمط العالمي) ====================
/// مفتاح التوفر الكبير — على الخادم أولاً (driver-profile) ثم محلياً؛
/// الطابور الخادمي لا يعرض أصلاً لغير المتاحين، فالتبديل هنا يفتح/يغلق
/// مصدر المهام الحقيقي لا مجرد علامة عرض. الحالة المحلية تُستعمل عند
/// غياب الخادم (وضع محلي بلا إنترنت)
class _DriverAvailabilityCard extends StatefulWidget {
  const _DriverAvailabilityCard();

  @override
  State<_DriverAvailabilityCard> createState() => _DriverAvailabilityCardState();
}

class _DriverAvailabilityCardState extends State<_DriverAvailabilityCard> {
  bool _busy = false;
  bool? _localOnline;

  @override
  void initState() {
    super.initState();
    _loadLocal();
  }

  Future<void> _loadLocal() async {
    final app = context.read<AppState>();
    final id = app.me?.id;
    if (id == null) return;
    try {
      final v = await app.repo.setting('rider_online_$id');
      if (mounted) setState(() => _localOnline = v == null ? true : v == '1');
    } catch (_) {}
  }

  bool _resolveOnline(AppState app) {
    // الخادم هو المرجع إن وُجد ملفه؛ وإلا الإعداد المحلي
    final serverAvail = app.apiDriverProfile?['available'];
    if (serverAvail is bool) return serverAvail;
    return _localOnline ?? true;
  }

  Future<void> _toggle(bool v) async {
    final app = context.read<AppState>();
    if (_busy) return;
    setState(() => _busy = true);
    final r = await app.setDriverProfile(available: v);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _localOnline = v;
    });
    toast(context, r.message, error: !r.ok);
    // التوفر تغيّر على الخادم — أعد سحب الطابور فوراً
    if (r.ok) app.bump();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final online = _resolveOnline(app);
    final isServerBacked = app.apiDriverProfile?['available'] is bool;
    final branches = (app.apiDriverProfile?['branchCount'] as num?)?.toInt() ?? 0;

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 14, 14),
      decoration: BoxDecoration(
        color: online ? A2Z.okSoftOf(context) : A2Z.softBgOf(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: online ? A2Z.okOf(context).withValues(alpha: 0.5) : A2Z.lineOf(context), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: online ? A2Z.okOf(context) : A2Z.inkSoftOf(context),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  online ? Icons.two_wheeler_rounded : Icons.pause_circle_rounded,
                  color: Colors.white,
                  size: 26,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      online ? 'أنت متاح الآن' : 'استقبال المهام موقوف',
                      style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16.5, color: online ? A2Z.okOf(context) : A2Z.inkOf(context)),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      online
                          ? (branches > 0 ? 'مهام فروعك ($branches فروع) تظهر في الطابور فور تأكيدها' : 'الطلبات المؤكدة في نطاقك تظهر في الطابور')
                          : 'لن تصلك مهام جديدة حتى تعيد التفعيل',
                      style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context), height: 1.5),
                    ),
                  ],
                ),
              ),
              _busy
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                  : Switch(
                      value: online,
                      activeThumbColor: A2Z.okOf(context),
                      onChanged: _toggle,
                    ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(Icons.cloud_done_outlined, size: 14, color: isServerBacked ? A2Z.okOf(context) : A2Z.ink3Of(context)),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  isServerBacked
                      ? 'الحالة محفوظة على الخادم وتسري على كل أجهزتك'
                      : 'الحالة محفوظة على هذا الجهاز (وضع محلي)',
                  style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context), fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ],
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
      if (queue.isEmpty) return const EmptyState(icon: '', title: 'لا مهام في الطابور', sub: 'الطلبات المؤكدة تظهر هنا — أسرع كابتن يقبل يحصل على المهمة');
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
        const SectionHead(icon: '', title: 'مهام جاهزة للقبول', sub: 'الطلبات المؤكدة تُسند تلقائياً إن كنت الكابتن الوحيد'),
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
      if (active.isEmpty) return const EmptyState(icon: '', title: 'لا مهمة نشطة', sub: 'اقبل مهمة من الطابور لتظهر هنا وتتابعها حتى التسليم');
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

        // تطبيع المرحلة: أي قيمة قديمة أو غير صحيحة (مثل «IN_DELIVERY» المكتوبة
        // سابقاً من مزامنة الخادم) تُعاد لبداية المسار حتى تظهر أزرار المراحل
        // الخمس كاملة بدل زر PIN وحده — نفس حماية serverStatusToStage في repos
        const deliveryStages = {'ACCEPTED', 'HEADING_TO_STORE', 'ARRIVED_STORE', 'PICKED_UP', 'HEADING_TO_CLIENT', 'ARRIVED_CLIENT', 'DELIVERED'};
        final currentStage = deliveryStages.contains(o.stage) ? o.stage : 'HEADING_TO_STORE';
        // بلاغ تعثر مفتوح: المرحلة الخامدة تُعاد للبداية، لكن البطاقة تعرض تنبيهاً
        // صريحاً وتتيح استئناف التوصيل بدل الظهور كأن شيئاً لم يحدث
        final issueReported = o.stage == 'ISSUE_REPORTED';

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
                decoration: BoxDecoration(color: A2Z.softBgOf(context), borderRadius: BorderRadius.circular(12)),
                child: Column(children: [
                  Row(children: [
                    Icon(SectionHead.iconForEmoji('🏪'), size: 16, color: A2Z.primaryOf(context)),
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
                    Icon(SectionHead.iconForEmoji('📍'), size: 16, color: A2Z.primaryOf(context)),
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
         child: Text(' ملاحظة العميل: ${o.note}', style: TextStyle(fontSize: 11.5, color: A2Z.warnOf(context))),
                ),

              if (mode == 'deliver') ...[
                const SizedBox(height: 8),
                // v16.46.1: بث الموقع الحي — يرسل موقع GPS للخادم (driver-location)
                // كل 30 ثانية فيتابع العميل رحلة الكابتن لحظة بلحظة كأنظمة التوصيل
                // العالمية. صف واحد مدمج (أيقونة + نص + مفتاح) بلا ارتفاع إضافي
                _LiveLocationToggle(o: o),
                // أتعاب المهمة + طريقة صرفها — سطر واحد مكان البطاقة القديمة
                Padding(
                  padding: const EdgeInsets.only(top: 6, right: 4),
                  child: Row(
                    children: [
                      const Icon(Icons.payments_outlined, size: 13, color: Color(0xFF25D366)),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'أتعاب المهمة ${Money.fmt(o.deliveryFee, withSymbol: true)} — تُصرف لمحفظتك فور تسجيل التسليم برمز PIN',
                          style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context), fontWeight: FontWeight.w700),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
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
            onPressed: () => launchWhatsApp(context, customer?.phone, message: 'مرحباً ${customer?.name ?? ""}، معك كابتن توصيل A2Z بخصوص الطلب ${o.code} '),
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
            label: const Text('إبلاغ عن مشكلة ', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                      ),
                    ),
                  ],
                ),
              ],

              if (mode == 'deliver' && issueReported)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: A2Z.warnSoftOf(context),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: A2Z.warnOf(context).withValues(alpha: 0.35)),
                    ),
                    child: Row(children: [
                      Icon(Icons.report_problem_rounded, color: A2Z.warnOf(context), size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'بلاغ تعثر تسليم مفتوح — بانتظار مراجعة العمليات. يمكنك استئناف التوصيل إن ظهر العميل، وتُسجَّل المراحل من جديد.',
                          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: A2Z.warnOf(context), height: 1.4),
                        ),
                      ),
                    ]),
                  ),
                ),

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
                    // طلبات الخادم تُقبَل عبر الخادم (تعيين ذاتي على قاعدة بيانات حقيقية) وإلا المحرك المحلي
                    final sr = await app.serverOrderAction(o.id, 'driver-accept');
                    final r = sr ?? await app.orders.driverAccept(riderId: app.me!.id, orderId: o.id);
                    if (!context.mounted) return;
                    toast(context, r.message, error: !r.ok);
                    if (r.ok) app.bump();
                  },
                  icon: const Icon(Icons.two_wheeler),
                  label: const Text('أقبل مهمة التوصيل', style: TextStyle(fontWeight: FontWeight.w800)),
                )
              else if (issueReported)
                _buildIssueResumeActions(context, app, o)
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

  /// استئناف التوصيل بعد بلاغ تعثر: المرحلة الخامدة (ISSUE_REPORTED) لا تحمل
  /// موقع الكابتن الحقيقي — يختار نقطة الاستئناف بنفسه بدل افتراضها.
  /// v16.46.1: الاستئناف يمر بالخادم أولاً (driver-stage) — كان يتجاوزه
  /// فتعود المرحلة القديمة مع أول مزامنة
  Widget _buildIssueResumeActions(BuildContext context, AppState app, Order o) {
    Future<void> resume(String stage) async {
      final sr = await app.serverOrderAction(o.id, 'driver-stage', extra: {'stage': stage});
      final r = sr ?? await app.orders.driverUpdateStage(riderId: app.me!.id, orderId: o.id, stage: stage);
      if (!context.mounted) return;
      toast(context, r.message, error: !r.ok);
      app.bump();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: A2Z.primary, foregroundColor: Colors.white),
          onPressed: () => resume('ARRIVED_CLIENT'),
          icon: const Icon(Icons.place_rounded),
          label: const Text('العميل حاضر الآن — متابعة التوصيل', style: TextStyle(fontWeight: FontWeight.w900)),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () => resume('HEADING_TO_STORE'),
          icon: const Icon(Icons.restart_alt_rounded, size: 18),
          label: const Text('إعادة مراحل التوصيل من المتجر', style: TextStyle(fontWeight: FontWeight.w800)),
        ),
      ],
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
                    style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900, color: Theme.of(context).colorScheme.onPrimary),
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
    // v16.46.1: المراحل الخمس تُنفّذ على الخادم أولاً (driver-stage — المرحلة
    // ملك الخادم وتنتقل بين أجهزة الكابتن والتاجر والعميل) ثم محلياً عند غيابه
    Future<void> go(String next, {String? successMsg}) async {
      final sr = await app.serverOrderAction(o.id, 'driver-stage', extra: {'stage': next});
      final r = sr ?? await app.orders.driverUpdateStage(riderId: app.me!.id, orderId: o.id, stage: next);
      if (!context.mounted) return;
      toast(context, r.ok ? (successMsg ?? r.message) : r.message, error: !r.ok);
      app.bump();
    }

    if (stage == 'HEADING_TO_STORE' || stage == 'ACCEPTED') {
      return ElevatedButton.icon(
        style: ElevatedButton.styleFrom(backgroundColor: A2Z.primary, foregroundColor: Colors.white),
        onPressed: () => go('ARRIVED_STORE', successMsg: 'وصلت للمتجر — سجّل استلام الأصناف'),
        icon: const Icon(Icons.store),
    label: const Text('أنا الآن عند المتجر', style: TextStyle(fontWeight: FontWeight.w800)),
      );
    } else if (stage == 'ARRIVED_STORE') {
      return ElevatedButton.icon(
        style: ElevatedButton.styleFrom(backgroundColor: A2Z.primaryOf(context), foregroundColor: Theme.of(context).colorScheme.onPrimary),
        onPressed: () => go('PICKED_UP', successMsg: 'استلام مؤكد — انطلق للعميل'),
        icon: const Icon(Icons.inventory_2),
    label: const Text('استلمت الأصناف وجاهز للانطلاق', style: TextStyle(fontWeight: FontWeight.w800)),
      );
    } else if (stage == 'PICKED_UP') {
      return ElevatedButton.icon(
        style: ElevatedButton.styleFrom(backgroundColor: A2Z.primary, foregroundColor: Colors.white),
        onPressed: () => go('HEADING_TO_CLIENT'),
        icon: const Icon(Icons.navigation),
    label: const Text('في طريقي إلى العميل', style: TextStyle(fontWeight: FontWeight.w800)),
      );
    } else if (stage == 'HEADING_TO_CLIENT') {
      return ElevatedButton.icon(
        style: ElevatedButton.styleFrom(backgroundColor: A2Z.infoOf(context), foregroundColor: Theme.of(context).colorScheme.onPrimary),
        onPressed: () => go('ARRIVED_CLIENT'),
        icon: const Icon(Icons.pin_drop),
    label: const Text('وصلت لموقع العميل', style: TextStyle(fontWeight: FontWeight.w800)),
      );
    } else {
      // ARRIVED_CLIENT -> التسليم برمز PIN
      return FilledButton.icon(
        style: FilledButton.styleFrom(backgroundColor: A2Z.okOf(context), foregroundColor: Theme.of(context).colorScheme.onPrimary),
        onPressed: () => _showPinDeliveryDialog(context, app, o, customer),
        icon: const Icon(Icons.verified_user),
    label: const Text('تأكيد التسليم برمز PIN ', style: TextStyle(fontWeight: FontWeight.w900)),
      );
    }
  }

  /// ورقة إثبات التسليم برمز PIN — أرقام فقط، إغلاق واضح، ولا تُغلق إلا عند النجاح
  /// (كانت تُغلق قبل فحص النتيجة فيضطر الكابتن لفتحها من جديد بعد كل خطأ)
  void _showPinDeliveryDialog(BuildContext context, AppState app, Order o, User? customer) {
    final pinCtrl = TextEditingController();
    bool busy = false;
    String? errorText;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      barrierLabel: 'إغلاق',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: Container(
            padding: const EdgeInsets.fromLTRB(22, 12, 22, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text('إثبات التسليم السري (PIN) ', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17, color: A2Z.inkOf(ctx)), textAlign: TextAlign.center),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded),
                      tooltip: 'إغلاق',
                      onPressed: busy ? null : () => Navigator.pop(ctx),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'اطلب من العميل «${customer?.name ?? "العميل"}» رمز الـ PIN المكون من 4 أرقام من تطبيقه لتأكيد استلامه الفعلي',
                  style: TextStyle(fontSize: 12, color: A2Z.ink3Of(ctx), height: 1.6),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                if (!o.isPrepaid)
                  Container(
                    padding: const EdgeInsets.all(12),
                    margin: const EdgeInsets.only(bottom: 14),
                    decoration: BoxDecoration(color: A2Z.warnSoftOf(ctx), borderRadius: BorderRadius.circular(12)),
                    child: Row(children: [
                      Icon(Icons.payments, color: A2Z.warnOf(ctx)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text('تأكد من استلام ${Money.fmt(o.grandTotal, withSymbol: true)} نقداً أولاً!',
                            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: A2Z.warnOf(ctx))),
                      ),
                    ]),
                  ),
                TextField(
                  controller: pinCtrl,
                  keyboardType: TextInputType.number,
                  maxLength: 4,
                  textAlign: TextAlign.center,
                  enabled: !busy,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900, letterSpacing: 14, fontFamily: 'A2Z', color: A2Z.inkOf(ctx)),
                  decoration: InputDecoration(
                    labelText: 'رمز التسليم PIN (4 أرقام)',
                    counterText: '',
                    hintText: '••••',
                    errorText: errorText,
                    errorMaxLines: 2,
                  ),
                ),
                const SizedBox(height: 18),
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: A2Z.okOf(ctx), foregroundColor: Theme.of(ctx).colorScheme.onPrimary),
                  onPressed: busy
                      ? null
                      : () async {
                          final pin = pinCtrl.text.trim();
                          if (pin.length != 4) {
                            setSheetState(() => errorText = 'أدخل الرمز المكون من 4 أرقام');
                            return;
                          }
                          setSheetState(() {
                            busy = true;
                            errorText = null;
                          });
                          // طلبات الخادم تُسلَّم عبر الخادم (قيد 2105 الحقيقي هناك) وإلا المحرك المحلي
                          // v16.46.1: PIN يُرسل للخادم مع إجراء التسليم (قيد 2105
                          // + مفتاح idempotency يمنع تكرار القيد عند إعادة المحاولة)
                          final sr = await app.serverOrderAction(o.id, 'deliver', extra: {'pin': pin});
                          final res = sr ??
                              await app.orders.deliver(
                                riderId: app.me!.id,
                                orderId: o.id,
                                pin: pin,
                              );
                          if (!ctx.mounted) return;
                          if (!res.ok) {
                            // تبقى الورقة مفتوحة مع سبب الرفض داخل الحقل
                            setSheetState(() {
                              busy = false;
                              errorText = res.message;
                            });
                            HapticFeedback.heavyImpact();
                            return;
                          }
                          Navigator.pop(ctx);
                          toast(context, res.message);
                          app.bump();
                        },
                  icon: const Icon(Icons.verified_user),
                  label: Text(busy ? 'جارٍ التحقق والتسليم…' : 'تحقق وإنهاء الطلب وحصاد الأتعاب ', style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: busy ? null : () => Navigator.pop(ctx),
                  child: const Text('تراجع — إغلاق', style: TextStyle(fontWeight: FontWeight.w800)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// بلاغ تعثر التوصيل — الأسباب في قائمة منسدلة (كانت 5 أسطر راديو تستهلك الارتفاع
  /// ولا تُظهر حالتها لقارئ الشاشة) مع إغلاق واضح وقفل ازدواج
  void _showReportIssueDialog(BuildContext context, AppState app, Order o) {
    final reasonCtrl = TextEditingController();
    const commonReasons = [
      'العميل لا يرد على الهاتف',
      'العنوان غير دقيق أو خارج نطاق التوصيل',
      'العميل طلب إلغاء الطلب عند الوصول',
      'عطل طارئ في مركبة التوصيل',
      'تأخر تسليم الأصناف من المتجر',
    ];
    String selectedReason = commonReasons.first;
    bool busy = false;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      barrierLabel: 'إغلاق',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: Container(
            padding: const EdgeInsets.fromLTRB(22, 12, 22, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text('إبلاغ عن مشكلة تسليم ', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17, color: A2Z.inkOf(ctx)), textAlign: TextAlign.center),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded),
                      tooltip: 'إغلاق',
                      onPressed: busy ? null : () => Navigator.pop(ctx),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text('طلب رقم ${o.code}', style: TextStyle(fontSize: 12, color: A2Z.ink3Of(ctx)), textAlign: TextAlign.center),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  initialValue: selectedReason,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'سبب المشكلة *',
                    prefixIcon: Icon(Icons.report_problem_outlined),
                    border: OutlineInputBorder(),
                  ),
                  items: commonReasons
                      .map((r) => DropdownMenuItem(value: r, child: Text(r, style: const TextStyle(fontSize: 12.5))))
                      .toList(),
                  onChanged: busy ? null : (v) => setDialogState(() => selectedReason = v ?? commonReasons.first),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: reasonCtrl,
                  enabled: !busy,
                  maxLines: 2,
                  maxLength: 300,
                  decoration: const InputDecoration(labelText: 'ملاحظات وتفاصيل إضافية (اختياري)', counterText: ''),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: A2Z.destructiveOf(ctx)),
                  onPressed: busy
                      ? null
                      : () async {
                          setDialogState(() => busy = true);
                          final note = reasonCtrl.text.trim();
                          final finalReason = note.isNotEmpty ? '$selectedReason — $note' : selectedReason;
                          // v16.46.1: بلاغ التعثر يُرسل للخادم أولاً (driver-issue
                          // — سجل تدقيق + إشعار للمتجر والعميل من غرفة العمليات)
                          // وإلا المحرك المحلي عند غياب الخادم
                          final sr = await app.serverOrderAction(o.id, 'driver-issue', extra: {'reason': finalReason});
                          final r = sr ?? await app.orders.reportDeliveryIssue(riderId: app.me!.id, orderId: o.id, reason: finalReason);
                          if (!ctx.mounted) return;
                          if (!r.ok) {
                            setDialogState(() => busy = false);
                            toast(ctx, r.message, error: true);
                            return;
                          }
                          Navigator.pop(ctx);
                          toast(context, r.message);
                          app.bump();
                        },
                  icon: const Icon(Icons.send_outlined),
                  label: Text(busy ? 'جارٍ إرسال البلاغ…' : 'إرسال البلاغ لغرفة العمليات ', style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: busy ? null : () => Navigator.pop(ctx),
                  child: const Text('تراجع — إغلاق', style: TextStyle(fontWeight: FontWeight.w800)),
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

// ==================== بث الموقع الحي أثناء المهمة ====================
/// v16.46.1: مفتاح مدمج في بطاقة المهمة (صف واحد: أيقونة + نص حالة +
/// مفتاح) — أول نقطة GPS فور التفعيل ثم كل 30 ثانية إلى /orders/driver-location
/// فيتابع العميل رحلة الكابتن لحظة بلحظة كأنظمة التوصيل العالمية.
/// البطاقة تظل بمقاسها الأصلي (صف واحد بلا ارتفاع إضافي) والتغذية الراجعة
/// عبر toast: سبب أي فشل يظهر فوراً بلا صمت (صلاحية الموقع، مهمة محلية
/// بلا خادم، انتهاء الرحلة)
class _LiveLocationToggle extends StatefulWidget {
  final Order o;
  const _LiveLocationToggle({required this.o});

  @override
  State<_LiveLocationToggle> createState() => _LiveLocationToggleState();
}

class _LiveLocationToggleState extends State<_LiveLocationToggle> {
  bool _on = false;
  Timer? _timer;
  DateTime? _lastAt;
  bool _sending = false;
  bool _first = true; // toast التأكيد على النقطة الأولى فقط لا على كل 30 ثانية

  static const _interval = Duration(seconds: 30);

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  /// إيقاف البث مع رسالة السبب — يُستعمل من كل مسارات الفشل
  void _halt(String msg) {
    _timer?.cancel();
    _timer = null;
    _first = true;
    if (!mounted) return;
    setState(() => _on = false);
    toast(context, msg, error: true);
  }

  Future<void> _tick() async {
    if (_sending) return;
    _sending = true;
    try {
      final app = context.read<AppState>();
      final p = await DriverLocation.current();
      if (!mounted) return;
      if (p == null) {
        _halt('تعذر تحديد الموقع — تأكد من تفعيل خدمة الموقع وصلاحيته');
        return;
      }
      final extra = <String, dynamic>{'lat': p.lat, 'lng': p.lng};
      if (p.accuracy != null) extra['accuracy'] = p.accuracy;
      final r = await app.serverOrderAction(widget.o.id, 'driver-location', extra: extra);
      if (!mounted) return;
      if (r == null) {
        // طلب محلي أصيل أو بلا اتصال بالخادم — لا معنى للبث هنا
        _halt('هذه المهمة محلية — بث الموقع يعمل مع مهام الخادم فقط');
        return;
      }
      if (!r.ok) {
        _halt(r.message);
        return;
      }
      setState(() => _lastAt = DateTime.now());
      if (_first) {
        _first = false;
        toast(context, 'بدأ بث موقعك الحي للعميل — كل 30 ثانية ✅');
      }
    } finally {
      _sending = false;
    }
  }

  void _start() {
    setState(() {
      _on = true;
      _first = true;
    });
    _tick();
    _timer = Timer.periodic(_interval, (_) => _tick());
  }

  void _stop() {
    _timer?.cancel();
    _timer = null;
    _first = true;
    setState(() => _on = false);
    toast(context, 'أُوقف بث الموقع');
  }

  @override
  Widget build(BuildContext context) {
    final t = _lastAt;
    final hhmm = t == null
        ? ''
        : '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    return Row(
      children: [
        Icon(
          _on ? Icons.my_location_rounded : Icons.location_on_outlined,
          size: 15,
          color: _on ? A2Z.infoOf(context) : A2Z.ink3Of(context),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            _on
                ? (hhmm.isEmpty ? 'بث موقعك الحي جارٍ للعميل…' : 'بث موقعك الحي جارٍ — آخر تحديث $hhmm')
                : 'شارك موقعك الحي مع العميل',
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              color: _on ? A2Z.infoOf(context) : A2Z.inkSoftOf(context),
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        Switch(
          value: _on,
          activeThumbColor: A2Z.infoOf(context),
          onChanged: (_) => _on ? _stop() : _start(),
        ),
      ],
    );
  }
}

// ==================== حساب الكابتن والإعدادات ====================
class _RiderProfile extends StatefulWidget {
  const _RiderProfile();

  @override
  State<_RiderProfile> createState() => _RiderProfileState();
}

class _RiderProfileState extends State<_RiderProfile> {
  bool _isOnline = true;
  bool _busy = false;
  String _vehicleType = 'دراجة نارية (Motorcycle)';
  String _plate = '';
  String _range = '';

  @override
  void initState() {
    super.initState();
    _loadLocalSettings();
    // v16.46.1: سحب ملف الخادم فور الفتح — التوفر والمركبة ملك الخادم
    // وتسري على كل الأجهزة وعلى الطابور نفسه
    unawaited(context.read<AppState>().syncDriverProfile());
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

  // v16.46.1: الحفظ المحلي صار داخل AppState.setDriverProfile — عنصر واحد

  /// v16.46.1: حفظ عبر الخادم أولاً (يحفظ محلياً داخلياً أيضاً) — مصدر واحد لكل الأجهزة
  Future<void> _setOnline(bool v) async {
    if (_busy) return;
    setState(() => _busy = true);
    final app = context.read<AppState>();
    final r = await app.setDriverProfile(available: v);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (r.ok) _isOnline = v;
    });
    toast(context, r.message, error: !r.ok);
    if (r.ok) app.bump();
  }

  Future<void> _setVehicle(String v) async {
    setState(() => _vehicleType = v);
    final app = context.read<AppState>();
    final cur = (app.apiDriverProfile?['available'] as bool?) ?? _isOnline;
    final r = await app.setDriverProfile(available: cur, vehicleType: v);
    if (mounted && !r.ok) toast(context, r.message, error: true);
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
              final plate = plateCtrl.text.trim();
              final range = rangeCtrl.text.trim();
              setState(() {
                _plate = plate;
                _range = range;
              });
              // v16.46.1: الحفظ عبر الخادم (مع المحلي داخلياً) — يوحد بيانات
              // المركبة على كل أجهزة الكابتن
              final app = context.read<AppState>();
              final cur = (app.apiDriverProfile?['available'] as bool?) ?? _isOnline;
              unawaited(app.setDriverProfile(available: cur, plate: plate, rangeLabel: range).then((r) {
                if (mounted && !r.ok) toast(context, r.message, error: true);
              }));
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
        title: 'الإعدادات',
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
      // الصفحة الموحّدة (نفس تصميم الإعدادات في كل البوابات): ترويسة الحساب +
      // مجموعات الإعدادات + الإعدادات العامة المشتركة + تذييل الإصدار
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          A2ZProfileHeader(
            name: me.name,
            phone: me.phone,
            roleLabel: 'كابتن توصيل',
            avatar: me.avatar,
            kyc: me.kyc,
            balanceLine: _isOnline ? 'متاح لاستقبال طلبات التوصيل' : 'غير متاح لاستقبال الطلبات',
          ),
          A2ZSettingsGroup(
            icon: Icons.online_prediction_rounded,
            title: 'حالة التوفر',
            subtitle: app.apiDriverProfile != null ? 'محفوظة على الخادم — تسري على كل أجهزتك وعلى الطابور نفسه' : 'تُحفظ على هذا الجهاز (وضع محلي)',
            tiles: [
              A2ZSettingsTile(
                icon: Icons.power_settings_new_rounded,
                title: _isOnline ? 'متاح للطلب' : 'غير متاح',
                subtitle: _isOnline ? 'ستصلك طلبات التوصيل المتاحة في نطاقك' : 'لن تصلك طلبات جديدة حتى تعيد التفعيل',
                toggleValue: _isOnline,
                onToggle: _setOnline,
              ),
            ],
          ),
          A2ZSettingsGroup(
            icon: Icons.two_wheeler_rounded,
            title: 'المركبة',
            subtitle: 'تُستخدم لنظام توجيه الطلبات',
            tiles: [
              A2ZSettingsTile(
                icon: Icons.moped_rounded,
                // نوع المركبة يُختار من الرقائق أسفله — كان البلاط يفتح حوار اللوحة/النطاق بلا حقل نوع
                title: 'نوع المركبة',
                subtitle: _vehicleLabel(_vehicleType),
              ),
              A2ZSettingsTile(
                icon: Icons.pin_outlined,
                title: 'رقم اللوحة ونطاق التوصيل',
                subtitle: '${_plate.isEmpty ? 'اللوحة غير محددة' : _plate} • ${_range.isEmpty ? 'النطاق غير محدد' : _range}',
                onTap: _editVehicleDetails,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
                // دورة 25 (مواصفة التوحيد): نوع المركبة كان صف شرائح أربعة — قائمة منسدلة.
                child: DropdownButtonFormField<String>(
                  key: ValueKey('rider-vehicle-$_vehicleType'),
                  initialValue: _vehicleType,
                  isExpanded: true,
                  borderRadius: BorderRadius.circular(14),
                  decoration: InputDecoration(
                    labelText: 'نوع المركبة',
                    prefixIcon: const Icon(Icons.commute_rounded, size: 18),
                    filled: true,
                    fillColor: A2Z.softBgOf(context),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'دراجة نارية (Motorcycle)',
                      child: Row(children: [
                        Icon(Icons.two_wheeler_rounded, size: 17),
                        SizedBox(width: 8),
                        Expanded(child: Text('دراجة نارية')),
                      ]),
                    ),
                    DropdownMenuItem(
                      value: 'سيارة (Car)',
                      child: Row(children: [
                        Icon(Icons.directions_car_rounded, size: 17),
                        SizedBox(width: 8),
                        Expanded(child: Text('سيارة')),
                      ]),
                    ),
                    DropdownMenuItem(
                      value: 'دراجة هوائية (Bicycle)',
                      child: Row(children: [
                        Icon(Icons.pedal_bike_rounded, size: 17),
                        SizedBox(width: 8),
                        Expanded(child: Text('دراجة هوائية')),
                      ]),
                    ),
                    DropdownMenuItem(
                      value: 'سكوتر كهربائي (E-Scooter)',
                      child: Row(children: [
                        Icon(Icons.electric_scooter_rounded, size: 17),
                        SizedBox(width: 8),
                        Expanded(child: Text('سكوتر كهربائي')),
                      ]),
                    ),
                  ],
                  onChanged: (v) {
                    if (v == null) return;
                    _setVehicle(v);
                  },
                ),
              ),
            ],
          ),
          FutureBuilder<Map<String, int>>(
            future: app.repo.riderStats(me.id),
            builder: (ctx, snap) {
              final s = snap.data ?? {};
              return A2ZSettingsGroup(
                icon: Icons.insights_rounded,
                title: 'الأداء',
                subtitle: 'ملخص الطلبات المنجزة والأتعاب',
                tiles: [
                  A2ZSettingsTile(
                    icon: Icons.flag_rounded,
                    title: 'الطلبات المنجزة',
                    subtitle: 'كل طلب سُلّم برمز PIN منذ انضمامك',
                    trailing: Text(Money.fmtInt(s['delivered'] ?? 0), style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: A2Z.inkOf(context), fontFamily: 'A2Z')),
                  ),
                  A2ZSettingsTile(
                    icon: Icons.payments_rounded,
                    title: 'إجمالي الأتعاب',
                    subtitle: 'تُصرف فورياً إلى المحفظة عند كل تسليم',
                    trailing: Text(Money.fmt(s['earned'] ?? 0, withSymbol: true), style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: A2Z.okOf(context), fontFamily: 'A2Z')),
                  ),
                  A2ZSettingsTile(
                    icon: Icons.receipt_long_rounded,
                    title: 'الأرباح والسجل',
                    subtitle: 'تاريخ التوصيلات والعهدة النقدية',
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RiderHistoryEarningsView())),
                  ),
                ],
              );
            },
          ),
          const A2ZCommonSettings(portalLabel: 'الكابتن'),
          const A2ZVersionFooter(),
        ],
      ),
    );
  }

  /// عرض عربي خالص لنوع المركبة (القيمة المخزنة تبقى كما هي للتوافق)
  static String _vehicleLabel(String stored) {
    for (final entry in const {
      'دراجة نارية (Motorcycle)': 'دراجة نارية',
      'سيارة (Car)': 'سيارة',
      'دراجة هوائية (Bicycle)': 'دراجة هوائية',
      'سكوتر كهربائي (E-Scooter)': 'سكوتر كهربائي',
    }.entries) {
      if (entry.key == stored) return entry.value;
    }
    return stored;
  }
}

