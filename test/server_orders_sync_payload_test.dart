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
    const allowed = {'code', 'storeName', 'storeExternalId', 'customerPhone', 'status', 'address',
      'deliveryMode', 'paymentMethod', 'total', 'deliveryFee', 'items', 'createdAt', 'journal', 'deliveryPin'};
    expect(debit.every((o) => o.keys.toSet().difference(allowed).isEmpty), isTrue,
        reason: 'عقد الخادم الصارم: لا حقل غير معروف (بلاغ E2E — الخلل 1)');
    expect(debit.every((o) => (o['journal'] as List).every((j) => (j as Map).keys.toSet().difference({'ref', 'kind', 'amount', 'note'}).isEmpty)), isTrue);
    expect(debit.every((o) => ((o['deliveryPin'] ?? '') as String).isNotEmpty), isTrue,
        reason: 'رمز تسليم الكابتن يصل للخادم (مراجعة #6)');
    expect(journals.every((j) => (j['ref'] as String).contains('777000211')), isTrue,
        reason: 'المراجع تشمل هاتف الحساب (مراجعة #4: منع تصادم الأجهزة)');

    // ---------- الاسترداد (v16.53.2: يحمل الخصم + الاسترداد معاً) ----------
    final refund = await ServerOrdersSync.buildPayload(repo,
        orders: orders, customerPhone: '777000211', status: 'CANCELLED', refund: true);
    expect(refund.every((o) => o['status'] == 'CANCELLED'), isTrue);
    final rj = refund.expand((o) => (o['journal'] as List).cast<Map<String, dynamic>>()).toList();
    expect(rj.fold<int>(0, (s, j) => s + (j['amount'] as int)), 0,
        reason: 'صافي حمولة الإلغاء صفر: خصم مضمّن + استرداد مطابق — لا ائتمان بلا مقابل');
    final refundEntries = rj.where((j) => j['kind'] == 'ORDER_REFUND').toList();
    expect(refundEntries.fold<int>(0, (s, j) => s + (j['amount'] as int)), grand,
        reason: 'قيد الاسترداد وحده يعيد بالضبط ما خُصم');
    expect(rj.where((j) => (j['amount'] as int) < 0).length, journals.length,
        reason: 'قيود الخصم نفسها مضمّنة (تُتجاهل بالمرجع إن كانت مطبقة)');
    expect(rj.map((j) => j['ref']).toSet().length, rj.length, reason: 'مراجع فريدة');
  });
}
