// ============================================================
// A2Z HORIZON — شاشة تفاصيل المتجر وقائمة المنتجات والاستفسارات (Screen 31)
// مطابقة دقيقة 1:1 لـ StoreView و StoreInquiriesModal في client-market.tsx
// صور منتقاة عالية الدقة بدلاً من الإيموجي وأيقونات فلاتر أصلية راقية
// ============================================================

import 'dart:async';
import 'dart:convert' show base64Decode;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/arabic_command_parser.dart';
import '../../core/constants.dart' show SettingsKeys;
import '../../core/format.dart';
import '../../core/sale_methods.dart' show ProductMethodInfo;
import '../design/a2z_design.dart' hide A2ZAppBar;
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/geo_qr_views.dart';
import '../common/media_helpers.dart';
import '../common/widgets.dart';
import '../merchant/merchant_product_wizard.dart' show decodeOptionGroups, ServiceAvailability, PricingOptionGroup;
import 'customer_checkout_view.dart';
import 'customer_self_shopping_scanner_dialog.dart';
import 'store_chat_page.dart';
import 'store_reviews_card.dart';
import 'gas_station_fuel_fill_card.dart';
import 'method_storefront_view.dart';
import 'server_market_view.dart';

/// Accessible spoken label for a store category filter chip.
/// Kept pure so the wording can be verified independently of the widget tree.
String customerStoreCategorySemanticsLabel(String category, int count) =>
    category == 'الكل' ? 'كل المنتجات، عدد المنتجات $count' : '$category، عدد المنتجات $count';

class CustomerStoreDetailsView extends StatefulWidget {
  final Store store;

  const CustomerStoreDetailsView({super.key, required this.store});

  @override
  State<CustomerStoreDetailsView> createState() => _CustomerStoreDetailsViewState();
}

class _CustomerStoreDetailsViewState extends State<CustomerStoreDetailsView> {
  String _selectedCategory = 'الكل';
  String _searchQuery = '';
  final TextEditingController _searchCtrl = TextEditingController();
  List<Product> _products = [];
  List<StoreSection> _sections = []; // خدمة الأقسام: أقسام التاجر الظاهرة بترتيبه المحفوظ
  bool _loading = true;
  List<Map<String, Object?>> _cartItems = [];
  Map<int, MerchantOffer> _offersByProduct = {}; // v16.15 العروض النشطة: productId → العرض
  bool _isFavStore = false; // v16.18: قلب المفضلة للمتجر
  // v16.32: هل يحتوي المتجر على منتجات مسجّلة بمسار طرق البيع الست (attributesJson._meth)؟
  // إن نعم تُعرض واجهة «متجر A2Z» المطابقة للمرجع، وإلا تبقى الواجهة القديمة كما هي.
  bool? _methodFlow;
  // v16.19 (تدقيق): أجرة التوصيل من إعدادات المنصة (delivery_fee) — كانت قيمة
  // ثابتة مكتوبة في الواجهة (100000) فتخالف ما يحسبه محرك الطلب فعلياً
  int _deliveryFee = 100000;

