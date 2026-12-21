// ============================================================
// A2Z HORIZON — عناصر مشتركة لنظام ١-٢-٣ (v16.17.1)
// ألوان الخطوات الثلاث + الصورة المصغرة + ماسح الباركود بالكاميرا —
// كل شاشة من الشاشات الثلاث المستقلة تستخدم هذه العناصر فقط.
// ============================================================
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/theme.dart';
import '../../data/models.dart';

/// ألوان الخطوات الثلاث — v16.40 (بلاغ العميل): وُحّدت على هوية A2Z الرسمية
/// بدل ألوان الملف المرجعي الدخيلة (زمردي 059669 / كهرماني F59E0B / بنفسجي 7C3AED
/// من لوحة Tailwind لا تنتمي لهوية التطبيق). كل قيمة الآن من نظام التصميم:
///   الخطوة ١ الإدخال    → الأزرق الملكي (A2Z.royalBlue)
///   الخطوة ٢ الكميات    → الأزرق العميق (A2Z.gradC)
///   الخطوة ٣ التسعير    → الذهبي الداكن (A2Z.goldDark — لون المال في الهوية)
///   بطاقات التشكيلات    → الكحلي (من تدرج الهوية 0A1F44→1E3A8A)
const Color k123Blue = Color(0xFF1565C0);
const Color k123Emerald = Color(0xFF0D47A1);
const Color k123Amber = Color(0xFFAA771C);
const Color k123Purple = Color(0xFF1E3A8A); // v16.19 بطاقات التشكيلات — حُوّلت للكحلي في v16.40

/// صورة مصغرة للمنتج: الصورة الملتقطة إن وجدت وإلا رمز المنتج
class ProductThumb123 extends StatelessWidget {
  final Product product;
  final double size;
  const ProductThumb123({super.key, required this.product, this.size = 48});

  @override
  Widget build(BuildContext context) {
    final p = product;
    final img = p.displayImage;
    final isReal = img.startsWith('data:') || img.startsWith('http');
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: A2Z.lineOf(context)),
        color: A2Z.softBgOf(context),
      ),
      child: isReal
          ? (img.startsWith('http')
              ? Image.network(img, width: size, height: size, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Center(child: Text(p.emoji, style: TextStyle(fontSize: size * 0.5))))
              : Image.memory(base64Decode(img.split(',').last), width: size, height: size, fit: BoxFit.cover, gaplessPlayback: true))
          : Center(child: Text(p.emoji, style: TextStyle(fontSize: size * 0.5))),
    );
  }
}

/// لافتة معلومات ملونة (ذكية/فارغة) بنمط الملف المرجعي
class Banner123 extends StatelessWidget {
  final String title;
  final String sub;
  final Color color;
  const Banner123({super.key, required this.title, required this.sub, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.30)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900)),
          const SizedBox(height: 4),
          Text(sub, style: TextStyle(fontSize: 10.5, height: 1.5, color: A2Z.ink3Of(context))),
        ],
      ),
    );
  }
}

/// ماسح الباركود بالكاميرا — يعيد الكود الخام لأي باركود (منتج جديد أو قائم)
/// نفس محرك الماسح المستخدم في نقاط البيع (mobile_scanner).
class RawBarcodeScannerDialog extends StatefulWidget {
  const RawBarcodeScannerDialog({super.key});

  @override
  State<RawBarcodeScannerDialog> createState() => _RawBarcodeScannerDialogState();
}

class _RawBarcodeScannerDialogState extends State<RawBarcodeScannerDialog> {
  bool _done = false;

  void _handle(BarcodeCapture capture) {
    if (_done) return;
    final codes = capture.barcodes.map((b) => b.rawValue ?? '').where((c) => c.trim().isNotEmpty).toList();
    if (codes.isEmpty) return;
    _done = true;
    Navigator.pop(context, codes.first.trim());
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.black,
      insetPadding: const EdgeInsets.all(24),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: SizedBox(
          width: 320,
          height: 420,
          child: Stack(
            children: [
              MobileScanner(
                onDetect: _handle,
                errorBuilder: (_, error) => Container(
                  color: Colors.black,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    'تعذر فتح الكاميرا\n${error.errorCode.name}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                ),
              ),
              // إطار الاستهداف
              Positioned.fill(
                child: Center(
                  child: Container(
                    width: 240,
                    height: 120,
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.white, width: 2),
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 8,
                right: 8,
                child: IconButton(
                  tooltip: 'إغلاق الماسح',
                  icon: const Icon(Icons.close_rounded, color: Colors.white),
                  onPressed: () => Navigator.pop(context),
                ),
              ),
              const Positioned(
                bottom: 16,
                left: 0,
                right: 0,
                child: Center(
                  child: Text(
                    'وجّه الكاميرا نحو الباركود',
                    style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// فتح الماسح وإرجاع الكود الممسوح (null = ألغى المستخدم)
Future<String?> scanBarcode123(BuildContext context) async {
  return showDialog<String>(context: context, builder: (_) => const RawBarcodeScannerDialog());
}
