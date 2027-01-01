// ============================================================
// A2Z HORIZON — اختبار انحدار: إيصال الطلب متعدد المتاجر (v16.52.1)
// بلاغ من اختبار موجة الوكلاء: سلة من متجرين (1,300 + 18,000 + توصيل 800)
// عرضت في المراجعة 20,100 بينما إيصال النجاح أظهر «الإجمالي المدفوع 18,800».
// هذا الاختبار يثبت سلوك المحرك (المال) وسلوك بيانات الإيصال:
//  • المحرك يخصم المجموع الكلي الصحيح عبر طلبات كل متجر (بلا فقد سطر).
//  • بيانات النتيجة تحمل total الكلي وorders كلها — لتصلح بها الواجهة.
// ============================================================
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:a2z_horizon/data/db.dart';
import 'package:a2z_horizon/data/engine.dart';
import 'package:a2z_horizon/data/engine_orders.dart';
import 'package:a2z_horizon/data/repos.dart';
import 'package:a2z_horizon/core/constants.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test('checkout متعدد المتاجر: الخصم الكلي صحيح والنتيجة تحمل المجموع الكلي وكل الطلبات', () async {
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
      'username': 'multi_store_client',
      'phone': '777000111',
      'password': hashPassword('123456'),
      'name': 'عميل متعدد المتاجر',
      'role': Roles.client,
      'status': 'ACTIVE',
      'kyc': 'VERIFIED',
      'country': 'YE',
      'createdAt': DateTime.now().toIso8601String(),
    });
    final merchantA = await rawDb.insert('users', {
      'username': 'merchant_a',
      'phone': '777000112',
      'password': hashPassword('123456'),
      'name': 'تاجر أ',
      'role': Roles.merchant,
      'status': 'ACTIVE',
      'kyc': 'VERIFIED',
      'country': 'YE',
      'createdAt': DateTime.now().toIso8601String(),
    });
    final merchantB = await rawDb.insert('users', {
      'username': 'merchant_b',
      'phone': '777000113',
      'password': hashPassword('123456'),
      'name': 'تاجر ب',
      'role': Roles.merchant,
      'status': 'ACTIVE',
      'kyc': 'VERIFIED',
      'country': 'YE',
      'createdAt': DateTime.now().toIso8601String(),
    });

    final storeA = await rawDb.insert('stores', {
      'ownerId': merchantA,
      'name': 'قرطاسية الاختبار',
      'category': 'قرطاسية',
      'city': 'صنعاء',
      'status': 'ACTIVE',
      'supportsMerchantDelivery': 1,
      'supportsPlatformDelivery': 1,
      'createdAt': DateTime.now().toIso8601String(),
    });
    final storeB = await rawDb.insert('stores', {
      'ownerId': merchantB,
      'name': 'مطعم الاختبار',
      'category': 'مطاعم',
      'city': 'صنعاء',
      'status': 'ACTIVE',
      'supportsMerchantDelivery': 1,
      'supportsPlatformDelivery': 1,
      'createdAt': DateTime.now().toIso8601String(),
    });

    // جيب رئيسي YER — الرصيد القابل للخصم 1,000,000 هللة
    await rawDb.insert('pockets', {
      'userId': clientId,
      'number': 1,
      'currency': 'YER',
      'balance': 5000000,
    });

    // منتجان: 1,300 + 18,000 (سيناريو البلاغ نفسه)
    final pA = await rawDb.insert('products', {
      'storeId': storeA,
      'name': 'ملفات بلاستيك ملونة 10 قطع',
      'price': 130000, // هللة = 1,300 ر.ي
      'stock': 10,
      'category': 'أدوات مكتبية',
    });
    final pB = await rawDb.insert('products', {
      'storeId': storeB,
      'name': 'مندي غنم كامل',
      'price': 1800000, // 18,000 ر.ي
      'stock': 10,
      'category': 'وجبات رئيسية',
    });

    // مكتب توصيل نشط برسوم 800 ر.ي
    final officeRes = await repo.saveDeliveryOffice(
      name: 'مكتب سبأ للتوصيل',
      city: 'صنعاء',
      phone: '777000000',
      fee: 80000,
      estimatedTime: '25-40 دقيقة',
    );
    expect(officeRes.ok, isTrue, reason: 'مكتب التوصيل يجب أن يُحفظ');
    final offices = await repo.deliveryOffices(activeOnly: true);
    final officeId = offices.first.id;

    // سلة من متجرين عبر مكتب التوصيل
    await ord.addToCart(clientId, pA, 1, deliveryMode: 'PLATFORM_DELIVERY');
    await ord.addToCart(clientId, pB, 1, deliveryMode: 'PLATFORM_DELIVERY');

    final checkoutRes = await ord.checkout(
      userId: clientId,
      address: 'صنعاء - شارع حدة - منزل الاختبار',
      paymentMethod: 'WALLET',
      deliveryMode: 'PLATFORM_DELIVERY',
      deliveryOfficeId: officeId,
      orderType: 'DELIVERY',
    );

    expect(checkoutRes.ok, isTrue, reason: checkoutRes.message);

    // (١) المحرك: طلبان — واحد لكل متجر — بلا فقد أي سطر
    final orders = (checkoutRes.data['orders'] as List).cast<dynamic>();
    expect(orders.length, 2, reason: 'يجب إنشاء طلب واحد لكل متجر');
    final itemNames = <String>[];
    for (final o in orders) {
      final items = await rawDb.query('order_items', where: 'orderId = ?', whereArgs: [o.id]);
      itemNames.addAll(items.map((r) => r['name'].toString()));
    }
    expect(itemNames.where((n) => n.contains('ملفات')).length, 1, reason: 'سطر القرطاسية يجب أن يُسجل');
    expect(itemNames.where((n) => n.contains('مندي')).length, 1, reason: 'سطر المندي يجب أن يُسجل');

    // (٢) المحرك: المجموع الكلي الصحيح في بيانات النتيجة (للإيصال)
    expect(checkoutRes.data['total'], 1930000 + 80000,
        reason: 'المجموع الكلي = (1,300 + 18,000) + توصيل 800 = 20,100 ر.ي');

    // (٣) المحرك: الجيب خُصم المبلغ الكلي مرة واحدة — لا زيادة ولا نقص
    final pocketRows = await rawDb.query('pockets', where: 'userId = ?', whereArgs: [clientId]);
    final balance = (pocketRows.first['balance'] as int?) ?? 0;
    expect(balance, 5000000 - (1930000 + 80000),
        reason: 'الرصيد بعد = 1,000,000 - 20,100 ر.ي = 979,900 ر.ي');
  });
}
