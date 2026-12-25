// ============================================================
// A2Z HORIZON — مخزون بطاقات شبكة الواي فاي
// ملخص المخزون (wifi-stock) + دفعات الباقة (wifi-stock-batches)
// + تفاصيل دفعة (wifi-stock-batch) + تجهيز دفعة (wifi-stock-import)
// + إلغاء دفعة (wifi-stock-revoke). البطاقات تُشفّر في الخادم ولا
// تُعرض أبداً — ندخلها مرة واحدة عند التجهيز فقط.
// ============================================================
import 'package:flutter/material.dart';

import '../../core/network/api_client.dart';
import '../../core/theme.dart';
import '../../data/api/registry_api.dart';
import '../common/server_ui_kit.dart';
import 'registry_widgets.dart';

class WifiStockView extends StatefulWidget {
  const WifiStockView({super.key, required this.registrationId});

  final String registrationId;

  @override
  State<WifiStockView> createState() => _WifiStockViewState();
}

class _WifiStockViewState extends State<WifiStockView>
    with RegistryOpsMixin<WifiStockView> {
  bool loading = true;
  String? error;
  Map<String, dynamic>? stock; // wifi-stock response
  String? selectedPlanId;
  bool loadingBatches = false;
  String? batchesError;
  Map<String, dynamic>? batchesRes; // wifi-stock-batches response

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

  List<Map<String, dynamic>> get stockPlans =>
      serverRows(stock?['plans']);

  Map<String, dynamic>? get selectedStockPlan {
    final rows = stockPlans;
    if (rows.isEmpty) return null;
    if (selectedPlanId == null) return rows.first;
    for (final p in rows) {
      if (p['id'] == selectedPlanId) return p;
    }
    return rows.first;
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final res = await RegistryApi.wifiStock(widget.registrationId);
      if (!mounted) return;
      setState(() {
        stock = res;
        loading = false;
      });
      final plan = selectedStockPlan;
      if (plan != null) await _loadBatches(serverText(plan, 'id'));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        error = e.toString();
        loading = false;
      });
    }
  }

  Future<void> _loadBatches(String planId) async {
    setState(() {
      loadingBatches = true;
      batchesError = null;
      selectedPlanId = planId;
    });
    try {
      final res = await RegistryApi.wifiStockBatches(widget.registrationId, planId);
      if (!mounted) return;
      setState(() {
        batchesRes = res;
        loadingBatches = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        batchesRes = null;
        batchesError = e.toString();
        loadingBatches = false;
      });
    }
  }

  Future<void> refreshAll() async {
    await load();
  }

  Future<void> importBatch() async {
    final plan = serverMap(batchesRes?['plan']) ?? selectedStockPlan;
    if (plan == null) return;
    final clientBatchId = TextEditingController(text: ApiClient.generateIdempotencyKey());
    final tokensText = TextEditingController();
    var mode = 'CODE';
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, sheetSet) => SafeArea(
          child: Container(
            constraints: BoxConstraints(
                maxHeight: MediaQuery.of(sheetCtx).size.height * 0.9),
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
                      title: 'تجهيز دفعة بطاقات',
                      icon: Icons.inventory_2_outlined,
                      subtitle: 'البطاقات تُشفّر فوراً في الخادم ولا تُخزّن ولا تُعرض مرة أخرى — أدخلها بدقة.',
                    ),
                    const SizedBox(height: 12),
                    ServerInfoRow(
                        label: 'الباقة',
                        value: '${serverText(plan, 'sku')} · ${serverText(plan, 'name')}',
                        icon: Icons.wifi_tethering_rounded),
                    const SizedBox(height: 10),
                    registryField(sheetCtx, clientBatchId,
                        label: 'معرّف الدفعة من العميل *',
                        icon: Icons.link_rounded,
                        hint: '8-128 حرفاً إنجليزياً/رقماً/شرطة',
                        ltr: true),
                    const SizedBox(height: 10),
                    registrySelect(sheetCtx, 'نوع البطاقات', mode, const {
                      'CODE': 'كود بطاقة (CODE)',
                      'USERNAME_PASSWORD': 'اسم مستخدم وكلمة مرور',
                    }, (v) => sheetSet(() => mode = v!), Icons.credit_card_rounded),
                    const SizedBox(height: 10),
                    TextField(
                      controller: tokensText,
                      maxLines: 8,
                      minLines: 4,
                      style: TextStyle(fontSize: 12.5, color: A2Z.inkOf(context)),
                      decoration: InputDecoration(
                        labelText: 'البطاقات — سطر لكل بطاقة (1 إلى 100)',
                        hintText: mode == 'CODE'
                            ? 'WIFI-CARD-001\nWIFI-CARD-002'
                            : 'user1|pass1\nuser2|pass2',
                        prefixIcon: Icon(Icons.receipt_long_outlined),
                        filled: true,
                        fillColor: A2Z.softBgOf(context),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      mode == 'CODE'
                          ? 'كل سطر = كود بطاقة واحدة (حروف إنجليزية/أرقام/رموز بلا فراغات).'
                          : 'كل سطر = اسم المستخدم ثم | ثم كلمة المرور — تُقسم عند أول | فقط.',
                      style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context)),
                    ),
                    const SizedBox(height: 8),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(A2ZRadius.md)),
                      ),
                      onPressed: () => Navigator.pop(sheetCtx, true),
                      icon: const Icon(Icons.lock_rounded, size: 18),
                      label: const Text('تجهيز الدفعة وتشفيرها', style: TextStyle(fontWeight: FontWeight.w900)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final batchIdValue = clientBatchId.text.trim();
    final tokensValue = tokensText.text;
    clientBatchId.dispose();
    tokensText.dispose();
    if (ok != true) return;

    if (!RegExp(r'^[A-Za-z0-9_-]{8,128}$').hasMatch(batchIdValue)) {
      showError('معرّف الدفعة يجب أن يكون 8-128 حرفاً إنجليزياً/رقماً/شرطة سفلية');
      return;
    }
    final printable = RegExp(r'^[!-~]{1,128}$');
    final tokens = <Map<String, dynamic>>[];
    final lines = tokensValue
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    if (lines.isEmpty || lines.length > 100) {
      showError('الدفعة تقبل من بطاقة واحدة إلى 100 بطاقة');
      return;
    }
    for (final line in lines) {
      if (mode == 'CODE') {
        if (!printable.hasMatch(line)) {
          showError('كل سطر يجب أن يكون بطاقة صالحة (حروف إنجليزية/أرقام/رموز بلا فراغات)');
          return;
        }
        tokens.add({'kind': 'CODE', 'code': line, 'username': null, 'password': null});
      } else {
        final sep = line.indexOf('|');
        if (sep <= 0 || sep == line.length - 1) {
          showError('كل سطر يجب أن يكون: اسم المستخدم|كلمة المرور');
          return;
        }
        final username = line.substring(0, sep);
        final password = line.substring(sep + 1);
        if (!printable.hasMatch(username) || !printable.hasMatch(password)) {
          showError('اسم المستخدم وكلمة المرور بحروف إنجليزية/أرقام/رموز بلا فراغات');
          return;
        }
        tokens.add({
          'kind': 'USERNAME_PASSWORD',
          'code': null,
          'username': username,
          'password': password,
        });
      }
    }

    final res = await runPost(
      'تجهيز دفعة بطاقات (${tokens.length} بطاقة)',
      (key) => RegistryApi.wifiStockImport(
        key: key,
        registrationId: widget.registrationId,
        reviewedAt: serverText(stock ?? const {}, 'reviewedAt'),
        planId: serverText(plan, 'id'),
        planRevision: (num.tryParse(serverText(plan, 'revision')) ?? 0).toInt(),
        clientBatchId: batchIdValue,
        tokens: tokens,
      ),
      statusPath: registryAction('wifi-stock-operation-status'),
    );
    if (res != null) await refreshAll();
  }

  Future<void> revokeBatch(Map<String, dynamic> batch) async {
    final plan = serverMap(batchesRes?['plan']) ?? selectedStockPlan;
    if (plan == null) return;
    final count = (num.tryParse(serverText(batch, 'tokenCount')) ?? 0).toInt();
    final ok = await registryConfirm(
      context,
      title: 'إلغاء الدفعة وإتلاف بياناتها',
      message: 'سيتم إلغاء دفعة «${serverText(batch, 'clientBatchId')}» ($count بطاقة) وإتلاف بياناتها المشفّرة نهائياً. لا يمكن التراجع.',
      confirmLabel: 'إلغاء الدفعة',
    );
    if (!ok) return;
    final res = await runPost(
      'إلغاء دفعة بطاقات',
      (key) => RegistryApi.wifiStockRevoke(
        key: key,
        registrationId: widget.registrationId,
        reviewedAt: serverText(stock ?? const {}, 'reviewedAt'),
        planId: serverText(plan, 'id'),
        planRevision: (num.tryParse(serverText(batch, 'planRevision')) ?? 0).toInt(),
        currentPlanRevision: (num.tryParse(serverText(plan, 'revision')) ?? 0).toInt(),
        batchId: serverText(batch, 'id'),
        expectedRevision: (num.tryParse(serverText(batch, 'revision')) ?? 0).toInt(),
        expectedTokenCount: count,
      ),
      statusPath: registryAction('wifi-stock-operation-status'),
    );
    if (res != null) await refreshAll();
  }

  Future<void> showBatchDetails(Map<String, dynamic> batch) async {
    final plan = serverMap(batchesRes?['plan']) ?? selectedStockPlan;
    if (plan == null) return;
    try {
      final res = await RegistryApi.wifiStockBatch(
          widget.registrationId, serverText(plan, 'id'), serverText(batch, 'id'));
      if (!mounted) return;
      final detail = serverMap(res['batch']) ?? batch;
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
                  const ServerSectionHeader(
                      title: 'تفاصيل الدفعة (wifi-stock-batch)', icon: Icons.inventory_outlined),
                  const SizedBox(height: 10),
                  ServerInfoRow(label: 'معرّف الدفعة من العميل', value: serverText(detail, 'clientBatchId'), icon: Icons.link_rounded),
                  ServerInfoRow(label: 'معرّف الخادم', value: serverText(detail, 'id'), icon: Icons.fingerprint_rounded),
                  ServerInfoRow(label: 'عدد البطاقات', value: serverText(detail, 'tokenCount'), icon: Icons.credit_card_rounded),
                  ServerInfoRow(label: 'الحالة', value: registryBatchStatusLabel(serverText(detail, 'status')), icon: Icons.flag_outlined),
                  ServerInfoRow(label: 'مراجعة الدفعة', value: serverText(detail, 'revision'), icon: Icons.tag_rounded),
                  ServerInfoRow(label: 'مراجعة الباقة عند التجهيز', value: serverText(detail, 'planRevision'), icon: Icons.wifi_tethering_rounded),
                  ServerInfoRow(label: 'مراجعة الباقة الحالية', value: serverText(detail, 'currentPlanRevision'), icon: Icons.update),
                  ServerInfoRow(
                      label: 'مطابقة المراجعة الحالية',
                      value: detail['reviewCurrent'] == true ? 'نعم' : 'لا — مرتبطة بمراجعة قديمة',
                      icon: Icons.sync_rounded),
                  ServerInfoRow(
                      label: 'مطابقة الباقة الحالية',
                      value: detail['planCurrent'] == true ? 'نعم' : 'لا — الباقة تغيّرت',
                      icon: Icons.sync_rounded),
                  ServerInfoRow(label: 'بطاقات جاهزة', value: serverText(detail, 'preparedCount'), icon: Icons.check_circle_outline),
                  ServerInfoRow(label: 'بطاقات ملغاة', value: serverText(detail, 'revokedCount'), icon: Icons.cancel_outlined),
                  ServerInfoRow(label: 'تاريخ التجهيز', value: registryDate(serverText(detail, 'createdAt')), icon: Icons.schedule),
                  if (serverText(detail, 'revokedAt').isNotEmpty)
                    ServerInfoRow(label: 'تاريخ الإلغاء', value: registryDate(serverText(detail, 'revokedAt')), icon: Icons.event_busy_rounded),
                  ServerInfoRow(
                      label: 'قابلة للإلغاء الآن',
                      value: detail['revokeAvailable'] == true ? 'نعم' : 'لا — مصدرة أو ملغاة سابقاً',
                      icon: Icons.block_outlined),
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

  Widget _planSummaryCard() {
    final plan = selectedStockPlan;
    if (plan == null) {
      return const ServerEmpty(
        title: 'لا توجد باقات للمخزون',
        sub: 'أنشئ باقة أولاً من شاشة «باقات الشبكة» قبل تجهيز الدفعات.',
        icon: Icons.inventory_2_outlined,
      );
    }
    final importAvailable = plan['importAvailable'] == true;
    final reason = serverText(plan, 'importBlockReason');
    return ServerCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.inventory_2_outlined, size: 20, color: A2Z.primaryOf(context)),
          const SizedBox(width: 8),
          Expanded(
            child: Text('${serverText(plan, 'sku')} · ${serverText(plan, 'name')}',
                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
          ),
          RegistryChip.off(context, 'مراجعة ${serverText(plan, 'revision')}'),
        ]),
        const SizedBox(height: 6),
        ServerInfoRow(label: 'بطاقات جاهزة (PREPARED)', value: serverText(plan, 'preparedCount'), icon: Icons.check_circle_outline),
        ServerInfoRow(label: 'بطاقات ملغاة (REVOKED)', value: serverText(plan, 'revokedCount'), icon: Icons.cancel_outlined),
        ServerInfoRow(label: 'جاهزة للنشر الحالي', value: serverText(plan, 'eligibleDraftCount'), icon: Icons.verified_outlined),
        const SizedBox(height: 6),
        if (!importAvailable)
          ServerNotice(message: 'التجهيز متوقف: ${registryBlockerLabel(reason)}', error: false),
        const SizedBox(height: 6),
        ServerPrimaryButton(
          label: 'تجهيز دفعة بطاقات جديدة',
          icon: Icons.add_card_rounded,
          onPressed: importAvailable && !opRunning ? importBatch : null,
        ),
      ]),
    );
  }

  Widget _batchesList() {
    if (loadingBatches) return registryLoading('جارٍ تحميل دفعات الباقة…');
    if (batchesError != null) {
      return registryErrorView(context, batchesError!, () {
        final plan = selectedStockPlan;
        if (plan != null) _loadBatches(serverText(plan, 'id'));
      });
    }
    final batches = serverRows(batchesRes?['batches']);
    final truncated = batchesRes?['historyTruncated'] == true;
    if (batches.isEmpty) {
      return const ServerEmpty(
        title: 'لا توجد دفعات لهذه الباقة',
        sub: 'ابدأ بتجهيز دفعة بطاقات — تُشفّر في الخادم مباشرة.',
        icon: Icons.inventory_outlined,
      );
    }
    return Column(children: [
      for (final b in batches) _batchCard(b),
      if (truncated)
        const ServerNotice(
          message: 'أُظهرت آخر 100 دفعة فقط — السجل الأطول متاح عبر الإدارة.',
          error: false,
        ),
    ]);
  }

  Widget _batchCard(Map<String, dynamic> b) {
    final prepared = serverText(b, 'status') == 'PREPARED';
    return ServerCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(prepared ? Icons.lock_clock_rounded : Icons.delete_forever_outlined,
              size: 20, color: prepared ? A2Z.okOf(context) : A2Z.ink3Of(context)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(serverText(b, 'clientBatchId'),
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
          ),
          RegistryChip.off(context, registryBatchStatusLabel(serverText(b, 'status'))),
        ]),
        ServerInfoRow(label: 'عدد البطاقات', value: serverText(b, 'tokenCount'), icon: Icons.credit_card_rounded),
        ServerInfoRow(label: 'مراجعة الدفعة', value: serverText(b, 'revision'), icon: Icons.tag_rounded),
        ServerInfoRow(label: 'مراجعة الباقة عند التجهيز', value: serverText(b, 'planRevision'), icon: Icons.wifi_tethering_rounded),
        ServerInfoRow(
            label: 'مطابقة المراجعة/الباقة الحالية',
            value: b['reviewCurrent'] == true && b['planCurrent'] == true ? 'نعم' : 'لا — قديمة',
            icon: Icons.sync_rounded),
        ServerInfoRow(label: 'تاريخ التجهيز', value: registryDate(serverText(b, 'createdAt')), icon: Icons.schedule),
        if (serverText(b, 'revokedAt').isNotEmpty)
          ServerInfoRow(label: 'تاريخ الإلغاء', value: registryDate(serverText(b, 'revokedAt')), icon: Icons.event_busy_rounded),
        const SizedBox(height: 6),
        Row(children: [
          Expanded(
            child: ServerSecondaryButton(
              label: 'تفاصيل الدفعة',
              icon: Icons.info_outline_rounded,
              onPressed: opRunning ? null : () => showBatchDetails(b),
            ),
          ),
          if (b['revokeAvailable'] == true) ...[
            const SizedBox(width: 8),
            Expanded(
              child: ServerSecondaryButton(
                label: 'إلغاء الدفعة',
                icon: Icons.block_outlined,
                onPressed: opRunning ? null : () => revokeBatch(b),
              ),
            ),
          ],
        ]),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rows = stockPlans;
    return ServerPage(
      title: 'مخزون البطاقات',
      actions: [
        IconButton(
          tooltip: 'تحديث',
          onPressed: opRunning ? null : load,
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
      body: RegistrySessionGate(
        screenTitle: 'مخزون البطاقات',
        child: loading
            ? registryLoading('جارٍ تحميل المخزون…')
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
                                padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                                children: [
                                  ServerSectionHeader(
                                    title: 'مخزون بطاقات الشبكة',
                                    icon: Icons.inventory_2_outlined,
                                    subtitle:
                                        '«${serverText(stock ?? const {}, 'companyName')}» — البطاقات تُخزّن مشفّرة؛ لا كشف ولا بيع قبل الاعتماد والتجهيز.',
                                  ),
                                  const SizedBox(height: 8),
                                  if (rows.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 12),
                                      child: registrySelect(
                                        context,
                                        'الباقة',
                                        selectedPlanId ?? serverText(rows.first, 'id'),
                                        {
                                          for (final p in rows)
                                            serverText(p, 'id'):
                                                '${serverText(p, 'sku')} · ${serverText(p, 'name')}'
                                        },
                                        opRunning
                                            ? null
                                            : (v) {
                                                if (v != null) _loadBatches(v);
                                              },
                                        Icons.wifi_tethering_rounded,
                                      ),
                                    ),
                                  _planSummaryCard(),
                                  const SizedBox(height: 8),
                                  _batchesList(),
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
