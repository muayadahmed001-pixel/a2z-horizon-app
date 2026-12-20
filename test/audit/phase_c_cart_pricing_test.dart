// ============================================================
// A2Z HORIZON — المرحلة ج (19 ديسمبر 2026): تسعير سطر السلة من خيارات
// طرق البيع الست + خصم المخزون الفعلي (وزن/وحدة متعددة) + إصلاح clearCart.
// يعمل على محرك الجهاز المحلي (SQLite في الذاكرة) دون أي خادم.
// ============================================================
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:a2z_horizon/core/constants.dart';
import 'package:a2z_horizon/core/sale_methods.dart';
import 'package:a2z_horizon/data/db.dart';
import 'package:a2z_horizon/data/engine.dart';
import 'package:a2z_horizon/data/engine_orders.dart';
import 'package:a2z_horizon/data/ledger.dart';
import 'package:a2z_horizon/data/models.dart';

late Database raw;
late OrderEngine ord;
late int clientId;
late int productId;

Future<void> _bootWorld({double stock = 100}) async {
  sqfliteFfiInit();
  raw = await databaseFactoryFfi.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(singleInstance: false),
  );
  await Db.createSchema(raw);
  Db.inject(raw);
  final eng = Engine(Db.instance);
  ord = OrderEngine(eng);

  Future<int> mkUser(String username, String phone, String name, String role) =>
      raw.insert('users', {
        'username': username,
        'phone': phone,
        'password': hashPassword('x'),
        'name': name,
        'role': role,
        'status': 'ACTIVE',
        'kyc': 'VERIFIED',
        'country': 'YE',
        'avatar': '👤',
        'createdAt': DateTime.now().toIso8601String(),
      });

  clientId = await mkUser(
    'client_c',
    '770000101',
    'زبون المرحلة ج',
    Roles.client,
  );
  final merchantId = await mkUser(
    'merchant_c',
    '770000102',
    'تاجر المرحلة ج',
    Roles.merchant,
  );
  await raw.insert('pockets', {
    'userId': clientId,
    'number': 1,
    'currency': 'YER',
    'balance': 100000000,
  });
  final storeId = await raw.insert('stores', {
    'ownerId': merchantId,
    'name': 'متجر المرحلة ج',
    'category': 'عام',
    'emoji': '🏪',
    'type': 'HQ',
    'status': 'ACTIVE',
    'isOpen': 1,
    'minFreeDelivery': 0,
    'createdAt': DateTime.now().toIso8601String(),
  });
  productId = await raw.insert('products', {
    'storeId': storeId,
    'name': 'منتج المرحلة ج',
    'price': 100000,
    'wholesalePrice': 80000,
    'wholesaleMinQty': 5,
    'bulkPrice': 60000,
    'bulkMinQty': 20,
    'stock': stock,
    'stockType': 'STOCK',
    'emoji': '📦',
    'active': 1,
  });
}

Future<Map<String, dynamic>> _preview() => ord.previewCheckout(
  userId: clientId,
  pocketId: null,
  paymentMethod: 'CASH',
  orderType: 'TAKEAWAY',
  deliveryMode: 'SELF_SHOPPING',
);

Future<OpResult> _checkout() => ord.checkout(
  userId: clientId,
  address: '',
  paymentMethod: 'CASH',
  orderType: 'TAKEAWAY',
  deliveryMode: 'SELF_SHOPPING',
);

