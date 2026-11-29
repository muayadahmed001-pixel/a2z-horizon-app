// ============================================================
// A2Z HORIZON — بوابة المدير: مركز القيادة • المصرفية • الأمانة • العمليات • المزيد
// مطابقة كاملة 1:1 مع معمارية Next.js (admin-portal.tsx)
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/constants.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';
import '../common/premium.dart';
import '../common/sheets.dart';
import 'admin_overview_view.dart';
import 'admin_banking_view.dart';
import 'admin_amanah_view.dart';
import 'admin_kyc_view.dart';
import 'admin_joins_view.dart';
import 'admin_controls_view.dart';
import 'admin_orders_view.dart';
import 'admin_audit_halts_view.dart';
import 'admin_system_settings_view.dart';
import 'admin_disputes_aml_view.dart';
import 'admin_supervisory_dash_view.dart';
import 'admin_fx_clearing_view.dart';
import 'admin_agents_view.dart';

class AdminPortal extends StatefulWidget {
  const AdminPortal({super.key});

  @override
  State<AdminPortal> createState() => _AdminPortalState();
}

class _AdminPortalState extends State<AdminPortal> {
  int tab = 0;

  @override
  Widget build(BuildContext context) {
    final tabs = [
      AdminOverviewView(onNavigateTab: (t) => setState(() => tab = t)),
      const AdminBankingView(),
      const AdminAmanahView(),
      const AdminOrdersView(),
      const _AdminUsersAndMore(),
    ];
    return Scaffold(
      body: SafeArea(child: IndexedStack(index: tab, children: tabs)),
      // v15.4: شريط التنقل الفاخر الموحد — متسق مع كل البوابات
      bottomNavigationBar: PremiumNavBar(
        currentIndex: tab,
        onTap: (i) => setState(() => tab = i),
        destinations: const [
          PremiumNavDestination(icon: Icons.dashboard_outlined, activeIcon: Icons.dashboard_rounded, label: 'القيادة'),
          PremiumNavDestination(icon: Icons.account_balance_outlined, activeIcon: Icons.account_balance_rounded, label: 'المصرفية'),
          PremiumNavDestination(icon: Icons.shield_outlined, activeIcon: Icons.shield_rounded, label: 'الأمانة'),
          PremiumNavDestination(icon: Icons.receipt_long_outlined, activeIcon: Icons.receipt_long_rounded, label: 'الطلبات'),
          PremiumNavDestination(icon: Icons.more_horiz, activeIcon: Icons.more_rounded, label: 'المزيد'),
        ],
      ),
    );
  }
}




// ==================== المستخدمون والرقابة والإعدادات ====================
class _AdminUsersAndMore extends StatefulWidget {
  const _AdminUsersAndMore();

  @override
  State<_AdminUsersAndMore> createState() => _AdminUsersAndMoreState();
}

