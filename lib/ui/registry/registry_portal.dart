// ============================================================
// A2Z HORIZON — لوحة المزودين (Hub)
// تعرض مساحات العمل المعتمدة (workspaces) وحالة طلبات التسجيل (my)
// وتتيح استرجاع إيصال تسجيل سابق (submit-status). المدخل الرئيسي
// للشاشات: مسودة المساحة، الباقات، المخزون، التهيئة، الفريق.
// ============================================================
import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../data/api/registry_api.dart';
import '../../data/models.dart';
import '../common/provider_reg_sheet.dart';
import '../common/server_ui_kit.dart';
import 'delivery_zones_view.dart';
import 'provider_setup_view.dart';
import 'provider_team_view.dart';
import 'registry_widgets.dart';
import 'wifi_catalog_view.dart';
import 'wifi_plans_view.dart';
import 'wifi_stock_view.dart';

class RegistryPortalView extends StatefulWidget {
  const RegistryPortalView({super.key});

  @override
  State<RegistryPortalView> createState() => _RegistryPortalViewState();
}

class _RegistryPortalViewState extends State<RegistryPortalView> {
  bool loading = true;
  String? error;
  List<Map<String, dynamic>> workspaces = [];
  List<Map<String, dynamic>> registrations = [];
  Map<String, dynamic>? submitStatus;

