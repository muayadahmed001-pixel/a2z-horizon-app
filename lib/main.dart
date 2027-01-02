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

/// لقطة الحالة التي يعتمد عليها جذر التطبيق فعلاً: تسجيل الدخول، قفل البصمة،
/// والوضع الليلي. الخانات الأخرى (أرصدة، إشعارات، استطلاع كل ٢٥ ث…) تُحدَّث
/// الشاشات المشاهدة لها وحدها ولا تُعيد بناء MaterialApp.
typedef _RootSnapshot = ({bool logged, bool lock, bool night});

class A2ZApp extends StatelessWidget {
  /// [appState] للاختبارات فقط: يسمح برفع التطبيق الحقيقي على حالة معزولة
  /// (قاعدة بيانات اختبار) بدل إنشاء الحالة الافتراضية وتشغيل bootstrap.
  const A2ZApp({super.key, this.appState});

  final AppState? appState;

  // v16.46.3 (PERF-ROLES): الثيمات تُبنى مرة واحدة — كانت A2Z.theme() و
  // A2Z.darkTheme() تُنشئان ThemeData جديداً مع كل notify (كل حركة + الاستطلاع
  // كل ٢٥ ث) فيُعاد تحليل الثيم في كامل الشجرة. هوية الثابت تمنع ذلك.
  static final ThemeData _lightTheme = A2Z.theme();
  static final ThemeData _darkTheme = A2Z.darkTheme();

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => appState ?? (AppState()..bootstrap()),
      // v16.46.3 (PERF-ROLES): كان Consumer<AppState> يعيد بناء MaterialApp
      // بأكمله عند كل notifyListeners (٣٢ موضعاً في AppState — الاستطلاع كل
      // ٢٥ ث، كل ضغطة، كل مزامنة). الآن Selector على لقطة من ثلاث خانات فقط
      // (سجّل الدخول؟ قفل معلّق؟ وضع ليلي؟) بمساواة بنيوية للسجل — فلا يُعاد
      // بناء الجذر إلا عند تغيّر إحداها. الشاشات المشاهدة للحالة (watch) تبقى
      // محدَّثة كالمعتاد عبر provider لأن التغيير يصلها مباشرة.
      child: Selector<AppState, _RootSnapshot>(
        selector: (_, AppState s) =>
            (logged: s.me != null, lock: s.lockPending, night: s.isNight),
        builder: (BuildContext context, _RootSnapshot snap, _) {
          return MaterialApp(
            title: 'A2Z Horizon',
            debugShowCheckedModeBanner: false,
            theme: _lightTheme,
            // إصلاح زر الثيم: الوضع الليلي الحقيقي — darkTheme + themeMode من الحالة المحفوظة
            darkTheme: _darkTheme,
            themeMode: snap.night ? ThemeMode.dark : ThemeMode.light,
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
            // v16.46.3: مرجع ثابت (دالة ساكنة) بدل إغلاق جديد مع كل بناء.
            builder: _materialBuilder,
            home: AnimatedSwitcher(
              duration: const Duration(milliseconds: 350),
              // v16.4.7: قفل البصمة — جلسة محفوظة + «الدخول بالبصمة» مفعّل من
              // الإعدادات = شاشة قفل قبل الوصول للبوابة (AppLockScreen)
              child: !snap.logged
                  ? const LoginScreen(key: ValueKey('login'))
                  : snap.lock
                      ? const AppLockScreen(key: ValueKey('lock'))
                      : const Shell(key: ValueKey('shell')),
            ),
          );
        },
      ),
    );
  }

  static Widget _materialBuilder(BuildContext context, Widget? child) {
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
  }
}
