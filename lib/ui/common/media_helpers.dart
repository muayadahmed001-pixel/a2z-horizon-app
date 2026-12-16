// ============================================================
// A2Z HORIZON — مساعدات الصور والأيقونات الأصلية للفلاتر والمتاجر والمنتجات
// دعم كامل لتضمين الصور المحلية المباشرة (Offline First) مع أيقونات FontAwesome فاخرة
// ============================================================
import 'dart:convert';

import 'package:flutter/material.dart';
import '../../core/theme.dart';

class MediaHelpers {
  MediaHelpers._();

  // خريطة أسماء المنتجات → الصور المحلية في assets
  static const Map<String, String> _productAssetMap = {
    'شاورما دجاج': 'assets/images/products/chicken_kabsa.png',
    'مشاوي مشكلة': 'assets/images/products/mixed_grill.png',
    'مشكل مشاوي': 'assets/images/products/mixed_grill.png',
    'برياني لحم': 'assets/images/products/kabsa.png',
    'كبسة لحم ضاني': 'assets/images/products/kabsa.png',
    'كبسة دجاج فاخرة': 'assets/images/products/chicken_kabsa.png',
    'مندي غنم كامل': 'assets/images/products/mandi.png',
    'حجري دجاج': 'assets/images/products/hajari.png',
    'فتة عدنية': 'assets/images/products/fatta.png',
    'فحسة لحم بلدي': 'assets/images/products/fahsa.png',
    'فحسة لحم': 'assets/images/products/fahsa.png',
    'سلتة يمنية': 'assets/images/products/saltah.png',
    'سمك زبيدي مشوي': 'assets/images/products/fish.png',
    'سلطة فتوش': 'assets/images/products/salad.png',
    'سلطة خضار': 'assets/images/products/salad.png',
    'شوربة عدنية': 'assets/images/products/soup.png',
    'خبز تنور': 'assets/images/products/tandoor_bread.png',
    'معصوب بالعسل والقشطة': 'assets/images/products/masoub.png',
    'بف يمني': 'assets/images/products/pastry_puff.png',
    'حلوى بيتية': 'assets/images/products/dessert.png',
    'بيتزا مارجريتا': 'assets/images/products/pizza.png',
    'عصير مانجو طازج': 'assets/images/products/mango_juice.png',
    'عصير مانجو حضرمي': 'assets/images/products/mango_juice.png',
    'عصير برتقال 1ل': 'assets/images/products/mango_juice.png',
    'شاي عدني': 'assets/images/products/yemeni_tea.png',
    'شاي أحمر 450غ': 'assets/images/products/tea_box.png',
    'شاي أحمد 500 غ': 'assets/images/products/tea_box.png',
    'قهوة يمنية': 'assets/images/products/yemeni_coffee.png',
    'زنجبيل بالحليب': 'assets/images/products/ginger_milk.png',
    'لبن رايب': 'assets/images/products/yogurt_drink.png',
    'أرز بسمتي 5كجم': 'assets/images/products/basmati_rice.png',
    'أرز بسمتي 5 كغ': 'assets/images/products/basmati_rice.png',
    'زيت دوار الشمس 1.5ل': 'assets/images/products/sunflower_oil.png',
    'زيت دوار الشمس 1.8 لتر': 'assets/images/products/sunflower_oil.png',
    'سكر 2كجم': 'assets/images/products/sugar.png',
    'سكر ناعم 2 كغ': 'assets/images/products/sugar.png',
    'حليب مجفف 900غ': 'assets/images/products/milk_powder.png',
    'حليب مجفف 2.5 كغ': 'assets/images/products/milk_powder.png',
    'بيض طبق 30': 'assets/images/products/eggs.png',
    'بيض بلدي طبق 30': 'assets/images/products/eggs.png',
    'معكرونة 400غ': 'assets/images/products/basmati_rice.png',
    'دقيق 10كجم': 'assets/images/products/sugar.png',
    'بهار يمني بالحبحب': 'assets/images/products/yemeni_spice.png',
    // صيدلية
    'باراسيتامول 500 ملغ — 20 قرصاً': 'assets/images/products/paracetamol.png',
    'فيتامين سي فوار 20 قرصاً': 'assets/images/products/vitamin_c.png',
    'شامبو أطفال لطيف 400 مل': 'assets/images/products/baby_shampoo.png',
    'معجون أسنان بالنعناع 100 مل': 'assets/images/products/toothpaste.png',
    'كريم مرطب بالصبار 200 مل': 'assets/images/products/moisturizer.png',
    'كمامات طبية 50 حبة': 'assets/images/products/face_masks.png',
    // محطة وقود
    'تعبئة بنزين 20 لتر': 'assets/images/products/fuel_pump_nozzle.png',
    'تعبئة ديزل 20 لتر': 'assets/images/products/fuel_pump_nozzle.png',
    'زيت محرك 4 لتر': 'assets/images/products/engine_oil.png',
    'غسيل سيارة خارجي': 'assets/images/products/car_wash.png',
    'فحص ضغط الإطارات': 'assets/images/products/tire_check.png',
    // منتجات منزلية
    'منظف أرضيات 2 لتر — عبير الليمون': 'assets/images/products/floor_cleaner.png',
    'صابون أطباق 1 لتر': 'assets/images/products/dish_soap.png',
    'صابون 3 حبات': 'assets/images/products/dish_soap.png',
    'مسحوق غسيل 3 كغ': 'assets/images/products/laundry_powder.png',
    'معطر جو أوتوماتيكي': 'assets/images/products/air_freshener.png',
    'مناديل مطبخ 6 لفات': 'assets/images/products/paper_towels.png',
    'أكياس نفايات 50 كيساً': 'assets/images/products/trash_bags.png',
    // قرطاسية
    'دفتر 100 ورقة — مسطر': 'assets/images/products/notebook.png',
    'أقلام حبر سائل 10 قطع': 'assets/images/products/pens_pack.png',
    'حقيبة مدرسية مقاومة للماء': 'assets/images/products/school_bag.png',
    'ملفات بلاستيك ملونة 10 قطع': 'assets/images/products/plastic_folders.png',
  };

