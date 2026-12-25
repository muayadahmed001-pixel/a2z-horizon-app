// ============================================================
// A2Z HORIZON — إعداد مساحة عمل المزود
// تبويب 1: مسودة مساحة العمل (workspace-draft-save)
// تبويب 2: جاهزية التشغيل — شبكة واي فاي (wifi-readiness + submit)
//          أو شركة توصيل (delivery-readiness + submit)
// كل عملية POST تُدار عبر runPost (مفتاح + تحقق ثنائي الطور).
// ============================================================
import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../data/api/registry_api.dart';
import '../common/server_ui_kit.dart';
import 'registry_widgets.dart';

class ProviderSetupView extends StatefulWidget {
  const ProviderSetupView({super.key, required this.registrationId});

  final String registrationId;

  @override
  State<ProviderSetupView> createState() => _ProviderSetupViewState();
}

class _ProviderSetupViewState extends State<ProviderSetupView>
    with RegistryOpsMixin<ProviderSetupView> {
  bool loading = true;
  String? error;
  Map<String, dynamic>? workspace;
  Map<String, dynamic>? readiness;
  String? readinessError;

  final contactName = TextEditingController();
  final contactPhone = TextEditingController();
  final coverage = TextEditingController();
  final hours = TextEditingController();

  final evidenceRef = TextEditingController();
  final evidenceSha = TextEditingController();
  bool evidenceConfirmed = false;
  bool deliveryConfirmed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) load();
    });
  }

  @override
  void dispose() {
    contactName.dispose();
    contactPhone.dispose();
    coverage.dispose();
    hours.dispose();
    evidenceRef.dispose();
    evidenceSha.dispose();
    disposeOperations();
    super.dispose();
  }

  bool get isWifi => serverText(workspace ?? const {}, 'kind') == 'WIFI_NETWORK';

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final ws = await RegistryApi.workspace(widget.registrationId);
      if (!mounted) return;
      final w = serverMap(ws['workspace']) ?? const <String, dynamic>{};
      setState(() {
        workspace = w;
        _prefillDraft(w);
      });
      await _loadReadiness();
      if (!mounted) return;
      setState(() => loading = false);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        error = e.toString();
        loading = false;
      });
    }
  }

  void _prefillDraft(Map<String, dynamic> w) {
    final draft = serverMap(w['draft']);
    contactName.text =
        serverText(draft ?? w, 'contactName');
    contactPhone.text =
        draft != null ? serverText(draft, 'contactPhone') : serverText(w, 'phone');
    coverage.text = serverText(draft ?? w, 'coverageDescription');
    hours.text = serverText(draft ?? w, 'operatingHours');
  }

  Future<void> _loadReadiness() async {
    try {
      final res = isWifi
          ? await RegistryApi.wifiReadiness(widget.registrationId)
          : await RegistryApi.deliveryReadiness(widget.registrationId);
      if (!mounted) return;
      setState(() {
        readiness = res;
        readinessError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        readiness = null;
        readinessError = e.toString();
      });
    }
  }

  Future<void> saveDraft() async {
    final w = workspace;
    if (w == null) return;
    final name = contactName.text.trim();
    final phone = contactPhone.text.trim();
    if (name.isEmpty || name.length > 60) {
      showError('اسم جهة التواصل مطلوب (حتى 60 حرفاً)');
      return;
    }
    if (!RegExp(r'^\d{4,15}$').hasMatch(phone)) {
      showError('هاتف التواصل يجب أن يكون 4-15 رقماً');
      return;
    }
    final draft = serverMap(w['draft']);
    final res = await runPost(
      'حفظ مسودة مساحة العمل',
      (key) => RegistryApi.workspaceDraftSave(
        key: key,
        registrationId: widget.registrationId,
        reviewedAt: serverText(w, 'reviewedAt'),
        expectedRevision:
            draft == null ? 0 : (num.tryParse(serverText(draft, 'revision')) ?? 0).toInt(),
        contactName: name,
        contactPhone: phone,
        coverageDescription: coverage.text.trim().isEmpty ? null : coverage.text.trim(),
        operatingHours: hours.text.trim().isEmpty ? null : hours.text.trim(),
      ),
    );
    if (res != null) {
      final saved = serverMap(res['workspace']);
      if (saved != null) {
        setState(() {
          workspace = saved;
          _prefillDraft(saved);
        });
      }
    }
  }

  Future<void> submitWifiReadiness() async {
    final r = readiness;
    if (r == null) return;
    if (!evidenceConfirmed) {
      showError('أكّد مراجعة مرجع المستند الداخلي قبل الإرسال');
      return;
    }
    final latest = serverMap(r['latestReview']);
    final res = await runPost(
      'إرسال تهيئة الشبكة للمراجعة',
      (key) => RegistryApi.wifiReadinessSubmit(
        key: key,
        registrationId: widget.registrationId,
        registrationReviewedAt: serverText(r, 'registrationReviewedAt'),
        configurationHash: serverText(r, 'configurationHash'),
        evidenceRef: evidenceRef.text.trim(),
        evidenceSha256: evidenceSha.text.trim(),
        expectedPreviousReviewId:
            latest == null ? null : serverText(latest, 'id'),
      ),
      statusPath: registryAction('wifi-readiness-operation-status'),
    );
    if (res != null) {
      evidenceRef.clear();
      evidenceSha.clear();
      setState(() => evidenceConfirmed = false);
      await _loadReadiness();
    }
  }

  Future<void> submitDeliveryReadiness() async {
    final r = readiness;
    if (r == null) return;
    if (!deliveryConfirmed) {
      showError('أكّد إرسال لقطة الجاهزية الحالية للمراجعة قبل المتابعة');
      return;
    }
    final snapshot = serverMap(r['snapshot']);
    if (snapshot == null) return;
    final res = await runPost(
      'إرسال جاهزية التوصيل للمراجعة',
      (key) => RegistryApi.deliveryReadinessSubmit(
        key: key,
        registrationId: widget.registrationId,
        officeId: serverText(snapshot, 'officeId'),
        registrationReviewedAt: serverText(r, 'registrationReviewedAt'),
        snapshotHash: serverText(r, 'snapshotHash'),
      ),
      statusPath: registryAction('delivery-readiness-operation-status'),
    );
    if (res != null) {
      setState(() => deliveryConfirmed = false);
      await _loadReadiness();
    }
  }

  Widget _draftTab() {
    final w = workspace ?? const <String, dynamic>{};
    final capabilities = serverMap(w['capabilities']) ?? const <String, dynamic>{};
    final draftState = serverText(w, 'draftState');
    final canEdit = capabilities['editDraft'] != false && draftState != 'STALE_REVIEW';
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        const ServerSectionHeader(
          title: 'مسودة مساحة العمل',
          icon: Icons.tune_rounded,
          subtitle: 'بيانات التواصل والتغطية التخطيطية للمساحة — للإدارة والمراجعة فقط، دون تشغيل.',
        ),
        const SizedBox(height: 12),
        ServerCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 6, runSpacing: 4, children: [
            RegistryChip.warn(context, registryWorkspaceStatusLabel(serverText(w, 'status'))),
            RegistryChip.off(context, registryDraftStateLabel(draftState)),
          ]),
          const SizedBox(height: 8),
          ServerInfoRow(label: 'المنشأة', value: serverText(w, 'companyName'), icon: Icons.business_outlined),
          ServerInfoRow(label: 'النوع', value: registryKindLabel(serverText(w, 'kind')), icon: Icons.category_outlined),
          ServerInfoRow(label: 'المدينة', value: serverText(w, 'city'), icon: Icons.location_city_outlined),
          ServerInfoRow(label: 'وقت اعتماد المراجعة', value: registryDate(serverText(w, 'reviewedAt')), icon: Icons.event_available_outlined),
        ])),
        ServerCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (!canEdit)
            const ServerNotice(
              message: 'المسودة مرتبطة بمراجعة قديمة — راجع الإدارة قبل تعديلها (STALE_REVIEW).',
              error: false,
            ),
          registryField(context, contactName,
              label: 'اسم جهة التواصل *', icon: Icons.person_rounded, hint: 'حتى 60 حرفاً', enabled: canEdit && !opRunning),
          const SizedBox(height: 10),
          registryField(context, contactPhone,
              label: 'هاتف التواصل *', icon: Icons.phone_rounded, hint: '4-15 رقماً', keyboard: TextInputType.phone, digits: true, ltr: true, enabled: canEdit && !opRunning),
          const SizedBox(height: 10),
          registryField(context, coverage,
              label: 'وصف التغطية (اختياري)', icon: Icons.map_rounded, maxLines: 3, enabled: canEdit && !opRunning),
          const SizedBox(height: 10),
          registryField(context, hours,
              label: 'ساعات العمل (اختياري)', icon: Icons.schedule_rounded, enabled: canEdit && !opRunning),
          const SizedBox(height: 12),
          ServerPrimaryButton(
            label: 'حفظ المسودة',
            icon: Icons.save_rounded,
            onPressed: canEdit && !opRunning ? saveDraft : null,
          ),
        ])),
      ],
    );
  }

  Widget _readinessTab() {
    if (readinessError != null) {
      return registryFatalView(context, readinessError!, _loadReadiness);
    }
    final r = readiness;
    if (r == null) return registryLoading('جارٍ تحميل الجاهزية…');
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: isWifi ? _wifiReadinessContent(r) : _deliveryReadinessContent(r),
    );
  }

  List<Widget> _blockersCard(Map<String, dynamic> r) {
    final blockers = serverRows(r['blockers']).map((b) => b.toString()).toList();
    final ready = r['configurationReady'] == true;
    return [
      ServerCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(ready ? Icons.check_circle_outline : Icons.block_outlined,
              size: 20, color: ready ? A2Z.okOf(context) : A2Z.warnOf(context)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              ready ? 'التهيئة جاهزة للإرسال' : 'مانعات إتمال الجاهزية',
              style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: A2Z.inkOf(context)),
            ),
          ),
          RegistryChip.ok(context, ready ? 'جاهزة' : 'غير جاهزة'),
        ]),
        if (blockers.isNotEmpty) ...[
          const SizedBox(height: 8),
          for (final b in blockers)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.error_outline_rounded, size: 14, color: A2Z.warnOf(context)),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(registryBlockerLabel(b),
                      style: TextStyle(fontSize: 11.5, color: A2Z.inkSoftOf(context))),
                ),
              ]),
            ),
        ],
      ])),
    ];
  }

  List<Widget> _wifiReadinessContent(Map<String, dynamic> r) {
    final configuration = serverMap(r['configuration']) ?? const <String, dynamic>{};
    final plans = serverRows(configuration['plans']);
    final latest = serverMap(r['latestReview']);
    final submitAvailable = r['submitAvailable'] == true;
    final history = serverRows(r['history']);
    return [
      const ServerSectionHeader(
        title: 'جاهزية شبكة الواي فاي',
        icon: Icons.verified_outlined,
        subtitle: 'لقطة الباقات والمخزون الحالية — تُرسل للمراجعة المستقلة قبل أي نشر أو بيع.',
      ),
      const SizedBox(height: 12),
      ..._blockersCard(r),
      ServerCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        ServerInfoRow(label: 'الشركة', value: serverText(configuration, 'companyName'), icon: Icons.business_outlined),
        ServerInfoRow(label: 'المدينة', value: serverText(configuration, 'city'), icon: Icons.location_city_outlined),
        ServerInfoRow(label: 'توثيق هوية المالك', value: serverText(configuration, 'ownerKycStatus'), icon: Icons.badge_outlined),
        ServerInfoRow(label: 'بصمة التهيئة (configurationHash)', value: _short(serverText(r, 'configurationHash')), icon: Icons.fingerprint_rounded),
        ServerInfoRow(label: 'عدد الباقات', value: '${plans.length}', icon: Icons.wifi_tethering_rounded),
        ServerInfoRow(label: 'اتساق بيانات المخزون', value: configuration['metadataConsistent'] == true ? 'متسقة' : 'غير متسقة', icon: Icons.fact_check_outlined),
      ])),
      if (plans.isNotEmpty)
        ServerCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const ServerSectionHeader(title: 'لقطة الباقات', icon: Icons.view_list_rounded),
          const SizedBox(height: 6),
          for (final p in plans)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(children: [
                Expanded(
                  child: Text('${serverText(p, 'sku')} · ${serverText(p, 'name')}',
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
                ),
                Text('${serverMoney(p['price'])} ${serverText(p, 'currency')}',
                    style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 12.5, color: A2Z.goldDark)),
                const SizedBox(width: 8),
                RegistryChip.off(context, registryPlanStatusLabel(serverText(p, 'status'))),
                const SizedBox(width: 6),
                Text('مخزون: ${serverText(p, 'eligibleStockCount')}',
                    style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context))),
              ]),
            ),
        ])),
      if (latest != null) _reviewCard(latest),
      if (history.length > 1) _historyCard(history),
      ServerCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const ServerSectionHeader(
          title: 'إرسال التهيئة للمراجعة',
          icon: Icons.send_rounded,
          subtitle: 'مرجع مستند داخلي (DOC-…) وبصمة SHA-256 للوثيقة — لا روابط ولا مرفقات عبر الـ API.',
        ),
        const SizedBox(height: 10),
        if (!submitAvailable)
          ServerNotice(
            message: r['configurationApproved'] == true
                ? 'التهيئة الحالية معتمدة — لا حاجة لإرسال جديد.'
                : 'الإرسال غير متاح حتى تُحل المانعات أعلاه أو حتى يُبت في طلب قائم.',
            error: false,
          ),
        registryField(context, evidenceRef,
            label: 'مرجع المستند الداخلي *',
            icon: Icons.folder_open_rounded,
            hint: 'DOC-1234-REF',
            ltr: true,
            enabled: submitAvailable && !opRunning),
        const SizedBox(height: 10),
        registryField(context, evidenceSha,
            label: 'بصمة SHA-256 للمستند *',
            icon: Icons.fingerprint_rounded,
            hint: '64 حرفاً سداسياً',
            ltr: true,
            enabled: submitAvailable && !opRunning),
        const SizedBox(height: 8),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          value: evidenceConfirmed,
          onChanged: submitAvailable && !opRunning
              ? (v) => setState(() => evidenceConfirmed = v == true)
              : null,
          title: const Text('أؤكد مراجعة المستند المُشار إليه وأنه يطابق هذه التهيئة', style: TextStyle(fontSize: 12.5)),
        ),
        const SizedBox(height: 6),
        ServerPrimaryButton(
          label: 'إرسال التهيئة للمراجعة',
          icon: Icons.send_rounded,
          onPressed: submitAvailable && !opRunning && evidenceConfirmed ? submitWifiReadiness : null,
        ),
      ])),
    ];
  }

  List<Widget> _deliveryReadinessContent(Map<String, dynamic> r) {
    final snapshot = serverMap(r['snapshot']) ?? const <String, dynamic>{};
    final zones = serverRows(snapshot['zones']);
    final roster = serverRows(snapshot['roster']);
    final current = serverMap(r['currentReview']);
    final submitAvailable = r['submitAvailable'] == true;
    final history = serverRows(r['history']);
    return [
      const ServerSectionHeader(
        title: 'جاهزية شركة التوصيل',
        icon: Icons.local_shipping_rounded,
        subtitle: 'لقطة المناطق والكباتن المفعّلة — تُرسل للمراجعة قبل أي تشغيل أو تفعيل.',
      ),
      const SizedBox(height: 12),
      ..._blockersCard(r),
      ServerCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        ServerInfoRow(label: 'الشركة', value: serverText(snapshot, 'companyName'), icon: Icons.business_outlined),
        ServerInfoRow(label: 'المكتب', value: serverText(snapshot, 'officeId'), icon: Icons.store_mall_directory_outlined),
        ServerInfoRow(label: 'عملة المكتب', value: serverText(snapshot, 'currency'), icon: Icons.currency_exchange_rounded),
        ServerInfoRow(label: 'أجرة المكتب', value: '${serverMoney(snapshot['officeFee'])} ${serverText(snapshot, 'currency')}', icon: Icons.payments_outlined),
        ServerInfoRow(label: 'مدة التوصيل (دقيقة)', value: '${serverText(snapshot, 'officeEtaMinMinutes')}-${serverText(snapshot, 'officeEtaMaxMinutes')}', icon: Icons.timer_outlined),
        ServerInfoRow(label: 'مناطق مفعّلة في اللقطة', value: '${zones.length}', icon: Icons.map_outlined),
        ServerInfoRow(label: 'كباتن في اللقطة', value: '${roster.length}', icon: Icons.groups_2_outlined),
        ServerInfoRow(label: 'بصمة اللقطة (snapshotHash)', value: _short(serverText(r, 'snapshotHash')), icon: Icons.fingerprint_rounded),
      ])),
      if (zones.isNotEmpty)
        ServerCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const ServerSectionHeader(title: 'مناطق اللقطة', icon: Icons.map_outlined),
          const SizedBox(height: 6),
          for (final z in zones)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Text(
                '${serverText(z, 'zoneCode')} · ${serverText(z, 'city')}${serverText(z, 'subarea').isNotEmpty ? ' — ${serverText(z, 'subarea')}' : ''} · أجرة ${serverMoney(z['fee'])} ${serverText(z, 'currency')}',
                style: const TextStyle(fontSize: 11.5),
              ),
            ),
        ])),
      if (roster.isNotEmpty)
        ServerCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const ServerSectionHeader(title: 'كباتن اللقطة', icon: Icons.groups_2_outlined),
          const SizedBox(height: 6),
          for (final d in roster)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Text(
                'كابتن ${serverText(d, 'staffUserId')}${d['effectiveDraftAvailability'] == true ? ' — متاح حالياً' : ' — غير متاح'}',
                style: const TextStyle(fontSize: 11.5),
              ),
            ),
        ])),
      if (current != null) _reviewCard(current),
      if (history.length > 1) _historyCard(history),
      ServerCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const ServerSectionHeader(
          title: 'إرسال الجاهزية للمراجعة',
          icon: Icons.send_rounded,
          subtitle: 'ترسل لقطة المناطق والكباتن الحالية كما هي — لا تفعيل ولا تشغيل.',
        ),
        const SizedBox(height: 10),
        if (!submitAvailable)
          ServerNotice(
            message: r['configurationApproved'] == true
                ? 'اللقطة الحالية معتمدة — لا حاجة لإرسال جديد.'
                : 'الإرسال غير متاح حتى تُحل المانعات أعلاه أو حتى يُبت في طلب قائم.',
            error: false,
          ),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          value: deliveryConfirmed,
          onChanged: submitAvailable && !opRunning
              ? (v) => setState(() => deliveryConfirmed = v == true)
              : null,
          title: const Text('أؤكد إرسال لقطة الجاهزية الحالية للمراجعة', style: TextStyle(fontSize: 12.5)),
        ),
        const SizedBox(height: 6),
        ServerPrimaryButton(
          label: 'إرسال الجاهزية للمراجعة',
          icon: Icons.send_rounded,
          onPressed: submitAvailable && !opRunning && deliveryConfirmed ? submitDeliveryReadiness : null,
        ),
      ])),
    ];
  }

  Widget _reviewCard(Map<String, dynamic> review) {
    final status = serverText(review, 'status');
    final chip = switch (status) {
      'PENDING' => RegistryChip.warn(context, registryReviewStatusLabel(status)),
      'APPROVED' => RegistryChip.ok(context, registryReviewStatusLabel(status)),
      _ => RegistryChip.off(context, registryReviewStatusLabel(status)),
    };
    return ServerCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        const Icon(Icons.rate_review_outlined, size: 18),
        const SizedBox(width: 6),
        Expanded(
            child: Text('أحدث طلب مراجعة',
                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5))),
        chip,
      ]),
      ServerInfoRow(label: 'الرقم التسلسلي', value: serverText(review, 'sequence'), icon: Icons.tag_rounded),
      ServerInfoRow(label: 'معرّف الطلب', value: _short(serverText(review, 'id')), icon: Icons.badge_outlined),
      ServerInfoRow(label: 'مرجع المستند', value: serverText(review, 'evidenceRef'), icon: Icons.folder_open_rounded),
      ServerInfoRow(label: 'أُرسل', value: registryDate(serverText(review, 'submittedAt')), icon: Icons.schedule),
      if (serverText(review, 'reviewedAt').isNotEmpty)
        ServerInfoRow(label: 'البت', value: registryDate(serverText(review, 'reviewedAt')), icon: Icons.event_available_outlined),
      ServerInfoRow(label: 'حالية؟', value: review['current'] == true ? 'نعم — مطابقة للتهيئة الحالية' : 'لا — تهيئة أحدث موجودة', icon: Icons.sync_rounded),
      if (serverText(review, 'reviewNote').isNotEmpty)
        ServerNotice(message: 'ملاحظة الإدارة: ${serverText(review, 'reviewNote')}', error: false),
    ]));
  }

  Widget _historyCard(List<Map<String, dynamic>> history) {
    return ServerCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const ServerSectionHeader(title: 'سجل طلبات المراجعة السابقة', icon: Icons.history_rounded),
      const SizedBox(height: 6),
      for (final review in history.skip(1).take(10))
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(children: [
            Text('#${serverText(review, 'sequence')}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 11.5)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '${registryReviewStatusLabel(serverText(review, 'status'))} · ${registryDate(serverText(review, 'submittedAt'))}',
                style: TextStyle(fontSize: 11.5, color: A2Z.inkSoftOf(context)),
              ),
            ),
          ]),
        ),
    ]));
  }

  String _short(String value, [int n = 10]) =>
      value.length > n ? '${value.substring(0, n)}…' : (value.isEmpty ? '—' : value);

  @override
  Widget build(BuildContext context) {
    return ServerPage(
      title: 'إعداد مساحة العمل',
      actions: [
        IconButton(
          tooltip: 'تحديث',
          onPressed: opRunning ? null : load,
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
      body: RegistrySessionGate(
        screenTitle: 'إعداد مساحة العمل',
        child: loading
            ? registryLoading()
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
                            child: DefaultTabController(
                              length: 2,
                              child: Column(children: [
                                TabBar(
                                  tabs: [
                                    Tab(text: 'مسودة المساحة', icon: const Icon(Icons.tune_rounded, size: 18)),
                                    Tab(
                                        text: isWifi ? 'جاهزية الشبكة' : 'جاهزية التوصيل',
                                        icon: const Icon(Icons.verified_outlined, size: 18)),
                                  ],
                                ),
                                Expanded(
                                  child: TabBarView(
                                    children: [_draftTab(), _readinessTab()],
                                  ),
                                ),
                              ]),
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
