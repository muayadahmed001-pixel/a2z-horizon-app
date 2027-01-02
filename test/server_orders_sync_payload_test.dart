// ============================================================
// A2Z HORIZON — اختبار عقد حمولة رفع الطلبات للخادم (v16.53.1)
// موافقة العميل 02/01/2027. المحرك المحلي ينفّذ المال والخادم يعكس —
// هذا الاختبار يثبت أن الحمولة المرفوعة تحمل المال بالضبط:
//  • خصم كل طلب بقيمته + أجرة التوصيل مرة واحدة مع أول طلب = المجموع الكلي.
//  • مراجع القيود فريدة (لا تُطبَّق مرتين على الخادم).
//  • الاسترداد يعيد بالضبط ما خُصم.
//  • المطابقة باسم المتجر (لا معرف محلي meaningless) والحالة على سلك الخادم.
// ============================================================
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:a2z_horizon/data/db.dart';
import 'package:a2z_horizon/data/engine.dart';
import 'package:a2z_horizon/data/engine_orders.dart';
import 'package:a2z_horizon/data/models.dart';
import 'package:a2z_horizon/data/repos.dart';
import 'package:a2z_horizon/data/server_orders_sync.dart';
import 'package:a2z_horizon/core/constants.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test('حمولة الرفع: الخصم والاسترداد بالهللة مطابقان للمحرك ومراجع القيود فريدة', () async {
    final rawDb = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    await Db.createSchema(rawDb);
    Db.inject(rawDb);

    final eng = Engine(Db.instance);
    final ord = OrderEngine(eng);
    final repo = Repo(Db.instance);
    final clientId = await rawDb.insert('users', {
      'username': 'sync_client', 'phone': '777000211', 'password': hashPassword('123456'),
      'name': 'عميل المزامنة', 'role': Roles.client, 'status': 'ACTIVE', 'kyc': 'VERIFIED',
      'country': 'YE', 'createdAt': DateTime.now().toIso8601String(),
    });
    final merchantA = await rawDb.insert('users', {
      'username': 'sync_ma', 'phone': '777000212', 'password': hashPassword('123456'),
      'name': 'تاجر أ', 'role': Roles.merchant, 'status': 'ACTIVE', 'kyc': 'VERIFIED',
      'country': 'YE', 'createdAt': DateTime.now().toIso8601String(),
    });
    final merchantB = await rawDb.insert('users', {
      'username': 'sync_mb', 'phone': '777000213', 'password': hashPassword('123456'),
      'name': 'تاجر ب', 'role': Roles.merchant, 'status': 'ACTIVE', 'kyc': 'VERIFIED',
      'country': 'YE', 'createdAt': DateTime.now().toIso8601String(),
    });
    Future<int> store(int owner, String name) async => rawDb.insert('stores', {
          'ownerId': owner, 'name': name, 'category': 'عام', 'city': 'صنعاء', 'status': 'ACTIVE',
          'supportsMerchantDelivery': 1, 'supportsPlatformDelivery': 1,
          'createdAt': DateTime.now().toIso8601String(),
        });
    final storeA = await store(merchantA, 'متجر المزامنة أ');
    final storeB = await store(merchantB, 'متجر المزامنة ب');
    await rawDb.insert('pockets', {'userId': clientId, 'number': 1, 'currency': 'YER', 'balance': 5000000});
    final pA = await rawDb.insert('products', {
      'storeId': storeA, 'name': 'صنف أ', 'price': 130000, 'stock': 10, 'category': 'عام',
    });
    final pB = await rawDb.insert('products', {
      'storeId': storeB, 'name': 'صنف ب', 'price': 1800000, 'stock': 10, 'category': 'عام',
    });
    final officeRes = await repo.saveDeliveryOffice(
        name: 'مكتب المزامنة', city: 'صنعاء', phone: '777000000', fee: 80000, estimatedTime: '25-40 دقيقة');
    expect(officeRes.ok, isTrue);
    final officeId = (await repo.deliveryOffices(activeOnly: true)).first.id;

    await ord.addToCart(clientId, pA, 1, deliveryMode: 'PLATFORM_DELIVERY');
    await ord.addToCart(clientId, pB, 1, deliveryMode: 'PLATFORM_DELIVERY');
    final res = await ord.checkout(
      userId: clientId,
      address: 'صنعاء - حدة',
      paymentMethod: 'WALLET',
      deliveryMode: 'PLATFORM_DELIVERY',
      deliveryOfficeId: officeId,
      orderType: 'DELIVERY',
    );
    expect(res.ok, isTrue, reason: res.message);
    final orders = (res.data['orders'] as List).whereType<Order>().toList();
    final grand = res.data['total'] as int;

    // ---------- الخصم ----------
    final debit = await ServerOrdersSync.buildPayload(repo,
        orders: orders, customerPhone: '777000211');
    expect(debit.length, 2);
    expect(debit.every((o) => o['status'] == 'PENDING'), isTrue);
    expect(debit.every((o) => o['storeExternalId'] == null), isTrue,
        reason: 'المطابقة باسم المتجر المزامَن — لا معرف محلي');
    expect(debit.map((o) => o['storeName']).toSet(), {'متجر المزامنة أ', 'متجر المزامنة ب'});
    expect(debit.every((o) => (o['items'] as List).length == 1), isTrue);
    final journals = debit.expand((o) => (o['journal'] as List).cast<Map<String, dynamic>>()).toList();
    final fees = journals.where((j) => j['kind'] == 'DELIVERY_FEE').toList();
    expect(fees.length, 1, reason: 'أجرة التوصيل تُرفع مرة واحدة مع أول طلب');
    expect(fees.first['amount'], -80000);
    expect(journals.fold<int>(0, (s, j) => s + (j['amount'] as int)), -grand,
        reason: 'مجموع القيود = المجموع الكلي المخصوم محلياً بالسالب');
    expect(journals.map((j) => j['ref']).toSet().length, journals.length, reason: 'مراجع فريدة');
    expect(journals.every((j) => j['amount'] is int), isTrue, reason: 'أعداد صحيحة بالهللة');

    // ---------- الاسترداد ----------
    final refund = await ServerOrdersSync.buildPayload(repo,
        orders: orders, customerPhone: '777000211', status: 'CANCELLED', refund: true);
    expect(refund.every((o) => o['status'] == 'CANCELLED'), isTrue);
    final rj = refund.expand((o) => (o['journal'] as List).cast<Map<String, dynamic>>()).toList();
    expect(rj.fold<int>(0, (s, j) => s + (j['amount'] as int)), grand,
        reason: 'الاسترداد يعيد بالضبط ما خُصم');
    expect(rj.every((j) => j['kind'] == 'ORDER_REFUND' && (j['amount'] as int) > 0), isTrue);
    expect(rj.map((j) => j['ref']).toSet().intersection(journals.map((j) => j['ref']).toSet()), isEmpty,
        reason: 'مراجع الاسترداد مختلفة عن مراجع الخصم — لا يلغي أحدهما الآخر');
  });

  test('متجر واحد بالتوصيل: قيود المرآة تشمل رسم المنصة 0.5% خصماً واسترداداً', () async {
    final rawDb = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    await Db.createSchema(rawDb);
    Db.inject(rawDb);
    final eng = Engine(Db.instance);
    final ord = OrderEngine(eng);
    final repo = Repo(Db.instance);
    final clientId = await rawDb.insert('users', {
      'username': 'sync_single', 'phone': '777000221', 'password': hashPassword('123456'),
      'name': 'عميل الطلب الواحد', 'role': Roles.client, 'status': 'ACTIVE', 'kyc': 'VERIFIED',
      'country': 'YE', 'createdAt': DateTime.now().toIso8601String(),
    });
    final merchant = await rawDb.insert('users', {
      'username': 'sync_sm', 'phone': '777000222', 'password': hashPassword('123456'),
      'name': 'تاجر واحد', 'role': Roles.merchant, 'status': 'ACTIVE', 'kyc': 'VERIFIED',
      'country': 'YE', 'createdAt': DateTime.now().toIso8601String(),
    });
    final store = await rawDb.insert('stores', {
      'ownerId': merchant, 'name': 'متجر الطلب الواحد', 'category': 'عام', 'city': 'صنعاء', 'status': 'ACTIVE',
      'supportsMerchantDelivery': 1, 'supportsPlatformDelivery': 1,
      'createdAt': DateTime.now().toIso8601String(),
    });
    await rawDb.insert('pockets', {'userId': clientId, 'number': 1, 'currency': 'YER', 'balance': 5000000});
    final prod = await rawDb.insert('products', {
      'storeId': store, 'name': 'صنف واحد', 'price': 100000, 'stock': 10, 'category': 'عام',
    });
    expect((await repo.saveDeliveryOffice(
            name: 'مكتب الواحد', city: 'صنعاء', phone: '777000000', fee: 80000, estimatedTime: '25-40 دقيقة'))
        .ok, isTrue);
    final officeId = (await repo.deliveryOffices(activeOnly: true)).first.id;

    await ord.addToCart(clientId, prod, 1, deliveryMode: 'PLATFORM_DELIVERY');
    final res = await ord.checkout(
      userId: clientId, address: 'صنعاء - حدة', paymentMethod: 'WALLET',
      deliveryMode: 'PLATFORM_DELIVERY', deliveryOfficeId: officeId, orderType: 'DELIVERY',
    );
    expect(res.ok, isTrue, reason: res.message);
    final order = res.data['order'] as Order;
    expect(res.data['orders'], isNull, reason: 'مسار المتجر الواحد يعيد order واحداً');

    // المخصوم الفعلي من جيب العميل = قيمة الطلب + الأجرة + رسم 0.5%
    final pocket = (await rawDb.query('pockets', where: 'userId = ?', whereArgs: [clientId])).first;
    final debited = 5000000 - (pocket['balance'] as int);
    final platformFee = 100000 ~/ 200;
    expect(debited, 100000 + 80000 + platformFee, reason: 'المحرك يخصم رسم المنصة مع الطلب');

    final debit = await ServerOrdersSync.buildPayload(repo, orders: [order], customerPhone: '777000221');
    final journals = (debit.single['journal'] as List).cast<Map<String, dynamic>>();
    expect(journals.fold<int>(0, (s, j) => s + (j['amount'] as int)), -debited,
        reason: 'قيود المرآة = المخصوم فعلاً بالسالب');
    final feeEntry = journals.firstWhere((j) => j['kind'] == 'PLATFORM_FEE');
    expect(feeEntry['amount'], -platformFee);

    final refund = await ServerOrdersSync.buildPayload(repo,
        orders: [order], customerPhone: '777000221', status: 'CANCELLED', refund: true);
    final rj = (refund.single['journal'] as List).cast<Map<String, dynamic>>();
    expect(rj.fold<int>(0, (s, j) => s + (j['amount'] as int)), debited,
        reason: 'الاسترداد يعيد كل ما دفعه العميل شاملة الرسم');
  });
}
