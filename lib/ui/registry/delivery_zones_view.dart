// ============================================================
// A2Z HORIZON — مناطق وكباتن شركة التوصيل
// تبويب المناطق: قائمة (delivery-setup) + حفظ (delivery-zone-save)
//   + تعطيل (delivery-zone-disable) + تفاصيل (delivery-zone)
// تبويب الكباتن: مسودة التسكين (delivery-roster-save/-disable
//   + delivery-roster-entry) من الأعضاء المؤهلين.
// ============================================================
import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../data/api/registry_api.dart';
import '../common/server_ui_kit.dart';
import 'registry_widgets.dart';

class DeliveryZonesView extends StatefulWidget {
  const DeliveryZonesView({super.key, required this.registrationId});

  final String registrationId;

  @override
  State<DeliveryZonesView> createState() => _DeliveryZonesViewState();
}

class _DeliveryZonesViewState extends State<DeliveryZonesView>
    with RegistryOpsMixin<DeliveryZonesView>, SingleTickerProviderStateMixin {
  bool loading = true;
  String? error;
  Map<String, dynamic>? setup;
  late final TabController tabController = TabController(length: 2, vsync: this);
  int tabIndex = 0;

  @override
  void initState() {
    super.initState();
    tabController.addListener(() {
      if (mounted) setState(() => tabIndex = tabController.index);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) load();
    });
  }

  @override
  void dispose() {
    tabController.dispose();
    disposeOperations();
    super.dispose();
  }

  List<Map<String, dynamic>> get zones => serverRows(setup?['zones']);
  List<Map<String, dynamic>> get roster => serverRows(setup?['roster']);
  List<Map<String, dynamic>> get eligibleDrivers =>
      serverRows(setup?['eligibleDrivers']);

  /// سلطة العمليات: معرّف التسجيل + المكتب + وقت المراجعة الحالي
  Map<String, dynamic> get authority => {
        'registrationId': widget.registrationId,
        'officeId': serverText(setup ?? const {}, 'officeId'),
        'reviewedAt': serverText(setup ?? const {}, 'reviewedAt'),
      };

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final res = await RegistryApi.deliverySetup(widget.registrationId);
      if (!mounted) return;
      setState(() {
        setup = res;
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

  void _applyZone(Map<String, dynamic> zone) {
    final list = [...zones];
    final index = list.indexWhere((z) => z['id'] == zone['id']);
    if (index >= 0) {
      list[index] = zone;
    } else {
      list.insert(0, zone);
    }
    setup = {...setup ?? const <String, dynamic>{}, 'zones': list};
  }

  void _applyRosterEntry(Map<String, dynamic> entry) {
    final list = [...roster];
    final index = list.indexWhere((r) => r['id'] == entry['id']);
    if (index >= 0) {
      list[index] = entry;
    } else {
      list.insert(0, entry);
    }
    setup = {...setup ?? const <String, dynamic>{}, 'roster': list};
  }

  // ================== المناطق ==================
  Future<void> saveZone({Map<String, dynamic>? existing}) async {
    final isNew = existing == null;
    final zoneCode = TextEditingController(text: serverText(existing ?? const {}, 'zoneCode'));
    final city = TextEditingController(text: serverText(existing ?? const {}, 'city'));
    final subarea = TextEditingController(text: serverText(existing ?? const {}, 'subarea'));
    final lat = TextEditingController(text: serverText(existing ?? const {}, 'centerLat'));
    final lng = TextEditingController(text: serverText(existing ?? const {}, 'centerLng'));
    final radius = TextEditingController(text: serverText(existing ?? const {}, 'radiusKm'));
    final fee = TextEditingController(text: serverMoney(existing?['fee']));
    final etaMin = TextEditingController(
        text: existing == null ? '' : serverText(existing, 'etaMinMinutes'));
    final etaMax = TextEditingController(
        text: existing == null ? '' : serverText(existing, 'etaMaxMinutes'));
    var draftEnabled = existing == null ? true : existing['draftEnabled'] == true;
    final currency = serverText(setup ?? const {}, 'officeCurrency');

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, sheetSet) => SafeArea(
          child: Container(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(sheetCtx).size.height * 0.92),
            decoration: BoxDecoration(
              color: A2Z.surfaceOf(context),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: SingleChildScrollView(
              padding: EdgeInsets.only(bottom: MediaQuery.of(sheetCtx).viewInsets.bottom + 16),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ServerSectionHeader(
                      title: isNew ? 'منطقة توصيل جديدة' : 'تعديل المنطقة',
                      icon: Icons.map_outlined,
                      subtitle: 'العملة مثبتة على عملة المكتب ($currency) — رمز المنطقة ثابت بعد الإنشاء.',
                    ),
                    const SizedBox(height: 12),
                    registryField(sheetCtx, zoneCode,
                        label: 'رمز المنطقة *',
                        icon: Icons.tag_rounded,
                        hint: 'ZONE-01',
                        ltr: true,
                        enabled: isNew),
                    const SizedBox(height: 10),
                    registryField(sheetCtx, city, label: 'المدينة *', icon: Icons.location_city_rounded),
                    const SizedBox(height: 10),
                    registryField(sheetCtx, subarea,
                        label: 'المنطقة الفرعية (اختياري)', icon: Icons.map_rounded),
                    const SizedBox(height: 10),
                    registryField(sheetCtx, lat,
                        label: 'خط العرض (اختياري)', icon: Icons.explore_outlined, ltr: true),
                    const SizedBox(height: 10),
                    registryField(sheetCtx, lng,
                        label: 'خط الطول (اختياري)', icon: Icons.explore_outlined, ltr: true),
                    const SizedBox(height: 10),
                    registryField(sheetCtx, radius,
                        label: 'نصف القطر كم (0.001 - 200)', icon: Icons.zoom_out_map_rounded, ltr: true),
                    const SizedBox(height: 10),
                    registryField(sheetCtx, fee,
                        label: 'أجرة التوصيل *',
                        icon: Icons.payments_outlined,
                        hint: currency == 'YER' ? 'وحدات صحيحة، مثل 1000' : 'حتى منزلتين، مثل 12.5',
                        ltr: true),
                    const SizedBox(height: 10),
                    registryField(sheetCtx, etaMin,
                        label: 'أقل مدة توصيل (دقيقة) *', icon: Icons.timer_outlined, digits: true, ltr: true),
                    const SizedBox(height: 10),
                    registryField(sheetCtx, etaMax,
                        label: 'أقصى مدة توصيل (دقيقة) *', icon: Icons.timelapse_rounded, digits: true, ltr: true),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: draftEnabled,
                      onChanged: (v) => sheetSet(() => draftEnabled = v),
                      title: const Text('منطقة مفعّلة (مسودة قابلة للنشر)', style: TextStyle(fontSize: 13)),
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
                      label: const Text('حفظ المنطقة', style: TextStyle(fontWeight: FontWeight.w900)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    if (saved != true) return;

    // تحقق محلي مطابق لقواعد الخادم
    final code = zoneCode.text.trim();
    final cityValue = city.text.trim();
    final subareaValue = subarea.text.trim();
    final latValue = lat.text.trim();
    final lngValue = lng.text.trim();
    final radiusValue = radius.text.trim();
    final feeValue = fee.text.trim();
    final etaMinValue = etaMin.text.trim();
    final etaMaxValue = etaMax.text.trim();
    if (!RegExp(r'^[A-Z0-9][A-Z0-9_-]{0,39}$').hasMatch(code)) {
      showError('رمز المنطقة بالإنجليزية الكبيرة/الأرقام (حتى 40 حرفاً)');
      return;
    }
    if (cityValue.isEmpty || cityValue.length > 40) {
      showError('المدينة مطلوبة (حتى 40 حرفاً)');
      return;
    }
    if (subareaValue.length > 80) {
      showError('المنطقة الفرعية حتى 80 حرفاً');
      return;
    }
    final hasCoords = latValue.isNotEmpty || lngValue.isNotEmpty || radiusValue.isNotEmpty;
    if (hasCoords && (latValue.isEmpty || lngValue.isEmpty || radiusValue.isEmpty)) {
      showError('الإحداثيات اختيارية كلياً — إن أدخلتها أكمل الثلاثة');
      return;
    }
    if (hasCoords) {
      if (!RegExp(r'^-?(0|[1-9]\d{0,2})(\.\d{1,7})?$').hasMatch(latValue) ||
          double.tryParse(latValue) == null ||
          double.parse(latValue).abs() > 90) {
        showError('خط العرض غير صالح (-90 إلى 90 بحد 7 منازل)');
        return;
      }
      if (!RegExp(r'^-?(0|[1-9]\d{0,2})(\.\d{1,7})?$').hasMatch(lngValue) ||
          double.tryParse(lngValue) == null ||
          double.parse(lngValue).abs() > 180) {
        showError('خط الطول غير صالح (-180 إلى 180 بحد 7 منازل)');
        return;
      }
      if (!RegExp(r'^(0|[1-9]\d{0,2})(\.\d{1,3})?$').hasMatch(radiusValue) ||
          double.tryParse(radiusValue) == null ||
          double.parse(radiusValue) < 0.001 ||
          double.parse(radiusValue) > 200) {
        showError('نصف القطر بين 0.001 و200 كم (حتى 3 منازل)');
        return;
      }
    }
    final decimals = currency == 'YER' ? 0 : 2;
    final feePattern = decimals == 0 ? r'^(0|[1-9]\d{0,11})$' : r'^(0|[1-9]\d{0,11})(\.\d{1,2})?$';
    if (!RegExp(feePattern).hasMatch(feeValue)) {
      showError(currency == 'YER'
          ? 'أجرة التوصيل بالريال اليمني وحدات صحيحة فقط'
          : 'أجرة التوصيل حتى منزلتين عشريتين');
      return;
    }
    final etaMinInt = int.tryParse(etaMinValue);
    final etaMaxInt = int.tryParse(etaMaxValue);
    if (etaMinInt == null || etaMaxInt == null ||
        etaMinInt < 1 || etaMaxInt < etaMinInt || etaMaxInt > 1440) {
      showError('مدد التوصيل: أرقام صحيحة بين 1 و1440 والأقصى ≥ الأدنى');
      return;
    }

    final res = await runPost(
      isNew ? 'إنشاء منطقة توصيل' : 'تعديل منطقة توصيل',
      (key) => RegistryApi.deliveryZoneSave(
        key: key,
        authority: authority,
        zoneId: isNew ? null : serverText(existing, 'id'),
        expectedRevision: isNew
            ? 0
            : (num.tryParse(serverText(existing, 'revision')) ?? 0).toInt(),
        zoneCode: code,
        city: cityValue,
        subarea: subareaValue.isEmpty ? null : subareaValue,
        centerLat: hasCoords ? latValue : null,
        centerLng: hasCoords ? lngValue : null,
        radiusKm: hasCoords ? radiusValue : null,
        currency: currency,
        fee: feeValue,
        etaMinMinutes: etaMinInt,
        etaMaxMinutes: etaMaxInt,
        draftEnabled: draftEnabled,
      ),
      statusPath: registryAction('delivery-setup-operation-status'),
    );
    if (res != null) {
      final zone = serverMap(res['zone']);
      if (zone != null) {
        setState(() => _applyZone(zone));
      }
    }
  }

  Future<void> disableZone(Map<String, dynamic> zone) async {
    final ok = await registryConfirm(
      context,
      title: 'تعطيل منطقة التوصيل',
      message: 'سيتم تعطيل منطقة «${serverText(zone, 'zoneCode')}» (${serverText(zone, 'city')}) من مسودة الإعداد.',
      confirmLabel: 'تعطيل',
    );
    if (!ok) return;
    final res = await runPost(
      'تعطيل منطقة توصيل',
      (key) => RegistryApi.deliveryZoneDisable(
        key: key,
        authority: authority,
        zoneId: serverText(zone, 'id'),
        expectedRevision: (num.tryParse(serverText(zone, 'revision')) ?? 0).toInt(),
      ),
      statusPath: registryAction('delivery-setup-operation-status'),
    );
    if (res != null) {
      final updated = serverMap(res['zone']);
      if (updated != null) {
        setState(() => _applyZone(updated));
      }
    }
  }

  Future<void> showZoneDetails(Map<String, dynamic> zone) async {
    try {
      final res = await RegistryApi.deliveryZone(
          widget.registrationId, serverText(zone, 'id'));
      if (!mounted) return;
      final detail = serverMap(res['zone']) ?? zone;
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
                  const ServerSectionHeader(title: 'تفاصيل المنطقة (delivery-zone)', icon: Icons.map_outlined),
                  const SizedBox(height: 10),
                  ServerInfoRow(label: 'الرمز', value: serverText(detail, 'zoneCode'), icon: Icons.tag_rounded),
                  ServerInfoRow(label: 'المدينة', value: serverText(detail, 'city'), icon: Icons.location_city_outlined),
                  ServerInfoRow(label: 'المنطقة الفرعية', value: serverText(detail, 'subarea').isEmpty ? '—' : serverText(detail, 'subarea'), icon: Icons.map_rounded),
                  ServerInfoRow(
                      label: 'الإحداثيات',
                      value: detail['centerLat'] == null
                          ? 'بدون'
                          : '${serverText(detail, 'centerLat')}, ${serverText(detail, 'centerLng')} · نصف قطر ${serverText(detail, 'radiusKm')} كم',
                      icon: Icons.my_location_outlined),
                  ServerInfoRow(label: 'الأجرة', value: '${serverMoney(detail['fee'])} ${serverText(detail, 'currency')}', icon: Icons.payments_outlined),
                  ServerInfoRow(
                      label: 'مدة التوصيل',
                      value: '${serverText(detail, 'etaMinMinutes')}-${serverText(detail, 'etaMaxMinutes')} دقيقة',
                      icon: Icons.timer_outlined),
                  ServerInfoRow(label: 'الحالة', value: serverText(detail, 'status'), icon: Icons.flag_outlined),
                  ServerInfoRow(label: 'مراجعة المنطقة', value: serverText(detail, 'revision'), icon: Icons.tag_rounded),
                  ServerInfoRow(
                      label: 'مطابقة المراجعة الحالية',
                      value: detail['reviewCurrent'] == true ? 'نعم' : 'لا — مرتبطة بمراجعة قديمة',
                      icon: Icons.sync_rounded),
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

  // ================== الكباتن ==================
  Future<void> saveRosterEntry({Map<String, dynamic>? existing, Map<String, dynamic>? driver}) async {
    final isNew = existing == null;
    final source = existing ?? driver;
    if (source == null) return;
    final membershipId = serverText(source, 'membershipId');
    final membershipRevision =
        (num.tryParse(serverText(source, 'membershipRevision')) ?? 0).toInt();
    var draftAvailable = source['draftAvailable'] == true;
    var draftEnabled = existing == null ? true : existing['draftEnabled'] == true;

    final ok = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, sheetSet) => SafeArea(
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
                    title: isNew ? 'إضافة كابتن إلى مسودة التسكين' : 'تعديل سجل الكابتن',
                    icon: Icons.two_wheeler_outlined,
                    subtitle: 'الكابتن من أعضاء الفريق المقبولين بدور «كابتن» — التوافر تخطيطي فقط.',
                  ),
                  const SizedBox(height: 12),
                  ServerInfoRow(
                      label: 'العضوية', value: membershipId, icon: Icons.badge_outlined),
                  ServerInfoRow(
                      label: 'هاتف (آخر 4)', value: serverText(source, 'phoneHint').isEmpty ? '—' : serverText(source, 'phoneHint'), icon: Icons.phone_outlined),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: draftEnabled,
                    onChanged: (v) => sheetSet(() {
                      draftEnabled = v;
                      if (!v) draftAvailable = false;
                    }),
                    title: const Text('سجل مفعّل (مسودة)', style: TextStyle(fontSize: 13)),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: draftAvailable,
                    onChanged: draftEnabled
                        ? (v) => sheetSet(() => draftAvailable = v)
                        : null,
                    title: const Text('الكابتن متاح في المسودة', style: TextStyle(fontSize: 13)),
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
                    label: const Text('حفظ السجل', style: TextStyle(fontWeight: FontWeight.w900)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (ok != true) return;

    final res = await runPost(
      isNew ? 'إضافة كابتن للمسودة' : 'تعديل سجل كابتن',
      (key) => RegistryApi.deliveryRosterSave(
        key: key,
        authority: authority,
        rosterId: isNew ? null : serverText(existing, 'id'),
        expectedRevision: isNew
            ? 0
            : (num.tryParse(serverText(existing, 'revision')) ?? 0).toInt(),
        membershipId: membershipId,
        membershipRevision: membershipRevision,
        draftAvailable: draftEnabled ? draftAvailable : false,
        draftEnabled: draftEnabled,
      ),
      statusPath: registryAction('delivery-setup-operation-status'),
    );
    if (res != null) {
      final entry = serverMap(res['entry']);
      if (entry != null) {
        setState(() => _applyRosterEntry(entry));
        await load(); // عضوية الكابتن/التوافر قد تغيّرت في العرض
      }
    }
  }

  Future<void> disableRosterEntry(Map<String, dynamic> entry) async {
    final ok = await registryConfirm(
      context,
      title: 'تعطيل سجل الكابتن',
      message: 'سيتم تعطيل سجل الكابتن (${serverText(entry, 'phoneHint')}) وإيقاف توافره في مسودة التسكين.',
      confirmLabel: 'تعطيل',
    );
    if (!ok) return;
    final res = await runPost(
      'تعطيل سجل كابتن',
      (key) => RegistryApi.deliveryRosterDisable(
        key: key,
        authority: authority,
        rosterId: serverText(entry, 'id'),
        expectedRevision: (num.tryParse(serverText(entry, 'revision')) ?? 0).toInt(),
        membershipId: serverText(entry, 'membershipId'),
        membershipRevision: (num.tryParse(serverText(entry, 'membershipRevision')) ?? 0).toInt(),
      ),
      statusPath: registryAction('delivery-setup-operation-status'),
    );
    if (res != null) {
      final updated = serverMap(res['entry']);
      if (updated != null) {
        setState(() => _applyRosterEntry(updated));
        await load();
      }
    }
  }

  Future<void> showRosterDetails(Map<String, dynamic> entry) async {
    try {
      final res = await RegistryApi.deliveryRosterEntry(
          widget.registrationId, serverText(entry, 'id'));
      if (!mounted) return;
      final detail = serverMap(res['entry']) ?? entry;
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
                  const ServerSectionHeader(title: 'تفاصيل سجل الكابتن (delivery-roster-entry)', icon: Icons.two_wheeler_outlined),
                  const SizedBox(height: 10),
                  ServerInfoRow(label: 'معرّف السجل', value: serverText(detail, 'id'), icon: Icons.link_rounded),
                  ServerInfoRow(label: 'العضوية', value: serverText(detail, 'membershipId'), icon: Icons.badge_outlined),
                  ServerInfoRow(label: 'معرّف الكابتن', value: serverText(detail, 'staffUserId'), icon: Icons.person_rounded),
                  ServerInfoRow(label: 'هاتف (آخر 4)', value: serverText(detail, 'phoneHint').isEmpty ? '—' : serverText(detail, 'phoneHint'), icon: Icons.phone_outlined),
                  ServerInfoRow(label: 'مراجعة العضوية المرصودة', value: serverText(detail, 'membershipRevision'), icon: Icons.tag_rounded),
                  ServerInfoRow(label: 'متاح في المسودة', value: detail['draftAvailable'] == true ? 'نعم' : 'لا', icon: Icons.event_available_outlined),
                  ServerInfoRow(label: 'الحالة', value: serverText(detail, 'status'), icon: Icons.flag_outlined),
                  ServerInfoRow(label: 'مراجعة السجل', value: serverText(detail, 'revision'), icon: Icons.tag_rounded),
                  ServerInfoRow(
                      label: 'العضوية مطابقة حالياً',
                      value: detail['membershipCurrent'] == true ? 'نعم' : 'لا — العضوية تغيّرت',
                      icon: Icons.sync_rounded),
                  ServerInfoRow(
                      label: 'توافر فعّال حالي',
                      value: detail['effectiveDraftAvailability'] == true ? 'نعم' : 'لا',
                      icon: Icons.verified_outlined),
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

  // ================== بناء الواجهة ==================
  Widget _zonesTab() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
      children: [
        ServerSectionHeader(
          title: 'مناطق التغطية',
          icon: Icons.map_outlined,
          subtitle: '«${serverText(setup ?? const {}, 'companyName')}» — عملة المكتب ${serverText(setup ?? const {}, 'officeCurrency')}. المسودة للمراجعة قبل أي تشغيل.',
        ),
        const SizedBox(height: 12),
        if (zones.isEmpty)
          const ServerEmpty(
            title: 'لا توجد مناطق بعد',
            sub: 'أنشئ أول منطقة تغطية بمسودة الإعداد.',
            icon: Icons.map_outlined,
          ),
        for (final z in zones) _zoneCard(z),
      ],
    );
  }

  Widget _zoneCard(Map<String, dynamic> z) {
    final enabled = z['draftEnabled'] == true;
    return ServerCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: A2Z.softBgOf(context),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(Icons.map_outlined, size: 19, color: A2Z.primaryOf(context)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(serverText(z, 'zoneCode'),
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5)),
              Text(
                '${serverText(z, 'city')}${serverText(z, 'subarea').isNotEmpty ? ' — ${serverText(z, 'subarea')}' : ''}',
                style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context)),
              ),
            ]),
          ),
          RegistryChip.off(context, enabled ? 'مسودة مفعّلة' : 'معطّلة'),
        ]),
        const SizedBox(height: 6),
        ServerInfoRow(label: 'الأجرة', value: '${serverMoney(z['fee'])} ${serverText(z, 'currency')}', icon: Icons.payments_outlined),
        ServerInfoRow(
            label: 'مدة التوصيل',
            value: '${serverText(z, 'etaMinMinutes')}-${serverText(z, 'etaMaxMinutes')} دقيقة',
            icon: Icons.timer_outlined),
        ServerInfoRow(
            label: 'الإحداثيات',
            value: z['centerLat'] == null
                ? 'بدون إحداثيات'
                : '${serverText(z, 'centerLat')}, ${serverText(z, 'centerLng')} · ${serverText(z, 'radiusKm')} كم',
            icon: Icons.my_location_outlined),
        ServerInfoRow(label: 'مراجعة المنطقة', value: serverText(z, 'revision'), icon: Icons.tag_rounded),
        ServerInfoRow(
            label: 'مطابقة المراجعة الحالية',
            value: z['reviewCurrent'] == true ? 'نعم' : 'لا — مرتبطة بمراجعة قديمة',
            icon: Icons.sync_rounded),
        const SizedBox(height: 6),
        Row(children: [
          Expanded(
            child: ServerSecondaryButton(
              label: 'تعديل',
              icon: Icons.edit_outlined,
              onPressed: opRunning ? null : () => saveZone(existing: z),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: ServerSecondaryButton(
              label: 'تفاصيل',
              icon: Icons.info_outline_rounded,
              onPressed: opRunning ? null : () => showZoneDetails(z),
            ),
          ),
          if (enabled) ...[
            const SizedBox(width: 8),
            Expanded(
              child: ServerSecondaryButton(
                label: 'تعطيل',
                icon: Icons.block_outlined,
                onPressed: opRunning ? null : () => disableZone(z),
              ),
            ),
          ],
        ]),
      ]),
    );
  }

  Widget _rosterTab() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        ServerSectionHeader(
          title: 'مسودة تسكين الكباتن',
          icon: Icons.two_wheeler_outlined,
          subtitle: 'الكباتن المقبولون (بدور كابتن) من فريق المزود — التوافر تخطيطي ولا يفعّل تشغيلاً.',
        ),
        const SizedBox(height: 12),
        ServerSectionHeader(title: 'كباتن مؤهلون للإضافة', icon: Icons.group_add_outlined),
        const SizedBox(height: 8),
        if (eligibleDrivers.isEmpty)
          const ServerEmpty(
            title: 'لا يوجد كابتن مقبول',
            sub: 'ادعُ أعضاء بدور «كابتن» من شاشة «فريق المزود» وقبولهم الدعوة أولاً.',
            icon: Icons.group_add_outlined,
          ),
        for (final d in eligibleDrivers) _driverCard(d),
        const SizedBox(height: 16),
        ServerSectionHeader(title: 'سجلات المسودة', icon: Icons.fact_check_outlined),
        const SizedBox(height: 8),
        if (roster.isEmpty)
          const ServerEmpty(
            title: 'لا توجد سجلات تسكين',
            sub: 'أضف كابتن مؤهلاً إلى مسودة التسكين للبدء.',
            icon: Icons.fact_check_outlined,
          ),
        for (final r in roster) _rosterCard(r),
      ],
    );
  }

  Widget _driverCard(Map<String, dynamic> d) {
    return ServerCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.person_outline_rounded, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text('كابتن · هاتف ****${serverText(d, 'phoneHint')}',
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
          ),
          ServerSecondaryButton(
            label: 'إضافة للمسودة',
            icon: Icons.add_rounded,
            onPressed: opRunning ? null : () => saveRosterEntry(driver: d),
          ),
        ]),
        ServerInfoRow(label: 'العضوية', value: serverText(d, 'membershipId'), icon: Icons.badge_outlined),
        ServerInfoRow(label: 'مراجعة العضوية', value: serverText(d, 'membershipRevision'), icon: Icons.tag_rounded),
      ]),
    );
  }

  Widget _rosterCard(Map<String, dynamic> r) {
    final enabled = r['draftEnabled'] == true;
    return ServerCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.two_wheeler_outlined, size: 20, color: A2Z.primaryOf(context)),
          const SizedBox(width: 8),
          Expanded(
            child: Text('كابتن · هاتف ****${serverText(r, 'phoneHint')}',
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
          ),
          RegistryChip.off(context, enabled ? 'مسودة مفعّلة' : 'معطّل'),
        ]),
        ServerInfoRow(label: 'متاح في المسودة', value: r['draftAvailable'] == true ? 'نعم' : 'لا', icon: Icons.event_available_outlined),
        ServerInfoRow(label: 'مراجعة العضوية المرصودة', value: serverText(r, 'membershipRevision'), icon: Icons.tag_rounded),
        ServerInfoRow(label: 'مراجعة السجل', value: serverText(r, 'revision'), icon: Icons.update),
        ServerInfoRow(
            label: 'العضوية مطابقة حالياً',
            value: r['membershipCurrent'] == true ? 'نعم' : 'لا — حدّث القائمة',
            icon: Icons.sync_rounded),
        ServerInfoRow(
            label: 'توافر فعّال حالي',
            value: r['effectiveDraftAvailability'] == true ? 'نعم' : 'لا',
            icon: Icons.verified_outlined),
        const SizedBox(height: 6),
        Row(children: [
          Expanded(
            child: ServerSecondaryButton(
              label: 'تعديل',
              icon: Icons.edit_outlined,
              onPressed: opRunning ? null : () => saveRosterEntry(existing: r),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: ServerSecondaryButton(
              label: 'تفاصيل',
              icon: Icons.info_outline_rounded,
              onPressed: opRunning ? null : () => showRosterDetails(r),
            ),
          ),
          if (enabled) ...[
            const SizedBox(width: 8),
            Expanded(
              child: ServerSecondaryButton(
                label: 'تعطيل',
                icon: Icons.block_outlined,
                onPressed: opRunning ? null : () => disableRosterEntry(r),
              ),
            ),
          ],
        ]),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ServerPage(
      title: 'المناطق والكباتن',
      actions: [
        IconButton(
          tooltip: 'تحديث',
          onPressed: opRunning ? null : load,
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
      floatingActionButton: tabIndex == 0 && !loading && error == null
          ? FloatingActionButton.extended(
              onPressed: opRunning ? null : () => saveZone(),
              icon: const Icon(Icons.add_rounded),
              label: const Text('منطقة جديدة', style: TextStyle(fontWeight: FontWeight.w900)),
            )
          : null,
      body: RegistrySessionGate(
        screenTitle: 'المناطق والكباتن',
        child: loading
            ? registryLoading('جارٍ تحميل إعداد التوصيل…')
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
                            child: Column(children: [
                              TabBar(
                                controller: tabController,
                                tabs: const [
                                  Tab(text: 'المناطق', icon: Icon(Icons.map_outlined, size: 18)),
                                  Tab(text: 'الكباتن', icon: Icon(Icons.two_wheeler_outlined, size: 18)),
                                ],
                              ),
                              Expanded(
                                child: TabBarView(
                                  controller: tabController,
                                  children: [_zonesTab(), _rosterTab()],
                                ),
                              ),
                            ]),
                          ),
                        ]),
                      ),
                    ),
                  ),
      ),
    );
  }
}
