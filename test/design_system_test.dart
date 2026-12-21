// ============================================================
// اختبارات نظام التصميم A2Z Design Language 2.0
// - معرض المكوّنات: 360×800 و768×1024 فاتح/ليلي RTL بلا تجاوزات
// - سلوك المكوّنات الأساسية (زر/فراغ/خطأ/حوار/توست/عدّاد/ورقة)
// - رموز الثيم: اختلاف فاتح/ليلي + تباين أساسي + سلم الخط
// ============================================================
import 'dart:math' as math;

import 'package:a2z_horizon/ui/design/a2z_design.dart';
import 'package:a2z_horizon/ui/design/a2z_design_gallery.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _harness({
  required ThemeData theme,
  Size size = const Size(360, 800),
  double textScale = 1.0,
  bool disableAnimations = false,
  Widget? home,
}) {
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: theme,
    builder: (BuildContext context, Widget? child) {
      final MediaQueryData mq = MediaQuery.of(context);
      return MediaQuery(
        data: mq.copyWith(
          size: size,
          textScaler: TextScaler.linear(textScale),
          padding: EdgeInsets.zero,
          viewPadding: EdgeInsets.zero,
          viewInsets: EdgeInsets.zero,
          disableAnimations: disableAnimations,
        ),
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
      );
    },
    home: home ?? const DesignGalleryPage(),
  );
}

double _luminance(Color c) {
  double channel(double v) =>
      v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * channel(c.r) +
      0.7152 * channel(c.g) +
      0.0722 * channel(c.b);
}

