// ============================================================
// A2Z HORIZON — مشتري بطاقات الشبكات (مسار العميل)
// استعراض الباقات المعروضة للبيع (wifi-buyer/catalog) بحسب جيب
// المحفظة الشخصية، ثم مراجعة شراء باقة (wifi-buyer/review)
// وتوقيع مراجعة غير قابلة للتنفيذ (wifi-buyer/signed-review).
// هذا الإصدار للمراجعة فقط: لا شراء ولا كشف بيانات بطاقة.
// ============================================================
import 'package:flutter/material.dart';

import '../../core/network/api_exception.dart';
import '../../core/theme.dart';
import '../../data/api/registry_api.dart';
import '../common/server_ui_kit.dart';
import 'registry_widgets.dart';

/// شاشة عمومية تُفتح من بوابة العميل (الخدمات → شبكات الواي فاي).
class WifiBuyerView extends StatefulWidget {
  const WifiBuyerView({super.key, this.initialPocketId});

  /// عنوان موحّد لاستخدامه في بطاقات الدخول من بوابة العميل.
  static const String entryTitle = 'شراء بطاقات الواي فاي';

  /// جيب شخصي اختياري للبدء به (إن كان معروفاً من محفظة العميل).
  final String? initialPocketId;

  @override
  State<WifiBuyerView> createState() => _WifiBuyerViewState();
}

class _WifiBuyerViewState extends State<WifiBuyerView> {
  bool pocketsLoading = true;
  String? pocketsError;
  List<Map<String, dynamic>> pockets = [];
  String? pocketId;

  bool catalogLoading = false;
  String? catalogError;
  Map<String, dynamic>? catalog;

  bool reviewLoading = false;
  Map<String, dynamic>? selectedPlan;
  Map<String, dynamic>? review;
  String? reviewError;

  Map<String, dynamic>? quote;

