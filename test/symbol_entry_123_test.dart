// ============================================================
// اختبارات انحدار نظام ١-٢-٣ العام (v16.17)
// دمج ملف العميل المرجعي «إدخال المنتجات والكميات والتسعير (١-٢-٣)»
// على بنية النظام الحقيقية — الثلاثي العام في repos.dart على كل الرموز:
// ① createSymbolProductBasics (الاسم إجباري، الصورة رمز احتياطي، التكلفة اختيارية)
// ② setSymbolProductQty (المتدرج الفوري — الصفر كمية صحيحة)
// ③ saveSymbolProductPricing (وحدة الرمز + الأسعار + التفعيل بقاعدة القفل)
// + المقاسات والألوان لرموز الموضة + تكرار الباركود + حذف المنتج
// ============================================================
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:a2z_horizon/core/product_symbols.dart';
import 'package:a2z_horizon/data/db.dart';
import 'package:a2z_horizon/data/repos.dart';
import 'package:a2z_horizon/ui/merchant/merchant_product_wizard.dart'
    show PricingOption, PricingOptionGroup, decodeOptionGroups, encodeOptionGroups;

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  Future<(Database, Repo, int, int)> buildApp() async {
    final rawDb = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    await Db.createSchema(rawDb);
    Db.inject(rawDb);
    final repo = Repo(Db.instance);
    final merchantId = await rawDb.insert('users', {
      'username': 'merchant',
      'phone': '777220033',
      'password': 'x',
      'name': 'التاجر',
      'role': 'MERCHANT',
      'status': 'ACTIVE',
      'kyc': 'VERIFIED',
      'country': 'YE',
      'avatar': '🥩',
      'createdAt': DateTime.now().toIso8601String(),
    });
    final storeId = await rawDb.insert('stores', {
      'ownerId': merchantId,
      'name': 'متجر الاختبار ١٢٣',
      'category': 'GENERAL',
      'emoji': '🏪',
      'type': 'HQ',
      'parentId': null,
      'status': 'ACTIVE',
      'isOpen': 1,
      'minFreeDelivery': 0,
      'rating': 4.5,
      'createdAt': DateTime.now().toIso8601String(),
    });
    return (rawDb, repo, merchantId, storeId);
  }

  test('①②③ التدفق الثلاثي الكامل برمز اللحوم 🥩 — بلا صورة وبلا تكلفة ثم كمية ثم تسعير يفعّل البيع', () async {
    final (rawDb, repo, merchantId, storeId) = await buildApp();

    // ① بيانات المنتج — الاسم فقط (الصورة تُستكمل برمز الرمز، والتكلفة اختيارية)
    final r1 = await repo.createSymbolProductBasics(
      ownerId: merchantId,
      storeId: storeId,
      symbolName: 'لحوم',
      symbolEmoji: '🥩',
      defaultUnit: 'كيلو',
      name: 'لحم غنم طازج',
    );
    expect(r1.ok, isTrue, reason: 'فشل ①: ${r1.message}');
    final productId = r1.entityId!;

    var list = await repo.products(storeId, onlyActive: false);
    expect(list, hasLength(1));
    var p = list.first;
    expect(p.name, 'لحم غنم طازج');
    expect(p.emoji, '🥩', reason: 'الصورة الاحتياطية = رمز الرمز');
    expect(p.image, '🥩');
    expect(p.unit, 'كيلو', reason: 'الوحدة الافتراضية من الرمز');
    expect(p.price, 0, reason: 'المنتج يبدأ بلا سعر');
    expect(p.stock, 0, reason: 'الكمية تبدأ صفراً');
    expect(p.active, 0, reason: 'غير ظاهر للزبون قبل التسعير');
    expect(p.tracksQuantity, isTrue, reason: 'رمز اللحوم مخزون دائم');
    expect(p.price <= 0, isTrue, reason: 'عدّاد «بانتظار السعر» يعدّه غير مسعّر');

    // ② الكمية — المتدرج: صفر مسموح ثم 5 كيلو
    final r0 = await repo.setSymbolProductQty(ownerId: merchantId, productId: productId, qtyUnits: 0);
    expect(r0.ok, isTrue, reason: 'الصفر كمية صحيحة: ${r0.message}');
    final r2 = await repo.setSymbolProductQty(ownerId: merchantId, productId: productId, qtyUnits: 5);
    expect(r2.ok, isTrue, reason: 'فشل ②: ${r2.message}');
    p = (await repo.products(storeId, onlyActive: false)).first;
    expect(p.stock, 5);

    // ③ التسعير والبيع — وحدة الرمز + الأسعار الثلاثية + السعر الخاص
    final r3 = await repo.saveSymbolProductPricing(
      ownerId: merchantId,
      storeId: storeId,
      productId: productId,
      unit: 'كيلو',
      retailPrice: 250000, // 2500 ر.ي بالفلس
      wholesalePrice: 220000,
      wholesaleMinQty: 10,
      bulkPrice: 200000,
      bulkMinQty: 20,
      isSpecialPrice: true,
    );
    expect(r3.ok, isTrue, reason: 'فشل ③: ${r3.message}');
    p = (await repo.products(storeId, onlyActive: false)).first;
    expect(p.price, 250000);
    expect(p.wholesalePrice, 220000);
    expect(p.bulkPrice, 200000);
    expect(p.isSpecialPrice, 1, reason: 'سعران مفعّلان فالسعر الخاص يبقى');
    expect(p.active, 1, reason: 'التسعير يُفعّل البيع');
    expect(p.effectivePriceForQty(12), 220000, reason: '12 كيلو ≥ أدنى الجملة');
    expect(p.effectivePriceForQty(25), 200000, reason: '25 كيلو ≥ أدنى جملة الجملة');
    expect(p.effectivePriceForQty(2), 250000);
    await rawDb.close();
  });

  test('رمز الملابس 👕 — المقاسات والألوان تُحفظ بصيغة المتغيرات القائمة وتُقرأ', () async {
    final (rawDb, repo, merchantId, storeId) = await buildApp();
    final r = await repo.createSymbolProductBasics(
      ownerId: merchantId,
      storeId: storeId,
      symbolName: 'ملابس',
      symbolEmoji: '👕',
      defaultUnit: 'حبة',
      name: 'تيشيرت قطني صيفي',
      costPrice: 250000,
      desc: 'قطن 100% عالي الجودة',
      barcode: '1001003',
      sizes: ['M', 'L', 'XL'],
      colors: ['أسود', 'أزرق'],
    );
    expect(r.ok, isTrue, reason: r.message);
    final p = (await repo.products(storeId, onlyActive: false)).first;
    expect(p.attributeSegments['المقاس'], 'M, L, XL');
    expect(p.attributeSegments['اللون'], 'أسود, أزرق');
    expect(p.costPrice, 250000, reason: 'التكلفة اختيارية تُحفظ عند إدخالها');
    expect(p.barcode, '1001003');
    await rawDb.close();
  });

  test('رمز الوجبات 🍔 — كمية محضّرة PREPARED وعدادات «بدون كمية/متوفر» صحيحة', () async {
    final (rawDb, repo, merchantId, storeId) = await buildApp();
    final r1 = await repo.createSymbolProductBasics(
      ownerId: merchantId,
      storeId: storeId,
      symbolName: 'وجبات ومطاعم',
      symbolEmoji: '🍔',
      defaultUnit: 'نفر',
      name: 'مندي دجاج بلدي',
      stockType: 'PREPARED',
    );
    expect(r1.ok, isTrue, reason: r1.message);
    final id = r1.entityId!;
    final r2 = await repo.createSymbolProductBasics(
      ownerId: merchantId,
      storeId: storeId,
      symbolName: 'وجبات ومطاعم',
      symbolEmoji: '🍔',
      defaultUnit: 'نفر',
      name: 'فضيحة دجاج',
      stockType: 'PREPARED',
    );
    expect(r2.ok, isTrue, reason: r2.message);
    await repo.setSymbolProductQty(ownerId: merchantId, productId: id, qtyUnits: 25);
    final list = await repo.products(storeId, onlyActive: false);
    final zero = list.where((p) => p.tracksQuantity && p.stock <= 0).length;
    final instock = list.where((p) => p.tracksQuantity && p.stock > 0).length;
    expect(zero, 1, reason: 'فلتر «بدون كمية»');
    expect(instock, 1, reason: 'فلتر «متوفر»');
    final prepared = list.where((p) => p.name == 'مندي دجاج بلدي').first;
    expect(prepared.stockType, 'PREPARED');
    await rawDb.close();
  });

  test('قاعدة قفل السعر الخاص — سعر واحد فقط يُلغي «السعر الخاص» تلقائياً', () async {
    final (rawDb, repo, merchantId, storeId) = await buildApp();
    final r1 = await repo.createSymbolProductBasics(
      ownerId: merchantId,
      storeId: storeId,
      symbolName: 'منتج عام',
      symbolEmoji: '📦',
      defaultUnit: 'حبة',
      name: 'منتج تجريبي',
    );
    final id = r1.entityId!;
    final r3 = await repo.saveSymbolProductPricing(
      ownerId: merchantId,
      storeId: storeId,
      productId: id,
      unit: 'حبة',
      retailPrice: 100000,
      isSpecialPrice: true,
    );
    expect(r3.ok, isTrue, reason: r3.message);
    expect(r3.message, contains('أُلغي'), reason: 'الرسالة توضح الإلغاء التلقائي');
    final p = (await repo.products(storeId, onlyActive: false)).first;
    expect(p.isSpecialPrice, 0);
    expect(p.canUseSpecialPrice, isFalse);
    await rawDb.close();
  });

  test('تكرار الباركود يُرفض في ① — والوحدة تُحفظ من التسعير (نص كيلو)', () async {
    final (rawDb, repo, merchantId, storeId) = await buildApp();
    final first = await repo.createSymbolProductBasics(
      ownerId: merchantId,
      storeId: storeId,
      symbolName: 'لحوم',
      symbolEmoji: '🥩',
      defaultUnit: 'كيلو',
      name: 'لحم أول',
      barcode: 'BAR-001',
    );
    expect(first.ok, isTrue, reason: first.message);
    final dup = await repo.createSymbolProductBasics(
      ownerId: merchantId,
      storeId: storeId,
      symbolName: 'لحوم',
      symbolEmoji: '🥩',
      defaultUnit: 'كيلو',
      name: 'لحم ثانٍ',
      barcode: 'BAR-001',
    );
    expect(dup.ok, isFalse, reason: 'الباركود المكرر يجب أن يُرفض');
    expect(dup.message, contains('مستخدم'));

    // تغيير وحدة البيع من التسعير — القيمة الجديدة تُحفظ
    final r3 = await repo.saveSymbolProductPricing(
      ownerId: merchantId,
      storeId: storeId,
      productId: first.entityId!,
      unit: 'ربع كيلو',
      retailPrice: 80000,
    );
    expect(r3.ok, isTrue, reason: r3.message);
    final p = (await repo.products(storeId, onlyActive: false)).first;
    expect(p.unit, 'ربع كيلو');
    expect(p.price, 80000);
    await rawDb.close();
  });

  test('منتج قديم «عند الطلب» — إدخال كمية يفعّل تتبع المخزون تلقائياً', () async {
    final (rawDb, repo, merchantId, storeId) = await buildApp();
    final pid = await rawDb.insert('products', {
      'storeId': storeId,
      'name': 'خدمة قديمة',
      'desc': '',
      'productType': 'READY',
      'price': 50000,
      'wholesalePrice': 0,
      'bulkPrice': 0,
      'stock': 0,
      'unit': 'حبة',
      'unitStep': 1.0,
      'pricingType': 'FIXED',
      'stockType': 'ON_DEMAND',
      'emoji': '📦',
      'active': 1,
    });
    final r = await repo.setSymbolProductQty(ownerId: merchantId, productId: pid, qtyUnits: 7);
    expect(r.ok, isTrue, reason: r.message);
    final p = (await repo.products(storeId, onlyActive: false)).first;
    expect(p.stockType, 'STOCK', reason: 'إدخال رقم يفعّل تتبع الكمية');
    expect(p.stock, 7);
    await rawDb.close();
  });

  test('حذف منتج من قائمة «المنتجات المضافة» — يعمل ويختفي من العدادات', () async {
    final (rawDb, repo, merchantId, storeId) = await buildApp();
    final r1 = await repo.createSymbolProductBasics(
      ownerId: merchantId,
      storeId: storeId,
      symbolName: 'مخبوزات',
      symbolEmoji: '🥖',
      defaultUnit: 'حبة',
      name: 'خبز تنور',
    );
    final id = r1.entityId!;
    final del = await repo.deleteProduct(ownerId: merchantId, productId: id);
    expect(del.ok, isTrue, reason: del.message);
    final list = await repo.products(storeId, onlyActive: false);
    expect(list, isEmpty);
    await rawDb.close();
  });

  test('الرموز الـ 15 — الوحدات والافتراضيات تطابق الملف المرجعي حرفياً (11 أصيلة + 4 من ملف HTML: أثاث/كهربائية/مواد غذائية/صيدلية) — قرار ٢٠٢٦/١٢/١٤: حذف الأسماك، السمك ضمن اللحوم', () async {
    // بيانات الملف المرجعي كما هي — فحص تعاقدي للتكامل
    final expected = {
      'meals': ('وجبات ومطاعم', '🍔', 'نفر'),
      'meat': ('لحوم', '🥩', 'كيلو'),
      'spices': ('بهارات', '🌶️', 'كيلو'),
      'fruits': ('فواكه وخضار', '🍎', 'كيلو'),
      'bakery': ('مخبوزات', '🥖', 'حبة'),
      'juice': ('عصائر ومشروبات', '🧃', 'قلاص'),
      'fuel': ('طرمبات وسوائل', '⛽', 'لتر'),
      'clothes': ('ملابس', '👕', 'حبة'),
      'shoes': ('أحذية', '👟', 'حبة'),
      'furniture': ('أثاث', '🛋️', 'طقم'),
      'electric': ('أدوات كهربائية', '🔌', 'حبة'),
      'grocery': ('مواد غذائية', '🛒', 'كيلو'),
      'pharmacy': ('صيدلية', '💊', 'علبة'),
      'electronics': ('إلكترونيات', '📱', 'حبة'),
      'general': ('منتج عام', '📦', 'حبة'),
    };
    expect(kProductSymbols.length, 15);
    expect(kProductSymbols.any((s) => s.id == 'fish'), isFalse, reason: 'رمز الأسماك محذوف — قرار العميل ٢٠٢٦/١٢/١٤');
    expect(symbol123ById('meat').fields.firstWhere((f) => f.key == 'نوع اللحم').options, contains('سمك'), reason: 'السمك يُباع ضمن اللحوم');
    for (final s in kProductSymbols) {
      final e = expected[s.id]!;
      expect(s.name, e.$1, reason: 'اسم الرمز ${s.id}');
      expect(s.emoji, e.$2, reason: 'رمز ${s.id}');
      expect(s.defaultUnit, e.$3, reason: 'الوحدة الافتراضية ${s.id}');
    }
    // الرموز الأربعة الجديدة من الملف المرجعي — وحداتها حرفياً من HTML
    expect(symbol123ById('furniture').units, ['طقم', 'حبة']);
    expect(symbol123ById('electric').units, ['حبة', 'متر', 'لفة', 'كرتون']);
    expect(symbol123ById('grocery').units, ['كيلو', 'حبة', 'علبة', 'كيس', 'كرتون']);
    expect(symbol123ById('pharmacy').units, ['علبة', 'شريط', 'حبة']);
    expect(isFoodSymbol123('meals'), isTrue, reason: 'رمز الوجبات يفتح محرر الأحجام والإضافات');
    expect(sellsByWeight123('meat'), isTrue, reason: 'اللحوم بالوزن — تعدد وحدات وبالمبلغ');
    expect(sellsByWeight123('grocery'), isTrue);
    expect(sellsByWeight123('fuel'), isTrue);
    expect(sellsByWeight123('clothes'), isFalse, reason: 'الملابس لا تُباع بالوزن');
    expect(sellsByWeight123('pharmacy'), isFalse);
    expect(symbol123ById('hotel'), kDefaultSymbol123, reason: 'الفندق خدمة وليس منتجاً — غير موجود في رموز المنتجات');
    final clothes = symbol123ById('clothes');
    expect(clothes.hasVariants, isTrue);
    final shoes = symbol123ById('shoes');
    expect(shoes.hasVariants, isTrue);
    expect(shoes.isShoes, isTrue);
    expect(symbol123ForProduct('🍽️').id, 'meals', reason: 'رموز الطعام القديمة تعود للوجبات');
    expect(symbol123ForProduct('؟؟').id, 'general', reason: 'البقية عامة');
    expect(buildVariants123(['M'], []).startsWith('المقاس:'), isTrue);
  });

  // ============================================================
  // v16.18.4 — التسعير الذكي حسب الرمز (من الملف المرجعي HTML)
  // ============================================================

  test('الوجبات 🍔 — الأحجام والإضافات من شاشة ③ تُحفظ OPTIONS وتسترجع بأسعارها المطلقة', () async {
    final (rawDb, repo, merchantId, storeId) = await buildApp();
    final r1 = await repo.createSymbolProductBasics(
      ownerId: merchantId,
      storeId: storeId,
      symbolName: 'وجبات ومطاعم',
      symbolEmoji: '🍔',
      defaultUnit: 'نفر',
      name: 'سندوتش شاورما دجاج',
      stockType: 'PREPARED',
    );
    final id = r1.entityId!;
    // الأحجام: صغير 600 / وسط 800 / كبير 1100 (كصورة العميل) — الأساسي = أول حجم
    final sizeGroup = PricingOptionGroup(title: 'الحجم', requiredGroup: true, options: [
      PricingOption(name: 'صغير', extraMinor: 0),
      PricingOption(name: 'وسط', extraMinor: 20000),
      PricingOption(name: 'كبير', extraMinor: 50000),
    ]);
    // الإضافات: شطة/ثوم مجانية + مايونيز 100 + جبن شيدر 150
    final addonGroup = PricingOptionGroup(title: 'الإضافات', requiredGroup: false, options: [
      PricingOption(name: 'شطة', extraMinor: 0),
      PricingOption(name: 'ثوم', extraMinor: 0),
      PricingOption(name: 'مايونيز', extraMinor: 10000),
      PricingOption(name: 'جبن شيدر', extraMinor: 15000),
    ]);
    final r3 = await repo.saveSymbolProductPricing(
      ownerId: merchantId,
      storeId: storeId,
      productId: id,
      unit: 'نفر',
      retailPrice: 60000, // الأساسي = سعر أول حجم (600 ر.ي)
      costPrice: 45000,
      pricingType: 'OPTIONS',
      optionsJson: encodeOptionGroups([sizeGroup, addonGroup]),
    );
    expect(r3.ok, isTrue, reason: 'فشل حفظ الوجبة: ${r3.message}');
    final p = (await repo.products(storeId, onlyActive: false)).first;
    expect(p.pricingType, 'OPTIONS');
    expect(p.price, 60000, reason: 'السعر الأساسي = أول حجم');
    expect(p.costPrice, 45000, reason: 'التكلفة تُحفظ مع التسعير');
    expect(p.active, 1);
    final groups = decodeOptionGroups(p.optionsJson);
    expect(groups, hasLength(2));
    expect(groups[0].title, 'الحجم');
    expect(groups[0].requiredGroup, isTrue);
    expect(groups[0].options, hasLength(3));
    // الأسعار المطلقة للزبون = الأساسي + الفرق — كما في واجهة العميل
    expect(groups[0].options[1].name, 'وسط');
    expect(p.price + groups[0].options[1].extraMinor, 80000, reason: 'وسط = 800 ر.ي');
    expect(p.price + groups[0].options[2].extraMinor, 110000, reason: 'كبير = 1100 ر.ي');
    expect(groups[1].title, 'الإضافات');
    expect(groups[1].requiredGroup, isFalse);
    expect(groups[1].options, hasLength(4));
    expect(groups[1].options[2].extraMinor, 10000, reason: 'مايونيز +100');
    await rawDb.close();
  });

  test('البقالة 🛒 — البيع بالمبلغ المرجعي (WEIGHT) — الزبون يكتب المبلغ فتُحسب الكمية', () async {
    final (rawDb, repo, merchantId, storeId) = await buildApp();
    final r1 = await repo.createSymbolProductBasics(
      ownerId: merchantId,
      storeId: storeId,
      symbolName: 'مواد غذائية',
      symbolEmoji: '🛒',
      defaultUnit: 'كيلو',
      name: 'جبن أبيض بلدي',
    );
    final id = r1.entityId!;
    // تفعيل البيع بالمبلغ — سعر الكيلو المرجعي 4000 ر.ي
    final r3 = await repo.saveSymbolProductPricing(
      ownerId: merchantId,
      storeId: storeId,
      productId: id,
      unit: 'كيلو',
      retailPrice: 400000, // سعر الكيلو المرجعي
      costPrice: 320000,
      pricingType: 'WEIGHT',
      unitPrice: 400000,
      optionsJson: '',
    );
    expect(r3.ok, isTrue, reason: 'فشل تفعيل البيع بالمبلغ: ${r3.message}');
    expect(r3.message, contains('بالمبلغ'));
    final p = (await repo.products(storeId, onlyActive: false)).first;
    expect(p.pricingType, 'WEIGHT');
    expect(p.unitPrice, 400000, reason: 'سعر الكيلو المرجعي للزبون');
    expect(p.price, 400000);
    // الزبون يكتب 2000 ر.ي → يحصل على 0.5 كيلو (بخطوة 0.25): priceMode منطق الواجهة
    await rawDb.close();
  });

  test('البقالة 🛒 — تعدد وحدات البيع بأسعار مستقلة (كيلو 4000 + ربع كيلو 1000) → OPTIONS', () async {
    final (rawDb, repo, merchantId, storeId) = await buildApp();
    final r1 = await repo.createSymbolProductBasics(
      ownerId: merchantId,
      storeId: storeId,
      symbolName: 'مواد غذائية',
      symbolEmoji: '🛒',
      defaultUnit: 'كيلو',
      name: 'زيتون أخضر مخلل',
    );
    final id = r1.entityId!;
    final unitGroup = PricingOptionGroup(title: 'وحدة البيع', requiredGroup: true, options: [
      PricingOption(name: 'كيلو', extraMinor: 0),
      PricingOption(name: 'ربع كيلو', extraMinor: -300000), // ربع كيلو = 1000 ر.ي = 100000 فلس (4000-3000)
    ]);
    final r3 = await repo.saveSymbolProductPricing(
      ownerId: merchantId,
      storeId: storeId,
      productId: id,
      unit: 'كيلو',
      retailPrice: 400000,
      pricingType: 'OPTIONS',
      optionsJson: encodeOptionGroups([unitGroup]),
    );
    expect(r3.ok, isTrue, reason: r3.message);
    final p = (await repo.products(storeId, onlyActive: false)).first;
    expect(p.pricingType, 'OPTIONS');
    final groups = decodeOptionGroups(p.optionsJson);
    expect(groups.first.title, 'وحدة البيع');
    expect(p.price + groups.first.options[1].extraMinor, 100000, reason: 'ربع كيلو = 1000 ر.ي = 100000 فلس');
    await rawDb.close();
  });

  test('التحقق من التسعير الذكي — WEIGHT بلا سعر مرجعي وOPTIONS بلا خيارات تُرفض', () async {
    final (rawDb, repo, merchantId, storeId) = await buildApp();
    final r1 = await repo.createSymbolProductBasics(
      ownerId: merchantId,
      storeId: storeId,
      symbolName: 'لحوم',
      symbolEmoji: '🥩',
      defaultUnit: 'كيلو',
      name: 'لحم غنم',
    );
    final id = r1.entityId!;
    final rw = await repo.saveSymbolProductPricing(
      ownerId: merchantId,
      storeId: storeId,
      productId: id,
      unit: 'كيلو',
      retailPrice: 250000,
      pricingType: 'WEIGHT',
      unitPrice: 0,
    );
    expect(rw.ok, isFalse, reason: 'WEIGHT بلا unitPrice يجب أن يُرفض');
    expect(rw.message, contains('المرجعي'));
    final ro = await repo.saveSymbolProductPricing(
      ownerId: merchantId,
      storeId: storeId,
      productId: id,
      unit: 'كيلو',
      retailPrice: 250000,
      pricingType: 'OPTIONS',
      optionsJson: '',
    );
    expect(ro.ok, isFalse, reason: 'OPTIONS بلا مجموعات يجب أن يُرفض');
    // المسار البسيط القديم بلا pricingType لا يزال يعمل كما هو (تمرير null = أبقِ الحالي)
    final rs = await repo.saveSymbolProductPricing(
      ownerId: merchantId,
      storeId: storeId,
      productId: id,
      unit: 'كيلو',
      retailPrice: 250000,
    );
    expect(rs.ok, isTrue, reason: rs.message);
    await rawDb.close();
  });
}
