// ============================================================
// A2Z HORIZON — اختبار كتالوج الخادم العام لسوق العميل (v16.53.7)
// موافقة العميل 03/01/2027: عملاء السوق يرون متاجر ومنتجات كتالوج
// الخادم بجانب المحلية ويشترون منها بالمسار القائم (محرك الجهاز ثم
// مرآة ServerOrdersSync). هنا يُثبَت على قاعدة بذاكرة وردود خادم
// مُحاكاة بعقد النقطتين العامتين الفعلي (route.ts: stores/products):
//  (١) syncCustomerCatalog: إدراج المتاجر النشطة ومنتجاتها، والمتجر
//      يظهر في repo.stores() (استعلام سوق العميل) ومنتجاته في
//      repo.allMarketProducts() — بتحويل وحدة السعر نفسه لمسار
//      التاجر (money: '450.00' ريال → 45000 هللة).
//  (٢) العُرفية: تشغيل ثانٍ يعيد false (لا صف جديد ولا تكرار).
//  (٣) الحدود: 20 متجراً و100 منتج لكل متجر (الخادم بلا ترقيم).
//  (٤) فشل صامت محكوم: خادم معطل/انقطاع لا يرمي استثناء ويعيد false.
//  (٥) الغائب عن رد الخادم (متجر أوقف) يُخفى من السوق — لا متجر زومبي،
//      والمتاجر المحلية لا تُمس إطلاقاً.
// ============================================================
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart' as dio_lib;
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:a2z_horizon/core/network/api_client.dart';
import 'package:a2z_horizon/core/constants.dart';
import 'package:a2z_horizon/data/db.dart';
import 'package:a2z_horizon/data/engine.dart';
import 'package:a2z_horizon/data/engine_orders.dart';
import 'package:a2z_horizon/data/models.dart' show Order;
import 'package:a2z_horizon/data/repos.dart';
import 'package:a2z_horizon/data/server_catalog_sync.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() {
    // نظّف نافذة الأوفلاين الثابتة بين الاختبارات — لا يتسرب قاطع الدائرة
    ApiClient.markServerOnline();
  });

  // ---------- خادم مُحاكى بعقد المسار الحقيقي (market/[action]/route.ts) ----------
  Map<String, dynamic> serverStore(String id, String name) => {
        'id': id,
        'name': name,
        'activityType': 'مطاعم',
        'city': 'تعز',
        'countryCode': 'YE',
        'currency': 'YER',
        'deliveryFee': '500.00',
        'freeDeliveryEnabled': true,
        'freeDeliveryMinOrder': '150.00',
        'deliveryRadiusKm': '7.0',
        'lat': '13.5789',
        'lng': '44.0219',
        'productsCount': 1,
        'imageUrl': '/img/store.png',
        'supportsMerchantDelivery': true,
        'supportsPlatformDelivery': false,
        'isOpen': true,
      };

  Map<String, dynamic> serverProduct(String id, String storeId, {String name = 'شاورما خادمية'}) => {
        'id': id,
        'name': name,
        'description': 'من كتالوج الخادم العام',
        'category': 'وجبات',
        'emoji': '🌯',
        'price': '450.00', // ريال عشري نصاً — كما يرسله الخادم
        'sizeName': '',
        'productType': 'READY',
        'pricingType': 'FIXED',
        'optionsJson': '',
        'unitPrice': null,
        'unitStep': 1,
        'wholesalePrice': null,
        'wholesaleMinQty': 1,
        'bulkPrice': null,
        'bulkMinQty': 1,
        'stockType': 'STOCK',
        'availableTimesJson': null,
        'imagesJson': null,
        'variantsJson': null,
        'unit': 'حبة',
        'stock': 12,
        'barcode': '',
        'storeId': storeId,
        'storeName': 'متجر الخادم',
        'currency': 'YER',
        'variants': [
          {
            'id': 'ckvar-$id',
            'label': 'كبير',
            'options': {'الحجم': 'كبير'},
            'price': '500.00',
            'priceDelta': '0.00',
            'stockSteps': 5,
            'barcode': '',
            'image': null,
          },
        ],
      };

  late Database rawDb;

  Future<Repo> openRepo() async {
    rawDb = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    await Db.createSchema(rawDb);
    await Db.runSafeMigrationsForTest(rawDb);
    Db.inject(rawDb);
    return Repo(Db.instance);
  }

  Future<List<Map<String, Object?>>> publicStoreRows() =>
      rawDb.query('stores', where: 'remoteSynced = 1 AND type = ?', whereArgs: ['HQ']);

  test('الإدراج الأول: متجر HQ ومنتجه بالسوق وتحويل وحدة السعر نفسه لمسار التاجر', () async {
    final repo = await openRepo();
    final adapter = _MarketApi(
      stores: [serverStore('ckstoreeeeeeeeeeeeeeee1', 'متجر الخادم الأول')],
      productsByStore: {
        'ckstoreeeeeeeeeeeeeeee1': [serverProduct('ckprod11111111111111111', 'ckstoreeeeeeeeeeeeeeee1')],
      },
    );
    ApiClient.injectForTest(_clientWith(adapter));
    addTearDown(ApiClient.resetForTest);

    final changed = await ServerCatalogSync.syncCustomerCatalog(
      WorkplaceSyncContext(userId: 77, serverOnline: true, merchantRoles: const []),
    );
    expect(changed, isTrue, reason: 'أول مزامنة أدخلت بيانات جديدة');

    // المتجر ظاهر في استعلام سوق العميل نفسه (type=HQ — كما تفرقه repo.stores)
    final stores = await repo.stores();
    final synced = stores.where((s) => s.name == 'متجر الخادم الأول').toList();
    expect(synced, isNotEmpty, reason: 'المتجر الخادمي يجب أن يظهر لسوق العميل');
    final st = synced.first;
    expect(st.type, 'HQ');
    expect(st.category, 'مطاعم');
    expect(st.city, 'تعز');
    expect(st.currency, 'YER');
    expect(st.supportsMerchantDelivery, isTrue);
    expect(st.supportsPlatformDelivery, isFalse, reason: 'قيمة الخادم تُحترم في فلتر التوصيل');
    expect(st.minFreeDelivery, 15000, reason: "حد التوصيل المجاني '150.00' ريال → 15000 هللة");
    expect(st.active, isTrue);

    // المنتج ظاهر في استعلام منتجات السوق مع تحويل وحدة السعر
    final products = await repo.allMarketProducts();
    final prod = products.where((p) => p.name == 'شاورما خادمية').toList();
    expect(prod, isNotEmpty, reason: 'منتج الخادم يجب أن يظهر في سوق العميل');
    expect(prod.first.price, 45000, reason: "سعر الخادم '450.00' ريال → 45000 هللة (نفس money() لمسار التاجر)");
    expect(prod.first.storeId, ServerCatalogSync.localId('ckstoreeeeeeeeeeeeeeee1'));
    expect(prod.first.stock, 12);

    // التشكيلة سُحبت بسعرها المحوّل
    final variants = await rawDb
        .query('product_variants', where: 'productId = ?', whereArgs: [prod.first.id]);
    expect(variants, hasLength(1));
    expect(variants.first['price'], 50000, reason: "سعر التشكيلة '500.00' → 50000 هللة");
    expect(variants.first['label'], 'كبير');

    await rawDb.close();
  });

  test('العُرفية: تشغيل ثانٍ لا يكرر صفوفاً ويعيد false (لا dataVersion)', () async {
    await openRepo();
    final adapter = _MarketApi(
      stores: [serverStore('ckstoreeeeeeeeeeeeeeee1', 'متجر الخادم الأول')],
      productsByStore: {
        'ckstoreeeeeeeeeeeeeeee1': [serverProduct('ckprod11111111111111111', 'ckstoreeeeeeeeeeeeeeee1')],
      },
    );
    ApiClient.injectForTest(_clientWith(adapter));
    addTearDown(ApiClient.resetForTest);
    final ctx = WorkplaceSyncContext(userId: 77, serverOnline: true, merchantRoles: const []);

    expect(await ServerCatalogSync.syncCustomerCatalog(ctx), isTrue);
    expect(await ServerCatalogSync.syncCustomerCatalog(ctx), isFalse,
        reason: 'لا جديد في التشغيل الثاني — لا يرفع dataVersion بلا داعٍ');

    expect((await rawDb.query('stores', where: 'remoteSynced = 1')).length, 1);
    expect((await rawDb.query('products')).length, 1);
    expect((await rawDb.query('product_variants')).length, 1);

    await rawDb.close();
  });

  test('الحدود: 20 متجراً و100 منتج لكل متجر (لا ترقيم في الخادم — الحد عند العميل)', () async {
    await openRepo();
    final manyStores = [
      for (var i = 0; i < 25; i++) serverStore('ckstore${i.toString().padLeft(20, '0')}', 'متجر خادم $i'),
    ];
    final adapter = _MarketApi(
      stores: manyStores,
      productsByStore: {
        for (final s in manyStores)
          s['id'] as String: [
            for (var i = 0; i < 120; i++)
              serverProduct('ckprod-${s['id']}-$i', s['id'] as String, name: 'منتج عام $i'),
          ],
      },
    );
    ApiClient.injectForTest(_clientWith(adapter));
    addTearDown(ApiClient.resetForTest);

    await ServerCatalogSync.syncCustomerCatalog(
      WorkplaceSyncContext(userId: 77, serverOnline: true, merchantRoles: const []),
    );

    expect((await publicStoreRows()).length, 20, reason: 'سقف المزامنة العامة 20 متجراً');
    expect((await rawDb.query('products')).length, 2000,
        reason: '20 متجراً × 100 منتج = 2000 — سقف 100 منتج لكل متجر');
    // لم تُطلب منتجات المتاجر خارج السقف أصلاً
    expect(adapter.requestedStoreIds.length, 20);

    await rawDb.close();
  });

  test('offline: بلا اتصال خادم يعيد false فوراً بلا أي طلب شبكة', () async {
    await openRepo();
    final adapter = _MarketApi(stores: const [], productsByStore: const {});
    ApiClient.injectForTest(_clientWith(adapter));
    addTearDown(ApiClient.resetForTest);

    final changed = await ServerCatalogSync.syncCustomerCatalog(
      WorkplaceSyncContext(userId: 77, serverOnline: false, merchantRoles: const []),
    );
    expect(changed, isFalse);
    expect(adapter.fetchCount, 0, reason: 'لا طلبات عند offline — الوضع المحلي يستمر');

    await rawDb.close();
  });

  test('فشل صامت محكوم: انقطاع الشبكة لا يرمي استثناء ويعيد false', () async {
    await openRepo();
    ApiClient.injectForTest(_clientWith(_DeadApi()));
    addTearDown(ApiClient.resetForTest);

    final changed = await ServerCatalogSync.syncCustomerCatalog(
      WorkplaceSyncContext(userId: 77, serverOnline: true, merchantRoles: const []),
    );
    expect(changed, isFalse, reason: 'فشل الاتصال لا يكسر refresh — صمت بلا استثناء');
    expect((await rawDb.query('stores', where: 'remoteSynced = 1')), isEmpty);

    await rawDb.close();
  });

  test('الشراء من متجر خادمي مزامَن عبر محرك الجهاز (المسار القائم بلا تغيير)', () async {
    final repo = await openRepo();
    final eng = Engine(Db.instance);
    final ord = OrderEngine(eng);

    final customerId = await rawDb.insert('users', {
      'username': 'server_catalog_buyer',
      'phone': '777111222',
      'password': hashPassword('123456'),
      'name': 'عميل الكتالوج العام',
      'role': Roles.client,
      'status': 'ACTIVE',
      'kyc': 'VERIFIED',
      'country': 'YE',
      'avatar': '👤',
      'createdAt': DateTime.now().toIso8601String(),
    });
    await rawDb.insert('pockets', {
      'userId': customerId,
      'number': 1,
      'currency': 'YER',
      'balance': 10000000,
    });
    final custPocket = (await repo.pockets(customerId)).first;
    await eng.deposit(userId: customerId, pocketId: custPocket.id, amount: 10000000);

    final adapter = _MarketApi(
      stores: [serverStore('ckstoreeeeeeeeeeeeeeee1', 'متجر الخادم الأول')],
      productsByStore: {
        'ckstoreeeeeeeeeeeeeeee1': [serverProduct('ckprod11111111111111111', 'ckstoreeeeeeeeeeeeeeee1')],
      },
    );
    ApiClient.injectForTest(_clientWith(adapter));
    addTearDown(ApiClient.resetForTest);

    await ServerCatalogSync.syncCustomerCatalog(
      WorkplaceSyncContext(userId: customerId, serverOnline: true, merchantRoles: const []),
    );

    final syncedStoreId = ServerCatalogSync.localId('ckstoreeeeeeeeeeeeeeee1');
    final prodRows = await rawDb
        .query('products', where: 'storeId = ?', whereArgs: [syncedStoreId]);
    expect(prodRows, hasLength(1));
    final syncedProductId = prodRows.first['id'] as int;

    // السلة والإتمام من محرك الجهاز نفسه — لا مسار خاص للخادميين
    await ord.addToCart(customerId, syncedProductId, 2);
    final preview = await ord.previewCheckout(
        userId: customerId, pocketId: custPocket.id, paymentMethod: 'WALLET');
    expect(preview['ok'], true);
    expect(preview['subtotal'], 90000, reason: '2 × 45000 هللة — سعر الخادم المحوّل');
    // 900 YER فوق حد التوصيل المجاني الخادمي (150 YER = 15000 هللة)
    expect(preview['freeDeliveryApplied'], true,
        reason: 'حد التوصيل المجاني الخادمي مُطبق في محرك الجهاز');

    final res = await ord.checkout(
      userId: customerId,
      address: 'صنعاء — شارع الستين — عمارة الأفق',
      paymentMethod: 'WALLET',
    );
    expect(res.ok, true, reason: 'الشراء من المتجر الخادمي المزامَن يمر كأي منتج محلي');
    final order = res.data['order'] as Order;
    expect(order.storeId, syncedStoreId);
    expect(order.total, 90000);

    // القاعدة الذهبية متزنة بعد الشراء — لا كسر مالي من صفوف الكتالوج العام
    final golden = await repo.goldenRule();
    expect(golden['balanced'], isTrue);

    await rawDb.close();
  });

  test('قائمة فارغة واقتناء: رد بلا متاجر لا يرمي — والغائب عن رد لاحق يُخفى (لا زومبي)', () async {
    final repo = await openRepo();
    final adapter = _MarketApi(
      stores: [
        serverStore('ckstoreeeeeeeeeeeeeeee1', 'متجر الخادم الأول'),
        serverStore('ckstoreeeeeeeeeeeeeeee2', 'متجر أوقف لاحقاً'),
      ],
      productsByStore: {
        'ckstoreeeeeeeeeeeeeeee1': [serverProduct('ckprod11111111111111111', 'ckstoreeeeeeeeeeeeeeee1')],
        'ckstoreeeeeeeeeeeeeeee2': [serverProduct('ckprod22222222222222222', 'ckstoreeeeeeeeeeeeeeee2', name: 'منتج المتجر الثاني')],
      },
    );
    ApiClient.injectForTest(_clientWith(adapter));
    addTearDown(ApiClient.resetForTest);
    final ctx = WorkplaceSyncContext(userId: 77, serverOnline: true, merchantRoles: const []);

    // متجر محلي (بذر) لا تلمسه المزامنة العامة إطلاقاً
    await rawDb.insert('stores', {
      'ownerId': 77,
      'name': 'متجر محلي بذر',
      'category': 'سوبرماركت',
      'type': 'HQ',
      'status': 'ACTIVE',
      'isOpen': 1,
      'createdAt': DateTime.now().toIso8601String(),
    });

    expect(await ServerCatalogSync.syncCustomerCatalog(ctx), isTrue);
    expect((await repo.stores()).length, 3, reason: 'محلي + خادميان جنباً إلى جنب');

    // الخادم أوقف المتجر الثاني: اختفى من الرد → يُخفى محلياً
    adapter.stores = [adapter.stores.first];
    expect(await ServerCatalogSync.syncCustomerCatalog(ctx), isTrue,
        reason: 'إخفاء متجر غائب تغيير فعلي يرفع dataVersion');
    final names = (await repo.stores()).map((s) => s.name).toSet();
    expect(names.contains('متجر أوقف لاحقاً'), isFalse, reason: 'المتجر الموقوف خادمياً يختفي من سوق العميل');
    expect(names.contains('متجر محلي بذر'), isTrue, reason: 'المتاجر المحلية لا تُمس بالمزامنة العامة');

    // رد فارغ تماماً: سقوط أنيق بلا استثناء
    adapter.stores = const [];
    expect(await ServerCatalogSync.syncCustomerCatalog(ctx), isTrue);
    expect((await repo.stores()).length, 1, reason: 'قائمة خادم فارغة = متاجر الكتالوج العام تُخفى بهدوء ويبقى المحلي');
    expect((await repo.stores()).first.name, 'متجر محلي بذر');

    await rawDb.close();
  });
}

