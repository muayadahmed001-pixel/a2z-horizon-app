// ============================================================
// A2Z HORIZON — قفل التطبيق بالبصمة (Biometric App Lock)
// REQ العميل 1/12: «اين تفعيل تسجيل الدخول بالبصمه لماذا ليس موجود»
// الفكرة: التطبيق يستعيد الجلسة تلقائياً عند الإقلاع (Token محفوظ) —
// عند تفعيل البصمة تُعرض شاشة قفل قبل الوصول للبوابة، وتُفتح بالبصمة
// أو بصمة الوجه عبر BiometricPrompt (local_auth). التفعيل من:
// الإعدادات ← الحساب والأمان ← «الدخول بالبصمة».
// ============================================================
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppLock {
  AppLock._();

  static const String _enabledKey = 'a2z_biometric_enabled';
  static final LocalAuthentication _la = LocalAuthentication();

  /// حالة الفتح للجلسة الحالية — ذاكرة فقط: تُعاد للقفل عند كل إقلاع بارد،
  /// ولا تُعاد بعد الدخول بكلمة المرور (لأن كلمة المرور نفسها تحقق).
  static bool _sessionUnlocked = false;
  static bool get sessionUnlocked => _sessionUnlocked;
  static void markSessionUnlocked() => _sessionUnlocked = true;

  /// هل البصمة مفعّلة من إعدادات المستخدم؟
  static Future<bool> get isBiometricEnabled async {
    try {
      final p = await SharedPreferences.getInstance();
      return p.getBool(_enabledKey) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> setBiometricEnabled(bool enabled) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_enabledKey, enabled);
    if (enabled) _sessionUnlocked = true; // الجلسة الحالية مفتوحة أصلاً — لا نقفل فوراً
  }

  /// هل يدعم الجهاز البيومتري (بصمة/وجه) فعلياً؟
  static Future<bool> get deviceSupportsBiometrics async {
    try {
      // canCheckBiometrics خاصية (getter) في local_auth 2.x — وليست دالة
      final canCheck = await _la.canCheckBiometrics;
      final supported = await _la.isDeviceSupported();
      return canCheck && supported;
    } catch (_) {
      // على الويب/الأجهزة غير المدعومة يرمي الإضافة MissingPluginException
      return false;
    }
  }

  /// هل يجب عرض شاشة القفل عند الإقلاع؟ (مفعّل + يدعمه الجهاز)
  static Future<bool> get shouldLockOnLaunch async {
    final enabled = await isBiometricEnabled;
    if (!enabled) return false;
    return deviceSupportsBiometrics;
  }

  /// فتح ببصمة — يعرض نافذة BiometricPrompt النظامية.
  /// biometricOnly: نطلب البصمة/الوجه حصراً (بدون قفل الشاشة) لأن كلمة
  /// المرور البديلة متاحة عبر زر «تسجيل الدخول بحساب آخر» في شاشة القفل.
  static Future<bool> unlock() async {
    try {
      return await _la.authenticate(
        localizedReason: 'تحقّق ببصمتك لفتح A2Z Horizon',
        options: const AuthenticationOptions(
          biometricOnly: true,
          stickyAuth: true,
          useErrorDialogs: true,
        ),
      );
    } catch (_) {
      return false;
    }
  }
}
