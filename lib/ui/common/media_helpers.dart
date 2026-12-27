// ============================================================
// A2Z HORIZON — مساعدات الصور والأيقونات الأصلية للفلاتر والمتاجر والمنتجات
// دعم كامل لتضمين الصور المحلية المباشرة (Offline First) مع أيقونات FontAwesome فاخرة
// ============================================================
import 'dart:convert';

import 'package:flutter/material.dart';
import '../../core/theme.dart';

class MediaHelpers {
  MediaHelpers._();

  // خريطة أسماء المنتجات → الصور المحلية في assets (صيغة WebP — v16.46.3)
  static const Map<String, String> _productAssetMap = {
    'شاورما دجاج': 'assets/images/products/chicken_kabsa.webp',
    'مشاوي مشكلة': 'assets/images/products/mixed_grill.webp',
    'مشكل مشاوي': 'assets/images/products/mixed_grill.webp',
    'برياني لحم': 'assets/images/products/kabsa.webp',
    'كبسة لحم ضاني': 'assets/images/products/kabsa.webp',
    'كبسة دجاج فاخرة': 'assets/images/products/chicken_kabsa.webp',
    'مندي غنم كامل': 'assets/images/products/mandi.webp',
    'حجري دجاج': 'assets/images/products/hajari.webp',
    'فتة عدنية': 'assets/images/products/fatta.webp',
    'فحسة لحم بلدي': 'assets/images/products/fahsa.webp',
    'فحسة لحم': 'assets/images/products/fahsa.webp',
    'سلتة يمنية': 'assets/images/products/saltah.webp',
    'سمك زبيدي مشوي': 'assets/images/products/fish.webp',
    'سلطة فتوش': 'assets/images/products/salad.webp',
    'سلطة خضار': 'assets/images/products/salad.webp',
    'شوربة عدنية': 'assets/images/products/soup.webp',
    'خبز تنور': 'assets/images/products/tandoor_bread.webp',
    'معصوب بالعسل والقشطة': 'assets/images/products/masoub.webp',
    'بف يمني': 'assets/images/products/pastry_puff.webp',
    'حلوى بيتية': 'assets/images/products/dessert.webp',
    'بيتزا مارجريتا': 'assets/images/products/pizza.webp',
    'عصير مانجو طازج': 'assets/images/products/mango_juice.webp',
    'عصير مانجو حضرمي': 'assets/images/products/mango_juice.webp',
    'عصير برتقال 1ل': 'assets/images/products/mango_juice.webp',
    'شاي عدني': 'assets/images/products/yemeni_tea.webp',
    'شاي أحمر 450غ': 'assets/images/products/tea_box.webp',
    'شاي أحمد 500 غ': 'assets/images/products/tea_box.webp',
    'قهوة يمنية': 'assets/images/products/yemeni_coffee.webp',
    'زنجبيل بالحليب': 'assets/images/products/ginger_milk.webp',
    'لبن رايب': 'assets/images/products/yogurt_drink.webp',
    'أرز بسمتي 5كجم': 'assets/images/products/basmati_rice.webp',
    'أرز بسمتي 5 كغ': 'assets/images/products/basmati_rice.webp',
    'زيت دوار الشمس 1.5ل': 'assets/images/products/sunflower_oil.webp',
    'زيت دوار الشمس 1.8 لتر': 'assets/images/products/sunflower_oil.webp',
    'سكر 2كجم': 'assets/images/products/sugar.webp',
    'سكر ناعم 2 كغ': 'assets/images/products/sugar.webp',
    'حليب مجفف 900غ': 'assets/images/products/milk_powder.webp',
    'حليب مجفف 2.5 كغ': 'assets/images/products/milk_powder.webp',
    'بيض طبق 30': 'assets/images/products/eggs.webp',
    'بيض بلدي طبق 30': 'assets/images/products/eggs.webp',
    'معكرونة 400غ': 'assets/images/products/basmati_rice.webp',
    'دقيق 10كجم': 'assets/images/products/sugar.webp',
    'بهار يمني بالحبحب': 'assets/images/products/yemeni_spice.webp',
    // صيدلية
    'باراسيتامول 500 ملغ — 20 قرصاً': 'assets/images/products/paracetamol.webp',
    'فيتامين سي فوار 20 قرصاً': 'assets/images/products/vitamin_c.webp',
    'شامبو أطفال لطيف 400 مل': 'assets/images/products/baby_shampoo.webp',
    'معجون أسنان بالنعناع 100 مل': 'assets/images/products/toothpaste.webp',
    'كريم مرطب بالصبار 200 مل': 'assets/images/products/moisturizer.webp',
    'كمامات طبية 50 حبة': 'assets/images/products/face_masks.webp',
    // محطة وقود
    'تعبئة بنزين 20 لتر': 'assets/images/products/fuel_pump_nozzle.webp',
    'تعبئة ديزل 20 لتر': 'assets/images/products/fuel_pump_nozzle.webp',
    'زيت محرك 4 لتر': 'assets/images/products/engine_oil.webp',
    'غسيل سيارة خارجي': 'assets/images/products/car_wash.webp',
    'فحص ضغط الإطارات': 'assets/images/products/tire_check.webp',
    // منتجات منزلية
    'منظف أرضيات 2 لتر — عبير الليمون': 'assets/images/products/floor_cleaner.webp',
    'صابون أطباق 1 لتر': 'assets/images/products/dish_soap.webp',
    'صابون 3 حبات': 'assets/images/products/dish_soap.webp',
    'مسحوق غسيل 3 كغ': 'assets/images/products/laundry_powder.webp',
    'معطر جو أوتوماتيكي': 'assets/images/products/air_freshener.webp',
    'مناديل مطبخ 6 لفات': 'assets/images/products/paper_towels.webp',
    'أكياس نفايات 50 كيساً': 'assets/images/products/trash_bags.webp',
    // قرطاسية
    'دفتر 100 ورقة — مسطر': 'assets/images/products/notebook.webp',
    'أقلام حبر سائل 10 قطع': 'assets/images/products/pens_pack.webp',
    'حقيبة مدرسية مقاومة للماء': 'assets/images/products/school_bag.webp',
    'ملفات بلاستيك ملونة 10 قطع': 'assets/images/products/plastic_folders.webp',
  };

