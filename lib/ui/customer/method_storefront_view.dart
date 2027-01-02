// ============================================================
// A2Z HORIZON — واجهة العميل «متجر A2Z» (v16.32)
// مطابقة لملف HTML المرجعي المعتمد (renderCustomerMenuView / renderProductDetailView):
//  • رأس المتجر: شعار A + «متجر A2Z» + «اكتشف منتجاتنا واختر ما يناسبك»
//    + بحث + مفضلة + شريط ملخص + شارة «الكل» والتصنيفات النشطة.
//  • شبكة بطاقات المنتجات (عمودان جوّال / 3 متوسط / 4 عريض) مع شارة العرض
//    وقلب المفضلة وعدد الصور والتصنيف والاسم والوصف وسعر البداية وسطر التوفر.
//  • صفحة تفاصيل المنتج: معرض الصور، السعر والكمية، والخيارات حسب طريقة البيع:
//      - مطاعم: أحجام الوجبة + الإضافات + ملاحظة.
//      - بالكيلو: مبلغ/جرامات + بطاقات الأوزان السريعة + خطوات الجرام.
//      - بالمتر/اللتر: وحدة أو مبلغ + الوحدات + الطباخة + الإضافات + التجهيز.
//      - مقاسات وألوان: شبكة التشكيلات المتوفرة.
//      - بالقطعة/العبوة: اختيار الوحدة.
//    وشريط عائم «إضافة إلى السلة» + الإجمالي الحي + «متابعة التسوق».
//  • شريط سلة عائم أسفل الشاشة يعرض العدد والإجمالي ويفتح إتمام الطلب.
// البيانات كلها من قاعدة بيانات التطبيق (المنتجات/التشكيلات/المفضلة/السلة)
// ولا يوجد أي «رموز» أو شبكة رموز في أي مكان.
// ============================================================
import 'product_motion.dart';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/debounce.dart';
import '../../core/format.dart';
import '../../core/sale_methods.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/media_helpers.dart';
import '../common/widgets.dart';
import '../design/a2z_feedback.dart';
import 'customer_checkout_view.dart';

// ---------- لوحة الواجهة — v16.40 (بلاغ العميل «لون برتقالي عند عرض
// المنتجات»): كانت «هوية المتجر البرتقالية» من المرجع (FF4D00/ED4B12…)
// دخيلة على هوية A2Z. وُحّدت بالكامل على رموز الهوية الرسمية: الأزرق
// الملكي للتأكيد، الكحلي للعمق، الأزرق الفاتح للخلفيات الناعمة،
// وذهب الهوية للأزرار الذهبية — نفس قاعدة theme.dart في كل الواجهات.
// v16.42: اكتمل المسح — بقيت أربع مواضع برتقالية فاتت من دورة 16.40
// (شعار «A» في الرأس FF6A2B→F04408، لون أيقونة التنشيط F04408،
// شريط السلة العائم F04B12→FF7134) — وُحّدت كلها على تدرج الهوية
// الأزرق الملكي، فلم يبقَ أي لون برتقالي دخيل في هذه الواجهة.
const Color _kBrand = A2Z.royalBlue;
const Color _kBrandAccent = A2Z.gradB;
const Color _kBrandDark = A2Z.gradC;
const Color _kBrandMid = A2Z.navyDark;
const Color _kBrandSoft = A2Z.royalSoft;
const Color _kBrandSoft2 = A2Z.primaryContainer;
const Color _kBrandLine = A2ZBrand.border; // أزرق فاتح للحدود (نظام الهوية)
const Color _kMuted = A2Z.muted;
const Color _kOk = A2Z.ok;

/// خلفيات/حدود العلامة البرتقالية تتكيف مع الثيم الليلي (لا خلفيات فاتحة ساطعة).
Color _kBrandSoftOf(BuildContext c) => Theme.of(c).brightness == Brightness.dark
    ? Color.alphaBlend(_kBrand.withValues(alpha: 0.16), A2Z.surfaceOf(c))
    : _kBrandSoft;
Color _kBrandSoft2Of(BuildContext c) =>
    Theme.of(c).brightness == Brightness.dark
    ? Color.alphaBlend(_kBrand.withValues(alpha: 0.12), A2Z.surfaceOf(c))
    : _kBrandSoft2;
Color _kBrandLineOf(BuildContext c) => Theme.of(c).brightness == Brightness.dark
    ? _kBrand.withValues(alpha: 0.45)
    : _kBrandLine;
const LinearGradient _kCtaGrad = LinearGradient(
  begin: Alignment.topRight,
  end: Alignment.bottomLeft,
  // v16.40: تدرج الهوية الرسمي (royal→deep) بدل التدرج البرتقالي الدخيل
  colors: [A2Z.gradA, A2Z.gradC],
);

// ============================================================
// واجهة المتجر
// ============================================================
class MethodStorefrontView extends StatefulWidget {
  final Store store;
  const MethodStorefrontView({super.key, required this.store});

  @override
  State<MethodStorefrontView> createState() => _MethodStorefrontViewState();
}

class _MethodStorefrontViewState extends State<MethodStorefrontView> {
  bool _loading = true;
  List<Product> _products = [];
  final Map<int, ProductMethodInfo> _infos = {};
  final Map<int, List<ProductVariant>> _variants = {};
  final Set<int> _favorites = {};
  List<Map<String, Object?>> _cartItems = [];

  bool _searchOpen = false;
  bool _favOnly = false;
  String _category = 'الكل';
  final TextEditingController _searchCtrl = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  String _search = '';
  // v16.46.3 (أداء): بحث المتجر مراوَج — كل حرف كان يعيد بناء الشبكة كاملة
  // (شبكة shrinkWrap تبني كل البطاقات) ويصفي كل المنتجات. الآن يُطبَّق البحث
  // بعد 350ms من آخر حرف، ورقم تسلسل يمنع نصاً قديماً من أن يُطبَّق بعد المسح.
  final Debouncer _searchDebouncer =
      Debouncer(delay: const Duration(milliseconds: 350));
  int _searchSeq = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchDebouncer.dispose();
    _searchCtrl.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  /// يؤجّل تطبيق البحث حتى يهدأ الكتابة (350ms).
  void _onSearchChanged(String v) {
    // المسح (نص فارغ) فوري ولا ينتظر فترة الهدوء — القائمة تعود كاملة في الإطار التالي
    if (v.trim().isEmpty) {
      _clearSearch();
      return;
    }
    final int seq = ++_searchSeq;
    _searchDebouncer(() => _applySearch(v, seq));
  }

  /// تطبيق البحث المؤجَّل — يُتجاهل إن سبقه مسح أو نص أحدث.
  void _applySearch(String v, int seq) {
    if (seq != _searchSeq || !mounted) return;
    setState(() => _search = v);
  }

  /// مسح البحث فوراً وإلغاء أي تطبيق معلّق.
  void _clearSearch() {
    _searchSeq++;
    _searchDebouncer.cancel();
    _searchCtrl.clear();
    setState(() => _search = '');
  }

