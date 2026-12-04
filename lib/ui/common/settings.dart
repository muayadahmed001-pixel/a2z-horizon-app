// ============================================================
// A2Z — صفحة الإعدادات الموحّدة (كل الأدوار)
// العميل / التاجر / نقطة البيع / الكابتن / الوكيل / الإدارة تستخدم نفس
// المكونات: ترويسة حساب، مجموعات إعدادات، عناصر موحّدة، وإعدادات عامة مشتركة
// (الثيم، الإشعارات، تبديل البوابة، الدعم، الخروج) — هوية واحدة في كل البوابات.
// ============================================================
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import '../../core/constants.dart';
import '../../core/theme.dart';
import '../../state/app_state.dart';
import '../customer/customer_support_about_view.dart';
import '../notifications_screen.dart';
import 'premium.dart';
import 'security_center.dart';
import 'widgets.dart';

/// ترويسة الحساب في أعلى صفحة الإعدادات — نفس التصميم في كل الأدوار
class A2ZProfileHeader extends StatelessWidget {
  final String name;
  final String phone;
  final String roleLabel;
  // v16.9.12 (REQ العميل): أيقونة فلاتر بدل الإيموجي النصية — يقبل IconData
  // مباشرة أو إيموجي تُحوَّل تلقائياً عبر SectionHead.iconForEmoji
  final dynamic avatar;
  final String? kyc;
  final String? balanceLine;
  final VoidCallback? onTap;

  const A2ZProfileHeader({
    super.key,
    required this.name,
    required this.phone,
    required this.roleLabel,
    this.avatar = Icons.person_rounded,
    this.kyc,
    this.balanceLine,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final verified = kyc == 'VERIFIED';
    final pending = kyc == 'SUBMITTED';
    return Container(
      margin: const EdgeInsets.only(bottom: 18),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: A2Z.royalBlueGradient,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [BoxShadow(color: A2Z.primary.withValues(alpha: 0.25), blurRadius: 18, offset: const Offset(0, 8))],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(22),
          child: Row(
            children: [
              Container(
                width: 56,
                height: 56,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
                ),
                child: Icon(
                  avatar is IconData ? (avatar as IconData) : SectionHead.iconForEmoji(avatar.toString()),
                  size: 28,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: Colors.white, fontFamily: 'A2Z')),
                    const SizedBox(height: 4),
                    Text(phone,
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white.withValues(alpha: 0.8), fontFamily: 'A2Z')),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(roleLabel, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Colors.white)),
                        ),
                        if (kyc != null) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: verified
                                  ? const Color(0xFF22C55E).withValues(alpha: 0.28)
                                  : pending
                                      ? const Color(0xFFF59E0B).withValues(alpha: 0.28)
                                      : Colors.white.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              verified ? 'موثّق ✓' : pending ? 'توثيق قيد المراجعة' : 'غير موثّق',
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Colors.white.withValues(alpha: 0.95)),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (balanceLine != null) ...[
                      const SizedBox(height: 8),
                      Text(balanceLine!, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Color(0xFFFDE68A), fontFamily: 'A2Z')),
                    ],
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: Colors.white.withValues(alpha: 0.7)),
            ],
          ),
        ),
      ),
    );
  }
}

/// مجموعة إعدادات بعنوان وبطاقة — نفس الشكل في كل البوابات
class A2ZSettingsGroup extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final List<Widget> tiles;

  const A2ZSettingsGroup({super.key, required this.icon, required this.title, this.subtitle, required this.tiles});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PremiumSectionHead(icon: icon, title: title, sub: subtitle),
        PremiumCard(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          radius: 20,
          child: Column(
            children: [
              for (int i = 0; i < tiles.length; i++) ...[
                tiles[i],
                if (i < tiles.length - 1)
                  Divider(height: 1, thickness: 0.6, indent: 62, endIndent: 12, color: A2Z.lineOf(context)),
              ],
            ],
          ),
        ),
        const SizedBox(height: 22),
      ],
    );
  }
}

/// عنصر إعداد موحّد: أيقونة داخل مربع ملون + عنوان + وصف + (مفتاح تبديل | سهم | شارة)
class A2ZSettingsTile extends StatelessWidget {
  final IconData icon;
  final Color? tint;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool danger;
  final bool? toggleValue;
  final ValueChanged<bool>? onToggle;
  final String? badge;

  const A2ZSettingsTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.onTap,
    this.trailing,
    this.tint,
    this.danger = false,
    this.toggleValue,
    this.onToggle,
    this.badge,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final color = danger
        ? (dark ? const Color(0xFFF87171) : A2Z.destructiveOf(context))
        : (tint ?? A2Z.primary);
    final soft = danger ? color.withValues(alpha: 0.12) : color.withValues(alpha: 0.10);

    Widget? tr;
    if (toggleValue != null) {
      tr = Switch(value: toggleValue!, onChanged: onToggle, activeThumbColor: color);
    } else if (trailing != null) {
      tr = trailing;
    } else if (badge != null) {
      tr = Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: cs.primaryContainer, borderRadius: BorderRadius.circular(20)),
        child: Text(badge!, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: cs.onPrimaryContainer)),
      );
    } else if (onTap != null) {
      tr = Icon(Icons.chevron_right_rounded, color: A2Z.inkSoftOf(context));
    }

    return ListTile(
      onTap: toggleValue != null ? null : onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      minLeadingWidth: 44,
      leading: Container(
        width: 42,
        height: 42,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: soft, borderRadius: BorderRadius.circular(13)),
        child: Icon(icon, size: 22, color: color),
      ),
      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: A2Z.inkOf(context), fontFamily: 'A2Z')),
      subtitle: subtitle == null
          ? null
          : Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(subtitle!, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: A2Z.inkSoftOf(context), height: 1.35, fontFamily: 'A2Z')),
            ),
      trailing: tr,
    );
  }
}