  @override
  void initState() {
    super.initState();
    _loadData();
    _loadFavStore();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    final app = context.read<AppState>();
    setState(() => _loading = true);
    final prods = await app.repo.products(widget.store.id);
    // الأقسام الظاهرة فقط — الترتيب كما رتّبه التاجر في خدمة «الأقسام»
    final sections = await app.repo.visibleSectionsOfStore(widget.store.id);
    // v16.15: العروض النشطة الآن — السعر قبل/بعد الخصم في البطاقات
    final offers = await app.repo.activeOffersByProduct(widget.store.id);
    List<Map<String, Object?>> cart = [];
    if (app.me != null) {
      cart = await app.orders.cartDetailed(app.me!.id);
    }
    // نفس قاعدة محرك الطلب: القاعدة أولاً والقيمة الاحتياطية 100000
    int fee = 100000;
    try {
      final s = await app.repo.settingsMap();
      fee = int.tryParse(s[SettingsKeys.deliveryFee] ?? '') ?? 100000;
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _products = prods;
      _sections = sections;
      _cartItems = cart;
      _offersByProduct = offers;
      _deliveryFee = fee;
      _methodFlow = prods.any((p) => p.attributes.containsKey(ProductMethodInfo.attrKey));
      _loading = false;
    });
  }

  int _getCartQty(int productId) {
    for (final item in _cartItems) {
      if (item['productId'] == productId) {
        return (item['qty'] as int?) ?? 0;
      }
    }
    return 0;
  }

  int get _cartCount {
    int count = 0;
    for (final item in _cartItems) {
      count += (item['qty'] as int?) ?? 0;
    }
    return count;
  }

  int get _cartTotalYer {
    int total = 0;
    for (final item in _cartItems) {
      // المرحلة ج: السعر الفعلي للسطر (سعر الخيار/العرض) وليس السعر الأساسي فقط
      final p = (item['effPrice'] as int?) ?? (item['price'] as int?) ?? 0;
      final q = (item['qty'] as int?) ?? 0;
      total += p * q;
    }
    return total;
  }

  // v16.12: الملاحظة (أمر كتابي/صوتي) ترافق المنتج في السلة حتى بند الطلب
  Future<void> _updateQty(int productId, int newQty, {String note = '', int variantId = 0}) async {
    final app = context.read<AppState>();
    if (app.me == null) return;
    try {
      await app.orders.setCartQty(app.me!.id, productId, newQty, note: note, variantId: variantId);
      final updatedCart = await app.orders.cartDetailed(app.me!.id);
      if (!mounted) return;
      setState(() => _cartItems = updatedCart);
      app.bump();
    } catch (e) {
      if (!mounted) return;
      toast(context, e.toString(), error: true);
    }
  }

  /// v16.19: سلوك زر الإضافة في صف المنتج — منتج التشكيلات يُفتح صفحة
  /// التفصيل لاختيار المقاس/اللون أولاً (كما في واجهة العميل المرجعية)،
  /// وغيره يُضاف مباشرة. v16.23: أُلغى تعطيل الزر عند النفاد — لا حالة
  /// مخزون ظاهرة للزبون؛ المحرك يرفض الطلب برسالة واضحة إن نفد فعلاً.
  VoidCallback? _rowAddOnPressed(Product p) {
    if (p.hasSpecialPrice) return () => _openProductInquiry(p, 'special');
    if (p.isTimeBased) return () => _openProductInquiry(p, 'book');
    if (p.variants.trim().isNotEmpty || p.variantsJson.trim().isNotEmpty) return () => _openProductDetail(p);
    return () => _addToCart(p.id);
  }

  /// v16.19: زر زيادة الكمية في صف المنتج — منتج التشكيلات يفتح التفصيل
  VoidCallback? _rowIncOnPressed(Product p, int qty) {
    if (p.variants.trim().isNotEmpty || p.variantsJson.trim().isNotEmpty) return () => _openProductDetail(p);
    return () => _addToCart(p.id);
  }

  Future<void> _addToCart(int productId, {String note = '', int variantId = 0, String? overrideMode}) async {
    final app = context.read<AppState>();
    if (app.me == null) {
      toast(context, 'يرجى تسجيل الدخول أولاً لإضافة منتجات إلى السلة', error: true);
      return;
    }
    final remote = _products.where((p) => p.id == productId).firstOrNull;
    if (widget.store.remoteId?.isNotEmpty == true || remote?.remoteId?.isNotEmpty == true) {
      if (widget.store.remoteId?.isNotEmpty != true || remote?.remoteId?.isNotEmpty != true) {
        toast(context, 'لم تكتمل مزامنة الصنف؛ حدّث السوق أولاً', error: true);
        return;
      }
      await Navigator.of(context).push(MaterialPageRoute(builder: (_) =>
        ServerMarketView(initialStoreId: widget.store.remoteId, initialProductId: remote!.remoteId)));
      return;
    }
    final mode = overrideMode ?? app.shoppingMode;
    try {
      await app.orders.addToCart(app.me!.id, productId, 1, note: note, variantId: variantId, deliveryMode: mode);
      final updatedCart = await app.orders.cartDetailed(app.me!.id);
      if (!mounted) return;
      setState(() => _cartItems = updatedCart);
      app.bump();
      toast(context, 'أُضيف إلى السلة بنجاح ✓');
    } catch (e) {
      if (!mounted) return;
      final msg = e.toString();
      if (msg.contains('MERCHANT_DELIVERY_LOCK:') || msg.contains('SELF_SHOPPING_LOCK:')) {
        final isSelf = msg.contains('SELF_SHOPPING_LOCK:');
        final clean = msg.replaceAll(RegExp(r'^.*?(MERCHANT_DELIVERY_LOCK:|SELF_SHOPPING_LOCK:)'), '').trim();
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(isSelf ? 'السلة مقيدة بالتسوق الذاتي' : 'متجر مختلف في السلة'),
            content: Text(clean.isNotEmpty ? clean : 'تحتوي سلتك على أصناف من متجر آخر. اختر التبديل لمكاتب توصيل المنصة للجمع بين عدة متاجر، أو أفرغ السلة السابقة.'),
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
                  await _addToCart(productId, note: note, variantId: variantId, overrideMode: mode);
                },
                child: const Text('إفراغ السلة وإضافة الصنف'),
              ),
              ElevatedButton(
                onPressed: () async {
                  Navigator.pop(ctx);
                  app.setShoppingMode('PLATFORM_DELIVERY');
                  await _addToCart(productId, note: note, variantId: variantId, overrideMode: 'PLATFORM_DELIVERY');
                },
                child: const Text('التبديل لمكاتب توصيل المنصة'),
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
      toast(context, cleanMsg.isNotEmpty ? cleanMsg : 'تعذر إضافة الصنف إلى السلة', error: true);
    }
  }

  void _openSelfShoppingScanner() {
    showDialog(
      context: context,
      builder: (_) => CustomerSelfShoppingScannerDialog(
        store: widget.store,
        availableProducts: _products,
        onCartUpdated: _loadData,
      ),
    );
  }

  // v16.18: قلب المفضلة للمتجر — بدل زر الاستفسار الثاني (علامة دردشة واحدة تبقى في الرأس)
  // «بدل واحدة من الدردشات أعمل قلب أضافة الى المفضله — المفضلة منتجات ومحلات»
  Future<void> _loadFavStore() async {
    final app = context.read<AppState>();
    if (app.me == null) return;
    final fav = await app.repo.isFavorite(userId: app.me!.id, kind: 'STORE', refId: widget.store.id);
    if (!mounted) return;
    setState(() => _isFavStore = fav);
  }

  Future<void> _toggleFavStore() async {
    final app = context.read<AppState>();
    if (app.me == null) {
      toast(context, 'سجّل الدخول أولاً لحفظ المتجر في المفضلة', error: true);
      return;
    }
    final added = await app.repo.toggleFavorite(userId: app.me!.id, kind: 'STORE', refId: widget.store.id);
    if (!mounted) return;
    setState(() => _isFavStore = added);
    toast(context, added ? 'أُضيف المتجر إلى المفضلة ♥ — ستجده مع منتجاتك المفضلة' : 'أُزيل المتجر من المفضلة');
    app.bump();
  }

  void _openStoreMap() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        height: MediaQuery.of(ctx).size.height * 0.75,
        decoration: BoxDecoration(
          color: A2Z.surfaceOf(ctx),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: A2Z.royalSoft,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(Icons.location_on, color: A2Z.royalBlue, size: 20),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.store.name,
                              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(widget.store.city, style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context)), maxLines: 1, overflow: TextOverflow.ellipsis),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'إغلاق',
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(ctx),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: A2ZDeliveryMapView(
                  storeLat: widget.store.lat,
                  storeLng: widget.store.lng,
                  storeName: widget.store.name,
                  customerAddress: 'موقع المتجر المسجل',
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              widget.store.deliveryRadiusKm > 0
                  ? 'نطاق التوصيل المعلن من المتجر: ${widget.store.deliveryRadiusKm} كم. يتم التحقق من موقعك عند إتمام الطلب.'
                  : 'لم يحدد المتجر نطاق التوصيل بعد؛ سيتم تأكيد إمكانية التوصيل قبل قبول الطلب.',
              style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context)),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  void _openProductDetail(Product p) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _ProductDetailSheet(
        product: p,
        store: widget.store,
        initialQty: _getCartQty(p.id),
        onUpdateQty: (q, note, {variantId = 0}) {
          Navigator.pop(ctx);
          _updateQty(p.id, q, note: note, variantId: variantId);
        },
        onSpecialRequest: (q) {
          Navigator.pop(ctx);
          _sendProductQtyInquiry(p, 'special', q);
        },
        onBook: () {
          Navigator.pop(ctx);
          _openProductInquiry(p, 'book');
        },
      ),
    );
  }

  // ============================================================
  // v16.11 — طلب السعر الخاص وحجز موعد الخدمة عبر استفسارات المتجر
  // الزبون يرسل الكمية/الوقت المقترح والتاجر يرد عليه بسعرك/موعدك
  // ============================================================
  Future<void> _sendProductQtyInquiry(Product p, String kind, int qtySteps) async {
    final app = context.read<AppState>();
    if (app.me == null) {
      toast(context, 'يرجى تسجيل الدخول أولاً', error: true);
      return;
    }
    // v16.20 — طلب السعر الخاص بالكمية يفتح الدردشة المباشرة (نفس قاعدة _openProductInquiry)
    if (kind == 'special') {
      final first = 'طلب سعر خاص للمنتج «${p.displayName}» — الكمية المطلوبة: ${p.stepsLabel(qtySteps)}. كم آخر خصم ممكن؟';
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => StoreChatPage(
            storeId: widget.store.id,
            storeName: widget.store.name,
            storeOwnerId: widget.store.ownerId,
            initialMessage: first,
          ),
        ),
      );
      return;
    }
    final msg = 'طلب حجز موعد لخدمة «${p.displayName}» — الكمية: ${p.stepsLabel(qtySteps)}. يرجى الرد بالموعد المتاح.';
    final r = await app.repo.createInquiry(storeId: widget.store.id, userId: app.me!.id, message: msg);
    if (!mounted) return;
    toast(context, r.message, error: !r.ok);
  }

  Future<void> _openProductInquiry(Product p, String kind) async {
    final app = context.read<AppState>();
    if (app.me == null) {
      toast(context, 'يرجى تسجيل الدخول أولاً', error: true);
      return;
    }
    // v16.20 — طلب السعر الخاص يفتح الدردشة المباشرة فوراً:
    // يتحدث الزبون مع فريق المتجر في نفس الخيط، ويستطيع عضو الفريق
    // إرسال كود خصم بمبلغ محدد داخل الدردشة يستخدمه الزبون قبل الدفع.
    if (kind == 'special') {
      final noteCtrl = TextEditingController();
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              Icon(Icons.local_offer_rounded, color: A2Z.royalBlue, size: 22),
              const SizedBox(width: 8),
              const Expanded(child: Text('طلب سعر خاص', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16))),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'ستُفتح دردشة مباشرة مع «${widget.store.name}» — اكتب الكمية والتفاصيل وسيرد عليك أحد أعضاء الفريق بسعر خاص ومعه كود خصم إن وافق.',
                style: TextStyle(fontSize: 12, height: 1.6, color: A2Z.inkSoftOf(ctx)),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: noteCtrl,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: 'الكمية والتفاصيل',
                  hintText: 'مثال: أريد 50 ${p.unit}',
                  border: const OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('تراجع')),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('فتح الدردشة'),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
      final first = 'طلب سعر خاص للمنتج «${p.displayName}»${noteCtrl.text.trim().isNotEmpty ? ' — ${noteCtrl.text.trim()}' : ''}. كم آخر خصم ممكن؟';
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => StoreChatPage(
            storeId: widget.store.id,
            storeName: widget.store.name,
            storeOwnerId: widget.store.ownerId,
            initialMessage: first,
          ),
        ),
      );
      return;
    }
    final noteCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(kind == 'special' ? Icons.local_offer_rounded : Icons.event_available_rounded, color: A2Z.royalBlue, size: 22),
            const SizedBox(width: 8),
            Expanded(child: Text(kind == 'special' ? 'طلب سعر خاص' : 'حجز موعد', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16))),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              kind == 'special'
                  ? 'أرسل طلبك للتاجر «${widget.store.name}» على «${p.displayName}» وسيُرد عليك بسعر خاص.'
                  : 'اختر الوقت المقترح لخدمة «${p.displayName}» وسيُرد عليك بالتأكيد.',
              style: TextStyle(fontSize: 12, height: 1.6, color: A2Z.inkSoftOf(ctx)),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: noteCtrl,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: kind == 'special' ? 'الكمية والتفاصيل' : 'الوقت المقترح (اليوم والساعة)',
                hintText: kind == 'special' ? 'مثال: أريد 50 ${p.unit}' : 'مثال: السبت الساعة 10 صباحاً',
                border: const OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('تراجع')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('إرسال الطلب'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final msg = kind == 'special'
        ? 'طلب سعر خاص للمنتج «${p.displayName}»${noteCtrl.text.trim().isNotEmpty ? ' — ${noteCtrl.text.trim()}' : ''}. يرجى الرد بسعر خاص.'
        : 'طلب حجز موعد لخدمة «${p.displayName}»${noteCtrl.text.trim().isNotEmpty ? ' — الوقت المقترح: ${noteCtrl.text.trim()}' : ''}.';
    final r = await app.repo.createInquiry(storeId: widget.store.id, userId: app.me!.id, message: msg);
    if (!mounted) return;
    toast(context, r.message, error: !r.ok);
  }

  @override
  Widget build(BuildContext context) {
    // v16.32: واجهة العميل الجديدة المطابقة للملف المرجعي للمتاجر التي تستخدم مسار طرق البيع الست
    if (_methodFlow == true) return MethodStorefrontView(store: widget.store);
    if (_methodFlow == null) {
      return Scaffold(backgroundColor: A2Z.bgOf(context), body: const Center(child: LoadingView()));
    }
    // خدمة الأقسام: شرائح التصفية تبدأ بأقسام التاجر بترتيبه المحفوظ،
    // ثم الفئات النصية القديمة للمنتجات التي لم تُسند لأقسام بعد (توافق خلفي كامل)
    final sectionNames = _sections.map((s) => s.name).toSet();
    final legacyCats = {
      for (final p in _products)
        if (p.sectionId == null && p.category.trim().isNotEmpty && !sectionNames.contains(p.category)) p.category,
    }.toList();
    final chips = <Map<String, Object?>>[
      {'label': 'الكل'},
      for (final s in _sections) {'label': s.name, 'emoji': s.emoji, 'sectionId': s.id},
      for (final c in legacyCats) {'label': c},
    ];
    final filtered = _products.where((p) {
      if (_selectedCategory != 'الكل') {
        final selSection = _sections.where((s) => s.name == _selectedCategory).firstOrNull;
        if (selSection != null) {
          if (p.sectionId != selSection.id) return false;
        } else if (p.category != _selectedCategory) {
          return false;
        }
      }
      if (_searchQuery.trim().isNotEmpty) {
        final q = _searchQuery.trim().toLowerCase();
        final match = p.name.toLowerCase().contains(q) || (p.description ?? '').toLowerCase().contains(q);
        if (!match) return false;
      }
      return true;
    }).toList();

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          // AppBar & Hero Banner
          SliverAppBar(
            expandedHeight: 220,
            pinned: true,
            backgroundColor: A2Z.navyDark,
            leading: IconButton(
              tooltip: 'رجوع',
              icon: Container(
                padding: const EdgeInsets.all(6),
                decoration: const BoxDecoration(
                  color: Colors.black45,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.arrow_back, color: Colors.white, size: 20),
              ),
              onPressed: () => Navigator.pop(context),
            ),
            actions: [
              if (widget.store.remoteId?.isNotEmpty == true)
                IconButton(tooltip: 'السلة المتصلة', icon: const Icon(Icons.shopping_cart_checkout, color: Colors.white),
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) =>
                    ServerMarketView(initialStoreId: widget.store.remoteId)))),
              IconButton(
                icon: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: const BoxDecoration(
                    color: Color(0xFF0D47A1),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.qr_code_scanner, color: Colors.white, size: 20),
                ),
                tooltip: 'ماسح الباركود (تسوق ذاتي)',
                onPressed: _openSelfShoppingScanner,
              ),
              IconButton(
                tooltip: 'دردشة مع المتجر — محفوظة أسبوعاً',
                icon: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: const BoxDecoration(
                    color: Colors.black45,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.chat_bubble_outline_rounded, color: Colors.white, size: 20),
                ),
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => StoreChatPage(
                        storeId: widget.store.id,
                        storeName: widget.store.name,
                        storeOwnerId: widget.store.ownerId,
                      ),
                    ),
                  );
                },
              ),
              IconButton(
                tooltip: 'نسخ بطاقة المتجر للمشاركة',
                icon: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: const BoxDecoration(
                    color: Colors.black45,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.share_outlined, color: Colors.white, size: 20),
                ),
                // نسخ حقيقي لبطاقة المتجر إلى الحافظة — بلا ادعاء مشاركة عبر تطبيق معيّن
                onPressed: () async {
                  final s = widget.store;
                  await Clipboard.setData(
                    ClipboardData(text: '🏪 $s.name\n${s.category} • ${s.city} • تقييم ${s.rating.toStringAsFixed(1)} ★\nA2Z Horizon — متجر رقم ${s.id}'),
                  );
                  if (!context.mounted) return;
                  toast(context, 'تم النسخ — شاركه حيث تريد');
                },
              ),
            ],
            flexibleSpace: FlexibleSpaceBar(
              background: Stack(
                fit: StackFit.expand,
                children: [
                  // v16.13: صورة خلفية المتجر — يرفعها التاجر من إعدادات المتجر
                  if (widget.store.backgroundImage.isNotEmpty)
                    Builder(
                      builder: (ctx) {
                        try {
                          return Image.memory(
                            base64Decode(widget.store.backgroundImage.split(',').last),
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => StoreBannerImage(
                              category: widget.store.category,
                              name: widget.store.name,
                              height: 250,
                              borderRadius: 0,
                            ),
                          );
                        } catch (_) {
                          return StoreBannerImage(
                            category: widget.store.category,
                            name: widget.store.name,
                            height: 250,
                            borderRadius: 0,
                          );
                        }
                      },
                    )
                  else
                    StoreBannerImage(
                      category: widget.store.category,
                      name: widget.store.name,
                      height: 250,
                      borderRadius: 0,
                    ),
                  Positioned(
                    bottom: 16,
                    right: 16,
                    left: 16,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      widget.store.name,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 22,
                                        fontWeight: FontWeight.w900,
                                        shadows: [Shadow(color: Colors.black54, blurRadius: 6)],
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  const Icon(Icons.verified, color: A2Z.gold, size: 20), // v16.42: ذهب الهوية بدل amber
                                ],
                              ),
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  Icon(MediaHelpers.getCategoryIcon(widget.store.category), color: Colors.white70, size: 14),
                                  const SizedBox(width: 4),
                                  Text(
                                    '${widget.store.category} • ${widget.store.city}',
                                    style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w600),
                                  ),
                                  if (widget.store.rating > 0) ...[
                                    const SizedBox(width: 8),
                                    const Icon(Icons.star, color: A2Z.gold, size: 14), // v16.42: ذهب الهوية بدل amber
                                    const SizedBox(width: 2),
                                    Text(
                                      widget.store.rating.toStringAsFixed(1),
                                      style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w900),
                                    ),
                                  ],
                                  // v16.13: شارة الدوام — مفتوح الآن حسب أوقات المتجر
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: widget.store.openByHours ? Colors.green.withValues(alpha: 0.85) : Colors.red.withValues(alpha: 0.85),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        widget.store.openByHours ? 'مفتوح الآن' : 'مغلق الآن',
                                        style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w900),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        // v16.18: قلب المفضلة ♥ — حفظ المتجر في المفضلة (منتجات ومحلات)
                        InkWell(
                          onTap: _toggleFavStore,
                          borderRadius: BorderRadius.circular(20),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.95),
                              borderRadius: BorderRadius.circular(20),
                              boxShadow: [
                                BoxShadow(color: Colors.black.withValues(alpha: 0.15), blurRadius: 6, offset: const Offset(0, 2)),
                              ],
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  _isFavStore ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                                  size: 16,
                                  color: _isFavStore ? const Color(0xFFEF4444) : A2Z.navyDark,
                                ),
                                const SizedBox(width: 6),
                                Text('المفضلة', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12, color: A2Z.navyDark)),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

          // معلومات التوصيل والخريطة
          SliverToBoxAdapter(
            child: Container(
              margin: const EdgeInsets.all(16),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: A2Z.surfaceOf(context),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: A2Z.lineOf(context)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.02),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.delivery_dining, size: 18),
                            const SizedBox(width: 6),
                            // v16.19 (تدقيق): النص داخل Flexible — الصف كان يتجاوز
                            // حدّ البطاقة على الشاشات الضيقة ومع تكبير خط النظام
                            Flexible(
                              child: Text(
                                widget.store.minFreeDelivery > 0
                                    ? 'توصيل مجاني للطلبات فوق ${Money.fmt(widget.store.minFreeDelivery)} ر.ي'
                                    : 'رسوم التوصيل: ${Money.fmt(_deliveryFee)} ر.ي',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: widget.store.minFreeDelivery > 0 ? A2Z.okOf(context) : A2Z.inkOf(context),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          widget.store.deliveryRadiusKm > 0
                              ? 'نطاق التغطية: حتى ${widget.store.deliveryRadiusKm} كم • وقت التجهيز المتوقع 20-35 دقيقة'
                              : 'نطاق التغطية غير محدد • وقت التجهيز المتوقع 20-35 دقيقة',
                          style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context)),
                        ),
                        // v16.13: أوقات الدوام + رقم الهاتف (طلب العميل 8/12)
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Icon(
                              widget.store.openByHours ? Icons.schedule_rounded : Icons.schedule_outlined,
                              size: 15,
                              color: widget.store.openByHours ? A2Z.okOf(context) : A2Z.destructiveOf(context),
                            ),
                            const SizedBox(width: 5),
                            Expanded(
                              child: Text(
                                '${widget.store.openByHours ? "مفتوح الآن" : "مغلق الآن"} — الدوام ${widget.store.hours.label}',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: widget.store.openByHours ? A2Z.okOf(context) : A2Z.destructiveOf(context),
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (widget.store.phone.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Row(
                              children: [
                                Icon(Icons.phone_rounded, size: 15, color: A2Z.primaryOf(context)),
                                const SizedBox(width: 5),
                                Expanded(
                                  child: Text('هاتف المتجر: ${widget.store.phone}', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: A2Z.inkOf(context))),
                                ),
                                // الاتصال المباشر بالمتج
                                InkWell(
                                  onTap: () async {
                                    final uri = Uri(scheme: 'tel', path: widget.store.phone);
                                    if (await canLaunchUrl(uri)) {
                                      await launchUrl(uri);
                                    } else if (context.mounted) {
                                      toast(context, 'تعذر فتح الاتصال — الرقم: ${widget.store.phone}', warning: true);
                                    }
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(color: A2Z.okSoftOf(context), borderRadius: BorderRadius.circular(8), border: Border.all(color: A2Z.okOf(context), width: 1)),
                                    child: Row(
                                      children: [
                                        Icon(Icons.call_rounded, size: 13, color: A2Z.okOf(context)),
                                        const SizedBox(width: 4),
                                        Text('اتصال', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900, color: A2Z.okOf(context))),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: _openStoreMap,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: A2Z.primaryOf(context),
                      side: BorderSide(color: A2Z.primaryOf(context).withValues(alpha: 0.35)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    ),
                    icon: const Icon(Icons.map_outlined, size: 16),
                    label: const Text('الخريطة', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                  ),
                ],
              ),
            ),
          ),

          // v16.13: تقييمات ومراجعات المتجر + بلاغ عن متجر نصاب (طلب العميل)
          SliverToBoxAdapter(
            child: StoreReviewsCard(store: widget.store),
          ),

          // حاسبة تعبئة الوقود الذكية لمحطات البترول أو شريط التسوق الذاتي للسلع والمتاجر
          if (widget.store.category == 'محطات وقود')
            SliverToBoxAdapter(
              child: GasStationFuelFillCard(store: widget.store),
            )
          else
            SliverToBoxAdapter(
              child: InkWell(
                onTap: _openSelfShoppingScanner,
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF0F172A), Color(0xFF1E3A8A)],
                      begin: Alignment.centerRight,
                      end: Alignment.centerLeft,
                    ),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFF60A5FA).withValues(alpha: 0.5)),
                    boxShadow: [
                      BoxShadow(color: const Color(0xFF0D47A1).withValues(alpha: 0.15), blurRadius: 10, offset: const Offset(0, 4)),
                    ],
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(Icons.qr_code_scanner_rounded, color: Color(0xFF93C5FD), size: 24),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('التسوق الذاتي بالكاميرا (Self-Shopping)',
                                style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13)),
                            Text('امسح باركود أي سلعة بهاتفك وتخطَّ طابور الكاشير فوراً',
                                style: TextStyle(color: Color(0xFFBFDBFE), fontSize: 11)),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: const Color(0xFF2563EB),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Row(
                          children: [
                            Icon(Icons.camera_alt_outlined, color: Colors.white, size: 14),
                            SizedBox(width: 4),
                            Text('امسح الآن', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 11)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

          // شريط البحث المباشر
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Container(
                decoration: BoxDecoration(
                  color: A2Z.surfaceOf(context),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: A2Z.lineOf(context)),
                ),
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (v) => setState(() => _searchQuery = v),
                  // لون النص الصريح يضمن ظهور ما يكتبه المستخدم في الوضع الليلي أيضاً
                  style: TextStyle(color: A2Z.inkOf(context), fontSize: 13),
                  decoration: InputDecoration(
                    hintText: 'ابحث في أصناف ${widget.store.name}...',
                    hintStyle: TextStyle(fontSize: 13, color: A2Z.ink3Of(context)),
                    prefixIcon: Icon(Icons.search, color: A2Z.ink3Of(context), size: 20),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            tooltip: 'مسح البحث',
                            icon: const Icon(Icons.clear, size: 18),
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() => _searchQuery = '');
                            },
                          )
                        : null,
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
                  ),
                ),
              ),
            ),
          ),

          // شريط الفئات الأفقي — أقسام التاجر أولاً بترتيبه المحفوظ ثم الفئات القديمة
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(top: 14, bottom: 8),
              child: SizedBox(
                height: 40,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: chips.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (ctx, i) {
                    final chip = chips[i];
                    final cat = chip['label'] as String;
                    final emoji = chip['emoji'] as String?;
                    final isSection = chip.containsKey('sectionId');
                    final count = isSection
                        ? _products.where((p) => p.sectionId == chip['sectionId']).length
                        : (cat == 'الكل' ? _products.length : _products.where((p) => p.category == cat).length);
                    final active = cat == _selectedCategory;
                    final Color activeFg = Theme.of(ctx).colorScheme.onPrimary;
                    return Semantics(
                      button: true,
                      selected: active,
                      label: customerStoreCategorySemanticsLabel(cat, count),
                      child: GestureDetector(
                        onTap: () => setState(() => _selectedCategory = cat),
                        child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        decoration: BoxDecoration(
                          color: active ? A2Z.primaryOf(ctx) : A2Z.surfaceOf(ctx),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: active ? A2Z.primaryOf(ctx) : A2Z.lineOf(ctx)),
                          boxShadow: active
                              ? [BoxShadow(color: A2Z.primaryOf(ctx).withValues(alpha: 0.25), blurRadius: 8, offset: const Offset(0, 3))]
                              : null,
                        ),
                        child: Row(
                          children: [
                            if (cat != 'الكل') ...[
                              if (emoji != null)
                                Text(emoji, style: const TextStyle(fontSize: 13))
                              else
                                Icon(
                                  MediaHelpers.getCategoryIcon(cat),
                                  size: 14,
                                  color: active ? activeFg : A2Z.ink3Of(ctx),
                                ),
                              const SizedBox(width: 6),
                            ],
                            Text(
                              cat,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: active ? FontWeight.w900 : FontWeight.w700,
                                color: active ? activeFg : A2Z.inkOf(ctx),
                              ),
                            ),
                            if (cat != 'الكل') ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                decoration: BoxDecoration(
                                  color: active ? activeFg.withValues(alpha: 0.25) : (isSection ? A2Z.primaryOf(ctx).withValues(alpha: 0.10) : A2Z.softBgOf(ctx)),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  '$count',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w900,
                                    color: active ? activeFg : A2Z.ink3Of(ctx),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    );
                  },
                ),
              ),
            ),
          ),

          // شبكة المنتجات
          if (_loading)
            const SliverFillRemaining(child: Center(child: LoadingView()))
          else if (filtered.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.search_off_rounded, size: 64, color: A2Z.lineOf(context)),
                      const SizedBox(height: 12),
                      Text(
                        _searchQuery.isNotEmpty ? 'لا نتائج مطابقة لـ «$_searchQuery»' : 'لا منتجات متوفرة في هذه الفئة',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: A2Z.inkOf(context)),
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() {
                            _searchQuery = '';
                            _selectedCategory = 'الكل';
                          });
                        },
                        child: const Text('إعادة ضبط الفلاتر'),
                      ),
                    ],
                  ),
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate(
                  (ctx, i) {
                    final p = filtered[i];
                    final qty = _getCartQty(p.id);
                    return Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: A2Z.surfaceOf(ctx),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: qty > 0 ? A2Z.primaryOf(ctx).withValues(alpha: 0.55) : A2Z.lineOf(ctx),
                          width: qty > 0 ? 1.5 : 1.0,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: qty > 0 ? A2Z.primaryOf(ctx).withValues(alpha: 0.06) : Colors.black.withValues(alpha: 0.02),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => _openProductDetail(p),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            children: [
                              // صورة المنتج — الصورة الملتقطة أولاً ثم الاحتياطي (v16.11)
                              Stack(
                                children: [
                                  ProductMediaImage(
                                    category: p.category,
                                    name: p.name,
                                    size: 80,
                                    borderRadius: 14,
                                    dataImage: (p.displayImage.startsWith('data:') || p.displayImage.startsWith('http')) ? p.displayImage : null,
                                  ),
                                  // v16.24 (طلب العميل الصريح): لا شارات مخزون على صور المنتجات —
                                  // لا «قارب على النفاد» ولا «انتهت الكمية»: الزبون يطلب فقط
                                  // دون أن يعرف شيئاً عن الكميات، والتاجر يدير مخزونه بنفسه.
                                  if (p.hasSpecialPrice)
                                    Positioned(
                                      bottom: 4,
                                      right: 4,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: a2zToneColors(ctx, A2ZTone.warning).bg,
                                          borderRadius: BorderRadius.circular(6),
                                          border: Border.all(color: a2zToneColors(ctx, A2ZTone.warning).border),
                                        ),
                                        child: Text(
                                          'سعر خاص',
                                          style: TextStyle(
                                            color: a2zToneColors(ctx, A2ZTone.warning).fg,
                                            fontSize: 8.5,
                                            fontWeight: FontWeight.w900,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(width: 14),

                              // معلومات المنتج
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      p.displayName,
                                      style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: A2Z.inkOf(context)),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 4),
                                    // v16.24: الوصف الحقيقي فقط — كان البديل
                                    // «<الفئة> عالي الجودة» يظهر نصوصاً لا معنى لها
                                    // مثل «وجبات ومطاعم عالي الجودة» لمنتج ماء.
                                    if (p.description != null)
                                      Text(
                                        p.description!,
                                        style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context)),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    const SizedBox(height: 8),
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      crossAxisAlignment: CrossAxisAlignment.end,
                                      children: [
                                        Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            // v16.15: السعر بعد الخصم (عرض نشط) — والسعر قبل الخصم مشطوباً
                                            Builder(builder: (context) {
                                              final off = _offersByProduct[p.id];
                                              final offerPrice = off?.offerPrice;
                                              final hasOffer = off != null && offerPrice != null && offerPrice > 0 && offerPrice < p.advertisedUnitPrice;
                                              return Row(
                                                children: [
                                                  Text(
                                                    '${Money.fmt(hasOffer ? offerPrice : p.advertisedUnitPrice)} ر.ي${p.stepUnits != 1 ? ' / ${p.stepUnits == p.stepUnits.roundToDouble() ? p.stepUnits.round() : p.stepUnits} ${p.unit}' : ''}',
                                                    style: TextStyle(
                                                      color: hasOffer ? a2zToneColors(context, A2ZTone.danger).fg : A2Z.primaryOf(context),
                                                      fontWeight: FontWeight.w900,
                                                      fontSize: 14,
                                                    ),
                                                  ),
                                                  if (hasOffer) ...[
                                                    const SizedBox(width: 6),
                                                    Text(
                                                      '${Money.fmt(p.advertisedUnitPrice)} ر.ي',
                                                      style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context), decoration: TextDecoration.lineThrough, fontWeight: FontWeight.w700),
                                                    ),
                                                    const SizedBox(width: 5),
                                                    Container(
                                                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                                      decoration: BoxDecoration(
                                                        color: a2zToneColors(ctx, A2ZTone.warning).bg,
                                                        borderRadius: BorderRadius.circular(4),
                                                        border: Border.all(color: a2zToneColors(ctx, A2ZTone.warning).border),
                                                      ),
                                                      child: Text(
                                                        off.badgeText,
                                                        style: TextStyle(
                                                          fontSize: 8.5,
                                                          fontWeight: FontWeight.w900,
                                                          color: a2zToneColors(ctx, A2ZTone.warning).fg,
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ],
                                              );
                                            }),
                                            // v16.24 (طلب العميل الصريح): شارات «جملة/جملة الجملة»
                                            // أُزيلت من بطاقة المنتج — كانت تظهر بشكل غير مناسب
                                            // للزبون؛ تبقى أسعار الكميات تعمل تلقائياً عند الطلب
                                            // (effectivePriceForQty) دون كشف عتباتها على البطاقة.
                                          ],
                                        ),
                                        if (qty == 0)
                                          ElevatedButton(
                                            onPressed: _rowAddOnPressed(p),
                                            style: ElevatedButton.styleFrom(
                                              // v16.24: زر واحد نشط دائماً — بلا حالة «انتهت الكمية"
                                              backgroundColor: p.hasSpecialPrice
                                                  ? A2ZTokens.of(ctx).warning
                                                  : A2Z.primaryOf(ctx),
                                              foregroundColor: p.hasSpecialPrice
                                                  ? (Theme.of(ctx).brightness == Brightness.dark ? Colors.black : Colors.white)
                                                  : Theme.of(ctx).colorScheme.onPrimary,
                                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                              elevation: 0,
                                            ),
                                            child: Text(
                                              p.hasSpecialPrice
                                                  ? 'اطلب سعر خاص'
                                                  : p.isTimeBased
                                                      ? 'احجز موعد'
                                                      : '+ أضف',
                                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                                            ),
                                          )
                                        else
                                          Container(
                                            decoration: BoxDecoration(
                                              color: A2Z.softBgOf(ctx),
                                              borderRadius: BorderRadius.circular(12),
                                              border: Border.all(color: A2Z.primaryOf(ctx).withValues(alpha: 0.30)),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                IconButton(
                                                  tooltip: 'تقليل الكمية',
                                                  icon: Icon(Icons.remove, size: 16, color: A2Z.primaryOf(ctx)),
                                                  onPressed: () => _updateQty(p.id, qty - 1),
                                                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                                                  padding: EdgeInsets.zero,
                                                ),
                                                Text(
                                                  p.stepsLabel(qty),
                                                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12, color: A2Z.inkOf(ctx)),
                                                ),
                                                IconButton(
                                                  tooltip: 'زيادة الكمية',
                                                  icon: Icon(Icons.add, size: 16, color: A2Z.primaryOf(ctx)),
                                                  onPressed: _rowIncOnPressed(p, qty),
                                                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                                                  padding: EdgeInsets.zero,
                                                ),
                                              ],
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
                      ),
                    );
                  },
                  childCount: filtered.length,
                ),
              ),
            ),
        ],
      ),

      // الشريط العائم للسلة بالأسفل
      bottomSheet: _cartCount > 0
          ? Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: A2Z.surfaceOf(context),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.1),
                    blurRadius: 16,
                    offset: const Offset(0, -4),
                  ),
                ],
              ),
              child: SafeArea(
                child: ElevatedButton(
                  onPressed: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => CustomerCheckoutView(store: widget.store),
                      ),
                    );
                    _loadData();
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: A2Z.navyDark,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                    elevation: 6,
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: A2Z.royalBlue,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '$_cartCount',
                          style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12, color: Colors.white),
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Text(
                          'عرض السلة وإتمام الطلب',
                          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${Money.fmt(_cartTotalYer)} ر.ي',
                        // v16.39 (بلاغ العميل): ذهب الهوية الفاتح بدل الأصفر الدخيل
                        // 0xFFFDE047 — توحيد قاعدة الهوية على أسطح عرض المنتجات والسلة.
                        style: const TextStyle(
                          color: A2Z.goldLight,
                          fontWeight: FontWeight.w900,
                          fontSize: 15,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            )
          : null,
    );
  }
}


