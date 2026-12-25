// ============================================================
// A2Z HORIZON — العروض الترويجية للتاجر (المسار الموقّع)
// يغطي: offers-list / offer-review / offer-write /
// offer-operation-status — بنفس هوية A2Z: مؤشرات، بطاقة سعر
// (الأساس مشطوب ← سعر العرض ← نسبة الخصم)، ونموذج ورقة سفلية
// متعدد المنتجات كواجهة العروض المحلية تماماً.
// v16.50: (١) إصلاح انهيار زر «عرض جديد» — متغير late غير مهيأ كان
// يسقط الحوار بخطأ LateInitializationError (الشاشة البيضاء).
// (٢) إعادة بناء الواجهة بهوية التطبيق الموحدة وإزالة المصطلحات التقنية.
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/theme.dart';
import '../../data/api/merchant_api.dart';
import '../../state/app_state.dart';
import '../common/server_ui_kit.dart';
import '../common/widgets.dart' show StatusChip, toast;
import 'server_merchant_shared.dart';

String _two(int n) => n.toString().padLeft(2, '0');

/// صيغة UTC التي يقبلها الخادم: 2025-01-01T12:00:00Z
String _isoUtc(DateTime local) {
  final d = local.toUtc();
  return '${d.year}-${_two(d.month)}-${_two(d.day)}T${_two(d.hour)}:${_two(d.minute)}:${_two(d.second)}Z';
}

String _dayLabel(int days) =>
    days == 1 ? 'يوم واحد' : days == 2 ? 'يومان' : days <= 10 ? '$days أيام' : '$days يوماً';

class ServerOffersView extends StatefulWidget {
  const ServerOffersView({super.key, this.initialStoreId});
  final String? initialStoreId;

  @override
  State<ServerOffersView> createState() => _ServerOffersViewState();
}

