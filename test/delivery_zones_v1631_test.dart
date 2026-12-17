// ============================================================
// A2Z HORIZON — اختبارات انحدار v16.31
// (١) مناطق التوصيل: جدول جديد + CRUD كامل بملكية المتجر
// (٢) رسوم التوصيل من المنطقة في المحرك: مجانية، مدفوعة،
//     ومجانية فوق حد الطلب — تتقدم على الإعداد العام
// (٣) ورقة تعديل المنتج الكاملة: مزامنة التشكيلات بلا إتلاف
//     (نفس الملصقات تبقي المخزون، والاختلاف يولّد من جديد بصفر)
// (٤) بلا وصف منتج → لا يظهر نص «منتج فاخر طازج» التسويقي
// ============================================================
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:a2z_horizon/data/db.dart';
import 'package:a2z_horizon/data/seed.dart';
import 'package:a2z_horizon/data/repos.dart';
import 'package:a2z_horizon/data/engine.dart';
import 'package:a2z_horizon/data/engine_orders.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  Future<Database> boot() async {
    final rawDb = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    await Db.createSchema(rawDb);
    await Db.runSafeMigrationsForTest(rawDb);
    Db.inject(rawDb);
    await Seed.run(() async => rawDb);
    return rawDb;
  }

  test('v16.31 (١) مناطق التوصيل: إضافة/قراءة/تفعيل/حذف بملكية المتجر', () async {
    final rawDb = await boot();
    final repo = Repo(Db.instance);

    final merchant = (await rawDb.rawQuery("SELECT id FROM users WHERE phone='770000002'")).first['id'] as int;
    final storeId = (await rawDb.rawQuery("SELECT id FROM stores WHERE ownerId=$merchant LIMIT 1")).first['id'] as int;

    // منطقة مجانية بلا حد + منطقة مدفوعة برسوم وحد مجاني + وقت تقريبي
    final r1 = await repo.upsertDeliveryZone(
      ownerId: merchant,
      storeId: storeId,
      name: 'صنعاء — حي الجامعة',
      fee: 0,
      minFree: 0,
      etaMinutes: 25,
    );
    expect(r1.ok, isTrue, reason: r1.message);
    final r2 = await repo.upsertDeliveryZone(
      ownerId: merchant,
      storeId: storeId,
      name: 'عدن — كريتر',
      fee: 150000,
      minFree: 500000,
      etaMinutes: 60,
    );
    expect(r2.ok, isTrue, reason: r2.message);

    // لا تكرار لاسم المنطقة
    final dup = await repo.upsertDeliveryZone(
      ownerId: merchant,
      storeId: storeId,
      name: 'عدن — كريتر',
      fee: 0,
      minFree: 0,
      etaMinutes: 30,
    );
    expect(dup.ok, isFalse);

    // ملكية: تاجر آخر لا يضيف منطقة لمتجر غيره
    final other = (await rawDb.rawQuery("SELECT id FROM users WHERE phone='770000008'")).first['id'] as int;
    final steal = await repo.upsertDeliveryZone(
      ownerId: other,
      storeId: storeId,
      name: 'سرقة منطقة',
      fee: 0,
      minFree: 0,
      etaMinutes: 30,
    );
    expect(steal.ok, isFalse, reason: 'ملكية المتجر محترمة');

    // قراءة المنطقتين
    final zones = await repo.deliveryZones(storeId, activeOnly: true);
    expect(zones.length, 2);
    final aden = zones.firstWhere((z) => z.name.contains('كريتر'));
    expect(aden.fee, 150000);
    expect(aden.minFree, 500000);
    expect(aden.etaMinutes, 60);
    expect(aden.isFree, isFalse);

    // تعطيل → تختفي من القائمة النشطة وتبقى في الكل
    await repo.toggleDeliveryZone(zones.first.id, false);
    expect((await repo.deliveryZones(storeId, activeOnly: true)).length, 1);
    expect((await repo.deliveryZones(storeId, activeOnly: false)).length, 2);

    // حذف — وحذف منطقة تاجر آخر لا يمسها
    final zoneId = zones.first.id;
    await repo.deleteDeliveryZone(zoneId, other);
    expect((await repo.deliveryZones(storeId, activeOnly: false)).length, 2, reason: 'حذف غير المالك لا يعمل');
    await repo.deleteDeliveryZone(zoneId, merchant);
    expect((await repo.deliveryZones(storeId, activeOnly: false)).length, 1);

    await rawDb.close();
  });

  test('v16.31 (٢) رسوم التوصيل من المنطقة في المحرك: مجانية/مدفوعة/فوق الحد', () async {
    final rawDb = await boot();
    final ord = OrderEngine(Engine(Db.instance));
    final repo = Repo(Db.instance);

    final merchant = (await rawDb.rawQuery("SELECT id FROM users WHERE phone='770000002'")).first['id'] as int;
    final storeId = (await rawDb.rawQuery("SELECT id FROM stores WHERE ownerId=$merchant LIMIT 1")).first['id'] as int;
    final ziad = (await rawDb.rawQuery("SELECT id FROM users WHERE phone='770000001'")).first['id'] as int;

    // منطقة مدفوعة: 1,500 ر.ي ومجانية فوق 5,000 ر.ي — ووقت تقريبي 45 دقيقة
    await repo.upsertDeliveryZone(
      ownerId: merchant,
      storeId: storeId,
      name: 'صنعاء — شمال',
      fee: 150000,
      minFree: 500000,
      etaMinutes: 45,
    );
    final zone = (await repo.deliveryZones(storeId)).first;

    // منتج رخيص (1,500 ر.ي) → الرسوم المدفوعة تُطبق
    final cheap = (await rawDb.rawQuery(
        "SELECT id, price, stock FROM products WHERE storeId=$storeId AND price<=150000 LIMIT 1")).first;
    await ord.addToCart(ziad, cheap['id'] as int, 1);
    var co = await ord.checkout(
      userId: ziad,
      address: 'صنعاء — شمال المدينة',
      paymentMethod: 'WALLET',
      deliveryZoneId: zone.id,
    );
    expect(co.ok, isTrue, reason: co.message);
    expect(co.data['deliveryFee'], 150000, reason: 'رسوم المنطقة المدفوعة تُطبق');
    expect(co.data['deliveryEtaMinutes'], 45, reason: 'الوقت التقريبي من المنطقة');
    // الإلغاء لإعادة المحاولة (المخزون والرصيد يعودان)
    final orderId = co.data['orderId'] as int;
    await ord.cancelByCustomer(userId: ziad, orderId: orderId);

    // منتج غالٍ (فوق حد المنطقة) → التوصيل مجاني
    final pricey = (await rawDb.rawQuery(
        "SELECT id, price, stock FROM products WHERE storeId=$storeId AND price>=500000 LIMIT 1")).first;
    await ord.addToCart(ziad, pricey['id'] as int, 1);
    co = await ord.checkout(
      userId: ziad,
      address: 'صنعاء — شمال المدينة',
      paymentMethod: 'WALLET',
      deliveryZoneId: zone.id,
    );
    expect(co.ok, isTrue, reason: co.message);
    expect(co.data['deliveryFee'], 0, reason: 'الطلب بلغ حد المنطقة المجاني فالتوصيل مجاني');
    await ord.cancelByCustomer(userId: ziad, orderId: co.data['orderId'] as int);

    // منطقة لا تخص المتجر → رفض
    final otherStore = (await rawDb.rawQuery("SELECT id FROM stores WHERE ownerId != $merchant LIMIT 1")).first['id'] as int;
    await rawDb.insert('delivery_zones', {
      'storeId': otherStore,
      'name': 'منطقة متجر آخر',
      'fee': 100000,
      'minFree': 0,
      'etaMinutes': 20,
      'isActive': 1,
      'createdAt': DateTime.now().toIso8601String(),
    });
    final foreignZoneId = (await rawDb.rawQuery("SELECT id FROM delivery_zones WHERE storeId=$otherStore")).first['id'] as int;
    await ord.addToCart(ziad, cheap['id'] as int, 1);
    co = await ord.checkout(
      userId: ziad,
      address: 'صنعاء — شمال المدينة',
      paymentMethod: 'WALLET',
      deliveryZoneId: foreignZoneId,
    );
    expect(co.ok, isFalse, reason: 'منطقة متجر آخر يجب أن تُرفض');
    expect(co.message, contains('غير متاحة'));

    await rawDb.close();
  });

  test('v16.31 (٣) تعديل المنتج: مزامنة التشكيلات لا تتلف المخزون المحفوظ', () async {
    final rawDb = await boot();
    final repo = Repo(Db.instance);

    final merchant = (await rawDb.rawQuery("SELECT id FROM users WHERE phone='770000002'")).first['id'] as int;
    final storeId = (await rawDb.rawQuery("SELECT id FROM stores WHERE ownerId=$merchant LIMIT 1")).first['id'] as int;

    // منتج ملابس بتشكيلات: مقاسان × لونان
    final created = await repo.createSymbolProductBasics(
      ownerId: merchant,
      storeId: storeId,
      symbolName: 'ملابس',
      symbolEmoji: '👕',
      defaultUnit: 'قطعة',
      name: 'تيشيرت اختبار التعديل',
      sizes: const ['M', 'L'],
      colors: const ['أسود', 'أبيض'],
      variantSpecs: const [
        (options: {'المقاس': 'M', 'اللون': 'أسود'}, label: 'M • أسود', image: ''),
        (options: {'المقاس': 'M', 'اللون': 'أبيض'}, label: 'M • أبيض', image: ''),
        (options: {'المقاس': 'L', 'اللون': 'أسود'}, label: 'L • أسود', image: ''),
        (options: {'المقاس': 'L', 'اللون': 'أبيض'}, label: 'L • أبيض', image: ''),
      ],
      variantsText: 'المقاس: M, L | اللون: أسود, أبيض',
    );
    expect(created.ok, isTrue, reason: created.message);
    final pid = created.entityId!;

    // ملء مخزون/سعر تشكيلتين كما يفعل التاجر من شاشة (٢) و(٣)
    await rawDb.execute('UPDATE product_variants SET stockSteps = 7, price = 500000 WHERE productId = $pid AND label = \'M • أسود\'');
    await rawDb.execute('UPDATE product_variants SET stockSteps = 3, price = 520000 WHERE productId = $pid AND label = \'L • أبيض\'');

    // (أ) نفس التشكيلات بعد «تعديل الاسم فقط» → لا إتلاف: المخزون/السعر كما هما
    final sameSpecs = const [
      (options: {'المقاس': 'M', 'اللون': 'أسود'}, label: 'M • أسود', image: ''),
      (options: {'المقاس': 'M', 'اللون': 'أبيض'}, label: 'M • أبيض', image: ''),
      (options: {'المقاس': 'L', 'اللون': 'أسود'}, label: 'L • أسود', image: ''),
      (options: {'المقاس': 'L', 'اللون': 'أبيض'}, label: 'L • أبيض', image: ''),
    ];
    final sync1 = await repo.syncSymbolProductVariants(
      ownerId: merchant,
      productId: pid,
      variantSpecs: sameSpecs,
    );
    expect(sync1.ok, isTrue, reason: sync1.message);
    final kept = await rawDb.rawQuery(
        "SELECT stockSteps, price FROM product_variants WHERE productId=$pid AND label='M • أسود'");
    expect(kept.first['stockSteps'], 7, reason: 'المخزون المحفوظ لم يُمس');
    expect(kept.first['price'], 500000, reason: 'السعر المحفوظ لم يُمس');

    // (ب) إشارة CHANGED عند اختيار ألوان جديدة بلا regenerate
    final newSpecs = const [
      (options: {'المقاس': 'M', 'اللون': 'أسود'}, label: 'M • أسود', image: ''),
      (options: {'المقاس': 'M', 'اللون': 'أزرق'}, label: 'M • أزرق', image: ''),
    ];
    final sync2 = await repo.syncSymbolProductVariants(
      ownerId: merchant,
      productId: pid,
      variantSpecs: newSpecs,
    );
    expect(sync2.ok, isFalse);
    expect(sync2.message, startsWith('CHANGED:'));

    // (ج) regenerate=true → التشكيلات الجديدة بصفر والقديمة تحذف
    final sync3 = await repo.syncSymbolProductVariants(
      ownerId: merchant,
      productId: pid,
      variantSpecs: newSpecs,
      regenerate: true,
    );
    expect(sync3.ok, isTrue, reason: sync3.message);
    final count = await rawDb.rawQuery("SELECT COUNT(*) AS c FROM product_variants WHERE productId=$pid");
    expect(count.first['c'], 2);
    final zeroed = await rawDb.rawQuery(
        "SELECT stockSteps, price FROM product_variants WHERE productId=$pid AND label='M • أزرق'");
    expect(zeroed.first['stockSteps'], 0);
    expect(zeroed.first['price'], isNull);

    await rawDb.close();
  });

  test('v16.31 (٤) الوصف الفارغ لا يُستبدل بنص تسويقي', () async {
    final rawDb = await boot();
    final repo = Repo(Db.instance);
    final merchant = (await rawDb.rawQuery("SELECT id FROM users WHERE phone='770000002'")).first['id'] as int;
    final storeId = (await rawDb.rawQuery("SELECT id FROM stores WHERE ownerId=$merchant LIMIT 1")).first['id'] as int;
    // منتج بلا وصف (ملابس — الفئة التي اشتكى منها العميل)
    final created = await repo.createSymbolProductBasics(
      ownerId: merchant,
      storeId: storeId,
      symbolName: 'ملابس',
      symbolEmoji: '👕',
      defaultUnit: 'قطعة',
      name: 'بنطال اختبار بلا وصف',
    );
    expect(created.ok, isTrue, reason: created.message);
    final prods = await repo.products(storeId, onlyActive: false);
    final p = prods.firstWhere((x) => x.id == created.entityId);
    expect(p.desc, '', reason: 'الوصف فارغ كما أدخله التاجر');
    expect(p.description, isNull, reason: 'getter الوصف يرجع null — لا نص تسويقي مفبرك');
    await rawDb.close();
  });
}
