// ============================================================
// اختبارات انحدار v16.19 — الملف المرجعي المحدّث
// A2Z_Horizon_Product_System_Updated.html:
//  ① حقول المواصفات المنفصلة لكل رمز → attributesJson
//  ② خيارات التجهيز (لحم/بهارات/وقود) → مجموعة «التجهيز» في optionsJson
//  ③ توليد التشكيلات الحقيقية (أثاث: موديل×لون، إلكترونيات: حالة الجهاز×اللون
//     بقرار العميل ٢٠٢٦/١٢/١٣ — الحقول الأربعة النصية الأساس بدل سعة/RAM)
//     بمخزون ٠ وسعر يبدأ من الصفر — «لا يتم افتراض كميات غير مدخلة»
//  ④ الكمية لكل تشكيلة (setSymbolVariantQty)
//  ⑤ أسعار التشكيلات (saveProductVariants) — سعر التجزئة = الأقل
//  ⑥ الحفاظ على مجموعة «التجهيز» عند التسعير بالوزن/المبلغ
// ============================================================
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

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
      'phone': '777889900',
      'password': 'x',
      'name': 'التاجر',
      'role': 'MERCHANT',
      'status': 'ACTIVE',
      'kyc': 'VERIFIED',
      'country': 'YE',
      'avatar': '🛋️',
      'createdAt': DateTime.now().toIso8601String(),
    });
    final storeId = await rawDb.insert('stores', {
      'ownerId': merchantId,
      'name': 'متجر الاختبار المحدث',
      'category': 'GENERAL',
      'emoji': '🏬',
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

  test('١) لحوم 🥩 — مواصفات منفصلة + خيارات التقطيع تُحفظ وتظهر للزبون', () async {
    final (rawDb, repo, merchantId, storeId) = await buildApp();
    final r = await repo.createSymbolProductBasics(
      ownerId: merchantId,
      storeId: storeId,
      symbolName: 'لحوم',
      symbolEmoji: '🥩',
      defaultUnit: 'كيلو',
      name: 'لحم غنمي بلدي طازج',
      attributes: {'نوع اللحم': 'غنمي بلدي', 'القطعة / المصدر': 'كتف'},
      prepOptions: ['أوصال', 'مفروم', 'شرائح'],
    );
    expect(r.ok, isTrue, reason: 'فشل الحفظ: ${r.message}');
    final pid = r.entityId!;

    final row = (await rawDb.query('products', where: 'id = ?', whereArgs: [pid])).first;
    // المواصفات المنفصلة في attributesJson — كما يراها الزبون في «المواصفات»
    final attrs = (row['attributesJson'] as String);
    final map = Map<String, String>.from(jsonDecode(attrs) as Map);
    expect(map['نوع اللحم'], 'غنمي بلدي');
    expect(map['القطعة / المصدر'], 'كتف');
    // خيارات التقطيع → مجموعة «التجهيز» بصيغة مجموعات الخيارات القائمة
    final oj = (row['optionsJson'] as String);
    expect(oj, isNotEmpty, reason: 'مجموعة التجهيز مفقودة');
    final groups = jsonDecode(oj) as List;
    expect(groups.first['title'], 'التجهيز');
    expect((groups.first['options'] as List).length, 3);
    // الخيارات مجانية (extra: 0)
    expect((groups.first['options'] as List).first['extra'], 0);
    await rawDb.close();
  });

  test('٢) أثاث 🛋️ — تشكيلات حقيقية موديل×لون بمخزون صفر وسعر صفر + صور الألوان', () async {
    final (rawDb, repo, merchantId, storeId) = await buildApp();
    const sofaImg = 'data:image/jpeg;base64,SOFA';
    const beigeImg = 'data:image/jpeg;base64,BEIGE';
    final r = await repo.createSymbolProductBasics(
      ownerId: merchantId,
      storeId: storeId,
      symbolName: 'أثاث',
      symbolEmoji: '🛋️',
      defaultUnit: 'طقم',
      name: 'أريكة صالة ملكية مودرن',
      attributes: {'الطول (سم)': '220', 'العرض / العمق (سم)': '90', 'الارتفاع (سم)': '85', 'نوع القماش': 'مخمل تركي', 'نوع الخشب': 'خشب زان', 'التوصيل والتركيب': 'شامل التوصيل والتركيب'},
      variantSpecs: [
        (options: {'الموديل / عدد المقاعد': '3 مقاعد', 'اللون': 'بيج'}, label: '3 مقاعد • بيج', image: beigeImg),
        (options: {'الموديل / عدد المقاعد': 'ركنة زاوية', 'اللون': 'رمادي'}, label: 'ركنة زاوية • رمادي', image: sofaImg),
      ],
      variantsText: 'الموديل: 3 مقاعد, ركنة زاوية | اللون: بيج, رمادي',
    );
    expect(r.ok, isTrue, reason: 'فشل الحفظ: ${r.message}');
    final pid = r.entityId!;

    // صف تشكيلة لكل تركيبة — المخزون والسعر يبدآن بصفر
    final vars = await repo.variantsOf(pid);
    expect(vars.length, 2, reason: 'يجب توليد تشكيلتين (موديل×لون)');
    expect(vars.first.stockSteps, 0, reason: 'المخزون يبدأ صفراً — لا افتراض كميات');
    expect(vars.first.label, '3 مقاعد • بيج');
    // صورة التشكيلة = صورة اللون
    expect(vars.first.image, beigeImg);
    // سطر المحاور النصي
    final row = (await rawDb.query('products', where: 'id = ?', whereArgs: [pid])).first;
    expect((row['variants'] as String).contains('الموديل'), isTrue);
    // صور الألوان في variantsJson بصيغة v16.13
    final vj = (row['variantsJson'] as String);
    expect(vj, isNotEmpty);
    final list = jsonDecode(vj) as List;
    expect(list.length, 2);
    expect(list.first['c'], 'بيج');
    await rawDb.close();
  });

  test('٣) إلكترونيات 📱 — محاور العميل (حالة الجهاز×اللون) والمواصفات النصية الأربع والكمية لكل تشكيلة', () async {
    final (rawDb, repo, merchantId, storeId) = await buildApp();
    final specs = <({Map<String, String> options, String label, String image})>[
      for (final c in ['وارد أمريكي', 'مستخدم'])
        for (final col in ['أسود', 'أزرق'])
          (
            options: {'حالة الجهاز': c, 'اللون': col},
            label: '$c • $col',
            image: '',
          ),
    ];
    final r = await repo.createSymbolProductBasics(
      ownerId: merchantId,
      storeId: storeId,
      symbolName: 'إلكترونيات',
      symbolEmoji: '📱',
      defaultUnit: 'حبة',
      name: 'هاتف ذكي برو ماكس',
      attributes: {'الذاكرة الداخلية': '256GB', 'الرام أو المعالج': '8GB', 'البطارية والشرائح': '4500mAh', 'الإصدار أو الموديل': 'iPhone 15 Pro'},
      variantSpecs: specs,
    );
    expect(r.ok, isTrue, reason: 'فشل الحفظ: ${r.message}');
    final pid = r.entityId!;
    final vars = await repo.variantsOf(pid);
    expect(vars.length, 4, reason: 'حالتان × لونان = ٤ تشكيلات');
    // المواصفات الأربع النصية تُحفظ وتظهر للزبون في «المواصفات»
    final row = (await rawDb.query('products', where: 'id = ?', whereArgs: [pid])).first;
    final map = Map<String, String>.from(jsonDecode(row['attributesJson'] as String) as Map);
    expect(map['الذاكرة الداخلية'], '256GB');
    expect(map['الرام أو المعالج'], '8GB');
    expect(map['البطارية والشرائح'], '4500mAh');
    expect(map['الإصدار أو الموديل'], 'iPhone 15 Pro');

    // ② الكمية لكل تشكيلة — متدرج منفصل يحفظ stockSteps
    final v0 = vars.first;
    final rq = await repo.setSymbolVariantQty(ownerId: merchantId, productId: pid, variantId: v0.id, qtyUnits: 5);
    expect(rq.ok, isTrue, reason: 'فشل تحديث كمية التشكيلة: ${rq.message}');
    final after = await repo.variantsOf(pid);
    expect(after.first.stockSteps, 5);
    expect(after[1].stockSteps, 0, reason: 'بقية التشكيلات لا تتأثر');
    // ملكية خاطئة تُرفض
    final bad = await repo.setSymbolVariantQty(ownerId: merchantId + 999, productId: pid, variantId: v0.id, qtyUnits: 3);
    expect(bad.ok, isFalse);
    await rawDb.close();
  });

  test('٤) أسعار التشكيلات (saveProductVariants) — سعر التجزئة = الأقل كما في الملف المرجعي', () async {
    final (rawDb, repo, merchantId, storeId) = await buildApp();
    final r = await repo.createSymbolProductBasics(
      ownerId: merchantId,
      storeId: storeId,
      symbolName: 'ملابس',
      symbolEmoji: '👕',
      defaultUnit: 'حبة',
      name: 'ثوب رجالي فاخر',
      variantSpecs: [
        (options: {'المقاس': 'L', 'اللون': 'أبيض'}, label: 'L • أبيض', image: ''),
        (options: {'المقاس': 'XL', 'اللون': 'أسود'}, label: 'XL • أسود', image: ''),
      ],
    );
    expect(r.ok, isTrue);
    final pid = r.entityId!;
    // املأ المخزون أولاً — يجب أن يبقى بعد حفظ الأسعار
    final vars = await repo.variantsOf(pid);
    await repo.setSymbolVariantQty(ownerId: merchantId, productId: pid, variantId: vars[0].id, qtyUnits: 8);
    await repo.setSymbolVariantQty(ownerId: merchantId, productId: pid, variantId: vars[1].id, qtyUnits: 3);

    // أسعار التشكيلات: 11500 و 12000 — الأقل يجب أن يصير سعر البيع
    final sv = await repo.saveProductVariants(
      ownerId: merchantId,
      storeId: storeId,
      productId: pid,
      variants: [
        (options: vars[0].options, price: 1150000, priceDelta: 0, stockSteps: 8, barcode: '', image: ''),
        (options: vars[1].options, price: 1200000, priceDelta: 0, stockSteps: 3, barcode: '', image: ''),
      ],
    );
    expect(sv.ok, isTrue, reason: 'فشل حفظ أسعار التشكيلات: ${sv.message}');
    final after = await repo.variantsOf(pid);
    expect(after[0].price, 1150000);
    expect(after[0].stockSteps, 8, reason: 'المخزون يجب أن يبقى');
    expect(after[1].price, 1200000);

    // التسعير الأساسي = الأقل (كما يفعل محرر شاشة ٣)
    final sp = await repo.saveSymbolProductPricing(
      ownerId: merchantId,
      storeId: storeId,
      productId: pid,
      unit: 'حبة',
      retailPrice: 1150000,
    );
    expect(sp.ok, isTrue);
    await rawDb.close();
  });

  test('٥) بهارات 🌶️ — مجموعة «التجهيز» تبقى بعد التسعير بالوزن والمبلغ', () async {
    final (rawDb, repo, merchantId, storeId) = await buildApp();
    final r = await repo.createSymbolProductBasics(
      ownerId: merchantId,
      storeId: storeId,
      symbolName: 'بهارات',
      symbolEmoji: '🌶️',
      defaultUnit: 'كيلو',
      name: 'بهارات مشكلة فاخرة',
      attributes: {'درجة الطحن': 'ناعم'},
      prepOptions: ['مطحون ناعم', 'حب كامل'],
    );
    expect(r.ok, isTrue);
    final pid = r.entityId!;
    final before = (await rawDb.query('products', where: 'id = ?', whereArgs: [pid])).first['optionsJson'] as String;
    expect(before, isNotEmpty);

    // التسعير بالوزن (البيع بالمبلغ) مع optionsJson=null — يجب أن تبقى مجموعة التجهيز
    final sp = await repo.saveSymbolProductPricing(
      ownerId: merchantId,
      storeId: storeId,
      productId: pid,
      unit: 'كيلو',
      retailPrice: 420000,
      pricingType: 'WEIGHT',
      unitPrice: 420000,
    );
    expect(sp.ok, isTrue, reason: 'فشل التسعير: ${sp.message}');
    final after = (await rawDb.query('products', where: 'id = ?', whereArgs: [pid])).first['optionsJson'] as String;
    expect(after, isNotEmpty, reason: 'مجموعة التجهيز مُسحت بعد تسعير WEIGHT — يجب أن تبقى للزبون');
    expect((jsonDecode(after) as List).first['title'], 'التجهيز');
    await rawDb.close();
  });
}
