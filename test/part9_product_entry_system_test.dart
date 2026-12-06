// ============================================================
// A2Z HORIZON — اختبارات نظام إدخال المنتجات الجديد (v16.11)
// طلب العميل 6/12: التاجر يدخل المنتج مرة واحدة والبيانات مفصولة عن
// التسعير عن الكمية — قواعد هذه الخدمة مثبتة هنا:
// 1) وحدة البيع بخطوة زيادة (نص نفر) والسعر يحسب بخطوة.
// 2) كل طريقة تسعير تحتوي 3 مستويات بيع، وسعر الوحدة × الخطوة.
// 3) قاعدة قفل «طلب سعر خاص»: لا تفعيل إلا بسعرين على الأقل،
//    وإلغاء أحد السعرين يلغي الخاص تلقائياً.
// 4) الرقم التسلسلي اختياري — يرفع التكرار خطأ «هذا المنتج موجود».
// 5) الفئات كيان مستقل عن القسم: تفعيل/إلغاء/حذف يبقي المنتجات.
// 6) الكمية المحضّرة للمطاعم تستبدل وتعيد البيع، المخزون يُجمع،
//    والخدمات بالوقت بلا عداد كمية.
// ============================================================
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:a2z_horizon/core/constants.dart';
import 'package:a2z_horizon/data/db.dart';
import 'package:a2z_horizon/data/engine.dart';
import 'package:a2z_horizon/data/repos.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('نظام إدخال المنتجات الجديد v16.11 (طلب العميل 6/12)', () {
    late Database rawDb;
    late Repo repo;
    late int merchantId;
    late int storeId;

    setUp(() async {
      rawDb = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(singleInstance: false),
      );
      await Db.createSchema(rawDb);
      Db.inject(rawDb);
      repo = Repo(Db.instance);

      merchantId = await rawDb.insert('users', {
        'username': 'merchant',
        'phone': '777110011',
        'password': 'x',
        'name': 'التاجر',
        'role': Roles.merchant,
        'status': 'ACTIVE',
        'kyc': 'VERIFIED',
        'country': 'YE',
        'avatar': '🏪',
        'createdAt': DateTime.now().toIso8601String(),
      });

      storeId = await rawDb.insert('stores', {
        'ownerId': merchantId,
        'name': 'متجر الاختبار الشامل',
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
    });

    tearDown(() async {
      await rawDb.close();
    });

    test('وحدة البيع بخطوة الزيادة: رز بشاور - نص نفر، السعر بخطوة والتحويل صحيح', () async {
      final r = await repo.upsertProduct(
        ownerId: merchantId,
        storeId: storeId,
        name: 'رز بشاور',
        sizeName: 'نص نفر',
        price: 150000, // 1500 ر.ي لخطوة «نص نفر»
        stock: 40, // 40 خطوة = 20 نفر
        unit: 'نفر',
        unitStep: 0.5,
        stockType: 'PREPARED',
        emoji: '🍛',
        desc: 'رز بشاور لحم',
      );
      expect(r.ok, isTrue);
      final p = (await repo.products(storeId)).first;
      expect(p.displayName, 'رز بشاور - نص نفر');
      expect(p.stepUnits, 0.5);
      expect(p.stepsToUnits(1), 0.5);
      expect(p.stepsToUnits(2), 1.0);
      expect(p.stepsToUnits(3), 1.5);
      expect(p.unitsToSteps(1), 2); // 1 نفر = خطوتان
      expect(p.unitsToSteps(0.5), 1);
      expect(p.stepsLabel(1), '0.5 نفر');
      expect(p.stepsLabel(2), '1 نفر');
      expect(p.stepsLabel(3), '1.5 نفر');
      expect(p.effectivePriceForQty(2), 150000); // سعر الخطوة ثابت — تجزئة
      expect(p.isPreparedStock, isTrue);
      expect(p.stockTypeLabel, 'كمية محضّرة');
    });

    test('التسعير بالوزن: سعر الكيلو × خطوة الزيادة = سعر الخطوة تلقائياً', () async {
      final r = await repo.upsertProduct(
        ownerId: merchantId,
        storeId: storeId,
        name: 'طماطم',
        price: 1, // يُحسب من سعر الوحدة
        unitPrice: 150000, // 1500 ر.ي / كيلو
        unitStep: 0.5,
        pricingType: 'WEIGHT',
        stock: 100,
        unit: 'كيلو',
        stockType: 'STOCK',
        emoji: '🍅',
        desc: '',
      );
      expect(r.ok, isTrue);
      final p = (await repo.products(storeId)).first;
      expect(p.pricingTypeLabel, 'سعر حسب الوحدة/الوزن');
      expect(p.price, 75000); // 750 ر.ي لنصف كيلو
      expect(p.advertisedUnitPrice, 150000); // السعر المعلن للكيلو
      expect(p.effectivePriceForQty(2), 75000); // كيلو واحد
      expect(p.effectivePriceForQty(2) * 2, 150000); // كيلو = سعر الكيلو
    });

    test('التسعير حسب الخيارات يتطلب مجموعات خيارات — يرفض بدونها', () async {
      final r1 = await repo.upsertProduct(
        ownerId: merchantId,
        storeId: storeId,
        name: 'برجر لحم',
        price: 300000,
        pricingType: 'OPTIONS',
        optionsJson: '',
        stock: 0,
        stockType: 'PREPARED',
        emoji: '🍔',
        desc: '',
      );
      expect(r1.ok, isFalse);
      final r2 = await repo.upsertProduct(
        ownerId: merchantId,
        storeId: storeId,
        name: 'برجر لحم',
        price: 300000,
        pricingType: 'OPTIONS',
        optionsJson: '[{"title":"الحجم","required":true,"options":[{"name":"وسط","extra":100000},{"name":"كبير","extra":200000}]},{"title":"الإضافات","required":false,"options":[{"name":"جبن","extra":50000}]}]',
        stock: 10,
        stockType: 'PREPARED',
        emoji: '🍔',
        desc: '',
      );
      expect(r2.ok, isTrue);
    });

    test('قاعدة قفل السعر الخاص: سعر واحد يلغيه، سعران يسمح به، وإلغاء أحد السعرين يلغيه تلقائياً', () async {
      // 1) تجزئة فقط + محاولة تفعيل الخاص → يُلغى بالقاعدة
      final r1 = await repo.upsertProduct(
        ownerId: merchantId,
        storeId: storeId,
        name: 'علبة حليب',
        price: 200000,
        isSpecialPrice: 1,
        stock: 50,
        unit: 'علبة',
        emoji: '🥛',
        desc: '',
      );
      expect(r1.ok, isTrue);
      final p1 = (await repo.products(storeId)).first;
      expect(p1.isSpecialPrice, 0, reason: 'سعر واحد فقط — السعر الخاص مقفل بالقاعدة');
      expect(p1.canUseSpecialPrice, isFalse);

      // 2) تفعيل الجملة → سعران → الخاص مسموح
      final r2 = await repo.upsertProduct(
        ownerId: merchantId,
        storeId: storeId,
        productId: p1.id,
        name: 'علبة حليب',
        price: 200000,
        wholesalePrice: 180000,
        wholesaleMinQty: 12,
        isSpecialPrice: 1,
        stock: 50,
        unit: 'علبة',
        emoji: '🥛',
        desc: '',
      );
      expect(r2.ok, isTrue);
      final p2 = (await repo.products(storeId)).first;
      expect(p2.isSpecialPrice, 1);
      expect(p2.canUseSpecialPrice, isTrue);
      expect(p2.hasSpecialPrice, isTrue);

      // 3) إلغاء الجملة (رجوع لسعر واحد) → الخاص يُلغى تلقائياً مع رسالة
      final r3 = await repo.upsertProduct(
        ownerId: merchantId,
        storeId: storeId,
        productId: p2.id,
        name: 'علبة حليب',
        price: 200000,
        wholesalePrice: 0,
        isSpecialPrice: 1,
        stock: 50,
        unit: 'علبة',
        emoji: '🥛',
        desc: '',
      );
      expect(r3.ok, isTrue);
      expect(r3.message.contains('أُلغي «طلب السعر الخاص»'), isTrue, reason: 'إلغاء أحد السعرين يلغي الخاص تلقائياً');
      final p3 = (await repo.products(storeId)).first;
      expect(p3.isSpecialPrice, 0);
    });

    test('الرقم التسلسلي اختياري — لا يجبر، والتكرار يرفض: هذا المنتج موجود', () async {
      // منتج بلا رقم تسلسلي — لا خطأ
      final r1 = await repo.upsertProduct(
        ownerId: merchantId,
        storeId: storeId,
        name: 'كبسة لحم',
        price: 150000,
        stock: 20,
        stockType: 'PREPARED',
        emoji: '🍖',
        desc: '',
      );
      expect(r1.ok, isTrue);

      // منتج برقم
      final r2 = await repo.upsertProduct(
        ownerId: merchantId,
        storeId: storeId,
        name: 'علبة حليب',
        price: 200000,
        stock: 50,
        barcode: '625123456',
        emoji: '🥛',
        desc: '',
      );
      expect(r2.ok, isTrue);

      // نفس الرقم مرتين → رفض مع رسالة التكرار
      final r3 = await repo.upsertProduct(
        ownerId: merchantId,
        storeId: storeId,
        name: 'علبة حليب ثانية',
        price: 200000,
        stock: 30,
        barcode: '625123456',
        emoji: '🥛',
        desc: '',
      );
      expect(r3.ok, isFalse);
      expect(r3.message.contains('هذا المنتج موجود'), isTrue);
    });

    test('الفئات كيان مستقل: إضافة ومنع التكرار وتفعيل/إلغاء وحذف يبقي المنتجات', () async {
      // إنشاء قسم
      final sec = await repo.upsertSection(ownerId: merchantId, storeId: storeId, name: 'ملابس وأزياء', emoji: '👕');
      expect(sec.ok, isTrue);
      final sections = await repo.sectionsOfStore(storeId);
      expect(sections.length, 1);

      // فئة مرتبطة بالقسم
      final c1 = await repo.upsertCategory(ownerId: merchantId, storeId: storeId, sectionId: sections.first.id, name: 'فنايل', emoji: '👔');
      expect(c1.ok, isTrue);
      final cats = await repo.categoriesOfStore(storeId);
      expect(cats.length, 1);
      expect(cats.first.name, 'فنايل');

      // منع التكرار في نفس النطاق
      final c2 = await repo.upsertCategory(ownerId: merchantId, storeId: storeId, sectionId: sections.first.id, name: 'فنايل');
      expect(c2.ok, isFalse);

      // منتج في الفئة
      final cats2 = await repo.categoriesOfStore(storeId);
      final pr = await repo.upsertProduct(
        ownerId: merchantId,
        storeId: storeId,
        name: 'فنيلة رجالية',
        price: 80000,
        stock: 10,
        sectionId: sections.first.id,
        categoryId: cats2.first.id,
        emoji: '👔',
        desc: '',
      );
      expect(pr.ok, isTrue);

      // إلغاء الفئة — يبقي المنتجات
      final deact = await repo.setCategoryActive(ownerId: merchantId, categoryId: cats2.first.id, active: false);
      expect(deact.ok, isTrue);
      final activeOnly = await repo.categoriesOfStore(storeId, onlyActive: true);
      expect(activeOnly.length, 0);
      final products = await repo.products(storeId);
      expect(products.length, 1);

      // حذف الفئة — المنتج يبقى بلا فئة
      final del = await repo.deleteCategory(ownerId: merchantId, categoryId: cats2.first.id);
      expect(del.ok, isTrue);
      final products2 = await repo.products(storeId);
      expect(products2.length, 1);
      expect(products2.first.categoryId, isNull);
    });

    test('الكمية المحضّرة تستبدل وتعيد البيع — والمخزون يُجمع — والخدمة بلا عداد', () async {
      // منتج مطعم: كمية محضّرة
      final r = await repo.upsertProduct(
        ownerId: merchantId,
        storeId: storeId,
        name: 'كبسة لحم',
        price: 150000,
        stock: 20,
        unit: 'صحن',
        stockType: 'PREPARED',
        emoji: '🍖',
        desc: '',
      );
      expect(r.ok, isTrue);
      var p = (await repo.products(storeId)).first;

      // إضافة كمية جديدة تستبدل (طبخة جديدة)
      final add1 = await repo.addPreparedQuantity(ownerId: merchantId, productId: p.id, quantityUnits: 15);
      expect(add1.ok, isTrue);
      p = (await repo.products(storeId)).first;
      expect(p.stock, 15);

      // منتج بقالة: مخزون يُجمع
      final r2 = await repo.upsertProduct(
        ownerId: merchantId,
        storeId: storeId,
        name: 'أرز',
        price: 50000,
        stock: 10,
        unit: 'كيس',
        stockType: 'STOCK',
        emoji: '🍚',
        desc: '',
      );
      expect(r2.ok, isTrue);
      final p2 = (await repo.products(storeId)).where((x) => x.name == 'أرز').first;
      final add2 = await repo.addStockQuantity(ownerId: merchantId, productId: p2.id, quantityUnits: 25);
      expect(add2.ok, isTrue);
      final p2b = (await repo.products(storeId)).where((x) => x.name == 'أرز').first;
      expect(p2b.stock, 35); // 10 + 25

      // خدمة: التوفر بالوقت — الكمية تُفرض صفراً
      final r3 = await repo.upsertProduct(
        ownerId: merchantId,
        storeId: storeId,
        name: 'خدمة خياطة',
        price: 50000,
        stock: 99, // التاجر حاول إدخال كمية — تُفرض صفراً
        productType: 'SERVICE',
        stockType: 'TIME',
        availableTimesJson: '{"days":["السبت","الأحد"],"from":"09:00","to":"21:00"}',
        emoji: '🧵',
        desc: '',
      );
      expect(r3.ok, isTrue);
      final p3 = (await repo.products(storeId)).where((x) => x.name == 'خدمة خياطة').first;
      expect(p3.stock, 0);
      expect(p3.isTimeBased, isTrue);
      expect(p3.tracksQuantity, isFalse);
      expect(p3.isOutOfStock, isFalse, reason: 'الخدمة لا تدخل عداد الكمية إطلاقاً');
    });

    test('منتج مطعم منتهي الكمية: العداد صفر يظهر غير متوفر للزبون', () async {
      final r = await repo.upsertProduct(
        ownerId: merchantId,
        storeId: storeId,
        name: 'كبسة لحم',
        price: 150000,
        stock: 0,
        unit: 'صحن',
        stockType: 'PREPARED',
        emoji: '🍖',
        desc: '',
      );
      expect(r.ok, isTrue);
      final p = (await repo.products(storeId)).first;
      expect(p.isOutOfStock, isTrue);
      // العودة بإضافة كمية جديدة
      await repo.addPreparedQuantity(ownerId: merchantId, productId: p.id, quantityUnits: 20);
      final p2 = (await repo.products(storeId)).first;
      expect(p2.isOutOfStock, isFalse);
      expect(p2.stock, 20);
    });

    test('مستويات البيع الثلاثة داخل نفس الطريقة الثابتة: علبة حليب 2000/1800/1600', () async {
      final r = await repo.upsertProduct(
        ownerId: merchantId,
        storeId: storeId,
        name: 'علبة حليب',
        price: 200000, // تجزئة 2000
        wholesalePrice: 180000, // جملة 1800
        wholesaleMinQty: 12,
        bulkPrice: 160000, // جملة الجملة 1600
        bulkMinQty: 100,
        stock: 500,
        unit: 'علبة',
        emoji: '🥛',
        desc: '',
      );
      expect(r.ok, isTrue);
      final p = (await repo.products(storeId)).first;
      // الزبون لا يختار المستوى — الكمية هي التي تختاره
      expect(p.effectivePriceForQty(1), 200000);
      expect(p.effectivePriceForQty(11), 200000);
      expect(p.effectivePriceForQty(12), 180000);
      expect(p.tierLabelForQty(12), 'جملة');
      expect(p.effectivePriceForQty(100), 160000);
      expect(p.tierLabelForQty(100), 'جملة الجملة');
      expect(p.canUseSpecialPrice, isTrue);
    });
  });
}
