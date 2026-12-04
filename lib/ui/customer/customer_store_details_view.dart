// ============================================================
// A2Z HORIZON — شاشة تفاصيل المتجر وقائمة المنتجات والاستفسارات (Screen 31)
// مطابقة دقيقة 1:1 لـ StoreView و StoreInquiriesModal في client-market.tsx
// صور منتقاة عالية الدقة بدلاً من الإيموجي وأيقونات فلاتر أصلية راقية
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/geo_qr_views.dart';
import '../common/media_helpers.dart';
import '../common/widgets.dart';
import 'customer_checkout_view.dart';
import 'customer_self_shopping_scanner_dialog.dart';
import 'store_chat_page.dart';
import 'gas_station_fuel_fill_card.dart';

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

  @override
  void initState() {
    super.initState();
    _loadData();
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
    List<Map<String, Object?>> cart = [];
    if (app.me != null) {
      cart = await app.orders.cartDetailed(app.me!.id);
    }
    if (!mounted) return;
    setState(() {
      _products = prods;
      _sections = sections;
      _cartItems = cart;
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
      final p = (item['price'] as int?) ?? 0;
      final q = (item['qty'] as int?) ?? 0;
      total += p * q;
    }
    return total;
  }

  Future<void> _updateQty(int productId, int newQty) async {
    final app = context.read<AppState>();
    if (app.me == null) return;
    try {
      await app.orders.setCartQty(app.me!.id, productId, newQty);
      final updatedCart = await app.orders.cartDetailed(app.me!.id);
      if (!mounted) return;
      setState(() => _cartItems = updatedCart);
      app.bump();
    } catch (e) {
      if (!mounted) return;
      toast(context, e.toString(), error: true);
    }
  }

  Future<void> _addToCart(int productId) async {
    final app = context.read<AppState>();
    if (app.me == null) {
      toast(context, 'يرجى تسجيل الدخول أولاً لإضافة منتجات إلى السلة', error: true);
      return;
    }
    try {
      await app.orders.addToCart(app.me!.id, productId, 1);
      final updatedCart = await app.orders.cartDetailed(app.me!.id);
      if (!mounted) return;
      setState(() => _cartItems = updatedCart);
      app.bump();
      toast(context, 'أُضيف إلى السلة بنجاح ✓');
    } catch (e) {
      if (!mounted) return;
      toast(context, e.toString(), error: true);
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

  void _openInquiriesSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _StoreInquiriesSheet(store: widget.store),
    );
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
                  customerLat: widget.store.lat != null ? widget.store.lat! + 0.015 : null,
                  customerLng: widget.store.lng != null ? widget.store.lng! + 0.012 : null,
                  customerAddress: 'موقعك التقديري',
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'يوصل المتجر حتى ${widget.store.deliveryRadiusKm} كم من موقعه — الدائرة الزرقاء توضح نطاق التغطية',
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
        onAdd: () {
          Navigator.pop(ctx);
          _addToCart(p.id);
        },
        onUpdateQty: (q) {
          Navigator.pop(ctx);
          _updateQty(p.id, q);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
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
                                  const Icon(Icons.verified, color: Colors.amber, size: 20),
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
                                    const Icon(Icons.star, color: Colors.amber, size: 14),
                                    const SizedBox(width: 2),
                                    Text(
                                      widget.store.rating.toStringAsFixed(1),
                                      style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w900),
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          ),
                        ),
                        // زر استفسار الكاشير
                        ElevatedButton.icon(
                          onPressed: _openInquiriesSheet,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.white.withValues(alpha: 0.95),
                            foregroundColor: A2Z.navyDark,
                            elevation: 4,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          ),
                          icon: const Icon(Icons.chat_bubble_outline, size: 16, color: A2Z.royalBlue),
                          label: const Text('استفسار', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12)),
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
                            const Icon(Icons.delivery_dining, color: A2Z.royalBlue, size: 18),
                            const SizedBox(width: 6),
                            if (widget.store.minFreeDelivery > 0)
                              Text(
                                'توصيل مجاني للطلبات فوق ${Money.fmt(widget.store.minFreeDelivery)} ر.ي',
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF166534)),
                              )
                            else
                              Text(
                                'رسوم التوصيل: ${Money.fmt(100000)} ر.ي',
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: A2Z.inkOf(context)),
                              ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'نطاق التغطية: حتى ${widget.store.deliveryRadiusKm} كم • وقت التجهيز المتوقع 20-35 دقيقة',
                          style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context)),
                        ),
                      ],
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: _openStoreMap,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: A2Z.royalBlue,
                      side: const BorderSide(color: Color(0xFFBFDBFE)),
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
                    return GestureDetector(
                      onTap: () => setState(() => _selectedCategory = cat),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        decoration: BoxDecoration(
                          color: active ? A2Z.royalBlue : A2Z.surfaceOf(context),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: active ? A2Z.royalBlue : A2Z.lineOf(context)),
                          boxShadow: active
                              ? [BoxShadow(color: A2Z.royalBlue.withValues(alpha: 0.25), blurRadius: 8, offset: const Offset(0, 3))]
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
                                  color: active ? Colors.white : A2Z.ink3Of(context),
                                ),
                              const SizedBox(width: 6),
                            ],
                            Text(
                              cat,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: active ? FontWeight.w900 : FontWeight.w700,
                                color: active ? Colors.white : A2Z.inkOf(context),
                              ),
                            ),
                            if (cat != 'الكل') ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                decoration: BoxDecoration(
                                  color: active ? Colors.white.withValues(alpha: 0.25) : (isSection ? A2Z.royalBlue.withValues(alpha: 0.08) : const Color(0xFFF1F5F9)),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  '$count',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w900,
                                    color: active ? Colors.white : A2Z.ink3Of(context),
                                  ),
                                ),
                              ),
                            ],
                          ],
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
                      const Icon(Icons.search_off_rounded, size: 64, color: Color(0xFFCBD5E1)),
                      const SizedBox(height: 12),
                      Text(
                        _searchQuery.isNotEmpty ? 'لا نتائج مطابقة لـ «$_searchQuery»' : 'لا منتجات متوفرة في هذه الفئة',
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: A2Z.ink2),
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
                          color: qty > 0 ? const Color(0xFF93C5FD) : A2Z.lineOf(ctx),
                          width: qty > 0 ? 1.5 : 1.0,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: qty > 0 ? A2Z.royalBlue.withValues(alpha: 0.05) : Colors.black.withValues(alpha: 0.02),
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
                              // صورة المنتج
                              Stack(
                                children: [
                                  ProductMediaImage(
                                    category: p.category,
                                    name: p.name,
                                    size: 80,
                                    borderRadius: 14,
                                  ),
                                  if (p.stock <= 5 && p.stock > 0)
                                    Positioned(
                                      top: 4,
                                      right: 4,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: Colors.amber[700],
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          'آخر ${p.stock}!',
                                          style: const TextStyle(color: Colors.white, fontSize: 8.5, fontWeight: FontWeight.w900),
                                        ),
                                      ),
                                    ),
                                  if (p.stock <= 0)
                                    Positioned.fill(
                                      child: Container(
                                        decoration: BoxDecoration(
                                          color: Colors.black54,
                                          borderRadius: BorderRadius.circular(14),
                                        ),
                                        alignment: Alignment.center,
                                        child: const Text(
                                          'نفد المخزون',
                                          style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w900),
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
                                      p.name,
                                      style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: A2Z.inkOf(context)),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      p.description ?? '${p.category} عالي الجودة',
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
                                            Text(
                                              '${Money.fmt(p.price)} ر.ي',
                                              style: const TextStyle(
                                                color: A2Z.royalBlue,
                                                fontWeight: FontWeight.w900,
                                                fontSize: 14,
                                              ),
                                            ),
                                            if (p.hasWholesale || p.hasBulk) ...[
                                              const SizedBox(height: 3),
                                              Wrap(
                                                spacing: 4,
                                                children: [
                                                  if (p.hasWholesale)
                                                    Container(
                                                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                                      decoration: BoxDecoration(color: const Color(0xFFF0FDF4), borderRadius: BorderRadius.circular(4), border: Border.all(color: const Color(0xFFBBF7D0))),
                                                      child: Text('جملة: ${Money.fmt(p.wholesalePrice)} (+${p.wholesaleMinQty})', style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: Color(0xFF166534))),
                                                    ),
                                                  if (p.hasBulk)
                                                    Container(
                                                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                                      decoration: BoxDecoration(color: const Color(0xFFFAF5FF), borderRadius: BorderRadius.circular(4), border: Border.all(color: const Color(0xFFE9D5FF))),
                                                      child: Text('جملة الجملة: ${Money.fmt(p.bulkPrice)} (+${p.bulkMinQty})', style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: Color(0xFF7E22CE))),
                                                    ),
                                                ],
                                              ),
                                            ],
                                          ],
                                        ),
                                        if (qty == 0)
                                          ElevatedButton(
                                            onPressed: p.stock > 0 ? () => _addToCart(p.id) : null,
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor: A2Z.royalBlue,
                                              foregroundColor: Colors.white,
                                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                              elevation: 0,
                                            ),
                                            child: Text(
                                              p.stock > 0 ? '+ أضف' : 'نفد',
                                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                                            ),
                                          )
                                        else
                                          Container(
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFEFF6FF),
                                              borderRadius: BorderRadius.circular(12),
                                              border: Border.all(color: const Color(0xFFBFDBFE)),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                IconButton(
                                                  tooltip: 'تقليل الكمية',
                                                  icon: const Icon(Icons.remove, size: 16, color: A2Z.royalBlue),
                                                  onPressed: () => _updateQty(p.id, qty - 1),
                                                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                                                  padding: EdgeInsets.zero,
                                                ),
                                                Text(
                                                  '$qty',
                                                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.inkOf(ctx)),
                                                ),
                                                IconButton(
                                                  tooltip: 'زيادة الكمية',
                                                  icon: const Icon(Icons.add, size: 16, color: A2Z.royalBlue),
                                                  onPressed: qty < p.stock ? () => _addToCart(p.id) : null,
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
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: A2Z.royalBlue,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              '$_cartCount',
                              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12),
                            ),
                          ),
                          const SizedBox(width: 12),
                          const Text(
                            'عرض السلة وإتمام الطلب',
                            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14),
                          ),
                        ],
                      ),
                      Text(
                        '${Money.fmt(_cartTotalYer)} ر.ي',
                        style: const TextStyle(
                          color: Color(0xFFFDE047),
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

/// ورقة استفسارات المتجر مع الكاشير (Store Inquiries BottomSheet)
class _StoreInquiriesSheet extends StatefulWidget {
  final Store store;

  const _StoreInquiriesSheet({required this.store});

  @override
  State<_StoreInquiriesSheet> createState() => _StoreInquiriesSheetState();
}

class _StoreInquiriesSheetState extends State<_StoreInquiriesSheet> {
  final TextEditingController _msgCtrl = TextEditingController();
  bool _sending = false;
  bool _sentSuccess = false;
  List<StoreInquiry> _myInquiries = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadMyInquiries();
  }

  @override
  void dispose() {
    _msgCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadMyInquiries() async {
    final app = context.read<AppState>();
    final list = await app.repo.userInquiries(userId: app.me!.id, storeId: widget.store.id);
    if (!mounted) return;
    setState(() {
      _myInquiries = list;
      _loading = false;
    });
  }

  Future<void> _send() async {
    final text = _msgCtrl.text.trim();
    if (text.length < 2) return;
    setState(() => _sending = true);
    final app = context.read<AppState>();
    final r = await app.repo.createInquiry(
      storeId: widget.store.id,
      userId: app.me!.id,
      message: text,
    );
    if (!mounted) return;
    setState(() {
      _sending = false;
      if (r.ok) {
        _sentSuccess = true;
        _msgCtrl.clear();
      }
    });
    if (r.ok) {
      _loadMyInquiries();
      Future.delayed(const Duration(seconds: 4), () {
        if (mounted) setState(() => _sentSuccess = false);
      });
    } else {
      toast(context, r.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.85,
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.only(
        top: 20,
        left: 20,
        right: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header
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
                      child: const Icon(Icons.chat_outlined, color: A2Z.royalBlue, size: 20),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'استفسار — ${widget.store.name}',
                            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            'سؤالك يصل للكاشير مباشرة وتصلك الإجابة هنا',
                            style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'إغلاق',
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
          const SizedBox(height: 16),

          if (_sentSuccess)
            Container(
              margin: const EdgeInsets.only(bottom: 14),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF0FDF4),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFBBF7D0)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.check_circle, color: Color(0xFF16A34A), size: 20),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'وصل استفسارك للكاشير — ستصلك الإجابة في الإشعارات وقائمتك هنا',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF166534)),
                    ),
                  ),
                ],
              ),
            ),

          // حقل إرسال الاستفسار
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: A2Z.softBgOf(context),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: A2Z.lineOf(context)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _msgCtrl,
                  maxLines: 3,
                  maxLength: 500,
                  style: TextStyle(color: A2Z.inkOf(context), fontSize: 13),
                  decoration: InputDecoration(
                    hintText: 'اكتب سؤالك للمتجر... مثال: هل الطبق الفلاني متوفر اليوم؟ كم مدة التوصيل لمنطقتي؟',
                    hintStyle: TextStyle(fontSize: 12, color: A2Z.ink3Of(context)),
                    border: InputBorder.none,
                    counterText: '',
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    ValueListenableBuilder<TextEditingValue>(
                      valueListenable: _msgCtrl,
                      builder: (_, val, __) => Text(
                        '${val.text.length}/500',
                        style: TextStyle(fontSize: 10, color: A2Z.ink3Of(context)),
                      ),
                    ),
                    ElevatedButton(
                      onPressed: _sending ? null : _send,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: A2Z.royalBlue,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      ),
                      child: _sending
                          ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Text('إرسال الاستفسار ←', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // سجل الاستفسارات السابقة
          const Text(
            'استفساراتك السابقة لهذا المتجر:',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: A2Z.ink2),
          ),
          const SizedBox(height: 8),

          Expanded(
            child: _loading
                ? const Center(child: LoadingView())
                : _myInquiries.isEmpty
                    ? Center(
                        child: Text(
                          'لا توجد استفسارات سابقة لهذا المتجر',
                          style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context).withValues(alpha: 0.8)),
                        ),
                      )
                    : ListView.separated(
                        itemCount: _myInquiries.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (ctx, i) {
                          final inq = _myInquiries[i];
                          final isAnswered = inq.status == 'ANSWERED' || inq.reply != null;
                          return Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: const Color(0xFFE2E8F0)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        inq.message,
                                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: A2Z.inkOf(context)),
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: isAnswered ? const Color(0xFFDCFCE7) : const Color(0xFFFEF3C7),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        isAnswered ? 'تم الرد ✓' : 'قيد الانتظار',
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w900,
                                          color: isAnswered ? const Color(0xFF166534) : const Color(0xFFB45309),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                if (inq.reply != null && inq.reply!.isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFF0FDF4),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(color: const Color(0xFFDCFCE7)),
                                    ),
                                    child: Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Icon(Icons.storefront_rounded, size: 12, color: A2Z.okOf(context)),
                                        Expanded(
                                          child: Text(
                                            inq.reply!,
                                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF166534)),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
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
}

