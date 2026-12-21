// ============================================================
// A2Z HORIZON — الثيم الرسمي: أزرق فلاتر / Material 3 فاتح + ليلي
// (مطابق للهوية النهائية لمشروع الويب v15 — primary #1976D2)
// A2Z Design Language 2.0: رموز تصميم (مسافات/زوايا/ظلال/خط/حركة)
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

  // ---------- دلالية 2.0 (فاتح/ليلي) ----------
  static const Color success = Color(0xFF16A36A);
  static const Color successSoft = Color(0xFFE7F7F0);
  static const Color warning = Color(0xFFD97706);
  static const Color warningSoft = Color(0xFFFFF4E5);
  static const Color danger = Color(0xFFDC2626);
  static const Color dangerSoft = Color(0xFFFDECEC);
  static const Color info = Color(0xFF1976D2);
  static const Color infoSoft = Color(0xFFE8F1FB);

  static Color successOf(BuildContext c) => A2ZTokens.of(c).success;
  static Color successSoftOf(BuildContext c) => A2ZTokens.of(c).successSoft;
  static Color warningOf(BuildContext c) => A2ZTokens.of(c).warning;
  static Color warningSoft2Of(BuildContext c) => A2ZTokens.of(c).warningSoft;
  static Color dangerOf(BuildContext c) => A2ZTokens.of(c).danger;
  static Color dangerSoftOf(BuildContext c) => A2ZTokens.of(c).dangerSoft;
  static Color infoOf(BuildContext c) => A2ZTokens.of(c).info;
  static Color infoSoftOf(BuildContext c) => A2ZTokens.of(c).infoSoft;

  // ---------- البرتقالي التجاري (متجر/تاجر) ----------
  static Color commerceOf(BuildContext c) => A2ZTokens.of(c).commerce;
  static Color commerceDeepOf(BuildContext c) => A2ZTokens.of(c).commerceDeep;
  static Color commerceSoftOf(BuildContext c) => A2ZTokens.of(c).commerceSoft;
  static Color commerceBorderOf(BuildContext c) => A2ZTokens.of(c).commerceBorder;
  static Color onCommerceOf(BuildContext c) => A2ZTokens.of(c).onCommerce;
  static LinearGradient commerceGradientOf(BuildContext c) =>
      Theme.of(c).brightness == Brightness.dark
          ? A2ZBrand.ctaGradientDark
          : A2ZBrand.ctaGradient;

  // ---------- ظلال متكيفة ----------
  static List<BoxShadow> shadowCardOf(BuildContext c) =>
      A2ZTokens.of(c).shadowCard;
  static List<BoxShadow> shadowRaisedOf(BuildContext c) =>
      A2ZTokens.of(c).shadowRaised;
  static List<BoxShadow> shadowFloatingOf(BuildContext c) =>
      A2ZTokens.of(c).shadowFloating;

  // ============================================================
  // الثيم — فاتح وليلي من نفس المصدر (ضمان اتساق كل المكوّنات)
  // ============================================================
  static const ColorScheme _lightScheme = ColorScheme(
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

  static const ColorScheme _darkScheme = ColorScheme(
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

  static ThemeData theme() => _build(dark: false);

  static ThemeData darkTheme() => _build(dark: true);

  static ThemeData _build({required bool dark}) {
    final ColorScheme cs = dark ? _darkScheme : _lightScheme;
    final Color bgColor = dark ? nightBg : bg;
    final Color surface = dark ? nightCard : card;
    final Color surfaceAlt = dark ? nightCard2 : const Color(0xFFEDF0F5);
    final Color border = dark ? nightBorder : line;
    final Color inkColor = dark ? const Color(0xFFF2F7FF) : ink;
    final Color inkSoftColor = dark ? const Color(0xFFC9D7EC) : inkSoft;
    final Color ink3Color = dark ? const Color(0xFF9FB3D1) : ink3;
    final Color mutedColor = dark ? const Color(0xFF7C92B4) : muted;
    final Color primaryColor = cs.primary;
    final Color onPrimaryColor = cs.onPrimary;
    final Color headerColor = dark ? const Color(0xFFEAF1FB) : ink;
    final A2ZTokens tokens = dark ? A2ZTokens.dark : A2ZTokens.light;

    return ThemeData(
      useMaterial3: true,
      fontFamily: 'A2Z',
      colorScheme: cs,
      scaffoldBackgroundColor: bgColor,
      canvasColor: surface,
      cardColor: surface,
      dividerColor: border,
      disabledColor: ink3Color.withValues(alpha: 0.38),
      hintColor: mutedColor,
      splashColor: primaryColor.withValues(alpha: 0.08),
      highlightColor: primaryColor.withValues(alpha: 0.04),
      visualDensity: VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      extensions: <ThemeExtension<dynamic>>[tokens],
      iconTheme: IconThemeData(color: inkSoftColor, size: 22),
      primaryIconTheme: IconThemeData(color: onPrimaryColor, size: 22),
      appBarTheme: AppBarThemeData(
        centerTitle: true,
        backgroundColor: bgColor,
        surfaceTintColor: Colors.transparent,
        foregroundColor: headerColor,
        elevation: 0,
        scrolledUnderElevation: 0.8,
        toolbarHeight: 56,
        iconTheme: IconThemeData(color: headerColor, size: 22),
        actionsIconTheme: IconThemeData(color: headerColor, size: 22),
        titleTextStyle: TextStyle(
          fontSize: 16.5,
          fontWeight: FontWeight.w800,
          color: headerColor,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: surface,
        surfaceTintColor: Colors.transparent,
        shadowColor: tokens.shadowCard.first.color,
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.all(Radius.circular(rLg)),
          side: BorderSide(color: border),
        ),
      ),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: surface,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: border),
        ),
        disabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: border.withValues(alpha: 0.5)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: primaryColor, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: cs.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: cs.error, width: 2),
        ),
        labelStyle: TextStyle(color: ink3Color, fontSize: 13.5),
        floatingLabelStyle: TextStyle(color: primaryColor, fontSize: 13.5),
        hintStyle: TextStyle(color: mutedColor, fontSize: 13.5),
        errorStyle: TextStyle(color: cs.error, fontSize: 11.5, height: 1.35),
        helperStyle: TextStyle(color: ink3Color, fontSize: 11.5),
        counterStyle: TextStyle(color: ink3Color, fontSize: 11),
        prefixIconColor: ink3Color,
        suffixIconColor: ink3Color,
        prefixStyle: TextStyle(color: inkColor, fontSize: 13.5),
        suffixStyle: TextStyle(color: ink3Color, fontSize: 13.5),
        iconColor: ink3Color,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surface,
        selectedColor: primaryColor,
        secondarySelectedColor: cs.primaryContainer,
        checkmarkColor: onPrimaryColor,
        side: BorderSide(color: border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        labelStyle: TextStyle(fontSize: 12.5, color: inkSoftColor),
        secondaryLabelStyle: TextStyle(fontSize: 12.5, color: onPrimaryColor),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: dark ? cs.primaryContainer : primaryContainer,
        elevation: 0,
        height: 68,
        iconTheme: WidgetStateProperty.resolveWith<IconThemeData?>(
          (Set<WidgetState> states) {
            if (states.contains(WidgetState.selected)) {
              return IconThemeData(color: primaryColor, size: 24);
            }
            return IconThemeData(color: ink3Color, size: 24);
          },
        ),
        labelTextStyle: WidgetStateProperty.resolveWith<TextStyle?>(
          (Set<WidgetState> states) {
            if (states.contains(WidgetState.selected)) {
              return TextStyle(
                  fontSize: 11.5, fontWeight: FontWeight.w800, color: primaryColor);
            }
            return TextStyle(
                fontSize: 11.5, fontWeight: FontWeight.w600, color: ink3Color);
          },
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 50),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle:
              const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
          backgroundColor: dark ? const Color(0xFF1E88E5) : primary,
          foregroundColor: Colors.white,
          disabledBackgroundColor: surfaceAlt,
          disabledForegroundColor: ink3Color,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          minimumSize: const Size(0, 50),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle:
              const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
          backgroundColor: surface,
          foregroundColor: primaryColor,
          elevation: 1,
          shadowColor: tokens.shadowCard.first.color,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 50),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          side: BorderSide(color: border),
          foregroundColor: inkSoftColor,
          textStyle:
              const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: dark ? const Color(0xFF90CAF9) : primary,
          textStyle:
              const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.all(12),
          foregroundColor: inkSoftColor,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: dark ? nightCard2 : ink,
        contentTextStyle: TextStyle(
            color: dark ? const Color(0xFFEAF1FB) : Colors.white,
            fontSize: 13.5,
            height: 1.4),
        actionTextColor: dark ? const Color(0xFF90CAF9) : const Color(0xFF90CAF9),
        elevation: 6,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: dark ? const Color(0xFF90CAF9) : primary,
        unselectedLabelColor: ink3Color,
        indicatorColor: dark ? const Color(0xFF90CAF9) : primary,
        dividerColor: border,
        labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
        unselectedLabelStyle:
            const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
      dividerTheme: DividerThemeData(color: border, thickness: 1, space: 1),
      listTileTheme: ListTileThemeData(
        iconColor: inkSoftColor,
        textColor: inkColor,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
        titleTextStyle:
            TextStyle(color: inkColor, fontSize: 14, fontWeight: FontWeight.w700),
        subtitleTextStyle:
            TextStyle(color: inkSoftColor, fontSize: 12, height: 1.4),
        leadingAndTrailingTextStyle:
            TextStyle(color: ink3Color, fontSize: 12),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        modalBackgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shadowColor: tokens.shadowFloating.first.color,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        showDragHandle: true,
        dragHandleColor: ink3Color.withValues(alpha: 0.35),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shadowColor: tokens.shadowFloating.first.color,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(24)),
          side: BorderSide(color: border.withValues(alpha: dark ? 1 : 0.6)),
        ),
        titleTextStyle: TextStyle(
            fontSize: 17, fontWeight: FontWeight.w800, color: inkColor),
        contentTextStyle:
            TextStyle(fontSize: 14, color: inkSoftColor, height: 1.5),
      ),
      checkboxTheme: CheckboxThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        side: BorderSide(color: border, width: 1.4),
        fillColor: WidgetStateProperty.resolveWith<Color?>(
          (Set<WidgetState> states) {
            if (states.contains(WidgetState.disabled)) {
              return surfaceAlt;
            }
            if (states.contains(WidgetState.selected)) {
              return primaryColor;
            }
            return Colors.transparent;
          },
        ),
        checkColor: WidgetStatePropertyAll<Color>(onPrimaryColor),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith<Color?>(
          (Set<WidgetState> states) {
            if (states.contains(WidgetState.disabled)) {
              return ink3Color.withValues(alpha: 0.38);
            }
            if (states.contains(WidgetState.selected)) {
              return primaryColor;
            }
            return border;
          },
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith<Color?>(
          (Set<WidgetState> states) {
            if (states.contains(WidgetState.disabled)) {
              return ink3Color.withValues(alpha: 0.5);
            }
            if (states.contains(WidgetState.selected)) {
              return onPrimaryColor;
            }
            return dark ? const Color(0xFF9FB3D1) : Colors.white;
          },
        ),
        trackColor: WidgetStateProperty.resolveWith<Color?>(
          (Set<WidgetState> states) {
            if (states.contains(WidgetState.disabled)) {
              return surfaceAlt;
            }
            if (states.contains(WidgetState.selected)) {
              return primaryColor;
            }
            return dark ? const Color(0xFF2A3F5C) : const Color(0xFFD5DBE3);
          },
        ),
        trackOutlineColor: WidgetStatePropertyAll<Color>(
          dark ? Colors.white.withValues(alpha: 0.10) : Colors.transparent,
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        shadowColor: tokens.shadowFloating.first.color,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: border),
        ),
        textStyle:
            TextStyle(color: inkColor, fontSize: 14, fontWeight: FontWeight.w600),
      ),
      tooltipTheme: TooltipThemeData(
        waitDuration: const Duration(milliseconds: 400),
        decoration: BoxDecoration(
          color: dark ? nightCard2 : ink,
          borderRadius: BorderRadius.circular(8),
          border: dark ? Border.all(color: nightBorder) : null,
        ),
        textStyle: TextStyle(
          color: dark ? const Color(0xFFEAF1FB) : Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: primaryColor,
        linearTrackColor: surfaceAlt,
        circularTrackColor: surfaceAlt,
        linearMinHeight: 6,
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        headerBackgroundColor: primaryColor,
        headerForegroundColor: onPrimaryColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        todayForegroundColor: WidgetStatePropertyAll<Color>(primaryColor),
        dayForegroundColor: WidgetStateProperty.resolveWith<Color?>(
          (Set<WidgetState> states) {
            if (states.contains(WidgetState.selected)) return onPrimaryColor;
            return inkColor;
          },
        ),
        dayBackgroundColor: WidgetStateProperty.resolveWith<Color?>(
          (Set<WidgetState> states) {
            if (states.contains(WidgetState.selected)) return primaryColor;
            return null;
          },
        ),
        yearForegroundColor: WidgetStateProperty.resolveWith<Color?>(
          (Set<WidgetState> states) {
            if (states.contains(WidgetState.selected)) return onPrimaryColor;
            return inkColor;
          },
        ),
        yearBackgroundColor: WidgetStateProperty.resolveWith<Color?>(
          (Set<WidgetState> states) {
            if (states.contains(WidgetState.selected)) return primaryColor;
            return null;
          },
        ),
        rangeSelectionBackgroundColor: primaryColor.withValues(alpha: 0.18),
      ),
      timePickerTheme: TimePickerThemeData(
        backgroundColor: surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        dialBackgroundColor: surfaceAlt,
        dialHandColor: primaryColor,
        dialTextColor: inkColor,
        entryModeIconColor: primaryColor,
        hourMinuteTextColor: inkColor,
        hourMinuteColor: surfaceAlt,
        dayPeriodTextColor: inkColor,
        dayPeriodColor: surfaceAlt,
        helpTextStyle: TextStyle(
            color: inkSoftColor, fontSize: 12, fontWeight: FontWeight.w700),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: primaryColor,
        inactiveTrackColor: surfaceAlt,
        thumbColor: primaryColor,
        overlayColor: primaryColor.withValues(alpha: 0.12),
        trackHeight: 4,
        valueIndicatorColor: primaryColor,
        valueIndicatorTextStyle: TextStyle(color: onPrimaryColor, fontSize: 12),
      ),
      bottomAppBarTheme: BottomAppBarThemeData(
        color: surface,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        height: 64,
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: primaryColor,
        foregroundColor: onPrimaryColor,
        elevation: 2,
        focusElevation: 2,
        hoverElevation: 3,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      drawerTheme: DrawerThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 1,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.horizontal(left: Radius.circular(24)),
        ),
      ),
      badgeTheme: BadgeThemeData(
        backgroundColor: cs.error,
        textColor: cs.onError,
        smallSize: 6,
        largeSize: 16,
        textStyle: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thumbColor:
            WidgetStatePropertyAll<Color>(inkSoftColor.withValues(alpha: 0.35)),
        radius: const Radius.circular(8),
        thickness: const WidgetStatePropertyAll<double>(6),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith<Color?>(
            (Set<WidgetState> states) {
              if (states.contains(WidgetState.selected)) {
                return cs.primaryContainer;
              }
              return surface;
            },
          ),
          foregroundColor: WidgetStateProperty.resolveWith<Color?>(
            (Set<WidgetState> states) {
              if (states.contains(WidgetState.selected)) {
                return cs.onPrimaryContainer;
              }
              return inkSoftColor;
            },
          ),
          side: WidgetStatePropertyAll<BorderSide>(BorderSide(color: border)),
          textStyle: const WidgetStatePropertyAll<TextStyle>(
            TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
          ),
        ),
      ),
      menuTheme: MenuThemeData(
        style: MenuStyle(
          backgroundColor: WidgetStatePropertyAll<Color>(surface),
          surfaceTintColor:
              const WidgetStatePropertyAll<Color>(Colors.transparent),
          elevation: const WidgetStatePropertyAll<double>(8),
          shape: WidgetStatePropertyAll<OutlinedBorder>(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: border),
            ),
          ),
        ),
      ),
      dropdownMenuTheme: DropdownMenuThemeData(
        textStyle:
            TextStyle(color: inkColor, fontSize: 14, fontWeight: FontWeight.w600),
        menuStyle: MenuStyle(
          backgroundColor: WidgetStatePropertyAll<Color>(surface),
          shape: WidgetStatePropertyAll<OutlinedBorder>(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
        ),
      ),
      bannerTheme: MaterialBannerThemeData(
        backgroundColor: tokens.warningSoft,
        contentTextStyle: TextStyle(color: inkColor, fontSize: 13.5, height: 1.4),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: primaryColor,
        selectionColor: primaryColor.withValues(alpha: 0.25),
        selectionHandleColor: primaryColor,
      ),
    );
  }
}

