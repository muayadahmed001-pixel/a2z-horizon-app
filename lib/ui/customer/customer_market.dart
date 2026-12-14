// ============================================================
// A2Z HORIZON — السوق التجاري بتجربة عالمية (MarketTab 1:1 Parity)
// مطابقة كاملة 1:1 لـ client-market.tsx في Next.js
// شريط علوي ذهبي • تصنيفات كبرى • شبكة منتجات بصور حقيقية • متاجر السوق • طلباتي • استفساراتي • فلترة ذكية
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
// v16.21: بانر إعلانات السوق الحي — Timer للتدوير التلقائي وbase64 لصور الإعلان
import 'dart:async';
import 'dart:convert';
import '../../core/constants.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/media_helpers.dart';
import '../common/premium.dart';
import '../common/widgets.dart';
import 'customer_checkout_view.dart';
import 'customer_order_tracking_view.dart';
import 'customer_store_details_view.dart';
import 'customer_self_shopping_scanner_dialog.dart';
import 'customer_wallet_pages.dart';
import 'customer_direct_chat_view.dart';
// v16.9.3 (REQ العميل): صفحة المفضلة المستقلة — دخول من شريط السوق ومن قسم المفضلة
import 'customer_favorites_page.dart';

class MarketScreen extends StatefulWidget {
  // v16.9.11: حُذف onGoToPage مع مؤشر النقاط — التنقل بين الواجهات الثلاث
  // بالسحب يمين/يسار مباشرة (REQ العميل) وشريط كل واجهة خاص به موحد التصميم
  const MarketScreen({super.key});

  @override
  State<MarketScreen> createState() => _MarketScreenState();
}

class _MarketScreenState extends State<MarketScreen> {
  // Navigation views: 'browse' | 'orders' | 'inquiries'
  String _view = 'browse';

  // Filters & State
  String _searchQ = '';
  final TextEditingController _searchCtrl = TextEditingController();
  String _storeCat = 'الكل';
  String _productCat = 'الكل';
  String _mainServiceCat = 'الكل'; // 'الكل' | 'محلات ومنتجات' | 'مهن وأعمال' | 'مزوّدو الخدمات والتكاملات' (Rule 5 Image 1)
  String _subServiceCat = 'الكل';
  bool _deliveryOnly = false;
  bool _merchantDeliveryOnly = false; // خدمات وتوصيل التاجر (Rule 2)
  bool _platformDeliveryOnly = false; // خدمات وتوصيل المنصة (Rule 2)
  bool _offersOnly = false;           // العروض (Rule 2)
  bool _isMapView = false;            // العرض الشبكي مقابل الخريطة (Rule 6)
  bool _favOnly = false;
  String _sortMode = 'newest';        // 'newest' | 'price-asc' | 'price-desc'

  // Customization filters (Rule 5)
  String _selectedCountry = 'الكل';   // الدولة (اليمن, السعودية)
  String _selectedRegion = 'الكل';    // المنطقة / المحافظة (صنعاء, عدن, تعز, حضرموت, إب, الحديدة)
  bool _verifiedStoreOnly = false;    // المتجر الموثق
  bool _topRatedOnly = false;         // الأعلى تقييماً (rating >= 4.5)
  bool _nearYouOnly = false;          // بالقرب منك
  String _merchantCurrency = 'الكل';  // سياق عملة بيع التاجر (YER, SAR, USD)

  // Active search location for Market (without altering saved delivery address - Rule 4)
  String _activeSearchLocation = 'صنعاء، اليمن';

  final Set<int> _favorites = {};
  int? _addedFlashId;

  // v16.21: مفتاح بانر الإعلانات الحي — يجدد إعلاناته عند السحب للتحديث
  final GlobalKey<_AdBannerCarouselState> _adBannerKey = GlobalKey<_AdBannerCarouselState>();

  // v16.5: موقع زر المحادثة المباشرة العائم (dx من اليمين، dy من الأسفل) — قابل للسحب بأي اتجاه
  Offset _chatPos = const Offset(14, 200);

  // 6 Major Categories matching Next.js STORE_CATS
  static const List<Map<String, dynamic>> _categories = [
    {'key': 'الكل', 'label': 'الكل', 'icon': Icons.public_rounded},
    {'key': 'مطاعم', 'label': 'مطاعم', 'icon': Icons.restaurant_rounded},
    {'key': 'صيدليات', 'label': 'صيدليات', 'icon': Icons.local_pharmacy_rounded},
    {'key': 'سوبرماركت', 'label': 'سوبرماركت', 'icon': Icons.shopping_cart_rounded},
    {'key': 'منتجات منزلية', 'label': 'منتجات منزلية', 'icon': Icons.home_rounded},
    {'key': 'محطات وقود', 'label': 'محطات وقود', 'icon': Icons.local_gas_station_rounded},
    {'key': 'خدمات وتجهيزات', 'label': 'خدمات', 'icon': Icons.menu_book_rounded},
  ];

  // الخدمات والأنشطة الكبرى الثلاث للمنصة (تعديلات زياد - صورة 1)
  static const Map<String, ({String emoji, String iconLabel, List<String> subs})> _platformMainServices = {
    'محلات ومنتجات': (
      emoji: '🏬',
      iconLabel: 'محلات ومنتجات',
      subs: ['الكل', 'مطاعم وكافيهات', 'سوبرماركت وبقالة', 'صيدليات ومستلزمات', 'ملابس وأزياء', 'أجهزة ومنتجات منزلية', 'حلويات ومخبوزات'],
    ),
    'مهن وأعمال': (
      emoji: '🛠️',
      iconLabel: 'مهن وأعمال',
      subs: ['الكل', 'صيانة ومقاولات', 'ورش وصيانة سيارات', 'فنيون ومهنيون', 'استشارات وتصميم', 'توصيل وخدمات لوجستية'],
    ),
    'مزوّدو الخدمات والتكاملات': (
      emoji: '🌐',
      iconLabel: 'مزوّدو الخدمات والتكاملات',
      subs: ['الكل', 'استضافات وسيرفرات', 'بوابات دفع إلكترونية', 'خدمات رسائل SMS وAPI', 'حلول برمجية وسحابية'],
    ),
  };

  @override
  void initState() {
    super.initState();
    _loadFavorites();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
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
    try {
      // v16.18: التخزين في قاعدة البيانات لكل مستخدم — يعمل عبر الجهاز نفسه دائماً
      // إصلاح تدقيق: نكتب القاعدة أولاً ثم نُحدّث القلب والرسالة من النتيجة الفعلية
      final added = await app.repo.toggleFavorite(userId: app.me!.id, kind: 'PRODUCT', refId: productId);
      if (!mounted) return;
      setState(() {
        if (added) {
          _favorites.add(productId);
        } else {
          _favorites.remove(productId);
        }
      });
      if (added) {
        A2ZToast.success(context, 'أُضيف إلى مفضلتك ♥');
      } else {
        A2ZToast.info(context, 'تمت الإزالة من المفضلة');
      }
    } catch (_) {
      if (!mounted) return;
      A2ZToast.error(context, 'تعذر حفظ المفضلة — حاول مرة أخرى');
      await _loadFavorites();
    }
  }

  Future<void> _quickAdd(Product p, AppState app) async {
    if (app.me == null) {
      A2ZToast.error(context, 'يرجى تسجيل الدخول أولاً لإضافة منتجات إلى السلة');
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
        A2ZToast.info(context, 'اختر ${p.variantsJson.trim().isNotEmpty ? 'اللون و' : ''}المقاس أولاً ثم أضف للسلة');
        _openStoreDetails(store);
      } catch (_) {
        if (mounted) A2ZToast.info(context, '«${p.name}» — المتجر غير متاح حالياً');
      }
      return;
    }
    try {
      await app.orders.addToCart(app.me!.id, p.id, 1);
      if (!mounted) return; // إصلاح تدقيق A11: حماية بعد فجوة async قبل استخدام context/setState
      setState(() => _addedFlashId = p.id);
      A2ZToast.success(context, 'أُضيف «${p.name}» إلى السلة بنجاح ✓');
      app.bump();
      Future.delayed(const Duration(milliseconds: 1400), () {
        if (mounted && _addedFlashId == p.id) {
          setState(() => _addedFlashId = null);
        }
      });
    } catch (e) {
      // لا تُعرض رسالة الخطأ الخام للمستخدم — عربية ودقيقة بدلاً منها
      A2ZToast.error(context, 'تعذر إضافة «${p.name}» إلى السلة — حاول مرة أخرى');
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

              // v16.5 (REQ العميل): المحادثة المباشرة عائمة مثل السلة —
              // قابلة للسحب في أي اتجاه
              Positioned(
                right: _chatPos.dx.clamp(4.0, MediaQuery.sizeOf(context).width - 64.0).toDouble(),
                bottom: _chatPos.dy.clamp(4.0, MediaQuery.sizeOf(context).height - 220.0).toDouble(),
                child: _buildDraggableChat(app),
              ),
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
          return ErrorRetryCard(label: 'تعذر تحميل السوق', onRetry: () => context.read<AppState>().bump());
        }
        final stores = (snap.data?[0] as List<Store>?) ?? [];
        final allProducts = (snap.data?[1] as List<Product>?) ?? [];
        final offers = (snap.data?[2] as List<MerchantOffer>?) ?? [];
        final offerStoreIds = offers.map((o) => o.storeId).toSet();
        final offerProductIds = offers.where((o) => o.productId != null).map((o) => o.productId!).toSet();
        // فهرس المتاجر بالمعرّف — بديل آمن لـ firstWhere/orElse: stores.first الذي ينهار عند فراغ القائمة
        final storeById = {for (final s in stores) s.id: s};

