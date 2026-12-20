// ============================================================
// A2Z HORIZON — مركز حسابي والملف الشخصي وتوثيق الهوية (مطابقة Next.js 1:1)
// client-account.tsx: AccountTab + ProfileSheet + KycSheet
// ============================================================
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:provider/provider.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../../core/constants.dart';
import '../../core/pay_pin.dart';
import '../common/geo_qr_views.dart';
import '../common/image_pick_sheet.dart';
import '../common/security_center.dart';
import '../common/settings.dart';
import '../common/widgets.dart';
import 'customer_account_widgets.dart';
import 'customer_life_pages.dart';
import 'customer_market.dart';
import 'customer_support_about_view.dart';
import 'customer_wallet_pages.dart';
import 'display_name_sheet.dart';

/// الشاشة الرئيسية لمركز حسابي (مطابقة لـ AccountTab في Next.js)
class CustomerAccountView extends StatefulWidget {
  const CustomerAccountView({super.key});

  @override
  State<CustomerAccountView> createState() => _CustomerAccountViewState();
}

class _CustomerAccountViewState extends State<CustomerAccountView> {
  List<Pocket> _pockets = [];
  int _rewardPoints = 0;
  bool _loading = true;

  /// عملة الدفع المخصصة (REQ العميل 30/11) — '' = من أي جيب
  String _payCur = '';
  String _payPinState = 'غير مفعّل — اضغط للتفعيل';

  @override
  void initState() {
    super.initState();
    _loadData();
    _loadPayPrefs();
  }

  Future<void> _loadPayPrefs() async {
    final app = context.read<AppState>();
    try {
      final cur = await app.repo.getSetting(SettingsKeys.payPocketCurrency);
      final pinOn = await PayPin.enabled;
      if (mounted) {
        setState(() {
          _payCur = cur ?? '';
          _payPinState = pinOn
              ? 'مفعّل — يُطلب عند دفع الفواتير والطلبات'
              : 'غير مفعّل — اضغط للتفعيل';
        });
      }
    } catch (_) {}
  }

  /// ورقة اختيار عملة الدفع — تُفوَّض للدالة العامة showPayCurrencySheet
  /// (التي تقرأ الجيوب من AppState.userPockets) ثم تُحدّث تفضيلات هذه الشاشة
  Future<void> _openPayCurrencySheet(AppState app) async {
    await showPayCurrencySheet(context, app);
    if (mounted) await _loadPayPrefs();
  }