  // خريطة صور المتاجر المحلية
  static const Map<String, String> _storeAssetMap = {
    'مطاعم': 'assets/images/stores/store_restaurant.png',
    'مطعم': 'assets/images/stores/store_restaurant.png',
    'سوبرماركت': 'assets/images/stores/store_supermarket.png',
    'بقالة وماركت': 'assets/images/stores/store_supermarket.png',
    'بقالة': 'assets/images/stores/store_supermarket.png',
    'صيدليات': 'assets/images/stores/store_pharmacy.png',
    'صيدلية': 'assets/images/stores/store_pharmacy.png',
    'محطات وقود': 'assets/images/stores/store_fuel.png',
    'وقود': 'assets/images/stores/store_fuel.png',
    'منتجات منزلية': 'assets/images/stores/store_home.png',
    'خدمات وتجهيزات': 'assets/images/stores/store_stationery.png',
    'قرطاسية': 'assets/images/stores/store_stationery.png',
  };

  /// استرجاع مسار الصورة المحلية للمتجر (أو الرابط البديل)
  static String getStoreAssetPath(String category, [String name = '']) {
    for (final e in _storeAssetMap.entries) {
      if (category.contains(e.key) || name.contains(e.key)) {
        return e.value;
      }
    }
    return 'assets/images/stores/store_restaurant.png';
  }

