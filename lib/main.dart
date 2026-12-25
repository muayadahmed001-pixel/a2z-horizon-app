// ============================================================
// A2Z HORIZON — نقطة الإطلاق
// ============================================================
import 'package:flutter/foundation.dart' show kIsWeb, debugPrint;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'dart:async' show runZonedGuarded;
import 'dart:ui' show PlatformDispatcher;
import 'core/theme.dart';
import 'state/app_state.dart';
import 'ui/auth/app_lock_screen.dart';
import 'ui/auth/login_screen.dart';
import 'ui/shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // v16.52 (تتبع الأخطاء — النمط الرسمي docs.flutter.dev/testing/errors):
  // لا خطأ صامت يختفي في الإنتاج — كل استثناء يُسجَّل ولا يُسقط التطبيق
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    debugPrint('⚠️ FlutterError: ${details.exception}\n${details.stack}');
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    debugPrint('⚠️ غير ملتقط: $error\n$stack');
    return true; // عالجناه — لا انهيار صامت
  };
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(statusBarColor: Colors.transparent));
  runZonedGuarded(() {
    runApp(const A2ZApp());
  }, (error, stack) {
    debugPrint('⚠️ Zone: $error\n$stack');
  });
}

class A2ZApp extends StatelessWidget {
  /// [appState] للاختبارات فقط: يسمح برفع التطبيق الحقيقي على حالة معزولة
  /// (قاعدة بيانات اختبار) بدل إنشاء الحالة الافتراضية وتشغيل bootstrap.
  const A2ZApp({super.key, this.appState});

  final AppState? appState;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => appState ?? (AppState()..bootstrap()),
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
            // v16.21 (تقرير اختبار UI): تعريب مكونات Material كلها — كان منتقي
            // التواريخ يظهر بأزرار إنجليزية (OK/Cancel) في تطبيق عربي بالكامل
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: const [Locale('ar'), Locale('ar', 'YE'), Locale('en')],
            // v16.6 (REQ العميل): صفحات الرصيد وكل الصفحات داخل SafeArea —
            // حماية سفلية عامة فوق الـ Navigator: يرتفع كل المحتوى فوق شريط
            // الإيماءات/النقاط في كل الصفحات والورقات السفلية دفعة واحدة.
            // SafeArea يزيل padding.bottom من MediaQuery للأبناء تلقائياً
            // (بدلالات removePadding) فلا تتضاعف الحشوات في A2ZSheetBody
            // أو الصفحات التي تحمي نفسها بنفسها — الحماية عديمة التكرار.
            // الحماية العلوية تبقى مسؤولية AppBar/SliverAppBar الموجودة في
            // كل الصفحات (تمكين أعلى هنا كان سيضاعف فراغ الأعلى).
            //
            // v16.9.19 (إصلاح P1 تدقيق الويب): على Flutter Web بعرض دسكتوب
            // (> 640px) كانت خلايا شبكات الخدمات تتمدد إلى ~409×445px ويسقط
            // محرك CanvasKit في رسم محتواها (أيقونات/نصوص) بينما تُرسم الخلفية —
            // كما أن تمديد واجهة الهاتف بكامل عرض الشاشة تصميم سيئ للدسكتوب.
            // الحل: عمود مركزي بسقف 560px على الويب فقط، يغطي كل المسارات
            // والحوارات والورقات لأن البناء هنا يلتف حول Navigator بالكامل.
            // الهاتف (< 641px) وأندرويد/iOS بلا أي تغيير (kIsWeb بوابة صريحة).
            builder: (context, child) {
              final size = MediaQuery.of(context).size;
              const double maxContentWidth = 560.0;
              final bool wideWeb = kIsWeb && size.width > maxContentWidth + 80;
              if (!wideWeb) {
                return Directionality(
                  textDirection: TextDirection.rtl,
                  child: SafeArea(top: false, child: child!),
                );
              }
              return Directionality(
                textDirection: TextDirection.rtl,
                child: SafeArea(
                  top: false,
                  child: ColoredBox(
                    color: Theme.of(context).scaffoldBackgroundColor,
                    child: Center(
                      child: MediaQuery(
                        data: MediaQuery.of(context).copyWith(
                          size: Size(maxContentWidth, size.height),
                        ),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: maxContentWidth),
                          child: child!,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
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