class _ServerOffersViewState extends State<ServerOffersView>
    with MerchantServerScreenState {
  final api = MerchantApi.instance;
  List<ServerStoreRow> stores = [];
  ServerStoreRow? store;
  Map<String, dynamic>? offersRes;
  List<Map<String, dynamic>> get offers =>
      offersRes == null ? <Map<String, dynamic>>[] : serverRows(offersRes!['offers']);

  String? opKey;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => run(load));
  }

  Future<void> load() async {
    final res = await api.myStores();
    if (!sessionValid) return;
    setState(() => stores = merchantStoresOf(res));
    final target = stores.any((s) => s.id == (store?.id ?? widget.initialStoreId))
        ? (store?.id ?? widget.initialStoreId)
        : (stores.isEmpty ? null : stores.first.id);
    store = stores.isEmpty ? null : stores.firstWhere((s) => s.id == target, orElse: () => stores.first);
    if (store != null) await fetchOffers();
  }

  Future<void> selectStore(ServerStoreRow? s) async {
    if (s == null || busy) return;
    setState(() {
      store = s;
      offersRes = null;
      opKey = null;
    });
    await run(fetchOffers);
  }

  Future<void> fetchOffers() async {
    if (store == null) return;
    final res = await api.offersList(storeId: store!.id, branchWalletId: store!.branchWalletId);
    if (sessionValid) setState(() => offersRes = res);
  }

  /// زر «عرض جديد»: جلب المنتجات المنشورة ثم ورقة النموذج ثم التأكيد والنشر.
  Future<void> _openAddFlow() async {
    final st = store;
    if (st == null) return;
    final products = await api.productsPublished(st.id, st.branchWalletId);
    if (!sessionValid) return;
    final rows = serverRows(products['products']);
    if (rows.isEmpty) {
      setState(() => error = 'لا توجد منتجات منشورة بعد — انشر منتجاتك أولاً ثم أنشئ عروضها');
      return;
    }
    final result = await _showOfferSheet(rows);
    if (result == null || !mounted) return;
    await _confirmAndPublish(result);
  }

  /// نشر العروض عبر مسار المعاينة الموقعة: لكل منتج مراجعة ثم كتابة.
  /// حوار تأكيد واحد يعرض ملخص العروض كلها ثم تُنفَّذ تباعاً.
  Future<void> _confirmAndPublish(_OfferSheetResult result) async {
    final payloads = result.payloads;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.xl)),
        title: const Text('معاينة ونشر العروض', style: TextStyle(fontWeight: FontWeight.w900)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('سيتم نشر ${payloads.length} ${payloads.length == 1 ? 'عرض' : 'عروض'} بعنوان «${result.title}»:',
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            for (final p in payloads)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    const Icon(Icons.inventory_2_outlined, size: 14),
                    const SizedBox(width: 6),
                    Expanded(child: Text(p.name, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12))),
                    Text(p.offerPrice, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900)),
                  ],
                ),
              ),
            const SizedBox(height: 10),
            Text('المدة: ${_dayLabel(result.days)} — تظهر فوراً في السوق بعد التأكيد',
                style: const TextStyle(fontSize: 11.5, color: Colors.grey)),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('تراجع')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md))),
            child: const Text('نشر الآن', style: TextStyle(fontWeight: FontWeight.w900)),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await run(() async {
      var okCount = 0;
      for (final pl in payloads) {
        final request = <String, dynamic>{
          'action': 'SAVE',
          'storeId': store!.id,
          'branchWalletId': store!.branchWalletId,
          'productId': pl.productId,
          'title': result.title,
          'desc': result.desc,
          'badgeText': result.badgeText,
          'offerPrice': pl.offerPrice,
          'startsAt': _isoUtc(DateTime.now().subtract(const Duration(hours: 1))),
          'expiresAt': _isoUtc(DateTime.now().add(Duration(days: result.days))),
        };
        final review = await api.offerReview(request);
        if (!sessionValid) return;
        final reviewedRequest =
            review['request'] is Map<String, dynamic> ? Map<String, dynamic>.from(review['request'] as Map) : null;
        if (reviewedRequest == null) throw Exception('تعذر تجهيز طلب النشر');
        await api.offerWrite(
          request: reviewedRequest,
          quoteToken: serverText(review, 'quoteToken'),
          idempotencyKey: serverText(review, 'idempotencyKey'),
        );
        okCount++;
      }
      if (!mounted) return;
      await fetchOffers();
      if (okCount == payloads.length) {
        toast(context, 'تم نشر $okCount ${okCount == 1 ? 'عرض' : 'عروض'} بنجاح');
      } else {
        setState(() => error = 'نُشر $okCount من ${payloads.length} — أعد المحاولة للبقية');
      }
    });
  }

  Future<void> _stopOffer(Map<String, dynamic> offer) async {
    if (store == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.xl)),
        title: const Text('إيقاف العرض', style: TextStyle(fontWeight: FontWeight.w900)),
        content: Text('«${serverText(offer, 'title')}» — سيُوقف فوراً وتبقى سجلاته التاريخية.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('رجوع')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md))),
            child: const Text('إيقاف', style: TextStyle(fontWeight: FontWeight.w900)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await run(() async {
      final request = <String, dynamic>{
        'action': 'REMOVE',
        'storeId': store!.id,
        'branchWalletId': store!.branchWalletId,
        'offerId': serverText(offer, 'id'),
      };
      final review = await api.offerReview(request);
      if (!sessionValid) return;
      final reviewedRequest =
          review['request'] is Map<String, dynamic> ? Map<String, dynamic>.from(review['request'] as Map) : null;
      if (reviewedRequest == null) throw Exception('تعذر تجهيز طلب الإيقاف');
      final key = serverText(review, 'idempotencyKey');
      await api.offerWrite(
        request: reviewedRequest,
        quoteToken: serverText(review, 'quoteToken'),
        idempotencyKey: key,
      );
      if (!mounted) return;
      setState(() => opKey = key);
      await fetchOffers();
    });
  }

  @override
  Widget build(BuildContext context) {
    if (context.watch<AppState>().me?.id == null) {
      return const Scaffold(body: Center(child: Text('انتهت جلسة الحساب')));
    }
    final canCreate = offersRes?['reviewedCreateAvailable'] == true;
    final liveCount = offers.where((o) => o['live'] == true).length;
    final totalSold = offers.fold<int>(0, (s, o) => s + serverInt(o['soldCount']));
    return ServerPage(
      title: 'العروض الترويجية',
      actions: [
        IconButton(
          tooltip: 'تحديث',
          onPressed: busy ? null : () => run(load),
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
      floatingActionButton: store != null
          ? FloatingActionButton.extended(
              onPressed: busy || !canCreate ? null : _openAddFlow,
              backgroundColor: A2Z.primaryOf(context),
              foregroundColor: Theme.of(context).colorScheme.onPrimary,
              icon: const Icon(Icons.add),
              label: const Text('عرض جديد', style: TextStyle(fontWeight: FontWeight.w800)),
            )
          : null,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              children: [
                if (busy) const LinearProgressIndicator(),
                if (error != null) ServerNotice(message: error!),
                if (opKey != null)
                  MerchantOpBanner(
                    operationKey: opKey!,
                    statusFn: api.offerOperationStatus,
                    title: 'إيقاف عرض',
                    receiptSummary: (r) => 'أُوقِف العرض بنجاح',
                    onResolved: () {
                      if (mounted) setState(() => opKey = null);
                    },
                  ),
                MerchantStorePicker(stores: stores, selected: store?.id, onChanged: selectStore),
                const SizedBox(height: 12),
                if (store != null) ...[
                  // 1) مؤشرات العروض — بنفس نمط الواجهة المحلية
                  Row(
                    children: [
                      Expanded(
                        child: _buildMetric(
                          context: context,
                          title: 'العروض الحية',
                          value: '$liveCount',
                          subtitle: 'تعمل الآن للزبائن',
                          icon: Icons.local_offer_rounded,
                          color: A2Z.primaryOf(context),
                          bgColor: A2Z.infoSoftOf(context),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _buildMetric(
                          context: context,
                          title: 'إجمالي المبيعات بالعرض',
                          value: '$totalSold',
                          subtitle: 'قطع بيعت بسعر العرض',
                          icon: Icons.shopping_cart_checkout_rounded,
                          color: A2Z.okOf(context),
                          bgColor: A2Z.okSoftOf(context),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  // 2) عنوان القائمة
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('قائمة العروض والصفقات الحالية:',
                          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14.5, color: A2Z.inkOf(context))),
                      Text('${offers.length} عرض',
                          style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context), fontWeight: FontWeight.bold)),
                    ],
                  ),
                  const SizedBox(height: 10),
                  // 3) بطاقات العروض
                  if (offers.isEmpty && !busy)
                    Container(
                      margin: const EdgeInsets.symmetric(vertical: 24),
                      padding: const EdgeInsets.all(32),
                      decoration: BoxDecoration(
                        color: A2Z.surfaceOf(context),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: A2Z.lineOf(context)),
                      ),
                      child: Column(
                        children: [
                          Icon(Icons.local_offer_outlined, size: 48, color: A2Z.ink3Of(context)),
                          const SizedBox(height: 12),
                          Text('لا توجد عروض ترويجية حالياً',
                              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: A2Z.inkSoftOf(context))),
                          const SizedBox(height: 6),
                          Text('اضغط على «عرض جديد» لإنشاء صفقات ترويجية وشارات متميزة لزبائن متجرك.',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 11.5, color: A2Z.inkSoftOf(context))),
                        ],
                      ),
                    )
                  else
                    ...offers.map((o) => _buildOfferCard(context, o)),
                  if (!canCreate && offersRes != null) ...[
                    const SizedBox(height: 8),
                    ServerNotice(
                      message: 'لتفعيل إنشاء العروض: أكمل توثيق مالك النشاط وتأكد من نشاط متجرك',
                      error: false,
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ============ ورقة نموذج إضافة عرض — لعدة منتجات دفعة واحدة ============
  Future<_OfferSheetResult?> _showOfferSheet(List<Map<String, dynamic>> rows) async {
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final badgeCtrl = TextEditingController(text: 'عرض خاص');
    final selectedProductIds = <String>{};
    final offerPriceCtrls = <String, TextEditingController>{};
    int days = 7;

    double basePriceOf(Map<String, dynamic> p) => double.tryParse(serverMoney(p['price'])) ?? 0;

    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setM) {
          // معاينة نسبة الخصم لمنتج محدد من سعر العرض المُدخل
          int previewPercent(Map<String, dynamic> p, TextEditingController ctrl) {
            final base = basePriceOf(p);
            final v = double.tryParse(ctrl.text.trim()) ?? 0;
            if (v <= 0 || base <= 0 || v >= base) return 0;
            return ((1 - v / base) * 100).round();
          }

          return Container(
            height: MediaQuery.of(ctx).size.height * 0.92,
            decoration: BoxDecoration(
              color: A2Z.surfaceOf(ctx),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            ),
            padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 44,
                      height: 4,
                      decoration: BoxDecoration(color: A2Z.lineOf(ctx), borderRadius: BorderRadius.circular(4)),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Icon(Icons.local_offer_rounded, color: A2Z.primaryOf(ctx), size: 24),
                      const SizedBox(width: 8),
                      const Text('إضافة عرض ترويجي جديد', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text('ستظهر العروض في لافتة متجرك بالسوق لجذب آلاف الزبائن',
                      style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(ctx))),
                  const Divider(height: 24),

                  TextField(
                    controller: titleCtrl,
                    decoration: InputDecoration(
                      labelText: 'عنوان العرض *',
                      hintText: 'مثال: خصم الصيف أو وجبة التوفير',
                      prefixIcon: Icon(Icons.campaign_rounded, color: A2Z.primaryOf(ctx)),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: descCtrl,
                    maxLines: 2,
                    decoration: InputDecoration(
                      labelText: 'تفاصيل ووصف العرض',
                      prefixIcon: Icon(Icons.description_outlined, color: A2Z.primaryOf(ctx)),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                  const SizedBox(height: 16),

                  Text('المنتجات المشمولة بالعرض * (${selectedProductIds.length} محدد):',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
                  const SizedBox(height: 4),
                  Text('لكل منتج سعر عرض خاص — ينشأ عرض مستقل لكل منتج',
                      style: TextStyle(fontSize: 11, color: A2Z.ink3Of(ctx))),
                  const SizedBox(height: 8),
                  Container(
                    decoration: BoxDecoration(
                      border: Border.all(color: A2Z.lineOf(ctx)),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      children: [
                        for (final p in rows)
                          Container(
                            padding: const EdgeInsets.fromLTRB(6, 4, 12, 8),
                            decoration: BoxDecoration(
                              border: Border(bottom: BorderSide(color: A2Z.lineOf(ctx))),
                            ),
                            child: Column(
                              children: [
                                CheckboxListTile(
                                  dense: true,
                                  controlAffinity: ListTileControlAffinity.leading,
                                  value: selectedProductIds.contains(serverText(p, 'id')),
                                  onChanged: (checked) => setM(() {
                                    if (checked == true) {
                                      selectedProductIds.add(serverText(p, 'id'));
                                      offerPriceCtrls[serverText(p, 'id')] ??= TextEditingController();
                                    } else {
                                      selectedProductIds.remove(serverText(p, 'id'));
                                    }
                                  }),
                                  title: Text(serverText(p, 'name'),
                                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                                  subtitle: Text(
                                    'السعر الأساسي: ${serverMoney(p['price'])} ${store!.currency}',
                                    style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(ctx)),
                                  ),
                                ),
                                if (selectedProductIds.contains(serverText(p, 'id')))
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(18, 0, 18, 0),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: TextField(
                                            controller: (offerPriceCtrls[serverText(p, 'id')] ??= TextEditingController()),
                                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                            inputFormatters: [
                                              FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
                                            ],
                                            onChanged: (_) => setM(() {}),
                                            decoration: InputDecoration(
                                              isDense: true,
                                              labelText: 'سعر العرض (${store!.currency}) *',
                                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        if (previewPercent(p, offerPriceCtrls[serverText(p, 'id')]!) > 0)
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                            decoration: BoxDecoration(
                                              color: A2Z.okSoftOf(ctx),
                                              borderRadius: BorderRadius.circular(20),
                                              border: Border.all(color: A2Z.okOf(ctx).withValues(alpha: 0.4)),
                                            ),
                                            child: Text(
                                              'خصم ${previewPercent(p, offerPriceCtrls[serverText(p, 'id')]!)}%',
                                              style: TextStyle(
                                                  color: A2Z.okOf(ctx), fontWeight: FontWeight.w800, fontSize: 11.5),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  Text('مدة العرض: ${_dayLabel(days)}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
                  Slider(
                    value: days.toDouble(),
                    min: 1,
                    max: 30,
                    divisions: 29,
                    label: '$days',
                    activeColor: A2Z.primary,
                    onChanged: (v) => setM(() => days = v.round()),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: badgeCtrl,
                    decoration: InputDecoration(
                      labelText: 'شارة العرض البارزة',
                      hintText: 'مثال: عرض خاص أو تخفيض حصري',
                      prefixIcon: Icon(Icons.stars_rounded, color: A2Z.primaryOf(ctx)),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                  const SizedBox(height: 22),

                  FilledButton.icon(
                    onPressed: () {
                      if (titleCtrl.text.trim().isEmpty) {
                        toast(ctx, 'يرجى كتابة عنوان العرض', error: true);
                        return;
                      }
                      if (selectedProductIds.isEmpty) {
                        toast(ctx, 'حدد منتجاً واحداً على الأقل للعرض', error: true);
                        return;
                      }
                      // تحقق من أسعار العرض قبل الإغلاق
                      for (final pid in selectedProductIds) {
                        final p = rows.firstWhere((x) => serverText(x, 'id') == pid, orElse: () => {});
                        final base = basePriceOf(p);
                        final v = double.tryParse(offerPriceCtrls[pid]?.text.trim() ?? '') ?? 0;
                        if (v <= 0) {
                          toast(ctx, 'أدخل سعر العرض للمنتج «${serverText(p, 'name')}»', error: true);
                          return;
                        }
                        if (base > 0 && v >= base) {
                          toast(ctx, 'سعر العرض يجب أن يكون أقل من الأساسي — «${serverText(p, 'name')}»', error: true);
                          return;
                        }
                      }
                      Navigator.pop(ctx, true);
                    },
                    icon: const Icon(Icons.check_circle_rounded),
                    label: const Text('معاينة العروض ونشرها', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
                    style: FilledButton.styleFrom(
                      backgroundColor: A2Z.primaryOf(ctx),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );

    if (confirmed != true) {
      titleCtrl.dispose();
      descCtrl.dispose();
      badgeCtrl.dispose();
      for (final c in offerPriceCtrls.values) {
        c.dispose();
      }
      return null;
    }

    final payloads = <({String productId, String name, String offerPrice})>[];
    for (final pid in selectedProductIds) {
      final p = rows.firstWhere((x) => serverText(x, 'id') == pid, orElse: () => {});
      final v = double.tryParse(offerPriceCtrls[pid]?.text.trim() ?? '') ?? 0;
      payloads.add((
        productId: pid,
        name: serverText(p, 'name'),
        offerPrice: v.toString(),
      ));
    }
    final result = _OfferSheetResult(
      payloads: payloads,
      title: titleCtrl.text.trim(),
      desc: descCtrl.text.trim(),
      badgeText: badgeCtrl.text.trim().isEmpty ? 'عرض خاص' : badgeCtrl.text.trim(),
      days: days,
    );
    titleCtrl.dispose();
    descCtrl.dispose();
    badgeCtrl.dispose();
    for (final c in offerPriceCtrls.values) {
      c.dispose();
    }
    return result;
  }

  Widget _buildMetric({
    required BuildContext context,
    required String title,
    required String value,
    required String subtitle,
    required IconData icon,
    required Color color,
    required Color bgColor,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(title, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: color)),
              Icon(icon, color: color, size: 18),
            ],
          ),
          const SizedBox(height: 6),
          Text(value, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: color)),
          const SizedBox(height: 2),
          Text(subtitle, style: TextStyle(fontSize: 9.5, color: color.withValues(alpha: 0.8))),
        ],
      ),
    );
  }

  // ============ بطاقة عرض واحد — السعر الأساسي مشطوب + سعر العرض ============
  Widget _buildOfferCard(BuildContext context, Map<String, dynamic> o) {
    final live = o['live'] == true;
    final block = serverText(o, 'blockReason');
    final basePriceText = serverText(o, 'basePrice').isNotEmpty ? serverMoney(o['basePrice']) : '';
    final effective = o['effectiveOfferPrice'];
    final offerPriceText = serverMoney((effective != null && effective.toString().isNotEmpty) ? effective : o['offerPrice']);
    final discount = serverInt(o['discountPercent']);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: A2Z.lineOf(context)),
        boxShadow: [
          BoxShadow(
            color: A2Z.inkOf(context).withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: A2Z.infoSoftOf(context),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: A2Z.infoOf(context)),
                  ),
                  child: Text(
                    serverText(o, 'badgeText').isEmpty ? 'عرض خاص' : serverText(o, 'badgeText'),
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: A2Z.primaryOf(context), fontWeight: FontWeight.w800, fontSize: 11.5),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              StatusChip(
                live ? 'يعمل الآن' : (o['active'] == true ? 'مسجل' : 'منتهي'),
                tone: live ? 'ok' : 'mute',
                small: true,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            serverText(o, 'title'),
            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: A2Z.inkOf(context)),
          ),
          if (serverText(o, 'productName').isNotEmpty) ...[
            const SizedBox(height: 4),
            Row(
              children: [
                Icon(Icons.inventory_2_outlined, size: 14, color: A2Z.inkSoftOf(context)),
                const SizedBox(width: 4),
                Text('المنتج: ${serverText(o, 'productName')}',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: A2Z.inkSoftOf(context))),
              ],
            ),
          ],
          const SizedBox(height: 10),
          // شريط السعر: الأساس مشطوب ← سعر العرض + نسبة الخصم
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (basePriceText.isNotEmpty)
                Text(
                  basePriceText,
                  style: TextStyle(
                      fontSize: 13,
                      color: A2Z.ink3Of(context),
                      decoration: TextDecoration.lineThrough,
                      decorationColor: A2Z.ink3Of(context)),
                ),
              if (basePriceText.isNotEmpty) const SizedBox(width: 8),
              Text(
                offerPriceText,
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: A2Z.primaryOf(context)),
              ),
              const SizedBox(width: 8),
              if (discount > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: A2Z.warnSoftOf(context), borderRadius: BorderRadius.circular(20)),
                  child: Text(
                    'خصم $discount%',
                    style: TextStyle(color: A2Z.warnOf(context), fontWeight: FontWeight.w800, fontSize: 11),
                  ),
                ),
            ],
          ),
          const Divider(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.timer_outlined, size: 13, color: A2Z.inkSoftOf(context)),
                        const SizedBox(width: 4),
                        Text(
                          'ينتهي ${serverText(o, 'expiresAt').split('T').first}',
                          style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text('بيع ${serverInt(o['soldCount'])} وحدة بسعر العرض',
                        style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context))),
                    if (block.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(block, style: TextStyle(fontSize: 10.5, color: A2Z.warnOf(context))),
                    ],
                  ],
                ),
              ),
              if (live)
                IconButton(
                  onPressed: busy ? null : () => _stopOffer(o),
                  icon: Icon(Icons.stop_circle_outlined, color: A2Z.destructiveOf(context), size: 22),
                  tooltip: 'إيقاف العرض',
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// نتيجة ورقة إدخال العرض.
class _OfferSheetResult {
  final List<({String productId, String name, String offerPrice})> payloads;
  final String title;
  final String desc;
  final String badgeText;
  final int days;
  _OfferSheetResult({
    required this.payloads,
    required this.title,
    required this.desc,
    required this.badgeText,
    required this.days,
  });
}
