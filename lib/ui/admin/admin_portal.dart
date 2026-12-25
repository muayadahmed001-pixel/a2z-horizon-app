// ============================================================
// A2Z HORIZON — بوابة المدير: مركز القيادة • المصرفية • الأمانة • العمليات • الإعدادات
// مطابقة كاملة 1:1 مع معمارية Next.js (admin-portal.tsx)
// REQ العميل: الزر الخامس اسمه «الإعدادات» وعند النقر يفتح الإعدادات مباشرة —
// التوثيق والانضمام التجاري وغيرها تُفتح كصفحات كاملة من داخل الإعدادات
// (لا شريط أقسام أعلى الصفحة).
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
import '../common/settings.dart';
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
import 'admin_treasury_view.dart';
// v16.49 (تغطية الخادم الكاملة): واجهات الحوكمة الخادمية والعمليات المالية
import 'admin_server_dashboards_view.dart';
import 'admin_users_view.dart';
import 'admin_compliance_view.dart';
import 'admin_account_closure_view.dart';
import 'admin_halts_view.dart';
import 'admin_fx_admin_view.dart';
import 'admin_provider_reviews_view.dart';
import 'admin_ops_diagnostics_view.dart';
import 'admin_bank_module_view.dart';
import 'admin_reconciliation_view.dart';
import 'admin_settlements_view.dart';
import 'admin_reservations_view.dart';
import 'admin_platform_revenue_view.dart';
import 'admin_deposited_cash_view.dart';
import 'admin_escrow_review_view.dart';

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
      _AdminSettings(onNavigateTab: (t) => setState(() => tab = t)),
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
          PremiumNavDestination(icon: Icons.settings_outlined, activeIcon: Icons.settings_rounded, label: 'الإعدادات'),
        ],
      ),
    );
  }
}

// ==================== الإعدادات — الصفحة الموحّدة (الزر الخامس مباشرة) ====================

/// لفّة صفحة فرعية داخل بوابة الإدارة (شريط علوي موحّد + زر رجوع)
class _AdminSubPage extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget child;
  const _AdminSubPage({required this.title, this.subtitle, required this.child});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: A2ZAppBar(title: title, subtitle: subtitle),
      body: child,
    );
  }
}

// ==================== الإعدادات — الصفحة الموحّدة ====================
// كل عنصر موصول بنفس المسار/الرد الذي كان في «أدوات الإدارة» سابقاً
class _AdminSettings extends StatelessWidget {
  /// الانتقال لتبويب سفلي (1 = المصرفية، 2 = الأمانة)
  final ValueChanged<int> onNavigateTab;
  const _AdminSettings({required this.onNavigateTab});

  void _push(BuildContext context, Widget page) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final me = app.me;
    final cs = Theme.of(context).colorScheme;

