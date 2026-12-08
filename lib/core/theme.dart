// ============================================================
// A2Z HORIZON — الثيم الرسمي: أزرق فلاتر / Material 3 فاتح
// (مطابق للهوية النهائية لمشروع الويب v15 — primary #1976D2)
// متوافق مع Flutter 3.35+ (أسماء Theme classes الحديثة)
// ============================================================
import 'package:flutter/material.dart';

class A2Z {
  A2Z._();

  // ---------- الألوان الأساسية ----------
  static const Color primary = Color(0xFF1976D2);
  static const Color royalBlue = Color(0xFF1976D2);
  static const Color navyDark = Color(0xFF0A1F44);
  static const Color royalSoft = Color(0xFFE3F2FD);
  static const Color primaryContainer = Color(0xFFD1E4FF);
  static const Color onPrimaryContainer = Color(0xFF0D47A1);
  static const Color secondaryContainer = Color(0xFFE3F2FD);
  static const Color onSecondaryContainer = Color(0xFF0D3C78);

  // ---------- النصوص ----------
  static const Color ink = Color(0xFF1A1C1E);
  static const Color ink1 = Color(0xFF1A1C1E);
  static const Color inkSoft = Color(0xFF45494F);
  static const Color ink2 = Color(0xFF45494F);
  static const Color ink3 = Color(0xFF75797F);
  static const Color muted = Color(0xFF9BA0A6);

  // ---------- دلالية ----------
  static const Color ok = Color(0xFF2E7D32);
  static const Color okSoft = Color(0xFFE7F4EA);
  static const Color warn = Color(0xFFB26A00);
  static const Color warnSoft = Color(0xFFFFF3E0);
  static const Color destructive = Color(0xFFC62828);
  static const Color badSoft = Color(0xFFFDECEA);

  // ---------- الأسطح ----------
  static const Color card = Colors.white;
  static const Color line = Color(0xFFE4E7EC);
  static const Color bg = Color(0xFFF4F6FA);

  // ---------- الألوان الفاخرة والذهبية (Next.js الهوية الرسمية) ----------
  static const Color gold = Color(0xFFD4AF37);
  static const Color goldLight = Color(0xFFFFF0B0);
  static const Color goldDark = Color(0xFFAA771C);
  static const Color nightBg = Color(0xFF0A192F);
  static const Color nightCard = Color(0xFF0F2B48);
  static const Color nightCard2 = Color(0xFF153A60);
  static const Color nightBorder = Color(0x606090D0); // rgba(96,144,208,0.38)
  static const Color nightNav = Color(0xF00D2744);

  // ---------- التدرجات (تُستعمل const في الواجهات) ----------
  static const Color gradA = Color(0xFF1E88E5);
  static const Color gradB = Color(0xFF1565C0);
  static const Color gradC = Color(0xFF0D47A1);
  static const LinearGradient brandGradient = LinearGradient(
    colors: [gradA, gradB, gradC],
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
  );
  static const LinearGradient goldGradient = LinearGradient(
    colors: [goldLight, gold, goldDark],
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
  );
  static const LinearGradient balanceCardGradient = LinearGradient(
    colors: [Color(0xFF1E88E5), Color(0xFF1565C0), Color(0xFF0D47A1)],
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
  );
  static const LinearGradient royalBlueGradient = LinearGradient(
    colors: [Color(0xFF1E88E5), Color(0xFF1976D2), Color(0xFF0D47A1)],
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
  );

  // ---------- الزوايا (M3) ----------
  static const double rSm = 8;
  static const double rMd = 12;
  static const double rLg = 16;
  static const double rXl = 24;

