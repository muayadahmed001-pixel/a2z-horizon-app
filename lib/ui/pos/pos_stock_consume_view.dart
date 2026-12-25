// ============================================================
// A2Z HORIZON — خصم مخزون نقطة البيع المتصل + قراءة توزيع المواقع
// خصم كميات أصناف يدوي بعد بيع خارج السلة (stock-consume) مع
// إيصال idempotent، وقراءة توزيع صنف على مواقع الفرع
// (location-allocation) للتحقق قبل التسليم.
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme.dart';
import '../../state/app_state.dart';
import '../../data/api/pos_market_api.dart';
import 'server_returns_view.dart' show shortRef;
import '../common/server_ui_kit.dart';
import '../customer/server_market_view.dart' show serverSelect;

/// شاشة خصم المخزون وقراءة توزيع المواقع
class PosStockConsumeView extends StatefulWidget {
  const PosStockConsumeView({super.key});
  @override
  State<PosStockConsumeView> createState() => _PosStockConsumeViewState();
}

class _PosStockConsumeViewState extends State<PosStockConsumeView> {
  final api = PosMarketApi.instance;
  final searchCtrl = TextEditingController();
  List<Map<String, dynamic>> branches = [];
  String? branchId;
  List<Map<String, dynamic>> products = [];
  Map<String, dynamic>? store;
  final Map<String, int> quantities = {};
  bool loading = false;
  String? error;
  Map<String, dynamic>? receipt;
  Map<String, dynamic>? allocation;
  String? allocationProductId;
  int? account;
  bool get sameAccount => mounted && account != null && context.read<AppState>().me?.id == account;

