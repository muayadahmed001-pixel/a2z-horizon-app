// ============================================================
// A2Z HORIZON — باقات شبكة الواي فاي (كتالوج المزود)
// قائمة الباقات (wifi-catalog) + إنشاء/تعديل (wifi-plan-save)
// + تعطيل (wifi-plan-disable) + تفاصيل باقة (wifi-plan).
// ============================================================
import 'dart:async';
import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../data/api/registry_api.dart';
import '../common/server_ui_kit.dart';
import 'registry_widgets.dart';

class WifiPlansView extends StatefulWidget {
  const WifiPlansView({super.key, required this.registrationId});

  final String registrationId;

  @override
  State<WifiPlansView> createState() => _WifiPlansViewState();
}

class _WifiPlansViewState extends State<WifiPlansView>
    with RegistryOpsMixin<WifiPlansView> {
  bool loading = true;
  String? error;
  Map<String, dynamic>? catalog;

  static const currencies = {
    'YER': 'ريال يمني (وحدات صحيحة)',
    'SAR': 'ريال سعودي',
    'USD': 'دولار أمريكي',
    'AED': 'درهم إماراتي',
    'EGP': 'جنيه مصري',
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) load();
    });
  }

  @override
  void dispose() {
    disposeOperations();
    super.dispose();
  }

  List<Map<String, dynamic>> get plans =>
      serverRows(catalog?['plans']);

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final res = await RegistryApi.wifiCatalog(widget.registrationId);
      if (!mounted) return;
      setState(() {
        catalog = res;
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

  void _applyPlan(Map<String, dynamic> plan) {
    final list = [...plans];
    final index = list.indexWhere((p) => p['id'] == plan['id']);
    if (index >= 0) {
      list[index] = plan;
    } else {
      list.insert(0, plan);
    }
    catalog = {...catalog ?? const <String, dynamic>{}, 'plans': list};
  }

  Future<void> savePlan({Map<String, dynamic>? existing}) async {
    final isNew = existing == null;
    final sku = TextEditingController(text: serverText(existing ?? const {}, 'sku'));
    final name = TextEditingController(text: serverText(existing ?? const {}, 'name'));
    final price = TextEditingController(text: serverText(existing ?? const {}, 'price'));
    final minutes = TextEditingController(
        text: existing == null || existing['durationMinutes'] == null
            ? ''
            : serverText(existing, 'durationMinutes'));
    final megabytes = TextEditingController(
        text: existing == null || existing['dataMegabytes'] == null
            ? ''
            : serverText(existing, 'dataMegabytes'));
    var currency = serverText(existing ?? const {}, 'currency');
    if (!currencies.containsKey(currency)) currency = 'YER';
    var durationMode = serverText(existing ?? const {}, 'durationMode');
    if (!['LIMITED', 'UNLIMITED', 'UNKNOWN'].contains(durationMode)) durationMode = 'LIMITED';
    var dataMode = serverText(existing ?? const {}, 'dataMode');
    if (!['LIMITED', 'UNLIMITED', 'UNKNOWN'].contains(dataMode)) dataMode = 'LIMITED';
    var draftEnabled = existing == null ? true : existing['draftEnabled'] == true;

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, sheetSet) => SafeArea(
          child: Container(
            decoration: BoxDecoration(
              color: A2Z.surfaceOf(context),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: SingleChildScrollView(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(sheetCtx).viewInsets.bottom + 16,
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ServerSectionHeader(
                      title: isNew ? 'باقة جديدة' : 'تعديل الباقة',
                      icon: Icons.wifi_tethering_rounded,
                      subtitle: isNew
                          ? 'رمز الباقة بالإنجليزية الكبيرة/الأرقام — ثابت بعد الإنشاء.'
                          : 'رمز الباقة غير قابل للتعديل بعد الإنشاء.',
                    ),
                    const SizedBox(height: 12),
                    registryField(sheetCtx, sku,
                        label: 'رمز الباقة (SKU) *',
                        icon: Icons.tag_rounded,
                        hint: 'WIFI-M-30',
                        ltr: true,
                        enabled: isNew),
                    const SizedBox(height: 10),
                    registryField(sheetCtx, name,
                        label: 'اسم الباقة *', icon: Icons.badge_outlined, hint: 'باقة شهرية 30 يوم'),
                    const SizedBox(height: 10),
                    registrySelect(sheetCtx, 'العملة', currency, currencies,
                        (v) => sheetSet(() => currency = v!), Icons.currency_exchange_rounded),
                    const SizedBox(height: 10),
                    registryField(sheetCtx, price,
                        label: 'السعر *',
                        icon: Icons.payments_outlined,
                        hint: currency == 'YER' ? 'وحدات صحيحة، مثل 1500' : 'حتى منزلتين، مثل 12.5',
                        ltr: true),
                    const SizedBox(height: 10),
                    registrySelect(sheetCtx, 'مدة الباقة', durationMode, const {
                      'LIMITED': 'محدودة بالدقائق',
                      'UNLIMITED': 'غير محدودة',
                      'UNKNOWN': 'غير معروفة',
                    }, (v) => sheetSet(() => durationMode = v!), Icons.timer_outlined),
                    if (durationMode == 'LIMITED')
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: registryField(sheetCtx, minutes,
                            label: 'المدة بالدقائق * (1 - 525600)',
                            icon: Icons.timelapse_rounded,
                            keyboard: TextInputType.number,
                            digits: true,
                            ltr: true),
                      ),
                    const SizedBox(height: 10),
                    registrySelect(sheetCtx, 'حجم البيانات', dataMode, const {
                      'LIMITED': 'محدود بالميجابايت',
                      'UNLIMITED': 'غير محدود',
                      'UNKNOWN': 'غير معروف',
                    }, (v) => sheetSet(() => dataMode = v!), Icons.data_usage_rounded),
                    if (dataMode == 'LIMITED')
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: registryField(sheetCtx, megabytes,
                            label: 'الحجم بالميجابايت * (1 - 10485760)',
                            icon: Icons.sd_storage_outlined,
                            keyboard: TextInputType.number,
                            digits: true,
                            ltr: true),
                      ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: draftEnabled,
                      onChanged: (v) => sheetSet(() => draftEnabled = v),
                      title: const Text('باقة مفعّلة (مسودة قابلة للنشر)', style: TextStyle(fontSize: 13)),
                    ),
                    const SizedBox(height: 6),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(A2ZRadius.md)),
                      ),
                      onPressed: () => Navigator.pop(sheetCtx, true),
                      icon: const Icon(Icons.save_rounded, size: 18),
                      label: const Text('حفظ الباقة', style: TextStyle(fontWeight: FontWeight.w900)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    if (saved != true) {
      sku.dispose();
      name.dispose();
      price.dispose();
      minutes.dispose();
      megabytes.dispose();
      return;
    }

    // تحقق محلي مطابق لقواعد الخادم قبل الإرسال
    final skuValue = sku.text.trim();
    final nameValue = name.text.trim();
    final priceValue = price.text.trim();
    final minutesValue = durationMode == 'LIMITED' ? minutes.text.trim() : '';
    final megabytesValue = dataMode == 'LIMITED' ? megabytes.text.trim() : '';
    sku.dispose();
    name.dispose();
    price.dispose();
    minutes.dispose();
    megabytes.dispose();
    if (!RegExp(r'^[A-Z0-9][A-Z0-9_-]{0,39}$').hasMatch(skuValue)) {
      showError('رمز الباقة يجب أن يكون بالإنجليزية الكبيرة أو الأرقام (حتى 40 حرفاً)');
      return;
    }
    if (nameValue.isEmpty || nameValue.length > 80) {
      showError('اسم الباقة مطلوب (حتى 80 حرفاً)');
      return;
    }
    final decimals = currency == 'YER' ? 0 : 2;
    final pricePattern =
        decimals == 0 ? r'^(0|[1-9]\d{0,11})$' : r'^(0|[1-9]\d{0,11})(\.\d{1,2})?$';
    if (!RegExp(pricePattern).hasMatch(priceValue)) {
      showError(decimals == 0
          ? 'السعر بالريال اليمني وحدات صحيحة فقط'
          : 'السعر حتى منزلتين عشريتين فقط لهذه العملة');
      return;
    }
    final minutesInt = int.tryParse(minutesValue);
    if (durationMode == 'LIMITED' && (minutesInt == null || minutesInt < 1 || minutesInt > 525600)) {
      showError('أدخل مدة صحيحة بالدقائق بين 1 و525600');
      return;
    }
    final megabytesInt = int.tryParse(megabytesValue);
    if (dataMode == 'LIMITED' && (megabytesInt == null || megabytesInt < 1 || megabytesInt > 10485760)) {
      showError('أدخل حجم بيانات صحيحاً بالميجابايت (حتى 10485760)');
      return;
    }

    final res = await runPost(
      isNew ? 'إنشاء باقة جديدة' : 'تعديل الباقة',
      (key) => RegistryApi.wifiPlanSave(
        key: key,
        registrationId: widget.registrationId,
        reviewedAt: serverText(catalog ?? const {}, 'reviewedAt'),
        expectedRevision: existing == null
            ? 0
            : (num.tryParse(serverText(existing, 'revision')) ?? 0).toInt(),
        planId: existing == null ? null : serverText(existing, 'id'),
        sku: skuValue,
        name: nameValue,
        currency: currency,
        price: priceValue,
        durationMode: durationMode,
        durationMinutes: durationMode == 'LIMITED' ? minutesInt : null,
        dataMode: dataMode,
        dataMegabytes: dataMode == 'LIMITED' ? megabytesInt : null,
        draftEnabled: draftEnabled,
      ),
      statusPath: registryAction('wifi-catalog-operation-status'),
    );
    if (res != null) {
      final plan = serverMap(res['plan']);
      if (plan != null) {
        setState(() => _applyPlan(plan));
      }
      // إعادة تحميل الكتالوج لتظهر الباقة الجديدة/المعدلة في القائمة فوراً.
      unawaited(load());
    }
  }

  Future<void> disablePlan(Map<String, dynamic> plan) async {
    final ok = await registryConfirm(
      context,
      title: 'تعطيل الباقة',
      message: 'سيتم تعطيل باقة «${serverText(plan, 'name')}» (${serverText(plan, 'sku')}) من كتالوج الشبكة. يمكن إعادة تفعيلها بالتعديل لاحقاً.',
      confirmLabel: 'تعطيل',
    );
    if (!ok) return;
    final res = await runPost(
      'تعطيل الباقة',
      (key) => RegistryApi.wifiPlanDisable(
        key: key,
        registrationId: widget.registrationId,
        reviewedAt: serverText(catalog ?? const {}, 'reviewedAt'),
        planId: serverText(plan, 'id'),
        expectedRevision: (num.tryParse(serverText(plan, 'revision')) ?? 0).toInt(),
      ),
      statusPath: registryAction('wifi-catalog-operation-status'),
    );
    if (res != null) {
      final updated = serverMap(res['plan']);
      if (updated != null) {
        setState(() => _applyPlan(updated));
      }
    }
  }

  Future<void> showPlanDetails(Map<String, dynamic> plan) async {
    try {
      final res =
          await RegistryApi.wifiPlan(widget.registrationId, serverText(plan, 'id'));
      if (!mounted) return;
      final detail = serverMap(res['plan']) ?? plan;
      await showModalBottomSheet<void>(
        context: context,
        backgroundColor: Colors.transparent,
        builder: (ctx) => SafeArea(
          child: Container(
            decoration: BoxDecoration(
              color: A2Z.surfaceOf(context),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ServerSectionHeader(
                      title: 'تفاصيل الباقة (wifi-plan)', icon: Icons.info_outline_rounded),
                  const SizedBox(height: 10),
                  ServerInfoRow(label: 'الرمز (SKU)', value: serverText(detail, 'sku'), icon: Icons.tag_rounded),
                  ServerInfoRow(label: 'الاسم', value: serverText(detail, 'name'), icon: Icons.badge_outlined),
                  ServerInfoRow(label: 'السعر', value: '${serverMoney(detail['price'])} ${serverText(detail, 'currency')}', icon: Icons.payments_outlined),
                  ServerInfoRow(
                      label: 'المدة',
                      value:
                          '${registryAllowanceLabel(serverText(detail, 'durationMode'))}${detail['durationMinutes'] != null ? ' · ${serverText(detail, 'durationMinutes')} دقيقة' : ''}',
                      icon: Icons.timer_outlined),
                  ServerInfoRow(
                      label: 'حجم البيانات',
                      value:
                          '${registryAllowanceLabel(serverText(detail, 'dataMode'))}${detail['dataMegabytes'] != null ? ' · ${serverText(detail, 'dataMegabytes')} ميجابايت' : ''}',
                      icon: Icons.data_usage_rounded),
                  ServerInfoRow(label: 'الحالة', value: registryPlanStatusLabel(serverText(detail, 'status')), icon: Icons.flag_outlined),
                  ServerInfoRow(label: 'مراجعة الباقة', value: serverText(detail, 'revision'), icon: Icons.tag_rounded),
                  ServerInfoRow(label: 'مطابقة المراجعة الحالية', value: detail['reviewCurrent'] == true ? 'نعم' : 'لا — قديمة', icon: Icons.sync_rounded),
                  ServerInfoRow(label: 'آخر تحديث', value: registryDate(serverText(detail, 'updatedAt')), icon: Icons.update),
                  ServerInfoRow(label: 'معرّف الباقة', value: serverText(detail, 'id'), icon: Icons.link_rounded),
                ],
              ),
            ),
          ),
        ),
      );
    } catch (e) {
      showError(e.toString());
    }
  }

  Widget _planCard(Map<String, dynamic> plan) {
    final isDraft = plan['draftEnabled'] == true;
    return ServerCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: A2Z.softBgOf(context),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(Icons.wifi_tethering_rounded, size: 20, color: A2Z.primaryOf(context)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${serverText(plan, 'sku')} · ${serverText(plan, 'name')}',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5)),
              const SizedBox(height: 3),
              Text.rich(TextSpan(children: [
                TextSpan(
                    text: serverMoney(plan['price']),
                    style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 14, color: A2Z.goldDark)),
                TextSpan(
                    text: ' ${serverText(plan, 'currency')}',
                    style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context))),
              ])),
            ]),
          ),
          RegistryChip.off(context, registryPlanStatusLabel(serverText(plan, 'status'))),
        ]),
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 4, children: [
          RegistryChip.off(
              context,
              'المدة: ${registryAllowanceLabel(serverText(plan, 'durationMode'))}${plan['durationMinutes'] != null ? ' · ${serverText(plan, 'durationMinutes')} د' : ''}'),
          RegistryChip.off(
              context,
              'البيانات: ${registryAllowanceLabel(serverText(plan, 'dataMode'))}${plan['dataMegabytes'] != null ? ' · ${serverText(plan, 'dataMegabytes')} مB' : ''}'),
        ]),
        ServerInfoRow(label: 'مراجعة الباقة', value: serverText(plan, 'revision'), icon: Icons.tag_rounded),
        ServerInfoRow(
            label: 'مطابقة المراجعة الحالية',
            value: plan['reviewCurrent'] == true ? 'نعم' : 'لا — مرتبطة بمراجعة قديمة',
            icon: Icons.sync_rounded),
        const SizedBox(height: 6),
        Row(children: [
          Expanded(
            child: ServerSecondaryButton(
              label: 'تعديل',
              icon: Icons.edit_outlined,
              onPressed: opRunning ? null : () => savePlan(existing: plan),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: ServerSecondaryButton(
              label: 'تفاصيل',
              icon: Icons.info_outline_rounded,
              onPressed: opRunning ? null : () => showPlanDetails(plan),
            ),
          ),
          if (isDraft) ...[
            const SizedBox(width: 8),
            Expanded(
              child: ServerSecondaryButton(
                label: 'تعطيل',
                icon: Icons.block_outlined,
                onPressed: opRunning ? null : () => disablePlan(plan),
              ),
            ),
          ],
        ]),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final draftCount = (num.tryParse(serverText(catalog ?? const {}, 'draftCount')) ?? 0).toInt();
    final disabledCount = (num.tryParse(serverText(catalog ?? const {}, 'disabledCount')) ?? 0).toInt();
    return ServerPage(
      title: 'باقات الشبكة',
      actions: [
        IconButton(
          tooltip: 'تحديث',
          onPressed: opRunning ? null : load,
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
      floatingActionButton: loading || error != null
          ? null
          : FloatingActionButton.extended(
              onPressed: opRunning ? null : () => savePlan(),
              icon: const Icon(Icons.add_rounded),
              label: const Text('باقة جديدة', style: TextStyle(fontWeight: FontWeight.w900)),
            ),
      body: RegistrySessionGate(
        screenTitle: 'باقات الشبكة',
        child: loading
            ? registryLoading('جارٍ تحميل الكتالوج…')
            : error != null
                ? registryFatalView(context, error!, load)
                : SafeArea(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 760),
                        child: Column(children: [
                          if (opRunning) const LinearProgressIndicator(),
                          if (buildOperationBanner() != null)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                              child: buildOperationBanner(),
                            ),
                          Expanded(
                            child: RefreshIndicator(
                              onRefresh: load,
                              child: ListView(
                                padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
                                children: [
                                  ServerSectionHeader(
                                    title: 'كتالوج باقات الشبكة',
                                    icon: Icons.view_list_rounded,
                                    subtitle:
                                        '«${serverText(catalog ?? const {}, 'companyName')}» — باقات مسودة فقط؛ لا بيع ولا تشغيل بعد المراجعة والاعتماد.',
                                  ),
                                  const SizedBox(height: 8),
                                  ServerCard(child: Column(children: [
                                    ServerInfoRow(
                                        label: 'المنشأة',
                                        value: serverText(catalog ?? const {}, 'companyName'),
                                        icon: Icons.business_outlined),
                                    ServerInfoRow(
                                        label: 'صلاحية العرض',
                                        value: serverText(catalog ?? const {}, 'viewer') == 'OWNER'
                                            ? 'مالك الشبكة'
                                            : 'عضو فريق (كتالوج)',
                                        icon: Icons.admin_panel_settings_outlined),
                                    ServerInfoRow(
                                        label: 'باقات مفعّلة / معطّلة',
                                        value: '$draftCount / $disabledCount',
                                        icon: Icons.inventory_2_outlined),
                                    ServerInfoRow(
                                        label: 'وقت اعتماد مراجعة التسجيل',
                                        value: registryDate(serverText(catalog ?? const {}, 'reviewedAt')),
                                        icon: Icons.event_available_outlined),
                                  ])),
                                  const SizedBox(height: 8),
                                  if (plans.isEmpty)
                                    const ServerEmpty(
                                      title: 'لا توجد باقات بعد',
                                      sub: 'أنشئ أول باقة مسودة لشبكتك بزر «باقة جديدة».',
                                      icon: Icons.wifi_tethering_rounded,
                                    ),
                                  for (final p in plans) _planCard(p),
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