  // خريطة صور المتاجر المحلية (صيغة WebP — v16.46.3)
  static const Map<String, String> _storeAssetMap = {
    'مطاعم': 'assets/images/stores/store_restaurant.webp',
    'مطعم': 'assets/images/stores/store_restaurant.webp',
    'سوبرماركت': 'assets/images/stores/store_supermarket.webp',
    'بقالة وماركت': 'assets/images/stores/store_supermarket.webp',
    'بقالة': 'assets/images/stores/store_supermarket.webp',
    'صيدليات': 'assets/images/stores/store_pharmacy.webp',
    'صيدلية': 'assets/images/stores/store_pharmacy.webp',
    'محطات وقود': 'assets/images/stores/store_fuel.webp',
    'وقود': 'assets/images/stores/store_fuel.webp',
    'منتجات منزلية': 'assets/images/stores/store_home.webp',
    'خدمات وتجهيزات': 'assets/images/stores/store_stationery.webp',
    'قرطاسية': 'assets/images/stores/store_stationery.webp',
  };

  /// استرجاع مسار الصورة المحلية للمتجر (أو الرابط البديل)
  static String getStoreAssetPath(String category, [String name = '']) {
    for (final e in _storeAssetMap.entries) {
      if (category.contains(e.key) || name.contains(e.key)) {
        return e.value;
      }
    }
    return 'assets/images/stores/store_restaurant.webp';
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
    if (n.contains('شاورما') || n.contains('دجاج') || n.contains('كبسة دجاج')) return 'assets/images/products/chicken_kabsa.webp';
    if (n.contains('مشاوي') || n.contains('كباب') || n.contains('لحم مشوي')) return 'assets/images/products/mixed_grill.webp';
    if (n.contains('مندي')) return 'assets/images/products/mandi.webp';
    if (n.contains('برياني') || n.contains('كبسة')) return 'assets/images/products/kabsa.webp';
    if (n.contains('فحسة')) return 'assets/images/products/fahsa.webp';
    if (n.contains('سلتة')) return 'assets/images/products/saltah.webp';
    if (n.contains('فتة')) return 'assets/images/products/fatta.webp';
    if (n.contains('سمك') || n.contains('بحري')) return 'assets/images/products/fish.webp';
    if (n.contains('مانجو') || n.contains('عصير')) return 'assets/images/products/mango_juice.webp';
    if (n.contains('شاي') && n.contains('عدني')) return 'assets/images/products/yemeni_tea.webp';
    if (n.contains('شاي')) return 'assets/images/products/tea_box.webp';
    if (n.contains('قهوة') || n.contains('بن')) return 'assets/images/products/yemeni_coffee.webp';
    if (n.contains('أرز') || n.contains('رز')) return 'assets/images/products/basmati_rice.webp';
    if (n.contains('زيت') && (n.contains('دوار') || n.contains('طعام'))) return 'assets/images/products/sunflower_oil.webp';
    if (n.contains('سكر')) return 'assets/images/products/sugar.webp';
    if (n.contains('حليب') && n.contains('مجفف')) return 'assets/images/products/milk_powder.webp';
    if (n.contains('حليب')) return 'assets/images/products/ginger_milk.webp';
    if (n.contains('بيض')) return 'assets/images/products/eggs.webp';
    if (n.contains('سلطة') || n.contains('فتوش')) return 'assets/images/products/salad.webp';
    if (n.contains('خبز') || n.contains('ملوح') || n.contains('تنور')) return 'assets/images/products/tandoor_bread.webp';
    if (n.contains('بيتزا')) return 'assets/images/products/pizza.webp';
    if (n.contains('معصوب')) return 'assets/images/products/masoub.webp';
    if (n.contains('شوربة')) return 'assets/images/products/soup.webp';
    if (n.contains('بف') || n.contains('معجنات')) return 'assets/images/products/pastry_puff.webp';
    if (n.contains('حلوى') || n.contains('كيك') || n.contains('حلا')) return 'assets/images/products/dessert.webp';
    // صيدلية
    if (n.contains('باراسيتامول') || n.contains('بندول') || n.contains('مسكن')) return 'assets/images/products/paracetamol.webp';
    if (n.contains('فيتامين')) return 'assets/images/products/vitamin_c.webp';
    if (n.contains('شامبو')) return 'assets/images/products/baby_shampoo.webp';
    if (n.contains('معجون') || n.contains('أسنان')) return 'assets/images/products/toothpaste.webp';
    if (n.contains('مرطب') || n.contains('كريم')) return 'assets/images/products/moisturizer.webp';
    if (n.contains('كمامات') || n.contains('كمامة')) return 'assets/images/products/face_masks.webp';
    // وقود
    if (n.contains('بنزين') || n.contains('ديزل') || n.contains('وقود')) return 'assets/images/products/fuel_pump_nozzle.webp';
    if (n.contains('زيت محرك')) return 'assets/images/products/engine_oil.webp';
    if (n.contains('غسيل سيارة')) return 'assets/images/products/car_wash.webp';
    if (n.contains('إطارات') || n.contains('عجلات')) return 'assets/images/products/tire_check.webp';
    // منزل
    if (n.contains('منظف أرضيات')) return 'assets/images/products/floor_cleaner.webp';
    if (n.contains('صابون')) return 'assets/images/products/dish_soap.webp';
    if (n.contains('مسحوق غسيل')) return 'assets/images/products/laundry_powder.webp';
    if (n.contains('معطر جو')) return 'assets/images/products/air_freshener.webp';
    if (n.contains('مناديل')) return 'assets/images/products/paper_towels.webp';
    if (n.contains('أكياس نفايات')) return 'assets/images/products/trash_bags.webp';
    // قرطاسية
    if (n.contains('دفتر') || n.contains('كشكول')) return 'assets/images/products/notebook.webp';
    if (n.contains('أقلام') || n.contains('قلم')) return 'assets/images/products/pens_pack.webp';
    if (n.contains('حقيبة') || n.contains('شنطة')) return 'assets/images/products/school_bag.webp';
    if (n.contains('ملفات') || n.contains('ملف')) return 'assets/images/products/plastic_folders.webp';

    // 3. تطابق بالفئة (بدون قاعدة المطاعم/الوجبات السابقة — كانت تفرض صورة
    // دجاج على كل منتج غير مطابق في مطعم)
    final c = category.toLowerCase();
    if (c.contains('مشروبات')) return 'assets/images/products/mango_juice.webp';
    if (c.contains('صيدليات') || c.contains('أدوية')) return 'assets/images/products/paracetamol.webp';
    if (c.contains('وقود')) return 'assets/images/products/fuel_pump_nozzle.webp';
    if (c.contains('منزلية')) return 'assets/images/products/dish_soap.webp';
    if (c.contains('قرطاسية') || c.contains('خدمات')) return 'assets/images/products/notebook.webp';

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

  /// v16.46.3 (الأداء): ارتفاع فك ترميز صورة الأصل بمقاس العرض الفعلي.
  ///
  /// صور المنتجات (1152×864) والمتاجر (1344×768) كلها أفقية وتُعرض داخل مربع
  /// بـ `BoxFit.cover`، فالارتفاع هو البُعد المقيِّد: يُفك ترميز الأصل بارتفاع
  /// «مقاس العرض × كثافة جهاز» بدل 864/768 بكسل كاملة — الذاكرة المتفجّرة
  /// للصورة الواحدة تنخفض من ~4 MB إلى عشرات الكيلوبايت، والأصل لا يُكبَّر
  /// أبدًا (فلاتر يقيّد القيمة بأبعاد الأصل). يعاد البناء عند تغيّر الكثافة.
  static int? decodeHeightOf(BuildContext context, double logicalHeight) {
    if (!logicalHeight.isFinite) return null; // مقاس غير محدود (شبكة بلا قيد) = فك الترميز بمقاس الأصل
    final int px = (logicalHeight * MediaQuery.devicePixelRatioOf(context)).round();
    return px > 0 ? px : null; // ResizeImage يشترط قيمة موجبة
  }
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
        cacheHeight: MediaHelpers.decodeHeightOf(context, size),
        errorBuilder: (_, __, ___) => _buildFallback(icon),
      ),
    );
  }

  Widget _buildFallback(IconData icon) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [A2Z.nightCard, A2Z.nightCard2],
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
    // v16.46.3: فك ترميز صورة الأصل (البديلة أدناه) بمقاس العرض — لا يُطبَّق مع
    // none/scaleDown لأن الأصل هناك يُعرض بمقاسه الطبيعي فأي تصغير يغيّر المقاس.
    final int? decodeHeight = fit == BoxFit.none || fit == BoxFit.scaleDown
        ? null
        : MediaHelpers.decodeHeightOf(context, size);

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
              ? Image.asset(assetPath, width: size, height: size, fit: fit, cacheHeight: decodeHeight, errorBuilder: (_, __, ___) => _buildFallback(icon))
              : _buildFallback(icon),
        );
      } catch (_) {
        inner = assetPath != null
            ? Image.asset(assetPath, width: size, height: size, fit: fit, cacheHeight: decodeHeight, errorBuilder: (_, __, ___) => _buildFallback(icon))
            : _buildFallback(icon);
      }
    } else if (data.startsWith('http')) {
      inner = Image.network(
        data,
        width: size,
        height: size,
        fit: fit,
        errorBuilder: (_, __, ___) => assetPath != null
            ? Image.asset(assetPath, width: size, height: size, fit: fit, cacheHeight: decodeHeight, errorBuilder: (_, __, ___) => _buildFallback(icon))
            : _buildFallback(icon),
      );
    } else if (assetPath != null) {
      inner = Image.asset(
        assetPath,
        width: size,
        height: size,
        fit: fit,
        cacheHeight: decodeHeight,
        errorBuilder: (_, __, ___) => _buildFallback(icon),
      );
    } else {
      inner = _buildFallback(icon);
    }

    // v16.46.2: سطح المصغّر وحدوده من رموز الهوية المتكيفة بدل slate Tailwind (F1F5F9/E2E8F0)
    final bgColor = A2Z.softBgOf(context);
    final borderColor = A2Z.lineOf(context);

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
      child: Icon(icon, color: isDark ? A2Z.goldLight : A2Z.gradB, size: size * 0.44),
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
        color: A2Z.navyDark,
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
          colors: [Color(0xFF0D2744), A2Z.nightCard2],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      alignment: Alignment.center,
      child: Icon(icon, color: Colors.white24, size: 54),
    );
  }
}