  Future<void> _loadData() async {
    final app = context.read<AppState>();
    final me = app.me;
    if (me == null) return;

    try {
      final p = await app.repo.pockets(me.id);
      final r = await app.repo.rewardPoints(me.id);
      if (mounted) {
        setState(() {
          _pockets = p;
          _rewardPoints = r;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _loading = false);
        toast(context, 'تعذر تحميل بيانات الحساب', error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final me = app.me;

    if (me == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final kycOk = me.isVerified;
    final pocketCount = _pockets.length;
    final uniqueCurrencies = _pockets
        .map((p) => p.currency)
        .where((c) => c != null && c.isNotEmpty)
        .toSet()
        .length;

    return Scaffold(
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(60),
        child: Container(
          decoration: BoxDecoration(
            color: A2Z.surfaceOf(context),
            border: Border(bottom: BorderSide(color: A2Z.lineOf(context))),
          ),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  InkWell(
                    onTap: () => Navigator.pop(context),
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: A2Z.surfaceOf(context),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: A2Z.lineOf(context)),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        Icons.arrow_forward_ios,
                        size: 16,
                        color: A2Z.inkOf(context),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'حسابي والتوثيق',
                      style: TextStyle(
                        fontFamily: 'A2Z',
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: A2Z.inkOf(context),
                      ),
                    ),
                  ),
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: A2Z.primaryOf(context).withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      Icons.person_rounded,
                      size: 20,
                      color: A2Z.primaryOf(context),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: () async {
                await app.refresh();
                await _loadData();
              },
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  // بطاقة الملف الشخصي الفاخرة (الجراديانت الملكي)
                  _buildProfileHeroCard(
                    me,
                    kycOk,
                    pocketCount,
                    uniqueCurrencies,
                  ),
                  const SizedBox(height: 14),

                  // قائمة الإعدادات (الحساب)
                  _buildSectionCard(
                    title: 'الحساب',
                    children: [
                      A2ZSettingRow(
                        icon: '👤',
                        label: 'الملف الشخصي',
                        sub: 'الاسم والهاتف والدولة',
                        onClick: () => _openProfile(me, pocketCount),
                      ),
                      Divider(
                        height: 1,
                        indent: 64,
                        color: A2Z.lineOf(context),
                      ),
                      A2ZSettingRow(
                        icon: '🛡️',
                        label: 'توثيق الهوية',
                        sub: kycOk
                            ? 'هويتك موثقة بالكامل'
                            : (kKycStatusAr[me.kyc] ?? me.kyc),
                        badge: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: kycOk
                                ? A2Z.okSoftOf(context)
                                : A2Z.warnSoftOf(context),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            kycOk ? 'موثّق' : 'مطلوب',
                            style: TextStyle(
                              fontFamily: 'A2Z',
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: kycOk
                                  ? A2Z.okOf(context)
                                  : A2Z.warnOf(context),
                            ),
                          ),
                        ),
                        onClick: () => _openKyc(me),
                      ),
                      Divider(
                        height: 1,
                        indent: 64,
                        color: A2Z.lineOf(context),
                      ),
                      A2ZSettingRow(
                        icon: '🔐',
                        label: 'الأمان وكلمة المرور',
                        sub:
                            'مركز الأمان الكامل: رمز الدفع، كلمة المرور، التوثيق، والجلسة',
                        onClick: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const A2ZSecurityCenter(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // بانر الحساب العائلي المؤقت (REQ العميل 30/11)
                  if (me.provisional)
                    Container(
                      margin: const EdgeInsets.only(bottom: 14),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: A2Z.warnSoftOf(context),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: A2Z.warnOf(context).withValues(alpha: 0.45),
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.family_restroom_rounded,
                            size: 20,
                            color: A2Z.warnOf(context),
                          ),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'حسابك عائلي مؤقت أنشأه رب الأسرة — يمكنك الشراء والمصروف فقط، والتغذية من رب الأسرة حصراً. وثّق حسابك (بطاقة/جواز/رخصة + سيلفي) لفتح الاسترداد النقدي والتغذية من أي قناة.',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: A2Z.warnOf(context),
                                fontWeight: FontWeight.w700,
                                height: 1.55,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                  // الدفع والخصوصية — إعدادات الدفع واسم العرض ورمز الدفع (REQ العميل 30/11)
                  _buildSectionCard(
                    title: 'الدفع والخصوصية',
                    children: [
                      A2ZSettingRow(
                        icon: '🪙',
                        label: 'عملة الدفع',
                        sub: _payCur.isEmpty
                            ? 'من أي جيب (تلقائي)'
                            : 'جيب مخصص — $_payCur',
                        onClick: () => _openPayCurrencySheet(app),
                      ),
                      Divider(
                        height: 1,
                        indent: 64,
                        color: A2Z.lineOf(context),
                      ),
                      A2ZSettingRow(
                        icon: '🏷️',
                        label: 'اسم العرض',
                        sub: (me.shownName == me.name)
                            ? 'يظهر اسمك الكامل — اضغط لإخفاء أجزاء منه'
                            : 'يظهر: ${me.shownName}',
                        onClick: () => showDisplayNameSheet(context),
                      ),
                      Divider(
                        height: 1,
                        indent: 64,
                        color: A2Z.lineOf(context),
                      ),
                      A2ZSettingRow(
                        icon: '🔑',
                        label: 'رمز الدفع السري',
                        sub: _payPinState,
                        onClick: () async {
                          final ok = await PayPin.showSetPinSheet(
                            context,
                            intro:
                                'رمز من 6 أرقام يُطلب عند دفع الفواتير والطلبات — نفس الرمز للكل',
                          );
                          if (ok && mounted) {
                            await _loadPayPrefs();
                            toast(
                              context,
                              'حُفظ رمز الدفع — سيُطلب عند دفع الفواتير والطلبات',
                            );
                          }
                        },
                      ),
                      Divider(
                        height: 1,
                        indent: 64,
                        color: A2Z.lineOf(context),
                      ),
                      A2ZSettingRow(
                        icon: '📍',
                        label: 'عناويني المحفوظة للتوصيل',
                        sub:
                            'إدارة مواقع المنزل والعمل وتعيين العنوان الافتراضي',
                        onClick: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const SavedAddressesPage(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // قائمة خدماتي
                  _buildSectionCard(
                    title: 'خدماتي',
                    children: [
                      A2ZSettingRow(
                        icon: '💳',
                        label: 'محفظتي والمعادن',
                        sub: '$pocketCount جيوب + خزنة الذهب والفضة',
                        onClick: () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const MetalsPage()),
                        ),
                      ),
                      Divider(
                        height: 1,
                        indent: 64,
                        color: A2Z.lineOf(context),
                      ),
                      A2ZSettingRow(
                        icon: '🛍️',
                        label: 'السوق والطلبات',
                        sub: 'تسوق واسأل عن طلباتك',
                        onClick: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const MarketScreen(),
                          ),
                        ),
                      ),
                      Divider(
                        height: 1,
                        indent: 64,
                        color: A2Z.lineOf(context),
                      ),
                      A2ZSettingRow(
                        icon: '👨‍👩‍👧',
                        label: 'العائلة',
                        sub: 'المجموعات والتغذية العائلية',
                        onClick: () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const FamilyPage()),
                        ),
                      ),
                      Divider(
                        height: 1,
                        indent: 64,
                        color: A2Z.lineOf(context),
                      ),
                      A2ZSettingRow(
                        icon: '🧾',
                        label: 'سداد الفواتير',
                        sub: 'المزودون والمفضلة والسجل',
                        onClick: () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const BillsPage()),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // قائمة النشاط
                  _buildSectionCard(
                    title: 'النشاط',
                    children: [
                      A2ZSettingRow(
                        icon: '🎁',
                        label: 'مكافآتي',
                        sub:
                            '$_rewardPoints نقطة ≈ ${Money.fmt(_rewardPoints * 100, cur: 'USD')}\$',
                        onClick: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const RewardsPage(),
                          ),
                        ),
                      ),
                      Divider(
                        height: 1,
                        indent: 64,
                        color: A2Z.lineOf(context),
                      ),
                      A2ZSettingRow(
                        icon: '📒',
                        label: 'سجل العمليات',
                        sub: 'كل حركة مالية قمت بها',
                        onClick: () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const LedgerPage()),
                        ),
                      ),
                      Divider(
                        height: 1,
                        indent: 64,
                        color: A2Z.lineOf(context),
                      ),
                      A2ZSettingRow(
                        icon: '🔔',
                        label: 'موافقاتي',
                        sub: 'طلبات الاسترداد بانتظار قرارك',
                        onClick: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const ConsentsPage(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // قائمة الدعم والمعلومات
                  _buildSectionCard(
                    title: 'الدعم والمعلومات',
                    children: [
                      A2ZSettingRow(
                        icon: '💬',
                        label: 'الدعم والمساعدة',
                        sub: 'رقم الدعم والأسئلة الشائعة',
                        onClick: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const CustomerSupportView(),
                          ),
                        ),
                      ),
                      Divider(
                        height: 1,
                        indent: 64,
                        color: A2Z.lineOf(context),
                      ),
                      A2ZSettingRow(
                        icon: 'ℹ️',
                        label: 'حول المنصة',
                        sub: 'كيف نحمي أموالك',
                        onClick: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const CustomerAboutView(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // الإعدادات العامة المشتركة — نفس مجموعة الإعدادات في كل الأدوار
                  // (الثيم، الإشعارات، تبديل البوابة، الدعم، الخروج المؤكد) + الإصدار
                  const A2ZCommonSettings(portalLabel: 'العميل'),
                  const A2ZVersionFooter(),
                  const SizedBox(height: 30),
                ],
              ),
            ),
    );
  }

  Widget _buildProfileHeroCard(
    User me,
    bool kycOk,
    int pocketCount,
    int uniqueCurrencies,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: A2Z.lineOf(context)),
        boxShadow: [
          BoxShadow(
            color: A2Z.primaryOf(context).withValues(alpha: 0.08),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          // لوحة التدرج الأزرق الملكي
          Container(
            padding: const EdgeInsets.all(20),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Color(0xFF42A5F5),
                  Color(0xFF1976D2),
                  Color(0xFF0D47A1),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    // أيقونة الحرف الأول
                    Container(
                      width: 62,
                      height: 62,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF60A5FA), Color(0xFF0284C7)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.35),
                          width: 2,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.2),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        me.name.isNotEmpty ? me.name.characters.first : 'A',
                        style: const TextStyle(
                          fontFamily: 'A2Z',
                          fontSize: 26,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            me.name,
                            style: const TextStyle(
                              fontFamily: 'A2Z',
                              fontSize: 16.5,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            me.phone,
                            style: TextStyle(
                              fontFamily: 'A2Z',
                              fontSize: 12,
                              color: Colors.white.withValues(alpha: 0.85),
                              fontWeight: FontWeight.w600,
                            ),
                            textDirection: TextDirection.ltr,
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Text(
                                kCountryAr[me.country] ?? me.country,
                                style: TextStyle(
                                  fontFamily: 'A2Z',
                                  fontSize: 11,
                                  color: Colors.white.withValues(alpha: 0.9),
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                ),
                                child: Text(
                                  '•',
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.5),
                                  ),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: kycOk
                                      ? A2Z
                                            .okOf(context)
                                            .withValues(alpha: 0.25)
                                      : A2Z
                                            .warnOf(context)
                                            .withValues(alpha: 0.25),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: kycOk
                                        ? A2Z
                                              .okOf(context)
                                              .withValues(alpha: 0.6)
                                        // v16.39: رمز تحذير الهوية (يتكيف داكناً/فاتحاً) بدل الكهرماني الدخيل
                                        : A2Z
                                              .warnOf(context)
                                              .withValues(alpha: 0.6),
                                  ),
                                ),
                                child: Text(
                                  kKycStatusAr[me.kyc] ?? me.kyc,
                                  style: const TextStyle(
                                    fontFamily: 'A2Z',
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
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

                // شريط حالة الحساب: 3 مربعات زجاجية
                Row(
                  children: [
                    _buildGlassStatTile('💳', 'الجيوب', '$pocketCount'),
                    const SizedBox(width: 8),
                    _buildGlassStatTile('🎁', 'نقاطي', '$_rewardPoints'),
                    const SizedBox(width: 8),
                    _buildGlassStatTile('🌍', 'العملات', '$uniqueCurrencies'),
                  ],
                ),
              ],
            ),
          ),

          // دعوة التوثيق إن لم يوثق
          if (!kycOk) ...[
            InkWell(
              onTap: () => _openKyc(me),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [A2Z.warnSoftOf(context), A2Z.surfaceOf(context)],
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                  ),
                  border: Border(top: BorderSide(color: A2Z.lineOf(context))),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          // v16.39: تدرج ذهب الهوية بدل البرتقالي الدخيل لشعار الدرج
                          colors: [A2Z.gold, A2Z.goldDark],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      alignment: Alignment.center,
                      child: const Icon(
                        Icons.shield_rounded,
                        size: 18,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            me.isRejected
                                ? 'أعد تقديم التوثيق'
                                : 'وثّق حسابك الآن',
                            style: TextStyle(
                              fontFamily: 'A2Z',
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              color: A2Z.inkOf(context),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            me.isRejected
                                ? 'سبب الرفض: ${me.kycRejectionReason ?? "غير محدد"}'
                                : 'ارفع سقوف التحويل وفعّل كل الخدمات',
                            style: TextStyle(
                              fontFamily: 'A2Z',
                              fontSize: 10.5,
                              color: A2Z.warnOf(context),
                              fontWeight: FontWeight.w500,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      Icons.arrow_forward_ios,
                      size: 14,
                      color: A2Z.warnOf(context),
                    ), // RTL: يشير يساراً = «اذهب»,
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildGlassStatTile(String icon, String label, String value) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
        ),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(icon, style: const TextStyle(fontSize: 12)),
                const SizedBox(width: 4),
                Text(
                  label,
                  style: TextStyle(
                    fontFamily: 'A2Z',
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: Colors.white.withValues(alpha: 0.85),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: const TextStyle(
                fontFamily: 'A2Z',
                fontSize: 15,
                fontWeight: FontWeight.w900,
                color: Colors.white,
              ),
              textDirection: TextDirection.ltr,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionCard({
    required String title,
    required List<Widget> children,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: A2Z.lineOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 16, top: 12, bottom: 4),
            child: Text(
              title,
              style: TextStyle(
                fontFamily: 'A2Z',
                fontSize: 11,
                fontWeight: FontWeight.w900,
                color: A2Z.mutedOf(context),
                letterSpacing: 0.5,
              ),
            ),
          ),
          ...children,
        ],
      ),
    );
  }

  void _openProfile(User me, int pocketCount) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CustomerProfileScreen(me: me, pocketCount: pocketCount),
      ),
    );
  }

  void _openKyc(User me) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CustomerKycScreen(
          me: me,
          onKycSubmitted: () async {
            await context.read<AppState>().refresh();
            await _loadData();
          },
        ),
      ),
    );
  }
}