  @override
  void initState() {
    super.initState();
    pocketId = widget.initialPocketId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) loadPockets();
    });
  }

  List<Map<String, dynamic>> get plans => serverRows(catalog?['plans']);

  Future<void> loadPockets() async {
    setState(() {
      pocketsLoading = true;
      pocketsError = null;
    });
    try {
      final rows = await RegistryApi.personalPockets();
      if (!mounted) return;
      setState(() {
        pockets = rows;
        if (pocketId == null && rows.isNotEmpty) {
          pocketId = serverText(rows.first, 'id');
        }
        pocketsLoading = false;
      });
      if (pocketId != null) await loadCatalog();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        pocketsError = e.message;
        pocketsLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        pocketsError = e.toString();
        pocketsLoading = false;
      });
    }
  }

  Future<void> loadCatalog() async {
    final pid = pocketId;
    if (pid == null) return;
    setState(() {
      catalogLoading = true;
      catalogError = null;
      selectedPlan = null;
      review = null;
      reviewError = null;
      quote = null;
    });
    try {
      final res = await RegistryApi.wifiBuyerCatalog(pid);
      if (!mounted) return;
      setState(() {
        catalog = res;
        catalogLoading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        catalog = null;
        catalogError = e.message;
        catalogLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        catalog = null;
        catalogError = e.toString();
        catalogLoading = false;
      });
    }
  }

  Future<void> openPlanReview(Map<String, dynamic> plan) async {
    final pid = pocketId;
    if (pid == null) return;
    setState(() {
      selectedPlan = plan;
      review = null;
      reviewError = null;
      quote = null;
      reviewLoading = true;
    });
    try {
      final res = await RegistryApi.wifiBuyerReview(
        registrationId: serverText(plan, 'registrationId'),
        planId: serverText(plan, 'planId'),
        pocketId: pid,
      );
      if (!mounted) return;
      setState(() {
        review = res;
        reviewLoading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        review = null;
        reviewError = e.message;
        reviewLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        review = null;
        reviewError = e.toString();
        reviewLoading = false;
      });
    }
  }

  Future<void> signReview() async {
    final pid = pocketId;
    final plan = selectedPlan;
    final r = review;
    if (pid == null || plan == null || r == null) return;
    if (r['reviewReady'] != true || r['reviewDigest'] == null) return;
    setState(() => reviewLoading = true);
    try {
      final res = await RegistryApi.wifiBuyerSignedReview(
        registrationId: serverText(plan, 'registrationId'),
        planId: serverText(plan, 'planId'),
        pocketId: pid,
        reviewDigest: r['reviewDigest'].toString(),
      );
      if (!mounted) return;
      setState(() {
        quote = res;
        reviewLoading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        reviewError = e.message;
        reviewLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        reviewError = e.toString();
        reviewLoading = false;
      });
    }
  }

  String _pocketLabel(Map<String, dynamic> p) {
    final number = switch (serverText(p, 'pocketNumber')) {
      'POCKET_1' => 'الجيب الأساسي',
      'POCKET_2' => 'الجيب الثاني',
      'POCKET_3' => 'الجيب الثالث',
      _ => serverText(p, 'pocketNumber'),
    };
    return '$number · ${serverText(p, 'currency')} · رصيد ${serverMoney(p['cashBalance'])}';
  }

  Widget _pocketPicker() {
    return ServerCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const ServerSectionHeader(
          title: 'جيب الشراء',
          icon: Icons.account_balance_wallet_outlined,
          subtitle: 'تُعرض الباقات المطابقة لبلد حسابك وعملة الجيب الشخصي المختار.',
        ),
        const SizedBox(height: 10),
        registrySelect(
          context,
          'الجيب الشخصي',
          pocketId,
          {for (final p in pockets) serverText(p, 'id'): _pocketLabel(p)},
          catalogLoading ? null : (v) => setState(() { pocketId = v; loadCatalog(); }),
          Icons.account_balance_wallet_outlined,
        ),
        const SizedBox(height: 8),
        ServerSecondaryButton(
          label: 'تحديث الباقات',
          icon: Icons.refresh_rounded,
          onPressed: catalogLoading ? null : loadCatalog,
        ),
      ]),
    );
  }

  Widget _readOnlyNotice() {
    return const ServerNotice(
      message:
          'وضع المراجعة فقط (readonly-v1): استعراض الباقات وتوقيع مراجعة شراء غير قابلة للتنفيذ — لا خصم ولا كشف لبيانات البطاقة.',
      error: false,
    );
  }

  Widget _plansList() {
    if (catalogLoading) return registryLoading('جارٍ استعراض باقات الشبكات…');
    if (catalogError != null) {
      return registryFatalView(context, catalogError!, loadCatalog);
    }
    final limited = catalog?['limited'] == true;
    if (plans.isEmpty) {
      return const Center(
        child: ServerEmpty(
          title: 'لا توجد باقات معروضة حالياً',
          sub: 'لا توجد صلاحيات بيع معتمدة مطابقة لعملة هذا الجيب الآن — جرّب جيباً بعملة أخرى أو حدّث لاحقاً.',
          icon: Icons.wifi_tethering_rounded,
        ),
      );
    }
    return Column(children: [
      for (final p in plans) _planCard(p),
      if (limited)
        const ServerNotice(
          message: 'القائمة محدودة بأحدث الباقات المعتمدة المطابقة — قد توجد شبكات أخرى لعملات مختلفة.',
          error: false,
        ),
    ]);
  }

  Widget _planCard(Map<String, dynamic> p) {
    final price = serverMap(p['price']);
    final isSelected = selectedPlan?['planId'] == p['planId'] &&
        selectedPlan?['registrationId'] == p['registrationId'];
    return ServerCard(
      borderColor: isSelected ? A2Z.primaryOf(context).withValues(alpha: 0.5) : null,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: A2Z.softBgOf(context),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(Icons.wifi_rounded, size: 20, color: A2Z.primaryOf(context)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(serverText(p, 'network'),
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5)),
              Text(serverText(p, 'name'),
                  style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context))),
            ]),
          ),
          if (price != null)
            Text.rich(TextSpan(children: [
              TextSpan(
                  text: serverMoney(price['amount']),
                  style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 15, color: A2Z.goldDark)),
              TextSpan(
                  text: ' ${serverText(price, 'currency')}',
                  style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context))),
            ])),
        ]),
        const SizedBox(height: 6),
        if (price != null)
          ServerInfoRow(
              label: 'مراجعة السعر', value: serverText(price, 'revision'), icon: Icons.tag_rounded),
        const SizedBox(height: 6),
        ServerSecondaryButton(
          label: isSelected && review != null ? 'إعادة مراجعة الشراء' : 'مراجعة الشراء',
          icon: Icons.price_check_outlined,
          onPressed: catalogLoading || reviewLoading ? null : () => openPlanReview(p),
        ),
      ]),
    );
  }

  Widget _reviewPanel() {
    if (!reviewLoading && review == null && reviewError == null) return const SizedBox.shrink();
    if (reviewLoading) return registryLoading('جارٍ مراجعة جاهزية الشراء…');
    if (reviewError != null) {
      return ServerNotice(message: reviewError!);
    }
    final r = review!;
    final ready = r['reviewReady'] == true;
    final price = serverMap(r['price']);
    return ServerCard(
      borderColor: ready
          ? A2Z.okOf(context).withValues(alpha: 0.45)
          : A2Z.warnOf(context).withValues(alpha: 0.45),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(ready ? Icons.check_circle_outline : Icons.info_outline_rounded,
              size: 20, color: ready ? A2Z.okOf(context) : A2Z.warnOf(context)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(ready ? 'المراجعة جاهزة للتوقيع' : 'المراجعة غير جاهزة الآن',
                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
          ),
          RegistryChip.off(context, ready ? 'جاهزة' : 'غير جاهزة'),
        ]),
        if (price != null)
          ServerInfoRow(label: 'سعر المراجعة', value: '${serverMoney(price['amount'])} ${serverText(price, 'currency')}', icon: Icons.payments_outlined),
        if (!ready)
          const ServerNotice(
            message: 'لم تعد صلاحية البيع الحالية سارية لهذه الباقة — حدّث القائمة أو راجع لاحقاً.',
            error: false,
          ),
        if (ready) ...[
          ServerInfoRow(
              label: 'بصمة المراجعة (reviewDigest)',
              value: _shortHash(r['reviewDigest']?.toString() ?? ''),
              icon: Icons.fingerprint_rounded),
          const SizedBox(height: 6),
          ServerPrimaryButton(
            label: 'توقيع مراجعة الشراء (غير قابلة للتنفيذ)',
            icon: Icons.draw_outlined,
            onPressed: reviewLoading ? null : signReview,
          ),
        ],
      ]),
    );
  }

  Widget _quotePanel() {
    final q = quote;
    if (q == null) return const SizedBox.shrink();
    final price = serverMap(q['price']);
    return ServerCard(
      borderColor: A2Z.okOf(context).withValues(alpha: 0.45),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: A2Z.okSoftOf(context), shape: BoxShape.circle),
            child: Icon(Icons.verified_outlined, color: A2Z.okOf(context), size: 24),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('تم توقيع مراجعة الشراء',
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
              Text('إثبات غير قابل للتنفيذ — لا شراء منفَّذ ولا خصم',
                  style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context))),
            ]),
          ),
        ]),
        if (price != null)
          ServerInfoRow(label: 'سعر الإثبات', value: '${serverMoney(price['amount'])} ${serverText(price, 'currency')}', icon: Icons.payments_outlined),
        ServerInfoRow(label: 'رمز الإثبات (quoteToken)', value: _shortHash(serverText(q, 'quoteToken')), icon: Icons.receipt_long_outlined),
        SelectableText(
          'مفتاح العملية: ${serverText(q, 'idempotencyKey')}',
          style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context)),
        ),
        ServerInfoRow(label: 'انتهاء صلاحية الإثبات', value: registryDate(serverText(q, 'quoteExpiresAt')), icon: Icons.event_busy_outlined),
        const ServerNotice(
          message: 'الشراء الفعلي غير منفّذ في هذا الإصدار — يُعرض الإثبات فقط. لا تُرسل رمز الإثبات لأي جهة كوعد بتنفيذ.',
          error: false,
        ),
      ]),
    );
  }

  String _shortHash(String value, [int n = 12]) =>
      value.isEmpty ? '—' : (value.length > n ? '${value.substring(0, n)}…' : value);

  @override
  Widget build(BuildContext context) {
    return ServerPage(
      title: WifiBuyerView.entryTitle,
      actions: [
        IconButton(
          tooltip: 'تحديث',
          onPressed: catalogLoading || pocketsLoading ? null : loadPockets,
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
      body: RegistrySessionGate(
        screenTitle: WifiBuyerView.entryTitle,
        icon: Icons.wifi_rounded,
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Column(children: [
                if (catalogLoading || pocketsLoading || reviewLoading)
                  const LinearProgressIndicator(),
                Expanded(
                  child: pocketsLoading
                      ? registryLoading('جارٍ تحميل جيوب المحفظة…')
                      : pocketsError != null
                          ? registryFatalView(context, pocketsError!, loadPockets)
                          : pockets.isEmpty
                              ? const Center(
                                  child: ServerEmpty(
                                    title: 'لا يوجد جيب شخصي',
                                    sub: 'هذه الشاشة تحتاج محفظة شخصية بجيب بعملة مدعومة.',
                                    icon: Icons.account_balance_wallet_outlined,
                                  ),
                                )
                              : RefreshIndicator(
                                  onRefresh: loadPockets,
                                  child: ListView(
                                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                                    children: [
                                      _readOnlyNotice(),
                                      _pocketPicker(),
                                      const SizedBox(height: 8),
                                      if (serverText(catalog ?? const {}, 'currency').isNotEmpty)
                                        ServerCard(child: Column(children: [
                                          ServerInfoRow(
                                              label: 'عملة الجيب',
                                              value: serverText(catalog ?? const {}, 'currency'),
                                              icon: Icons.currency_exchange_rounded),
                                          ServerInfoRow(
                                              label: 'عدد الباقات المعروضة',
                                              value: '${plans.length}',
                                              icon: Icons.view_list_rounded),
                                        ])),
                                      const SizedBox(height: 4),
                                      _plansList(),
                                      _reviewPanel(),
                                      _quotePanel(),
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
