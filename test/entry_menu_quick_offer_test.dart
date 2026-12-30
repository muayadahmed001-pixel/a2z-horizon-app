// اختبارات وحدة لمطابقة v3 المرجعي (A2Z-Product-Entry-v3):
// قائمة الأنشطة والرموز، ترحيل «قلص»، قاعدة العصائر، خصم مخزون الوجبة،
// دوال ربع الكيلو، وخطوط الإضافة السريعة quickOffer.
import 'dart:convert';

import 'package:a2z_horizon/core/sale_methods.dart';
import 'package:a2z_horizon/data/models.dart';
import 'package:flutter_test/flutter_test.dart';

Product _p({
  String name = 'منتج',
  String category = '',
  int price = 0,
  int active = 1,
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

ProductVariant _v(
  int id,
  Map<String, String> options,
  String label, {
  int? price,
  int stockSteps = 0,
}) =>
    ProductVariant(
      id: id,
      productId: 1,
      storeId: 1,
      options: options,
      label: label,
      price: price,
      stockSteps: stockSteps,
    );

void main() {
  group('v3 — بيانات الطرق الست', () {
    test('وحدة «قلص» محذوفة من طريقة اللتر', () {
      final liter = saleMethodById('liter_price');
      expect(liter.units, contains('لتر'));
      expect(liter.units, isNot(contains('قلص')));
      // قسم «عصائر وسوائل» (المفتوحة) عاد للمسار اللتري
      expect(liter.sections, contains('عصائر وسوائل'));
    });

    test('المنتج العام: 15 وحدة و14 قسماً (حُذف قرطاس وأضيفت العبوات)', () {
      final general = saleMethodById('unit_general');
      expect(general.units.length, 15);
      expect(general.units, isNot(contains('قرطاس')));
      expect(general.units, containsAll(['عبوة', 'نص كيس', 'ربع كيس', 'شريط', 'طقم', 'جهاز', 'قارورة', 'جالون']));
      expect(general.sections.length, 14);
    });

    test('الألوان ستة والقوالب سبعة', () {
      expect(kSaleColors.length, 6);
      expect(kSaleColors.map((c) => c.name), isNot(contains('أحمر')));
      expect(kVariantPresets.map((p) => p.id).toList(), [
        'clothes',
        'shoes',
        'furniture',
        'storage',
        'model',
        'screen',
        'power',
      ]);
    });

    test('ترحيل وحدة «قلص» إلى «كوب» عند قراءة بيانات الطريقة', () {
      final info = ProductMethodInfo.fromProduct(
        _p(
          name: 'ديزل',
          category: 'وقود ومشتقات',
          price: 700,
          stock: 5,
          unit: 'لتر',
          attributesJson: jsonEncode({
            '_meth': jsonEncode({
              'id': 'liter_price',
              'sellMode': 'unit',
              'multiUnits': [
                {'n': 'قلص', 'p': 3000, 'e': true, 'f': 20},
              ],
            }),
          }),
        ),
      );
      expect(info.multiUnits.first.name, 'كوب');
    });

    test('قاعدة العميل v3: العصائر والمشروبات والحساء منتجات عامة', () {
      expect(inferSaleMethod('عصير مانجو', '').id, 'unit_general');
      expect(inferSaleMethod('شوربه عدس', '').id, 'unit_general');
      expect(inferSaleMethod('أي صنف', 'عصائر وسوائل').id, 'unit_general');
      // عصير بلا كلمة مفتاحية للقطعة كان يسقط في اللتر قبل القاعدة
      expect(inferSaleMethod('يموناده بارد', '').id, 'unit_general');
    });

    test('الدجاج ولحوم الأثاث انتقلت بين الطرق كالمرجع v3', () {
      expect(suggestSaleMethod('دجاج كامل')?.id, 'weight_price');
      expect(inferSaleMethod('كنب زاوية', 'أثاث ومفروشات').id, 'meter_price');
      expect(saleMethodById('variants_color').sections, isNot(contains('أثاث ومفروشات')));
    });

    test('أصناف الوزن تبدأ بلا خيارات تجهيز (WA0096)', () {
      final info = ProductMethodInfo.blank(saleMethodById('weight_price'));
      expect(info.prepOptions, isEmpty);
      final food = ProductMethodInfo.blank(saleMethodById('food_cafe'));
      expect(food.prepOptions, isEmpty);
      final liter = ProductMethodInfo.blank(saleMethodById('liter_price'));
      expect(liter.prepOptions, isNotEmpty);
    });
  });

  group('v3 — قائمة الأنشطة والرموز', () {
    test('عشر مجموعات فوق ست طرق محرك صحيحة', () {
      expect(kEntryGroups.length, 10);
      final engineIds = kSaleMethods.map((m) => m.id).toSet();
      for (final g in kEntryGroups) {
        expect(engineIds, contains(g.engineMethodId));
        expect(g.symbols, isNotEmpty);
        for (final s in g.symbols) {
          expect(s.defaultCategory, isNotEmpty);
          expect(s.id, isNotEmpty);
        }
      }
    });

    test('كل قسم افتراضي موجود في أقسام طريقة المحرك (باستثناءين موثقين)', () {
      // v3: قسما «أطباق رئيسية» و«سوائل عامة» من الرموز فقط — نموذج الإدخال
      // يضيفهما للأقسام المخصصة عند اختيار الرمز.
      const exceptions = {'sym_food': 'أطباق رئيسية', 'sym_liter_general': 'سوائل عامة'};
      for (final g in kEntryGroups) {
        final method = saleMethodById(g.engineMethodId);
        for (final s in g.symbols) {
          if (exceptions.containsKey(s.id)) {
            expect(s.defaultCategory, exceptions[s.id]);
            continue;
          }
          expect(
            method.sections,
            contains(s.defaultCategory),
            reason: '${s.id} → ${s.defaultCategory}',
          );
        }
      }
    });

    test('البحث بالمعرف يعمل والاستبدال آمن', () {
      expect(entryGroupById('grocery_card')!.engineMethodId, 'unit_general');
      expect(entrySymbolById('sym_tv')!.variantPreset, 'screen');
      expect(entrySymbolById('sym_sofa')!.defaultDimensionMode, 'volume');
      expect(entrySymbolById('sym_spice')!.isFineWeight, isTrue);
      expect(entryGroupById('null'), isNull);
      expect(entrySymbolById('null'), isNull);
      expect(entryGroupForMethod('liter_price')!.id, 'liter_price');
    });

    test('تطبيق رمز يجهّز الوحدات والقوالب كما في المرجع', () {
      // رمز عصائر المطاعم: وحدات وجبة بخصم مخزون
      final food = ProductMethodInfo.blank(saleMethodById('food_cafe'));
      applyEntrySymbol(food, entrySymbolById('sym_portions')!);
      expect(
        food.mealOptions.map((o) => o.name).toList(),
        ['ربع', 'نصف', 'حبة كاملة', 'نفر'],
      );
      expect(food.mealOptions.first.stockFactor, 0.25);
      expect(food.mealOptions[1].stockFactor, 0.5);
      expect(food.mealOptions.first.enabled, isTrue);
      expect(food.mealOptions[1].enabled, isFalse);

      // رمز معلبات: الوحدات المقترحة مفعّلة
      final general = ProductMethodInfo.blank(
        saleMethodById('unit_general'),
      );
      applyEntrySymbol(general, entrySymbolById('sym_canned')!);
      expect(
        general.multiUnits.map((u) => u.name).toList(),
        ['حبة', 'علبة', 'شدة', 'كرتون'],
      );
      expect(general.multiUnits.every((u) => u.enabled), isTrue);

      // رمز جوالات: قالب السعة بأول ثلاث قيم
      final variants = ProductMethodInfo.blank(
        saleMethodById('variants_color'),
      );
      applyEntrySymbol(variants, entrySymbolById('sym_phones')!);
      expect(variants.axis1, ['64GB', '128GB', '256GB']);

      // رمز سجاد: نمط القياس مساحة
      final meter = ProductMethodInfo.blank(saleMethodById('meter_price'));
      applyEntrySymbol(meter, entrySymbolById('sym_carpet')!);
      expect(meter.dimensionMode, 'area');

      // أي رمز لتري: وحدة اللتر فقط وبلا تجهيز
      final liter = ProductMethodInfo.blank(saleMethodById('liter_price'));
      applyEntrySymbol(liter, entrySymbolById('sym_pump')!);
      expect(liter.multiUnits.map((u) => u.name).toList(), ['لتر']);
      expect(liter.prepOptions, isEmpty);
    });
  });

  group('v3 — خيارات التجهيز حسب الصنف ودوال ربع الكيلو', () {
    test('v16.47.3 — الحد الأدنى يتبع طريقة البيع (بلا قائمة منسدلة ثانية)', () {
      final w = ProductMethodInfo.blank(saleMethodById('weight_price'));
      // بالمبلغ فقط → الحد الأدنى بالمبلغ
      w.sellMode = 'amount';
      w.syncMinMode();
      expect(w.minMode, 'amount');
      // بالوزن فقط → الحد الأدنى بالجرام
      w.sellMode = 'unit';
      w.syncMinMode();
      expect(w.minMode, 'grams');
      // الاثنان معاً: أول قيمة مدخلة تحسم (المبلغ أولاً ثم الجرام)
      w.sellMode = 'both';
      w.minAmount = 0;
      w.minGrams = 500;
      w.syncMinMode();
      expect(w.minMode, 'grams');
      w.minAmount = 90000;
      w.syncMinMode();
      expect(w.minMode, 'amount');
    });

    test('دجاجة تفتح خيارات الدواجن المتخصصة', () {
      final weight = saleMethodById('weight_price');
      final chicken = getProductSpecificPrepOptions('دجاجة كاملة', weight);
      expect(chicken, containsAll(['نصف دجاجة', 'ربع دجاجة', 'بدون جلد']));
      final meat = getProductSpecificPrepOptions('لحم مفروم', weight);
      expect(meat.first, 'صافي');
      final fish = getProductSpecificPrepOptions('سمك عنتق', weight);
      expect(fish, contains('تنظيف وتجهيز'));
    });

    test('العصير يقترح أكوابه من وحدات المنتج العام', () {
      final general = saleMethodById('unit_general');
      final juice = getSuggestedUnitsForProduct('عصير برتقال', general);
      expect(juice, containsAll(['علبة', 'قارورة']));
      expect(getSuggestedUnitsForProduct('شامبو', general), ['حبة']);
    });

    test('خطوات ربع الكيلو والكيلو العشري', () {
      expect(formatWeightDecimalKg(1750), '1.75');
      expect(formatWeightLabel(250), 'ربع كيلو (0.25 كيلو)');
      expect(formatWeightLabel(750), 'كيلو إلا ربع (0.75 كيلو)');
      expect(nextQuarterWeightGrams(250), 500);
      expect(nextQuarterWeightGrams(370), 500); // يصعد لأقرب ربع
      expect(prevQuarterWeightGrams(500, 250), 250);
      expect(prevQuarterWeightGrams(250, 250), 250); // لا ينزل عن الحد الأدنى
      expect(prevQuarterWeightGrams(370, 250), 250);
    });
  });

  group('v3 — الإضافة السريعة quickOffer', () {
    test('منتج غير مسعّر أو نافد لا يُضاف', () {
      final info = ProductMethodInfo.blank(saleMethodById('unit_general'));
      info.priced = false;
      expect(quickOfferLine(_p(stock: 10, price: 500), info), isNull);
      info.priced = true;
      expect(quickOfferLine(_p(stock: 0, price: 500, active: 1), info), isNull);
      expect(quickOfferLine(_p(stock: 5, price: 500, active: 0), info), isNull);
    });

    test('وجبة: أرخص وحدة متاحة يفي مخزونها بخصم المخزون', () {
      final info = ProductMethodInfo.blank(saleMethodById('food_cafe'));
      info.priced = true;
      info.mealOptions = [
        MethodOption(id: 'a', name: 'ربع', price: 1500, enabled: true, stockFactor: 0.25),
        MethodOption(id: 'b', name: 'كامل', price: 4000, enabled: true, stockFactor: 1),
        MethodOption(id: 'c', name: 'معطل', price: 900, enabled: false, stockFactor: 1),
      ];
      final line = quickOfferLine(_p(stock: 3, price: 4000), info);
      expect(line, isNotNull);
      expect(line!.unitPrice, 1500);
      expect(line.summary, 'ربع');
      expect(line.foodStock, 0.25);
      // وحدة تستهلك 3 أضعاف المخزون تسقط من الخيارات الجاهزة
      final bulk = ProductMethodInfo.blank(saleMethodById('food_cafe'));
      bulk.priced = true;
      bulk.mealOptions = [
        MethodOption(id: 'x', name: 'طبلية', price: 1200, enabled: true, stockFactor: 3),
        MethodOption(id: 'y', name: 'نفر', price: 4000, enabled: true, stockFactor: 1),
      ];
      final line2 = quickOfferLine(_p(stock: 2, price: 4000), bulk);
      expect(line2, isNotNull);
      expect(line2!.summary, 'نفر'); // الطبلية تحتاج مخزوناً أكبر من المتاح
    });

    test('تشكيلات: أرخص تشكيلة متوفرة', () {
      final info = ProductMethodInfo.blank(saleMethodById('variants_color'));
      info.priced = true;
      final variants = [
        _v(1, {'المقاس': 'M', 'اللون': 'أسود'}, 'M • أسود', price: 5000, stockSteps: 0),
        _v(2, {'المقاس': 'L', 'اللون': 'أبيض'}, 'L • أبيض', price: 7000, stockSteps: 3),
        _v(3, {'المقاس': 'S', 'اللون': 'أزرق'}, 'S • أزرق', price: 6000, stockSteps: 2),
      ];
      final line = quickOfferLine(
        _p(stock: 0, price: 9000),
        info,
        variants: variants,
      );
      expect(line, isNotNull);
      expect(line!.variantId, 3);
      expect(line.unitPrice, 6000);
      expect(line.summary, contains('S'));
      expect(quickOfferLine(_p(stock: 0, price: 9000), info), isNull);
    });

    test('وزن: الحد الأدنى هو سطر الإضافة', () {
      final info = ProductMethodInfo.blank(saleMethodById('weight_price'));
      info.priced = true;
      info.sellMode = 'both';
      info.minMode = 'amount';
      info.minAmount = 100000; // 1000 ر.ي
      final line = quickOfferLine(_p(stock: 10, price: 4000), info);
      expect(line, isNotNull);
      expect(line!.unitPrice, 100000);
      expect(line.summary, contains('كيلو'));
      expect(line.stockUnits, closeTo(25.0, 0.01)); // 1000/40 = 25 كيلو
    });

    test('مقاس بالمبلغ: يبدأ من الحد الأدنى مع الكمية التقريبية', () {
      final info = ProductMethodInfo.blank(saleMethodById('liter_price'));
      info.priced = true;
      info.sellMode = 'amount';
      info.minAmount = 80000; // 800 ر.ي
      final line = quickOfferLine(_p(stock: 50, price: 700), info);
      expect(line, isNotNull);
      expect(line!.unitPrice, 80000);
      expect(line.summary, contains('لتر'));
      expect(line.stockUnits, closeTo(80000 / 700, 0.01));
    });

    test('وحدات متعددة: أرخص وحدة مفعّلة ومعامل مخزونها', () {
      final info = ProductMethodInfo.blank(saleMethodById('meter_price'));
      info.priced = true;
      info.sellMode = 'unit';
      info.multiUnits = [
        MethodUnit(name: 'متر', price: 3000, enabled: true, stockFactor: 1),
        MethodUnit(name: 'لفة كاملة', price: 30000, enabled: true, stockFactor: 10),
      ];
      final line = quickOfferLine(_p(stock: 20, price: 3000, unit: 'متر'), info);
      expect(line, isNotNull);
      expect(line!.unitPrice, 3000);
      expect(line.summary, 'متر');
      expect(line.stockUnits, 1);
    });

    test('منتج عام بلا وحدات: سعر التجزئة مباشرة', () {
      final info = ProductMethodInfo.blank(saleMethodById('unit_general'));
      info.priced = true;
      info.multiUnits = [];
      final line = quickOfferLine(
        _p(stock: 4, price: 2500, unit: 'حبة'),
        info,
      );
      expect(line, isNotNull);
      expect(line!.unitPrice, 2500);
    });

    test('وحدات موجودة لكن بلا وحدة مفعّلة بسعر: لا إضافة', () {
      final info = ProductMethodInfo.blank(saleMethodById('unit_general'));
      info.priced = true;
      info.multiUnits = [MethodUnit(name: 'كرتون', price: 0, enabled: true)];
      expect(quickOfferLine(_p(stock: 4, price: 2500), info), isNull);
    });
  });
}