/// الاسم المستعار المتوافق مع شاشات ومسارات التطبيق الأخرى
typedef AccountPage = CustomerAccountView;

/// ورقة اختيار عملة الدفع (عامة — تُستخدم من مركز الحساب ومن تبويب الإعدادات):
/// من أي جيب يدفع تلقائياً من الجيب المتاح، أو اختر جيباً مخصصاً بعملة واحدة
Future<void> showPayCurrencySheet(BuildContext context, AppState app) async {
  final curs = app.userPockets
      .map((p) => p.currency)
      .whereType<String>()
      .toSet()
      .toList();
  String current = '';
  try {
    current = await app.repo.getSetting(SettingsKeys.payPocketCurrency) ?? '';
  } catch (_) {}
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: Theme.of(context).colorScheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'عملة الدفع',
              style: TextStyle(
                fontFamily: 'A2Z',
                fontWeight: FontWeight.w900,
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'من أي جيب يدفع تلقائياً من الجيب المتاح، أو اختر جيباً مخصصاً بعملة واحدة',
              style: TextStyle(
                fontSize: 11.5,
                color: A2Z.ink3Of(context),
                height: 1.5,
              ),
            ),
            const SizedBox(height: 12),
            ListTile(
              onTap: () async {
                Navigator.pop(ctx);
                await app.repo.saveSetting(SettingsKeys.payPocketCurrency, '');
              },
              leading: Icon(
                current.isEmpty
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_off_rounded,
                color: A2Z.primary,
              ),
              title: const Text(
                'من أي جيب (تلقائي)',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
              ),
            ),
            for (final c in curs)
              ListTile(
                onTap: () async {
                  Navigator.pop(ctx);
                  await app.repo.saveSetting(SettingsKeys.payPocketCurrency, c);
                },
                leading: Icon(
                  current == c
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_off_rounded,
                  color: A2Z.primary,
                ),
                title: Text(
                  'جيب مخصص — $c',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

// ============================================================
// شاشة الملف الشخصي (مطابقة لـ ProfileSheet في Next.js)
// ============================================================
class CustomerProfileScreen extends StatelessWidget {
  final User me;
  final int pocketCount;

  const CustomerProfileScreen({
    super.key,
    required this.me,
    required this.pocketCount,
  });

  @override
  Widget build(BuildContext context) {
    return A2ZMiniScreen(
      title: 'الملف الشخصي',
      icon: '👤',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: A2Z.surfaceOf(context),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: A2Z.lineOf(context)),
            ),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Semantics(
                    image: true,
                    label: 'الصورة الرمزية لـ ${me.shownName}',
                    child: CircleAvatar(
                      radius: 30,
                      backgroundColor: A2Z
                          .primaryOf(context)
                          .withValues(alpha: 0.12),
                      child: Text(
                        me.avatar.trim().isEmpty ? '👤' : me.avatar.trim(),
                        style: const TextStyle(fontSize: 30),
                      ),
                    ),
                  ),
                ),
                A2ZKVRow(label: 'الاسم الكامل', value: me.name),
                Divider(height: 1, color: A2Z.lineOf(context)),
                A2ZKVRow(label: 'رقم الهاتف', value: me.phone, ltr: true),
                Divider(height: 1, color: A2Z.lineOf(context)),
                A2ZKVRow(
                  label: 'الدولة',
                  value: kCountryAr[me.country] ?? me.country,
                ),
                Divider(height: 1, color: A2Z.lineOf(context)),
                A2ZKVRow(
                  label: 'حالة التوثيق',
                  value: kKycStatusAr[me.kyc] ?? me.kyc,
                ),
                Divider(height: 1, color: A2Z.lineOf(context)),
                A2ZKVRow(label: 'عدد الجيوب', value: '$pocketCount'),
              ],
            ),
          ),
          const SizedBox(height: 14),
          const A2ZBanner(
            icon: '🔒',
            title: 'بياناتك محمية',
            text:
                'تعديل الاسم ورقم الهاتف يتطلب مراجعة الامتثال — تواصل مع الدعم لطلبه، حفاظاً على معادلة «الأصول = الالتزامات» وسلامة هويتك.',
            tone: 'info',
          ),
        ],
      ),
    );
  }
}