  /// استرجاع مسار الصورة المحلية للمنتج — null عند غياب المطابقة (v16.24):
  /// كان السقوط الأخير «صورة دجاج» تظهر لكل منتج جديد بلا مطابقة، فبلغ العميل
  /// «أي منتج أضيفه يظهر بصورة دجاجة». الآن يظهر بديل أيقونة القسم المحايد
  /// (والصورة الملتقطة للمنتج نفسه تعرض أولاً عبر dataImage).
  static String? getProductAssetPath(String name, [String category = '']) {
    // 1. تطابق كامل بالاسم
    if (_productAssetMap.containsKey(name)) {
      return _productAssetMap[name]!;
    }

    // 2. تطابق جزئي بالاسم
    final n = name.toLowerCase();
    if (n.contains('شاورما') || n.contains('دجاج') || n.contains('كبسة دجاج')) return 'assets/images/products/chicken_kabsa.png';
    if (n.contains('مشاوي') || n.contains('كباب') || n.contains('لحم مشوي')) return 'assets/images/products/mixed_grill.png';
    if (n.contains('مندي')) return 'assets/images/products/mandi.png';
    if (n.contains('برياني') || n.contains('كبسة')) return 'assets/images/products/kabsa.png';
    if (n.contains('فحسة')) return 'assets/images/products/fahsa.png';
    if (n.contains('سلتة')) return 'assets/images/products/saltah.png';
    if (n.contains('فتة')) return 'assets/images/products/fatta.png';
    if (n.contains('سمك') || n.contains('بحري')) return 'assets/images/products/fish.png';
    if (n.contains('مانجو') || n.contains('عصير')) return 'assets/images/products/mango_juice.png';
    if (n.contains('شاي') && n.contains('عدني')) return 'assets/images/products/yemeni_tea.png';
    if (n.contains('شاي')) return 'assets/images/products/tea_box.png';
    if (n.contains('قهوة') || n.contains('بن')) return 'assets/images/products/yemeni_coffee.png';
    if (n.contains('أرز') || n.contains('رز')) return 'assets/images/products/basmati_rice.png';
    if (n.contains('زيت') && (n.contains('دوار') || n.contains('طعام'))) return 'assets/images/products/sunflower_oil.png';
    if (n.contains('سكر')) return 'assets/images/products/sugar.png';
    if (n.contains('حليب') && n.contains('مجفف')) return 'assets/images/products/milk_powder.png';
    if (n.contains('حليب')) return 'assets/images/products/ginger_milk.png';
    if (n.contains('بيض')) return 'assets/images/products/eggs.png';
    if (n.contains('سلطة') || n.contains('فتوش')) return 'assets/images/products/salad.png';
    if (n.contains('خبز') || n.contains('ملوح') || n.contains('تنور')) return 'assets/images/products/tandoor_bread.png';
    if (n.contains('بيتزا')) return 'assets/images/products/pizza.png';
    if (n.contains('معصوب')) return 'assets/images/products/masoub.png';
    if (n.contains('شوربة')) return 'assets/images/products/soup.png';
    if (n.contains('بف') || n.contains('معجنات')) return 'assets/images/products/pastry_puff.png';
    if (n.contains('حلوى') || n.contains('كيك') || n.contains('حلا')) return 'assets/images/products/dessert.png';
    // صيدلية
    if (n.contains('باراسيتامول') || n.contains('بندول') || n.contains('مسكن')) return 'assets/images/products/paracetamol.png';
    if (n.contains('فيتامين')) return 'assets/images/products/vitamin_c.png';
    if (n.contains('شامبو')) return 'assets/images/products/baby_shampoo.png';
    if (n.contains('معجون') || n.contains('أسنان')) return 'assets/images/products/toothpaste.png';
    if (n.contains('مرطب') || n.contains('كريم')) return 'assets/images/products/moisturizer.png';
    if (n.contains('كمامات') || n.contains('كمامة')) return 'assets/images/products/face_masks.png';
    // وقود
    if (n.contains('بنزين') || n.contains('ديزل') || n.contains('وقود')) return 'assets/images/products/fuel_pump_nozzle.png';
    if (n.contains('زيت محرك')) return 'assets/images/products/engine_oil.png';
    if (n.contains('غسيل سيارة')) return 'assets/images/products/car_wash.png';
    if (n.contains('إطارات') || n.contains('عجلات')) return 'assets/images/products/tire_check.png';
    // منزل
    if (n.contains('منظف أرضيات')) return 'assets/images/products/floor_cleaner.png';
    if (n.contains('صابون')) return 'assets/images/products/dish_soap.png';
    if (n.contains('مسحوق غسيل')) return 'assets/images/products/laundry_powder.png';
    if (n.contains('معطر جو')) return 'assets/images/products/air_freshener.png';
    if (n.contains('مناديل')) return 'assets/images/products/paper_towels.png';
    if (n.contains('أكياس نفايات')) return 'assets/images/products/trash_bags.png';
    // قرطاسية
    if (n.contains('دفتر') || n.contains('كشكول')) return 'assets/images/products/notebook.png';
    if (n.contains('أقلام') || n.contains('قلم')) return 'assets/images/products/pens_pack.png';
    if (n.contains('حقيبة') || n.contains('شنطة')) return 'assets/images/products/school_bag.png';
    if (n.contains('ملفات') || n.contains('ملف')) return 'assets/images/products/plastic_folders.png';

    // 3. تطابق بالفئة (بدون قاعدة المطاعم/الوجبات السابقة — كانت تفرض صورة
    // دجاج على كل منتج غير مطابق في مطعم)
    final c = category.toLowerCase();
    if (c.contains('مشروبات')) return 'assets/images/products/mango_juice.png';
    if (c.contains('صيدليات') || c.contains('أدوية')) return 'assets/images/products/paracetamol.png';
    if (c.contains('وقود')) return 'assets/images/products/fuel_pump_nozzle.png';
    if (c.contains('منزلية')) return 'assets/images/products/dish_soap.png';
    if (c.contains('قرطاسية') || c.contains('خدمات')) return 'assets/images/products/notebook.png';

    // لا مطابقة — null: تُعرض أيقونة القسم المحايدة بدل صورة دجاج خاطئة
    return null;
  }

