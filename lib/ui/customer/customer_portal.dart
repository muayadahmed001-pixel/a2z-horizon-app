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
// v16.21 (واجهات العميل): صفحة القسائم — مدخل «قسائمي 🎁» من شبكة الخدمات
import 'vouchers_page.dart';
import 'customer_services_view.dart';
import 'customer_settings_view.dart';
import 'customer_topup_hub_view.dart';
import 'funding_hub.dart';
import 'agent_request_sheets.dart';
import 'customer_exchange_gift_view.dart';
// v16.9.13 (REQ العميل): العملة المطفاة من «تفعيل العملات الرئيسية» لا تظهر في بطاقة الرئيسية
import '../../core/wallet_currency_prefs.dart';
// v16.49 (تغطية الخادم الكاملة): واجهات العميل الخادمية — فواتير/عائلة/دوري/تقسيم/ضمان/نزاعات/نقدي/جلسات/إيداع/صرف/محادثة/قسائم
import 'bills_hub_view.dart';
import 'family_server_view.dart';
import 'recurring_payments_view.dart';
import 'split_bill_server_view.dart';
import 'escrow_server_view.dart';
import 'disputes_server_view.dart';
import 'cash_code_server_view.dart';
import 'auth_sessions_view.dart';
import 'deposit_intents_view.dart';
import 'p2p_exchange_view.dart';
import 'store_chat_server_view.dart';
import 'voucher_claim_view.dart';
// v16.49: مساحات عمل المزودين (أصحاب الشبكات وشركات التوصيل) + شراء بطاقات الواي فاي
import '../registry/registry_portal.dart';
import '../registry/wifi_buyer_view.dart';
// v16.49: إعلانات السوق الحية + أقسام المتاجر (بيانات الخادم)
import '../pos/market_live_ads_view.dart';
import '../pos/market_sections_view.dart';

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

  /// تلميح السحب المعروض حالياً — يُغلق بمجرد مغادرة الرئيسية (v16.19)
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? _swipeHint;

  // v16.19 (تدقيق التشغيل الفعلي): على تبويب السوق لا يحجز إطار الرئيسية
  // مكاناً لشريط سفلي (شريط السوق داخل شاشته)، فكان تلميح السحب يطفو فوق
  // شريط السوق ويغطي أزراره (السلة/سجل التسوق…) طوال عرضه. الآن لا يُعرض
  // التلميح إلا على الرئيسية، ويُغلق فور الانتقال إلى تبويب آخر — وقد
  // اكتشف المستخدم السحب/التبويب أصلاً فلا معنى لبقائه.
  // ملاحظة: close() على شريط أُغلق وحده بانتهاء مدته يرمي (قائمة الأشرطة
  // فارغة). اكتشفه اختبار C1 أثناء تطوير هذا الإصلاح: النسخة الأولى منه
  // كانت تستدعي close() على شريط منتهٍ فتُسقط معالج الضغطة ولا يتبدّل
  // التبويب. لذلك يُنسى الشريط بمجرد اختفائه، ويبقى الحارس احتياطاً.
  void _closeSwipeHint() {
    final hint = _swipeHint;
    _swipeHint = null;
    if (hint == null) return;
    try {
      hint.close();
    } catch (_) {}
  }

  @override
  void initState() {
    super.initState();
    // v16.9.6 (REQ العميل): تنبيه الاكتشاف مرة واحدة فقط — «يمكنك تصفح
    // خدمات أكثر بالتبديل بين الواجهات عبر السحب يميناً ويساراً»
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await Future.delayed(const Duration(milliseconds: 1100));
      if (!mounted || _currentTab != 0) return;
      try {
        final p = await SharedPreferences.getInstance();
        if (p.getBool('a2z_swipe_hint_shown') == true) return;
        if (!mounted || _currentTab != 0) return;
        await p.setBool('a2z_swipe_hint_shown', true);
        if (!mounted || _currentTab != 0) return;
        final controller = ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'يمكنك تصفح خدمات أكثر بالتبديل بين الواجهات عبر السحب يميناً ويساراً',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5),
            ),
            behavior: SnackBarBehavior.floating,
            duration: Duration(seconds: 4),
          ),
        );
        _swipeHint = controller;
        // اختفى الشريط (بانتهاء مدته أو بإغلاقه): لم يعد هناك ما يُغلق
        controller.closed.then((_) {
          if (identical(_swipeHint, controller)) _swipeHint = null;
        });
      } catch (_) {}
    });
  }

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
  }

  void _goTab(int i) {
    if (i != _currentTab && i != 0) _closeSwipeHint();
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
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const CustomerSettingsView()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final me = app.me;

    if (me == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final screens = [
      // v16.50 (طلب العميل): «انضم بنشاطك / دخول الفريق / سجل شبكة واي فاي /
      // شركة التوصيل» أولاً — صفحة الأنشطة هي الأولى والرئيسية بعدها
      CustomerActivitiesScreen(onOpenMarket: () => _goTab(2)),
      _CustomerHomeTab(
        onOpenMarket: () => _goTab(2),
        onOpenActivities: () => _goTab(0),
        onOpenMore: () {
          final nav = Navigator.of(context);
          if (nav.canPop()) nav.pop(); // أغلق صفحة «المزيد» إن كانت مفتوحة
          _goTab(2); // ثم افتح تبويب السوق
        },
      ),
      // v16.9.11: شريط السوق الموحد داخل شاشته — التنقل بالسحب يمين/يسار
      const MarketScreen(),
    ];

    // v16.9.11 (REQ العميل): الشريط السفلي لكل واجهة الخاص بها وبنفس التصميم
    // الموحد (Premium Floating Dock) والتنقل بين الواجهات بالسحب يمين/يسار:
    //  • الرئيسية: شريط التنقل بأربعة أزرار — الرابع اختصار النشاط
    //    (انضم بنشاطك/دخول نشاطك) وحُذف الزران اللتان كانتا فوق الشريط
    //    (نقطة البيع + انضم بنشاطك) بطلب العميل الصريح
    //  • السوق: شريطه الخاص داخل شاشته بنفس التصميم الموحد — شريط الرئيسية لا يظهر تحته
    //  • الأنشطة: شريط إجراءاته بنفس التصميم الموحد (السجل المالي/المعادن/المكافآت/حسابي)
    final hasBusinessAccess =
        app.availablePortals.contains('merchant') ||
        app.availablePortals.contains('pos') ||
        app.availablePortals.contains('driver');
    // v16.19 (تدقيق التشغيل الفعلي): زر/إيماءة الرجوع في تبويبَي السوق
    // والأنشطة كان يُخرج من التطبيق بدل العودة إلى الرئيسية — شريط الأنشطة
    // بلا زر «الرئيسية»، فلا يعود المستخدم إلا بالسحب. الآن الرجوع إلى
    // الرئيسية أولاً، ومنها يخرج كما كان.
    // v16.28 (طلب العميل): حُذف زر «الرئيسية» من ترويسة السوق والأنشطة —
    // لا يريده العميل في الشريط؛ العودة للرئيسية تبقى بالإيماءة/زر الرجوع
    // (PopScope أعلاه) والسحب الجانبي.
    return PopScope(
      canPop: _currentTab == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _currentTab != 0) _goTab(0);
      },
      child: Scaffold(
        appBar: A2ZHeader(
          unreadCount: app.unread,
          // v16.9.12 (REQ العميل): حُذف النص المتغير تحت الشعار نهائياً —
          // الشعار وحده في المنتصف بلا شريحة العنوان
          // v16.5: الإعدادات مكان جرس الإشعارات والإشعارات يرجع جنبه
          onSettings: _openSettings,
          onNotifications: () async {
            await Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const NotificationsScreen()),
            );
            app.bump();
          },
          // إصلاح زر الثيم: الحالة المركزية المحفوظة بدل الحالة المحلية الوهمية
          isNight: app.isNight,
          onThemeToggle: app.toggleTheme,
        ),
        body: PageView(
          controller: _pageCtrl,
          onPageChanged: (i) {
            // السحب إلى تبويب آخر يكتشف التبويبات — يُغلق تلميح السحب
            if (i != _currentTab && i != 0) _closeSwipeHint();
            setState(() => _currentTab = i);
          },
          // KeepAlive: حالة كل واجهة (فلاتر السوق، تمرير الرئيسية، سجلات الأنشطة)
          // محفوظة عبر السحب — لا يفقد المستخدم مكانه ولا تُعاد الجلبات
          children: [for (final s in screens) _KeepAlivePage(child: s)],
        ),
        bottomNavigationBar: switch (_currentTab) {
          // السوق: شريطه الخاص داخل شاشته (بنفس التصميم الموحد) — بلا شريط تحته
          2 => null,
          // الأنشطة (الأولى الآن): شريط إجراءاتها بنفس التصميم الموحد — بلا مؤشر تحديد
          0 => A2ZScreenBar(
            items: const [
              PremiumNavDestination(
                icon: Icons.receipt_long_outlined,
                activeIcon: Icons.receipt_long_rounded,
                label: 'السجل المالي',
              ),
              PremiumNavDestination(
                icon: Icons.toll_outlined,
                activeIcon: Icons.toll_rounded,
                label: 'المعادن',
              ),
              PremiumNavDestination(
                icon: Icons.emoji_events_outlined,
                activeIcon: Icons.emoji_events_rounded,
                label: 'المكافآت',
              ),
              PremiumNavDestination(
                icon: Icons.person_outline_rounded,
                activeIcon: Icons.person_rounded,
                label: 'حسابي',
              ),
            ],
            actions: [
              () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const LedgerPage()),
              ),
              () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const MetalsPage()),
              ),
              () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const RewardsPage()),
              ),
              () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const AccountPage()),
              ),
            ],
          ),
          // الرئيسية: شريط التنقل الموحد بأربعة أزرار — الرابع اختصار النشاط
          // (انضم بنشاطك/دخول نشاطك) وحُذف شريط الأدوات القديم فوقه
          _ => A2ZBottomNav(
            currentIndex: _currentTab,
            onTap: _goTab,
            activityLabel: hasBusinessAccess ? 'دخول نشاطك' : 'انضم بنشاطك',
            activityIcon: hasBusinessAccess
                ? Icons.store_mall_directory_outlined
                : Icons.storefront_outlined,
            activityActiveIcon: hasBusinessAccess
                ? Icons.store_mall_directory_rounded
                : Icons.storefront_rounded,
            onActivityTap: () {
              // اختصار النشاط: مع الأدوار → دخول النشاط (تاجر/نقطة بيع/مندوب)
              // بلا أدوار → تدفق الانضمام بنشاط تجاري
              if (app.availablePortals.contains('merchant')) {
                app.setPortal('merchant');
              } else if (app.availablePortals.contains('pos')) {
                app.setPortal('pos');
              } else if (app.availablePortals.contains('driver')) {
                app.setPortal('driver');
              } else {
                JoinFlowSheet.show(context);
              }
            },
          ),
        },
      ),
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

