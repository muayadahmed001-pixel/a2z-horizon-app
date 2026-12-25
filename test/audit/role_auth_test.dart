// ============================================================
// تدقيق المصادقة (lib/ui/auth) على التطبيق الحقيقي — قاعدة معزولة في
// الذاكرة، عميل شبكة يرفض كل طلب (لا خادم حقيقي في أي خطوة).
// كل سيناريو: تفاعل فعلي (tapAt/enterText) + دليل من الشاشة + دليل من
// الصفوف (SQL) + تفضيلات الجهاز + auditErrors فارغة.
// كلمات مرور الحسابات التجريبية تُؤخذ من Seed.passwordFor فقط ولا تُطبع.
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart'
    show databaseFactoryFfi, inMemoryDatabasePath, OpenDatabaseOptions;

import 'package:a2z_horizon/core/constants.dart' show Countries;
import 'package:a2z_horizon/core/network/api_config.dart' show ApiConfig;
import 'package:a2z_horizon/data/db.dart' show Db;
import 'package:a2z_horizon/data/engine.dart' show hashPassword;
import 'package:a2z_horizon/ui/auth/app_lock_screen.dart';
import 'package:a2z_horizon/ui/auth/login_screen.dart';
import 'package:a2z_horizon/ui/common/join_flow_sheet.dart';
import 'package:a2z_horizon/ui/customer/customer_settings_view.dart' as stg;
import 'package:a2z_horizon/ui/customer/customer_devices_page.dart' as dev;
import 'package:a2z_horizon/ui/customer/customer_account_view.dart' as acct;
import 'package:a2z_horizon/ui/customer/customer_privacy_account_page.dart'
    as prv;
import 'package:a2z_horizon/ui/customer/customer_support_about_view.dart'
    as sup;
import 'package:a2z_horizon/ui/customer/customer_currency_hub_page.dart' as cur;
import 'package:a2z_horizon/ui/customer/customer_life_pages.dart' as life;
import 'package:a2z_horizon/ui/common/security_center.dart' as sec;
import 'package:a2z_horizon/ui/notifications_screen.dart' as noti;
import 'package:a2z_horizon/ui/merchant/merchant_portal.dart';
import 'package:a2z_horizon/ui/shell.dart';

import 'harness.dart';
import 'role_audit_helpers.dart';

/// مفتاح رمز الجلسة المُتذكَّر (الاسم الحرفي كما في app_state.dart:732)
const String kRememberedTokenKey = 'a2z_remembered_token';
const String kBiometricEnabledKey = 'a2z_biometric_enabled';

