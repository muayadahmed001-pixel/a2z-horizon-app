// ============================================================
// اختبارات الأساس البصري (المرحلة أ) — بلا قاعدة/خادم
// SplashScreen + عناصر الإعدادات الموحدة (A2ZProfileHeader /
// A2ZSettingsGroup / A2ZSettingsTile / A2ZSettingsScaffold)
// في الوضعين الفاتح والليلي RTL.
// ============================================================
import 'package:a2z_horizon/ui/common/settings.dart';
import 'package:a2z_horizon/ui/design/a2z_design.dart';
import 'package:a2z_horizon/ui/splash_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap(Widget home, {required ThemeData theme}) {
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: theme,
    builder: (BuildContext context, Widget? child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: home,
  );
}

void main() {
  group('SplashScreen', () {
    for (final bool dark in <bool>[false, true]) {
      testWidgets('يعرض الهوية والنص الافتراضي (${dark ? 'ليلي' : 'فاتح'})',
          (WidgetTester tester) async {
        await tester.pumpWidget(
          _wrap(
            const SplashScreen(),
            theme: dark ? A2Z.darkTheme() : A2Z.theme(),
          ),
        );
        expect(find.text('A2Z Super App'), findsOneWidget);
        expect(find.text('محفظتك الآمنة — من الألف إلى الياء'), findsOneWidget);
        expect(find.text('جارٍ تجهيز التطبيق…'), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }

    testWidgets('يعرض النص المخصص (تهيئة الخزائن)', (WidgetTester tester) async {
      await tester.pumpWidget(
        _wrap(
          const SplashScreen(label: 'جارٍ تهيئة الخزائن والبيانات المحلية…'),
          theme: A2Z.darkTheme(),
        ),
      );
      expect(find.text('جارٍ تهيئة الخزائن والبيانات المحلية…'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  group('مكوّنات الإعدادات الموحدة', () {
    for (final bool dark in <bool>[false, true]) {
      testWidgets('A2ZProfileHeader + A2ZSettingsGroup + A2ZSettingsTile (${dark ? 'ليلي' : 'فاتح'})',
          (WidgetTester tester) async {
        int taps = 0;
        await tester.pumpWidget(
          _wrap(
            Scaffold(
              body: ListView(
                padding: const EdgeInsets.all(16),
                children: <Widget>[
                  A2ZProfileHeader(
                    name: 'زياد الزبون',
                    phone: '770000001',
                    roleLabel: 'العميل',
                    kyc: 'VERIFIED',
                    balanceLine: '12,500 ر.ي',
                    onTap: () => taps++,
                  ),
                  A2ZSettingsGroup(
                    icon: Icons.tune_rounded,
                    title: 'الإعدادات العامة',
                    subtitle: 'بوابة العميل',
                    tiles: <Widget>[
                      A2ZSettingsTile(
                        icon: Icons.notifications_rounded,
                        title: 'الإشعارات',
                        subtitle: 'كل حركة مالية أو طلب تصل هنا',
                        badge: '3 جديد',
                        onTap: () => taps += 10,
                      ),
                      A2ZSettingsTile(
                        icon: Icons.logout_rounded,
                        title: 'تسجيل الخروج',
                        subtitle: 'الخروج من الحساب',
                        danger: true,
                        onTap: () => taps += 100,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            theme: dark ? A2Z.darkTheme() : A2Z.theme(),
          ),
        );
        expect(find.text('زياد الزبون'), findsOneWidget);
        expect(find.text('770000001'), findsOneWidget);
        expect(find.text('العميل'), findsOneWidget);
        expect(find.text('موثّق ✓'), findsOneWidget);
        expect(find.text('12,500 ر.ي'), findsOneWidget);
        expect(find.text('الإعدادات العامة'), findsOneWidget);
        expect(find.text('الإشعارات'), findsOneWidget);
        expect(find.text('3 جديد'), findsOneWidget);
        expect(find.text('تسجيل الخروج'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.tap(find.text('زياد الزبون'));
        await tester.pump();
        expect(taps, 1);

        await tester.tap(find.text('الإشعارات'));
        await tester.pump();
        expect(taps, 11);

        await tester.tap(find.text('تسجيل الخروج'));
        await tester.pump();
        expect(taps, 111);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }

    testWidgets('A2ZProfileHeader: حالة KYC غير الموثق/قيد المراجعة', (WidgetTester tester) async {
      await tester.pumpWidget(
        _wrap(
          const Scaffold(
            body: Column(
              children: <Widget>[
                A2ZProfileHeader(
                  name: 'أ',
                  phone: '1',
                  roleLabel: 'التاجر',
                  kyc: 'SUBMITTED',
                ),
                A2ZProfileHeader(
                  name: 'ب',
                  phone: '2',
                  roleLabel: 'العميل',
                  kyc: 'NONE',
                ),
              ],
            ),
          ),
          theme: A2Z.darkTheme(),
        ),
      );
      expect(find.text('توثيق قيد المراجعة'), findsOneWidget);
      expect(find.text('غير موثّق'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('A2ZSettingsScaffold: عنوان + إجراءات + محتوى', (WidgetTester tester) async {
      await tester.pumpWidget(
        _wrap(
          A2ZSettingsScaffold(
            title: 'الإعدادات',
            actions: <Widget>[
              IconButton(
                tooltip: 'مساعدة',
                icon: const Icon(Icons.help_outline_rounded),
                onPressed: () {},
              ),
            ],
            children: const <Widget>[
              Text('محتوى الإعدادات'),
            ],
          ),
          theme: A2Z.theme(),
        ),
      );
      expect(find.text('الإعدادات'), findsOneWidget);
      expect(find.text('محتوى الإعدادات'), findsOneWidget);
      expect(find.byTooltip('مساعدة'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });
}
