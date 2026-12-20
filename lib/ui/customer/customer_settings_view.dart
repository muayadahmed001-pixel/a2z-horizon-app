// ============================================================
// A2Z HORIZON — تبويب الإعدادات للعميل (REQ العميل الجديد)
// زر رابع/خامس في شريط التنقل: كل الإعدادات في مكان واحد وواضح —
// المظهر واللغة • حسابي • الأمان • الدعم وعن التطبيق • الخروج
// نفس هوية الثيم الرسمي (بطاقات + ListTiles + ألوان متكيفة).
// ============================================================
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import '../../core/theme.dart';
import '../../state/app_state.dart';
import '../common/security_center.dart';
import '../common/widgets.dart';
import '../common/join_flow_sheet.dart';
import '../notifications_screen.dart';
import 'customer_account_view.dart';
import 'customer_life_pages.dart';
import 'customer_privacy_account_page.dart';
import 'customer_devices_page.dart';
import 'customer_support_about_view.dart';
import 'customer_currency_hub_page.dart';
import 'display_name_sheet.dart';

class CustomerSettingsView extends StatelessWidget {
  static final Future<PackageInfo> _packageInfo = PackageInfo.fromPlatform();

  const CustomerSettingsView({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final me = app.me;
    if (me == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    Widget section(String title) => Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 8),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 16,
            decoration: BoxDecoration(
              color: cs.primary,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            title,
            style: TextStyle(
              fontFamily: 'A2Z',
              fontSize: 14,
              fontWeight: FontWeight.w900,
              color: cs.onSurface,
            ),
          ),
        ],
      ),
    );

    Card group(List<Widget> children) =>
        Card(child: Column(children: children));

    return Scaffold(
      backgroundColor: A2Z.bgOf(context),
      appBar: AppBar(
        title: const Text(
          'الإعدادات',
          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17),
        ),
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ---------- بطاقة الملف الشخصي ----------
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Semantics(
                      image: true,
                      label: 'الصورة الرمزية لـ ${me.shownName}',
                      child: CircleAvatar(
                        radius: 26,
                        backgroundColor: cs.primary.withValues(alpha: 0.12),
                        child: Text(
                          me.avatar.trim().isNotEmpty
                              ? me.avatar.trim()
                              : (me.name.isNotEmpty ? me.name[0] : '؟'),
                          style: TextStyle(
                            fontFamily: 'A2Z',
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                            color: cs.primary,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  me.shownName,
                                  style: TextStyle(
                                    fontFamily: 'A2Z',
                                    fontSize: 15,
                                    fontWeight: FontWeight.w900,
                                    color: cs.onSurface,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (me.isVerified) ...[
                                const SizedBox(width: 6),
                                Icon(
                                  Icons.verified_rounded,
                                  size: 17,
                                  color: A2Z.okOf(context),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(
                            me.phone,
                            textDirection: TextDirection.ltr,
                            style: TextStyle(
                              fontFamily: 'A2Z',
                              fontSize: 12,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'تعديل اسم العرض',
                      onPressed: () => showDisplayNameSheet(context),
                      icon: const Icon(Icons.edit_rounded, size: 20),
                    ),
                  ],
                ),
              ),
            ),

            // ---------- المظهر واللغة ----------
            section('المظهر واللغة'),
            group([
              SwitchListTile(
                secondary: Icon(
                  isDark ? Icons.dark_mode_rounded : Icons.light_mode_rounded,
                  color: cs.primary,
                  size: 22,
                ),
                title: const Text(
                  'الوضع الليلي',
                  style: TextStyle(
                    fontFamily: 'A2Z',
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                  ),
                ),
                subtitle: Text(
                  isDark
                      ? 'مفعّل — ليل ملكي فاخر'
                      : 'غير مفعّل — النهاري الرسمي',
                  style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
                ),
                value: isDark,
                onChanged: (_) => context.read<AppState>().toggleTheme(),
              ),
              ListTile(
                // v16.5 (REQ العميل): اللغة داخل الإعدادات — تفتح منتقي لغة حقيقي
                onTap: () => _showLanguageSheet(context),
                leading: Icon(
                  Icons.language_rounded,
                  color: cs.primary,
                  size: 22,
                ),
                title: const Text(
                  'اللغة',
                  style: TextStyle(
                    fontFamily: 'A2Z',
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                  ),
                ),
                subtitle: Text(
                  'العربية — لغات أخرى قريباً',
                  style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
                ),
                trailing: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: cs.primary.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'AR',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                      color: A2Z.brandTextOf(context),
                    ),
                  ),
                ),
              ),
            ]),

            // ---------- حسابي ----------
            section('حسابي'),
            group([
              ListTile(
                onTap: () => showDisplayNameSheet(context),
                leading: Icon(Icons.badge_rounded, color: cs.primary, size: 22),
                title: const Text(
                  'اسم العرض',
                  style: TextStyle(
                    fontFamily: 'A2Z',
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                  ),
                ),
                subtitle: Text(
                  'كيف يظهر اسمك للآخرين — إظهار أو إخفاء أجزاء الاسم المسجل',
                  style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const Icon(Icons.chevron_left_rounded, size: 20),
              ),
              // v16.9.7 (REQ العميل): العملات الرئيسية — تخصيص وتفعيل منفصلان:
              // تخصص عملة واحدة وتترك البقية فارغة + تفعل أيها يُدفع منه
              ListTile(
                onTap: () => openCurrencyHubPage(context),
                leading: Icon(
                  Icons.account_balance_wallet_outlined,
                  color: cs.primary,
                  size: 22,
                ),
                title: const Text(
                  'العملات الرئيسية',
                  style: TextStyle(
                    fontFamily: 'A2Z',
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                  ),
                ),
                subtitle: Text(
                  'تخصيص عملات محفظتك وتفعيل أيها يُستخدم للدفع — منفصلان عن بعضهما',
                  style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const Icon(Icons.chevron_left_rounded, size: 20),
              ),
              // v16.9.12 (REQ العميل): فحص المنطق — بند «تخصيص العملة» المنفصل
              // حُذف لأن تخصيص الاسم والرمز لكل عملة موجود داخل صفحة
              // «العملات الرئيسية» نفسها (القسم الأول: تخصيص) — لا مكررات
              // v16.7 — إخفاء الاسم عند التحويل (نمط جوالي وجيب)
              SwitchListTile(
                onChanged: (v) async {
                  final fin = context.read<AppState>().fin;
                  final uid = context.read<AppState>().me!.id;
                  final res = await fin.setHideName(userId: uid, hide: v);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          res.message,
                          style: const TextStyle(
                            fontFamily: 'A2Z',
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  }
                  await context.read<AppState>().refresh();
                },
                value: me.hideName,
                secondary: Icon(
                  Icons.visibility_off_rounded,
                  color: cs.primary,
                  size: 22,
                ),
                title: const Text(
                  'إخفاء اسمي عند التحويل',
                  style: TextStyle(
                    fontFamily: 'A2Z',
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                  ),
                ),
                subtitle: Text(
                  'نمط جوالي وجيب: لن يظهر اسمك للمستلم في التحويلات والهدايا',
                  style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              ListTile(
                onTap: () {
                  final appNow = context.read<AppState>();
                  final meNow = appNow.me;
                  if (meNow == null) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: const Text(
                          'سجّل الدخول أولاً',
                          style: TextStyle(
                            fontFamily: 'A2Z',
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        backgroundColor: A2Z.primaryOf(context),
                        behavior: SnackBarBehavior.floating,
                        duration: const Duration(seconds: 2),
                      ),
                    );
                    return;
                  }
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => CustomerKycScreen(
                        me: meNow,
                        onKycSubmitted: () async {
                          await appNow.refresh();
                        },
                      ),
                    ),
                  );
                },
                leading: Icon(
                  Icons.verified_user_rounded,
                  color: me.isVerified
                      ? A2Z.okOf(context)
                      : A2Z.warnOf(context),
                  size: 22,
                ),
                title: const Text(
                  'توثيق الهوية',
                  style: TextStyle(
                    fontFamily: 'A2Z',
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                  ),
                ),
                subtitle: Text(
                  me.isVerified
                      ? 'حسابك موثق — الحدود الكاملة مفعّلة'
                      : 'بطاقة/جواز/رخصة + سيلفي لرفع الحدود',
                  style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
                ),
                trailing: const Icon(Icons.chevron_left_rounded, size: 20),
              ),
              // v16.9.6 (REQ العميل): «الحساب التجاري وتوثيق الحساب مكانهم في
              // الاعدادات والان مكررين» — انضم بنشاطك انتقل من المزيد إلى هنا
              ListTile(
                onTap: () => JoinFlowSheet.show(context),
                leading: Icon(
                  Icons.store_mall_directory_rounded,
                  color: cs.primary,
                  size: 22,
                ),
                title: const Text(
                  'الحساب التجاري — انضم بنشاطك',
                  style: TextStyle(
                    fontFamily: 'A2Z',
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                  ),
                ),
                subtitle: Text(
                  'سجّل منشأتك التجارية أو تابع طلب انضمامك',
                  style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
                ),
                trailing: const Icon(Icons.chevron_left_rounded, size: 20),
              ),
              // v16.9.6: الخصوصية والحساب (الرقم البديل + حذف الحساب) انتقلت من المزيد
              ListTile(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const CustomerPrivacyAccountPage(),
                  ),
                ),
                leading: Icon(
                  Icons.privacy_tip_rounded,
                  color: cs.primary,
                  size: 22,
                ),
                title: const Text(
                  'الخصوصية والحساب',
                  style: TextStyle(
                    fontFamily: 'A2Z',
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                  ),
                ),
                subtitle: Text(
                  'الرقم البديل + حذف الحساب',
                  style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
                ),
                trailing: const Icon(Icons.chevron_left_rounded, size: 20),
              ),
              ListTile(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => CustomerProfileScreen(
                      me: me,
                      pocketCount: app.userPockets.length,
                    ),
                  ),
                ),
                leading: Icon(
                  Icons.person_rounded,
                  color: cs.primary,
                  size: 22,
                ),
                title: const Text(
                  'الملف الشخصي',
                  style: TextStyle(
                    fontFamily: 'A2Z',
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                  ),
                ),
                subtitle: Text(
                  'اسمك وصورتك ومعلوماتك',
                  style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
                ),
                trailing: const Icon(Icons.chevron_left_rounded, size: 20),
              ),
              ListTile(
                onTap: () => showPayCurrencySheet(context, app),
                leading: Icon(
                  Icons.currency_exchange_rounded,
                  color: cs.primary,
                  size: 22,
                ),
                title: const Text(
                  'عملة الدفع',
                  style: TextStyle(
                    fontFamily: 'A2Z',
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                  ),
                ),
                subtitle: Text(
                  'من أي جيب يُدفع تلقائياً',
                  style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
                ),
                trailing: const Icon(Icons.chevron_left_rounded, size: 20),
              ),
              ListTile(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const SavedAddressesPage()),
                ),
                leading: Icon(
                  Icons.location_on_rounded,
                  color: cs.primary,
                  size: 22,
                ),
                title: const Text(
                  'عناويني',
                  style: TextStyle(
                    fontFamily: 'A2Z',
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                  ),
                ),
                subtitle: Text(
                  'عناوين التوصيل المحفوظة',
                  style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
                ),
                trailing: const Icon(Icons.chevron_left_rounded, size: 20),
              ),
              ListTile(
                onTap: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const NotificationsScreen(),
                    ),
                  );
                  if (context.mounted) context.read<AppState>().bump();
                },
                leading: Icon(
                  Icons.notifications_rounded,
                  color: cs.primary,
                  size: 22,
                ),
                title: const Text(
                  'الإشعارات',
                  style: TextStyle(
                    fontFamily: 'A2Z',
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                  ),
                ),
                subtitle: Text(
                  app.unread > 0
                      ? '${app.unread} إشعار غير مقروء'
                      : 'لا إشعارات جديدة',
                  style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
                ),
                trailing: const Icon(Icons.chevron_left_rounded, size: 20),
              ),
            ]),

            // ---------- الأمان ----------
            section('الأمان والصلاحيات'),
            group([
              ListTile(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const A2ZSecurityCenter()),
                ),
                leading: Icon(
                  Icons.security_rounded,
                  color: cs.primary,
                  size: 22,
                ),
                title: const Text(
                  'الأمان ورمز الدفع',
                  style: TextStyle(
                    fontFamily: 'A2Z',
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                  ),
                ),
                subtitle: Text(
                  'مركز الأمان الكامل: رمز الدفع السري، كلمة المرور، توثيق الهوية، والجلسة',
                  style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const Icon(Icons.chevron_left_rounded, size: 20),
              ),
              ListTile(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const CustomerDevicesPage(),
                  ),
                ),
                leading: Icon(
                  Icons.devices_rounded,
                  color: cs.primary,
                  size: 22,
                ),
                title: const Text(
                  'الأجهزة الموثوقة',
                  style: TextStyle(
                    fontFamily: 'A2Z',
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                  ),
                ),
                subtitle: Text(
                  'مراجعة الأجهزة المسجلة وتفعيل جهاز أو إزالته',
                  style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const Icon(Icons.chevron_left_rounded, size: 20),
              ),
            ]),

            // ---------- الدعم وعن التطبيق ----------
            section('الدعم وعن التطبيق'),
            group([
              ListTile(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const CustomerSupportView(),
                  ),
                ),
                leading: Icon(
                  Icons.support_agent_rounded,
                  color: cs.primary,
                  size: 22,
                ),
                title: const Text(
                  'الدعم والمساعدة',
                  style: TextStyle(
                    fontFamily: 'A2Z',
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                  ),
                ),
                trailing: const Icon(Icons.chevron_left_rounded, size: 20),
              ),
              ListTile(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const CustomerAboutView()),
                ),
                leading: Icon(
                  Icons.info_outline_rounded,
                  color: cs.primary,
                  size: 22,
                ),
                title: const Text(
                  'عن التطبيق',
                  style: TextStyle(
                    fontFamily: 'A2Z',
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                  ),
                ),
                trailing: const Icon(Icons.chevron_left_rounded, size: 20),
              ),
              FutureBuilder<PackageInfo>(
                future: _packageInfo,
                builder: (ctx, snap) => ListTile(
                  dense: true,
                  leading: Icon(
                    Icons.tag_rounded,
                    color: A2Z.ink3Of(context),
                    size: 20,
                  ),
                  title: Text(
                    'إصدار التطبيق',
                    style: TextStyle(
                      fontFamily: 'A2Z',
                      fontWeight: FontWeight.w700,
                      fontSize: 12.5,
                      color: A2Z.ink3Of(context),
                    ),
                  ),
                  trailing: Text(
                    snap.data?.version ?? (snap.hasError ? '—' : '…'),
                    textDirection: TextDirection.ltr,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w900,
                      color: A2Z.ink3Of(context),
                    ),
                  ),
                ),
              ),
            ]),

            // ---------- الخروج ----------
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: A2Z.destructiveOf(context),
                  side: BorderSide(
                    color: A2Z.destructiveOf(context).withValues(alpha: 0.4),
                  ),
                ),
                onPressed: () async {
                  final ok = await confirmMoney(
                    context,
                    title: 'تسجيل الخروج',
                    amountLine: 'ستعود لشاشة الدخول',
                    confirmLabel: 'خروج',
                    danger: true,
                  );
                  if (ok && context.mounted) {
                    await context.read<AppState>().logout();
                  }
                },
                icon: const Icon(Icons.logout_rounded, size: 18),
                label: const Text(
                  'تسجيل الخروج',
                  style: TextStyle(
                    fontFamily: 'A2Z',
                    fontWeight: FontWeight.w900,
                    fontSize: 13.5,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // v16.5: منتقي اللغة — العربية مفعّلة رسمياً، والإنجليزية قيد التجهيز
  void _showLanguageSheet(BuildContext context) {
    final csNow = Theme.of(context).colorScheme;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(Icons.language_rounded, color: csNow.primary, size: 20),
            const SizedBox(width: 8),
            const Text(
              'لغة التطبيق',
              style: TextStyle(
                fontFamily: 'A2Z',
                fontWeight: FontWeight.w900,
                fontSize: 16,
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              // v16.9.12 (REQ العميل): أيقونات فلاتر بدل إيموجي الأعلام النصية
              leading: Icon(
                Icons.translate_rounded,
                color: csNow.primary,
                size: 22,
              ),
              title: const Text(
                'العربية',
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14),
              ),
              trailing: Icon(
                Icons.check_circle_rounded,
                color: csNow.primary,
                size: 20,
              ),
              onTap: () => Navigator.pop(ctx),
            ),
            ListTile(
              leading: Icon(
                Icons.language_rounded,
                color: csNow.onSurfaceVariant,
                size: 22,
              ),
              title: const Text(
                'English',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
              ),
              subtitle: const Text(
                'قيد التجهيز — تُتاح في تحديث قادم',
                style: TextStyle(fontSize: 10.5),
              ),
              enabled: false,
              trailing: const Icon(Icons.schedule_rounded, size: 18),
              onTap: null,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text(
              'إغلاق',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }
}
