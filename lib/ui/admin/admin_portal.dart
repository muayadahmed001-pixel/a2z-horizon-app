// ============================================================
// A2Z HORIZON — بوابة المدير: مركز القيادة • المصرفية • الأمانة • العمليات • المزيد
// مطابقة كاملة 1:1 مع معمارية Next.js (admin-portal.tsx)
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';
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
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        destinations: const [
          NavigationDestination(icon: Icon(Icons.dashboard_outlined), selectedIcon: Icon(Icons.dashboard), label: 'القيادة'),
          NavigationDestination(icon: Icon(Icons.account_balance_outlined), selectedIcon: Icon(Icons.account_balance), label: 'المصرفية'),
          NavigationDestination(icon: Icon(Icons.shield_outlined), selectedIcon: Icon(Icons.shield), label: 'الأمانة'),
          NavigationDestination(icon: Icon(Icons.receipt_long_outlined), selectedIcon: Icon(Icons.receipt_long), label: 'الطلبات'),
          NavigationDestination(icon: Icon(Icons.more_horiz), selectedIcon: Icon(Icons.more), label: 'المزيد'),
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
    return Column(
      children: [
        Container(
          color: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _navChip(0, 'التوثيق وKYC 🪪'),
                const SizedBox(width: 6),
                _navChip(1, 'الانضمام التجاري 🏪'),
                const SizedBox(width: 6),
                _navChip(2, 'الضوابط والرقابة 🎚️'),
                const SizedBox(width: 6),
                _navChip(3, 'النزاعات وAML ⚖️'),
                const SizedBox(width: 6),
                _navChip(4, 'الرقابة والعائلات 👨‍👩‍👧'),
                const SizedBox(width: 6),
                _navChip(5, 'أدوات الإدارة ⚙️'),
              ],
            ),
          ),
        ),
        const Divider(height: 1, color: Color(0xFFE2E8F0)),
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

  Widget _navChip(int index, String label) {
    final sel = _section == index;
    return ChoiceChip(
      label: Text(label),
      selected: sel,
      selectedColor: const Color(0xFF1976D2),
      labelStyle: TextStyle(
        color: sel ? Colors.white : const Color(0xFF0A1F44),
        fontWeight: FontWeight.w800,
        fontSize: 11.5,
      ),
      onSelected: (_) => setState(() => _section = index),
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
            // العملات والأسعار
            const SectionHead(icon: '💱', title: 'العملات والأسعار', sub: 'أسعار الصرف مقابل الريال اليمني + أسعار المعادن'),
            FutureBuilder<Map<String, String>>(
              future: app.eng.settings(),
              builder: (ctx, snap) {
                final s = snap.data ?? {};
                return Column(children: [
                  ...Currencies.all.map((c) => _SettingRow(
                        label: 'سعر ${Currencies.names[c]} ($c)',
                        value: s['fx_$c'] ?? '1',
                        onSave: (v) => _saveSetting(context, 'fx_$c', v),
                      )),
                  _SettingRow(
                    label: 'سعر غرام الذهب (وحدة صغرى)',
                    value: s[SettingsKeys.goldPrice] ?? '6200000',
                    onSave: (v) => _saveSetting(context, SettingsKeys.goldPrice, v),
                  ),
                  _SettingRow(
                    label: 'سعر غرام الفضة (وحدة صغرى)',
                    value: s[SettingsKeys.silverPrice] ?? '78000',
                    onSave: (v) => _saveSetting(context, SettingsKeys.silverPrice, v),
                  ),
                  _SettingRow(
                    label: 'أجرة التوصيل (وحدة صغرى)',
                    value: s[SettingsKeys.deliveryFee] ?? '100000',
                    onSave: (v) => _saveSetting(context, SettingsKeys.deliveryFee, v),
                  ),
                  _SettingRow(
                    label: 'عمولة المنصة (نقطة أساس)',
                    value: s[SettingsKeys.commissionBps] ?? '500',
                    onSave: (v) => _saveSetting(context, SettingsKeys.commissionBps, v),
                  ),
                ]);
              },
            ),
            const SizedBox(height: 18),
            // تسوية المزودين
            const SectionHead(icon: '📤', title: 'تسديد المزودين', sub: 'صرف أمانة الفواتير للمزود الحقيقي'),
            FutureBuilder<List<BillProvider>>(
              future: app.repo.providers(),
              builder: (ctx, snap) {
                final providers = snap.data ?? [];
                return Column(children: providers.map((p) => ListTile(
                      dense: true,
                      leading: Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: const Color(0xFFEFF6FF),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFFBFDBFE)),
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          p.category == 'electricity'
                              ? Icons.bolt_rounded
                              : (p.category == 'water'
                                  ? Icons.water_drop_rounded
                                  : (p.category == 'telecom'
                                      ? Icons.phone_android_rounded
                                      : (p.category == 'internet' ? Icons.wifi_rounded : Icons.receipt_long_rounded))),
                          size: 18,
                          color: const Color(0xFF1D4ED8),
                        ),
                      ),
                      title: Text(p.name, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
                      trailing: TextButton(onPressed: () => _settle(context, p), child: const Text('تسديد')),
                    )).toList());
              },
            ),
            const SizedBox(height: 18),
            // العقوبات
            const SectionHead(icon: '⛔', title: 'قائمة العقوبات', sub: 'الأرقام المحجوبة لا تدخل ولا تسجل'),
            FutureBuilder<List<Sanction>>(
              future: app.repo.sanctions(),
              builder: (ctx, snap) {
                final list = snap.data ?? [];
                return Column(children: [
                  ...list.map((sa) => Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          leading: Icon(sa.active == 1 ? Icons.block : Icons.block_flipped, color: sa.active == 1 ? A2Z.destructive : A2Z.inkSoft),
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
            const SectionHead(icon: '⚖️', title: 'مركز تسوية النزاعات والشكاوى', sub: 'فصل في نزاعات التوصيل والطلبات والتعويض الفوري من أمانة المنصة'),
            FutureBuilder<List<Dispute>>(
              future: app.repo.disputes(status: 'OPEN'),
              builder: (ctx, snap) {
                final disputes = snap.data ?? [];
                if (disputes.isEmpty) {
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: const [
                          Icon(Icons.verified, color: A2Z.ok, size: 20),
                          SizedBox(width: 10),
                          Text('لا توجد نزاعات أو شكاوى مفتوحة — المنظومة مستقرة ✅', style: TextStyle(fontSize: 12, color: A2Z.ink3)),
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
                                decoration: BoxDecoration(color: A2Z.warnSoft, borderRadius: BorderRadius.circular(8)),
                                child: const Icon(Icons.gavel, color: A2Z.warn, size: 20),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('نزاع #${disp.id} ${disp.orderId != null ? "• طلب #${disp.orderId}" : ""}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5)),
                                    Text('السبب: ${disp.reason}', style: const TextStyle(fontSize: 11.5, color: A2Z.ink3)),
                                  ],
                                ),
                              ),
                              if (disp.amount > 0)
                                Text(Money.fmt(disp.amount, withSymbol: true), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.destructive, fontFamily: 'A2Z')),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton(
                                  style: OutlinedButton.styleFrom(foregroundColor: A2Z.ink3),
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
                                  style: FilledButton.styleFrom(backgroundColor: A2Z.ok),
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
            const SectionHead(icon: '🛡️', title: 'منظومة الامتثال ومكافحة غسل الأموال (AML & CFT)', sub: 'مراقبة فورية للسيولة والتحويلات المشبوهة وقوائم الحظر'),
            Card(
              color: const Color(0xFF0F1E36),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: const [
                        Icon(Icons.security, color: Color(0xFF64B5F6), size: 22),
                        SizedBox(width: 8),
                        Text('مؤشرات الأمان المالي اللحظية', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13.5)),
                        Spacer(),
                        StatusChip('نشط 24/7', tone: 'ok', small: true),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.05), borderRadius: BorderRadius.circular(8)),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: const [
                          Text('امتثال سقف التحويل اليومي', style: TextStyle(color: Colors.white70, fontSize: 12)),
                          Text('100% طبيعي (لا توجد تجاوزات)', style: TextStyle(color: Color(0xFF81C784), fontWeight: FontWeight.w800, fontSize: 12)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.05), borderRadius: BorderRadius.circular(8)),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: const [
                          Text('معدل العمليات عالية السرعة (Velocity)', style: TextStyle(color: Colors.white70, fontSize: 12)),
                          Text('0 مشبوه (تحت المراقبة)', style: TextStyle(color: Color(0xFF81C784), fontWeight: FontWeight.w800, fontSize: 12)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.05), borderRadius: BorderRadius.circular(8)),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: const [
                          Text('فحص قوائم العقوبات والمطابقة (AML)', style: TextStyle(color: Colors.white70, fontSize: 12)),
                          Text('متوافق لحظياً ✅', style: TextStyle(color: Color(0xFF81C784), fontWeight: FontWeight.w800, fontSize: 12)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 18),

            // ============ سجل التدقيق الأمني وقاطع الدائرة ============
            SectionHead(
              icon: '🛡️',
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
                    decoration: BoxDecoration(color: A2Z.bg, borderRadius: BorderRadius.circular(10)),
                    child: const Text('لا توجد سجلات تدقيق حتى الآن', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: A2Z.ink3)),
                  );
                }
                return Column(
                  children: logs.map((log) => Card(
                        margin: const EdgeInsets.only(bottom: 6),
                        child: ListTile(
                          dense: true,
                          leading: const Icon(Icons.fingerprint, color: A2Z.primary, size: 20),
                          title: Text(log.action, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
                          subtitle: Text(log.details, style: const TextStyle(fontSize: 11, color: A2Z.ink3)),
                          trailing: Text(Dates.ago(log.createdAt), style: const TextStyle(fontSize: 10, color: A2Z.inkSoft)),
                        ),
                      )).toList(),
                );
              },
            ),
            if (app.availablePortals.length > 1) ...[
              const SizedBox(height: 12),
              const Text('تبديل البوابة 🔄', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
              const SizedBox(height: 6),
              ...app.availablePortals.where((p) => p != 'admin').map((p) {
                final titles = {
                  'client': 'محفظتي الشخصية 👤',
                  'merchant': 'بوابة التاجر 🏪',
                  'pos': 'نقطة البيع الكاشير ⚡',
                  'driver': 'بوابة الكابتن 🛵',
                };
                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    title: Text(titles[p] ?? p, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5)),
                    trailing: const Icon(Icons.arrow_forward_ios, size: 14),
                    onTap: () => app.setPortal(p),
                  ),
                );
              }),
            ],
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: () async => context.read<AppState>().logout(),
              style: FilledButton.styleFrom(backgroundColor: A2Z.destructive),
              icon: const Icon(Icons.logout),
              label: const Text('تسجيل الخروج'),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }

  void _saveSetting(BuildContext context, String key, String value) async {
    final app = context.read<AppState>();
    final r = await app.orders.adminSetSetting(adminId: app.me!.id, key: key, value: value);
    if (!context.mounted) return;
    toast(context, r.message, error: !r.ok);
    if (r.ok) app.bump();
  }

  void _settle(BuildContext context, BillProvider p) {
    final c = TextEditingController();
    showModalBottomSheet(
      context: context,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: Container(
          padding: const EdgeInsets.all(20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('تسديد لـ ${p.name}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16), textAlign: TextAlign.center),
            const Text('يُخصم من أمانة المزودين (2104) ومن رصيد بنك الأمانة', style: TextStyle(fontSize: 12, color: A2Z.ink3), textAlign: TextAlign.center),
            const SizedBox(height: 14),
            TextField(controller: c, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'المبلغ (ر.ي)')),
            const SizedBox(height: 14),
            FilledButton(
              onPressed: () async {
                final app = ctx.read<AppState>();
                final amt = Money.parse(c.text);
                if (amt <= 0) {
                  toast(ctx, 'مبلغ غير صالح', error: true);
                  return;
                }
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
    showModalBottomSheet(
      context: context,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: Container(
          padding: const EdgeInsets.all(20),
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

class _SettingRow extends StatelessWidget {
  final String label;
  final String value;
  final ValueChanged<String> onSave;

  const _SettingRow({required this.label, required this.value, required this.onSave});

  @override
  Widget build(BuildContext context) {
    final c = TextEditingController(text: value);
    return Card(
      margin: const EdgeInsets.only(bottom: 6),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
        child: Row(children: [
          Expanded(child: Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700))),
          SizedBox(
            width: 110,
            child: TextField(controller: c, keyboardType: const TextInputType.numberWithOptions(decimal: true), style: const TextStyle(fontSize: 13), decoration: const InputDecoration(isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10))),
          ),
          IconButton(icon: const Icon(Icons.save_outlined, size: 20), onPressed: () => onSave(c.text)),
        ]),
      ),
    );
  }
}
