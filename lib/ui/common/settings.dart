// ============================================================
// A2Z — صفحة الإعدادات الموحّدة (كل الأدوار)
// v16.40 (المرحلة أ): مبنية على نظام التصميم A2Z Design Language 2.0
// (A2ZSectionHeader + A2ZCard + A2ZListTile + A2ZBadge + A2ZPageScaffold)
// مع دعم كامل للوضع الفاتح والليلي وRTL — نفس الهوية في كل البوابات.
// ============================================================
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import '../../core/constants.dart';
import '../../state/app_state.dart';
import '../customer/customer_support_about_view.dart';
import '../design/a2z_design.dart';
import '../notifications_screen.dart';
import 'security_center.dart';
import 'widgets.dart' hide A2ZAppBar;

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
    final bool verified = kyc == 'VERIFIED';
    final bool pending = kyc == 'SUBMITTED';
    return Container(
      margin: const EdgeInsets.only(bottom: A2ZSpace.lg),
      decoration: BoxDecoration(
        gradient: A2Z.royalBlueGradient,
        borderRadius: BorderRadius.circular(A2ZRadius.xl),
        boxShadow: A2ZShadow.raised(context),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(A2ZRadius.xl),
          child: Padding(
            padding: const EdgeInsets.all(A2ZSpace.lg),
            child: Row(
              children: [
                Container(
                  width: 58,
                  height: 58,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(A2ZRadius.lg),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.32)),
                  ),
                  child: Icon(
                    avatar is IconData
                        ? (avatar as IconData)
                        : SectionHead.iconForEmoji(avatar.toString()),
                    size: 28,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(width: A2ZSpace.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                          fontFamily: 'A2Z',
                        ),
                      ),
                      const SizedBox(height: A2ZSpace.xs),
                      Text(
                        phone,
                        textDirection: TextDirection.ltr,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Colors.white.withValues(alpha: 0.82),
                          fontFamily: 'A2Z',
                        ),
                      ),
                      const SizedBox(height: A2ZSpace.sm),
                      Wrap(
                        spacing: A2ZSpace.sm,
                        runSpacing: A2ZSpace.xs,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          _headerPill(
                            label: roleLabel,
                            bg: Colors.white.withValues(alpha: 0.18),
                          ),
                          if (kyc != null)
                            _headerPill(
                              label: verified
                                  ? 'موثّق ✓'
                                  : pending
                                      ? 'توثيق قيد المراجعة'
                                      : 'غير موثّق',
                              bg: verified
                                  ? A2Z.ok.withValues(alpha: 0.32)
                                  : pending
                                      ? A2Z.warn.withValues(alpha: 0.32)
                                      : Colors.white.withValues(alpha: 0.12),
                            ),
                        ],
                      ),
                      if (balanceLine != null) ...[
                        const SizedBox(height: A2ZSpace.sm),
                        Text(
                          balanceLine!,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: A2Z.goldLight, // v16.42: goldLight الهوية بدل كهرمان FDE68A
                            fontFamily: 'A2Z',
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (onTap != null)
                  Icon(
                    a2zChevron(context),
                    color: Colors.white.withValues(alpha: 0.72),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _headerPill({required String label, required Color bg}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(A2ZRadius.full),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: Colors.white,
          fontFamily: 'A2Z',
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

  const A2ZSettingsGroup({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    required this.tiles,
  });

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        A2ZSectionHeader(
          icon: icon,
          title: title,
          subtitle: subtitle,
          padding: const EdgeInsets.only(top: A2ZSpace.xs, bottom: A2ZSpace.sm),
        ),
        A2ZCard(
          shadow: A2ZShadowLevel.card,
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          radius: A2ZRadius.lg,
          child: Column(
            children: [
              for (int i = 0; i < tiles.length; i++) ...[
                tiles[i],
                if (i < tiles.length - 1)
                  Divider(
                    height: 1,
                    thickness: 0.6,
                    indent: 58,
                    endIndent: 12,
                    color: cs.outlineVariant.withValues(alpha: 0.55),
                  ),
              ],
            ],
          ),
        ),
        const SizedBox(height: A2ZSpace.lg),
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
    final ColorScheme cs = Theme.of(context).colorScheme;
    final A2ZTokens t = A2ZTokens.of(context);
    final Color color = danger
        ? t.danger
        : (tint ?? cs.primary);
    final Color soft = color.withValues(alpha: 0.12);

    Widget? tr;
    if (toggleValue != null) {
      // v16.46.5 (QA r2 — a11y): مفتاح التبديل يُعلن باسم الإعداد نفسه
      // («الوضع الليلي» مثلاً) لا «مفتاح تشغيل» فحسب — التسمية كانت تعتمد
      // على نص الشريكة المجاورة فقط.
      tr = Semantics(
        label: title,
        toggled: toggleValue,
        child: Switch(
          value: toggleValue!,
          onChanged: onToggle,
        ),
      );
    } else if (trailing != null) {
      tr = trailing;
    } else if (badge != null) {
      tr = A2ZBadge(
        label: badge!,
        tone: danger ? A2ZTone.danger : A2ZTone.primary,
      );
    }

    return A2ZListTile(
      onTap: toggleValue != null ? null : onTap,
      danger: danger,
      dense: true,
      title: title,
      subtitle: subtitle,
      trailing: tr,
      chevron: onTap != null &&
          trailing == null &&
          toggleValue == null &&
          badge == null,
      padding: const EdgeInsets.symmetric(
        horizontal: A2ZSpace.sm,
        vertical: A2ZSpace.xs,
      ),
      leading: Container(
        width: 42,
        height: 42,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: soft,
          borderRadius: BorderRadius.circular(A2ZRadius.md),
        ),
        child: Icon(icon, size: 22, color: color),
      ),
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

  const A2ZCommonSettings({
    super.key,
    this.portalLabel = '',
    this.showAccount = true,
    this.onOpenAccount,
  });

  Future<void> _logout(BuildContext context) async {
    final bool ok = await A2ZDialogs.confirm(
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
    // v16.46.3 (PERF-ROLES): المجموعة تشاهد ثلاث خانات فقط (الوضع الليلي، عدد
    // غير المقروء، قائمة البوابات) بدل كل حالة التطبيق — كانت تُعاد بناؤها مع
    // كل notify (استطلاع كل ٢٥ ث، كل مزامنة وحركة) في كل صفحات الإعدادات.
    final ({bool night, int unread, List<String> portals}) s =
        context.select<AppState, ({bool night, int unread, List<String> portals})>(
      (AppState a) => (night: a.isNight, unread: a.unread, portals: a.availablePortals),
    );
    final AppState app = context.read<AppState>();
    return A2ZSettingsGroup(
      icon: Icons.tune_rounded,
      title: 'الإعدادات العامة',
      subtitle: portalLabel.isEmpty ? null : 'بوابة $portalLabel',
      tiles: [
        A2ZSettingsTile(
          icon: s.night ? Icons.wb_sunny_rounded : Icons.nightlight_round,
          title: 'الوضع الليلي',
          subtitle: 'تبديل مظهر التطبيق بين الفاتح والليلي',
          toggleValue: s.night,
          onToggle: (_) => app.toggleTheme(),
        ),
        A2ZSettingsTile(
          icon: Icons.notifications_rounded,
          title: 'الإشعارات',
          subtitle: 'كل حركة مالية أو طلب تصل هنا',
          badge: s.unread > 0 ? '${s.unread} جديد' : null,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const NotificationsScreen()),
          ),
        ),
        if (s.portals.length > 1)
          A2ZSettingsTile(
            icon: Icons.swap_horiz_rounded,
            title: 'تبديل البوابة',
            subtitle:
                'الانتقال بين ${s.portals.map(_portalName).where((n) => n.isNotEmpty).join(' • ')}',
            onTap: () => const PortalSwitchPill().openPortalSheet(context),
          ),
        if (showAccount)
          A2ZSettingsTile(
            icon: Icons.security_rounded,
            title: 'الحساب والأمان',
            subtitle: 'رمز الدفع السري، كلمة المرور، توثيق الهوية، والجلسة',
            onTap: onOpenAccount ??
                () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const A2ZSecurityCenter()),
                    ),
          ),
        A2ZSettingsTile(
          icon: Icons.support_agent_rounded,
          title: 'الدعم والمساعدة',
          subtitle: 'الأسئلة الشائعة، تواصل معنا، عن المنصة',
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const CustomerSupportView()),
          ),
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
    final ColorScheme cs = Theme.of(context).colorScheme;
    return FutureBuilder<PackageInfo>(
      future: PackageInfo.fromPlatform(),
      builder: (BuildContext context, AsyncSnapshot<PackageInfo> snap) {
        final PackageInfo? info = snap.data;
        final String text = info == null
            ? 'A2Z Horizon'
            : 'A2Z Horizon • v${info.version} (${info.buildNumber})';
        return Padding(
          padding: const EdgeInsets.only(top: A2ZSpace.xs, bottom: A2ZSpace.xxl),
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: cs.onSurfaceVariant,
              fontFamily: 'A2Z',
            ),
          ),
        );
      },
    );
  }
}

/// لفّة صفحة الإعدادات القياسية: A2ZPageScaffold + شريط علوي موحد + تمرير
class A2ZSettingsScaffold extends StatelessWidget {
  final String title;
  final List<Widget> children;
  final List<Widget>? actions;

  const A2ZSettingsScaffold({
    super.key,
    required this.title,
    required this.children,
    this.actions,
  });

  @override
  Widget build(BuildContext context) {
    return A2ZPageScaffold(
      appBar: A2ZAppBar(title: title, actions: actions),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          A2ZSpace.lg,
          A2ZSpace.lg,
          A2ZSpace.lg,
          A2ZSpace.xxl,
        ),
        children: children,
      ),
    );
  }
}

/// تسمية الدور بالعربية من كود الدور
String a2zRoleLabel(String role) => Roles.labels[role] ?? role;
