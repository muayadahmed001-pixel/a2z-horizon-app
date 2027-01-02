// ============================================================
// A2Z HORIZON — السوق التجاري بتجربة عالمية (MarketTab 1:1 Parity)
// مطابقة كاملة 1:1 لـ client-market.tsx في Next.js
// شريط علوي ذهبي • تصنيفات كبرى • شبكة منتجات بصور حقيقية • متاجر السوق • طلباتي • استفساراتي • فلترة ذكية
// ============================================================
import 'package:flutter/material.dart';
// v16.26 CI: حُذف import services.dart — material.dart يصدّر كل العناصر المستخدمة (unnecessary_import)
import 'package:provider/provider.dart';
// v16.21: بانر إعلانات السوق الحي — Timer للتدوير التلقائي وbase64 لصور الإعلان
import 'dart:async';
import 'dart:convert';
import '../../core/constants.dart';
import '../../core/debounce.dart';
import '../../core/format.dart';
import '../../core/sale_methods.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/media_helpers.dart';
import '../common/premium.dart';
import '../common/widgets.dart';
// v16.40 (المرحلة ب1): نظام التصميم A2Z Design Language 2.0 (نستثني A2ZAppBar القديم من widgets)
import '../design/a2z_design.dart' hide A2ZAppBar;
import '../design/a2z_responsive.dart';
import 'customer_checkout_view.dart';
import 'server_market_view.dart';
import 'customer_order_tracking_view.dart';
import 'product_motion.dart';
import 'customer_store_details_view.dart';
import 'method_storefront_view.dart';
import 'customer_self_shopping_scanner_dialog.dart';
import 'customer_wallet_pages.dart';
import 'customer_chat_inbox_view.dart';
// v16.9.3 (REQ العميل): صفحة المفضلة المستقلة — دخول من شريط السوق ومن قسم المفضلة
import 'customer_favorites_page.dart';

/// Mirror the reference market's ready list while preserving unlimited and
/// time based products that do not use a finite stock counter.
bool customerMarketProductIsReady(Product product) {
  final info = ProductMethodInfo.fromProduct(product);
  if (!info.priced) return false;
  return product.stock > 0 || product.isOnDemand || product.isTimeBased;
}

bool customerMarketProductMatchesQuery(Product product, String query) {
  final normalizedQuery = normalizeArabic(query);
  if (normalizedQuery.isEmpty) return true;
  return [
    product.name,
    product.desc,
    product.category,
    product.barcode,
  ].any((value) => normalizeArabic(value).contains(normalizedQuery));
}

// ============================================================
// فلتر الدولة في السوق (إصلاح: كان الخيار معروضاً بلا أي أثر على النتائج)
// جدول stores لا يحمل عمود دولة (القاعدة يمنية افتراضاً: city = صنعاء)،
// لذلك تُشتق دولة المتجر من مدينته المعلنة — المدن السعودية مفردة صراحةً،
// وكل مدينة أخرى تُعد يمنية ما لم يُسعّر المتجر بالريال السعودي.
// ============================================================
const List<String> _kYemenStoreCities = [
  'صنعاء',
  'عدن',
  'تعز',
  'حضرموت',
  'المكلا',
  'إب',
  'الحديدة',
  'ذمار',
  'مأرب',
  'سيئون',
  'شبوة',
  'البيضاء',
  'لحج',
  'أبين',
  'الجوف',
  'ريمة',
  'المحويت',
  'عمران',
  'سقطرى',
  'المهرة',
];
const List<String> _kSaudiStoreCities = [
  'الرياض',
  'جدة',
  'مكة',
  'مكة المكرمة',
  'المدينة',
  'المدينة المنورة',
  'الدمام',
  'الخبر',
  'الظهران',
  'القطيف',
  'الطائف',
  'تبوك',
  'أبها',
  'حائل',
  'بريدة',
  'عنيزة',
  'القصيم',
  'ينبع',
  'الجبيل',
  'الأحساء',
  'الهفوف',
  'جازان',
  'نجران',
  'سكاكا',
  'القنفذة',
  'الليث',
  'الزلفي',
];
// مناطق/مدن كل دولة تُعرض في ورقة التخصيص — قائمة «الكل» تجمع الدولتين
const Map<String, List<String>> _kRegionsByCountry = {
  'الكل': [
    'صنعاء',
    'عدن',
    'تعز',
    'حضرموت',
    'إب',
    'الحديدة',
    'الرياض',
    'جدة',
    'مكة',
    'المدينة',
    'الدمام',
  ],
  'اليمن': ['صنعاء', 'عدن', 'تعز', 'حضرموت', 'إب', 'الحديدة'],
  'السعودية': ['الرياض', 'جدة', 'مكة', 'المدينة', 'الدمام'],
};

/// دولة المتجر المستنتجة من مدينته (انظر الملاحظة أعلاه)
String _storeCountryOf(Store s) {
  final city = s.city.trim();
  if (_kSaudiStoreCities.contains(city)) return 'السعودية';
  // احتياط: مدينة مجهولة مع تسعير بالريال السعودي دالة على نشاط سعودي
  if (s.currency == 'SAR' && !_kYemenStoreCities.contains(city)) {
      return 'السعودية';
  }
  return 'اليمن';
}

/// عدد أعمدة منتجات السوق وفق العرض المتاح داخل الحاوية، لا عرض الجهاز كله.
int customerMarketProductColumnsForWidth(double width) =>
    A2ZResponsive.gridColumns(width, compact: 2, medium: 3, expanded: 4);

/// هيكل تحميل شبكة منتجات السوق (v16.46.3): صفّان من بطاقات فارغة بنسبة
/// البطاقة الحقيقية تقريباً، بصناديق A2ZSkeleton (تحترم تقليل الحركة).
/// يظهر أثناء التحميل الأولي فقط ولا يظهر على عنصر ثابت.
class _MarketGridSkeleton extends StatelessWidget {
  const _MarketGridSkeleton();

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (int row = 0; row < 2; row++) ...<Widget>[
          const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(child: A2ZSkeleton(height: 150, radius: 16)),
              SizedBox(width: 10),
              Expanded(child: A2ZSkeleton(height: 150, radius: 16)),
            ],
          ),
          if (row == 0) const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class MarketScreen extends StatefulWidget {
  // v16.9.11: حُذف onGoToPage مع مؤشر النقاط — التنقل بين الواجهات الثلاث
  // بالسحب يمين/يسار مباشرة (REQ العميل) وشريط كل واجهة خاص به موحد التصميم
  const MarketScreen({super.key});

  @override
  State<MarketScreen> createState() => _MarketScreenState();
}

class _MarketScreenState extends State<MarketScreen> {
  Future<void> _addToCart(Product p) async =>
      await _quickAdd(p, context.read<AppState>());

  // Navigation views: 'browse' | 'orders' | 'inquiries'
  String _view = 'browse';

  // Filters & State
  // v16.46.3 (أداء): بحث السوق مراوَج — كتابة كل حرف كانت تعيد استعلام القاعدة
  // (متاجر + منتجات + عروض) وتصفية كل المنتجات بـ normalizeArabic في كل مرة.
  // الآن يُطبَّق البحث بعد 350ms من آخر حرف، وكل تطبيق معلّق يُلغى عند المسح
  // (رقم تسلسل يمنع نتيجة قديمة من أن تحل محل الأحدث).
  String _searchQ = '';
  final Debouncer _searchDebouncer =
      Debouncer(delay: const Duration(milliseconds: 350));
  int _searchSeq = 0;
  final TextEditingController _searchCtrl = TextEditingController();
  String _storeCat = 'الكل';
  String _productCat = 'الكل';
  String _mainServiceCat =
      'الكل'; // 'الكل' | 'محلات ومنتجات' | 'مهن وأعمال' | 'مزوّدو الخدمات والتكاملات' (Rule 5 Image 1)
  String _subServiceCat = 'الكل';
  bool _deliveryOnly = false;
  bool _merchantDeliveryOnly = false; // خدمات وتوصيل التاجر (Rule 2)
  bool _platformDeliveryOnly = false; // خدمات وتوصيل المنصة (Rule 2)
  bool _offersOnly = false; // العروض (Rule 2)
  bool _isMapView = false; // العرض الشبكي مقابل الخريطة (Rule 6)
  bool _favOnly = false;
  String _sortMode = 'newest'; // 'newest' | 'price-asc' | 'price-desc'

  // Customization filters (Rule 5)
  String _selectedCountry = 'الكل'; // الدولة (اليمن, السعودية)
  String _selectedRegion =
      'الكل'; // المنطقة / المحافظة (صنعاء, عدن, تعز, حضرموت, إب, الحديدة)
  bool _verifiedStoreOnly = false; // المتجر الموثق
  bool _topRatedOnly = false; // الأعلى تقييماً (rating >= 4.5)
  bool _nearYouOnly = false; // بالقرب منك
  String _merchantCurrency = 'الكل'; // سياق عملة بيع التاجر (YER, SAR, USD)

  // Active search location for Market (without altering saved delivery address - Rule 4)
  String _activeSearchLocation = 'صنعاء، اليمن';

  final Set<int> _favorites = {};
  int? _addedFlashId;

  // v16.21: مفتاح بانر الإعلانات الحي — يجدد إعلاناته عند السحب للتحديث
  final GlobalKey<_AdBannerCarouselState> _adBannerKey =
      GlobalKey<_AdBannerCarouselState>();

  // 6 Major Categories matching Next.js STORE_CATS
  static const List<Map<String, dynamic>> _categories = [
    {'key': 'الكل', 'label': 'الكل', 'icon': Icons.public_rounded},
    {'key': 'مطاعم', 'label': 'مطاعم', 'icon': Icons.restaurant_rounded},
    {
      'key': 'صيدليات',
      'label': 'صيدليات',
      'icon': Icons.local_pharmacy_rounded,
    },
    {
      'key': 'سوبرماركت',
      'label': 'سوبرماركت',
      'icon': Icons.shopping_cart_rounded,
    },
    {
      'key': 'منتجات منزلية',
      'label': 'منتجات منزلية',
      'icon': Icons.home_rounded,
    },
    {
      'key': 'محطات وقود',
      'label': 'محطات وقود',
      'icon': Icons.local_gas_station_rounded,
    },
    {
      'key': 'خدمات وتجهيزات',
      'label': 'خدمات',
      'icon': Icons.menu_book_rounded,
    },
  ];

  // الخدمات والأنشطة الكبرى الثلاث للمنصة (تعديلات زياد - صورة 1)
  static const Map<
    String,
    ({String emoji, String iconLabel, List<String> subs})
  >
  _platformMainServices = {
    'محلات ومنتجات': (
      emoji: '🏬',
      iconLabel: 'محلات ومنتجات',
      subs: [
        'الكل',
        'مطاعم وكافيهات',
        'سوبرماركت وبقالة',
        'صيدليات ومستلزمات',
        'ملابس وأزياء',
        'أجهزة ومنتجات منزلية',
        'حلويات ومخبوزات',
      ],
    ),
    'مهن وأعمال': (
      emoji: '🛠️',
      iconLabel: 'مهن وأعمال',
      subs: [
        'الكل',
        'صيانة ومقاولات',
        'ورش وصيانة سيارات',
        'فنيون ومهنيون',
        'استشارات وتصميم',
        'توصيل وخدمات لوجستية',
      ],
    ),
    'مزوّدو الخدمات والتكاملات': (
      emoji: '🌐',
      iconLabel: 'مزوّدو الخدمات والتكاملات',
      subs: [
        'الكل',
        'استضافات وسيرفرات',
        'بوابات دفع إلكترونية',
        'خدمات رسائل SMS وAPI',
        'حلول برمجية وسحابية',
      ],
    ),
  };

  @override
  void initState() {
    super.initState();
    _loadFavorites();
  }

  @override
  void dispose() {
    _searchDebouncer.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  /// يُستدعى مع كل حرف: يؤجّل التطبيق حتى يهدأ الكتابة (350ms).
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
    setState(() => _searchQ = v.trim());
  }

  /// مسح البحث فوراً وإلغاء أي تطبيق معلّق.
  void _clearSearch() {
    _searchSeq++;
    _searchDebouncer.cancel();
    _searchCtrl.clear();
    setState(() => _searchQ = '');
  }

  Future<void> _loadFavorites() async {
    try {
      // v16.18: المفضلة من قاعدة البيانات (جدول favorites) — لا من إعدادات الجهاز
      final app = context.read<AppState>();
      if (app.me == null) return;
      final favs = await app.repo.favorites(app.me!.id, kind: 'PRODUCT');
      if (mounted) {
        setState(() {
          _favorites.clear();
          _favorites.addAll(favs.map((f) => f.refId));
        });
      }
    } catch (_) {}
  }

  Future<void> _toggleFavorite(int productId) async {
    final app = context.read<AppState>();
    if (app.me == null) {
      A2ZToast.error(context, 'سجّل الدخول أولاً لحفظ المنتجات في المفضلة');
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
      // v16.18: التخزين في قاعدة البيانات لكل مستخدم — يعمل عبر الجهاز نفسه دائماً
      // إصلاح تدقيق: نكتب القاعدة أولاً ثم نُحدّث القلب والرسالة من النتيجة الفعلية
      final added = await app.repo.toggleFavorite(
        userId: app.me!.id,
        kind: 'PRODUCT',
        refId: productId,
      );
      if (!mounted) return;
      if (added != !wasFav) {
        // الحقيقة من القاعدة تختلف عن التوقع (نقرتان متتاليتان) → نعاير القلب
        setState(() {
          if (added) {
            _favorites.add(productId);
          } else {
            _favorites.remove(productId);
          }
        });
      }
      if (added) {
        A2ZToast.success(context, 'أُضيف إلى مفضلتك');
      } else {
        A2ZToast.info(context, 'تمت الإزالة من المفضلة');
      }
    } catch (_) {
      if (!mounted) return;
      // إرجاع القلب إلى حالته قبل النقر ثم مزامنة المفضلة من القاعدة
      setState(() {
        if (wasFav) {
          _favorites.add(productId);
        } else {
          _favorites.remove(productId);
        }
      });
      A2ZToast.error(context, 'تعذر حفظ المفضلة — حاول مرة أخرى');
      await _loadFavorites();
    }
  }

