// ============================================================
// اختبارات انحدار v16.18 — طلب العميل الحرفي:
// ① دردشة واحدة + صلاحيات الرد (تاجر/كاشير/مندوب/مدير/مشرف بصلاحية المالك)
// ② مرفقات الدردشة (صور + رسائل صوتية) وأسماء وأدوار المرسلين والقراءة
// ③ المفضلة من قاعدة البيانات — منتجات ومحلات — مع ترحيل القديم
// ④ متدرج الكمية داخل السلة (+ / −) عند الدفع
// ⑤ الديناميكية: أجرة التوصيل ومدة قفل المعادن من الإعدادات لا الثوابت
// ============================================================
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:a2z_horizon/data/db.dart';
import 'package:a2z_horizon/data/engine.dart';
import 'package:a2z_horizon/data/engine_finance.dart';
import 'package:a2z_horizon/data/engine_orders.dart';
import 'package:a2z_horizon/data/repos.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    SharedPreferences.setMockInitialValues({});
  });

  Future<(Database, Repo, Engine, FinanceEngine, int, int, int)> buildApp() async {
    final rawDb = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    await Db.createSchema(rawDb);
    // v16.18: ترحيلات الأعمدة الجديدة (kind/attachment/canReplyChat/favorites…) كما في التشغيل الحقيقي
    await Db.runSafeMigrationsForTest(rawDb);
    Db.inject(rawDb);
    final repo = Repo(Db.instance);
    final eng = Engine(Db.instance);
    final fin = eng.fin;
    final merchantId = await rawDb.insert('users', {
      'username': 'merchant',
      'phone': '777220033',
      'password': 'x',
      'name': 'التاجر',
      'role': 'MERCHANT',
      'status': 'ACTIVE',
      'kyc': 'VERIFIED',
      'country': 'YE',
      'avatar': '🏪',
      'createdAt': DateTime.now().toIso8601String(),
    });
    final customerId = await rawDb.insert('users', {
      'username': 'customer',
      'phone': '777110022',
      'password': 'x',
      'name': 'الزبون خالد',
      'role': 'CLIENT',
      'status': 'ACTIVE',
      'kyc': 'VERIFIED',
      'country': 'YE',
      'avatar': '🙋',
      'createdAt': DateTime.now().toIso8601String(),
    });
    final storeId = await rawDb.insert('stores', {
      'ownerId': merchantId,
      'name': 'متجر خالد التجريبي',
      'category': 'GENERAL',
      'emoji': '🏪',
      'type': 'HQ',
      'parentId': null,
      'status': 'ACTIVE',
      'isOpen': 1,
      'minFreeDelivery': 0,
      'rating': 5.0,
      'createdAt': DateTime.now().toIso8601String(),
    });
    return (rawDb, repo, eng, fin, merchantId, customerId, storeId);
  }

  test('دردشة المتجر: نص + صورة + صوت بأدوار المرسلين وإشعار المالك', () async {
    final (rawDb, repo, eng, fin, merchantId, customerId, storeId) = await buildApp();

    // رسالة نصية من الزبون للمتجر — خيط المتجر (محلي + إشعار المالك)
    final r1 = await fin.chatSend(
      fromUserId: customerId,
      storeId: storeId,
      body: 'السلام عليكم، هل البشمتي 5 كجم متوفر؟',
      senderRole: 'CUSTOMER',
      senderName: 'الزبون خالد',
    );
    expect(r1.ok, isTrue, reason: r1.message);

    // صورة من الزبون
    final r2 = await fin.chatSend(
      fromUserId: customerId,
      storeId: storeId,
      body: '',
      kind: 'image',
      attachment: 'data:image/jpeg;base64,${'A' * 100}',
      senderRole: 'CUSTOMER',
      senderName: 'الزبون خالد',
    );
    expect(r2.ok, isTrue, reason: r2.message);

    // رسالة صوتية من الكاشير — بدور واسم صريحين
    final custKey = FinanceEngine.threadKeyStore(customerId, storeId);
    final r3 = await fin.chatSend(
      fromUserId: merchantId,
      storeId: storeId,
      body: '',
      kind: 'voice',
      attachment: 'data:audio/mp4;base64,${'B' * 100}',
      audioMs: 8400,
      senderRole: 'CASHIER',
      senderName: 'الكاشير أحمد',
      threadKeyOverride: custKey,
    );
    expect(r3.ok, isTrue, reason: r3.message);

    // الرفض: رد نصي فارغ + مرفق ضخم
    final r4 = await fin.chatSend(fromUserId: customerId, storeId: storeId, body: '', senderRole: 'CUSTOMER');
    expect(r4.ok, isFalse, reason: 'النص الفارغ يرفض');
    final r5 = await fin.chatSend(
      fromUserId: customerId,
      storeId: storeId,
      body: '',
      kind: 'image',
      attachment: 'data:image/jpeg;base64,${'C' * 360000}',
    );
    expect(r5.ok, isFalse, reason: 'المرفق الأكبر من السقف يرفض');

    final key = FinanceEngine.threadKeyStore(customerId, storeId);
    final msgs = await fin.chatThread(key);
    expect(msgs.length, 3, reason: 'نص + صورة + صوت محفوظة في القاعدة');
    expect(msgs[0].kind, 'text');
    expect(msgs[1].isImage, isTrue);
    expect(msgs[2].isVoice, isTrue);
    expect(msgs[2].audioMs, 8400);
    expect(msgs[2].senderRole, 'CASHIER');
    expect(msgs[2].senderName, 'الكاشير أحمد');
    expect(msgs[2].body, '🎙️ رسالة صوتية', reason: 'وصف بديل للصوت بلا نص');
    expect(msgs[1].body, '📷 صورة');

    // إشعار المالك بوصول رسالة الزبون
    final notifs = await rawDb.query('notifications', where: 'userId = ?', whereArgs: [merchantId]);
    expect(notifs, isNotEmpty, reason: 'المالك يُشعر برسالة الزبون');
    expect(notifs.first['title'], contains('💬'));
  });

  test('صلاحية الرد: المالك دائماً — الموظف فقط بصلاحية canReplyChat التي يحددها المالك', () async {
    final (rawDb, repo, skipEng, skipFin, merchantId, skipCustomer, storeId) = await buildApp(); // ignore: unused_local_variable

    // المالك يرد دائماً
    expect(await repo.canReplyStoreChat(userId: merchantId, storeId: storeId), isTrue);

    // موظف بلا صلاحية — مرفوض
    final cashierId = await rawDb.insert('users', {
      'username': 'cashier1',
      'phone': '777000111',
      'password': 'x',
      'name': 'الكاشير سعيد',
      'role': 'CASHIER',
      'status': 'ACTIVE',
      'kyc': 'VERIFIED',
      'country': 'YE',
      'avatar': '🧾',
      'createdAt': DateTime.now().toIso8601String(),
    });
    await rawDb.insert('merchant_roles', {'storeId': storeId, 'userId': cashierId, 'roleType': 'CASHIER'});
    expect(await repo.canReplyStoreChat(userId: cashierId, storeId: storeId), isFalse,
        reason: 'المالك لم يمنحه صلاحية الرد بعد');

    // المالك يمنحه صلاحية الرد من شاشة الفريق — يُسمح
    await repo.updateStaffMember(storeId: storeId, userId: cashierId, canReplyChat: true);
    expect(await repo.canReplyStoreChat(userId: cashierId, storeId: storeId), isTrue,
        reason: 'بعد منح الصلاحية من المالك');

    // مندوب توصيل يُنشأ بالصلاحية مباشرة من نافذة الإضافة
    await rawDb.insert('users', {
      'username': 'driver1',
      'phone': '777000222',
      'password': 'x',
      'name': 'الكابتن وليد',
      'role': 'CASHIER',
      'status': 'ACTIVE',
      'kyc': 'VERIFIED',
      'country': 'YE',
      'avatar': '🛵',
      'createdAt': DateTime.now().toIso8601String(),
    });
    await repo.createStaffAccount(
      ownerId: merchantId,
      storeId: storeId,
      name: 'الكابتن وليد',
      phone: '777000333',
      password: 'x',
      roleType: 'DELIVERY_CAPTAIN',
      hashedPassword: 'h',
      canReplyChat: true,
    );
    final staff = await repo.storeStaffWithPermissions(merchantId);
    final driverRow = staff.where((s) => s.roleType == 'DELIVERY_CAPTAIN').firstOrNull;
    expect(driverRow, isNotNull);
    expect(driverRow!.canReplyChat, isTrue, reason: 'مندوب التوصيل المخوّل يرد على دردشات التوصيل');
    expect(await repo.canReplyStoreChat(userId: driverRow.userId, storeId: storeId), isTrue);
  });

  test('قائمة خيوط المتجر: غير المقروء والقراءة وأسماء الزبائن', () async {
    final (rawDb, repo, eng, fin, merchantId, customerId, storeId) = await buildApp();

    await fin.chatSend(fromUserId: customerId, storeId: storeId, body: 'سؤال ١', senderRole: 'CUSTOMER', senderName: 'الزبون خالد');
    await fin.chatSend(fromUserId: customerId, storeId: storeId, body: 'سؤال ٢', senderRole: 'CUSTOMER', senderName: 'الزبون خالد');

    var threads = await fin.chatStoreThreads(storeId, merchantId);
    expect(threads, hasLength(1));
    final t = threads.first;
    expect(t['customerName'], 'الزبون خالد');
    expect(t['unread'], 2, reason: 'رسالتان غير مقروءتين لدى المالك');
    expect(t['lastBody'], 'سؤال ٢');

    // المالك يفتح المحادثة → تعليم الوارد مقروءاً
    final key = FinanceEngine.threadKeyStore(customerId, storeId);
    await fin.chatMarkRead(key, merchantId);
    threads = await fin.chatStoreThreads(storeId, merchantId);
    expect((threads.first['unread'] as int), 0, reason: 'بعد القراءة لا يبقى غير مقروء');
  });

  test('المفضلة من قاعدة البيانات: منتجات ومحلات + ترحيل القديم من الجهاز', () async {
    final (rawDb, repo, eng, fin, merchantId, customerId, storeId) = await buildApp();

    final productId = await rawDb.insert('products', {
      'storeId': storeId,
      'name': 'بشمتي 5كجم',
      'price': 3300000,
      'emoji': '🫓',
      'unit': 'نفر',
      'unitStep': 1,
      'active': 1,
    });

    // المفضلة القديمة في SharedPreferences تُرحَّل مرة واحدة إلى القاعدة
    SharedPreferences.setMockInitialValues({'a2z-favs': [productId.toString()]});
    var favs = await repo.favorites(customerId);
    expect(favs.where((f) => f.kind == 'PRODUCT' && f.refId == productId), isNotEmpty,
        reason: 'الترحيل من الإعدادات القديمة يعمل');

    // مفضلة محل + منتج + إزالة
    expect(await repo.toggleFavorite(userId: customerId, kind: 'STORE', refId: storeId), isTrue);
    expect(await repo.isFavorite(userId: customerId, kind: 'STORE', refId: storeId), isTrue);
    expect(await repo.toggleFavorite(userId: customerId, kind: 'PRODUCT', refId: productId), isFalse,
        reason: 'المنتج كان مفضلاً من الترحيل — التبديل أزاله');
    expect(await repo.isFavorite(userId: customerId, kind: 'PRODUCT', refId: productId), isFalse);

    final stores = await repo.favorites(customerId, kind: 'STORE');
    expect(stores.map((f) => f.refId), contains(storeId));
    expect(await repo.toggleFavorite(userId: customerId, kind: 'STORE', refId: storeId), isFalse);
    expect(await repo.favorites(customerId), isEmpty);
  });

  test('متدرج السلة عند الدفع: + ثم − حتى الإزالة + رسالة المخزون الواضحة', () async {
    final (rawDb, repo, eng, fin, merchantId, customerId, storeId) = await buildApp();

    final productId = await rawDb.insert('products', {
      'storeId': storeId,
      'name': 'عصير مانجو',
      'price': 150000,
      'emoji': '🧃',
      'unit': 'حبة',
      'unitStep': 1,
      'stock': 3,
      'active': 1,
    });
    final orders = OrderEngine(eng);

    // + داخل السلة
    await orders.addToCart(customerId, productId, 1);
    await orders.setCartQty(customerId, productId, 2);
    var cart = await orders.cartDetailed(customerId);
    expect(cart.first['qty'], 2);

    // − داخل السلة حتى الصفر = إزالة الصنف من السلة
    await orders.setCartQty(customerId, productId, 1);
    cart = await orders.cartDetailed(customerId);
    expect(cart.first['qty'], 1);
    await orders.setCartQty(customerId, productId, 0);
    cart = await orders.cartDetailed(customerId);
    expect(cart, isEmpty, reason: 'ناقص حتى الصفر يزيل الصنف');

    // تجاوز المخزون برسالة واضحة
    await orders.setCartQty(customerId, productId, 2);
    Object? caught;
    try {
      await orders.setCartQty(customerId, productId, 5);
    } catch (e) {
      caught = e;
    }
    expect(caught, isNotNull, reason: 'الكمية تتجاوز المخزون المتاح (3)');
  });

  test('الديناميكية: settingsMap يقرأ delivery_fee وmetal_lock_hours من القاعدة', () async {
    final (rawDb, repo, eng, fin, merchantId, customerId, storeId) = await buildApp();

    await rawDb.insert('settings', {'key': 'delivery_fee', 'value': '120000'});
    await rawDb.insert('settings', {'key': 'metal_lock_hours', 'value': '24'});
    final s = await repo.settingsMap();
    expect(s['delivery_fee'], '120000', reason: 'أجرة التوصيل تأتي من القاعدة لا الثابت');
    expect(s['metal_lock_hours'], '24', reason: 'مدة قفل بيع المعادن من القاعدة');

    // شاشة الدفع تقرأ delivery_fee عبر settingsMap — ومحرك المعادن يقرأ metal_lock_hours
    // (القراءة نفسها مُختبرة أعلاه؛ الحالة الافتراضية 100000 عند غياب المفتاح مفروضة في UI)
  });
}
