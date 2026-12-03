// ============================================================
// A2Z HORIZON — بوابة العميل (الرائدة — مطابقة لـ client-portal.tsx)
// بطاقة رصيد ذهبية فاخرة + QR قابل للمسح + جيوب مصرفية متزامنة
// شبكة الخدمات الـ 12 + شريط الثقة + الواجهات الثلاث بالسحب
// الرأس الذهبي: [قائمة ☰ + إشعارات 🔔] | شعار A2Z | [اللغة AR + الثيم]
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/constants.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';
import '../common/premium.dart';
import '../notifications_screen.dart';
import 'customer_activities.dart';
import 'customer_life_pages.dart';
import 'customer_market.dart';
import 'customer_wallet_pages.dart';
import 'customer_services_view.dart';
import 'customer_settings_view.dart';
import 'customer_topup_hub_view.dart';
import 'funding_hub.dart';
import 'agent_request_sheets.dart';
import 'customer_exchange_gift_view.dart';

class CustomerPortal extends StatefulWidget {
  const CustomerPortal({super.key});

  @override
  State<CustomerPortal> createState() => _CustomerPortalState();
}

class _CustomerPortalState extends State<CustomerPortal> {
  // v16.5 (REQ العميل): 3 تبويبات فقط — 0 رئيسية • 1 سوق • 2 أنشطة
  // حُذف تبويبا «الخدمات» و«الإعدادات»: كل الخدمات داخل «المزيد» في بطاقة
  // المستخدم، والإعدادات زر الترس في الرأس (اللغة داخلها)
  // v16.5.1 (REQ العميل): التبديل بالسحب أصبح PageView حقيقي بانزلاق
  // مرئي يمين/يسار (لا مجرد رصد velocity) + شريط سفلي مخصص لكل واجهة
  int _currentTab = 0;
  final PageController _pageCtrl = PageController(initialPage: 0);

  @override
  void initState() {
    super.initState();
    // v16.9.6 (REQ العميل): تنبيه الاكتشاف مرة واحدة فقط — «يمكنك تصفح
    // خدمات أكثر بالتبديل بين الواجهات عبر السحب يميناً ويساراً»
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await Future.delayed(const Duration(milliseconds: 1100));
      if (!mounted) return;
      try {
        final p = await SharedPreferences.getInstance();
        if (p.getBool('a2z_swipe_hint_shown') == true) return;
        if (!mounted) return;
        await p.setBool('a2z_swipe_hint_shown', true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'يمكنك تصفح خدمات أكثر بالتبديل بين الواجهات عبر السحب يميناً ويساراً',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5),
            ),
            behavior: SnackBarBehavior.floating,
            duration: Duration(seconds: 4),
          ),
        );
      } catch (_) {}
    });
  }

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
  }

  void _goTab(int i) {
    setState(() => _currentTab = i);
    if (_pageCtrl.hasClients) {
      _pageCtrl.animateToPage(
        i,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _openSettings() {
    Navigator.push(context, MaterialPageRoute(builder: (_) => const CustomerSettingsView()));
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final me = app.me;

    if (me == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final screens = [
      _CustomerHomeTab(
        onOpenMarket: () => _goTab(1),
        onOpenActivities: () => _goTab(2),
        onOpenMore: () {
          final nav = Navigator.of(context);
          if (nav.canPop()) nav.pop(); // أغلق صفحة «المزيد» إن كانت مفتوحة
          _goTab(1); // ثم افتح تبويب السوق
        },
      ),
      // v16.9.6: مؤشر النقاط داخل شريط السوق نفسه ينقل بين الواجهات الثلاث
      MarketScreen(onGoToPage: _goTab),
      CustomerActivitiesScreen(
        onOpenMarket: () => _goTab(1),
      ),
    ];

    // v16.9.6 (REQ العميل): الشريط السفلي لكل واجهة الخاص بها والتنقل بالسحب يمين/يسار
    //  • الرئيسية: شريط الأدوات الموحد (انضم بنشاطك/دخول نشاطك + نقطة البيع
    //    بطلب العميل هنا فقط) + شريط التنقل العائم نفسه دون تغيير
    //  • السوق: شريطه الخاص حصرياً — شريط الرئيسية لا يظهر تحته
    //  • الأنشطة: شريطه الخاص (السجل المالي/المعادن/المكافآت/حسابي)
    return Scaffold(
      appBar: A2ZHeader(
        unreadCount: app.unread,
        // v16.5: الإعدادات مكان جرس الإشعارات والإشعارات يرجع جنبه
        onSettings: _openSettings,
        onNotifications: () async {
          await Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationsScreen()));
          app.bump();
        },
        // إصلاح زر الثيم: الحالة المركزية المحفوظة بدل الحالة المحلية الوهمية
        isNight: app.isNight,
        onThemeToggle: app.toggleTheme,
      ),
      body: PageView(
        controller: _pageCtrl,
        onPageChanged: (i) => setState(() => _currentTab = i),
        // KeepAlive: حالة كل واجهة (فلاتر السوق، تمرير الرئيسية، سجلات الأنشطة)
        // محفوظة عبر السحب — لا يفقد المستخدم مكانه ولا تُعاد الجلبات
        children: [
          for (final s in screens) _KeepAlivePage(child: s),
        ],
      ),
      bottomNavigationBar: switch (_currentTab) {
        // السوق: شريطه الداكن الخاص داخل شاشته — بلا شريط التنقل تحته
        1 => null,
        // الأنشطة: شريط أدواتها الخاص فقط — بلا شريط التنقل تحته
        2 => _ScreenToolsStrip(tab: 2, goTab: _goTab),
        // الرئيسية: شريط الأدوات + شريط التنقل العائم كما هو
        _ => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _ScreenToolsStrip(tab: 0, goTab: _goTab),
              A2ZBottomNav(
                currentIndex: _currentTab,
                onTap: _goTab,
              ),
            ],
          ),
      },
    );
  }
}

