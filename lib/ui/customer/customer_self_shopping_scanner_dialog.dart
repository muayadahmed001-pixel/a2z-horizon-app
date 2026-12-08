// ============================================================
// A2Z HORIZON — إدخال باركود التسوق الذاتي للعميل
// نافذة إدخال يدوي للباركود/SKU مع قائمة أصناف المتجر (POS / Self-Shopping)
// v16.5.1: تتبع الثيم الرسمي بالكامل (فاتح/ليلي) — كانت مبنية بألوان
// ليلية صلبة فتختفي النصوص على السطح الفاتح (شكوى العميل بالصور)
// تعمل مع قارئ الباركود الفعلي (HID/كيبورد): حقل مركّز تلقائياً
// والإرسال عند Enter الذي يرسله القارئ بعد كل مسح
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
  // v16.13 (طلب العميل 8/12): الكاميرا الحقيقية — كانت النافذة إدخالاً يدوياً
  // فقط بلا كاميرا فاعتبرها العميل «الكاميرا موقفة». الآن: مسح فعلي للباركود
  // (EAN/QR) بكاميرا الجوال عبر mobile_scanner + القارئ البلوتوث كما كان
  bool _cameraOn = false;
  MobileScannerController? _camCtrl;
  DateTime _lastScanAt = DateTime(2000);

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
    if (now.difference(_lastScanAt).inMilliseconds < 1500) return; // منع التكرار عند التثبيت على الكود
    final codes = capture.barcodes.map((b) => b.rawValue ?? '').where((c) => c.trim().isNotEmpty).toList();
    if (codes.isEmpty) return;
    _lastScanAt = now;
    final code = codes.first.trim();
    // v16.14: باركود التشكيلة أولاً (يفتح صفحة المنتج مع التشكيلة محمّلة)،
    // ثم باركود المنتج نفسه، ثم كل السوق (وضع البحث الحر)
    Product? p;
    ProductVariant? v;
    for (final cand in widget.availableProducts) {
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

    setState(() {
      _isAdding = true;
    });

    try {
      await app.orders.addToCart(app.me!.id, p.id, 1);
      if (!mounted) return;
      setState(() {
        _lastScannedProduct = p;
        _isAdding = false;
      });
      app.bump();
      widget.onCartUpdated?.call();
      A2ZToast.success(context, 'تمت إضافة «${p.name}» إلى سلة التسوق الذاتي ✓');
      // جاهز للمسح التالي فوراً — القارئ الفعلي يرسل مسحاً بعد مسح
      _barcodeFocus.requestFocus();
    } catch (_) {
      if (!mounted) return;
      setState(() => _isAdding = false);
      A2ZToast.error(context, 'تعذر إضافة الصنف إلى السلة — حاول مرة أخرى');
    }
  }

  void _processManualInput() {
    final text = _manualBarcodeCtrl.text.trim();
    if (text.isEmpty) return;

    final match = widget.availableProducts.where((p) =>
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

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final cs = Theme.of(context).colorScheme;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 440),
        decoration: BoxDecoration(
          color: cs.surface,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: cs.primary.withValues(alpha: 0.35), width: 1.5),
          boxShadow: const [
            BoxShadow(color: Color(0x55000000), blurRadius: 28, offset: Offset(0, 12)),
          ],
        ),
        padding: const EdgeInsets.all(20),
        child: SingleChildScrollView(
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
                                'إدخال باركود التسوق الذاتي',
                                style: TextStyle(color: A2Z.inkOf(context), fontWeight: FontWeight.w900, fontSize: 16),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: cs.primary.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text('تسوق ذاتي',
                                  style: TextStyle(color: cs.primary, fontSize: 10, fontWeight: FontWeight.bold)),
                            ),
                          ],
                        ),
                        Text(
                          widget.store != null
                              ? 'متجر: ${widget.store!.name} — أدخل الباركود يدوياً أو اختر من القائمة'
                              : 'أدخل الباركود يدوياً أو اختر من القائمة لإضافة السلعة فوراً',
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
              const SizedBox(height: 16),

              // v16.13: مسح بالكاميرا الحقيقية — على الويب يبقى الإدخال اليدوي والقارئ
              if (!kIsWeb) ...[
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _toggleCamera,
                        icon: Icon(_cameraOn ? Icons.camera_alt_outlined : Icons.photo_camera_rounded, size: 18),
                        label: Text(_cameraOn ? 'إيقاف الكاميرا' : 'مسح بالكاميرا 📱', style: const TextStyle(fontWeight: FontWeight.w900)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (_cameraOn)
                  Container(
                    height: 230,
                    margin: const EdgeInsets.only(bottom: 14),
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: cs.primary, width: 1.2)),
                    child: Stack(
                      children: [
                        MobileScanner(controller: _camCtrl, onDetect: _onBarcodeDetected),
                        // إطار الاستهداف
                        IgnorePointer(
                          child: Center(
                            child: Container(
                              width: 220,
                              height: 130,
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
                          child: Text('وجّه الكاميرا للباركود الموجود على المنتج — يُضاف للسلة تلقائياً', textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: 10.5, shadows: [Shadow(color: Colors.black.withValues(alpha: 0.8), blurRadius: 4)])),
                        ),
                      ],
                    ),
                  ),
              ],

              // لوحة الإدخال: حقل باركود جاهز للقارئ الفعلي (HID/كيبورد) + الإدخال اليدوي
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                decoration: BoxDecoration(
                  color: A2Z.softBgOf(context),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: A2Z.lineOf(context)),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: A2Z.warnSoftOf(context),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: A2Z.warnOf(context), width: 1.2),
                      ),
                      child: Icon(Icons.qr_code_rounded, color: A2Z.warnOf(context), size: 24),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'وجّه قارئ الباركود للحقل أو اكتب يدوياً',
                            style: TextStyle(color: A2Z.inkOf(context), fontSize: 12.5, fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'القارئ الفعلي (USB/بلوتوث) يكتب في الحقل ويرسل تلقائياً',
                            style: TextStyle(color: A2Z.ink3Of(context), fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                    if (_isAdding) ...[
                      const SizedBox(width: 10),
                      SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2, color: cs.primary),
                      ),
                    ],
                  ],
                ),
              ),
              if (_isAdding) ...[
                const SizedBox(height: 8),
                Text(
                  'جارٍ إضافة الصنف للسلة...',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: cs.primary, fontSize: 11, fontWeight: FontWeight.bold),
                ),
              ],
              const SizedBox(height: 16),

              // حقل إدخال يدوي للباركود أو الـ SKU — مركّز تلقائياً لاستقبال القارئ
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
                    hintText: 'ادخل الباركود أو SKU يدوياً...',
                    hintStyle: TextStyle(color: A2Z.mutedOf(context), fontSize: 12),
                    border: InputBorder.none,
                    prefixIcon: Icon(Icons.qr_code, color: cs.primary, size: 18),
                    suffixIcon: IconButton(
                      tooltip: 'إضافة الصنف',
                      icon: Icon(Icons.arrow_back, color: cs.primary, size: 18),
                      onPressed: _isAdding ? null : _processManualInput,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // قائمة أصناف المتجر للاختيار السريع
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'أصناف المتجر المتاحة:',
                    style: TextStyle(color: A2Z.ink3Of(context), fontSize: 11, fontWeight: FontWeight.w800),
                  ),
                  Text(
                    '(${widget.availableProducts.length} صنف متاح)',
                    style: TextStyle(color: A2Z.mutedOf(context), fontSize: 10),
                  ),
                ],
              ),
              const SizedBox(height: 8),

              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: widget.availableProducts.take(8).map((p) {
                  return ActionChip(
                    avatar: Icon(SectionHead.iconForEmoji(p.emoji.isNotEmpty ? p.emoji : '📦'), size: 16, color: A2Z.primaryOf(context)),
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

              // بطاقة الملخص السريع وزر الدفع المباشر
              if (_lastScannedProduct != null || app.cartCount > 0) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: A2Z.okSoftOf(context),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: A2Z.okOf(context).withValues(alpha: 0.6)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: A2Z.okOf(context).withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(Icons.shopping_cart_checkout, color: A2Z.okOf(context), size: 20),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'السلة: ${app.cartCount} أصناف جاهزة',
                              style: TextStyle(color: A2Z.inkOf(context), fontWeight: FontWeight.w900, fontSize: 13),
                            ),
                            if (_lastScannedProduct != null)
                              Text(
                                'آخر صنف: ${_lastScannedProduct!.name}',
                                style: TextStyle(color: A2Z.brandTextOf(context), fontSize: 11),
                                overflow: TextOverflow.ellipsis,
                              ),
                          ],
                        ),
                      ),
                      ElevatedButton(
                        onPressed: () {
                          Navigator.pop(context);
                          Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => CustomerCheckoutView(store: widget.store)),
                          );
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: A2Z.okOf(context),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        child: const Text('دفع فوري', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12)),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