/// ورقة تفاصيل المنتج المنبثقة (Product Detail Sheet)
class _ProductDetailSheet extends StatefulWidget {
  final Product product;
  final Store store;
  final int initialQty;
  final VoidCallback onAdd;
  final ValueChanged<int> onUpdateQty;

  const _ProductDetailSheet({
    required this.product,
    required this.store,
    required this.initialQty,
    required this.onAdd,
    required this.onUpdateQty,
  });

  @override
  State<_ProductDetailSheet> createState() => _ProductDetailSheetState();
}

class _ProductDetailSheetState extends State<_ProductDetailSheet> {
  late int _qty;

  @override
  void initState() {
    super.initState();
    _qty = widget.initialQty > 0 ? widget.initialQty : 1;
  }

  Widget _tierChip(String label, int price, String minQty, bool isActive) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: isActive ? const Color(0xFFEFF6FF) : Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: isActive ? A2Z.royalBlue : const Color(0xFFCBD5E1), width: isActive ? 1.5 : 1.0),
      ),
      child: Text(
        '$label: ${Money.fmt(price)} ر.ي ($minQty)',
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: isActive ? FontWeight.w900 : FontWeight.w600,
          color: isActive ? A2Z.royalBlue : A2Z.ink2,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final effectivePrice = widget.product.effectivePriceForQty(_qty);
    final tierLabel = widget.product.tierLabelForQty(_qty);
    final total = effectivePrice * _qty;
    return Container(
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // صورة المنتج الكبيرة
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: SizedBox(
              height: 200,
              width: double.infinity,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ProductMediaImage(
                    category: widget.product.category,
                    name: widget.product.name,
                    size: 200,
                    borderRadius: 0,
                  ),
                  Positioned(
                    top: 10,
                    right: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: widget.product.stock > 5
                            ? const Color(0xFFDCFCE7)
                            : widget.product.stock > 0
                                ? const Color(0xFFFEF3C7)
                                : const Color(0xFFFEE2E2),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        widget.product.stock > 5
                            ? 'متوفر (${widget.product.stock})'
                            : widget.product.stock > 0
                                ? 'آخر ${widget.product.stock} قطع!'
                                : 'نفد المخزون',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w900,
                          color: widget.product.stock > 5
                              ? const Color(0xFF166534)
                              : widget.product.stock > 0
                                  ? const Color(0xFFB45309)
                                  : const Color(0xFF991B1B),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  widget.product.name,
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: A2Z.inkOf(context)),
                ),
              ),
              Text(
                '${Money.fmt(widget.product.price)} ر.ي',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: A2Z.royalBlue),
              ),
            ],
          ),
          if (widget.product.hasWholesale || widget.product.hasBulk) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.auto_graph, size: 14, color: A2Z.royalBlue),
                      const SizedBox(width: 6),
                      Text(
                        'شرائح خصم الكميات (ينخفض السعر آلياً حسب الكمية):',
                        style: TextStyle(fontWeight: FontWeight.w800, fontSize: 11, color: Colors.grey.shade800),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      _tierChip('تجزئة', widget.product.price, '1-${widget.product.hasWholesale ? widget.product.wholesaleMinQty - 1 : 0}', _qty < widget.product.wholesaleMinQty),
                      if (widget.product.hasWholesale)
                        _tierChip('جملة', widget.product.wholesalePrice, 'من ${widget.product.wholesaleMinQty}', _qty >= widget.product.wholesaleMinQty && (!widget.product.hasBulk || _qty < widget.product.bulkMinQty)),
                      if (widget.product.hasBulk)
                        _tierChip('جملة الجملة', widget.product.bulkPrice, 'من ${widget.product.bulkMinQty}', _qty >= widget.product.bulkMinQty),
                    ],
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 6),
          Row(
            children: [
              Icon(MediaHelpers.getCategoryIcon(widget.product.category), size: 14, color: A2Z.ink3Of(context)),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  '${widget.product.category} • ${widget.store.name}',
                  style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context)),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const Spacer(),
              Text(
                'الوحدة: ${widget.product.unit} ${widget.product.unitPackQty > 1 ? "(العبوة ${widget.product.unitPackQty} حبة)" : ""}',
                style: const TextStyle(fontSize: 11.5, color: A2Z.ink2, fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            widget.product.description ?? 'منتج فاخر طازج ومعد بأعلى معايير الجودة في مطابخ ومتاجر ${widget.store.name}.',
            style: const TextStyle(fontSize: 13, color: A2Z.ink2, height: 1.5),
          ),
          const SizedBox(height: 20),

          // شريط الكمية والإضافة
          Row(
            children: [
              Container(
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'تقليل الكمية',
                      icon: const Icon(Icons.remove),
                      onPressed: _qty > 1 ? () => setState(() => _qty--) : null,
                    ),
                    Text('$_qty', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: A2Z.inkOf(context))),
                    IconButton(
                      tooltip: 'زيادة الكمية',
                      icon: const Icon(Icons.add),
                      onPressed: _qty < widget.product.stock ? () => setState(() => _qty++) : null,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: widget.product.stock > 0
                      ? () {
                          widget.onUpdateQty(_qty);
                        }
                      : null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: A2Z.royalBlue,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                  icon: const Icon(Icons.shopping_bag_outlined, size: 20),
                  label: Text(
                    'أضف $_qty للسلة • ${Money.fmt(total)} ر.ي ($tierLabel)',
                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