// ------------------------------------------------------------
// محاكاة الشبكة
// ------------------------------------------------------------
ApiClient _clientWith(dio_lib.HttpClientAdapter adapter) {
  final dio = dio_lib.Dio(dio_lib.BaseOptions(baseUrl: 'http://test.local'));
  dio.httpClientAdapter = adapter;
  return ApiClient(customDio: dio, debugLogging: false);
}

/// خادم مُحاكى بعقد نقاط السوق العامة:
/// GET /market/stores و GET /market/products?storeId=…
class _MarketApi implements dio_lib.HttpClientAdapter {
  _MarketApi({required this.stores, required this.productsByStore});

  List<Map<String, dynamic>> stores;
  final Map<String, List<Map<String, dynamic>>> productsByStore;

  final List<String> requestedStoreIds = [];
  int fetchCount = 0;

  @override
  void close({bool force = false}) {}

  @override
  Future<dio_lib.ResponseBody> fetch(
    dio_lib.RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    fetchCount++;
    final path = options.uri.path;
    String body;
    if (path == '/market/stores') {
      body = jsonEncode({'ok': true, 'stores': stores});
    } else if (path == '/market/products') {
      final sid = options.uri.queryParameters['storeId'] ?? '';
      requestedStoreIds.add(sid);
      body = jsonEncode({'ok': true, 'products': productsByStore[sid] ?? const []});
    } else {
      body = jsonEncode({'ok': false, 'error': 'مسار غير معروف'});
    }
    return dio_lib.ResponseBody.fromString(body, 200, headers: {
      dio_lib.Headers.contentTypeHeader: [dio_lib.Headers.jsonContentType],
    });
  }
}

/// شبكة ميتة: رفض اتصال كما على هاتف فقد الشبكة (بلا كود استجابة)
class _DeadApi implements dio_lib.HttpClientAdapter {
  @override
  void close({bool force = false}) {}

  @override
  Future<dio_lib.ResponseBody> fetch(
    dio_lib.RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    throw dio_lib.DioException(
      requestOptions: options,
      type: dio_lib.DioExceptionType.connectionError,
      error: const SocketException('test: dead network'),
    );
  }
}