// ============================================================
// حافظة حالة الصفحة داخل PageView — بدونها يعيد PageView بناء كل
// واجهة عند كل سحب ويفقد المستخدم التمرير والفلاتر
// ============================================================
class _KeepAlivePage extends StatefulWidget {
  final Widget child;
  const _KeepAlivePage({required this.child});

  @override
  State<_KeepAlivePage> createState() => _KeepAlivePageState();
}

class _KeepAlivePageState extends State<_KeepAlivePage> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

// ============================================================
// v16.9.6 (REQ العميل): الشريط السفلي الموحد لكل واجهة — نوع واحد
// احترافي (نمط كحلي داكن الموحّد كما شريط السوق المعتمد) يتغير محتواه
// حسب الواجهة، والتنقل بين الواجهات الثلاث بالسحب يمين/يسار:
//  • الرئيسية: انضم بنشاطك/دخول نشاطك (اختصار) + نقطة البيع — بطلب العميل
//    تظهر في الشريط السفلي للشاشة الأولى فقط
//  • الأنشطة: السجل المالي • المعادن • المكافآت • حسابي
//  • السوق: له شريطه الخاص داخل شاشته (السلة/سجل التسوق/المفضلة/…)
// + مؤشر النقاط الثلاث لموضع الواجهة (REQ العميل «زي النقاط») — قابل
//   للنقر للانتقال المباشر بين الواجهات
// ============================================================
class _ScreenToolsStrip extends StatelessWidget {
  final int tab;
  final ValueChanged<int> goTab;

  const _ScreenToolsStrip({required this.tab, required this.goTab});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final hasBusinessAccess = app.availablePortals.contains('merchant') ||
        app.availablePortals.contains('pos') ||
        app.availablePortals.contains('driver');