        // تصفية المتاجر حسب فلاتر Part 5 (Rules 2, 4, 5)
        var filteredStores = stores.where((s) {
          // v16.13 (طلب العميل 8/12): المتاجر المغلقة لا تظهر للزبائن أبداً —
          // مغلقة مؤقتاً أو خارج أوقات الدوام = مخفية من السوق والبحث
          if (!s.active || !s.openByHours) {
            return false;
          }
          if (_storeCat != 'الكل' && s.category != _storeCat && !s.category.contains(_storeCat)) {
            return false;
          }
          // العروض فقط: تُبقى المتاجر التي لديها عرض نشط
          if (_offersOnly && !offerStoreIds.contains(s.id)) return false;
          if (_deliveryOnly && s.minFreeDelivery == 0) return false;
          if (_merchantDeliveryOnly && s.minFreeDelivery > 0) return false;
          if (_platformDeliveryOnly && s.minFreeDelivery == 0) return false;
          if (_verifiedStoreOnly && s.status != 'ACTIVE') return false;
          if (_topRatedOnly && s.rating < 4.5) return false;
          if (_merchantCurrency != 'الكل' && s.currency != _merchantCurrency) return false;
          if (_selectedRegion != 'الكل' && s.city != _selectedRegion) return false;
          if (_searchQ.isNotEmpty && !s.name.contains(_searchQ) && !s.category.contains(_searchQ)) {
            return false;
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
          if (!filteredStoreIds.contains(p.storeId) &&
              (_selectedRegion != 'الكل' || _verifiedStoreOnly || _merchantDeliveryOnly || _platformDeliveryOnly || _merchantCurrency != 'الكل')) {
            return false;
          }
          // بحث
          if (_searchQ.isNotEmpty) {
            final q = _searchQ.trim();
            final matchName = p.name.contains(q);
            final matchDesc = p.desc.contains(q);
            final matchCat = p.category.contains(q);
            final matchBarcode = p.barcode.contains(q);
            if (!matchName && !matchDesc && !matchCat && !matchBarcode) return false;
          }
          // فئة المتجر
          if (_storeCat != 'الكل') {
            final st = storeById[p.storeId];
            if (st == null || (st.category != _storeCat && !(st.category.contains(_storeCat)))) {
              return false;
            }
          }
          // العروض الحصرية فقط: متجر المنتج أو المنتج نفسه لديه عرض نشط
          if (_offersOnly && !offerStoreIds.contains(p.storeId) && !offerProductIds.contains(p.id)) {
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
            final combined = '${p.category} ${p.name} $stCategory $stName'.toLowerCase();
            if (_mainServiceCat == 'محلات ومنتجات') {
              final isStoreProd = combined.contains('مطعم') || combined.contains('وجب') ||
                  combined.contains('سوبرماركت') || combined.contains('غذائ') ||
                  combined.contains('صيدلي') || combined.contains('دواء') ||
                  combined.contains('ملابس') || combined.contains('أزياء') ||
                  combined.contains('أجهزة') || combined.contains('منزل') ||
                  stCategory.contains('مطاعم') || stCategory.contains('صيدليات') || stCategory.contains('سوبرماركت');
              if (!isStoreProd && !combined.contains('منتج')) return false;
            } else if (_mainServiceCat == 'مهن وأعمال') {
              final isService = combined.contains('خدم') || combined.contains('مهن') ||
                  combined.contains('صيان') || combined.contains('ورش') ||
                  combined.contains('فني') || combined.contains('تجهيز') ||
                  stCategory.contains('خدمات');
              if (!isService) return false;
            } else if (_mainServiceCat == 'مزوّدو الخدمات والتكاملات') {
              final isProvider = combined.contains('استضاف') || combined.contains('سيرفر') ||
                  combined.contains('دفع') || combined.contains('sms') ||
                  combined.contains('api') || combined.contains('سحاب') ||
                  combined.contains('تكامل') || combined.contains('برمج');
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
          // التوصيل المجاني فقط
          if (_deliveryOnly) {
            final st = storeById[p.storeId];
            if (st == null || st.minFreeDelivery == 0) return false;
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
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
            children: [
              // 1. الشريط العلوي الذهبي الفاخر (الأدوات الست بالترتيب الدقيق Rule 2)
              _buildTopGoldBar(app, me, stores),
              const SizedBox(height: 12),

              // 2. مساحة إعلانية أعلى السوق (Rule 1)
              // v16.21: بث حي من حملات الإعلانات النشطة (repo.liveAds) بدل البانر الثابت
              _AdBannerCarousel(key: _adBannerKey, stores: stores, onOpenStore: _openStoreDetails),

              // 3. شريط البحث الذكي مع كاميرا وموقع (Rule 3 & 4)
              _buildSearchBar(),
              const SizedBox(height: 12),

              // v16.5: زرا العرض الشبكي/الخريطة انتقلجا إلى نهاية شريط البحث

              // 4. عروض السوق الترويجية الحية (تظل بموضعها العلوي الثاني Rule 7)
              _buildActiveOffersBanner(stores, offers),

              // 5. العنوان الرئيسي الديناميكي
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
                if (snap.connectionState == ConnectionState.waiting && allProducts.isEmpty)
                  const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()))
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
                              : (_favOnly ? Icons.favorite_border_rounded : Icons.search_rounded),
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
                          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: A2Z.inkOf(context)),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _offersOnly
                              ? 'أوقف فلتر «العروض» من الشريط العلوي لتصفح كل المنتجات'
                              : _favOnly
                                  ? 'انقر على رمز القلب ♥ بجانب أي منتج لحفظه هنا'
                                  : 'جرّب تعديل كلمة البحث أو اختيار فئة أخرى',
                          style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context)),
                        ),
                      ],
                    ),
                  )
                else
                  _buildProductsGrid(filteredProducts, stores, app),

                const SizedBox(height: 24),
                _buildStoresSection(filteredStores),
              ],

              const SizedBox(height: 28),

              // ============ 7. عناصر السوق السفلية بالترتيب الدقيق (Rule 7) ============
              // 1) الفئات (مطاعم، بقالات، سوبرماركت...)
              _buildCategoryCards(stores),
              const SizedBox(height: 22),

              // 2) الهدايا والقسائم
              _buildGiftsAndCouponsSection(app),

              // 3) المفضلة
              _buildFavoritesSection(allProducts, stores, app),

              // 4) سجل التسوق والطلبات السابقة
              _buildShoppingHistorySection(app, me),
            ],
          ),
        );
      },
    );
  }

  // ============================================================
  // 2.5 كروت العروض الترويجية الحية في السوق (Rule 6)
  // ============================================================
  // العروض تُستلم من نفس تحميل السوق (واجهة التصفح) بدل طلب ثانٍ — ليتطابق الفلتر مع الشريط
  Widget _buildActiveOffersBanner(List<Store> stores, List<MerchantOffer> offers) {
    if (offers.isEmpty) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0xFF1E3A8A), Color(0xFF1D4ED8)]),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.local_offer, size: 14, color: A2Z.goldLight),
                    SizedBox(width: 4),
                    Text('عروض حصرية', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 11)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Text(
                'أقوى العروض والتخفيضات من شركاء A2Z',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12, color: A2Z.ink2),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 125,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              itemCount: offers.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (ctx, i) {
                final off = offers[i];
                final store = stores.where((s) => s.id == off.storeId).firstOrNull;
                return InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () {
                    if (store != null) {
                      Navigator.push(context, MaterialPageRoute(builder: (_) => CustomerStoreDetailsView(store: store)));
                    }
                  },
                  child: Container(
                    width: 250,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFFEFF6FF), Colors.white],
                        begin: Alignment.topRight,
                        end: Alignment.bottomLeft,
                      ),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFBFDBFE), width: 1.2),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.blue.withValues(alpha: 0.05),
                          blurRadius: 8,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFEF2F2),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: const Color(0xFFFECACA)),
                              ),
                              child: Text(
                                off.badgeText.isNotEmpty ? off.badgeText : 'عرض خاص',
                                style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: Color(0xFFDC2626)),
                              ),
                            ),
                            if (store != null)
                              Row(
                                children: [
                                  const Icon(Icons.storefront, size: 12, color: A2Z.royalBlue),
                                  const SizedBox(width: 3),
                                  Text(
                                    store.name,
                                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: A2Z.royalBlue),
                                  ),
                                ],
                              ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          off.title,
                          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.inkOf(context)),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (off.desc.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            off.desc,
                            style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context)),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                        const Spacer(),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            if (off.discountPercent > 0)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(color: const Color(0xFFDCFCE7), borderRadius: BorderRadius.circular(6)),
                                child: Text('خصم ${off.discountPercent}%', style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900, color: Color(0xFF166534))),
                              )
                            else if (off.offerPrice != null && off.offerPrice! > 0)
                              Text('السعر: ${Money.fmt(off.offerPrice!, withSymbol: true, cur: store?.currency ?? 'YER')}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Color(0xFF2563EB)))
                            else
                              const SizedBox.shrink(),
                            const Text('تسوق الآن ←', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: A2Z.royalBlue)),
                          ],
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
  // 1. الشريط العلوي الذهبي الملكي (Top Gold Bar)
  // ============================================================
  // ============================================================
  // 1. الشريط العلوي الذهبي الملكي (Top Tools Bar — Rule 2: الأدوات الست بالترتيب)
  // ============================================================
  Widget _buildTopGoldBar(AppState app, User? me, List<Store> stores) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFF0A1F44), // Midnight Royal Navy
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFF1976D2).withValues(alpha: 0.5), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.18),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        child: Row(
          children: [
            // 1) التسوق الذاتي (Rule 2 #1)
            GestureDetector(
              onTap: () => _openSelfShoppingSheet(app, stores),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFF1976D2).withValues(alpha: 0.25),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFF60A5FA)),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.qr_code_scanner_rounded, size: 14, color: Color(0xFF90CAF9)),
                    SizedBox(width: 5),
                    Text('التسوق الذاتي', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w900)),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 6),
            _vDivider(),
            const SizedBox(width: 6),

            // 2) العروض (Rule 2 #2)
            GestureDetector(
              onTap: () {
                setState(() => _offersOnly = !_offersOnly);
                A2ZToast.info(context, _offersOnly ? 'عرض المنتجات والمتاجر ذات العروض الحصرية' : 'عرض كافة المنتجات');
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: _offersOnly ? const Color(0xFF1976D2) : Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Icon(Icons.local_offer_rounded, size: 14, color: _offersOnly ? Colors.white : const Color(0xFF90CAF9)),
                    const SizedBox(width: 4),
                    Text(
                      'العروض',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 6),
            _vDivider(),
            const SizedBox(width: 6),

            // 3) خدمات وتوصيل التاجر (Rule 2 #3)
            GestureDetector(
              onTap: () {
                setState(() {
                  _merchantDeliveryOnly = !_merchantDeliveryOnly;
                  if (_merchantDeliveryOnly) _platformDeliveryOnly = false;
                });
                A2ZToast.info(context, _merchantDeliveryOnly ? 'تصفية: توصيل التاجر المباشر 🏪' : 'إلغاء تصفية توصيل التاجر');
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: _merchantDeliveryOnly ? const Color(0xFF1976D2) : Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Icon(Icons.storefront_rounded, size: 14, color: _merchantDeliveryOnly ? Colors.white : const Color(0xFF90CAF9)),
                    const SizedBox(width: 4),
                    Text(
                      'توصيل التاجر',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 6),
            _vDivider(),
            const SizedBox(width: 6),

            // 4) خدمات وتوصيل المنصة (Rule 2 #4)
            GestureDetector(
              onTap: () {
                setState(() {
                  _platformDeliveryOnly = !_platformDeliveryOnly;
                  if (_platformDeliveryOnly) _merchantDeliveryOnly = false;
                });
                A2ZToast.info(context, _platformDeliveryOnly ? 'تصفية: أسطول وتوصيل المنصة 🛵' : 'إلغاء تصفية توصيل المنصة');
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: _platformDeliveryOnly ? const Color(0xFF1976D2) : Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Icon(Icons.delivery_dining_rounded, size: 14, color: _platformDeliveryOnly ? Colors.white : const Color(0xFF90CAF9)),
                    const SizedBox(width: 4),
                    Text(
                      'توصيل المنصة',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 6),
            _vDivider(),
            const SizedBox(width: 6),

            // 5) العملة (Rule 2 #5)
            GestureDetector(
              onTap: () => _openRatesSheet(app),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFF60A5FA).withValues(alpha: 0.4)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.currency_exchange_rounded, size: 13, color: Color(0xFF90CAF9)),
                    const SizedBox(width: 5),
                    Text(
                      app.activePocketCurrency == 'YER' ? 'YER-N' : app.activePocketCurrency,
                      style: const TextStyle(color: Color(0xFF90CAF9), fontWeight: FontWeight.w900, fontSize: 11, fontFamily: 'A2Z'),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 6),
            _vDivider(),
            const SizedBox(width: 6),

            // 6) تخصيص البحث (Rule 2 #6)
            GestureDetector(
              onTap: () => _openFilterSheet(app),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: (_productCat != 'الكل' || _selectedRegion != 'الكل' || _verifiedStoreOnly || _topRatedOnly || _nearYouOnly)
                      ? const Color(0xFF1976D2)
                      : Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFF60A5FA).withValues(alpha: 0.5)),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.tune_rounded,
                      size: 14,
                      color: Colors.white,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'تخصيص البحث',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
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
  Widget _viewModeMiniBtn({required IconData icon, required bool active, required VoidCallback onTap, required String tooltip}) {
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
            border: Border.all(color: active ? A2Z.royalBlue : A2Z.lineOf(context)),
          ),
          alignment: Alignment.center,
          child: Icon(icon, size: 17, color: active ? Colors.white : A2Z.ink3Of(context)),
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
        const PremiumNavDestination(
          icon: Icons.category_outlined,
          activeIcon: Icons.category_rounded,
          label: 'الفئات',
        ),
      ],
      actions: [
        () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CustomerCheckoutView())),
        () => setState(() => _view = 'orders'),
        // v16.9.3 (REQ العميل): صفحة المفضلة — دخول مباشر من شريط السوق
        () async {
          await Navigator.push(context, MaterialPageRoute(builder: (_) => const CustomerFavoritesPage()));
          if (mounted) await _loadFavorites();
        },
        () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RewardsPage())),
        () => _openCategoriesSheet(),
      ],
    );
  }

  // v16.5: ورقة فئات المتاجر — تصفية فورية بضغطة واحدة
  void _openCategoriesSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF0A1F44),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('فئات المتاجر', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16)),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _categories.map((c) {
                  final sel = _storeCat == c['key'];
                  return GestureDetector(
                    onTap: () {
                      Navigator.pop(ctx);
                      setState(() => _storeCat = c['key'] as String);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: sel ? const Color(0xFF1976D2) : Colors.white.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: sel ? const Color(0xFF1976D2) : Colors.white24),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(c['icon'] as IconData, size: 14, color: Colors.white),
                          const SizedBox(width: 6),
                          Text('${c['label']}', style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w800)),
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

  // ============================================================
  // v16.5 (REQ العميل): العروض على شكل أقسام — قسم لكل متجر عند تفعيل
  // فلتر «العروض» فقط، بدل الخلط بينها وبين شبكة المنتجات
  // ============================================================
  Widget _buildOffersSectionsView(List<Store> stores, List<MerchantOffer> offers, AppState app) {
    if (offers.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(32),
        decoration: BoxDecoration(
          color: A2Z.surfaceOf(context),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: A2Z.lineOf(context)),
        ),
        child: Column(
          children: [
            const Icon(Icons.local_offer_rounded, size: 40, color: A2Z.ink3),
            const SizedBox(height: 12),
            Text('لا توجد عروض نشطة حالياً', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: A2Z.inkOf(context))),
            const SizedBox(height: 4),
            Text('أوقف فلتر «العروض» من الشريط العلوي لتصفح كل المنتجات', style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context))),
          ],
        ),
      );
    }
    final byStore = <int, List<MerchantOffer>>{};
    for (final o in offers) {
      (byStore[o.storeId] ??= []).add(o);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final entry in byStore.entries)
          Builder(builder: (ctx) {
            final store = stores.where((s) => s.id == entry.key).firstOrNull;
            return Container(
              margin: const EdgeInsets.only(bottom: 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0A1F44),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFF1976D2).withValues(alpha: 0.5)),
                        ),
                        child: Row(
                          children: [
                            Icon(SectionHead.iconForEmoji(store?.emoji ?? '🏪'), size: 14, color: const Color(0xFF90CAF9)),
                            const SizedBox(width: 6),
                            Flexible(child: Text(store?.name ?? 'متجر A2Z', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13), maxLines: 1, overflow: TextOverflow.ellipsis)),
                            const SizedBox(width: 8),
                            const Icon(Icons.star_rounded, size: 14, color: Color(0xFFF59E0B)),
                            Text('${store?.rating ?? 4.5}', style: const TextStyle(color: Color(0xFFF59E0B), fontWeight: FontWeight.w900, fontSize: 11)),
                          ],
                        ),
                      ),
                      const Spacer(),
                      if (store != null)
                        TextButton(
                          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => CustomerStoreDetailsView(store: store))),
                          child: const Text('دخول المتجر ←', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 11.5)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ...entry.value.map((off) => Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: A2Z.surfaceOf(context),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFFBFDBFE), width: 1.1),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFEF2F2),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: const Color(0xFFFECACA)),
                              ),
                              child: Text(
                                off.badgeText.isNotEmpty ? off.badgeText : (off.discountPercent > 0 ? 'خصم ${off.discountPercent}%' : 'عرض خاص'),
                                style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900, color: Color(0xFFDC2626)),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(off.title, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.inkOf(context)), maxLines: 1, overflow: TextOverflow.ellipsis),
                                  if (off.desc.isNotEmpty)
                                    Text(off.desc, style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context)), maxLines: 1, overflow: TextOverflow.ellipsis),
                                ],
                              ),
                            ),
                            const Icon(Icons.chevron_left_rounded, size: 20, color: A2Z.ink3),
                          ],
                        ),
                      )),
                ],
              ),
            );
          }),
      ],
    );
  }

  // ============================================================
  // v16.5 (REQ العميل): زر المحادثة المباشرة العائم — مثل السلة عائماً
  // ويمكن تحريكه في أي اتجاه بالسحب
  // ============================================================
  Widget _buildDraggableChat(AppState app) {
    return GestureDetector(
      onPanUpdate: (details) {
        setState(() {
          final w = MediaQuery.sizeOf(context).width;
          final h = MediaQuery.sizeOf(context).height;
          final nx = (_chatPos.dx - details.delta.dx).clamp(4.0, w - 64.0).toDouble();
          final ny = (_chatPos.dy - details.delta.dy).clamp(4.0, h - 220.0).toDouble();
          _chatPos = Offset(nx, ny);
        });
      },
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CustomerDirectChatView())),
          customBorder: const CircleBorder(),
          child: Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [Color(0xFF1565C0), Color(0xFF0A1F44)]),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white.withValues(alpha: 0.35), width: 1.5),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.35), blurRadius: 14, offset: const Offset(0, 5))],
            ),
            child: const Icon(Icons.chat_rounded, color: Colors.white, size: 24),
          ),
        ),
      ),
    );
  }

  Widget _vDivider() => Container(width: 1, height: 16, color: Colors.white.withValues(alpha: 0.2));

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
            icon: const Icon(Icons.camera_alt_rounded, size: 20, color: A2Z.primary),
            tooltip: 'البحث عن منتج بالكاميرا والباركود',
          ),
          Expanded(
            child: TextField(
              controller: _searchCtrl,
              onChanged: (v) => setState(() => _searchQ = v.trim()),
              decoration: InputDecoration(
                hintText: 'ابحث في السوق عن وجبة أو منتج أو متجر…',
                hintStyle: TextStyle(fontSize: 12.5, color: A2Z.ink3Of(context)),
                border: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.symmetric(vertical: 12),
              ),
              style: TextStyle(color: A2Z.inkOf(context), fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
          if (_searchQ.isNotEmpty)
            IconButton(
              tooltip: 'مسح البحث',
              icon: Icon(Icons.close_rounded, size: 18, color: A2Z.ink3Of(context)),
              onPressed: () {
                _searchCtrl.clear();
                setState(() => _searchQ = '');
              },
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
            fontWeight: FontWeight.w900,
            color: A2Z.inkOf(context),
            letterSpacing: -0.3,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          _storeCat == 'الكل'
              ? '$productsCount منتجاً من $storesCount متاجر موثقة — ${_deliveryOnly ? 'توصيل مجاني مفعّل' : 'الدفع من أي جيب تريده'}'
              : '$productsCount منتجاً في قسم «$_storeCat» — ${_deliveryOnly ? 'توصيل مجاني مفعّل' : 'الدفع متاح بجميع العملات'}',
          style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context), fontWeight: FontWeight.w600),
        ),
      ],
    );
  }

  // ============================================================
  // 4. كروت الفئات الكبرى الست (Category Cards Grid)
  // ============================================================
  Widget _buildCategoryCards(List<Store> stores) {
    return SizedBox(
      height: 78,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        itemCount: _categories.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (ctx, i) {
          final cat = _categories[i];
          final String key = cat['key'] as String;
          final bool isSelected = _storeCat == key;
          final int count = key == 'الكل'
              ? stores.length
              : stores.where((s) => s.category == key || s.category.contains(key)).length;

          return GestureDetector(
            onTap: () => setState(() => _storeCat = key),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 86,
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
              decoration: BoxDecoration(
                gradient: isSelected
                    ? const LinearGradient(
                        colors: [Color(0xFF0F2B48), Color(0xFF1976D2)],
                        begin: Alignment.topRight,
                        end: Alignment.bottomLeft,
                      )
                    : null,
                color: isSelected ? null : A2Z.surfaceOf(context),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isSelected ? A2Z.gold : A2Z.lineOf(context),
                  width: isSelected ? 1.5 : 1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: isSelected ? const Color(0xFF1976D2).withValues(alpha: 0.25) : Colors.black.withValues(alpha: 0.03),
                    blurRadius: isSelected ? 10 : 6,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(cat['icon'] as IconData, size: 20, color: isSelected ? Colors.white : A2Z.primaryOf(context)),
                  const SizedBox(height: 3),
                  Text(
                    cat['label'] as String,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: isSelected ? FontWeight.w900 : FontWeight.w700,
                      color: isSelected ? Colors.white : A2Z.inkOf(context),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    '$count',
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w600,
                      color: isSelected ? A2Z.goldLight : A2Z.ink3Of(context),
                      fontFamily: 'A2Z',
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // ============================================================
  // 5. شبكة المنتجات (Products Grid)
  // ============================================================
  Widget _buildProductsGrid(List<Product> products, List<Store> stores, AppState app) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        childAspectRatio: 0.76,
      ),
      itemCount: products.length,
      itemBuilder: (ctx, i) {
        final p = products[i];
        // بديل آمن عن firstWhere/orElse: stores.first (ينهار عند فراغ القائمة)
        final store = stores.where((s) => s.id == p.storeId).firstOrNull;
        final bool isFav = _favorites.contains(p.id);
        final bool isAdded = _addedFlashId == p.id;

        return GestureDetector(
          onTap: () {
            if (store == null) {
              A2ZToast.info(ctx, '«${p.name}» — المتجر غير متاح حالياً');
              return;
            }
            A2ZToast.info(ctx, 'فتح «${p.name}» من متجر «${store.name}»');
            _openStoreDetails(store);
          },
          child: Container(
            decoration: BoxDecoration(
              color: A2Z.surfaceOf(ctx),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: A2Z.lineOf(ctx)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // صورة المنتج مع أزرار المفضلة والإضافة السريعة واسم المتجر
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
                      // زر المفضلة (♥ / ♡)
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
                            child: Center(
                              child: Text(
                                isFav ? '♥' : '♡',
                                style: TextStyle(
                                  color: isFav ? const Color(0xFFEF4444) : Colors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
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
                      // زر الإضافة السريعة (+)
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
                // تفاصيل المنتج
                Padding(
                  padding: const EdgeInsets.all(10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        p.name,
                        style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: A2Z.inkOf(context)),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            Money.fmt(p.price, withSymbol: true, cur: store?.currency ?? 'YER'),
                            style: const TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 13,
                              color: A2Z.primary,
                              fontFamily: 'A2Z',
                            ),
                          ),
                          // v16.18.3 (طلب العميل الصريح): لا تُعرض أرقام الكميات للعميل
                          // إطلاقاً — حتى لا يعرف المنافسون كم حضّر كل تاجر. تنبيه وصفي فقط:
                          // «قارب على النفاذ» عند الاقتراب (بحد التاجر minStockAlert)،
                          // و«نفد» للمنتج المتبقي بلا كمية.
                          if (p.tracksQuantity && p.stock <= 0)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(color: const Color(0xFFB91C1C).withValues(alpha: 0.08), borderRadius: BorderRadius.circular(8)),
                              child: const Text('نفد', style: TextStyle(color: Color(0xFFB91C1C), fontSize: 9.5, fontWeight: FontWeight.w900)),
                            )
                          else if (p.tracksQuantity && p.stock > 0 && p.stock <= p.minStockAlert)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(color: const Color(0xFFB45309).withValues(alpha: 0.08), borderRadius: BorderRadius.circular(8)),
                              child: const Text('قارب على النفاد', style: TextStyle(color: Color(0xFFB45309), fontSize: 9.5, fontWeight: FontWeight.w800)),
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
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'متاجر السوق',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: A2Z.inkOf(context)),
            ),
            Text(
              '${stores.length} متجراً موثقاً',
              style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context), fontWeight: FontWeight.w600),
            ),
          ],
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
              child: Container(
                decoration: BoxDecoration(
                  color: A2Z.surfaceOf(context),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: A2Z.lineOf(context)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.04),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                clipBehavior: Clip.antiAlias,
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
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.65),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(s.currency, style: const TextStyle(color: Color(0xFF90CAF9), fontWeight: FontWeight.w900, fontSize: 10)),
                            ),
                          ),
                          // اسم المتجر فوق الغلاف
                          Positioned(
                            bottom: 10,
                            right: 12,
                            child: Text(
                              s.name,
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 15, shadows: [Shadow(color: Colors.black87, blurRadius: 6)]),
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
                              Icon(MediaHelpers.getCategoryIcon(s.category), size: 12, color: A2Z.ink3Of(context)),
                              const SizedBox(width: 6),
                              Text('${s.category} • ${s.city} • تقييم ${s.rating} ★', style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context))),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Wrap(
                                spacing: 6,
                                children: [
                                  if (s.minFreeDelivery > 0)
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(color: const Color(0xFFE7F4EA), borderRadius: BorderRadius.circular(8)),
                                      child: Text(
                                        '🛵 مجاني فوق ${Money.fmt(s.minFreeDelivery, withSymbol: true, cur: s.currency)}',
                                        style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF166534)),
                                      ),
                                    )
                                  else
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(color: const Color(0xFFEFF6FF), borderRadius: BorderRadius.circular(8)),
                                      child: const Text(
                                        '🛵 توصيل متاح',
                                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF1E40AF)),
                                      ),
                                    ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(color: A2Z.softBgOf(context), borderRadius: BorderRadius.circular(8)),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(Icons.location_on_rounded, size: 10, color: A2Z.primaryOf(context)),
                                        const SizedBox(width: 2),
                                        Text(
                                          'نطاق 15 كم',
                                          style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: A2Z.ink3Of(context)),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const Row(
                                children: [
                                  Text('تصفح', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 11.5, color: A2Z.primary)),
                                  SizedBox(width: 3),
                                  Icon(Icons.arrow_forward_ios, size: 10, color: A2Z.primary),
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
          border: Border.all(color: const Color(0xFF60A5FA).withValues(alpha: 0.6), width: 1.2),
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
                    const Icon(Icons.shopping_cart_rounded, size: 18, color: Color(0xFF90CAF9)),
                    Positioned(
                      top: -6,
                      left: -8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEF4444),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '${app.cartCount}',
                          style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w900),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 14),
                const Text('عرض السلة والمتابعة', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13.5)),
              ],
            ),
            const Row(
              children: [
                Text('إتمام الطلب', style: TextStyle(color: Color(0xFF90CAF9), fontWeight: FontWeight.w800, fontSize: 12)),
                SizedBox(width: 4),
                Icon(Icons.arrow_forward_ios, size: 12, color: Color(0xFF90CAF9)),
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
          return ErrorRetryCard(label: 'تعذر تحميل الطلبات', onRetry: () => context.read<AppState>().bump());
        }
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _buildSubPageHeader('طلباتي', 'تابع حالة طلباتك ولحظة بلحظة مع كود التسليم', Icons.inventory_2_rounded),
            const SizedBox(height: 16),
            if (snap.connectionState == ConnectionState.waiting)
              const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()))
            else if (orders.isEmpty)
              const EmptyState(icon: '🛍️', title: 'لا توجد طلبات بعد', sub: 'تصفح المتاجر وأضف ما يعجبك إلى السلة')
            else
              ...orders.map((o) => _buildOrderCard(o, app, me)),
          ],
        );
      },
    );
  }

  Widget _buildOrderCard(Order o, AppState app, User? me) {
    final bool isPending = o.status == 'PENDING';
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: A2Z.lineOf(context)),
      ),
      child: Column(
        children: [
          ListTile(
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => CustomerOrderTrackingView(orderId: o.id)),
              );
            },
            title: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(o.code, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
                StatusChip(
                  o.status == 'DELIVERED'
                      ? 'تم التسليم ✅'
                      : o.status == 'CANCELLED'
                          ? 'ملغي ✕'
                          : o.status == 'ON_THE_WAY'
                              ? 'في الطريق 🛵'
                              : 'قيد التجهيز ⏳',
                  tone: o.status == 'DELIVERED' ? 'ok' : o.status == 'CANCELLED' ? 'bad' : 'warn',
                  small: true,
                ),
              ],
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 4),
                Text(o.address, style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context))),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(Money.fmt(o.total, withSymbol: true), style: const TextStyle(fontWeight: FontWeight.w900, color: A2Z.primary, fontFamily: 'A2Z')),
                    if (o.deliveryPin.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(color: const Color(0xFFFEF3C7), borderRadius: BorderRadius.circular(6)),
                        child: Text('PIN: ${o.deliveryPin}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 11, color: Color(0xFF92400E))),
                      ),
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
                      style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context)),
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
                        amountLine: Money.fmt(o.grandTotal, withSymbol: true, cur: o.currency),
                        message: 'هل تريد إلغاء هذا الطلب؟ ستُسترد قيمة الطلب كاملة إلى محفظتك فوراً.',
                        subMessage: 'المبلغ أعلاه شامل أجرة التوصيل ويُعاد إلى جيبك بالكامل',
                        danger: true,
                        confirmLabel: 'نعم، ألغِ الطلب',
                      );
                      if (ok && mounted) {
                        final r = await app.orders.cancelByCustomer(userId: me.id, orderId: o.id);
                        if (mounted) {
                          A2ZToast.show(context, r.message, type: r.ok ? ToastType.success : ToastType.error);
                          app.bump();
                        }
                      }
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFFDC2626),
                      side: const BorderSide(color: Color(0xFFFCA5A5)),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    ),
                    child: const Text('إلغاء الطلب', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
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
          return ErrorRetryCard(label: 'تعذر تحميل الاستفسارات', onRetry: () => context.read<AppState>().bump());
        }
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _buildSubPageHeader('استفساراتي', 'أسئلتك وأجوبة المتاجر والكاشير المباشرة', Icons.chat_rounded),
            const SizedBox(height: 16),
            if (snap.connectionState == ConnectionState.waiting)
              const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()))
            else if (inquiries.isEmpty)
       const EmptyState(icon: '', title: 'لا توجد استفسارات بعد', sub: 'افتح أي متجر واضغط «استفسار» للتواصل المباشر مع الكاشير')
            else
              ...inquiries.map((iq) => _buildInquiryCard(iq)),
          ],
        );
      },
    );
  }

  Widget _buildInquiryCard(StoreInquiry iq) {
    final bool answered = iq.status == 'ANSWERED';
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: A2Z.lineOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(iq.storeName ?? 'المتجر', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5)),
              StatusChip(
                answered ? 'تم الرد ✅' : 'بانتظار الرد ⏳',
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
              style: TextStyle(fontSize: 12.5, color: A2Z.inkOf(context), height: 1.4),
            ),
          ),
          if (iq.reply != null && iq.reply!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: A2Z.okSoftOf(context),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: A2Z.okOf(context).withValues(alpha: 0.35)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.storefront_rounded, size: 14, color: A2Z.okOf(context)),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('رد المتجر:', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 11, color: A2Z.okOf(context))),
                        const SizedBox(height: 2),
                        Text(iq.reply!, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: A2Z.okOf(context))),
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
    return Row(
      children: [
        IconButton.filledTonal(
          onPressed: () => setState(() => _view = 'browse'),
          tooltip: 'رجوع',
          icon: const Icon(Icons.arrow_forward_rounded, size: 18),
          style: IconButton.styleFrom(backgroundColor: const Color(0xFF0F2038), foregroundColor: const Color(0xFF90CAF9)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, size: 16, color: A2Z.primary),
                  const SizedBox(width: 8),
                  Text(title, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17, color: A2Z.inkOf(context))),
                ],
              ),
              Text(sub, style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context))),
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
    final regions = ['الكل', 'صنعاء', 'عدن', 'تعز', 'حضرموت', 'إب', 'الحديدة'];
    final currencies = ['الكل', 'YER', 'SAR', 'USD'];

    A2ZDialogs.sheet(
      context,
      title: 'تخصيص البحث والتصفية',
      subTitle: 'حدّد الدولة، المنطقة، التوثيق، التقييم، وعملة التاجر',
      child: StatefulBuilder(
        builder: (ctx, setSheetState) {
          return SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 1. الدولة
                Text('الدولة:', style: TextStyle(color: A2Z.brandTextOf(context), fontWeight: FontWeight.w900, fontSize: 13)),
                const SizedBox(height: 8),
                Row(
                  children: countries.map((c) {
                    final isSel = _selectedCountry == c;
                    return Expanded(
                      child: GestureDetector(
                        onTap: () {
                          setState(() => _selectedCountry = c);
                          setSheetState(() {});
                        },
                        child: Container(
                          margin: const EdgeInsets.symmetric(horizontal: 3),
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          decoration: BoxDecoration(
                            color: isSel ? A2Z.primary : A2Z.softBgOf(context),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: isSel ? A2Z.primary : A2Z.lineOf(context)),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            c,
                            style: TextStyle(
                              color: isSel ? Colors.white : A2Z.inkOf(context),
                              fontSize: 11,
                              fontWeight: isSel ? FontWeight.w900 : FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),

                // 2. المنطقة / المحافظة
                Text('المنطقة / المحافظة:', style: TextStyle(color: A2Z.brandTextOf(context), fontWeight: FontWeight.w900, fontSize: 13)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: regions.map((r) {
                    final isSel = _selectedRegion == r;
                    return GestureDetector(
                      onTap: () {
                        setState(() {
                          _selectedRegion = r;
                          if (r != 'الكل') _activeSearchLocation = r;
                        });
                        setSheetState(() {});
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: isSel ? A2Z.primary : A2Z.softBgOf(context),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: isSel ? A2Z.primary : A2Z.lineOf(context)),
                        ),
                        child: Text(
                          r,
                          style: TextStyle(
                            color: isSel ? Colors.white : A2Z.inkOf(context),
                            fontSize: 11,
                            fontWeight: isSel ? FontWeight.w900 : FontWeight.w600,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),

                // 3. عملة بيع التاجر
                Text('سياق عملة بيع التاجر:', style: TextStyle(color: A2Z.brandTextOf(context), fontWeight: FontWeight.w900, fontSize: 13)),
                const SizedBox(height: 8),
                Row(
                  children: currencies.map((curr) {
                    final isSel = _merchantCurrency == curr;
                    return Expanded(
                      child: GestureDetector(
                        onTap: () {
                          setState(() => _merchantCurrency = curr);
                          setSheetState(() {});
                        },
                        child: Container(
                          margin: const EdgeInsets.symmetric(horizontal: 3),
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          decoration: BoxDecoration(
                            color: isSel ? A2Z.primary : A2Z.softBgOf(context),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: isSel ? A2Z.primary : A2Z.lineOf(context)),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            curr,
                            style: TextStyle(
                              color: isSel ? Colors.white : A2Z.inkOf(context),
                              fontSize: 11,
                              fontWeight: isSel ? FontWeight.w900 : FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),

                // 4. فلاتر التوثيق والتقييم والقرب والتوصيل
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('المتاجر الموثقة فقط', style: TextStyle(color: A2Z.inkOf(context), fontSize: 12.5, fontWeight: FontWeight.w700)),
                  value: _verifiedStoreOnly,
                  activeThumbColor: A2Z.primary,
                  onChanged: (v) {
                    setState(() => _verifiedStoreOnly = v);
                    setSheetState(() {});
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('الأعلى تقييماً (4.5 فما فوق)', style: TextStyle(color: A2Z.inkOf(context), fontSize: 12.5, fontWeight: FontWeight.w700)),
                  value: _topRatedOnly,
                  activeThumbColor: A2Z.primary,
                  onChanged: (v) {
                    setState(() => _topRatedOnly = v);
                    setSheetState(() {});
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('بالقرب منك (ترتيب حسب المسافة)', style: TextStyle(color: A2Z.inkOf(context), fontSize: 12.5, fontWeight: FontWeight.w700)),
                  value: _nearYouOnly,
                  activeThumbColor: A2Z.primary,
                  onChanged: (v) {
                    setState(() => _nearYouOnly = v);
                    setSheetState(() {});
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('المتاجر ذات التوصيل المجاني فقط', style: TextStyle(color: A2Z.inkOf(context), fontSize: 12.5, fontWeight: FontWeight.w700)),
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
                    Text('فئات وخدمات المنصة الكبرى:', style: TextStyle(color: A2Z.brandTextOf(context), fontWeight: FontWeight.w900, fontSize: 13)),
                    if (_mainServiceCat != 'الكل')
                      TextButton(
                        onPressed: () {
                          setState(() {
                            _mainServiceCat = 'الكل';
                            _subServiceCat = 'الكل';
                          });
                          setSheetState(() {});
                        },
                        child: Text('عرض الكل', style: TextStyle(fontSize: 11, color: A2Z.brandTextOf(context))),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      // خيار الكل
                      Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: ChoiceChip(
                          selected: _mainServiceCat == 'الكل',
                          selectedColor: A2Z.primary,
                          backgroundColor: A2Z.softBgOf(context),
                          label: Text('جميع الخدمات والأنشطة', style: TextStyle(fontSize: 11.5, color: _mainServiceCat == 'الكل' ? Colors.white : A2Z.inkOf(context))),
                          onSelected: (_) {
                            setState(() {
                              _mainServiceCat = 'الكل';
                              _subServiceCat = 'الكل';
                            });
                            setSheetState(() {});
                          },
                        ),
                      ),
                      ..._platformMainServices.entries.map((entry) {
                        final isSel = _mainServiceCat == entry.key;
                        return Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: ChoiceChip(
                            selected: isSel,
                            selectedColor: A2Z.primary,
                            backgroundColor: A2Z.softBgOf(context),
                            label: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(SectionHead.iconForEmoji(entry.value.emoji), size: 13,
                                    color: isSel ? Colors.white : A2Z.primaryOf(context)),
                                const SizedBox(width: 4),
                                Text(entry.value.iconLabel,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: isSel ? Colors.white : A2Z.inkOf(context),
                                      fontWeight: isSel ? FontWeight.w800 : FontWeight.normal,
                                    )),
                              ],
                            ),
                            onSelected: (_) {
                              setState(() {
                                _mainServiceCat = entry.key;
                                _subServiceCat = 'الكل';
                              });
                              setSheetState(() {});
                            },
                          ),
                        );
                      }),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // التصنيفات الفرعية للخدمة المختارة
                if (_mainServiceCat != 'الكل' && _platformMainServices.containsKey(_mainServiceCat)) ...[
                  Text('التصنيفات التابعة لـ «$_mainServiceCat»:',
                      style: TextStyle(color: A2Z.inkSoftOf(context), fontWeight: FontWeight.bold, fontSize: 11.5)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: _platformMainServices[_mainServiceCat]!.subs.map((sub) {
                      final isSubSel = _subServiceCat == sub;
                      return GestureDetector(
                        onTap: () {
                          setState(() => _subServiceCat = sub);
                          setSheetState(() {});
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: isSubSel ? A2Z.primary : A2Z.softBgOf(context),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: isSubSel ? A2Z.primaryOf(context) : A2Z.lineOf(context)),
                          ),
                          child: Text(
                            sub,
                            style: TextStyle(
                              color: isSubSel ? Colors.white : A2Z.inkSoftOf(context),
                              fontSize: 11,
                              fontWeight: isSubSel ? FontWeight.w900 : FontWeight.w600,
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 14),
                ],
                const SizedBox(height: 10),

                // 6. الترتيب
                Text('ترتيب حسب:', style: TextStyle(color: A2Z.brandTextOf(context), fontWeight: FontWeight.w900, fontSize: 13)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    _sortChip('newest', 'الأحدث', setSheetState),
                    const SizedBox(width: 8),
                    _sortChip('price-asc', 'الأرخص ↑', setSheetState),
                    const SizedBox(width: 8),
                    _sortChip('price-desc', 'الأغلى ↓', setSheetState),
                  ],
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
                      _favOnly = false;
                      _selectedCountry = 'الكل';
                      _selectedRegion = 'الكل';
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
                  child: Text('إعادة ضبط الكل', style: TextStyle(color: A2Z.brandTextOf(context), fontWeight: FontWeight.w900)),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _sortChip(String mode, String label, StateSetter setSheetState) {
    final bool isSel = _sortMode == mode;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          setState(() => _sortMode = mode);
          setSheetState(() {});
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: isSel ? A2Z.primary : A2Z.softBgOf(context),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: isSel ? A2Z.primary : A2Z.lineOf(context)),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              color: isSel ? Colors.white : A2Z.inkOf(context),
              fontSize: 11,
              fontWeight: isSel ? FontWeight.w900 : FontWeight.w600,
            ),
          ),
        ),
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
      {'code': 'SAR (ريال سعودي)', 'rate': rate(0, 141.33), 'flag': '🇸🇦'},
      {'code': 'USD (دولار أمريكي)', 'rate': rate(1, 530.50), 'flag': '🇺🇸'},
      {'code': 'AED (درهم إماراتي)', 'rate': rate(2, 144.40), 'flag': '🇦🇪'},
      {'code': 'EGP (جنيه مصري)', 'rate': rate(3, 11.40), 'flag': '🇪🇬'},
    ];

    A2ZDialogs.sheet(
      context,
      title: 'YER-N — الأسعار المعتمدة',
      subTitle: 'عملة السوق اليمني الموحدة مع التحويل التلقائي',
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            ...rates.map((r) => Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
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
                          Text(r['flag']!, style: const TextStyle(fontSize: 18)),
                          const SizedBox(width: 8),
                          Text(r['code']!, style: TextStyle(color: A2Z.inkOf(context), fontWeight: FontWeight.w800, fontSize: 13)),
                        ],
                      ),
                      Text(r['rate']!, style: TextStyle(color: A2Z.brandTextOf(context), fontWeight: FontWeight.w900, fontSize: 13, fontFamily: 'A2Z')),
                    ],
                  ),
                )),
            const SizedBox(height: 10),
            Text(
              'الأسعار المعتمدة من خزانة المنصة، والنظام يتكفل بالتحويل تلقائياً من أي جيب عند الشراء.',
              style: TextStyle(color: A2Z.ink3Of(context), fontSize: 11, height: 1.4),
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
    A2ZDialogs.sheet(
      context,
      title: 'التسوق الذاتي داخل المتجر',
      subTitle: 'امسح كود QR للمتجر أو أدخل رقم المتجر/الطاولة لبدء سلة تسوق ذاتية فورية',
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: 120,
              decoration: BoxDecoration(
                color: A2Z.softBgOf(context),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: A2Z.primaryOf(context), width: 1.2),
              ),
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.qr_code_scanner_rounded, size: 38, color: A2Z.primaryOf(context)),
                    const SizedBox(height: 6),
                    Text('امسح كود QR عند مدخل المتجر أو الطاولة', style: TextStyle(color: A2Z.inkSoftOf(context), fontSize: 11)),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: codeCtrl,
                    style: TextStyle(color: A2Z.inkOf(context)),
                    decoration: InputDecoration(
                      hintText: 'أو أدخل رقم المتجر (مثال: 1 أو سوبرماركت)…',
                      hintStyle: TextStyle(color: A2Z.mutedOf(context), fontSize: 11.5),
                      filled: true,
                      fillColor: A2Z.softBgOf(context),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: () {
                    final text = codeCtrl.text.trim();
                    final storeId = int.tryParse(text);
                    final found = stores.where((s) => s.id == storeId || s.name.contains(text)).firstOrNull;
                    if (found != null) {
                      Navigator.pop(context);
                      _openStoreDetails(found);
                      A2ZToast.success(context, 'بدء التسوق الذاتي في متجر «${found.name}»');
                    } else {
                      A2ZToast.error(context, 'لم يتم العثور على المتجر المطلوب');
                    }
                  },
                  style: ElevatedButton.styleFrom(backgroundColor: A2Z.primary, foregroundColor: Colors.white),
                  child: const Text('دخول', style: TextStyle(fontWeight: FontWeight.w900)),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text('المتاجر المتاحة للتسوق الذاتي السريع:', style: TextStyle(color: A2Z.brandTextOf(context), fontSize: 11, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: stores.take(4).map((s) => ActionChip(
                avatar: Icon(SectionHead.iconForEmoji(s.emoji), size: 16, color: A2Z.primaryOf(context)),
                label: Text(s.name, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                onPressed: () {
                  Navigator.pop(context);
                  _openStoreDetails(s);
                },
              )).toList(),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // عرض خريطة المتاجر (Rule 6: Market Map View)
  // ============================================================
  Widget _buildMarketMapView(List<Store> stores, List<Product> products, AppState app) {
    if (stores.isEmpty) {
      return Container(
        height: 340,
        decoration: BoxDecoration(
          color: const Color(0xFFE2E8F0),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: A2Z.lineOf(context)),
        ),
        alignment: Alignment.center,
        child: const Text('لا توجد متاجر مطابقة في هذه المنطقة', style: TextStyle(fontWeight: FontWeight.w700)),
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
      child: Stack(
        children: [
          // خلفية شبيهة بالخريطة والشوارع (Stylized Map Canvas)
          Positioned.fill(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: CustomPaint(
                painter: _MapGridPainter(),
              ),
            ),
          ),

          // مؤشر الموقع الحالي للعميل
          const Positioned(
            left: 20,
            top: 20,
            child: Row(
              children: [
                Icon(Icons.my_location_rounded, color: Colors.blue, size: 20),
                SizedBox(width: 4),
                Text('موقعك الحالي', style: TextStyle(color: Color(0xFF1E3A8A), fontSize: 10.5, fontWeight: FontWeight.bold)),
              ],
            ),
          ),

          // دبابيس المتاجر على الخريطة
          ...stores.asMap().entries.map((entry) {
            final idx = entry.key;
            final s = entry.value;
            final double left = 30.0 + (idx % 3) * 110.0;
            final double top = 60.0 + (idx ~/ 3) * 85.0;
            final double dist = 0.8 + idx * 0.7;

            return Positioned(
              left: left,
              top: top,
              child: GestureDetector(
                onTap: () => _openStoreDetails(s),
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: A2Z.surfaceOf(context),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFF0D47A1), width: 1.5),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.15),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(SectionHead.iconForEmoji(s.emoji), size: 12, color: A2Z.primaryOf(context)),
                          const SizedBox(width: 4),
                          Text(
                            s.name,
                            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: A2Z.inkOf(context)),
                          ),
                          const SizedBox(width: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                            decoration: BoxDecoration(color: const Color(0xFFDCFCE7), borderRadius: BorderRadius.circular(6)),
                            child: Text('${dist.toStringAsFixed(1)} كم', style: const TextStyle(fontSize: 8.5, fontWeight: FontWeight.w900, color: Color(0xFF166534))),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.location_on, color: Color(0xFFDC2626), size: 24),
                  ],
                ),
              ),
            );
          }),

          // بطاقة سفلية بالخريطة توضح عدد المتاجر
          Positioned(
            bottom: 12,
            left: 12,
            right: 12,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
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
                      '${stores.length} متجراً على خريطة $_activeSearchLocation',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: A2Z.inkOf(context)),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(() => _isMapView = false),
                    style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(50, 24)),
                    child: const Text('العودة للشبكة ←', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: A2Z.royalBlue)),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // قسم الهدايا والقسائم (Rule 7 #2)
  // ============================================================
  Widget _buildGiftsAndCouponsSection(AppState app) {
    return FutureBuilder<List<Coupon>>(
      future: app.repo.allActiveCoupons(),
      builder: (context, snap) {
        if (snap.hasError) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 24),
            child: ErrorRetryCard(label: 'تعذر تحميل القسائم', onRetry: () => context.read<AppState>().bump()),
          );
        }
        final coupons = snap.data ?? [];
        return Container(
          margin: const EdgeInsets.only(bottom: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Icon(Icons.redeem_rounded, size: 18, color: A2Z.primaryOf(context)),
                      const SizedBox(width: 8),
                      Text(
                        'الهدايا والقسائم',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: A2Z.inkOf(context)),
                      ),
                    ],
                  ),
                  Text(
                    '${coupons.length} قسيمة فعالة',
                    style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context), fontWeight: FontWeight.w600),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (coupons.isEmpty)
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: A2Z.surfaceOf(context),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: A2Z.lineOf(context)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.confirmation_number_outlined, color: A2Z.primary, size: 28),
                      SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'لا توجد قسائم نشطة حالياً — تابع إشعارات العروض للحصول على أكواد خصم حصرية',
                          style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context)),
                        ),
                      ),
                    ],
                  ),
                )
              else
                SizedBox(
                  height: 100,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    itemCount: coupons.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 10),
                    itemBuilder: (ctx, i) {
                      final c = coupons[i];
                      return Container(
                        width: 220,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFFFEF3C7), Colors.white],
                            begin: Alignment.topRight,
                            end: Alignment.bottomLeft,
                          ),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFFFDE68A)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'كود: ${c.code}',
                                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: Color(0xFF92400E), fontFamily: 'monospace'),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(color: const Color(0xFFDC2626), borderRadius: BorderRadius.circular(6)),
                                  child: Text('خصم ${c.discountPercent}%', style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                                ),
                              ],
                            ),
                            Text(
                              c.title.isNotEmpty ? c.title : 'خصم خاص عند الطلب',
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF451A03)),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            InkWell(
                              onTap: () async {
                                // نسخ حقيقي لكود القسيمة إلى الحافظة ثم إشعار صادق
                                await Clipboard.setData(ClipboardData(text: c.code));
                                if (!context.mounted) return;
                                A2ZToast.success(context, 'تم نسخ الكود ${c.code} 🎟️');
                              },
                              child: const Text('نسخ واستخدام ←', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900, color: Color(0xFFB45309))),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  // ============================================================
  // قسم المفضلة (Rule 7 #3)
  // ============================================================
  Widget _buildFavoritesSection(List<Product> allProducts, List<Store> stores, AppState app) {
    final favProducts = allProducts.where((p) => _favorites.contains(p.id)).toList();
    return Container(
      margin: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(Icons.favorite_rounded, size: 18, color: A2Z.destructiveOf(context)),
                  const SizedBox(width: 8),
                  Text(
                    'المفضلة',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: A2Z.inkOf(context)),
                  ),
                ],
              ),
              // v16.9.3: فتح صفحة المفضلة الكاملة (REQ العميل: من أين أدخل لها؟)
              TextButton.icon(
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CustomerFavoritesPage())),
                icon: const Icon(Icons.open_in_new_rounded, size: 13),
                label: const Text('عرض الكل', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900)),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  minimumSize: const Size(0, 30),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (favProducts.isEmpty)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: A2Z.surfaceOf(context),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: A2Z.lineOf(context)),
              ),
              child: Row(
                children: [
                  Icon(Icons.favorite_border_rounded, color: Colors.grey, size: 28),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'لم تضف أي منتج إلى المفضلة بعد — انقر على أيقونة القلب بجانب المنتجات لحفظها هنا',
                      style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context)),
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
                  final favCur = stores.where((s) => s.id == p.storeId).firstOrNull?.currency ?? 'YER';
                  return Container(
                    width: 190,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: A2Z.surfaceOf(context),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFFECDD3)),
                    ),
                    child: Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: ProductMediaImage(
                            category: p.category,
                            name: p.name,
                            size: 55,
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
                                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 11.5, color: A2Z.inkOf(context)),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 3),
                              Text(
                                Money.fmt(p.price, withSymbol: true, cur: favCur),
                                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12, color: Color(0xFF166534)),
                              ),
                              const SizedBox(height: 4),
                              InkWell(
                                onTap: () => _quickAdd(p, app),
                                child: const Text('+ إضافة للسلة', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: A2Z.royalBlue)),
                              ),
                            ],
                          ),
                        ),
                      ],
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
            child: ErrorRetryCard(label: 'تعذر تحميل سجل التسوق', onRetry: () => context.read<AppState>().bump()),
          );
        }
        final orders = snap.data ?? [];
        return Container(
          margin: const EdgeInsets.only(bottom: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Icon(Icons.shopping_bag_rounded, size: 18, color: A2Z.primaryOf(context)),
                      const SizedBox(width: 8),
                      Text(
                        'سجل التسوق',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: A2Z.inkOf(context)),
                      ),
                    ],
                  ),
                  TextButton(
                    onPressed: () => setState(() => _view = 'orders'),
                    child: const Text('عرض الكل ←', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: A2Z.royalBlue)),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              if (orders.isEmpty)
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: A2Z.surfaceOf(context),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: A2Z.lineOf(context)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.history_rounded, color: Colors.grey, size: 28),
                      SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'لا توجد طلبات سابقة بعد — اطلب الآن وسيظهر تاريخ تسوقك هنا لإعادة الطلب بلمسة واحدة',
                          style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context)),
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
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: A2Z.surfaceOf(context),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: A2Z.lineOf(context)),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(color: const Color(0xFFEFF6FF), borderRadius: BorderRadius.circular(10)),
                            alignment: Alignment.center,
                            child: const Icon(Icons.receipt_long_rounded, color: A2Z.royalBlue, size: 20),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // حالة الطلب بالعربية من خريطة الحالات المعتمدة بدل النص الإنجليزي الخام
                                Text(
                                  'طلب #${o.id} • ${OrderStatus.labels[o.status] ?? o.status}',
                                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12, color: A2Z.inkOf(context)),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 2),
                                Text('${Money.fmt(o.grandTotal, withSymbol: true, cur: o.currency)} • ${o.address}', style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context)), maxLines: 1, overflow: TextOverflow.ellipsis),
                              ],
                            ),
                          ),
                          ElevatedButton(
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(builder: (_) => CustomerOrderTrackingView(orderId: o.id)),
                              );
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFEFF6FF),
                              foregroundColor: A2Z.royalBlue,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                            child: const Text('تتبع', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                          ),
                        ],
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
class _AdBannerCarousel extends StatefulWidget {
  final List<Store> stores;
  final void Function(Store store) onOpenStore;