double _contrast(Color a, Color b) {
  final double la = _luminance(a);
  final double lb = _luminance(b);
  final double hi = la > lb ? la : lb;
  final double lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  group('المعرض — بلا تجاوزات في الفاتح والليلي RTL', () {
    const List<Size> sizes = <Size>[Size(360, 800), Size(768, 1024)];

    for (final Size size in sizes) {
      for (final bool dark in <bool>[false, true]) {
        final String label =
            '${size.width.toInt()}×${size.height.toInt()} ${dark ? 'ليلي' : 'فاتح'}';
        testWidgets('المعرض $label', (WidgetTester tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);

          await tester.pumpWidget(
            _harness(
              theme: dark ? A2Z.darkTheme() : A2Z.theme(),
              size: size,
            ),
          );
          await tester.pump(const Duration(milliseconds: 50));
          expect(tester.takeException(), isNull);

          // نمرّر المعرض من الأعلى إلى الأسفل على دفعات.
          final Finder list = find.byType(ListView).first;
          for (int i = 0; i < 12; i++) {
            await tester.drag(list, const Offset(0, -600));
            await tester.pump(const Duration(milliseconds: 80));
            expect(tester.takeException(), isNull,
                reason: 'تجاوز محتمل أثناء التمرير عند $label (دفعة $i)');
          }

          // إغلاق الشجرة لتفكيك المتحكمات المتحركة.
          await tester.pumpWidget(const SizedBox.shrink());
        });
      }
    }

    testWidgets('المعرض 360×800 مع تكبير الخط 1.3x', (WidgetTester tester) async {
      const Size size = Size(360, 800);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        _harness(theme: A2Z.theme(), size: size, textScale: 1.3),
      );
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.takeException(), isNull);

      final Finder list = find.byType(ListView).first;
      for (int i = 0; i < 12; i++) {
        await tester.drag(list, const Offset(0, -600));
        await tester.pump(const Duration(milliseconds: 80));
        expect(tester.takeException(), isNull,
            reason: 'تجاوز مع تكبير الخط (دفعة $i)');
      }
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('الوضع الليلي يغطي المعرض كاملاً', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        _harness(theme: A2Z.darkTheme(), home: const DesignGalleryPage()),
      );
      await tester.pump(const Duration(milliseconds: 50));
      final BuildContext ctx = tester.element(find.byType(DesignGalleryPage));
      expect(Theme.of(ctx).brightness, Brightness.dark);
      expect(Theme.of(ctx).scaffoldBackgroundColor, A2Z.nightBg);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  group('سلوك المكوّنات', () {
    testWidgets('A2ZButton: حالة التحميل والتعطيل تمنع النقر', (WidgetTester tester) async {
      int taps = 0;
      await tester.pumpWidget(
        _harness(
          theme: A2Z.theme(),
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: <Widget>[
                  A2ZButton(
                    label: 'جارٍ الحفظ',
                    loading: true,
                    onPressed: () => taps++,
                  ),
                  const SizedBox(height: 8),
                  A2ZButton(
                    label: 'معطل صراحة',
                    enabled: false,
                    onPressed: () => taps++,
                  ),
                  const SizedBox(height: 8),
                  const A2ZButton(label: 'معطل بلا معالج', onPressed: null),
                  const SizedBox(height: 8),
                  A2ZButton(label: 'مفعل', onPressed: () => taps++),
                ],
              ),
            ),
          ),
        ),
      );

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.tap(find.text('جارٍ الحفظ'), warnIfMissed: false);
      await tester.tap(find.text('معطل صراحة'), warnIfMissed: false);
      await tester.tap(find.text('معطل بلا معالج'), warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 50));
      expect(taps, 0);

      await tester.tap(find.text('مفعل'));
      await tester.pump(const Duration(milliseconds: 50));
      expect(taps, 1);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('A2ZEmptyState: زر الإجراء يستدعي onAction', (WidgetTester tester) async {
      int calls = 0;
      await tester.pumpWidget(
        _harness(
          theme: A2Z.theme(),
          home: Scaffold(
            body: A2ZEmptyState(
              title: 'سلتك فارغة',
              message: 'ابدأ بالتسوق',
              actionLabel: 'تصفّح السوق',
              onAction: () => calls++,
            ),
          ),
        ),
      );
      expect(find.byIcon(Icons.inbox_rounded), findsOneWidget);
      expect(find.text('سلتك فارغة'), findsOneWidget);
      await tester.tap(find.text('تصفّح السوق'));
      await tester.pump();
      expect(calls, 1);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('A2ZErrorState: زر إعادة المحاولة يستدعي onRetry', (WidgetTester tester) async {
      int calls = 0;
      await tester.pumpWidget(
        _harness(
          theme: A2Z.darkTheme(),
          home: Scaffold(
            body: A2ZErrorState(onRetry: () => calls++),
          ),
        ),
      );
      expect(find.text('إعادة المحاولة'), findsOneWidget);
      await tester.tap(find.text('إعادة المحاولة'));
      await tester.pump();
      expect(calls, 1);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('showA2ZConfirmDialog يعيد false عند الإلغاء وtrue عند التأكيد',
        (WidgetTester tester) async {
      bool? result;
      await tester.pumpWidget(
        _harness(
          theme: A2Z.theme(),
          home: Builder(
            builder: (BuildContext ctx) => Scaffold(
              body: Center(
                child: A2ZButton(
                  label: 'افتح الحوار',
                  onPressed: () async {
                    result = await showA2ZConfirmDialog(
                      ctx,
                      title: 'حذف المنتج؟',
                      message: 'لا يمكن التراجع عن هذا الإجراء.',
                      confirmLabel: 'حذف',
                      cancelLabel: 'إلغاء',
                      danger: true,
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('افتح الحوار'));
      await tester.pumpAndSettle();
      expect(find.text('حذف المنتج؟'), findsOneWidget);
      expect(find.text('لا يمكن التراجع عن هذا الإجراء.'), findsOneWidget);
      await tester.tap(find.text('إلغاء'));
      await tester.pumpAndSettle();
      expect(result, isFalse);
      expect(find.text('حذف المنتج؟'), findsNothing);

      await tester.tap(find.text('افتح الحوار'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('حذف'));
      await tester.pumpAndSettle();
      expect(result, isTrue);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('showA2ZInfoDialog و showA2ZSheet يفتحان ويُغلقان', (WidgetTester tester) async {
      await tester.pumpWidget(
        _harness(
          theme: A2Z.darkTheme(),
          home: Builder(
            builder: (BuildContext ctx) => Scaffold(
              body: Column(
                children: <Widget>[
                  A2ZButton(
                    label: 'معلومات',
                    onPressed: () => showA2ZInfoDialog(
                      ctx,
                      title: 'تم الحفظ',
                      message: 'بياناتك محدّثة',
                    ),
                  ),
                  A2ZButton(
                    label: 'ورقة',
                    onPressed: () => showA2ZSheet<void>(
                      ctx,
                      title: 'خيارات الطلب',
                      subtitle: 'اختر إجراءً',
                      icon: Icons.receipt_long_rounded,
                      child: const Text('محتوى الورقة'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('معلومات'));
      await tester.pumpAndSettle();
      expect(find.text('تم الحفظ'), findsOneWidget);
      await tester.tap(find.text('حسناً'));
      await tester.pumpAndSettle();
      expect(find.text('تم الحفظ'), findsNothing);

      await tester.tap(find.text('ورقة'));
      await tester.pumpAndSettle();
      expect(find.text('خيارات الطلب'), findsOneWidget);
      expect(find.text('محتوى الورقة'), findsOneWidget);
      await tester.tap(find.byTooltip('إغلاق'));
      await tester.pumpAndSettle();
      expect(find.text('محتوى الورقة'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('showA2ZToast يعرض النص بأيقونة', (WidgetTester tester) async {
      await tester.pumpWidget(
        _harness(
          theme: A2Z.theme(),
          home: Builder(
            builder: (BuildContext ctx) => Scaffold(
              body: Center(
                child: A2ZButton(
                  label: 'أظهر التوست',
                  onPressed: () => showA2ZToast(
                    ctx,
                    'تم حفظ التغييرات بنجاح',
                    type: A2ZToastType.success,
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('أظهر التوست'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('تم حفظ التغييرات بنجاح'), findsOneWidget);
      expect(find.byType(SnackBar), findsOneWidget);
      expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);

      // ترك التوست ينتهي لتفريغ المؤقتات.
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('A2ZStepper: +/- يحترم الحد الأدنى والأعلى', (WidgetTester tester) async {
      int value = 1;
      int changes = 0;
      await tester.pumpWidget(
        _harness(
          theme: A2Z.theme(),
          home: Scaffold(
            body: Center(
              child: StatefulBuilder(
                builder: (BuildContext ctx, StateSetter setState) {
                  return A2ZStepper(
                    value: value,
                    min: 1,
                    max: 3,
                    suffix: 'قطعة',
                    onChanged: (int v) {
                      changes++;
                      setState(() => value = v);
                    },
                  );
                },
              ),
            ),
          ),
        ),
      );

      // إنقاص عند الحد الأدنى: لا تغيير.
      await tester.tap(find.byIcon(Icons.remove_rounded));
      await tester.pump();
      expect(value, 1);
      expect(changes, 0);

      // زيادة حتى الحد الأعلى.
      await tester.tap(find.byIcon(Icons.add_rounded));
      await tester.pump();
      expect(value, 2);
      await tester.tap(find.byIcon(Icons.add_rounded));
      await tester.pump();
      expect(value, 3);

      // زيادة بعد الحد الأعلى: لا تغيير.
      await tester.tap(find.byIcon(Icons.add_rounded));
      await tester.pump();
      expect(value, 3);

      // إنقاص يعمل.
      await tester.tap(find.byIcon(Icons.remove_rounded));
      await tester.pump();
      expect(value, 2);
      expect(changes, 3);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('A2ZMoneyText يعرض المبلغ بالريال عبر Money.fmt', (WidgetTester tester) async {
      await tester.pumpWidget(
        _harness(
          theme: A2Z.theme(),
          home: const Scaffold(
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  A2ZMoneyText(250000),
                  A2ZMoneyText(-50000),
                  A2ZMoneyText(125050),
                  A2ZMoneyText(125050, currency: 'USD'),
                ],
              ),
            ),
          ),
        ),
      );
      // الريال اليمني يُقرَّب لأقرب ريال صحيح (اصطلاح Money.fmt).
      expect(find.text('2,500 ر.ي'), findsOneWidget);
      expect(find.text('-500 ر.ي'), findsOneWidget);
      expect(find.text('1,251 ر.ي'), findsOneWidget);
      expect(find.text('1,250.50 \$'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('A2ZSkeleton يحترم disableAnimations ولا يرمي استثناءً',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        _harness(
          theme: A2Z.theme(),
          disableAnimations: true,
          home: const Scaffold(
            body: Padding(
              padding: EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  A2ZSkeleton(height: 16),
                  SizedBox(height: 12),
                  A2ZSkeletonList(count: 3),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('A2ZBottomBar و A2ZFilterTabs يستدعيان onTap/onChanged',
        (WidgetTester tester) async {
      int nav = 0;
      int tab = 0;
      await tester.pumpWidget(
        _harness(
          theme: A2Z.theme(),
          home: Scaffold(
            body: StatefulBuilder(
              builder: (BuildContext ctx, StateSetter setState) {
                return Column(
                  children: <Widget>[
                    A2ZFilterTabs(
                      tabs: const <A2ZFilterTab>[
                        A2ZFilterTab('الكل', count: 9),
                        A2ZFilterTab('مكتملة'),
                      ],
                      selectedIndex: tab,
                      onChanged: (int i) => setState(() => tab = i),
                    ),
                    const Spacer(),
                    A2ZBottomBar(
                      items: const <A2ZNavItem>[
                        A2ZNavItem(icon: Icons.home_outlined, label: 'الرئيسية'),
                        A2ZNavItem(
                          icon: Icons.storefront_outlined,
                          label: 'المتجر',
                          badge: 2,
                        ),
                      ],
                      currentIndex: nav,
                      onTap: (int i) => setState(() => nav = i),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      );
      expect(find.text('الكل'), findsOneWidget);
      await tester.tap(find.text('مكتملة'));
      await tester.pump();
      expect(tab, 1);
      await tester.tap(find.text('المتجر'));
      await tester.pump();
      expect(nav, 1);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  group('رموز التصميم والثيم', () {
    test('رموز المسافات والزوايا والخط والحركة والبرتقالي التجاري', () {
      expect(
        <double>[
          A2ZSpace.xs,
          A2ZSpace.sm,
          A2ZSpace.md,
          A2ZSpace.lg,
          A2ZSpace.xl,
          A2ZSpace.xxl,
          A2ZSpace.xxxl,
        ],
        <double>[4, 8, 12, 16, 20, 24, 32],
      );
      expect(
        <double>[A2ZRadius.sm, A2ZRadius.md, A2ZRadius.lg, A2ZRadius.xl, A2ZRadius.xxl],
        <double>[10, 14, 16, 20, 28],
      );
      expect(A2ZRadius.full, greaterThanOrEqualTo(100));
      expect(
        <double>[
          A2ZType.displaySize,
          A2ZType.h1Size,
          A2ZType.h2Size,
          A2ZType.h3Size,
          A2ZType.bodySize,
          A2ZType.smallSize,
          A2ZType.captionSize,
        ],
        <double>[28, 22, 18, 15, 14, 12, 10.5],
      );
      expect(A2ZBrand.primaryCommerce, const Color(0xFF1565C0)); // v16.40: هوية زرقاء ملكية
      expect(A2ZBrand.deep, const Color(0xFF0D47A1)); // v16.40: هوية زرقاء عميقة
      expect(A2ZBrand.soft, const Color(0xFFE3F2FD)); // v16.40
      expect(A2ZBrand.border, const Color(0xFF90CAF9)); // v16.40
      expect(A2ZBrand.ctaGradient.colors, const <Color>[
        Color(0xFF1E88E5), // v16.40: تدرج الهوية الأزرق الملكي
        Color(0xFF0D47A1),
      ]);
      expect(A2ZMotion.fast.inMilliseconds, inInclusiveRange(150, 250));
      expect(A2ZMotion.base.inMilliseconds, inInclusiveRange(150, 250));
      expect(A2ZMotion.slow.inMilliseconds, inInclusiveRange(150, 250));
      expect(A2ZMotion.curve, Curves.easeOutCubic);
      // التوافق الخلفي للثوابت القديمة.
      expect(A2Z.primary, const Color(0xFF1976D2));
      expect(A2Z.bg, const Color(0xFFF4F6FA));
      expect(A2Z.nightBg, const Color(0xFF0A192F));
    });

    test('رموز الثيم تختلف بين الفاتح والليلي وكل المكوّنات مضبوطة', () {
      final ThemeData light = A2Z.theme();
      final ThemeData dark = A2Z.darkTheme();

      expect(light.brightness, Brightness.light);
      expect(dark.brightness, Brightness.dark);
      expect(light.scaffoldBackgroundColor, isNot(dark.scaffoldBackgroundColor));
      expect(light.colorScheme.surface, isNot(dark.colorScheme.surface));
      expect(light.colorScheme.onSurface, isNot(dark.colorScheme.onSurface));
      expect(light.colorScheme.primary, isNot(dark.colorScheme.primary));
      expect(light.colorScheme.outline, isNot(dark.colorScheme.outline));

      final A2ZTokens lt = light.extension<A2ZTokens>()!;
      final A2ZTokens dt = dark.extension<A2ZTokens>()!;
      expect(lt.commerce, A2ZBrand.primaryCommerce);
      expect(dt.commerce, isNot(lt.commerce));
      expect(lt.commerceSoft, A2ZBrand.soft);
      expect(dt.commerceSoft, isNot(lt.commerceSoft));
      expect(lt.commerceBorder, A2ZBrand.border);
      expect(dt.commerceBorder, isNot(lt.commerceBorder));
      expect(lt.success, isNot(dt.success));
      expect(lt.warning, isNot(dt.warning));
      expect(lt.danger, isNot(dt.danger));
      expect(lt.info, isNot(dt.info));
      expect(lt.shadowCard.first.color, isNot(dt.shadowCard.first.color));
      expect(lt.shadowFloating.first.blurRadius,
          greaterThan(lt.shadowCard.first.blurRadius));
      expect(lt.shadowRaised.first.blurRadius,
          greaterThan(lt.shadowCard.first.blurRadius));
      expect(dt.shadowFloating.first.blurRadius,
          greaterThan(dt.shadowCard.first.blurRadius));

      for (final ThemeData t in <ThemeData>[light, dark]) {
        expect(t.appBarTheme.backgroundColor, isNotNull);
        expect(t.cardTheme.shape, isA<RoundedRectangleBorder>());
        expect(t.inputDecorationTheme.focusedBorder, isNotNull);
        expect(t.inputDecorationTheme.errorBorder, isNotNull);
        expect(t.chipTheme.shape, isA<RoundedRectangleBorder>());
        expect(t.navigationBarTheme.height, 68);
        expect(t.filledButtonTheme.style, isNotNull);
        expect(t.outlinedButtonTheme.style, isNotNull);
        expect(t.textButtonTheme.style, isNotNull);
        expect(t.iconButtonTheme.style, isNotNull);
        expect(t.snackBarTheme.behavior, SnackBarBehavior.floating);
        expect(t.tabBarTheme.labelColor, isNotNull);
        expect(t.dividerTheme.color, isNotNull);
        expect(t.listTileTheme.titleTextStyle, isNotNull);
        expect(t.bottomSheetTheme.shape, isA<RoundedRectangleBorder>());
        expect(t.dialogTheme.titleTextStyle, isNotNull);
        expect(t.checkboxTheme.fillColor, isNotNull);
        expect(t.switchTheme.trackColor, isNotNull);
        expect(t.radioTheme.fillColor, isNotNull);
        expect(t.popupMenuTheme.color, isNotNull);
        expect(t.tooltipTheme.decoration, isA<BoxDecoration>());
        expect(t.progressIndicatorTheme.color, isNotNull);
        expect(t.datePickerTheme.backgroundColor, isNotNull);
        expect(t.timePickerTheme.backgroundColor, isNotNull);
        expect(t.sliderTheme.activeTrackColor, isNotNull);
        expect(t.bottomAppBarTheme.color, isNotNull);
        expect(t.drawerTheme.backgroundColor, isNotNull);
        expect(t.badgeTheme.backgroundColor, isNotNull);
        expect(t.segmentedButtonTheme.style, isNotNull);
        expect(t.scrollbarTheme.thumbColor, isNotNull);
        expect(t.textSelectionTheme.cursorColor, isNotNull);
        expect(t.extension<A2ZTokens>(), isNotNull);
      }
    });

    test('تباين أساسي كافٍ (≥ 4.5) في الثيم الفاتح والليلي', () {
      for (final ThemeData t in <ThemeData>[A2Z.theme(), A2Z.darkTheme()]) {
        final ColorScheme cs = t.colorScheme;
        final String mode = t.brightness == Brightness.dark ? 'ليلي' : 'فاتح';
        expect(_contrast(cs.onSurface, cs.surface), greaterThanOrEqualTo(4.5),
            reason: 'onSurface/surface $mode');
        expect(_contrast(cs.onPrimary, cs.primary), greaterThanOrEqualTo(4.5),
            reason: 'onPrimary/primary $mode');
        expect(
            _contrast(cs.onPrimaryContainer, cs.primaryContainer),
            greaterThanOrEqualTo(4.5),
            reason: 'onPrimaryContainer/primaryContainer $mode');
        expect(_contrast(cs.onError, cs.error), greaterThanOrEqualTo(4.5),
            reason: 'onError/error $mode');
        expect(
            _contrast(cs.onSurfaceVariant, cs.surface),
            greaterThanOrEqualTo(4.5),
            reason: 'onSurfaceVariant/surface $mode');
        expect(cs.onSurface, isNot(cs.surface));
      }
    });

    testWidgets('A2ZType helpers تُرجع الأحجام والألوان من الثيم',
        (WidgetTester tester) async {
      late BuildContext ctx;
      await tester.pumpWidget(
        _harness(
          theme: A2Z.darkTheme(),
          home: Builder(
            builder: (BuildContext c) {
              ctx = c;
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      final ColorScheme cs = Theme.of(ctx).colorScheme;
      expect(A2ZType.display(ctx).fontSize, 28);
      expect(A2ZType.display(ctx).fontWeight, FontWeight.w900);
      expect(A2ZType.h1(ctx).fontSize, 22);
      expect(A2ZType.h2(ctx).fontSize, 18);
      expect(A2ZType.h3(ctx).fontSize, 15);
      expect(A2ZType.body(ctx).fontSize, 14);
      expect(A2ZType.small(ctx).fontSize, 12);
      expect(A2ZType.caption(ctx).fontSize, 10.5);
      expect(A2ZType.body(ctx).color, cs.onSurface);
      expect(A2ZType.body(ctx, color: cs.primary).color, cs.primary);
      expect(A2ZType.display(ctx).height, isNotNull);
      expect(A2Z.primaryOf(ctx), cs.primary);
      expect(A2Z.inkOf(ctx), cs.onSurface);
      expect(A2Z.surfaceOf(ctx), cs.surface);
      expect(A2Z.bgOf(ctx), A2Z.nightBg);
      expect(A2Z.commerceOf(ctx), A2ZBrand.primaryCommerceDark);
      expect(A2Z.successOf(ctx), A2ZTokens.dark.success);
    });
  });
}