    return A2ZSettingsScaffold(
      title: 'الإعدادات',
      children: [
        A2ZProfileHeader(
          name: (me == null || me.name.trim().isEmpty) ? 'مدير النظام' : me.name,
          phone: me?.phone ?? '—',
          roleLabel: 'إدارة المنصة',
          avatar: '🛡️',
          kyc: me?.kyc,
        ),

        // ============ العوائد (v16.51 — طلب العميل) ============
        A2ZSettingsGroup(
          icon: Icons.savings_rounded,
          title: 'عوائد المنصة',
          subtitle: 'رسوم المنصة من كل عملية — رصيد قابل للتسوية',
          tiles: [
            A2ZSettingsTile(
              icon: Icons.savings_rounded,
              title: 'العوائد من العمليات',
              subtitle: 'جيب الرسوم: 1% من كل طلب يقبله التاجر لحظة قبوله + 0.5% توصيل من العميل',
              tint: A2Z.gold,
              onTap: () => _push(context, const AdminPlatformRevenueView()),
            ),
          ],
        ),

        // ============ النظام ============
        A2ZSettingsGroup(
          icon: Icons.dns_rounded,
          title: 'النظام',
          subtitle: 'إعدادات الخادم والحدود وأسعار الصرف والمعادن والضوابط',
          tiles: [
            A2ZSettingsTile(
              icon: Icons.cloud_sync_rounded,
              title: 'إعدادات الخادم والسياسات',
              subtitle: 'القراءة والحفظ من الخادم — تُطبق على كل الأجهزة فوراً',
              tint: cs.primary,
              onTap: () => _push(context, const AdminSystemSettingsView()),
            ),
            A2ZSettingsTile(
              icon: Icons.linear_scale_rounded,
              title: 'الحدود التشغيلية',
              subtitle: 'سقوف العمليات بالمكافئ الدولاري حسب النوع والتوثيق والفترة',
              tint: A2Z.warnOf(context),
              onTap: () => _push(context, const AdminSystemSettingsView(limitsFirst: true)),
            ),
            A2ZSettingsTile(
              icon: Icons.currency_exchange_rounded,
              title: 'أسعار الصرف والمعادن',
              subtitle: 'أسعار العملات والذهب والفضة وأجرة التوصيل وعمولة المنصة',
              tint: A2Z.okOf(context),
              onTap: () => _push(context, const _AdminRatesView()),
            ),
            A2ZSettingsTile(
              icon: Icons.tune_rounded,
              title: 'الضوابط والرقابة',
              subtitle: 'الحدود المحلية • العقوبات • الأسعار المحلية • قاطع الدائرة',
              tint: A2Z.infoOf(context),
              onTap: () => _push(context, const AdminControlsView()),
            ),
          ],
        ),

        // ============ الحوكمة ============
        A2ZSettingsGroup(
          icon: Icons.gavel_rounded,
          title: 'الحوكمة',
          subtitle: 'الوكلاء والتوثيق وطلبات الانضمام والعقوبات والتوقفات',
          tiles: [
            A2ZSettingsTile(
              icon: Icons.local_atm_rounded,
              title: 'وكلاء التغذية',
              subtitle: 'إنشاء وكيل • تمويل الجليبة • خصم إداري • ضوابط • سجل كامل',
              tint: A2Z.okOf(context),
              onTap: () => _push(context, const _AdminAgentsPage()),
            ),
            A2ZSettingsTile(
              icon: Icons.verified_user_rounded,
              title: 'التوثيق وKYC',
              subtitle: 'قائمة مراجعة التوثيق ودليل المستخدمين',
              tint: cs.primary,
              onTap: () => _push(context, const AdminKycView()),
            ),
            A2ZSettingsTile(
              icon: Icons.local_shipping_rounded,
              title: 'مكاتب توصيل المنصة',
              subtitle: 'إدارة مكاتب التوصيل المعتمدة، الرسوم، المدن وحالة التفعيل',
              tint: A2Z.infoOf(context),
              onTap: () => _push(context, const _AdminDeliveryOfficesView()),
            ),
            A2ZSettingsTile(
              icon: Icons.storefront_rounded,
              title: 'طلبات الانضمام التجاري',
              subtitle: 'الطلبات المعلقة والمعالجة وتسجيلات مزودي الخدمات',
              tint: A2Z.primaryOf(context),
              onTap: () => _push(context, const AdminJoinsView()),
            ),
            A2ZSettingsTile(
              icon: Icons.block_rounded,
              title: 'قائمة العقوبات',
              subtitle: 'حجب رقم أو رفع الحجب — الأرقام المحجوبة لا تدخل ولا تُسجّل',
              tint: A2Z.destructiveOf(context),
              onTap: () => _push(context, const _AdminSanctionsView()),
            ),
            A2ZSettingsTile(
              icon: Icons.flash_on_rounded,
              title: 'التوقفات وقاطع الدائرة',
              subtitle: 'حالات التوقف النشطة ومعالجتها واستئناف العمليات',
              tint: A2Z.warnOf(context),
              onTap: () => _push(context, const AdminAuditHaltsView()),
            ),
          ],
        ),

        // ============ المالية ============
        A2ZSettingsGroup(
          icon: Icons.account_balance_rounded,
          title: 'المالية',
          subtitle: 'البنوك والتسويات والمطابقة والأمانة',
          tiles: [
            A2ZSettingsTile(
              icon: Icons.account_balance_outlined,
              title: 'المصرفية والخزينة',
              subtitle: 'المحافظ الرقابية الست • سجل البنوك • دفعات التسوية • المطابقة البنكية',
              tint: cs.primary,
              onTap: () => onNavigateTab(1),
            ),
            // REQ العميل 30/11: خزينة الرسوم والمطالبات — اعتماد بشري قبل أي إصدار رصيد
            A2ZSettingsTile(
              icon: Icons.volunteer_activism_rounded,
              title: 'خزينة الرسوم والمطالبات',
              subtitle: 'مطالبات الإيداع وطلبات الصرف والرسوم المعلقة (2107)',
              tint: A2Z.warnOf(context),
              onTap: () => _push(context, const AdminTreasuryView()),
            ),
            A2ZSettingsTile(
              icon: Icons.send_rounded,
              title: 'تسديد المزودين',
              subtitle: 'صرف أمانة الفواتير للمزود الحقيقي (كهرباء/مياه/اتصالات)',
              tint: A2Z.okOf(context),
              onTap: () => _push(context, const _AdminProviderSettleView()),
            ),
            A2ZSettingsTile(
              icon: Icons.currency_exchange_rounded,
              title: 'المقاصة والمطابقة',
              subtitle: 'مركز المقاصة الشامل وشهادة النزاهة',
              tint: A2Z.primaryOf(context),
              onTap: () => _push(context, const AdminFxClearingView()),
            ),
            A2ZSettingsTile(
              icon: Icons.shield_outlined,
              title: 'الأمانة والتغطية',
              subtitle: 'الرصيد الحقيقي مقابل الدفتر — أموال الناس مقابل اللي عندنا',
              tint: A2Z.okOf(context),
              onTap: () => onNavigateTab(2),
            ),
            // v16.49 (تغطية الخادم الكاملة): العمليات المالية الخادمية
            A2ZSettingsTile(
              icon: Icons.credit_card_rounded,
              title: 'التكامل المصرفي (Banking API)',
              subtitle: 'أرصدة حسابات البنوك • دفعات وحالتها • كشوف • webhooks موقعة',
              tint: cs.primary,
              onTap: () => _push(context, const AdminBankModuleView()),
            ),
            A2ZSettingsTile(
              icon: Icons.fact_check_rounded,
              title: 'المطابقة الشاملة (الفحوص السبعة)',
              subtitle: 'تشغيل المطابقة • سجل الجولات ومراجعتها • حجز التسوية • مطابقة المزودين',
              tint: A2Z.primaryOf(context),
              onTap: () => _push(context, const AdminReconciliationView()),
            ),
            A2ZSettingsTile(
              icon: Icons.payments_rounded,
              title: 'دفعات تسوية التجار',
              subtitle: 'بناء الدفعات • تقديم • إقرار بنكي • تسوية نهائية • تسديد المزودين',
              tint: cs.primary,
              onTap: () => _push(context, const AdminSettlementsView()),
            ),
            A2ZSettingsTile(
              icon: Icons.lock_clock_rounded,
              title: 'حجوزات الأموال',
              subtitle: 'الحجوزات النشطة والمحتجزة والمنتهية + التحرير الإداري الموثق',
              tint: A2Z.warnOf(context),
              onTap: () => _push(context, const AdminReservationsView()),
            ),
            A2ZSettingsTile(
              icon: Icons.point_of_sale_rounded,
              title: 'مرتجعات النقد المودع (POS)',
              subtitle: 'مطالبات إرجاع النقد المودَع لدى نقاط البيع ومراجعتها',
              tint: cs.primary,
              onTap: () => _push(context, const AdminDepositedCashView()),
            ),
            A2ZSettingsTile(
              icon: Icons.lock_rounded,
              title: 'الضمانات المالية (Escrow)',
              subtitle: 'قائمة الضمانات • مراجعة التحرير • تحضير وإطلاق معقول',
              tint: A2Z.okOf(context),
              onTap: () => _push(context, const AdminEscrowReviewView()),
            ),
          ],
        ),

        // ============ الحوكمة الخادمية (v16.49 — تغطية الخادم الكاملة) ============
        A2ZSettingsGroup(
          icon: Icons.cloud_outlined,
          title: 'الحوكمة الخادمية',
          subtitle: 'اللوحات والمراجعات الخادمية المباشرة على قاعدة البيانات',
          tiles: [
            A2ZSettingsTile(
              icon: Icons.space_dashboard_outlined,
              title: 'اللوحات الرقابية الخادمية',
              subtitle: 'نظرة عامة • ميزان المراجعة • الأمانة • المقاصة • المطابقة • المعادن • العائلات',
              tint: A2Z.infoOf(context),
              onTap: () => _push(context, const AdminServerDashboardsView()),
            ),
            A2ZSettingsTile(
              icon: Icons.people_alt_outlined,
              title: 'دليل المستخدمين الخادمي',
              subtitle: 'المستخدمون وحساباتهم ومحافظهم وآخر القيود المحاسبية',
              tint: cs.primary,
              onTap: () => _push(context, const AdminUsersView()),
            ),
            A2ZSettingsTile(
              icon: Icons.wifi_tethering_outlined,
              title: 'مراجعات جاهزية المزودين',
              subtitle: 'جاهزية الشبكات • تحقق التجهيز • الشراء والصلاحيات • جاهزية التوصيل',
              tint: A2Z.primaryOf(context),
              onTap: () => _push(context, const AdminProviderReviewsView()),
            ),
            A2ZSettingsTile(
              icon: Icons.currency_exchange_rounded,
              title: 'أسعار الصرف والمراجع الإقليمية',
              subtitle: 'أسعار ومعادن • عروض الصرف • مراجع YER-N/YER-S الإقليمية',
              tint: A2Z.okOf(context),
              onTap: () => _push(context, const AdminFxAdminView()),
            ),
            A2ZSettingsTile(
              icon: Icons.flash_on_rounded,
              title: 'حوكمة التوقفات',
              subtitle: 'سجل التوقفات + مراجعة الدليل المحاسبي + سياسة التحرير',
              tint: A2Z.warnOf(context),
              onTap: () => _push(context, const AdminHaltsView()),
            ),
            A2ZSettingsTile(
              icon: Icons.person_remove_outlined,
              title: 'طلبات إغلاق الحسابات',
              subtitle: 'طابور المراجعة وفحص الالتزامات غير المنتهية',
              tint: A2Z.destructiveOf(context),
              onTap: () => _push(context, const AdminAccountClosureView()),
            ),
            A2ZSettingsTile(
              icon: Icons.policy_outlined,
              title: 'الامتثال الخادمي',
              subtitle: 'قائمة العقوبات • سجل التدقيق • صندوق الرسائل SMS',
              tint: A2Z.destructiveOf(context),
              onTap: () => _push(context, const AdminComplianceView()),
            ),
            A2ZSettingsTile(
              icon: Icons.fingerprint_rounded,
              title: 'تشخيص العمليات',
              subtitle: 'منع التكرار • مكنسة الصلاحيات • آخر القيود • المدفوعات والطلبات',
              tint: A2Z.infoOf(context),
              onTap: () => _push(context, const AdminOpsDiagnosticsView()),
            ),
          ],
        ),

        // ============ التقارير ============
        A2ZSettingsGroup(
          icon: Icons.fact_check_rounded,
          title: 'التقارير',
          subtitle: 'التدقيق الأمني والامتثال والرقابة الإشرافية',
          tiles: [
            A2ZSettingsTile(
              icon: Icons.fingerprint_rounded,
              title: 'سجل التدقيق الأمني',
              subtitle: 'سجل مشفّر تسلسلياً لكل الحركات الحساسة — لا تعديل ولا حذف',
              tint: A2Z.primaryOf(context),
              onTap: () => _push(context, const AdminAuditHaltsView()),
            ),
            A2ZSettingsTile(
              icon: Icons.security_rounded,
              title: 'النزاعات والامتثال AML',
              subtitle: 'تسوية النزاعات والتعويض ومؤشرات مكافحة غسل الأموال',
              tint: A2Z.destructiveOf(context),
              onTap: () => _push(context, const AdminDisputesAmlView()),
            ),
            A2ZSettingsTile(
              icon: Icons.family_restroom_rounded,
              title: 'الرقابة والعائلات',
              subtitle: 'المعادلة الرقابية للفروع والكاشير وسقوف التحويلات العائلية',
              tint: cs.primary,
              onTap: () => _push(context, const AdminSupervisoryDashView()),
            ),
          ],
        ),

        // ============ الإعدادات العامة المشتركة (ثيم/إشعارات/تبديل البوابة/دعم/خروج مؤكد) ============
        const A2ZCommonSettings(portalLabel: 'الإدارة'),
        const A2ZVersionFooter(),
      ],
    );
  }
}

