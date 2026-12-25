// ============================================================
// A2Z HORIZON — شاشة المنتجات الخادمية للتاجر
// تغطي: my-products، products-published/product-published + تعديلات
// البيانات/الكميات/التسعير المعتمدة، مسودات المنتجات الرباعية،
// قائمة التسعير، والبحث بتشكيلة الباركود.
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme.dart';
import '../../data/api/merchant_api.dart';
import '../../state/app_state.dart';
import '../common/server_ui_kit.dart';
import '../common/widgets.dart' show StatusChip;
import '../customer/server_market_view.dart' show serverSelect;
import 'server_merchant_shared.dart';

/// تنسيق سعر حسب دقة العملة (الريال صحيح، والباقي خانتان).
String merchantMoneyInput(String currency, String raw) {
  final t = raw.trim();
  final value = double.tryParse(t) ?? 0;
  final d = currency == 'YER' ? value.round() : (value * 100).round() / 100;
  final s = d.toStringAsFixed(currency == 'YER' ? 0 : 2);
  return s.endsWith('.00') ? s.substring(0, s.length - 3) : s;
}

/// هل النص سعر سليم أكبر من صفر؟
bool merchantMoneyOk(String raw) => (double.tryParse(raw.trim()) ?? 0) > 0;

class ServerProductsView extends StatefulWidget {
  const ServerProductsView({super.key, this.initialStoreId});
  final String? initialStoreId;

  @override
  State<ServerProductsView> createState() => _ServerProductsViewState();
}

