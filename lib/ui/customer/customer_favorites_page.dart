// ============================================================
// A2Z HORIZON — صفحة المفضلة (v16.40 — المرحلة ب1)
// «بدل واحدة من الدردشات أعمل قلب أضافة الى المفضله —
//  يعني المفضلة منتجات ومحلات»
// v16.40: إعادة بناء على نظام التصميم A2Z Design Language 2.0
// (A2ZPageScaffold + A2ZAppBar + A2ZSectionHeader + A2ZCard + A2ZListTile
//  + A2ZEmptyState / A2ZErrorState / A2ZLoadingView) — وضع فاتح/ليلي.
// قسمين: المحلات ♥ والمنتجات ♥ — مخزّنة في قاعدة البيانات
// (جدول favorites لكل مستخدم) مع الإضافة السريعة للسلة والفتح المباشر.
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/deluxe_feedback.dart';
import '../common/media_helpers.dart';
import '../design/a2z_design.dart';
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

  Future<void> _reload() async {
    await _loadFavs();
    if (mounted) context.read<AppState>().bump();
  }

  Future<void> _toggleFavorite(String kind, int refId) async {
    final app = context.read<AppState>();
    if (app.me == null) return;
    // v16.46.3 (أداء): تحديث متفائل — العنصر يخرج من القائمة/يعود فوراً ثم
    // يُثبَّت من نتيجة القاعدة، أو يعود إلى حالته السابقة مع توست عند الفشل.
    // تُقرأ عند كل استخدام — قد تُستبدل المجموعتان في _load بعد await
    Set<int> target() => kind == 'PRODUCT' ? _favProductIds : _favStoreIds;
    final bool wasFav = target().contains(refId);
    setState(() {
      if (wasFav) {
        target().remove(refId);
      } else {
        target().add(refId);
      }
    });
    bool added;
    try {
      added = await app.repo.toggleFavorite(userId: app.me!.id, kind: kind, refId: refId);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        if (wasFav) {
          target().add(refId);
        } else {
          target().remove(refId);
        }
      });
      showA2ZToast(
        context,
        'تعذر حفظ المفضلة — حاول مرة أخرى',
        type: A2ZToastType.error,
      );
      return;
    }
    if (!mounted) return;
    if (added != !wasFav) {
      setState(() {
        if (added) {
          target().add(refId);
        } else {
          target().remove(refId);
        }
      });
    }
    showA2ZToast(
      context,
      added ? 'تمت الإضافة إلى المفضلة' : 'تمت الإزالة من المفضلة',
      type: added ? A2ZToastType.success : A2ZToastType.info,
    );
    app.bump();
  }

  /// v16.46.5 (QA المفضلة): إضافة من المفضلة = نفس مسار السوق تماماً —
  /// كان الزر يستدعي addToCart بلا وضع التوصيل وبلا معالجة قيود «متجر واحد»
  /// فبقي عطلاً صامتاً (لا إضافة ولا حوار التحويل ولا خطأ). الآن: وضع التوصيل
  /// الفعلي، حوار «متجر مختلف في السلة» بخياراته الثلاثة، وفتح صفحة المنتج
  /// للتشكيلات، وتوست النجاح/الخطأ نفسه الذي يظهر من شبكة السوق.
  Future<void> _quickAdd(Product p, AppState app) async {
    if (app.me == null) {
      A2ZToast.error(context, 'يرجى تسجيل الدخول أولاً لإضافة منتجات إلى السلة');
      return;
    }
    // منتج التشكيلات (مقاس/لون/سعة/RAM) لا يُضاف نقرة واحدة — يُفتح
    // صفحة المنتج لاختيار التشكيلة أولاً كما في السوق
    if (p.variants.trim().isNotEmpty || p.variantsJson.trim().isNotEmpty) {
      try {
        final store = await app.repo.store(p.storeId);
        if (!mounted) return;
        if (!store.active || !store.openByHours) {
          A2ZToast.info(context, '«${p.name}» — المتجر غير متاح حالياً');
          return;
        }
        A2ZToast.info(
          context,
          'اختر ${p.variantsJson.trim().isNotEmpty ? 'اللون و' : ''}المقاس أولاً ثم أضف للسلة',
        );
        Navigator.push(context, MaterialPageRoute(builder: (_) => CustomerStoreDetailsView(store: store)));
      } catch (_) {
        if (mounted) A2ZToast.info(context, '«${p.name}» — المتجر غير متاح حالياً');
      }
      return;
    }
    await _addToCart(p, app);
  }

  Future<void> _addToCart(Product p, AppState app) async {
    try {
      await app.orders.addToCart(
        app.me!.id,
        p.id,
        1,
        deliveryMode: app.shoppingMode,
      );
      if (!mounted) return;
      setState(() => _addedFlashId = p.id);
      A2ZToast.success(context, 'أُضيف «${p.name}» إلى السلة بنجاح ✓');
      app.bump();
      Future.delayed(const Duration(milliseconds: 1400), () {
        if (mounted && _addedFlashId == p.id) setState(() => _addedFlashId = null);
      });
    } catch (e) {
      if (!mounted) return;
      final msg = e.toString();
      if (msg.contains('MERCHANT_DELIVERY_LOCK:') || msg.contains('SELF_SHOPPING_LOCK:')) {
        final clean = msg
            .replaceAll(
              RegExp(r'^.*?(MERCHANT_DELIVERY_LOCK:|SELF_SHOPPING_LOCK:)'),
              '',
            )
            .trim();
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('متجر مختلف في السلة'),
            content: Text(
              clean.isNotEmpty
                  ? clean
                  : 'لا يمكن جمع منتجات من متاجر مختلفة في وضع التوصيل الفردي أو التسوق الذاتي. يمكنك التبديل لمكاتب توصيل المنصة أو إفراغ السلة.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إلغاء'),
              ),
              OutlinedButton(
                onPressed: () async {
                  Navigator.pop(ctx);
                  await app.orders.clearCart(app.me!.id);
                  if (!mounted) return;
                  await _addToCart(p, app);
                },
                child: const Text('إفراغ السلة والإضافة'),
              ),
              ElevatedButton(
                onPressed: () async {
                  Navigator.pop(ctx);
                  app.setShoppingMode('PLATFORM_DELIVERY');
                  await _addToCart(p, app);
                },
                child: const Text('مكاتب توصيل المنصة'),
              ),
            ],
          ),
        );
        return;
      }
      final cleanMsg = msg
          .replaceFirst(RegExp(r'^.*?(MERCHANT_UNSUPPORTED:|OpFail:\s*)'), '')
          .replaceFirst(RegExp(r'^Exception:\s*'), '')
          .trim();
      A2ZToast.error(
        context,
        cleanMsg.isNotEmpty ? cleanMsg : 'تعذر إضافة «${p.name}» إلى السلة',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return A2ZPageScaffold(
      appBar: const A2ZAppBar(title: 'المفضلة'),
      body: FutureBuilder<List<dynamic>>(
        future: Future.wait([
          app.repo.allMarketProducts(),
          app.repo.stores(),
        ]),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
            // v16.46.3: هيكل قائمة بدل الدوار — شكل الصفحة قائمة معروفة
            return Semantics(
              container: true,
              label: 'جارٍ تحميل المفضلة…',
              excludeSemantics: true,
              child: const Padding(
                padding: EdgeInsets.fromLTRB(A2ZSpace.lg, A2ZSpace.xl, A2ZSpace.lg, A2ZSpace.xxl),
                child: A2ZSkeletonList(count: 5),
              ),
            );
          }
          if (snap.hasError) {
            return A2ZErrorState(
              message: 'تعذر تحميل المفضلة — تحقق من الاتصال وحاول مجدداً',
              onRetry: _reload,
            );
          }
          final allProducts = (snap.data?[0] as List<Product>?) ?? [];
          final stores = (snap.data?[1] as List<Store>?) ?? [];
          final favProducts = allProducts.where((p) => _favProductIds.contains(p.id)).toList();
          final favStores = stores.where((s) => _favStoreIds.contains(s.id)).toList();

          if (favProducts.isEmpty && favStores.isEmpty) {
            return RefreshIndicator(
              onRefresh: _reload,
              color: Theme.of(context).colorScheme.primary,
              child: LayoutBuilder(
                builder: (context, constraints) => SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: constraints.maxHeight),
                    child: const A2ZEmptyState(
                      icon: Icons.favorite_border_rounded,
                      title: 'لا توجد عناصر في المفضلة بعد',
                      message:
                          'انقر على رمز القلب بجانب أي منتج في السوق لحفظه هنا، أو على قلب «المفضلة» في صفحة أي متجر لحفظ المحل نفسه',
                    ),
                  ),
                ),
              ),
            );
          }

          return RefreshIndicator(
            onRefresh: _reload,
            color: Theme.of(context).colorScheme.primary,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(A2ZSpace.lg, A2ZSpace.md, A2ZSpace.lg, A2ZSpace.xxl),
              children: [
                // ملخص العدد المحفوظ
                A2ZCard(
                  padding: const EdgeInsets.symmetric(horizontal: A2ZSpace.md, vertical: A2ZSpace.sm),
                  child: Row(
                    children: [
                      Icon(Icons.favorite_rounded, size: 18, color: A2Z.destructiveOf(context)),
                      const SizedBox(width: A2ZSpace.sm),
                      Expanded(
                        child: Text(
                          '${favStores.length + favProducts.length} عنصر محفوظ',
                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: A2Z.inkOf(context)),
                        ),
                      ),
                      A2ZBadge(
                        label: '${favStores.length} محل',
                        tone: A2ZTone.primary,
                      ),
                      const SizedBox(width: 6),
                      A2ZBadge(
                        label: '${favProducts.length} منتج',
                        tone: A2ZTone.success,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: A2ZSpace.md),

                // ================== المحلات المفضلة ♥ ==================
                if (favStores.isNotEmpty) ...[
                  A2ZSectionHeader(
                    title: 'المحلات المفضلة',
                    icon: Icons.storefront_rounded,
                    padding: const EdgeInsets.only(bottom: A2ZSpace.sm),
                  ),
                  for (final s in favStores)
                    Padding(
                      padding: const EdgeInsets.only(bottom: A2ZSpace.sm),
                      child: A2ZCard(
                        padding: EdgeInsets.zero,
                        child: A2ZListTile(
                          leading: A2ZAvatar(name: s.name, size: 44, circle: false),
                          title: s.name,
                          subtitle: '${s.category} • تقييم ${s.rating.toStringAsFixed(1)} ★',
                          trailing: IconButton(
                            tooltip: 'إزالة من المفضلة',
                            icon: Icon(Icons.favorite_rounded, size: 20, color: A2Z.destructiveOf(context)),
                            onPressed: () => _toggleFavorite('STORE', s.id),
                          ),
                          onTap: () {
                            Navigator.push(context, MaterialPageRoute(builder: (_) => CustomerStoreDetailsView(store: s)));
                          },
                        ),
                      ),
                    ),
                  const SizedBox(height: A2ZSpace.md),
                ],

                // ================== المنتجات المفضلة ♥ ==================
                if (favProducts.isNotEmpty) ...[
                  A2ZSectionHeader(
                    title: 'المنتجات المفضلة',
                    icon: Icons.inventory_2_outlined,
                    padding: const EdgeInsets.only(bottom: A2ZSpace.sm),
                  ),
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      mainAxisSpacing: A2ZSpace.md,
                      crossAxisSpacing: A2ZSpace.md,
                      childAspectRatio: 0.74,
                    ),
                    itemCount: favProducts.length,
                    itemBuilder: (ctx, i) {
                      final p = favProducts[i];
                      final store = stores.where((s) => s.id == p.storeId).firstOrNull;
                      final isAdded = _addedFlashId == p.id;
                      final ColorScheme cs = Theme.of(ctx).colorScheme;
                      return A2ZCard(
                        padding: EdgeInsets.zero,
                        radius: A2ZRadius.lg,
                        onTap: store == null
                            ? null
                            : () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(builder: (_) => CustomerStoreDetailsView(store: store)),
                                );
                              },
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  ClipRRect(
                                    borderRadius: const BorderRadius.vertical(top: Radius.circular(A2ZRadius.lg - 1)),
                                    child: ProductMediaImage(
                                      category: p.category,
                                      name: p.name,
                                      size: double.infinity,
                                      borderRadius: 0,
                                      fit: BoxFit.cover,
                                      // v16.24: صورة المنتج الحقيقية أولاً (نفس إصلاح الشبكة)
                                      dataImage: (p.displayImage.startsWith('data:') ||
                                              p.displayImage.startsWith('http'))
                                          ? p.displayImage
                                          : null,
                                    ),
                                  ),
                                  // إزالة من المفضلة
                                  Positioned(
                                    top: 6,
                                    left: 6,
                                    child: Material(
                                      color: cs.surface.withValues(alpha: 0.92),
                                      shape: const CircleBorder(),
                                      elevation: 1,
                                      child: InkWell(
                                        customBorder: const CircleBorder(),
                                        onTap: () => _toggleFavorite('PRODUCT', p.id),
                                        child: Tooltip(
                                          message: 'إزالة من المفضلة',
                                          child: Padding(
                                            padding: const EdgeInsets.all(5),
                                            child: Icon(
                                              Icons.favorite_rounded,
                                              size: 16,
                                              color: A2Z.destructiveOf(ctx),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  // اسم المتجر
                                  if ((store?.name ?? '').isNotEmpty)
                                    Positioned(
                                      bottom: 6,
                                      right: 6,
                                      left: 44,
                                      child: Align(
                                        alignment: AlignmentDirectional.centerStart,
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                          decoration: BoxDecoration(
                                            color: Colors.black.withValues(alpha: 0.62),
                                            borderRadius: BorderRadius.circular(A2ZRadius.sm),
                                          ),
                                          child: Text(
                                            store!.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  // إضافة سريعة للسلة
                                  Positioned(
                                    bottom: 6,
                                    left: 6,
                                    child: Material(
                                      color: isAdded ? cs.tertiary : A2Z.gold,
                                      shape: const CircleBorder(),
                                      elevation: 2,
                                      child: InkWell(
                                        customBorder: const CircleBorder(),
                                        onTap: () => _quickAdd(p, app),
                                        child: Tooltip(
                                          message: 'إضافة إلى السلة',
                                          child: SizedBox(
                                            width: 34,
                                            height: 34,
                                            child: Icon(
                                              isAdded ? Icons.check_rounded : Icons.add_rounded,
                                              size: 20,
                                              color: isAdded ? Colors.white : const Color(0xFF141005),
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
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: A2Z.inkOf(ctx),
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 3),
                                  A2ZMoneyText(
                                    p.price,
                                    currency: store?.currency ?? 'YER',
                                    tone: A2ZTone.primary,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      fontFamily: 'A2Z',
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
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
