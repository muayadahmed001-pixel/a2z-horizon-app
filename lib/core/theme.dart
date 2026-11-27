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
}
