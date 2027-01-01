// ============================================================
// A2Z HORIZON — اختبار انحدار: رمز الدفع مربوط بالحساب (v16.53.0)
// بلاغ P0 من وكيل مصفوفة السيناريوهات: رمز الدفع كان محفوظاً على مستوى
// الجهاز (مفتاح واحد) — فأي حساب على نفس المتصفح يتحقق برمز حساب آخر
// (رمز زياد قُبل في جلسة كاشير). هذا الاختبار يثبت الربط بكل حساب:
//  • رمز الحساب أ لا يُقبل للتحقق في الحساب ب على نفس الجهاز.
//  • لا حساب جلسة → لا يُطلب رمز (enabledFor(null) = false).
//  • ترحيل الرمز القديم: أول حساب يرثه ثم يُحذف فلا يطالب به حساب آخر.
// ============================================================
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:a2z_horizon/core/pay_pin.dart';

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
}
