// ============================================================
// A2Z HORIZON — صفحة المفضلة (v16.18 — REQ العميل)
// «بدل واحدة من الدردشات أعمل قلب أضافة الى المفضله —
//  يعني المفضلة منتجات ومحلات»
// قسمين: المحلات ♥ والمنتجات ♥ — مخزّنة في قاعدة البيانات
// (جدول favorites لكل مستخدم) لا في إعدادات الجهاز، مع الإضافة
// السريعة للسلة والفتح المباشر للمتجر — تُفتح من شريط السوق السفلي
// ومن قلب المتجر في صفحة المتجر.
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/media_helpers.dart';
import '../common/widgets.dart';
import 'customer_store_details_view.dart';

class CustomerFavoritesPage extends StatefulWidget {
  const CustomerFavoritesPage({super.key});

  @override
  State<CustomerFavoritesPage> createState() => _CustomerFavoritesPageState();
}

class _CustomerFavoritesPageState extends State<CustomerFavoritesPage> {
  Set<int> _favProductIds = {};
  Set<int> _favStoreIds = {};
  int? _addedFlashId;

  @override
  void initState() {
    super.initState();
    _loadFavs();
  }

  Future<void> _loadFavs() async {
    final app = context.read<AppState>();
    if (app.me == null) {
      if (!mounted) return;
      setState(() {
        _favProductIds = {};
        _favStoreIds = {};
      });
      return;
    }
    // v16.18: من قاعدة البيانات — منتجات ومحلات
    final favs = await app.repo.favorites(app.me!.id);
    if (!mounted) return;
    setState(() {
      _favProductIds = favs.where((f) => f.kind == 'PRODUCT').map((f) => f.refId).toSet();
      _favStoreIds = favs.where((f) => f.kind == 'STORE').map((f) => f.refId).toSet();
    });
  }

  Future<void> _toggleFavorite(String kind, int refId) async {
    final app = context.read<AppState>();
    if (app.me == null) return;
    final added = await app.repo.toggleFavorite(userId: app.me!.id, kind: kind, refId: refId);
    if (!mounted) return;
    setState(() {
      if (kind == 'PRODUCT') {
        added ? _favProductIds.add(refId) : _favProductIds.remove(refId);
      } else {
        added ? _favStoreIds.add(refId) : _favStoreIds.remove(refId);
      }
    });
    A2ZToast.info(context, added ? 'تمت الإضافة إلى المفضلة ♥' : 'تمت الإزالة من المفضلة');
    app.bump();
  }