  // ---------- مساعدات وعية بالوضع الليلي ----------
  // استخدمها في كل الواجهات بدل الألوان الثابتة (أبيض/كحلي) حتى يعمل
  // الوضع الليلي بتباين صحيح في كل الشاشات.
  static Color surfaceOf(BuildContext c) => Theme.of(c).colorScheme.surface;
  // خلفية الصفحة (scaffold) — تتكيف فاتح/ليلي
  static Color bgOf(BuildContext c) => Theme.of(c).scaffoldBackgroundColor;
  static Color inkOf(BuildContext c) => Theme.of(c).colorScheme.onSurface;
  static Color inkSoftOf(BuildContext c) => Theme.of(c).colorScheme.onSurfaceVariant;
  static Color ink3Of(BuildContext c) =>
      Theme.of(c).colorScheme.onSurfaceVariant.withValues(alpha: 0.80);
  static Color mutedOf(BuildContext c) =>
      Theme.of(c).colorScheme.onSurfaceVariant.withValues(alpha: 0.62);
  static Color lineOf(BuildContext c) => Theme.of(c).colorScheme.outline;
  static Color softBgOf(BuildContext c) => Theme.of(c)
      .colorScheme
      .surfaceContainerHighest
      .withValues(alpha: 0.55);

  // ألوان دلالية متكيفة: تفتح في الوضع الليلي للحفاظ على التباين
  static Color okOf(BuildContext c) =>
      Theme.of(c).brightness == Brightness.dark ? const Color(0xFF4ADE80) : ok;
  static Color warnOf(BuildContext c) =>
      Theme.of(c).brightness == Brightness.dark ? const Color(0xFFFBBF24) : warn;
  static Color destructiveOf(BuildContext c) =>
      Theme.of(c).brightness == Brightness.dark
          ? const Color(0xFFF87171)
          : destructive;
  static Color okSoftOf(BuildContext c) =>
      Theme.of(c).brightness == Brightness.dark
          ? const Color(0xFF4ADE80).withValues(alpha: 0.14)
          : okSoft;
  static Color warnSoftOf(BuildContext c) =>
      Theme.of(c).brightness == Brightness.dark
          ? const Color(0xFFFBBF24).withValues(alpha: 0.13)
          : warnSoft;
  static Color badSoftOf(BuildContext c) =>
      Theme.of(c).brightness == Brightness.dark
          ? const Color(0xFFF87171).withValues(alpha: 0.13)
          : badSoft;
  static Color primaryOf(BuildContext c) => Theme.of(c).colorScheme.primary;
  // أزرق ملكي للنص فوق الأسطح الداكنة (فاتح) وفوق الفاتحة (رسمي)
  static Color brandTextOf(BuildContext c) =>
      Theme.of(c).brightness == Brightness.dark
          ? const Color(0xFF90CAF9)
          : gradB;

