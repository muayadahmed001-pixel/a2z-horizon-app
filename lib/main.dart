// ============================================================
// A2Z HORIZON — نقطة الإطلاق
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'core/theme.dart';
import 'state/app_state.dart';
import 'ui/auth/app_lock_screen.dart';
import 'ui/auth/login_screen.dart';
import 'ui/shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(statusBarColor: Colors.transparent));
  runApp(const A2ZApp());
}

class A2ZApp extends StatelessWidget {
  const A2ZApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => AppState()..bootstrap(),
      child: Consumer<AppState>(
        builder: (context, app, _) {
          final logged = app.me != null;
          return MaterialApp(
            title: 'A2Z Horizon',
            debugShowCheckedModeBanner: false,
            theme: A2Z.theme(),
            // إصلاح زر الثيم: الوضع الليلي الحقيقي — darkTheme + themeMode من الحالة المحفوظة
            darkTheme: A2Z.darkTheme(),
            themeMode: app.isNight ? ThemeMode.dark : ThemeMode.light,
            locale: const Locale('ar'),
            // v16.6 (REQ العميل): صفحات الرصيد وكل الصفحات داخل SafeArea —
            // حماية سفلية عامة فوق الـ Navigator: يرتفع كل المحتوى فوق شريط
            // الإيماءات/النقاط في كل الصفحات والورقات السفلية دفعة واحدة.
            // SafeArea يزيل padding.bottom من MediaQuery للأبناء تلقائياً
            // (بدلالات removePadding) فلا تتضاعف الحشوات في A2ZSheetBody
            // أو الصفحات التي تحمي نفسها بنفسها — الحماية عديمة التكرار.
            // الحماية العلوية تبقى مسؤولية AppBar/SliverAppBar الموجودة في
            // كل الصفحات (تمكين أعلى هنا كان سيضاعف فراغ الأعلى).
            builder: (context, child) => Directionality(
              textDirection: TextDirection.rtl,
              child: SafeArea(top: false, child: child!),
            ),
            home: AnimatedSwitcher(
              duration: const Duration(milliseconds: 350),
              // v16.4.7: قفل البصمة — جلسة محفوظة + «الدخول بالبصمة» مفعّل من
              // الإعدادات = شاشة قفل قبل الوصول للبوابة (AppLockScreen)
              child: !logged
                  ? const LoginScreen(key: ValueKey('login'))
                  : app.lockPending
                      ? const AppLockScreen(key: ValueKey('lock'))
                      : const Shell(key: ValueKey('shell')),
            ),
          );
        },
      ),
    );
  }
}