  Future<void> _quickAdd(Product p, AppState app) async {
    if (app.me == null) {
      A2ZToast.error(context, 'يرجى تسجيل الدخول أولاً لإضافة منتجات إلى السلة');
      return;
    }
    try {
      await app.orders.addToCart(app.me!.id, p.id, 1);
      if (!mounted) return;
      setState(() => _addedFlashId = p.id);
      A2ZToast.success(context, 'أُضيف «${p.name}» إلى السلة بنجاح ✓');
      app.bump();
      Future.delayed(const Duration(milliseconds: 1400), () {
        if (mounted && _addedFlashId == p.id) setState(() => _addedFlashId = null);
      });
    } catch (_) {
      A2ZToast.error(context, 'تعذر إضافة «${p.name}» إلى السلة — حاول مرة أخرى');
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return Scaffold(
      backgroundColor: A2Z.bgOf(context),
      appBar: AppBar(
        title: const Text('المفضلة', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
        elevation: 0,
      ),
      body: FutureBuilder<List<dynamic>>(
        future: Future.wait([
          app.repo.allMarketProducts(),
          app.repo.stores(),
        ]),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return ErrorRetryCard(label: 'تعذر تحميل المفضلة', onRetry: () => app.bump());
          }
          final allProducts = (snap.data?[0] as List<Product>?) ?? [];
          final stores = (snap.data?[1] as List<Store>?) ?? [];
          final favProducts = allProducts.where((p) => _favProductIds.contains(p.id)).toList();
          final favStores = stores.where((s) => _favStoreIds.contains(s.id)).toList();

          if (favProducts.isEmpty && favStores.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.favorite_border_rounded, size: 52, color: A2Z.ink3Of(context)),
                    const SizedBox(height: 14),
                    Text(
                      'لا توجد عناصر في المفضلة بعد',
                      style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: A2Z.inkOf(context)),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'انقر على القلب ♥ بجانب أي منتج في السوق لحفظه هنا، أو على قلب «المفضلة» في صفحة أي متجر لحفظ المحل نفسه',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context), height: 1.6),
                    ),
                  ],
                ),
              ),
            );
          }

          return RefreshIndicator(
            onRefresh: _loadFavs,
            color: A2Z.primary,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
                Row(
                  children: [
                    Icon(Icons.favorite_rounded, size: 16, color: A2Z.destructiveOf(context)),
                    const SizedBox(width: 6),
                    Text(
                      '${favStores.length + favProducts.length} عنصر محفوظ (${favStores.length} محل • ${favProducts.length} منتج)',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: A2Z.ink3Of(context)),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // ================== المحلات المفضلة ♥ ==================
                if (favStores.isNotEmpty) ...[
                  Row(
                    children: [
                      Icon(Icons.storefront_rounded, size: 15, color: A2Z.primary),
                      const SizedBox(width: 6),
                      Text('المحلات المفضلة', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: A2Z.inkOf(context))),
                    ],
                  ),
                  const SizedBox(height: 8),
                  for (final s in favStores)
                    Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      decoration: BoxDecoration(
                        color: A2Z.surfaceOf(context),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: A2Z.lineOf(context)),
                      ),
                      child: ListTile(
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        leading: Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: A2Z.primary.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          alignment: Alignment.center,
                          child: Text(s.emoji, style: const TextStyle(fontSize: 22)),
                        ),
                        title: Text(
                          s.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900, color: A2Z.inkOf(context)),
                        ),
                        subtitle: Text(
                          '${s.category} • تقييم ${s.rating.toStringAsFixed(1)} ★',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context)),
                        ),
                        trailing: IconButton(
                          tooltip: 'إزالة من المفضلة',
                          icon: const Icon(Icons.favorite_rounded, size: 20, color: Color(0xFFEF4444)),
                          onPressed: () => _toggleFavorite('STORE', s.id),
                        ),
                        onTap: () {
                          Navigator.push(context, MaterialPageRoute(builder: (_) => CustomerStoreDetailsView(store: s)));
                        },
                      ),
                    ),
                  const SizedBox(height: 14),
                ],

                // ================== المنتجات المفضلة ♥ ==================
                if (favProducts.isNotEmpty) ...[
                  Row(
                    children: [
                      Icon(Icons.inventory_2_outlined, size: 15, color: A2Z.primary),
                      const SizedBox(width: 6),
                      Text('المنتجات المفضلة', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: A2Z.inkOf(context))),
                    ],
                  ),
                  const SizedBox(height: 8),
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      childAspectRatio: 0.74,
                    ),
                    itemCount: favProducts.length,
                    itemBuilder: (ctx, i) {
                      final p = favProducts[i];
                      final store = stores.where((s) => s.id == p.storeId).firstOrNull;
                      final isAdded = _addedFlashId == p.id;
                      return GestureDetector(
                        onTap: () {
                          if (store == null) return;
                          Navigator.push(context, MaterialPageRoute(builder: (_) => CustomerStoreDetailsView(store: store)));
                        },
                        child: Container(
                        decoration: BoxDecoration(
                          color: A2Z.surfaceOf(context),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: A2Z.lineOf(context)),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  ProductMediaImage(
                                    category: p.category,
                                    name: p.name,
                                    size: double.infinity,
                                    borderRadius: 0,
                                    fit: BoxFit.cover,
                                    // v16.24: صورة المنتج الحقيقية أولاً (نفس إصلاح الشبكة)
                                    dataImage: (p.displayImage.startsWith('data:') || p.displayImage.startsWith('http')) ? p.displayImage : null,
                                  ),
                                  // إزالة من المفضلة
                                  Positioned(
                                    top: 6,
                                    left: 6,
                                    child: GestureDetector(
                                      onTap: () => _toggleFavorite('PRODUCT', p.id),
                                      child: Container(
                                        width: 30,
                                        height: 30,
                                        decoration: BoxDecoration(
                                          color: Colors.black.withValues(alpha: 0.45),
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Center(
                                          child: Icon(Icons.favorite_rounded, size: 15, color: Color(0xFFEF4444)),
                                        ),
                                      ),
                                    ),
                                  ),
                                  // اسم المتجر
                                  Positioned(
                                    bottom: 6,
                                    right: 6,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: Colors.black.withValues(alpha: 0.65),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        store?.name ?? 'متجر',
                                        style: const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.w700),
                                        maxLines: 1,
                                      ),
                                    ),
                                  ),
                                  // إضافة سريعة للسلة
                                  Positioned(
                                    bottom: 6,
                                    left: 6,
                                    child: GestureDetector(
                                      onTap: () => _quickAdd(p, app),
                                      child: Container(
                                        width: 32,
                                        height: 32,
                                        decoration: BoxDecoration(
                                          color: isAdded ? const Color(0xFF10B981) : A2Z.gold,
                                          shape: BoxShape.circle,
                                          boxShadow: [
                                            BoxShadow(
                                              color: Colors.black.withValues(alpha: 0.25),
                                              blurRadius: 6,
                                              offset: const Offset(0, 2),
                                            ),
                                          ],
                                        ),
                                        child: Center(
                                          child: Text(
                                            isAdded ? '✓' : '+',
                                            style: TextStyle(
                                              color: isAdded ? Colors.white : const Color(0xFF141005),
                                              fontSize: 18,
                                              fontWeight: FontWeight.w900,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.all(10),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    p.name,
                                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900, color: A2Z.inkOf(context)),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    Money.fmt(p.price, withSymbol: true, cur: store?.currency ?? 'YER'),
                                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900, color: A2Z.primary, fontFamily: 'A2Z'),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        ),
                      );
                    },
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}
