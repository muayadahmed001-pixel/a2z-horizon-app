// ============================================================
// A2Z HORIZON — رموز المنتجات الـ 12 (نظام ١-٢-٣)
// المصدر المرجعي: ملف العميل «A2Z - نظام إدخال المنتجات والكميات
// والتسعير (١-٢-٣)» — نفس الرموز والوحدات والافتراضيات حرفياً،
// مطبّقة على بنية النظام الحقيقية (products + مستويات البيع الثلاثية).
// كل رمز: وحدة قياس افتراضية + قائمة وحدات للاختيار في التسعير +
// هل يحمل مقاسات وألوان (رموز الموضة: ملابس وأحذية).
// ============================================================

import 'package:flutter/material.dart' show Color;

class ProductSymbolSpec {
  final String id;
  final String name;
  final String emoji;
  final String defaultUnit;
  final List<String> units;
  final bool hasVariants; // يفعّل بطاقة المقاسات والألوان في الخطوة ①
  final bool isShoes; // مقاسات أحذية (38-45) بدل مقاسات الملابس (S-XXL)

  const ProductSymbolSpec({
    required this.id,
    required this.name,
    required this.emoji,
    required this.defaultUnit,
    required this.units,
    this.hasVariants = false,
    this.isShoes = false,
  });
}

/// الرموز الـ 12 بترتيب الملف المرجعي — لا تغيير في الأسماء أو الوحدات
const List<ProductSymbolSpec> kProductSymbols = [
  ProductSymbolSpec(id: 'meals', name: 'وجبات ومطاعم', emoji: '🍔', defaultUnit: 'نفر', units: ['نفر', 'حبة', 'وجبة', 'صحن']),
  ProductSymbolSpec(id: 'meat', name: 'لحوم', emoji: '🥩', defaultUnit: 'كيلو', units: ['كيلو', 'نص كيلو', 'ربع كيلو', 'ذبيحة']),
  ProductSymbolSpec(id: 'fish', name: 'أسماك', emoji: '🐟', defaultUnit: 'كيلو', units: ['كيلو', 'نص كيلو', 'ربع كيلو', 'حبة']),
  ProductSymbolSpec(id: 'spices', name: 'بهارات', emoji: '🌶️', defaultUnit: 'كيلو', units: ['كيلو', 'نص كيلو', 'ربع كيلو', 'أوقية', 'علبة']),
  ProductSymbolSpec(id: 'fruits', name: 'فواكه وخضار', emoji: '🍎', defaultUnit: 'كيلو', units: ['كيلو', 'نص كيلو', 'سلة', 'كرتون']),
  ProductSymbolSpec(id: 'bakery', name: 'مخبوزات', emoji: '🥖', defaultUnit: 'حبة', units: ['حبة', 'ربطة', 'كيس', 'كيلو']),
  ProductSymbolSpec(id: 'juice', name: 'عصائر ومشروبات', emoji: '🧃', defaultUnit: 'قلاص', units: ['قلاص', 'حبة', 'جالون', 'لتر', 'كرتون']),
  ProductSymbolSpec(id: 'fuel', name: 'طرمبات وسوائل', emoji: '⛽', defaultUnit: 'لتر', units: ['لتر', 'دبة', 'جالون', 'برميل']),
  ProductSymbolSpec(id: 'clothes', name: 'ملابس', emoji: '👕', defaultUnit: 'حبة', units: ['حبة', 'طقم', 'درزن'], hasVariants: true),
  ProductSymbolSpec(id: 'shoes', name: 'أحذية', emoji: '👟', defaultUnit: 'حبة', units: ['حبة', 'زوج', 'كرتون'], hasVariants: true, isShoes: true),
  ProductSymbolSpec(id: 'electronics', name: 'إلكترونيات', emoji: '📱', defaultUnit: 'حبة', units: ['حبة', 'كرتون']),
  ProductSymbolSpec(id: 'general', name: 'منتج عام', emoji: '📦', defaultUnit: 'حبة', units: ['حبة', 'كيلو', 'لتر', 'كرتون', 'باكت']),
];

/// مقاسات الملابس (ملابس) ومقاسات الأحذية — كما في الملف المرجعي
const List<String> k123ClothingSizes = ['S', 'M', 'L', 'XL', 'XXL'];
const List<String> k123ShoeSizes = ['38', '39', '40', '41', '42', '43', '44', '45'];

/// ألوان الموضة السبعة بدوائر ملونة — كما في الملف المرجعي
const List<(String, String)> k123Colors = [
  ('أسود', '#111827'),
  ('أبيض', '#F8FAFC'),
  ('أزرق', '#2563EB'),
  ('أحمر', '#DC2626'),
  ('أخضر', '#16A34A'),
  ('بني', '#78350F'),
  ('رمادي', '#64748B'),
];

/// لون كود hex ← لون Flutter (لدائرة اللون في بطاقة الألوان)

Color color123FromHex(String hex) {
  final clean = hex.replaceFirst('#', '');
  final v = int.tryParse(clean, radix: 16);
  if (v == null) return const Color(0xFF64748B);
  return Color(0xFF000000 | v);
}

/// الرمز الافتراضي عند الغياب (منتج عام)
final ProductSymbolSpec kDefaultSymbol123 = kProductSymbols[11];

ProductSymbolSpec symbol123ById(String id) {
  for (final s in kProductSymbols) {
    if (s.id == id) return s;
  }
  return kDefaultSymbol123;
}

/// مطابقة منتج قائم برمزه — عبر رمز المنتج (emoji) المُثبّت عند الإنشاء،
/// والمنتجات القديمة التي بلا تطابق تعود إلى «منتج عام».
/// رموز الطعام القديمة (🍔/🍽️) تعود إلى «وجبات ومطاعم» ليعمل نظامها نفسه.
ProductSymbolSpec symbol123ForProduct(String emoji) {
  for (final s in kProductSymbols) {
    if (s.emoji == emoji) return s;
  }
  if (emoji == '🍽️' || emoji == '🥘' || emoji == '🍕') return kProductSymbols[0]; // وجبات
  return kDefaultSymbol123;
}

/// وحدات الاختيار لمنتج قائم: وحدات رمزه + وحدته الحالية إن كانت مخصصة
List<String> units123ForProduct(String emoji, String currentUnit) {
  final units = [...symbol123ForProduct(emoji).units];
  final u = currentUnit.trim();
  if (u.isNotEmpty && !units.contains(u)) units.add(u);
  return units;
}

/// بناء سطر المتغيرات (المقاسات والألوان) بصيغة النظام القائمة:
/// «المقاس: M, L | اللون: أسود, أبيض» — تُقرأ بـ Product.attributeSegments
/// وتظهر في صفحة المنتج وقوائم الكاشير دون أي تغيير في القرّاء الحاليين.
String buildVariants123(List<String> sizes, List<String> colors) {
  final parts = <String>[];
  final sz = sizes.where((e) => e.trim().isNotEmpty).toList();
  final cl = colors.where((e) => e.trim().isNotEmpty).toList();
  if (sz.isNotEmpty) parts.add('المقاس: ${sz.join(', ')}');
  if (cl.isNotEmpty) parts.add('اللون: ${cl.join(', ')}');
  return parts.join(' | ');
}