  final statusKeyCtrl = TextEditingController();
  bool statusChecking = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) load();
    });
  }

  @override
  void dispose() {
    statusKeyCtrl.dispose();
    super.dispose();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final w = await RegistryApi.workspaces();
      final m = await RegistryApi.myRegistrations();
      if (!mounted) return;
      setState(() {
        workspaces = serverRows(w['workspaces']);
        registrations = serverRows(m['registrations']);
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        error = e.toString();
        loading = false;
      });
    }
  }

  Future<void> checkSubmitStatus() async {
    final key = statusKeyCtrl.text.trim();
    if (key.isEmpty) {
      setState(() => submitStatus = null);
      return;
    }
    setState(() => statusChecking = true);
    try {
      final res = await RegistryApi.submitStatus(key);
      if (mounted) setState(() => submitStatus = res);
    } catch (e) {
      if (mounted) setState(() => submitStatus = {'error': e.toString()});
    } finally {
      if (mounted) setState(() => statusChecking = false);
    }
  }

  void openWorkspaceScreens(Map<String, dynamic> ws) {
    final registrationId = serverText(ws, 'registrationId');
    final kind = serverText(ws, 'kind');
    final companyName = serverText(ws, 'companyName');
    void go(Widget child) => Navigator.push(
        context, MaterialPageRoute(builder: (_) => child));
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => SafeArea(
        child: Container(
          decoration: BoxDecoration(
            color: A2Z.surfaceOf(context),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 6),
                child: Row(children: [
                  Icon(kind == 'WIFI_NETWORK'
                      ? Icons.wifi_rounded
                      : Icons.local_shipping_rounded),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(companyName,
                        style: const TextStyle(
                            fontFamily: 'A2Z',
                            fontWeight: FontWeight.w900,
                            fontSize: 15)),
                  ),
                  IconButton(
                      tooltip: 'إغلاق',
                      onPressed: () => Navigator.pop(ctx),
                      icon: const Icon(Icons.close)),
                ]),
              ),
              ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(16, 4, 16, 14), children: [
                if (kind == 'WIFI_NETWORK') ...[
                  _sheetTile(Icons.data_object_rounded, 'باقات الشبكة (الكتالوج)',
                      'إنشاء وتعديل وتعطيل باقات الواي فاي', () {
                    Navigator.pop(ctx);
                    go(WifiPlansView(registrationId: registrationId));
                  }),
                  _sheetTile(Icons.inventory_2_outlined, 'مخزون البطاقات',
                      'دفعات البطاقات المشفّرة: تجهيز وإلغاء', () {
                    Navigator.pop(ctx);
                    go(WifiStockView(registrationId: registrationId));
                  }),
                  _sheetTile(Icons.verified_outlined, 'التهيئة والتجهيز والصلاحيات',
                      'جاهزية النشر، حساب التسوية، صلاحية البيع', () {
                    Navigator.pop(ctx);
                    go(WifiCatalogView(registrationId: registrationId));
                  }),
                ],
                if (kind == 'DELIVERY_COMPANY')
                  _sheetTile(Icons.map_outlined, 'المناطق والكباتن',
                      'مناطق التغطية ومسودة التسكين', () {
                    Navigator.pop(ctx);
                    go(DeliveryZonesView(registrationId: registrationId));
                  }),
                _sheetTile(Icons.tune_rounded, 'إعداد مساحة العمل والجاهزية',
                    'مسودة التواصل + إرسال الجاهزية للمراجعة', () {
                  Navigator.pop(ctx);
                  go(ProviderSetupView(registrationId: registrationId));
                }),
                _sheetTile(Icons.groups_2_outlined, 'فريق المزود',
                    'دعوة الأعضاء وتغيير الأدوار والدعوات الواردة', () {
                  Navigator.pop(ctx);
                  go(ProviderTeamView(registrationId: registrationId));
                }),
              ]),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sheetTile(IconData icon, String title, String sub, VoidCallback onTap) =>
      ListTile(
        leading: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: A2Z.softBgOf(context),
            borderRadius: BorderRadius.circular(11),
          ),
          child: Icon(icon, size: 20),
        ),
        title: Text(title,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5)),
        subtitle: Text(sub, style: const TextStyle(fontSize: 11)),
        onTap: onTap,
      );

  Widget _workspaceCard(Map<String, dynamic> ws) {
    final kind = serverText(ws, 'kind');
    final status = serverText(ws, 'status');
    final draft = serverMap(ws['draft']);
    final office = serverMap(ws['office']);
    final isWifi = kind == 'WIFI_NETWORK';
    return ServerCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: isWifi ? A2Z.primaryOf(context).withValues(alpha: 0.10) : A2Z.warnSoftOf(context),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                isWifi ? Icons.wifi_rounded : Icons.local_shipping_rounded,
                color: isWifi ? A2Z.primaryOf(context) : A2Z.warnOf(context),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(serverText(ws, 'companyName'),
                    style: const TextStyle(
                        fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 15)),
                const SizedBox(height: 3),
                Wrap(spacing: 6, runSpacing: 4, children: [
                  RegistryChip.off(context, registryKindLabel(kind)),
                  RegistryChip.warn(context, registryWorkspaceStatusLabel(status)),
                ]),
              ]),
            ),
            IconButton.filled(
              tooltip: 'فتح مساحة العمل',
              onPressed: () => openWorkspaceScreens(ws),
              icon: const Icon(Icons.arrow_back_rounded),
              style: IconButton.styleFrom(
                minimumSize: const Size(44, 44),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(A2ZRadius.md)),
              ),
            ),
          ]),
          const SizedBox(height: 8),
          ServerInfoRow(
              label: 'المدينة', value: serverText(ws, 'city'), icon: Icons.location_city_outlined),
          ServerInfoRow(
              label: 'هاتف المنشأة',
              value: serverText(ws, 'phone'),
              icon: Icons.phone_outlined),
          ServerInfoRow(
              label: 'وقت اعتماد المراجعة',
              value: registryDate(serverText(ws, 'reviewedAt')),
              icon: Icons.event_available_outlined),
          ServerInfoRow(
              label: 'حالة المسودة',
              value:
                  '${registryDraftStateLabel(serverText(ws, 'draftState'))}${draft != null ? ' · مراجعة ${serverText(draft, 'revision')}' : ''}',
              icon: Icons.description_outlined),
          if (office != null) ...[
            ServerInfoRow(
                label: 'مكتب التوصيل (مهيأ — غير مفعّل)',
                value:
                    '${serverText(office, 'city')} · أجرة ${serverMoney(office['fee'])} ${serverText(office, 'currency')} · ${serverText(office, 'etaMinMinutes')}-${serverText(office, 'etaMaxMinutes')} دقيقة',
                icon: Icons.store_mall_directory_outlined),
          ],
          const SizedBox(height: 6),
          ServerSecondaryButton(
            label: 'فتح مساحة العمل',
            icon: isWifi ? Icons.wifi_rounded : Icons.local_shipping_rounded,
            onPressed: () => openWorkspaceScreens(ws),
          ),
        ],
      ),
    );
  }

  Widget _registrationCard(Map<String, dynamic> r) {
    final status = serverText(r, 'status');
    final chip = switch (status) {
      'PENDING' => RegistryChip.warn(context, 'قيد المراجعة'),
      'APPROVED' => RegistryChip.ok(context, 'مُعتمد'),
      _ => RegistryChip.off(context, 'مرفوض'),
    };
    return ServerCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(serverText(r, 'kind') == 'WIFI_NETWORK'
              ? Icons.wifi_rounded
              : Icons.local_shipping_rounded,
              size: 18, color: A2Z.ink3Of(context)),
          const SizedBox(width: 6),
          Expanded(
              child: Text(serverText(r, 'companyName'),
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5))),
          chip,
        ]),
        ServerInfoRow(
            label: 'النوع', value: serverText(r, 'kindLabel'), icon: Icons.category_outlined),
        ServerInfoRow(
            label: 'المدينة', value: serverText(r, 'city'), icon: Icons.location_city_outlined),
        if (serverText(r, 'area').isNotEmpty)
          ServerInfoRow(
              label: 'النطاق/الحي', value: serverText(r, 'area'), icon: Icons.map_outlined),
        ServerInfoRow(
            label: 'تاريخ الطلب',
            value: registryDate(serverText(r, 'createdAt')),
            icon: Icons.schedule),
        if (status != 'PENDING')
          ServerInfoRow(
              label: 'وقت البت',
              value: registryDate(serverText(r, 'resolvedAt')),
              icon: Icons.event_available_outlined),
        if (status == 'REJECTED' && serverText(r, 'reviewNote').isNotEmpty)
          ServerNotice(message: 'سبب الرفض: ${serverText(r, 'reviewNote')}', error: false),
        if (serverText(r, 'details').isNotEmpty)
          ServerInfoRow(
              label: 'التفاصيل', value: serverText(r, 'details'), icon: Icons.notes_outlined),
      ]),
    );
  }

  Widget _submitStatusSection() {
    final receipt = submitStatus;
    final found = receipt?['found'] == true;
    final err = serverText(receipt ?? const {}, 'error');
    final reg = serverMap(serverMap(receipt?['receipt'])?['registration']);
    return ServerCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const ServerSectionHeader(
          title: 'استرجاع إيصال تسجيل سابق',
          icon: Icons.receipt_long_outlined,
          subtitle:
              'أدخل مفتاح العملية (Idempotency Key) الذي أُرسل مع طلب تسجيل سابق لعرض إيصاله المؤكد.',
        ),
        const SizedBox(height: 10),
        registryField(
          context,
          statusKeyCtrl,
          label: 'مفتاح عملية التسجيل',
          icon: Icons.vpn_key_outlined,
          hint: 'xxxxxxxx-xxxx-xxxx-…',
          ltr: true,
          enabled: !statusChecking,
        ),
        const SizedBox(height: 10),
        ServerPrimaryButton(
          label: statusChecking ? 'جارٍ التحقق…' : 'فحص الإيصال',
          icon: Icons.search_rounded,
          onPressed: statusChecking ? null : checkSubmitStatus,
        ),
        if (receipt != null) ...[
          const SizedBox(height: 10),
          if (err.isNotEmpty)
            ServerNotice(message: err)
          else if (found && reg != null)
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: A2Z.okSoftOf(context),
                borderRadius: BorderRadius.circular(A2ZRadius.md),
                border: Border.all(color: A2Z.okOf(context).withValues(alpha: 0.4)),
              ),
              child: Column(children: [
                ServerInfoRow(
                    label: 'المنشأة',
                    value: serverText(reg, 'companyName'),
                    icon: Icons.business_outlined),
                ServerInfoRow(
                    label: 'الحالة', value: serverText(reg, 'status'), icon: Icons.flag_outlined),
                ServerInfoRow(
                    label: 'وقت الطلب',
                    value: registryDate(serverText(reg, 'createdAt')),
                    icon: Icons.schedule),
              ]),
            )
          else if (!found)
            const ServerNotice(
                message: 'لا يوجد إيصال مكتمل لهذا المفتاح — تحقق من المفتاح أو أن الطلب اكتمل.',
                error: false),
        ],
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ServerPage(
      title: 'لوحة المزودين',
      actions: [
        IconButton(
          tooltip: 'تحديث',
          onPressed: loading ? null : load,
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
      body: RegistrySessionGate(
        screenTitle: 'لوحة المزودين',
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Column(children: [
                if (loading) const LinearProgressIndicator(),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: Semantics(
                        liveRegion: true,
                        child: ServerNotice(message: error!)),
                  ),
                Expanded(
                  child: loading
                      ? registryLoading('جارٍ تحميل مساحات العمل…')
                      : RefreshIndicator(
                          onRefresh: load,
                          child: ListView(
                            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                            children: [
                              ServerSectionHeader(
                                title: 'مساحات العمل المعتمدة',
                                icon: Icons.dashboard_customize_outlined,
                                subtitle:
                                    'بعد اعتماد الإدارة لطلب التسجيل تُفتح مساحة عمل لكل منشأة — إدارة الباقات والمخزون والفريق من هنا.',
                              ),
                              const SizedBox(height: 12),
                              if (workspaces.isEmpty)
                                ServerEmpty(
                                  title: 'لا توجد مساحة عمل معتمدة بعد',
                                  sub:
                                      'قدّم طلب تسجيل مزود وانتظر اعتماد الإدارة لفتح مساحة العمل الخادمية.',
                                  icon: Icons.dashboard_customize_outlined,
                                ),
                              for (final ws in workspaces) _workspaceCard(ws),
                              if (workspaces.isEmpty) ...[
                                const SizedBox(height: 6),
                                ServerPrimaryButton(
                                  label: 'التسجيل كشبكة واي فاي',
                                  icon: Icons.wifi_rounded,
                                  onPressed: () => ProviderRegSheet.show(context,
                                      kind: ProviderReg.kindWifi, onDone: load),
                                ),
                                const SizedBox(height: 8),
                                ServerPrimaryButton(
                                  label: 'التسجيل كشركة توصيل',
                                  icon: Icons.local_shipping_rounded,
                                  onPressed: () => ProviderRegSheet.show(context,
                                      kind: ProviderReg.kindDelivery, onDone: load),
                                ),
                                const SizedBox(height: 4),
                                const ServerNotice(
                                  message:
                                      'التسجيل الذاتي عبر ورقة «تسجيل مزود» — بعد إرسال الطلب تراجعه الإدارة ويصلك إشعار بالنتيجة، ثم تظهر مساحة العمل هنا.',
                                  error: false,
                                ),
                              ],
                              const SizedBox(height: 20),
                              ServerSectionHeader(
                                title: 'طلبات التسجيل',
                                icon: Icons.fact_check_outlined,
                                subtitle: 'كل طلبات التسجيل التي قدّمها هذا الحساب وحالة كل منها.',
                              ),
                              const SizedBox(height: 12),
                              if (registrations.isEmpty)
                                const ServerEmpty(
                                  title: 'لا توجد طلبات تسجيل',
                                  sub: 'لم يُقدّم هذا الحساب أي طلب تسجيل مزود بعد.',
                                  icon: Icons.fact_check_outlined,
                                ),
                              for (final r in registrations) _registrationCard(r),
                              const SizedBox(height: 20),
                              _submitStatusSection(),
                              const SizedBox(height: 12),
                            ],
                          ),
                        ),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
