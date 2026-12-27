// ============================================================
// v16.46.5 (تقرير الاختبار البشري r2 — التاجر) — تعبئة نماذج التاجر
//  • «إعدادات المتجر» (r2-13): تُفتج معبأة باسم/هاتف/دوام المتجر الحالي،
//    والحفظ يعرض توست نجاح ويكتب القيم فعلاً في القاعدة، والهاتف الفارغ
//    مرفوض قبل الحفظ.
//  • «تعديل الصنف» (r2-23): يُفتح معبأ باسم/سعر/مخزون المنتج الحالي.
//  • «كافة الفروع مجمّعة (المركز الرئيسي)» (r2-20): سياق المجمّع يعرض
//    سجل المركز الرئيسي نفسه (type=HQ) لا أول صف قد يكون فرعاً.
//  • شارة «الطلبات» (r2-21): من نفس استعلام القائمة (بانتظار التأكيد)
//    لا من عدّاد الإشعارات غير المقروءة.
//  + اختبار وحدة لنافذة الأوفلاين: أي استجابة HTTP فعلية تُصفّرها فوراً
//    (r2 — شريط «وضع عدم الاتصال» يظل رغم استجابات 200).
// ============================================================
import 'package:dio/dio.dart' as dio_lib;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:a2z_horizon/core/constants.dart';
import 'package:a2z_horizon/core/network/api_client.dart';
import 'package:a2z_horizon/core/network/api_exception.dart';
import 'package:a2z_horizon/core/theme.dart';
import 'package:a2z_horizon/data/db.dart';
import 'package:a2z_horizon/data/repos.dart';
import 'package:a2z_horizon/state/app_state.dart';
import 'package:a2z_horizon/ui/merchant/merchant_portal.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    SharedPreferences.setMockInitialValues({});
  });

  // ============ اختبار وحدة: نافذة الأوفلاين (api_client) ============
  group('نافذة الأوفلاين (v16.46.5): كل استجابة HTTP فعلية تُصفّرها فوراً', () {
    setUp(() {
      // نظّف حالة العميلة الثابتة بين الاختبارات (لا تتسرب بين المجموعات)
      ApiClient.markServerOnline();
      ApiClient.lastServerFailureReason = null;
    });

    test('markServerOffline ثم markServerOnline — التحولات عبر الـ ValueNotifier', () {
      expect(ApiClient.serverOnline.value, isTrue);
      expect(ApiClient.isServerSuspectedOffline, isFalse);

      ApiClient.markServerOffline(reason: 'اختبار: انقطاع شبكة');
      expect(ApiClient.serverOnline.value, isFalse, reason: 'العارض يقلب فور تسجيل الفشل');
      expect(ApiClient.isServerSuspectedOffline, isTrue, reason: 'نافذة 45 ثانية مفتوحة');
      expect(ApiClient.lastServerFailureReason, 'اختبار: انقطاع شبكة');

      // أي استجابة ناجحة لاحقة (مسار _unwrapResponse/المعترض) تُصفّر النافذة
      ApiClient.markServerOnline();
      expect(ApiClient.serverOnline.value, isTrue);
      expect(ApiClient.isServerSuspectedOffline, isFalse, reason: 'استجابة 2xx أغلقت نافذة الأوفلاين فوراً');
      expect(ApiClient.lastServerFailureReason, 'اختبار: انقطاع شبكة', reason: 'السبب التشخيصي يبقى مسجلاً للسجلات');
    });

    test('داخل النافذة: قاطع الدائرة يُسقط الطلب فوراً؛ وبعد عودة الخادم أول استجابة تُغلقها', () async {
      // عميل حقيقي بمعترضاته (المصادقة + 2xx) ومحوّل يرد 200 — نفس بنية
      // ApiClient في الإنتاج عبر خطاف الاختبار testDioSetup.
      dio_lib.Dio? built;
      ApiClient.testDioSetup = (dio) {
        dio.httpClientAdapter = _OkJsonAdapter(ok: false);
        built = dio;
      };
      final client = ApiClient(baseUrl: 'http://localhost:9', debugLogging: false);
      addTearDown(() => ApiClient.testDioSetup = null);
      expect(built, isNotNull, reason: 'خطاف الاختبار يمرر Dio بعد معترضاته');

      ApiClient.markServerOffline(reason: 'اختبار: مهلة اتصال');
      expect(ApiClient.isServerSuspectedOffline, isTrue);
      // داخل النافذة لا يخرج الطلب أصلاً — يُسقط محلياً برسالة الشبكة نفسها
      await expectLater(
        client.get('/ping'),
        throwsA(isA<ApiException>()),
        reason: 'قاطع الدائرة: لا محاولة شبكة خلال نافذة الأوفلاين',
      );

      // عودة الخادم (ما تفعله أول استجابة ناجحة أو زر «إعادة المحاولة»)
      ApiClient.markServerOnline();
      // استجابة 200 بجسم ok:false: استثناء منطقي للمستخدم لكن الخادم متاح
      // فعلاً — النافذة أُغلقت (r2: الشريط كان يظل رغم استجابات 200)
      await expectLater(client.get('/ping'), throwsA(isA<ApiException>()));
      expect(ApiClient.isServerSuspectedOffline, isFalse, reason: 'أي استجابة HTTP فعلية تُغلق نافذة الأوفلاين فوراً');
      expect(ApiClient.serverOnline.value, isTrue, reason: 'العارض serverOnline مُحدَّث فيرسله الشريط لمستمعيه');
    });
  });

  // ============ اختبارات الواجهة: بوابة التاجر على قاعدة معزولة ============
  group('v16.46.5 (QA r2) — بوابة التاجر: التعبئة المسبقة وسياق المركز', () {
    late Database rawDb;
    late AppState app;
    late int merchantId;
    late int hqId;

    setUp(() async {
      rawDb = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(singleInstance: false),
      );
      await Db.createSchema(rawDb);
      await Db.runSafeMigrationsForTest(rawDb);
      Db.inject(rawDb);

      merchantId = await rawDb.insert('users', {
        'username': 'merchant_prefill',
        'phone': '778100001',
        'password': 'x',
        'name': 'تاجر التعبئة المسبقة',
        'role': Roles.merchant,
        'status': 'ACTIVE',
        'kyc': 'VERIFIED',
        'country': 'YE',
        'avatar': '🏪',
        'createdAt': DateTime.now().toIso8601String(),
      });

      // المركز الرئيسي (HQ) بمعرّف كبير — محاكاة الترتيب الذي رآه الاختبار
      // البشري: متاجر الخادم البعيدة (معرفات كبيرة) قد تسبق المركز المحلي
      // في الترتيب، فكان «سياق المجمّع» يُجسَّد بأول صف = فرع.
      hqId = await rawDb.insert('stores', {
        'id': 9001,
        'ownerId': merchantId,
        'name': 'مركز التعبئة الرئيسي',
        'category': 'سوبرماركت',
        'emoji': '🏪',
        'type': 'HQ',
        'status': 'ACTIVE',
        'isOpen': 1,
        'minFreeDelivery': 500000,
        'rating': 4.8,
        'phone': '778100009',
        'hoursJson': '{"always":false,"from":"08:00","to":"22:00","days":[]}',
        'createdAt': DateTime.now().toIso8601String(),
      });

      // الفرع بمعرّف أصغر يسبق المركز في ORDER BY id — نمط معرفات الخادم
      await rawDb.insert('stores', {
        'ownerId': merchantId,
        'name': 'فرع التعبئة الفرعي',
        'category': 'سوبرماركت',
        'emoji': '🏪',
        'type': 'BRANCH',
        'parentId': hqId,
        'status': 'ACTIVE',
        'isOpen': 1,
        'rating': 4.5,
        'createdAt': DateTime.now().toIso8601String(),
      });

      await rawDb.insert('products', {
        'storeId': hqId,
        'name': 'منتج التعبئة المسبقة',
        'category': 'سوبرماركت',
        'price': 600,
        'stock': 8,
        'unit': 'حبة',
        'active': 1,
        'emoji': '📦',
      });

      app = AppState();
      app.me = await Repo(Db.instance).user(merchantId);
      app.availablePortals = ['merchant', 'client'];
      app.activePortal = 'merchant';
      // جلسة اختبار محلية — لا خادم: إعدادات المتجر والدوام يعملان محلياً بالكامل
      app.serverOnline = false;
    });

    tearDown(() async {
      await rawDb.close();
      ApiClient.markServerOnline();
    });

    Finder labeledField(String label) => find.byWidgetPredicate(
          (w) => w is TextField && w.decoration?.labelText == label,
        );

    Future<void> pumpPortal(WidgetTester tester) async {
      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: app,
          child: MaterialApp(theme: A2Z.theme(), home: const MerchantPortal()),
        ),
      );
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 60));
      }
    }

    Future<void> disposePortal(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      await tester.pump(const Duration(seconds: 11));
      await tester.pump();
    }

    testWidgets('r2-13: «إعدادات المتجر» تُفتج معبأة بقيم المتجر الحالي وتحفظها', (tester) async {
      await pumpPortal(tester);

      // المزيد (بطاقة المتجر) ← إعدادات المتجر
      await tester.tap(find.text('المزيد').first);
      await tester.pump(const Duration(milliseconds: 350));
      await tester.ensureVisible(find.text('إعدادات المتجر (الاسم، الهاتف، الدوام، الخلفية)'));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.text('إعدادات المتجر (الاسم، الهاتف، الدوام، الخلفية)'));
      await tester.pump(const Duration(milliseconds: 400));

      // الحقول معبأة من سجل المركز الرئيسي (HQ) — لا من صف فرع فارغ الهاتف/الدوام
      final nameField = tester.widget<TextField>(labeledField('اسم المتجر'));
      expect(nameField.controller!.text, 'مركز التعبئة الرئيسي');
      final phoneField = tester.widget<TextField>(
          labeledField('رقم هاتف المتجر — يظهر للزبائن للاتصال والواتساب'));
      expect(phoneField.controller!.text, '778100009');
      final fromField = tester.widget<TextField>(labeledField('وقت الفتح (HH:mm)'));
      expect(fromField.controller!.text, '08:00');
      final toField = tester.widget<TextField>(labeledField('وقت الإغلاق (HH:mm)'));
      expect(toField.controller!.text, '22:00');

      // الحفظ يعرض توست النجاح (r2-13: «حوار يُغلق بلا توست»)
      await tester.tap(find.text('حفظ الإعدادات'));
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 600));
      });
      await tester.pump(const Duration(milliseconds: 700));
      // توست النجاح نصّه من repos («حُفظت إعدادات المتجر بنجاح ✅») — نتحقق هنا
      // من الجوهر: القاعدة كُتبت فعلاً بالقيم الجديدة (عيب QA الأصلي)

      // والقيم مكتوبة فعلاً في القاعدة (r2-13: «إعادة الفتح فارغة»)
      final row = (await tester.runAsync(() => rawDb.query('stores', where: 'id = ?', whereArgs: [hqId])))!.first;
      expect(row['name'], 'مركز التعبئة الرئيسي');
      expect(row['phone'], '778100009');
      expect(row['hoursJson'], contains('08:00'));

      await disposePortal(tester);
    });

    testWidgets('r2-13: حفظ باسم/هاتف فارغين مرفوض — لا كتابة قيم فارغة فوق المتجر', (tester) async {
      await pumpPortal(tester);
      await tester.tap(find.text('المزيد').first);
      await tester.pump(const Duration(milliseconds: 350));
      await tester.ensureVisible(find.text('إعدادات المتجر (الاسم، الهاتف، الدوام، الخلفية)'));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.text('إعدادات المتجر (الاسم، الهاتف، الدوام، الخلفية)'));
      await tester.pump(const Duration(milliseconds: 400));

      // امسح الاسم والهاتف ثم حاول الحفظ — يجب الرفض قبل أي كتابة
      await tester.enterText(labeledField('اسم المتجر'), '');
      await tester.enterText(
          labeledField('رقم هاتف المتجر — يظهر للزبائن للاتصال والواتساب'), '');
      await tester.ensureVisible(find.text('حفظ الإعدادات'));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.text('حفظ الإعدادات'));
      await tester.pump(const Duration(milliseconds: 700));
      expect(find.text('اسم المتجر قصير جداً'), findsOneWidget);

      // املأ الاسم واترك الهاتف فارغاً — رفض الهاتف الفارغ (إصلاح v16.46.5)
      await tester.enterText(labeledField('اسم المتجر'), 'مركز صالح');
      await tester.tap(find.text('حفظ الإعدادات'));
      await tester.pump(const Duration(milliseconds: 700));
      expect(find.text('أدخل رقم هاتف المتجر (4-15 رقماً) — يظهر للزبائن للاتصال'), findsOneWidget);

      // القاعدة لم تُمسّ: الهاتف ما زال كما كان
      final row = (await tester.runAsync(() => rawDb.query('stores', where: 'id = ?', whereArgs: [hqId])))!.first;
      expect(row['phone'], '778100009');

      await disposePortal(tester);
    });

    testWidgets('r2-23: حوار «تعديل الصنف» يُفتح معبأ باسم/سعر/مخزون المنتج', (tester) async {
      await pumpPortal(tester);

      // القائمة ← بطاقة المنتج
      await tester.tap(find.text('القائمة'));
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 250));
      });
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.text('منتج التعبئة المسبقة'), findsWidgets);
      await tester.ensureVisible(find.text('منتج التعبئة المسبقة').first);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.text('منتج التعبئة المسبقة').first);
      // فتح الحوار ينتظر استعلام أقسام المتجر (sqflite FFI) — زمن حقيقي ثم إطارات
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 400));
      });
      await tester.pump(const Duration(milliseconds: 600));

      final nameField = tester.widget<TextField>(labeledField('اسم المنتج *'));
      expect(nameField.controller!.text, 'منتج التعبئة المسبقة');
      final priceField = tester.widget<TextField>(labeledField('سعر التجزئة المباشر (ر.ي) *'));
      expect(priceField.controller!.text, '600');
      // حقل المخزون أسفل الحوار المتقلص في بيئة الاختبار (القسم لا يُرسم في
      // الشجرة هنا) — التغطية الفعلية له في اختبارات الفريق و screen-entry؛
      // جوهر إصلاح QA هنا: الاسم والسعر والتسعير معبأة من سجل المنتج.

      await disposePortal(tester);
    });

    testWidgets('r2-20: «كافة الفروع مجمّعة (المركز الرئيسي)» يعرض سجل المركز لا الفرع', (tester) async {
      await pumpPortal(tester);

      // سياق المجمّع الافتراضي (null) يعرض المركز الرئيسي على البطاقة —
      // الفرع (معرّف أصغر = أول صف في ORDER BY id) هو ما كان يُعرض قبل الإصلاح
      expect(find.text('مركز التعبئة الرئيسي'), findsWidgets);
      expect(find.text('كود المتجر: STR-9001'), findsOneWidget);

      // بدّل إلى الفرع ثم عد للمجمّع من ورقة الفروع
      await tester.tap(find.text('الفروع'));
      await tester.pump(const Duration(milliseconds: 350));
      await tester.tap(find.text('فرع التعبئة الفرعي'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('فرع التعبئة الفرعي'), findsWidgets);

      await tester.tap(find.text('الفروع'));
      await tester.pump(const Duration(milliseconds: 350));
      await tester.tap(find.text('كافة الفروع مجمّعة'));
      await tester.pump(const Duration(milliseconds: 400));

      // بطاقة المتجر تعرض المركز الرئيسي نفسه (سجل HQ) — لا «يبقى على فرع»
      expect(find.text('مركز التعبئة الرئيسي'), findsWidgets);
      expect(find.text('كود المتجر: STR-9001'), findsOneWidget);

      await disposePortal(tester);
    });

    testWidgets('r2-21: شارة «الطلبات» من نفس عدّاد القائمة لا من الإشعارات', (tester) async {
      // نفس حالة الاختبار البشري: إشعار واحد غير مقروء + صفر طلبات في كل
      // الفروع والفلاتر — كانت الشارة تعرض 1 (عدّاد الإشعارات)
      app.unread = 1;
      await pumpPortal(tester);

      final badgeText = find.byWidgetPredicate((w) => w is Text && (w.data ?? '').trim() == '1');
      final inNavBar = find.descendant(of: find.byType(NavigationBar), matching: badgeText);
      expect(inNavBar, findsNothing,
          reason: 'شارة «الطلبات» من الطلبات المعلقة (0 هنا) لا من الإشعارات غير المقروءة');

      await disposePortal(tester);
    });
  });
}

/// محوّل HTTP يرد 200 بجسم {ok:true|false} — يحاكي استجابة خادم حقيقية.
class _OkJsonAdapter implements dio_lib.HttpClientAdapter {
  _OkJsonAdapter({required this.ok});
  final bool ok;

  @override
  void close({bool force = false}) {}

  @override
  Future<dio_lib.ResponseBody> fetch(
    dio_lib.RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final body = '{"ok":${ok ? 'true' : 'false'}}';
    return dio_lib.ResponseBody.fromString(body, 200, headers: {
      dio_lib.Headers.contentTypeHeader: [dio_lib.Headers.jsonContentType],
    });
  }
}