void main() {
  setUpAll(auditSetUpAll);

  Future<Map<String, Object?>?> userByPhone(
    WidgetTester tester,
    AuditDevice d,
    String phone,
  ) => q(tester, () => d.one('users', where: 'phone = ?', whereArgs: [phone]));

  Future<int> otpRows(WidgetTester tester, AuditDevice d, String phone) async =>
      (await q(
            tester,
            () => d.raw("SELECT COUNT(*) AS c FROM settings WHERE key = ?", [
              'otp_$phone',
            ]),
          )).first['c']
          as int;

  Future<String?> otpCode(
    WidgetTester tester,
    AuditDevice d,
    String phone,
  ) async {
    final r = await q(
      tester,
      () => d.raw("SELECT value FROM settings WHERE key = ?", ['otp_$phone']),
    );
    if (r.isEmpty) return null;
    return (r.first['value'] as String).split('|').first;
  }

  Future<void> finish(WidgetTester tester, void Function() restore) async {
    await drainUiTimers(tester);
    debugPrint(
      '### auditErrors(${auditErrors.length}): ${auditErrors.take(6).join(' ## ')}',
    );
    if (callFailures.isNotEmpty) {
      debugPrint(
        '### callFailures(${callFailures.length}): ${callFailures.take(6).join(' ## ')}',
      );
    }
    restore();
    expect(
      auditErrors,
      isEmpty,
      reason: 'أخطاء واجهة أثناء السيناريو:\n${auditErrors.join('\n')}',
    );
    expect(
      callFailures,
      isEmpty,
      reason: 'خطوة (ضغطة/إدخال) لم تصل إلى هدفها:\n${callFailures.join('\n')}',
    );
  }

  /// اختيار دولة إقامة من القائمة المنسدلة. الدولة المحددة حالياً يظهر
  /// نصها مرتين (داخل الزر وداخل القائمة المنسدلة): الضغط على النسخة الأولى
  /// يقع على الزر لا على الخيار، لذا يُضغط آخر تطابق (خيار القائمة).
  Future<void> pickCountry(WidgetTester tester, String c) async {
    await tapAt(tester, find.byType(DropdownButtonFormField<String>));
    final item = '${Countries.names[c]} (${Countries.currency[c]})';
    expect(find.text(item), findsWidgets, reason: 'خيار $c ظاهر في القائمة');
    await tapAt(tester, find.text(item).last);
    expect(
      onScreen(tester, item),
      isTrue,
      reason: 'الاختيار $c ظاهر بعد الاختيار',
    );
  }

  group('الدخول', () {
    testWidgets(
      'A01 جهاز بلا جلسة: شاشة الدخول + كل عناصرها القابلة للضغط',
      (tester) => auditBody(() async {
        final restore = installErrorRecorder();
        final d = (await tester.runAsync(
          () => bootDevice(id: 'auth01', role: 'CLIENT'),
        ))!;
        addTearDown(d.dispose);
        final app = await coldStart(tester, d);

        // لا جلسة لا في الذاكرة ولا في تفضيلات الجهاز
        expect(app.me, isNull);
        expect(find.byType(LoginScreen), findsOneWidget);
        expect(find.byType(Shell, skipOffstage: false), findsNothing);
        final prefs = await prefsNow(tester);
        expect(prefs.containsKey(ApiConfig.sessionUserIdKey), isFalse);
        expect(prefs.containsKey(ApiConfig.tokenKey), isFalse);
        // ملاحظة تدقيق (منخفضة): علم الاتصال قبل أي طلب خادم يبقى على قيمته
        // الافتراضية، ولا تُحدِّثه حالة فشل استقصاء إصدار الخادم عند الإقلاع؛
        // يُصحَّح عند أول دخول (يتحقق منه A02). شاشة الدخول لا تعرض حالة
        // الاتصال أصلاً فلا أثر ظاهر له — لذلك لا يُفشل السيناريو.
        await recordScreen(
          tester,
          'A01 login-cold',
          shotName: 'auth_login_cold',
        );
        expect(onScreen(tester, 'A2Z Super App'), isTrue);
        expect(
          onScreen(tester, 'حسابات تجريبية — دخول فوري بنقرة:'),
          isTrue,
          reason: 'شريط الحسابات التجريبية يظهر في وضع التصحيح',
        );

        // (1) مقطع «حساب جديد» يظهر حقول التسجيل
        await tapText(tester, 'حساب جديد');
        expect(fieldByLabel('الاسم الكامل'), findsOneWidget);
        // دولة الإقامة قائمة منسدلة (DropdownButtonFormField) لا حقل نصي
        expect(find.byType(DropdownButtonFormField<String>), findsOneWidget);
        expect(filledButton('إنشاء الحساب'), findsOneWidget);
        expect(filledButton('تسجيل الدخول'), findsNothing);
        await recordScreen(
          tester,
          'A01 login-register',
          shotName: 'auth_login_register_mode',
        );

        // (2) قائمة الدول: كل خيار يُختار ويُحفظ في حالة الشاشة
        for (final c in Countries.all) {
          await pickCountry(tester, c);
        }
        await recordScreen(
          tester,
          'A01 login-register-country',
          shotName: 'auth_login_register_country',
        );

        // (3) العودة إلى مقطع «تسجيل الدخول» تُخفي حقول التسجيل
        await tapText(tester, 'تسجيل الدخول');
        expect(fieldByLabel('الاسم الكامل'), findsNothing);
        expect(filledButton('تسجيل الدخول'), findsOneWidget);

        // (4) زر إظهار/إخفاء كلمة المرور يقلب الحالة
        final passField = fieldByLabel('كلمة المرور');
        expect(tester.widget<TextField>(passField).obscureText, isTrue);
        await tapAt(tester, find.byTooltip('إظهار كلمة المرور'));
        expect(tester.widget<TextField>(passField).obscureText, isFalse);
        await tapAt(tester, find.byTooltip('إخفاء كلمة المرور'));
        expect(tester.widget<TextField>(passField).obscureText, isTrue);

        // (5) زر «سجّل منشأتك التجارية» يفتح نموذج الانضمام
        await tapAt(tester, outlinedButton('سجّل منشأتك التجارية'));
        await settle(tester);
        expect(find.byType(JoinFlowSheet), findsOneWidget);
        await recordScreen(
          tester,
          'A01 join-sheet',
          shotName: 'auth_join_sheet',
        );
        await back(tester);
        await settle(tester);
        expect(find.byType(JoinFlowSheet), findsNothing);
        expect(find.byType(LoginScreen), findsOneWidget);
        // لا أثر في القاعدة من تصفح شاشة الدخول
        // v16.30: أُضيف حساب وكيل تغذية تجريبي (AGENT) — إجمالي 13 مستخدماً
        expect(await q(tester, () => d.count('users')), equals(13));

        await finish(tester, restore);
      }),
    );

    testWidgets(
      'A02 دخول بكتابة بيانات حساب تاجر: جلسة + بوابة التاجر + لا رمز خادم',
      (tester) => auditBody(() async {
        final restore = installErrorRecorder();
        final d = (await tester.runAsync(
          () => bootDevice(id: 'auth02', role: 'CLIENT'),
        ))!;
        addTearDown(d.dispose);
        final acc = demoAccount(d, 'MERCHANT');
        final before = await userByPhone(tester, d, acc['phone']!);
        expect(before, isNotNull);
        final usersBefore = await q(tester, () => d.tableText('users'));

        final app = await coldStart(tester, d);
        await typeCredentialsAndSubmit(tester, acc);
        await settle(tester);

        // شاشة: البوابة ظاهرة مع شريط عدم الاتصال
        expect(find.byType(Shell), findsOneWidget);
        expect(find.byType(LoginScreen, skipOffstage: false), findsNothing);
        expect(find.byType(MerchantPortal), findsOneWidget);
        expect(onScreen(tester, 'وضع عدم الاتصال'), isTrue);
        await recordScreen(
          tester,
          'A02 merchant-after-login',
          shotName: 'auth_login_merchant_ok',
        );
        // دعوة ضبط رمز الدفع تظهر مرة واحدة بعد الدخول — نؤجلها
        expect(
          await dismissPinOffer(tester),
          isTrue,
          reason: 'دعوة ضبط رمز الدفع تظهر بعد أول دخول',
        );
        await settle(tester);

        // الحالة: نفس المستخدم وبوابة التاجر
        expect(app.me, isNotNull);
        expect(app.me!.id, before!['id']);
        expect(app.me!.phone, acc['phone']);
        expect(app.availablePortals, contains('merchant'));
        expect(app.activePortal, 'merchant');
        expect(app.serverOnline, isFalse);

        // تفضيلات الجهاز: معرف الجلسة فقط — لا رمز خادم
        final prefs = await prefsNow(tester);
        expect(prefs[ApiConfig.sessionUserIdKey], before['id']);
        expect(prefs.containsKey(ApiConfig.tokenKey), isFalse);
        expect(prefs.containsKey(kRememberedTokenKey), isFalse);

        // القاعدة: الدخول لا يغيّر صف المستخدم
        final after = await userByPhone(tester, d, acc['phone']!);
        expect(after, equals(before));
        expect(
          await q(tester, () => d.tableText('users')),
          equals(usersBefore),
        );
        await finish(tester, restore);
      }),
    );

    testWidgets(
      'A03 دخول سريع من شريط الحسابات التجريبية (كاشير) → بوابة الكاشير',
      (tester) => auditBody(() async {
        final restore = installErrorRecorder();
        final d = (await tester.runAsync(
          () => bootDevice(id: 'auth03', role: 'CLIENT'),
        ))!;
        addTearDown(d.dispose);
        final acc = demoAccount(d, 'CASHIER');
        final row = (await userByPhone(tester, d, acc['phone']!))!;
        final app = await coldStart(tester, d);

        await tapAt(tester, demoChip(acc['name']!), settleMillis: 1600);
        await settle(tester);
        await dismissPinOffer(tester);

        expect(app.me, isNotNull);
        expect(app.me!.id, row['id']);
        expect(app.availablePortals, contains('pos'));
        expect(find.byType(Shell), findsOneWidget);
        final prefs = await prefsNow(tester);
        expect(prefs[ApiConfig.sessionUserIdKey], row['id']);
        expect(prefs.containsKey(ApiConfig.tokenKey), isFalse);
        await recordScreen(
          tester,
          'A03 cashier-chip-login',
          shotName: 'auth_login_chip_cashier',
        );
        await finish(tester, restore);
      }),
    );

    testWidgets(
      'A04 كلمة مرور خاطئة: رفض واضح وبلا جلسة',
      (tester) => auditBody(() async {
        final restore = installErrorRecorder();
        final d = (await tester.runAsync(
          () => bootDevice(id: 'auth04', role: 'CLIENT'),
        ))!;
        addTearDown(d.dispose);
        final acc = demoAccount(d, 'MERCHANT');
        final usersBefore = await q(tester, () => d.tableText('users'));
        final app = await coldStart(tester, d);

        await typeCredentialsAndSubmit(tester, acc, password: 'Wrong-Pass-9');
        await settle(tester);

        expect(app.me, isNull);
        expect(find.byType(LoginScreen), findsOneWidget);
        expect(find.byType(Shell, skipOffstage: false), findsNothing);
        final prefs = await prefsNow(tester);
        expect(prefs.containsKey(ApiConfig.sessionUserIdKey), isFalse);
        expect(prefs.containsKey(ApiConfig.tokenKey), isFalse);
        expect(
          await q(tester, () => d.tableText('users')),
          equals(usersBefore),
        );
        await recordScreen(
          tester,
          'A04 wrong-password',
          shotName: 'auth_login_wrong_password',
        );
        // الرسالة تصف السبب الحقيقي (كلمة المرور) لا انقطاع الاتصال. يُفحص نص
        // الخطأ وحده: مطابقة «كلمة المرور» على كل الشاشة كانت تنجح خطأً لأن
        // عنوان حقل كلمة المرور نفسه يحمل النص (نجاح زائف رصده تدقيق v16.19)
        final err = errorText(tester);
        expect(
          err,
          contains('كلمة المرور غير صحيحة'),
          reason: 'كلمة مرور خاطئة بلا خادم تُعرض كخطأ في كلمة المرور',
        );
        expect(
          err,
          isNot(contains('لا يوجد اتصال بالخادم')),
          reason: 'سبب الرفض الحقيقي لا يُستبدل برسالة الاتصال',
        );
        await finish(tester, restore);
      }),
    );

    testWidgets(
      'A05 رقم غير مسجل: رفض واضح وبلا جلسة',
      (tester) => auditBody(() async {
        final restore = installErrorRecorder();
        final d = (await tester.runAsync(
          () => bootDevice(id: 'auth05', role: 'CLIENT'),
        ))!;
        addTearDown(d.dispose);
        final app = await coldStart(tester, d);
        expect(await userByPhone(tester, d, '770999321'), isNull);

        await typeCredentialsAndSubmit(tester, {
          'phone': '770999321',
          'role': 'CLIENT',
        }, password: 'Any-Pass-1');
        await settle(tester);

        expect(app.me, isNull);
        expect(find.byType(LoginScreen), findsOneWidget);
        final prefs = await prefsNow(tester);
        expect(prefs.containsKey(ApiConfig.sessionUserIdKey), isFalse);
        await recordScreen(
          tester,
          'A05 unknown-phone',
          shotName: 'auth_login_unknown_phone',
        );
        // الرقم غير موجود على الجهاز ولا يمكن التحقق من الخادم: يُذكر الأمران معاً
        final err5 = errorText(tester);
        expect(
          err5,
          contains('لا يوجد حساب بهذا الرقم'),
          reason:
              'رقم غير مسجل بلا خادم يجب أن يُعرض برسالة «لا يوجد حساب بهذا الرقم»',
        );
        expect(
          err5,
          contains('تعذر الاتصال بالخادم'),
          reason: 'يُذكر أن الخادم لم يُتحقق منه',
        );
        expect(
          err5,
          isNot(contains('لا يوجد اتصال بالخادم — تحقق')),
          reason: 'لا تُستبدل رسالة الرقم غير المسجل برسالة الاتصال العامة',
        );
        await finish(tester, restore);
      }),
    );

    testWidgets(
      'A06 حقول فارغة: رسائل التحقق قبل أي محاولة دخول وبلا جلسة',
      (tester) => auditBody(() async {
        final restore = installErrorRecorder();
        final d = (await tester.runAsync(
          () => bootDevice(id: 'auth06', role: 'CLIENT'),
        ))!;
        addTearDown(d.dispose);
        final app = await coldStart(tester, d);

        // هاتف فارغ + كلمة مرور فارغة
        await tapAt(tester, filledButton('تسجيل الدخول'));
        expect(
          onScreen(tester, 'يرجى إدخال رقم هاتف صالح (4 أرقام على الأقل)'),
          isTrue,
        );
        // هاتف أقصر من 4 أرقام
        await enterText(tester, fieldByLabel('رقم الهاتف'), '77');
        await tapAt(tester, filledButton('تسجيل الدخول'));
        expect(
          onScreen(tester, 'يرجى إدخال رقم هاتف صالح (4 أرقام على الأقل)'),
          isTrue,
        );
        // هاتف صحيح وكلمة مرور فارغة
        final acc = demoAccount(d, 'MERCHANT');
        await enterText(tester, fieldByLabel('رقم الهاتف'), acc['phone']!);
        await tapAt(tester, filledButton('تسجيل الدخول'));
        expect(onScreen(tester, 'يرجى إدخال كلمة المرور'), isTrue);
        expect(
          onScreen(tester, 'يرجى إدخال رقم هاتف صالح'),
          isFalse,
          reason: 'رسالة الهاتف تختفي بعد إصلاحه',
        );
        await recordScreen(
          tester,
          'A06 empty-fields',
          shotName: 'auth_login_empty_fields',
        );

        expect(app.me, isNull);
        expect(find.byType(LoginScreen), findsOneWidget);
        final prefs = await prefsNow(tester);
        expect(prefs.containsKey(ApiConfig.sessionUserIdKey), isFalse);
        await finish(tester, restore);
      }),
    );

    testWidgets(
      'A07 حساب موقوف / بانتظار الموافقة: رسالة السبب الصحيحة (بلا خادم)',
      (tester) => auditBody(() async {
        final restore = installErrorRecorder();
        final d = (await tester.runAsync(
          () => bootDevice(id: 'auth07', role: 'CLIENT'),
        ))!;
        addTearDown(d.dispose);
        await q(tester, () async {
          await d.db.insert('users', {
            'username': 'u_770999401',
            'phone': '770999401',
            'password': hashPassword('Suspended#1'),
            'name': 'موقوف للاختبار',
            'role': 'CLIENT',
            'status': 'SUSPENDED',
            'kyc': 'VERIFIED',
            'country': 'YE',
            'avatar': '',
            'createdAt': DateTime.now().toIso8601String(),
          });
          await d.db.insert('users', {
            'username': 'u_770999402',
            'phone': '770999402',
            'password': hashPassword('Pending#12'),
            'name': 'بانتظار للاختبار',
            'role': 'MERCHANT',
            'status': 'PENDING',
            'kyc': 'UNVERIFIED',
            'country': 'YE',
            'avatar': '',
            'createdAt': DateTime.now().toIso8601String(),
          });
        });
        final app = await coldStart(tester, d);

        await typeCredentialsAndSubmit(tester, {
          'phone': '770999401',
          'role': 'CLIENT',
        }, password: 'Suspended#1');
        await settle(tester);
        expect(app.me, isNull);
        expect(find.byType(LoginScreen), findsOneWidget);
        await recordScreen(
          tester,
          'A07 suspended',
          shotName: 'auth_login_suspended',
        );
        expect(
          errorText(tester),
          contains('حسابك موقوف'),
          reason: 'الحساب الموقوف يجب أن يرى سبب الرفض',
        );

        await typeCredentialsAndSubmit(tester, {
          'phone': '770999402',
          'role': 'MERCHANT',
        }, password: 'Pending#12');
        await settle(tester);
        expect(app.me, isNull);
        expect(
          errorText(tester),
          contains('بانتظار موافقة الإدارة'),
          reason: 'الحساب غير المعتمد يجب أن يرى سبب الرفض',
        );
        final prefs = await prefsNow(tester);
        expect(prefs.containsKey(ApiConfig.sessionUserIdKey), isFalse);
        await finish(tester, restore);
      }),
    );
  });

  group('الخروج واستعادة الجلسة', () {
    testWidgets(
      'A08 تسجيل الخروج يمسح الجلسة والمستخدم التالي لا يرى بيانات السابق',
      (tester) => auditBody(() async {
        final restore = installErrorRecorder();
        final d = (await tester.runAsync(
          () => bootDevice(id: 'auth08', role: 'CLIENT'),
        ))!;
        addTearDown(d.dispose);
        final acc = demoAccount(d, 'MERCHANT');
        final merchantRow = (await userByPhone(tester, d, acc['phone']!))!;
        final app = await coldStartAndLogin(tester, d, acc);
        expect(app.me!.id, merchantRow['id']);

        // الإعدادات ← تسجيل الخروج ← تأكيد (الخروج آخر عنصر في صفحة إعدادات
        // طويلة تُبنى كسولاً: يلزم التمرير إليه أولاً)
        await tapText(tester, 'الإعدادات');
        await settle(tester);
        await recordScreen(
          tester,
          'A08 merchant-settings',
          shotName: 'auth_merchant_settings',
        );
        expect(
          await revealPageText(tester, 'تسجيل الخروج'),
          isTrue,
          reason: 'زر تسجيل الخروج موجود في صفحة إعدادات التاجر',
        );
        await tapText(tester, 'تسجيل الخروج');
        await settle(tester);
        expect(onScreen(tester, 'هل تريد تسجيل الخروج من حسابك؟'), isTrue);
        await recordScreen(
          tester,
          'A08 logout-confirm',
          shotName: 'auth_logout_confirm',
        );
        // زر التأكيد داخل الحوار (لا عنوان الحوار ولا عنوان العنصر خلفه)
        expect(elevatedButton('تسجيل الخروج'), findsOneWidget);
        await tapAt(tester, elevatedButton('تسجيل الخروج'));
        await settle(tester);
        await settle(tester);

        // بعد الخروج: شاشة الدخول وبلا جلسة في الذاكرة أو التفضيلات
        expect(app.me, isNull);
        expect(find.byType(LoginScreen), findsOneWidget);
        expect(find.byType(Shell, skipOffstage: false), findsNothing);
        final prefs = await prefsNow(tester);
        expect(prefs.containsKey(ApiConfig.sessionUserIdKey), isFalse);
        expect(prefs.containsKey(ApiConfig.tokenKey), isFalse);
        expect(prefs.containsKey(kRememberedTokenKey), isFalse);
        expect(await app.hasRememberedSession, isFalse);
        await recordScreen(
          tester,
          'A08 after-logout',
          shotName: 'auth_after_logout',
        );

        // إعادة تشغيل الجهاز: شاشة الدخول (لا استعادة تلقائية للجلسة المنتهية)
        final app2 = await restartDevice(tester, d);
        expect(app2.me, isNull);
        expect(find.byType(LoginScreen), findsOneWidget);
        expect(find.byType(Shell, skipOffstage: false), findsNothing);

        // المستخدم التالي (عميل) لا يرى اسم التاجر السابق في شاشته
        final client = demoAccount(d, 'CLIENT');
        final merchantName = merchantRow['name'] as String;
        await typeCredentialsAndSubmit(tester, client);
        await settle(tester);
        await dismissPinOffer(tester);
        expect(app2.me, isNotNull);
        expect(app2.me!.id, isNot(merchantRow['id']));
        expect(app2.availablePortals, ['client']);
        final text = visibleText(tester);
        expect(
          text.contains(merchantName),
          isFalse,
          reason: 'اسم التاجر السابق يظهر بعد خروجه',
        );
        expect(text.contains(acc['phone']!), isFalse);
        await recordScreen(
          tester,
          'A08 next-user',
          shotName: 'auth_next_user_after_logout',
        );
        await finish(tester, restore);
      }),
    );

    testWidgets(
      'A09 استعادة الجلسة بعد إعادة التشغيل: نفس المستخدم وبوابة التاجر',
      (tester) => auditBody(() async {
        final restore = installErrorRecorder();
        final d = (await tester.runAsync(
          () => bootDevice(id: 'auth09', role: 'CLIENT'),
        ))!;
        addTearDown(d.dispose);
        final acc = demoAccount(d, 'MERCHANT');
        final merchantRow = (await userByPhone(tester, d, acc['phone']!))!;
        final app = await coldStartAndLogin(tester, d, acc);
        expect(app.me!.id, merchantRow['id']);

        // أغلق التطبيق وافتحه: AppState جديد + bootstrap الحقيقي على نفس القاعدة والتفضيلات
        final app2 = await restartDevice(tester, d);
        await dismissPinOffer(tester);
        expect(app2.me, isNotNull);
        expect(app2.me!.id, merchantRow['id']);
        expect(app2.availablePortals, contains('merchant'));
        expect(app2.activePortal, 'merchant');
        expect(find.byType(Shell), findsOneWidget);
        expect(find.byType(MerchantPortal), findsOneWidget);
        expect(find.byType(LoginScreen, skipOffstage: false), findsNothing);
        expect(app2.serverOnline, isFalse);
        await recordScreen(
          tester,
          'A09 session-restored',
          shotName: 'auth_session_restored',
        );

        // خروج ثم إعادة تشغيل: لا استعادة
        await tapText(tester, 'الإعدادات');
        expect(await revealPageText(tester, 'تسجيل الخروج'), isTrue);
        await tapText(tester, 'تسجيل الخروج');
        await settle(tester);
        await tapAt(tester, elevatedButton('تسجيل الخروج'));
        await settle(tester);
        await settle(tester);
        final app3 = await restartDevice(tester, d);
        expect(app3.me, isNull);
        expect(find.byType(LoginScreen), findsOneWidget);
        await finish(tester, restore);
      }),
    );
  });

  group('قفل التطبيق', () {
    testWidgets(
      'A10 قفل البصمة: فشل ثم نجاح ثم «تسجيل الدخول بحساب آخر»',
      (tester) => auditBody(() async {
        final restore = installErrorRecorder();
        var fingerprintOk = false;
        mockBiometrics(authenticateResult: () => fingerprintOk);
        addTearDown(unmockBiometrics);
        final d = (await tester.runAsync(
          () => bootDevice(id: 'auth10', role: 'CLIENT'),
        ))!;
        addTearDown(d.dispose);
        final acc = demoAccount(d, 'MERCHANT');
        final merchantRow = (await userByPhone(tester, d, acc['phone']!))!;

        // المستخدم فعّل «الدخول بالبصمة» ثم أعاد فتح التطبيق
        final app = await restartDevice(
          tester,
          d,
          prefs: {
            ApiConfig.sessionUserIdKey: merchantRow['id'] as int,
            kBiometricEnabledKey: true,
            'a2z.pay_pin_offered_for_${acc['phone']}': true,
          },
        );
        await settle(tester);
        expect(app.me, isNotNull);
        expect(app.lockPending, isTrue);
        expect(find.byType(AppLockScreen), findsOneWidget);
        expect(
          find.byType(Shell, skipOffstage: false),
          findsNothing,
          reason: 'لا يجوز عرض البوابة خلف القفل',
        );
        await recordScreen(
          tester,
          'A10 lock-screen',
          shotName: 'auth_app_lock',
        );

        // بصمة خاطئة: يبقى القفل مع رسالة
        await tapAt(tester, find.byIcon(Icons.fingerprint_rounded));
        await settle(tester);
        expect(app.lockPending, isTrue);
        expect(find.byType(AppLockScreen), findsOneWidget);
        expect(onScreen(tester, 'لم يتم التعرف على البصمة'), isTrue);
        await recordScreen(
          tester,
          'A10 lock-failed',
          shotName: 'auth_app_lock_failed',
        );

        // بصمة صحيحة: يفتح القفل وتظهر بوابة التاجر
        fingerprintOk = true;
        await tapAt(tester, find.byIcon(Icons.fingerprint_rounded));
        await settle(tester);
        await settle(tester);
        expect(app.lockPending, isFalse);
        expect(find.byType(AppLockScreen, skipOffstage: false), findsNothing);
        expect(find.byType(Shell), findsOneWidget);
        expect(find.byType(MerchantPortal), findsOneWidget);
        expect(app.me!.id, merchantRow['id']);
        await recordScreen(
          tester,
          'A10 unlocked',
          shotName: 'auth_app_lock_unlocked',
        );

        // إعادة تشغيل أخرى: قفل ← «تسجيل الدخول بحساب آخر» ← تأكيد ← شاشة الدخول
        fingerprintOk = false;
        final app2 = await restartDevice(
          tester,
          d,
          prefs: {
            ApiConfig.sessionUserIdKey: merchantRow['id'] as int,
            kBiometricEnabledKey: true,
            'a2z.pay_pin_offered_for_${acc['phone']}': true,
          },
        );
        await settle(tester);
        expect(find.byType(AppLockScreen), findsOneWidget);
        await tapText(tester, 'تسجيل الدخول بحساب آخر');
        await settle(tester);
        expect(onScreen(tester, 'سيتم إنهاء الجلسة المحفوظة'), isTrue);
        await recordScreen(
          tester,
          'A10 lock-logout-confirm',
          shotName: 'auth_app_lock_logout_confirm',
        );
        await tapText(tester, 'خروج ومتابعة');
        await settle(tester);
        await settle(tester);
        expect(app2.me, isNull);
        expect(app2.lockPending, isFalse);
        expect(find.byType(LoginScreen), findsOneWidget);
        final prefs = await prefsNow(tester);
        expect(prefs.containsKey(ApiConfig.sessionUserIdKey), isFalse);
        expect(prefs.containsKey(kRememberedTokenKey), isFalse);
        // إعادة التشغيل: شاشة الدخول لا القفل
        final app3 = await restartDevice(tester, d);
        expect(app3.me, isNull);
        expect(find.byType(LoginScreen), findsOneWidget);
        await finish(tester, restore);
      }),
    );
  });

  group('التسجيل ورمز التحقق', () {
    testWidgets(
      'A11 تحقق حقول التسجيل: اسم فارغ / رقم قصير / كلمة قصيرة / رقم مكرر',
      (tester) => auditBody(() async {
        final restore = installErrorRecorder();
        final d = (await tester.runAsync(
          () => bootDevice(id: 'auth11', role: 'CLIENT'),
        ))!;
        addTearDown(d.dispose);
        final acc = demoAccount(d, 'CLIENT');
        final usersBefore = await q(tester, () => d.tableText('users'));
        final app = await coldStart(tester, d);
        await tapText(tester, 'حساب جديد');

        // اسم فارغ
        await enterText(tester, fieldByLabel('رقم الهاتف'), '770999501');
        await enterText(tester, fieldByLabel('كلمة المرور'), 'Pass#12345');
        await tapAt(tester, filledButton('إنشاء الحساب'));
        expect(onScreen(tester, 'يرجى إدخال الاسم الكامل'), isTrue);
        // رقم قصير
        await enterText(
          tester,
          fieldByLabel('الاسم الكامل'),
          'عميل اختبار التدقيق',
        );
        await enterText(tester, fieldByLabel('رقم الهاتف'), '77');
        await tapAt(tester, filledButton('إنشاء الحساب'));
        expect(onScreen(tester, 'يرجى إدخال رقم هاتف صالح'), isTrue);
        // كلمة مرور قصيرة
        await enterText(tester, fieldByLabel('رقم الهاتف'), '770999501');
        await enterText(tester, fieldByLabel('كلمة المرور'), '123');
        await tapAt(tester, filledButton('إنشاء الحساب'));
        expect(
          onScreen(tester, 'كلمة المرور يجب أن تكون 6 أحرف على الأقل'),
          isTrue,
        );
        // رقم مسجل مسبقاً (المحرك المحلي)
        await enterText(tester, fieldByLabel('رقم الهاتف'), acc['phone']!);
        await enterText(tester, fieldByLabel('كلمة المرور'), 'Pass#12345');
        await tapAt(tester, filledButton('إنشاء الحساب'), settleMillis: 1500);
        await settle(tester);
        expect(onScreen(tester, 'الرقم مسجل مسبقاً'), isTrue);
        await recordScreen(
          tester,
          'A11 register-validation',
          shotName: 'auth_register_validation',
        );

        expect(app.me, isNull);
        expect(find.byType(LoginScreen), findsOneWidget);
        expect(
          await q(tester, () => d.tableText('users')),
          equals(usersBefore),
          reason: 'لا يُنشأ أي مستخدم عند فشل التحقق',
        );
        final prefs = await prefsNow(tester);
        expect(prefs.containsKey(ApiConfig.sessionUserIdKey), isFalse);
        await finish(tester, restore);
      }),
    );

    testWidgets(
      'A12 تسجيل بلا خادم: رمز خاطئ مرفوض ثم الرمز الصحيح يفتح الجلسة',
      (tester) => auditBody(() async {
        final restore = installErrorRecorder();
        final d = (await tester.runAsync(
          () => bootDevice(id: 'auth12', role: 'CLIENT'),
        ))!;
        addTearDown(d.dispose);
        final phone = '770999601';
        final pass = 'Client#2026';
        final app = await coldStart(tester, d);
        await tapText(tester, 'حساب جديد');
        // دولة الإقامة: السعودية
        await pickCountry(tester, 'SA');
        await enterText(
          tester,
          fieldByLabel('الاسم الكامل'),
          'عميل التدقيق السعودي',
        );
        await enterText(tester, fieldByLabel('رقم الهاتف'), phone);
        await enterText(tester, fieldByLabel('كلمة المرور'), pass);
        await tapAt(tester, filledButton('إنشاء الحساب'), settleMillis: 1500);
        await settle(tester);

        // وضع رمز التحقق + صف المستخدم محفوظ (دور عميل، غير موثق، دولة SA) + رمز محفوظ لمدة 10 دقائق
        expect(fieldByHint('••••••'), findsOneWidget);
        expect(filledButton('تحقق وادخل'), findsOneWidget);
        final row = await userByPhone(tester, d, phone);
        expect(row, isNotNull);
        expect(row!['role'], 'CLIENT');
        expect(row['status'], 'ACTIVE');
        expect(row['kyc'], 'UNVERIFIED');
        expect(row['country'], 'SA');
        // v16.19: الحساب منشأ لكن غير موثَّق الرقم — لا يجتاز الدخول قبل الرمز
        expect(
          row['phoneVerified'],
          0,
          reason: 'الحساب المحلي الجديد يبدأ غير موثَّق الرقم',
        );
        expect(row['name'], 'عميل التدقيق السعودي');
        expect(await otpRows(tester, d, phone), 1);
        final code = await otpCode(tester, d, phone);
        expect(code, hasLength(6));
        await recordScreen(
          tester,
          'A12 register-otp',
          shotName: 'auth_register_otp',
        );
        // الرسالة تصف ما حدث فعلاً: لا رسالة SMS أُرسلت (بلا خادم) — الرمز معروض
        // على الشاشة نفسها ويُوصف الوضع بأنه محلي
        expect(
          onScreen(tester, 'أرسلنا'),
          isFalse,
          reason:
              'بلا خادم لا تُرسل أي رسالة SMS؛ يجب ألا يُقال للمستخدم إنه أُرسلت',
        );
        expect(
          onScreen(tester, 'لم نرسل رسالة إلى $phone'),
          isTrue,
          reason: 'يُقال صراحة إن الرسالة لم تُرسل',
        );
        expect(
          onScreen(
            tester,
            'الوضع المحلي (بلا اتصال بالخادم): رمز التحقق هو $code',
          ),
          isTrue,
          reason: 'الرمز المعروض محلياً يُوصف بأنه وضع محلي لا «وضع تطوير»',
        );
        expect(app.me, isNull, reason: 'لا جلسة قبل التحقق من الرمز');
        final prefsMid = await prefsNow(tester);
        expect(prefsMid.containsKey(ApiConfig.sessionUserIdKey), isFalse);

        // رمز أقصر من 6 أرقام: تحقق محلي
        await enterText(tester, fieldByHint('••••••'), '123');
        await tapAt(tester, filledButton('تحقق وادخل'));
        expect(
          onScreen(tester, 'يرجى إدخال رمز التحقق المكون من 6 أرقام'),
          isTrue,
        );
        // رمز خاطئ: رفض وبقاء الرمز الصحيح صالحاً
        final wrong = code == '000000' ? '000001' : '000000';
        await enterText(tester, fieldByHint('••••••'), wrong);
        await tapAt(tester, filledButton('تحقق وادخل'), settleMillis: 1500);
        await settle(tester);
        expect(app.me, isNull);
        expect(onScreen(tester, 'رمز التحقق غير صحيح'), isTrue);
        expect(
          await otpRows(tester, d, phone),
          1,
          reason: 'محاولة خاطئة لا تحذف الرمز',
        );
        await recordScreen(
          tester,
          'A12 otp-wrong',
          shotName: 'auth_register_otp_wrong',
        );

        // الرمز الصحيح: جلسة + حذف الرمز (استخدام واحد)
        await enterText(tester, fieldByHint('••••••'), code!);
        await tapAt(tester, filledButton('تحقق وادخل'), settleMillis: 1600);
        await settle(tester);
        await dismissPinOffer(tester);
        expect(app.me, isNotNull);
        expect(app.me!.id, row['id']);
        expect(app.me!.phone, phone);
        expect(find.byType(Shell), findsOneWidget);
        expect(app.availablePortals, ['client']);
        expect(
          await otpRows(tester, d, phone),
          0,
          reason: 'الرمز يُحذف بعد الاستخدام الناجح',
        );
        expect(
          (await userByPhone(tester, d, phone))!['phoneVerified'],
          1,
          reason: 'إدخال الرمز الصحيح يوثّق الرقم',
        );
        final prefs = await prefsNow(tester);
        expect(prefs[ApiConfig.sessionUserIdKey], row['id']);
        expect(prefs.containsKey(ApiConfig.tokenKey), isFalse);
        await recordScreen(
          tester,
          'A12 otp-ok',
          shotName: 'auth_register_otp_ok',
        );

        // الرمز المستخدم لا يُقبل مرة أخرى (استخدام واحد)
        final again = await q(tester, () => app.verifyOtp(phone, code));
        expect(again.ok, isFalse, reason: 'الرمز المستخدم لا يُقبل مرة أخرى');
        // إعدادات العميل من الرئيسية: المدخل زر أيقونة في الرأس تلميحه
        // «الإعدادات» ولا نص «الإعدادات» على الشاشة قبل فتحها — البحث عن نص
        // كان يعيد false لغياب النص لا لغياب المدخل (خطأ في حَكَم الاختبار)
        expect(find.byTooltip('الإعدادات'), findsWidgets);
        final before = callFailures.length;
        await tapAt(
          tester,
          find.byTooltip('الإعدادات').first,
          settleMillis: 1200,
        );
        if (callFailures.length > before) {
          throw StateError(
            'فشلت الضغطة على زر الإعدادات: ${callFailures.last}',
          );
        }
        expect(find.byType(stg.CustomerSettingsView), findsOneWidget);
        expect(
          visibleText(tester),
          contains(row['name'] as String),
          reason: 'الإعدادات تعرض اسم الحساب الجديد',
        );
        await recordScreen(
          tester,
          'A12 client-settings',
          shotName: 'auth_client_settings',
        );
        await tapAt(tester, find.text('الأجهزة الموثوقة').last);
        expect(
          find.byType(dev.CustomerDevicesPage),
          findsOneWidget,
          reason: 'مدخل الأمان يفتح شاشة الأجهزة الموثوقة',
        );
        await tapAt(tester, find.byTooltip('رجوع').last);
        expect(find.byType(stg.CustomerSettingsView), findsOneWidget);

        await tapAt(tester, find.text('الملف الشخصي').last);
        expect(find.byType(acct.CustomerProfileScreen), findsOneWidget);
        await tapAt(tester, find.byTooltip('رجوع').last);

        await tapAt(tester, find.text('الخصوصية والحساب').last);
        expect(find.byType(prv.CustomerPrivacyAccountPage), findsOneWidget);
        await tapAt(tester, find.byTooltip('رجوع').last);

        await tapAt(tester, find.text('الدعم والمساعدة').last);
        expect(find.byType(sup.CustomerSupportView), findsOneWidget);
        await tapAt(tester, find.byTooltip('رجوع').last);

        await tapAt(tester, find.text('عن التطبيق').last);
        expect(find.byType(sup.CustomerAboutView), findsOneWidget);
        await tapAt(tester, find.byTooltip('رجوع').last);

        await tapAt(tester, find.text('اللغة').last);
        expect(find.text('لغة التطبيق'), findsOneWidget);
        expect(find.text('العربية'), findsOneWidget);
        expect(find.text('English'), findsOneWidget);
        await tapAt(tester, find.text('إغلاق').last);

        await tapAt(tester, find.text('الوضع الليلي').last);
        expect(find.text('مفعّل — ليل ملكي فاخر'), findsOneWidget);
        await tapAt(tester, find.text('الوضع الليلي').last);
        expect(find.text('غير مفعّل — النهاري الرسمي'), findsOneWidget);

        await tapAt(tester, find.text('اسم العرض').last);
        expect(find.text('حفظ اسم العرض'), findsOneWidget);
        final firstNamePart = tester.widget<FilterChip>(
          find.byType(FilterChip).first,
        );
        expect(firstNamePart.selected, isTrue);
        await tapAt(tester, find.byType(FilterChip).first);
        expect(
          tester.widget<FilterChip>(find.byType(FilterChip).first).selected,
          isFalse,
        );
        await tapAt(tester, filledButton('حفظ اسم العرض'));
        expect(find.text('حفظ اسم العرض'), findsNothing);
        expect(app.me!.displayName, 'التدقيق السعودي');
        expect(
          (await userByPhone(tester, d, phone))!['displayName'],
          'التدقيق السعودي',
        );

        await tapAt(tester, find.text('العملات الرئيسية').last);
        expect(find.byType(cur.CurrencyHubPage), findsOneWidget);
        await tapAt(tester, find.byTooltip('رجوع').last);

        await tapAt(tester, find.text('توثيق الهوية').last);
        expect(find.byType(acct.CustomerKycScreen), findsOneWidget);
        await tapAt(tester, find.byTooltip('رجوع').last);

        await tapAt(tester, find.text('الحساب التجاري — انضم بنشاطك').last);
        expect(find.byType(JoinFlowSheet), findsOneWidget);
        await back(tester);
        expect(find.byType(JoinFlowSheet), findsNothing);

        await tapAt(tester, find.text('عناويني').last);
        expect(find.byType(life.SavedAddressesPage), findsOneWidget);
        await tapAt(tester, find.byTooltip('رجوع').last);

        await tapAt(tester, find.text('الإشعارات').last);
        expect(find.byType(noti.NotificationsScreen), findsOneWidget);
        await tapAt(tester, find.byTooltip('رجوع').last);

        await tapAt(tester, find.text('الأمان ورمز الدفع').last);
        expect(find.byType(sec.A2ZSecurityCenter), findsOneWidget);
        await tapAt(tester, find.byTooltip('رجوع').last);
        await finish(tester, restore);
      }),
    );

    testWidgets(
      'A13 رمز التحقق في وضع «أدخل رمز التحقق» يرفض ما ليس 6 أرقام و«رجوع وتغيير الرقم» يعيد نموذج الدخول',
      (tester) => auditBody(() async {
        final restore = installErrorRecorder();
        final d = (await tester.runAsync(
          () => bootDevice(id: 'auth13', role: 'CLIENT'),
        ))!;
        addTearDown(d.dispose);
        final app = await coldStart(tester, d);
        await tapText(tester, 'حساب جديد');
        await enterText(tester, fieldByLabel('الاسم الكامل'), 'عميل رجوع رقم');
        await enterText(tester, fieldByLabel('رقم الهاتف'), '770999701');
        await enterText(tester, fieldByLabel('كلمة المرور'), 'Client#2026');
        await tapAt(tester, filledButton('إنشاء الحساب'), settleMillis: 1500);
        await settle(tester);
        expect(await otpRows(tester, d, '770999701'), 1);
        final pid = (await userByPhone(tester, d, '770999701'))!['id'] as int;
        expect(
          await d.count('pockets', where: 'userId = ?', whereArgs: [pid]),
          3,
        );

        await enterText(tester, fieldByHint('••••••'), 'abc');
        await tapAt(tester, filledButton('تحقق وادخل'));
        expect(
          onScreen(tester, 'يرجى إدخال رمز التحقق المكون من 6 أرقام'),
          isTrue,
        );
        expect(app.me, isNull);

        await tapText(tester, 'رجوع وتغيير الرقم');
        // يعيد نموذج الدخول (لا نموذج التسجيل): حقلا الهاتف وكلمة المرور
        // ظاهران، وحقول التسجيل ورمز التحقق غير ظاهرة
        expect(filledButton('تسجيل الدخول'), findsOneWidget);
        expect(fieldByLabel('رقم الهاتف'), findsOneWidget);
        expect(fieldByLabel('الاسم الكامل'), findsNothing);
        expect(fieldByHint('••••••'), findsNothing);
        // v16.19: الرجوع لتغيير الرقم يلغي التسجيل المعلَّق — لا يبقى على الجهاز
        // حساب على رقم كُتب خطأً: لا مستخدم ولا جيوب ولا رمز ولا إشعار ترحيب
        expect(
          await userByPhone(tester, d, '770999701'),
          isNull,
          reason: 'الحساب المعلَّق أُلغي',
        );
        expect(await otpRows(tester, d, '770999701'), 0);
        expect(
          await d.count('pockets', where: 'userId = ?', whereArgs: [pid]),
          0,
        );
        expect(
          await d.count('notifications', where: 'userId = ?', whereArgs: [pid]),
          0,
        );
        expect(
          onScreen(
            tester,
            'أُلغي التسجيل المعلَّق للرقم 770999701 — أدخل الرقم الصحيح',
          ),
          isTrue,
        );
        // الرقم صار متاحاً للتسجيل من جديد بالاسم الصحيح
        final retry = await q(
          tester,
          () => app.register(
            phone: '770999701',
            password: 'Client#2026',
            fullName: 'عميل الرقم الصحيح',
            countryCode: 'YE',
          ),
        );
        expect(
          retry.ok,
          isTrue,
          reason: 'الرقم المُلغى يمكن التسجيل به من جديد',
        );
        expect(
          (await userByPhone(tester, d, '770999701'))!['name'],
          'عميل الرقم الصحيح',
        );
        await recordScreen(
          tester,
          'A13 otp-back',
          shotName: 'auth_register_otp_back',
        );
        await finish(tester, restore);
      }),
    );

    testWidgets(
      'A14 بادئة الهاتف تتبع دولة الإقامة المختارة',
      (tester) => auditBody(() async {
        final restore = installErrorRecorder();
        final d = (await tester.runAsync(
          () => bootDevice(id: 'auth14', role: 'CLIENT'),
        ))!;
        addTearDown(d.dispose);
        await coldStart(tester, d);
        await tapText(tester, 'حساب جديد');
        String prefix() =>
            tester
                .widget<TextField>(fieldByLabel('رقم الهاتف'))
                .decoration!
                .prefixText ??
            '';
        expect(
          prefix(),
          contains('+967'),
          reason: 'اليمن هي الدولة الافتراضية',
        );
        for (final c in Countries.all.where((c) => c != 'YE')) {
          await pickCountry(tester, c);
          await recordScreen(
            tester,
            'A14 prefix-$c',
            shotName: 'auth_register_prefix_$c',
          );
          expect(prefix(), contains(kDialCodes[c]!), reason: 'بادئة $c');
        }
        await finish(tester, restore);
      }),
    );

    testWidgets(
      'A15 الحساب المحلي لا يدخل بكلمة المرور قبل الرمز: الرمز يُعاد إصداره وبعد التحقق يدخل',
      (tester) => auditBody(() async {
        final restore = installErrorRecorder();
        final d = (await tester.runAsync(
          () => bootDevice(id: 'auth15', role: 'CLIENT'),
        ))!;
        addTearDown(d.dispose);
        final phone = '770999801';
        final pass = 'Client#2026';
        final app = await coldStart(tester, d);
        await tapText(tester, 'حساب جديد');
        await enterText(tester, fieldByLabel('الاسم الكامل'), 'عميل بلا تحقق');
        await enterText(tester, fieldByLabel('رقم الهاتف'), phone);
        await enterText(tester, fieldByLabel('كلمة المرور'), pass);
        await tapAt(tester, filledButton('إنشاء الحساب'), settleMillis: 1500);
        await settle(tester);
        expect(await otpRows(tester, d, phone), 1);
        final row = (await userByPhone(tester, d, phone))!;
        expect(row['phoneVerified'], 0);
        expect(app.me, isNull);

        // أُغلق التطبيق قبل إدخال الرمز (بلا «رجوع»): الحساب المعلَّق يبقى في
        // القاعدة. ثم فُتح التطبيق ودُخل بكلمة المرور الصحيحة
        final app2 = await restartDevice(tester, d);
        expect(app2.me, isNull);
        await typeCredentialsAndSubmit(tester, {
          'phone': phone,
          'role': 'CLIENT',
        }, password: pass);
        await settle(tester);
        await recordScreen(
          tester,
          'A15 login-before-otp',
          shotName: 'auth_login_before_otp',
        );
        // v16.19: لا جلسة قبل توثيق الرقم — الشاشة تنتقل إلى إدخال الرمز
        // وتعرض رمزاً أُعيد إصداره (كان الحساب يدخل بكلمة المرور قبل الرمز)
        expect(
          app2.me,
          isNull,
          reason: 'كلمة المرور وحدها لا تفتح جلسة قبل توثيق الرقم',
        );
        expect(
          fieldByHint('••••••'),
          findsOneWidget,
          reason: 'الشاشة تنتقل إلى إدخال الرمز',
        );
        final prefsMid = await prefsNow(tester);
        expect(prefsMid.containsKey(ApiConfig.sessionUserIdKey), isFalse);
        final code2 = await otpCode(tester, d, phone);
        expect(code2, hasLength(6));
        expect(
          onScreen(
            tester,
            'الوضع المحلي (بلا اتصال بالخادم): رمز التحقق هو $code2',
          ),
          isTrue,
          reason: 'الرمز المعاد إصداره معروض على الشاشة',
        );
        expect((await userByPhone(tester, d, phone))!['phoneVerified'], 0);
        expect(await otpRows(tester, d, phone), 1);

        // الرمز المعروض يفتح الجلسة ويوثّق الرقم
        await enterText(tester, fieldByHint('••••••'), code2!);
        await tapAt(tester, filledButton('تحقق وادخل'), settleMillis: 1600);
        await settle(tester);
        await dismissPinOffer(tester);
        expect(app2.me, isNotNull);
        expect(app2.me!.id, row['id']);
        expect(find.byType(Shell), findsOneWidget);
        expect((await userByPhone(tester, d, phone))!['phoneVerified'], 1);
        // بعد التوثيق يدخل بكلمة المرور بلا رمز (كما الحسابات القائمة)
        final again = await q(tester, () => app2.login(phone, pass));
        expect(
          again.ok,
          isTrue,
          reason: 'بعد توثيق الرقم الدخول بكلمة المرور يعمل',
        );
        expect(again.data['needsOtp'], isNull);
        await recordScreen(
          tester,
          'A15 after-verify',
          shotName: 'auth_after_verify',
        );
        await finish(tester, restore);
      }),
    );

    testWidgets(
      'A16 ترقية قاعدة قديمة ورمز منتهٍ وإلغاء محظور: الحساب القائم موثَّق، والرمز المنتهي لا يوثّق، ولا يُحذف حساب فيه رصيد',
      (tester) => auditBody(() async {
        final restore = installErrorRecorder();
        final d = (await tester.runAsync(
          () => bootDevice(id: 'auth16', role: 'CLIENT'),
        ))!;
        addTearDown(d.dispose);
        final app = await coldStart(tester, d);

        // (1) قاعدة من إصدار أقدم: جدول users بلا عمود التوثيق وفيه حساب قائم.
        // فتح التطبيق (الترحيل الآمن) يضيف العمود ويُعدّ الحساب القائم موثَّقاً —
        // فلا يُغلق أي حساب كان يعمل قبل هذه الترقية. والفتح الثاني لا يفشل
        final old = (await tester.runAsync(() async {
          final odb = await databaseFactoryFfi.openDatabase(
            inMemoryDatabasePath,
            options: OpenDatabaseOptions(singleInstance: false),
          );
          await odb.execute('''CREATE TABLE users (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          username TEXT UNIQUE NOT NULL,
          phone TEXT UNIQUE NOT NULL,
          password TEXT NOT NULL,
          name TEXT NOT NULL,
          role TEXT NOT NULL,
          status TEXT NOT NULL DEFAULT 'ACTIVE',
          kyc TEXT NOT NULL DEFAULT 'UNVERIFIED',
          country TEXT NOT NULL DEFAULT 'YE',
          avatar TEXT NOT NULL DEFAULT '👤',
          createdAt TEXT NOT NULL
        )''');
          await odb.insert('users', {
            'username': 'old1',
            'phone': '771000001',
            'password': hashPassword('Old#Pass1'),
            'name': 'حساب قديم',
            'role': 'CLIENT',
            'avatar': '👤',
            'createdAt': DateTime.now().toIso8601String(),
          });
          await Db.runSafeMigrationsForTest(odb);
          await Db.runSafeMigrationsForTest(odb);
          final cols = (await odb.rawQuery(
            'PRAGMA table_info(users)',
          )).map((c) => c['name'] as String).toList();
          final row = (await odb.query(
            'users',
            where: 'phone = ?',
            whereArgs: ['771000001'],
          )).single;
          await odb.insert('users', {
            'username': 'old2',
            'phone': '771000002',
            'password': hashPassword('Old#Pass1'),
            'name': 'حساب أُنشئ بلا العمود',
            'role': 'CLIENT',
            'avatar': '👤',
            'createdAt': DateTime.now().toIso8601String(),
          });
          final inserted = (await odb.query(
            'users',
            where: 'phone = ?',
            whereArgs: ['771000002'],
          )).single;
          final loginOk = (await odb.query(
            'users',
            where: 'phone = ? AND password = ?',
            whereArgs: ['771000001', hashPassword('Old#Pass1')],
          )).isNotEmpty;
          await odb.close();
          return {
            'cols': cols,
            'verified': row['phoneVerified'],
            'name': row['name'],
            'inserted': inserted['phoneVerified'],
            'loginOk': loginOk,
          };
        }))!;
        expect(old['cols'], contains('phoneVerified'));
        expect(
          old['verified'],
          1,
          reason: 'الحساب القائم يُعد موثَّقاً بعد الترقية',
        );
        expect(old['name'], 'حساب قديم');
        expect(old['inserted'], 1, reason: 'القيمة الافتراضية للعمود 1');
        expect(old['loginOk'], isTrue, reason: 'بيانات الحساب القائم لم تتغير');
        await recordScreen(tester, 'A16 upgrade', shotName: 'auth_db_upgrade');

        // (2) رمز منتهي الصلاحية لا يوثّق الرقم؛ والدخول بكلمة المرور يصدر رمزاً
        // جديداً صالحاً (المستخدم انتظر أكثر من 10 دقائق قبل إدخال الرمز)
        final phone = '770999901';
        final pass = 'Client#2026';
        await tapText(tester, 'حساب جديد');
        await enterText(tester, fieldByLabel('الاسم الكامل'), 'عميل رمز منتهٍ');
        await enterText(tester, fieldByLabel('رقم الهاتف'), phone);
        await enterText(tester, fieldByLabel('كلمة المرور'), pass);
        await tapAt(tester, filledButton('إنشاء الحساب'), settleMillis: 1500);
        await settle(tester);
        final stale = await otpCode(tester, d, phone);
        await q(
          tester,
          () => d.raw('UPDATE settings SET value = ? WHERE key = ?', [
            '$stale|2000-01-01T00:00:00.000',
            'otp_$phone',
          ]),
        );
        await enterText(tester, fieldByHint('••••••'), stale!);
        await tapAt(tester, filledButton('تحقق وادخل'), settleMillis: 1500);
        await settle(tester);
        expect(app.me, isNull, reason: 'الرمز المنتهي لا يفتح جلسة');
        expect(onScreen(tester, 'انتهت صلاحية الرمز'), isTrue);
        expect(
          (await userByPhone(tester, d, phone))!['phoneVerified'],
          0,
          reason: 'الرمز المنتهي لا يوثّق الرقم',
        );
        final r = await q(tester, () => app.login(phone, pass));
        expect(r.ok, isTrue);
        expect(
          r.data['needsOtp'],
          isTrue,
          reason: 'الدخول بكلمة المرور لا يفتح جلسة بل يطلب الرمز',
        );
        expect(app.me, isNull);
        final fresh = r.data['devCode'] as String;
        expect(fresh, hasLength(6));
        expect(
          await otpCode(tester, d, phone),
          fresh,
          reason: 'الرمز الجديد محفوظ للتحقق',
        );
        final v = await q(tester, () => app.verifyOtp(phone, fresh));
        expect(v.ok, isTrue, reason: 'الرمز الجديد يعمل');
        expect(app.me, isNotNull);
        expect((await userByPhone(tester, d, phone))!['phoneVerified'], 1);
        // الجلسة فُتحت من الواجهة: يُصرَّف ما تتركه من مؤقتات (عرض رمز الدخول
        // السريع ومؤقت البوابة) حتى لا يبقى مؤقت معلّق يُسقط الاختبار
        await settle(tester);
        await dismissPinOffer(tester);

        // (3) الإلغاء محظور: حساب موثَّق لا يُحذف، وحساب غير موثَّق فيه رصيد لا
        // يُحذف ولا يُمس رصيده
        final demo = demoAccount(d, 'CLIENT');
        final demoRow = (await userByPhone(tester, d, demo['phone']!))!;
        final guard1 = await q(
          tester,
          () => app.abandonLocalRegistration(demo['phone']!),
        );
        expect(guard1.ok, isFalse, reason: 'الحساب الموثَّق لا يُلغى');
        expect(await userByPhone(tester, d, demo['phone']!), isNotNull);
        expect(
          await d.count(
            'pockets',
            where: 'userId = ?',
            whereArgs: [demoRow['id']],
          ),
          greaterThan(0),
        );
        final phone2 = '770999902';
        final reg = await q(
          tester,
          () => app.register(
            phone: phone2,
            password: pass,
            fullName: 'عميل برصيد',
            countryCode: 'YE',
          ),
        );
        expect(reg.ok, isTrue);
        final uid2 = (await userByPhone(tester, d, phone2))!['id'] as int;
        await q(
          tester,
          () => d.raw('UPDATE pockets SET balance = 500 WHERE userId = ?', [
            uid2,
          ]),
        );
        final guard2 = await q(
          tester,
          () => app.abandonLocalRegistration(phone2),
        );
        expect(guard2.ok, isFalse, reason: 'حساب فيه رصيد لا يُلغى');
        expect(await userByPhone(tester, d, phone2), isNotNull);
        expect(
          await d.count(
            'pockets',
            where: 'userId = ? AND balance = 500',
            whereArgs: [uid2],
          ),
          3,
        );
        await finish(tester, restore);
      }),
    );
  });
}

/// رموز الاتصال الدولية المعروفة للدول المعروضة في نموذج التسجيل
const Map<String, String> kDialCodes = {
  'YE': '+967',
  'SA': '+966',
  'AE': '+971',
  'EG': '+20',
  'US': '+1',
};