// ==================== صفحة وكلاء التغذية (نفس العرض المضمّن سابقاً) ====================
class _AdminAgentsPage extends StatelessWidget {
  const _AdminAgentsPage();

  @override
  Widget build(BuildContext context) {
    return const _AdminSubPage(
      title: 'وكلاء التغذية',
      subtitle: 'التمويل • الخصم الإداري • الضوابط • السجل الكامل',
      child: AdminAgentsView(),
    );
  }
}

// ==================== صفحة أسعار الصرف والمعادن ====================
// نفس عناصر «العملات والأسعار» في أدوات الإدارة سابقاً — بنفس رد الحفظ (_confirmSetting)
class _AdminRatesView extends StatelessWidget {
  const _AdminRatesView();

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return _AdminSubPage(
      title: 'أسعار الصرف والمعادن',
      subtitle: 'أسعار الصرف مقابل الريال اليمني + أسعار المعادن والعمولة',
      child: RefreshIndicator(
        onRefresh: () async => app.bump(),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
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
                            'سعر ${Currencies.nameOf(c)} ($c)',
                            'fx_$c',
                            '1',
                            Icons.payments_rounded,
                            cs.primary,
                          )),
                      tile('سعر غرام الذهب', SettingsKeys.goldPrice, '6200000', Icons.monetization_on_rounded, A2Z.warnOf(ctx), money: true),
                      tile('سعر غرام الفضة', SettingsKeys.silverPrice, '78000', Icons.savings_rounded, A2Z.inkSoftOf(ctx), money: true),
                      tile('أجرة التوصيل', SettingsKeys.deliveryFee, '100000', Icons.local_shipping_rounded, A2Z.infoOf(context), money: true),
                      tile('عمولة المنصة (نقطة أساس)', SettingsKeys.commissionBps, '500', Icons.percent_rounded, A2Z.okOf(ctx)),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 12),
            Text(
              'هذه الأسعار محفوظة على هذا الجهاز — السياسات المطبقة على كل الأجهزة تُضبط من «إعدادات الخادم والسياسات».',
              style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context), height: 1.5),
            ),
          ],
        ),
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
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => A2ZSheetBody(
        title: label,
        titleIcon: Icons.tune_rounded,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                money
                    ? 'أدخل المبلغ بالريال (مثال: 62500) — يُحفظ بالوحدات الصغرى تلقائياً. القيمة الحالية: $currentShown ر.ي'
                    : 'أدخل القيمة الجديدة ثم أكّد الحفظ — القيمة الحالية: $currentShown',
                style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(ctx), height: 1.4),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 14),
              TextField(
                controller: c,
                autofocus: true,
                textDirection: TextDirection.ltr,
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
            ],
          ),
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
      shown = Money.fmt(minor, withSymbol: true);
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
    toast(context, _friendly(r.message, r.ok ? 'حُفظ الإعداد' : 'تعذر حفظ الإعداد'), error: !r.ok);
    if (r.ok) app.bump();
  }
}