class _ServerProductsViewState extends State<ServerProductsView>
    with MerchantServerScreenState {
  final api = MerchantApi.instance;
  List<ServerStoreRow> stores = [];
  ServerStoreRow? store;
  String mode = 'catalog'; // catalog | editor | drafts | pricing | barcode
  String search = '';

  List<Map<String, dynamic>> catalog = [], published = [], draftsList = [], pricingRows = [];
  Map<String, dynamic>? barcodeResult;
  String? barcodeQuery;
  final barcodeCtrl = TextEditingController();

  String? opKey;
  Future<Map<String, dynamic>> Function(String)? opStatus;

  @override
  void dispose() {
    barcodeCtrl.dispose();
    super.dispose();
  }

  Future<void> load() async {
    final res = await api.myStores();
    if (!sessionValid) return;
    setState(() => stores = merchantStoresOf(res));
    final target = stores.any((s) => s.id == (store?.id ?? widget.initialStoreId))
        ? (store?.id ?? widget.initialStoreId)
        : (stores.isEmpty ? null : stores.first.id);
    store = stores.isEmpty ? null : stores.firstWhere((s) => s.id == target, orElse: () => stores.first);
    if (store != null) await fetchMode();
  }

  Future<void> selectStore(ServerStoreRow? s) async {
    if (s == null || busy) return;
    setState(() {
      store = s;
      catalog = [];
      published = [];
      draftsList = [];
      pricingRows = [];
      barcodeResult = null;
      opKey = null;
      opStatus = null;
    });
    await run(fetchMode);
  }

  Future<void> fetchMode() async {
    if (store == null) return;
    switch (mode) {
      case 'catalog':
        final res = await api.myProducts(store!.id);
        if (sessionValid) setState(() => catalog = serverRows(res['products']));
        break;
      case 'editor':
        final res = await api.productsPublished(store!.id, store!.branchWalletId);
        if (sessionValid) setState(() => published = serverRows(res['products']));
        break;
      case 'drafts':
        final res = await api.productDrafts(store!.id, store!.branchWalletId);
        if (sessionValid) setState(() => draftsList = serverRows(res['drafts']));
        break;
      case 'pricing':
        final res = await api.pricingList(store!.id);
        if (sessionValid) setState(() => pricingRows = serverRows(res['products']));
        break;
      case 'barcode':
        if (barcodeQuery != null && barcodeQuery!.isNotEmpty) {
          await lookupBarcode();
        }
        break;
    }
  }

  Future<void> lookupBarcode() async {
    final code = barcodeCtrl.text.trim();
    if (code.isEmpty) return;
    setState(() {
      barcodeQuery = code;
      barcodeResult = null;
    });
    await run(() async {
      final res = await api.variantBarcode(store!.id, code);
      if (sessionValid) setState(() => barcodeResult = res);
    });
  }

  Future<void> openEditor(Map<String, dynamic> row) async {
    final key = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => _PublishedProductEditor(store: store!, productId: serverText(row, 'id')),
      ),
    );
    if (key != null) {
      setState(() {
        opKey = key;
        opStatus = api.productPublishedOperationStatus;
      });
      await run(fetchMode);
    }
  }

  Future<void> openDraft([Map<String, dynamic>? draftRow]) async {
    final key = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => _ProductDraftEditor(
          store: store!,
          initialDraft: draftRow,
        ),
      ),
    );
    if (key != null) {
      setState(() {
        opKey = key;
        opStatus = api.productDraftOperationStatus;
      });
      await run(fetchMode);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (context.watch<AppState>().me?.id == null) {
      return const Scaffold(body: Center(child: Text('انتهت جلسة الحساب')));
    }
    final locked = busy;
    return ServerPage(
      title: 'إدارة المنتجات (خادمية)',
      actions: [
        IconButton(
          tooltip: 'تحديث',
          onPressed: busy ? null : () => run(load),
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
      floatingActionButton: mode == 'drafts' && store != null
          ? FloatingActionButton.extended(
              onPressed: busy ? null : () => openDraft(),
              icon: const Icon(Icons.add_rounded),
              label: const Text('مسودة جديدة', style: TextStyle(fontWeight: FontWeight.w900)),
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
                if (error != null) Semantics(liveRegion: true, child: ServerNotice(message: error!)),
                if (opKey != null && opStatus != null)
                  MerchantOpBanner(
                    operationKey: opKey!,
                    statusFn: opStatus!,
                    title: 'عملية منتج',
                    receiptSummary: (r) {
                      final product = r['product'];
                      if (product is Map) {
                        return 'أُكّدت العملية على «${product['name']}» — البصمة الجديدة: ${product['snapshot']}';
                      }
                      if (r['draft'] is Map) {
                        final d = r['draft'] as Map;
                        return 'مسودة «${d['metadata']?['name'] ?? ''}» — الحالة: ${d['state']}';
                      }
                      return 'تم تأكيد العملية بنجاح';
                    },
                    onResolved: () {
                      if (mounted) setState(() => opKey = null);
                    },
                    onRetry: () => run(fetchMode),
                  ),
                MerchantStorePicker(stores: stores, selected: store?.id, onChanged: selectStore),
                const SizedBox(height: 12),
                serverSelect(
                  context,
                  'القسم',
                  mode,
                  const {
                    'catalog': 'قائمة المتجر الكاملة',
                    'editor': 'محرر المنتجات المنشورة',
                    'drafts': 'مسودات المنتجات',
                    'pricing': 'شرائح التسعير والكلفة',
                    'barcode': 'بحث تشكيلة بالباركود',
                  },
                  locked ? null : (v) => run(() async {
                        if (v == null) return;
                        setState(() {
                          mode = v;
                          barcodeResult = null;
                        });
                        await fetchMode();
                      }),
                  Icons.category_outlined,
                ),
                const SizedBox(height: 14),
                if (store != null) ..._modeBody(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _modeBody() {
    switch (mode) {
      case 'catalog':
        return _catalogBody();
      case 'editor':
        return _editorBody();
      case 'drafts':
        return _draftsBody();
      case 'pricing':
        return _pricingBody();
      case 'barcode':
        return _barcodeBody();
    }
    return const [];
  }

  // ---------------- قائمة المتجر الكاملة (my-products) ----------------
  List<Widget> _catalogBody() {
    return [
      const ServerSectionHeader(
        title: 'أصناف قائمة متجري',
        icon: Icons.restaurant_menu_rounded,
        subtitle: 'كل الأصناف مع أقسامها وحالتها وسعر التكلفة (مسار التاجر فقط)',
      ),
      const SizedBox(height: 4),
      if (catalog.isEmpty && !busy)
        const ServerEmpty(title: 'لا توجد أصناف في هذا المتجر', icon: Icons.restaurant_menu_outlined),
      ...catalog.where((p) => serverText(p, 'displayName').contains(search)).map((p) {
        final active = p['isActive'] == true;
        return ServerCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Text('${p['emoji'] ?? ''} ', style: const TextStyle(fontSize: 18)),
                Expanded(
                  child: Text(
                    serverText(p, 'displayName'),
                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: A2Z.inkOf(context)),
                  ),
                ),
                StatusChip(active ? 'مفعل' : 'موقوف', tone: active ? 'ok' : 'mute', small: true),
              ]),
              const SizedBox(height: 6),
              ServerInfoRow(
                label: 'سعر التجزئة',
                value: '${serverMoney(p['price'])} ${serverText(p, 'unit')} • ${serverText(store!.row, 'currency')}',
                icon: Icons.payments_outlined,
              ),
              ServerInfoRow(label: 'القسم', value: serverText(p, 'sectionName').isEmpty ? 'بلا قسم' : serverText(p, 'sectionName'), icon: Icons.dashboard_outlined),
              ServerInfoRow(label: 'الرصيد', value: '${p['stock']} خطوة', icon: Icons.layers_outlined),
              ServerInfoRow(label: 'سعر التكلفة', value: serverMoney(p['costPrice']), icon: Icons.calculate_outlined),
              if (serverText(p, 'barcode').isNotEmpty)
                ServerInfoRow(label: 'الباركود', value: serverText(p, 'barcode'), icon: Icons.qr_code_2_rounded),
            ],
          ),
        );
      }),
    ];
  }

  // ---------------- محرر المنتجات المنشورة ----------------
  List<Widget> _editorBody() {
    return [
      const ServerSectionHeader(
        title: 'المنتجات المنشورة',
        icon: Icons.edit_note_rounded,
        subtitle: 'تعديل البيانات والكميات والتسعير بمسارات معتمدة بصمة قبل التعديل',
      ),
      const SizedBox(height: 4),
      if (published.isEmpty && !busy)
        const ServerEmpty(title: 'لا توجد منتجات منشورة بعد', icon: Icons.edit_note_rounded),
      ...published.map((p) {
        final blockedPricing = serverText(p, 'pricingBlockReason');
        return ServerCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Expanded(
                  child: Text(
                    serverText(p, 'name'),
                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: A2Z.inkOf(context)),
                  ),
                ),
                StatusChip(p['isActive'] == true ? 'منشور' : 'موقوف', tone: p['isActive'] == true ? 'ok' : 'mute', small: true),
              ]),
              const SizedBox(height: 6),
              ServerInfoRow(label: 'سعر التجزئة', value: serverMoney(p['price']), icon: Icons.payments_outlined),
              ServerInfoRow(label: 'الرصيد', value: '${p['stock']} خطوة', icon: Icons.layers_outlined),
              ServerInfoRow(
                label: 'التشكيلات الفعالة',
                value: '${serverInt(p['variantCount'])}',
                icon: Icons.category_outlined,
              ),
              if (blockedPricing.isNotEmpty)
                ServerInfoRow(
                  label: 'قيد التسعير',
                  value: blockedPricing,
                  valueColor: A2Z.warnOf(context),
                  icon: Icons.lock_outline_rounded,
                ),
              const SizedBox(height: 8),
              ServerPrimaryButton(
                label: 'فتح محرر المنتج',
                icon: Icons.edit_outlined,
                onPressed: busy ? null : () => openEditor(p),
              ),
            ],
          ),
        );
      }),
    ];
  }

  // ---------------- المسودات ----------------
  List<Widget> _draftsBody() {
    return [
      const ServerSectionHeader(
        title: 'مسودات المنتجات',
        icon: Icons.drafts_outlined,
        subtitle: 'خطوات معتمدة: البيانات ← الكميات ← التسعير ← النشر',
      ),
      const SizedBox(height: 4),
      if (draftsList.isEmpty && !busy)
        const ServerEmpty(title: 'لا توجد مسودات', icon: Icons.drafts_outlined),
      ...draftsList.map((d) {
        final metadata = d['metadata'] is Map ? Map<String, dynamic>.from(d['metadata'] as Map) : <String, dynamic>{};
        final stateLabel = const {
          'METADATA': 'البيانات',
          'QUANTITIES': 'الكميات',
          'PRICED': 'مكتمل التسعير',
          'PUBLISHED': 'منشورة',
        }[serverText(d, 'state')] ??
            serverText(d, 'state');
        return ServerCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Expanded(
                  child: Text(
                    serverText(metadata, 'name'),
                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: A2Z.inkOf(context)),
                  ),
                ),
                StatusChip(stateLabel, tone: d['publishAvailable'] == true ? 'ok' : 'info', small: true),
              ]),
              const SizedBox(height: 6),
              if (serverText(d, 'publishBlockReason').isNotEmpty)
                ServerInfoRow(
                  label: 'ما يمنع النشر',
                  value: serverText(d, 'publishBlockReason'),
                  valueColor: A2Z.warnOf(context),
                  icon: Icons.lock_outline_rounded,
                ),
              ServerInfoRow(label: 'المراجعة', value: 'نسخة ${d['revision']}', icon: Icons.history_rounded),
              const SizedBox(height: 8),
              if (serverText(d, 'state') != 'PUBLISHED')
                ServerPrimaryButton(
                  label: 'متابعة المسودة',
                  icon: Icons.edit_outlined,
                  onPressed: busy ? null : () => openDraft(d),
                ),
              if (serverText(d, 'state') == 'PUBLISHED' && serverText(d, 'publishedProductId').isNotEmpty)
                ServerInfoRow(label: 'المنتج المنشور', value: serverText(d, 'publishedProductId'), icon: Icons.check_circle_outline_rounded),
            ],
          ),
        );
      }),
    ];
  }

  // ---------------- شرائح التسعير ----------------
  List<Widget> _pricingBody() {
    return [
      const ServerSectionHeader(
        title: 'شرائح التسعير والكلفة',
        icon: Icons.price_check_outlined,
        subtitle: 'تجزئة/جملة/جملة الجملة وسعر التكلفة لحساب الهامش',
      ),
      const SizedBox(height: 4),
      ServerNotice(
        message:
            'كتابة pricing-update القديمة موقوفة نهائياً على الخادم — التعديل المعتمد من محرر المنتجات المنشورة (تعديل التسعير).',
        error: false,
      ),
      if (pricingRows.isEmpty && !busy)
        const ServerEmpty(title: 'لا توجد أسعار مسجلة', icon: Icons.price_check_outlined),
      ...pricingRows.map((p) {
        final cost = double.tryParse('${p['costPrice'] ?? 0}') ?? 0;
        final retail = double.tryParse(serverMoney(p['price'])) ?? 0;
        final margin = retail > 0 ? ((retail - cost) / retail * 100).toStringAsFixed(1) : '—';
        return ServerCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                serverText(p, 'displayName').isEmpty ? serverText(p, 'name') : serverText(p, 'displayName'),
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: A2Z.inkOf(context)),
              ),
              const SizedBox(height: 6),
              ServerInfoRow(label: 'تجزئة', value: serverMoney(p['price']), icon: Icons.payments_outlined),
              ServerInfoRow(
                label: 'جملة (≥ ${p['wholesaleMinQty'] ?? 6})',
                value: p['wholesalePrice'] == null ? '—' : serverMoney(p['wholesalePrice']),
                icon: Icons.sell_outlined,
              ),
              ServerInfoRow(
                label: 'جملة الجملة (≥ ${p['bulkMinQty'] ?? 24})',
                value: p['bulkPrice'] == null ? '—' : serverMoney(p['bulkPrice']),
                icon: Icons.storefront_outlined,
              ),
              ServerInfoRow(label: 'التكلفة', value: serverMoney(p['costPrice']), icon: Icons.calculate_outlined),
              ServerInfoRow(
                label: 'هامش التجزئة',
                value: '$margin%',
                valueColor: A2Z.okOf(context),
                icon: Icons.trending_up_rounded,
              ),
            ],
          ),
        );
      }),
    ];
  }

  // ---------------- بحث الباركود ----------------
  List<Widget> _barcodeBody() {
    return [
      const ServerSectionHeader(
        title: 'بحث تشكيلة بالباركود',
        icon: Icons.qr_code_2_rounded,
        subtitle: 'تحديد الصنف والتشكيلة من كود المسح — الكاشير والزبون',
      ),
      const SizedBox(height: 10),
      TextField(
        controller: barcodeCtrl,
        onSubmitted: (_) => lookupBarcode(),
        keyboardType: TextInputType.text,
        decoration: InputDecoration(
          labelText: 'باركود التشكيلة',
          prefixIcon: const Icon(Icons.qr_code_2_rounded),
          filled: true,
          fillColor: A2Z.softBgOf(context),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(A2ZRadius.md)),
        ),
      ),
      const SizedBox(height: 10),
      ServerPrimaryButton(
        label: 'بحث في المتجر',
        icon: Icons.search_rounded,
        onPressed: busy || store == null ? null : lookupBarcode,
      ),
      const SizedBox(height: 12),
      if (barcodeResult != null) _barcodeResultCard(),
      if (barcodeResult == null && barcodeQuery != null && !busy)
        const ServerEmpty(title: 'لا نتائج بعد — أدخل كوداً صحيحاً', icon: Icons.qr_code_2_rounded),
    ];
  }

  Widget _barcodeResultCard() {
    final res = barcodeResult!;
    final variant = res['variant'] is Map ? Map<String, dynamic>.from(res['variant'] as Map) : null;
    final product = res['product'] is Map ? Map<String, dynamic>.from(res['product'] as Map) : null;
    return ServerCard(
      borderColor: A2Z.okOf(context).withValues(alpha: 0.4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            serverText(res, 'storeName'),
            style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context), fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            product == null ? 'صنف' : serverText(product, 'displayName'),
            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: A2Z.inkOf(context)),
          ),
          if (variant != null) ...[
            const SizedBox(height: 6),
            ServerInfoRow(label: 'التشكيلة', value: serverText(variant, 'label'), icon: Icons.category_outlined),
            ServerInfoRow(
              label: 'السعر',
              value: variant['price'] == null ? serverMoney(product?['price']) : serverMoney(variant['price']),
              icon: Icons.payments_outlined,
            ),
            ServerInfoRow(label: 'خطوات المخزون', value: '${variant['stockSteps']}', icon: Icons.layers_outlined),
            ServerInfoRow(label: 'فرق السعر', value: serverMoney(variant['priceDelta']), icon: Icons.swap_vert_rounded),
          ],
        ],
      ),
    );
  }
}