  @override
  void initState() {
    super.initState();
    account = context.read<AppState>().me?.id;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) load();
    });
  }

  @override
  void dispose() {
    searchCtrl.dispose();
    super.dispose();
  }

  Future<void> run(Future<void> Function() fn) async {
    if (loading || !sameAccount) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      await fn();
    } catch (e) {
      if (sameAccount) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> load() => run(() async {
        final res = await api.posBranches();
        if (!sameAccount) return;
        setState(() {
          branches = serverRows(res['branches']);
          branchId = null;
          products = [];
        });
      });

  Future<void> loadProducts() => run(() async {
        if (branchId == null) return;
        final res = await api.posProducts(branchId!);
        if (!sameAccount) return;
        setState(() {
          store = serverMap(res['store']);
          products = serverRows(res['products']);
          quantities.clear();
          receipt = null;
        });
      });

  Future<void> consume() => run(() async {
        final items = [
          for (final e in quantities.entries)
            if (e.value > 0) {'productId': e.key, 'quantity': e.value}
        ];
        if (items.isEmpty) throw Exception('اختر الأصناف والكميات أولاً');
        if (items.length > 100) throw Exception('حدد 100 صنف كحد أقصى في الخصم الواحد');
        final key = newOperationKey();
        try {
          final res = await api.stockConsume(branchWalletId: branchId!, items: items, idempotencyKey: key);
          setState(() => receipt = res);
          await loadProducts();
        } on ApiException catch (e) {
          if (e.statusCode == null) throw Exception('فُقدت الاستجابة — أعد المحاولة بنفس المفتاح أو تحقق من المخزون قبل التكرار');
          rethrow;
        }
      });

  Future<void> readAllocation(Map<String, dynamic> product) => run(() async {
        final res = await api.locationAllocation(branchId!, serverText(product, 'id'));
        if (!sameAccount) return;
        setState(() {
          allocation = res;
          allocationProductId = serverText(product, 'id');
        });
      });

  List<Map<String, dynamic>> get filtered {
    final q = searchCtrl.text.trim().toLowerCase();
    if (q.isEmpty) return products;
    return products
        .where((p) =>
            (p['name']?.toString().toLowerCase() ?? '').contains(q) ||
            (p['category']?.toString().toLowerCase() ?? '').contains(q) ||
            (p['barcode']?.toString() ?? '').contains(q))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final hasSession = context.watch<AppState>().hasServerSession;
    return ServerPage(
      title: 'خصم المخزون والمواقع',
      actions: [IconButton(onPressed: loading ? null : load, tooltip: 'تحديث', icon: const Icon(Icons.refresh))],
      body: !hasSession
          ? ListView(padding: const EdgeInsets.all(16), children: const [
              ServerNotice(message: 'خصم المخزون المتصل يتطلب جلسة خادم نشطة — سجّل الدخول ثم أعد المحاولة.'),
            ])
          : SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 620),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                    children: [
                      if (loading) const LinearProgressIndicator(),
                      const SizedBox(height: 6),
                      ServerSectionHeader(
                        title: 'خصم كميات بعد البيع خارج السلة',
                        icon: Icons.inventory_2_outlined,
                        subtitle: 'للأصناف غير المتتبعة بالمواقع وذات المخزون المباشر فقط — لا يستخدم لبيع السلة (يخصم المخزون بنفسه)',
                      ),
                      const SizedBox(height: 12),
                      if (branches.isEmpty && !loading && error == null)
                        const ServerEmpty(title: 'لا فروع كاشير مرتبطة بحسابك', icon: Icons.storefront_outlined),
                      if (branches.isNotEmpty)
                        ServerCard(
                          child: Column(children: [
                            serverSelect(context, 'الفرع', branchId, {
                              for (final b in branches) serverText(b, 'id'): '${b['name'] ?? b['id']} · ${serverMoney(b['currency'])}'
                            }, loading ? null : (v) {
                              setState(() => branchId = v);
                              loadProducts();
                            }, Icons.store_outlined),
                            if (store != null) ...[
                              const SizedBox(height: 8),
                              ServerInfoRow(label: 'متجر الفرع', value: serverText(store!, 'name'), icon: Icons.storefront_outlined),
                              ServerInfoRow(label: 'النشاط', value: serverText(store!, 'activityType')),
                            ],
                          ]),
                        ),
                      if (error != null) ServerNotice(message: error!),
                      if (products.isNotEmpty) ...[
                        TextField(
                          controller: searchCtrl,
                          enabled: !loading,
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                            labelText: 'ابحث بالاسم أو التصنيف أو الباركود',
                            prefixIcon: Icon(Icons.search_outlined),
                          ),
                        ),
                        const SizedBox(height: 8),
                        if (filtered.isEmpty) const ServerEmpty(title: 'لا نتائج مطابقة للبحث', icon: Icons.search_off),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxHeight: 420),
                          child: ListView.builder(
                            shrinkWrap: true,
                            itemCount: filtered.length,
                            itemBuilder: (context, index) {
                              final p = filtered[index];
                              final productId = serverText(p, 'id');
                              final qty = quantities[productId] ?? 0;
                              final tracked = p['locationAllocationActive'] == true;
                              final hasVariants = serverRows(p['variants']).isNotEmpty;
                              return ServerCard(
                                margin: const EdgeInsets.only(bottom: 8),
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                child: Column(children: [
                                  Row(children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text('${p['emoji'] ?? '📦'} ${p['name'] ?? productId}',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: A2Z.inkOf(context))),
                                          Text('المخزون ${serverText(p, 'stock')} ${serverText(p, 'unit')} · ${serverMoney(p['price'])}',
                                              style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context))),
                                        ],
                                      ),
                                    ),
                                    if (tracked || hasVariants)
                                      IconButton(
                                          onPressed: () => readAllocation(p),
                                          tooltip: 'توزيع المواقع',
                                          icon: Icon(Icons.warehouse_outlined, size: 18, color: A2Z.warnOf(context)))
                                    else
                                      Row(children: [
                                        IconButton(
                                            icon: const Icon(Icons.remove_circle_outline, size: 20),
                                            onPressed: loading || qty == 0 ? null : () => setState(() => quantities[productId] = qty - 1)),
                                        Text('$qty', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13)),
                                        IconButton(
                                            icon: const Icon(Icons.add_circle_outline, size: 20),
                                            onPressed: loading ? null : () => setState(() => quantities[productId] = qty + 1)),
                                      ]),
                                  ]),
                                  if (tracked || hasVariants)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 4),
                                      child: Text(
                                          tracked
                                              ? 'صنف متتبع بالمواقع أو له تشكيلات — خصمه يتم عبر بيع السلة المتصلة'
                                              : 'صنف بتشكيلات — الخصم اليدوي للأصناف البسيطة فقط',
                                          style: TextStyle(fontSize: 10, color: A2Z.ink3Of(context), height: 1.3)),
                                    ),
                                ]),
                              );
                            },
                          ),
                        ),
                        const SizedBox(height: 8),
                        ServerPrimaryButton(label: 'خصم المخزون المحدد', icon: Icons.remove_shopping_cart_outlined, onPressed: loading ? null : consume),
                      ],
                      if (receipt != null) ...[
                        const SizedBox(height: 10),
                        ServerCard(
                          borderColor: A2Z.okOf(context).withValues(alpha: 0.5),
                          child: Column(children: [
                            Row(children: [
                              Icon(Icons.check_circle_outline, color: A2Z.okOf(context), size: 20),
                              const SizedBox(width: 8),
                              Text('خُصمت ${serverText(receipt!, 'consumed')} من الأصناف',
                                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: A2Z.inkOf(context))),
                            ]),
                            for (final p in serverRows(receipt!['products']))
                              ServerInfoRow(label: shortRef(serverText(p, 'id')), value: 'المخزون الآن ${serverText(p, 'stock')}', icon: Icons.inventory_2_outlined),
                          ]),
                        ),
                      ],
                      if (allocation != null) _AllocationCard(res: allocation!, productId: allocationProductId ?? ''),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}

/// بطاقة قراءة توزيع المواقع لصنف
class _AllocationCard extends StatelessWidget {
  final Map<String, dynamic> res;
  final String productId;
  const _AllocationCard({required this.res, required this.productId});

  @override
  Widget build(BuildContext context) {
    final allocation = serverMap(res['allocation']);
    return ServerCard(
      borderColor: A2Z.warnOf(context).withValues(alpha: 0.4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ServerSectionHeader(
          title: 'توزيع مواقع الصنف',
          icon: Icons.warehouse_outlined,
          subtitle: allocation == null ? 'الصنف غير متتبع بالمواقع — مخزونه إجمالي مباشر' : 'المراجعة الحالية ${serverText(allocation, 'revision')}',
        ),
        if (allocation == null) ServerInfoRow(label: 'الصنف', value: shortRef(productId)),
        if (allocation != null) ...[
          ServerInfoRow(label: 'الصنف', value: shortRef(serverText(allocation, 'productId'))),
          ServerInfoRow(label: 'مخزون الصنف', value: serverText(allocation, 'productStock')),
          ServerInfoRow(label: 'مراجعة المخزون', value: serverText(allocation, 'stockMutationRevision')),
          const SizedBox(height: 6),
          for (final cell in serverRows(allocation['cells']))
            ServerInfoRow(
              label: '${serverText(cell, 'locationName')}${cell['variantId'] != null ? ' · تشكيلة' : ''}',
              value: '${serverText(cell, 'quantitySteps')} خطوة',
              icon: Icons.place_outlined,
            ),
        ],
      ]),
    );
  }
}
