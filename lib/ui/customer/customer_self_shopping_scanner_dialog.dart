// ============================================================
// A2Z HORIZON — نافذة التسوق الذاتي داخل المتجر (Self-Shopping)
// v16.25: اختيار المتجر/QR + مسح الباركود بالكاميرا/القارئ + سلة التسوق
// الذاتي الحية مع التحكم بالكمية + زر التأكيد والانتقال لخيارات الدفع
// ============================================================
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:provider/provider.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';
import 'customer_checkout_view.dart';

class CustomerSelfShoppingScannerDialog extends StatefulWidget {
  final Store? store;
  final List<Product> availableProducts;
  final VoidCallback? onCartUpdated;

  const CustomerSelfShoppingScannerDialog({
    super.key,
    this.store,
    required this.availableProducts,
    this.onCartUpdated,
  });

  @override
  State<CustomerSelfShoppingScannerDialog> createState() => _CustomerSelfShoppingScannerDialogState();
}

class _CustomerSelfShoppingScannerDialogState extends State<CustomerSelfShoppingScannerDialog> {
  final TextEditingController _manualBarcodeCtrl = TextEditingController();
  final FocusNode _barcodeFocus = FocusNode();
  Product? _lastScannedProduct;
  bool _isAdding = false;
  bool _cameraOn = false;
  MobileScannerController? _camCtrl;
  DateTime _lastScanAt = DateTime(2000);

  List<Store> _stores = [];
  Store? _activeStore;
  List<Product> _storeProducts = [];
  List<Map<String, Object?>> _cartItems = [];

  @override
  void initState() {
    super.initState();
    _activeStore = widget.store;
    _storeProducts = widget.availableProducts;
    _initData();
  }

  Future<void> _initData() async {
    final app = context.read<AppState>();
    try {
      final allStores = await app.repo.stores();
      final activeStores = allStores.where((s) => s.active).toList();
      Store? resolved = _activeStore;
      if (resolved == null && app.selfShoppingStoreId != null) {
        resolved = activeStores.where((s) => s.id == app.selfShoppingStoreId).firstOrNull;
      }
      List<Product> prods = _storeProducts;
      if (resolved != null) {
        prods = await app.repo.products(resolved.id);
      }
      List<Map<String, Object?>> cart = [];
      if (app.me != null) {
        cart = await app.orders.cartDetailed(app.me!.id);
        if (resolved == null && cart.isNotEmpty) {
          final firstStoreId = cart.first['storeId'] as int?;
          if (firstStoreId != null) {
            resolved = activeStores.where((s) => s.id == firstStoreId).firstOrNull;
            if (resolved != null) {
              prods = await app.repo.products(resolved.id);
            }
          }
        }
      }
      if (!mounted) return;
      setState(() {
        _stores = activeStores;
        _activeStore = resolved;
        _storeProducts = prods;
        _cartItems = cart;
      });
    } catch (_) {}
  }

  Future<void> _selectStore(Store s) async {
    final app = context.read<AppState>();
    app.setShoppingMode('SELF_SHOPPING', selfStoreId: s.id);
    final prods = await app.repo.products(s.id);
    List<Map<String, Object?>> cart = [];
    if (app.me != null) {
      cart = await app.orders.cartDetailed(app.me!.id);
    }
    if (!mounted) return;
    setState(() {
      _activeStore = s;
      _storeProducts = prods;
      _cartItems = cart;
    });
  }

  Future<void> _refreshCart() async {
    final app = context.read<AppState>();
    if (app.me == null) return;
    final cart = await app.orders.cartDetailed(app.me!.id);
    if (!mounted) return;
    setState(() => _cartItems = cart);
  }

  @override
  void dispose() {
    _manualBarcodeCtrl.dispose();
    _barcodeFocus.dispose();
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
    if (_isAdding) return;
    final now = DateTime.now();
    if (now.difference(_lastScanAt).inMilliseconds < 1500) return;
    final codes = capture.barcodes.map((b) => b.rawValue ?? '').where((c) => c.trim().isNotEmpty).toList();
    if (codes.isEmpty) return;
    _lastScanAt = now;
    final code = codes.first.trim();

    Product? p;
    ProductVariant? v;
    for (final cand in _storeProducts) {
      if (cand.barcode == code) {
        p = cand;
        break;
      }
    }
    final app = context.read<AppState>();
    if (p == null) {
      final hit = await app.repo.variantByBarcode(code);
      p = hit.$1;
      v = hit.$2;
    }
    p ??= await app.repo.productByBarcode(code);
    if (!mounted) return;
    if (p != null) {
      try {
        HapticFeedback.mediumImpact();
      } catch (_) {}
      _camCtrl?.dispose();
      _camCtrl = null;
      setState(() => _cameraOn = false);
      if (v != null) {
        A2ZToast.success(context, 'التشكيلة: ${v.label}');
      }
      await _handleProductScanned(p);
    } else if (mounted) {
      A2ZToast.error(context, 'لا يوجد منتج بهذا الباركود ($code)');
    }
  }

