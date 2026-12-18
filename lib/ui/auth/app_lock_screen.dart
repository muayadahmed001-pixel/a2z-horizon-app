// ============================================================
// A2Z HORIZON — شاشة قفل التطبيق بالبصمة (Biometric Lock Screen)
// تظهر عند الإقلاع إذا فعّل المستخدم «الدخول بالبصمة» من الإعدادات
// وكانت الجلسة محفوظة على الجهاز — نفس هوية شاشة الدخول (تدرج أزرق ملكي)
// ============================================================
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import '../../core/app_lock.dart';
import '../../core/theme.dart';
import '../../state/app_state.dart';
import '../design/a2z_dialog.dart';

class AppLockScreen extends StatefulWidget {
  const AppLockScreen({super.key});

  @override
  State<AppLockScreen> createState() => _AppLockScreenState();
}

class _AppLockScreenState extends State<AppLockScreen> {
  bool _busy = false;
  String _error = '';

  @override
  void initState() {
    super.initState();
    // محاولة فتح تلقائية بمجرد ظهور الشاشة — UX الدخول بالبصمة المعتاد
    WidgetsBinding.instance.addPostFrameCallback((_) => _tryUnlock(auto: true));
  }

  Future<void> _tryUnlock({bool auto = false}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = '';
    });
    final ok = await AppLock.unlock();
    if (!mounted) return;
    if (ok) {
      AppLock.markSessionUnlocked();
      if (mounted) context.read<AppState>().unlockSession();
      return;
    }
    setState(() {
      _busy = false;
      // المحاولة التلقائية الملغاة لا تحتاج رسالة — المستخدم اختار الإلغاء
      _error = auto ? '' : 'لم يتم التعرف على البصمة — حاول مرة أخرى';
    });
  }

  Future<void> _logoutFallback() async {
    final ok = await showA2ZConfirmDialog(
      context,
      title: 'تسجيل الدخول بحساب آخر',
      message: 'سيتم إنهاء الجلسة المحفوظة على هذا الجهاز وحذف إمكانية الدخول بالبصمة/الرمز لهذا الحساب، ثم العودة لشاشة الدخول.',
      confirmLabel: 'خروج ومتابعة',
      cancelLabel: 'إلغاء',
      danger: true,
      icon: Icons.lock_outline_rounded,
    );
    if (ok && context.mounted) {
      // v16.5: نحذف الجلسة المُتذكّرة كلياً — تسجيل الدخول بحساب آخر يعني
      // نسيان الحساب الحالي بالكامل (البصمة/الرمز لن تفتح جلسته مجدداً)
      await context.read<AppState>().forgetRememberedSession();
      await context.read<AppState>().logout();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: A2Z.royalBlueGradient),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 400),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // شعار التطبيق — نفس بطاقة شاشة الدخول
                    Center(
                      child: Container(
                        width: 84,
                        height: 84,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(color: A2Z.gold.withValues(alpha: 0.9), width: 2),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.35),
                              blurRadius: 22,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(20),
                          child: Image.asset(
                            'assets/images/app_logo.png',
                            width: 84,
                            height: 84,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'A2Z Horizon مقفل',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 21,
                        fontWeight: FontWeight.w900,
                        fontFamily: 'A2Z',
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'حسابك محمي — تحقق ببصمتك للمتابعة',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Color(0xFFBBDEFB),
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        fontFamily: 'A2Z',
                      ),
                    ),
                    const SizedBox(height: 26),

                    // زر البصمة الكبير
                    Center(
                      child: _busy
                          ? const SizedBox(
                              width: 46,
                              height: 46,
                              child: CircularProgressIndicator(color: Colors.white, strokeWidth: 3),
                            )
                          : Material(
                              color: Colors.white.withValues(alpha: 0.14),
                              shape: const CircleBorder(),
                              child: InkWell(
                                customBorder: const CircleBorder(),
                                onTap: () => _tryUnlock(),
                                child: Container(
                                  width: 108,
                                  height: 108,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(color: Colors.white.withValues(alpha: 0.35), width: 1.5),
                                  ),
                                  child: const Icon(Icons.fingerprint_rounded, size: 62, color: Colors.white),
                                ),
                              ),
                            ),
                    ),
                    const SizedBox(height: 26),

                    if (_error.isNotEmpty) ...[
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFEBEE).withValues(alpha: 0.92),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFFFCDD2)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.warning_amber_rounded, size: 18, color: Color(0xFFC62828)),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _error,
                                style: const TextStyle(color: Color(0xFFC62828), fontSize: 12, fontWeight: FontWeight.w700),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],

                    TextButton.icon(
                      onPressed: _busy ? null : _logoutFallback,
                      icon: const Icon(Icons.logout_rounded, size: 16, color: Colors.white70),
                      label: const Text(
                        'تسجيل الدخول بحساب آخر',
                        style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w800, fontSize: 12.5),
                      ),
                    ),

                    const SizedBox(height: 10),
                    FutureBuilder<PackageInfo>(
                      future: PackageInfo.fromPlatform(),
                      builder: (context, snap) {
                        final v = snap.data;
                        return Text(
                          v == null ? '' : 'A2Z Horizon • v${v.version} (${v.buildNumber})',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.5),
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
