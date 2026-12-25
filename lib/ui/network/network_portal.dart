// ============================================================
// A2Z HORIZON — بوابة مدير شبكة واي فاي (v16.51 — طلب العميل)
// لوحة إدارة الغرفة المعتمدة: ترحيب باسم الشركة + حالة الاعتماد +
// بطاقة الشركة من سجل provider_registrations + نقاط الشبكة +
// مسار الطلبات المتاحة عبر الشبكة — بتصميم ذهبي فخم متسق (A2Z Design).
// حالات اللوحة: معتمد (كاملة) / قيد المراجعة (طلبك قيد مراجعة الإدارة) /
// لم يسجّل (زر يوجه لصفحة الأنشطة للتسجيل).
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart' show Dates;
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/settings.dart';
import '../common/widgets.dart' hide A2ZAppBar;
import '../design/a2z_design.dart';
import '../notifications_screen.dart';
import '../registry/registry_portal.dart';

class NetworkPortal extends StatefulWidget {
  const NetworkPortal({super.key});

  @override
  State<NetworkPortal> createState() => _NetworkPortalState();
}

class _NetworkPortalState extends State<NetworkPortal> {
  bool _loading = true;
  List<ProviderReg> _regs = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final app = context.read<AppState>();
    final me = app.me;
    if (me == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    try {
      final regs = await app.repo.myProviderRegs(userId: me.id, phone: me.phone);
      if (!mounted) return;
      setState(() {
        // طلبات الشبكة فقط — طلبات شركات التوصيل لها لوحتها المستقلة
        _regs = regs.where((r) => r.kind == ProviderReg.kindWifi).toList();
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  ProviderReg? get _approved {
    for (final r in _regs) {
      if (r.status == 'APPROVED') return r;
    }
    return null;
  }

  ProviderReg? get _pending {
    for (final r in _regs) {
      if (r.status == 'PENDING') return r;
    }
    return null;
  }

  ProviderReg? get _rejected {
    for (final r in _regs) {
      if (r.status == 'REJECTED') return r;
    }
    return null;
  }

  /// التسجيل يبدأ من صفحة الأنشطة (تبويب الأنشطة أول بوابات العميل) —
  /// بطاقة «سجّل شبكة واي فاي» تفتح ورقة التسجيل الذاتي
  void _goRegister() {
    final app = context.read<AppState>();
    if (app.availablePortals.contains('client')) app.setPortal('client');
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return A2ZPageScaffold(
      appBar: A2ZAppBar(
        title: 'لوحة مدير الشبكة',
        automaticallyImplyLeading: false,
        actions: [
          const PortalSwitchPill(),
          const SizedBox(width: 6),
          IconButton(
            tooltip: app.isNight ? 'الوضع الفاتح' : 'الوضع الليلي',
            icon: Icon(app.isNight ? Icons.wb_sunny_rounded : Icons.nightlight_round, size: 22),
            onPressed: app.toggleTheme,
          ),
          IconButton(
            tooltip: 'الإشعارات',
            icon: A2ZBadge(
              count: app.unread,
              tone: A2ZTone.danger,
              child: const Icon(Icons.notifications_none_rounded, size: 22),
            ),
            onPressed: () async {
              await Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationsScreen()));
              if (mounted) app.bump();
            },
          ),
        ],
      ),
      body: _loading
          ? const LoadingView(label: 'جارٍ تحميل بيانات شبكتك…')
          : RefreshIndicator(
              onRefresh: () async {
                await app.refresh();
                await _load();
              },
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.only(bottom: 24),
                children: [
                  _heroCard(),
                  if (_approved != null) ..._approvedSections(app) else ..._noApprovalSections(),
                ],
              ),
            ),
    );
  }

  // ============ البطاقة الذهبية الترحيبية (حالة الاعتماد) ============
  Widget _heroCard() {
    final reg = _approved ?? _pending ?? _rejected;
    final bool approved = _approved != null;
    final String company = reg?.companyName ?? 'شبكة واي فاي';
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 16, 20, 4),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: A2Z.goldGradient,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: A2Z.gold.withValues(alpha: 0.35),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.75),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFAA771C).withValues(alpha: 0.35)),
                ),
                alignment: Alignment.center,
                child: const Icon(Icons.wifi_rounded, size: 26, color: Color(0xFF8A6D1A)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      company,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'A2Z',
                        fontWeight: FontWeight.w900,
                        fontSize: 17,
                        color: Color(0xFF3F2D00),
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      approved ? 'لوحة إدارة شبكة واي فاي معتمدة — A2Z Horizon' : 'شبكتك قيد الاعتماد من إدارة المنصة — A2Z Horizon',
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF6B5314)),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: approved ? const Color(0xFF1B5E20) : const Color(0xFF8A5A00),
                  borderRadius: BorderRadius.circular(A2ZRadius.full),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(approved ? Icons.verified_rounded : Icons.hourglass_top_rounded,
                        size: 14, color: Colors.white),
                    const SizedBox(width: 5),
                    Text(
                      approved ? 'شريك معتمد' : 'قيد المراجعة',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        fontFamily: 'A2Z',
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              if (reg != null)
                Text(
                  'تاريخ الطلب: ${Dates.fmtDate(reg.createdAt)}',
                  style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Color(0xFF6B5314)),
                ),
            ],
          ),
        ],
      ),
    );
  }

  // ============ الحالة: لم يُعتمد بعد (قيد المراجعة / لم يسجّل) ============
  List<Widget> _noApprovalSections() {
    final pending = _pending;
    final rejected = _rejected;
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
        child: A2ZCard(
          child: Column(
            children: [
              EmptyState(
                icon: pending != null ? Icons.hourglass_top_rounded : Icons.wifi_find_rounded,
                title: pending != null
                    ? 'طلبك قيد مراجعة الإدارة'
                    : rejected != null
                        ? 'لم يُعتمد طلبك السابق'
                        : 'لم تسجّل شبكتك بعد',
                sub: pending != null
                    ? 'سلّمت طلب تسجيل «${pending.companyName}» بتاريخ ${Dates.fmtDate(pending.createdAt)} — تراجع الإدارة بيانات الشبكة وستصلك نتيجة الاعتماد عبر الإشعارات.'
                    : rejected != null
                        ? 'نعتذر، لم يكتمل اعتماد «${rejected.companyName}»: ${rejected.reviewNote ?? 'غير مكتمل'}. يمكنك تسجيل شبكتك من جديد بعد استيفاء الشروط.'
                        : 'هذه اللوحة لمديري شبكات الواي فاي المعتمدين — سجّل شبكتك من صفحة الأنشطة وستفتح اللوحة فور اعتماد الإدارة.',
              ),
              const SizedBox(height: 4),
              A2ZButton(
                label: 'سجّل شبكتك من صفحة الأنشطة',
                icon: Icons.wifi_rounded,
                onPressed: _goRegister,
                fullWidth: true,
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 8),
      const A2ZCommonSettings(portalLabel: 'مدير الشبكة'),
    ];
  }

  // ============ الحالة المعتمدة: أقسام اللوحة الكاملة ============
  List<Widget> _approvedSections(AppState app) {
    final reg = _approved!;
    return [
      // ===== بطاقة الشركة: بيانات سجل provider_registrations =====
      A2ZSettingsGroup(
        icon: Icons.business_rounded,
        title: 'بطاقة الشركة',
        subtitle: 'كما سجّلتها واعتمدتها الإدارة',
        tiles: [
          A2ZSettingsTile(
            icon: Icons.wifi_rounded,
            title: 'اسم الشبكة',
            subtitle: reg.companyName,
            tint: A2Z.gold,
          ),
          A2ZSettingsTile(
            icon: Icons.location_city_rounded,
            title: 'المدينة / القرية',
            subtitle: reg.city,
            tint: A2Z.gold,
          ),
          A2ZSettingsTile(
            icon: Icons.map_rounded,
            title: 'الحي / المنطقة المخدومة',
            subtitle: (reg.area ?? '').trim().isEmpty ? 'غير محددة' : reg.area!,
            tint: A2Z.gold,
          ),
          A2ZSettingsTile(
            icon: Icons.phone_rounded,
            title: 'هاتف التواصل',
            subtitle: reg.phone,
            tint: A2Z.gold,
          ),
          A2ZSettingsTile(
            icon: Icons.person_rounded,
            title: 'المسؤول / المالك',
            subtitle: reg.contactName,
            tint: A2Z.gold,
          ),
        ],
      ),

      // ===== أعضاء ونقاط الشبكة =====
      A2ZSettingsGroup(
        icon: Icons.hub_rounded,
        title: 'أعضاء ونقاط الشبكة',
        subtitle: 'نقاط البث والباقات واشتراكات العملاء',
        tiles: [
          // مساحة عمل الشبكة على الخادم — إدارة الباقات والمخزون والفريق
          if (app.hasServerSession)
            A2ZSettingsTile(
              icon: Icons.dashboard_customize_rounded,
              title: 'مساحة عمل الشبكة',
              subtitle: 'الباقات والمخزون وفريق الشبكة من لوحة المزودين',
              badge: 'خادم',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const RegistryPortalView()),
              ),
              tint: A2Z.primaryOf(context),
            ),
          A2ZSettingsTile(
            icon: Icons.router_rounded,
            title: 'نقاط البث',
            subtitle: 'لم تُضف نقاط بث بعد — تُدار نقاط الشبكة من مساحة العمل بعد ربطها مع الإدارة',
            tint: A2Z.warnOf(context),
          ),
        ],
      ),

      // ===== مسار الطلبات المتاحة عبر الشبكة =====
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: A2ZCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: A2Z.gold.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(A2ZRadius.sm),
                      border: Border.all(color: A2Z.gold.withValues(alpha: 0.35)),
                    ),
                    alignment: Alignment.center,
                    child: Icon(Icons.receipt_long_rounded, size: 18, color: A2Z.gold),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'طلبات عبر شبكتك',
                      style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 14.5),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              EmptyState(
                icon: Icons.inbox_rounded,
                title: 'لا توجد طلبات مرتبطة بشبكتك بعد',
                sub: 'عندما تُربط بطاقات وباقات شبكتك بطلبات العملاء في المنصة تظهر هنا بأرباحها وأحوالها.',
              ),
            ],
          ),
        ),
      ),

      const SizedBox(height: 8),
      const A2ZCommonSettings(portalLabel: 'مدير الشبكة'),
    ];
  }
}
