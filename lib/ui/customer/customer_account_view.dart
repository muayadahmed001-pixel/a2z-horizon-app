// ============================================================
// A2Z HORIZON — مركز حسابي والملف الشخصي وتوثيق الهوية (مطابقة Next.js 1:1)
// client-account.tsx: AccountTab + ProfileSheet + KycSheet
// ============================================================
import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../../core/constants.dart';
import '../../core/pay_pin.dart';
import '../common/geo_qr_views.dart';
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
          _payPinState = pinOn ? 'مفعّل — يُطلب عند دفع الفواتير والطلبات' : 'غير مفعّل — اضغط للتفعيل';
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
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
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
                      child: Icon(Icons.arrow_forward_ios, size: 16, color: A2Z.inkOf(context)),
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
                      color: const Color(0xFFEFF6FF),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    alignment: Alignment.center,
                    child: const Text('👤', style: TextStyle(fontSize: 20)),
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
                  _buildProfileHeroCard(me, kycOk, pocketCount, uniqueCurrencies),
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
                      Divider(height: 1, indent: 64, color: A2Z.lineOf(context)),
                      A2ZSettingRow(
                        icon: '🛡️',
                        label: 'توثيق الهوية',
                        sub: kycOk ? 'هويتك موثقة بالكامل' : (kKycStatusAr[me.kyc] ?? me.kyc),
                        badge: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: kycOk ? const Color(0xFFDCFCE7) : const Color(0xFFFEF3C7),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            kycOk ? 'موثّق' : 'مطلوب',
                            style: TextStyle(
                              fontFamily: 'A2Z',
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: kycOk ? const Color(0xFF15803D) : const Color(0xFFB45309),
                            ),
                          ),
                        ),
                        onClick: () => _openKyc(me),
                      ),
                      Divider(height: 1, indent: 64, color: A2Z.lineOf(context)),
                      A2ZSettingRow(
                        icon: '🔐',
                        label: 'الأمان وكلمة المرور',
                        sub: 'مركز الأمان الكامل: رمز الدفع، كلمة المرور، التوثيق، والجلسة',
                        onClick: () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const A2ZSecurityCenter()),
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
                        color: const Color(0xFFFFFBEB),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFFCD34D)),
                      ),
                      child: const Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.family_restroom_rounded, size: 20, color: Color(0xFFB45309)),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'حسابك عائلي مؤقت أنشأه رب الأسرة — يمكنك الشراء والمصروف فقط، والتغذية من رب الأسرة حصراً. وثّق حسابك (بطاقة/جواز/رخصة + سيلفي) لفتح الاسترداد النقدي والتغذية من أي قناة.',
                              style: TextStyle(fontSize: 11.5, color: Color(0xFF92400E), fontWeight: FontWeight.w700, height: 1.55),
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
                        sub: _payCur.isEmpty ? 'من أي جيب (تلقائي)' : 'جيب مخصص — $_payCur',
                        onClick: () => _openPayCurrencySheet(app),
                      ),
                      Divider(height: 1, indent: 64, color: A2Z.lineOf(context)),
                      A2ZSettingRow(
                        icon: '🏷️',
                        label: 'اسم العرض',
                        sub: (me.shownName == me.name) ? 'يظهر اسمك الكامل — اضغط لإخفاء أجزاء منه' : 'يظهر: ${me.shownName}',
                        onClick: () => showDisplayNameSheet(context),
                      ),
                      Divider(height: 1, indent: 64, color: A2Z.lineOf(context)),
                      A2ZSettingRow(
                        icon: '🔑',
                        label: 'رمز الدفع السري',
                        sub: _payPinState,
                        onClick: () async {
                          final ok = await PayPin.showSetPinSheet(context, intro: 'رمز من 6 أرقام يُطلب عند دفع الفواتير والطلبات — نفس الرمز للكل');
                          if (ok && mounted) {
                            await _loadPayPrefs();
                            toast(context, 'حُفظ رمز الدفع — سيُطلب عند دفع الفواتير والطلبات');
                          }
                        },
                      ),
                      Divider(height: 1, indent: 64, color: A2Z.lineOf(context)),
                      A2ZSettingRow(
                        icon: '📍',
                        label: 'عناويني المحفوظة للتوصيل',
                        sub: 'إدارة مواقع المنزل والعمل وتعيين العنوان الافتراضي',
                        onClick: () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const SavedAddressesPage()),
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
                      Divider(height: 1, indent: 64, color: A2Z.lineOf(context)),
                      A2ZSettingRow(
                        icon: '🛍️',
                        label: 'السوق والطلبات',
                        sub: 'تسوق واسأل عن طلباتك',
                        onClick: () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const MarketScreen()),
                        ),
                      ),
                      Divider(height: 1, indent: 64, color: A2Z.lineOf(context)),
                      A2ZSettingRow(
                        icon: '👨‍👩‍👧',
                        label: 'العائلة',
                        sub: 'المجموعات والتغذية العائلية',
                        onClick: () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const FamilyPage()),
                        ),
                      ),
                      Divider(height: 1, indent: 64, color: A2Z.lineOf(context)),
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
                        sub: '$_rewardPoints نقطة ≈ ${Money.fmt(_rewardPoints)}\$',
                        onClick: () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const RewardsPage()),
                        ),
                      ),
                      Divider(height: 1, indent: 64, color: A2Z.lineOf(context)),
                      A2ZSettingRow(
                        icon: '📒',
                        label: 'سجل العمليات',
                        sub: 'كل حركة مالية قمت بها',
                        onClick: () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const LedgerPage()),
                        ),
                      ),
                      Divider(height: 1, indent: 64, color: A2Z.lineOf(context)),
                      A2ZSettingRow(
                        icon: '🔔',
                        label: 'موافقاتي',
                        sub: 'طلبات الاسترداد بانتظار قرارك',
                        onClick: () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const ConsentsPage()),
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
                          MaterialPageRoute(builder: (_) => const CustomerSupportView()),
                        ),
                      ),
                      Divider(height: 1, indent: 64, color: A2Z.lineOf(context)),
                      A2ZSettingRow(
                        icon: 'ℹ️',
                        label: 'حول المنصة',
                        sub: 'كيف نحمي أموالك',
                        onClick: () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const CustomerAboutView()),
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

  Widget _buildProfileHeroCard(User me, bool kycOk, int pocketCount, int uniqueCurrencies) {
    return Container(
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: A2Z.lineOf(context)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0D47A1).withValues(alpha: 0.08),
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
                colors: [Color(0xFF42A5F5), Color(0xFF1976D2), Color(0xFF0D47A1)],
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
                        border: Border.all(color: Colors.white.withValues(alpha: 0.35), width: 2),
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
                              color: const Color(0xFFE0F2FE).withValues(alpha: 0.85),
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
                                padding: const EdgeInsets.symmetric(horizontal: 6),
                                child: Text('•', style: TextStyle(color: Colors.white.withValues(alpha: 0.5))),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: kycOk
                                      ? const Color(0xFF10B981).withValues(alpha: 0.25)
                                      : const Color(0xFFF59E0B).withValues(alpha: 0.25),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: kycOk
                                        ? const Color(0xFF34D399).withValues(alpha: 0.6)
                                        : const Color(0xFFFBBF24).withValues(alpha: 0.6),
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
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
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
                          colors: [Color(0xFFFBBF24), Color(0xFFF97316)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      alignment: Alignment.center,
                      child: const Text('🛡️', style: TextStyle(fontSize: 18)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            me.isRejected ? 'أعد تقديم التوثيق' : 'وثّق حسابك الآن',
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
                            style: const TextStyle(
                              fontFamily: 'A2Z',
                              fontSize: 10.5,
                              color: Color(0xFFB45309),
                              fontWeight: FontWeight.w500,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.arrow_forward_ios, size: 14, color: Color(0xFFF59E0B)) // RTL: يشير يساراً = «اذهب»,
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

  Widget _buildSectionCard({required String title, required List<Widget> children}) {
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
              style: const TextStyle(
                fontFamily: 'A2Z',
                fontSize: 11,
                fontWeight: FontWeight.w900,
                color: Color(0xFF94A3B8),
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
  final curs = app.userPockets.map((p) => p.currency).whereType<String>().toSet().toList();
  String current = '';
  try {
    current = await app.repo.getSetting(SettingsKeys.payPocketCurrency) ?? '';
  } catch (_) {}
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: Theme.of(context).colorScheme.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('عملة الدفع', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 16)),
            const SizedBox(height: 6),
            Text('من أي جيب يدفع تلقائياً من الجيب المتاح، أو اختر جيباً مخصصاً بعملة واحدة', style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context), height: 1.5)),
            const SizedBox(height: 12),
            ListTile(
              onTap: () async {
                Navigator.pop(ctx);
                await app.repo.saveSetting(SettingsKeys.payPocketCurrency, '');
              },
              leading: Icon(current.isEmpty ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded, color: A2Z.primary),
              title: const Text('من أي جيب (تلقائي)', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5)),
            ),
            for (final c in curs)
              ListTile(
                onTap: () async {
                  Navigator.pop(ctx);
                  await app.repo.saveSetting(SettingsKeys.payPocketCurrency, c);
                },
                leading: Icon(current == c ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded, color: A2Z.primary),
                title: Text('جيب مخصص — $c', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5)),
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
                A2ZKVRow(label: 'الاسم الكامل', value: me.name),
                const Divider(height: 1, color: Color(0xFFF1F5F9)),
                A2ZKVRow(label: 'رقم الهاتف', value: me.phone, ltr: true),
                const Divider(height: 1, color: Color(0xFFF1F5F9)),
                A2ZKVRow(label: 'الدولة', value: kCountryAr[me.country] ?? me.country),
                const Divider(height: 1, color: Color(0xFFF1F5F9)),
                A2ZKVRow(label: 'حالة التوثيق', value: kKycStatusAr[me.kyc] ?? me.kyc),
                const Divider(height: 1, color: Color(0xFFF1F5F9)),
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
  final TextEditingController _docCtrl = TextEditingController();
  final TextEditingController _cityCtrl = TextEditingController(text: 'صنعاء');
  final TextEditingController _streetCtrl = TextEditingController();
  final TextEditingController _detailsCtrl = TextEditingController();

  // REQ العميل 30/11: التوثيق ببطاقة شخصية أو جواز سفر أو رخصة سواقة + سيلفي للتحقق الحيوي
  String _docType = 'NATIONAL_ID';
  String? _selfieRef; // data:image/jpeg;base64,…
  bool _selfieBusy = false;
  static const Map<String, String> _docTypes = {
    'NATIONAL_ID': 'بطاقة شخصية',
    'PASSPORT': 'جواز سفر',
    'DRIVER_LICENSE': 'رخصة سواقة',
  };

  /// الإحداثيات التي يختارها المستخدم فعلاً من الخريطة (لا إحداثيات مفترضة)
  double? _gpsLat;
  double? _gpsLng;

  bool get _gpsCaptured => _gpsLat != null && _gpsLng != null;

  bool _loading = false;
  String _error = '';
  bool _done = false;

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
    _cityCtrl.dispose();
    _streetCtrl.dispose();
    _detailsCtrl.dispose();
    super.dispose();
  }

  /// التقاط/اختيار السيلفي — كاميرا على الجوال، معرض على الويب؛ تُصغَّر وتُضغط ثم تُحفظ Base64
  Future<void> _pickSelfie() async {
    setState(() => _selfieBusy = true);
    try {
      final picker = ImagePicker();
      final XFile? f = kIsWeb
          ? await picker.pickImage(source: ImageSource.gallery, maxWidth: 720, imageQuality: 70)
          : await picker.pickImage(source: ImageSource.camera, maxWidth: 720, imageQuality: 70).catchError((_) async => await picker.pickImage(source: ImageSource.gallery, maxWidth: 720, imageQuality: 70));
      if (f == null) {
        if (mounted) setState(() => _selfieBusy = false);
        return;
      }
      final bytes = await f.readAsBytes();
      if (bytes.length > 200 * 1024) {
        if (mounted) {
          setState(() {
            _selfieBusy = false;
            _error = 'حجم الصورة كبير — اختر صورة أصغر أو أعد التصوير بإضاءة أفضل';
          });
        }
        return;
      }
      if (mounted) {
        setState(() {
          _selfieRef = 'data:image/jpeg;base64,${base64Encode(bytes)}';
          _selfieBusy = false;
          _error = '';
        });
      }
    } catch (_) {
      if (mounted) setState(() => _selfieBusy = false);
    }
  }

  Future<void> _submit() async {
    final doc = _docCtrl.text.trim();
    if (doc.length < 4) {
      setState(() => _error = 'رقم المستند يجب أن يكون 4 أحرف/أرقام على الأقل');
      return;
    }
    if (_selfieRef == null) {
      setState(() => _error = 'صورة السيلفي إلزامية للتحقق الحيوي — صوّر وجهك مع المستند');
      return;
    }

    final app = context.read<AppState>();
    setState(() {
      _loading = true;
      _error = '';
    });

    // الخادم أولاً (AppState.submitKyc) ثم حفظ محلي عند انقطاع الاتصال
    OpResult res;
    try {
      res = await app.submitKyc(doc, documentType: _docType, documentNumber: doc, selfieRef: _selfieRef);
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
    if (_streetCtrl.text.trim().isNotEmpty || _detailsCtrl.text.trim().isNotEmpty || _gpsCaptured) {
      final detailsText = _detailsCtrl.text.trim().isEmpty ? 'الموقع الجغرافي الموثق' : _detailsCtrl.text.trim();
      final coordsText = _gpsCaptured
          ? ' — الإحداثيات المختارة من الخريطة: ${_gpsLat!.toStringAsFixed(5)}, ${_gpsLng!.toStringAsFixed(5)}'
          : '';
      await app.orders.saveDeliveryAddress(
        userId: widget.me.id,
        label: 'العنوان الموثق 🛡️',
        city: _cityCtrl.text.trim().isEmpty ? 'صنعاء' : _cityCtrl.text.trim(),
        street: _streetCtrl.text.trim().isEmpty ? 'الشارع العام' : _streetCtrl.text.trim(),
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

  @override
  Widget build(BuildContext context) {
    final isAlreadySubmitted = widget.me.isSubmitted || _done;

    return A2ZMiniScreen(
      title: 'توثيق الهوية (KYC)',
      icon: '🛡️',
      child: isAlreadySubmitted ? _buildSubmittedView() : _buildFormView(),
    );
  }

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
                subtitle: 'رقم المستند الذي أرسلته قيد المعالجة من قبل فريق الامتثال.',
              ),
              const SizedBox(height: 12),
              const A2ZBanner(
                icon: '⏳',
                title: 'طلبك قيد المراجعة الآن',
                text: 'سيقيّم فريق الامتثال المستند خلال يوم عمل، وستصلك إشعارات بالنتيجة.',
                tone: 'info',
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(context),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: A2Z.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  child: const Text('تم', style: TextStyle(fontFamily: 'A2Z', fontSize: 14.5, fontWeight: FontWeight.w800)),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildFormView() {
    final canSubmit = _docCtrl.text.trim().length >= 4 && _selfieRef != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: A2Z.surfaceOf(context),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: A2Z.lineOf(context)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ترويسة
              Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFF6FF),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    alignment: Alignment.center,
                    child: const Text('📄', style: TextStyle(fontSize: 18)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'رقم المستند / مرجع الصورة',
                          style: TextStyle(
                            fontFamily: 'A2Z',
                            fontSize: 14.5,
                            fontWeight: FontWeight.w900,
                            color: A2Z.inkOf(context),
                          ),
                        ),
                        const SizedBox(height: 2),
                        const Text(
                          'بطاقة هوية أو جواز سفر ساري المفعول — يُدخل رقمه هنا وتُراجعه الإدارة',
                          style: TextStyle(
                            fontFamily: 'A2Z',
                            fontSize: 11,
                            color: Color(0xFF64748B),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              // ===== نوع المستند (REQ العميل 30/11) =====
              const Text(
                'نوع المستند',
                style: TextStyle(fontFamily: 'A2Z', fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFF475569)),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final e in _docTypes.entries)
                    ChoiceChip(
                      label: Text(e.value, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: _docType == e.key ? Colors.white : const Color(0xFF475569))),
                      selected: _docType == e.key,
                      onSelected: (v) => setState(() => _docType = e.key),
                      selectedColor: A2Z.primary,
                      backgroundColor: A2Z.softBgOf(context),
                      side: BorderSide(color: A2Z.lineOf(context)),
                    ),
                ],
              ),
              const SizedBox(height: 14),

              // ===== السيلفي للتحقق الحيوي =====
              const Text(
                'صورة السيلفي للتحقق الحيوي (إلزامية)',
                style: TextStyle(fontFamily: 'A2Z', fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFF475569)),
              ),
              const SizedBox(height: 6),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  GestureDetector(
                    onTap: _selfieBusy ? null : _pickSelfie,
                    child: Container(
                      width: 92,
                      height: 92,
                      decoration: BoxDecoration(
                        color: A2Z.softBgOf(context),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: _selfieRef != null ? A2Z.okOf(context) : A2Z.lineOf(context), width: 1.4),
                      ),
                      clipBehavior: Clip.antiAlias,
                      alignment: Alignment.center,
                      child: _selfieBusy
                          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                          : _selfieRef != null
                              ? Image.network(_selfieRef!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Icon(Icons.person_rounded, size: 34, color: Color(0xFF94A3B8)))
                              : const Icon(Icons.photo_camera_rounded, size: 30, color: Color(0xFF94A3B8)),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _selfieRef != null
                          ? 'أُرفقت صورة السيلفي ✓ — التحقق الحيوي يتم من إدارة الامتثال'
                          : 'التقط صورة لوجهك (أو اخترها من المعرض) مع المستند في اليد — تعمل بالكاميرا على الجوال ومن المعرض على الويب',
                      style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context), height: 1.55, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // حقل رقم المستند
              const Text(
                'رقم المستند',
                style: TextStyle(
                  fontFamily: 'A2Z',
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF475569),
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
                  style: TextStyle(
                    fontFamily: 'A2Z',
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: A2Z.inkOf(context),
                  ),
                  decoration: const InputDecoration(
                    hintText: '01234567',
                    hintStyle: TextStyle(color: Color(0xFF94A3B8), fontWeight: FontWeight.normal),
                    contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    border: InputBorder.none,
                  ),
                  onChanged: (_) => setState(() => _error = ''),
                ),
              ),
              const SizedBox(height: 14),

              // العنوان والموقع الجغرافي ضمن التوثيق (Part 5 Rule 4)
              const Text(
                'المدينة والمحافظة',
                style: TextStyle(
                  fontFamily: 'A2Z',
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF475569),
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
                  style: TextStyle(fontFamily: 'A2Z', fontSize: 13.5, fontWeight: FontWeight.w700, color: A2Z.inkOf(context)),
                  decoration: const InputDecoration(
                    hintText: 'مثال: صنعاء، عدن، تعز',
                    contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    border: InputBorder.none,
                  ),
                ),
              ),
              const SizedBox(height: 10),

              const Text(
                'الشارع والحي / تفاصيل العنوان',
                style: TextStyle(
                  fontFamily: 'A2Z',
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF475569),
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
                  style: TextStyle(fontFamily: 'A2Z', fontSize: 13.5, fontWeight: FontWeight.w700, color: A2Z.inkOf(context)),
                  decoration: const InputDecoration(
                    hintText: 'مثال: شارع الستين — بجوار المركز التجاري',
                    contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    border: InputBorder.none,
                  ),
                ),
              ),
              const SizedBox(height: 10),

              // زر تحديد الموقع من الخريطة — يُحفظ ما يختاره المستخدم فعلاً (لا إحداثيات مفترضة)
              InkWell(
                onTap: _openMapPicker,
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: _gpsCaptured ? A2Z.okSoftOf(context) : A2Z.softBgOf(context),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _gpsCaptured ? A2Z.okOf(context) : A2Z.lineOf(context)),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _gpsCaptured ? Icons.check_circle_rounded : Icons.my_location_rounded,
                        color: _gpsCaptured ? A2Z.okOf(context) : A2Z.brandTextOf(context),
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
                            color: _gpsCaptured ? A2Z.okOf(context) : A2Z.brandTextOf(context),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // إن كان مرفوضاً سابقاً
              if (widget.me.isRejected && widget.me.kycRejectionReason != null) ...[
                A2ZBanner(
                  icon: '⚠️',
                  title: 'سبب رفض الطلب السابق',
                  text: widget.me.kycRejectionReason!,
                  tone: 'bad',
                ),
                const SizedBox(height: 14),
              ],

              // سطر الخطأ إن وجد
              if (_error.isNotEmpty) ...[
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF2F2),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFFECACA)),
                  ),
                  child: Row(
                    children: [
                      const Text('⚠️', style: TextStyle(fontSize: 16)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _error,
                          style: const TextStyle(
                            fontFamily: 'A2Z',
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFFB91C1C),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
              ],

              // بطاقة المزايا
              const A2ZBanner(
                icon: '📈',
                title: 'ماذا يفتح التوثيق؟',
                text: 'رفع سقوف التحويل اليومية والشهرية، فتح حساب تاجر، وجميع العملات.',
                tone: 'info',
              ),
              const SizedBox(height: 18),

              // زر التقديم
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: (_loading || !canSubmit) ? null : _submit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: A2Z.primary,
                    disabledBackgroundColor: A2Z.primary.withValues(alpha: 0.45),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  child: _loading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
                        )
                      : const Text(
                          'تقديم طلب التوثيق',
                          style: TextStyle(fontFamily: 'A2Z', fontSize: 14, fontWeight: FontWeight.w800),
                        ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
