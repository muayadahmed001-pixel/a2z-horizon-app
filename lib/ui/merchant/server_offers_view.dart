// ============================================================
// A2Z HORIZON — العروض الترويجية الخادمية للتاجر
// تغطي: offers-list / offer-review / offer-write /
// offer-operation-status — إنشاء عرض سعر لمنتج منشور بمسار
// معاينة موقعة ثم كتابة، وإيقاف عرض قائم بنفس المسار.
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme.dart';
import '../../data/api/merchant_api.dart';
import '../../state/app_state.dart';
import '../common/server_ui_kit.dart';
import '../common/widgets.dart' show StatusChip;
import 'server_merchant_shared.dart';

String _two(int n) => n.toString().padLeft(2, '0');

/// صيغة UTC التي يقبلها الخادم: 2025-01-01T12:00:00Z
String _isoUtc(DateTime local) {
  final d = local.toUtc();
  return '${d.year}-${_two(d.month)}-${_two(d.day)}T${_two(d.hour)}:${_two(d.minute)}:${_two(d.second)}Z';
}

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

  Future<void> _createOffer() async {
    if (store == null) return;
    final products = await api.productsPublished(store!.id, store!.branchWalletId);
    if (!sessionValid) return;
    final rows = serverRows(products['products']);
    if (rows.isEmpty) {
      setState(() => error = 'لا توجد منتجات منشورة لإنشاء عرض عليها');
      return;
    }
    final request = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _OfferForm(store: store!, products: rows, currency: store!.currency),
    );
    if (request == null || !mounted) return;
    await _reviewThenWrite(request);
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
    await _reviewThenWrite({
      'action': 'REMOVE',
      'storeId': store!.id,
      'branchWalletId': store!.branchWalletId,
      'offerId': serverText(offer, 'id'),
    });
  }

  /// مسار المعاينة الموقعة: review ← تأكيد ← write بنفس الطلب والمفتاح.
  Future<void> _reviewThenWrite(Map<String, dynamic> request) async {
    await run(() async {
      final review = await api.offerReview(request);
      if (!sessionValid) return;
      final quoteToken = serverText(review, 'quoteToken');
      final key = serverText(review, 'idempotencyKey');
      final proposal = review['proposal'] is Map<String, dynamic> ? Map<String, dynamic>.from(review['proposal'] as Map) : null;
      final product = review['product'] is Map<String, dynamic> ? Map<String, dynamic>.from(review['product'] as Map) : null;
      final reviewedRequest = review['request'] is Map<String, dynamic> ? Map<String, dynamic>.from(review['request'] as Map) : null;
      final buffer = StringBuffer();
      if (request['action'] == 'REMOVE') {
        buffer.write('إيقاف العرض ${serverText(request, 'offerId')}');
      } else {
        buffer.write('إنشاء عرض «${request['title']}» بسعر ${serverMoney(request['offerPrice'])}');
        if (product != null) buffer.write(' على ${serverText(product, 'name')}');
        if (proposal != null && proposal['discountPercent'] != null) {
          buffer.write(' (خصم ${proposal['discountPercent']}%)');
        }
      }
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.xl)),
          title: const Text('معاينة العرض الموقعة', style: TextStyle(fontWeight: FontWeight.w900)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(buffer.toString(), style: const TextStyle(fontSize: 13, height: 1.5)),
              const SizedBox(height: 8),
              Text(
                'الكتابة القديمة موقوفة — هذا المسار الوحيد المعتمد. انتهاء المعاينة: ${serverText(review, 'expiresAt')}',
                style: const TextStyle(fontSize: 11, color: Colors.grey),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('تراجع')),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md))),
              child: const Text('تأكيد وتنفيذ', style: TextStyle(fontWeight: FontWeight.w900)),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
      if (reviewedRequest == null) throw Exception('تعذر تثبيت طلب العرض من المعاينة');
      await api.offerWrite(
        request: reviewedRequest,
        quoteToken: quoteToken,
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
    return ServerPage(
      title: 'العروض الترويجية (خادمية)',
      actions: [
        IconButton(
          tooltip: 'تحديث',
          onPressed: busy ? null : () => run(load),
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
      floatingActionButton: store != null
          ? FloatingActionButton.extended(
              onPressed: busy || !canCreate ? null : _createOffer,
              icon: const Icon(Icons.add_rounded),
              label: const Text('عرض جديد', style: TextStyle(fontWeight: FontWeight.w900)),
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
                    title: 'عملية عرض',
                    receiptSummary: (r) => 'أُكّد ${r['action'] == 'SAVE' ? 'إنشاء' : 'إيقاف'} العرض — الإيصال موقّع بسجل التغيير',
                    onResolved: () {
                      if (mounted) setState(() => opKey = null);
                    },
                  ),
                MerchantStorePicker(stores: stores, selected: store?.id, onChanged: selectStore),
                const SizedBox(height: 12),
                if (store != null) ...[
                  if (offersRes != null)
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        StatusChip('العملة: ${serverText(offersRes!, 'currency')}', tone: 'info', small: true),
                        StatusChip(canCreate ? 'إنشاء متاح' : 'الإنشاء يحتاج نشاطاً نشطاً ومالكاً موثقاً', tone: canCreate ? 'ok' : 'warn', small: true),
                        StatusChip(offersRes?['reviewedRemoveAvailable'] == true ? 'الإيقاف متاح' : 'الإيقاف مقيد', tone: offersRes?['reviewedRemoveAvailable'] == true ? 'ok' : 'mute', small: true),
                        if (offersRes?['truncated'] == true) const StatusChip('السجل مختزل (200)', tone: 'warn', small: true),
                      ],
                    ),
                  const SizedBox(height: 12),
                  const ServerSectionHeader(
                    title: 'عروض متجري',
                    icon: Icons.local_offer_rounded,
                    subtitle: 'عرض سعر واحد لكل منتج — العرض الأحدث يسبق الأقدم عند التعارض',
                  ),
                  const SizedBox(height: 4),
                  if (offers.isEmpty && !busy)
                    const ServerEmpty(title: 'لا توجد عروض بعد', icon: Icons.local_offer_outlined),
                  ...offers.map((o) {
                    final live = o['live'] == true;
                    final supported = o['supportedForCheckout'] == true;
                    final block = serverText(o, 'blockReason');
                    return ServerCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            Container(
                              width: 30,
                              height: 30,
                              decoration: BoxDecoration(color: A2Z.softBgOf(context), borderRadius: BorderRadius.circular(9)),
                              child: Icon(Icons.local_offer_rounded, size: 16, color: A2Z.primaryOf(context)),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '${serverText(o, 'title')}${serverText(o, 'badgeText').isEmpty ? '' : ' — ${serverText(o, 'badgeText')}'}',
                                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: A2Z.inkOf(context)),
                              ),
                            ),
                            StatusChip(
                              live ? 'حي' : (serverText(o, 'active') == 'true' || o['active'] == true ? 'مسجل' : 'متوقف'),
                              tone: live ? 'ok' : (o['active'] == true ? 'info' : 'mute'),
                              small: true,
                            ),
                          ]),
                          const SizedBox(height: 6),
                          ServerInfoRow(label: 'المنتج', value: serverText(o, 'productName').isEmpty ? '—' : serverText(o, 'productName'), icon: Icons.inventory_2_outlined),
                          ServerInfoRow(label: 'سعر العرض', value: serverMoney(o['offerPrice']), icon: Icons.payments_outlined),
                          if (serverText(o, 'effectiveOfferPrice').isNotEmpty)
                            ServerInfoRow(label: 'السعر الفعال', value: serverMoney(o['effectiveOfferPrice']), valueColor: A2Z.okOf(context), icon: Icons.trending_down_rounded),
                          if (serverText(o, 'basePrice').isNotEmpty)
                            ServerInfoRow(label: 'السعر الأساسي', value: serverMoney(o['basePrice']), icon: Icons.price_change_outlined),
                          if (serverInt(o['discountPercent']) > 0)
                            ServerInfoRow(label: 'الخصم', value: '${serverInt(o['discountPercent'])}%', icon: Icons.percent_rounded),
                          ServerInfoRow(label: 'المبيعات', value: '${serverInt(o['soldCount'])}', icon: Icons.point_of_sale_rounded),
                          ServerInfoRow(label: 'البداية', value: serverText(o, 'startsAt').split('T').first, icon: Icons.event_rounded),
                          ServerInfoRow(label: 'النهاية', value: serverText(o, 'expiresAt').split('T').first, icon: Icons.event_busy_rounded),
                          if (block.isNotEmpty)
                            ServerInfoRow(label: 'قيد الدفع', value: block, valueColor: A2Z.warnOf(context), icon: Icons.lock_outline_rounded),
                          if (!supported && block.isEmpty)
                            ServerInfoRow(label: 'الدفع', value: 'غير مدعوم بالسلة حالياً', valueColor: A2Z.ink3Of(context), icon: Icons.info_outline_rounded),
                          const SizedBox(height: 8),
                          if (o['reviewedRemoveAvailable'] == true)
                            ServerSecondaryButton(
                              label: 'إيقاف العرض (مسار معاينة)',
                              icon: Icons.stop_circle_outlined,
                              onPressed: busy ? null : () => _stopOffer(o),
                            ),
                        ],
                      ),
                    );
                  }),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _OfferForm extends StatefulWidget {
  const _OfferForm({required this.store, required this.products, required this.currency});
  final ServerStoreRow store;
  final List<Map<String, dynamic>> products;
  final String currency;

  @override
  State<_OfferForm> createState() => _OfferFormState();
}