  /// تحويل اسم الفئة إلى أيقونة فلاتر فخمة
  static IconData getCategoryIcon(String category) {
    final cat = category.toLowerCase();
    if (cat.contains('مطعم') || cat.contains('مطاعم') || cat.contains('وجبات')) {
      return Icons.restaurant_rounded;
    }
    if (cat.contains('كافيه') || cat.contains('مقهى') || cat.contains('شاي') || cat.contains('مشروبات')) {
      return Icons.local_cafe_rounded;
    }
    if (cat.contains('بقالة') || cat.contains('سوبرماركت') || cat.contains('ماركت')) {
      return Icons.shopping_cart_rounded;
    }
    if (cat.contains('صيدلية') || cat.contains('صيدليات') || cat.contains('أدوية') || cat.contains('صحة')) {
      return Icons.local_pharmacy_rounded;
    }
    if (cat.contains('وقود') || cat.contains('بنزين') || cat.contains('محطة')) {
      return Icons.local_gas_station_rounded;
    }
    if (cat.contains('منزل') || cat.contains('تجهيزات') || cat.contains('منظفات')) {
      return Icons.home_rounded;
    }
    if (cat.contains('خدمات') || cat.contains('قرطاسية') || cat.contains('مكتبة')) {
      return Icons.menu_book_rounded;
    }
    if (cat.contains('أزياء') || cat.contains('ملابس')) {
      return Icons.checkroom_rounded;
    }
    if (cat.contains('إلكترونيات') || cat.contains('هواتف')) {
      return Icons.phone_android_rounded;
    }
    return Icons.storefront_rounded;
  }

  static IconData getCategoryFaIcon(String category) => getCategoryIcon(category);
}

/// بطاقة صورة المتجر أو المطعم الذكية (SmartImg)
class StoreMediaAvatar extends StatelessWidget {
  final String category;
  final String name;
  final String? imageUrl;
  final double size;
  final double borderRadius;

  const StoreMediaAvatar({
    super.key,
    required this.category,
    required this.name,
    this.imageUrl,
    this.size = 54,
    this.borderRadius = 16,
  });

  @override
  Widget build(BuildContext context) {
    final assetPath = MediaHelpers.getStoreAssetPath(category, name);
    final icon = MediaHelpers.getCategoryFaIcon(category);

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: const Color(0xFF0F2038),
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(color: A2Z.gold.withValues(alpha: 0.35), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.15),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Image.asset(
        assetPath,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => _buildFallback(icon),
      ),
    );
  }

  Widget _buildFallback(IconData icon) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF0F2B48), Color(0xFF153A60)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      alignment: Alignment.center,
      child: Icon(icon, color: A2Z.goldLight, size: size * 0.45),
    );
  }
}