/// ورقة تفاصيل المنتج المنبثقة (Product Detail Sheet) — v16.11
/// عداد الكمية يبدأ من أقل وحدة بيع حددها التاجر (نص نفر) ولا ينزل
/// أقل منها، والزيادة بخطوة الوحدة، والسعر يحسب تلقائياً ويتحول
/// للجملة تلقائياً مع رسالة «وفرت»، وخيارات المنتج إجبارية قبل الإضافة،
/// ومنتج المطعم المنتهي مقفل بلا طلب، والخدمة بحجز موعد، والسعر
/// الخاص بزر «اطلب سعر خاص» يرسل الكمية ويرد التاجر بسعره.
class _ProductDetailSheet extends StatefulWidget {
  final Product product;
  final Store store;
  final int initialQty;
  final void Function(int qty, String note, {int variantId}) onUpdateQty; // إضافة/تحديث السلة مع أمر الزبون والتشكيلة (v16.14)
  final ValueChanged<int> onSpecialRequest; // طلب سعر خاص بالكمية المختارة
  final VoidCallback onBook; // حجز موعد خدمة

  const _ProductDetailSheet({
    required this.product,
    required this.store,
    required this.initialQty,
    required this.onUpdateQty,
    required this.onSpecialRequest,
    required this.onBook,
  });

