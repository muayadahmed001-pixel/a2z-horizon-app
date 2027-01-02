// ============================================================
// A2Z HORIZON — اختبارات تدقيق وميزات الإصدار v16.25
// (عروض الباقات، حراسة السعر الصفر، إحصائيات الإعلانات، مكاتب التوصيل، خيط محادثات المتجر)
// ============================================================
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:a2z_horizon/core/constants.dart';
import 'package:a2z_horizon/data/db.dart';
import 'package:a2z_horizon/data/engine.dart';
import 'package:a2z_horizon/data/engine_orders.dart';
import 'package:a2z_horizon/data/engine_finance.dart';
import 'package:a2z_horizon/data/repos.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test('v16.25 ميزات التدقيق الشامل: الباقات، الإعلانات، مكاتب التوصيل والمحادثات', () async {
    final rawDb = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    await Db.createSchema(rawDb);
    Db.inject(rawDb);

    final eng = Engine(Db.instance);
    final ord = OrderEngine(eng);
    final fin = FinanceEngine(eng);
    final repo = Repo(Db.instance);

    // 1. إنشاء مستخدمين ومتاجر
    final clientId = await rawDb.insert('users', {
      'username': 'test_client_v25',
      'phone': '777111222',
      'password': hashPassword('123456'),
      'name': 'عميل الاختبار',
      'role': Roles.client,
      'status': 'ACTIVE',
      'kyc': 'VERIFIED',
      'country': 'YE',
      'avatar': '👤',
      'createdAt': DateTime.now().toIso8601String(),
    });

    final merchantId = await rawDb.insert('users', {
      'username': 'test_merchant_v25',
      'phone': '777333444',
      'password': hashPassword('123456'),
      'name': 'تاجر الاختبار',
      'role': Roles.merchant,
      'status': 'ACTIVE',
      'kyc': 'VERIFIED',
      'country': 'YE',
      'avatar': '🏪',
      'createdAt': DateTime.now().toIso8601String(),
    });

    final storeId = await rawDb.insert('stores', {
      'ownerId': merchantId,
      'name': 'مطعم ومتاجر الاختبار',
      'category': 'مطاعم',
      'city': 'صنعاء',
      'emoji': '🍔',
      'status': 'ACTIVE',
      'supportsMerchantDelivery': 1,
      'supportsPlatformDelivery': 1,
      'deliveryRadiusKm': 20,
      'createdAt': DateTime.now().toIso8601String(),
    });

    // v16.26 CI: جيب رئيسي YER برصيد كافٍ — checkout محفظةً يرفض عند نقص الرصيد
    // وpreviewCheckout يطلب جيباً رئيسياً (pocketId=null → mainPocket)
    await rawDb.insert('pockets', {'userId': clientId, 'number': 1, 'currency': 'YER', 'balance': 10000000});

    // 2. اختبار مكاتب التوصيل — saveDeliveryOffice يُعيد OpResultX (ليس معرفاً)،
    // والمعرف الصحيح يُقرأ من قائمة المكاتب النشطة
    final officeRes = await repo.saveDeliveryOffice(
      name: 'مكتب سبأ للتوصيل السريع',
      city: 'صنعاء',
      phone: '777000111',
      fee: 80000,
      estimatedTime: '25-35 دقيقة',
    );
    expect(officeRes.ok, isTrue);
    final offices = await repo.deliveryOffices(activeOnly: true);
    expect(offices, isNotEmpty);
    expect(offices.first.fee, 80000);
    final officeId = offices.first.id;

    // 3. اختبار عروض الباقات وGuard الصفر
    // v16.26 CI: بلا createdAt — جدول products لا يملك هذا العمود أصلاً،
    // وإدراجه يرمي SqliteException(1) عند تحضير العبارة فيفشل الاختبار كله
    final p1Id = await rawDb.insert('products', {
      'storeId': storeId,
      'name': 'برجر دجاج',
      'price': 150000,
      'stock': 50,
      'category': 'وجبات',
    });
    final p2Id = await rawDb.insert('products', {
      'storeId': storeId,
      'name': 'بطاطس مقرمشة',
      'price': 50000,
      'stock': 50,
      'category': 'وجبات',
    });

    // إنشاء عرض باقة
    final bundleRes = await repo.createMerchantOffer(
      storeId: storeId,
      title: 'عرض الوجبة العائلية المزدوجة',
      desc: 'برجر وبطاطس بسعر خاص',
      productId: p1Id,
      discountPercent: 20,
      offerPrice: 160000,
      badgeText: 'باقة توفير ⚡',
      offerMode: 'BUNDLE',
      bundleProductIds:  '[$p1Id, $p2Id]' ,
    );
    expect(bundleRes.ok, isTrue);

    final activeOffers = await repo.allActiveOffers();
    expect(activeOffers.where((o) => o.isBundle).length, 1);

    // 4. اختبار تتبع الإعلانات (Ad Analytics)
    final adId = await rawDb.insert('ad_campaigns', {
      'storeId': storeId,
      'title': 'إعلان افتتاح الفرع الجديد',
      'body': 'خصم 30% لجميع زوار الأسبوع الأول',
      'mediaKind': 'image',
      'scopeType': 'CITY',
      'scopeName': 'صنعاء',
      'durationDays': 7,
      'costPoints': 100,
      'startsAt': DateTime.now().toIso8601String(),
      'endsAt': DateTime.now().add(const Duration(days: 7)).toIso8601String(),
      'status': 'ACTIVE',
      'viewsCount': 0,
      'clicksCount': 0,
      'storeVisitsCount': 0,
      'createdAt': DateTime.now().toIso8601String(),
    });

    await repo.trackAdEvent(adId, 'VIEW');
    await repo.trackAdEvent(adId, 'INTERACT');
    await repo.trackAdEvent(adId, 'STORE_VISIT');

    final liveAds = await repo.liveAds(cities: ['صنعاء']);
    expect(liveAds, isNotEmpty);
    expect(liveAds.first['viewsCount'], 1);
    expect(liveAds.first['clicksCount'], 1);
    expect(liveAds.first['storeVisitsCount'], 1);

    // 5. اختبار خيط محادثات العميل مع المتاجر
    // v16.26 CI: بلا toUserId — رسالة الزبون إلى المتجر تُخزَّن بمفتاح
    // u<customerId>:s<storeId> (threadKeyStore/threadKeyOverride) بينما
    // toUserId يكتبها بخيط مستخدمين u:u فلا تجدها صندوق محادثات الزبون.
    await fin.chatSend(
      fromUserId: clientId,
      storeId: storeId,
      body: 'هل الوجبة متوفرة الآن؟',
      threadKeyOverride: 'u$clientId:s$storeId',
    );

    final customerThreads = await fin.chatCustomerThreads(clientId);
    expect(customerThreads, isNotEmpty);
    expect(customerThreads.first['storeId'], storeId);
    expect(customerThreads.first['lastBody'], 'هل الوجبة متوفرة الآن؟');

    // 6. اختبار محرك الطلبات مع مكتب التوصيل المختار
    await ord.addToCart(clientId, p1Id, 2, deliveryMode: 'PLATFORM_DELIVERY');
    final preview = await ord.previewCheckout(
      userId: clientId,
      pocketId: null, // v16.26 CI: معامل إلزامي — الجيب الرئيسي يُختار آلياً
      paymentMethod: 'WALLET',
      deliveryMode: 'PLATFORM_DELIVERY',
      deliveryOfficeId: officeId,
    );
    expect(preview['ok'], isTrue);
    expect(preview['deliveryFee'], 80000);

    final checkoutRes = await ord.checkout(
      userId: clientId,
      address: 'صنعاء - حدة - شارع الأفق',
      paymentMethod: 'WALLET',
      deliveryMode: 'PLATFORM_DELIVERY',
      deliveryOfficeId: officeId,
      orderType: 'DELIVERY',
    );
    expect(checkoutRes.ok, isTrue);

    await rawDb.close();
  });
}