class _AdminUsersAndMoreState extends State<_AdminUsersAndMore> {
  int _section = 0; // 0 = KYC, 1 = Joins, 2 = Controls, 3 = Disputes & AML, 4 = Supervisory Dash, 5 = More

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      children: [
        // v15.4.1: شريط الأقسام theme-aware بدل خلفية بيضاء صلبة تنفجر في الوضع الليلي
        Container(
          color: A2Z.surfaceOf(context),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _navChip(context, 0, 'التوثيق وKYC', Icons.badge_rounded),
                const SizedBox(width: 6),
                _navChip(context, 1, 'الانضمام التجاري', Icons.storefront_rounded),
                const SizedBox(width: 6),
                _navChip(context, 2, 'الضوابط والرقابة', Icons.tune_rounded),
                const SizedBox(width: 6),
                _navChip(context, 3, 'النزاعات وAML', Icons.gavel_rounded),
                const SizedBox(width: 6),
                _navChip(context, 4, 'الرقابة والعائلات', Icons.family_restroom_rounded),
                const SizedBox(width: 6),
                _navChip(context, 5, 'أدوات الإدارة', Icons.settings_rounded),
              ],
            ),
          ),
        ),
        Divider(height: 1, color: cs.outline.withValues(alpha: 0.5)),
        Expanded(
          child: IndexedStack(
            index: _section,
            children: const [
              AdminKycView(),
              AdminJoinsView(),
              AdminControlsView(),
              AdminDisputesAmlView(),
              AdminSupervisoryDashView(),
              _AdminMore(),
            ],
          ),
        ),
      ],
    );
  }

  // v15.4.1: شريحة أقسام احترافية theme-aware (بدل ChoiceChip بألوان صلبة)
  Widget _navChip(BuildContext context, int index, String label, IconData icon) {
    final cs = Theme.of(context).colorScheme;
    final sel = _section == index;
    return GestureDetector(
      onTap: () => setState(() => _section = index),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
        decoration: BoxDecoration(
          color: sel ? cs.primary : cs.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: sel ? cs.primary : cs.outline.withValues(alpha: 0.7)),
          boxShadow: sel
              ? [BoxShadow(color: cs.primary.withValues(alpha: 0.30), blurRadius: 10, offset: const Offset(0, 3))]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: sel ? cs.onPrimary : cs.onSurfaceVariant),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: sel ? cs.onPrimary : cs.onSurface,
                fontWeight: FontWeight.w800,
                fontSize: 11.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ==================== المزيد (أسعار/عقوبات/تسوية/خروج) ====================
class _AdminMore extends StatelessWidget {
  const _AdminMore();

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return Scaffold(
      appBar: A2ZAppBar(title: 'أدوات الإدارة'),
      body: RefreshIndicator(
        onRefresh: () async => app.bump(),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // وكلاء التغذية (REQ العميل 28/11)
            const AdminAgentsView(),

            // ============ v15.4.1: العملات والأسعار — بتصميم إعدادات الوكيل الاحترافي ============
            const SizedBox(height: 18),
            const PremiumSectionHead(
              icon: Icons.currency_exchange_rounded,
              title: 'العملات والأسعار',
              sub: 'أسعار الصرف مقابل الريال اليمني + أسعار المعادن',
            ),
            FutureBuilder<Map<String, String>>(
              future: app.eng.settings(),
              builder: (ctx, snap) {
                final cs = Theme.of(ctx).colorScheme;
                // عند فشل التحميل لا نعرض القيم الافتراضية كأنها حقيقية
                if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 28),
                    child: LoadingView(label: 'جارٍ تحميل الإعدادات…'),
                  );
                }
                if (snap.hasError) {
                  return ErrorRetryCard(label: 'تعذر تحميل إعدادات الأسعار', onRetry: () => app.bump());
                }
                final s = snap.data ?? {};
                // القيم المخزنة بوحدات صغرى (0.01) تُعرض بصيغة مالية مع الوحدة
                String display(String raw, {bool money = false}) {
                  if (!money) return raw;
                  final v = int.tryParse(raw.trim());
                  return v == null ? raw : Money.fmt(v, withSymbol: true);
                }

                Widget tile(String title, String key, String current, IconData icon, Color tint, {bool money = false}) {
                  return Column(
                    children: [
                      PremiumListTile(
                        icon: icon,
                        iconTint: tint,
                        title: title,
                        sub: 'اضغط للتعديل — القيمة الحالية معروضة',
                        trailing: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: cs.primary.withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: cs.primary.withValues(alpha: 0.25)),
                          ),
                          child: Text(
                            display(s[key] ?? current, money: money),
                            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900, color: cs.primary, fontFamily: 'A2Z'),
                          ),
                        ),
                        onTap: () => _editSettingSheet(
                          ctx,
                          label: title,
                          key: key,
                          current: s[key] ?? current,
                          money: money,
                        ),
                      ),
                      Divider(height: 1, color: cs.outline.withValues(alpha: 0.5)),
                    ],
                  );
                }

                return PremiumCard(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    children: [
                      // سعر الريال اليمني مقابل نفسه = 1 دائماً — صف بلا معنى يُتخطى
                      ...Currencies.all.where((c) => c != 'YER').map((c) => tile(
                            'سعر ${Currencies.names[c]} ($c)',
                            'fx_$c',
                            '1',
                            Icons.payments_rounded,
                            cs.primary,
                          )),
                      tile('سعر غرام الذهب', SettingsKeys.goldPrice, '6200000', Icons.monetization_on_rounded, A2Z.warnOf(ctx), money: true),
                      tile('سعر غرام الفضة', SettingsKeys.silverPrice, '78000', Icons.savings_rounded, A2Z.inkSoftOf(ctx), money: true),
                      tile('أجرة التوصيل', SettingsKeys.deliveryFee, '100000', Icons.local_shipping_rounded, const Color(0xFF0284C7), money: true),
                      tile('عمولة المنصة (نقطة أساس)', SettingsKeys.commissionBps, '500', Icons.percent_rounded, A2Z.okOf(ctx)),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 18),
            // ============ v15.4.1: تسديد المزودين — تصميم احترافي theme-aware ============
            const PremiumSectionHead(
              icon: Icons.send_rounded,
              title: 'تسديد المزودين',
              sub: 'صرف أمانة الفواتير للمزود الحقيقي',
            ),
            FutureBuilder<List<BillProvider>>(
              future: app.repo.providers(),
              builder: (ctx, snap) {
                final providers = snap.data ?? [];
                if (providers.isEmpty) {
                  return PremiumCard(
                    child: PremiumListTile(
                      icon: Icons.inbox_rounded,
                      iconTint: A2Z.inkSoftOf(ctx),
                      title: 'لا يوجد مزودون مسجلون',
                      sub: 'سيظهر مزودو الفواتير (كهرباء/مياه/اتصالات) هنا',
                    ),
                  );
                }
                return PremiumCard(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    children: [
                      for (int i = 0; i < providers.length; i++) ...[
                        Builder(builder: (ctx) {
                          final p = providers[i];
                          final cs = Theme.of(ctx).colorScheme;
                          return PremiumListTile(
                            icon: p.category == 'electricity'
                                ? Icons.bolt_rounded
                                : (p.category == 'water'
                                    ? Icons.water_drop_rounded
                                    : (p.category == 'telecom'
                                        ? Icons.phone_android_rounded
                                        : (p.category == 'internet' ? Icons.wifi_rounded : Icons.receipt_long_rounded))),
                            iconTint: cs.primary,
                            title: p.name,
                            sub: 'أمانة الفواتير — اضغط تسديد للصرف',
                            trailing: TextButton(onPressed: () => _settle(ctx, p), child: const Text('تسديد')),
                          );
                        }),
                        if (i < providers.length - 1)
                          Divider(height: 1, color: Theme.of(ctx).colorScheme.outline.withValues(alpha: 0.5)),
                      ],
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 18),
            // ============ v15.4.1: قائمة العقوبات ============
            const PremiumSectionHead(
              icon: Icons.block_rounded,
              title: 'قائمة العقوبات',
              sub: 'الأرقام المحجوبة لا تدخل ولا تسجل',
            ),
            FutureBuilder<List<Sanction>>(
              future: app.repo.sanctions(),
              builder: (ctx, snap) {
                final list = snap.data ?? [];
                return Column(children: [
                  ...list.map((sa) => Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          leading: Icon(sa.active == 1 ? Icons.block : Icons.block_flipped, color: sa.active == 1 ? A2Z.destructiveOf(context) : A2Z.inkSoftOf(context)),
                          title: Text(sa.phone, style: const TextStyle(fontWeight: FontWeight.w800)),
                          subtitle: Text(sa.reason, style: const TextStyle(fontSize: 11.5)),
                          trailing: TextButton(
                            onPressed: () async {
                              final r = await app.orders.adminSanction(adminId: app.me!.id, phone: sa.phone, reason: '', add: false);
                              if (!context.mounted) return;
                              toast(context, r.message, error: !r.ok);
                              if (r.ok) app.bump();
                            },
                            child: Text(sa.active == 1 ? 'رفع القيد' : 'مرفوع'),
                          ),
                        ),
                      )),
                  OutlinedButton.icon(
                    onPressed: () => _addSanction(context),
                    icon: const Icon(Icons.person_off),
                    label: const Text('حجب رقم جديد'),
                  ),
                ]);
              },
            ),
            const SizedBox(height: 18),

            // ============ مركز تسوية النزاعات والشكاوى ============
            const SizedBox(height: 18),
            const PremiumSectionHead(
              icon: Icons.gavel_rounded,
              title: 'مركز تسوية النزاعات والشكاوى',
              sub: 'فصل في نزاعات التوصيل والطلبات والتعويض الفوري من أمانة المنصة',
            ),
            FutureBuilder<List<Dispute>>(
              future: app.repo.disputes(status: 'OPEN'),
              builder: (ctx, snap) {
                final disputes = snap.data ?? [];
                if (disputes.isEmpty) {
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          Icon(Icons.verified, color: A2Z.okOf(context), size: 20),
                          SizedBox(width: 10),
                          Text('لا توجد نزاعات أو شكاوى مفتوحة — المنظومة مستقرة ✅', style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context))),
                        ],
                      ),
                    ),
                  );
                }
                return Column(
                  children: disputes.map((disp) => Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(color: A2Z.warnSoftOf(context), borderRadius: BorderRadius.circular(8)),
                                child: Icon(Icons.gavel, color: A2Z.warnOf(context), size: 20),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('نزاع #${disp.id} ${disp.orderId != null ? "• طلب #${disp.orderId}" : ""}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5)),
                                    Text('السبب: ${disp.reason}', style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context))),
                                  ],
                                ),
                              ),
                              if (disp.amount > 0)
                                Text(Money.fmt(disp.amount, withSymbol: true), style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.destructiveOf(context), fontFamily: 'A2Z')),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton(
                                  style: OutlinedButton.styleFrom(foregroundColor: A2Z.ink3Of(context)),
                                  onPressed: () async {
                                    final ok = await confirmMoney(
                                      context,
                                      title: 'رد النزاع #${disp.id}',
                                      amountLine: 'هل تريد إغلاق النزاع ورد الشكوى دون تعويض مالي؟',
                                      confirmLabel: 'رد الشكوى ❌',
                                    );
                                    if (!ok || !context.mounted) return;
                                    final r = await app.orders.resolveDispute(
                                      adminId: app.me!.id,
                                      disputeId: disp.id,
                                      resolution: 'تم فحص الحالة وتقرر رد الشكوى لعدم ثبوت الضرر',
                                      refundComplainant: false,
                                    );
                                    if (!context.mounted) return;
                                    toast(context, r.message, error: !r.ok);
                                    if (r.ok) app.bump();
                                  },
                                  child: const Text('رد الشكوى ❌'),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: FilledButton(
                                  style: FilledButton.styleFrom(backgroundColor: A2Z.okOf(context)),
                                  onPressed: () async {
                                    final ok = await confirmMoney(
                                      context,
                                      title: 'تسوية النزاع #${disp.id}',
                                      amountLine: disp.amount > 0 ? 'صرف تعويض فوري بمبلغ ${Money.fmt(disp.amount, withSymbol: true)} للشاكي؟' : 'تأكيد التسوية الإدارية؟',
                                      confirmLabel: 'اعتماد التعويض والتسوية ✅',
                                    );
                                    if (!ok || !context.mounted) return;
                                    final r = await app.orders.resolveDispute(
                                      adminId: app.me!.id,
                                      disputeId: disp.id,
                                      resolution: 'تسوية معتمدة وتعويض الشاكي من حساب الضمان',
                                      refundComplainant: true,
                                    );
                                    if (!context.mounted) return;
                                    toast(context, r.message, error: !r.ok);
                                    if (r.ok) app.bump();
                                  },
                                  child: const Text('تعويض وتسوية ✅'),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  )).toList(),
                );
              },
            ),
            const SizedBox(height: 18),

            // ============ منظومة الامتثال ومكافحة غسل الأموال ============
            const SizedBox(height: 18),
            const PremiumSectionHead(
              icon: Icons.verified_user_rounded,
              title: 'الامتثال ومكافحة غسل الأموال',
              sub: 'مراقبة فورية للسيولة والتحويلات المشبوهة وقوائم الحظر',
            ),
            // الفحوص الرقابية الحية من الدفتر (تصفير المقاصة، تغطية الأمانات، ميزان المراجعة…)
            // بدل أرقام «100% طبيعي / 0 مشبوه» الثابتة التي لم تُحسب من أي بيانات
            Card(
              color: const Color(0xFF0F1E36),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.security, color: Color(0xFF64B5F6), size: 22),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'مؤشرات الأمان المالي — محسوبة الآن من الدفتر',
                            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13.5),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    FutureBuilder<List<AdminCheck>>(
                      future: app.repo.liveSupervisoryChecks(),
                      builder: (ctx, snap) {
                        if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
                          return const Padding(
                            padding: EdgeInsets.symmetric(vertical: 14),
                            child: Text(
                              'جارٍ فحص القيود المالية…',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Colors.white70, fontSize: 12),
                            ),
                          );
                        }
                        final checks = snap.data ?? const <AdminCheck>[];
                        if (checks.isEmpty) {
                          return const Text(
                            'المؤشرات تُحدَّث مع كل تحديث للدفتر — لا توجد بيانات لفحصها الآن',
                            style: TextStyle(color: Colors.white70, fontSize: 12, height: 1.5),
                          );
                        }
                        final failed = checks.where((c) => !c.passed).length;
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              failed == 0 ? 'كل الفحوص سليمة (${checks.length})' : '$failed من ${checks.length} فحوصاً تحتاج مراجعة',
                              style: TextStyle(
                                color: failed == 0 ? const Color(0xFF81C784) : const Color(0xFFFBBF24),
                                fontWeight: FontWeight.w800,
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(height: 8),
                            for (int i = 0; i < checks.length; i++) ...[
                              _amlRow(ctx, checks[i]),
                              if (i < checks.length - 1) const SizedBox(height: 6),
                            ],
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 18),

            // ============ سجل التدقيق الأمني وقاطع الدائرة ============
            const SizedBox(height: 18),
            PremiumSectionHead(
              icon: Icons.fingerprint_rounded,
              title: 'سجل التدقيق وقاطع الدائرة',
              sub: 'قاطع الدائرة اللحظي وسجل التدقيق المشفر والحركات الحساسة',
              action: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextButton.icon(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const AdminFxClearingView()),
                      );
                    },
                    icon: const Icon(Icons.currency_exchange_rounded, size: 16),
                    label: const Text('المقاصة 💱'),
                  ),
                  TextButton.icon(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const AdminSystemSettingsView()),
                      );
                    },
                    icon: const Icon(Icons.tune_rounded, size: 16),
                    label: const Text('الإعدادات ⚙️'),
                  ),
                  TextButton.icon(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const AdminAuditHaltsView()),
                      );
                    },
                    icon: const Icon(Icons.speed_rounded, size: 16),
                    label: const Text('قاطع الدائرة ⚡'),
                  ),
                ],
              ),
            ),
            FutureBuilder<List<AuditLog>>(
              future: app.repo.auditLogs(limit: 30),
              builder: (ctx, snap) {
                final logs = snap.data ?? [];
                if (logs.isEmpty) {
                  return Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: A2Z.softBgOf(context), borderRadius: BorderRadius.circular(10)),
                    child: Text('لا توجد سجلات تدقيق حتى الآن', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context))),
                  );
                }
                return Column(
                  children: logs.map((log) => Card(
                        margin: const EdgeInsets.only(bottom: 6),
                        child: ListTile(
                          dense: true,
                          leading: const Icon(Icons.fingerprint, color: A2Z.primary, size: 20),
                          title: Text(log.action, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
                          subtitle: Text(log.details, style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context))),
                          trailing: Text(Dates.ago(log.createdAt), style: TextStyle(fontSize: 10, color: A2Z.inkSoftOf(context))),
                        ),
                      )).toList(),
                );
              },
            ),
            // ============ v15.4.1: تبديل البوابة — بتصميم إعدادات الوكيل ============
            if (app.availablePortals.length > 1) ...[
              const SizedBox(height: 18),
              const PremiumSectionHead(
                icon: Icons.swap_horiz_rounded,
                title: 'تبديل البوابة',
                sub: 'انتقل بين لوحات عملك المختلفة',
              ),
              PremiumCard(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  children: [
                    ...app.availablePortals.where((p) => p != 'admin').map((p) {
                      final titles = {
                        'client': ('محفظتي الشخصية', Icons.account_balance_wallet_rounded, const Color(0xFF0284C7)),
                        'merchant': ('بوابة التاجر', Icons.storefront_rounded, const Color(0xFF2E7D32)),
                        'pos': ('نقطة البيع الكاشير', Icons.point_of_sale_rounded, A2Z.primary),
                        'driver': ('بوابة الكابتن', Icons.two_wheeler_rounded, const Color(0xFF6A1B9A)),
                      }[p];
                      return Column(
                        children: [
                          PremiumListTile(
                            icon: titles?.$2 ?? Icons.dashboard_rounded,
                            iconTint: titles?.$3 ?? A2Z.primary,
                            title: titles?.$1 ?? p,
                            sub: 'اضغط للانتقال الفوري',
                            trailing: const Icon(Icons.chevron_left_rounded, size: 22),
                            onTap: () => app.setPortal(p),
                          ),
                          Divider(height: 1, color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.5)),
                        ],
                      );
                    }),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 18),
            // الخروج — نفس تصميم إعدادات الوكيل
            PremiumCard(
              padding: EdgeInsets.zero,
              child: PremiumListTile(
                icon: Icons.logout_rounded,
                iconTint: A2Z.destructiveOf(context),
                title: 'تسجيل الخروج',
                sub: 'أغلق جلستك بأمان من هذا الجهاز',
                trailing: const Icon(Icons.chevron_left_rounded, size: 22),
                danger: true,
                // خروج الإدارة بلا تأكيد كان ينهي الجلسة بضغطة خطأ
                onTap: () async {
                  final ok = await A2ZDialogs.confirm(
                    context,
                    title: 'تسجيل الخروج؟',
                    message: 'ستُغلق جلستك الإدارية على هذا الجهاز ويمكنك الدخول مجدداً في أي وقت.',
                    confirmLabel: 'خروج آمن',
                    danger: true,
                  );
                  if (ok && context.mounted) context.read<AppState>().logout();
                },
              ),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }

  /// صف فحص رقابي واحد داخل بطاقة AML الداكنة — الاسم + النتيجة + التفاصيل الحقيقية
  Widget _amlRow(BuildContext context, AdminCheck c) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: (c.passed ? const Color(0xFF81C784) : const Color(0xFFFBBF24)).withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(c.passed ? Icons.check_circle_outline_rounded : Icons.warning_amber_rounded,
                  size: 15, color: c.passed ? const Color(0xFF81C784) : const Color(0xFFFBBF24)),
              const SizedBox(width: 6),
              Expanded(
                child: Text(c.name, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
              ),
              Text(
                c.passed ? 'سليم ✓' : 'مراجعة ⚠',
                style: TextStyle(
                  color: c.passed ? const Color(0xFF81C784) : const Color(0xFFFBBF24),
                  fontWeight: FontWeight.w800,
                  fontSize: 11.5,
                ),
              ),
            ],
          ),
          if (c.details.trim().isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(c.details, style: const TextStyle(color: Colors.white54, fontSize: 10.5, height: 1.4)),
          ],
        ],
      ),
    );
  }

  // v15.4.1: ورقة تعديل الإعداد — نمط احترافي بدل TextField مصغر داخل الصف
  void _editSettingSheet(BuildContext context, {required String label, required String key, required String current, bool money = false}) {
    // للإعدادات المالية يُعرض ويُدخل المبلغ بالريال ويُحوَّل للوحدات الصغرى عند الحفظ
    final int? currentMinor = money ? int.tryParse(current.trim()) : null;
    final String currentShown = money ? (currentMinor != null ? Money.fmt(currentMinor) : current) : current;
    final c = TextEditingController(text: currentShown);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: Container(
          padding: const EdgeInsets.all(20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(label, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16), textAlign: TextAlign.center),
            const SizedBox(height: 4),
            Text(
              money
                  ? 'أدخل المبلغ بالريال (مثال: 62500) — يُحفظ بالوحدات الصغرى تلقائياً. القيمة الحالية: $currentShown ر.ي'
                  : 'أدخل القيمة الجديدة ثم أكّد الحفظ — القيمة الحالية: $currentShown',
              style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(ctx)),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 14),
            TextField(
              controller: c,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              // أرقام عشرية فقط (حتى 4 منازل) — لا حروف ولا رموز
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,4}'))],
              decoration: InputDecoration(labelText: money ? 'القيمة الجديدة (ر.ي)' : 'القيمة الجديدة'),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: () {
                Navigator.pop(ctx);
                // سياق الصفحة (وليس سياق الورقة التي أُغلقت للتو)
                _confirmSetting(context, key: key, label: label, value: c.text.trim(), money: money);
              },
              icon: const Icon(Icons.save_rounded),
              label: const Text('متابعة الحفظ'),
            ),
          ]),
        ),
      ),
    );
  }

  /// تأكيد صريح قبل حفظ إعداد مالي/سعري — يعرض القيمة كما ستُخزن
  Future<void> _confirmSetting(BuildContext context, {required String key, required String label, required String value, required bool money}) async {
    final app = context.read<AppState>();
    if (value.isEmpty) {
      toast(context, 'أدخل قيمة أولاً', error: true);
      return;
    }
    String toStore = value;
    String shown = value;
    if (money) {
      final minor = Money.parse(value);
      if (minor <= 0) {
        toast(context, 'مبلغ غير صالح', error: true);
        return;
      }
      toStore = minor.toString();
      shown = '${Money.fmt(minor, withSymbol: true)} ($toStore وحدة صغرى)';
    } else if (num.tryParse(value) == null) {
      toast(context, 'أدخل قيمة رقمية صالحة', error: true);
      return;
    }
    final ok = await A2ZDialogs.confirm(
      context,
      title: 'حفظ «$label»؟',
      message: 'ستُحفظ القيمة: $shown — يؤثر فوراً على كل العمليات اللاحقة.',
      confirmLabel: 'حفظ',
    );
    if (!ok || !context.mounted) return;
    final r = await app.orders.adminSetSetting(adminId: app.me!.id, key: key, value: toStore);
    if (!context.mounted) return;
    toast(context, r.message, error: !r.ok);
    if (r.ok) app.bump();
  }

  void _settle(BuildContext context, BillProvider p) {
    final c = TextEditingController();
    // v15.4.2: عقد الورقة الموحد — الكيبورد لا تدفن الحقل وآخر المحتوى لا يُقص
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => A2ZSheetBody(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('تسديد لـ ${p.name}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16), textAlign: TextAlign.center),
            Text('يُخصم من أمانة المزودين (2104) ومن رصيد بنك الأمانة', style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context)), textAlign: TextAlign.center),
            const SizedBox(height: 14),
            TextField(
              controller: c,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))],
              decoration: const InputDecoration(labelText: 'المبلغ (ر.ي)'),
            ),
            const SizedBox(height: 14),
            FilledButton(
              onPressed: () async {
                final app = ctx.read<AppState>();
                final amt = Money.parse(c.text);
                if (amt <= 0) {
                  toast(ctx, 'مبلغ غير صالح', error: true);
                  return;
                }
                // صرف مالي فعلي — تأكيد بالمبلغ قبل التنفيذ
                final ok = await confirmMoney(
                  ctx,
                  title: 'تسديد لـ ${p.name}',
                  amountLine: 'سيُصرف ${Money.fmt(amt, withSymbol: true)} من أمانة المزودين إلى «${p.name}»؟',
                  confirmLabel: 'تأكيد التسديد',
                );
                if (!ok || !ctx.mounted) return;
                final r = await app.orders.adminProviderSettle(adminId: app.me!.id, providerId: p.id, amount: amt);
                if (!ctx.mounted) return;
                Navigator.pop(ctx);
                toast(context, r.message, error: !r.ok);
                if (r.ok) app.bump();
              },
              child: const Text('تسديد'),
            ),
          ]),
        ),
      ),
    );
  }

  void _addSanction(BuildContext context) {
    final phone = TextEditingController();
    final reason = TextEditingController();
    // v15.4.2: عقد الورقة الموحد
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => A2ZSheetBody(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('حجب رقم', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16), textAlign: TextAlign.center),
            const SizedBox(height: 14),
            TextField(controller: phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'الرقم')),
            const SizedBox(height: 10),
            TextField(controller: reason, decoration: const InputDecoration(labelText: 'السبب')),
            const SizedBox(height: 14),
            FilledButton(
              onPressed: () async {
                final app = ctx.read<AppState>();
                if (phone.text.trim().isEmpty) {
                  toast(ctx, 'أدخل الرقم', error: true);
                  return;
                }
                final r = await app.orders.adminSanction(adminId: app.me!.id, phone: phone.text, reason: reason.text, add: true);
                if (!ctx.mounted) return;
                Navigator.pop(ctx);
                toast(context, r.message, error: !r.ok);
                if (r.ok) app.bump();
              },
              child: const Text('حجب'),
            ),
          ]),
        ),
      ),
    );
  }
}