// ============================================================
// رموز التصميم — A2Z Design Language 2.0
// ============================================================

/// سلم المسافات الرسمي: 4 / 8 / 12 / 16 / 20 / 24 / 32.
/// استخدم هذه القيم بدل الأرقام المتناثرة داخل الشاشات.
class A2ZSpace {
  A2ZSpace._();

  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
  static const double xxxl = 32;

  static const double s4 = 4;
  static const double s8 = 8;
  static const double s12 = 12;
  static const double s16 = 16;
  static const double s20 = 20;
  static const double s24 = 24;
  static const double s32 = 32;

  /// حشوة أفقية موحدة لصفحات التطبيق.
  static const EdgeInsets page = EdgeInsets.symmetric(horizontal: lg);
  /// حشوة بطاقة موحدة.
  static const EdgeInsets card = EdgeInsets.all(lg);
  /// حشوة داخلية مضغوطة للعناصر الصغيرة.
  static const EdgeInsets tight = EdgeInsets.symmetric(horizontal: md, vertical: sm);

  static const SizedBox gap4 = SizedBox(height: s4, width: s4);
  static const SizedBox gap8 = SizedBox(height: s8, width: s8);
  static const SizedBox gap12 = SizedBox(height: s12, width: s12);
  static const SizedBox gap16 = SizedBox(height: s16, width: s16);
}