/// الإعدادات العامة المشتركة — حرفياً نفس المجموعة في كل دور
/// REQ العميل: «إعدادات المستخدم غير مكتملة» — بلاط الحساب والأمان الآن
/// يظهر في كل البوابات (التاجر/نقطة البيع/الكابتن/الوكيل/الإدارة) ويفتح
/// مركز الأمان الكامل (رمز الدفع + كلمة المرور + التوثيق + الجلسة).
class A2ZCommonSettings extends StatelessWidget {
  final String portalLabel;
  final bool showAccount;
  final VoidCallback? onOpenAccount;

  const A2ZCommonSettings({super.key, this.portalLabel = '', this.showAccount = true, this.onOpenAccount});

  Future<void> _logout(BuildContext context) async {
    final ok = await A2ZDialogs.confirm(
      context,
      title: 'تسجيل الخروج',
      message: 'هل تريد تسجيل الخروج من حسابك؟',
      subMessage: 'ستبقى بيانات هذا الجهاز محفوظة ويمكنك الدخول مجدداً في أي وقت.',
      confirmLabel: 'تسجيل الخروج',
      danger: true,
      icon: Icons.logout_rounded,
    );
    if (ok && context.mounted) await context.read<AppState>().logout();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return A2ZSettingsGroup(
      icon: Icons.tune_rounded,
      title: 'الإعدادات العامة',
      subtitle: portalLabel.isEmpty ? null : 'بوابة $portalLabel',
      tiles: [
        A2ZSettingsTile(
          icon: app.isNight ? Icons.wb_sunny_rounded : Icons.nightlight_round,
          title: 'الوضع الليلي',
          subtitle: 'تبديل مظهر التطبيق بين الفاتح والليلي',
          toggleValue: app.isNight,
          onToggle: (_) => app.toggleTheme(),
        ),
        A2ZSettingsTile(
          icon: Icons.notifications_rounded,
          title: 'الإشعارات',
          subtitle: 'كل حركة مالية أو طلب تصل هنا',
          badge: app.unread > 0 ? '${app.unread} جديد' : null,
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationsScreen())),
        ),
        if (app.availablePortals.length > 1)
          A2ZSettingsTile(
            icon: Icons.swap_horiz_rounded,
            title: 'تبديل البوابة',
            subtitle: 'الانتقال بين ${app.availablePortals.map(_portalName).where((n) => n.isNotEmpty).join(' • ')}',
            onTap: () => const PortalSwitchPill().openPortalSheet(context),
          ),
        if (showAccount)
          A2ZSettingsTile(
            icon: Icons.security_rounded,
            title: 'الحساب والأمان',
            subtitle: 'رمز الدفع السري، كلمة المرور، توثيق الهوية، والجلسة',
            onTap: onOpenAccount ??
                () => Navigator.push(context, MaterialPageRoute(builder: (_) => const A2ZSecurityCenter())),
          ),
        A2ZSettingsTile(
          icon: Icons.support_agent_rounded,
          title: 'الدعم والمساعدة',
          subtitle: 'الأسئلة الشائعة، تواصل معنا، عن المنصة',
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CustomerSupportView())),
        ),
        A2ZSettingsTile(
          icon: Icons.logout_rounded,
          title: 'تسجيل الخروج',
          subtitle: 'الخروج من الحساب مع بقاء بيانات الجهاز',
          danger: true,
          onTap: () => _logout(context),
        ),
      ],
    );
  }

  static String _portalName(String p) => switch (p) {
        'client' => 'العميل',
        'merchant' => 'التاجر',
        'pos' => 'نقطة البيع',
        'driver' => 'الكابتن',
        'agent' => 'الوكيل',
        'admin' => 'الإدارة',
        _ => '',
      };
}

/// تذييل الإصدار — يُقرأ من package_info_plus في كل البوابات
class A2ZVersionFooter extends StatelessWidget {
  const A2ZVersionFooter({super.key});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<PackageInfo>(
      future: PackageInfo.fromPlatform(),
      builder: (context, snap) {
        final info = snap.data;
        final text = info == null ? 'A2Z Horizon' : 'A2Z Horizon • v${info.version} (${info.buildNumber})';
        return Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 28),
          child: Text(text, textAlign: TextAlign.center, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: A2Z.inkSoftOf(context), fontFamily: 'A2Z')),
        );
      },
    );
  }
}

/// لفّة صفحة الإعدادات القياسية: خلفية + تمرير + مساحة آمنة
class A2ZSettingsScaffold extends StatelessWidget {
  final String title;
  final List<Widget> children;
  final List<Widget>? actions;

  const A2ZSettingsScaffold({super.key, required this.title, required this.children, this.actions});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: A2ZAppBar(title: title, actions: actions),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: children,
        ),
      ),
    );
  }
}

/// تسمية الدور بالعربية من كود الدور
String a2zRoleLabel(String role) => Roles.labels[role] ?? role;
