// ============================================================
// PERF-CUSTOMER — بحث السوق المراوَج (v16.46.3)
// الشاشة الحقيقية MarketScreen على AppState حقيقي وقاعدة SQLite معزولة:
//  • الكتابة لا تعيد التصفية/الاستعلام قبل 350ms من آخر حرف
//  • زر «تم» يطبّق البحث فوراً (flush)
//  • مسح البحث يلغي التطبيق المعلّق — نتيجة قديمة لا تحل محل الأحدث
//  • هيكل التحميل يظهر أثناء التحميل الأولي ثم يختفي
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:a2z_horizon/core/constants.dart';
import 'package:a2z_horizon/core/theme.dart';
import 'package:a2z_horizon/data/db.dart';
import 'package:a2z_horizon/data/models.dart';
import 'package:a2z_horizon/state/app_state.dart';
import 'package:a2z_horizon/ui/customer/customer_market.dart';
import 'package:a2z_horizon/ui/design/a2z_feedback.dart';

/// يفك الشجرة أولاً (فلا استعلامات جديدة)، ثم يمنح استعلامات sqflite الجارية
/// وقتاً حقيقياً لتكتمل (isolate)، ثم يستنزف مؤقتات قفل المعاملة (10 ثوانٍ) التي
/// أُنشئت داخل المنطقة الوهمية — وإلا اشتكى الربط من عمل غير متزامن معلّق.
Future<void> _disposeMarket(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.runAsync(() async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
  });
  await tester.pump(const Duration(seconds: 11));
  await tester.pump();
}