/// سلم الزوايا الرسمي: 10 / 14 / 16 / 20 / 28 / كامل.
class A2ZRadius {
  A2ZRadius._();

  static const double sm = 10;
  static const double md = 14;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 28;
  static const double full = 999;

  static const BorderRadius bSm = BorderRadius.all(Radius.circular(sm));
  static const BorderRadius bMd = BorderRadius.all(Radius.circular(md));
  static const BorderRadius bLg = BorderRadius.all(Radius.circular(lg));
  static const BorderRadius bXl = BorderRadius.all(Radius.circular(xl));
  static const BorderRadius bXxl = BorderRadius.all(Radius.circular(xxl));
  static const BorderRadius bFull = BorderRadius.all(Radius.circular(full));

  /// زوايا علوية للورقات السفلية.
  static const BorderRadius sheetTop =
      BorderRadius.vertical(top: Radius.circular(xxl));

  static BorderRadius all(double r) => BorderRadius.circular(r);
}

/// الظلال الثلاثة الرسمية فقط: بطاقة / بارزة / عائمة.
/// تتكيف تلقائياً مع الوضع الفاتح والليلي عبر [A2ZTokens].
class A2ZShadow {
  A2ZShadow._();

  static List<BoxShadow> card(BuildContext c) => A2ZTokens.of(c).shadowCard;
  static List<BoxShadow> raised(BuildContext c) => A2ZTokens.of(c).shadowRaised;
  static List<BoxShadow> floating(BuildContext c) =>
      A2ZTokens.of(c).shadowFloating;
}