  static ThemeData theme() {
    const ColorScheme cs = ColorScheme(
      brightness: Brightness.light,
      primary: primary,
      onPrimary: Colors.white,
      primaryContainer: primaryContainer,
      onPrimaryContainer: onPrimaryContainer,
      secondary: Color(0xFF00838F),
      onSecondary: Colors.white,
      secondaryContainer: secondaryContainer,
      onSecondaryContainer: onSecondaryContainer,
      tertiary: Color(0xFF6A1B9A),
      onTertiary: Colors.white,
      error: destructive,
      onError: Colors.white,
      errorContainer: badSoft,
      onErrorContainer: destructive,
      surface: Colors.white,
      onSurface: ink,
      surfaceContainerHighest: Color(0xFFEDF0F5),
      onSurfaceVariant: inkSoft,
      outline: line,
      outlineVariant: line,
      shadow: Color(0x1F000000),
      inverseSurface: Color(0xFF2A2C2E),
      onInverseSurface: Color(0xFFF1F0F4),
    );

    return ThemeData(
      useMaterial3: true,
      fontFamily: 'A2Z',
      colorScheme: cs,
      scaffoldBackgroundColor: bg,
      appBarTheme: const AppBarThemeData(
        centerTitle: true,
        backgroundColor: bg,
        surfaceTintColor: Colors.transparent,
        foregroundColor: ink,
        elevation: 0,
        scrolledUnderElevation: 0.8,
        titleTextStyle: TextStyle(
          fontSize: 16.5,
          fontWeight: FontWeight.w800,
          color: ink,
        ),
      ),
      cardTheme: const CardThemeData(
        elevation: 0,
        color: card,
        surfaceTintColor: Colors.transparent,
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(rLg)),
          side: BorderSide(color: line),
        ),
      ),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: primary, width: 2),
        ),
        labelStyle: const TextStyle(color: ink3, fontSize: 13.5),
        hintStyle: const TextStyle(color: muted, fontSize: 13.5),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: Colors.white,
        side: const BorderSide(color: line),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        labelStyle: const TextStyle(fontSize: 12.5, color: inkSoft),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        indicatorColor: primaryContainer,
        elevation: 0,
        height: 68,
        iconTheme: WidgetStateProperty.resolveWith<IconThemeData?>(
          (Set<WidgetState> states) {
            if (states.contains(WidgetState.selected)) {
              return const IconThemeData(color: primary, size: 24);
            }
            return IconThemeData(color: Colors.grey.shade600, size: 24);
          },
        ),
        labelTextStyle: WidgetStateProperty.resolveWith<TextStyle?>(
          (Set<WidgetState> states) {
            if (states.contains(WidgetState.selected)) {
              return const TextStyle(
                  fontSize: 11.5, fontWeight: FontWeight.w800, color: primary);
            }
            return const TextStyle(
                fontSize: 11.5, fontWeight: FontWeight.w600, color: ink3);
          },
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 50),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle:
              const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
          backgroundColor: primary,
          foregroundColor: Colors.white,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 50),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          side: const BorderSide(color: line),
          foregroundColor: inkSoft,
          textStyle:
              const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: primary,
          textStyle:
              const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: ink,
        contentTextStyle: const TextStyle(color: Colors.white, fontSize: 13.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      // v15.4.1: ثيم التابات الموحد — إصلاح نمطي لتابات كانت بيضاء على خلفية فاتحة
      tabBarTheme: const TabBarThemeData(
        labelColor: primary,
        unselectedLabelColor: ink3,
        indicatorColor: primary,
        dividerColor: line,
        labelStyle: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
        unselectedLabelStyle: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
      dividerTheme: const DividerThemeData(color: line, thickness: 1),
      listTileTheme: const ListTileThemeData(
        iconColor: inkSoft,
        contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        showDragHandle: true,
      ),
      dialogTheme: const DialogThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(24)),
        ),
        titleTextStyle: TextStyle(
            fontSize: 17, fontWeight: FontWeight.w800, color: ink),
        contentTextStyle: TextStyle(fontSize: 14, color: inkSoft, height: 1.5),
      ),
    );
  }

  // ============================================================
  // الوضع الليلي الفاخر (إصلاح زر الثيم: ثيم داكن حقيقي بهوية A2Z)
  // ليل ملكي: navy داكن + ذهبي + أزرق ملكي مضيء — نفس هوية شاشة الدخول
  // ============================================================
  static ThemeData darkTheme() {
    const ColorScheme cs = ColorScheme(
      brightness: Brightness.dark,
      primary: Color(0xFF64B5F6),
      onPrimary: Color(0xFF0A192F),
      primaryContainer: Color(0xFF1E3A5F),
      onPrimaryContainer: Color(0xFFD6E9FF),
      secondary: Color(0xFF4DD0C4),
      onSecondary: Color(0xFF0A192F),
      secondaryContainer: Color(0xFF103B45),
      onSecondaryContainer: Color(0xFFB2EBF2),
      tertiary: Color(0xFFCE93D8),
      onTertiary: Color(0xFF0A192F),
      error: Color(0xFFEF9A9A),
      onError: Color(0xFF3B0A0A),
      errorContainer: Color(0xFF4A1A18),
      onErrorContainer: Color(0xFFFDECEA),
      surface: nightCard,
      onSurface: Color(0xFFF2F7FF),
      surfaceContainerHighest: nightCard2,
      onSurfaceVariant: Color(0xFFC9D7EC),
      outline: nightBorder,
      outlineVariant: nightBorder,
      shadow: Color(0x40000000),
      inverseSurface: Color(0xFFEAF1FB),
      onInverseSurface: Color(0xFF0A192F),
    );

    return ThemeData(
      useMaterial3: true,
      fontFamily: 'A2Z',
      colorScheme: cs,
      scaffoldBackgroundColor: nightBg,
      appBarTheme: const AppBarThemeData(
        centerTitle: true,
        backgroundColor: nightBg,
        surfaceTintColor: Colors.transparent,
        foregroundColor: Color(0xFFEAF1FB),
        elevation: 0,
        scrolledUnderElevation: 0.8,
        titleTextStyle: TextStyle(
          fontSize: 16.5,
          fontWeight: FontWeight.w800,
          color: Color(0xFFEAF1FB),
        ),
      ),
      cardTheme: const CardThemeData(
        elevation: 0,
        color: nightCard,
        surfaceTintColor: Colors.transparent,
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(rLg)),
          side: BorderSide(color: nightBorder),
        ),
      ),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: nightCard,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: nightBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: nightBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFF64B5F6), width: 2),
        ),
        labelStyle: const TextStyle(color: Color(0xFF9FB3D1), fontSize: 13.5),
        hintStyle: const TextStyle(color: Color(0xFF7C92B4), fontSize: 13.5),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: nightCard2,
        side: const BorderSide(color: nightBorder),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        labelStyle: const TextStyle(fontSize: 12.5, color: Color(0xFFD5E2F5)),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: const Color(0xFF0D2744),
        surfaceTintColor: Colors.transparent,
        indicatorColor: const Color(0xFF1E3A5F),
        elevation: 0,
        height: 68,
        iconTheme: WidgetStateProperty.resolveWith<IconThemeData?>(
          (Set<WidgetState> states) {
            if (states.contains(WidgetState.selected)) {
              return const IconThemeData(color: Color(0xFF90CAF9), size: 24);
            }
            return const IconThemeData(color: Color(0xFF8FA3C0), size: 24);
          },
        ),
        labelTextStyle: WidgetStateProperty.resolveWith<TextStyle?>(
          (Set<WidgetState> states) {
            if (states.contains(WidgetState.selected)) {
              return const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF90CAF9));
            }
            return const TextStyle(
                fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFF8FA3C0));
          },
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 50),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle:
              const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
          backgroundColor: const Color(0xFF1E88E5),
          foregroundColor: Colors.white,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 50),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          side: const BorderSide(color: nightBorder),
          foregroundColor: const Color(0xFFD5E2F5),
          textStyle:
              const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: const Color(0xFF90CAF9),
          textStyle:
              const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: nightCard2,
        contentTextStyle:
            const TextStyle(color: Color(0xFFEAF1FB), fontSize: 13.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      // v15.4.1: ثيم التابات الموحد للوضع الليلي
      tabBarTheme: const TabBarThemeData(
        labelColor: Color(0xFF90CAF9),
        unselectedLabelColor: Color(0xFF8FA3C0),
        indicatorColor: Color(0xFF90CAF9),
        dividerColor: nightBorder,
        labelStyle: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
        unselectedLabelStyle: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
      dividerTheme: const DividerThemeData(color: nightBorder, thickness: 1),
      listTileTheme: const ListTileThemeData(
        iconColor: Color(0xFFC9D7EC),
        contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 2),
        titleTextStyle: TextStyle(color: Color(0xFFF2F7FF), fontSize: 14, fontWeight: FontWeight.w700),
        subtitleTextStyle: TextStyle(color: Color(0xFFAFC2DE), fontSize: 12),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: nightCard,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        showDragHandle: true,
      ),
      dialogTheme: const DialogThemeData(
        backgroundColor: nightCard,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(24)),
        ),
        titleTextStyle: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: Color(0xFFEAF1FB)),
        contentTextStyle: TextStyle(
            fontSize: 14, color: Color(0xFFB9C7DC), height: 1.5),
      ),
    );
  }
}