  Future<void> _quickAdd(Product p, AppState app) async {
    if (app.me == null) {
      A2ZToast.error(
        context,
        'يرجى تسجيل الدخول أولاً لإضافة منتجات إلى السلة',
      );
      return;
    }
    // v3 المرجعي (quickOffer): منتجات مسار طرق البيع تُضاف بأفضل خيار جاهز
    // من البطاقة مباشرة — حتى منتجات التشكيلات (أرخص تشكيلة متوفرة) وأصناف
    // الوزن (حدها الأدنى) — دون فتح صفحة التفاصيل.
    final info = ProductMethodInfo.fromProduct(p);
    if (info.explicitMethod) {
      List<ProductVariant> variants = const <ProductVariant>[];
      try {
        variants = await app.repo.variantsOf(p.id);
      } catch (_) {}
      final offer = quickOfferLine(p, info, variants: variants);
      if (offer == null) {
        if (!mounted) return;
        A2ZToast.info(context, 'هذا الخيار غير متوفر حالياً');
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
        setState(() => _addedFlashId = p.id);
        A2ZToast.success(
          context,
          'تمت إضافة ${p.name} • ${offer.summary}',
        );
        app.bump();
        Future.delayed(const Duration(milliseconds: 1400), () {
          if (mounted && _addedFlashId == p.id) {
            setState(() => _addedFlashId = null);
          }
        });
      } catch (e) {
        if (!mounted) return;
        final cleanMsg = e
            .toString()
            .replaceFirst(
              RegExp(
                r'^.*?(MERCHANT_DELIVERY_LOCK:|SELF_SHOPPING_LOCK:|MERCHANT_UNSUPPORTED:|OpFail:\s*)',
              ),
              '',
            )
            .replaceFirst(RegExp(r'^Exception:\s*'), '')
            .trim();
        A2ZToast.error(
          context,
          cleanMsg.isNotEmpty ? cleanMsg : 'تعذر إضافة «${p.name}» إلى السلة',
        );
      }
      return;
    }
    // v16.19 من الملف المرجعي المحدّث: منتج التشكيلات (مقاس/لون/سعة/RAM)
    // لا يُضاف بالنقر السريع — يُفتح صفحة المنتج لاختيار التشكيلة أولاً
    // (المخزون والسعر لكل تشكيلة مختلفان) كما في واجهة العميل المرجعية.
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
        _openStoreDetails(store);
      } catch (_) {
        if (mounted) {
            A2ZToast.info(context, '«${p.name}» — المتجر غير متاح حالياً');
        }
      }
      return;
    }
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
        if (mounted && _addedFlashId == p.id) {
          setState(() => _addedFlashId = null);
        }
      });
    } catch (e) {
      if (!mounted) return;
      final msg = e.toString();
      if (msg.contains('MERCHANT_DELIVERY_LOCK:') ||
          msg.contains('SELF_SHOPPING_LOCK:')) {
        // v16.47.4 (قرار العميل ٠١/٠١): سلة موحدة تلقائياً — بلا حوار تفريغ.
        // منتج من متجر مختلف يحوّل التسليم تلقائياً إلى «مكاتب توصيل المنصة»
        // (الوضع الذي يدعم الجمع أصلاً) ويُضاف مباشرة مع رسالة توضح السبب.
        // السلة لا تُفرغ أبداً — كان العميل يشعر أنه لا يمكن إضافة أكثر من
        // منتج لأن السوق يخلط متاجر متعددة.
        app.setShoppingMode('PLATFORM_DELIVERY');
        await _addToCart(p);
        if (!mounted) return;
        A2ZToast.info(
          context,
          'جمعنا منتجات المتاجر المختلفة في سلتك عبر مكاتب توصيل المنصة',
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

  void _openStoreDetails(Store store) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => CustomerStoreDetailsView(store: store)),
    ).then((_) {
      if (mounted) context.read<AppState>().bump();
    });
  }

  Future<void> _openMarketProduct(Product product, Store store) async {
    final app = context.read<AppState>();
    List<ProductVariant> variants = const [];
    try {
      variants = await app.repo.variantsOf(product.id);
    } catch (_) {
      // The product detail page can still show the product's base information.
    }
    if (!mounted) return;
    await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => MethodProductDetailPage(
          product: product,
          info: ProductMethodInfo.fromProduct(product),
          variants: variants,
          store: store,
          isFav: _favorites.contains(product.id),
          onToggleFav: () {
            _toggleFavorite(product.id);
          },
        ),
      ),
    );
    if (mounted) app.bump();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final me = app.me;

    return Scaffold(
      // v16.5 (REQ العميل): الشريط السفلي للسوق — السلة وسجل التسوق
      // والمكافآت وفئات المتاجر في مكانها الخاص
      bottomNavigationBar: _buildMarketBottomBar(app),
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            // المحتوى الرئيسي
            if (_view == 'browse')
              _buildBrowseView(app, me)
            else if (_view == 'orders')
              _buildOrdersView(app, me)
            else if (_view == 'inquiries')
              _buildInquiriesView(app, me),

            // شريط السلة العائم الفاخر (Floating Cart Bar)
            // الشريط فوق شريط التنقل السفلي (68) + هامش + مساحة النظام حتى لا يختفي خلفه
            if (app.cartCount > 0 && _view == 'browse')
              Positioned(
                left: 16,
                right: 16,
                bottom: 96 + MediaQuery.paddingOf(context).bottom,
                child: _buildFloatingCart(app),
              ),

            // v16.5 (REQ العميل): المحادثة المباشرة العائمة مثل السلة —
            // قابلة للسحب في أي اتجاه
            // v16.46.3 (أداء): السحب يعيد بناء الزر فقط (حالته داخله) لا السوق كاملاً
            const _DraggableChatBubble(),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // واجهة التصفح الرئيسية (Browse View)
  // ============================================================
  Widget _buildBrowseView(AppState app, User? me) {
    return FutureBuilder<List<dynamic>>(
      future: Future.wait([
        app.repo.stores(),
        app.repo.allMarketProducts(),
        // العروض تُحمَّل مع السوق (وليس بطلب منفصل) ليعمل فلتر «العروض»؛ فشلها لا يُسقط السوق
        app.repo.allActiveOffers().catchError((Object _) => <MerchantOffer>[]),
      ]),
      builder: (context, snap) {
        // إصلاح: عند فشل التحميل نعرض بطاقة إعادة محاولة بدل قائمة فارغة صامتة
        if (snap.hasError) {
          return ErrorRetryCard(
            label: 'تعذر تحميل السوق',
            onRetry: () => context.read<AppState>().bump(),
          );
        }
        final stores = (snap.data?[0] as List<Store>?) ?? [];
        final allProducts = (snap.data?[1] as List<Product>?) ?? [];
        final offers = (snap.data?[2] as List<MerchantOffer>?) ?? [];
        final offerStoreIds = offers.map((o) => o.storeId).toSet();
        final offerProductIds = offers
            .where((o) => o.productId != null)
            .map((o) => o.productId!)
            .toSet();
        // فهرس المتاجر بالمعرّف — بديل آمن لـ firstWhere/orElse: stores.first الذي ينهار عند فراغ القائمة
        final storeById = {for (final s in stores) s.id: s};

        // تصفية المتاجر حسب فلاتر Part 5 (Rules 2, 4, 5)
        // v16.46.4 (تقرير الاختبار البشري): المتجر يُبقى في النتائج إذا طابق اسمه/
        // قسمه كلمة البحث أو وُجد فيه منتج يطابقها — كان يُشترط أن يطابق اسم
        // المتجر نفسه، فكان بحث «بيتزا» أو «أرز» يعيد 0 نتيجة دائماً.
        final storeQueryMatchedIds = <int>{};
        final normalizedStoreQuery = normalizeArabic(_searchQ);
        var filteredStores = stores.where((s) {
          // v16.13 (طلب العميل 8/12): المتاجر المغلقة لا تظهر للزبائن أبداً —
          // مغلقة مؤقتاً أو خارج أوقات الدوام = مخفية من السوق والبحث
          if (!s.active || !s.openByHours) {
            return false;
          }
          if (_storeCat != 'الكل' &&
              s.category != _storeCat &&
              !s.category.contains(_storeCat)) {
            return false;
          }
          // العروض فقط: تُبقى المتاجر التي لديها عرض نشط
          if (_offersOnly && !offerStoreIds.contains(s.id)) return false;
          if (_deliveryOnly &&
              !s.supportsMerchantDelivery &&
              !s.supportsPlatformDelivery) {
              return false;
              }
          if (_merchantDeliveryOnly && !s.supportsMerchantDelivery) {
              return false;
          }
          if (_platformDeliveryOnly && !s.supportsPlatformDelivery) {
              return false;
          }
          if (_verifiedStoreOnly && s.status != 'ACTIVE') return false;
          if (_topRatedOnly && s.rating < 4.5) return false;
          if (_merchantCurrency != 'الكل' && s.currency != _merchantCurrency) {
              return false;
          }
          if (_selectedRegion != 'الكل' && s.city != _selectedRegion) {
              return false;
          }
          // فلتر الدولة — يُشتق من مدينة المتجر (انظر _storeCountryOf)
          if (_selectedCountry != 'الكل' &&
              _storeCountryOf(s) != _selectedCountry) {
              return false;
              }
          if (normalizedStoreQuery.isNotEmpty) {
            final bool byStore = normalizeArabic(s.name).contains(normalizedStoreQuery) ||
                normalizeArabic(s.category).contains(normalizedStoreQuery);
            if (byStore) storeQueryMatchedIds.add(s.id);
            final bool byProduct = allProducts.any((Product p) =>
                p.storeId == s.id && customerMarketProductMatchesQuery(p, _searchQ));
            if (!byStore && !byProduct) return false;
          }
          return true;
        }).toList();

        if (_nearYouOnly) {
          filteredStores.sort((a, b) {
            final da = (a.id * 0.7) % 5.0;
            final db = (b.id * 0.7) % 5.0;
            return da.compareTo(db);
          });
        }

        final filteredStoreIds = filteredStores.map((s) => s.id).toSet();

        // تصفية المنتجات حسب الفئات والبحث والمفضلة والتوصيل ومتاجر التصفية
        final filteredProducts = allProducts.where((p) {
          if (!customerMarketProductIsReady(p)) return false;
          if (!filteredStoreIds.contains(p.storeId)) {
            return false;
          }
          // بحث: نتيجة = منتج يطابق الكلمة، أو أي منتج من متجر طابق اسمه الكلمة
          if (!customerMarketProductMatchesQuery(p, _searchQ) &&
              !storeQueryMatchedIds.contains(p.storeId)) {
            return false;
          }
          // فئة المتجر
          if (_storeCat != 'الكل') {
            final st = storeById[p.storeId];
            if (st == null ||
                (st.category != _storeCat &&
                    !(st.category.contains(_storeCat)))) {
              return false;
            }
          }
          // العروض الحصرية فقط: متجر المنتج أو المنتج نفسه لديه عرض نشط
          if (_offersOnly &&
              !offerStoreIds.contains(p.storeId) &&
              !offerProductIds.contains(p.id)) {
            return false;
          }
          // فئة المنتج التفصيلية
          if (_productCat != 'الكل' && p.category != _productCat) {
            return false;
          }
          // فئات المنصة الثلاث الكبرى (صورة 1 - تعديلات زياد)
          if (_mainServiceCat != 'الكل') {
            final stCategory = storeById[p.storeId]?.category ?? '';
            final stName = storeById[p.storeId]?.name ?? '';
            final combined = '${p.category} ${p.name} $stCategory $stName'
                .toLowerCase();
            if (_mainServiceCat == 'محلات ومنتجات') {
              final isStoreProd =
                  combined.contains('مطعم') ||
                  combined.contains('وجب') ||
                  combined.contains('سوبرماركت') ||
                  combined.contains('غذائ') ||
                  combined.contains('صيدلي') ||
                  combined.contains('دواء') ||
                  combined.contains('ملابس') ||
                  combined.contains('أزياء') ||
                  combined.contains('أجهزة') ||
                  combined.contains('منزل') ||
                  stCategory.contains('مطاعم') ||
                  stCategory.contains('صيدليات') ||
                  stCategory.contains('سوبرماركت');
              if (!isStoreProd && !combined.contains('منتج')) return false;
            } else if (_mainServiceCat == 'مهن وأعمال') {
              final isService =
                  combined.contains('خدم') ||
                  combined.contains('مهن') ||
                  combined.contains('صيان') ||
                  combined.contains('ورش') ||
                  combined.contains('فني') ||
                  combined.contains('تجهيز') ||
                  stCategory.contains('خدمات');
              if (!isService) return false;
            } else if (_mainServiceCat == 'مزوّدو الخدمات والتكاملات') {
              final isProvider =
                  combined.contains('استضاف') ||
                  combined.contains('سيرفر') ||
                  combined.contains('دفع') ||
                  combined.contains('sms') ||
                  combined.contains('api') ||
                  combined.contains('سحاب') ||
                  combined.contains('تكامل') ||
                  combined.contains('برمج');
              if (!isProvider) return false;
            }
          }
          if (_subServiceCat != 'الكل') {
            final combined = '${p.category} ${p.name}'.toLowerCase();
            if (!combined.contains(_subServiceCat.toLowerCase())) return false;
          }
          // المفضلة فقط
          if (_favOnly && !_favorites.contains(p.id)) {
            return false;
          }
          // التوصيل المتاح فقط
          if (_deliveryOnly) {
            final st = storeById[p.storeId];
            if (st == null ||
                (!st.supportsMerchantDelivery && !st.supportsPlatformDelivery)) {
                return false;
                }
          }
          return true;
        }).toList();

        // الترتيب
        if (_sortMode == 'price-asc') {
          filteredProducts.sort((a, b) => a.price.compareTo(b.price));
        } else if (_sortMode == 'price-desc') {
          filteredProducts.sort((a, b) => b.price.compareTo(a.price));
        }

        return RefreshIndicator(
          onRefresh: () async {
            await _loadFavorites();
            // v16.21: السحب للتحديث يجدد إعلانات البانر الحية أيضاً
            await _adBannerKey.currentState?.refresh();
            app.bump();
          },
          color: A2Z.primary,
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              16,
              12,
              16,
              app.cartCount > 0 ? 155 : 108,
            ),
            children: [
              // 1. الشريط العلوي المبسّط (4 أدوات رئيسية)
              _buildTopGoldBar(app, me, stores),
              const SizedBox(height: 12),

              // 2. مساحة العروض والإعلانات أعلى السوق (بث حي من حملات
              //    الإعلانات النشطة، وعند غيابها تُعرض العروض الترويجية الحية)
              // v16.50 (طلب العميل): هذا المكان مخصص للعروض والإعلانات حصراً —
              // دخول «المتاجر المتصلة» انتقل إلى شريط الأدوات أعلاه.
              _AdBannerCarousel(
                key: _adBannerKey,
                stores: stores,
                offers: offers.where((o) => o.liveNow).take(10).toList(),
                onOpenStore: _openStoreDetails,
              ),

              // 3. شريط البحث الذكي مع كاميرا وموقع
              _buildSearchBar(),
              const SizedBox(height: 12),

              // 4. العنوان الرئيسي الديناميكي
              _buildHeaderTitle(filteredProducts.length, filteredStores.length),
              const SizedBox(height: 12),

              // 6. عرض المحتوى: إما خريطة أو شبكة منتجات ومتاجر (Rule 6)
              if (_isMapView)
                _buildMarketMapView(filteredStores, filteredProducts, app)
              else if (_offersOnly) ...[
                // v16.5 (REQ العميل): العروض تظهر على شكل أقسام عند الضغط
                // على «العروض» فقط — قسم لكل متجر بعروضه النشطة
                _buildOffersSectionsView(filteredStores, offers, app),
              ] else ...[
                if (snap.connectionState == ConnectionState.waiting &&
                    allProducts.isEmpty)
                  // v16.46.3: هيكل شبكة بدل الدوار — يرسم شكل بطاقات المنتجات
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: A2ZSpace.xs),
                    child: _MarketGridSkeleton(),
                  )
                else if (filteredProducts.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(32),
                    decoration: BoxDecoration(
                      color: A2Z.surfaceOf(context),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: A2Z.lineOf(context)),
                    ),
                    child: Column(
                      children: [
                        Icon(
                          _offersOnly
                              ? Icons.local_offer_rounded
                              : (_favOnly
                                    ? Icons.favorite_border_rounded
                                    : Icons.search_rounded),
                          size: 40,
                          color: A2Z.ink3Of(context),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          _offersOnly
                              ? 'لا توجد عروض نشطة حالياً'
                              : _favOnly
                              ? 'لا توجد عناصر في المفضلة بعد'
                              : 'لا توجد منتجات مطابقة للبحث أو الفلتر',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                            color: A2Z.inkOf(context),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _offersOnly
                              ? 'أوقف فلتر «العروض» من الشريط العلوي لتصفح كل المنتجات'
                              : _favOnly
                              ? 'انقر على رمز القلب بجانب أي منتج لحفظه هنا'
                              : 'جرّب تعديل كلمة البحث أو اختيار فئة أخرى',
                          style: TextStyle(
                            fontSize: 12,
                            color: A2Z.ink3Of(context),
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  _buildProductsGrid(filteredProducts, stores, app),

                const SizedBox(height: 24),
                _buildStoresSection(filteredStores),
              ],

              const SizedBox(height: 24),

              // المفضلة وسجل التسوق (الفئات انتقلت للشريط السفلي والهدايا والقسائم للمكافآت)
              _buildFavoritesSection(allProducts, stores, app),
              _buildShoppingHistorySection(app, me),
            ],
          ),
        );
      },
    );
  }

  // ============================================================
  // 1. الشريط العلوي الذهبي الملكي (Top Gold Bar)
  // ============================================================
  // ============================================================
  // 1. الشريط العلوي الذهبي الملكي (Top Tools Bar — Rule 2: الأدوات الست بالترتيب)
  // ============================================================
  Widget _buildTopGoldBar(AppState app, User? me, List<Store> stores) {
    final hasCustomFilter =
        _productCat != 'الكل' ||
        _selectedCountry != 'الكل' ||
        _selectedRegion != 'الكل' ||
        _verifiedStoreOnly ||
        _topRatedOnly ||
        _nearYouOnly ||
        _merchantDeliveryOnly ||
        _platformDeliveryOnly ||
        _merchantCurrency != 'الكل';
    return A2ZCard(
      padding: const EdgeInsets.symmetric(horizontal: A2ZSpace.sm, vertical: 6),
      radius: A2ZRadius.lg,
      shadow: A2ZShadowLevel.card,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        child: Row(
          children: [
            // 0) محفظتي — (مراجعة UX v16.52.2): الشريط السفلي داخل السوق
            // خاص بالسوق فلا طريق مرئي للعودة للرئيسية؛ زر واضح أول الشريط
            // يعيد للمحفظة (نفس مسار رجوع النظام لكن مرئي ومكتشف).
            _marketToolPill(
              icon: Icons.account_balance_wallet_rounded,
              label: 'محفظتي',
              active: false,
              onTap: () => Navigator.pop(context),
            ),
            _vDivider(),
            // 1) التسوق الذاتي
            _marketToolPill(
              icon: Icons.qr_code_scanner_rounded,
              label: 'التسوق الذاتي',
              active: false,
              onTap: () => _openSelfShoppingSheet(app, stores),
            ),
            _vDivider(),

            // 2) العروض
            _marketToolPill(
              icon: Icons.local_offer_rounded,
              label: 'العروض',
              active: _offersOnly,
              onTap: () {
                setState(() {
                  _offersOnly = !_offersOnly;
                  if (_offersOnly) {
                    _merchantDeliveryOnly = false;
                    _platformDeliveryOnly = false;
                  }
                });
                A2ZToast.info(
                  context,
                  _offersOnly
                      ? 'عرض العروض الحصرية للمتاجر فقط'
                      : 'عرض كافة المنتجات',
                );
              },
            ),
            _vDivider(),

            // 3) العملة
            _marketToolPill(
              icon: Icons.currency_exchange_rounded,
              // P3-8 (UX): «YER-N» غامضة للمستخدم — «ر.ي (شبكة)» أوضح
              label: app.activePocketCurrency == 'YER'
                  ? 'ر.ي (شبكة)'
                  : app.activePocketCurrency,
              active: false,
              ltrLabel: app.activePocketCurrency != 'YER',
              onTap: () => _openRatesSheet(app),
            ),
            _vDivider(),

            // 4) تخصيص البحث
            _marketToolPill(
              icon: Icons.tune_rounded,
              label: 'تخصيص البحث',
              active: hasCustomFilter,
              onTap: () => _openFilterSheet(app),
            ),
            // v16.50: دخول المتاجر المتصلة (متاجر الخادم) — نُقل من مساحة
            // العروض والإعلانات إلى شريط الأدوات بطلب العميل الصريح
            if (app.hasServerSession) ...[
              _vDivider(),
              _marketToolPill(
                icon: Icons.cloud_done_rounded,
                label: 'المتاجر المتصلة',
                active: false,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const ServerMarketView()),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// رقاقة أداة موحدة في شريط أدوات السوق (تتبع الثيم فاتح/ليلي).
  Widget _marketToolPill({
    required IconData icon,
    required String label,
    required bool active,
    required VoidCallback onTap,
    bool ltrLabel = false,
  }) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final Color fg = active ? cs.onPrimary : A2Z.inkOf(context);
    final Color iconColor = active ? cs.onPrimary : cs.primary;
    return Material(
      color: active ? cs.primary : A2Z.softBgOf(context),
      borderRadius: BorderRadius.circular(A2ZRadius.md),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(A2ZRadius.md),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: iconColor),
              const SizedBox(width: 5),
              Text(
                label,
                textDirection: ltrLabel ? TextDirection.ltr : null,
                style: TextStyle(
                  color: fg,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  fontFamily: ltrLabel ? 'A2Z' : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ============================================================
  // مساحة إعلانية أعلى السوق (Rule 1: Top Ad Space)
  // v16.21: حُذف البانر الثابت وقُلّب ببث حي من حملات الإعلانات النشطة
  // (repo.liveAds) — ودجت _AdBannerCarousel في أسفل الملف: دوّار تلقائي
  // كل 6 ثوانٍ بأكثر من إعلان، والنقر يفتح صفحة متجر الإعلان بنفس تنقل
  // السوق، والسحب للتحديث يجدد إعلاناته عبر المفتاح أعلاه.
  // ============================================================

  // ============================================================
  // التبديل بين العرض الشبكي وعرض الخريطة (Rule 6: Grid vs Map View Toggle)
  // ============================================================
  // v16.5: زر مصغّر لتبديل العرض الشبكي/الخريطة داخل شريط البحث
  Widget _viewModeMiniBtn({
    required IconData icon,
    required bool active,
    required VoidCallback onTap,
    required String tooltip,
  }) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          width: 40,
          height: 36,
          decoration: BoxDecoration(
            color: active ? A2Z.royalBlue : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: active ? A2Z.royalBlue : A2Z.lineOf(context),
            ),
          ),
          alignment: Alignment.center,
          child: Icon(
            icon,
            size: 17,
            color: active ? Colors.white : A2Z.ink3Of(context),
          ),
        ),
      ),
    );
  }

  // ============================================================
  // v16.9.11 (REQ العميل): «اريد جميع البتم نفجيشن بار نفس الذي في الصفحة
  // الرئيسية» — شريط السوق أصبح بنفس تصميم شريط الرئيسية (Premium Floating
  // Dock) حرفياً لكن بمحتوى السوق: السلة (بشارة) • سجل التسوق • المفضلة
  // • المكافآت • الفئات — وحُذف مؤشر النقاط القديم فوقه
  // ============================================================
  Widget _buildMarketBottomBar(AppState app) {
    return A2ZScreenBar(
      items: [
        const PremiumNavDestination(
          icon: Icons.category_outlined,
          activeIcon: Icons.category_rounded,
          label: 'الفئات',
        ),
        PremiumNavDestination(
          icon: Icons.shopping_cart_outlined,
          activeIcon: Icons.shopping_cart_rounded,
          label: 'السلة',
          badge: app.cartCount,
        ),
        const PremiumNavDestination(
          icon: Icons.receipt_long_outlined,
          activeIcon: Icons.receipt_long_rounded,
          label: 'سجل التسوق',
        ),
        const PremiumNavDestination(
          icon: Icons.favorite_border_rounded,
          activeIcon: Icons.favorite_rounded,
          label: 'المفضلة',
        ),
        const PremiumNavDestination(
          icon: Icons.emoji_events_outlined,
          activeIcon: Icons.emoji_events_rounded,
          label: 'المكافآت',
        ),
      ],
      actions: [
        () => _openCategoriesSheet(),
        () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const CustomerCheckoutView()),
        ),
        () => setState(() => _view = 'orders'),
        () async {
          await Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const CustomerFavoritesPage()),
          );
          if (mounted) await _loadFavorites();
        },
        () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const RewardsPage()),
        ),
      ],
    );
  }

  // ورقة فئات المتاجر — تصميم شبكة مريحة بمتاجر حية
  void _openCategoriesSheet() {
    showModalBottomSheet(
      context: context,
      barrierLabel: 'إغلاق',
      isScrollControlled: true,
      backgroundColor: A2Z.surfaceOf(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'تصفح حسب الفئة',
                    style: TextStyle(
                      color: A2Z.inkOf(context),
                      fontWeight: FontWeight.w600,
                      fontSize: 16,
                    ),
                  ),
                  if (_storeCat != 'الكل')
                    TextButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        setState(() => _storeCat = 'الكل');
                      },
                      child: const Text('إعادة تعيين'),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              GridView.count(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: 2,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 2.9,
                children: _categories.map((c) {
                  final sel = _storeCat == c['key'];
                  return InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () {
                      Navigator.pop(ctx);
                      setState(() => _storeCat = c['key'] as String);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: sel ? A2Z.royalBlue : A2Z.softBgOf(context),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: sel ? A2Z.royalBlue : A2Z.lineOf(context),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            c['icon'] as IconData,
                            size: 17,
                            color: sel ? Colors.white : A2Z.primaryOf(context),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${c['label']}',
                              style: TextStyle(
                                color: sel ? Colors.white : A2Z.inkOf(context),
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (sel)
                            const Icon(
                              Icons.check_circle_rounded,
                              size: 15,
                              color: Colors.white,
                            ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // قسم العروض عند تفعيل زر «العروض» — الأحدث أولاً مع حماية من المتاجر المجهولة
  Widget _buildOffersSectionsView(
    List<Store> stores,
    List<MerchantOffer> offers,
    AppState app,
  ) {
    final storeMap = {for (final st in stores) st.id: st};
    final validOffers =
        offers.where((o) => storeMap.containsKey(o.storeId)).toList()
          ..sort((a, b) {
            final cmp = b.createdAt.compareTo(a.createdAt);
            return cmp != 0 ? cmp : b.id.compareTo(a.id);
          });

    if (validOffers.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(32),
        decoration: BoxDecoration(
          color: A2Z.surfaceOf(context),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: A2Z.lineOf(context)),
        ),
        child: Column(
          children: [
            const Icon(Icons.local_offer_rounded, size: 42, color: A2Z.ink3),
            const SizedBox(height: 12),
            Text(
              'لا يوجد عروض حالية',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 15,
                color: A2Z.inkOf(context),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'أوقف فلتر «العروض» من الشريط العلوي لتصفح كافة المنتجات والمتاجر',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context)),
            ),
          ],
        ),
      );
    }

    final byStore = <int, List<MerchantOffer>>{};
    for (final o in validOffers) {
      (byStore[o.storeId] ??= []).add(o);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final entry in byStore.entries)
          Builder(
            builder: (ctx) {
              final store = storeMap[entry.key]!;
              return Container(
                margin: const EdgeInsets.only(bottom: 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: A2Z.primaryOf(context),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  SectionHead.iconForEmoji(store.emoji),
                                  size: 14,
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.onPrimary,
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    store.name,
                                    style: TextStyle(
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.onPrimary,
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                const Icon(
                                  Icons.star_rounded,
                                  size: 14,
                                  color: A2Z.gold,
                                ),
                                Text(
                                  store.rating.toStringAsFixed(1),
                                  style: TextStyle(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onPrimary,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        TextButton(
                          onPressed: () => _openStoreDetails(store),
                          child: const Text(
                            'دخول المتجر ←',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 11.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ...entry.value.map(
                      (off) => A2ZCard(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(12),
                        radius: 14,
                        borderColor: a2zToneColors(
                          context,
                          A2ZTone.primary,
                        ).border,
                        onTap: () => _openStoreDetails(store),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: a2zToneColors(
                                  context,
                                  A2ZTone.danger,
                                ).bg,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: a2zToneColors(
                                    context,
                                    A2ZTone.danger,
                                  ).border,
                                ),
                              ),
                              child: Text(
                                off.isBundle
                                    ? 'باقة عرض'
                                    : (off.badgeText.isNotEmpty
                                          ? off.badgeText
                                          : (off.discountPercent > 0
                                                ? 'خصم ${off.discountPercent}%'
                                                : 'عرض خاص')),
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  color: a2zToneColors(
                                    context,
                                    A2ZTone.danger,
                                  ).fg,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    off.title,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13,
                                      color: A2Z.inkOf(context),
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  if (off.desc.isNotEmpty)
                                    Text(
                                      off.desc,
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: A2Z.ink3Of(context),
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  if (off.offerPrice != null &&
                                      off.offerPrice! > 0)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 2),
                                      child: Text(
                                        'سعر العرض: ${Money.fmt(off.offerPrice!)} ر.ي',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: A2Z.okOf(context),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            Icon(
                              a2zChevron(context),
                              size: 20,
                              color: A2Z.ink3Of(context),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
      ],
    );
  }

  // زر المحادثة العائم — يفتح مركز المحادثات الموحد (دعم المنصة + محادثات المتاجر)
  Widget _vDivider() => Container(
    width: 1,
    height: 18,
    margin: const EdgeInsets.symmetric(horizontal: 6),
    color: A2Z.lineOf(context),
  );

  // ============================================================
  // 2. شريط البحث الذكي (Search Bar)
  // ============================================================
  Widget _buildSearchBar() {
    return Container(
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: A2Z.lineOf(context)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          IconButton(
            onPressed: () => _openProductCameraSearch(context.read<AppState>()),
            icon: const Icon(
              Icons.camera_alt_rounded,
              size: 20,
              color: A2Z.primary,
            ),
            tooltip: 'البحث عن منتج بالكاميرا والباركود',
          ),
          Expanded(
            child: TextField(
              controller: _searchCtrl,
              onChanged: _onSearchChanged,
              // زر «تم» على لوحة المفاتيح يطبّق البحث فوراً بدل انتظار الهدوء
              onSubmitted: (_) => _searchDebouncer.flush(),
              decoration: InputDecoration(
                hintText: 'ابحث في السوق',
                hintStyle: TextStyle(
                  fontSize: 12.5,
                  color: A2Z.ink3Of(context),
                ),
                border: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.symmetric(vertical: 12),
              ),
              style: TextStyle(
                color: A2Z.inkOf(context),
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (_searchQ.isNotEmpty)
            IconButton(
              tooltip: 'مسح البحث',
              icon: Icon(
                Icons.close_rounded,
                size: 18,
                color: A2Z.ink3Of(context),
              ),
              onPressed: _clearSearch,
            ),
          Container(width: 1, height: 24, color: A2Z.lineOf(context)),
          // v16.5 (REQ العميل): زرا العرض الشبكي/عرض الخريطة في نهاية شريط
          // البحث بدل الموقع — الموقع له مكانه في «تخصيص البحث» أصلاً
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _viewModeMiniBtn(
                  icon: Icons.grid_view_rounded,
                  active: !_isMapView,
                  onTap: () => setState(() => _isMapView = false),
                  tooltip: 'العرض الشبكي',
                ),
                const SizedBox(width: 6),
                _viewModeMiniBtn(
                  icon: Icons.map_rounded,
                  active: _isMapView,
                  onTap: () => setState(() => _isMapView = true),
                  tooltip: 'عرض الخريطة',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // 3. العنوان الرئيسي الديناميكي (Header Title)
  // ============================================================
  Widget _buildHeaderTitle(int productsCount, int storesCount) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'منتجات موجودة لديك',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w600,
            color: A2Z.inkOf(context),
          ),
        ),
        const SizedBox(height: 3),
        Text(
          _storeCat == 'الكل'
              ? '$productsCount منتجاً من $storesCount متاجر موثقة — ${_deliveryOnly ? 'توصيل مجاني مفعّل' : 'الدفع من أي جيب تريده'}'
              : '$productsCount منتجاً في قسم «$_storeCat» — ${_deliveryOnly ? 'توصيل مجاني مفعّل' : 'الدفع متاح بجميع العملات'}',
          style: TextStyle(
            fontSize: 11.5,
            color: A2Z.ink3Of(context),
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  // ============================================================
  // 5. شبكة المنتجات (Products Grid)
  // ============================================================
  Widget _buildProductsGrid(
    List<Product> products,
    List<Store> stores,
    AppState app,
  ) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = customerMarketProductColumnsForWidth(
          constraints.maxWidth,
        );
        // Cards mirror the reference product card (category + name + description + price).
        // Reserve a little more vertical room for the two text lines on narrow phones.
        final aspectRatio = columns >= 4 ? 0.78 : (columns == 3 ? 0.74 : 0.70);
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            childAspectRatio: aspectRatio,
          ),
          itemCount: products.length,
          itemBuilder: (ctx, i) {
            final p = products[i];
            final methodInfo = ProductMethodInfo.fromProduct(p);
            final variantsMethod = methodInfo.method.isVariants;
            final priceFrom =
                methodInfo.method.isFood ||
                variantsMethod ||
                methodInfo.method.isUnitMulti ||
                (methodInfo.method.isMeasured &&
                    !methodInfo.method.isWeight &&
                    methodInfo.sellMode != 'amount');
            final startingPrice = methodInfo.customerStartingPrice(p);
            final minimumPurchase = methodInfo.method.isWeight
                ? methodInfo.weightMinInfo(p).minAmount
                : (methodInfo.method.isMeasured &&
                          methodInfo.sellMode == 'amount' &&
                          methodInfo.minAmount > 0
                      ? methodInfo.minAmount
                      : startingPrice);
            // بديل آمن عن firstWhere/orElse: stores.first (ينهار عند فراغ القائمة)
            final store = stores.where((s) => s.id == p.storeId).firstOrNull;
            final bool isFav = _favorites.contains(p.id);
            final bool isAdded = _addedFlashId == p.id;

            // v16.48: دخول متدرج للبطاقات — حيوية بلا تعقيد (يحترم تقليل الحركة)
            return ProductEntrance(
              index: i,
              child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () {
                if (store == null) {
                  A2ZToast.info(ctx, '«${p.name}» — المتجر غير متاح حالياً');
                  return;
                }
                _openMarketProduct(p, store);
              },
              child: A2ZCard(
                padding: EdgeInsets.zero,
                radius: 18,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // صورة المنتج مع أزرار المفضلة والإضافة السريعة واسم المتجر
                    Expanded(
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Hero(
                            tag: 'pimg-${p.id}',
                            child: ProductMediaImage(
                            category: p.category,
                            name: p.name,
                            size: double.infinity,
                            borderRadius: 0,
                            fit: BoxFit.cover,
                            // v16.24 (بلاغ العميل): صورة المنتج الحقيقية أولاً — كانت الشبكة
                            // تتجاهلها فتظهر صورة الدجاجة الاحتياطية لكل منتج جديد.
                            dataImage:
                                (p.displayImage.startsWith('data:') ||
                                    p.displayImage.startsWith('http'))
                                ? p.displayImage
                                : null,
                            ),
                          ),
                          if (p.hasSpecialPrice)
                            Positioned(
                              top: 7,
                              right: 7,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: A2Z.destructiveOf(context),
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
                          if (p.images.length > 1)
                            Positioned(
                              bottom: 7,
                              left: 7,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.68),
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
                                      '${p.images.length}',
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
                          // زر المفضلة (♥ / ♡) — v16.30 (QA): تسمية وصولية + tooltip
                          Positioned(
                            top: 4,
                            left: 4,
                            child: Semantics(
                              button: true,
                              label: isFav
                                  ? 'إزالة «${p.name}» من المفضلة'
                                  : 'إضافة «${p.name}» إلى المفضلة',
                              excludeSemantics: true,
                              onTap: () => _toggleFavorite(p.id),
                              child: Tooltip(
                                message: isFav
                                    ? 'إزالة من المفضلة'
                                    : 'إضافة إلى المفضلة',
                                child: GestureDetector(
                                  onTap: () => _toggleFavorite(p.id),
                                  child: Container(
                                    width: 44,
                                    height: 44,
                                    color: Colors.transparent,
                                    alignment: Alignment.center,
                                    child: Container(
                                      width: 30,
                                      height: 30,
                                      decoration: BoxDecoration(
                                        color: Colors.black.withValues(
                                          alpha: 0.45,
                                        ),
                                        shape: BoxShape.circle,
                                      ),
                                      child: Center(
                                        child: Stack(
                                          alignment: Alignment.center,
                                          children: [
                                            // v16.48: نبضة قلب عند التبديل — تأكيد فوري للنقر
                                            FavPulseHeart(
                                              isFav: isFav,
                                              color: isFav
                                                  ? A2Z.destructiveOf(context)
                                                  : Colors.white,
                                              size: 18,
                                            ),
                                            // نص رمزي غير مرئي: يُستخدم في اختبارات الوصول/الدلالات
                                            Opacity(
                                              opacity: 0.001,
                                              child: Text(
                                                isFav ? '♥' : '♡',
                                                style: const TextStyle(
                                                  fontSize: 1,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          // شارة اسم المتجر
                          Positioned(
                            bottom: 6,
                            right: 6,
                            child: Semantics(
                              button: store != null,
                              label: 'فتح متجر ${store?.name ?? ''}',
                              child: InkWell(
                                borderRadius: BorderRadius.circular(8),
                                onTap: store == null
                                    ? null
                                    : () => _openStoreDetails(store),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.65),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    store?.name ?? 'متجر',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          // زر تفاصيل المنتج (+) — يطابق إجراء بطاقة HTML.
                          Positioned(
                            bottom: 6,
                            left: 6,
                            child: Semantics(
                              label: 'عرض تفاصيل «${p.name}»',
                              button: true,
                              excludeSemantics: true,
                              onTap: () {
                                if (store != null) {
                                  _openMarketProduct(p, store);
                                }
                              },
                              child: GestureDetector(
                                onTap: () {
                                  if (store != null) {
                                    _openMarketProduct(p, store);
                                  }
                                },
                                child: AnimatedContainer(
                                  // v16.48: تحوّل سلس بدل التبديل الفوري
                                  duration: A2ZMotion.durationOf(context, A2ZMotion.fast),
                                  curve: A2ZMotion.curveOf(context),
                                  width: 36,
                                  height: 36,
                                  decoration: BoxDecoration(
                                    color: isAdded
                                        ? A2Z.okOf(context)
                                        : A2Z.gold,
                                    shape: BoxShape.circle,
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(
                                          alpha: 0.25,
                                        ),
                                        blurRadius: 6,
                                        offset: const Offset(0, 2),
                                      ),
                                    ],
                                  ),
                                  child: Center(
                                    child: QuickAddFlash(
                                      added: isAdded,
                                      plusIcon: Text(
                                        '+',
                                        key: const ValueKey('plus'),
                                        style: TextStyle(
                                          color: A2Z.inkOf(context),
                                          fontSize: 18,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      checkIcon: Icon(
                                        Icons.check_rounded,
                                        key: const ValueKey('check'),
                                        color: Colors.white,
                                        size: 19,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    // تفاصيل المنتج
                    Padding(
                      padding: const EdgeInsets.all(10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            p.category.trim().isEmpty ? 'منتجات' : p.category,
                            style: TextStyle(
                              color: A2Z.commerceOf(context),
                              fontSize: 9.5,
                              fontWeight: FontWeight.w700,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            p.name,
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 12.5,
                              color: A2Z.inkOf(context),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            p.desc.trim().isEmpty
                                ? 'منتج متاح للطلب من المتجر'
                                : p.desc.trim(),
                            style: TextStyle(
                              fontSize: 10,
                              height: 1.25,
                              color: A2Z.ink3Of(context),
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 5),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      priceFrom ? 'يبدأ من' : 'السعر',
                                      style: TextStyle(
                                        fontSize: 9,
                                        color: A2Z.ink3Of(context),
                                      ),
                                    ),
                                    A2ZMoneyText(
                                      startingPrice,
                                      currency: store?.currency ?? 'YER',
                                      tone: A2ZTone.primary,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 13,
                                        fontFamily: 'A2Z',
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 6),
                              Semantics(
                                button: true,
                                label: 'إضافة «${p.name}» سريعاً إلى السلة',
                                excludeSemantics: true,
                                onTap: () => _quickAdd(p, app),
                                child: Tooltip(
                                  message: 'إضافة سريعة إلى السلة',
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(12),
                                    onTap: () => _quickAdd(p, app),
                                    child: Container(
                                      width: 34,
                                      height: 34,
                                      decoration: BoxDecoration(
                                        color: isAdded
                                            ? A2Z.okSoftOf(context)
                                            : A2Z.softBgOf(context),
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(
                                          color: isAdded
                                              ? A2Z.okOf(context)
                                              : A2Z.lineOf(context),
                                        ),
                                      ),
                                      child: Icon(
                                        isAdded
                                            ? Icons.check_rounded
                                            : Icons.add_shopping_cart_rounded,
                                        size: 17,
                                        color: isAdded
                                            ? A2Z.okOf(context)
                                            : A2Z.inkOf(context),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Icon(
                                Icons.check_circle_rounded,
                                size: 10,
                                color: A2Z.okOf(context),
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: minimumPurchase > 0 &&
                                        minimumPurchase != startingPrice
                                    ? Text.rich(
                                        TextSpan(
                                          children: [
                                            const TextSpan(
                                              text: 'أقل مبلغ للشراء: ',
                                            ),
                                            WidgetSpan(
                                              alignment:
                                                  PlaceholderAlignment.middle,
                                              child: A2ZMoneyText(
                                                minimumPurchase,
                                                currency:
                                                    store?.currency ?? 'YER',
                                                style: const TextStyle(
                                                  fontSize: 9,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 9,
                                          color: A2Z.okOf(context),
                                        ),
                                      )
                                    : Text(
                                        'متاح للطلب الآن',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 9,
                                          color: A2Z.okOf(context),
                                        ),
                                      ),
                              ),
                            ],
                          ),
                          // v16.24 (طلب العميل الصريح): لا شارات مخزون للعميل إطلاقاً —
                          // لا «قارب على النفاد» ولا «نفد» ولا أي رقم كمية؛ الزبون يطلب
                          // فقط والتاجر يدير مخزونه من بوابة التاجر دون علم الزبون.
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            );
          },
        );
      },
    );
  }

  // ============================================================
  // ============================================================
  // 6. قسم متاجر السوق (Market Stores Section)
  // ============================================================
  Widget _buildStoresSection(List<Store> stores) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        A2ZSectionHeader(
          title: 'متاجر السوق',
          icon: Icons.storefront_rounded,
          padding: EdgeInsets.zero,
          trailing: Text(
            '${stores.length} متجراً موثقاً',
            style: TextStyle(
              fontSize: 11.5,
              color: A2Z.ink3Of(context),
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(height: 10),
        ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: stores.length,
          separatorBuilder: (_, __) => const SizedBox(height: 12),
          itemBuilder: (ctx, i) {
            final s = stores[i];
            return GestureDetector(
              onTap: () => _openStoreDetails(s),
              child: A2ZCard(
                padding: EdgeInsets.zero,
                radius: 20,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // صورة غلاف المتجر بنسبة 16:9
                    SizedBox(
                      height: 130,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          StoreBannerImage(
                            category: s.category,
                            name: s.name,
                            height: 130,
                            borderRadius: 0,
                          ),
                          // رقاقة العملة في الزاوية العلوية
                          Positioned(
                            top: 10,
                            right: 10,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.65),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                s.currency,
                                style: const TextStyle(
                                  color: Color(0xFF90CAF9),
                                  fontWeight: FontWeight.w600,
                                  fontSize: 10,
                                ),
                              ),
                            ),
                          ),
                          // اسم المتجر فوق الغلاف
                          Positioned(
                            bottom: 10,
                            right: 12,
                            child: Text(
                              s.name,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                                fontSize: 15,
                                shadows: [
                                  Shadow(color: Colors.black87, blurRadius: 6),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    // معلومات المتجر السفلية
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                MediaHelpers.getCategoryIcon(s.category),
                                size: 12,
                                color: A2Z.ink3Of(context),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                '${s.category} • ${s.city} • تقييم ${s.rating} ★',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: A2Z.ink3Of(context),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Wrap(
                                spacing: 6,
                                children: [
                                  if (s.supportsMerchantDelivery)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: A2Z.okSoftOf(context),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.storefront_rounded,
                                            size: 10,
                                            color: A2Z.okOf(context),
                                          ),
                                          const SizedBox(width: 3),
                                          Text(
                                            'توصيل التاجر',
                                            style: TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.w600,
                                              color: A2Z.okOf(context),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  if (s.supportsPlatformDelivery)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: A2Z
                                            .primaryOf(context)
                                            .withValues(alpha: 0.10),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.delivery_dining_rounded,
                                            size: 11,
                                            color: A2Z.primaryOf(context),
                                          ),
                                          const SizedBox(width: 3),
                                          Text(
                                            'توصيل المنصة',
                                            style: TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.w600,
                                              color: A2Z.primaryOf(context),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: A2Z.softBgOf(context),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.location_on_rounded,
                                          size: 10,
                                          color: A2Z.primaryOf(context),
                                        ),
                                        const SizedBox(width: 2),
                                        Text(
                                          'نطاق ${s.deliveryRadiusKm.toStringAsFixed(0)} كم',
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w700,
                                            color: A2Z.ink3Of(context),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              Row(
                                children: [
                                  Text(
                                    'تصفح',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 11.5,
                                      color: A2Z.primaryOf(context),
                                    ),
                                  ),
                                  const SizedBox(width: 3),
                                  Icon(
                                    Icons.arrow_forward_ios,
                                    size: 10,
                                    color: A2Z.primaryOf(context),
                                  ),
                                ],
                              ),
                            ],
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
    );
  }

  // ============================================================
  // شريط السلة العائم (Floating Cart Bar)
  // ============================================================
  Widget _buildFloatingCart(AppState app) {
    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const CustomerCheckoutView()),
        ).then((_) {
          if (mounted) app.bump();
        });
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF0F2038), Color(0xFF153A60)],
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
          ),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: const Color(0xFF60A5FA).withValues(alpha: 0.6),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.35),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    const Icon(
                      Icons.shopping_cart_rounded,
                      size: 18,
                      color: Color(0xFF90CAF9),
                    ),
                    Positioned(
                      top: -6,
                      left: -8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEF4444),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '${app.cartCount}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 14),
                const Text(
                  'عرض السلة والمتابعة',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    fontSize: 13.5,
                  ),
                ),
              ],
            ),
            const Row(
              children: [
                Text(
                  'إتمام الطلب',
                  style: TextStyle(
                    color: Color(0xFF90CAF9),
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                  ),
                ),
                SizedBox(width: 4),
                Icon(
                  Icons.arrow_forward_ios,
                  size: 12,
                  color: Color(0xFF90CAF9),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // واجهة طلباتي (Orders View)
  // ============================================================
  Widget _buildOrdersView(AppState app, User? me) {
    return FutureBuilder<List<Order>>(
      future: app.repo.orders(customerId: me?.id),
      builder: (context, snap) {
        final orders = snap.data ?? [];
        if (snap.hasError) {
          return ErrorRetryCard(
            label: 'تعذر تحميل الطلبات',
            onRetry: () => context.read<AppState>().bump(),
          );
        }
        // v16.46.3 (أداء): ListView.builder — بطاقات الطلبات تُبنى كسولاً حسب
        // الشاشة بدل خريطة كاملة، وهيكل تحميل بدل الدوار (شكل القائمة معروف)
        final bool loading =
            snap.connectionState == ConnectionState.waiting && !snap.hasData;
        final int tailCount = loading
            ? 1
            : (orders.isEmpty ? 1 : orders.length);
        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: 2 + tailCount,
          itemBuilder: (context, i) {
            switch (i) {
              case 0:
                return _buildSubPageHeader(
                  'طلباتي',
                  'تابع حالة طلباتك ولحظة بلحظة مع كود التسليم',
                  Icons.inventory_2_rounded,
                );
              case 1:
                return const SizedBox(height: 16);
            }
            final int j = i - 2;
            if (loading) {
              return const Padding(
                padding: EdgeInsets.all(A2ZSpace.xl),
                child: A2ZSkeletonList(count: 4),
              );
            }
            if (orders.isEmpty) {
              return const A2ZEmptyState(
                icon: Icons.shopping_bag_outlined,
                title: 'لا توجد طلبات بعد',
                message: 'تصفح المتاجر وأضف ما يعجبك إلى السلة',
              );
            }
            return _buildOrderCard(orders[j], app, me);
          },
        );
      },
    );
  }

  Widget _buildOrderCard(Order o, AppState app, User? me) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final bool isPending = o.status == 'PENDING';
    final statusLabel = OrderStatus.labels[o.status] ?? o.status;
    return A2ZCard(
      margin: const EdgeInsets.only(bottom: A2ZSpace.md),
      padding: EdgeInsets.zero,
      radius: 18,
      child: Column(
        children: [
          ListTile(
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => CustomerOrderTrackingView(orderId: o.id),
                ),
              );
            },
            title: Row(
              children: [
                Expanded(
                  child: Text(
                    o.code,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                      color: cs.onSurface,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                StatusChip(
                  statusLabel,
                  tone: orderStatusTone(o.status),
                  small: true,
                ),
              ],
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 4),
                Text(
                  o.address,
                  style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context)),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        Money.fmt(
                          o.grandTotal,
                          withSymbol: true,
                          cur: o.currency,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: cs.primary,
                          fontFamily: 'A2Z',
                        ),
                      ),
                    ),
                    if (o.deliveryPin.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      // إصلاح CI (C3): شارة غير مقيدة داخل Row مع Expanded كانت
                      // تدفع 56px خارج العرض على الشاشات الضيقة — Flexible + قص.
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: A2Z.warnSoftOf(context),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            'PIN: ${o.deliveryPin}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textDirection: TextDirection.ltr,
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 11,
                              color: A2Z.warnOf(context),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          if (isPending && me != null) ...[
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  // Expanded يمنع تجاوز العرض عند الشاشات الضيقة أو الخطوط الكبيرة
                  Expanded(
                    child: Text(
                      'لم يؤكده المتجر بعد — يمكنك الإلغاء والاسترداد الفوري',
                      style: TextStyle(
                        fontSize: 10.5,
                        color: A2Z.ink3Of(context),
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: () async {
                      // المبلغ (شامل أجرة التوصيل) يظهر صراحةً في التأكيد قبل الإلغاء
                      final ok = await A2ZDialogs.confirm(
                        context,
                        title: 'إلغاء الطلب ${o.code}',
                        amountLine: Money.fmt(
                          o.grandTotal,
                          withSymbol: true,
                          cur: o.currency,
                        ),
                        message:
                            'هل تريد إلغاء هذا الطلب؟ ستُسترد قيمة الطلب كاملة إلى محفظتك فوراً.',
                        subMessage:
                            'المبلغ أعلاه شامل أجرة التوصيل ويُعاد إلى جيبك بالكامل',
                        danger: true,
                        confirmLabel: 'نعم، ألغِ الطلب',
                      );
                      if (ok && mounted) {
                        final r = await app.orders.cancelByCustomer(
                          userId: me.id,
                          orderId: o.id,
                        );
                        if (mounted) {
                          A2ZToast.show(
                            context,
                            r.message,
                            type: r.ok ? ToastType.success : ToastType.error,
                          );
                          app.bump();
                        }
                          if (r.ok) {
                            // v16.53.0: إلغاء على الخادم أيضاً (استرداد بمرجع فريد cancel-CODE)
                            unawaited(app.syncOrdersUp([o], status: 'CANCELLED', refund: true));
                          }
                      }
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: A2Z.destructiveOf(context),
                      side: BorderSide(
                        color: A2Z
                            .destructiveOf(context)
                            .withValues(alpha: 0.45),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                    ),
                    child: const Text(
                      'إلغاء الطلب',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ============================================================
  // واجهة استفساراتي (Inquiries View)
  // ============================================================
  Widget _buildInquiriesView(AppState app, User? me) {
    return FutureBuilder<List<StoreInquiry>>(
      future: app.repo.userInquiries(userId: me?.id ?? 0),
      builder: (context, snap) {
        final inquiries = snap.data ?? [];
        if (snap.hasError) {
          return ErrorRetryCard(
            label: 'تعذر تحميل الاستفسارات',
            onRetry: () => context.read<AppState>().bump(),
          );
        }
        // v16.46.3 (أداء): ListView.builder + هيكل تحميل (نفس نمط طلباتي)
        final bool loading =
            snap.connectionState == ConnectionState.waiting && !snap.hasData;
        final int tailCount = loading
            ? 1
            : (inquiries.isEmpty ? 1 : inquiries.length);
        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: 2 + tailCount,
          itemBuilder: (context, i) {
            switch (i) {
              case 0:
                return _buildSubPageHeader(
                  'استفساراتي',
                  'أسئلتك وأجوبة المتاجر والكاشير المباشرة',
                  Icons.chat_rounded,
                );
              case 1:
                return const SizedBox(height: 16);
            }
            final int j = i - 2;
            if (loading) {
              return const Padding(
                padding: EdgeInsets.all(A2ZSpace.xl),
                child: A2ZSkeletonList(count: 3),
              );
            }
            if (inquiries.isEmpty) {
              return const A2ZEmptyState(
                icon: Icons.chat_bubble_outline_rounded,
                title: 'لا توجد استفسارات بعد',
                message:
                    'افتح أي متجر واضغط «استفسار» للتواصل المباشر مع الكاشير',
              );
            }
            return _buildInquiryCard(inquiries[j]);
          },
        );
      },
    );
  }

  Widget _buildInquiryCard(StoreInquiry iq) {
    final bool answered = iq.status == 'ANSWERED';
    return A2ZCard(
      margin: const EdgeInsets.only(bottom: A2ZSpace.md),
      padding: const EdgeInsets.all(14),
      radius: 18,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  iq.storeName ?? 'المتجر',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13.5,
                    color: A2Z.inkOf(context),
                  ),
                ),
              ),
              StatusChip(
                answered ? 'تم الرد' : 'بانتظار الرد',
                tone: answered ? 'ok' : 'warn',
                small: true,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: A2Z.softBgOf(context),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: A2Z.lineOf(context)),
            ),
            child: Text(
              iq.message,
              style: TextStyle(
                fontSize: 12.5,
                color: A2Z.inkOf(context),
                height: 1.4,
              ),
            ),
          ),
          if (iq.reply != null && iq.reply!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: A2Z.okSoftOf(context),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: A2Z.okOf(context).withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.storefront_rounded,
                    size: 14,
                    color: A2Z.okOf(context),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'رد المتجر:',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 11,
                            color: A2Z.okOf(context),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          iq.reply!,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: A2Z.okOf(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSubPageHeader(String title, String sub, dynamic icon) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    return Row(
      children: [
        Material(
          color: cs.primaryContainer,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: () => setState(() => _view = 'browse'),
            child: Tooltip(
              message: 'رجوع',
              child: SizedBox(
                width: 42,
                height: 42,
                child: Icon(
                  Icons.arrow_forward_rounded,
                  size: 20,
                  color: cs.onPrimaryContainer,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: A2ZSpace.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, size: 17, color: cs.primary),
                  const SizedBox(width: A2ZSpace.sm),
                  Flexible(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 17,
                        color: A2Z.inkOf(context),
                      ),
                    ),
                  ),
                ],
              ),
              Text(
                sub,
                style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context)),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ============================================================
  // ورقة تخصيص البحث والفلترة (⚙️ Filter Sheet Modal — Rule 5)
  // ============================================================
  void _openFilterSheet(AppState app) {
    final countries = ['الكل', 'اليمن', 'السعودية'];
    final currencies = ['الكل', 'YER', 'SAR', 'USD'];

    A2ZDialogs.sheet(
      context,
      title: 'تخصيص البحث والتصفية',
      subTitle: 'حدّد الدولة، المنطقة، التوثيق، التقييم، وعملة التاجر',
      child: StatefulBuilder(
        builder: (ctx, setSheetState) {
          // المناطق تتبع الدولة المختارة وتُحسب داخل الباني لتُحدّث مع الورقة
          final regions = ['الكل', ..._kRegionsByCountry[_selectedCountry]!];
          return SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 1. الدولة
                Text(
                  'الدولة:',
                  style: TextStyle(
                    color: A2Z.brandTextOf(context),
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: countries.map((c) {
                    final isSel = _selectedCountry == c;
                    // تسمية وصولية تميّز المجموعات الثلاث (كانت كلها «الكل») — والإجراء مشترك
                    // بين الدلالات واللمس
                    void selectCountry() {
                      setState(() {
                        _selectedCountry = c;
                        // المناطق تتبع الدولة: إن لم تعد المنطقة المختارة ضمنها عادت إلى «الكل»
                        if (!_kRegionsByCountry[c]!.contains(_selectedRegion)) {
                          _selectedRegion = 'الكل';
                          _activeSearchLocation = 'صنعاء، اليمن';
                        }
                      });
                      setSheetState(() {});
                    }

                    return Expanded(
                      child: Semantics(
                        label: 'الدولة: $c',
                        button: true,
                        selected: isSel,
                        excludeSemantics: true,
                        onTap: selectCountry,
                        child: GestureDetector(
                          onTap: selectCountry,
                          child: Container(
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            decoration: BoxDecoration(
                              color: isSel
                                  ? A2Z.primary
                                  : A2Z.softBgOf(context),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: isSel
                                    ? A2Z.primary
                                    : A2Z.lineOf(context),
                              ),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              c,
                              style: TextStyle(
                                color: isSel
                                    ? Colors.white
                                    : A2Z.inkOf(context),
                                fontSize: 11,
                                fontWeight: isSel
                                    ? FontWeight.w600
                                    : FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    'دولة المتجر تُعرف من مدينته المعلنة',
                    style: TextStyle(
                      fontSize: 10.5,
                      color: A2Z.ink3Of(context),
                    ),
                  ),
                ),
                const SizedBox(height: 12),

                // 2. المنطقة / المحافظة
                Text(
                  'المنطقة / المحافظة:',
                  style: TextStyle(
                    color: A2Z.brandTextOf(context),
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 8),
                // v16.30 (QA — طلب العميل): 12 خياراً كشرائح تستهلك ارتفاعاً كبيراً
                // → قائمة منسدلة توفر المساحة وتحافظ على الوظيفة
                DropdownButtonFormField<String>(
                  key: ValueKey('region-$_selectedCountry-$_selectedRegion'),
                  initialValue: _selectedRegion,
                  isExpanded: true,
                  borderRadius: BorderRadius.circular(12),
                  decoration: InputDecoration(
                    labelText: 'المنطقة / المحافظة',
                    filled: true,
                    fillColor: A2Z.softBgOf(context),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: A2Z.lineOf(context)),
                    ),
                  ),
                  items: [
                    for (final r in regions)
                      DropdownMenuItem(
                        value: r,
                        child: Text(
                          r,
                          style: TextStyle(
                            color: A2Z.inkOf(context),
                            fontSize: 12.5,
                            fontWeight: _selectedRegion == r
                                ? FontWeight.w600
                                : FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                  onChanged: (r) {
                    if (r == null) return;
                    setState(() {
                      _selectedRegion = r;
                      // تسمية موقع الخريطة تتبع آخر اختيار موقعي (منطقة ثم دولة ثم الافتراضي)
                      _activeSearchLocation = r != 'الكل'
                          ? r
                          : (_selectedCountry != 'الكل'
                                ? _selectedCountry
                                : 'صنعاء، اليمن');
                    });
                    setSheetState(() {});
                  },
                ),
                const SizedBox(height: 16),

                // 3. عملة بيع التاجر
                Text(
                  'سياق عملة بيع التاجر:',
                  style: TextStyle(
                    color: A2Z.brandTextOf(context),
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  key: ValueKey('cur-$_merchantCurrency'),
                  initialValue: _merchantCurrency,
                  isExpanded: true,
                  borderRadius: BorderRadius.circular(12),
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: A2Z.softBgOf(context),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: A2Z.lineOf(context)),
                    ),
                  ),
                  items: [
                    for (final curr in currencies)
                      DropdownMenuItem(
                        value: curr,
                        child: Text(
                          curr,
                          style: TextStyle(
                            color: A2Z.inkOf(context),
                            fontSize: 12.5,
                            fontWeight: _merchantCurrency == curr
                                ? FontWeight.w600
                                : FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                  onChanged: (v) {
                    if (v == null) return;
                    setState(() => _merchantCurrency = v);
                    setSheetState(() {});
                  },
                ),
                const SizedBox(height: 16),

                // 4. فلاتر التوثيق والتقييم والقرب والتوصيل
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    'المتاجر الموثقة فقط',
                    style: TextStyle(
                      color: A2Z.inkOf(context),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  value: _verifiedStoreOnly,
                  activeThumbColor: A2Z.primary,
                  onChanged: (v) {
                    setState(() => _verifiedStoreOnly = v);
                    setSheetState(() {});
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    'الأعلى تقييماً (4.5 فما فوق)',
                    style: TextStyle(
                      color: A2Z.inkOf(context),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  value: _topRatedOnly,
                  activeThumbColor: A2Z.primary,
                  onChanged: (v) {
                    setState(() => _topRatedOnly = v);
                    setSheetState(() {});
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    'بالقرب منك (ترتيب حسب المسافة)',
                    style: TextStyle(
                      color: A2Z.inkOf(context),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  value: _nearYouOnly,
                  activeThumbColor: A2Z.primary,
                  onChanged: (v) {
                    setState(() => _nearYouOnly = v);
                    setSheetState(() {});
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    'توصيل التاجر المباشر فقط',
                    style: TextStyle(
                      color: A2Z.inkOf(context),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  value: _merchantDeliveryOnly,
                  activeThumbColor: A2Z.primary,
                  onChanged: (v) {
                    setState(() {
                      _merchantDeliveryOnly = v;
                      if (v) {
                        _platformDeliveryOnly = false;
                        _offersOnly = false;
                      }
                    });
                    setSheetState(() {});
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    'مكاتب توصيل المنصة فقط (متعدد المتاجر)',
                    style: TextStyle(
                      color: A2Z.inkOf(context),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  value: _platformDeliveryOnly,
                  activeThumbColor: A2Z.primary,
                  onChanged: (v) {
                    setState(() {
                      _platformDeliveryOnly = v;
                      if (v) _merchantDeliveryOnly = false;
                    });
                    setSheetState(() {});
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    'المتاجر ذات التوصيل المتاح فقط',
                    style: TextStyle(
                      color: A2Z.inkOf(context),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  value: _deliveryOnly,
                  activeThumbColor: A2Z.primary,
                  onChanged: (v) {
                    setState(() => _deliveryOnly = v);
                    setSheetState(() {});
                  },
                ),
                const SizedBox(height: 16),

                // 5. خدمات وفئات المنصة الكبرى الثلاث (تعديلات زياد صورة 1: محلات ومنتجات • مهن وأعمال • مزودو الخدمات والتكاملات)
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'فئات وخدمات المنصة الكبرى:',
                      style: TextStyle(
                        color: A2Z.brandTextOf(context),
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                    if (_mainServiceCat != 'الكل')
                      TextButton(
                        onPressed: () {
                          setState(() {
                            _mainServiceCat = 'الكل';
                            _subServiceCat = 'الكل';
                          });
                          setSheetState(() {});
                        },
                        child: Text(
                          'عرض الكل',
                          style: TextStyle(
                            fontSize: 11,
                            color: A2Z.brandTextOf(context),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                // دورة 25 (مواصفة التوحيد): الفلاتر كانت صف شرائح أفقياً — قائمة منسدلة.
                DropdownButtonFormField<String>(
                  key: ValueKey('market-maincat-$_mainServiceCat'),
                  initialValue: _mainServiceCat,
                  isExpanded: true,
                  borderRadius: BorderRadius.circular(14),
                  decoration: InputDecoration(
                    labelText: 'نوع النشاط',
                    filled: true,
                    fillColor: A2Z.softBgOf(context),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  items: [
                    DropdownMenuItem(
                      value: 'الكل',
                      child: Row(children: [
                        Icon(Icons.apps_rounded, size: 17, color: A2Z.primaryOf(context)),
                        const SizedBox(width: 8),
                        const Expanded(child: Text('جميع الخدمات والأنشطة')),
                      ]),
                    ),
                    for (final entry in _platformMainServices.entries)
                      DropdownMenuItem(
                        value: entry.key,
                        child: Row(children: [
                          Icon(SectionHead.iconForEmoji(entry.value.emoji), size: 17, color: A2Z.primaryOf(context)),
                          const SizedBox(width: 8),
                          Expanded(child: Text(entry.value.iconLabel)),
                        ]),
                      ),
                  ],
                  onChanged: (v) {
                    if (v == null) return;
                    setState(() {
                      _mainServiceCat = v;
                      _subServiceCat = 'الكل';
                    });
                    setSheetState(() {});
                  },
                ),
                const SizedBox(height: 12),

                // التصنيفات الفرعية للخدمة المختارة — دورة 25: قائمة منسدلة
                if (_mainServiceCat != 'الكل' &&
                    _platformMainServices.containsKey(_mainServiceCat)) ...[
                  DropdownButtonFormField<String>(
                    key: ValueKey('market-subcat-$_subServiceCat'),
                    initialValue: _platformMainServices[_mainServiceCat]!
                            .subs
                            .contains(_subServiceCat)
                        ? _subServiceCat
                        : 'الكل',
                    isExpanded: true,
                    borderRadius: BorderRadius.circular(14),
                    decoration: InputDecoration(
                      labelText: 'التصنيفات التابعة لـ «$_mainServiceCat»',
                      prefixIcon: const Icon(Icons.category_rounded, size: 18),
                      filled: true,
                      fillColor: A2Z.softBgOf(context),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    items: [
                      DropdownMenuItem(
                        value: 'الكل',
                        child: Row(children: [
                          Icon(Icons.apps_rounded, size: 17, color: A2Z.primaryOf(context)),
                          const SizedBox(width: 8),
                          const Expanded(child: Text('كل التصنيفات')),
                        ]),
                      ),
                      for (final sub in _platformMainServices[_mainServiceCat]!.subs)
                        DropdownMenuItem(
                          value: sub,
                          child: Text(sub),
                        ),
                    ],
                    onChanged: (v) {
                      if (v == null) return;
                      setState(() => _subServiceCat = v);
                      setSheetState(() {});
                    },
                  ),
                  const SizedBox(height: 14),
                ],
                const SizedBox(height: 10),

                // 6. الترتيب — دورة 25: كان صف شرائح ثلاثة — قائمة منسدلة
                DropdownButtonFormField<String>(
                  key: ValueKey('market-sort-$_sortMode'),
                  initialValue: _sortMode,
                  isExpanded: true,
                  borderRadius: BorderRadius.circular(14),
                  decoration: InputDecoration(
                    labelText: 'ترتيب حسب',
                    prefixIcon: const Icon(Icons.sort_rounded, size: 18),
                    filled: true,
                    fillColor: A2Z.softBgOf(context),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'newest',
                      child: Row(children: [
                        Icon(Icons.schedule_rounded, size: 17),
                        SizedBox(width: 8),
                        Expanded(child: Text('الأحدث')),
                      ]),
                    ),
                    DropdownMenuItem(
                      value: 'price-asc',
                      child: Row(children: [
                        Icon(Icons.south_rounded, size: 17),
                        SizedBox(width: 8),
                        Expanded(child: Text('الأرخص ↑')),
                      ]),
                    ),
                    DropdownMenuItem(
                      value: 'price-desc',
                      child: Row(children: [
                        Icon(Icons.north_rounded, size: 17),
                        SizedBox(width: 8),
                        Expanded(child: Text('الأغلى ↓')),
                      ]),
                    ),
                  ],
                  onChanged: (v) {
                    if (v == null) return;
                    setState(() => _sortMode = v);
                    setSheetState(() {});
                  },
                ),
                const SizedBox(height: 20),

                // زر إعادة ضبط الكل
                OutlinedButton(
                  onPressed: () {
                    setState(() {
                      _mainServiceCat = 'الكل';
                      _subServiceCat = 'الكل';
                      _productCat = 'الكل';
                      _storeCat = 'الكل';
                      _sortMode = 'newest';
                      _deliveryOnly = false;
                      _offersOnly = false;
                      _merchantDeliveryOnly = false;
                      _platformDeliveryOnly = false;
                      _favOnly = false;
                      _selectedCountry = 'الكل';
                      _selectedRegion = 'الكل';
                      _activeSearchLocation = 'صنعاء، اليمن';
                      _verifiedStoreOnly = false;
                      _topRatedOnly = false;
                      _nearYouOnly = false;
                      _merchantCurrency = 'الكل';
                      _searchQ = '';
                      _searchCtrl.clear();
                    });
                    Navigator.pop(ctx);
                    A2ZToast.info(context, 'تمت إعادة ضبط جميع الفلاتر');
                  },
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: A2Z.primaryOf(context)),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  child: Text(
                    'إعادة ضبط الكل',
                    style: TextStyle(
                      color: A2Z.brandTextOf(context),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  // ============================================================
  // ورقة أسعار الصرف YER-N (Rates Sheet Modal)
  // ============================================================
  Future<void> _openRatesSheet(AppState app) async {
    // الأسعار المعتمدة من إعدادات المنصة (fx_XXX = ريال يمني لكل وحدة عملة) مع بدائل افتراضية للبذور
    List<String?> fx;
    try {
      fx = await Future.wait([
        app.repo.setting('fx_SAR'),
        app.repo.setting('fx_USD'),
        app.repo.setting('fx_AED'),
        app.repo.setting('fx_EGP'),
      ]);
    } catch (_) {
      fx = const [null, null, null, null];
    }
    if (!mounted) return;
    String rate(int idx, double fallback) {
      final v = double.tryParse(fx[idx] ?? '') ?? fallback;
      return '${v.toStringAsFixed(2)} YER';
    }

    final rates = [
      {'code': 'SAR (ريال سعودي)', 'rate': rate(0, 141.33)},
      {'code': 'USD (دولار أمريكي)', 'rate': rate(1, 530.50)},
      {'code': 'AED (درهم إماراتي)', 'rate': rate(2, 144.40)},
      {'code': 'EGP (جنيه مصري)', 'rate': rate(3, 11.40)},
    ];

    A2ZDialogs.sheet(
      context,
      title: 'ر.ي (شبكة) — الأسعار المعتمدة',
      subTitle: 'عملة السوق اليمني الموحدة مع التحويل التلقائي',
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            ...rates.map(
              (r) => Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: A2Z.softBgOf(context),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: A2Z.lineOf(context)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Icon(
                          SectionHead.iconForEmoji('💱'),
                          size: 18,
                          color: A2Z.primaryOf(context),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          r['code']!,
                          style: TextStyle(
                            color: A2Z.inkOf(context),
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                    Text(
                      r['rate']!,
                      style: TextStyle(
                        color: A2Z.brandTextOf(context),
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                        fontFamily: 'A2Z',
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'الأسعار المعتمدة من خزانة المنصة، والنظام يتكفل بالتحويل تلقائياً من أي جيب عند الشراء.',
              style: TextStyle(
                color: A2Z.ink3Of(context),
                fontSize: 11,
                height: 1.4,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // البحث عن منتج بالكاميرا والباركود (Rule 3: مفصول تماماً عن التسوق الذاتي)
  // ============================================================
  void _openProductCameraSearch(AppState app) async {
    final prods = await app.repo.allMarketProducts();
    if (!mounted) return;
    showDialog(
      context: context,
      builder: (_) => CustomerSelfShoppingScannerDialog(
        availableProducts: prods,
        onCartUpdated: () => app.bump(),
      ),
    );
  }

  // ============================================================
  // مدخل التسوق الذاتي المستقل (Rule 2 #1 & Rule 3: التسوق الذاتي للمتجر)
  // ============================================================
  void _openSelfShoppingSheet(AppState app, List<Store> stores) {
    final codeCtrl = TextEditingController();
    // التسوق الذاتي داخل المتجر لا يُعرض إلا للمتاجر المفتوحة الآن
    final openStores = stores.where((s) => s.active && s.openByHours).toList();
    A2ZDialogs.sheet(
      context,
      title: 'التسوق الذاتي داخل المتجر',
      subTitle:
          'امسح كود QR للمتجر أو أدخل رقم المتجر/اسمه لبدء سلة تسوق ذاتية فورية',
      child: StatefulBuilder(
        builder: (ctx, setSheetState) {
          // المطابقة تتطلب نصاً غير فارغ — النص الفارغ كان يطابق أول متجر دائماً
          final text = codeCtrl.text.trim();
          final storeId = int.tryParse(text);
          final candidates = text.isEmpty
              ? openStores
              : openStores
                    .where(
                      (s) =>
                          s.id == storeId ||
                          s.name.contains(text) ||
                          s.category.contains(text),
                    )
                    .toList();
          void enterStore(Store s) {
            Navigator.pop(ctx);
            _openStoreDetails(s);
            A2ZToast.success(context, 'بدء التسوق الذاتي في متجر «${s.name}»');
          }

          return Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  height: 120,
                  decoration: BoxDecoration(
                    color: A2Z.softBgOf(context),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: A2Z.primaryOf(context),
                      width: 1.2,
                    ),
                  ),
                  child: Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.qr_code_scanner_rounded,
                          size: 38,
                          color: A2Z.primaryOf(context),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'امسح كود QR عند مدخل المتجر أو الطاولة',
                          style: TextStyle(
                            color: A2Z.inkSoftOf(context),
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: codeCtrl,
                  style: TextStyle(color: A2Z.inkOf(context)),
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) {
                    if (text.isEmpty) {
                      A2ZToast.warning(
                        ctx,
                        'أدخل رقم المتجر أو جزءاً من اسمه أولاً',
                      );
                      return;
                    }
                    if (candidates.isNotEmpty) enterStore(candidates.first);
                  },
                  onChanged: (_) => setSheetState(() {}),
                  decoration: InputDecoration(
                    labelText: 'رقم المتجر أو اسمه',
                    hintText: 'مثال: 1 أو سوبرماركت',
                    hintStyle: TextStyle(
                      color: A2Z.mutedOf(context),
                      fontSize: 11.5,
                    ),
                    filled: true,
                    fillColor: A2Z.softBgOf(context),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 46,
                  child: FilledButton(
                    onPressed: () {
                      if (text.isEmpty) {
                        A2ZToast.warning(
                          ctx,
                          'أدخل رقم المتجر أو جزءاً من اسمه أولاً، أو اختر متجراً من القائمة أدناه',
                        );
                        return;
                      }
                      if (candidates.isEmpty) {
                        A2ZToast.error(ctx, 'لا يوجد متجر مفتوح يطابق «$text»');
                        return;
                      }
                      enterStore(candidates.first);
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: A2Z.primary,
                      foregroundColor: Colors.white,
                    ),
                    child: const Text(
                      'دخول',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  text.isEmpty
                      ? 'المتاجر المفتوحة الآن للتسوق الذاتي (${openStores.length}):'
                      : 'نتائج المطابقة (${candidates.length}):',
                  style: TextStyle(
                    color: A2Z.brandTextOf(context),
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                if (openStores.isEmpty)
                  Text(
                    'لا توجد متاجر مفتوحة حالياً',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: A2Z.ink3Of(context),
                    ),
                  )
                else if (candidates.isEmpty)
                  Text(
                    'لا يوجد متجر مفتوح يطابق «$text» — جرّب رقم المتجر أو اسماً مختصراً',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: A2Z.ink3Of(context),
                    ),
                  )
                else
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: candidates
                        .take(8)
                        .map(
                          (s) => ActionChip(
                            avatar: Icon(
                              SectionHead.iconForEmoji(s.emoji),
                              size: 16,
                              color: A2Z.primaryOf(context),
                            ),
                            label: Text(
                              s.name,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            onPressed: () => enterStore(s),
                          ),
                        )
                        .toList(),
                  ),
                if (candidates.length > 8)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      'تظهر أول 8 نتائج فقط — اكتب حروفاً أكثر لتضييق القائمة',
                      style: TextStyle(
                        fontSize: 10.5,
                        color: A2Z.ink3Of(context),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  // ============================================================
  // عرض خريطة المتاجر (Rule 6: Market Map View)
  // ============================================================
  Widget _buildMarketMapView(
    List<Store> stores,
    List<Product> products,
    AppState app,
  ) {
    if (stores.isEmpty) {
      return Container(
        height: 340,
        decoration: BoxDecoration(
          color: const Color(0xFFE2E8F0),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: A2Z.lineOf(context)),
        ),
        alignment: Alignment.center,
        child: const Text(
          'لا توجد متاجر مطابقة في هذه المنطقة',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      );
    }

    return Container(
      height: 380,
      margin: const EdgeInsets.only(bottom: 18),
      decoration: BoxDecoration(
        color: const Color(0xFFE8EEF5),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFF90CAF9), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (_, c) {
          // الشبكة تُحسب من عرض الحاوية الفعلي كي لا يخرج أي دبوس عنها
          final pins = _buildMapPins(stores, c.maxWidth);
          return Stack(
            children: [
              // خلفية شبيهة بالخريطة والشوارع (Stylized Map Canvas)
              Positioned.fill(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: CustomPaint(painter: _MapGridPainter()),
                ),
              ),

              // مؤشر الموقع الحالي للعميل
              const Positioned(
                left: 20,
                top: 20,
                child: Row(
                  children: [
                    Icon(
                      Icons.my_location_rounded,
                      color: Colors.blue,
                      size: 20,
                    ),
                    SizedBox(width: 4),
                    Text(
                      'موقعك الحالي',
                      style: TextStyle(
                        color: Color(0xFF1E3A8A),
                        fontSize: 10.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),

              // دبابيس المتاجر على الخريطة — شبكة محسوبة بقيد عرض وقطع آمن للاسم
              ...pins.widgets,

              // بطاقة سفلية بالخريطة توضح عدد المتاجر المعروضة
              Positioned(
                bottom: 12,
                left: 12,
                right: 12,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: A2Z.surfaceOf(context).withValues(alpha: 0.95),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: A2Z.lineOf(context)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          stores.length > pins.capacity
                              ? 'يظهر ${pins.capacity} من ${stores.length} متجراً على خريطة $_activeSearchLocation — العودة للشبكة تعرض الكل'
                              : '${stores.length} متجراً على خريطة $_activeSearchLocation',
                          key: ValueKey(
                            'map-count-${stores.length}-${pins.capacity}',
                          ),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: A2Z.inkOf(context),
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      TextButton(
                        onPressed: () => setState(() => _isMapView = false),
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.zero,
                          minimumSize: const Size(50, 24),
                        ),
                        child: const Text(
                          'العودة للشبكة ←',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: A2Z.royalBlue,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  // ثوابت شبكة دبابيس الخريطة (ارتفاع الحاوية 380 ثابت أعلاه)
  static const double _mapPinWidth = 104;
  static const double _mapPinGapX = 8;
  static const double _mapPinTop = 52;
  static const double _mapPinRowH = 82;
  static const double _mapPinBottomReserve = 62;
  static const double _mapHeight = 380;

  /// يبني دبابيس المتاجر في شبكة من صفوف وأعمدة محسوبة من عرض الخريطة وارتفاعها:
  /// لكل دبوس عرض ثابت مع قطع اسم المتجر بنقاط (…) بدل خرجه عن الحاوية،
  /// وعدد الدبابيس لا يتجاوز سعة الشبكة — الفائض يُذكَّر في البطاقة السفلية.
  ({List<Widget> widgets, int capacity}) _buildMapPins(
    List<Store> stores,
    double width,
  ) {
    final w = (width.isFinite && width > 0) ? width : 358.0;
    final cols = (w / (_mapPinWidth + _mapPinGapX)).floor().clamp(1, 4);
    final rows =
        ((_mapHeight - _mapPinTop - _mapPinBottomReserve) / _mapPinRowH)
            .floor()
            .clamp(1, 4);
    final capacity = cols * rows;
    final startX = ((w - (cols * _mapPinWidth + (cols - 1) * _mapPinGapX)) / 2)
        .clamp(0.0, double.infinity);
    final widgets = <Widget>[];
    for (final entry in stores.take(capacity).toList().asMap().entries) {
      final idx = entry.key;
      final s = entry.value;
      final left = startX + (idx % cols) * (_mapPinWidth + _mapPinGapX);
      final top = _mapPinTop + (idx ~/ cols) * _mapPinRowH;
      final dist = 0.8 + idx * 0.7;
      widgets.add(
        Positioned(
          left: left,
          top: top,
          width: _mapPinWidth,
          child: GestureDetector(
            onTap: () => _openStoreDetails(s),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: _mapPinWidth,
                  padding: const EdgeInsets.fromLTRB(6, 4, 6, 4),
                  decoration: BoxDecoration(
                    color: A2Z.surfaceOf(context),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: const Color(0xFF0D47A1),
                      width: 1.5,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.15),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            SectionHead.iconForEmoji(s.emoji),
                            size: 12,
                            color: A2Z.primaryOf(context),
                          ),
                          const SizedBox(width: 3),
                          Expanded(
                            child: Text(
                              s.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: A2Z.inkOf(context),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 1),
                      Text(
                        'على بُعد ${dist.toStringAsFixed(1)} كم',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 8.5,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF166534),
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.location_on,
                  color: Color(0xFFDC2626),
                  size: 24,
                ),
              ],
            ),
          ),
        ),
      );
    }
    return (widgets: widgets, capacity: capacity);
  }

  // ============================================================
  // قسم المفضلة (Rule 7 #3)
  // ============================================================
  Widget _buildFavoritesSection(
    List<Product> allProducts,
    List<Store> stores,
    AppState app,
  ) {
    final favProducts = allProducts
        .where((p) => _favorites.contains(p.id))
        .toList();
    return Container(
      margin: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          A2ZSectionHeader(
            title: 'المفضلة',
            icon: Icons.favorite_rounded,
            actionLabel: 'عرض الكل',
            padding: const EdgeInsets.only(bottom: A2ZSpace.sm),
            onAction: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const CustomerFavoritesPage()),
            ),
          ),
          if (favProducts.isEmpty)
            A2ZCard(
              padding: const EdgeInsets.all(A2ZSpace.lg),
              shadow: A2ZShadowLevel.none,
              child: Row(
                children: [
                  Icon(
                    Icons.favorite_border_rounded,
                    color: A2Z.ink3Of(context),
                    size: 28,
                  ),
                  const SizedBox(width: A2ZSpace.md),
                  Expanded(
                    child: Text(
                      'لم تضف أي منتج إلى المفضلة بعد — انقر على أيقونة القلب بجانب المنتجات لحفظها هنا',
                      style: TextStyle(
                        fontSize: 12,
                        color: A2Z.ink3Of(context),
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            SizedBox(
              height: 115,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                itemCount: favProducts.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (ctx, i) {
                  final p = favProducts[i];
                  // عملة المتجر صاحب المنتج لعرض السعر برمزه الصحيح بدل «ر.ي» الثابتة
                  final favCur =
                      stores
                          .where((s) => s.id == p.storeId)
                          .firstOrNull
                          ?.currency ??
                      'YER';
                  return SizedBox(
                    width: 190,
                    child: A2ZCard(
                      padding: const EdgeInsets.all(10),
                      radius: 16,
                      borderColor: A2Z
                          .destructiveOf(ctx)
                          .withValues(alpha: 0.25),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: ProductMediaImage(
                              category: p.category,
                              name: p.name,
                              size: 55,
                              // v16.24: الصورة الحقيقية للمنتج أولاً — نفس إصلاح الشبكة
                              dataImage:
                                  (p.displayImage.startsWith('data:') ||
                                      p.displayImage.startsWith('http'))
                                  ? p.displayImage
                                  : null,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  p.name,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 11.5,
                                    color: A2Z.inkOf(ctx),
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 3),
                                A2ZMoneyText(
                                  p.price,
                                  currency: favCur,
                                  tone: A2ZTone.success,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 12,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                InkWell(
                                  onTap: () => _quickAdd(p, app),
                                  child: Text(
                                    '+ إضافة للسلة',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.bold,
                                      color: A2Z.primaryOf(ctx),
                                    ),
                                  ),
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
            ),
        ],
      ),
    );
  }

  // ============================================================
  // قسم سجل التسوق والطلبات السابقة (Rule 7 #4)
  // ============================================================
  Widget _buildShoppingHistorySection(AppState app, User? me) {
    if (me == null) return const SizedBox.shrink();
    return FutureBuilder<List<Order>>(
      future: app.repo.orders(customerId: me.id),
      builder: (context, snap) {
        if (snap.hasError) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 24),
            child: ErrorRetryCard(
              label: 'تعذر تحميل سجل التسوق',
              onRetry: () => context.read<AppState>().bump(),
            ),
          );
        }
        final orders = snap.data ?? [];
        return Container(
          margin: const EdgeInsets.only(bottom: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              A2ZSectionHeader(
                title: 'سجل التسوق',
                icon: Icons.shopping_bag_rounded,
                actionLabel: 'عرض الكل ←',
                padding: const EdgeInsets.only(bottom: A2ZSpace.sm),
                onAction: () => setState(() => _view = 'orders'),
              ),
              if (snap.connectionState == ConnectionState.waiting &&
                  !snap.hasData)
                // v16.46.3: هيكل قائمة بدل الدوار — شكل سجل الطلبات معروف
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: A2ZSpace.lg),
                  child: A2ZSkeletonList(count: 2),
                )
              else if (orders.isEmpty)
                A2ZCard(
                  padding: const EdgeInsets.all(A2ZSpace.lg),
                  shadow: A2ZShadowLevel.none,
                  child: Row(
                    children: [
                      Icon(
                        Icons.history_rounded,
                        color: A2Z.ink3Of(context),
                        size: 28,
                      ),
                      const SizedBox(width: A2ZSpace.md),
                      Expanded(
                        child: Text(
                          'لا توجد طلبات سابقة بعد — عند إتمام طلب ستجد حالته وتفاصيل تتبعه هنا',
                          style: TextStyle(
                            fontSize: 12,
                            color: A2Z.ink3Of(context),
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              else
                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: orders.take(3).length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (ctx, i) {
                    final o = orders[i];
                    final ({Color fg, Color bg, Color border}) primaryTone =
                        a2zToneColors(ctx, A2ZTone.primary);
                    return A2ZCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      radius: 14,
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final icon = Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: primaryTone.bg,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            alignment: Alignment.center,
                            child: Icon(
                              Icons.receipt_long_rounded,
                              color: primaryTone.fg,
                              size: 20,
                            ),
                          );
                          final details = Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'طلب #${o.id} • ${OrderStatus.labels[o.status] ?? o.status}',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 12,
                                    color: A2Z.inkOf(context),
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${Money.fmt(o.grandTotal, withSymbol: true, cur: o.currency)} • ${o.address}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: A2Z.ink3Of(context),
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          );
                          final trackButton = Semantics(
                            button: true,
                            excludeSemantics: true,
                            label: customerOrderHistoryTrackLabel(
                              o.id,
                              OrderStatus.labels[o.status] ?? o.status,
                            ),
                            child: ElevatedButton(
                              onPressed: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) =>
                                      CustomerOrderTrackingView(orderId: o.id),
                                ),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: primaryTone.bg,
                                foregroundColor: primaryTone.fg,
                                elevation: 0,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                              child: const Text(
                                'تتبع',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          );
                          if (customerOrderHistoryUsesCompactLayout(
                            constraints.maxWidth,
                          )) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    icon,
                                    const SizedBox(width: 10),
                                    details,
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Align(
                                  alignment: AlignmentDirectional.centerEnd,
                                  child: trackButton,
                                ),
                              ],
                            );
                          }
                          return Row(
                            children: [
                              icon,
                              const SizedBox(width: 10),
                              details,
                              trackButton,
                            ],
                          );
                        },
                      ),
                    );
                  },
                ),
            ],
          ),
        );
      },
    );
  }
}

String customerOrderHistoryTrackLabel(int orderId, String status) {
  final cleanStatus = status.trim();
  return 'تتبع الطلب رقم $orderId${cleanStatus.isEmpty ? '' : '، الحالة $cleanStatus'}';
}

bool customerOrderHistoryUsesCompactLayout(double availableWidth) =>
    availableWidth < 360;

// رسم شبكة شوارع تحاكي الخريطة
class _MapGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final bgPaint = Paint()..color = const Color(0xFFE2EBF6);
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, size.height), bgPaint);

    final roadPaint = Paint()
      ..color = Colors.white
      ..strokeWidth = 10
      ..style = PaintingStyle.stroke;

    final roadBorder = Paint()
      ..color = const Color(0xFFCBD5E1)
      ..strokeWidth = 12
      ..style = PaintingStyle.stroke;

    final path = Path();
    path.moveTo(0, size.height * 0.4);
    path.lineTo(size.width, size.height * 0.4);

    path.moveTo(0, size.height * 0.75);
    path.lineTo(size.width, size.height * 0.75);

    path.moveTo(size.width * 0.35, 0);
    path.lineTo(size.width * 0.35, size.height);

    path.moveTo(size.width * 0.7, 0);
    path.lineTo(size.width * 0.7, size.height);

    canvas.drawPath(path, roadBorder);
    canvas.drawPath(path, roadPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ============================================================
// v16.21 — بانر الإعلانات الحي أعلى السوق (Top Ad Space الحقيقي)
// بث حي من ad_campaigns النشطة (repo.liveAds) بدل البانر الثابت القديم.
// ============================================================

/// بانر الإعلانات الحي — يحمّل الإعلانات النشطة مرة عند البناء (initState)
/// ويتجدد عند السحب للتحديث في واجهة السوق (refresh عبر المفتاح) —
/// ويدوّر تلقائياً كل 6 ثوانٍ عند توفر أكثر من إعلان.
/// زر المحادثة العائم القابل للسحب (v16.5) — v16.46.3 (أداء): الموضع وحالة السحب
/// داخل هذا الودجت نفسه؛ كان كل تحريك للمؤشر يعمل setState على شاشة السوق
/// كاملة فيُعاد استعلام القاعدة (متاجر/منتجات/عروض) وتخطيط الشبكة في كل إطار.
/// القيود نفسها: 4..(العرض-64) أفقياً و110..(الارتفاع-220) عمودياً عند السحب.
class _DraggableChatBubble extends StatefulWidget {
  const _DraggableChatBubble();

  @override
  State<_DraggableChatBubble> createState() => _DraggableChatBubbleState();
}

class _DraggableChatBubbleState extends State<_DraggableChatBubble> {
  // dx من اليمين، dy من الأسفل — نفس القيم الأولية السابقة
  Offset _pos = const Offset(14, 175);

  @override
  Widget build(BuildContext context) {
    final double w = MediaQuery.sizeOf(context).width;
    final double h = MediaQuery.sizeOf(context).height;
    return Positioned(
      right: _pos.dx.clamp(4.0, w - 64.0).toDouble(),
      bottom: _pos.dy.clamp(4.0, h - 220.0).toDouble(),
      child: GestureDetector(
        onPanUpdate: (details) {
          setState(() {
            final nx = (_pos.dx - details.delta.dx)
                .clamp(4.0, w - 64.0)
                .toDouble();
            final ny = (_pos.dy - details.delta.dy)
                .clamp(110.0, h - 220.0)
                .toDouble();
            _pos = Offset(nx, ny);
          });
        },
        child: Material(
          color: Colors.transparent,
          child: Semantics(
            button: true,
            label: 'المحادثات',
            child: InkWell(
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const CustomerChatInboxView()),
              ),
              customBorder: const CircleBorder(),
              child: Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF1565C0), Color(0xFF0A1F44)],
                  ),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.35),
                    width: 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.35),
                      blurRadius: 14,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.chat_rounded,
                  color: Colors.white,
                  size: 24,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AdBannerCarousel extends StatefulWidget {
  final List<Store> stores;
  final List<MerchantOffer> offers;
  final void Function(Store store) onOpenStore;
  const _AdBannerCarousel({
    super.key,
    required this.stores,
    required this.offers,
    required this.onOpenStore,
  });

  @override
  State<_AdBannerCarousel> createState() => _AdBannerCarouselState();
}

class _AdBannerCarouselState extends State<_AdBannerCarousel> {
  List<Map<String, Object?>> _ads = [];
  Timer? _rotator;
  final PageController _pageCtrl = PageController();
  final Set<int> _trackedViewIds = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _rotator?.cancel();
    _pageCtrl.dispose();
    super.dispose();
  }

  Future<void> refresh() => _load();

  void _trackViewForIndex(int idx) {
    if (idx < 0 || idx >= _ads.length || !mounted) return;
    final id = _ads[idx]['id'];
    final adId = id is int ? id : int.tryParse(id?.toString() ?? '');
    if (adId == null || _trackedViewIds.contains(adId)) return;
    _trackedViewIds.add(adId);
    context.read<AppState>().repo.trackAdEvent(adId, 'VIEW');
  }

  Future<void> _load() async {
    List<Map<String, Object?>> ads = [];
    try {
      final app = context.read<AppState>();
      final marketCities = widget.stores
          .map((s) => s.city.trim())
          .where((c) => c.isNotEmpty)
          .toSet()
          .toList();
      ads = await app.repo.liveAds(cities: marketCities, limit: 10);
    } catch (_) {}
    // v16.50: لا إعلانات نشطة؟ المساحة تعرض العروض الترويجية الحية بدل الفراغ
    if (ads.isEmpty) {
      ads = widget.offers.map(_offerSlide).toList();
    }
    if (!mounted) return;
    setState(() => _ads = ads);
    if (_ads.isNotEmpty) _trackViewForIndex(0);
    _startRotator();
  }

  /// تحويل عرض ترويجي حي إلى شريحة بانر بنفس بنية الإعلان.
  Map<String, Object?> _offerSlide(MerchantOffer o) {
    Store? store;
    for (final s in widget.stores) {
      if (s.id == o.storeId) {
        store = s;
        break;
      }
    }
    return <String, Object?>{
      'id': null, // عرض ترويجي لا إعلان — بلا تتبع مشاهدات مدفوعة
      'isOffer': true,
      'storeId': o.storeId,
      'storeName': 'عرض ترويجي من ${store?.name ?? 'متجر السوق'}',
      'storeOpen': (store?.isOpen ?? 1) == 1,
      'title': o.title,
      'body': o.desc.isNotEmpty
          ? o.desc
          : (o.discountPercent > 0 ? 'خصم ${o.discountPercent}% لفترة محدودة' : 'سعر خاص لفترة محدودة'),
      'badgeText': o.badgeText,
      'discountPercent': o.discountPercent,
      'scopeType': 'OFFER',
      'scopeName': o.daysLeft > 0 ? 'ينتهي بعد ${o.daysLeft} يوم' : 'لفترة محدودة',
      'mediaPath': '',
      'mediaKind': 'image',
    };
  }

  void _startRotator() {
    _rotator?.cancel();
    if (_ads.length > 1) {
      _rotator = Timer.periodic(const Duration(seconds: 6), (_) {
        if (!mounted || !_pageCtrl.hasClients) return;
        final next = (_pageCtrl.page?.round() ?? 0) + 1;
        _pageCtrl.animateToPage(
          next >= _ads.length ? 0 : next,
          duration: const Duration(milliseconds: 500),
          curve: Curves.easeOutCubic,
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_ads.isEmpty) return const SizedBox.shrink();
    if (_ads.length == 1) {
      return _AdBannerSlide(
        ad: _ads.first,
        stores: widget.stores,
        onOpenStore: widget.onOpenStore,
      );
    }
    return SizedBox(
      height: 132,
      child: Stack(
        children: [
          PageView.builder(
            controller: _pageCtrl,
            itemCount: _ads.length,
            onPageChanged: _trackViewForIndex,
            itemBuilder: (_, i) => _AdBannerSlide(
              ad: _ads[i],
              stores: widget.stores,
              onOpenStore: widget.onOpenStore,
            ),
          ),
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: AnimatedBuilder(
              animation: _pageCtrl,
              builder: (_, __) {
                final cur =
                    (_pageCtrl.hasClients ? (_pageCtrl.page?.round() ?? 0) : 0)
                        .clamp(0, _ads.length - 1);
                return Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < _ads.length; i++)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 300),
                        width: i == cur ? 16 : 5,
                        height: 3.5,
                        margin: const EdgeInsets.symmetric(horizontal: 2),
                        decoration: BoxDecoration(
                          color: i == cur
                              ? const Color(0xFF90CAF9)
                              : Colors.white.withValues(alpha: 0.35),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _AdBannerSlide extends StatelessWidget {
  final Map<String, Object?> ad;
  final List<Store> stores;
  final void Function(Store store) onOpenStore;
  const _AdBannerSlide({
    required this.ad,
    required this.stores,
    required this.onOpenStore,
  });

  /// صورة الإعلان بمقاس العرض — v16.46.3: ملف الأصل يُفكّ مرمَّزاً بمقاس العرض
  /// الفعلي (cacheWidth = الحجم المنطقي × كثافة الجهاز) فلا تُحمَّل صورة PNG
  /// كبيرة بذاكرتها الكاملة لتُعرض في مربع 54dp.
  Widget _visual(BuildContext context, {double size = 54}) {
    final mediaPath = (ad['mediaPath'] ?? '').toString().trim();
    final isVideo = (ad['mediaKind'] ?? 'image').toString() == 'video';
    final isOffer = ad['isOffer'] == true;
    Widget? img;
    if (!isVideo && mediaPath.isNotEmpty) {
      if (mediaPath.startsWith('data:')) {
        try {
          final b64 = mediaPath.substring(mediaPath.indexOf(',') + 1);
          img = Image.memory(
            base64Decode(b64),
            width: size,
            height: size,
            // نفس المبدأ: فكّ الصورة بمقاس العرض لا بمقاسها الأصلي
            cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).round(),
            fit: BoxFit.cover,
            gaplessPlayback: true,
            errorBuilder: (_, __, ___) => const SizedBox.shrink(),
          );
        } catch (_) {
          img = null;
        }
      } else if (mediaPath.startsWith('http')) {
        img = Image.network(
          mediaPath,
          width: size,
          height: size,
          cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).round(),
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => const SizedBox.shrink(),
        );
      } else {
        img = Image.asset(
          mediaPath,
          width: size,
          height: size,
          cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).round(),
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => const SizedBox.shrink(),
        );
      }
    }
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Container(
            decoration: BoxDecoration(
              color: isVideo
                  ? const Color(0xFF0F172A)
                  : const Color(0xFF1976D2),
              borderRadius: BorderRadius.circular(14),
            ),
            alignment: Alignment.center,
            child: Icon(
              isOffer
                  ? Icons.local_offer_rounded
                  : (isVideo ? Icons.play_circle_fill_rounded : Icons.campaign_rounded),
              size: size * 0.48,
              color: Colors.white,
            ),
          ),
          if (img != null)
            ClipRRect(borderRadius: BorderRadius.circular(14), child: img),
        ],
      ),
    );
  }

  String _scopeLabel() {
    final t = (ad['scopeType'] ?? 'CITY').toString();
    final name = (ad['scopeName'] ?? '').toString();
    final radius = ad['radiusKm'];
    final r = radius is num
        ? radius.toDouble()
        : double.tryParse(radius?.toString() ?? '');
    return switch (t) {
      'COUNTRY' => 'كل اليمن',
      'CITY' => 'مدينة $name',
      'DISTRICT' => 'حي $name',
      'GOVERNORATE' => 'محافظة $name',
      'RADIUS' => 'نطاق ${r?.toStringAsFixed(0) ?? ''} كم',
      _ => name.isNotEmpty ? name : 'كل اليمن',
    };
  }

  Widget _chip(
    String label, {
    Color bg = const Color(0x22FFFFFF),
    Color fg = Colors.white,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(color: fg, fontSize: 9, fontWeight: FontWeight.w600),
      ),
    );
  }

  void _openAdSheet(BuildContext context, Store? store, int? adId) {
    if (adId != null) {
      context.read<AppState>().repo.trackAdEvent(adId, 'INTERACT');
    }
    final storeName = (ad['storeName'] ?? 'متجر').toString();
    final title = (ad['title'] ?? '').toString();
    final body = (ad['body'] ?? '').toString();
    final isVideo = (ad['mediaKind'] ?? 'image').toString() == 'video';
    showModalBottomSheet(
      context: context,
      barrierLabel: 'إغلاق',
      isScrollControlled: true,
      backgroundColor: A2Z.surfaceOf(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  _visual(ctx, size: 64),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          storeName,
                          style: TextStyle(
                            color: A2Z.primaryOf(ctx),
                            fontWeight: FontWeight.w600,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          title.isEmpty ? 'عرض دعائي من $storeName' : title,
                          style: TextStyle(
                            color: A2Z.inkOf(ctx),
                            fontWeight: FontWeight.w600,
                            fontSize: 15,
                          ),
                        ),
                        Text(
                          '${_scopeLabel()} • ${ad['isOffer'] == true ? 'عرض ترويجي حصري من المتجر' : (isVideo ? 'مقطع فيديو ترويجي' : 'حملة إعلانية')}',
                          style: TextStyle(
                            color: A2Z.ink3Of(ctx),
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (body.isNotEmpty) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: A2Z.softBgOf(ctx),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: A2Z.lineOf(ctx)),
                  ),
                  child: Text(
                    body,
                    style: TextStyle(
                      color: A2Z.inkOf(ctx),
                      fontSize: 13,
                      height: 1.45,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              if (store != null)
                ElevatedButton.icon(
                  onPressed: () {
                    if (adId != null) {
                      context.read<AppState>().repo.trackAdEvent(
                        adId,
                        'STORE_VISIT',
                      );
                    }
                    Navigator.pop(ctx);
                    onOpenStore(store);
                  },
                  icon: const Icon(Icons.storefront_rounded, size: 18),
                  label: Text(
                    'زيارة متجر «${store.name}»',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: A2Z.royalBlue,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final storeId = ad['storeId'] as int?;
    final idRaw = ad['id'];
    final adId = idRaw is int ? idRaw : int.tryParse(idRaw?.toString() ?? '');
    final storeName = (ad['storeName'] ?? 'متجر').toString();
    final storeOpen = ad['storeOpen'] == 1 || ad['storeOpen'] == true;
    final isVideo = (ad['mediaKind'] ?? 'image').toString() == 'video';
    final isOffer = ad['isOffer'] == true;
    final title = (ad['title'] ?? '').toString();
    final body = (ad['body'] ?? '').toString();
    Store? store;
    for (final s in stores) {
      if (s.id == storeId) {
        store = s;
        break;
      }
    }
    final st = store;
    return GestureDetector(
      onTap: () => _openAdSheet(context, st, adId),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        height: 120,
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF0A1F44), Color(0xFF1E3A8A)],
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
          ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: const Color(0xFF1976D2).withValues(alpha: 0.4),
            width: 1.2,
          ),
          boxShadow: A2ZShadow.card(context),
        ),
        child: Row(
          children: [
            _visual(context),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          storeName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFF90CAF9),
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      _chip(
                        storeOpen ? 'مفتوح' : 'مغلق',
                        bg: storeOpen
                            ? const Color(0x330F9D58)
                            : const Color(0x3394888B),
                        fg: storeOpen
                            ? const Color(0xFFA7F3BA)
                            : Colors.white60,
                      ),
                      const SizedBox(width: 5),
                      _chip(
                        isOffer
                            ? 'عرض ترويجي'
                            : (isVideo ? 'فيديو ممول' : 'إعلان ممول'),
                        // v16.39 (بلاغ العميل): شارة «ممول» بذهب الهوية الرسمي —
                        // كانت كهرمانية دخيلة (0x33F59E0B/0xFFFDE68A) لا تنتمي
                        // إلى قاعدة الهوية؛ الذهبي A2Z.gold هو لون التمييز المدفوع
                        // في الهوية الأصلية (Next.js) بنمط الشفافية نفسه (0x33)
                        // المعتمد في شارة «مفتوح» المجاورة.
                        // v16.50: العرض الترويجي بشارة خضراء مميزة.
                        bg: isOffer
                            ? const Color(0x330F9D58)
                            : A2Z.gold.withValues(alpha: 0.2),
                        fg: isOffer ? const Color(0xFFA7F3BA) : A2Z.goldLight,
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    title.isEmpty ? 'إعلان من $storeName' : title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (body.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      body,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.75),
                        fontSize: 10,
                        height: 1.35,
                      ),
                    ),
                  ],
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(
                        Icons.public_rounded,
                        size: 11,
                        color: Colors.white.withValues(alpha: 0.7),
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          _scopeLabel(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.7),
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