    final List<_ToolItem> items;
    if (tab == 0) {
      items = [
        // اختصار النشاط: إن كانت له أدوار → «دخول نشاطك» وإلا → «انضم بنشاطك»
        if (hasBusinessAccess)
          _ToolItem(Icons.store_mall_directory_rounded, 'دخول نشاطك', () {
            if (app.availablePortals.contains('merchant')) {
              app.setPortal('merchant');
            } else if (app.availablePortals.contains('pos')) {
              app.setPortal('pos');
            } else if (app.availablePortals.contains('driver')) {
              app.setPortal('driver');
            }
          })
        else
          _ToolItem(Icons.storefront_rounded, 'انضم بنشاطك', () => JoinFlowSheet.show(context)),
        // نقطة البيع — في الشريط السفلي للشاشة الأولى فقط (REQ العميل)
        _ToolItem(Icons.point_of_sale_rounded, 'نقطة البيع', () => app.setPortal('pos')),
      ];
    } else {
      items = [
        _ToolItem(Icons.receipt_long_rounded, 'السجل المالي', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LedgerPage()))),
        _ToolItem(Icons.toll_rounded, 'المعادن', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MetalsPage()))),
        _ToolItem(Icons.emoji_events_rounded, 'المكافآت', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RewardsPage()))),
        _ToolItem(Icons.person_rounded, 'حسابي', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AccountPage()))),
      ];
    }

    return Container(
      width: double.infinity,
      // v16.9.8 (REQ العميل): «نمط البتم نفجيشن بار نفس الثيم الاصلي وليس لون اخر» —
      // ألوان الثيم الرسمي (فاتح/ليلي) بدل الكحلي الثابت
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        border: Border(top: BorderSide(color: A2Z.lineOf(context), width: 1)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 7),
            _SwipeDots(current: tab, goTab: goTab),
            const SizedBox(height: 2),
            SizedBox(
              height: 52,
              child: Row(
                children: [
                  for (final it in items)
                    Expanded(
                      child: InkWell(
                        onTap: it.onTap,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(it.icon, size: 20, color: Theme.of(context).colorScheme.primary),
                            const SizedBox(height: 3),
                            Text(
                              it.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: A2Z.inkSoftOf(context), fontSize: 9.5, fontWeight: FontWeight.w800),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ToolItem {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _ToolItem(this.icon, this.label, this.onTap);
}

/// مؤشر النقاط الثلاث — موضع الواجهة الحالية بين الواجهات الثلاث
/// (الرئيسية • السوق • الأنشطة) — قابل للنقر للانتقال المباشر
class _SwipeDots extends StatelessWidget {
  final int current;
  final ValueChanged<int> goTab;
  const _SwipeDots({required this.current, required this.goTab});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < 3; i++)
          GestureDetector(
            onTap: () => goTab(i),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: i == current ? 18 : 6,
              height: 6,
              decoration: BoxDecoration(
                // v16.9.8 (REQ العميل): ألوان الثيم الأصلي بدل ألوان الكحلي الثابت
                color: i == current ? Theme.of(context).colorScheme.primary : A2Z.lineOf(context),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
      ],
    );
  }
}

// ============================================================
// تبويب الرئيسية للعميل (HomeTab — مطابقة Next.js 1:1)
// ============================================================
class _CustomerHomeTab extends StatefulWidget {
  final VoidCallback onOpenMarket;
  final VoidCallback onOpenActivities;
  /// v16.5: فتح صفحة «المزيد» ثم عند اختيار السوق نُغلق الصفحة ونبدّل
  /// التبويب — يعمل من سياق البوابة الأم (_currentTab حقلها)
  final VoidCallback onOpenMore;

  const _CustomerHomeTab({
    required this.onOpenMarket,
    required this.onOpenActivities,
    required this.onOpenMore,
  });

  @override
  State<_CustomerHomeTab> createState() => _CustomerHomeTabState();
}

class _CustomerHomeTabState extends State<_CustomerHomeTab> {
  bool _hideBalance = false;
  int _activePocketIdx = 0;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final me = app.me!;

    return FutureBuilder<List<dynamic>>(
      future: Future.wait([
        app.fetchPockets(),
        app.repo.metals(me.id),
        app.repo.rewardPoints(me.id),
        app.repo.entries(actorId: me.id, limit: 4),
        app.repo.notifications(me.id, limit: 2),
        app.eng.settings(),
      ]),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
          return const LoadingView(label: 'جارٍ فتح أمانتك…');
        }
        // إصلاح: الفشل لم يكن يُعالج — كان يبقى «جارٍ التحميل» إلى الأبد
        if (snap.hasError) {
          return ErrorRetryCard(label: 'تعذر تحميل لوحة الحساب', onRetry: () => context.read<AppState>().bump());
        }

        final pockets = snap.data![0] as List<Pocket>;
        final metals = snap.data![1] as List<MetalHolding>;
        final entries = snap.data![3] as List<JournalEntry>;
        final notifs = snap.data![4] as List<NotificationRow>;
        final settings = snap.data![5] as Map<String, String>;

        // الجيوب النقدية الحقيقية فقط (YER-N, SAR, USD…) — لا تُختلق جيوب ولا أرصدة وهمية عند غيابها
        final cashPockets = pockets.where((p) => p.currency != null).toList();
        cashPockets.sort((a, b) {
          const order = {'YER': 1, 'SAR': 2, 'USD': 3};
          return (order[a.currency] ?? 99).compareTo(order[b.currency] ?? 99);
        });

        final activePocket = cashPockets.isNotEmpty
            ? cashPockets[_activePocketIdx.clamp(0, cashPockets.length - 1)]
            : null;
        final bool noPockets = cashPockets.isEmpty;

        return RefreshIndicator(
          onRefresh: () async => app.bump(),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              // ============ 1) بطاقة الرصيد الملكية الزرقاء الفاخرة (Balance Card) ============
              // v16.5 (REQ العميل): حُذف شريط الحالة الرفيع بالكامل — شرائح
              // «موثق / YE / أموالك محفوظة بالكامل» لم يعد لها داعٍ (علامات X
              // على صورة العميل) وشارة التوثيق صارت داخل الأفاتار نفسه
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: A2Z.balanceCardGradient,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: const Color(0xFF60A5FA).withValues(alpha: 0.35), width: 1.4),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.45),
                      blurRadius: 24,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // الصف الأول: كود QR للدفع + مرحبا + الاسم
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // زر QR للدفع السريع
                        GestureDetector(
                          onTap: () => showQrPaymentDialog(context, phone: me.phone, name: me.name),
                          child: Column(
                            children: [
                              QrVisual(text: '{"t":"A2Z-PAY","phone":"${me.phone}"}', size: 48),
                              const SizedBox(height: 4),
                              Text(
                                'A2Z-${me.phone.length > 6 ? me.phone.substring(me.phone.length - 6) : me.phone}',
                                style: const TextStyle(color: Color(0xFF90CAF9), fontSize: 9.5, fontWeight: FontWeight.w900, fontFamily: 'A2Z'),
                              ),
                            ],
                          ),
                        ),

                        // الترحيب والاسم والأفاتار
                        Row(
                          children: [
                            Flexible(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text('مرحباً، أهلاً بعودتك!', style: TextStyle(color: Colors.white.withValues(alpha: 0.65), fontSize: 11)),
                                  const SizedBox(height: 2),
                                  Text(
                                    me.name,
                                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            // v16.5 (REQ العميل): شارة التوثيق «موثق» داخل الأيقونة نفسها
                            // — علامة صح خضراء أسفل الأفاتار بدل شريحة منفصلة
                            Stack(
                              clipBehavior: Clip.none,
                              children: [
                                Container(
                                  width: 44,
                                  height: 44,
                                  decoration: BoxDecoration(
                                    color: A2Z.nightCard2,
                                    shape: BoxShape.circle,
                                    border: Border.all(color: const Color(0xFF60A5FA), width: 1.5),
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(me.avatar, style: const TextStyle(fontSize: 22)),
                                ),
                                if (me.isVerified)
                                  Positioned(
                                    bottom: -3,
                                    left: -3,
                                    child: Container(
                                      width: 18,
                                      height: 18,
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF22C55E),
                                        shape: BoxShape.circle,
                                        border: Border.all(color: Colors.white, width: 2),
                                      ),
                                      alignment: Alignment.center,
                                      child: const Icon(Icons.check_rounded, size: 11, color: Colors.white),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),

                    // الصف الثاني: أيقونة العين + الرصيد المالي الكبير
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        // زرا إخفاء الرصيد + مزامنة الرصيد من الخادم (عند الاتصال)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (context.watch<AppState>().serverOnline)
                              Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: Tooltip(
                                  message: 'تحديث الرصيد من الخادم',
                                  child: InkWell(
                                    onTap: () async {
                                      final r = await context.read<AppState>().syncPocketsFromServer();
                                      if (!context.mounted) return;
                                      toast(context, r.message, error: !r.ok);
                                    },
                                    borderRadius: BorderRadius.circular(22),
                                    child: Container(
                                      width: 44,
                                      height: 44,
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(alpha: 0.08),
                                        shape: BoxShape.circle,
                                        border: Border.all(color: A2Z.nightBorder),
                                      ),
                                      alignment: Alignment.center,
                                      child: const Icon(Icons.cloud_sync_rounded, color: Colors.white, size: 20),
                                    ),
                                  ),
                                ),
                              ),
                            Tooltip(
                              message: _hideBalance ? 'إظهار الرصيد' : 'إخفاء الرصيد',
                              child: InkWell(
                                onTap: () => setState(() => _hideBalance = !_hideBalance),
                                borderRadius: BorderRadius.circular(22),
                                child: Container(
                                  width: 44,
                                  height: 44,
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.08),
                                    shape: BoxShape.circle,
                                    border: Border.all(color: A2Z.nightBorder),
                                  ),
                                  alignment: Alignment.center,
                                  child: Icon(_hideBalance ? Icons.visibility_off : Icons.visibility, color: Colors.white, size: 20),
                                ),
                              ),
                            ),
                          ],
                        ),

                        // الرصيد
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              noPockets
                                  ? 'رصيدك الحالي'
                                  : 'رصيدك الحالي (${activePocket?.currency == 'YER' ? 'YER-N' : (activePocket?.currency ?? '—')})',
                              style: const TextStyle(color: Color(0xFF90CAF9), fontSize: 11.5, fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 4),
                            // بلا جيوب: بطاقة معطّلة صادقة بدل أي رقم أو رصيد مختلق
                            if (noPockets)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.08),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
                                ),
                                child: const Text(
                                  'لا توجد جيوب نشطة — اشحن محفظتك من أقرب وكيل',
                                  style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800, height: 1.35),
                                  textAlign: TextAlign.center,
                                ),
                              )
                            else
                              Text(
                                _hideBalance
                                    ? '••••••••'
                                    : Money.fmt(activePocket?.balance ?? 0, withSymbol: true, cur: activePocket?.currency ?? 'YER'),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 26,
                                  fontFamily: 'A2Z',
                                ),
                              ),
                            if (!_hideBalance && !noPockets)
                              Builder(
                                builder: (_) {
                                  final cur = activePocket?.currency ?? 'YER';
                                  final bal = activePocket?.balance ?? 0;
                                  if (cur == 'USD') {
                                    return const SizedBox.shrink();
                                  }
                                  final fxUsd = double.tryParse(settings['fx_USD'] ?? '') ?? 2500.0;
                                  final fxSar = double.tryParse(settings['fx_SAR'] ?? '') ?? 665.0;
                                  double usdVal = 0.0;
                                  if (cur == 'YER') {
                                    usdVal = (bal / 100.0) / fxUsd; // الأسعار بوحدات كبرى (530.5) — قسمة إضافية على 100 كانت تضخّم المكافئ 100×
                                  } else if (cur == 'SAR') {
                                    usdVal = ((bal / 100.0) * fxSar) / fxUsd;
                                  }
                                  return Padding(
                                    padding: const EdgeInsets.only(top: 2),
                                    child: Text(
                                      '≈ \$${usdVal.toStringAsFixed(2)} USD',
                                      style: TextStyle(
                                        color: Colors.white.withValues(alpha: 0.75),
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        fontFamily: 'A2Z',
                                      ),
                                    ),
                                  );
                                },
                              ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // الصف الثالث: شرائح العملات والجيوب (تغيير الجيب النشط بنقرة)
                    SizedBox(
                      height: 36,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          if (noPockets)
                            Container(
                              margin: const EdgeInsets.only(left: 8),
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.06),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
                              ),
                              child: const Text(
                                '💵 لا توجد جيوب نقدية نشطة',
                                style: TextStyle(color: Colors.white60, fontSize: 11.5, fontWeight: FontWeight.w800),
                              ),
                            )
                          else
                            ...cashPockets.asMap().entries.map((entry) {
                            final idx = entry.key;
                            final p = entry.value;
                            final sel = idx == _activePocketIdx;
                            final flag = p.currency == 'YER' ? '🇾🇪' : (p.currency == 'SAR' ? '🇸🇦' : (p.currency == 'USD' ? '🇺🇸' : '💵'));
                            final label = '$flag ${p.currency == 'YER' ? 'YER-N' : p.currency!}';
                            return GestureDetector(
                              onTap: () {
                                setState(() => _activePocketIdx = idx);
                                app.setActivePocketCurrency(p.currency ?? 'YER', index: idx);
                              },
                              child: Container(
                                margin: EdgeInsets.only(left: idx == 0 ? 0 : 6),
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                decoration: BoxDecoration(
                                  gradient: sel ? A2Z.royalBlueGradient : null,
                                  color: sel ? null : Colors.white.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(color: sel ? const Color(0xFF60A5FA) : Colors.white.withValues(alpha: 0.2)),
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  label,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w900,
                                    fontFamily: 'A2Z',
                                  ),
                                ),
                              ),
                            );
                          }),
                          // جيب الذهب والفضة (الجيب 4)
                          GestureDetector(
                            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MetalsPage())),
                            child: Container(
                              margin: const EdgeInsets.only(left: 6),
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
                              ),
                              alignment: Alignment.center,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Text('🥇', style: TextStyle(fontSize: 13)),
                                  const SizedBox(width: 4),
                                  Text(
                                    metals.isNotEmpty ? '${Grams.fmt(metals.first.milliGrams)} غ' : 'خزنة الذهب',
                                    style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w800),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // الصف الرابع: دوائر الإجراءات الأربعة (تغذية • إهداء • استرداد • المزيد)
                    // v16.9.8 (REQ العميل): «لا هذه اجعلها مثل ماهي لاتحذفها من
                    // بطاقة العميل» — أعيدت الدوائر الأربع كما كانت داخل البطاقة
                    // (المقصود بحذف 16.9.6 كان ما فوق البتم نفجيشن بار فقط)
                    Container(
                      padding: const EdgeInsets.only(top: 14),
                      decoration: const BoxDecoration(
                        border: Border(top: BorderSide(color: Color(0x386090D0))),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          _ActionCircleGold(icon: '＋', label: 'تغذية الحساب', onTap: () => showFundingHubSheet(context)),
                          _ActionCircleGold(
                            icon: '🎁',
                            label: 'إهداء',
                            // v16.9.7: كل خدمة في واجهة مستقلة — الإهداء والعيدية
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => const CustomerGiftEidiyaScreen()),
                            ),
                          ),
                          // «استرداد» يفتح ورقة طلب الاسترداد النقدي عبر وكيل (وليس صفحة الموافقات)
                          _ActionCircleGold(icon: '↻', label: 'استرداد', onTap: () => showAgentRefundRequestSheet(context)),
                          _ActionCircleGold(
                            icon: '⋯',
                            label: 'المزيد',
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => CustomerServicesView(onOpenMarket: widget.onOpenMore),
                              ),
                            )),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              // ============ 3) لافتة التوثيق (إذا لم يكن موثقاً) ============
              if (!me.isVerified)
                PremiumAlert(
                  type: PremiumAlertType.warning,
                  title: 'حسابك غير موثق حالياً',
                  message: 'حدودك المالية 500\$ يومياً. وثّق حسابك لرفع السقف إلى 2,000\$. والمزايا الكاملة في انتظارك.',
                  action: TextButton(
                    // v16.5: الإعدادات صفحة مستقلة تُفتح بالضغط (زر الترس في الرأس)
                    onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CustomerSettingsView())),
                    child: const Text('توثيق ←', style: TextStyle(fontWeight: FontWeight.w900)),
                  ),
                ),

              // ============ 4) شبكة الخدمات الرئيسية ============
              // v16.9.8: رجعت دوائر الإجراءات الأربعة لبطاقة الرصيد كما كانت —
              // فأعيد عنوان القسم لشكله الأصلي بلا زر «المزيد» (الدوائر فيها المزيد)
              const SectionHead(icon: Icons.grid_view_rounded, title: 'خدمات المنصة', sub: 'الخدمات الأساسية السريعة'),
              GridView.count(
                crossAxisCount: 3,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                // نسبة أقرب للمربع تتسع لعنوان من سطرين (12) وسطر فرعي (10.5) دون قصّ حتى على شاشات 360px
                childAspectRatio: 0.92,
                children: [
                  // v16.5 (REQ العميل): «شحن الرصيد» هنا = رصيد وباقات التلفون —
                  // أما «تغذية الحساب» فمحفظة المستخدم زرها في بطاقة الرصيد أعلاه
                  _ServiceBox(icon: Icons.phone_android_rounded, label: 'الشحن والسداد', sub: 'رصيد وباقات وفواتير', onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CustomerTopupHubView()))),
                  _ServiceBox(icon: Icons.wifi_rounded, label: 'شبكات الواي فاي', sub: 'كروت وشبكات', onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const BillsPage(initialCategory: 'إنترنت')))),
                  _ServiceBox(icon: Icons.sports_esports_rounded, label: 'شحن التطبيقات', sub: 'ألعاب واشتراكات', onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const BillsPage(initialCategory: 'ألعاب وتطبيقات')))),
                  _ServiceBox(icon: Icons.workspace_premium_rounded, label: 'الذهب والفضة', sub: 'خزنة المعادن', onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MetalsPage()))),
                  _ServiceBox(icon: Icons.card_giftcard_rounded, label: 'الإحالة والمكافآت', sub: 'باقات وأرباح', onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RewardsPage()))),
                  _ServiceBox(icon: Icons.family_restroom_rounded, label: 'الحساب العائلي', sub: 'مخصصات ورقابة', onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const FamilyPage()))),
                  _ServiceBox(icon: Icons.qr_code_scanner_rounded, label: 'امسح وادفع', sub: 'QR نقاط البيع', onTap: () => showQrPaymentDialog(context, phone: me.phone, name: me.name)),
                  // v16.5 (REQ العميل): حُذفت «شحن عبر وكيل» (علامة X) — مكررة
                  // مع زر تغذية الحساب في البطاقة أعلاه وصفحة المزيد
                ],
              ),
              const SizedBox(height: 20),

              // ============ 5) شريط الثقة الثلاثي (Trust Strip) ============
              const Row(
                children: [
                  Expanded(child: _TrustCard(icon: Icons.security_rounded, title: 'أموالك محفوظة', sub: 'مقابل حقيقي لكل ريال')),
                  SizedBox(width: 8),
                  Expanded(child: _TrustCard(icon: Icons.receipt_long_rounded, title: 'كل عملية موثقة', sub: 'مراجعة في أي وقت')),
                  SizedBox(width: 8),
                  Expanded(child: _TrustCard(icon: Icons.account_balance_rounded, title: 'ذهبك في خزنة', sub: 'محفوظ ومؤمّن بالكامل')),
                ],
              ),
              const SizedBox(height: 20),

              // ============ 6) آخر العمليات المنفذة (سجل القيود المالية) ============
              SectionHead(
                icon: Icons.receipt_long_rounded,
                title: 'سجل العمليات والمدفوعات',
                sub: 'حركات الحساب والقيود المزدوجة (سجل التسوق والطلبات داخل تبويب السوق)',
                action: TextButton(
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LedgerPage())),
                  child: const Text('عرض القيود ←'),
                ),
              ),

              if (entries.isEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Center(
                      child: Text('لا توجد عمليات بعد — أول عملية ستظهر هنا فور تنفيذها.', style: TextStyle(color: A2Z.ink3Of(context), fontSize: 12)),
                    ),
                  ),
                )
              else
                Card(
                  child: ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: entries.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (ctx, i) {
                      final e = entries[i];
                      final isDeposit = e.opType == Ops.deposit || e.opType == Ops.metalSell || e.opType == Ops.refund;
                      return ListTile(
                        dense: true,
                        leading: Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: isDeposit ? A2Z.okSoftOf(context) : A2Z.badSoftOf(context),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          alignment: Alignment.center,
                          child: Text(isDeposit ? '⬇️' : '⬆️', style: const TextStyle(fontSize: 16)),
                        ),
                        title: Text(Ops.labels[e.opType] ?? e.opType, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                        subtitle: Text(e.note.isEmpty ? e.code : e.note, style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context)), maxLines: 1),
                        trailing: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              '${isDeposit ? '+' : '−'}${Money.fmt(e.amount, withSymbol: true, cur: e.currency)}',
                              style: TextStyle(
                                color: isDeposit ? A2Z.okOf(context) : A2Z.destructiveOf(context),
                                fontWeight: FontWeight.w900,
                                fontSize: 13,
                                fontFamily: 'A2Z',
                              ),
                            ),
                            Text(Dates.ago(e.createdAt), style: TextStyle(fontSize: 9.5, color: A2Z.mutedOf(context))),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              const SizedBox(height: 20),

              // ============ 7) آخر التنبيهات ============
              if (notifs.isNotEmpty) ...[
                SectionHead(
                  icon: '🔔',
                  title: 'آخر التنبيهات',
                  action: TextButton(
                    onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationsScreen())),
                    child: const Text('الكل'),
                  ),
                ),
                ...notifs.map((n) => Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        dense: true,
                        leading: const Text('🔔', style: TextStyle(fontSize: 18)),
                        title: Text(n.title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                        subtitle: Text(n.body, style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context)), maxLines: 2),
                        trailing: Text(Dates.ago(n.createdAt), style: TextStyle(fontSize: 10, color: A2Z.mutedOf(context))),
                      ),
                    )),
              ],
            ],
          ),
        );
      },
    );
  }

}

