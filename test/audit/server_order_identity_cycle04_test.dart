import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:a2z_horizon/data/db.dart';
import 'package:a2z_horizon/data/repos.dart';
import 'package:a2z_horizon/data/models.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });
  late Database db;
  late Repo repo;
  const now = '2026-12-22T00:00:00Z';
  setUp(() async {
    db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath,
        options: OpenDatabaseOptions(singleInstance: false));
    await Db.createSchema(db);
    await Db.runSafeMigrationsForTest(db);
    repo = Repo(() async => db);
  });
  tearDown(() => db.close());

  Map<String, dynamic> fixture({String code = 'ORD-SERVER-1', String status = 'PENDING'}) => {
    'orderNumber': code, 'status': status, 'storeId': 'server-store',
    'store': {'name': 'Remote store'}, 'subtotal': '50.25',
    'deliveryFee': '3.50', 'total': '53.75', 'currency': 'SAR',
    'paymentMethod': 'DIGITAL', 'deliveryMode': 'MERCHANT_DELIVERY',
    'deliveryPin': '0421', 'createdAt': now,
    'items': [{'name': 'Item', 'quantity': 2, 'unitPrice': '25.125', 'lineTotal': '50.25'}],
  };

  test('same server store gets the same local ID; preserve unrelated balances', () async {
    final a = await repo.upsertRemoteStore('server-store', {'name': 'Store', 'balance': 1000});
    final b = await repo.upsertRemoteStore('server-store', {'name': 'Renamed'});
    expect(a, b);
    final row = (await db.query('stores', where: 'id = ?', whereArgs: [a])).single;
    expect(row['balance'], 1000);
    expect(row['name'], 'Renamed');
    expect(await db.query('stores', where: 'remoteId = ?', whereArgs: ['server-store']), hasLength(1));
  });

  test('server order has canonical store, precise subtotal, per-unit item and stable mapping', () async {
    final store = await repo.upsertRemoteStore('server-store', {'name': 'Store'});
    await repo.upsertServerOrder(remoteId: 'remote-order-1', remoteStoreId: 'server-store',
        merchantUserId: 0, customerId: 99, o: fixture());
    final order = (await repo.orders(customerId: 99)).single;
    expect(order.storeId, store);
    expect(order.currency, 'SAR');
    expect(order.total, 5025);
    expect(order.grandTotal, 5375);
    expect(order.paymentMethod, 'WALLET');
    expect(order.deliveryPin, '0421');
    expect(await repo.remoteOrderId(order.id), 'remote-order-1');
    final items = await repo.orderItems(order.id);
    expect(items.single.qty, 2);
    expect(items.single.lineTotal, 5025);
    expect(items.single.price, 2513); // local minor-unit rounding, not line total
    await repo.upsertServerOrder(remoteId: 'remote-order-1', remoteStoreId: 'server-store',
        merchantUserId: 0, customerId: 99, o: fixture(status: 'CONFIRMED'));
    expect((await repo.orders(customerId: 99)).single.id, order.id);
  });

  test('invalid item rolls back order and mapping atomically', () async {
    final bad = fixture()..['items'] = [{'name': 'bad', 'quantity': 0}];
    await expectLater(repo.upsertServerOrder(remoteId: 'r', remoteStoreId: 'server-store',
        merchantUserId: 0, customerId: 99, o: bad), throwsFormatException);
    expect(await db.query('orders'), isEmpty);
    expect(await db.query('remote_orders'), isEmpty);
  });

  test('remote driver gets only that rider’s authorized available snapshot', () async {
    await repo.upsertServerOrder(remoteId: 'r', remoteStoreId: 'server-store',
        merchantUserId: 0, availableForDriver: true, o: fixture(status: 'CONFIRMED'));
    expect(await repo.queueForDrivers(riderId: 1), isEmpty);
    await repo.replaceRemoteDriverQueue(1, {'r'});
    expect(await repo.queueForDrivers(riderId: 1), hasLength(1));
    expect(await repo.queueForDrivers(riderId: 2), isEmpty);
    await repo.replaceRemoteDriverQueue(1, {});
    expect(await repo.queueForDrivers(riderId: 1), isEmpty);
  });

  test('driver DTO cannot expose customer PIN; upgrade cannot generate a remote PIN', () async {
    await repo.upsertServerOrder(remoteId: 'r', remoteStoreId: 'server-store',
        merchantUserId: 0, riderId: 2, o: fixture(status: 'IN_DELIVERY'));
    await Db.runSafeMigrationsForTest(db);
    expect((await repo.orders(riderId: 2)).single.deliveryPin, '');
  });

  test('catalog identity fields persist without changing local integer IDs', () async {
    final store = await repo.upsertRemoteStore('server-store', {'name': 'Store'});
    final id = await db.insert('products', {'storeId': store, 'name': 'P', 'remoteId': 'remote-product'});
    final variantId = await db.insert('product_variants', {
      'storeId': store, 'productId': id, 'remoteId': 'remote-variant', 'createdAt': now,
    });
    final p = Product.fromMap((await db.query('products', where: 'id = ?', whereArgs: [id])).single);
    final v = ProductVariant.fromMap((await db.query('product_variants', where: 'id = ?', whereArgs: [variantId])).single);
    expect(p.remoteId, 'remote-product');
    expect(v.remoteId, 'remote-variant');
    await expectLater(db.insert('products', {'storeId': store, 'name': 'Duplicate', 'remoteId': 'remote-product'}), throwsA(isA<DatabaseException>()));
  });
  test('catalog refresh preserves identities, retires unavailable entries, rolls back malformed snapshots', () async {
    final store = await repo.upsertRemoteStore('server-store', {'name': 'Store'});
    Map<String, dynamic> product(int stock) => {
      'id': 'p-1', 'storeId': 'server-store', 'name': 'Shirt', 'price': '15.50', 'stock': stock,
      'variants': [
        {'id': 'v-1', 'label': 'M', 'options': {'size': 'M'}, 'price': '15.50', 'priceDelta': '0', 'stockSteps': stock}
      ],
    };
    await repo.cacheRemoteCatalog(remoteStoreId: 'server-store', products: [product(4)]);
    final before = (await db.query('products', where: 'remoteId = ?', whereArgs: ['p-1'])).single;
    final vBefore = (await db.query('product_variants', where: 'remoteId = ?', whereArgs: ['v-1'])).single;
    await repo.cacheRemoteCatalog(remoteStoreId: 'server-store', products: [product(8)]);
    final after = (await db.query('products', where: 'remoteId = ?', whereArgs: ['p-1'])).single;
    final vAfter = (await db.query('product_variants', where: 'remoteId = ?', whereArgs: ['v-1'])).single;
    expect(after['id'], before['id']);
    expect(after['storeId'], store);
    expect(after['stock'], 8);
    expect(vAfter['id'], vBefore['id']);
    expect(vAfter['stockSteps'], 8);
    final bad = product(99)..['variants'] = 'invalid';
    await expectLater(repo.cacheRemoteCatalog(remoteStoreId: 'server-store', products: [bad]), throwsFormatException);
    expect((await db.query('products', where: 'remoteId = ?', whereArgs: ['p-1'])).single['stock'], 8);
    await repo.cacheRemoteCatalog(remoteStoreId: 'server-store', products: []);
    expect((await db.query('products', where: 'remoteId = ?', whereArgs: ['p-1'])).single['active'], 0);
  });

}
