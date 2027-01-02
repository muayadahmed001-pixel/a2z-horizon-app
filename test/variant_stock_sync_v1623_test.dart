// ============================================================
// A2Z HORIZON — اختبارات انحدار تزامن مخزون التشكيلات (v16.23)
// الخلل المرصود ميدانياً على جهاز العميل (15/12/2026): التاجر يزيد كميات
// التشكيلات من شاشة (٢) الكميات (شميز: ٥ مقاسات × لونان = ١٠ قطع) لكن
// شاشة (٣) التسعير تعرض «الكمية: 0» وواجهة الزبون «نفد» والدفع يُرفض —
// لأن setSymbolVariantQty كان يحدّث product_variants.stockSteps فقط ولا
// يكتب الإجمالي في products.stock، وخصم الدفع شرطي (stock >= qty).
// التغطية: ① التزامن عند كل تعديل ② الحماية من الكتابة المباشرة
// ③ الهجرة التصحيحية للبيانات القائمة ④ دورة دفع+إلغاء تُبقي العدّادين.
// ============================================================
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:a2z_horizon/core/constants.dart';
import 'package:a2z_horizon/data/db.dart';
import 'package:a2z_horizon/data/engine.dart';
import 'package:a2z_horizon/data/engine_orders.dart';
import 'package:a2z_horizon/data/models.dart';
import 'package:a2z_horizon/data/repos.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  Future<(Database, Repo, Engine, OrderEngine, int, int, int)> buildApp() async {
    final db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    await Db.createSchema(db);
    Db.inject(db);
    final eng = Engine(Db.instance);
    final ord = OrderEngine(eng);
    final repo = Repo(Db.instance);
    final merchantId = await db.insert('users', {
      'username': 'merchant', 'phone': '777110011', 'password': 'x', 'name': 'بوتيك التاجر',
      'role': Roles.merchant, 'status': 'ACTIVE', 'kyc': 'VERIFIED', 'country': 'YE', 'avatar': '🏪',
      'createdAt': DateTime.now().toIso8601String(),
    });
    final customerId = await db.insert('users', {
      'username': 'ziad', 'phone': '770000001', 'password': 'x', 'name': 'زياد الزبون',
      'role': Roles.client, 'status': 'ACTIVE', 'kyc': 'VERIFIED', 'country': 'YE', 'avatar': '👤',
      'createdAt': DateTime.now().toIso8601String(),
    });
    await db.insert('pockets', {'userId': customerId, 'number': 1, 'currency': 'YER', 'balance': 10000000});
    final storeId = await db.insert('stores', {
      'ownerId': merchantId, 'name': 'بوتيك الأناقة', 'category': 'ملابس وأزياء', 'emoji': '👕',
      'type': 'HQ', 'status': 'ACTIVE', 'isOpen': 1, 'minFreeDelivery': 0, 'rating': 4.5,
      'createdAt': DateTime.now().toIso8601String(),
    });
    return (db, repo, eng, ord, merchantId, customerId, storeId);
  }

  /// المنتج المرصود في لقطات العميل: شميز بـ ٥ مقاسات × لونين = ١٠ تشكيلات
  /// تبدأ كلها بمخزون صفر (مسار ١ → «املأها من ٢»).
  Future<int> createShirtWithTenVariants(Repo repo, int merchantId, int storeId) async {
    final sizes = ['S', 'M', 'L', 'XL', 'XXL'];
    final colors = ['أسود', 'عنابي'];
    final specs = <({Map<String, String> options, String label, String image})>[];
    for (final c in colors) {
      for (final s in sizes) {
        specs.add((options: {'اللون': c, 'المقاس': s}, label: '$c / $s', image: ''));
      }
    }
    final r = await repo.createSymbolProductBasics(
      ownerId: merchantId,
      storeId: storeId,
      symbolName: 'ملابس',
      symbolEmoji: '👕',
      defaultUnit: 'قطعة',
      name: 'شميز',
      sizes: sizes,
      colors: colors,
      variantSpecs: specs,
    );
    expect(r.ok, isTrue, reason: '① الإنشاء: ${r.message}');
    return r.entityId!;
  }

  Future<Product> productOf(Database db, int productId) async {
    final rows = await db.query('products', where: 'id = ?', whereArgs: [productId]);
    return Product.fromMap(rows.first);
  }

  // ============================================================
  // ①② التزامن الفوري عند تعديل كميات التشكيلات — سيناريو العميل
  // ============================================================
  test('T1) سيناريو لقطة العميل: ١٠ تشكيلات × ١ → إجمالي المنتج ١٠ في (٣) ولا «نفد» للزبون', () async {
    final (db, repo, _, _, merchantId, _, storeId) = await buildApp();
    final pid = await createShirtWithTenVariants(repo, merchantId, storeId);

    // ② الكميات: يملأ التاجر كل تشكيلة بقطعة واحدة (كما في اللقطة)
    var variants = await repo.variantsOf(pid);
    expect(variants.length, 10, reason: '٥ مقاسات × لونان');
    for (final v in variants) {
      final r = await repo.setSymbolVariantQty(ownerId: merchantId, productId: pid, variantId: v.id, qtyUnits: 1);
      expect(r.ok, isTrue, reason: '② ${r.message}');
      expect(r.message, contains('إجمالي المنتج'), reason: 'الرسالة تُظهر الإجمالي المتزامن');
    }

    // ③ ما تعرضه شاشة التسعير (تقرأ products.stock):
    final p = await productOf(db, pid);
    expect(p.stock, 10, reason: 'قبل الإصلاح بقي 0 إلى الأبد — هذا هو الخلل المرصود');
    expect(p.tracksQuantity, isTrue);
    expect(p.isOutOfStock, isFalse, reason: 'واجهة الزبون: لم تعد «نفد»');
    expect(p.stepsLabel(p.stock), contains('10'), reason: 'سطر «الكمية:» في شاشة (٣)');

    // شاشة (٢) نفسها تعرض المجموع من التشكيلات — التطابق يمنع أي تضارب
    variants = await repo.variantsOf(pid);
    final sum = variants.fold<int>(0, (s, v) => s + v.stockSteps);
    expect(sum, p.stock, reason: 'ثابت الثبات: إجمالي المنتج = مجموع التشكيلات');
    await db.close();
  });

  test('T2) تحريرات متتابعة تُبقي الثابت متزامناً: زيادة وتصفير تشكيلات', () async {
    final (db, repo, _, _, merchantId, _, storeId) = await buildApp();
    final pid = await createShirtWithTenVariants(repo, merchantId, storeId);
    final variants = await repo.variantsOf(pid);

    for (final v in variants) {
      await repo.setSymbolVariantQty(ownerId: merchantId, productId: pid, variantId: v.id, qtyUnits: 1);
    }
    expect((await productOf(db, pid)).stock, 10);

    // زيادة تشكيلة 1→3
    final first = variants.first;
    await repo.setSymbolVariantQty(ownerId: merchantId, productId: pid, variantId: first.id, qtyUnits: 3);
    expect((await productOf(db, pid)).stock, 12, reason: '10 - 1 + 3');

    // تصفير تشكيلة أخرى 1→0
    final other = variants.last;
    await repo.setSymbolVariantQty(ownerId: merchantId, productId: pid, variantId: other.id, qtyUnits: 0);
    expect((await productOf(db, pid)).stock, 11, reason: '12 - 1');

    // تصفير الكل → الإجمالي صفر (بدون كمية) لا خطأ
    for (final v in variants) {
      await repo.setSymbolVariantQty(ownerId: merchantId, productId: pid, variantId: v.id, qtyUnits: 0);
    }
    expect((await productOf(db, pid)).stock, 0);
    expect((await productOf(db, pid)).isOutOfStock, isTrue);
    await db.close();
  });

  test('T3) الحماية: setSymbolProductQty يُرفض لمنتج بتشكيلات — ويعمل كالمعتاد للمنتج البسيط', () async {
    final (db, repo, _, _, merchantId, _, storeId) = await buildApp();
    final pid = await createShirtWithTenVariants(repo, merchantId, storeId);

    final rejected = await repo.setSymbolProductQty(ownerId: merchantId, productId: pid, qtyUnits: 50);
    expect(rejected.ok, isFalse, reason: 'الكتابة المباشرة كانت ستكسر الثابت: ${rejected.message}');
    expect(rejected.message, contains('تشكيلات'));

    // المنتج البسيط (بلا تشكيلات) كما في الاختبارات القائمة
    final r = await repo.createSymbolProductBasics(
      ownerId: merchantId, storeId: storeId,
      symbolName: 'بقالة', symbolEmoji: '💧', defaultUnit: 'قارورة', name: 'ماء',
    );
    final waterId = r.entityId!;
    final ok = await repo.setSymbolProductQty(ownerId: merchantId, productId: waterId, qtyUnits: 2);
    expect(ok.ok, isTrue, reason: ok.message);
    expect((await productOf(db, waterId)).stock, 2, reason: 'لقطة العميل: ماء = 2 قارورة');
    await db.close();
  });

  // ============================================================
  // ③ الهجرة التصحيحية — تشفي بيانات الأجهزة القائمة دون لمس غيرها
  // ============================================================
  test('T4) الهجرة تشفي البيانات القديمة: stock=0 مع تشكيلات مخزونة → المجموع، والمنتجات الأخرى لا تُلمس', () async {
    final (db, repo, _, _, merchantId, _, storeId) = await buildApp();

    // حالة جهاز العميل القائمة فعلياً: ١٠ تشكيلات بكميات لكن products.stock=0
    final pid = await createShirtWithTenVariants(repo, merchantId, storeId);
    final variants = await repo.variantsOf(pid);
    int i = 0;
    for (final v in variants) {
      // محاكاة السلوك القديم: نكتب التشكيلات مباشرة (كما كان يفعل الكود قبل الإصلاح)
      await db.update('product_variants', {'stockSteps': i < 4 ? 1 : 2}, where: 'id = ?', whereArgs: [v.id]);
      i++;
    }
    await db.update('products', {'stock': 0}, where: 'id = ?', whereArgs: [pid]);
    final expectedTotal = 4 * 1 + 6 * 2; // = 16

    // منتج بسيط بمخزون صحيح — يجب ألا يُلمس
    final r = await repo.createSymbolProductBasics(
      ownerId: merchantId, storeId: storeId,
      symbolName: 'بقالة', symbolEmoji: '💧', defaultUnit: 'قارورة', name: 'ماء',
    );
    final waterId = r.entityId!;
    await repo.setSymbolProductQty(ownerId: merchantId, productId: waterId, qtyUnits: 2);

    // تشغيل الهجرة (كما تعمل عند فتح القاعدة على جهاز العميل)
    await Db.runSafeMigrationsForTest(db);

    expect((await productOf(db, pid)).stock, expectedTotal, reason: 'الشفاء: الإجمالي = مجموع التشكيلات');
    expect((await productOf(db, waterId)).stock, 2, reason: 'منتج بلا تشكيلات لا تُلمس كميته');

    // الهجرة idempotent: إعادة التشغيل لا تغير شيئاً
    await Db.runSafeMigrationsForTest(db);
    expect((await productOf(db, pid)).stock, expectedTotal);
    expect((await productOf(db, waterId)).stock, 2);
    await db.close();
  });

  test('T4b) الهجرة تصحح أيضاً الإجمالي المنتفخ (stock > المجموع) وتتجاهل المنتجات بلا تتبع كمية', () async {
    final (db, repo, _, _, merchantId, _, storeId) = await buildApp();
    final pid = await createShirtWithTenVariants(repo, merchantId, storeId);
    final variants = await repo.variantsOf(pid);
    for (final v in variants) {
      await db.update('product_variants', {'stockSteps': 1}, where: 'id = ?', whereArgs: [v.id]);
    }
    // إجمالي منتفخ من مزامنة قديمة خاطئة
    await db.update('products', {'stock': 999}, where: 'id = ?', whereArgs: [pid]);

    // منتج «عند الطلب» له تشكيلة — لا يُلمس لأن ON_DEMAND خارج النطاق
    // (createSymbolProductBasics يقسر كل نوع غير STOCK/PREPARED إلى STOCK
    //  فنضبط النوع مباشرة لمحاكاة منتج خدمي قديم بلا تتبع كمية)
    final r2 = await repo.createSymbolProductBasics(
      ownerId: merchantId, storeId: storeId,
      symbolName: 'وجبات', symbolEmoji: '🍔', defaultUnit: 'وجبة', name: 'برجر',
      variantSpecs: [(options: {'الحجم': 'كبير'}, label: 'كبير', image: '')],
    );
    final mealId = r2.entityId!;
    await db.update('products', {'stockType': 'ON_DEMAND'}, where: 'id = ?', whereArgs: [mealId]);
    await db.update('product_variants', {'stockSteps': 7}, where: 'productId = ?', whereArgs: [mealId]);
    await db.update('products', {'stock': 0}, where: 'id = ?', whereArgs: [mealId]);

    await Db.runSafeMigrationsForTest(db);

    expect((await productOf(db, pid)).stock, 10, reason: 'الانتفاخ صُحح إلى المجموع');
    expect((await productOf(db, mealId)).stock, 0, reason: 'ON_DEMAND بلا تتبع كمية — لا تُلمس');
    expect((await productOf(db, mealId)).stockType, 'ON_DEMAND');
    await db.close();
  });

  // ============================================================
  // ④ دورة الدفع والإلغاء تُبقي عدّادي التشكيلة والمنتج متزامنين
  // ============================================================
  test('T5) دورة كاملة: شراء تشكيلة يخصم العدّادين، وإلغاء الطلب يعيدهما معاً', () async {
    final (db, repo, _, ord, merchantId, customerId, storeId) = await buildApp();
    final pid = await createShirtWithTenVariants(repo, merchantId, storeId);

    // ② الكميات: كل تشكيلة قطعة واحدة (الإجمالي ١٠)
    final variants = await repo.variantsOf(pid);
    for (final v in variants) {
      await repo.setSymbolVariantQty(ownerId: merchantId, productId: pid, variantId: v.id, qtyUnits: 1);
    }

    // ③ التسعير يُفعّل البيع
    final pr = await repo.saveSymbolProductPricing(
      ownerId: merchantId, storeId: storeId, productId: pid,
      unit: 'قطعة', retailPrice: 300000,
    );
    expect(pr.ok, isTrue, reason: pr.message);

    final black = variants.firstWhere((v) => v.options['اللون'] == 'أسود');
    await ord.addToCart(customerId, pid, 1, variantId: black.id);
    final res = await ord.checkout(
      userId: customerId,
      address: 'صنعاء - شارع الستين',
      paymentMethod: 'WALLET',
    );
    expect(res.ok, isTrue, reason: 'قبل الإصلاح كان يُرفض هنا بـ«نفد مخزون المنتج»');
    final o = res.data['order'] as Order;

    // الخصم أنقص عدّادي التشكيلة والمنتج معاً (نفس ثابت الدفع)
    final vRow = (await db.query('product_variants', where: 'id = ?', whereArgs: [black.id])).first;
    expect(vRow['stockSteps'], 0, reason: 'الأسود 1→0');
    expect((await productOf(db, pid)).stock, 9, reason: 'الإجمالي 10→9');

    // إلغاء الزبون يعيد العدّادين معاً (كان يعيد المنتج وحده فيكسر الثابت)
    final cancel = await ord.cancelByCustomer(userId: customerId, orderId: o.id);
    expect(cancel.ok, isTrue, reason: cancel.message);
    final vRow2 = (await db.query('product_variants', where: 'id = ?', whereArgs: [black.id])).first;
    expect(vRow2['stockSteps'], 1, reason: 'الأسود عاد 1 — إصلاح v16.23');
    expect((await productOf(db, pid)).stock, 10, reason: 'الإجمالي عاد 10');
    await db.close();
  });
}