  @override
  State<_ProductDetailSheet> createState() => _ProductDetailSheetState();
}

class _ProductDetailSheetState extends State<_ProductDetailSheet> {
  late int _qty;
  final Map<int, int> _selectedOptions = {}; // groupIndex → optionIndex
  // v16.13 صورة التشكيلة المختارة — تُستبدل مؤقتاً بالصورة الرئيسية
  String? _pickedVariantImage;
  // v16.14 التشكيلات المستقلة (سعر/كمية/باركود لكل توليفة) — من product_variants
  List<ProductVariant> _variants = [];
  MerchantOffer? _offer; // v16.15 العرض النشط على هذا المنتج (قبل/بعد الخصم)
  // v16.15 عارض 360 درجة — دوران تلقائي على صور المنتج المتعددة بسحب وسكرول
  int _spinFrame = 0;
  bool _spinPlaying = true;
  Timer? _spinTimer;
  bool get _spinReady => widget.product.spin360 == 1 && widget.product.images.length >= 3;

  void _startSpin() {
    if (!_spinReady) return;
    _spinTimer?.cancel();
    _spinTimer = Timer.periodic(const Duration(milliseconds: 700), (_) {
      if (!mounted || !_spinPlaying) return;
      setState(() => _spinFrame = (_spinFrame + 1) % widget.product.images.length);
    });
  }
  final Map<String, String> _selected = {}; // محور → قيمة مختارة
  bool _variantsLoaded = false;