/// بطاقة صورة المنتج الذكية عالية الجودة (SmartImg)
class ProductMediaImage extends StatelessWidget {
  final String category;
  final String name;
  final String? imageUrl;
  final String? dataImage; // v16.11 صورة المنتج الملتقطة (Data URI أو رابط) — تعرض قبل الاحتياطي
  final double size;
  final double borderRadius;
  final BoxFit fit;

  const ProductMediaImage({
    super.key,
    required this.category,
    required this.name,
    this.imageUrl,
    this.dataImage,
    this.size = 52,
    this.borderRadius = 14,
    this.fit = BoxFit.cover,
  });

  @override
  Widget build(BuildContext context) {
    final assetPath = MediaHelpers.getProductAssetPath(name, category);
    final icon = MediaHelpers.getCategoryFaIcon(category);
    final data = dataImage?.trim() ?? '';

    // أولوية العرض: الصورة الملتقطة (Base64) ← رابط الشبكة ← صورة الأصل المحلية
    // ← أيقونة القسم (v16.24: بديل محايد بدل صورة دجاج لأي منتج غير مطابق)
    Widget inner;
    if (data.startsWith('data:')) {
      try {
        final b64 = data.substring(data.indexOf(',') + 1);
        inner = Image.memory(
          base64Decode(b64),
          width: size,
          height: size,
          fit: fit,
          gaplessPlayback: true,
          errorBuilder: (_, __, ___) => assetPath != null
              ? Image.asset(assetPath, width: size, height: size, fit: fit, errorBuilder: (_, __, ___) => _buildFallback(icon))
              : _buildFallback(icon),
        );
      } catch (_) {
        inner = assetPath != null
            ? Image.asset(assetPath, width: size, height: size, fit: fit, errorBuilder: (_, __, ___) => _buildFallback(icon))
            : _buildFallback(icon);
      }
    } else if (data.startsWith('http')) {
      inner = Image.network(
        data,
        width: size,
        height: size,
        fit: fit,
        errorBuilder: (_, __, ___) => assetPath != null
            ? Image.asset(assetPath, width: size, height: size, fit: fit, errorBuilder: (_, __, ___) => _buildFallback(icon))
            : _buildFallback(icon),
      );
    } else if (assetPath != null) {
      inner = Image.asset(
        assetPath,
        width: size,
        height: size,
        fit: fit,
        errorBuilder: (_, __, ___) => _buildFallback(icon),
      );
    } else {
      inner = _buildFallback(icon);
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? const Color(0xFF14151A) : const Color(0xFFF1F5F9);
    final borderColor = isDark ? const Color(0x406090D0) : const Color(0xFFE2E8F0);

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(color: borderColor),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: inner,
    );
  }

  Widget _buildFallback(IconData icon, [bool isDark = true]) {
    return Container(
      color: isDark ? const Color(0xFF17181C) : const Color(0xFFF8FAFC),
      alignment: Alignment.center,
      child: Icon(icon, color: isDark ? A2Z.goldLight : const Color(0xFF1565C0), size: size * 0.44),
    );
  }
}

/// غلاف المتجر العريض عالي الدقة (Store Banner)
class StoreBannerImage extends StatelessWidget {
  final String category;
  final String name;
  final String? imageUrl;
  final double height;
  final double borderRadius;

  const StoreBannerImage({
    super.key,
    required this.category,
    required this.name,
    this.imageUrl,
    this.height = 175,
    this.borderRadius = 24,
  });

  @override
  Widget build(BuildContext context) {
    final assetPath = MediaHelpers.getStoreAssetPath(category, name);
    final icon = MediaHelpers.getCategoryFaIcon(category);

    return Container(
      height: height,
      width: double.infinity,
      decoration: BoxDecoration(
        color: const Color(0xFF0A1F44),
        borderRadius: BorderRadius.circular(borderRadius),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(
            assetPath,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => _buildFallback(icon),
          ),
          // Gradient overlay for text legibility
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  const Color(0xF00A1F44),
                  const Color(0x600A1F44),
                  Colors.transparent,
                ],
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFallback(IconData icon) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF0D2744), Color(0xFF153A60)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      alignment: Alignment.center,
      child: Icon(icon, color: Colors.white24, size: 54),
    );
  }
}