void main() {
  setUp(() async => _bootWorld());
  tearDown(() async => raw.close());

  test(
    'C1: سطران لنفس المنتج بخيارات مختلفة يبقيان منفصلين وسعر كل سطر مثبّت',
    () async {
      const o1 = '{"v":1,"method":"food_cafe","summary":"وسط + جبن"}';
      const o2 = '{"v":1,"method":"food_cafe","summary":"كبير"}';
      await ord.addToCart(
        clientId,
        productId,
        1,
        note: 'وسط',
        unitPrice: 120000,
        optionsJson: o1,
        deliveryMode: 'SELF_SHOPPING',
      );
      await ord.addToCart(
        clientId,
        productId,
        2,
        note: 'كبير',
        unitPrice: 150000,
        optionsJson: o2,
        deliveryMode: 'SELF_SHOPPING',
      );
      var cart = await ord.cartDetailed(clientId);
      expect(cart.length, 2, reason: 'الخيارات المختلفة تفصل السطرين');
      expect(cart.map((e) => e['effPrice']).toList(), [120000, 150000]);
      expect(cart.map((e) => e['optionsJson']).toList(), [o1, o2]);

      // نفس الخيارات مع نفس المنتج تندمج في السطر الأول
      await ord.addToCart(
        clientId,
        productId,
        1,
        optionsJson: o1,
        unitPrice: 120000,
        deliveryMode: 'SELF_SHOPPING',
      );
      cart = await ord.cartDetailed(clientId);
      expect(cart.length, 2);
      final merged = cart.firstWhere((e) => e['optionsJson'] == o1);
      expect(merged['qty'], 2);
      expect(merged['unitPrice'], 120000);

      final prev = await _preview();
      expect(prev['ok'], isTrue);
      expect(prev['itemsTotal'], 120000 * 2 + 150000 * 2);
      expect(prev['grandYer'], 540000);

      // إصلاح المرحلة ج: clearCart كان يحذف من جدول «cart» غير الموجود
      await ord.clearCart(clientId);
      expect(await ord.cartDetailed(clientId), isEmpty);
    },
  );

  test(
    'C2: سطر بالدرزن (stockUnits=12) يُسعَّر بسعر السطر ويخصم 12 من المخزون ويُسجَّل في الطلب',
    () async {
      const opt =
          '{"v":1,"method":"unit_general","summary":"درزن","stockUnits":12}';
      await ord.addToCart(
        clientId,
        productId,
        1,
        note: 'علبة درزن',
        unitPrice: 750000,
        stockUnits: 12,
        optionsJson: opt,
        deliveryMode: 'SELF_SHOPPING',
      );
      final stored = (await raw.query(
        'cart_items',
        where: 'userId = ?',
        whereArgs: [clientId],
      )).first;
      expect(stored['stockUnits'], 12.0);

      final res = await _checkout();
      expect(res.ok, isTrue, reason: res.message);
      final order = (res.data as Map)['order'] as Order;
      final items = await raw.query(
        'order_items',
        where: 'orderId = ?',
        whereArgs: [order.id],
      );
      expect(items.length, 1);
      expect(
        items.first['price'],
        750000,
        reason: 'سعر السطر المثبت يتقدم على سعر المنتج 100000',
      );
      expect((items.first['note'] as String).contains('درزن'), isTrue);

      final prod = (await raw.query(
        'products',
        where: 'id = ?',
        whereArgs: [productId],
      )).first;
      expect(
        (prod['stock'] as num).toDouble(),
        88.0,
        reason: 'خصم 12 وحدة مخزون للدرزن',
      );
      expect(await ord.cartDetailed(clientId), isEmpty);
    },
  );

  test(
    'C3: وزن 500 جم (stockUnits=0.5) يخصم نصف كيلو ولا يكسر قراءة المخزون الكسري',
    () async {
      const wOpt =
          '{"v":1,"method":"weight_price","summary":"500 جم","stockUnits":0.5}';
      await ord.addToCart(
        clientId,
        productId,
        1,
        unitPrice: 60000,
        stockUnits: 0.5,
        optionsJson: wOpt,
        deliveryMode: 'SELF_SHOPPING',
      );
      final r1 = await _checkout();
      expect(r1.ok, isTrue, reason: r1.message);
      var row = (await raw.query(
        'products',
        where: 'id = ?',
        whereArgs: [productId],
      )).first;
      expect((row['stock'] as num).toDouble(), closeTo(99.5, 1e-9));

      // قراءة المنتج بعد أن أصبح المخزون كسرياً لا تُطلق استثناء تحويل النوع
      final product = Product.fromMap(row);
      expect(product.stock, 99);

      // إضافة ثانية ومعاينة على مخزون كسري تعمل بسلاسة
      await ord.addToCart(
        clientId,
        productId,
        1,
        unitPrice: 60000,
        stockUnits: 0.5,
        optionsJson: wOpt,
        deliveryMode: 'SELF_SHOPPING',
      );
      final prev = await _preview();
      expect(prev['ok'], isTrue, reason: prev['message']?.toString());
      expect(prev['grandYer'], 60000);
      final r2 = await _checkout();
      expect(r2.ok, isTrue, reason: r2.message);
      row = (await raw.query(
        'products',
        where: 'id = ?',
        whereArgs: [productId],
      )).first;
      expect((row['stock'] as num).toDouble(), closeTo(99.0, 1e-9));
    },
  );

  test(
    'C3b: أبعاد مساحة 2×3 متر تحفظ القياس وسعر 6 م² وتخصم المخزون المحسوب',
    () async {
      const dimensions =
          '{"v":1,"method":"meter_price","summary":"2 × 3 م (6 م²)","dimensionMode":"area","dimensionUnit":"م","length":2,"width":3,"measure":6,"stockUnits":6}';
      await ord.addToCart(
        clientId,
        productId,
        1,
        note: '2 × 3 م (6 م²)',
        unitPrice: 600000,
        stockUnits: 6,
        optionsJson: dimensions,
        deliveryMode: 'SELF_SHOPPING',
      );
      final cart = (await ord.cartDetailed(clientId)).single;
      expect(cart['optionsJson'], dimensions);
      expect(cart['unitPrice'], 600000);
      expect(cart['stockUnits'], 6.0);

      final result = await _checkout();
      expect(result.ok, isTrue, reason: result.message);
      final product = (await raw.query(
        'products',
        where: 'id = ?',
        whereArgs: [productId],
      )).single;
      expect((product['stock'] as num).toDouble(), 94.0);
    },
  );

  test('C4: شرائح الجملة/جملة الجملة تعمل عند غياب سعر السطر المثبت', () async {
    await ord.addToCart(clientId, productId, 5, deliveryMode: 'SELF_SHOPPING');
    var prev = await _preview();
    expect(prev['itemsTotal'], 5 * 80000, reason: 'شريحة الجملة من 5 وحدات');
    await ord.setCartQty(clientId, productId, 20);
    prev = await _preview();
    expect(
      prev['itemsTotal'],
      20 * 60000,
      reason: 'شريحة جملة الجملة من 20 وحدة',
    );
  });

  test('C5: عامل مخزون الوحدة العامة — الدرزن 12 والحبة 1', () {
    final unitGeneral = saleMethodById('unit_general');
    expect(defaultUnitFactor(unitGeneral, 'درزن'), 12);
    expect(defaultUnitFactor(unitGeneral, 'حبة'), 1);
    expect(defaultUnitFactor(unitGeneral, 'حبه'), 1);
  });

  test('C6: منع إضافة كمية تتجاوز المخزون وفق stockUnits', () async {
    await expectLater(
      ord.addToCart(
        clientId,
        productId,
        1,
        stockUnits: 120,
        unitPrice: 100000,
        deliveryMode: 'SELF_SHOPPING',
      ),
      throwsA(isA<OpFail>()),
    );
    expect(await ord.cartDetailed(clientId), isEmpty);
  });
}