  // ============================================================
  // v16.12 البيع بالسعر (نمط الوقود) + أوامر المنتجات الكتابية/الصوتية
  // للمنتجات بالوزن: الزبون إما يحدد الكمية بخطوة الوحدة، أو يكتب
  // المبلغ الذي يدفعه (مثال: 2000) فيحسب النظام الكمية المساوية
  // بالجرام فوراً — والأمر يدخل مكتوباً أو صوتياً بالمايك، والنص
  // «بالفين سمك» يُكتشف منه المبلغ تلقائياً ويُسبق للكمية.
  // ============================================================
  String _orderMode = 'qty'; // qty بالكمية / price بالسعر — للمنتجات بالوزن
  final _amountCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  SpeechToText? _speech;
  bool _speechReady = false;
  bool _listening = false;
  int? _detectedAmount; // المبلغ المكتشف من الأمر الكتابي/الصوتي

  bool get _isWeightProduct => widget.product.pricingType == 'WEIGHT';

  @override
  void initState() {
    super.initState();
    _qty = widget.initialQty > 0 ? widget.initialQty : 1;
    if (_spinReady) _startSpin(); // v16.15 دوران تلقائي للأثاث والأرائك
    // v16.14: تحميل تشكيلات المنتج واختيار أول قيمة لكل محور تلقائياً
    Future.microtask(() async {
      final app = context.read<AppState>();
      // v16.15: العرض النشط على المنتج
      final offers = await app.repo.activeOffersByProduct(widget.store.id);
      final offer = offers[widget.product.id];
      final rows = await app.repo.variantsOf(widget.product.id);
      if (!mounted) return;
      setState(() {
        _offer = offer;
        _variants = rows;
        _variantsLoaded = true;
        for (final v in rows) {
          v.options.forEach((k, val) {
            if (val.isNotEmpty && !_selected.containsKey(k)) _selected[k] = val;
          });
        }
      });
    });
    if (!kIsWeb && _isWeightProduct) {
      _speech = SpeechToText();
      _speech!
          .initialize(onError: (_) {
            if (mounted) setState(() => _listening = false);
          }, onStatus: (status) {
            if (mounted && (status == 'done' || status == 'notListening' || status == 'doneNotListening')) {
              setState(() => _listening = false);
            }
          })
          .then((ok) {
            if (mounted) setState(() => _speechReady = ok);
          })
          .catchError((_) {
            if (mounted) setState(() => _speechReady = false);
          });
    }
  }

  @override
  void dispose() {
    _spinTimer?.cancel(); // v16.15
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    try {
      _speech?.stop();
    } catch (_) {}
    super.dispose();
  }

  /// المبلغ المدخل أو المكتشف من الأمر → خطوات الكمية
  int? get _priceModeSteps {
    if (!_isWeightProduct || widget.product.unitPrice <= 0) return null;
    final amountMinor = Money.parse(_amountCtrl.text);
    if (amountMinor <= 0) return null;
    final units = amountMinor / widget.product.unitPrice;
    return widget.product.unitsToSteps(units);
  }

  /// المبلغ الفعلي الذي سيُحصّل في وضع السعر (الكمية تُقرّب لخطوة الوحدة)
  int? get _priceModeActualTotal {
    final steps = _priceModeSteps;
    if (steps == null) return null;
    return widget.product.effectivePriceForQty(steps) * steps;
  }

  /// اكتشاف المبلغ من الأمر الكتابي/الصوتي — «بالفين سمك» → 2000
  void _detectAmountFromCommand() {
    final amount = ArabicCommandParser.parseAmount(_noteCtrl.text);
    setState(() {
      _detectedAmount = amount;
      if (amount != null && _isWeightProduct && widget.product.unitPrice > 0) {
        final amountMinor = amount * 100;
        if (amountMinor >= widget.product.unitPrice) {
          _orderMode = 'price';
          _amountCtrl.text = amount.toString();
        }
      }
    });
  }

  /// تشغيل/إيقاف المايك — التعرف على الكلام بالعربية
  Future<void> _toggleMic() async {
    if (kIsWeb || _speech == null) {
      toast(context, 'الأوامر الصوتية تعمل على تطبيق الجوال — اكتب أمرك نصياً', warning: true);
      return;
    }
    if (_listening) {
      await _speech!.stop();
      if (mounted) setState(() => _listening = false);
      return;
    }
    // صلاحية المايك أثناء التشغيل — متطلب أندرويد
    try {
      var status = await Permission.microphone.status;
      if (!status.isGranted) {
        status = await Permission.microphone.request();
      }
      if (!status.isGranted) {
        if (mounted) toast(context, 'صلاحية المايك مطلوبة للأوامر الصوتية — فعّلها من إعدادات التطبيق', error: true);
        return;
      }
    } catch (_) {}
    if (!_speechReady) {
      try {
        _speechReady = await _speech!.initialize(onError: (_) {
          if (mounted) setState(() => _listening = false);
        }, onStatus: (status) {
          if (mounted && (status == 'done' || status == 'notListening' || status == 'doneNotListening')) {
            setState(() => _listening = false);
          }
        });
      } catch (_) {
        _speechReady = false;
      }
      if (!_speechReady) {
        if (mounted) toast(context, 'خدمة التعرف على الكلام غير متاحة على هذا الجهاز — اكتب أمرك نصياً', error: true);
        return;
      }
    }
    await _speech!.listen(
      onResult: (result) {
        if (!mounted) return;
        setState(() => _noteCtrl.text = result.recognizedWords);
        if (result.finalResult == true) {
          _detectAmountFromCommand();
        }
      },
      listenOptions: SpeechListenOptions(
        localeId: 'ar',
        listenFor: const Duration(seconds: 15),
        pauseFor: const Duration(seconds: 4),
        cancelOnError: true,
        partialResults: true,
      ),
    );
    if (mounted) setState(() => _listening = true);
  }

  List<PricingOptionGroup> get _groups => decodeOptionGroups(widget.product.optionsJson);

  /// مجموع فروق الخيارات المختارة (للوحدة الواحدة)
  // ============================================================
  // v16.14 تشكيلات المنتج — اختيار التوليفة يحدد السعر والمخزون والصورة
  // ============================================================
  bool get _hasVariants => _variants.isNotEmpty;
  List<String> get _variantAxes => {for (final v in _variants) ...v.options.keys}.toList();
  ProductVariant? get _selectedVariant {
    if (!_hasVariants) return null;
    for (final v in _variants) {
      final match = v.options.entries.every((e) => _selected[e.key] == null || _selected[e.key] == e.value);
      if (match) return v;
    }
    return null;
  }