/// هوية الأسطح التجارية (المتجر / التاجر / CTA الشراء).
/// v16.40 (بلاغ العميل «لون برتقالي عند عرض المنتجات»): كانت «هوية برتقالية
/// تجارية» كاملة (FF4D00 وعائلتها) دخيلة على هوية A2Z الرسمية (الأزرق
/// الملكي/الكحلي/الذهبي من Next.js). وُحّدت على الأزرق الملكي: التباين مع
/// النص الأبيض محفوظ (onCommerce أبيض) فلا تغيير في أي مكوّن.
class A2ZBrand {
  A2ZBrand._();

  // فاتح — عائلة الأزرق الملكي من الهوية
  static const Color primaryCommerce = Color(0xFF1565C0); // A2Z.gradB
  static const Color deep = Color(0xFF0D47A1); // A2Z.gradC
  static const Color soft = Color(0xFFE3F2FD); // A2Z.royalSoft
  static const Color border = Color(0xFF90CAF9); // أزرق فاتح للحدود
  static const Color gradientStart = Color(0xFF1E88E5); // A2Z.gradA
  static const Color gradientEnd = Color(0xFF0D47A1); // A2Z.gradC

  // ليلي (نسخ مضيئة للتباين على الأسطح الداكنة)
  static const Color primaryCommerceDark = Color(0xFF90CAF9);
  static const Color deepDark = Color(0xFF60A5FA);
  static const Color softDark = Color(0x2E1565C0);
  static const Color borderDark = Color(0x6690CAF9);

