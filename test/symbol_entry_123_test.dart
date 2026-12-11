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

  test('الرموز الـ 12 — الوحدات والافتراضيات تطابق الملف المرجعي حرفياً', () async {
    // بيانات الملف المرجعي كما هي — فحص تعاقدي للتكامل
    final expected = {
      'meals': ('وجبات ومطاعم', '🍔', 'نفر'),
      'meat': ('لحوم', '🥩', 'كيلو'),
      'fish': ('أسماك', '🐟', 'كيلو'),
      'spices': ('بهارات', '🌶️', 'كيلو'),
      'fruits': ('فواكه وخضار', '🍎', 'كيلو'),
      'bakery': ('مخبوزات', '🥖', 'حبة'),
      'juice': ('عصائر ومشروبات', '🧃', 'قلاص'),
      'fuel': ('طرمبات وسوائل', '⛽', 'لتر'),
      'clothes': ('ملابس', '👕', 'حبة'),
      'shoes': ('أحذية', '👟', 'حبة'),
      'electronics': ('إلكترونيات', '📱', 'حبة'),
      'general': ('منتج عام', '📦', 'حبة'),
    };
    expect(kProductSymbols.length, 12);
    for (final s in kProductSymbols) {
      final e = expected[s.id]!;
      expect(s.name, e.$1, reason: 'اسم الرمز ${s.id}');
      expect(s.emoji, e.$2, reason: 'رمز ${s.id}');
      expect(s.defaultUnit, e.$3, reason: 'الوحدة الافتراضية ${s.id}');
    }
    final clothes = symbol123ById('clothes');
    expect(clothes.hasVariants, isTrue);
    final shoes = symbol123ById('shoes');
    expect(shoes.hasVariants, isTrue);
    expect(shoes.isShoes, isTrue);
    expect(symbol123ForProduct('🍽️').id, 'meals', reason: 'رموز الطعام القديمة تعود للوجبات');
    expect(symbol123ForProduct('؟؟').id, 'general', reason: 'البقية عامة');
    expect(buildVariants123(['M'], []).startsWith('المقاس:'), isTrue);
  });
}