  /// سعر الوحدة الحالي للتشكيلة المختارة (أصغر وحدات) — أو null إن لا تشكيلة
  int? get _variantUnitMinor {
    final v = _selectedVariant;
    if (v == null) return null;
    if (v.price != null && v.price! > 0) return v.price;
    return widget.product.price + v.priceDelta;
  }

  bool get _variantOutOfStock => _hasVariants && (_selectedVariant?.stockSteps ?? 0) <= 0;

  int get _extrasTotal {
    int sum = 0;
    final groups = _groups;
    for (final entry in _selectedOptions.entries) {
      if (entry.key < groups.length && entry.value < groups[entry.key].options.length) {
        sum += groups[entry.key].options[entry.value].extraMinor;
      }
    }
    return sum;
  }

  /// هل بقيت مجموعة إجبارية بلا اختيار؟ الزبون لا يضيف للسلة قبل اختيارها
  bool get _requiredMissing {
    final groups = _groups;
    for (int i = 0; i < groups.length; i++) {
      if (groups[i].requiredGroup && !_selectedOptions.containsKey(i)) return true;
    }
    return false;
  }

  Widget _tierChip(String label, int price, String minQty, bool isActive) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: isActive ? A2Z.primaryOf(context).withValues(alpha: 0.10) : A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: isActive ? A2Z.primaryOf(context) : A2Z.lineOf(context), width: isActive ? 1.5 : 1.0),
      ),
      child: Text(
        '$label: ${Money.fmt(price)} ر.ي ($minQty)',
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: isActive ? FontWeight.w900 : FontWeight.w600,
          color: isActive ? A2Z.primaryOf(context) : A2Z.inkOf(context),
        ),
      ),
    );
  }

  /// جدول الحسبة الأمامي — 3 خطوات قادمة كي يرى الزبون السعر قبل الإضافة
  Widget _priceTable(Product p) {
    final rows = <Widget>[];
    for (int i = 0; i < 3; i++) {
      final q = _qty + i;
      final perStep = p.effectivePriceForQty(q) + _extrasTotal;
      final active = i == 0;
      rows.add(Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: [
            Expanded(
              flex: 2,
              child: Text(
                p.stepsLabel(q),
                style: TextStyle(fontSize: 11.5, fontWeight: active ? FontWeight.w900 : FontWeight.w600, color: active ? A2Z.primaryOf(context) : A2Z.inkOf(context)),
              ),
            ),
            Expanded(
              flex: 2,
              child: Text(
                '${Money.fmt(perStep)} ر.ي / ${p.unit}',
                style: TextStyle(fontSize: 11.5, fontWeight: active ? FontWeight.w900 : FontWeight.w600, color: active ? A2Z.primaryOf(context) : A2Z.inkOf(context)),
              ),
            ),
            Expanded(
              flex: 2,
              child: Text(
                '${Money.fmt(perStep * q)} ر.ي',
                textAlign: TextAlign.left,
                style: TextStyle(fontSize: 11.5, fontWeight: active ? FontWeight.w900 : FontWeight.w600, color: active ? A2Z.primaryOf(context) : A2Z.inkOf(context)),
              ),
            ),
          ],
        ),
      ));
    }
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: A2Z.softBgOf(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: A2Z.lineOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('جدول الحسبة — السعر يتغير مع الكمية تلقائياً:', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: A2Z.primaryOf(context))),
          const SizedBox(height: 4),
          ...rows,
        ],
      ),
    );
  }

  // v16.13: صورة مصغرة لتشكيلة المنتج (لون + صورة)
  Widget _variantThumb(BuildContext context, {required String image, required String label, required bool selected, required VoidCallback onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: 64,
        margin: const EdgeInsets.only(left: 6),
        child: Column(
          children: [
            Container(
              width: 54,
              height: 54,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: selected ? A2Z.primaryOf(context) : A2Z.lineOf(context), width: selected ? 2 : 1),
              ),
              child: Builder(
                builder: (ctx) {
                  try {
                    return Image.memory(base64Decode(image.split(',').last), fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Center(child: Icon(Icons.broken_image_outlined, size: 18)));
                  } catch (_) {
                    return const Center(child: Icon(Icons.broken_image_outlined, size: 18));
                  }
                },
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label.isEmpty ? 'تشكيلة' : label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: selected ? A2Z.primaryOf(context) : A2Z.ink3Of(context)),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.product;
    // v16.21 (E2E): سعر الوحدة الفعلي مع العرض النشط — التشكيلة تفوز ثم العرض
    // ثم الأساس — كان زر «أضف للسلة» يعرض السعر الأساسي بينما المجموع
    // الفرعي يُحسب بسعر العرض (تضارب ظاهر للزبون)
    final int? offerUnit = (_selectedVariant == null && _offer != null)
        ? (() {
            final explicit = _offer!.offerPrice;
            if (explicit != null && explicit > 0 && explicit < p.advertisedUnitPrice) return explicit;
            final pct = _offer!.discountPercent;
            if (pct > 0) {
              final derived = p.advertisedUnitPrice - (p.advertisedUnitPrice * pct ~/ 100);
              if (derived > 0 && derived < p.advertisedUnitPrice) return derived;
            }
            return null;
          })()
        : null;
    final perStep = (_variantUnitMinor ?? offerUnit ?? p.effectivePriceForQty(_qty)) + _extrasTotal; // v16.14: سعر التشكيلة المختارة
    final total = perStep * _qty;
    final tierLabel = p.tierLabelForQty(_qty);
    // تحويل الجملة تلقائي: الزبون لا يختار المستوى — الكمية هي التي تختاره
    final saved = _qty > 1 && p.tierLabelForQty(_qty) != p.tierLabelForQty(_qty - 1);
    final groups = _groups;
    final maxSteps = _hasVariants
        ? (_selectedVariant?.stockSteps ?? 0)
        : (p.tracksQuantity ? p.stock : 1 << 30); // v16.14: مخزون التشكيلة

    // ---------- v16.12 وضع «بالسعر» للمنتجات بالوزن (نمط الوقود) ----------
    final priceSteps = _priceModeSteps;
    final priceActual = _priceModeActualTotal;
    final priceMode = _isWeightProduct && _orderMode == 'price';
    // الكمية النهائية المضافة: من المبلغ في وضع السعر وإلا من العداد
    final effectiveSteps = priceMode ? (priceSteps ?? _qty) : _qty;
    final effectiveTotal = priceMode ? (priceActual ?? perStep * _qty) : total;

    return Container(
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: const EdgeInsets.all(20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // صورة المنتج الكبيرة — الصورة الملتقطة أولاً (v16.11) — أو صورة
            // التشكيلة المختارة من الزبون (v16.13)
            ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: SizedBox(
                height: 200,
                width: double.infinity,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ProductMediaImage(
                      category: p.category,
                      name: p.name,
                      size: 200,
                      borderRadius: 0,
                      dataImage: _pickedVariantImage ?? ((p.displayImage.startsWith('data:') || p.displayImage.startsWith('http')) ? p.displayImage : null),
                    ),
                    // v16.24 (طلب العميل الصريح): أُزيلت شارة حالة التوفر أعلى الصورة
                    // («متوفر»/«قارب على النفاد»/«انتهت الكمية») — الزبون يطلب فقط
                    // دون أي معلومة عن الكميات؛ خدمات الحجز تُعرف من زر «احجز موعد».
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // v16.13: صور التشكيلات والألوان الأخرى — الضغط يستبدل الصورة الرئيسية
            if (p.variantPhotos.isNotEmpty)
              SizedBox(
                height: 74,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  reverse: true,
                  children: [
                    if (_pickedVariantImage != null)
                      _variantThumb(
                        context,
                        image: _pickedVariantImage!,
                        label: 'المختار',
                        selected: true,
                        onTap: () => setState(() => _pickedVariantImage = null),
                      ),
                    for (final vp in p.variantPhotos)
                      _variantThumb(
                        context,
                        image: vp.image,
                        label: vp.color,
                        selected: _pickedVariantImage == vp.image,
                        onTap: () => setState(() => _pickedVariantImage = vp.image),
                      ),
                    // v16.14: صور التشكيلات من المحرك الجديد — الضغط يختار التشكيلة
                    for (final v in _variants.where((v) => v.image.isNotEmpty))
                      _variantThumb(
                        context,
                        image: v.image,
                        label: v.label,
                        selected: _pickedVariantImage == v.image,
                        onTap: () => setState(() {
                          v.options.forEach((k, val) {
                            if (val.isNotEmpty) _selected[k] = val;
                          });
                          _pickedVariantImage = v.image;
                        }),
                      ),
                  ],
                ),
              ),
            if (p.variantPhotos.isNotEmpty || _variants.any((v) => v.image.isNotEmpty)) const SizedBox(height: 12),

            // ---------- v16.15 عارض 360 درجة — صور حول المنتج بدوران تلقائي ----------
            if (_spinReady)
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: A2Z.lineOf(context)), color: A2Z.softBgOf(context)),
                child: Column(
                  children: [
                    GestureDetector(
                      onTap: () => setState(() => _spinPlaying = !_spinPlaying),
                      child: ClipRRect(
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(15)),
                        child: SizedBox(
                          height: 230,
                          width: double.infinity,
                          child: ProductMediaImage(
                            category: p.category,
                            name: p.name,
                            size: 230,
                            borderRadius: 0,
                            dataImage: p.images[_spinFrame.clamp(0, p.images.length - 1)],
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                      child: Row(
                        children: [
                          Icon(
                            _spinPlaying ? Icons.pause_circle_outline_rounded : Icons.play_circle_outline_rounded,
                            size: 22,
                            color: A2Z.primaryOf(context),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: SliderTheme(
                              data: SliderTheme.of(context).copyWith(trackHeight: 3, thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8)),
                              child: Slider(
                                value: _spinFrame.toDouble(),
                                min: 0,
                                max: (p.images.length - 1).toDouble(),
                                divisions: p.images.length - 1,
                                activeColor: A2Z.primaryOf(context),
                                onChanged: (v) => setState(() {
                                  _spinFrame = v.round();
                                  _spinPlaying = false;
                                }),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '360° — ${_spinFrame + 1}/${p.images.length}',
                            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: A2Z.ink3Of(context)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    p.displayName,
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: A2Z.inkOf(context)),
                  ),
                ),
                // v16.15: السعر قبل/بعد الخصم — التشكيلة المختارة تفوز على العرض
                if (_offer != null && _offer!.offerPrice != null && (_selectedVariant == null))
                  Text(
                    '${Money.fmt(p.advertisedUnitPrice)} ر.ي',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: A2Z.ink3Of(context), decoration: TextDecoration.lineThrough),
                  ),
                Text(
                  '${Money.fmt(_selectedVariant == null && _offer?.offerPrice != null && _offer!.offerPrice! < p.advertisedUnitPrice ? _offer!.offerPrice! : (_variantUnitMinor ?? p.advertisedUnitPrice))} ر.ي',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    color: _selectedVariant == null && _offer?.offerPrice != null && _offer!.offerPrice! < p.advertisedUnitPrice
                        ? a2zToneColors(context, A2ZTone.danger).fg
                        : A2Z.primaryOf(context),
                  ),
                ),
              ],
            ),
            // v16.15: تواريخ العرض تحت السعر
            if (_selectedVariant == null && _offer != null && (_offer!.expiresAt).isNotEmpty)
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Text(
                  'العرض ساري حتى ${_offer!.expiresAt.substring(0, 10)}${_offer!.badgeText.isNotEmpty ? ' • ${_offer!.badgeText}' : ''}',
                  style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: a2zToneColors(context, A2ZTone.warning).fg),
                ),
              ),

            // v16.14: محددات التشكيلة — لون/مقاس/حجم… حسب محاور القالب
            if (_variantsLoaded && _hasVariants) ...[
              const SizedBox(height: 12),
              // دورة 25 (مواصفة التوحيد): اختيار محور التشكيلة (المقاس/اللون…)
              // كان صف شرائح لكل محور — قائمة منسدلة لكل محور.
              for (final axis in _variantAxes)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Builder(
                    builder: (context) {
                      final values = {
                        for (final v in _variants) v.options[axis] ?? ''
                      }.where((e) => e.isNotEmpty).toList();
                      final current = _selected[axis] ?? '';
                      return DropdownButtonFormField<String>(
                        key: ValueKey('variant-axis-$axis-$current'),
                        initialValue: values.contains(current) ? current : null,
                        isExpanded: true,
                        borderRadius: BorderRadius.circular(14),
                        decoration: InputDecoration(
                          labelText: axis,
                          hintText: 'اختر $axis',
                          filled: true,
                          fillColor: A2Z.softBgOf(context),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        items: [
                          for (final val in values)
                            DropdownMenuItem(
                              value: val,
                              child: Text(val),
                            ),
                        ],
                        onChanged: (v) {
                          if (v == null) return;
                          setState(() => _selected[axis] = v);
                        },
                      );
                    },
                  ),
                ),
              if (_variantOutOfStock)
                Text('هذه التشكيلة غير متوفرة حالياً — اختر تشكيلة أخرى', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: A2Z.destructiveOf(context))),
            ],
            // v16.14: جدول مواصفات المنتج من حقول القالب (خامة/ماركة/ضمان/أبعاد…)
            if (p.attributes.isNotEmpty)
              Container(
                margin: const EdgeInsets.only(top: 10),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: A2Z.softBgOf(context), borderRadius: BorderRadius.circular(14), border: Border.all(color: A2Z.lineOf(context))),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('المواصفات', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, color: A2Z.inkOf(context))),
                    const SizedBox(height: 6),
                    for (final e in p.attributes.entries)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 3),
                        child: Row(
                          children: [
                            Text(e.key, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: A2Z.ink3Of(context))),
                            const Spacer(),
                            Flexible(
                              child: Text(
                                e.value,
                                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: A2Z.inkOf(context)),
                                textAlign: TextAlign.end,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            if (saved) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: A2Z.okSoftOf(context),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: A2Z.okOf(context).withValues(alpha: 0.32)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.savings_rounded, size: 15, color: A2Z.ok),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'وفرت لأنك طلبت $tierLabel — انخفض السعر تلقائياً إلى ${Money.fmt(p.effectivePriceForQty(_qty))} ر.ي للـ${p.unit}',
                        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, color: A2Z.okOf(context)),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if ((p.hasWholesale || p.hasBulk) && !p.hasSpecialPrice) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: A2Z.softBgOf(context),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: A2Z.lineOf(context)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.auto_graph, size: 14, color: A2Z.primaryOf(context)),
                        const SizedBox(width: 6),
                        Text(
                          'شرائح خصم الكميات (ينخفض السعر آلياً حسب الكمية):',
                          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 11, color: A2Z.inkOf(context)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        _tierChip('تجزئة', p.price, p.hasWholesale ? '1-${p.unitsNumText(p.stepsToUnits(p.wholesaleMinQty - 1))}' : 'أي كمية', _qty < (p.hasWholesale ? p.wholesaleMinQty : 1 << 30)),
                        if (p.hasWholesale)
                          _tierChip('جملة', p.wholesalePrice, 'من ${p.minWholesaleUnitsText}', _qty >= p.wholesaleMinQty && (!p.hasBulk || _qty < p.bulkMinQty)),
                        if (p.hasBulk)
                          _tierChip('جملة الجملة', p.bulkPrice, 'من ${p.minBulkUnitsText}', _qty >= p.bulkMinQty),
                      ],
                    ),
                  ],
                ),
              ),
            ],

            // ---------- خيارات المنتج — طريقة التسعير حسب الخيارات ----------
            if (groups.isNotEmpty) ...[
              const SizedBox(height: 10),
              for (int gi = 0; gi < groups.length; gi++)
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: _selectedOptions.containsKey(gi) ? A2Z.primaryOf(context).withValues(alpha: 0.08) : A2Z.softBgOf(context),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _selectedOptions.containsKey(gi) ? A2Z.primaryOf(context) : A2Z.lineOf(context), width: _selectedOptions.containsKey(gi) ? 1.4 : 1),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            groups[gi].title,
                            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900, color: A2Z.inkOf(context)),
                          ),
                          const SizedBox(width: 6),
                          if (groups[gi].requiredGroup)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                              decoration: BoxDecoration(color: A2Z.badSoftOf(context), borderRadius: BorderRadius.circular(4)),
                              child: Text('إجباري', style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.w900, color: A2Z.destructiveOf(context))),
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (int oi = 0; oi < groups[gi].options.length; oi++)
                            InkWell(
                              borderRadius: BorderRadius.circular(10),
                              onTap: () => setState(() {
                                if (_selectedOptions[gi] == oi) {
                                  _selectedOptions.remove(gi);
                                } else {
                                  _selectedOptions[gi] = oi;
                                }
                              }),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                decoration: BoxDecoration(
                                  color: _selectedOptions[gi] == oi ? A2Z.primaryOf(context).withValues(alpha: 0.10) : A2Z.surfaceOf(context),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: _selectedOptions[gi] == oi ? A2Z.primaryOf(context) : A2Z.lineOf(context), width: _selectedOptions[gi] == oi ? 1.5 : 1),
                                ),
                                child: Text(
                                  '${groups[gi].options[oi].name}${groups[gi].options[oi].extraMinor > 0 ? ' +${Money.fmt(groups[gi].options[oi].extraMinor)}' : ''}',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: _selectedOptions[gi] == oi ? FontWeight.w900 : FontWeight.w600,
                                    color: _selectedOptions[gi] == oi ? A2Z.primaryOf(context) : A2Z.inkOf(context),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              if (_requiredMissing)
                Text(
                  'اختر ${groups.where((g) => g.requiredGroup).length} خيار إجباري قبل الإضافة للسلة — السعر النهائي = الأساسي + مجموع الخيارات',
                  style: TextStyle(fontSize: 10.5, color: A2Z.warnOf(context)),
                ),
            ],

            const SizedBox(height: 8),
            Row(
              children: [
                Icon(MediaHelpers.getCategoryIcon(p.category), size: 14, color: A2Z.ink3Of(context)),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    '${p.category} • ${widget.store.name}',
                    style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context)),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const Spacer(),
                Text(
                  p.pricingType == 'WEIGHT'
                      ? 'السعر: ${Money.fmt(p.unitPrice)} ر.ي / ${p.unit}'
                      : 'الوحدة: ${p.unit}',
                  style: const TextStyle(fontSize: 11.5, color: A2Z.ink2, fontWeight: FontWeight.w700),
                ),
              ],
            ),
            // v16.31 (طلب العميل): بلا وصف → لا نص تسويقي عام («منتج فاخر طازج»
            // كان يظهر لمنتج الملابس وغيرها) — الوصف يُعرض فقط إن كتبه التاجر
            if (p.description != null) ...[
              const SizedBox(height: 8),
              Text(
                p.description!,
                style: const TextStyle(fontSize: 13, color: A2Z.ink2, height: 1.5),
              ),
            ],
            if (p.isTimeBased) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: a2zToneColors(context, A2ZTone.primary).bg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: a2zToneColors(context, A2ZTone.primary).border),
                ),
                child: Row(
                  children: [
                    Icon(Icons.schedule_rounded, size: 15, color: a2zToneColors(context, A2ZTone.primary).fg),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        ServiceAvailability.parse(p.availableTimesJson)?.humanLabel() ?? 'أوقات التوفر تُحدد بالاتفاق مع التاجر عبر الحجز',
                        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: a2zToneColors(context, A2ZTone.primary).fg),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (p.isOnDemand) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: a2zToneColors(context, A2ZTone.primary).bg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: a2zToneColors(context, A2ZTone.primary).border),
                ),
                child: Text(
                  '🔄 متوفر عند الطلب — نموذج A2Z: يُجهّز المنتج عند طلبك، اطلب وسيتم التوفير',
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: a2zToneColors(context, A2ZTone.primary).fg),
                ),
              ),
            ],
            if (p.stepUnits != 1 && !p.isTimeBased) ...[
              const SizedBox(height: 10),
              _priceTable(p),
            ],

            // ---------- v16.12: البيع بالسعر (نمط الوقود) + أوامر المنتجات ----------
            // للمنتجات بالكيلو: الزبون إما بالكمية، أو يكتب المبلغ الذي يدفعه
            // (مثل حق الوقود) فيحسب النظام الكمية المساوية بالجرام فوراً،
            // مع خيار كتابة الأمر أو إدخاله صوتياً بالمايك — «بالفين سمك».
            if (_isWeightProduct && !p.isTimeBased) ...[
              const SizedBox(height: 12),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'qty', label: Text('بالكمية', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900))),
                  ButtonSegment(value: 'price', label: Text('بالسعر — كم تدفع؟', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900))),
                ],
                selected: {_orderMode},
                onSelectionChanged: (sel) => setState(() => _orderMode = sel.first),
                style: SegmentedButton.styleFrom(
                  selectedBackgroundColor: A2Z.primaryOf(context).withValues(alpha: 0.14),
                  selectedForegroundColor: A2Z.primaryOf(context),
                ),
              ),
              if (priceMode) ...[
                const SizedBox(height: 10),
                TextField(
                  controller: _amountCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: 'المبلغ الذي تدفعه (ر.ي)',
                    hintText: 'مثال: 2000 — يحسب لك النظام الكمية فوراً',
                    prefixIcon: const Icon(Icons.payments_outlined, size: 19),
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                if (priceSteps != null && priceActual != null) ...[
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: A2Z.okSoftOf(context),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: A2Z.okOf(context).withValues(alpha: 0.32)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.scale_rounded, size: 15, color: A2Z.okOf(context)),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'تحصل على: ${p.stepsLabel(priceSteps)}${p.unit.contains('كيلو') || p.unit.contains('كجم') ? ' (${(priceSteps * p.stepUnits * 1000).round()} جرام)' : ''}',
                                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900, color: A2Z.okOf(context)),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          priceActual != Money.parse(_amountCtrl.text)
                              ? 'القيمة الفعلية: ${Money.fmt(priceActual)} ر.ي — تقريب لأقرب ${p.stepsLabel(1)}${p.effectivePriceForQty(priceSteps) != p.price ? ' • ${p.tierLabelForQty(priceSteps)}' : ''}'
                              : p.tierLabelForQty(priceSteps),
                          style: TextStyle(fontSize: 10.5, color: A2Z.okOf(context)),
                        ),
                        if (p.tracksQuantity && priceSteps > maxSteps)
                          Text('تتجاوز المتاح حالياً — خفّف الكمية أو المبلغ', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: A2Z.destructiveOf(context))),
                      ],
                    ),
                  ),
                ] else
                  Text(
                    'أقل قيمة ممكنة: ${Money.fmt(p.effectivePriceForQty(1))} ر.ي = ${p.stepsLabel(1)} — اكتب أمرك صوتياً بالمايك أو نصياً',
                    style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context)),
                  ),
              ],

              // أمر الزبون: كتابة أو صوت — ينتقل مع المنتج إلى التاجر
              const SizedBox(height: 10),
              TextField(
                controller: _noteCtrl,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: 'أمرك للتاجر — كتابة أو صوت',
                  hintText: 'مثال: بالفين سمك أو فواكه…',
                  prefixIcon: const Icon(Icons.chat_bubble_outline_rounded, size: 18),
                  suffixIcon: IconButton(
                    tooltip: _listening ? 'إيقاف التسجيل' : 'تحدث الآن — أمر صوتي',
                    icon: _listening
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(
                            Icons.mic_rounded,
                            size: 22,
                            color: _speechReady ? A2Z.destructiveOf(context) : A2Z.ink3Of(context),
                          ),
                    onPressed: _toggleMic,
                  ),
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              if (_listening)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text('🎙️ اسمعك الآن… تحدث بوضوح: «بالفين سمك» أو «خمس ألف فواكه»', style: TextStyle(fontSize: 10.5, color: A2Z.destructiveOf(context), fontWeight: FontWeight.w800)),
                ),
              if (_detectedAmount != null && _noteCtrl.text.trim().isNotEmpty) ...[
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: a2zToneColors(context, A2ZTone.primary).bg,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: a2zToneColors(context, A2ZTone.primary).border),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.smart_toy_rounded, size: 15, color: A2Z.royalBlue),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'اكتُشف المبلغ «$_detectedAmount ر.ي» من أمرك${_orderMode == 'price' && priceSteps != null ? ' — الكمية المحسوبة: ${p.stepsLabel(priceSteps)}' : ''}',
                          style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: a2zToneColors(context, A2ZTone.primary).fg),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
            const SizedBox(height: 16),

            // ---------- شريط الكمية والإضافة — قواعد v16.11 + v16.12 ----------
            // v16.24 (طلب العميل الصريح): أُزيل فرع «انتهت الكمية» المقفل بالكامل —
            // الزبون يرى مسار الطلب الطبيعي دائماً ولا يعرف شيئاً عن الكميات؛
            // إن نفد المنتج فعلاً يرفض المحرك الإضافة برسالة واضحة وقت الطلب.
            if (p.hasSpecialPrice) ...[
              // السعر الخاص: زر طلب بدل الإضافة — التاجر يرد بسعره
              Row(
                children: [
                  Container(
                    decoration: BoxDecoration(
                      color: A2Z.softBgOf(context),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: A2Z.lineOf(context)),
                    ),
                    child: Row(
                      children: [
                        IconButton(
                          tooltip: 'تقليل الكمية',
                          icon: const Icon(Icons.remove),
                          onPressed: _qty > 1 ? () => setState(() => _qty--) : null,
                        ),
                        Text(p.stepsLabel(_qty), style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: A2Z.inkOf(context))),
                        IconButton(
                          tooltip: 'زيادة الكمية',
                          icon: const Icon(Icons.add),
                          onPressed: _qty < maxSteps ? () => setState(() => _qty++) : null,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () => widget.onSpecialRequest(_qty),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: A2ZTokens.of(context).warning,
                        foregroundColor: Theme.of(context).brightness == Brightness.dark ? Colors.black : Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      ),
                      icon: const Icon(Icons.local_offer_outlined, size: 20),
                      label: const Text('اطلب سعر خاص', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'أرسل الكمية والتاجر يرد عليك بسعر خاص — التفاوض مباشر بينكما',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 10.5, color: a2zToneColors(context, A2ZTone.warning).fg),
              ),
            ] else if (p.isTimeBased) ...[
              // الخدمة: حجز موعد — لا عداد كمية
              ElevatedButton.icon(
                onPressed: widget.onBook,
                style: ElevatedButton.styleFrom(
                  backgroundColor: A2Z.primaryOf(context),
                  foregroundColor: Theme.of(context).colorScheme.onPrimary,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
                icon: const Icon(Icons.event_available_rounded, size: 20),
                label: const Text('احجز موعد', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13)),
              ),
            ] else ...[
              Row(
                children: [
                  if (priceMode && priceSteps != null)
                    // وضع بالسعر: الكمية حُسبت من المبلغ — نمط الوقود
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: A2Z.okSoftOf(context),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: A2Z.okOf(context).withValues(alpha: 0.32)),
                      ),
                      child: Column(
                        children: [
                          Text('الكمية المحسوبة', style: TextStyle(fontSize: 9, color: A2Z.ink3Of(context))),
                          Text(p.stepsLabel(priceSteps), style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900, color: A2Z.okOf(context))),
                          Text('${Money.fmt(p.effectivePriceForQty(priceSteps))} ر.ي / ${p.unit}', style: TextStyle(fontSize: 9, color: A2Z.inkSoftOf(context))),
                        ],
                      ),
                    )
                  else
                    Container(
                      decoration: BoxDecoration(
                        color: A2Z.softBgOf(context),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: A2Z.lineOf(context)),
                      ),
                      child: Row(
                        children: [
                          IconButton(
                            tooltip: 'تقليل الكمية — لا ينزل أقل من ${p.stepsLabel(1)}',
                            icon: const Icon(Icons.remove),
                            onPressed: _qty > 1 ? () => setState(() => _qty--) : null,
                          ),
                          Text(p.stepsLabel(_qty), style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: A2Z.inkOf(context))),
                          IconButton(
                            tooltip: 'زيادة الكمية بخطوة ${p.stepUnits}',
                            icon: const Icon(Icons.add),
                            onPressed: _qty < maxSteps ? () => setState(() => _qty++) : null,
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: (_requiredMissing || (priceMode && priceSteps == null) || _variantOutOfStock)
                          ? null
                          : () {
                              widget.onUpdateQty(effectiveSteps, _noteCtrl.text.trim(), variantId: _selectedVariant?.id ?? 0);
                            },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: A2Z.primaryOf(context),
                        foregroundColor: Theme.of(context).colorScheme.onPrimary,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      ),
                      icon: const Icon(Icons.shopping_bag_outlined, size: 20),
                      label: Text(
                        _requiredMissing
                            ? 'اختر الخيارات الإجبارية أولاً'
                            : _variantOutOfStock
                                ? 'هذه التشكيلة نفدت — اختر أخرى'
                                : (priceMode && priceSteps == null)
                                    ? 'اكتب المبلغ الذي تدفعه'
                                : 'أضف للسلة • ${Money.fmt(effectiveTotal)} ر.ي (${p.stepsLabel(effectiveSteps)})',
                        style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5),
                      ),
                    ),
                  ),
                ],
              ),
              if (priceMode && priceSteps != null && _noteCtrl.text.trim().isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    'أمرك «${_noteCtrl.text.trim()}» سيصل للتاجر مع بند الطلب',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 10.5, color: A2Z.inkSoftOf(context)),
                  ),
                ),
              // v16.21 (اختبار UI): طلب سعر خاص متاح لكل المنتجات عند الشراء
              // بالكمية — يفتح الدردشة مباشرة ليتفاوض مع فريق المتجر (طلب العميل)
              if (!priceMode)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.chat_bubble_outline_rounded, size: 13, color: A2Z.ink3Of(context)),
                      const SizedBox(width: 4),
                      InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => widget.onSpecialRequest(_qty),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                          child: Text(
                            'تريد كمية أكبر؟ اطلب سعراً خاصاً في الدردشة ←',
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: A2Z.primaryOf(context), decoration: TextDecoration.underline, decorationColor: A2Z.primaryOf(context).withValues(alpha: 0.4)),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
