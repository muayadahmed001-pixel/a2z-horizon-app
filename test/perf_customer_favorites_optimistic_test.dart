// ============================================================
// PERF-CUSTOMER — تحديث المفضلة المتفائل (v16.46.3)
// قلب المفضلة (منتج في السوق / متجر في صفحته) يتغير فوراً عند النقر، ثم:
//  • النجاح: القاعدة تحمل السطر والقلب يبقى ممتلئاً
//  • الفشل (قاعدة للقراءة فقط): القلب يعود إلى حالته مع توست خطأ
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:a2z_horizon/core/constants.dart';
import 'package:a2z_horizon/core/theme.dart';
import 'package:a2z_horizon/data/db.dart';
import 'package:a2z_horizon/data/models.dart';
import 'package:a2z_horizon/state/app_state.dart';
import 'package:a2z_horizon/ui/customer/customer_market.dart';
import 'package:a2z_horizon/ui/customer/customer_store_details_view.dart';

/// وقت حقيقي لاستعلامات sqflite الجارية ثم إطارات تعكسها
Future<void> _settleDb(WidgetTester tester) async {
  await tester.runAsync(() async {
    await Future<void>.delayed(const Duration(milliseconds: 250));
  });
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// يفك الشجرة ويستنزف العمل الجاري ومؤقتات قفل sqflite الوهمية
Future<void> _disposeTree(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.runAsync(() async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
  });
  await tester.pump(const Duration(seconds: 11));
  await tester.pump();
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late Database rawDb;
  late AppState app;
  late int clientId;
  late Store store;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    rawDb = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    await Db.createSchema(rawDb);
    // مثل التشغيل الحقيقي: ترحيلات v16.18 (جدول favorites…) — بدونها «no such table: favorites»
    await Db.runSafeMigrationsForTest(rawDb);
    Db.inject(rawDb);

    clientId = await rawDb.insert('users', {
      'username': 'perf_client',
      'phone': '778000001',
      'password': 'x',
      'name': 'عميل الأداء',
      'role': Roles.client,
      'status': 'ACTIVE',
      'kyc': 'VERIFIED',
      'country': 'YE',
      'avatar': '👤',
      'createdAt': DateTime.now().toIso8601String(),
    });
    final int merchantId = await rawDb.insert('users', {
      'username': 'perf_merchant',
      'phone': '778000002',
      'password': 'x',
      'name': 'تاجر الأداء',
      'role': Roles.merchant,
      'status': 'ACTIVE',
      'kyc': 'VERIFIED',
      'country': 'YE',
      'avatar': '🏪',
      'createdAt': DateTime.now().toIso8601String(),
    });
    final int storeId = await rawDb.insert('stores', {
      'ownerId': merchantId,
      'name': 'سوبر ماركت الأداء',
      'category': 'بقالة',
      'emoji': '🏪',
      'type': 'HQ',
      'status': 'ACTIVE',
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
      'active': 1,
    });
    store = Store(
      id: storeId,
      ownerId: merchantId,
      name: 'سوبر ماركت الأداء',
      category: 'بقالة',
      emoji: '🏪',
      type: 'HQ',
      parentId: null,
      status: 'ACTIVE',
      isOpen: 1,
      minFreeDelivery: 0,
      rating: 4.8,
      createdAt: DateTime.now().toIso8601String(),
    );

    app = AppState();
    app.me = User(
      id: clientId,
      username: 'perf_client',
      phone: '778000001',
      name: 'عميل الأداء',
      role: Roles.client,
      status: 'ACTIVE',
      kyc: 'VERIFIED',
      country: 'YE',
      avatar: '👤',
      createdAt: DateTime.now().toIso8601String(),
    );
  });

  tearDown(() async {
    await rawDb.close();
  });

  // داخل testWidgets يعمل FFI في منطقة وهمية — الوقت الحقيقي عبر runAsync وإلا علّق الاستعلام
  Future<int> favoriteRows(WidgetTester tester, String kind, int refId) async {
    final List<Map<String, Object?>> rows = (await tester.runAsync(() => rawDb.query(
      'favorites',
      where: 'userId = ? AND kind = ? AND refId = ?',
      whereArgs: <Object?>[clientId, kind, refId],
    )))!;
    return rows.length;
  }

  testWidgets('السوق: قلب المنتج يعلق فوراً ويُثبَّت في القاعدة', (tester) async {
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: app,
        child: MaterialApp(
          theme: A2Z.theme(),
          home: const MarketScreen(),
        ),
      ),
    );
    await _settleDb(tester);

    // قبل النقر: قلب فارغ ولا سطر في القاعدة
    expect(find.byIcon(Icons.favorite_border_rounded), findsWidgets);
    expect(await favoriteRows(tester, 'PRODUCT', 1), 0);

    await tester.tap(find.byTooltip('إضافة إلى المفضلة').first);
    await tester.pump();
    // تحديث متفائل: تسمية القلب انقلبت في الإطار التالي مباشرة — قبل أي استجابة من القاعدة
    expect(find.byTooltip('إزالة من المفضلة'), findsWidgets);

    // قفل معاملة sqflite ينتهي بعد 10 ثٍ وهمية — ندفع الزمن ثم نمنح FFI وقتاً حقيقياً
    await tester.pump(const Duration(seconds: 11));
    for (var i = 0; i < 12 && await favoriteRows(tester, 'PRODUCT', 1) == 0; i++) {
      await _settleDb(tester);
    }
    // بعد كتابة القاعدة: السطر موجود والقلب يبقى ممتلئاً
    expect(await favoriteRows(tester, 'PRODUCT', 1), 1);
    expect(find.byTooltip('إزالة من المفضلة'), findsWidgets);

    await _disposeTree(tester);
  });

  testWidgets('السوق: فشل الكتابة يعيد القلب إلى حالته مع توست خطأ', (tester) async {
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // القراءات تنجح والكتابة تفشل
    await tester.runAsync(() => rawDb.execute('PRAGMA query_only = 1'));

    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: app,
        child: MaterialApp(
          theme: A2Z.theme(),
          home: const MarketScreen(),
        ),
      ),
    );
    await _settleDb(tester);

    await tester.tap(find.byTooltip('إضافة إلى المفضلة').first);
    await tester.pump();
    // متفائل أولاً
    expect(find.byIcon(Icons.favorite_rounded), findsWidgets);

    await _settleDb(tester);
    // ثم التراجع: القلب عاد فارغاً وظهر توست الخطأ ولا سطر كُتب
    expect(find.byIcon(Icons.favorite_border_rounded), findsWidgets);
    expect(find.text('تعذر حفظ المفضلة — حاول مرة أخرى'), findsOneWidget);
    expect(await favoriteRows(tester, 'PRODUCT', 1), 0);

    await tester.runAsync(() => rawDb.execute('PRAGMA query_only = 0'));
    await _disposeTree(tester);
  });

  testWidgets('صفحة المتجر: قلب المتجر يعلق فوراً ويرجع عند الفشل', (tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: app,
        child: MaterialApp(
          theme: A2Z.theme(),
          home: CustomerStoreDetailsView(store: store),
        ),
      ),
    );
    // صفحة المتجر تحمّل ٥ استعلامات متسلسلة قبل رسم الترويسة — نمنحها وقتاً حقيقياً كافياً
    for (var i = 0; i < 12 && find.text('المفضلة').evaluate().isEmpty; i++) {
      await _settleDb(tester);
    }
    expect(find.text('المفضلة'), findsOneWidget);
    expect(find.byIcon(Icons.favorite_border_rounded), findsWidgets);

    await tester.runAsync(() => rawDb.execute('PRAGMA query_only = 1'));
    await tester.tap(find.text('المفضلة'));
    await tester.pump();
    // متفائل: ممتلئ فوراً
    expect(find.byIcon(Icons.favorite_rounded), findsWidgets);

    await _settleDb(tester);
    // فشل الكتابة: عاد فارغاً مع توست الخطأ
    expect(find.byIcon(Icons.favorite_border_rounded), findsWidgets);
    expect(find.text('تعذر حفظ المتجر في المفضلة — حاول مرة أخرى'), findsOneWidget);
    expect(await favoriteRows(tester, 'STORE', store.id), 0);

    await tester.runAsync(() => rawDb.execute('PRAGMA query_only = 0'));
    // الآن نجاح: يبقى ممتلئاً والسطر في القاعدة
    await tester.tap(find.text('المفضلة'));
    await tester.pump();
    expect(find.byIcon(Icons.favorite_rounded), findsWidgets);
    await _settleDb(tester);
    expect(find.byIcon(Icons.favorite_rounded), findsWidgets);
    expect(await favoriteRows(tester, 'STORE', store.id), 1);

    await _disposeTree(tester);
  });
}