  Future<void> _load() async {
    final app = context.read<AppState>();
    try {
      final prods = await app.repo.products(widget.store.id);
      final infos = <int, ProductMethodInfo>{};
      final vars = <int, List<ProductVariant>>{};
      final ready = <Product>[];
      for (final p in prods) {
        final info = ProductMethodInfo.fromProduct(p);
        final vs = await app.repo.variantsOf(p.id);
        infos[p.id] = info;
        vars[p.id] = vs;
        if (!info.priced) continue;
        final int totalQty = vs.isNotEmpty
            ? vs.fold<int>(0, (s, v) => s + v.stockSteps)
            : p.stock;
        if (totalQty <= 0) continue;
        if (info.method.isVariants &&
            vs.isNotEmpty &&
            !vs.any((v) => v.stockSteps > 0)) {
            continue;
            }
        ready.add(p);
      }
      var favs = <int>{};
      var cart = <Map<String, Object?>>[];
      if (app.me != null) {
        final f = await app.repo.favorites(app.me!.id, kind: 'PRODUCT');
        favs = f.map((e) => e.refId).toSet();
        cart = await app.orders.cartDetailed(app.me!.id);
      }
      if (!mounted) return;
      setState(() {
        _products = ready;
        _infos
          ..clear()
          ..addAll(infos);
        _variants
          ..clear()
          ..addAll(vars);
        _favorites
          ..clear()
          ..addAll(favs);
        _cartItems = cart;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  int get _cartCount {
    var n = 0;
    for (final it in _cartItems) {
      n += (it['qty'] as int?) ?? 0;
    }
    return n;
  }

  int get _cartTotal {
    var total = 0;
    for (final it in _cartItems) {
      final price = (it['effPrice'] as int?) ?? (it['price'] as int?) ?? 0;
      final qty = (it['qty'] as int?) ?? 0;
      total += price * qty;
    }
    return total;
  }

  Future<void> _toggleFavorite(int productId) async {
    final app = context.read<AppState>();
    if (app.me == null) {
      toast(context, 'سجّل الدخول أولاً لحفظ المنتج في المفضلة', error: true);
      return;
    }
    // v16.46.3 (أداء): تحديث متفائل — القلب يتغير فوراً ثم يُثبَّت من نتيجة
    // القاعدة، أو يعود إلى حالته السابقة مع توست عند الفشل.
    final bool wasFav = _favorites.contains(productId);
    setState(() {
      if (wasFav) {
        _favorites.remove(productId);
      } else {
        _favorites.add(productId);
      }
    });
    try {
      final added = await app.repo.toggleFavorite(
        userId: app.me!.id,
        kind: 'PRODUCT',
        refId: productId,
      );
      if (!mounted) return;
      if (added != !wasFav) {
        setState(() {
          if (added) {
            _favorites.add(productId);
          } else {
            _favorites.remove(productId);
          }
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        if (wasFav) {
          _favorites.add(productId);
        } else {
          _favorites.remove(productId);
        }
      });
      toast(context, 'تعذر حفظ المفضلة — حاول مرة أخرى', error: true);
    }
  }

  /// v3 المرجعي (quickAdd): إضافة أفضل خيار جاهز من البطاقة مباشرة —
  /// أرخص وحدة وجبة/تشكيلة متوفرة، أو الحد الأدنى لأصناف الوزن، أو
  /// أرخص وحدة بيع — دون فتح صفحة التفاصيل.
  Future<void> _quickAdd(Product p) async {
    final app = context.read<AppState>();
    if (app.me == null) {
      toast(context, 'يرجى تسجيل الدخول أولاً لإضافة منتجات إلى السلة', error: true);
      return;
    }
    final info = _infos[p.id] ?? ProductMethodInfo.fromProduct(p);
    final offer = quickOfferLine(p, info, variants: _variants[p.id]);
    if (offer == null) {
      toast(context, 'هذا الخيار غير متوفر', error: true);
      return;
    }
    try {
      await app.orders.addToCart(
        app.me!.id,
        p.id,
        1,
        deliveryMode: app.shoppingMode,
        variantId: offer.variantId ?? 0,
        unitPrice: offer.unitPrice,
        stockUnits: offer.stockUnits ?? offer.foodStock,
        optionsJson: jsonEncode({
          'v': 1,
          'method': info.method.id,
          'summary': offer.summary,
          'qty': 1,
          'unitPrice': offer.unitPrice,
          'quick': true,
        }),
      );
      if (!mounted) return;
      toast(context, 'تمت إضافة ${p.name} • ${offer.summary}');
      await _load();
    } catch (e) {
      if (!mounted) return;
      final clean = e
          .toString()
          .replaceFirst(
            RegExp(r'^.*?(MERCHANT_DELIVERY_LOCK:|SELF_SHOPPING_LOCK:|MERCHANT_UNSUPPORTED:|OpFail:\s*)'),
            '',
          )
          .replaceFirst(RegExp(r'^Exception:\s*'), '')
          .trim();
      toast(
        context,
        clean.isNotEmpty ? clean : 'تعذر إضافة «${p.name}» إلى السلة',
        error: true,
      );
    }
  }

  Future<void> _openDetail(Product p) async {
    final info = _infos[p.id] ?? ProductMethodInfo.fromProduct(p);
    await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => MethodProductDetailPage(
          product: p,
          info: info,
          variants: _variants[p.id] ?? const <ProductVariant>[],
          store: widget.store,
          isFav: _favorites.contains(p.id),
          onToggleFav: () => _toggleFavorite(p.id),
        ),
      ),
    );
    if (!mounted) return;
    await _load();
  }

  List<String> _activeCategories() {
    final cats = <String>[];
    for (final m in kSaleMethods) {
      for (final s in m.sections) {
        if (_products.any((p) => p.category.trim() == s) && !cats.contains(s)) {
            cats.add(s);
        }
      }
    }
    for (final p in _products) {
      final c = p.category.trim();
      if (c.isNotEmpty && !cats.contains(c)) cats.add(c);
    }
    return cats;
  }

  @override
  Widget build(BuildContext context) {
    final surface = A2Z.surfaceOf(context);
    final ink = A2Z.inkOf(context);
    final line = A2Z.lineOf(context);

    final cats = _activeCategories();
    final cat = (_category == 'الكل' || cats.contains(_category))
        ? _category
        : 'الكل';
    final q = normalizeArabic(_search);
    final filtered = _products.where((p) {
      if (cat != 'الكل' && p.category.trim() != cat) return false;
      if (_favOnly && !_favorites.contains(p.id)) return false;
      if (q.isNotEmpty) {
        final hay = normalizeArabic(
          '${p.name} ${p.desc} ${p.category} ${p.barcode}',
        );
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList();

    final hasCart = _cartCount > 0;

    return Scaffold(
      backgroundColor: surface,
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            Column(
              children: [
                _buildHeader(context, cats, cat, surface, ink, line),
                Expanded(
                  // v16.46.3: هيكل قائمة بدل الدوار أثناء التحميل الأولي (شكل الشبكة معروف)
                  child: _loading
                      ? const Center(
                          child: Padding(
                            padding: EdgeInsets.all(A2ZSpace.xxl),
                            child: A2ZSkeletonList(count: 4),
                          ),
                        )
                      : _buildProductsArea(
                          context,
                          filtered,
                          cat,
                          hasCart,
                          surface,
                          ink,
                          line,
                        ),
                ),
              ],
            ),
            if (hasCart)
              Positioned(
                left: 12,
                right: 12,
                bottom: 0,
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 9),
                    child: _buildCartDock(context, surface),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ---------- رأس المتجر ----------
  Widget _buildHeader(
    BuildContext context,
    List<String> cats,
    String cat,
    Color surface,
    Color ink,
    Color line,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: surface,
        border: Border(bottom: BorderSide(color: line)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.035),
            blurRadius: 18,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // السطر العلوي: رجوع + شعار A + العنوان + بحث/مفضلة
          Padding(
            padding: const EdgeInsets.fromLTRB(17, 15, 17, 10),
            child: Row(
              children: [
                _iconBtn(
                  context,
                  icon: Icons.chevron_right_rounded,
                  tooltip: 'رجوع',
                  onTap: () => Navigator.maybePop(context),
                ),
                const SizedBox(width: 8),
                Container(
                  width: 39,
                  height: 39,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    // v16.42: شعار «A» — كان تدرجاً برتقالياً دخيلاً (FF6A2B→F04408)
                    // من المرجع القديم؛ تدرج الهوية الأزرق الملكي المعتمد نفسه.
                    gradient: _kCtaGrad,
                    boxShadow: A2ZShadow.raised(context),
                  ),
                  child: const Text(
                    'A',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 21,
                      fontWeight: FontWeight.w600,
                      height: 1,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'متجر A2Z',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'اكتشف منتجاتنا واختر ما يناسبك',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11, color: _kMuted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                _iconBtn(
                  context,
                  icon: Icons.search_rounded,
                  tooltip: 'بحث في المنتجات',
                  active: _searchOpen,
                  onTap: () {
                    setState(() {
                      _searchOpen = !_searchOpen;
                      if (!_searchOpen) {
                        // إغلاق البحث يلغي أي تطبيق معلّق فوراً
                        _searchSeq++;
                        _searchDebouncer.cancel();
                        _searchCtrl.clear();
                        _search = '';
                      }
                    });
                    if (_searchOpen) {
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (mounted) _searchFocus.requestFocus();
                      });
                    }
                  },
                ),
                const SizedBox(width: 7),
                _iconBtn(
                  context,
                  icon: _favOnly
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  tooltip: _favOnly ? 'إظهار كل المنتجات' : 'عرض المفضلة فقط',
                  active: _favOnly,
                  onTap: () => setState(() {
                    _favOnly = !_favOnly;
                    _category = 'الكل';
                  }),
                ),
              ],
            ),
          ),

          // شريط الملخص
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 11),
            child: Row(
              children: [
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '${_products.length}',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                          color: ink,
                        ),
                      ),
                      const TextSpan(
                        text: ' منتج متاح',
                        style: TextStyle(fontSize: 10.5, color: _kMuted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  width: 7,
                  height: 7,
                  decoration: const BoxDecoration(
                    color: A2Z.success,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    'تحديث المخزون والأسعار مباشرة',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 10.5, color: _kMuted),
                  ),
                ),
              ],
            ),
          ),

          // حقل البحث (يظهر عند الضغط على أيقونة البحث)
          if (_searchOpen)
            Container(
              margin: const EdgeInsets.fromLTRB(15, 0, 15, 11),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              constraints: const BoxConstraints(minHeight: 43),
              decoration: BoxDecoration(
                color: A2Z.softBgOf(context),
                borderRadius: BorderRadius.circular(13),
                border: Border.all(color: line),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.search_rounded,
                    size: 17,
                    color: Color(0xFF8A96A8),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: TextField(
                      controller: _searchCtrl,
                      focusNode: _searchFocus,
                      style: TextStyle(fontSize: 13, color: ink),
                      decoration: InputDecoration(
                        isDense: true,
                        border: InputBorder.none,
                        hintText: 'بحث',
                        hintStyle: const TextStyle(
                          fontSize: 13,
                          color: Color(0xFF8A96A8),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: 11,
                        ),
                      ),
                      onChanged: _onSearchChanged,
                      // زر «تم» على لوحة المفاتيح يطبّق البحث فوراً
                      onSubmitted: (_) => _searchDebouncer.flush(),
                    ),
                  ),
                  if (_search.isNotEmpty)
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        _clearSearch();
                        _searchFocus.requestFocus();
                      },
                      child: const Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 2,
                          vertical: 4,
                        ),
                        child: Icon(
                          Icons.close_rounded,
                          size: 20,
                          color: Color(0xFF8994A5),
                        ),
                      ),
                    ),
                ],
              ),
            ),

          // تصنيفات المنتجات (الكل + الأقسام التي لديها منتجات جاهزة)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: SizedBox(
              height: 32,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 15),
                itemCount: cats.length + 1,
                separatorBuilder: (_, __) => const SizedBox(width: 7),
                itemBuilder: (_, i) {
                  final label = i == 0 ? 'الكل' : cats[i - 1];
                  final selected = cat == label;
                  return GestureDetector(
                    onTap: () => setState(() => _category = label),
                    child: Container(
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(horizontal: 13),
                      decoration: BoxDecoration(
                        color: selected ? _kBrandSoft2Of(context) : surface,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: selected ? _kBrandLineOf(context) : line,
                        ),
                      ),
                      child: Text(
                        label,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: selected ? _kBrandAccent : _kMuted,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _iconBtn(
    BuildContext context, {
    required IconData icon,
    required VoidCallback onTap,
    bool active = false,
    String? tooltip,
  }) {
    // P3-7 (UX): تسمية الأيقونة عند توفر النص
    final btn = GestureDetector(
      onTap: onTap,
      child: Container(
        width: 39,
        height: 39,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? _kBrandSoftOf(context) : A2Z.surfaceOf(context),
          borderRadius: BorderRadius.circular(13),
          border: Border.all(
            color: active ? _kBrandLineOf(context) : A2Z.lineOf(context),
          ),
        ),
        child: Icon(
          icon,
          size: 18,
          color: active ? _kBrand : A2Z.inkOf(context), // v16.42: هوية بدل البرتقالي الدخيل
        ),
      ),
    );
    return tooltip == null ? btn : Tooltip(message: tooltip, child: btn);
  }

  // ---------- منطقة المنتجات ----------
  Widget _buildProductsArea(
    BuildContext context,
    List<Product> filtered,
    String cat,
    bool hasCart,
    Color surface,
    Color ink,
    Color line,
  ) {
    final title = _favOnly
        ? 'منتجاتك المفضلة'
        : (cat == 'الكل' ? 'تسوق منتجاتنا' : cat);
    final sub =
        '${filtered.length} منتج ${_search.trim().isNotEmpty ? 'مطابق لبحثك' : 'متاح الآن'}';

    return RefreshIndicator(
      onRefresh: _load,
      child: LayoutBuilder(
        builder: (ctx, box) {
          final w = box.maxWidth > 1100 ? 1100.0 : box.maxWidth;
          return Center(
            child: SizedBox(
              width: w,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(15, 16, 15, hasCart ? 112 : 28),
                children: [
                  // عنوان القسم + الأحدث
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w600,
                                color: ink,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              sub,
                              style: const TextStyle(
                                fontSize: 10.5,
                                color: _kMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.tune_rounded, size: 14, color: _kMuted),
                          SizedBox(width: 5),
                          Text(
                            'الأحدث',
                            style: TextStyle(fontSize: 10.5, color: _kMuted),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  if (filtered.isEmpty)
                    _buildEmptyState(context, surface, ink, line)
                  else
                    LayoutBuilder(
                      builder: (c2, b2) {
                        final gw = b2.maxWidth;
                        final cols = gw >= 880 ? 4 : (gw >= 560 ? 3 : 2);
                        final mediaH = cols == 4
                            ? 190.0
                            : (cols == 3 ? 175.0 : 145.0);
                        final extent = cols == 4
                            ? 372.0
                            : (cols == 3 ? 356.0 : 316.0);
                        final gap = cols == 4
                            ? 18.0
                            : (cols == 3 ? 15.0 : 12.0);
                        return GridView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          padding: EdgeInsets.zero,
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: cols,
                                crossAxisSpacing: gap,
                                mainAxisSpacing: gap,
                                mainAxisExtent: extent,
                              ),
                          itemCount: filtered.length,
                          itemBuilder: (_, i) {
                            final p = filtered[i];
                            final info =
                                _infos[p.id] ??
                                ProductMethodInfo.fromProduct(p);
                            final isOffer =
                                p.hasSpecialPrice || info.price4 > 0;
                            // v16.48: دخول متدرج لبطاقات واجهة المتجر
                            return ProductEntrance(
                              index: i,
                              child: _ProductCard(
                              product: p,
                              info: info,
                              variants:
                                  _variants[p.id] ?? const <ProductVariant>[],
                              isFav: _favorites.contains(p.id),
                              isOffer: isOffer,
                              mediaHeight: mediaH,
                              cols: cols,
                              onOpen: () => _openDetail(p),
                              onFav: () => _toggleFavorite(p.id),
                              onQuickAdd: () => _quickAdd(p),
                              ),
                            );
                          },
                        );
                      },
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildEmptyState(
    BuildContext context,
    Color surface,
    Color ink,
    Color line,
  ) {
    final icon = _favOnly
        ? Icons.favorite_border_rounded
        : (_search.trim().isNotEmpty
              ? Icons.search_off_rounded
              : Icons.shopping_bag_outlined);
    final title = _favOnly
        ? 'لا توجد منتجات مفضلة بعد'
        : (_products.isNotEmpty
              ? 'لم نعثر على منتجات مطابقة'
              : 'المتجر يستعد لاستقبال منتجاته');
    final body = _favOnly
        ? 'اضغط على علامة القلب في أي منتج لإضافته إلى المفضلة.'
        : (_products.isNotEmpty
              ? 'جرّب تغيير كلمات البحث أو اختر تصنيفاً آخر.'
              : 'ستظهر المنتجات هنا فور إدخال أسعارها وتحديد مخزونها.');
    final showReset = _search.trim().isNotEmpty || _favOnly;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 30, horizontal: 18),
      child: Column(
        children: [
          Container(
            width: 62,
            height: 62,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: _kBrandSoft2,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Icon(icon, size: 27, color: _kBrandAccent),
          ),
          const SizedBox(height: 14),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: ink,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            body,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 11, height: 1.8, color: _kMuted),
          ),
          if (showReset)
            Padding(
              padding: const EdgeInsets.only(top: 15),
              child: GestureDetector(
                onTap: () {
                  _searchCtrl.clear();
                  setState(() {
                    _search = '';
                    _favOnly = false;
                    _category = 'الكل';
                  });
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: _kBrandAccent,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Text(
                    'عرض جميع المنتجات',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ---------- شريط السلة العائم ----------
  Widget _buildCartDock(BuildContext context, Color surface) {
    return GestureDetector(
      onTap: () async {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => CustomerCheckoutView(store: widget.store),
          ),
        );
        if (mounted) await _load();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(17),
          // v16.42: شريط السلة العائم — كان برتقالياً دخيلاً (F04B12→FF7134)؛
          // تدرج الهوية الأزرق الملكي بثلاث درجات (نفس royalBlueGradient) باتجاهه الأصلي.
          gradient: const LinearGradient(
            begin: Alignment.centerRight,
            end: Alignment.centerLeft,
            colors: [A2Z.gradA, A2Z.gradB, A2Z.gradC],
          ),
          boxShadow: A2ZShadow.floating(context),
        ),
        child: Row(
          children: [
            Container(
              width: 37,
              height: 37,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.17),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  const Icon(
                    Icons.shopping_bag_outlined,
                    size: 19,
                    color: Colors.white,
                  ),
                  Positioned(
                    top: -9,
                    right: -10,
                    child: Container(
                      constraints: const BoxConstraints(minWidth: 16),
                      height: 16,
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      alignment: Alignment.center,
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        '$_cartCount',
                        style: const TextStyle(
                          color: _kBrand, // v16.40: هوية بدل البرتقالي الدخيل
                          fontSize: 9,
                          fontWeight: FontWeight.w600,
                          height: 1,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'سلة مشترياتك',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'مراجعة المنتجات وإتمام الطلب',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: Colors.white70, fontSize: 9),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: Money.fmt(_cartTotal),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const TextSpan(
                    text: ' ر.ي',
                    style: TextStyle(color: Colors.white, fontSize: 9),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            const Icon(
              Icons.chevron_left_rounded,
              size: 17,
              color: Colors.white70,
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// بطاقة منتج في الشبكة (مطابقة لـ customer-product-card)
// ============================================================
List<String> _imagesOf(Product p) {
  final out = <String>[];
  for (final s in p.images) {
    final t = s.trim();
    if (t.isNotEmpty) out.add(t);
  }
  if (out.isEmpty) {
    final t = p.image.trim();
    if (t.startsWith('data:') || t.startsWith('http')) out.add(t);
  }
  return out;
}

class _ProductCard extends StatelessWidget {
  final Product product;
  final ProductMethodInfo info;
  final List<ProductVariant> variants;
  final bool isFav;
  final bool isOffer;
  final double mediaHeight;
  final int cols;
  final VoidCallback onOpen;
  final VoidCallback onFav;
  // v3 المرجعي: الإضافة السريعة من البطاقة دون فتح التفاصيل
  final VoidCallback? onQuickAdd;

  const _ProductCard({
    required this.product,
    required this.info,
    required this.variants,
    required this.isFav,
    required this.isOffer,
    required this.mediaHeight,
    required this.cols,
    required this.onOpen,
    required this.onFav,
    this.onQuickAdd,
  });

  @override
  Widget build(BuildContext context) {
    final p = product;
    final m = info.method;
    final ink = A2Z.inkOf(context);
    final line = A2Z.lineOf(context);
    final images = _imagesOf(p);
    final cardImage = images.isNotEmpty ? images.first : '';
    final priceFrom =
        m.isFood ||
        m.isVariants ||
        m.isUnitMulti ||
        (m.isMeasured && !m.isWeight && info.sellMode != 'amount');
    final starting = info.customerStartingPrice(p, variants: variants);
    // v3: أفضل خيار جاهز للإضافة السريعة — ملخصه يظهر فوق السعر
    final offer = quickOfferLine(p, info, variants: variants);
    final minimumPurchase = m.isWeight
        ? info.weightMinInfo(p).minAmount
        : (m.isMeasured && info.sellMode == 'amount' && info.minAmount > 0
              ? info.minAmount
              : starting);
    // P3-10 (UX): حذف التكرار — إذا ساوى الحد الأدنى سعر البداية فسطر
    // «يبدأ من» أعلاه يكفي ولا يُعرض الرقم نفسه مرتين في البطاقة.
    final purchaseLine = minimumPurchase > 0 && minimumPurchase != starting
        ? 'أقل مبلغ للشراء: ${Money.fmt(minimumPurchase)} ر.ي'
        : 'متاح للطلب الآن';
    final category = p.category.trim().isNotEmpty
        ? p.category.trim()
        : 'منتجات';
    final desc = p.desc.trim().isNotEmpty
        ? p.desc.trim()
        : 'منتج متاح للطلب من المتجر';
    final isWide = cols >= 3;

    return GestureDetector(
      onTap: onOpen,
      child: Container(
        decoration: BoxDecoration(
          color: A2Z.surfaceOf(context),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: line),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.045),
              blurRadius: 12,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ---------- الصورة والشارات ----------
            SizedBox(
              height: mediaHeight,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _StoreImage(src: cardImage, fit: BoxFit.cover),
                  if (isOffer)
                    Positioned(
                      top: 9,
                      right: 9,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: _kBrandAccent,
                          borderRadius: BorderRadius.circular(7),
                        ),
                        child: const Text(
                          'عرض خاص',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  Positioned(
                    top: 8,
                    left: 8,
                    // P3-7 (UX): تسمية أيقونة المفضلة على البطاقة
                    child: Tooltip(
                      message: isFav ? 'إزالة من المفضلة' : 'إضافة إلى المفضلة',
                      child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: onFav,
                      child: Container(
                        width: 30,
                        height: 30,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.94),
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.1),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Icon(
                          isFav
                              ? Icons.favorite_rounded
                              : Icons.favorite_border_rounded,
                          size: 15,
                          color: isFav
                              ? A2Z.destructiveOf(context)
                              : A2Z.ink3Of(context),
                        ),
                      ),
                    ),
                    ),
                  ),
                  if (images.length > 1)
                    Positioned(
                      bottom: 8,
                      left: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(
                            0xFF0F172A,
                          ).withValues(alpha: 0.68),
                          borderRadius: BorderRadius.circular(7),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.photo_library_outlined,
                              size: 12,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '${images.length}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 9,
                                height: 1,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),

            // ---------- معلومات المنتج ----------
            Expanded(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  isWide ? 12 : 10,
                  isWide ? 12 : 10,
                  isWide ? 12 : 10,
                  isWide ? 12 : 11,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      category,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        color: _kBrandAccent,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 4),
                    SizedBox(
                      height: isWide ? 42 : 38,
                      child: Text(
                        p.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: isWide ? 14 : 12.5,
                          height: 1.5,
                          fontWeight: FontWeight.w600,
                          color: ink,
                        ),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      desc,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: isWide ? 11 : 10,
                        height: 1.5,
                        color: _kMuted,
                      ),
                    ),
                    const Spacer(),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                offer != null
                                    ? offer.summary
                                    : (priceFrom ? 'يبدأ من' : 'السعر'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 9,
                                  color: _kMuted,
                                  height: 1.2,
                                ),
                              ),
                              const SizedBox(height: 1),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerRight,
                                child: Text.rich(
                                  TextSpan(
                                    children: [
                                      TextSpan(
                                        text: Money.fmt(
                                          offer?.unitPrice ?? starting,
                                        ),
                                        style: TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w600,
                                          color: ink,
                                          height: 1.2,
                                        ),
                                      ),
                                      const TextSpan(
                                        text: ' ر.ي',
                                        style: TextStyle(
                                          fontSize: 9,
                                          fontWeight: FontWeight.w600,
                                          color: _kMuted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        // v3: زر «＋ إضافة» — يضيف أفضل خيار جاهز للسلة مباشرة،
                        // ويعطَّل (رمادي) إن لم يتوفر خيار جاهز
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: offer == null ? null : onQuickAdd,
                          child: Container(
                            height: 32,
                            padding: const EdgeInsets.symmetric(horizontal: 11),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: offer == null
                                  ? A2Z.softBgOf(context)
                                  : _kBrandSoftOf(context),
                              borderRadius: BorderRadius.circular(11),
                              border: Border.all(
                                color: offer == null
                                    ? A2Z.lineOf(context)
                                    : Colors.transparent,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.add_rounded,
                                  size: 15,
                                  color: offer == null
                                      ? A2Z.ink3Of(context)
                                      : _kBrandAccent,
                                ),
                                const SizedBox(width: 2),
                                Text(
                                  'إضافة',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: offer == null
                                        ? A2Z.ink3Of(context)
                                        : _kBrandAccent,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: const BoxDecoration(
                            color: _kOk,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            purchaseLine,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 9,
                              color: _kOk,
                              height: 1.2,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// صورة المنتج (Data URI / Base64 / رابط) مع بديل محايد بلا رموز
// ============================================================
class _StoreImage extends StatelessWidget {
  final String src;
  final BoxFit fit;
  const _StoreImage({required this.src, this.fit = BoxFit.cover});

  @override
  Widget build(BuildContext context) {
    final s = src.trim();
    final fallback = Container(
      color: Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFF14151A)
          : const Color(0xFFF0F3F7),
      alignment: Alignment.center,
      child: const Icon(
        Icons.image_outlined,
        size: 34,
        color: Color(0xFF94A3B8),
      ),
    );
    if (s.isEmpty) return fallback;
    if (s.startsWith('data:')) {
      try {
        final bytes = base64Decode(s.substring(s.indexOf(',') + 1));
        return Image.memory(
          bytes,
          fit: fit,
          gaplessPlayback: true,
          errorBuilder: (_, __, ___) => fallback,
        );
      } catch (_) {
        return fallback;
      }
    }
    if (s.startsWith('http')) {
      return Image.network(s, fit: fit, errorBuilder: (_, __, ___) => fallback);
    }
    if (s.length > 100 && !s.contains(' ')) {
      try {
        final bytes = base64Decode(s);
        return Image.memory(
          bytes,
          fit: fit,
          gaplessPlayback: true,
          errorBuilder: (_, __, ___) => fallback,
        );
      } catch (_) {
        return fallback;
      }
    }
    return fallback;
  }
}

// ============================================================
// نتيجة حساب تفاصيل المنتج (مرآة computeDetailTotal)
// ============================================================
class _DetailCalc {
  final int unitTotal;
  final int grandTotal;
  final MethodOption? chosenOpt;
  final MethodOption? cookObj;
  final int addonsSum;
  final String approx;
  final ProductVariant? variant;
  final String? unitName;
  const _DetailCalc({
    required this.unitTotal,
    required this.grandTotal,
    this.chosenOpt,
    this.cookObj,
    this.addonsSum = 0,
    this.approx = '',
    this.variant,
    this.unitName,
  });
}

// ============================================================
// صفحة تفاصيل المنتج (renderProductDetailView)
// ============================================================
class MethodProductDetailPage extends StatefulWidget {
  final Product product;
  final ProductMethodInfo info;
  final List<ProductVariant> variants;
  final Store store;
  final bool isFav;
  final VoidCallback onToggleFav;

  const MethodProductDetailPage({
    super.key,
    required this.product,
    required this.info,
    required this.variants,
    required this.store,
    required this.isFav,
    required this.onToggleFav,
  });

  @override
  State<MethodProductDetailPage> createState() =>
      _MethodProductDetailPageState();
}

class _MethodProductDetailPageState extends State<MethodProductDetailPage> {
  late Product p;
  late ProductMethodInfo info;
  late SaleMethod m;
  List<String> _images = [];

  int _qty = 1;
  int _imgIndex = 0;
  String? _mealOptId;
  final Set<String> _addons = {};
  final TextEditingController _noteCtrl = TextEditingController();
  String _subMode = 'unit';
  late int _amountMinor;
  late int _gramsVal;
  late final TextEditingController _amountCtrl;
  late final TextEditingController _gramsCtrl;
  late final TextEditingController _dimLengthCtrl;
  late final TextEditingController _dimWidthCtrl;
  late final TextEditingController _dimHeightCtrl;
  String _dimUnit = 'م';
  int _amountStep = 50000; // 500 ر.ي
  int _gramStep = 250;
  late String _unitName;
  String? _cookId;
  String _prep = '';
  int? _variantId;
  bool _canAmount = false;
  bool _canUnit = true;
  bool _fav = false;
  bool _adding = false;

  @override
  void initState() {
    super.initState();
    p = widget.product;
    info = widget.info;
    m = info.method;
    _images = _imagesOf(p);
    _fav = widget.isFav;

    final activeMealOpts = info.mealOptions.where((o) => o.enabled).toList();
    final activeUnits = info.multiUnits.where((u) => u.enabled).toList();
    final pool = widget.variants;
    ProductVariant? initialVariant;
    for (final v in pool) {
      if (v.stockSteps > 0) {
        initialVariant = v;
        break;
      }
    }
    initialVariant ??= pool.isNotEmpty ? pool.first : null;

    final isWeight = m.isMeasured && m.isWeight;
    final wMin = isWeight ? info.weightMinInfo(p) : null;
    _canAmount = isWeight
        ? info.sellMode != 'unit'
        : (m.isMeasured &&
              (info.sellMode == 'amount' || info.sellMode == 'both'));
    _canUnit = isWeight
        ? info.sellMode != 'amount'
        : (m.isMeasured ? info.sellMode != 'amount' : true);
    final minAmt = isWeight
        ? wMin!.minAmount
        : (info.minAmount > 0 ? info.minAmount : 100000);
    final initialGrams = isWeight ? math.max(1000, wMin!.minGrams) : 1000;
    final initialAmount = isWeight
        ? math.max(minAmt, (initialGrams / 1000 * wMin!.kiloPrice).round())
        : minAmt;

    _mealOptId = activeMealOpts.isNotEmpty ? activeMealOpts.first.id : null;
    _subMode =
        (!isWeight &&
            info.sellMode == 'amount' &&
            !(m.calcType == 'meter' && info.dimensionMode != 'linear'))
        ? 'amount'
        : 'unit';
    _unitName = activeUnits.isNotEmpty
        ? activeUnits.first.name
        : (p.unit.trim().isNotEmpty ? p.unit.trim() : m.defaultUnit);
    _cookId = info.cookingOptions.isNotEmpty
        ? info.cookingOptions.first.id
        : null;
    _prep = info.prepOptions.isNotEmpty ? info.prepOptions.first : '';
    _variantId = initialVariant?.id;
    _amountMinor = initialAmount < 0 ? 0 : initialAmount;
    _gramsVal = initialGrams;
    _amountCtrl = TextEditingController(text: '${_amountMinor ~/ 100}');
    _gramsCtrl = TextEditingController(text: '$_gramsVal');
    _dimLengthCtrl = TextEditingController(text: '1');
    _dimWidthCtrl = TextEditingController(text: '1');
    _dimHeightCtrl = TextEditingController(text: '1');
  }

  @override
  void dispose() {
    _noteCtrl.dispose();
    _amountCtrl.dispose();
    _gramsCtrl.dispose();
    _dimLengthCtrl.dispose();
    _dimWidthCtrl.dispose();
    _dimHeightCtrl.dispose();
    super.dispose();
  }

  // ---------- مساعدات الحساب ----------
  int get _kiloPrice => p.price > 0 ? p.price : 100;

  bool get _usesMeterDimensions =>
      m.calcType == 'meter' && info.dimensionMode != 'linear';

  double _dimensionValue(TextEditingController controller) =>
      double.tryParse(controller.text.trim().replaceAll(',', '.')) ?? 0;

  double get _meterMeasure => meterMeasureValue(
    mode: info.dimensionMode,
    length: _dimensionValue(_dimLengthCtrl),
    width: _dimensionValue(_dimWidthCtrl),
    height: _dimensionValue(_dimHeightCtrl),
    unit: _dimUnit,
  );

  String _dimensionNumber(double value) => value
      .toStringAsFixed(2)
      .replaceFirst(RegExp(r'\.00$'), '')
      .replaceFirst(RegExp(r'(\.\d)0$'), r'$1');

  List<MethodOption> get _activeAddons =>
      info.addons.where((a) => a.enabled).toList();

  String _variantLabel(ProductVariant v) {
    final vals = v.options.values.where((e) => e.trim().isNotEmpty).join(' • ');
    return vals.isNotEmpty ? vals : v.label;
  }

  _DetailCalc _calc() {
    final addonsSum = _activeAddons
        .where((a) => _addons.contains(a.id))
        .fold<int>(0, (s, a) => s + a.price);

    if (m.isFood) {
      final activeOpts = info.mealOptions.where((o) => o.enabled).toList();
      MethodOption? chosen;
      for (final o in activeOpts) {
        if (o.id == _mealOptId) {
          chosen = o;
          break;
        }
      }
      chosen ??= activeOpts.isNotEmpty ? activeOpts.first : null;
      final optPrice = chosen?.price ?? p.price;
      final unitTotal = optPrice + addonsSum;
      return _DetailCalc(
        unitTotal: unitTotal,
        grandTotal: unitTotal * _qty,
        chosenOpt: chosen,
        addonsSum: addonsSum,
      );
    }

    if (m.isMeasured) {
      MethodOption? cookObj;
      for (final c in info.cookingOptions) {
        if (c.id == _cookId && c.enabled) {
          cookObj = c;
          break;
        }
      }
      final cookPrice = cookObj?.price ?? 0;
      final extras = cookPrice + addonsSum;

      if (_usesMeterDimensions) {
        final measure = _meterMeasure;
        final dimensionPrice = (measure * p.price).round();
        final measureLabel = info.dimensionMode == 'volume' ? 'م³' : 'م²';
        final total = dimensionPrice + extras;
        return _DetailCalc(
          unitTotal: total,
          grandTotal: total * _qty,
          cookObj: cookObj,
          addonsSum: addonsSum,
          unitName: '${_dimensionNumber(measure)} $measureLabel',
        );
      }

      if (_subMode == 'amount') {
        final amt = _amountMinor < 0 ? 0 : _amountMinor;
        final total = amt + extras;
        return _DetailCalc(
          unitTotal: total,
          grandTotal: total,
          cookObj: cookObj,
          addonsSum: addonsSum,
          approx: calcApproxQtyLabel(amt, p.price, m.calcType),
        );
      }
      if (m.isWeight) {
        final grams = math.max(50, _gramsVal);
        final autoPrice = (grams / 1000 * _kiloPrice).round();
        final label = formatWeightLabel(grams);
        final total = autoPrice + extras;
        return _DetailCalc(
          unitTotal: total,
          grandTotal: total * _qty,
          cookObj: cookObj,
          addonsSum: addonsSum,
          unitName: label,
        );
      }
      MethodUnit? unit;
      for (final u in info.multiUnits) {
        if (u.name == _unitName) {
          unit = u;
          break;
        }
      }
      // v16.45: وحدة موجودة بسعر غير مسعّر (0) كانت تُحصّل من الزبون صفراً —
      // الرجوع لسعر المرجعي (_kiloPrice) عند غياب السعر يعمل فقط للوحدة
      // المفقودة؛ الآن أيضاً عند السعر الفارغ.
      final unitPrice = (unit != null && unit.price > 0)
          ? unit.price
          : _kiloPrice;
      final total = unitPrice + extras;
      return _DetailCalc(
        unitTotal: total,
        grandTotal: total * _qty,
        cookObj: cookObj,
        addonsSum: addonsSum,
        unitName: unit?.name ?? _unitName,
      );
    }

    if (m.isVariants && widget.variants.isNotEmpty) {
      ProductVariant? v;
      for (final x in widget.variants) {
        if (x.id == _variantId) {
          v = x;
          break;
        }
      }
      v ??= widget.variants.first;
      final unitTotal = v.price ?? p.price;
      return _DetailCalc(
        unitTotal: unitTotal,
        grandTotal: unitTotal * _qty,
        variant: v,
      );
    }

    MethodUnit? unit;
    for (final u in info.multiUnits) {
      if (u.name == _unitName) {
        unit = u;
        break;
      }
    }
    // v16.45: وحدة موجودة بسعر غير مسعّر (0) كانت تُحصّل من الزبون صفراً —
    // الرجوع لسعر التجزئة (p.price) عند غياب السعر يعمل فقط للوحدة المفقودة؛
    // الآن أيضاً عند السعر الفارغ (حقل وحدة البيع الفارغ).
    final unitPrice = (unit != null && unit.price > 0) ? unit.price : p.price;
    final total = unitPrice + addonsSum;
    return _DetailCalc(
      unitTotal: total,
      grandTotal: total * _qty,
      addonsSum: addonsSum,
      unitName: unit?.name ?? _unitName,
    );
  }

  double _stockUsage() {
    final qty = _qty < 1 ? 1 : _qty;
    if (_usesMeterDimensions) return _meterMeasure * qty;
    if (_subMode == 'amount') {
      return _amountMinor / math.max(1, p.price).toDouble();
    }
    if (m.isWeight) return (_gramsVal / 1000) * qty;
    MethodUnit? unit;
    for (final u in info.multiUnits) {
      if (u.name == _unitName) {
        unit = u;
        break;
      }
    }
    final f = unit?.stockFactor ?? defaultUnitFactor(m, _unitName);
    // v16.52.2 (بلاغ UX P1): وحدة غير معروفة (مثل «عبوة» لمنتج زيت قديم
    // طريقتها المستنتجة «باللتر») كانت تُرجع معاملاً فارغاً فيَحتجب زر
    // الإضافة للسلة من التفاصيل برسالة تخاطب التاجر. العدل التجاري الصحيح:
    // الوحدة غير القياسية تُباع كعنصر واحد — المخزون يُخصم بحد أدنى 1
    // (نفس سلوك طريقة «بالقطعة والعبوة») بدل حجب الشراء.
    return (f != null && f > 0) ? f * qty : qty.toDouble();
  }

  // ---------- تغيير القيم ----------
  void _incQty() {
    if (m.isVariants) {
      final calc = _calc();
      final selected = calc.variant;
      if (selected == null || _qty >= selected.stockSteps) {
        toast(
          context,
          'وصلت إلى الكمية المتوفرة لهذا المقاس / اللون',
          error: true,
        );
        return;
      }
    } else if (!m.isMeasured && _qty >= p.stock) {
      toast(context, 'لا توجد كمية إضافية متاحة من هذا المنتج', error: true);
      return;
    }
    setState(() => _qty += 1);
  }

  void _decQty() {
    setState(() => _qty = math.max(1, _qty - 1));
  }

  void _toggleFav() {
    setState(() => _fav = !_fav);
    widget.onToggleFav();
  }

  void _setAmountMinor(int v, {bool syncGrams = true}) {
    final val = v < 0 ? 0 : v;
    setState(() {
      _amountMinor = val;
      _amountCtrl.text = '${val ~/ 100}';
      _amountCtrl.selection = TextSelection.collapsed(
        offset: _amountCtrl.text.length,
      );
      if (syncGrams && m.isWeight) {
        _gramsVal = (val / _kiloPrice * 1000).round();
        _gramsCtrl.text = '$_gramsVal';
        _gramsCtrl.selection = TextSelection.collapsed(
          offset: _gramsCtrl.text.length,
        );
      }
    });
  }

  void _setGramsVal(int g, {bool syncAmount = true}) {
    final val = g < 0 ? 0 : g;
    setState(() {
      _gramsVal = val;
      _gramsCtrl.text = '$val';
      _gramsCtrl.selection = TextSelection.collapsed(
        offset: _gramsCtrl.text.length,
      );
      if (syncAmount) {
        _amountMinor = (val / 1000 * _kiloPrice).round();
        _amountCtrl.text = '${_amountMinor ~/ 100}';
        _amountCtrl.selection = TextSelection.collapsed(
          offset: _amountCtrl.text.length,
        );
      }
    });
  }

  // ---------- الإضافة إلى السلة ----------
  Future<void> _addToCart() async {
    if (_adding) return;
    final app = context.read<AppState>();
    if (app.me == null) {
      toast(
        context,
        'يرجى تسجيل الدخول أولاً لإضافة منتجات إلى السلة',
        error: true,
      );
      return;
    }
    final calc = _calc();
    var summary = '';
    if (m.isFood) {
      final chosenName = calc.chosenOpt?.name ?? 'عادي';
      final adds = _activeAddons
          .where((a) => _addons.contains(a.id))
          .map((a) => a.name)
          .join('، ');
      summary = '$chosenName${adds.isNotEmpty ? ' + $adds' : ''}';
    } else if (m.isMeasured) {
      if (m.isWeight) {
        final wMin = info.weightMinInfo(p);
        if (_subMode == 'amount' &&
            wMin.minAmount > 0 &&
            _amountMinor < wMin.minAmount) {
          toast(
            context,
            'الحد الأدنى للبيع هو ${Money.fmt(wMin.minAmount)} ريال (≈ ${Money.fmtInt(wMin.minGrams)} جم)',
            error: true,
          );
          return;
        }
        if (_subMode != 'amount' &&
            wMin.minGrams > 0 &&
            _gramsVal < wMin.minGrams) {
          toast(
            context,
            'الحد الأدنى للبيع هو ${Money.fmtInt(wMin.minGrams)} جرام (≈ ${Money.fmt(wMin.minAmount)} ريال)',
            error: true,
          );
          return;
        }
      } else if (_subMode == 'amount' &&
          info.minAmount > 0 &&
          _amountMinor < info.minAmount) {
        toast(
          context,
          'الحد الأدنى للشراء هو ${Money.fmt(info.minAmount)} ريال',
          error: true,
        );
        return;
      }
      final ckTxt = (calc.cookObj != null && calc.cookObj!.price > 0)
          ? ' + ${calc.cookObj!.name}'
          : '';
      final prepTxt = _prep.isNotEmpty ? ' + $_prep' : '';
      final addsTxt = _activeAddons
          .where((a) => _addons.contains(a.id))
          .map((a) => a.name)
          .join('، ');
      final extraTxt =
          '$ckTxt$prepTxt${addsTxt.isNotEmpty ? ' + $addsTxt' : ''}';
      summary = _usesMeterDimensions
          ? '${_dimensionNumber(_dimensionValue(_dimLengthCtrl))} × ${_dimensionNumber(_dimensionValue(_dimWidthCtrl))}${info.dimensionMode == 'volume' ? ' × ${_dimensionNumber(_dimensionValue(_dimHeightCtrl))}' : ''} $_dimUnit (${calc.unitName})'
          : _subMode == 'amount'
          ? 'بالمبلغ: ${Money.fmtInt(_amountMinor ~/ 100)} ر.ي (≈ ${calc.approx})$extraTxt'
          : '${(m.isWeight && calc.unitName != null) ? calc.unitName : _unitName}$extraTxt';
      final stockUsage = _stockUsage();
      if (!(stockUsage > 0)) {
        toast(
          context,
          'أدخل معامل المخزون لهذه الوحدة من شاشة التسعير أولاً',
          error: true,
        );
        return;
      }
      if (stockUsage > p.stock + 1e-9) {
        toast(context, 'المتوفر من ${p.name} لا يكفي لهذه الكمية', error: true);
        return;
      }
    } else if (m.isVariants) {
      final chosen = calc.variant;
      if (chosen == null || chosen.stockSteps <= 0) {
        toast(context, 'هذا المقاس / اللون غير متوفر حالياً', error: true);
        return;
      }
      if (_qty > chosen.stockSteps) {
        toast(context, 'الكمية المطلوبة غير متاحة لهذا الخيار', error: true);
        return;
      }
      summary = _variantLabel(chosen);
    } else {
      final addsTxt = _activeAddons
          .where((a) => _addons.contains(a.id))
          .map((a) => a.name)
          .join('، ');
      summary = '$_unitName${addsTxt.isNotEmpty ? ' + $addsTxt' : ''}';
    }

    final cartQty = (m.isMeasured && _subMode == 'amount') ? 1 : _qty;
    final noteTxt = _noteCtrl.text.trim();
    final note = [
      if (summary.isNotEmpty) summary,
      if (noteTxt.isNotEmpty) noteTxt,
    ].join(' • ');
    final variantId = m.isVariants ? (_variantId ?? 0) : 0;
    // المرحلة ج: تسعير سطر السلة من خيارات طريقة البيع — السعر الفعلي للوحدة
    // (وجبة+إضافات، وزن بالجرام، مبلغ+طباخة، وحدة مستقلة) وكمية المخزون الفعلية
    // (الجرامات للوزن، عامل الوحدة كالدرزن) وخيارات السطر للعرض والتفريق بين الأسطر.
    final usage = _stockUsage();
    final lineStockUnits = (!m.isFood && !m.isVariants && usage > 0)
        ? usage
        : null;
    final chosenAddons = _activeAddons
        .where((a) => _addons.contains(a.id))
        .map((a) => a.name)
        .toList();
    final optionsJson = jsonEncode({
      'v': 1,
      'method': m.id,
      'summary': summary,
      'qty': cartQty,
      'unitPrice': calc.unitTotal,
      if (m.isFood) 'mealOption': calc.chosenOpt?.name,
      if (chosenAddons.isNotEmpty) 'addons': chosenAddons,
      if (m.isMeasured) 'subMode': _subMode,
      if (m.isMeasured && _subMode == 'amount') 'amount': _amountMinor,
      if (m.isWeight && _subMode != 'amount') 'grams': _gramsVal,
      if ((m.isMeasured && _subMode != 'amount') || m.id == 'unit_general') 'unit': _unitName,
      if (_usesMeterDimensions) ...{
        'dimensionMode': info.dimensionMode,
        'dimensionUnit': _dimUnit,
        'length': _dimensionValue(_dimLengthCtrl),
        'width': _dimensionValue(_dimWidthCtrl),
        if (info.dimensionMode == 'volume')
          'height': _dimensionValue(_dimHeightCtrl),
        'measure': _meterMeasure,
      },
      if (calc.cookObj != null) 'cook': calc.cookObj!.name,
      if (m.isMeasured && _prep.isNotEmpty) 'prep': _prep,
      if (lineStockUnits != null) 'stockUnits': lineStockUnits,
    });

    setState(() => _adding = true);
    await _performAdd(
      cartQty: cartQty,
      note: note,
      variantId: variantId,
      unitPrice: calc.unitTotal,
      stockUnits: lineStockUnits,
      optionsJson: optionsJson,
    );
  }

  Future<void> _performAdd({
    required int cartQty,
    required String note,
    required int variantId,
    required int unitPrice,
    double? stockUnits,
    required String optionsJson,
    String? overrideMode,
  }) async {
    final app = context.read<AppState>();
    if (app.me == null) {
      if (mounted) setState(() => _adding = false);
      return;
    }
    try {
      await app.orders.addToCart(
        app.me!.id,
        p.id,
        cartQty,
        note: note,
        variantId: variantId,
        deliveryMode: overrideMode ?? app.shoppingMode,
        unitPrice: unitPrice,
        stockUnits: stockUnits,
        optionsJson: optionsJson,
      );
      if (!mounted) return;
      toast(context, 'تمت إضافة «${p.name}» للسلة');
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _adding = false);
      await _handleAddError(
        e,
        cartQty: cartQty,
        note: note,
        variantId: variantId,
        unitPrice: unitPrice,
        stockUnits: stockUnits,
        optionsJson: optionsJson,
      );
    }
  }

  Future<void> _handleAddError(
    Object e, {
    required int cartQty,
    required String note,
    required int variantId,
    required int unitPrice,
    double? stockUnits,
    required String optionsJson,
  }) async {
    final msg = e.toString();
    final app = context.read<AppState>();
    if (msg.contains('MERCHANT_DELIVERY_LOCK:') ||
        msg.contains('SELF_SHOPPING_LOCK:')) {
      // v16.47.4 (قرار العميل ٠١/٠١): سلة موحدة تلقائياً — بلا حوار تفريغ.
      // منتج من متجر مختلف يحوّل التسليم تلقائياً إلى «مكاتب توصيل المنصة»
      // (الوضع الذي يدعم الجمع أصلاً) ويُضاف مباشرة، مع رسالة توضح السبب.
      // السلة لا تُفرغ أبداً.
      app.setShoppingMode('PLATFORM_DELIVERY');
      if (!mounted) return;
      setState(() => _adding = true);
      A2ZToast.info(
        context,
        'جمعنا منتجات المتاجر المختلفة في سلتك عبر مكاتب توصيل المنصة',
      );
      await _performAdd(
        cartQty: cartQty,
        note: note,
        variantId: variantId,
        unitPrice: unitPrice,
        stockUnits: stockUnits,
        optionsJson: optionsJson,
        overrideMode: 'PLATFORM_DELIVERY',
      );
      return;
    }
    final cleanMsg = msg
        .replaceFirst(RegExp(r'^.*?(MERCHANT_UNSUPPORTED:|OpFail:\s*)'), '')
        .replaceFirst(RegExp(r'^Exception:\s*'), '')
        .trim();
    toast(
      context,
      cleanMsg.isNotEmpty ? cleanMsg : 'تعذر إضافة الصنف إلى السلة',
      error: true,
    );
  }

  // ---------- البناء ----------
  @override
  Widget build(BuildContext context) {
    final calc = _calc();
    final ink = A2Z.inkOf(context);
    final line = A2Z.lineOf(context);
    final activeMealOpts = info.mealOptions.where((o) => o.enabled).toList();
    final activeAddons = _activeAddons;
    final activeUnits = info.multiUnits.where((u) => u.enabled).toList();
    final activeCook = info.cookingOptions.where((c) => c.enabled).toList();
    final isWeight = m.isMeasured && m.isWeight;
    final showQty = !(m.isMeasured && _subMode == 'amount');

    return Scaffold(
      backgroundColor: A2Z.surfaceOf(context),
      body: Stack(
        children: [
          Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.only(bottom: 112),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // ---------- غلاف الصورة ----------
                      SizedBox(
                        height: 270,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            Hero(
                              // v16.48: طيران الصورة من بطاقة السوق إلى التفاصيل —
                              // استمرارية بصرية بلا أي تغيير في خط أنابيب الصور.
                              tag: 'pimg-${widget.product.id}',
                              child: Container(
                              decoration: const BoxDecoration(
                                color: Color(0xFF0F172A),
                                borderRadius: BorderRadius.vertical(
                                  bottom: Radius.circular(28),
                                ),
                              ),
                              clipBehavior: Clip.antiAlias,
                              // v16.40 (بلاغ العميل «صورة المنتج تختفي في
                              // التفاصيل»): كانت الخلفية عند غياب صور ملتقطة
                              // ترسم أيقونة محايدة، بينما بطاقة السوق تعرض
                              // للمنتج نفسه صورته من أصوله — الآن نفس خط
                              // الأنابيب: صورة ملتقطة/رابط ← أصل المنتج ←
                              // أيقونة القسم.
                              child: _images.isNotEmpty
                                  ? _StoreImage(
                                      src: _images[_imgIndex.clamp(
                                        0,
                                        _images.length - 1,
                                      )],
                                    )
                                  : ProductMediaImage(
                                      category: widget.product.category,
                                      name: widget.product.name,
                                      size: 270,
                                      borderRadius: 0,
                                      fit: BoxFit.cover,
                                    ),
                              ),
                            ),
                            Positioned(
                              top: 16,
                              left: 16,
                              right: 16,
                              child: SafeArea(
                                bottom: false,
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Tooltip(
                                      message: 'رجوع',
                                      child: GestureDetector(
                                      onTap: () => Navigator.maybePop(context),
                                      child: Container(
                                        width: 40,
                                        height: 40,
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                          color: Colors.white.withValues(
                                            alpha: 0.95,
                                          ),
                                          shape: BoxShape.circle,
                                          boxShadow: [
                                            BoxShadow(
                                              color: Colors.black.withValues(
                                                alpha: 0.12,
                                              ),
                                              blurRadius: 10,
                                              offset: const Offset(0, 3),
                                            ),
                                          ],
                                        ),
                                        child: const Icon(
                                          Icons.chevron_right_rounded,
                                          size: 22,
                                          color: Color(0xFF111827),
                                        ),
                                      ),
                                      ),
                                    ),
                                    Tooltip(
                                      message: _fav ? 'إزالة من المفضلة' : 'إضافة إلى المفضلة',
                                      child: GestureDetector(
                                      onTap: _toggleFav,
                                      child: Container(
                                        width: 40,
                                        height: 40,
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                          color: Colors.white.withValues(
                                            alpha: 0.95,
                                          ),
                                          shape: BoxShape.circle,
                                          boxShadow: [
                                            BoxShadow(
                                              color: Colors.black.withValues(
                                                alpha: 0.12,
                                              ),
                                              blurRadius: 10,
                                              offset: const Offset(0, 3),
                                            ),
                                          ],
                                        ),
                                        child: Icon(
                                          _fav
                                              ? Icons.favorite_rounded
                                              : Icons.favorite_border_rounded,
                                          size: 19,
                                          color: _fav
                                              ? _kBrand
                                              : const Color(0xFF111827),
                                        ),
                                      ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      // ---------- شريط الصور المصغرة ----------
                      if (_images.length > 1)
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: SizedBox(
                            height: 56,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                              ),
                              itemCount: _images.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(width: 8),
                              itemBuilder: (_, i) => GestureDetector(
                                onTap: () => setState(() => _imgIndex = i),
                                child: Container(
                                  width: 56,
                                  height: 56,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: i == _imgIndex
                                          ? _kBrand
                                          : Colors.transparent,
                                      width: 2,
                                    ),
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: _StoreImage(src: _images[i]),
                                ),
                              ),
                            ),
                          ),
                        ),

                      // نقطة البراند
                      Center(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 12, bottom: 4),
                          child: Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              color: _kBrand,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                      ),

                      // ---------- العنوان والسعر والكمية ----------
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (p.category.trim().isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 4),
                                child: Text(
                                  p.category.trim(),
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: _kBrand,
                                  ),
                                ),
                              ),
                            Text(
                              p.name,
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                                color: ink,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              p.desc.trim().isNotEmpty
                                  ? p.desc.trim()
                                  : 'منتج متاح للطلب. اختر الخيار المناسب لمعرفة السعر النهائي.',
                              style: TextStyle(
                                fontSize: 13,
                                height: 1.6,
                                color: A2Z.inkSoftOf(context),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              m.isVariants
                                  ? 'خيارات المقاسات والألوان المتاحة للطلب'
                                  : 'متاح للطلب الآن',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: A2Z.okOf(context),
                              ),
                            ),
                            const SizedBox(height: 16),
                            Row(
                              children: [
                                Expanded(
                                  child: Text.rich(
                                    TextSpan(
                                      children: [
                                        TextSpan(
                                          text: Money.fmt(calc.unitTotal),
                                          style: TextStyle(
                                            fontSize: 20,
                                            fontWeight: FontWeight.w700,
                                            color: ink,
                                          ),
                                        ),
                                        TextSpan(
                                          text: ' ريال يمني',
                                          style: TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                            color: ink,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                if (showQty)
                                  _buildQtyControl(context, ink, line),
                              ],
                            ),
                          ],
                        ),
                      ),

                      Container(height: 1, color: line),

                      // ---------- الخيارات حسب طريقة البيع ----------
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: _buildOptions(
                            context,
                            activeMealOpts: activeMealOpts,
                            activeAddons: activeAddons,
                            activeUnits: activeUnits,
                            activeCook: activeCook,
                            isWeight: isWeight,
                            ink: ink,
                            line: line,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),

          // ---------- الشريط السفلي العائم ----------
          Positioned(
            left: 16,
            right: 16,
            bottom: 16,
            child: SafeArea(
              top: false,
              child: Container(
                decoration: BoxDecoration(
                  gradient: _kCtaGrad,
                  borderRadius: BorderRadius.circular(999),
                  boxShadow: A2ZShadow.floating(context),
                ),
                clipBehavior: Clip.antiAlias,
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: _adding ? null : _addToCart,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 14,
                      ),
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final addLabel = Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (_adding)
                                const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              else
                                const Icon(
                                  Icons.shopping_cart_outlined,
                                  size: 18,
                                  color: Colors.white,
                                ),
                              const SizedBox(width: 7),
                              const Text(
                                'إضافة إلى السلة',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          );
                          final total = Text(
                            Money.fmt(calc.grandTotal),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 14.5,
                              fontWeight: FontWeight.w600,
                            ),
                          );
                          if (constraints.maxWidth < 410) {
                            return Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Row(
                                  children: [
                                    Expanded(child: addLabel),
                                    total,
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: _continueShoppingButton(),
                                ),
                              ],
                            );
                          }
                          return Row(
                            children: [
                              addLabel,
                              const Spacer(),
                              total,
                              const SizedBox(width: 10),
                              _continueShoppingButton(),
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQtyControl(BuildContext context, Color ink, Color line) {
    if (_qty > 1) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: A2Z.surfaceOf(context),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: line),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _incQty,
              child: SizedBox(
                width: 28,
                height: 28,
                child: Tooltip(message: 'زيادة الكمية', child: Icon(Icons.add_rounded, size: 17, color: ink)),
              ),
            ),
            SizedBox(
              width: 22,
              child: Text(
                '$_qty',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: ink,
                ),
              ),
            ),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _decQty,
              child: SizedBox(
                width: 28,
                height: 28,
                child: Tooltip(message: 'إنقاص الكمية', child: Icon(Icons.remove_rounded, size: 17, color: ink)),
              ),
            ),
          ],
        ),
      );
    }
    return GestureDetector(
      onTap: _incQty,
      child: Container(
        width: 40,
        height: 38,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: A2Z.surfaceOf(context),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: line, width: 1.5),
        ),
        child: Tooltip(message: 'زيادة الكمية', child: Icon(Icons.add_rounded, size: 20, color: ink)),
      ),
    );
  }

  Widget _continueShoppingButton() => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: () => Navigator.maybePop(context),
    child: const Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'متابعة التسوق',
          style: TextStyle(
            color: Colors.white,
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        SizedBox(width: 2),
        Icon(Icons.chevron_left_rounded, size: 16, color: Colors.white),
      ],
    ),
  );

  Widget _radio(bool checked) {
    return Container(
      width: 22,
      height: 22,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: A2Z.surfaceOf(context),
        border: Border.all(
          color: checked ? _kBrand : const Color(0xFF94A3B8),
          width: 2,
        ),
      ),
      child: checked
          ? Container(
              width: 11,
              height: 11,
              decoration: const BoxDecoration(
                color: _kBrand,
                shape: BoxShape.circle,
              ),
            )
          : null,
    );
  }

  Widget _check(bool checked) {
    return Container(
      width: 21,
      height: 21,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: checked ? _kBrand : A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(
          color: checked ? _kBrand : const Color(0xFF94A3B8),
          width: 2,
        ),
      ),
      child: checked
          ? const Icon(Icons.check_rounded, size: 14, color: Colors.white)
          : null,
    );
  }

  Widget _optionRow({
    required String title,
    required String subtitle,
    required bool selected,
    required VoidCallback onTap,
    bool checkbox = false,
    Color? titleColor,
  }) {
    final ink = A2Z.inkOf(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: titleColor ?? ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(fontSize: 12, color: _kMuted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          checkbox ? _check(selected) : _radio(selected),
        ],
      ),
    );
  }

  Widget _sectionTitle(String text) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w700,
        color: A2Z.inkOf(context),
      ),
    );
  }

  Widget _dividerLine(Color line) => Container(height: 1, color: line);

  Widget _badge(String text, {bool orange = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: orange ? _kBrandSoftOf(context) : Colors.transparent,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: orange ? _kBrandDark : _kMuted,
        ),
      ),
    );
  }

  List<Widget> _buildOptions(
    BuildContext context, {
    required List<MethodOption> activeMealOpts,
    required List<MethodOption> activeAddons,
    required List<MethodUnit> activeUnits,
    required List<MethodOption> activeCook,
    required bool isWeight,
    required Color ink,
    required Color line,
  }) {
    final children = <Widget>[];

    // ============ المطاعم ============
    if (m.isFood) {
      if (activeMealOpts.isNotEmpty) {
        children.add(_sectionTitle('الكمية'));
        children.add(const SizedBox(height: 12));
        for (final opt in activeMealOpts) {
          children.add(
            _optionRow(
              title: opt.name,
              subtitle: '${Money.fmt(opt.price)} ريال',
              selected: _mealOptId == opt.id,
              onTap: () => setState(() => _mealOptId = opt.id),
            ),
          );
          children.add(const SizedBox(height: 14));
        }
      }
      if (activeAddons.isNotEmpty) {
        if (children.isNotEmpty) {
          children.add(_dividerLine(line));
          children.add(const SizedBox(height: 24));
        }
        children.add(_sectionTitle('الإضافات والتوابع'));
        children.add(const SizedBox(height: 12));
        for (final ad in activeAddons) {
          final checked = _addons.contains(ad.id);
          children.add(
            _optionRow(
              title: ad.name,
              subtitle: ad.price > 0 ? '${Money.fmt(ad.price)} ريال' : 'مجاني',
              selected: checked,
              checkbox: true,
              onTap: () => setState(() {
                if (checked) {
                  _addons.remove(ad.id);
                } else {
                  _addons.add(ad.id);
                }
              }),
            ),
          );
          children.add(const SizedBox(height: 16));
        }
      }
      children.add(const SizedBox(height: 8));
      children.add(
        Container(
          decoration: BoxDecoration(
            color: A2Z.softBgOf(context),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: line, width: 1.5),
          ),
          child: TextField(
            controller: _noteCtrl,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: ink,
            ),
            decoration: const InputDecoration(
              hintText: 'ملاحظة للمطعم (اختياري)...',
              hintStyle: TextStyle(
                fontSize: 13,
                color: _kMuted,
                fontWeight: FontWeight.w400,
              ),
              border: InputBorder.none,
              contentPadding: EdgeInsets.symmetric(
                horizontal: 13,
                vertical: 12,
              ),
            ),
          ),
        ),
      );
      return children;
    }

    // ============ المقاسات والألوان ============
    if (m.isVariants) {
      children.add(_sectionTitle('اختر المقاس واللون'));
      children.add(const SizedBox(height: 12));
      final inStock = widget.variants.where((v) => v.stockSteps > 0).toList();
      if (inStock.isEmpty) {
        children.add(
          Text(
            'لا توجد خيارات متاحة حالياً.',
            style: TextStyle(fontSize: 12, color: A2Z.destructiveOf(context)),
          ),
        );
      } else {
        children.add(
          LayoutBuilder(
            builder: (ctx, box) {
              final w = (box.maxWidth - 8) / 2;
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final v in inStock)
                    SizedBox(
                      width: w,
                      child: GestureDetector(
                        onTap: () => setState(() {
                          _variantId = v.id;
                          _qty = 1;
                        }),
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: _variantId == v.id
                                ? _kBrandSoft
                                : A2Z.surfaceOf(context),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: _variantId == v.id ? _kBrand : line,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _variantLabel(v),
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: ink,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${Money.fmt(v.price ?? p.price)} ريال • متاح للاختيار',
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: _kMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        );
      }
      return children;
    }

    // ============ بالقطعة / الوحدة المتعددة ============
    if (m.isUnitMulti) {
      children.add(_sectionTitle('اختر الصنف / الوحدة'));
      children.add(const SizedBox(height: 12));
      for (final u in activeUnits) {
        children.add(
          _optionRow(
            title: u.name,
            subtitle: '${Money.fmt(u.price)} ريال',
            selected: _unitName == u.name,
            onTap: () => setState(() => _unitName = u.name),
          ),
        );
        children.add(const SizedBox(height: 14));
      }
      if (activeUnits.isEmpty) {
        final fallbackUnit = p.unit.trim().isNotEmpty
            ? p.unit.trim()
            : m.defaultUnit;
        children.add(
          _optionRow(
            title: fallbackUnit,
            subtitle: '${Money.fmt(p.price)} ريال',
            selected: true,
            onTap: () {},
          ),
        );
      }
      if (activeAddons.isNotEmpty) {
        children.add(const SizedBox(height: 18));
        children.add(_sectionTitle('إضافات اختيارية'));
        children.add(const SizedBox(height: 10));
        for (final addon in activeAddons) {
          final checked = _addons.contains(addon.id);
          children.add(
            _optionRow(
              title: addon.name,
              subtitle: addon.price > 0
                  ? '${Money.fmt(addon.price)} ريال'
                  : 'مجاني',
              selected: checked,
              checkbox: true,
              onTap: () => setState(() {
                if (checked) {
                  _addons.remove(addon.id);
                } else {
                  _addons.add(addon.id);
                }
              }),
            ),
          );
          children.add(const SizedBox(height: 12));
        }
      }
      return children;
    }

    // ============ الطرق المقيسة (كيلو / متر / لتر) ============
    if (m.isMeasured) {
      // مفتاح التبديل بين الوحدة والمبلغ
      final dimensionedMeter = _usesMeterDimensions;
      if (!dimensionedMeter && _canAmount && _canUnit) {
        children.add(
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: A2Z.softBgOf(context),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: line),
            ),
            child: Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _subMode = 'unit'),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: _subMode == 'unit'
                            ? A2Z.surfaceOf(context)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: _subMode == 'unit'
                            ? [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.06),
                                  blurRadius: 6,
                                  offset: const Offset(0, 1),
                                ),
                              ]
                            : null,
                      ),
                      child: Text(
                        'بال${m.amountUnitName ?? m.defaultUnit} / الوحدة',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: _subMode == 'unit'
                              ? ink
                              : A2Z.inkSoftOf(context),
                        ),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _subMode = 'amount'),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: _subMode == 'amount'
                            ? A2Z.surfaceOf(context)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: _subMode == 'amount'
                            ? [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.06),
                                  blurRadius: 6,
                                  offset: const Offset(0, 1),
                                ),
                              ]
                            : null,
                      ),
                      child: Text(
                        'بالسعر / المبلغ',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: _subMode == 'amount'
                              ? _kBrand
                              : A2Z.inkSoftOf(context),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
        children.add(const SizedBox(height: 24));
      }

      if (dimensionedMeter) {
        final isVolume = info.dimensionMode == 'volume';
        children.add(
          _sectionTitle(
            isVolume ? 'أدخل الطول والعرض والارتفاع' : 'أدخل الطول والعرض',
          ),
        );
        children.add(const SizedBox(height: 8));
        children.add(
          Text(
            isVolume
                ? 'يُحسب السعر من الحجم بالمتر المكعب × سعر المتر المكعب.'
                : 'يُحسب السعر من المساحة بالمتر المربع × سعر المتر المربع.',
            style: const TextStyle(fontSize: 11, height: 1.5, color: _kMuted),
          ),
        );
        children.add(const SizedBox(height: 10));
        children.add(
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _dimensionField('الطول', _dimLengthCtrl),
              _dimensionField('العرض', _dimWidthCtrl),
              if (isVolume) _dimensionField('الارتفاع', _dimHeightCtrl),
            ],
          ),
        );
        children.add(const SizedBox(height: 10));
        children.add(
          Row(
            children: [
              _stepBtn(
                'متر',
                _dimUnit == 'م',
                () => setState(() => _dimUnit = 'م'),
              ),
              const SizedBox(width: 8),
              _stepBtn(
                'سنتيمتر',
                _dimUnit == 'سم',
                () => setState(() => _dimUnit = 'سم'),
              ),
            ],
          ),
        );
        children.add(const SizedBox(height: 10));
        children.add(
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
            decoration: BoxDecoration(
              color: _kBrandSoftOf(context),
              borderRadius: BorderRadius.circular(13),
              border: Border.all(color: _kBrandLineOf(context)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    isVolume ? 'الحجم المحسوب' : 'المساحة المحسوبة',
                    style: TextStyle(fontSize: 11, color: _kBrandDark),
                  ),
                ),
                Text(
                  '${_dimensionNumber(_meterMeasure)} ${isVolume ? 'م³' : 'م²'}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: _kBrand,
                  ),
                ),
              ],
            ),
          ),
        );
        children.add(const SizedBox(height: 14));
      }

      // ---------- وضع المبلغ ----------
      if (!dimensionedMeter && _subMode == 'amount') {
        final wMin = isWeight
            ? info.weightMinInfo(p)
            : (
                mode: 'amount',
                minAmount: info.minAmount > 0 ? info.minAmount : 0,
                minGrams: 0,
                kiloPrice: p.price,
              );
        final minBadge = (isWeight && wMin.minAmount > 0)
            ? 'الحد الأدنى: ${Money.fmt(wMin.minAmount)} ر.ي ≈ ${Money.fmtInt(wMin.minGrams)} جم'
            : 'الحد الأدنى: ${Money.fmt(wMin.minAmount)} ر.ي';

        children.add(
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: _sectionTitle('حدد المبلغ المطلوب (ريال)')),
              const SizedBox(width: 8),
              Flexible(child: _badge(minBadge, orange: true)),
            ],
          ),
        );
        children.add(const SizedBox(height: 12));

        // خطوات المبلغ السريعة
        children.add(
          const Text(
            'مقدار الزيادة / النقصان السريع (+ / -)',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: _kMuted,
            ),
          ),
        );
        children.add(const SizedBox(height: 6));
        children.add(
          Row(
            children: [
              for (final st in [200, 500, 1000]) ...[
                Expanded(
                  child: _stepBtn(
                    '+$st ريال',
                    _amountStep == st * 100,
                    () => setState(() => _amountStep = st * 100),
                  ),
                ),
                if (st != 1000) const SizedBox(width: 8),
              ],
            ],
          ),
        );
        children.add(const SizedBox(height: 12));

        // حقل المبلغ مع + و −
        children.add(
          Row(
            children: [
              _bigStepBtn(
                '+',
                brand: true,
                onTap: () => _setAmountMinor(_amountMinor + _amountStep),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _amountCtrl,
                  textAlign: TextAlign.center,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: false,
                  ),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9]')),
                  ],
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: ink,
                  ),
                  decoration: InputDecoration(
                    hintText: 'اكتب المبلغ يدوي...',
                    hintStyle: const TextStyle(fontSize: 12, color: _kMuted),
                    isDense: true,
                    filled: true,
                    fillColor: A2Z.softBgOf(context),
                    contentPadding: const EdgeInsets.symmetric(
                      vertical: 13,
                      horizontal: 10,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: line, width: 1.5),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: _kBrand, width: 1.5),
                    ),
                  ),
                  onChanged: (t) {
                    final v = Money.parseCur(t.trim());
                    final a = v < 0 ? 0 : v;
                    setState(() {
                      _amountMinor = a;
                      if (isWeight) {
                        _gramsVal = (a / _kiloPrice * 1000).round();
                        _gramsCtrl.text = '$_gramsVal';
                      }
                    });
                  },
                ),
              ),
              const SizedBox(width: 8),
              _bigStepBtn(
                '−',
                brand: false,
                onTap: () {
                  final minA = isWeight ? wMin.minAmount : info.minAmount;
                  _setAmountMinor(math.max(minA, _amountMinor - _amountStep));
                },
              ),
            ],
          ),
        );
        children.add(const SizedBox(height: 12));

        // المبالغ الجاهزة
        final quick = [
          500,
          1000,
          1500,
          2000,
          3000,
          5000,
        ].where((a) => a * 100 >= wMin.minAmount).toList();
        if (quick.isNotEmpty) {
          children.add(
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final amt in quick)
                  GestureDetector(
                    onTap: () => _setAmountMinor(amt * 100),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: _amountMinor == amt * 100
                            ? _kBrandSoft
                            : A2Z.surfaceOf(context),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: _amountMinor == amt * 100 ? _kBrand : line,
                        ),
                      ),
                      child: Text(
                        '${Money.fmtInt(amt)} ر.ي',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: _amountMinor == amt * 100
                              ? _kBrand
                              : A2Z.inkSoftOf(context),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          );
          children.add(const SizedBox(height: 12));
        }

        children.add(
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: _kBrandSoft,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _kBrandLine),
            ),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'تحصل على كمية',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: _kBrandMid,
                    ),
                  ),
                ),
                Text(
                  _calc().approx,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: _kBrand,
                  ),
                ),
              ],
            ),
          ),
        );
        return children;
      }

      // ---------- وضع اختيار الوزن ----------
      if (isWeight) {
        final wMin = info.weightMinInfo(p);
        final curGrams = _gramsVal <= 0 ? 1000 : _gramsVal;
        final curAutoPrice = (curGrams / 1000 * wMin.kiloPrice).round();
        final badgeText = wMin.minGrams > 0
            ? 'الحد الأدنى: ${Money.fmtInt(wMin.minGrams)} جم ≈ ${Money.fmt(wMin.minAmount)} ر.ي'
            : 'سعر الكيلو: ${Money.fmt(p.price)} ر.ي';

        children.add(
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: _sectionTitle('اختر الوزن (بالكيلو / الجرام)')),
              const SizedBox(width: 8),
              Flexible(child: _badge(badgeText, orange: true)),
            ],
          ),
        );
        children.add(const SizedBox(height: 12));

        const presets = [
          (g: 250, label: 'ربع كيلو', sub: '250 جم'),
          (g: 500, label: 'نص كيلو', sub: '500 جم'),
          (g: 750, label: 'كيلو إلا ربع', sub: '750 جم'),
          (g: 1000, label: 'كيلو', sub: '1000 جم'),
          (g: 1500, label: 'كيلو ونص', sub: '1500 جم'),
          (g: 2000, label: 'اثنين كيلو', sub: '2000 جم'),
        ];
        children.add(
          LayoutBuilder(
            builder: (ctx, box) {
              final w = (box.maxWidth - 8) / 2;
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final wgt in presets)
                    SizedBox(
                      width: w,
                      child: Builder(
                        builder: (c3) {
                          final wPrice = (wgt.g / 1000 * wMin.kiloPrice)
                              .round();
                          final active = curGrams == wgt.g;
                          final belowMin =
                              wMin.minGrams > 0 && wgt.g < wMin.minGrams;
                          return Opacity(
                            opacity: belowMin && !active ? 0.5 : 1,
                            child: GestureDetector(
                              onTap: () => _setGramsVal(wgt.g),
                              child: Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: active
                                      ? _kBrandSoftOf(context)
                                      : A2Z.surfaceOf(context),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: active ? _kBrand : line,
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            wgt.label,
                                            style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w700,
                                              color: active ? _kBrand : ink,
                                            ),
                                          ),
                                        ),
                                        Text(
                                          wgt.sub,
                                          style: const TextStyle(
                                            fontSize: 10.5,
                                            color: _kMuted,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            '${Money.fmt(wPrice)} ريال',
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                              color: active
                                                  ? _kBrandDark
                                                  : A2Z.inkSoftOf(context),
                                            ),
                                          ),
                                        ),
                                        if (belowMin)
                                          Text(
                                            'أقل من الحد',
                                            style: TextStyle(
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.w600,
                                              color: A2ZTokens.of(
                                                context,
                                              ).warning,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                ],
              );
            },
          ),
        );
        children.add(const SizedBox(height: 14));

        children.add(
          const Text(
            'مقدار زيادة / نقصان الجرامات (+ / -)',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: _kMuted,
            ),
          ),
        );
        children.add(const SizedBox(height: 6));
        children.add(
          Row(
            children: [
              for (final st in [50, 100, 250]) ...[
                Expanded(
                  child: _stepBtn(
                    '±$st جم',
                    _gramStep == st,
                    () => setState(() => _gramStep = st),
                  ),
                ),
                if (st != 250) const SizedBox(width: 8),
              ],
            ],
          ),
        );
        children.add(const SizedBox(height: 12));

        children.add(
          Row(
            children: [
              _bigStepBtn(
                '+',
                brand: true,
                onTap: () {
                  final cur = _gramsVal <= 0 ? 1000 : _gramsVal;
                  _setGramsVal(cur + _gramStep);
                },
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _gramsCtrl,
                  textAlign: TextAlign.center,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: false,
                  ),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9]')),
                  ],
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: ink,
                  ),
                  decoration: InputDecoration(
                    hintText: 'عدد الجرامات...',
                    hintStyle: const TextStyle(fontSize: 12, color: _kMuted),
                    isDense: true,
                    filled: true,
                    fillColor: A2Z.softBgOf(context),
                    contentPadding: const EdgeInsets.symmetric(
                      vertical: 13,
                      horizontal: 10,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: line, width: 1.5),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: _kBrand, width: 1.5),
                    ),
                  ),
                  onChanged: (t) {
                    final g = int.tryParse(t.trim());
                    final gg = (g == null || g < 0) ? 0 : g;
                    setState(() {
                      _gramsVal = gg;
                      _amountMinor = (gg / 1000 * _kiloPrice).round();
                      _amountCtrl.text = '${_amountMinor ~/ 100}';
                    });
                  },
                ),
              ),
              const SizedBox(width: 8),
              _bigStepBtn(
                '−',
                brand: false,
                onTap: () {
                  final st = _gramStep;
                  final minG = math.max(50, wMin.minGrams);
                  final cur = _gramsVal <= 0 ? 1000 : _gramsVal;
                  _setGramsVal(math.max(minG, cur - st));
                },
              ),
            ],
          ),
        );
        children.add(const SizedBox(height: 12));

        children.add(
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: _kBrandSoft,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _kBrandLine),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'المبلغ المقابل (${formatWeightLabel(curGrams)})',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: _kBrandMid,
                    ),
                  ),
                ),
                Text(
                  '${Money.fmt(curAutoPrice)} ر.ي',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: _kBrand,
                  ),
                ),
              ],
            ),
          ),
        );
        return children;
      }

      // ---------- وضع الوحدات (متر / لتر) ----------
      if (!dimensionedMeter) {
        children.add(_sectionTitle('اختر الحجم / الوحدة'));
        children.add(const SizedBox(height: 12));
        for (final u in activeUnits) {
          children.add(
            _optionRow(
              title: u.name,
              subtitle: '${Money.fmt(u.price)} ريال',
              selected: _unitName == u.name,
              onTap: () => setState(() => _unitName = u.name),
            ),
          );
          children.add(const SizedBox(height: 14));
        }
      }
    }

    // ============ أقسام إضافية للطرق المقيسة ============
    if (m.isMeasured) {
      if (activeCook.isNotEmpty) {
        children.add(_dividerLine(line));
        children.add(const SizedBox(height: 24));
        children.add(
          Row(
            children: [
              Expanded(child: _sectionTitle('الطباخة (منفصل عن سعر السمك)')),
              _badge('اختياري', orange: true),
            ],
          ),
        );
        children.add(const SizedBox(height: 12));
        for (final ck in activeCook) {
          children.add(
            _optionRow(
              title: ck.name,
              subtitle: ck.price > 0
                  ? '+ ${Money.fmt(ck.price)} ريال'
                  : 'مجاني (بدون طباخة)',
              selected: _cookId == ck.id,
              onTap: () => setState(() => _cookId = ck.id),
            ),
          );
          children.add(const SizedBox(height: 12));
        }
      }
      if (activeAddons.isNotEmpty) {
        children.add(_dividerLine(line));
        children.add(const SizedBox(height: 24));
        children.add(
          Row(
            children: [
              Expanded(child: _sectionTitle('التوابع والإضافات (منفصل)')),
              _badge('متعدد'),
            ],
          ),
        );
        children.add(const SizedBox(height: 12));
        for (final a in activeAddons) {
          final checked = _addons.contains(a.id);
          children.add(
            _optionRow(
              title: a.name,
              subtitle: '+ ${Money.fmt(a.price)} ريال',
              selected: checked,
              checkbox: true,
              onTap: () => setState(() {
                if (checked) {
                  _addons.remove(a.id);
                } else {
                  _addons.add(a.id);
                }
              }),
            ),
          );
          children.add(const SizedBox(height: 12));
        }
      }
      if (info.prepOptions.isNotEmpty && info.cookingOptions.isEmpty) {
        children.add(_dividerLine(line));
        children.add(const SizedBox(height: 24));
        children.add(_sectionTitle('طريقة التجهيز'));
        children.add(const SizedBox(height: 12));
        for (final pr in info.prepOptions) {
          children.add(
            _optionRow(
              title: pr,
              subtitle: '',
              selected: _prep == pr,
              onTap: () => setState(() => _prep = pr),
            ),
          );
          children.add(const SizedBox(height: 12));
        }
      }
    }

    return children;
  }

  Widget _stepBtn(String label, bool active, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? A2Z.primaryOf(context) : A2Z.surfaceOf(context),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: active ? A2Z.primaryOf(context) : A2Z.lineOf(context),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: active
                ? Theme.of(context).colorScheme.onPrimary
                : A2Z.inkOf(context),
          ),
        ),
      ),
    );
  }

  Widget _dimensionField(String label, TextEditingController controller) {
    return SizedBox(
      width: 112,
      child: TextField(
        controller: controller,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
        ],
        decoration: InputDecoration(
          labelText: label,
          suffixText: _dimUnit,
          isDense: true,
          filled: true,
          fillColor: A2Z.softBgOf(context),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        ),
        onChanged: (_) => setState(() {}),
      ),
    );
  }

  Widget _bigStepBtn(
    String label, {
    required bool brand,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 48,
        height: 48,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: brand ? _kBrandSoftOf(context) : A2Z.softBgOf(context),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: brand ? _kBrandLineOf(context) : A2Z.lineOf(context),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            height: 1,
            color: brand ? _kBrand : A2Z.inkOf(context),
          ),
        ),
      ),
    );
  }
}
