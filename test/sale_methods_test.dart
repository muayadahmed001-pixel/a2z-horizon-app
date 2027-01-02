// اختبارات وحدة لطرق البيع الست (lib/core/sale_methods.dart) — v16.32
import 'dart:convert';

import 'package:a2z_horizon/core/sale_methods.dart';
import 'package:a2z_horizon/data/models.dart';
import 'package:flutter_test/flutter_test.dart';

Product _p({
  String name = 'منتج',
  String category = '',
  int price = 0,
  int active = 0,
  int stock = 0,
  String pricingType = 'FIXED',
  String unit = 'حبة',
  String attributesJson = '',
}) =>
    Product(
      id: 1,
      storeId: 1,
      name: name,
      desc: '',
      category: category,
      price: price,
      stock: stock,
      unit: unit,
      pricingType: pricingType,
      emoji: '',
      active: active,
      attributesJson: attributesJson,
    );

void main() {
  group('طرق البيع الست', () {
    test('عدد الطرق ومعرفاتها', () {
      expect(kSaleMethods.length, 6);
      expect(kSaleMethods.map((m) => m.id).toList(), [
        'food_cafe',
        'weight_price',
        'variants_color',
        'meter_price',
        'liter_price',
        'unit_general',
      ]);
      expect(saleMethodById('unknown').id, 'unit_general');
    });

    test('استنتاج الطريقة من الاسم (تجهيز تلقائي)', () {
      expect(suggestSaleMethod('بروست دجاج')?.id, 'food_cafe');
      expect(suggestSaleMethod('لحم مفروم')?.id, 'weight_price');
      expect(suggestSaleMethod('قميص قطني')?.id, 'variants_color');
      expect(suggestSaleMethod('سجاد موكيت')?.id, 'meter_price');
      expect(suggestSaleMethod('زيت طعام')?.id, 'liter_price');
      expect(suggestSaleMethod('سكر ناعم')?.id, 'unit_general');
      expect(suggestSaleMethod(''), isNull);
    });

    test('استنتاج الطريقة من القسم عند غياب كلمات الاسم', () {
      expect(inferSaleMethod('صنف ١', 'لحوم طازجة').id, 'weight_price');
      expect(inferSaleMethod('صنف ٢', 'ملابس رجالية ونسائية').id, 'variants_color');
      expect(inferSaleMethod('صنف ٣', 'سجاد وموكيت').id, 'meter_price');
      expect(inferSaleMethod('صنف ٤', 'وقود ومشتقات').id, 'liter_price');
      expect(inferSaleMethod('صنف ٥', 'أدوية ومستلزمات').id, 'unit_general');
      expect(inferSaleMethod('صنف ٦', 'قسم غير معروف').id, 'unit_general');
    });

    // v3 المرجعي (A2Z-Product-Entry-v3): قاعدة العميل — العصائر والمشروبات
    // والحساء منتجات عامة تُكتشف من الاسم/القسم قبل أي استنتاج بالكلمات.
    // قسم «عصائر وسوائل» (المفتوحة باللتر) عاد لمسار اللتر في الأقسام،
    // و«عصير» صارت كلمة لترية — وقاعدة الاسم تسبق الكلمات في infer.
    test('عصائر وسوائل منتج عام — القسم والأسماء لا تقترح اللتر', () {
      expect(inferSaleMethod('صنف ٧', 'عصائر وسوائل').id, 'unit_general');
      expect(suggestSaleMethod('ماء ٦٠٠ ملي')?.id, 'unit_general');
      expect(inferSaleMethod('عصير مانجو', '').id, 'unit_general');
      expect(suggestSaleMethod('بيبسي ٣٣٠ ملي')?.id, 'unit_general');
      // محطات الوقود والغاز تبقى باللتر (كلمات v3: بترول/ديزل/سائل)
      expect(suggestSaleMethod('بترول')?.id, 'liter_price');
      expect(suggestSaleMethod('ديزل')?.id, 'liter_price');
      expect(suggestSaleMethod('سائل تنظيف')?.id, 'liter_price');
      expect(saleMethodById('liter_price').sections.contains('عصائر وسوائل'), isTrue);
      expect(saleMethodById('unit_general').sections.contains('عصائر وسوائل'), isFalse);
    });
  });

  group('ProductMethodInfo', () {
    test('blank يُهيّئ الحقول لكل طريقة كما في المرجع', () {
      final food = ProductMethodInfo.blank(saleMethodById('food_cafe'), name: 'بروست');
      // v3: الافتراض قبل اختيار رمز النشاط (رموز المطاعم تعيد بناءه بعدها)
      expect(food.mealOptions.map((o) => o.name).toList(), ['صغير', 'وسط', 'كبير', 'نفر / كامل']);
      expect(food.multiUnits, isEmpty);
      expect(food.sellMode, 'unit');

      final weight = ProductMethodInfo.blank(saleMethodById('weight_price'), name: 'لحم');
      expect(weight.sellMode, 'both');
      expect(weight.minAmount, 100000);
      expect(weight.multiUnits.where((u) => u.enabled).map((u) => u.name).toList(), ['كيلو', 'نص كيلو', 'ربع كيلو']);
      expect(weight.multiUnits.first.stockFactor, 1);
      expect(weight.multiUnits[1].stockFactor, 0.5);
      expect(weight.multiUnits[2].stockFactor, 0.25);

      final cloth = ProductMethodInfo.blank(saleMethodById('variants_color'), name: 'حذاء رياضي');
      expect(cloth.axis1.take(3).toList(), ['38', '39', '40']);
      expect(cloth.axis2, ['أسود', 'أبيض']);

      final unit = ProductMethodInfo.blank(saleMethodById('unit_general'), name: 'سكر');
      expect(unit.multiUnits.where((u) => u.enabled).length, 1);
    });

    test('الترميز والعكس يحافظ على كل البيانات', () {
      final info = ProductMethodInfo.blank(saleMethodById('food_cafe'), name: 'بيتزا');
      info.priced = true;
      info.price4 = 250000;
      info.mealOptions[0].price = 100000;
      info.mealOptions[1].price = 180000;
      info.mealOptions[2].price = 320000;
      // v3: خيار رابع افتراضي «نفر / كامل» بلا سعر بعد
      info.addons = [
        MethodOption(id: 'a1', name: 'جبن إضافي', price: 20000, enabled: true),
        MethodOption(id: 'a2', name: 'صوص', price: 0, enabled: false),
      ];
      info.prepOptions = ['حار', 'سادة'];

      final p = _p(name: 'بيتزا', category: 'بيتزا ومعجنات', price: 100000, active: 1, attributesJson: jsonEncode({'x': '1', ProductMethodInfo.attrKey: info.encode()}));

      final back = ProductMethodInfo.fromProduct(p);
      expect(back.explicitMethod, isTrue);
      expect(back.method.id, 'food_cafe');
      expect(back.priced, isTrue);
      expect(back.price4, 250000);
      expect(back.mealOptions.map((o) => o.price).toList(), [100000, 180000, 320000, 0]);
      expect(back.mealOptions.first.stockFactor, 1); // خصم المخزون v3 يُرمَّز ويُقرأ
      expect(back.addons.map((o) => o.name).toList(), ['جبن إضافي', 'صوص']);
      expect(back.addons[1].enabled, isFalse);
      expect(back.prepOptions, ['حار', 'سادة']);
      expect(p.attributes['x'], '1');
    });

    test('التوافق الخلفي: المنتجات القديمة بلا _meth تُستنتج طريقتها', () {
      final legacy = _p(name: 'لحم مفروم', category: 'لحوم طازجة', price: 500000, active: 1, stock: 5, unit: 'كيلو');
      final info = ProductMethodInfo.fromProduct(legacy);
      expect(info.explicitMethod, isFalse);
      expect(info.method.id, 'weight_price');
      expect(info.priced, isTrue);
      expect(info.mealOptions, isEmpty);
      expect(info.customerStartingPrice(legacy), 500000);
    });

    // دورة 25 (ملاحظة العميل ٢٠٢٦/١٢/٢١): وحدة الشراء بجوار سعر الشراء —
    // كرتون/باكت أو أي وحدة يكتبها التاجر — تُرمَّز في بيانات الطريقة
    // وتُقرأ بالعكس، وresetForMethod تمسحها مع بقية حقول الطريقة.
    test('وحدة الشراء: الترميز والقراءة والمسح عند تبديل الطريقة', () {
      final info = ProductMethodInfo.blank(saleMethodById('unit_general'), name: 'ماء ٦٠٠ مللي');
      expect(info.purchaseUnit, '');
      info.purchaseUnit = 'كرتون';
      final p = _p(
        name: 'ماء ٦٠٠ مللي',
        category: 'عصائر وسوائل',
        price: 120000,
        active: 1,
        unit: 'حبة',
        attributesJson: jsonEncode({ProductMethodInfo.attrKey: info.encode()}),
      );
      final back = ProductMethodInfo.fromProduct(p);
      expect(back.method.id, 'unit_general');
      expect(back.purchaseUnit, 'كرتون');

      // منتج قديم بلا وحدة شراء = سلسلة فارغة (لا null ولا استثناء)
      final legacy = _p(name: 'سكر', category: 'بقالة ومواد غذائية', price: 90000, active: 1, unit: 'حبة');
      expect(ProductMethodInfo.fromProduct(legacy).purchaseUnit, '');

      // تبديل الطريقة يمسح وحدة الشراء كغيرها من حقول الطريقة
      final switched = ProductMethodInfo.blank(saleMethodById('weight_price'));
      switched.purchaseUnit = 'باكت';
      switched.resetForMethod(saleMethodById('food_cafe'));
      expect(switched.purchaseUnit, '');
    });

    // v16.45: المنتجات المحفوظة قديماً بالطريقة اللترية داخل قسم «عصائر وسوائل»
    // تُقرأ اليوم كمنتج عام (بالقطعة والعبوة) — سعر التجزئة المحفوظ يبقى
    // سعر أول وحدة بيع، والمنتجات اللترية في بقية الأقسام لا تُمس.
    test('إعادة تصنيف لتري قديم في «عصائر وسوائل» إلى منتج عام', () {
      final liter = ProductMethodInfo.blank(saleMethodById('liter_price'), name: 'ماء ٦٠٠ ملي');
      liter.multiUnits.first.price = 120000;
      final p = _p(
        name: 'ماء ٦٠٠ ملي',
        category: 'عصائر وسوائل',
        price: 120000,
        active: 1,
        unit: 'لتر',
        attributesJson: jsonEncode({ProductMethodInfo.attrKey: liter.encode()}),
      );
      final info = ProductMethodInfo.fromProduct(p);
      expect(info.method.id, 'unit_general');
      expect(info.sellMode, 'unit');
      expect(info.priced, isTrue);
      expect(info.multiUnits, isNotEmpty);
      expect(info.multiUnits.first.price, 120000);
      expect(info.multiUnits.where((u) => u.enabled).map((u) => u.name).toList(), ['حبة']);
      expect(info.customerStartingPrice(p), 120000);

      // منتج لتري في قسم الوقود لا يُعيد تصنيفه
      final fuel = ProductMethodInfo.blank(saleMethodById('liter_price'), name: 'بنزين');
      final fp = _p(
        name: 'بنزين',
        category: 'وقود ومشتقات',
        price: 3500,
        active: 1,
        unit: 'لتر',
        attributesJson: jsonEncode({ProductMethodInfo.attrKey: fuel.encode()}),
      );
      final fuelInfo = ProductMethodInfo.fromProduct(fp);
      expect(fuelInfo.method.id, 'liter_price');
    });

    test('customerStartingPrice: أقل خيار/تشكيلة/وحدة مفعّلة', () {
      final info = ProductMethodInfo.blank(saleMethodById('food_cafe'), name: 'بروست');
      info.mealOptions[0].price = 120000;
      info.mealOptions[1].price = 90000;
      info.mealOptions[2].price = 0;
      final p = _p(name: 'بروست', price: 150000, active: 1);
      expect(info.customerStartingPrice(p), 90000);

      final unitInfo = ProductMethodInfo.blank(saleMethodById('unit_general'), name: 'سكر');
      unitInfo.multiUnits = [
        MethodUnit(name: 'حبة', price: 5000, enabled: true),
        MethodUnit(name: 'درزن', price: 50000, enabled: true),
        MethodUnit(name: 'كرتون', price: 10000, enabled: false),
      ];
      expect(unitInfo.customerStartingPrice(p), 5000);
    });

    test('weightMinInfo يحسب الحد الأدنى بالوزن أو بالمبلغ', () {
      final info = ProductMethodInfo.blank(saleMethodById('weight_price'), name: 'لحم');
      final p = _p(name: 'لحم', price: 1000000, active: 1); // 10,000 ر.ي للكيلو
      info.minMode = 'amount';
      info.minAmount = 100000; // 1,000 ر.ي
      var w = info.weightMinInfo(p);
      expect(w.mode, 'amount');
      expect(w.minGrams, 100);
      expect(w.minAmount, 100000);

      info.minMode = 'grams';
      info.minGrams = 250;
      w = info.weightMinInfo(p);
      expect(w.mode, 'grams');
      expect(w.minGrams, 250);
      expect(w.minAmount, 250000);
    });

    test('مساعدات التنسيق والحساب', () {
      expect(calcApproxQtyLabel(50000, 100000, 'weight'), '500 جرام');
      expect(calcApproxQtyLabel(200000, 100000, 'weight'), '2 كيلو');
      expect(calcApproxQtyLabel(150000, 100000, 'meter'), '1.5 متر');
      expect(calcApproxQtyLabel(50000, 100000, 'meter'), '50 سم');
      expect(calcApproxQtyLabel(150000, 100000, 'liter'), '1.5 دبة / لتر');
      expect(calcApproxQtyLabel(50000, 100000, 'liter'), '500 مل');
      // v3: تسميات ربع/نص الكيلو بدل الجرام المجرد
      expect(formatWeightLabel(500), 'نص كيلو (0.5 كيلو)');
      expect(formatWeightLabel(1500), '1.5 كيلو');
      expect(formatWeightLabel(2500), '2.5 كيلو');
      expect(normalizeArabic('أحمد  ـ  علي'), 'احمد علي');
      expect(defaultUnitFactor(saleMethodById('meter_price'), 'نص متر'), 0.5);
      expect(defaultUnitFactor(saleMethodById('liter_price'), 'دبة'), isNull);
    });
  });
}