// دوائر الإجراءات الذهبية — v16.9.8 (REQ العميل): أعيدت كما كانت في بطاقة الرصيد
class _ActionCircleGold extends StatelessWidget {
  final dynamic icon;
  final String label;
  final VoidCallback onTap;

  const _ActionCircleGold({required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    IconData iconData;
    if (icon is IconData) {
      iconData = icon;
    } else if (icon == '＋') {
      iconData = Icons.add_rounded;
    } else if (icon == '↻') {
      iconData = Icons.replay_rounded;
    } else if (icon == '⋯') {
      iconData = Icons.more_horiz_rounded;
    } else {
      iconData = SectionHead.iconForEmoji(icon.toString());
    }
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.12),
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0xFF90CAF9).withValues(alpha: 0.5), width: 1.2),
            ),
            alignment: Alignment.center,
            child: Icon(iconData, color: const Color(0xFF90CAF9), size: 22),
          ),
          const SizedBox(height: 6),
          Text(label, style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

// صندوق الخدمات النشطة (واعٍ بالثيم: يعمل في الفاتح والليلي بتباين صحيح)
class _ServiceBox extends StatelessWidget {
  final dynamic icon;
  final String label;
  final String sub;
  final VoidCallback onTap;

  const _ServiceBox({
    required this.icon,
    required this.label,
    required this.sub,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final IconData iconData = icon is IconData ? icon : SectionHead.iconForEmoji(icon.toString());
    return Material(
      color: cs.surface,
      borderRadius: BorderRadius.circular(A2Z.rLg),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(A2Z.rLg),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(A2Z.rLg),
            border: Border.all(color: cs.outline.withValues(alpha: 0.6)),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: cs.primary.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(8),
                ),
                alignment: Alignment.center,
                child: Icon(iconData, size: 19, color: cs.primary),
              ),
              const SizedBox(height: 4),
              // Flexible + سطران: التسميات الطويلة («الإحالة والمكافآت»، «شحن عبر وكيل») تُعرض كاملة قدر الإمكان
              // وتُقص بنقاط عند ضيق المساحة بدل تجاوز حدود الخلية
              Flexible(
                child: Text(
                  label,
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: cs.onSurface, height: 1.25),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Flexible(
                child: Text(
                  sub,
                  style: TextStyle(fontSize: 10.5, color: cs.onSurfaceVariant, height: 1.25),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// بطاقة شريط الثقة (واعٍ بالثيم)
class _TrustCard extends StatelessWidget {
  final dynamic icon;
  final String title;
  final String sub;

  const _TrustCard({required this.icon, required this.title, required this.sub});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final IconData iconData = icon is IconData ? icon : SectionHead.iconForEmoji(icon.toString());
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: cs.outline.withValues(alpha: 0.6)),
      ),
      child: Column(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: cs.primary.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(8),
            ),
            alignment: Alignment.center,
            child: Icon(iconData, size: 18, color: cs.primary),
          ),
          const SizedBox(height: 6),
          Text(title, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12, color: cs.onSurface), textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 2),
          Text(sub, style: TextStyle(fontSize: 10.5, color: cs.onSurfaceVariant), textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis),
        ],
      ),
    );
  }
}