class _KeepAlivePageState extends State<_KeepAlivePage>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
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
          return ErrorRetryCard(
            label: 'تعذر تحميل لوحة الحساب',
            onRetry: () => context.read<AppState>().bump(),
          );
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

        // v16.9.13 (REQ العميل «عندما اطفئها لا تظهر في البطاقة في الشاشة الرئيسية»):
        // العملة المطفأة (غير مفعّلة للدفع من «تفعيل العملات الرئيسية») تُخفى
        // من شرائح البطاقة — ومع وجود تخصيص تظهر المفعّلة فقط.
        // payable تعيد true للكل إذا لم يوجد أي تخصيص — فالسلوك الافتراضي محفوظ.
        cashPockets.removeWhere(
          (p) => !WalletCurrencyPrefs.payable(p.currency!),
        );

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
                  border: Border.all(
                    color: const Color(0xFF60A5FA).withValues(alpha: 0.35),
                    width: 1.4,
                  ),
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
                          onTap: () => showQrPaymentDialog(
                            context,
                            phone: me.phone,
                            name: me.name,
                          ),
                          child: Column(
                            children: [
                              QrVisual(
                                text: '{"t":"A2Z-PAY","phone":"${me.phone}"}',
                                size: 48,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'A2Z-${me.phone.length > 6 ? me.phone.substring(me.phone.length - 6) : me.phone}',
                                style: const TextStyle(
                                  color: Color(0xFF90CAF9),
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w900,
                                  fontFamily: 'A2Z',
                                ),
                              ),
                            ],
                          ),
                        ),

                        // الترحيب والاسم والأفاتار
                        // تدقيق v16.19: الصف الداخلي كان يأخذ عرضاً غير محدود داخل الصف الخارجي
                        // (Flexible داخل Row غير مقيَّد = خطأ تخطيط، والأفاتار يخرج من البطاقة
                        // عند طول الاسم) — تقييده بـ Flexible يحكم العرض ويُفعِّل اختصار الاسم.
                        Flexible(
                          child: Row(
                            children: [
                              Flexible(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      'مرحباً، أهلاً بعودتك!',
                                      style: TextStyle(
                                        color: Colors.white.withValues(
                                          alpha: 0.65,
                                        ),
                                        fontSize: 11,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      me.name,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w900,
                                        fontSize: 16,
                                      ),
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
                                      border: Border.all(
                                        color: const Color(0xFF60A5FA),
                                        width: 1.5,
                                      ),
                                    ),
                                    alignment: Alignment.center,
                                    child: Text(
                                      me.avatar,
                                      style: const TextStyle(fontSize: 22),
                                    ),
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
                                          border: Border.all(
                                            color: Colors.white,
                                            width: 2,
                                          ),
                                        ),
                                        alignment: Alignment.center,
                                        child: const Icon(
                                          Icons.check_rounded,
                                          size: 11,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ),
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
                                      final r = await context
                                          .read<AppState>()
                                          .syncPocketsFromServer();
                                      if (!context.mounted) return;
                                      toast(context, r.message, error: !r.ok);
                                    },
                                    borderRadius: BorderRadius.circular(22),
                                    child: Container(
                                      width: 44,
                                      height: 44,
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(
                                          alpha: 0.08,
                                        ),
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: A2Z.nightBorder,
                                        ),
                                      ),
                                      alignment: Alignment.center,
                                      child: const Icon(
                                        Icons.cloud_sync_rounded,
                                        color: Colors.white,
                                        size: 20,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            Tooltip(
                              message: _hideBalance
                                  ? 'إظهار الرصيد'
                                  : 'إخفاء الرصيد',
                              child: InkWell(
                                onTap: () => setState(
                                  () => _hideBalance = !_hideBalance,
                                ),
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
                                  child: Icon(
                                    _hideBalance
                                        ? Icons.visibility_off
                                        : Icons.visibility,
                                    color: Colors.white,
                                    size: 20,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),

                        // الرصيد — v16.30 (QA): Flexible + FittedBox يمنع تجاوز الصف (كان overflow 25px)
                        Flexible(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                noPockets
                                    ? 'رصيدك الحالي'
                                    : 'رصيدك الحالي (${activePocket?.currency == 'YER' ? 'YER-N' : (activePocket?.currency ?? '—')})',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Color(0xFF90CAF9),
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 4),
                              // بلا جيوب: بطاقة معطّلة صادقة بدل أي رقم أو رصيد مختلق
                              if (noPockets)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 9,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.08),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: Colors.white.withValues(
                                        alpha: 0.2,
                                      ),
                                    ),
                                  ),
                                  child: const Text(
                                    'لا توجد جيوب نشطة — اشحن محفظتك من أقرب وكيل',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      height: 1.35,
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                )
                              else
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerRight,
                                  child: Text(
                                    _hideBalance
                                        ? '••••••••'
                                        : Money.fmt(
                                            activePocket?.balance ?? 0,
                                            withSymbol: true,
                                            cur:
                                                activePocket?.currency ?? 'YER',
                                          ),
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w900,
                                      fontSize: 26,
                                      fontFamily: 'A2Z',
                                    ),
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
                                    // v16.18: توحيد الأسعار الاحتياطية مع بذور القاعدة (530.5 / 141.33)
                                    // — كانت قديمة ومتناقضة تعرض مكافئ دولار مضخم
                                    final fxUsd =
                                        double.tryParse(
                                          settings['fx_USD'] ?? '',
                                        ) ??
                                        530.50;
                                    final fxSar =
                                        double.tryParse(
                                          settings['fx_SAR'] ?? '',
                                        ) ??
                                        141.33;
                                    double usdVal = 0.0;
                                    if (cur == 'YER') {
                                      usdVal =
                                          (bal / 100.0) /
                                          fxUsd; // الأسعار بوحدات كبرى (530.5) — قسمة إضافية على 100 كانت تضخّم المكافئ 100×
                                    } else if (cur == 'SAR') {
                                      usdVal = ((bal / 100.0) * fxSar) / fxUsd;
                                    }
                                    return Padding(
                                      padding: const EdgeInsets.only(top: 2),
                                      child: Directionality(
                                        textDirection: TextDirection.ltr,
                                        child: Text(
                                          // v16.30 (QA): المبلغ بفواصل آلاف — كان "63106.47" بلا فواصل
                                          '≈ \$${Money.fmt((usdVal * 100).round(), cur: 'USD')} USD',
                                          style: TextStyle(
                                            color: Colors.white.withValues(
                                              alpha: 0.75,
                                            ),
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                            fontFamily: 'A2Z',
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // الصف الثالث: شرائح العملات والجيوب (تغيير الجيب النشط بنقرة)
                    SizedBox(
                      height: 48,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          if (noPockets)
                            Container(
                              margin: const EdgeInsets.only(left: 8),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 6,
                              ),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.06),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.15),
                                ),
                              ),
                              child: const Text(
                                'لا توجد جيوب نقدية نشطة',
                                style: TextStyle(
                                  color: Colors.white60,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            )
                          else
                            ...cashPockets.asMap().entries.map((entry) {
                              final idx = entry.key;
                              final p = entry.value;
                              final sel = idx == _activePocketIdx;
                              // v16.9.12 (REQ العميل): أيقونات فلاتر بدل إيموجي الأعلام —
                              // رمز العملة النصي يكفي دون أي إيموجي
                              final label = p.currency == 'YER'
                                  ? 'YER-N'
                                  : p.currency!;
                              return Semantics(
                                button: true,
                                selected: sel,
                                label: 'جيب $label',
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () {
                                    setState(() => _activePocketIdx = idx);
                                    app.setActivePocketCurrency(
                                      p.currency ?? 'YER',
                                      index: idx,
                                    );
                                  },
                                  child: Container(
                                    height: 48,
                                    margin: EdgeInsets.only(
                                      left: idx == 0 ? 0 : 6,
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                    ),
                                    decoration: BoxDecoration(
                                      gradient: sel
                                          ? A2Z.royalBlueGradient
                                          : null,
                                      color: sel
                                          ? null
                                          : Colors.white.withValues(
                                              alpha: 0.12,
                                            ),
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(
                                        color: sel
                                            ? const Color(0xFF60A5FA)
                                            : Colors.white.withValues(
                                                alpha: 0.2,
                                              ),
                                      ),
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
                                ),
                              );
                            }),
                          // جيب الذهب والفضة (الجيب 4)
                          Semantics(
                            button: true,
                            label: 'فتح خزنة الذهب والفضة',
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const MetalsPage(),
                                ),
                              ),
                              child: Container(
                                height: 48,
                                margin: const EdgeInsets.only(left: 6),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.2),
                                  ),
                                ),
                                alignment: Alignment.center,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    // v16.9.12: أيقونة فلاتر بدل إيموجي الميدالية النصية
                                    const Icon(
                                      Icons.workspace_premium_rounded,
                                      size: 14,
                                      color: A2Z.gold, // v16.42: ذهب الهوية بدل كهرمان دخيل
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      metals.isNotEmpty
                                          ? '${Grams.fmt(metals.first.milliGrams)} غ'
                                          : 'خزنة الذهب',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ],
                                ),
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
                        border: Border(
                          top: BorderSide(color: Color(0x386090D0)),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          _ActionCircleGold(
                            icon: '＋',
                            label: 'تغذية الحساب',
                            onTap: () => showFundingHubSheet(context),
                          ),
                          _ActionCircleGold(
                            icon: '🎁',
                            label: 'إهداء',
                            // v16.9.7: كل خدمة في واجهة مستقلة — الإهداء والعيدية
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) =>
                                    const CustomerGiftEidiyaScreen(),
                              ),
                            ),
                          ),
                          // «استرداد» يفتح ورقة طلب الاسترداد النقدي عبر وكيل (وليس صفحة الموافقات)
                          _ActionCircleGold(
                            icon: '↻',
                            label: 'استرداد',
                            onTap: () => showAgentRefundRequestSheet(context),
                          ),
                          _ActionCircleGold(
                            icon: '⋯',
                            label: 'المزيد',
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => CustomerServicesView(
                                  onOpenMarket: widget.onOpenMore,
                                ),
                              ),
                            ),
                          ),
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
                  message:
                      'حدودك المالية 500\$ يومياً. وثّق حسابك لرفع السقف إلى 2,000\$. والمزايا الكاملة في انتظارك.',
                  action: TextButton(
                    // v16.5: الإعدادات صفحة مستقلة تُفتح بالضغط (زر الترس في الرأس)
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const CustomerSettingsView(),
                      ),
                    ),
                    child: const Text(
                      'توثيق ←',
                      style: TextStyle(fontWeight: FontWeight.w900),
                    ),
                  ),
                ),

              // ============ 4) شبكة الخدمات الرئيسية ============
              // v16.9.8: رجعت دوائر الإجراءات الأربعة لبطاقة الرصيد كما كانت —
              // فأعيد عنوان القسم لشكله الأصلي بلا زر «المزيد» (الدوائر فيها المزيد)
              const SectionHead(
                icon: Icons.grid_view_rounded,
                title: 'خدمات المنصة',
                sub: 'الخدمات الأساسية السريعة',
              ),
              LayoutBuilder(
                builder: (context, constraints) {
                  final columns = customerServiceColumnsForWidth(
                    constraints.maxWidth,
                  );
                  return GridView.count(
                    crossAxisCount: columns,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    // على الهواتف الصغيرة نستخدم عمودين لتفادي ضغط النصوص؛
                    // وعلى الأجهزة اللوحية نزيد الأعمدة دون تضخيم ارتفاع البطاقة.
                    childAspectRatio: columns == 2
                        ? 1.0
                        : (columns >= 4 ? 1.08 : 0.92),
                    children: [
                      // v16.5 (REQ العميل): «شحن الرصيد» هنا = رصيد وباقات التلفون —
                      // أما «تغذية الحساب» فمحفظة المستخدم زرها في بطاقة الرصيد أعلاه
                      _ServiceBox(
                        icon: Icons.phone_android_rounded,
                        label: 'الشحن والسداد',
                        sub: 'رصيد وباقات وفواتير',
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const CustomerTopupHubView(),
                          ),
                        ),
                      ),
                      _ServiceBox(
                        icon: Icons.wifi_rounded,
                        label: 'شبكات الواي فاي',
                        sub: 'كروت وشبكات',
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) =>
                                const BillsPage(initialCategory: 'إنترنت'),
                          ),
                        ),
                      ),
                      _ServiceBox(
                        icon: Icons.sports_esports_rounded,
                        label: 'شحن التطبيقات',
                        sub: 'ألعاب واشتراكات',
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const BillsPage(
                              initialCategory: 'ألعاب وتطبيقات',
                            ),
                          ),
                        ),
                      ),
                      _ServiceBox(
                        icon: Icons.workspace_premium_rounded,
                        label: 'الذهب والفضة',
                        sub: 'خزنة المعادن',
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const MetalsPage()),
                        ),
                      ),
                      _ServiceBox(
                        icon: Icons.card_giftcard_rounded,
                        label: 'الإحالة والمكافآت',
                        sub: 'باقات وأرباح',
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const RewardsPage(),
                          ),
                        ),
                      ),
                      // v16.21 (واجهات العميل): القسائم — استلام/إرسال ومسح QR لمطالبة قسيمة
                      _ServiceBox(
                        icon: Icons.redeem_rounded,
                        label: 'قسائمي 🎁',
                        sub: 'إهداء ومسح QR',
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const VouchersPage(),
                          ),
                        ),
                      ),
                      _ServiceBox(
                        icon: Icons.family_restroom_rounded,
                        label: 'الحساب العائلي',
                        sub: 'مخصصات ورقابة',
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const FamilyPage()),
                        ),
                      ),
                      _ServiceBox(
                        icon: Icons.qr_code_scanner_rounded,
                        label: 'امسح وادفع',
                        sub: 'QR نقاط البيع',
                        onTap: () => showQrPaymentDialog(
                          context,
                          phone: me.phone,
                          name: me.name,
                        ),
                      ),
                      // v16.5 (REQ العميل): حُذفت «شحن عبر وكيل» (علامة X) — مكررة
                      // مع زر تغذية الحساب في البطاقة أعلاه وصفحة المكثر
                      // v16.49 (تغطية الخادم الكاملة): خدمات خادمية إضافية تظهر فقط
                      // بجلسة خادم نشطة — كل واحدة مربوطة بنقطة REST حقيقية على ccb3aea.
                      if (app.hasServerSession) ...[
                        _ServiceBox(
                          icon: Icons.receipt_long_outlined,
                          label: 'فواتير الخدمات',
                          sub: 'مزودون وسداد',
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const BillsHubView()),
                          ),
                        ),
                        _ServiceBox(
                          icon: Icons.family_restroom_rounded,
                          label: 'جيوب العائلة',
                          sub: 'مجموعات وسحب',
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const FamilyServerView()),
                          ),
                        ),
                        _ServiceBox(
                          icon: Icons.event_repeat_outlined,
                          label: 'الدفعات الدورية',
                          sub: 'جدولة وتشغيل',
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const RecurringPaymentsView()),
                          ),
                        ),
                        _ServiceBox(
                          icon: Icons.call_split_outlined,
                          label: 'تقسيم الفواتير',
                          sub: 'مشاركة وتحصيل',
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const SplitBillServerView()),
                          ),
                        ),
                        _ServiceBox(
                          icon: Icons.verified_user_outlined,
                          label: 'الضمان المالي',
                          sub: 'حجز وتحرير',
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const EscrowServerView()),
                          ),
                        ),
                        _ServiceBox(
                          icon: Icons.gavel_outlined,
                          label: 'النزاعات',
                          sub: 'فتح ومتابعة',
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const DisputesServerView()),
                          ),
                        ),
                        _ServiceBox(
                          icon: Icons.qr_code_outlined,
                          label: 'رمز الاسترداد النقدي',
                          sub: 'حجز ومعاينة',
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const CashCodeServerView()),
                          ),
                        ),
                        _ServiceBox(
                          icon: Icons.devices_outlined,
                          label: 'الجلسات والأمان',
                          sub: 'أجهزة وإغلاق',
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const AuthSessionsView()),
                          ),
                        ),
                        _ServiceBox(
                          icon: Icons.savings_outlined,
                          label: 'نوايا الإيداع',
                          sub: 'مطابقة وتأكيد',
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const DepositIntentsView()),
                          ),
                        ),
                        _ServiceBox(
                          icon: Icons.swap_horiz_rounded,
                          label: 'تحويل وعرض الصرف',
                          sub: 'P2P واقتباس',
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const P2pExchangeView()),
                          ),
                        ),
                        _ServiceBox(
                          icon: Icons.storefront_outlined,
                          label: 'محادثة المتاجر',
                          sub: 'تواصل وخصومات',
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const StoreChatServerView()),
                          ),
                        ),
                        _ServiceBox(
                          icon: Icons.redeem_outlined,
                          label: 'استبدال القسائم',
                          sub: 'مطالبة بكود',
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const VoucherClaimView()),
                          ),
                        ),
                        // v16.49 (REQ المستخدم): بطاقات الواي فاي من مزودي الخدمة
                        _ServiceBox(
                          icon: Icons.wifi_rounded,
                          label: 'بطاقات الواي فاي',
                          sub: 'استعراض ومراجعة',
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const WifiBuyerView()),
                          ),
                        ),
                        // v16.49 (REQ المستخدم): مساحات عمل المزودين — أصحاب الشبكات وشركات التوصيل
                        _ServiceBox(
                          icon: Icons.dashboard_customize_outlined,
                          label: 'لوحة المزودين',
                          sub: 'شبكات وتوصيل',
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const RegistryPortalView()),
                          ),
                        ),
                        // v16.49: إعلانات السوق الحية + أقسام المتاجر من الخادم
                        _ServiceBox(
                          icon: Icons.campaign_outlined,
                          label: 'إعلانات السوق',
                          sub: 'العروض الممولة',
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const MarketLiveAdsView()),
                          ),
                        ),
                        _ServiceBox(
                          icon: Icons.category_outlined,
                          label: 'أقسام المتاجر',
                          sub: 'تصفح الأقسام',
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const MarketSectionsView()),
                          ),
                        ),
                      ],
                    ],
                  );
                },
              ),
              const SizedBox(height: 20),

              // ============ 5) شريط الثقة الثلاثي (Trust Strip) ============
              const Row(
                children: [
                  Expanded(
                    child: _TrustCard(
                      icon: Icons.security_rounded,
                      title: 'أموالك محفوظة',
                      sub: 'مقابل حقيقي لكل ريال',
                    ),
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: _TrustCard(
                      icon: Icons.receipt_long_rounded,
                      title: 'كل عملية موثقة',
                      sub: 'مراجعة في أي وقت',
                    ),
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: _TrustCard(
                      icon: Icons.account_balance_rounded,
                      title: 'ذهبك في خزنة',
                      sub: 'محفوظ ومؤمّن بالكامل',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // ============ 6) آخر العمليات المنفذة (سجل القيود المالية) ============
              SectionHead(
                icon: Icons.receipt_long_rounded,
                title: 'سجل العمليات والمدفوعات',
                sub:
                    'حركات الحساب والقيود المزدوجة (سجل التسوق والطلبات داخل تبويب السوق)',
                action: TextButton(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const LedgerPage()),
                  ),
                  child: const Text('عرض القيود ←'),
                ),
              ),

              if (entries.isEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Center(
                      child: Text(
                        'لا توجد عمليات بعد — أول عملية ستظهر هنا فور تنفيذها.',
                        style: TextStyle(
                          color: A2Z.ink3Of(context),
                          fontSize: 12,
                        ),
                      ),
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
                      final isDeposit =
                          e.opType == Ops.deposit ||
                          e.opType == Ops.metalSell ||
                          e.opType == Ops.refund;
                      return ListTile(
                        dense: true,
                        leading: Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: isDeposit
                                ? A2Z.okSoftOf(context)
                                : A2Z.badSoftOf(context),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          alignment: Alignment.center,
                          child: Icon(
                            isDeposit
                                ? Icons.arrow_downward_rounded
                                : Icons.arrow_upward_rounded,
                            size: 18,
                            color: isDeposit
                                ? A2Z.okOf(context)
                                : A2Z.destructiveOf(context),
                          ),
                        ),
                        title: Text(
                          Ops.labels[e.opType] ?? e.opType,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                          ),
                        ),
                        subtitle: Text(
                          e.note.isEmpty ? e.code : e.note,
                          style: TextStyle(
                            fontSize: 11,
                            color: A2Z.ink3Of(context),
                          ),
                          maxLines: 1,
                        ),
                        trailing: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              '${isDeposit ? '+' : '−'}${Money.fmt(e.amount, withSymbol: true, cur: e.currency)}',
                              style: TextStyle(
                                color: isDeposit
                                    ? A2Z.okOf(context)
                                    : A2Z.destructiveOf(context),
                                fontWeight: FontWeight.w900,
                                fontSize: 13,
                                fontFamily: 'A2Z',
                              ),
                            ),
                            Text(
                              Dates.ago(e.createdAt),
                              style: TextStyle(
                                fontSize: 9.5,
                                color: A2Z.mutedOf(context),
                              ),
                            ),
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
                  icon: Icons.notifications_rounded,
                  title: 'آخر التنبيهات',
                  action: TextButton(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const NotificationsScreen(),
                      ),
                    ),
                    child: const Text('الكل'),
                  ),
                ),
                ...notifs.map(
                  (n) => Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      dense: true,
                      leading: Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: A2Z.primaryOf(context).withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          Icons.notifications_rounded,
                          size: 18,
                          color: A2Z.primaryOf(context),
                        ),
                      ),
                      title: Text(
                        n.title,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                      subtitle: Text(
                        n.body,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: A2Z.ink3Of(context),
                        ),
                        maxLines: 2,
                      ),
                      trailing: Text(
                        Dates.ago(n.createdAt),
                        style: TextStyle(
                          fontSize: 10,
                          color: A2Z.mutedOf(context),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// عدد أعمدة شبكة خدمات العميل وفق المساحة الفعلية المتاحة.
/// تبقى ثلاثة أعمدة على المقاسات المعتادة، مع تكيّف الهواتف الضيقة والأجهزة اللوحية.
int customerServiceColumnsForWidth(double width) {
  if (width < 300) return 2;
  if (width >= 960) return 5;
  if (width >= 680) return 4;
  return 3;
}

// دوائر الإجراءات الذهبية — v16.9.8 (REQ العميل): أعيدت كما كانت في بطاقة الرصيد
class _ActionCircleGold extends StatelessWidget {
  final dynamic icon;
  final String label;
  final VoidCallback onTap;

  const _ActionCircleGold({
    required this.icon,
    required this.label,
    required this.onTap,
  });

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
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: const Color(0xFF90CAF9).withValues(alpha: 0.5),
                      width: 1.2,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    iconData,
                    color: const Color(0xFF90CAF9),
                    size: 22,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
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
    final IconData iconData = icon is IconData
        ? icon
        : SectionHead.iconForEmoji(icon.toString());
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
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                    color: cs.onSurface,
                    height: 1.25,
                  ),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Flexible(
                child: Text(
                  sub,
                  style: TextStyle(
                    fontSize: 10.5,
                    color: cs.onSurfaceVariant,
                    height: 1.25,
                  ),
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

  const _TrustCard({
    required this.icon,
    required this.title,
    required this.sub,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final IconData iconData = icon is IconData
        ? icon
        : SectionHead.iconForEmoji(icon.toString());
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
          Text(
            title,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 12,
              color: cs.onSurface,
            ),
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          Text(
            sub,
            style: TextStyle(fontSize: 10.5, color: cs.onSurfaceVariant),
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}