  const _AdBannerCarousel({super.key, required this.stores, required this.onOpenStore});

  @override
  State<_AdBannerCarousel> createState() => _AdBannerCarouselState();
}

class _AdBannerCarouselState extends State<_AdBannerCarousel> {
  List<Map<String, Object?>> _ads = [];
  Timer? _rotator;
  final PageController _pageCtrl = PageController();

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

  /// تجديد الإعلانات — يستدعيه السحب للتحديث في واجهة السوق
  Future<void> refresh() => _load();

  Future<void> _load() async {
    List<Map<String, Object?>> ads = [];
    try {
      final app = context.read<AppState>();
      // v16.21 (E2E): مطابقة النطاق الجغرافي — إعلان المدينة/الحي يظهر
      // لمن يتصفح متاجر نطاقه: نمرر مدن المتاجر المعروضة في السوق
      // (كانت الإعلانات المدفوعة بغير النطاق الوطني لا تظهر إطلاقاً)
      final marketCities = widget.stores
          .map((s) => s.city.trim())
          .where((c) => c.isNotEmpty)
          .toSet()
          .toList();
      ads = await app.repo.liveAds(cities: marketCities, limit: 10);
    } catch (_) {
      // انقطاع أو خلل — الإعلانات السابقة (إن وجدت) تبقى معروضة
    }
    if (!mounted) return;
    setState(() => _ads = ads);
    _startRotator();
  }