// ==================== صفحة قائمة العقوبات ====================
class _AdminSanctionsView extends StatelessWidget {
  const _AdminSanctionsView();

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return _AdminSubPage(
      title: 'قائمة العقوبات',
      subtitle: 'الأرقام المحجوبة لا تدخل ولا تُسجّل',
      child: RefreshIndicator(
        onRefresh: () async => app.bump(),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            FutureBuilder<List<Sanction>>(
              future: app.repo.sanctions(),
              builder: (ctx, snap) {
                // QA: «لا توجد» كان يظهر أثناء التحميل أو عند فشل الاستعلام
                if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 28),
                    child: LoadingView(label: 'جارٍ تحميل قائمة العقوبات…'),
                  );
                }
                if (snap.hasError) {
                  return ErrorRetryCard(label: 'تعذر تحميل قائمة العقوبات', onRetry: () => app.bump());
                }
                final list = snap.data ?? [];
                if (list.isEmpty) {
                  return PremiumCard(
                    child: PremiumListTile(
                      icon: Icons.verified_user_rounded,
                      iconTint: A2Z.okOf(ctx),
                      title: 'لا توجد أرقام محجوبة',
                      sub: 'سيظهر هنا كل رقم تضيفه لقائمة العقوبات مع سببه',
                    ),
                  );
                }
                return Column(
                  children: [
                    ...list.map((sa) => Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: ListTile(
                            leading: Icon(sa.active == 1 ? Icons.block : Icons.block_flipped, color: sa.active == 1 ? A2Z.destructiveOf(context) : A2Z.inkSoftOf(context)),
                            title: Text(sa.phone, style: const TextStyle(fontWeight: FontWeight.w800)),
                            subtitle: Text(sa.reason.isEmpty ? 'بلا سبب مذكور' : sa.reason, style: const TextStyle(fontSize: 11.5)),
                            trailing: TextButton(
                              // الرقم المرفوع أصلاً ليس له إجراء — الزر معطّل بدل «مرفوع» قابل للضغط
                              onPressed: sa.active == 1
                                  ? () async {
                                      final ok = await A2ZDialogs.confirm(
                                        context,
                                        title: 'رفع الحجب عن ${sa.phone}؟',
                                        message: 'سيُسمح لهذا الرقم بالدخول والتسجيل من جديد.',
                                        confirmLabel: 'رفع القيد',
                                      );
                                      if (!ok || !context.mounted) return;
                                      final r = await app.orders.adminSanction(adminId: app.me!.id, phone: sa.phone, reason: '', add: false);
                                      if (!context.mounted) return;
                                      toast(context, _friendly(r.message, r.ok ? 'رُفع الحجب' : 'تعذر رفع الحجب'), error: !r.ok);
                                      if (r.ok) app.bump();
                                    }
                                  : null,
                              child: Text(sa.active == 1 ? 'رفع القيد' : 'مرفوع'),
                            ),
                          ),
                        )),
                    OutlinedButton.icon(
                      onPressed: () => _addSanction(context),
                      icon: const Icon(Icons.person_off),
                      label: const Text('حجب رقم جديد'),
                    ),
                  ],
                );
              },
            ),
          ],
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
        title: 'حجب رقم',
        titleIcon: Icons.person_off_rounded,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: phone,
                keyboardType: TextInputType.phone,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(labelText: 'الرقم (بصيغة دولية بدون +)', prefixIcon: Icon(Icons.phone_rounded, size: 20)),
              ),
              const SizedBox(height: 10),
              TextField(controller: reason, decoration: const InputDecoration(labelText: 'السبب')),
              const SizedBox(height: 14),
              FilledButton(
                onPressed: () async {
                  final app = ctx.read<AppState>();
                  final p = phone.text.trim().replaceAll(RegExp(r'\D'), '');
                  if (p.length < 6) {
                    toast(ctx, 'أدخل رقم هاتف صحيحاً', error: true);
                    return;
                  }
                  if (reason.text.trim().isEmpty) {
                    toast(ctx, 'اكتب سبب الحجب — يُوثَّق في السجل', error: true);
                    return;
                  }
                  final r = await app.orders.adminSanction(adminId: app.me!.id, phone: p, reason: reason.text.trim(), add: true);
                  if (!ctx.mounted) return;
                  Navigator.pop(ctx);
                  toast(context, _friendly(r.message, r.ok ? 'حُجب الرقم' : 'تعذر حجب الرقم'), error: !r.ok);
                  if (r.ok) app.bump();
                },
                style: FilledButton.styleFrom(backgroundColor: A2Z.destructiveOf(ctx)),
                child: const Text('حجب'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ==================== صفحة تسديد المزودين ====================
class _AdminProviderSettleView extends StatelessWidget {
  const _AdminProviderSettleView();

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return _AdminSubPage(
      title: 'تسديد المزودين',
      subtitle: 'صرف أمانة الفواتير للمزود الحقيقي',
      child: RefreshIndicator(
        onRefresh: () async => app.bump(),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            FutureBuilder<List<BillProvider>>(
              future: app.repo.providers(),
              builder: (ctx, snap) {
                // QA: «لا يوجد» كان يظهر أثناء التحميل أو عند فشل الاستعلام
                if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 28),
                    child: LoadingView(label: 'جارٍ تحميل المزودين…'),
                  );
                }
                if (snap.hasError) {
                  return ErrorRetryCard(label: 'تعذر تحميل مزودي الفواتير', onRetry: () => app.bump());
                }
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
          ],
        ),
      ),
    );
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
        title: 'تسديد لـ ${p.name}',
        subtitle: 'يُخصم من أمانة المزودين ومن رصيد بنك الأمانة',
        titleIcon: Icons.send_rounded,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: c,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                textDirection: TextDirection.ltr,
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))],
                decoration: const InputDecoration(labelText: 'المبلغ (ر.ي)', prefixIcon: Icon(Icons.payments_rounded, size: 20)),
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
                  toast(context, _friendly(r.message, r.ok ? 'تم التسديد' : 'تعذر التسديد'), error: !r.ok);
                  if (r.ok) app.bump();
                },
                child: const Text('تسديد'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// رسالة ودّية: أكواد المحرك الخامة (SET_SETTING_OK / …) تُستبدل بنص مفهوم للمدير
String _friendly(String? raw, String fallback) {
  final m = (raw ?? '').trim();
  if (m.isEmpty) return fallback;
  if (m.contains('_') && RegExp(r'^[A-Z0-9_:\- ]+$').hasMatch(m)) return fallback;
  return m;
}


class _AdminDeliveryOfficesView extends StatefulWidget {
  const _AdminDeliveryOfficesView();

  @override
  State<_AdminDeliveryOfficesView> createState() => _AdminDeliveryOfficesViewState();
}

class _AdminDeliveryOfficesViewState extends State<_AdminDeliveryOfficesView> {
  Future<List<DeliveryOffice>>? _future;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    _future = context.read<AppState>().repo.deliveryOffices(activeOnly: false);
  }

  Future<void> _openEditor([DeliveryOffice? existing]) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final cityCtrl = TextEditingController(text: existing?.city ?? 'صنعاء');
    final phoneCtrl = TextEditingController(text: existing?.phone ?? '');
    final feeCtrl = TextEditingController(text: existing != null ? '${existing.fee ~/ 100}' : '1000');
    final etaCtrl = TextEditingController(text: existing?.estimatedTime ?? '30-45 دقيقة');
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'إضافة مكتب توصيل جديد' : 'تعديل مكتب التوصيل'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'اسم المكتب *')),
              const SizedBox(height: 8),
              TextField(controller: cityCtrl, decoration: const InputDecoration(labelText: 'المدينة')),
              const SizedBox(height: 8),
              TextField(controller: phoneCtrl, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'رقم الهاتف')),
              const SizedBox(height: 8),
              TextField(
                controller: feeCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(labelText: 'رسوم التوصيل (ر.ي) *'),
              ),
              const SizedBox(height: 8),
              TextField(controller: etaCtrl, decoration: const InputDecoration(labelText: 'الوقت المتوقع للتوصيل')),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () async {
              final name = nameCtrl.text.trim();
              final feeYer = int.tryParse(feeCtrl.text.trim()) ?? 0;
              if (name.isEmpty || feeYer <= 0) {
                toast(ctx, 'أدخل اسم المكتب ورسوماً صالحة', error: true);
                return;
              }
              await context.read<AppState>().repo.saveDeliveryOffice(
                    id: existing?.id,
                    name: name,
                    city: cityCtrl.text.trim().isEmpty ? 'صنعاء' : cityCtrl.text.trim(),
                    phone: phoneCtrl.text.trim(),
                    fee: feeYer * 100,
                    estimatedTime: etaCtrl.text.trim().isEmpty ? '30-45 دقيقة' : etaCtrl.text.trim(),
                    
                  );
              if (ctx.mounted) Navigator.pop(ctx, true);
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    if (saved == true && mounted) {
      setState(_reload);
      context.read<AppState>().bump();
      toast(context, 'تم حفظ مكتب التوصيل بنجاح');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const A2ZAppBar(
        title: 'مكاتب توصيل المنصة',
        subtitle: 'إدارة المكاتب المعتمدة للطلبات متعددة المتاجر',
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openEditor(),
        icon: const Icon(Icons.add_business_rounded),
        label: const Text('مكتب جديد', style: TextStyle(fontWeight: FontWeight.w900)),
      ),
      body: FutureBuilder<List<DeliveryOffice>>(
        future: _future,
        builder: (context, snap) {
          if (snap.hasError) {
            return ErrorRetryCard(label: 'تعذر تحميل مكاتب التوصيل', error: '${snap.error}', onRetry: () => setState(_reload));
          }
          if (!snap.hasData) return const LoadingView(label: 'جارٍ التحميل...');
          final offices = snap.data!;
          if (offices.isEmpty) {
            return const EmptyState(
              icon: Icons.local_shipping_outlined,
              title: 'لا توجد مكاتب توصيل بعد',
              sub: 'أضف أول مكتب توصيل من الزر بالأسفل',
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 96),
            itemCount: offices.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (_, i) {
              final o = offices[i];
              return Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: A2Z.surfaceOf(context),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: A2Z.lineOf(context)),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: A2Z.primaryOf(context).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(Icons.local_shipping_rounded, color: A2Z.primaryOf(context)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(o.name, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5, color: A2Z.inkOf(context))),
                          const SizedBox(height: 2),
                          Text('${o.city} • ${Money.fmt(o.fee)} ر.ي • ${o.estimatedTime}',
                              style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context))),
                          if (o.phone.isNotEmpty)
                            Text(o.phone, style: TextStyle(fontSize: 11, color: A2Z.mutedOf(context))),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'تعديل',
                      icon: const Icon(Icons.edit_outlined, size: 19),
                      onPressed: () => _openEditor(o),
                    ),
                    Switch(
                      value: o.isActive,
                      onChanged: (v) async {
                        await context.read<AppState>().repo.toggleDeliveryOffice(o.id, v);
                        if (!mounted) return;
                        setState(_reload);
                        context.read<AppState>().bump();
                      },
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}
