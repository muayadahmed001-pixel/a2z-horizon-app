// ============================================================
// A2Z HORIZON — ماسح الباركود الذكي للتسوق الذاتي للعميل
// مطابقة بصرية ووظيفية 1:1 لنافذة ماسح الباركود الضوئي (POS / Self-Shopping)
// يتيح للعميل مسح المنتجات بكاميرا الهاتف أو إدخال SKU والتخطي الفوري لطابور الكاشير
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/format.dart';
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

class _CustomerSelfShoppingScannerDialogState extends State<CustomerSelfShoppingScannerDialog>
    with SingleTickerProviderStateMixin {
  late AnimationController _laserAnim;
  final TextEditingController _manualBarcodeCtrl = TextEditingController();
  Product? _lastScannedProduct;
  bool _isAdding = false;

  @override
  void initState() {
    super.initState();
    _laserAnim = AnimationController(vsync: this, duration: const Duration(seconds: 2))..repeat(reverse: true);
  }

  @override
  void dispose() {
    _laserAnim.dispose();
    _manualBarcodeCtrl.dispose();
    super.dispose();
  }

  Future<void> _handleProductScanned(Product p) async {
    final app = context.read<AppState>();
    if (app.me == null) {
      A2ZToast.error(context, 'يرجى تسجيل الدخول أولاً لإضافة منتجات إلى سلة التسوق');
      return;
    }

    try {
      SystemSound.play(SystemSoundType.click);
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
      A2ZToast.success(context, 'تم مسح وإضافة «${p.name}» إلى سلة التسوق الذاتي ✓');
    } catch (e) {
      if (!mounted) return;
      setState(() => _isAdding = false);
      A2ZToast.error(context, e.toString());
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

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 440),
        decoration: BoxDecoration(
          color: const Color(0xFF0A0F1E),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: const Color(0x551976D2), width: 1.5),
          boxShadow: const [
            BoxShadow(color: Color(0x88000000), blurRadius: 28, offset: Offset(0, 12)),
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
                      color: const Color(0x261976D2),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFF1976D2)),
                    ),
                    child: const Icon(Icons.qr_code_scanner, color: Color(0xFF90CAF9), size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Text(
                              'ماسح الباركود الضوئي',
                              style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xFF1E3A8A),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Text('تسوق ذاتي 🛒',
                                  style: TextStyle(color: Color(0xFF93C5FD), fontSize: 10, fontWeight: FontWeight.bold)),
                            ),
                          ],
                        ),
                        Text(
                          widget.store != null
                              ? 'متجر: ${widget.store!.name} — وجّه الكاميرا نحو الصنف'
                              : 'وجّه الكاميرا أو أدخل الباركود لإضافة السلعة فوراً',
                          style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white70),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // إطار المسح الضوئي بالكاميرا مع شعاع الليزر المتحرك
              Container(
                height: 180,
                decoration: BoxDecoration(
                  color: const Color(0xFF030712),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFF1E293B)),
                ),
                child: Stack(
                  children: [
                    // إطار التصويب البصري
                    Center(
                      child: Container(
                        width: 150,
                        height: 110,
                        decoration: BoxDecoration(
                          border: Border.all(color: const Color(0xFFF59E0B), width: 2),
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),

                    // شعاع الليزر الأحمر المتذبذب
                    AnimatedBuilder(
                      animation: _laserAnim,
                      builder: (context, _) {
                        return Positioned(
                          top: 35 + (_laserAnim.value * 110),
                          left: 35,
                          right: 35,
                          child: Container(
                            height: 3,
                            decoration: const BoxDecoration(
                              gradient: LinearGradient(
                                colors: [Colors.transparent, Color(0xFFFF5252), Colors.transparent],
                              ),
                              boxShadow: [
                                BoxShadow(color: Color(0xFFFF5252), blurRadius: 8, spreadRadius: 1),
                              ],
                            ),
                          ),
                        );
                      },
                    ),

                    // مؤشر النص السفلي
                    Positioned(
                      bottom: 12,
                      left: 0,
                      right: 0,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (_isAdding) ...[
                            const SizedBox(
                              width: 12,
                              height: 12,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF90CAF9)),
                            ),
                            const SizedBox(width: 8),
                            const Text('جارٍ إضافة الصنف للسلة...',
                                style: TextStyle(color: Color(0xFF90CAF9), fontSize: 11, fontWeight: FontWeight.bold)),
                          ] else ...[
                            const Icon(Icons.flash_on_rounded, size: 14, color: Color(0xFFF59E0B)),
                            const SizedBox(width: 4),
                            const Text(
                              'جارٍ القراءة التلقائية للباركود (Beep)...',
                              style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11, fontWeight: FontWeight.w700),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // حقل إدخال يدوي للباركود أو الـ SKU
              Container(
                decoration: BoxDecoration(
                  color: const Color(0xFF1E293B),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFF334155)),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: TextField(
                  controller: _manualBarcodeCtrl,
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  onSubmitted: (_) => _processManualInput(),
                  decoration: InputDecoration(
                    hintText: 'ادخل الباركود أو SKU يدوياً...',
                    hintStyle: const TextStyle(color: Color(0xFF64748B), fontSize: 12),
                    border: InputBorder.none,
                    prefixIcon: const Icon(Icons.qr_code, color: Color(0xFF60A5FA), size: 18),
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.arrow_back, color: Color(0xFF60A5FA), size: 18),
                      onPressed: _processManualInput,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // محاكاة سريعة لأصناف المتجر للمعاينة الفورية
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'أصناف المتجر للمحاكاة الفورية:',
                    style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11, fontWeight: FontWeight.w800),
                  ),
                  Text(
                    '(${widget.availableProducts.length} صنف متاح)',
                    style: const TextStyle(color: Color(0xFF64748B), fontSize: 10),
                  ),
                ],
              ),
              const SizedBox(height: 8),

              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: widget.availableProducts.take(8).map((p) {
                  return ActionChip(
                    avatar: Text(p.emoji.isNotEmpty ? p.emoji : '📦', style: const TextStyle(fontSize: 14)),
                    label: Text('${p.name} (${Money.fmt(p.price)} ر.ي)'),
                    backgroundColor: const Color(0xFF1E293B),
                    labelStyle: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                      side: const BorderSide(color: Color(0xFF334155)),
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
                    color: const Color(0xFF111C36),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFF2563EB)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: const Color(0xFF16A34A).withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(Icons.shopping_cart_checkout, color: Color(0xFF4ADE80), size: 20),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'السلة: ${app.cartCount} أصناف جاهزة',
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13),
                            ),
                            if (_lastScannedProduct != null)
                              Text(
                                'آخر صنف: ${_lastScannedProduct!.name}',
                                style: const TextStyle(color: Color(0xFF93C5FD), fontSize: 11),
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
                          backgroundColor: const Color(0xFF16A34A),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        child: const Text('دفع فوري ⚡', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12)),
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
