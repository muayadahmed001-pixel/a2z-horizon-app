// ============================================================
// A2Z HORIZON — صفحة المفضلة (v16.9.3 — REQ العميل)
// «وايضا اين صفحة المفضلة من اين ادخل لها» — صفحة مستقلة تجمع
// كل المنتجات المحفوظة بالقلب ♥ من السوق مع الإضافة السريعة للسلة
// والإزالة، ومتاجرها — تُفتح من شريط السوق السفلي ومن قسم المفضلة
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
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
  Set<int> _favs = {};
  int? _addedFlashId;

  @override
  void initState() {
    super.initState();
    _loadFavs();
  }

  Future<void> _loadFavs() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _favs = (prefs.getStringList('a2z-favs') ?? [])
          .map((e) => int.tryParse(e) ?? 0)
          .where((e) => e > 0)
          .toSet();
    });
  }

  Future<void> _toggleFavorite(int productId) async {
    setState(() {
      if (_favs.contains(productId)) {
        _favs.remove(productId);
        A2ZToast.info(context, 'تمت الإزالة من المفضلة');
      } else {
        _favs.add(productId);
        A2ZToast.success(context, 'تمت الإضافة إلى المفضلة ♥');
      }
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('a2z-favs', _favs.map((e) => e.toString()).toList());
    if (!mounted) return;
    context.read<AppState>().bump();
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
          final favProducts = allProducts.where((p) => _favs.contains(p.id)).toList();

          if (favProducts.isEmpty) {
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
                      'انقر على رمز القلب ♥ بجانب أي منتج في السوق لحفظه هنا وتجده بسرعة في أي وقت',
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
                    const Text('♥', style: TextStyle(fontSize: 16, color: Color(0xFFEF4444))),
                    const SizedBox(width: 6),
                    Text(
                      '${favProducts.length} عنصر محفوظ',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: A2Z.ink3Of(context)),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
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
                                ),
                                // إزالة من المفضلة
                                Positioned(
                                  top: 6,
                                  left: 6,
                                  child: GestureDetector(
                                    onTap: () => _toggleFavorite(p.id),
                                    child: Container(
                                      width: 30,
                                      height: 30,
                                      decoration: BoxDecoration(
                                        color: Colors.black.withValues(alpha: 0.45),
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Center(
                                        child: Text('♥', style: TextStyle(color: Color(0xFFEF4444), fontSize: 15, fontWeight: FontWeight.bold)),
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
            ),
          );
        },
      ),
    );
  }
}