/// يترك قاعدة FFI تُكمل استعلاماتها الحقيقية ثم يضخ إطاراتاً ليعكسها الشجرة
Future<void> _settleDb(WidgetTester tester) async {
  await tester.runAsync(() async {
    await Future<void>.delayed(const Duration(milliseconds: 250));
  });
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late Database rawDb;
  late AppState app;

  setUp(() async {
    rawDb = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    await Db.createSchema(rawDb);
    // مثل التشغيل الحقيقي: ترحيلات v16.18 (جدول favorites…) — بدونها «no such table: favorites»
    await Db.runSafeMigrationsForTest(rawDb);
    Db.inject(rawDb);

    final int clientId = await rawDb.insert('users', {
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

  final Finder searchField = find.widgetWithText(TextField, 'ابحث في السوق');

  Future<void> pumpMarket(WidgetTester tester) async {
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: app,
        child: MaterialApp(
          theme: A2Z.theme(),
          home: const MarketScreen(),
        ),
      ),
    );
  }

  testWidgets('هيكل تحميل أثناء التحميل الأولي ثم النتائج — لا دوار', (tester) async {
    await pumpMarket(tester);
    // الإطار الأول: FutureBuilder بانتظار → هيكل الشبكة بدل CircularProgressIndicator
    expect(find.byType(A2ZSkeleton), findsWidgets);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    await _settleDb(tester);
    // بعد اكتمال الاستعلام: الهيكل يختفي والمنتج يظهر
    expect(find.byType(A2ZSkeleton), findsNothing);
    expect(find.textContaining('أرز بسمتي'), findsWidgets);
    expect(find.textContaining('1 منتجاً'), findsOneWidget);

    await _disposeMarket(tester);
  });

  testWidgets('الكتابة لا تعيد التصفية قبل 350ms من آخر حرف', (tester) async {
    await pumpMarket(tester);
    await _settleDb(tester);
    expect(find.textContaining('1 منتجاً'), findsOneWidget);

    await tester.enterText(searchField, 'zzz');
    await tester.pump();
    // قبل انقضاء فترة الهدوء يبقى النتيجة السابقة (لا إعادة استعلام ولا تصفية)
    expect(find.textContaining('1 منتجاً'), findsOneWidget);
    expect(find.text('لا توجد منتجات مطابقة للبحث أو الفلتر'), findsNothing);

    await tester.pump(const Duration(milliseconds: 335));
    // ما زلنا داخل فترة الهدوء (335ms < 350ms منذ آخر حرف)
    expect(find.text('لا توجد منتجات مطابقة للبحث أو الفلتر'), findsNothing);

    await tester.pump(const Duration(milliseconds: 40));
    // بعد 350ms: البحث مطبّق — لا نتائج مطابقة
    expect(find.text('لا توجد منتجات مطابقة للبحث أو الفلتر'), findsOneWidget);
    expect(find.textContaining('0 منتجاً'), findsOneWidget);

    await _disposeMarket(tester);
  });

  testWidgets('إرسال بحرف جديد يعيد التوقيت — آخر حرف فقط هو ما يُطبَّق', (tester) async {
    await pumpMarket(tester);
    await _settleDb(tester);

    // نص بلا تطابق ثم نص مطابق (بقالة: تصنيف المتجر والمنتج معاً)
    await tester.enterText(searchField, 'zzz');
    await tester.pump(const Duration(milliseconds: 200));
    await tester.enterText(searchField, 'بقالة');
    await tester.pump(const Duration(milliseconds: 200));
    // 400ms منذ الحرف الأول لكن 200ms فقط منذ الأخير → لم يُطبَّق شيء بعد
    expect(find.text('لا توجد منتجات مطابقة للبحث أو الفلتر'), findsNothing);

    await tester.pump(const Duration(milliseconds: 200));
    // الآن يُطبَّق النص الأخير «بقالة» فقط؛ لو كان «zzz» المعلّق قد نُفِّذ لظهرت الفراغ
    expect(find.text('لا توجد منتجات مطابقة للبحث أو الفلتر'), findsNothing);
    expect(find.textContaining('1 منتجاً'), findsOneWidget);

    await _disposeMarket(tester);
  });

  testWidgets('كلمة من اسم المنتج وحدها (ليست في اسم المتجر ولا قسمه) تجده — v16.46.4', (tester) async {
    // تقرير الاختبار البشري: «بيتزا» و«أرز» أعادتا 0 نتيجة لأن المتجر كان يُشترط
    // أن يطابق اسمُه كلمةَ البحث. هنا الكلمة «بسمتي» في اسم المنتج فقط.
    await pumpMarket(tester);
    await _settleDb(tester);
    await tester.enterText(searchField, 'بسمتي');
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('لا توجد منتجات مطابقة للبحث أو الفلتر'), findsNothing);
    expect(find.textContaining('أرز بسمتي'), findsWidgets);
    expect(find.textContaining('1 منتجاً'), findsOneWidget);
    // وكلمة من اسم المتجر وحدها تعرض منتجاته أيضاً
    await tester.enterText(searchField, 'الأداء');
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('أرز بسمتي'), findsWidgets);
    expect(find.textContaining('1 منتجاً'), findsOneWidget);
    await _disposeMarket(tester);
  });

  testWidgets('زر «تم» على لوحة المفاتيح يطبّق البحث فوراً (flush)', (tester) async {
    await pumpMarket(tester);
    await _settleDb(tester);

    await tester.enterText(searchField, 'zzz');
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    // بلا انتظار 350ms
    expect(find.text('لا توجد منتجات مطابقة للبحث أو الفلتر'), findsOneWidget);

    await _disposeMarket(tester);
  });

  testWidgets('مسح البحث يلغي التطبيق المعلّق — نتيجة قديمة لا تحل محل الأحدث', (tester) async {
    await pumpMarket(tester);
    await _settleDb(tester);

    // بحث مطبَّق بالفعل → زر المسح ظاهر
    await tester.enterText(searchField, 'zzz');
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('لا توجد منتجات مطابقة للبحث أو الفلتر'), findsOneWidget);
    expect(find.byTooltip('مسح البحث'), findsOneWidget);

    // حرف جديد معلّق ثم مسح فوري قبل انقضاء فترة الهدوء
    await tester.enterText(searchField, 'yy');
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.byTooltip('مسح البحث'));
    await tester.pump();
    expect(searchField, findsOneWidget);

    // لو لم يُلغَ التطبيق المعلّق لكان «yy» قد طُبّق الآن
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('لا توجد منتجات مطابقة للبحث أو الفلتر'), findsNothing);
    expect(find.textContaining('1 منتجاً'), findsOneWidget);
    expect(find.byTooltip('مسح البحث'), findsNothing);

    await _disposeMarket(tester);
  });
}