// ============================================================
// محرر منتج منشور: البيانات / الكميات / التسعير — بصمة قبل كل تعديل
// ============================================================
class _PublishedProductEditor extends StatefulWidget {
  const _PublishedProductEditor({required this.store, required this.productId});
  final ServerStoreRow store;
  final String productId;

  @override
  State<_PublishedProductEditor> createState() => _PublishedProductEditorState();
}

class _PublishedProductEditorState extends State<_PublishedProductEditor>
    with MerchantServerScreenState {
  final api = MerchantApi.instance;
  Map<String, dynamic>? product;
  List<Map<String, dynamic>> sections = [], categories = [];

  final name = TextEditingController(), description = TextEditingController(),
      sizeName = TextEditingController(), categoryCtrl = TextEditingController(),
      barcode = TextEditingController();
  String? sectionId, categoryId;
  bool isActive = true;
  final minAlertCtrl = TextEditingController(text: '0');

  final retail = TextEditingController(),
      wholesale = TextEditingController(),
      bulk = TextEditingController(),
      cost = TextEditingController(),
      unitWholesale = TextEditingController();
  bool isSpecialPrice = false;
  final Map<String, TextEditingController> variantPrices = {};

  final Map<String, TextEditingController> variantQty = {};
  final baseStock = TextEditingController(text: '0');

  String? opKey;

  @override
  void dispose() {
    name.dispose();
    description.dispose();
    sizeName.dispose();
    categoryCtrl.dispose();
    barcode.dispose();
    retail.dispose();
    wholesale.dispose();
    bulk.dispose();
    cost.dispose();
    unitWholesale.dispose();
    baseStock.dispose();
    minAlertCtrl.dispose();
    for (final c in variantPrices.values) {
      c.dispose();
    }
    for (final c in variantQty.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> load() async {
    final res = await api.productPublished(widget.store.id, widget.store.branchWalletId, widget.productId);
    if (!sessionValid) return;
    final p = res['product'] is Map ? Map<String, dynamic>.from(res['product'] as Map) : null;
    setState(() => product = p);
    if (p != null) _fillForm(p);
    await _loadRefs();
  }

  Future<void> _loadRefs() async {
    final secs = await api.sectionsList(widget.store.id);
    if (!sessionValid) return;
    setState(() => sections = serverRows(secs['sections']));
    try {
      final cats = await api.categoryList(widget.store.id);
      if (sessionValid) setState(() => categories = serverRows(cats['categories']));
    } catch (_) {}
  }

  void _fillForm(Map<String, dynamic> p) {
    name.text = serverText(p, 'name');
    description.text = serverText(p, 'description');
    sizeName.text = serverText(p, 'sizeName');
    categoryCtrl.text = serverText(p, 'category');
    barcode.text = serverText(p, 'barcode');
    isActive = p['isActive'] == true;
    minAlertCtrl.text = '${serverInt(p['minStockAlert'])}';
    sectionId = p['sectionId'] == null ? null : serverText(p, 'sectionId');
    categoryId = p['categoryId'] == null ? null : serverText(p, 'categoryId');
    isSpecialPrice = p['isSpecialPrice'] == true;
    baseStock.text = '${p['stock'] ?? 0}';
    retail.text = serverMoney(p['price']);
    wholesale.text = p['wholesalePrice'] == null ? '' : serverMoney(p['wholesalePrice']);
    bulk.text = p['bulkPrice'] == null ? '' : serverMoney(p['bulkPrice']);
    cost.text = serverMoney(p['costPrice']);
    for (final v in serverRows(p['variants']).where((v) => v['isActive'] == true)) {
      final id = serverText(v, 'id');
      variantPrices[id] = TextEditingController(text: serverMoney(v['price'] ?? p['price']));
      variantQty[id] = TextEditingController(text: '${v['stockSteps'] ?? 0}');
    }
  }

  Future<void> _submitMetadata() async {
    if (product == null) return;
    await run(() async {
      final key = MerchantApi.newKey();
      final res = await api.productPublishedMetadata(
        storeId: widget.store.id,
        branchWalletId: widget.store.branchWalletId,
        productId: widget.productId,
        expectedSnapshot: serverText(product!, 'snapshot'),
        metadata: {
          'name': name.text.trim(),
          'description': description.text.trim().isEmpty ? null : description.text.trim(),
          'sizeName': sizeName.text.trim().isEmpty ? null : sizeName.text.trim(),
          'category': categoryCtrl.text.trim().isEmpty ? 'عام' : categoryCtrl.text.trim(),
          'sectionId': sectionId,
          'categoryId': categoryId,
          'barcode': barcode.text.trim().isEmpty ? null : barcode.text.trim(),
          'minStockAlert': int.tryParse(minAlertCtrl.text.trim()) ?? 0,
          'isActive': isActive,
        },
        idempotencyKey: key,
      );
      if (res['product'] is Map) {
        setState(() => product = Map<String, dynamic>.from(res['product'] as Map));
      }
      if (!mounted) return;
      setState(() => opKey = key);
      toastMessage('حُفظت بيانات المنتج');
    });
  }

  Future<void> _submitQuantities() async {
    if (product == null) return;
    await run(() async {
      final variants = serverRows(product!['variants']).where((v) => v['isActive'] == true).toList();
      final variantQuantities = <Map<String, dynamic>>[];
      for (final v in variants) {
        final id = serverText(v, 'id');
        final n = int.tryParse(variantQty[id]?.text ?? '') ?? -1;
        if (n < 0) throw Exception('أدخل كميات صحيحة لكل التشكيلات');
        variantQuantities.add({'variantId': id, 'stockSteps': n});
      }
      final base = variants.isEmpty ? (int.tryParse(baseStock.text.trim()) ?? -1) : 0;
      if (base < 0) throw Exception('أدخل الكمية الإجمالية');
      final key = MerchantApi.newKey();
      final res = await api.productPublishedQuantities(
        storeId: widget.store.id,
        branchWalletId: widget.store.branchWalletId,
        productId: widget.productId,
        expectedSnapshot: serverText(product!, 'snapshot'),
        baseStock: base,
        variantQuantities: variantQuantities,
        idempotencyKey: key,
      );
      if (res['product'] is Map) {
        setState(() => product = Map<String, dynamic>.from(res['product'] as Map));
      }
      if (!mounted) return;
      setState(() => opKey = key);
      toastMessage('سُوّيت الكميات عبر محرك المخزون');
    });
  }

  Future<void> _submitPricing() async {
    if (product == null) return;
    await run(() async {
      final currency = widget.store.currency;
      if (!merchantMoneyOk(retail.text)) throw Exception('أدخل سعر تجزئة صحيحاً');
      final variants = serverRows(product!['variants']).where((v) => v['isActive'] == true).toList();
      final vPrices = <Map<String, dynamic>>[];
      double? minPrice;
      for (final v in variants) {
        final id = serverText(v, 'id');
        final raw = variantPrices[id]?.text ?? '';
        if (!merchantMoneyOk(raw)) throw Exception('أدخل سعراً صحيحاً لكل تشكيلة');
        final price = merchantMoneyInput(currency, raw);
        final value = double.tryParse(price) ?? 0;
        minPrice = minPrice == null ? value : (value < minPrice ? value : minPrice);
        vPrices.add({'variantId': id, 'price': price});
      }
      final retailValue = double.tryParse(merchantMoneyInput(currency, retail.text)) ?? 0;
      if (variants.isNotEmpty && (minPrice! < retailValue)) {
        throw Exception('سعر الأساس يجب أن يساوي أقل سعر تشكيلة');
      }
      final key = MerchantApi.newKey();
      final res = await api.productPublishedPricing(
        storeId: widget.store.id,
        branchWalletId: widget.store.branchWalletId,
        productId: widget.productId,
        expectedSnapshot: serverText(product!, 'snapshot'),
        pricing: {
          'currency': currency,
          'retailPrice': merchantMoneyInput(currency, retail.text),
          'wholesalePrice': wholesale.text.trim().isEmpty ? null : merchantMoneyInput(currency, wholesale.text),
          'wholesaleMinQty': 6,
          'bulkPrice': bulk.text.trim().isEmpty ? null : merchantMoneyInput(currency, bulk.text),
          'bulkMinQty': 24,
          'unitWholesale': unitWholesale.text.trim().isEmpty ? null : unitWholesale.text.trim(),
          'costPrice': int.tryParse(cost.text.trim()) ?? 0,
          'isSpecialPrice': isSpecialPrice,
          'variantPrices': vPrices,
        },
        idempotencyKey: key,
      );
      if (res['product'] is Map) {
        setState(() => product = Map<String, dynamic>.from(res['product'] as Map));
      }
      if (!mounted) return;
      setState(() => opKey = key);
      toastMessage('حُفظ التسعير');
    });
  }

  void toastMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (context.watch<AppState>().me?.id == null) {
      return const Scaffold(body: Center(child: Text('انتهت جلسة الحساب')));
    }
    return ServerPage(
      title: 'محرر: ${product == null ? '...' : serverText(product!, 'name')}',
      actions: [
        IconButton(
          tooltip: 'تحديث',
          onPressed: busy ? null : () => run(load),
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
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
                    statusFn: api.productPublishedOperationStatus,
                    title: 'تعديل منتج منشور',
                    receiptSummary: (r) => 'أُكّد التعديل — العملية: ${r['operation']} • حركات: ${(r['movementIds'] as List?)?.length ?? 0}',
                    onResolved: () {
                      if (mounted) setState(() => opKey = null);
                    },
                  ),
                if (product == null && !busy)
                  const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()))
                else if (product != null) ...[
                  _capsBanner(),
                  const SizedBox(height: 10),
                  _metadataCard(),
                  const SizedBox(height: 10),
                  _quantitiesCard(),
                  const SizedBox(height: 10),
                  _pricingCard(),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _capsBanner() {
    final p = product!;
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      children: [
        StatusChip(
          p['metadataAvailable'] == true ? 'بيانات قابلة للتعديل' : 'البيانات تحتاج محرراً مخصصاً',
          tone: p['metadataAvailable'] == true ? 'ok' : 'warn',
          small: true,
        ),
        StatusChip(
          p['quantitiesAvailable'] == true ? 'الكميات متاحة' : (serverText(p, 'quantitiesBlockReason').isEmpty ? 'الكميات مغلقة' : serverText(p, 'quantitiesBlockReason')),
          tone: p['quantitiesAvailable'] == true ? 'ok' : 'warn',
          small: true,
        ),
        StatusChip(
          p['pricingAvailable'] == true ? 'التسعير متاح' : (serverText(p, 'pricingBlockReason').isEmpty ? 'التسعير مغلق' : serverText(p, 'pricingBlockReason')),
          tone: p['pricingAvailable'] == true ? 'ok' : 'warn',
          small: true,
        ),
      ],
    );
  }

  InputDecoration fieldDecoration(String label, IconData icon) => InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon),
        filled: true,
        fillColor: A2Z.softBgOf(context),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(A2ZRadius.md)),
      );

  Widget _metadataCard() {
    return ServerCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const ServerSectionHeader(title: 'بيانات المنتج', icon: Icons.badge_outlined),
          const SizedBox(height: 10),
          TextField(controller: name, decoration: fieldDecoration('اسم الصنف', Icons.abc_rounded)),
          const SizedBox(height: 8),
          TextField(controller: description, decoration: fieldDecoration('الوصف (اختياري)', Icons.notes_outlined)),
          const SizedBox(height: 8),
          TextField(controller: sizeName, decoration: fieldDecoration('الحجم/المقاس (اختياري)', Icons.straighten_rounded)),
          const SizedBox(height: 8),
          TextField(controller: categoryCtrl, decoration: fieldDecoration('الفئة النصية', Icons.label_outline)),
          const SizedBox(height: 8),
          if (sections.isNotEmpty)
            serverSelect(
              context,
              'القسم',
              sectionId,
              {for (final s in sections) serverText(s, 'id'): '${s['emoji']} ${serverText(s, 'name')}'},
              (v) => setState(() => sectionId = v),
              Icons.dashboard_outlined,
            ),
          if (categories.isNotEmpty) ...[
            const SizedBox(height: 8),
            serverSelect(
              context,
              'الفئة المنظمة',
              categoryId,
              {for (final c in categories) serverText(c, 'id'): '${c['emoji']} ${serverText(c, 'name')}'},
              (v) => setState(() => categoryId = v),
              Icons.label_important_outlined,
            ),
          ],
          const SizedBox(height: 8),
          TextField(controller: barcode, decoration: fieldDecoration('الباركود (اختياري)', Icons.qr_code_2_rounded)),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: minAlertCtrl,
                  keyboardType: TextInputType.number,
                  decoration: fieldDecoration('حد تنبيه المخزون', Icons.warning_amber_rounded),
                ),
              ),
              const SizedBox(width: 10),
              FilterChip(
                label: Text(isActive ? 'مفعل' : 'موقوف'),
                onSelected: (_) => setState(() => isActive = !isActive),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ServerPrimaryButton(
            label: 'حفظ البيانات (بصمة موثقة)',
            icon: Icons.save_outlined,
            onPressed: busy ? null : _submitMetadata,
          ),
        ],
      ),
    );
  }

  Widget _quantitiesCard() {
    final p = product!;
    final variants = serverRows(p['variants']).where((v) => v['isActive'] == true).toList();
    return ServerCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ServerSectionHeader(
            title: 'الكميات والمخزون',
            icon: Icons.layers_outlined,
            subtitle: p['quantitiesAvailable'] == true ? null : serverText(p, 'quantitiesBlockReason'),
          ),
          const SizedBox(height: 10),
          if (variants.isEmpty) ...[
            TextField(
              controller: baseStock,
              keyboardType: TextInputType.number,
              decoration: fieldDecoration('الكمية الإجمالية (خطوات)', Icons.layers_outlined),
            ),
          ] else ...[
            for (final v in variants)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: TextField(
                  controller: variantQty[serverText(v, 'id')],
                  keyboardType: TextInputType.number,
                  decoration: fieldDecoration('كمية «${serverText(v, 'label')}» — الحالي ${v['stockSteps']}', Icons.category_outlined),
                ),
              ),
            ServerInfoRow(label: 'ملاحظة', value: 'المنتج بتشكيلات — تُدار الكميات لكل تشكيلة', icon: Icons.info_outline_rounded),
          ],
          const SizedBox(height: 10),
          ServerPrimaryButton(
            label: 'تسوية الكميات',
            icon: Icons.fact_check_outlined,
            onPressed: busy || p['quantitiesAvailable'] != true ? null : _submitQuantities,
          ),
        ],
      ),
    );
  }

  Widget _pricingCard() {
    final p = product!;
    final variants = serverRows(p['variants']).where((v) => v['isActive'] == true).toList();
    return ServerCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ServerSectionHeader(
            title: 'التسعير (${widget.store.currency})',
            icon: Icons.price_change_outlined,
            subtitle: p['pricingAvailable'] == true ? null : serverText(p, 'pricingBlockReason'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: retail,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: fieldDecoration('سعر التجزئة *', Icons.payments_outlined),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: wholesale,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: fieldDecoration('سعر الجملة (اختياري — ≥ 6 وحدات)', Icons.sell_outlined),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: bulk,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: fieldDecoration('سعر جملة الجملة (اختياري — ≥ 24 وحدة)', Icons.storefront_outlined),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: cost,
            keyboardType: TextInputType.number,
            decoration: fieldDecoration('سعر التكلفة (للهامش)', Icons.calculate_outlined),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: unitWholesale,
            decoration: fieldDecoration('وحدة الجملة (اختياري)', Icons.scale_outlined),
          ),
          const SizedBox(height: 6),
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text('سعر خاص (يتطلب شريحة جملة)', style: TextStyle(fontSize: 12.5)),
            value: isSpecialPrice,
            onChanged: (v) => setState(() => isSpecialPrice = v),
          ),
          for (final v in variants)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: TextField(
                controller: variantPrices[serverText(v, 'id')],
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: fieldDecoration('سعر «${serverText(v, 'label')}» — الأصلي ${serverMoney(v['price'] ?? p['price'])}', Icons.category_outlined),
              ),
            ),
          const SizedBox(height: 10),
          ServerPrimaryButton(
            label: 'حفظ التسعير',
            icon: Icons.save_outlined,
            onPressed: busy || p['pricingAvailable'] != true ? null : _submitPricing,
          ),
        ],
      ),
    );
  }
}

