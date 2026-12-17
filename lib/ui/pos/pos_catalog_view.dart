// ============================================================
// A2Z HORIZON — كتالوج نقطة البيع (POS) ولوحة السلة والماسح الضوئي للباركود
// مطابقة تامة 100% مع Next.js: pos-catalog.tsx & pos-portal.tsx
// ============================================================
import 'dart:async';
import 'package:flutter/foundation.dart' show kDebugMode, kIsWeb;
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:provider/provider.dart';
import '../../state/app_state.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../common/media_helpers.dart';
import '../common/widgets.dart';

class PosCartLine {
  final Product product;
  int qty;

  PosCartLine({required this.product, this.qty = 1});

  int get total => product.price * qty;
}

/// كتالوج نقطة البيع الكامل: تصنيفات + بحث + شبكة سريعة + صور
class PosCatalogPanel extends StatefulWidget {
  final List<Product> products;
  final Map<int, int> cartQty;
  final ValueChanged<Product> onAddToCart;
  final VoidCallback onOpenScanner;

  const PosCatalogPanel({
    super.key,
    required this.products,
    required this.cartQty,
    required this.onAddToCart,
    required this.onOpenScanner,
  });

  @override
  State<PosCatalogPanel> createState() => _PosCatalogPanelState();
}

class _PosCatalogPanelState extends State<PosCatalogPanel> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _selectedCategory = '__ALL__';
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _searchCtrl.addListener(() {
      setState(() => _searchQuery = _searchCtrl.text.trim().toLowerCase());
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Map<String, int> get _categories {
    final map = <String, int>{};
    for (final p in widget.products) {
      final cat = p.category.isNotEmpty ? p.category : 'عام';
      map[cat] = (map[cat] ?? 0) + 1;
    }
    return map;
  }

  List<Product> get _filteredProducts {
    return widget.products.where((p) {
      final cat = p.category.isNotEmpty ? p.category : 'عام';
      final matchesCategory = _selectedCategory == '__ALL__' || cat == _selectedCategory;
      final matchesSearch = _searchQuery.isEmpty ||
          p.name.toLowerCase().contains(_searchQuery) ||
          (p.barcode.isNotEmpty && p.barcode.toLowerCase().contains(_searchQuery)) ||
          p.category.toLowerCase().contains(_searchQuery);
      return matchesCategory && matchesSearch;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final cats = _categories;
    final filtered = _filteredProducts;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // شريط البحث والماسح
        Row(
          children: [
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  // خلفية سمة (كانت بيضاء ثابتة → الحقل غير مرئي في الوضع الداكن)
                  color: A2Z.surfaceOf(context),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: A2Z.lineOf(context)),
                  boxShadow: const [
                    BoxShadow(color: Color(0x080A1F44), blurRadius: 8, offset: Offset(0, 2)),
                  ],
                ),
                child: TextField(
                  controller: _searchCtrl,
                  style: TextStyle(color: A2Z.inkOf(context), fontSize: 13),
                  decoration: InputDecoration(
                    hintText: 'ابحث بالاسم أو الباركود أو الفئة...',
                    hintStyle: TextStyle(fontSize: 12.5, color: A2Z.ink3Of(context)),
                    prefixIcon: const Icon(Icons.search, color: A2Z.primary, size: 20),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.close, size: 16),
                            tooltip: 'مسح البحث',
                            onPressed: () => _searchCtrl.clear(),
                          )
                        : null,
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [Color(0xFF1976D2), Color(0xFF0D47A1)]),
                borderRadius: BorderRadius.circular(14),
                boxShadow: const [
                  BoxShadow(color: Color(0x331976D2), blurRadius: 8, offset: Offset(0, 3)),
                ],
              ),
              // حجم ثابت 46dp يطابق ارتفاع حقل البحث (كان زر 48dp يتجاوز الحقل ويبدو متداخلاً معه)
              child: IconButton(
                style: IconButton.styleFrom(fixedSize: const Size(46, 46), padding: EdgeInsets.zero, tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                onPressed: widget.onOpenScanner,
                icon: const Icon(Icons.qr_code_scanner, color: Colors.white, size: 22),
                tooltip: 'إدخال الباركود',
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),

        // شرائح الفئات
        if (cats.isNotEmpty)
          SizedBox(
            // 44dp: حد اللمس الأدنى (كانت الشرائح 38dp فلا تُنقر بسهولة)
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: FilterChip(
                    label: Text('الكل (${widget.products.length})'),
                    selected: _selectedCategory == '__ALL__',
                    onSelected: (_) => setState(() => _selectedCategory = '__ALL__'),
                    selectedColor: const Color(0xFFD1E4FF),
                    labelStyle: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                      color: _selectedCategory == '__ALL__' ? const Color(0xFF0D47A1) : A2Z.inkSoftOf(context),
                    ),
                    // حافة سمة (كانت رمادية ثابتة بارزة في الوضع الداكن)
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(
                        color: _selectedCategory == '__ALL__' ? const Color(0xFF1976D2) : A2Z.lineOf(context),
                      ),
                    ),
                  ),
                ),
                ...cats.entries.map((entry) {
                  final isSelected = _selectedCategory == entry.key;
                  return Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: FilterChip(
                      label: Text('${entry.key} (${entry.value})'),
                      selected: isSelected,
                      onSelected: (_) => setState(() => _selectedCategory = entry.key),
                      selectedColor: const Color(0xFFD1E4FF),
                      labelStyle: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                        color: isSelected ? const Color(0xFF0D47A1) : A2Z.inkSoftOf(context),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(
                          color: isSelected ? const Color(0xFF1976D2) : A2Z.lineOf(context),
                        ),
                      ),
                    ),
                  );
                }),
              ],
            ),
          ),
        const SizedBox(height: 12),

        // شبكة المنتجات
        if (filtered.isEmpty)
          Container(
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              color: A2Z.surfaceOf(context),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: A2Z.lineOf(context)),
            ),
            child: Column(
              children: [
                Icon(Icons.search_off, size: 44, color: A2Z.ink3Of(context)),
                const SizedBox(height: 8),
                Text(
                  _searchQuery.isNotEmpty ? 'لا نتائج مطابقة لـ «$_searchQuery»' : 'لا أصناف في هذه الفئة',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                ),
                const SizedBox(height: 4),
                Text('جرّب تغيير كلمة البحث أو اختيار تصنيف آخر', style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context))),
              ],
            ),
          )
        else
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              childAspectRatio: 0.88,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
            ),
            itemCount: filtered.length,
            itemBuilder: (context, index) {
              final cs = Theme.of(context).colorScheme;
              final p = filtered[index];
              final inCart = widget.cartQty[p.id] ?? 0;
              final isOutOfStock = p.stock <= 0;
              final isLowStock = !isOutOfStock && p.stock <= 5;

              return InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: isOutOfStock ? null : () => widget.onAddToCart(p),
                child: Container(
                  decoration: BoxDecoration(
                    color: inCart > 0 ? cs.primary.withValues(alpha: 0.08) : A2Z.surfaceOf(context),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: inCart > 0 ? cs.primary : A2Z.lineOf(context),
                      width: inCart > 0 ? 1.8 : 1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: inCart > 0 ? const Color(0x1A1976D2) : const Color(0x0A0A1F44),
                        blurRadius: 8,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Stack(
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // صورة المنتج
                            Expanded(
                              child: Center(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child: Opacity(
                                    opacity: isOutOfStock ? 0.45 : 1.0,
                                    child: ProductMediaImage(
                                      name: p.name,
                                      category: p.category,
                                      size: 80,
                                      // v16.24: الصورة الحقيقية للمنتج أولاً — بدل الاحتياطية
                                      dataImage: (p.displayImage.startsWith('data:') || p.displayImage.startsWith('http')) ? p.displayImage : null,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),

                            // اسم المنتج
                            Text(
                              p.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 13,
                                color: isOutOfStock ? A2Z.ink3Of(context) : A2Z.inkOf(context),
                              ),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 2),

                            // السعر
                            Text(
                              '${Money.fmt(p.price)} ر.ي',
                              style: TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 14,
                                // لون سمة (الأزرق الداكن الثابت كان ضعيف التباين في الوضع الليلي)
                                color: cs.primary,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 2),

                            // حالة المخزون
                            Text(
                              isOutOfStock
                                  ? 'غير متوفر'
                                  : isLowStock
                                      ? 'متبقي ${p.stock} فقط'
                                      : 'متوفر ${p.stock} قطعة',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: isOutOfStock
                                    ? A2Z.destructiveOf(context)
                                    : isLowStock
                                        ? const Color(0xFFD97706)
                                        : const Color(0xFF10B981),
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),

                      // شارة السلة
                      if (inCart > 0)
                        Positioned(
                          top: 8,
                          left: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: const Color(0xFF1976D2),
                              borderRadius: BorderRadius.circular(12),
                              boxShadow: const [
                                BoxShadow(color: Color(0x331976D2), blurRadius: 4, offset: Offset(0, 2)),
                              ],
                            ),
                            child: Text(
                              '$inCart',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w900,
                                fontSize: 11,
                              ),
                            ),
                          ),
                        ),

                      // شارة نفاد الكمية
                      if (isOutOfStock)
                        Positioned(
                          top: 8,
                          right: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFEE2E2),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              'نفد',
                              style: TextStyle(
                                color: Color(0xFFEF4444),
                                fontWeight: FontWeight.w800,
                                fontSize: 10,
                              ),
                            ),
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
}

/// لوحة السلة التفاعلية (Toast-POS Style Cart)
class PosCartPanel extends StatefulWidget {
  final List<PosCartLine> cart;
  final ValueChanged<int> onIncrement;
  final ValueChanged<int> onDecrement;
  final ValueChanged<int> onRemove;
  final VoidCallback onClear;
  final VoidCallback onCheckout;

  const PosCartPanel({
    super.key,
    required this.cart,
    required this.onIncrement,
    required this.onDecrement,
    required this.onRemove,
    required this.onClear,
    required this.onCheckout,
  });

  @override
  State<PosCartPanel> createState() => _PosCartPanelState();
}

class _PosCartPanelState extends State<PosCartPanel> {
  bool _confirmClear = false;
  Timer? _clearTimer;

  void _handleClearTap() {
    if (_confirmClear) {
      _clearTimer?.cancel();
      setState(() => _confirmClear = false);
      widget.onClear();
    } else {
      setState(() => _confirmClear = true);
      _clearTimer?.cancel();
      _clearTimer = Timer(const Duration(milliseconds: 2600), () {
        if (mounted) setState(() => _confirmClear = false);
      });
    }
  }

  @override
  void dispose() {
    _clearTimer?.cancel();
    super.dispose();
  }

  int get _totalItems => widget.cart.fold(0, (sum, item) => sum + item.qty);
  int get _subtotal => widget.cart.fold(0, (sum, item) => sum + item.total);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: cs.primary.withValues(alpha: 0.25)),
        boxShadow: const [
          BoxShadow(color: Color(0x0D0A1F44), blurRadius: 14, offset: Offset(0, 4)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // رأس السلة (خلفية سمة بدل لون فاتح ثابت)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: cs.surfaceContainerHighest.withValues(alpha: 0.45),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
              border: Border(bottom: BorderSide(color: A2Z.lineOf(context))),
            ),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [Color(0xFF1976D2), Color(0xFF0D47A1)]),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.shopping_cart, color: Colors.white, size: 20),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('سلة الطلب', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
                      Text(
                        widget.cart.isNotEmpty
                            ? '$_totalItems قطعة في ${widget.cart.length} أصناف'
                            : 'انقر على الأصناف من الكتالوج لإضافتها',
                        style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context)),
                      ),
                    ],
                  ),
                ),
                if (widget.cart.isNotEmpty)
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _confirmClear ? const Color(0xFFDC2626) : const Color(0xFF64748B),
                      side: BorderSide(color: _confirmClear ? const Color(0xFFFCA5A5) : const Color(0xFFCBD5E1)),
                      minimumSize: const Size(64, 44),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    onPressed: _handleClearTap,
                    child: Text(_confirmClear ? 'تأكيد المسح؟' : 'مسح'),
                  ),
              ],
            ),
          ),

          // محتوى السلة
          if (widget.cart.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
              child: Column(
                children: [
                  Icon(Icons.shopping_basket_outlined, size: 48, color: Color(0xFFCBD5E1)),
                  SizedBox(height: 8),
                  Text('السلة فارغة حالياً', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: A2Z.inkSoftOf(context))),
                  SizedBox(height: 2),
                  Text('اختر أصنافاً من القائمة لبدء تحصيل الفاتورة', style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context))),
                ],
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: const EdgeInsets.symmetric(vertical: 8),
              itemCount: widget.cart.length,
              separatorBuilder: (_, __) => const Divider(height: 1, indent: 14, endIndent: 14),
              itemBuilder: (context, index) {
                final line = widget.cart[index];
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Row(
                    children: [
                      // الصورة المصغرة
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: ProductMediaImage(
                          name: line.product.name,
                          category: line.product.category,
                          size: 40,
                          // v16.24: الصورة الحقيقية للمنتج أولاً — بدل الاحتياطية
                          dataImage: (line.product.displayImage.startsWith('data:') || line.product.displayImage.startsWith('http')) ? line.product.displayImage : null,
                        ),
                      ),
                      const SizedBox(width: 10),

                      // الاسم والإجمالي في سطر، وأدوات الكمية والإزالة في سطر ثانٍ
                      // بأهداف لمس 44dp (كانت أزراراً مضغوطة 36×32 في سطر واحد ضيق)
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    line.product.name,
                                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '${Money.fmt(line.total)} ر.ي',
                                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: cs.primary),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text('سعر الوحدة ${Money.fmt(line.product.price)} ر.ي', style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context))),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                IconButton(
                                  style: IconButton.styleFrom(fixedSize: const Size(44, 44), padding: EdgeInsets.zero),
                                  icon: const Icon(Icons.remove_circle_outline, size: 22, color: Color(0xFF64748B)),
                                  tooltip: 'إنقاص الكمية',
                                  onPressed: () => widget.onDecrement(line.product.id),
                                ),
                                SizedBox(
                                  width: 36,
                                  child: Text(
                                    '${line.qty}',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14, height: 1.2),
                                  ),
                                ),
                                IconButton(
                                  style: IconButton.styleFrom(fixedSize: const Size(44, 44), padding: EdgeInsets.zero),
                                  icon: const Icon(Icons.add_circle, size: 22, color: Color(0xFF1976D2)),
                                  tooltip: 'زيادة الكمية',
                                  onPressed: line.qty >= line.product.stock ? null : () => widget.onIncrement(line.product.id),
                                ),
                                const Spacer(),
                                TextButton.icon(
                                  style: TextButton.styleFrom(
                                    foregroundColor: const Color(0xFF94A3B8),
                                    minimumSize: const Size(44, 44),
                                    padding: const EdgeInsets.symmetric(horizontal: 10),
                                  ),
                                  onPressed: () => widget.onRemove(line.product.id),
                                  icon: const Icon(Icons.delete_outline, size: 18),
                                  label: const Text('إزالة', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),

          // ملخص الحساب والإجمالي (خلفية سمة)
          if (widget.cart.isNotEmpty)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: cs.surfaceContainerHighest.withValues(alpha: 0.45),
                borderRadius: const BorderRadius.vertical(bottom: Radius.circular(20)),
                border: Border(top: BorderSide(color: A2Z.lineOf(context))),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('المجموع الفرعي:', style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context))),
                      Text('${Money.fmt(_subtotal)} ر.ي', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('الإجمالي المستحق:', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
                      Text(
                        '${Money.fmt(_subtotal)} ر.ي',
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 17,
                          color: cs.primary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF1976D2),
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      onPressed: widget.onCheckout,
                      icon: const Icon(Icons.receipt_long, size: 20),
                      label: Text(
                        'تحصيل الطلب (${Money.fmt(_subtotal)} ر.ي)',
                        style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// نافذة محاكي وماسح الباركود بالكاميرا مع شعاع الليزر الذهبي
class PosBarcodeScannerDialog extends StatefulWidget {
  final List<Product> availableProducts;
  final ValueChanged<Product> onProductScanned;

  const PosBarcodeScannerDialog({
    super.key,
    required this.availableProducts,
    required this.onProductScanned,
  });

  @override
  State<PosBarcodeScannerDialog> createState() => _PosBarcodeScannerDialogState();
}

class _PosBarcodeScannerDialogState extends State<PosBarcodeScannerDialog> with SingleTickerProviderStateMixin {
  late AnimationController _laserAnim;
  final TextEditingController _manualBarcodeCtrl = TextEditingController();
  // v16.13 (طلب العميل 8/12): كاميرا حقيقية في نقطة البيع — والقارئ البلوتوث
  // (HID) يعمل كما كان: يكتب في الحقل ويرسل Enter فتُضاف السلعة فوراً —
  // الكاشير لا يحتاج رفع الجهاز على كل منتج
  bool _cameraOn = false;
  MobileScannerController? _camCtrl;
  DateTime _lastScanAt = DateTime(2000);

  @override
  void initState() {
    super.initState();
    _laserAnim = AnimationController(vsync: this, duration: const Duration(seconds: 2))..repeat(reverse: true);
  }

  @override
  void dispose() {
    _laserAnim.dispose();
    _manualBarcodeCtrl.dispose();
    _camCtrl?.dispose();
    super.dispose();
  }

  void _toggleCamera() {
    if (_cameraOn) {
      _camCtrl?.dispose();
      _camCtrl = null;
    } else {
      _camCtrl = MobileScannerController(facing: CameraFacing.back);
    }
    setState(() => _cameraOn = !_cameraOn);
  }

  Future<void> _onBarcodeDetected(BarcodeCapture capture) async {
    final now = DateTime.now();
    if (now.difference(_lastScanAt).inMilliseconds < 1500) return;
    final codes = capture.barcodes.map((b) => b.rawValue ?? '').where((c) => c.trim().isNotEmpty).toList();
    if (codes.isEmpty) return;
    _lastScanAt = now;
    final code = codes.first.trim();
    // v16.14: باركود التشكيلة أولاً ثم باركود المنتج — والسلة تستلم التشكيلة
    var match = widget.availableProducts.where((p) => p.barcode == code).firstOrNull;
    ProductVariant? variant;
    if (match == null) {
      final hit = await context.read<AppState>().repo.variantByBarcode(code, storeId: widget.availableProducts.isNotEmpty ? widget.availableProducts.first.storeId : null);
      match = hit.$1;
      variant = hit.$2;
    }
    if (!mounted) return;
    if (match != null) {
      _camCtrl?.dispose();
      _camCtrl = null;
      setState(() => _cameraOn = false);
      if (variant != null) {
        toast(context, 'التشكيلة: ${variant.label}', warning: true);
      }
      _triggerScan(match);
    } else {
      toast(context, 'الصنف غير موجود في أصناف هذا المتجر ($code)', error: true);
    }
  }

  void _triggerScan(Product p) {
    widget.onProductScanned(p);
    Navigator.of(context).pop();
  }

  /// مطابقة النص المُدخل (باركود / SKU / اسم / رقم) مع أصناف المتجر
  void _scan() {
    final text = _manualBarcodeCtrl.text.trim();
    if (text.isEmpty) return;
    final match = widget.availableProducts
        .where((p) => (p.barcode.isNotEmpty && p.barcode.contains(text)) || p.name.contains(text) || '${p.id}' == text)
        .firstOrNull;
    if (match != null) {
      _triggerScan(match);
    } else {
      toast(context, 'لم يتم العثور على صنف يطابق هذا الباركود', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(16),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 420),
        decoration: BoxDecoration(
          color: A2Z.surfaceOf(context),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: A2Z.primaryOf(context).withValues(alpha: 0.3)),
          boxShadow: const [
            BoxShadow(color: Color(0x66000000), blurRadius: 24, offset: Offset(0, 10)),
          ],
        ),
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // الرأس
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: A2Z.primaryOf(context).withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: A2Z.primaryOf(context)),
                  ),
                  child: Icon(Icons.qr_code_scanner, color: A2Z.primaryOf(context), size: 20),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'ماسح الباركود',
                        style: TextStyle(color: A2Z.inkOf(context), fontWeight: FontWeight.w900, fontSize: 15),
                      ),
                      Text(
                        kIsWeb
                            ? 'اكتب الباركود أو اسم الصنف أدناه ثم اضغط Enter — المسح بالكاميرا من تطبيق الجوال'
                            : 'مسدّس الباركود بلوتوث يكتب في الحقل ويرسل تلقائياً — أو امسح بكاميرا الجهاز',
                        style: TextStyle(color: A2Z.ink3Of(context), fontSize: 11),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: Icon(Icons.close, color: A2Z.inkSoftOf(context)),
                  tooltip: 'إغلاق',
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // v16.13: زر تفعيل الكاميرا الحقيقية (الجوال/الآيباد) — بديل القارئ البلوتوث
            if (!kIsWeb)
              OutlinedButton.icon(
                onPressed: _toggleCamera,
                icon: Icon(_cameraOn ? Icons.camera_alt_outlined : Icons.photo_camera_rounded, size: 17),
                label: Text(_cameraOn ? 'إيقاف الكاميرا' : 'تفعيل كاميرا المسح', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900)),
              ),
            if (!kIsWeb && _cameraOn) ...[
              const SizedBox(height: 10),
              Container(
                height: 200,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: A2Z.primaryOf(context), width: 1.2)),
                child: Stack(
                  children: [
                    MobileScanner(controller: _camCtrl, onDetect: _onBarcodeDetected),
                    IgnorePointer(
                      child: Center(
                        child: Container(
                          width: 200,
                          height: 110,
                          decoration: BoxDecoration(border: Border.all(color: Colors.white.withValues(alpha: 0.9), width: 2), borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),

            // الويب: لا كاميرا ولا قارئ — إطار الليزر الوهمي كان يوحي بأن الكاميرا تعمل
            if (kIsWeb)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: A2Z.softBgOf(context),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: A2Z.lineOf(context)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.keyboard_rounded, color: A2Z.primaryOf(context), size: 22),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'المسح بالكاميرا والقارئ البلوتوث يعملان من تطبيق الجوال/التابلت — في المتصفح اكتب الباركود أو اسم الصنف في الحقل بالأسفل ثم اضغط Enter',
                        style: TextStyle(fontSize: 12, color: A2Z.inkSoftOf(context), height: 1.5),
                      ),
                    ),
                  ],
                ),
              )
            else
            // إطار المسح الضوئي مع الليزر
            Container(
              height: 180,
              decoration: BoxDecoration(
                color: const Color(0xFF030712),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFF1E293B)),
              ),
              child: Stack(
                children: [
                  // شبكة التصويب
                  Center(
                    child: Container(
                      width: 140,
                      height: 100,
                      decoration: BoxDecoration(
                        border: Border.all(color: const Color(0xFFF59E0B), width: 2),
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),

                  // شعاع الليزر المتحرك
                  AnimatedBuilder(
                    animation: _laserAnim,
                    builder: (context, _) {
                      return Positioned(
                        top: 40 + (_laserAnim.value * 100),
                        left: 40,
                        right: 40,
                        child: Container(
                          height: 3,
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              colors: [Colors.transparent, Color(0xFFFF5252), Colors.transparent],
                            ),
                            boxShadow: [
                              BoxShadow(color: Color(0xFFFF5252), blurRadius: 6, spreadRadius: 1),
                            ],
                          ),
                        ),
                      );
                    },
                  ),

                  const Positioned(
                    bottom: 12,
                    left: 0,
                    right: 0,
                    child: Text(
                      'امسح بمسدّس الباركود أو أدخل الرمز يدوياً بالأسفل',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white60, fontSize: 11, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // إدخال يدوي للباركود
            Container(
              decoration: BoxDecoration(
                color: A2Z.softBgOf(context),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: A2Z.lineOf(context)),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: TextField(
                controller: _manualBarcodeCtrl,
                autofocus: true,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _scan(),
                style: TextStyle(color: A2Z.inkOf(context), fontSize: 13),
                decoration: InputDecoration(
                  hintText: 'أدخل الباركود أو SKU يدوياً...',
                  hintStyle: TextStyle(color: A2Z.mutedOf(context), fontSize: 12),
                  border: InputBorder.none,
                  suffixIcon: IconButton(
                    icon: Icon(Icons.arrow_forward, color: A2Z.primaryOf(context), size: 18),
                    tooltip: 'بحث عن الصنف',
                    onPressed: _scan,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),

            // محاكاة سريعة لأصناف المتجر — وضع التطوير فقط
            if (kDebugMode) ...[
              Text(
                'أصناف المتجر للمحاكاة الفورية (وضع التطوير فقط):',
                style: TextStyle(color: A2Z.ink3Of(context), fontSize: 11, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: widget.availableProducts.take(6).map((p) {
                  return ActionChip(
                    avatar: const Icon(Icons.qr_code, size: 14, color: Color(0xFF60A5FA)),
                    label: Text('${p.name} (${Money.fmt(p.price)} ر.ي)'),
                    backgroundColor: A2Z.softBgOf(context),
                    labelStyle: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                      side: const BorderSide(color: Color(0xFF334155)),
                    ),
                    onPressed: () => _triggerScan(p),
                  );
                }).toList(),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