  static const LinearGradient ctaGradient = LinearGradient(
    colors: [gradientStart, gradientEnd],
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
  );
  static const LinearGradient ctaGradientDark = LinearGradient(
    colors: [primaryCommerceDark, gradientStart],
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
  );
}

/// تدرّج الخط الرسمي: Display 28 / H1 22 / H2 18 / H3 15 / Body 14 / Small 12 / Caption 10.5.
/// دوال جاهزة تراعي الثيم وتُبقي الخط `A2Z` كما هو.
class A2ZType {
  A2ZType._();

  static const double displaySize = 28;
  static const double h1Size = 22;
  static const double h2Size = 18;
  static const double h3Size = 15;
  static const double bodySize = 14;
  static const double smallSize = 12;
  static const double captionSize = 10.5;

  static TextStyle display(BuildContext c, {Color? color, FontWeight? weight}) =>
      _s(c, displaySize, weight ?? FontWeight.w900, 1.2, color);
  static TextStyle h1(BuildContext c, {Color? color, FontWeight? weight}) =>
      _s(c, h1Size, weight ?? FontWeight.w900, 1.25, color);
  static TextStyle h2(BuildContext c, {Color? color, FontWeight? weight}) =>
      _s(c, h2Size, weight ?? FontWeight.w800, 1.3, color);
  static TextStyle h3(BuildContext c, {Color? color, FontWeight? weight}) =>
      _s(c, h3Size, weight ?? FontWeight.w800, 1.4, color);
  static TextStyle body(BuildContext c, {Color? color, FontWeight? weight}) =>
      _s(c, bodySize, weight ?? FontWeight.w500, 1.5, color);
  static TextStyle small(BuildContext c, {Color? color, FontWeight? weight}) =>
      _s(c, smallSize, weight ?? FontWeight.w500, 1.45, color);
  static TextStyle caption(BuildContext c, {Color? color, FontWeight? weight}) =>
      _s(c, captionSize, weight ?? FontWeight.w600, 1.35, color);

