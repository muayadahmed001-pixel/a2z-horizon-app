// ============================================================
// A2Z HORIZON — بوابة العميل (الرائدة — مطابقة لـ client-portal.tsx)
// بطاقة رصيد ذهبية فاخرة + QR قابل للمسح + جيوب مصرفية متزامنة
// شبكة الخدمات الـ 12 + شريط الثقة + الواجهات الثلاث بالسحب
// الرأس الذهبي: [قائمة ☰ + إشعارات 🔔] | شعار A2Z | [اللغة AR + الثيم]
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';
import '../common/premium.dart';
import '../common/sheets.dart';
import '../notifications_screen.dart';
import 'customer_activities.dart';
import 'customer_life_pages.dart';
import 'customer_market.dart';
import 'customer_ops.dart';
import 'customer_wallet_pages.dart';
import 'customer_exchange_gift_view.dart';
import 'customer_family_pockets_view.dart';
import 'customer_split_bill_view.dart';
import 'agent_request_sheets.dart';

class CustomerPortal extends StatefulWidget {
  const CustomerPortal({super.key});

  @override
  State<CustomerPortal> createState() => _CustomerPortalState();
}

class _CustomerPortalState extends State<CustomerPortal> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  int _currentTab = 0; // 0 = الرئيسية, 1 = السوق, 2 = الأنشطة

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final me = app.me;

    if (me == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final screens = [
      _CustomerHomeTab(
        onOpenMarket: () => setState(() => _currentTab = 1),
        onOpenActivities: () => setState(() => _currentTab = 2),
      ),
      const MarketScreen(),
      CustomerActivitiesScreen(
        onOpenMarket: () => setState(() => _currentTab = 1),
      ),
    ];

    return Scaffold(
      key: _scaffoldKey,
      appBar: A2ZHeader(
        unreadCount: app.unread,
        onNotifications: () async {
          await Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationsScreen()));
          app.bump();
        },
        onMenu: () => _scaffoldKey.currentState?.openDrawer(),
        // إصلاح زر الثيم: الحالة المركزية المحفوظة بدل الحالة المحلية الوهمية
        isNight: app.isNight,
        onThemeToggle: app.toggleTheme,
      ),
      drawer: A2ZSideDrawer(
        userName: me.name,
        userPhone: me.phone,
        userRole: me.role,
        userAvatar: me.avatar,
        isVerified: me.isVerified,
        currentPortal: app.activePortal,
        availablePortals: app.availablePortals,
        onSelectPortal: (p) {
          Navigator.pop(context);
          app.setPortal(p);
        },
        onNavigate: (route) => _handleDrawerNav(context, route),
        onLogout: () async {
          Navigator.pop(context);
          final ok = await confirmMoney(
            context,
            title: 'تسجيل الخروج',
            amountLine: 'ستعود لشاشة الدخول',
            confirmLabel: 'خروج',
            danger: true,
          );
          if (!ok || !context.mounted) return;
          await context.read<AppState>().logout();
        },
      ),
      body: Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                IndexedStack(
                  index: _currentTab,
                  children: screens,
                ),

                // شريط التنقل السفلي الفاخر (3 أزرار فقط لا غير كما في Next.js)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: SafeArea(
                    top: false,
                    child: A2ZBottomNav(
                      currentIndex: _currentTab,
                      onTap: (idx) => setState(() => _currentTab = idx),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _handleDrawerNav(BuildContext context, String route) {
    Navigator.pop(context);
    Widget? page;
    switch (route) {
      case 'account':
        page = const AccountPage();
        break;
      case 'metals':
        page = const MetalsPage();
        break;
      case 'family':
        page = const CustomerFamilyPocketsView();
        break;
      case 'bills':
        page = const BillsPage();
        break;
      case 'ledger':
        page = const LedgerPage();
        break;
      case 'rewards':
        page = const RewardsPage();
        break;
      case 'consents':
        page = const ConsentsPage();
        break;
      case 'posauth':
        showPosAuthSheet(context);
        return;
    }

    if (page != null) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => page!));
    }
  }
}

// ============================================================
// تبويب الرئيسية للعميل (HomeTab — مطابقة Next.js 1:1)
// ============================================================
class _CustomerHomeTab extends StatefulWidget {
  final VoidCallback onOpenMarket;
  final VoidCallback onOpenActivities;