class _OfferFormState extends State<_OfferForm> {
  late String? productId;
  final title = TextEditingController(), desc = TextEditingController(), badge = TextEditingController(text: 'عرض خاص'),
      price = TextEditingController();
  late DateTime startsAt = DateTime.now().subtract(const Duration(hours: 1));
  late int days = 7;

  @override
  void dispose() {
    title.dispose();
    desc.dispose();
    badge.dispose();
    price.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final choices = <String, String>{
      for (final p in widget.products) serverText(p, 'id'): serverText(p, 'name'),
    };
    final selectedProduct = products.firstWhere((p) => serverText(p, 'id') == productId, orElse: () => const {});
    final basePrice = double.tryParse(serverMoney(selectedProduct['price'])) ?? 0;
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.xl)),
      title: const Text('عرض ترويجي جديد', style: TextStyle(fontWeight: FontWeight.w900)),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DropdownButtonFormField<String>(
                initialValue: productId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'المنتج *', prefixIcon: Icon(Icons.inventory_2_outlined)),
                items: choices.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis))).toList(),
                onChanged: (v) => setState(() => productId = v),
              ),
              const SizedBox(height: 6),
              if (basePrice > 0)
                Text('سعره الأساسي: $basePrice ${widget.currency}', style: const TextStyle(fontSize: 11.5, color: Colors.grey)),
              const SizedBox(height: 8),
              TextField(controller: title, decoration: const InputDecoration(labelText: 'عنوان العرض *', prefixIcon: Icon(Icons.title_rounded))),
              const SizedBox(height: 8),
              TextField(controller: desc, decoration: const InputDecoration(labelText: 'الوصف', prefixIcon: Icon(Icons.notes_outlined))),
              const SizedBox(height: 8),
              TextField(controller: badge, decoration: const InputDecoration(labelText: 'شارة (مثال: عرض خاص)', prefixIcon: Icon(Icons.badge_outlined))),
              const SizedBox(height: 8),
              TextField(
                controller: price,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: 'سعر العرض * (${widget.currency})', prefixIcon: const Icon(Icons.payments_outlined)),
              ),
              const SizedBox(height: 10),
              Text('المدة: $days ${days == 1 ? 'يوم' : days == 2 ? 'يومان' : days <= 10 ? 'أيام' : 'يوماً'}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13)),
              Slider(
                value: days.toDouble(),
                min: 1,
                max: 30,
                divisions: 29,
                label: '$days',
                onChanged: (v) => setState(() => days = v.round()),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
        FilledButton(
          onPressed: () {
            if (productId == null) return;
            final offerPrice = price.text.trim();
            if ((double.tryParse(offerPrice) ?? 0) <= 0) return;
            if (basePrice > 0 && (double.tryParse(offerPrice) ?? 0) >= basePrice) return;
            if (title.text.trim().isEmpty) return;
            Navigator.pop(context, {
              'action': 'SAVE',
              'storeId': widget.store.id,
              'branchWalletId': widget.store.branchWalletId,
              'productId': productId,
              'title': title.text.trim(),
              'desc': desc.text.trim(),
              'badgeText': badge.text.trim().isEmpty ? 'عرض خاص' : badge.text.trim(),
              'offerPrice': offerPrice,
              'startsAt': _isoUtc(DateTime.now().subtract(const Duration(hours: 1))),
              'expiresAt': _isoUtc(DateTime.now().add(Duration(days: days))),
            });
          },
          style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md))),
          child: const Text('معاينة العرض', style: TextStyle(fontWeight: FontWeight.w900)),
        ),
      ],
    );
  }

  List<Map<String, dynamic>> get products => widget.products;
}