  /// نمط من سلم الأحجام مباشرة (للحالات الخاصة).
  static TextStyle of(
    BuildContext c,
    double size, {
    FontWeight weight = FontWeight.w500,
    double height = 1.45,
    Color? color,
  }) =>
      _s(c, size, weight, height, color);

  static TextStyle _s(
    BuildContext c,
    double size,
    FontWeight weight,
    double height,
    Color? color,
  ) =>
      TextStyle(
        fontSize: size,
        fontWeight: weight,
        height: height,
        color: color ?? Theme.of(c).colorScheme.onSurface,
      );
}

/// الحركة: 150–250ms بمنحنى easeOutCubic، مع احترام `disableAnimations`.
class A2ZMotion {
  A2ZMotion._();

  static const Duration fast = Duration(milliseconds: 150);
  static const Duration base = Duration(milliseconds: 200);
  static const Duration slow = Duration(milliseconds: 250);
  static const Curve curve = Curves.easeOutCubic;

  /// هل يطلب النظام تقليل الحركة؟
  static bool reduced(BuildContext c) {
    final MediaQueryData? mq = MediaQuery.maybeOf(c);
    return mq?.disableAnimations ?? false;
  }

  /// مدة آمنة: صفر عند تعطيل الحركة.
  static Duration durationOf(BuildContext c, [Duration duration = base]) =>
      reduced(c) ? Duration.zero : duration;