  const _CustomerHomeTab({required this.onOpenMarket, required this.onOpenActivities});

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
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
            children: [
              // ============ 1) شريط الحالة الرفيع ============
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: me.isVerified ? A2Z.okSoftOf(context) : A2Z.warnSoftOf(context),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: (me.isVerified ? A2Z.okOf(context) : A2Z.warnOf(context)).withValues(alpha: 0.4)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          me.isVerified ? '✓ موثق' : 'غير موثق',
                          style: TextStyle(
                            color: me.isVerified ? A2Z.okOf(context) : A2Z.warnOf(context),
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: A2Z.nightCard,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: A2Z.nightBorder),
                    ),
                    child: const Text('📍 YE', style: TextStyle(color: Color(0xFF90CAF9), fontSize: 10.5, fontWeight: FontWeight.w800)),
                  ),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: A2Z.surfaceOf(context),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: A2Z.lineOf(context)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('🛡️ أموالك محفوظة بالكامل', style: TextStyle(color: A2Z.inkSoftOf(context), fontSize: 10, fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // ============ 2) بطاقة الرصيد الملكية الزرقاء الفاخرة (Balance Card) ============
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
                    Container(
                      padding: const EdgeInsets.only(top: 14),
                      decoration: const BoxDecoration(
                        border: Border(top: BorderSide(color: Color(0x386090D0))),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          _ActionCircleGold(icon: '＋', label: 'تغذية الحساب', onTap: () => showDepositSheet(context)),
                          _ActionCircleGold(
                            icon: '🎁',
                            label: 'إهداء',
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => const CustomerExchangeGiftView(initialTab: 1)),
                            ),
                          ),
                          // «استرداد» يفتح ورقة طلب الاسترداد النقدي عبر وكيل (وليس صفحة الموافقات)
                          _ActionCircleGold(icon: '↻', label: 'استرداد', onTap: () => showAgentRefundRequestSheet(context)),
                          _ActionCircleGold(icon: '⋯', label: 'المزيد', onTap: () => _showMoreActionsSheet(context)),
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
                    onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AccountPage())),
                    child: const Text('توثيق ←', style: TextStyle(fontWeight: FontWeight.w900)),
                  ),
                ),

              // ============ 4) شبكة الخدمات الرئيسية (7 خدمات محددة حصراً) ============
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
                  _ServiceBox(icon: Icons.account_balance_wallet_rounded, label: 'شحن الرصيد', sub: 'إيداع نقدي وباقات', onTap: () => showDepositSheet(context)),
                  _ServiceBox(icon: Icons.wifi_rounded, label: 'شبكات الواي فاي', sub: 'كروت وشبكات', onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const BillsPage(initialCategory: 'إنترنت')))),
                  _ServiceBox(icon: Icons.sports_esports_rounded, label: 'شحن التطبيقات', sub: 'ألعاب واشتراكات', onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const BillsPage(initialCategory: 'ألعاب وتطبيقات')))),
                  _ServiceBox(icon: Icons.workspace_premium_rounded, label: 'الذهب والفضة', sub: 'خزنة المعادن', onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MetalsPage()))),
                  _ServiceBox(icon: Icons.card_giftcard_rounded, label: 'الإحالة والمكافآت', sub: 'باقات وأرباح', onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RewardsPage()))),
                  _ServiceBox(icon: Icons.family_restroom_rounded, label: 'الحساب العائلي', sub: 'مخصصات ورقابة', onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const FamilyPage()))),
                  _ServiceBox(icon: Icons.qr_code_scanner_rounded, label: 'امسح وادفع', sub: 'QR نقاط البيع', onTap: () => showQrPaymentDialog(context, phone: me.phone, name: me.name)),
                  _ServiceBox(icon: Icons.store_mall_directory_rounded, label: 'شحن عبر وكيل', sub: 'تغذية واسترداد نقدي', onTap: () => showAgentFundRequestSheet(context)),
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

  void _showMoreActionsSheet(BuildContext context) {
    // v15.4.2: عقد الورقة الموحد — كان القائمة الطويلة (~9 عناصر) تُقص عند نصف الشاشة
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => A2ZSheetBody(
        showDragHandle: false, // مقبض الـ Material (من الثيم) يكفي — كان مقبضان متراكبان
        title: 'إجراءات وعمليات إضافية',
        scrollPaddingHorizontal: 4,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListTile(
                leading: const Text('⇄', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
                title: const Text('تحويل أموال لعميل آخر', style: TextStyle(fontWeight: FontWeight.w800)),
                subtitle: const Text('تحويل فوري برقم الهاتف', style: TextStyle(fontSize: 11.5)),
                onTap: () {
                  Navigator.pop(ctx);
                  showTransferSheet(context);
                },
              ),
              ListTile(
                leading: const Text('🏧', style: TextStyle(fontSize: 22)),
                title: const Text('سحب نقدي من الرصيد', style: TextStyle(fontWeight: FontWeight.w800)),
                subtitle: const Text('سحب عبر بنك الأمانة أو الصراف', style: TextStyle(fontSize: 11.5)),
                onTap: () {
                  Navigator.pop(ctx);
                  showWithdrawSheet(context);
                },
              ),
              ListTile(
                leading: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(color: const Color(0xFFECFDF5), borderRadius: BorderRadius.circular(10)),
                  alignment: Alignment.center,
                  child: const Icon(Icons.store_mall_directory_rounded, color: Color(0xFF059669), size: 20),
                ),
                title: const Text('تغذية عبر وكيل', style: TextStyle(fontWeight: FontWeight.w800)),
                subtitle: const Text('سلّم الوكيل نقدياً أو بنكياً وهو يغذي حسابك', style: TextStyle(fontSize: 11.5)),
                onTap: () {
                  Navigator.pop(ctx);
                  showAgentFundRequestSheet(context);
                },
              ),
              ListTile(
                leading: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(color: const Color(0xFFFFF7ED), borderRadius: BorderRadius.circular(10)),
                  alignment: Alignment.center,
                  child: const Icon(Icons.local_atm_rounded, color: Color(0xFFC2410C), size: 20),
                ),
                title: const Text('استرداد نقدي من وكيل', style: TextStyle(fontWeight: FontWeight.w800)),
                subtitle: const Text('حوّل بقايا رصيدك نقداً من أي وكيل — سيولة فورية', style: TextStyle(fontSize: 11.5)),
                onTap: () {
                  Navigator.pop(ctx);
                  showAgentRefundRequestSheet(context);
                },
              ),
              ListTile(
                leading: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(color: const Color(0xFFEFF6FF), borderRadius: BorderRadius.circular(10)),
                  alignment: Alignment.center,
                  child: const Icon(Icons.receipt_long_rounded, color: Color(0xFF1976D2), size: 20),
                ),
                title: const Text('طلباتي لدى الوكلاء', style: TextStyle(fontWeight: FontWeight.w800)),
                subtitle: const Text('متابعة طلبات التغذية والاسترداد وإلغاء المعلق منها', style: TextStyle(fontSize: 11.5)),
                onTap: () {
                  Navigator.pop(ctx);
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const MyAgentRequestsPage()));
                },
              ),
              ListTile(
                leading: const Text('💱', style: TextStyle(fontSize: 22)),
                title: const Text('تبديل العملات (صرافة)', style: TextStyle(fontWeight: FontWeight.w800)),
                subtitle: const Text('تبديل فوري بسعر الصرف المعتمد والقيد المزدوج', style: TextStyle(fontSize: 11.5)),
                onTap: () {
                  Navigator.pop(ctx);
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const CustomerExchangeGiftView(initialTab: 0)));
                },
              ),
              ListTile(
                leading: const Text('🔐', style: TextStyle(fontSize: 22)),
                title: const Text('توليد رمز تفويض نقطة البيع POS', style: TextStyle(fontWeight: FontWeight.w800)),
                subtitle: const Text('رمز سري مؤقت صالح لـ 5 دقائق', style: TextStyle(fontSize: 11.5)),
                onTap: () {
                  Navigator.pop(ctx);
                  showPosAuthSheet(context);
                },
              ),
              ListTile(
                leading: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(color: const Color(0xFFEFF6FF), borderRadius: BorderRadius.circular(10)),
                  alignment: Alignment.center,
                  child: const Icon(Icons.call_split_rounded, color: Color(0xFF1976D2), size: 20),
                ),
                title: const Text('تقسيم الفاتورة والدفع الجماعي', style: TextStyle(fontWeight: FontWeight.w800)),
                subtitle: const Text('قسّم فاتورة المطعم أو النزهة وادفع حصتك بنقرة', style: TextStyle(fontSize: 11.5)),
                onTap: () {
                  Navigator.pop(ctx);
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const CustomerSplitBillView()));
                },
              ),
              ListTile(
                leading: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(color: const Color(0xFFFFFBEB), borderRadius: BorderRadius.circular(10)),
                  alignment: Alignment.center,
                  child: const Icon(Icons.storefront_rounded, color: Color(0xFFD97706), size: 20),
                ),
                title: const Text('انضم بنشاطك — سجّل منشأتك التجارية', style: TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF0D47A1))),
                subtitle: const Text('سجّل متجرك أو مركزك التجاري وانطلق بالمبيعات', style: TextStyle(fontSize: 11.5)),
                onTap: () {
                  Navigator.pop(ctx);
                  JoinFlowSheet.show(context);
                },
              ),
              ListTile(
                leading: const Text('🛡️', style: TextStyle(fontSize: 22)),
                title: const Text('الضمان المالي المعلق (P2P Escrow)', style: TextStyle(fontWeight: FontWeight.w800)),
                subtitle: const Text('حجز مبلغ المعاملة بأمان حتى استلام وفحص البضاعة', style: TextStyle(fontSize: 11.5)),
                onTap: () {
                  Navigator.pop(ctx);
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const EscrowPage()));
                },
              ),
              ListTile(
                leading: const Text('🔄', style: TextStyle(fontSize: 22)),
                title: const Text('الحوالات الدورية المجدولة', style: TextStyle(fontWeight: FontWeight.w800)),
                subtitle: const Text('جدولة مصاريف شهرية أو أسبوعية تلقائية', style: TextStyle(fontSize: 11.5)),
                onTap: () {
                  Navigator.pop(ctx);
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const RecurringPage()));
                },
              ),
              ListTile(
                leading: const Text('📍', style: TextStyle(fontSize: 22)),
                title: const Text('عناويني المحفوظة للتوصيل', style: TextStyle(fontWeight: FontWeight.w800)),
                subtitle: const Text('إدارة مواقع المنزل والعمل وتعيين العنوان الافتراضي', style: TextStyle(fontSize: 11.5)),
                onTap: () {
                  Navigator.pop(ctx);
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const SavedAddressesPage()));
                },
              ),
            ],
          ),
        ),
    );
  }
}

// دوائر الإجراءات الذهبية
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