  Future<void> _handleProductScanned(Product p) async {
    final app = context.read<AppState>();
    if (app.me == null) {
      A2ZToast.error(context, 'يرجى تسجيل الدخول أولاً لإضافة منتجات إلى سلة التسوق');
      return;
    }
    try {
      HapticFeedback.mediumImpact();
    } catch (_) {}
    setState(() => _isAdding = true);
    try {
      if (_activeStore == null || _activeStore!.id != p.storeId) {
        final matchedStore = _stores.where((s) => s.id == p.storeId).firstOrNull;
        if (matchedStore != null && _cartItems.isEmpty) {
          _activeStore = matchedStore;
          app.setShoppingMode('SELF_SHOPPING', selfStoreId: matchedStore.id);
        }
      } else {
        app.setShoppingMode('SELF_SHOPPING', selfStoreId: _activeStore!.id);
      }
      await app.orders.addToCart(app.me!.id, p.id, 1, deliveryMode: 'SELF_SHOPPING');
      await _refreshCart();
      if (!mounted) return;
      setState(() {
        _lastScannedProduct = p;
        _isAdding = false;
      });
      app.bump();
      widget.onCartUpdated?.call();
      A2ZToast.success(context, 'تمت إضافة «${p.name}» إلى سلة التسوق الذاتي ✓');
      _barcodeFocus.requestFocus();
    } catch (e) {
      if (!mounted) return;
      setState(() => _isAdding = false);
      final msg = e.toString();
      if (msg.contains('SELF_SHOPPING_LOCK:')) {
        final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('تغيير متجر التسوق الذاتي'),
            content: const Text('سلتك الحالية تحتوي على أصناف من متجر آخر. هل تريد إفراغها للبدء في هذا المتجر؟'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إبقاء السلة')),
              ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('إفراغ والبدء هنا')),
            ],
          ),
        );
        if (ok == true && mounted) {
          await app.orders.clearCart(app.me!.id);
          await _handleProductScanned(p);
        }
        return;
      }
      A2ZToast.error(context, 'تعذر إضافة الصنف إلى السلة — حاول مرة أخرى');
    }
  }

  Future<void> _changeQty(Map<String, Object?> it, int delta) async {
    final app = context.read<AppState>();
    if (app.me == null) return;
    final pid = (it['productId'] as int?) ?? 0;
    final vid = (it['variantId'] as int?) ?? 0;
    final cid = (it['cartId'] as int?) ?? 0;
    final cur = (it['qty'] as int?) ?? 0;
    final next = (cur + delta).clamp(0, 999);
    try {
      await app.orders.setCartQty(app.me!.id, pid, next, variantId: vid, cartId: cid);
      await _refreshCart();
      app.bump();
      widget.onCartUpdated?.call();
    } catch (e) {
      if (!mounted) return;
      A2ZToast.error(context, e.toString().replaceFirst('Exception: ', ''));
    }
  }

  void _processManualInput() {
    final text = _manualBarcodeCtrl.text.trim();
    if (text.isEmpty) return;
    final match = _storeProducts.where((p) =>
        (p.barcode.isNotEmpty && p.barcode.contains(text)) ||
        p.name.toLowerCase().contains(text.toLowerCase()) ||
        '${p.id}' == text).firstOrNull;
    if (match != null) {
      _manualBarcodeCtrl.clear();
      _handleProductScanned(match);
    } else {
      A2ZToast.error(context, 'لم يتم العثور على صنف يطابق هذا الباركود أو الرمز');
    }
  }

  int get _cartSubtotal {
    var total = 0;
    for (final it in _cartItems) {
      final p = (it['effPrice'] as int?) ?? (it['price'] as int?) ?? 0;
      final q = (it['qty'] as int?) ?? 0;
      total += p * q;
    }
    return total;
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final cs = Theme.of(context).colorScheme;
    final totalCount = _cartItems.fold<int>(0, (s, e) => s + ((e['qty'] as int?) ?? 0));

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 460, maxHeight: 720),
        decoration: BoxDecoration(
          color: cs.surface,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: cs.primary.withValues(alpha: 0.35), width: 1.5),
          boxShadow: const [
            BoxShadow(color: Color(0x55000000), blurRadius: 28, offset: Offset(0, 12)),
          ],
        ),
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // الرأس العلوي
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: cs.primary.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: cs.primary),
                  ),
                  child: Icon(Icons.qr_code_scanner, color: cs.primary, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              'التسوق الذاتي داخل المتجر',
                              style: TextStyle(color: A2Z.inkOf(context), fontWeight: FontWeight.w900, fontSize: 15.5),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: cs.primary.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text('0 رسوم توصيل',
                                style: TextStyle(color: cs.primary, fontSize: 9.5, fontWeight: FontWeight.bold)),
                          ),
                        ],
                      ),
                      Text(
                        _activeStore != null
                            ? 'متجر: ${_activeStore!.name} — امسح المنتجات وأكّد السلة للدفع'
                            : 'اختر المتجر أولاً ثم امسح باركود كل صنف',
                        style: TextStyle(color: A2Z.ink3Of(context), fontSize: 11),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'إغلاق',
                  icon: Icon(Icons.close, color: A2Z.inkSoftOf(context)),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 12),

            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // اختيار المتجر إذا لم يكن محدداً
                    if (widget.store == null && _stores.isNotEmpty) ...[
                      DropdownButtonFormField<int>(
                        key: ValueKey('selfshop-store-${_activeStore?.id}'),
                        initialValue: _activeStore?.id,
                        isExpanded: true,
                        borderRadius: BorderRadius.circular(14),
                        decoration: InputDecoration(
                          labelText: 'اختر المتجر الذي تتسوق بداخله',
                          prefixIcon: const Icon(Icons.storefront_rounded, size: 18),
                          filled: true,
                          fillColor: A2Z.softBgOf(context),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        items: [
                          for (final st in _stores)
                            DropdownMenuItem(
                              value: st.id,
                              child: Row(children: [
                                const Icon(Icons.storefront_rounded, size: 17),
                                const SizedBox(width: 8),
                                Expanded(child: Text(st.name)),
                              ]),
                            ),
                        ],
                        onChanged: (v) {
                          if (v == null) return;
                          final st = _stores.where((s) => s.id == v).firstOrNull;
                          if (st != null) _selectStore(st);
                        },
                      ),
                      const SizedBox(height: 12),
                    ],

                    if (!kIsWeb) ...[
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _toggleCamera,
                              icon: Icon(_cameraOn ? Icons.camera_alt_outlined : Icons.photo_camera_rounded, size: 18),
                              label: Text(_cameraOn ? 'إيقاف الكاميرا' : 'مسح الباركود بالكاميرا', style: const TextStyle(fontWeight: FontWeight.w900)),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      if (_cameraOn)
                        Container(
                          height: 210,
                          margin: const EdgeInsets.only(bottom: 12),
                          clipBehavior: Clip.antiAlias,
                          decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: cs.primary, width: 1.2)),
                          child: Stack(
                            children: [
                              MobileScanner(controller: _camCtrl, onDetect: _onBarcodeDetected),
                              IgnorePointer(
                                child: Center(
                                  child: Container(
                                    width: 210,
                                    height: 120,
                                    decoration: BoxDecoration(
                                      border: Border.all(color: Colors.white.withValues(alpha: 0.9), width: 2),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                ),
                              ),
                              Positioned(
                                bottom: 6,
                                left: 0,
                                right: 0,
                                child: Text('وجّه الكاميرا للباركود — يُضاف للسلة تلقائياً',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(color: Colors.white, fontSize: 10.5, shadows: [Shadow(color: Colors.black.withValues(alpha: 0.8), blurRadius: 4)])),
                              ),
                            ],
                          ),
                        ),
                    ],

                    // حقل الباركود اليدوي / القارئ
                    Container(
                      decoration: BoxDecoration(
                        color: A2Z.softBgOf(context),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: A2Z.lineOf(context)),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: TextField(
                        controller: _manualBarcodeCtrl,
                        focusNode: _barcodeFocus,
                        autofocus: true,
                        keyboardType: TextInputType.text,
                        textInputAction: TextInputAction.done,
                        style: TextStyle(color: A2Z.inkOf(context), fontSize: 13),
                        onSubmitted: (_) => _processManualInput(),
                        decoration: InputDecoration(
                          hintText: 'ادخل الباركود أو اسم الصنف أو الـ SKU...',
                          hintStyle: TextStyle(color: A2Z.mutedOf(context), fontSize: 12),
                          border: InputBorder.none,
                          prefixIcon: Icon(Icons.qr_code, color: cs.primary, size: 18),
                          suffixIcon: IconButton(
                            tooltip: 'إضافة الصنف',
                            icon: Icon(Icons.add_circle_outline_rounded, color: cs.primary, size: 20),
                            onPressed: _isAdding ? null : _processManualInput,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // أصناف المتجر للاختيار السريع
                    if (_storeProducts.isNotEmpty) ...[
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('أصناف المتجر السريعة:', style: TextStyle(color: A2Z.ink3Of(context), fontSize: 11, fontWeight: FontWeight.w800)),
                          Text('(${_storeProducts.length} صنف)', style: TextStyle(color: A2Z.mutedOf(context), fontSize: 10)),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: _storeProducts.take(8).map((p) {
                          return ActionChip(
                            avatar: Icon(SectionHead.iconForEmoji(p.emoji.isNotEmpty ? p.emoji : '📦'), size: 15, color: A2Z.primaryOf(context)),
                            label: Text('${p.name} (${Money.fmt(p.price)} ر.ي)'),
                            backgroundColor: A2Z.softBgOf(context),
                            labelStyle: TextStyle(color: A2Z.inkOf(context), fontSize: 11, fontWeight: FontWeight.w700),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                              side: BorderSide(color: A2Z.lineOf(context)),
                            ),
                            onPressed: _isAdding ? null : () => _handleProductScanned(p),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 14),
                    ],

                    // سلة التسوق الذاتي الحية داخل النافذة
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: A2Z.softBgOf(context),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: A2Z.lineOf(context)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  Icon(Icons.shopping_basket_rounded, size: 16, color: cs.primary),
                                  const SizedBox(width: 6),
                                  Text('سلة التسوق الذاتي ($totalCount)',
                                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900, color: A2Z.inkOf(context))),
                                ],
                              ),
                              if (_cartItems.isNotEmpty)
                                Text('${Money.fmt(_cartSubtotal)} ر.ي',
                                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900, color: A2Z.okOf(context), fontFamily: 'A2Z')),
                            ],
                          ),
                          const SizedBox(height: 8),
                          if (_cartItems.isEmpty)
                            Text(
                              'السلة فارغة — امسح أي منتج أو اختر من القائمة أعلاه لإضافته فوراً',
                              style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context)),
                            )
                          else
                            ..._cartItems.map((it) {
                              final p = (it['effPrice'] as int?) ?? (it['price'] as int?) ?? 0;
                              final q = (it['qty'] as int?) ?? 1;
                              final name = (it['name'] as String?) ?? '';
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 6),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(name, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: A2Z.inkOf(context)), maxLines: 1, overflow: TextOverflow.ellipsis),
                                          Text('${Money.fmt(p)} × $q = ${Money.fmt(p * q)} ر.ي',
                                              style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context))),
                                        ],
                                      ),
                                    ),
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      icon: const Icon(Icons.remove_circle_outline_rounded, size: 18),
                                      onPressed: () => _changeQty(it, -1),
                                    ),
                                    Text('$q', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12, color: A2Z.inkOf(context))),
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      icon: Icon(Icons.add_circle_outline_rounded, size: 18, color: A2Z.okOf(context)),
                                      onPressed: () => _changeQty(it, 1),
                                    ),
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      icon: const Icon(Icons.delete_outline_rounded, size: 17, color: Colors.redAccent),
                                      onPressed: () => _changeQty(it, -q),
                                    ),
                                  ],
                                ),
                              );
                            }),
                        ],
                      ),
                    ),
                    if (_lastScannedProduct != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        'آخر صنف مضاف: ${_lastScannedProduct!.name}',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: A2Z.okOf(context), fontSize: 11, fontWeight: FontWeight.w800),
                      ),
                    ],
                  ],
                ),
              ),
            ),

            if (_cartItems.isNotEmpty) ...[
              const SizedBox(height: 12),
              ElevatedButton.icon(
                onPressed: () {
                  app.setShoppingMode('SELF_SHOPPING', selfStoreId: _activeStore?.id ?? app.selfShoppingStoreId);
                  Navigator.pop(context);
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => CustomerCheckoutView(store: _activeStore)),
                  );
                },
                icon: const Icon(Icons.check_circle_outline_rounded, size: 18),
                label: Text(
                  'تأكيد السلة والانتقال للدفع (${Money.fmt(_cartSubtotal)} ر.ي)',
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: A2Z.okOf(context),
                  foregroundColor: Theme.of(context).brightness == Brightness.dark ? Colors.black : Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