  /// منحنى آمن: خطي عند تعطيل الحركة.
  static Curve curveOf(BuildContext c) =>
      reduced(c) ? Curves.linear : curve;
}

/// ألوان رموز التصميم المحسوبة حسب الوضع — متاحة عبر `Theme.of(context).extension`.
class A2ZTokens extends ThemeExtension<A2ZTokens> {
  const A2ZTokens({
    required this.success,
    required this.successSoft,
    required this.warning,
    required this.warningSoft,
    required this.danger,
    required this.dangerSoft,
    required this.info,
    required this.infoSoft,
    required this.commerce,
    required this.commerceDeep,
    required this.commerceSoft,
    required this.commerceBorder,
    required this.onCommerce,
    required this.shadowCard,
    required this.shadowRaised,
    required this.shadowFloating,
  });

  final Color success;
  final Color successSoft;
  final Color warning;
  final Color warningSoft;
  final Color danger;
  final Color dangerSoft;
  final Color info;
  final Color infoSoft;
  final Color commerce;
  final Color commerceDeep;
  final Color commerceSoft;
  final Color commerceBorder;
  final Color onCommerce;
  final List<BoxShadow> shadowCard;
  final List<BoxShadow> shadowRaised;
  final List<BoxShadow> shadowFloating;

  static const A2ZTokens light = A2ZTokens(
    success: A2Z.success,
    successSoft: A2Z.successSoft,
    warning: A2Z.warning,
    warningSoft: A2Z.warningSoft,
    danger: A2Z.danger,
    dangerSoft: A2Z.dangerSoft,
    info: A2Z.info,
    infoSoft: A2Z.infoSoft,
    commerce: A2ZBrand.primaryCommerce,
    commerceDeep: A2ZBrand.deep,
    commerceSoft: A2ZBrand.soft,
    commerceBorder: A2ZBrand.border,
    onCommerce: Colors.white,
    shadowCard: <BoxShadow>[
      BoxShadow(color: Color(0x0F0F172A), blurRadius: 10, offset: Offset(0, 2)),
    ],
    shadowRaised: <BoxShadow>[
      BoxShadow(color: Color(0x140F172A), blurRadius: 18, offset: Offset(0, 6)),
    ],
    shadowFloating: <BoxShadow>[
      BoxShadow(color: Color(0x1F0F172A), blurRadius: 28, offset: Offset(0, 12)),
    ],
  );

