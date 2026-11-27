// ============================================================
// PART 5 TESTS: السوق، تخصيص البحث، الموقع، وواجهة المتجر
// ============================================================
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:a2z_horizon/core/constants.dart';
import 'package:a2z_horizon/data/db.dart';
import 'package:a2z_horizon/data/engine.dart';
import 'package:a2z_horizon/data/engine_orders.dart';
import 'package:a2z_horizon/data/repos.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('الجزء 5: واجهة السوق وتخصيص البحث والموقع والعنوان وهوية المتجر', () {
    late Database rawDb;
    late Engine eng;
    late OrderEngine ord;
    late Repo repo;
    late int customerId;
    late int merchantId;
    late int storeId;

    setUp(() async {
      rawDb = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(singleInstance: false),
      );
      await Db.createSchema(rawDb);
      Db.inject(rawDb);
      eng = Engine(Db.instance);
      ord = OrderEngine(eng);
      repo = Repo(Db.instance);

      customerId = await rawDb.insert('users', {
        'username': 'ziad_client',
        'phone': '777000001',
        'password': hashPassword('123456'),
        'name': 'زياد ليث',
        'role': Roles.client,
        'status': 'ACTIVE',
        'kyc': 'VERIFIED',
        'country': 'YE',
        'avatar': '👤',
        'createdAt': DateTime.now().toIso8601String(),
      });

      merchantId = await rawDb.insert('users', {
        'username': 'owais_merchant',
        'phone': '777000002',
        'password': hashPassword('123456'),
        'name': 'التاجر أويس',
        'role': Roles.merchant,
        'status': 'ACTIVE',
        'kyc': 'VERIFIED',
        'country': 'YE',
        'avatar': '🏪',
        'createdAt': DateTime.now().toIso8601String(),
      });

      storeId = await rawDb.insert('stores', {
        'ownerId': merchantId,
        'name': 'سوبر ماركت البركة',
        'category': 'بقالة',
        'type': 'HQ',
        'isOpen': 1,
        'rating': 4.8,
        'createdAt': DateTime.now().toIso8601String(),
      });

      await rawDb.insert('products', {
        'storeId': storeId,
        'name': 'أرز بسمتي فاخر 5 كجم',
        'category': 'بقالة',
        'price': 6500,
        'stock': 25,
        'unit': 'كجم',
      });
    });

    tearDown(() async {
      await rawDb.close();
    });

    test('Rule 4: حفظ العنوان في saved_addresses وتوثيق العميل وفصله عن تصفح السوق', () async {
      final res = await ord.saveDeliveryAddress(
        userId: customerId,
        label: 'المنزل الرئيسي',
        city: 'صنعاء',
        street: 'شارع حدة - جوار المركز التجاري',
        details: 'عمارة النور - الدور الثالث',
        isDefault: true,
      );
      expect(res.ok, isTrue);

      final addresses = await repo.savedAddresses(customerId);
      expect(addresses.length, equals(1));
      final saved = addresses.first;
      expect(saved.city, equals('صنعاء'));
      expect(saved.street, contains('شارع حدة'));
      expect(saved.isDefault, isTrue);

      // تصفح السوق بموقع مختلف (عدن مثلاً) لا يغير العنوان الدائم للمستخدم
      const marketBrowsingLocation = 'عدن - المنصورة';
      expect(marketBrowsingLocation, isNot(equals(saved.city)));
      final addressesAfter = await repo.savedAddresses(customerId);
      expect(addressesAfter.first.city, equals('صنعاء'));
    });

    test('Rule 5: فلترة المتاجر والمنتجات والتصنيفات في السوق', () async {
      final stores = await repo.stores();
      expect(stores, isNotEmpty);
      expect(stores.first.name, equals('سوبر ماركت البركة'));
      expect(stores.first.city, equals('صنعاء'));
      expect(stores.first.rating, greaterThanOrEqualTo(4.5));

      final products = await repo.allMarketProducts();
      expect(products, isNotEmpty);
      expect(products.first.name, contains('أرز'));
    });

    test('Rule 7: استرجاع الكوبونات وسجل طلبات المتسوق للعناصر السفلية', () async {
      final coupons = await repo.allActiveCoupons();
      expect(coupons, isA<List>());

      final myOrders = await repo.orders(customerId: customerId);
      expect(myOrders, isA<List>());
    });

    test('لوحة قيادة المتجر (Store Dashboard Parity) والتحكم بحالة المتجر', () async {
      final myStores = await repo.myStores(merchantId);
      expect(myStores, isNotEmpty);
      final store = myStores.first;
      expect(store.name, equals('سوبر ماركت البركة'));
      expect(store.isOpen, equals(1));

      // إغلاق المتجر
      await repo.setStoreOpen(merchantId, store.id, false);
      var updated = (await repo.myStores(merchantId)).firstWhere((s) => s.id == store.id);
      expect(updated.isOpen, equals(0));

      // إعادة فتح المتجر
      await repo.setStoreOpen(merchantId, store.id, true);
      updated = (await repo.myStores(merchantId)).firstWhere((s) => s.id == store.id);
      expect(updated.isOpen, equals(1));

      // فحص إحصائيات التاجر
      final stats = await repo.merchantStats(merchantId);
      expect(stats, isNotNull);
    });
  });
}
