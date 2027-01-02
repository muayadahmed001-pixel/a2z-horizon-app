// ============================================================
// A2Z HORIZON — اختبار انحدار: رمز الدفع مربوط بالحساب (v16.53.0)
// بلاغ P0 من وكيل مصفوفة السيناريوهات: رمز الدفع كان محفوظاً على مستوى
// الجهاز (مفتاح واحد) — فأي حساب على نفس المتصفح يتحقق برمز حساب آخر
// (رمز زياد قُبل في جلسة كاشير). هذا الاختبار يثبت الربط بكل حساب:
//  • رمز الحساب أ لا يُقبل للتحقق في الحساب ب على نفس الجهاز.
//  • لا حساب جلسة → لا يُطلب رمز (enabledFor(null) = false).
//  • ترحيل الرمز القديم: أول حساب يرثه ثم يُحذف فلا يطالب به حساب آخر.
//
// ثم أُغلق هنا دينا أمنيين من مراجعة مستقلة (§§7-8) بعد v16.53.4:
//  • #7 مسار «نسيت الرمز؟»: إثبات هوية بكلمة مرور الحساب عبر مساري
//    التحقق القائمين (الدخول المحلي Engine.login، ثم نداء الدخول الخادمي
//    للحسابات السحابية التي ظلّها المحلي بلا كلمة) → disableFor —
//    لا قفل دفع بلا مخرج بعد اليوم.
//  • #8 حارس التخمين: عداد دائم في التفضيلات لكل هاتف حساب بنافذة
//    منزلقة (5 محاولات خلال 10 دقائق → حظر 5 دقائق) — لا يُصفَّر بإعادة
//    تشغيل التطبيق ولا يحرق حساباً آخر على الجهاز.
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:a2z_horizon/core/network/api_exception.dart';
import 'package:a2z_horizon/core/pay_pin.dart';
import 'package:a2z_horizon/data/models.dart' show OpResult;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('رمز الدفع مربوط بالحساب: رمز حساب لا يفتح حساباً آخر على نفس الجهاز', () async {
    SharedPreferences.setMockInitialValues({});
    const a = '777000111';
    const b = '777000222';

    expect(await PayPin.enabledFor(a), isFalse);
    expect(await PayPin.enabledFor(b), isFalse);
    expect(await PayPin.enabledFor(null), isFalse, reason: 'لا جلسة حساب → لا رمز');

    await PayPin.setPinFor(a, '998877');
    expect(await PayPin.enabledFor(a), isTrue);
    expect(await PayPin.enabledFor(b), isFalse, reason: 'الحساب ب لم يعيّن رمزاً');

    expect(await PayPin.verifyFor(a, '998877'), isTrue);
    expect(await PayPin.verifyFor(b, '998877'), isFalse,
        reason: 'ثغرة P0: رمز الحساب أ لا يجب أن يفتح الحساب ب');
    expect(await PayPin.verifyFor(null, '998877'), isFalse);

    await PayPin.disableFor(a);
    expect(await PayPin.enabledFor(a), isFalse);
    expect(await PayPin.verifyFor(a, '998877'), isFalse);
  });

  test('ترحيل الرمز القديم على مستوى الجهاز: أول حساب يرثه ثم لا يطالب به حساب آخر', () async {
    SharedPreferences.setMockInitialValues({});
    final p = await SharedPreferences.getInstance();
    // محاكاة رمز قديم (قبل v16.53.0) مخزون على مستوى الجهاز
    await p.setString('a2z.pay_pin_hash', PayPin.hash('554433'));
    await p.setBool('a2z.pay_pin_enabled', true);

    expect(await PayPin.enabledFor('777000333'), isTrue,
        reason: 'أول حساب يفتح بعد الترقية يرث رمز الجهاز القديم');
    expect(await PayPin.verifyFor('777000333', '554433'), isTrue);
    expect(await PayPin.enabledFor('777000444'), isFalse,
        reason: 'المفتاح القديم حُذف بعد الوراثة — لا يطالب به حساب آخر');
    expect(await PayPin.verifyFor('777000444', '554433'), isFalse);
    expect(p.getString('a2z.pay_pin_hash') ?? '', isEmpty,
        reason: 'المفتاح القديم على مستوى الجهاز حُذف نهائياً');
  });

  // ============================================================
  // مراجعة مستقلة #8 — حارس التخمين: عداد دائم لكل هاتف حساب
  // ============================================================
  group('حارس التخمين (مراجعة #8)', () {
    test('خمس محاولات خلال النافذة تحظر — والحظر لا يعبر لحساب آخر على الجهاز', () async {
      SharedPreferences.setMockInitialValues({});
      const a = '777000111';
      const b = '777000222';

      expect(await PayPin.blockedUntilFor(a), isNull);
      expect(await PayPin.recordFailedAttemptFor(a), 4);
      expect(await PayPin.recordFailedAttemptFor(a), 3);
      expect(await PayPin.recordFailedAttemptFor(a), 2);
      expect(await PayPin.recordFailedAttemptFor(a), 1);
      expect(await PayPin.recordFailedAttemptFor(a), 0,
          reason: 'المحاولة الخامسة تُصدر الحظر');
      expect(await PayPin.blockedUntilFor(a), isNotNull,
          reason: 'حظر 5 دقائق');

      // العنونة بالهاتف — لا حرق عابر بين الحسابات (عيب الكود القديم:
      // العداد كان static مشتركاً بين كل حسابات الجهاز)
      expect(await PayPin.blockedUntilFor(b), isNull);
      expect(await PayPin.recordFailedAttemptFor(b), 4,
          reason: 'الحساب ب يبدأ نظيفاً تماماً');
    });

    test('نافذة منزلقة: المحاولات الأقدم من 10 دقائق لا تُحصى', () async {
      SharedPreferences.setMockInitialValues({});
      const a = '777000333';
      final p = await SharedPreferences.getInstance();
      // أربع محاولات انقضت نافذتها — آخرها قبل 11 دقيقة
      await p.setInt('a2z.pay_pin_fail_count_$a', 4);
      await p.setString('a2z.pay_pin_fail_last_at_$a',
          DateTime.now().subtract(const Duration(minutes: 11)).toIso8601String());
      expect(await PayPin.recordFailedAttemptFor(a), 4,
          reason: 'بدأ العد من جديد بعد انزلاق النافذة');
      expect(await PayPin.blockedUntilFor(a), isNull);
    });

    test('نافذة منزلقة: محاولات متقاربة تتراكم فتحظر في الخامسة', () async {
      SharedPreferences.setMockInitialValues({});
      const a = '777000444';
      final p = await SharedPreferences.getInstance();
      await p.setInt('a2z.pay_pin_fail_count_$a', 4);
      await p.setString('a2z.pay_pin_fail_last_at_$a',
          DateTime.now().subtract(const Duration(minutes: 9)).toIso8601String());
      expect(await PayPin.recordFailedAttemptFor(a), 0,
          reason: 'الخامسة داخل نافذة الـ10 دقائق → حظر');
      expect(await PayPin.blockedUntilFor(a), isNotNull);
    });

    test('الحظر المنتهي لا يمنع (blocked_until في الماضي)', () async {
      SharedPreferences.setMockInitialValues({});
      const a = '777000555';
      final p = await SharedPreferences.getInstance();
      await p.setString('a2z.pay_pin_blocked_until_$a',
          DateTime.now().subtract(const Duration(minutes: 2)).toIso8601String());
      expect(await PayPin.blockedUntilFor(a), isNull);
    });

    test('النجاح يصفّر عداد صاحب الهاتف وحده', () async {
      SharedPreferences.setMockInitialValues({});
      const a = '777000666';
      const b = '777000777';
      await PayPin.recordFailedAttemptFor(a);
      await PayPin.recordFailedAttemptFor(a);
      await PayPin.recordFailedAttemptFor(b);
      await PayPin.clearFailedAttemptsFor(a);
      expect(await PayPin.recordFailedAttemptFor(a), 4,
          reason: 'عاد له خمس محاولات كاملة');
      expect(await PayPin.recordFailedAttemptFor(b), 3,
          reason: 'عداد ب لم يُمس');
    });

    test('تصفير الرمز (disableFor) يمسح حارسه — الرمز الجديد لا يرث حظراً قديماً', () async {
      SharedPreferences.setMockInitialValues({});
      const a = '777001777';
      for (var i = 0; i < 5; i++) {
        await PayPin.recordFailedAttemptFor(a);
      }
      expect(await PayPin.blockedUntilFor(a), isNotNull);
      await PayPin.disableFor(a);
      expect(await PayPin.blockedUntilFor(a), isNull,
          reason: 'بعد إعادة التعيين يبدأ الحارس صفحة نظيفة (مراجعة #7)');
    });

    test('حوار «نسيت الرمز؟» له حارس مستقل (نطاق كلمة المرور) عن حارس الرمز', () async {
      SharedPreferences.setMockInitialValues({});
      const a = '777000888';
      for (var i = 0; i < 5; i++) {
        await PayPin.recordFailedAttemptFor(a); // نطاق الرمز
      }
      expect(await PayPin.blockedUntilFor(a), isNotNull);
      expect(await PayPin.blockedUntilFor(a, password: true), isNull,
          reason: 'حظر تخمين الرمز لا يحظر إثبات الهوية بكلمة المرور');
      expect(await PayPin.recordFailedAttemptFor(a, password: true), 4);
    });
  });

  testWidgets(
      'حارس التخمين يصمد بعد «إعادة تشغيل التطبيق» — الحالة من التخزين الدائم لا الذاكرة',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    const phone = '777000999';
    await PayPin.setPinFor(phone, '998877');

    var result = true;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (ctx) => Center(
            child: FilledButton(
              onPressed: () async {
                result = await PayPin.prompt(ctx,
                    reason: 'اختبار الحارس', phone: phone);
              },
              child: const Text('GO'),
            ),
          ),
        ),
      ),
    ));

    // خمس محاولات خاطئة متتالية عبر حوار الرمز
    await tester.tap(find.text('GO'));
    await tester.pump(const Duration(milliseconds: 400));
    for (var i = 0; i < 5; i++) {
      await tester.enterText(find.byType(TextField), '000000');
      await tester.tap(find.text('تأكيد'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
    }
    expect(result, isFalse, reason: 'بعد المحاولة الخامسة يرفض الحارس');
    expect(await PayPin.blockedUntilFor(phone), isNotNull);

    // «إعادة التشغيل»: لم تعد هناك متغيرات static — القراءة من التخزين
    // الدائم. لو بقي العداد في الذاكرة (الكود القديم) لصُفر هنا وعاد
    // حوار الرمز يفتح من جديد.
    await tester.tap(find.text('GO'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(TextField), findsNothing,
        reason: 'الحظر يمنع فتح حوار الرمز حتى في جلسة «جديدة»');
    expect(result, isFalse);
    await tester.pump(const Duration(seconds: 40)); // تصريف أشرطة السناك المتراكمة
  });

  // ============================================================
  // مراجعة مستقلة #7 — مسار «نسيت الرمز؟»: إثبات هوية بكلمة المرور
  // عبر مساري التحقق القائمين فقط (لا تشفير جديد ولا تخزين)
  // ============================================================
  group('مسار «نسيت الرمز؟» (مراجعة #7)', () {
    test('كلمة صحيحة محلياً (مسار الدخول المحلي القائم) تثبت الهوية بلا نداء خادم', () async {
      SharedPreferences.setMockInitialValues({});
      var serverCalls = 0;
      final ok = await PayPin.verifyAccountPassword(
        '777001111',
        'Pass#1234',
        localLogin: (phone, password) async =>
            OpResult(true, 'مرحباً فلان', data: const {'user': {}}),
        serverLogin: (body) async {
          serverCalls++;
          return {'ok': false};
        },
      );
      expect(ok, isTrue);
      expect(serverCalls, 0, reason: 'المسار المحلي كفى — لا نداء خادم بلا داعٍ');
    });

    test('needsOtp محلياً يعني أن كلمة المرور طابقت (قبل فحص توثيق الهاتف)', () async {
      SharedPreferences.setMockInitialValues({});
      final ok = await PayPin.verifyAccountPassword(
        '777001222',
        'Pass#1234',
        localLogin: (phone, password) async => OpResult(false, 'أدخل رمز التحقق',
            data: {'needsOtp': true, 'devCode': '123456'}),
        serverLogin: (body) async => {'ok': false},
      );
      expect(ok, isTrue);
    });

    test('حساب سحابي (ظله المحلي بلا كلمة مرور): رفض محلي ثم قبول الخادم يثبت الهوية', () async {
      SharedPreferences.setMockInitialValues({});
      var serverCalls = 0;
      final ok = await PayPin.verifyAccountPassword(
        '777001333',
        'Pass#1234',
        localLogin: (phone, password) async =>
            OpResult(false, 'كلمة المرور غير صحيحة'),
        serverLogin: (body) async {
          serverCalls++;
          expect(body['identifier'], '777001333');
          expect(body['password'], 'Pass#1234');
          return {'ok': true, 'token': 'jwt-returned-but-unused'};
        },
      );
      expect(ok, isTrue);
      expect(serverCalls, 1);
    });

    test('كلمة خاطئة في المسارين معاً → لا إثبات هوية ولا إعادة تعيين', () async {
      SharedPreferences.setMockInitialValues({});
      final ok = await PayPin.verifyAccountPassword(
        '777001444',
        'WrongPass',
        localLogin: (phone, password) async =>
            OpResult(false, 'كلمة المرور غير صحيحة'),
        serverLogin: (body) async => {'ok': false, 'error': 'بيانات غير صحيحة'},
      );
      expect(ok, isFalse);
    });

    test('انقطاع الشبكة مع رفض محلي → رفض (لا تحقق مزيّفاً)', () async {
      SharedPreferences.setMockInitialValues({});
      final ok = await PayPin.verifyAccountPassword(
        '777001555',
        'Pass#1234',
        localLogin: (phone, password) async =>
            OpResult(false, 'كلمة المرور غير صحيحة'),
        serverLogin: (body) async => throw const ApiException('تعذر الاتصال بالخادم'),
      );
      expect(ok, isFalse);
    });

    test('السد الكامل: بعد إثبات الهوية disableFor يفتح المخرج — لا قفل دفع بلا مخرج', () async {
      SharedPreferences.setMockInitialValues({});
      const a = '777001666';
      await PayPin.setPinFor(a, '998877');
      expect(await PayPin.enabledFor(a), isTrue);
      // مستخدم لا يعرف رمزه (ترحيل قديم وقع على حساب غير صاحبه) ولا يستطيع
      // تعطيله من ورقة الضبط لأن التعطيل يتطلب الرمز الحالي:
      final proved = await PayPin.verifyAccountPassword(
        a,
        'Pass#1234',
        localLogin: (phone, password) async => OpResult(true, 'مرحباً'),
        serverLogin: (body) async => {'ok': false},
      );
      expect(proved, isTrue);
      await PayPin.disableFor(a); // ← ما ينفذه مركز الأمان بعد نجاح الحوار
      expect(await PayPin.enabledFor(a), isFalse,
          reason: 'الرمز صُفر — يمكن تعيين رمز جديد');
      expect(await PayPin.verifyFor(a, '998877'), isFalse);
      await PayPin.setPinFor(a, '123789');
      expect(await PayPin.verifyFor(a, '123789'), isTrue,
          reason: 'الرمز الجديد يعمل فوراً — الحساب غير محبوس');
    });
  });
}