  static const A2ZTokens dark = A2ZTokens(
    success: Color(0xFF4ADE80),
    successSoft: Color(0x264ADE80),
    warning: Color(0xFFFBBF24),
    warningSoft: Color(0x26FBBF24),
    danger: Color(0xFFF87171),
    dangerSoft: Color(0x26F87171),
    info: Color(0xFF64B5F6),
    infoSoft: Color(0x2664B5F6),
    commerce: A2ZBrand.primaryCommerceDark,
    commerceDeep: A2ZBrand.deepDark,
    commerceSoft: A2ZBrand.softDark,
    commerceBorder: A2ZBrand.borderDark,
    onCommerce: Colors.white,
    shadowCard: <BoxShadow>[
      BoxShadow(color: Color(0x40000000), blurRadius: 10, offset: Offset(0, 2)),
    ],
    shadowRaised: <BoxShadow>[
      BoxShadow(color: Color(0x52000000), blurRadius: 18, offset: Offset(0, 6)),
    ],
    shadowFloating: <BoxShadow>[
      BoxShadow(color: Color(0x66000000), blurRadius: 28, offset: Offset(0, 12)),
    ],
  );

  static A2ZTokens of(BuildContext context) =>
      Theme.of(context).extension<A2ZTokens>() ?? light;

  @override
  A2ZTokens copyWith({
    Color? success,
    Color? successSoft,
    Color? warning,
    Color? warningSoft,
    Color? danger,
    Color? dangerSoft,
    Color? info,
    Color? infoSoft,
    Color? commerce,
    Color? commerceDeep,
    Color? commerceSoft,
    Color? commerceBorder,
    Color? onCommerce,
    List<BoxShadow>? shadowCard,
    List<BoxShadow>? shadowRaised,
    List<BoxShadow>? shadowFloating,
  }) {
    return A2ZTokens(
      success: success ?? this.success,
      successSoft: successSoft ?? this.successSoft,
      warning: warning ?? this.warning,
      warningSoft: warningSoft ?? this.warningSoft,
      danger: danger ?? this.danger,
      dangerSoft: dangerSoft ?? this.dangerSoft,
      info: info ?? this.info,
      infoSoft: infoSoft ?? this.infoSoft,
      commerce: commerce ?? this.commerce,
      commerceDeep: commerceDeep ?? this.commerceDeep,
      commerceSoft: commerceSoft ?? this.commerceSoft,
      commerceBorder: commerceBorder ?? this.commerceBorder,
      onCommerce: onCommerce ?? this.onCommerce,
      shadowCard: shadowCard ?? this.shadowCard,
      shadowRaised: shadowRaised ?? this.shadowRaised,
      shadowFloating: shadowFloating ?? this.shadowFloating,
    );
  }

  @override
  A2ZTokens lerp(ThemeExtension<A2ZTokens>? other, double t) {
    if (other is! A2ZTokens) return this;
    return A2ZTokens(
      success: Color.lerp(success, other.success, t)!,
      successSoft: Color.lerp(successSoft, other.successSoft, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      warningSoft: Color.lerp(warningSoft, other.warningSoft, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      dangerSoft: Color.lerp(dangerSoft, other.dangerSoft, t)!,
      info: Color.lerp(info, other.info, t)!,
      infoSoft: Color.lerp(infoSoft, other.infoSoft, t)!,
      commerce: Color.lerp(commerce, other.commerce, t)!,
      commerceDeep: Color.lerp(commerceDeep, other.commerceDeep, t)!,
      commerceSoft: Color.lerp(commerceSoft, other.commerceSoft, t)!,
      commerceBorder: Color.lerp(commerceBorder, other.commerceBorder, t)!,
      onCommerce: Color.lerp(onCommerce, other.onCommerce, t)!,
      shadowCard: BoxShadow.lerpList(shadowCard, other.shadowCard, t) ??
          shadowCard,
      shadowRaised:
          BoxShadow.lerpList(shadowRaised, other.shadowRaised, t) ?? shadowRaised,
      shadowFloating: BoxShadow.lerpList(
              shadowFloating, other.shadowFloating, t) ??
          shadowFloating,
    );
  }
}
