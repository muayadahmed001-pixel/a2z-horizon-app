// ============================================================
// A2Z HORIZON — بوابة شركة التوصيل (v16.51 — طلب العميل)
// لوحة إدارة غرفة التوصيل المعتمدة: بطاقة الشركة + إدارة مكتب
// التوصيل (delivery_offices: الرسوم/المدينة/الوقت المتوقع) +
// مهام التوصيل النشطة (طلبات IN_DELIVERY عبر deliveryOfficeId) +
// كباتن الشركة + إيرادات أتعاب التوصيل — تصميم A2Z ذهبي متسق.
// حالات اللوحة: معتمد (كاملة) / قيد المراجعة / لم يسجّل (زر
// يوجه لصفحة الأنشطة للتسجيل).
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:provider/provider.dart';

import '../../core/constants.dart';
import '../../core/format.dart' show Dates, Money;
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/settings.dart';
import '../common/widgets.dart' hide A2ZAppBar;
import '../design/a2z_design.dart';
import '../notifications_screen.dart';

class DeliveryCompanyPortal extends StatefulWidget {
  const DeliveryCompanyPortal({super.key});

  @override
  State<DeliveryCompanyPortal> createState() => _DeliveryCompanyPortalState();
}

class _DeliveryCompanyPortalState extends State<DeliveryCompanyPortal> {
  bool _loading = true;
  List<ProviderReg> _regs = const [];
  List<DeliveryOffice> _offices = const [];
  List<Order> _activeOrders = const [];
  List<Order> _deliveredOrders = const [];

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
      // طلبات شركة التوصيل فقط — شبكات الواي فاي لها لوحتها المستقلة
      final regs = await app.repo.myProviderRegs(userId: me.id, phone: me.phone);
      _regs = regs.where((r) => r.kind == ProviderReg.kindDelivery).toList();
      final approved = _approved;
      _offices = const [];
      _activeOrders = const [];
      _deliveredOrders = const [];
      if (approved != null) {
        // مكاتب الشركة: تُربط بالتسجيل عبر هاتف الشركة أو اسمها الصريح —
        // لا يوجد عمود مالك في جدول delivery_offices (قيد مسجَّل للتقرير)
        final offices = await app.repo.deliveryOffices(activeOnly: false);
        _offices = offices
            .where((o) => (o.phone.isNotEmpty && o.phone == approved.phone) || o.name == approved.companyName)
            .toList();
        if (_offices.isNotEmpty) {
          final ids = _offices.map((o) => o.id).toSet();
          final active = await app.repo.orders(statuses: [OrderStatus.inDelivery], limit: 200);
          _activeOrders = active.where((o) => o.deliveryOfficeId != null && ids.contains(o.deliveryOfficeId)).toList();
          final delivered = await app.repo.orders(statuses: [OrderStatus.delivered], limit: 200);
          _deliveredOrders =
              delivered.where((o) => o.deliveryOfficeId != null && ids.contains(o.deliveryOfficeId)).toList();
        }
      }
    } catch (_) {
      // فشل الجلب يُبقي آخر بيانات ناجحة ولا يكسر اللوحة
    }
    if (mounted) setState(() => _loading = false);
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

  int get _activeFees => _activeOrders.fold<int>(0, (s, o) => s + o.deliveryFee);
  int get _deliveredFees => _deliveredOrders.fold<int>(0, (s, o) => s + o.deliveryFee);

  /// التسجيل يبدأ من صفحة الأنشطة (تبويب الأنشطة أول بوابات العميل) —
  /// بطاقة «سجّل غرفة توصيل» تفتح ورقة التسجيل الذاتي
  void _goRegister() {
    final app = context.read<AppState>();
    if (app.availablePortals.contains('client')) app.setPortal('client');
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return A2ZPageScaffold(
      appBar: A2ZAppBar(
        title: 'لوحة شركة التوصيل',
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
          ? const LoadingView(label: 'جارٍ تحميل بيانات شركة التوصيل…')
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
    final String company = reg?.companyName ?? 'شركة توصيل';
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
                child: const Icon(Icons.local_shipping_rounded, size: 26, color: Color(0xFF8A6D1A)),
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
                      approved ? 'لوحة إدارة شركة توصيل معتمدة — A2Z Horizon' : 'شركتك قيد الاعتماد من إدارة المنصة — A2Z Horizon',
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
                icon: pending != null ? Icons.hourglass_top_rounded : Icons.local_shipping_outlined,
                title: pending != null
                    ? 'طلبك قيد مراجعة الإدارة'
                    : rejected != null
                        ? 'لم يُعتمد طلبك السابق'
                        : 'لم تسجّل شركة التوصيل بعد',
                sub: pending != null
                    ? 'سلّمت طلب تسجيل «${pending.companyName}» بتاريخ ${Dates.fmtDate(pending.createdAt)} — تراجع الإدارة بيانات الشركة وستصلك نتيجة الاعتماد عبر الإشعارات.'
                    : rejected != null
                        ? 'نعتذر، لم يكتمل اعتماد «${rejected.companyName}»: ${rejected.reviewNote ?? 'غير مكتمل'}. يمكنك تسجيل شركتك من جديد بعد استيفاء الشروط.'
                        : 'هذه اللوحة لشركات التوصيل المعتمدة — سجّل شركتك من صفحة الأنشطة وستفتح اللوحة فور اعتماد الإدارة.',
              ),
              const SizedBox(height: 4),
              A2ZButton(
                label: 'سجّل شركة التوصيل من صفحة الأنشطة',
                icon: Icons.local_shipping_rounded,
                onPressed: _goRegister,
                fullWidth: true,
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 8),
      const A2ZCommonSettings(portalLabel: 'شركة التوصيل'),
    ];
  }

  // ============ الحالة المعتمدة: أقسام اللوحة الكاملة ============
  List<Widget> _approvedSections(AppState app) {
    final reg = _approved!;
    return [
      // ===== بطاقة الشركة =====
      A2ZSettingsGroup(
        icon: Icons.business_rounded,
        title: 'بطاقة الشركة',
        subtitle: 'كما سجّلتها واعتمدتها الإدارة',
        tiles: [
          A2ZSettingsTile(
            icon: Icons.local_shipping_rounded,
            title: 'اسم شركة التوصيل',
            subtitle: reg.companyName,
            tint: A2Z.gold,
          ),
          A2ZSettingsTile(
            icon: Icons.location_city_rounded,
            title: 'المدينة',
            subtitle: reg.city,
            tint: A2Z.gold,
          ),
          A2ZSettingsTile(
            icon: Icons.map_rounded,
            title: 'نطاق التغطية',
            subtitle: (reg.area ?? '').trim().isEmpty ? 'غير محدد' : reg.area!,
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

      // ===== إيرادات أتعاب التوصيل =====
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Row(
          children: [
            Expanded(
              child: A2ZStatTile(
                icon: Icons.payments_rounded,
                label: 'أتعاب التوصيل المسلَّمة',
                value: '${Money.fmt(_deliveredFees)} ر.ي',
                sub: '${_deliveredOrders.length} طلباً مُسلَّماً',
                tone: A2ZTone.success,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: A2ZStatTile(
                icon: Icons.pending_actions_rounded,
                label: 'أتعاب قيد التحصيل',
                value: '${Money.fmt(_activeFees)} ر.ي',
                sub: '${_activeOrders.length} مهمة جارية',
                tone: A2ZTone.warning,
              ),
            ),
          ],
        ),
      ),

      // ===== إدارة مكتب التوصيل =====
      A2ZSettingsGroup(
        icon: Icons.store_rounded,
        title: 'مكاتب التوصيل',
        subtitle: 'الرسوم والمدينة والوقت المتوقع لكل مكتب',
        tiles: [
          A2ZSettingsTile(
            icon: Icons.add_business_rounded,
            title: 'إضافة مكتب توصيل',
            subtitle: 'مكتب جديد باسم شركتك يظهر للعملاء في خيارات التوصيل',
            tint: A2Z.okOf(context),
            onTap: () => _openOfficeEditor(app, reg, existing: null),
          ),
          for (final o in _offices)
            A2ZSettingsTile(
              icon: Icons.local_shipping_rounded,
              title: o.name,
              subtitle: '${o.city} • ${Money.fmt(o.fee)} ر.ي • ${o.estimatedTime}',
              tint: o.isActive ? A2Z.primaryOf(context) : A2Z.mutedOf(context),
              badge: o.isActive ? 'يعمل' : 'موقوف',
              onTap: () => _openOfficeEditor(app, reg, existing: o),
            ),
        ],
      ),

      // ===== مهام التوصيل النشطة =====
      _sectionCard(
        icon: Icons.moped_rounded,
        title: 'مهام التوصيل النشطة',
        child: _activeOrders.isEmpty
            ? EmptyState(
                icon: Icons.inbox_rounded,
                title: 'لا توجد مهام توصيل نشطة',
                sub: 'طلبات «قيد التوصيل» المرتبطة بمكاتب شركتك تظهر هنا لحظة انطلاقها مع الكباتن.',
              )
            : Column(
                children: [
                  for (final o in _activeOrders)
                    A2ZListTile(
                      dense: true,
                      leading: Container(
                        width: 40,
                        height: 40,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: A2Z.primaryOf(context).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(A2ZRadius.md),
                        ),
                        child: Icon(Icons.moped_rounded, size: 20, color: A2Z.primaryOf(context)),
                      ),
                      title: 'طلب ${o.code}',
                      subtitle:
                          'أجرة التوصيل ${Money.fmt(o.deliveryFee)} ر.ي • ${OrderStatus.labels[o.status] ?? o.status} • ${Dates.fmtDate(o.createdAt)}',
                      trailing: A2ZBadge(label: 'نشطة', tone: A2ZTone.info),
                    ),
                ],
              ),
      ),

      // ===== كباتن الشركة =====
      _sectionCard(
        icon: Icons.groups_rounded,
        title: 'كباتن الشركة',
        child: EmptyState(
          icon: Icons.person_add_alt_rounded,
          title: 'أضف كباتنك قريباً',
          sub: 'ربط كباتن الشركة بحساباتهم قادم قريباً — حتى ذلك الحين يدخل كباتنك لبوابة الكابتن من «دخول الفريق» في صفحة الأنشطة.',
        ),
      ),

      const SizedBox(height: 8),
      const A2ZCommonSettings(portalLabel: 'شركة التوصيل'),
    ];
  }

  // ============ رأس قسم داخل بطاقة ============
  Widget _sectionCard({required IconData icon, required String title, required Widget child}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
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
                  child: Icon(icon, size: 18, color: A2Z.gold),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 14.5),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            child,
          ],
        ),
      ),
    );
  }

  // ============ ورقة إضافة/تعديل مكتب التوصيل ============
  Future<void> _openOfficeEditor(AppState app, ProviderReg reg, {DeliveryOffice? existing}) async {
    final nameCtrl = TextEditingController(
      text: existing?.name ?? reg.companyName,
    );
    final cityCtrl = TextEditingController(text: existing?.city ?? reg.city);
    final phoneCtrl = TextEditingController(text: existing?.phone ?? reg.phone);
    // الرسوم تُدخل بالريال اليمني الصحيح وتُخزَّن بوحدات 0.01 (كما في لوحة الإدارة)
    final feeCtrl = TextEditingController(
      text: existing == null ? '' : ((existing.fee / 100).round()).toString(),
    );
    final etaCtrl = TextEditingController(text: existing?.estimatedTime ?? '30-45 دقيقة');

    final saved = await showA2ZSheet<bool>(
      context,
      title: existing == null ? 'إضافة مكتب توصيل' : 'تعديل مكتب التوصيل',
      subtitle: 'رسوم التوصيل والمدينة والوقت المتوقع — يظهر المكتب للعملاء في خيارات التوصيل',
      icon: Icons.store_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          A2ZTextField(controller: nameCtrl, label: 'اسم المكتب *', hint: 'مثال: مكتب الشركة — فرع صنعاء'),
          const SizedBox(height: 12),
          A2ZTextField(controller: cityCtrl, label: 'المدينة *', hint: 'صنعاء'),
          const SizedBox(height: 12),
          A2ZTextField(
            controller: phoneCtrl,
            label: 'هاتف المكتب',
            hint: '7xxxxxxxx',
            keyboardType: TextInputType.phone,
          ),
          const SizedBox(height: 12),
          A2ZTextField(
            controller: feeCtrl,
            label: 'رسوم التوصيل (ر.ي) *',
            hint: '1000',
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          ),
          const SizedBox(height: 12),
          A2ZTextField(controller: etaCtrl, label: 'الوقت المتوقع للتوصيل', hint: '30-45 دقيقة'),
          const SizedBox(height: 16),
          A2ZButton(
            label: existing == null ? 'إضافة المكتب' : 'حفظ التعديلات',
            icon: Icons.check_circle_rounded,
            fullWidth: true,
            onPressed: () async {
              final name = nameCtrl.text.trim();
              final feeYer = int.tryParse(feeCtrl.text.trim()) ?? 0;
              if (name.isEmpty || feeYer <= 0) {
                toast(context, 'أدخل اسم المكتب ورسوماً صالحة', error: true);
                return;
              }
              final r = await app.repo.saveDeliveryOffice(
                id: existing?.id,
                name: name,
                city: cityCtrl.text.trim().isEmpty ? 'صنعاء' : cityCtrl.text.trim(),
                phone: phoneCtrl.text.trim(),
                fee: feeYer * 100,
                estimatedTime: etaCtrl.text.trim().isEmpty ? '30-45 دقيقة' : etaCtrl.text.trim(),
              );
              if (!context.mounted) return;
              Navigator.pop(context, r.ok);
            },
          ),
        ],
      ),
    );

    // تحرير المتحكمات — الورقة أُغلقت وانتهى دورها
    nameCtrl.dispose();
    cityCtrl.dispose();
    phoneCtrl.dispose();
    feeCtrl.dispose();
    etaCtrl.dispose();

    if (saved == true && mounted) {
      await _load();
      app.bump();
      toast(context, existing == null ? 'تمت إضافة مكتب التوصيل بنجاح' : 'تم تحديث مكتب التوصيل');
    }
  }
}