// ============================================================
// شاشة توثيق الهوية KYC (مطابقة لـ KycSheet في Next.js)
// ============================================================
class CustomerKycScreen extends StatefulWidget {
  final User me;
  final Future<void> Function() onKycSubmitted;

  const CustomerKycScreen({
    super.key,
    required this.me,
    required this.onKycSubmitted,
  });

  @override
  State<CustomerKycScreen> createState() => _CustomerKycScreenState();
}

class _CustomerKycScreenState extends State<CustomerKycScreen> {
  // ============================================================
  // v16.9.2 (REQ العميل): معالج توثيق بنمط المحافظ اليمنية
  // (محفظتي + جيب + كاش ONE): خطوات مرقّمة —
  // 1 نوع المستند ← 2 صور المستند أمامي/خلفي ← 3 سيلفي حيوية
  // ← 4 بيانات المستند والعنوان ← مراجعة يدوية 24 ساعة + متابعة واتساب
  // ============================================================
  final TextEditingController _docCtrl = TextEditingController();
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _cityCtrl = TextEditingController(text: 'صنعاء');
  final TextEditingController _streetCtrl = TextEditingController();
  final TextEditingController _detailsCtrl = TextEditingController();

  static const Map<String, String> _docTypes = {
    'NATIONAL_ID': 'بطاقة شخصية',
    'PASSPORT': 'جواز سفر',
    'DRIVER_LICENSE': 'رخصة سواقة',
  };
  static const Map<String, String> _docTypeSubs = {
    'NATIONAL_ID': 'الجهتان الأمامية والخلفية إلزاميتان',
    'PASSPORT': 'صفحة البيانات — الجهة الخلفية اختيارية',
    'DRIVER_LICENSE': 'الوجهان إلزاميان',
  };

  int _step = 0; // 0 نوع المستند • 1 صور المستند • 2 سيلفي حيوية • 3 البيانات
  String _docType = 'NATIONAL_ID';
  String? _frontRef; // الجهة الأمامية للمستند — data:image/jpeg;base64,…
  String? _backRef; // الجهة الخلفية للمستند
  String? _selfieRef; // السيلفي الحيوية (الوجه مع المستند في اليد)
  bool _imgBusy = false; // صورة قيد الالتقاط الآن
  bool _loading = false;
  String _error = '';
  bool _done = false;

  bool get _backRequired => _docType != 'PASSPORT';

  /// الإحداثيات التي يختارها المستخدم فعلاً من الخريطة (لا إحداثيات مفترضة)
  double? _gpsLat;
  double? _gpsLng;

  bool get _gpsCaptured => _gpsLat != null && _gpsLng != null;

  bool get _nameReady => _nameCtrl.text.trim().length >= 3;
  bool get _docReady => _docCtrl.text.trim().length >= 4;
  bool get _frontReady => _frontRef != null;
  bool get _backReady => _backRef != null || !_backRequired;
  bool get _selfieReady => _selfieRef != null;

  @override
  void initState() {
    super.initState();
    _nameCtrl.text = widget.me.name;
  }

