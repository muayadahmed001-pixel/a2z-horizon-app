// ============================================================
// A2Z HORIZON — تهيئة وتجهيز وصلاحيات شبكة الواي فاي
// تبويب 1: حساب التسوية (wifi-fulfillment + wifi-fulfillment-propose)
// تبويب 2: جاهزية الشراء (wifi-checkout-readiness لكل باقة)
// تبويب 3: صلاحية البيع المستوردة (wifi-imported-sale-authority
//          + wifi-imported-sale-authority-submit)
// ============================================================
import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../data/api/registry_api.dart';
import '../common/server_ui_kit.dart';
import 'registry_widgets.dart';

class WifiCatalogView extends StatefulWidget {
  const WifiCatalogView({super.key, required this.registrationId});

  final String registrationId;

  @override
  State<WifiCatalogView> createState() => _WifiCatalogViewState();
}

class _WifiCatalogViewState extends State<WifiCatalogView>
    with RegistryOpsMixin<WifiCatalogView> {
  bool loading = true;
  String? error;
  Map<String, dynamic>? fulfillment;
  String? fulfillmentError;
  List<Map<String, dynamic>> catalogPlans = [];
  String? catalogReviewedAt;

  // تبويب جاهزية الشراء
  String? checkoutPlanId;
  bool checkoutLoading = false;
  String? checkoutError;
  Map<String, dynamic>? checkout;

  // تبويب صلاحية البيع
  String? authorityPlanId;
  bool authorityLoading = false;
  String? authorityError;
  Map<String, dynamic>? authority;
  DateTime? validUntil;
  String? selectedCandidateHash;
  final termsSha = TextEditingController();
  final salesSha = TextEditingController();
  final settlementPolicySha = TextEditingController();
  final refundPolicySha = TextEditingController();
  bool authorityConfirmed = false;
  bool proposeConfirmed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) load();
    });
  }

  @override
  void dispose() {
    termsSha.dispose();
    salesSha.dispose();
    settlementPolicySha.dispose();
    refundPolicySha.dispose();
    disposeOperations();
    super.dispose();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final f = await RegistryApi.wifiFulfillment(widget.registrationId);
      final c = await RegistryApi.wifiCatalog(widget.registrationId);
      if (!mounted) return;
      setState(() {
        fulfillment = f;
        catalogPlans = serverRows(c['plans']);
        catalogReviewedAt = serverText(c, 'reviewedAt');
        checkoutPlanId = _firstPlanId();
        authorityPlanId = _firstPlanId();
        loading = false;
      });
      await _loadCheckout();
      await _loadAuthority();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        error = e.toString();
        loading = false;
      });
    }
  }

  String? _firstPlanId() =>
      catalogPlans.isEmpty ? null : serverText(catalogPlans.first, 'id');

  Future<void> _loadFulfillmentOnly() async {
    try {
      final f = await RegistryApi.wifiFulfillment(widget.registrationId);
      if (!mounted) return;
      setState(() {
        fulfillment = f;
        fulfillmentError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => fulfillmentError = e.toString());
    }
  }

  Future<void> _loadCheckout() async {
    final planId = checkoutPlanId;
    if (planId == null) return;
    setState(() {
      checkoutLoading = true;
      checkoutError = null;
    });
    try {
      final res = await RegistryApi.wifiCheckoutReadiness(widget.registrationId, planId);
      if (!mounted) return;
      setState(() {
        checkout = res;
        checkoutLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        checkout = null;
        checkoutError = e.toString();
        checkoutLoading = false;
      });
    }
  }

  Future<void> _loadAuthority() async {
    final planId = authorityPlanId;
    if (planId == null) return;
    setState(() {
      authorityLoading = true;
      authorityError = null;
    });
    try {
      final res = await RegistryApi.wifiSaleAuthority(widget.registrationId, planId);
      if (!mounted) return;
      setState(() {
        authority = res;
        authorityLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        authority = null;
        authorityError = e.toString();
        authorityLoading = false;
      });
    }
  }

  Future<void> proposeSettlement() async {
    final f = fulfillment;
    if (f == null) return;
    if (!proposeConfirmed) {
      showError('أكّد تقديم حساب التسوية للتحقق المستقل قبل الإرسال');
      return;
    }
    final binding = serverMap(f['readinessBinding']);
    final candidates = serverRows(f['candidates']);
    if (binding == null || candidates.isEmpty) return;
    final candidate = candidates.firstWhere(
      (c) => serverText(c, 'settlementScopeHash') == selectedCandidateHash,
      orElse: () => candidates.first,
    );
    final scope = serverMap(candidate['scope']) ?? const <String, dynamic>{};
    final res = await runPost(
      'تقديم حساب تسوية التجهيز',
      (key) => RegistryApi.wifiFulfillmentPropose(
        key: key,
        registrationId: widget.registrationId,
        registrationReviewedAt: serverText(f, 'registrationReviewedAt'),
        readinessReviewId: serverText(binding, 'readinessReviewId'),
        configurationHash: serverText(binding, 'configurationHash'),
        readinessSnapshotHash: serverText(binding, 'readinessSnapshotHash'),
        settlementWalletId: serverText(scope, 'walletId'),
        settlementPocketId: serverText(scope, 'pocketId'),
        settlementScopeHash: serverText(candidate, 'settlementScopeHash'),
        expectedPreviousCheckId: _latestCheckId(f),
      ),
      statusPath: registryAction('wifi-fulfillment-operation-status'),
    );
    if (res != null) {
      setState(() => proposeConfirmed = false);
      await _loadFulfillmentOnly();
    }
  }

  String? _latestCheckId(Map<String, dynamic> f) {
    final check = serverMap(f['latestCheck']);
    return check == null ? null : serverText(check, 'id');
  }

  Future<void> pickValidUntil() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: now.add(const Duration(days: 30)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 90)),
      helpText: 'صلاحية طلب صلاحية البيع (حتى 90 يوماً)',
    );
    if (picked == null) return;
    setState(() {
      validUntil = DateTime.utc(picked.year, picked.month, picked.day, 23, 59, 59, 999);
    });
  }

  Future<void> submitAuthority() async {
    final a = authority;
    if (a == null) return;
    if (!authorityConfirmed) {
      showError('أكّد اطلاعك على سياسات البيع قبل تقديم طلب الصلاحية');
      return;
    }
    final until = validUntil;
    if (until == null) {
      showError('اختر تاريخ انتهاء صلاحية طلب الصلاحية');
      return;
    }
    final hashes = [
      termsSha.text.trim(),
      salesSha.text.trim(),
      settlementPolicySha.text.trim(),
      refundPolicySha.text.trim(),
    ];
    if (hashes.any((h) => !RegExp(r'^[a-f0-9]{64}$').hasMatch(h))) {
      showError('كل بصمة سياسة (SHA-256) يجب أن تكون 64 حرفاً سداسياً صغيراً');
      return;
    }
    final latest = serverMap(a['latest']);
    final res = await runPost(
      'طلب صلاحية بيع مستوردة',
      (key) => RegistryApi.wifiSaleAuthoritySubmit(
        key: key,
        registrationId: widget.registrationId,
        planId: authorityPlanId!,
        scopeHash: serverText(a, 'scopeHash'),
        expectedPreviousAuthorityId: latest == null ? null : serverText(latest, 'authorityId'),
        validUntil: until.toIso8601String(),
        termsSha256: hashes[0],
        salesRightsSha256: hashes[1],
        settlementPolicySha256: hashes[2],
        refundPolicySha256: hashes[3],
      ),
    );
    if (res != null) {
      setState(() => authorityConfirmed = false);
      await _loadAuthority();
    }
  }

  // ================= تبويب حساب التسوية =================
  Widget _fulfillmentTab() {
    if (fulfillmentError != null) {
      return registryFatalView(context, fulfillmentError!, _loadFulfillmentOnly);
    }
    final f = fulfillment;
    if (f == null) return registryLoading('جارٍ تحميل حساب التسوية…');
    final blockers = serverRows(f['blockers']).map((b) => b.toString()).toList();
    final candidates = serverRows(f['candidates']);
    final latestCheck = serverMap(f['latestCheck']);
    final binding = serverMap(f['readinessBinding']);
    final evidence = serverMap(f['readinessEvidence']);
    final proposeAvailable = f['proposeAvailable'] == true;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        const ServerSectionHeader(
          title: 'تجهيز التسوية (wifi-fulfillment)',
          icon: Icons.account_balance_outlined,
          subtitle: 'تقديم حساب تسوية التاجر لتحقق الإدارة من المخزون المشفّر — لا تشغيل ولا بيع هنا.',
        ),
        const SizedBox(height: 12),
        ServerCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.account_balance_wallet_outlined, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text('الحالة', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
            ),
            RegistryChip.off(
                context, f['qualificationCurrent'] == true ? 'مؤهّل حالياً' : 'غير مؤهّل'),
          ]),
          const SizedBox(height: 8),
          ServerInfoRow(label: 'عملة التسوية', value: serverText(f, 'currency').isEmpty ? '— تتطلب عملة واحدة للباقات المفعّلة' : serverText(f, 'currency'), icon: Icons.currency_exchange_rounded),
          ServerInfoRow(label: 'اعتماد الجاهزية الحالي', value: binding == null ? 'لا يوجد اعتماد جاهزية حالي' : 'ربط بمراجعة ${serverText(binding, 'readinessReviewId')}', icon: Icons.verified_outlined),
          if (evidence != null)
            ServerInfoRow(label: 'مستند الجاهزية', value: serverText(evidence, 'ref'), icon: Icons.folder_open_rounded),
        ])),
        if (blockers.isNotEmpty)
          ServerCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const ServerSectionHeader(title: 'مانعات التجهيز', icon: Icons.block_outlined),
            const SizedBox(height: 6),
            for (final b in blockers)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(Icons.error_outline_rounded, size: 14, color: A2Z.warnOf(context)),
                  const SizedBox(width: 6),
                  Expanded(
                      child: Text(registryBlockerLabel(b),
                          style: TextStyle(fontSize: 11.5, color: A2Z.inkSoftOf(context)))),
                ]),
              ),
          ])),
        if (candidates.isNotEmpty)
          ServerCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const ServerSectionHeader(title: 'حسابات التسوية المرشحة', icon: Icons.store_mall_directory_outlined),
            const SizedBox(height: 6),
            if (candidates.length > 1)
              registrySelect(
                context,
                'حساب التسوية المُقدَّم',
                selectedCandidateHash ?? serverText(candidates.first, 'settlementScopeHash'),
                {
                  for (final cand in candidates)
                    serverText(cand, 'settlementScopeHash'):
                        serverMap(cand['scope'])?['merchantName']?.toString() ?? 'حساب تاجر',
                },
                opRunning
                    ? null
                    : (v) => setState(() => selectedCandidateHash = v),
                Icons.account_balance_outlined,
              ),
            for (final cand in candidates)
              ServerInfoRow(
                  label: serverMap(cand['scope'])?['merchantName']?.toString() ?? 'حساب تاجر',
                  value:
                      '${serverText(serverMap(cand['scope']) ?? const {}, 'currency')} · محفظة ${_shortId(serverText(serverMap(cand['scope']) ?? const {}, 'walletId'))}',
                  icon: Icons.account_balance_outlined),
          ])),
        if (latestCheck != null) _latestCheckCard(latestCheck),
        ServerCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const ServerSectionHeader(
            title: 'تقديم حساب التسوية للتحقق',
            icon: Icons.send_rounded,
            subtitle: 'يُرسل الحساب المرشح الأول المطابق للإدارة للتحقق المستقل من المخزون المشفّر.',
          ),
          const SizedBox(height: 10),
          if (!proposeAvailable)
            ServerNotice(
              message: candidates.isEmpty
                  ? 'لا يوجد حساب تاجر مطابق — يتطلب اعتماد جاهزية + عملة واحدة + حساب تاجر بنفس الاسم والعملة.'
                  : 'التقديم غير متاح الآن — راجع المانعات أعلاه.',
              error: false,
            ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: proposeConfirmed,
            onChanged: proposeAvailable && !opRunning
                ? (v) => setState(() => proposeConfirmed = v == true)
                : null,
            title: const Text('أؤكد تقديم حساب التسوية الأول المطابق للتحقق المستقل', style: TextStyle(fontSize: 12.5)),
          ),
          const SizedBox(height: 6),
          ServerPrimaryButton(
            label: 'تقديم حساب التسوية',
            icon: Icons.send_rounded,
            onPressed: proposeAvailable && !opRunning && proposeConfirmed ? proposeSettlement : null,
          ),
        ])),
      ],
    );
  }

  Widget _latestCheckCard(Map<String, dynamic> check) {
    final status = serverText(check, 'status');
    final scope = serverMap(check['settlementScope']) ?? const <String, dynamic>{};
    return ServerCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        const Icon(Icons.fact_check_outlined, size: 18),
        const SizedBox(width: 6),
        Expanded(child: Text('أحدث حساب مُقدَّم', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5))),
        RegistryChip.off(context, registryCheckStatusLabel(status)),
      ]),
      ServerInfoRow(label: 'التسلسل', value: serverText(check, 'sequence'), icon: Icons.tag_rounded),
      ServerInfoRow(label: 'حساب التاجر', value: serverText(scope, 'merchantName'), icon: Icons.store_mall_directory_outlined),
      ServerInfoRow(label: 'العملة', value: serverText(scope, 'currency'), icon: Icons.currency_exchange_rounded),
      ServerInfoRow(label: 'نوع المحفظة', value: serverText(scope, 'walletType'), icon: Icons.account_balance_outlined),
      ServerInfoRow(label: 'أُرسل', value: registryDate(serverText(check, 'submittedAt')), icon: Icons.schedule),
      if (serverText(check, 'verifiedAt').isNotEmpty)
        ServerInfoRow(label: 'تم التحقق', value: registryDate(serverText(check, 'verifiedAt')), icon: Icons.verified_outlined),
      if (check['verifiedEligibleTokenCount'] != null)
        ServerInfoRow(label: 'بطاقات مؤهلة موثّقة', value: serverText(check, 'verifiedEligibleTokenCount'), icon: Icons.credit_card_rounded),
      if (serverText(check, 'sealedEnvelopeDigest').isNotEmpty)
        ServerInfoRow(label: 'بصمة المظروف المشفّر', value: _shortId(serverText(check, 'sealedEnvelopeDigest'), 12), icon: Icons.enhanced_encryption_outlined),
    ]));
  }

  // ================= تبويب جاهزية الشراء =================
  Widget _checkoutTab() {
    if (catalogPlans.isEmpty) {
      return const Center(
        child: ServerEmpty(
          title: 'لا توجد باقات',
          sub: 'أنشئ باقة أولاً من شاشة «باقات الشبكة».',
          icon: Icons.wifi_tethering_rounded,
        ),
      );
    }
    final body = checkoutLoading
        ? registryLoading('جارٍ فحص جاهزية الشراء…')
        : checkoutError != null
            ? registryFatalView(context, checkoutError!, _loadCheckout)
            : _checkoutBody();
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: registrySelect(
          context,
          'الباقة المفحوصة',
          checkoutPlanId,
          {
            for (final p in catalogPlans)
              serverText(p, 'id'): '${serverText(p, 'sku')} · ${serverText(p, 'name')}'
          },
          opLoading ? null : (v) => setState(() { checkoutPlanId = v; _loadCheckout(); }),
          Icons.wifi_tethering_rounded,
        ),
      ),
      Expanded(child: body),
    ]);
  }

  Widget _checkoutBody() {
    final c = checkout;
    if (c == null) return registryLoading();
    final plan = serverMap(c['plan']) ?? const <String, dynamic>{};
    final ledger = serverMap(c['ledgerEvidence']) ?? const <String, dynamic>{};
    final reservation = serverMap(c['reservationEvidence']) ?? const <String, dynamic>{};
    final blockers = serverRows(c['blockers']).map((b) => b.toString()).toList();
    final localOk = c['localEvidenceCurrent'] == true;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        ServerCard(
          borderColor: localOk
              ? A2Z.okOf(context).withValues(alpha: 0.4)
              : A2Z.warnOf(context).withValues(alpha: 0.4),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(localOk ? Icons.check_circle_outline : Icons.hourglass_top_rounded,
                  size: 20, color: localOk ? A2Z.okOf(context) : A2Z.warnOf(context)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(localOk ? 'الدليل المحلي سليم حالياً' : 'الدليل المحلي غير مكتمل',
                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
              ),
              RegistryChip.off(context, c['systemRunning'] == true ? 'النظام يعمل' : 'النظام متوقف'),
            ]),
            const SizedBox(height: 8),
            ServerInfoRow(label: 'الباقة', value: serverText(plan, 'id'), icon: Icons.wifi_tethering_rounded),
            ServerInfoRow(label: 'مراجعة الباقة', value: serverText(plan, 'revision'), icon: Icons.tag_rounded),
            ServerInfoRow(label: 'السعر', value: '${serverMoney(plan['price'])} ${serverText(plan, 'currency')}', icon: Icons.payments_outlined),
            ServerInfoRow(label: 'السعر/الباقة حاليان؟', value: plan['current'] == true ? 'نعم' : 'لا', icon: Icons.sync_rounded),
            ServerInfoRow(label: 'مخزون البيانات الوصفية', value: serverText(plan, 'metadataEligibleStockCount'), icon: Icons.inventory_2_outlined),
            ServerInfoRow(label: 'مخزون مؤهّل موثّق', value: plan['qualifiedPreparedStockCount']?.toString() ?? '—', icon: Icons.verified_outlined),
            ServerInfoRow(label: 'بصمة التهيئة', value: _shortId(serverText(c, 'configurationHash')), icon: Icons.fingerprint_rounded),
            ServerInfoRow(label: 'معرّف تحقق التجهيز', value: _shortId(serverText(c, 'fulfillmentCheckId')), icon: Icons.fact_check_outlined),
          ]),
        ),
        ServerCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const ServerSectionHeader(title: 'أدلة التسوية المحاسبية', icon: Icons.account_balance_outlined),
          const SizedBox(height: 6),
          ServerInfoRow(label: 'حالة الدفتر', value: serverText(ledger, 'status'), icon: Icons.menu_book_outlined),
          ServerInfoRow(label: 'أبعاد الجيب سليمة', value: ledger['cashDimensionsValid'] == true ? 'نعم' : 'لا', icon: Icons.check_circle_outline),
          ServerInfoRow(label: 'التزامات مطابقة للرصيد', value: ledger['liabilityMatches'] == true ? 'نعم' : 'لا', icon: Icons.balance_outlined),
          ServerInfoRow(label: 'لا حجوزات معلقة', value: ledger['reservedBalanceZero'] == true ? 'نعم' : 'لا', icon: Icons.lock_open_outlined),
          ServerInfoRow(label: 'قيود مرصودة (scopedLineCount)', value: ledger['scopedLineCount']?.toString() ?? '—', icon: Icons.receipt_long_outlined),
          const Divider(height: 16),
          ServerInfoRow(label: 'أدلة الحجز — الحالة', value: serverText(reservation, 'status'), icon: Icons.shield_outlined),
        ])),
        if (blockers.isNotEmpty)
          ServerCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const ServerSectionHeader(title: 'مانعات التنفيذ (قراءة فقط)', icon: Icons.block_outlined),
            const SizedBox(height: 6),
            for (final b in blockers)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(Icons.error_outline_rounded, size: 14, color: A2Z.warnOf(context)),
                  const SizedBox(width: 6),
                  Expanded(child: Text(registryBlockerLabel(b), style: TextStyle(fontSize: 11.5, color: A2Z.inkSoftOf(context)))),
                ]),
              ),
          ])),
        const ServerNotice(
          message: 'هذا الفحص للاستطلاع فقط: لا يُنفَّذ شراء ولا يُحجز مخزون ولا يُكشف بيانات بطاقة عبر هذا الإجراء.',
          error: false,
        ),
      ],
    );
  }

  // ================= تبويب صلاحية البيع =================
  Widget _authorityTab() {
    if (catalogPlans.isEmpty) {
      return const Center(
        child: ServerEmpty(
          title: 'لا توجد باقات',
          sub: 'أنشئ باقة أولاً من شاشة «باقات الشبكة».',
          icon: Icons.wifi_tethering_rounded,
        ),
      );
    }
    final body = authorityLoading
        ? registryLoading('جارٍ قراءة صلاحية البيع…')
        : authorityError != null
            ? registryFatalView(context, authorityError!, _loadAuthority)
            : _authorityBody();
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: registrySelect(
          context,
          'باقة الصلاحية',
          authorityPlanId,
          {
            for (final p in catalogPlans)
              serverText(p, 'id'): '${serverText(p, 'sku')} · ${serverText(p, 'name')}'
          },
          opLoading ? null : (v) => setState(() { authorityPlanId = v; _loadAuthority(); }),
          Icons.wifi_tethering_rounded,
        ),
      ),
      Expanded(child: body),
    ]);
  }

  Widget _authorityBody() {
    final a = authority;
    if (a == null) return registryLoading();
    final scope = serverMap(a['scope']) ?? const <String, dynamic>{};
    final latest = serverMap(a['latest']);
    final current = a['authorityCurrent'] == true;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        ServerCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.gavel_rounded, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text('نطاق الصلاحية الحالي', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
            ),
            RegistryChip.off(context, current ? 'معتمدة حالياً' : 'غير معتمدة'),
          ]),
          const SizedBox(height: 8),
          ServerInfoRow(label: 'مراجعة الباقة', value: serverText(scope, 'planRevision'), icon: Icons.tag_rounded),
          ServerInfoRow(label: 'السعر المخطط', value: '${serverMoney(scope['price'])} ${serverText(scope, 'currency')}', icon: Icons.payments_outlined),
          ServerInfoRow(label: 'بلد المالك', value: serverText(scope, 'countryCode'), icon: Icons.public_outlined),
          ServerInfoRow(label: 'محفظة التسوية', value: _shortId(serverText(scope, 'settlementWalletId')), icon: Icons.account_balance_outlined),
          ServerInfoRow(label: 'جيب التسوية', value: _shortId(serverText(scope, 'settlementPocketId')), icon: Icons.savings_outlined),
          ServerInfoRow(label: 'معرّف تحقق التجهيز', value: _shortId(serverText(scope, 'fulfillmentCheckId')), icon: Icons.fact_check_outlined),
          ServerInfoRow(label: 'بصمة النطاق (scopeHash)', value: _shortId(serverText(a, 'scopeHash')), icon: Icons.fingerprint_rounded),
        ])),
        if (latest != null) _latestAuthorityCard(latest),
        ServerCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const ServerSectionHeader(
            title: 'طلب صلاحية بيع جديدة',
            icon: Icons.add_moderator_outlined,
            subtitle: 'يُرسل للإدارة مع بصمات سياسات البيع الأربع (SHA-256) — الاعتماد للإدارة فقط.',
          ),
          const SizedBox(height: 10),
          InkWell(
            onTap: opRunning ? null : pickValidUntil,
            child: InputDecorator(
              decoration: InputDecoration(
                labelText: 'تاريخ انتهاء الصلاحية (حتى 90 يوماً) *',
                prefixIcon: const Icon(Icons.event_outlined),
                filled: true,
                fillColor: A2Z.softBgOf(context),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
              ),
              child: Text(
                validUntil == null
                    ? 'اختر التاريخ'
                    : '${validUntil!.year}-${validUntil!.month.toString().padLeft(2, '0')}-${validUntil!.day.toString().padLeft(2, '0')} (نهاية اليوم UTC)',
                style: TextStyle(fontSize: 13, color: A2Z.inkOf(context)),
              ),
            ),
          ),
          const SizedBox(height: 10),
          registryField(context, termsSha,
              label: 'بصمة الشروط (termsSha256) *', icon: Icons.description_outlined, ltr: true, enabled: !opRunning),
          const SizedBox(height: 10),
          registryField(context, salesSha,
              label: 'بصمة حقوق البيع (salesRightsSha256) *', icon: Icons.sell_outlined, ltr: true, enabled: !opRunning),
          const SizedBox(height: 10),
          registryField(context, settlementPolicySha,
              label: 'بصمة سياسة التسوية (settlementPolicySha256) *', icon: Icons.account_balance_outlined, ltr: true, enabled: !opRunning),
          const SizedBox(height: 10),
          registryField(context, refundPolicySha,
              label: 'بصمة سياسة الاسترداد (refundPolicySha256) *', icon: Icons.replay_outlined, ltr: true, enabled: !opRunning),
          const SizedBox(height: 8),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: authorityConfirmed,
            onChanged: opRunning ? null : (v) => setState(() => authorityConfirmed = v == true),
            title: const Text('أؤكد اطلاعي على السياسات المُشار إليها بمبصماتها', style: TextStyle(fontSize: 12.5)),
          ),
          const SizedBox(height: 6),
          ServerPrimaryButton(
            label: 'إرسال طلب الصلاحية',
            icon: Icons.send_rounded,
            onPressed: !opRunning && authorityConfirmed && validUntil != null ? submitAuthority : null,
          ),
        ])),
      ],
    );
  }

  Widget _latestAuthorityCard(Map<String, dynamic> receipt) {
    final status = serverText(receipt, 'status');
    final policies = serverMap(receipt['policies']) ?? const <String, dynamic>{};
    final chip = switch (status) {
      'APPROVED' => RegistryChip.ok(context, 'معتمدة'),
      _ => RegistryChip.warn(context, 'قيد اعتماد الإدارة'),
    };
    return ServerCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        const Icon(Icons.workspace_premium_outlined, size: 18),
        const SizedBox(width: 6),
        Expanded(child: Text('أحدث طلب صلاحية', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5))),
        chip,
      ]),
      ServerInfoRow(label: 'التسلسل', value: serverText(receipt, 'sequence'), icon: Icons.tag_rounded),
      ServerInfoRow(label: 'معرّف الصلاحية', value: _shortId(serverText(receipt, 'authorityId')), icon: Icons.badge_outlined),
      ServerInfoRow(label: 'أُرسل', value: registryDate(serverText(receipt, 'submittedAt')), icon: Icons.schedule),
      if (serverText(receipt, 'approvedAt').isNotEmpty)
        ServerInfoRow(label: 'اعتُمد', value: registryDate(serverText(receipt, 'approvedAt')), icon: Icons.verified_outlined),
      ServerInfoRow(label: 'صالحة حتى', value: registryDate(serverText(receipt, 'validUntil')), icon: Icons.event_available_outlined),
      if (serverText(policies, 'termsSha256').isNotEmpty)
        ServerInfoRow(label: 'بصمة الشروط', value: _shortId(serverText(policies, 'termsSha256')), icon: Icons.description_outlined),
      if (serverText(policies, 'salesRightsSha256').isNotEmpty)
        ServerInfoRow(label: 'بصمة حقوق البيع', value: _shortId(serverText(policies, 'salesRightsSha256')), icon: Icons.sell_outlined),
      if (serverText(policies, 'settlementPolicySha256').isNotEmpty)
        ServerInfoRow(label: 'بصمة سياسة التسوية', value: _shortId(serverText(policies, 'settlementPolicySha256')), icon: Icons.account_balance_outlined),
      if (serverText(policies, 'refundPolicySha256').isNotEmpty)
        ServerInfoRow(label: 'بصمة سياسة الاسترداد', value: _shortId(serverText(policies, 'refundPolicySha256')), icon: Icons.replay_outlined),
    ]));
  }

  String _shortId(String value, [int n = 8]) =>
      value.isEmpty ? '—' : (value.length > n ? '${value.substring(0, n)}…' : value);

  bool get opLoading => opRunning || checkoutLoading || authorityLoading;

  @override
  Widget build(BuildContext context) {
    return ServerPage(
      title: 'التهيئة والتجهيز',
      actions: [
        IconButton(
          tooltip: 'تحديث',
          onPressed: opRunning ? null : load,
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
      body: RegistrySessionGate(
        screenTitle: 'التهيئة والتجهيز',
        child: loading
            ? registryLoading('جارٍ تحميل التهيئة…')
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
                              length: 3,
                              child: Column(children: [
                                const TabBar(
                                  tabs: [
                                    Tab(text: 'تجهيز التسوية', icon: Icon(Icons.account_balance_outlined, size: 18)),
                                    Tab(text: 'جاهزية الشراء', icon: Icon(Icons.price_check_outlined, size: 18)),
                                    Tab(text: 'صلاحية البيع', icon: Icon(Icons.workspace_premium_outlined, size: 18)),
                                  ],
                                ),
                                Expanded(
                                  child: TabBarView(
                                    children: [
                                      _fulfillmentTab(),
                                      _checkoutTab(),
                                      _authorityTab(),
                                    ],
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