  /// التدوير التلقائي كل 6 ثوانٍ عند توفر أكثر من إعلان واحد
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
    // لا إعلانات حية → لا بانر إطلاقاً (البانر الثابت القديم حُذف نهائياً)
    if (_ads.isEmpty) return const SizedBox.shrink();
    if (_ads.length == 1) {
      return _AdBannerSlide(ad: _ads.first, stores: widget.stores, onOpenStore: widget.onOpenStore);
    }
    return SizedBox(
      height: 132, // ارتفاع الشريحة 120 + هامشها السفلي — أبعاد مشابهة للبانر القديم
      child: Stack(
        children: [
          PageView.builder(
            controller: _pageCtrl,
            itemCount: _ads.length,
            itemBuilder: (_, i) => _AdBannerSlide(ad: _ads[i], stores: widget.stores, onOpenStore: widget.onOpenStore),
          ),
          // نقاط تقدم دوّارة صغيرة أسفل البانر
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: AnimatedBuilder(
              animation: _pageCtrl,
              builder: (_, __) {
                final cur = (_pageCtrl.hasClients ? (_pageCtrl.page?.round() ?? 0) : 0).clamp(0, _ads.length - 1);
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
                          color: i == cur ? const Color(0xFF90CAF9) : Colors.white.withValues(alpha: 0.35),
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

/// شريحة إعلان واحد: بطاقة متدرجة زرقاء (نفس هوية البانر القديم) مع
/// أيقونة الحملة 📣 أو صورة الإعلان، اسم المتجر وحالة دوامه، العنوان
/// العريض والنص بسطرين، شارة النطاق وشارة «إعلان ممول» — والنقر
/// يفتح صفحة المتجر بنفس تنقل السوق (CustomerStoreDetailsView).
class _AdBannerSlide extends StatelessWidget {
  final Map<String, Object?> ad;
  final List<Store> stores;
  final void Function(Store store) onOpenStore;

  const _AdBannerSlide({required this.ad, required this.stores, required this.onOpenStore});

  /// وسيلة الإيضاح المرئية: صورة الإعلان إن توفرت (data:base64 أو رابط شبكة
  /// أو مسار أصول) — والأخطاء كلها تسقط بأمان لأيقونة الحملة 📣 تحتها
  /// (نفس أسلوب ProductMediaImage في بطاقات المنتجات)
  Widget _visual() {
    final mediaPath = (ad['mediaPath'] ?? '').toString().trim();
    final isImage = (ad['mediaKind'] ?? 'image') == 'image';
    Widget? img;
    if (isImage && mediaPath.isNotEmpty) {
      if (mediaPath.startsWith('data:')) {
        try {
          final b64 = mediaPath.substring(mediaPath.indexOf(',') + 1);
          img = Image.memory(base64Decode(b64), width: 54, height: 54, fit: BoxFit.cover,
              gaplessPlayback: true, errorBuilder: (_, __, ___) => const SizedBox.shrink());
        } catch (_) {
          img = null; // base64 تالف — أسقط للأيقونة
        }
      } else if (mediaPath.startsWith('http')) {
        img = Image.network(mediaPath, width: 54, height: 54, fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => const SizedBox.shrink());
      } else {
        img = Image.asset(mediaPath, width: 54, height: 54, fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => const SizedBox.shrink());
      }
    }
    return SizedBox(
      width: 54,
      height: 54,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // الاحتياطي تحت الصورة: يظهر إن فشل تحميلها أو لم توجد
          Container(
            decoration: BoxDecoration(color: const Color(0xFF1976D2), borderRadius: BorderRadius.circular(14)),
            alignment: Alignment.center,
            child: const Text('📣', style: TextStyle(fontSize: 22)),
          ),
          if (img != null) ClipRRect(borderRadius: BorderRadius.circular(14), child: img),
        ],
      ),
    );
  }

  /// شارة النطاق الجغرافي للحملة (كل اليمن / مدينة X / حي Y ...)
  String _scopeLabel() {
    final t = (ad['scopeType'] ?? 'CITY').toString();
    final name = (ad['scopeName'] ?? '').toString();
    final radius = ad['radiusKm'];
    final r = radius is num ? radius.toDouble() : double.tryParse(radius?.toString() ?? '');
    return switch (t) {
      'COUNTRY' => 'كل اليمن',
      'CITY' => 'مدينة $name',
      'DISTRICT' => 'حي $name',
      'GOVERNORATE' => 'محافظة $name',
      'RADIUS' => 'نطاق ${r?.toStringAsFixed(0) ?? ''} كم',
      _ => name.isNotEmpty ? name : 'كل اليمن',
    };
  }

  Widget _chip(String label, {Color bg = const Color(0x22FFFFFF), Color fg = Colors.white}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
      child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
          style: TextStyle(color: fg, fontSize: 9, fontWeight: FontWeight.w800)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final storeId = ad['storeId'] as int?;
    final storeName = (ad['storeName'] ?? 'متجر').toString();
    final storeOpen = ad['storeOpen'] == 1 || ad['storeOpen'] == true;
    final title = (ad['title'] ?? '').toString();
    final body = (ad['body'] ?? '').toString();
    // حلّ المتجر من فهرس السوق — التنقل بنفس مسار صفحة تفاصيل المتجر
    Store? store;
    for (final s in stores) {
      if (s.id == storeId) {
        store = s;
        break;
      }
    }

    // التقاط نهائي — يسمح بترقية nullable داخل الإغلاق دون علامة !
    final st = store;
    return GestureDetector(
      onTap: st == null ? null : () => onOpenStore(st),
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
          border: Border.all(color: const Color(0xFF1976D2).withValues(alpha: 0.4), width: 1.2),
          boxShadow: [
            BoxShadow(
              color: Colors.blue.withValues(alpha: 0.12),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          children: [
            _visual(),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // سطر المتجر: الاسم + حالة الدوام + شارة «إعلان ممول»
                  Row(
                    children: [
                      Flexible(
                        child: Text(storeName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Color(0xFF90CAF9), fontSize: 10.5, fontWeight: FontWeight.w900)),
                      ),
                      const SizedBox(width: 6),
                      _chip(storeOpen ? 'مفتوح' : 'مغلق',
                          bg: storeOpen ? const Color(0x330F9D58) : const Color(0x3394888B),
                          fg: storeOpen ? const Color(0xFFA7F3BA) : Colors.white60),
                      const SizedBox(width: 5),
                      _chip('إعلان ممول', bg: const Color(0x33F59E0B), fg: const Color(0xFFFDE68A)),
                    ],
                  ),
                  const SizedBox(height: 4),
                  // عنوان الحملة — عريض
                  Text(title.isEmpty ? 'إعلان من $storeName' : title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w800)),
                  if (body.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    // نص الحملة — صغير بسطرين كحد أقصى
                    Text(body,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 10, height: 1.35)),
                  ],
                  const SizedBox(height: 4),
                  // شارة النطاق الجغرافي للحملة
                  Row(
                    children: [
                      Icon(Icons.public_rounded, size: 11, color: Colors.white.withValues(alpha: 0.7)),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(_scopeLabel(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 9.5, fontWeight: FontWeight.w700)),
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