  void _openMapPicker() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => A2ZMapPickerSheet(
        initialLat: _gpsLat ?? kYemenDefaultLat,
        initialLng: _gpsLng ?? kYemenDefaultLng,
        onConfirm: (loc) {
          if (!mounted) return;
          setState(() {
            _gpsLat = loc.lat;
            _gpsLng = loc.lng;
          });
        },
      ),
    );
  }

  @override
  void dispose() {
    _docCtrl.dispose();
    _nameCtrl.dispose();
    _cityCtrl.dispose();
    _streetCtrl.dispose();
    _detailsCtrl.dispose();
    super.dispose();
  }

  /// التقاط صورة واحدة (أمامي/خلفي/سيلفي) — ورقة اختيار المصدر: معرض أو كاميرا؛
  /// تُصغَّر وتُضغط ثم تُحفظ Base64 — آلية المحافظ: صورة واضحة ≤ 200KB
  Future<void> _pickImage(String kind) async {
    setState(() => _imgBusy = true);
    try {
      // v16.16.1: ورقة اختيار المصدر — المعرض أو الكاميرا (طلب العميل)
      final f = await A2ZImagePick.pick(
        context,
        maxWidth: 720,
        imageQuality: 70,
      );
      if (f == null) {
        if (mounted) setState(() => _imgBusy = false);
        return;
      }
      final bytes = await f.readAsBytes();
      if (bytes.length > 200 * 1024) {
        if (mounted) {
          setState(() {
            _imgBusy = false;
            _error =
                'حجم الصورة كبير — أعد التصوير بإضاءة أفضل أو اختر صورة أصغر';
          });
        }
        return;
      }
      if (mounted) {
        setState(() {
          final ref = 'data:image/jpeg;base64,${base64Encode(bytes)}';
          if (kind == 'front') _frontRef = ref;
          if (kind == 'back') _backRef = ref;
          if (kind == 'selfie') _selfieRef = ref;
          _imgBusy = false;
          _error = '';
        });
      }
    } catch (_) {
      if (mounted) setState(() => _imgBusy = false);
    }
  }

  bool get _stepValid {
    switch (_step) {
      case 0:
        return true;
      case 1:
        return _frontReady && _backReady;
      case 2:
        return _selfieReady;
      default:
        return _nameReady && _docReady;
    }
  }

  Future<void> _submit() async {
    if (!_stepValid) return;
    final doc = _docCtrl.text.trim();
    final fullName = _nameCtrl.text.trim();

    final app = context.read<AppState>();
    setState(() {
      _loading = true;
      _error = '';
    });

    // الخادم أولاً (AppState.submitKyc) ثم حفظ محلي عند انقطاع الاتصال
    OpResult res;
    try {
      res = await app.submitKyc(
        doc,
        documentType: _docType,
        documentNumber: doc,
        selfieRef: _selfieRef,
        frontRef: _frontRef,
        backRef: _backRef,
        fullName: fullName,
      );
    } catch (_) {
      res = OpResult(false, 'تعذر إرسال طلب التوثيق الآن — حاول مرة أخرى');
    }

    if (!mounted) return;

    if (!res.ok) {
      setState(() {
        _loading = false;
        _error = res.message;
      });
      toast(context, res.message, error: true);
      return;
    }

    toast(context, res.message);

    // حفظ العنوان والموقع الجغرافي ضمن توثيق المستخدم (Part 5 Rule 4)
    if (_streetCtrl.text.trim().isNotEmpty ||
        _detailsCtrl.text.trim().isNotEmpty ||
        _gpsCaptured) {
      final detailsText = _detailsCtrl.text.trim().isEmpty
          ? 'الموقع الجغرافي الموثق'
          : _detailsCtrl.text.trim();
      final coordsText = _gpsCaptured
          ? ' — الإحداثيات المختارة من الخريطة: ${_gpsLat!.toStringAsFixed(5)}, ${_gpsLng!.toStringAsFixed(5)}'
          : '';
      await app.orders.saveDeliveryAddress(
        userId: widget.me.id,
        label: 'العنوان الموثق',
        city: _cityCtrl.text.trim().isEmpty ? 'صنعاء' : _cityCtrl.text.trim(),
        street: _streetCtrl.text.trim().isEmpty
            ? 'الشارع العام'
            : _streetCtrl.text.trim(),
        details: '$detailsText$coordsText',
        emoji: '📍',
      );
    }

    await widget.onKycSubmitted();
    if (!mounted) return;
    setState(() {
      _loading = false;
      _done = true;
    });
  }

  /// متابعة واتساب الدعم (نمط المحافظ اليمنية — مراجعة يدوية + تابع واتساب)
  Future<void> _openWhatsApp() async {
    final uri = Uri.parse(
      'https://wa.me/9678008005?text=${Uri.encodeComponent('مرحباً، لدي استفسار عن طلب توثيق هويتي في A2Z')}',
    );
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened && mounted) {
        toast(context, 'لا يوجد تطبيق لفتح واتساب', error: true);
      }
    } catch (_) {
      if (mounted) toast(context, 'لا يوجد تطبيق لفتح واتساب', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAlreadySubmitted = widget.me.isSubmitted || _done;

    return A2ZMiniScreen(
      title: 'توثيق الهوية (KYC)',
      icon: '🛡️',
      child: isAlreadySubmitted ? _buildSubmittedView() : _buildWizard(),
    );
  }

  // ============ شريط الخطوات (نمط المحافظ: 1 ← 2 ← 3 ← 4) ============
  Widget _buildStepper() {
    const steps = ['نوع المستند', 'صور المستند', 'سيلفي حيوية', 'البيانات'];
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: A2Z.lineOf(context)),
      ),
      child: Row(
        children: [
          for (var i = 0; i < steps.length; i++) ...[
            if (i > 0)
              Expanded(
                child: Container(
                  height: 2,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  color: i <= _step ? A2Z.primary : A2Z.lineOf(context),
                ),
              ),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    color: i < _step
                        ? A2Z.okOf(context)
                        : i == _step
                        ? A2Z.primaryOf(context)
                        : A2Z.softBgOf(context),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: i <= _step
                          ? Colors.transparent
                          : A2Z.lineOf(context),
                      width: 1.2,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: i < _step
                      ? Icon(
                          Icons.check_rounded,
                          size: 15,
                          color: Theme.of(context).colorScheme.onPrimary,
                        )
                      : Text(
                          '${i + 1}',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w900,
                            color: i == _step
                                ? Theme.of(context).colorScheme.onPrimary
                                : A2Z.mutedOf(context),
                          ),
                        ),
                ),
                const SizedBox(height: 4),
                Text(
                  steps[i],
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: i == _step ? FontWeight.w900 : FontWeight.w600,
                    color: i == _step ? A2Z.primary : A2Z.ink3Of(context),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildWizard() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildStepper(),
        const SizedBox(height: 14),

        // سبب رفض الطلب السابق — يظهر في كل الخطوات حتى يعرف المستخدم ما يصلح
        if (widget.me.isRejected && widget.me.kycRejectionReason != null) ...[
          A2ZBanner(
            icon: '⚠️',
            title: 'سبب رفض الطلب السابق',
            text: widget.me.kycRejectionReason!,
            tone: 'bad',
          ),
          const SizedBox(height: 14),
        ],

        if (_step == 0) _buildStepDocType(),
        if (_step == 1) _buildStepPhotos(),
        if (_step == 2) _buildStepSelfie(),
        if (_step == 3) _buildStepData(),

        if (_error.isNotEmpty) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: A2Z.badSoftOf(context),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: A2Z.destructiveOf(context).withValues(alpha: 0.4),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.warning_amber_rounded,
                  size: 16,
                  color: A2Z.destructiveOf(context),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _error,
                    style: TextStyle(
                      fontFamily: 'A2Z',
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: A2Z.destructiveOf(context),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],

        const SizedBox(height: 16),
        // أزرار التنقل بين الخطوات
        Row(
          children: [
            if (_step > 0)
              Expanded(
                flex: 2,
                child: OutlinedButton(
                  onPressed: _loading
                      ? null
                      : () => setState(() {
                          _step--;
                          _error = '';
                        }),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 48),
                    side: BorderSide(color: A2Z.lineOf(context), width: 1.3),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: Text(
                    'السابق',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                      color: A2Z.ink3Of(context),
                    ),
                  ),
                ),
              ),
            if (_step > 0) const SizedBox(width: 10),
            Expanded(
              flex: 3,
              child: ElevatedButton(
                onPressed: !_stepValid || _loading
                    ? null
                    : _step < 3
                    ? () => setState(() {
                        _step++;
                        _error = '';
                      })
                    : _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: A2Z.primaryOf(context),
                  disabledBackgroundColor: A2Z
                      .primaryOf(context)
                      .withValues(alpha: 0.45),
                  foregroundColor: Theme.of(context).colorScheme.onPrimary,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: _loading
                    ? SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: Theme.of(context).colorScheme.onPrimary,
                        ),
                      )
                    : Text(
                        _step < 3 ? 'متابعة ←' : 'تقديم طلب التوثيق',
                        style: const TextStyle(
                          fontFamily: 'A2Z',
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
              ),
            ),
          ],
        ),
        if (_step < 3) ...[
          const SizedBox(height: 10),
          Center(
            child: Text(
              'التوثيق يدوي عبر فريق الامتثال — نتيجة خلال 24 ساعة بإشعار',
              style: TextStyle(
                fontSize: 10,
                color: A2Z.ink3Of(context),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ],
    );
  }

  // ============ الخطوة 1: نوع المستند ============
  Widget _buildStepDocType() {
    const icons = {
      'NATIONAL_ID': '🪪',
      'PASSPORT': '📕',
      'DRIVER_LICENSE': '🚗',
    };
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: A2Z.lineOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'اختر وثيقة رسمية سارية تحمل صورتك واسمك',
            style: TextStyle(
              fontFamily: 'A2Z',
              fontSize: 13.5,
              fontWeight: FontWeight.w900,
              color: A2Z.inkOf(context),
            ),
          ),
          const SizedBox(height: 12),
          for (final e in _docTypes.entries) ...[
            InkWell(
              onTap: () => setState(() => _docType = e.key),
              borderRadius: BorderRadius.circular(14),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: _docType == e.key
                      ? A2Z.primaryOf(context).withValues(alpha: 0.07)
                      : A2Z.softBgOf(context),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _docType == e.key
                        ? A2Z.primary
                        : A2Z.lineOf(context),
                    width: _docType == e.key ? 1.6 : 1,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      SectionHead.iconForEmoji(icons[e.key] ?? '📄'),
                      size: 22,
                      color: A2Z.primaryOf(context),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            e.value,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w900,
                              color: A2Z.inkOf(context),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _docTypeSubs[e.key] ?? '',
                            style: TextStyle(
                              fontSize: 10.5,
                              color: A2Z.ink3Of(context),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      _docType == e.key
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      color: _docType == e.key
                          ? A2Z.primary
                          : A2Z.lineOf(context),
                      size: 20,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
          const SizedBox(height: 4),
          A2ZBanner(
            icon: '📈',
            title: 'ماذا يفتح التوثيق؟',
            text:
                'رفع سقوف التحويل اليومية والشهرية، فتح حساب تاجر، وجميع العملات.',
            tone: 'info',
          ),
        ],
      ),
    );
  }

  // ============ الخطوة 2: صور المستند أمامي/خلفي (نمط محفظتي) ============
  Widget _buildStepPhotos() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: A2Z.lineOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'صوّر وجهتي ${_docTypes[_docType] ?? 'المستند'}',
            style: TextStyle(
              fontFamily: 'A2Z',
              fontSize: 13.5,
              fontWeight: FontWeight.w900,
              color: A2Z.inkOf(context),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'صورة واضحة بلا وهج أو قصّ — كل البيانات مقروءة',
            style: TextStyle(
              fontSize: 11,
              color: A2Z.ink3Of(context),
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _photoBox(
                  kind: 'front',
                  title: 'الجهة الأمامية',
                  required_: true,
                  ref: _frontRef,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _photoBox(
                  kind: 'back',
                  title: 'الجهة الخلفية',
                  required_: _backRequired,
                  ref: _backRef,
                ),
              ),
            ],
          ),
          if (!_backRequired) ...[
            const SizedBox(height: 8),
            Text(
              'الجهة الخلفية اختيارية للجواز — يُفضل إرفاقها إن توفرت',
              style: TextStyle(
                fontSize: 10.5,
                color: A2Z.ink3Of(context),
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _photoBox({
    required String kind,
    required String title,
    required bool required_,
    String? ref,
  }) {
    final ready = ref != null;
    return Column(
      children: [
        Text(
          '$title${required_ ? '' : ' (اختياري)'}',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            color: ready ? A2Z.okOf(context) : A2Z.ink3Of(context),
          ),
        ),
        const SizedBox(height: 6),
        GestureDetector(
          onTap: _imgBusy ? null : () => _pickImage(kind),
          child: Container(
            height: 110,
            decoration: BoxDecoration(
              color: A2Z.softBgOf(context),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: ready ? A2Z.okOf(context) : A2Z.lineOf(context),
                width: ready ? 1.6 : 1,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            alignment: Alignment.center,
            child: _imgBusy
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : ready
                ? Stack(
                    fit: StackFit.expand,
                    children: [
                      _kycImage(ref),
                      Positioned(
                        top: 6,
                        left: 6,
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: const BoxDecoration(
                            color: Color(0xCC0A1F44),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.refresh_rounded,
                            size: 14,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  )
                : Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.photo_camera_rounded,
                        size: 26,
                        color: A2Z.mutedOf(context),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'التقاط / اختيار',
                        style: TextStyle(
                          fontSize: 10,
                          color: A2Z.mutedOf(context),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
          ),
        ),
        if (ready) ...[
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.check_circle_rounded,
                size: 13,
                color: A2Z.okOf(context),
              ),
              const SizedBox(width: 3),
              Text(
                'مرفقة',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  color: A2Z.okOf(context),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  /// عرض صورة KYC مخزنة كـ data URL — Image.memory لا network
  Widget _kycImage(String ref) {
    if (ref.startsWith('data:')) {
      final idx = ref.indexOf('base64,');
      if (idx >= 0) {
        try {
          return Image.memory(
            base64Decode(ref.substring(idx + 7)),
            fit: BoxFit.cover,
          );
        } catch (_) {}
      }
    }
    return Image.network(
      ref,
      fit: BoxFit.cover,
      errorBuilder: (_, __, ___) => Icon(
        Icons.broken_image_rounded,
        size: 28,
        color: A2Z.ink3Of(context),
      ),
    );
  }

  // ============ الخطوة 3: سيلفي حيوية (نمط جيب: الوجه داخل الدائرة) ============
  Widget _buildStepSelfie() {
    final ready = _selfieRef != null;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: A2Z.lineOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'سيلفي التحقق الحيوي',
            style: TextStyle(
              fontFamily: 'A2Z',
              fontSize: 13.5,
              fontWeight: FontWeight.w900,
              color: A2Z.inkOf(context),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'نمط جيب ومحفظتي: وجهك حيّاً والمستند مرفوع في يدك',
            style: TextStyle(
              fontSize: 11,
              color: A2Z.ink3Of(context),
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 16),
          Center(
            child: GestureDetector(
              onTap: _imgBusy ? null : () => _pickImage('selfie'),
              child: Container(
                width: 132,
                height: 132,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: ready
                      ? null
                      : A2Z.primaryOf(context).withValues(alpha: 0.06),
                  border: Border.all(
                    color: ready
                        ? A2Z.okOf(context)
                        : A2Z.primaryOf(context).withValues(alpha: 0.3),
                    width: 2.5,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                alignment: Alignment.center,
                child: _imgBusy
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.2),
                      )
                    : ready
                    ? _kycImage(_selfieRef!)
                    : Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.camera_alt_rounded,
                            size: 30,
                            color: A2Z.brandTextOf(context),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'التقط الآن',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w900,
                              color: A2Z.brandTextOf(context),
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          _livenessHint('Face', 'اجعل وجهك كاملاً داخل الدائرة'),
          _livenessHint('LightMode', 'إضاءة طبيعية جيدة — بلا ظل أو وهج'),
          _livenessHint('NoPhotography', 'بدون نظارات أو غطاء رأس يحجب ملامحك'),
          _livenessHint('Badge', 'ارفع المستند الذي اخترته في يدك بجانب وجهك'),
          if (ready) ...[
            const SizedBox(height: 10),
            Center(
              child: OutlinedButton.icon(
                onPressed: _imgBusy ? null : () => _pickImage('selfie'),
                style: OutlinedButton.styleFrom(
                  side: BorderSide(color: A2Z.okOf(context), width: 1.2),
                  minimumSize: const Size(0, 38),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: Icon(
                  Icons.refresh_rounded,
                  size: 16,
                  color: A2Z.okOf(context),
                ),
                label: Text(
                  'إعادة التصوير',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: A2Z.okOf(context),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _livenessHint(String icon, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(_hintIcon(icon), size: 16, color: A2Z.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: A2Z.inkOf(context),
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  IconData _hintIcon(String key) {
    switch (key) {
      case 'Face':
        return Icons.face_rounded;
      case 'LightMode':
        return Icons.light_mode_rounded;
      case 'NoPhotography':
        return Icons.no_photography_rounded;
      default:
        return Icons.badge_rounded;
    }
  }

  // ============ الخطوة 4: بيانات المستند والعنوان + ملخص ============
  Widget _buildStepData() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: A2Z.lineOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ملخص ما تم جمعه — نمط المحافظ: تأكيد قبل الإرسال
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: A2Z.okSoftOf(context),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: A2Z.okOf(context).withValues(alpha: 0.35),
              ),
            ),
            child: Column(
              children: [
                _summaryRow('نوع المستند', _docTypes[_docType] ?? ''),
                _summaryRow(
                  'صورة الجهة الأمامية',
                  _frontReady ? 'مرفقة ✓' : 'ناقصة',
                ),
                _summaryRow(
                  'صورة الجهة الخلفية',
                  _backReady ? 'مرفقة ✓' : 'ناقصة',
                ),
                _summaryRow(
                  'سيلفي التحقق الحيوي',
                  _selfieReady ? 'مرفقة ✓' : 'ناقصة',
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          Text(
            'الاسم الكامل كما في المستند',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: A2Z.inkSoftOf(context),
            ),
          ),
          const SizedBox(height: 6),
          Container(
            decoration: BoxDecoration(
              color: A2Z.softBgOf(context),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: A2Z.lineOf(context)),
            ),
            child: TextField(
              controller: _nameCtrl,
              style: TextStyle(
                fontFamily: 'A2Z',
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: A2Z.inkOf(context),
              ),
              decoration: const InputDecoration(
                hintText: 'الاسم الثلاثي كما هو مكتوب في الوثيقة',
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                border: InputBorder.none,
              ),
              onChanged: (_) => setState(() => _error = ''),
            ),
          ),
          const SizedBox(height: 10),

          Text(
            'رقم المستند',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: A2Z.inkSoftOf(context),
            ),
          ),
          const SizedBox(height: 6),
          Container(
            decoration: BoxDecoration(
              color: A2Z.softBgOf(context),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: A2Z.lineOf(context)),
            ),
            child: TextField(
              controller: _docCtrl,
              textDirection: TextDirection.ltr,
              keyboardType: TextInputType.number,
              style: TextStyle(
                fontFamily: 'A2Z',
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: A2Z.inkOf(context),
              ),
              decoration: InputDecoration(
                hintText: '01234567',
                hintStyle: TextStyle(
                  color: A2Z.ink3Of(context),
                  fontWeight: FontWeight.normal,
                ),
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                border: InputBorder.none,
              ),
              onChanged: (_) => setState(() => _error = ''),
            ),
          ),
          const SizedBox(height: 10),

          Text(
            'المدينة والمحافظة',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: A2Z.inkSoftOf(context),
            ),
          ),
          const SizedBox(height: 6),
          Container(
            decoration: BoxDecoration(
              color: A2Z.softBgOf(context),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: A2Z.lineOf(context)),
            ),
            child: TextField(
              controller: _cityCtrl,
              style: TextStyle(
                fontFamily: 'A2Z',
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: A2Z.inkOf(context),
              ),
              decoration: const InputDecoration(
                hintText: 'مثال: صنعاء، عدن، تعز',
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                border: InputBorder.none,
              ),
            ),
          ),
          const SizedBox(height: 10),

          Text(
            'الشارع والحي / تفاصيل العنوان',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: A2Z.inkSoftOf(context),
            ),
          ),
          const SizedBox(height: 6),
          Container(
            decoration: BoxDecoration(
              color: A2Z.softBgOf(context),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: A2Z.lineOf(context)),
            ),
            child: TextField(
              controller: _streetCtrl,
              style: TextStyle(
                fontFamily: 'A2Z',
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: A2Z.inkOf(context),
              ),
              decoration: const InputDecoration(
                hintText: 'مثال: شارع الستين — بجوار المركز التجاري',
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                border: InputBorder.none,
              ),
            ),
          ),
          const SizedBox(height: 10),

          // تحديد الموقع من الخريطة — يُحفظ ما يختاره المستخدم فعلاً (لا إحداثيات مفترضة)
          InkWell(
            onTap: _openMapPicker,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: _gpsCaptured
                    ? A2Z.okSoftOf(context)
                    : A2Z.softBgOf(context),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: _gpsCaptured ? A2Z.okOf(context) : A2Z.lineOf(context),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    _gpsCaptured
                        ? Icons.check_circle_rounded
                        : Icons.my_location_rounded,
                    color: _gpsCaptured
                        ? A2Z.okOf(context)
                        : A2Z.brandTextOf(context),
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _gpsCaptured
                          ? 'الموقع المختار من الخريطة: ${_gpsLat!.toStringAsFixed(5)}, ${_gpsLng!.toStringAsFixed(5)} ✓'
                          : 'تحديد الموقع من الخريطة 📍',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: _gpsCaptured
                            ? A2Z.okOf(context)
                            : A2Z.brandTextOf(context),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _summaryRow(String label, String value) {
    final ok = value.endsWith('✓') || value.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Icon(
            ok ? Icons.check_circle_rounded : Icons.error_outline_rounded,
            size: 14,
            color: ok ? A2Z.okOf(context) : A2Z.warnOf(context),
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: A2Z.okOf(context),
              ),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w900,
              color: A2Z.okOf(context),
            ),
          ),
        ],
      ),
    );
  }

  // ============ عرض ما بعد التقديم: مسار المراجعة + واتساب ============
  Widget _buildSubmittedView() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: A2Z.surfaceOf(context),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: A2Z.lineOf(context)),
          ),
          child: Column(
            children: [
              const A2ZSuccessReceipt(
                title: 'استلمنا طلبك',
                subtitle:
                    'مستنداتك وصورك قيد المراجعة اليدوية من فريق الامتثال.',
              ),
              const SizedBox(height: 16),
              // مسار المراجعة (نمط كاش ONE ومحفظتي): استلام ← مراجعة 24 ساعة ← نتيجة
              _reviewStep(
                icon: Icons.check_circle_rounded,
                color: A2Z.okOf(context),
                title: 'استلام الطلب',
                sub: 'وصلنا طلبك الآن ✓',
              ),
              _reviewStep(
                icon: Icons.hourglass_top_rounded,
                color: A2Z.warnOf(context),
                title: 'مراجعة فريق الامتثال',
                sub: 'خلال 24 ساعة عمل — مقارنة المستند بالسيلفي',
              ),
              _reviewStep(
                icon: Icons.notifications_active_rounded,
                color: A2Z.ink3Of(context),
                title: 'النتيجة بإشعار',
                sub: 'موثّق ✓ أو مرفوض بسبب واضح',
              ),
              const SizedBox(height: 14),
              const A2ZBanner(
                icon: '⏳',
                title: 'طلبك قيد المراجعة الآن',
                text:
                    'التوثيق يدوي للمحافظة على أمان الحسابات — لمتابعة أسرع تواصل مع الدعم واتساب.',
                tone: 'info',
              ),
              const SizedBox(height: 14),
              // متابعة واتساب (نمط المحافظ اليمنية)
              OutlinedButton.icon(
                onPressed: _openWhatsApp,
                style: OutlinedButton.styleFrom(
                  side: BorderSide(color: A2Z.okOf(context), width: 1.3),
                  minimumSize: const Size(0, 44),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: Icon(
                  Icons.chat_rounded,
                  size: 18,
                  color: A2Z.okOf(context),
                ),
                label: Text(
                  'متابعة الطلب عبر واتساب الدعم',
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 12.5,
                    color: A2Z.okOf(context),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(context),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: A2Z.primaryOf(context),
                    foregroundColor: Theme.of(context).colorScheme.onPrimary,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Text(
                    'تم',
                    style: TextStyle(
                      fontFamily: 'A2Z',
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _reviewStep({
    required IconData icon,
    required Color color,
    required String title,
    required String sub,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w900,
                    color: A2Z.inkOf(context),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  sub,
                  style: TextStyle(
                    fontSize: 10.5,
                    color: A2Z.ink3Of(context),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