// ============================================================
// محرر مسودة منتج: البيانات ← الكميات ← التسعير ← النشر
// ============================================================
class _ProductDraftEditor extends StatefulWidget {
  const _ProductDraftEditor({required this.store, this.initialDraft});
  final ServerStoreRow store;
  final Map<String, dynamic>? initialDraft;

  @override
  State<_ProductDraftEditor> createState() => _ProductDraftEditorState();
}

class _ProductDraftEditorState extends State<_ProductDraftEditor>
    with MerchantServerScreenState {
  final api = MerchantApi.instance;
  Map<String, dynamic>? draft;
  List<Map<String, dynamic>> sections = [], categories = [];
  String? opKey;

  // نموذج البيانات
  final name = TextEditingController(), desc = TextEditingController(),
      barcode = TextEditingController(), categoryCtrl = TextEditingController(text: 'عام'),
      sizeName = TextEditingController(), unit = TextEditingController(text: 'حبة'),
      image = TextEditingController();
  String stockType = 'STOCK';
  final unitStep = TextEditingController(text: '1');
  final minAlert = TextEditingController(text: '0');
  String? sectionId, categoryId;

  // طريقة البيع
  String method = 'unit_general'; // unit_general | variants_color
  final axis1Name = TextEditingController(text: 'اللون'),
      axis2Name = TextEditingController(text: 'الحجم'),
      axis1Values = TextEditingController(text: 'أحمر,أزرق'),
      axis2Values = TextEditingController(text: 'صغير,كبير');

  // الكميات
  final baseStock = TextEditingController(text: '0');
  final Map<String, TextEditingController> variantQty = {};

  // التسعير
  final retail = TextEditingController(), wholesale = TextEditingController(),
      bulk = TextEditingController(), cost = TextEditingController(text: '0');
  final Map<String, TextEditingController> variantPrices = {};

  @override
  void initState() {
    super.initState();
    if (widget.initialDraft != null) {
      draft = widget.initialDraft;
      _fillFromDraft(draft!);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => run(load));
  }

  @override
  void dispose() {
    for (final c in [name, desc, barcode, categoryCtrl, sizeName, unit, image, unitStep, minAlert, axis1Name, axis2Name, axis1Values, axis2Values, baseStock, retail, wholesale, bulk, cost]) {
      c.dispose();
    }
    for (final c in variantQty.values) {
      c.dispose();
    }
    for (final c in variantPrices.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> load() async {
    final secs = await api.sectionsList(widget.store.id);
    if (!sessionValid) return;
    setState(() => sections = serverRows(secs['sections']));
    try {
      final cats = await api.categoryList(widget.store.id);
      if (sessionValid) setState(() => categories = serverRows(cats['categories']));
    } catch (_) {}
    if (widget.initialDraft != null) {
      final res = await api.productDraft(widget.store.id, widget.store.branchWalletId, serverText(widget.initialDraft!, 'id'));
      if (sessionValid && res['draft'] is Map) {
        setState(() => draft = Map<String, dynamic>.from(res['draft'] as Map));
        _fillFromDraft(draft!);
      }
    }
  }

  void _fillFromDraft(Map<String, dynamic> d) {
    final m = d['metadata'] is Map ? Map<String, dynamic>.from(d['metadata'] as Map) : null;
    if (m == null) return;
    name.text = serverText(m, 'name');
    desc.text = serverText(m, 'description');
    barcode.text = serverText(m, 'barcode');
    categoryCtrl.text = serverText(m, 'category').isEmpty ? 'عام' : serverText(m, 'category');
    sizeName.text = serverText(m, 'sizeName');
    unit.text = serverText(m, 'unit');
    stockType = serverText(m, 'stockType').isEmpty ? 'STOCK' : serverText(m, 'stockType');
    unitStep.text = '${m['unitStep'] ?? 1}';
    minAlert.text = '${m['minStockAlert'] ?? 0}';
    sectionId = m['sectionId'] == null ? null : serverText(m, 'sectionId');
    categoryId = m['categoryId'] == null ? null : serverText(m, 'categoryId');
    image.text = '';
    final meta = m['methodMeta'] is Map ? Map<String, dynamic>.from(m['methodMeta'] as Map) : null;
    if (meta != null) {
      method = serverText(meta, 'id') == 'variants_color' ? 'variants_color' : 'unit_general';
      if (method == 'variants_color') {
        axis1Name.text = serverText(meta, 'axis1Name').isEmpty ? 'اللون' : serverText(meta, 'axis1Name');
        axis2Name.text = serverText(meta, 'axis2Name').isEmpty ? 'الحجم' : serverText(meta, 'axis2Name');
        final a1 = meta['axis1'] is List ? (meta['axis1'] as List).map((e) => e.toString()).toList() : [];
        final a2 = meta['axis2'] is List ? (meta['axis2'] as List).map((e) => e.toString()).toList() : [];
        axis1Values.text = a1.join(',');
        axis2Values.text = a2.join(',');
      }
    }
    // الكميات
    for (final c in variantQty.values) {
      c.dispose();
    }
    variantQty.clear();
    for (final v in _draftVariants()) {
      variantQty[serverText(v, 'key')] = TextEditingController(text: '0');
    }
    final q = d['quantities'] is Map ? Map<String, dynamic>.from(d['quantities'] as Map) : null;
    if (q != null) {
      baseStock.text = '${q['baseStock'] ?? 0}';
      for (final vq in serverRows(q['variantQuantities'])) {
        variantQty[serverText(vq, 'variantKey')]?.text = '${vq['stockSteps'] ?? 0}';
      }
    }
    // التسعير
    for (final c in variantPrices.values) {
      c.dispose();
    }
    variantPrices.clear();
    for (final v in _draftVariants()) {
      variantPrices[serverText(v, 'key')] = TextEditingController();
    }
    final pr = d['pricing'] is Map ? Map<String, dynamic>.from(d['pricing'] as Map) : null;
    if (pr != null) {
      retail.text = serverMoney(pr['retailPrice']);
      wholesale.text = pr['wholesalePrice'] == null ? '' : serverMoney(pr['wholesalePrice']);
      bulk.text = pr['bulkPrice'] == null ? '' : serverMoney(pr['bulkPrice']);
      cost.text = serverMoney(pr['costPrice']);
      for (final vp in serverRows(pr['variantPrices'])) {
        variantPrices[serverText(vp, 'variantKey')]?.text = serverMoney(vp['price']);
      }
    }
  }

  List<Map<String, dynamic>> _draftVariants() {
    final m = draft?['metadata'] is Map ? Map<String, dynamic>.from(draft!['metadata'] as Map) : null;
    if (m == null) return const [];
    return serverRows(m['variants']);
  }

  List<Map<String, dynamic>> _buildVariants() {
    if (method != 'variants_color') return const [];
    final a1 = axis1Values.text.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
    final a2 = axis2Values.text.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
    if (a1.isEmpty || a2.isEmpty) {
      throw Exception('أدخل قيم المحورين للتشكيلات');
    }
    final out = <Map<String, dynamic>>[];
    for (final v1 in a1) {
      for (final v2 in a2) {
        final options = <String, String>{axis1Name.text.trim(): v1, axis2Name.text.trim(): v2};
        final sorted = Map<String, String>.fromEntries(
          options.entries.toList()..sort((a, b) => a.key.compareTo(b.key)),
        );
        out.add({'options': sorted, 'barcode': null, 'image': null});
      }
    }
    return out;
  }

  Map<String, dynamic> _buildMetadata() {
    final images = <String>[];
    final img = image.text.trim();
    if (img.isNotEmpty) {
      if (!RegExp(r'^/(uploads|images)/[A-Za-z0-9_./-]+$').hasMatch(img)) {
        throw Exception('مسار الصورة يجب أن يبدأ بـ /uploads/ أو /images/');
      }
      images.add(img);
    }
    return {
      'name': name.text.trim(),
      'description': desc.text.trim().isEmpty ? null : desc.text.trim(),
      'barcode': barcode.text.trim().isEmpty ? null : barcode.text.trim(),
      'category': categoryCtrl.text.trim().isEmpty ? 'عام' : categoryCtrl.text.trim(),
      'sizeName': sizeName.text.trim().isEmpty ? null : sizeName.text.trim(),
      'unit': unit.text.trim(),
      'stockType': stockType,
      'unitStep': int.tryParse(unitStep.text.trim()) ?? 1,
      'minStockAlert': int.tryParse(minAlert.text.trim()) ?? 0,
      'sectionId': sectionId,
      'categoryId': categoryId,
      'images': images,
      'methodMeta': method == 'variants_color'
          ? {
              'id': 'variants_color',
              'sellMode': 'unit',
              'axis1Name': axis1Name.text.trim(),
              'axis2Name': axis2Name.text.trim(),
              'axis1': axis1Values.text.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList(),
              'axis2': axis2Values.text.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList(),
            }
          : {
              'id': 'unit_general',
              'sellMode': 'unit',
              'multiUnits': [
                {'n': unit.text.trim(), 'e': true, 'p': 0}
              ],
            },
      'variants': _buildVariants(),
    };
  }

  Future<void> _saveMetadata() async {
    await run(() async {
      final metadata = _buildMetadata();
      final key = MerchantApi.newKey();
      final res = await api.productDraftSave(
        storeId: widget.store.id,
        branchWalletId: widget.store.branchWalletId,
        expectedRevision: draft == null ? 0 : serverInt(draft!['revision']),
        metadata: metadata,
        draftId: draft == null ? null : serverText(draft!, 'id'),
        idempotencyKey: key,
      );
      if (!mounted) return;
      if (res['draft'] is Map) {
        setState(() => draft = Map<String, dynamic>.from(res['draft'] as Map));
        _fillFromDraft(draft!);
      }
      setState(() => opKey = key);
      _toast('حُفظت خطوة البيانات');
    });
  }

  Future<void> _saveQuantities() async {
    if (draft == null) {
      _toast('احفظ خطوة البيانات أولاً', error: true);
      return;
    }
    await run(() async {
      final variants = _draftVariants();
      final vq = <Map<String, dynamic>>[];
      if (variants.isNotEmpty) {
        for (final v in variants) {
          final k = serverText(v, 'key');
          final n = int.tryParse(variantQty[k]?.text ?? '') ?? -1;
          if (n < 0) throw Exception('أدخل كمية لكل تشكيلة');
          vq.add({'variantKey': k, 'stockSteps': n});
        }
      }
      final base = variants.isEmpty ? (int.tryParse(baseStock.text.trim()) ?? -1) : 0;
      if (base < 0) throw Exception('أدخل الكمية الإجمالية');
      final key = MerchantApi.newKey();
      final res = await api.productDraftQuantities(
        storeId: widget.store.id,
        branchWalletId: widget.store.branchWalletId,
        expectedRevision: serverInt(draft!['revision']),
        draftId: serverText(draft!, 'id'),
        baseStock: base,
        variantQuantities: vq,
        idempotencyKey: key,
      );
      if (!mounted) return;
      if (res['draft'] is Map) {
        setState(() => draft = Map<String, dynamic>.from(res['draft'] as Map));
        _fillFromDraft(draft!);
      }
      setState(() => opKey = key);
      _toast('حُفظت خطوة الكميات');
    });
  }

  Future<void> _savePricing() async {
    if (draft == null) {
      _toast('أكمل خطوتي البيانات والكميات أولاً', error: true);
      return;
    }
    if (draft!['quantities'] == null) {
      _toast('أكمل خطوة الكميات أولاً', error: true);
      return;
    }
    await run(() async {
      final currency = widget.store.currency;
      if (!merchantMoneyOk(retail.text)) throw Exception('أدخل سعر تجزئة صحيحاً');
      final variants = _draftVariants();
      final vPrices = <Map<String, dynamic>>[];
      double? minPrice;
      for (final v in variants) {
        final k = serverText(v, 'key');
        final raw = variantPrices[k]?.text ?? '';
        if (!merchantMoneyOk(raw)) throw Exception('أدخل سعراً لكل تشكيلة');
        final price = merchantMoneyInput(currency, raw);
        final value = double.tryParse(price) ?? 0;
        minPrice = minPrice == null ? value : (value < minPrice ? value : minPrice);
        vPrices.add({'variantKey': k, 'price': price});
      }
      final retailValue = double.tryParse(merchantMoneyInput(currency, retail.text)) ?? 0;
      if (variants.isNotEmpty && (minPrice! < retailValue)) {
        throw Exception('سعر التجزئة يجب أن يساوي أقل سعر تشكيلة');
      }
      final key = MerchantApi.newKey();
      final res = await api.productDraftPricing(
        storeId: widget.store.id,
        branchWalletId: widget.store.branchWalletId,
        expectedRevision: serverInt(draft!['revision']),
        draftId: serverText(draft!, 'id'),
        currency: currency,
        retailPrice: merchantMoneyInput(currency, retail.text),
        wholesalePrice: variants.isNotEmpty ? null : (wholesale.text.trim().isEmpty ? null : merchantMoneyInput(currency, wholesale.text)),
        wholesaleMinQty: 6,
        bulkPrice: variants.isNotEmpty ? null : (bulk.text.trim().isEmpty ? null : merchantMoneyInput(currency, bulk.text)),
        bulkMinQty: 24,
        costPrice: int.tryParse(cost.text.trim()) ?? 0,
        variantPrices: vPrices,
        idempotencyKey: key,
      );
      if (!mounted) return;
      if (res['draft'] is Map) {
        setState(() => draft = Map<String, dynamic>.from(res['draft'] as Map));
        _fillFromDraft(draft!);
      }
      setState(() => opKey = key);
      _toast('حُفظت خطوة التسعير');
    });
  }

  Future<void> _publish() async {
    if (draft == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.xl)),
        title: const Text('نشر المسودة', style: TextStyle(fontWeight: FontWeight.w900)),
        content: const Text('سينشر الصنف بقائمة المتجر فوراً مع أرصدته. متأكد؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('رجوع')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md))),
            child: const Text('نشر', style: TextStyle(fontWeight: FontWeight.w900)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await run(() async {
      final key = MerchantApi.newKey();
      final res = await api.productDraftPublish(
        storeId: widget.store.id,
        branchWalletId: widget.store.branchWalletId,
        expectedRevision: serverInt(draft!['revision']),
        draftId: serverText(draft!, 'id'),
        idempotencyKey: key,
      );
      if (!mounted) return;
      if (res['draft'] is Map) {
        setState(() => draft = Map<String, dynamic>.from(res['draft'] as Map));
      }
      setState(() => opKey = key);
      _toast('نُشر المنتج بنجاح');
    });
  }

  void _toast(String message, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating, backgroundColor: error ? A2Z.destructiveOf(context) : null),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (context.watch<AppState>().me?.id == null) {
      return const Scaffold(body: Center(child: Text('انتهت جلسة الحساب')));
    }
    final state = draft == null ? 'جديدة' : serverText(draft!, 'state');
    return ServerPage(
      title: 'مسودة منتج ($state)',
      actions: [
        IconButton(
          tooltip: 'تحديث',
          onPressed: busy ? null : () => run(load),
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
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
                    statusFn: api.productDraftOperationStatus,
                    title: 'خطوة مسودة',
                    receiptSummary: (r) {
                      final d = r['draft'];
                      return d is Map ? 'المسودة «${d['metadata']?['name'] ?? ''}» — الحالة ${d['state']} (نسخة ${d['revision']})' : 'تم تأكيد الخطوة';
                    },
                    onResolved: () {
                      if (mounted) setState(() => opKey = null);
                    },
                  ),
                if (draft != null && serverText(draft!, 'publishBlockReason').isNotEmpty && serverText(draft!, 'state') != 'PUBLISHED')
                  ServerNotice(
                    message: 'شرط النشر: ${serverText(draft!, 'publishBlockReason')}',
                    error: false,
                  ),
                _metadataCard(),
                const SizedBox(height: 10),
                _quantitiesCard(),
                const SizedBox(height: 10),
                _pricingCard(),
                const SizedBox(height: 10),
                if (draft != null && draft!['publishAvailable'] == true)
                  ServerPrimaryButton(
                    label: 'نشر المسودة',
                    icon: Icons.publish_rounded,
                    onPressed: busy ? null : _publish,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  InputDecoration fieldDecoration(String label, IconData icon) => InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon),
        filled: true,
        fillColor: A2Z.softBgOf(context),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(A2ZRadius.md)),
      );

  Widget _metadataCard() {
    return ServerCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const ServerSectionHeader(title: '1) بيانات الصنف', icon: Icons.badge_outlined),
          const SizedBox(height: 10),
          TextField(controller: name, decoration: fieldDecoration('اسم الصنف *', Icons.abc_rounded)),
          const SizedBox(height: 8),
          TextField(controller: desc, decoration: fieldDecoration('الوصف', Icons.notes_outlined)),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: TextField(controller: categoryCtrl, decoration: fieldDecoration('الفئة النصية', Icons.label_outline))),
            const SizedBox(width: 8),
            Expanded(child: TextField(controller: sizeName, decoration: fieldDecoration('الحجم (اختياري)', Icons.straighten_rounded))),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: TextField(controller: barcode, decoration: fieldDecoration('باركود الصنف (اختياري)', Icons.qr_code_2_rounded))),
            const SizedBox(width: 8),
            Expanded(child: TextField(controller: unit, decoration: fieldDecoration('وحدة البيع', Icons.scale_outlined))),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: serverSelect(
                context,
                'نوع المخزون',
                stockType,
                const {'STOCK': 'مخزون مادي', 'PREPARED': 'تحضير', 'TIME': 'خدمة زمنية', 'ON_DEMAND': 'عند الطلب'},
                (v) => setState(() => stockType = v ?? 'STOCK'),
                Icons.inventory_2_outlined,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(child: TextField(controller: unitStep, decoration: fieldDecoration('خطوة الوحدة (1 للنشر)', Icons.linear_scale_rounded), keyboardType: TextInputType.number)),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: TextField(controller: minAlert, decoration: fieldDecoration('حد تنبيه المخزون', Icons.warning_amber_rounded), keyboardType: TextInputType.number)),
            const SizedBox(width: 8),
            Expanded(child: TextField(controller: image, decoration: fieldDecoration('مسار صورة /uploads/... (اختياري)', Icons.image_outlined))),
          ]),
          const SizedBox(height: 8),
          if (sections.isNotEmpty)
            serverSelect(
              context,
              'القسم',
              sectionId,
              {for (final s in sections) serverText(s, 'id'): '${s['emoji']} ${serverText(s, 'name')}'},
              (v) => setState(() => sectionId = v),
              Icons.dashboard_outlined,
            ),
          if (categories.isNotEmpty) ...[
            const SizedBox(height: 8),
            serverSelect(
              context,
              'الفئة المنظمة',
              categoryId,
              {for (final c in categories) serverText(c, 'id'): '${c['emoji']} ${serverText(c, 'name')}'},
              (v) => setState(() => categoryId = v),
              Icons.label_important_outlined,
            ),
          ],
          const SizedBox(height: 12),
          serverSelect(
            context,
            'طريقة البيع (النشر يدعم هاتين)',
            method,
            const {'unit_general': 'وحدة واحدة', 'variants_color': 'تشكيلات بمحورين'},
            (v) => setState(() => method = v ?? 'unit_general'),
            Icons.tune_rounded,
          ),
          if (method == 'variants_color') ...[
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: TextField(controller: axis1Name, decoration: fieldDecoration('اسم المحور الأول', Icons.category_outlined))),
              const SizedBox(width: 8),
              Expanded(child: TextField(controller: axis2Name, decoration: fieldDecoration('اسم المحور الثاني', Icons.style_outlined))),
            ]),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: TextField(controller: axis1Values, decoration: fieldDecoration('قيم المحور الأول (فاصلة)', Icons.list_rounded))),
              const SizedBox(width: 8),
              Expanded(child: TextField(controller: axis2Values, decoration: fieldDecoration('قيم المحور الثاني (فاصلة)', Icons.list_alt_rounded))),
            ]),
          ],
          const SizedBox(height: 10),
          ServerPrimaryButton(
            label: draft == null ? 'إنشاء المسودة' : 'حفظ البيانات',
            icon: Icons.save_outlined,
            onPressed: busy ? null : _saveMetadata,
          ),
        ],
      ),
    );
  }

  Widget _quantitiesCard() {
    final variants = draft == null ? const <Map<String, dynamic>>[] : _draftVariants();
    final enabled = draft != null && serverText(draft!, 'state') != 'PUBLISHED';
    return ServerCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const ServerSectionHeader(title: '2) الكميات', icon: Icons.layers_outlined),
          const SizedBox(height: 10),
          if (variants.isEmpty)
            TextField(
              controller: baseStock,
              keyboardType: TextInputType.number,
              decoration: fieldDecoration('الكمية الإجمالية (خطوات)', Icons.layers_outlined),
            )
          else ...[
            for (final v in variants)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: TextField(
                  controller: variantQty[serverText(v, 'key')],
                  keyboardType: TextInputType.number,
                  decoration: fieldDecoration('كمية ${_variantLabel(v)}', Icons.category_outlined),
                ),
              ),
          ],
          ServerPrimaryButton(
            label: 'حفظ الكميات',
            icon: Icons.save_outlined,
            onPressed: busy || !enabled ? null : _saveQuantities,
          ),
        ],
      ),
    );
  }

  String _variantLabel(Map<String, dynamic> v) {
    final options = v['options'];
    if (options is Map) {
      return options.values.map((e) => e.toString()).join(' / ');
    }
    return serverText(v, 'key');
  }

  Widget _pricingCard() {
    final variants = draft == null ? const <Map<String, dynamic>>[] : _draftVariants();
    return ServerCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ServerSectionHeader(title: '3) التسعير (${widget.store.currency})', icon: Icons.price_change_outlined),
          const SizedBox(height: 10),
          TextField(
            controller: retail,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: fieldDecoration('سعر التجزئة *', Icons.payments_outlined),
          ),
          const SizedBox(height: 8),
          if (variants.isEmpty) ...[
            Row(children: [
              Expanded(child: TextField(controller: wholesale, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: fieldDecoration('الجملة (اختياري)', Icons.sell_outlined))),
              const SizedBox(width: 8),
              Expanded(child: TextField(controller: bulk, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: fieldDecoration('جملة الجملة (اختياري)', Icons.store_outlined))),
            ]),
          ] else
            ServerInfoRow(label: 'شرائح الجملة', value: 'غير مدعومة مع التشكيلات', icon: Icons.info_outline_rounded),
          const SizedBox(height: 8),
          TextField(controller: cost, keyboardType: TextInputType.number, decoration: fieldDecoration('سعر التكلفة', Icons.calculate_outlined)),
          for (final v in variants)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: TextField(
                controller: variantPrices[serverText(v, 'key')],
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: fieldDecoration('سعر ${_variantLabel(v)}', Icons.category_outlined),
              ),
            ),
          const SizedBox(height: 10),
          ServerPrimaryButton(
            label: 'حفظ التسعير',
            icon: Icons.save_outlined,
            onPressed: busy || draft == null ? null : _savePricing,
          ),
        ],
      ),
    );
  }
}
