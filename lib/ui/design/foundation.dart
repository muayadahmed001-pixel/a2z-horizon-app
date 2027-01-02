// ============================================================
// A2Z Design Language 2.0 — أساس المكتبة
// دلالات لونية (A2ZTone) ومستويات ظل موحدة تُستخدم في كل المكوّنات.
// ============================================================
import 'package:flutter/material.dart';

import '../../core/theme.dart';

/// دلالة لونية موحدة لكل المكوّنات (شارات، رقاقات، أزرار، إحصاءات...).
enum A2ZTone { neutral, primary, success, warning, danger, info, commerce }

/// ألوان الدلالة الثلاثة (نص/خلفية/حد) محسوبة من الثيم الحالي.
({Color fg, Color bg, Color border}) a2zToneColors(
  BuildContext context,
  A2ZTone tone,
) {
  final ColorScheme cs = Theme.of(context).colorScheme;
  final A2ZTokens t = A2ZTokens.of(context);
  switch (tone) {
    case A2ZTone.neutral:
      return (
        fg: cs.onSurfaceVariant,
        bg: A2Z.softBgOf(context),
        border: cs.outline.withValues(alpha: 0.7),
      );
    case A2ZTone.primary:
      return (
        fg: cs.primary,
        bg: cs.primaryContainer,
        border: cs.primary.withValues(alpha: 0.30),
      );
    case A2ZTone.success:
      return (
        fg: t.success,
        bg: t.successSoft,
        border: t.success.withValues(alpha: 0.32),
      );
    case A2ZTone.warning:
      return (
        fg: t.warning,
        bg: t.warningSoft,
        border: t.warning.withValues(alpha: 0.32),
      );
    case A2ZTone.danger:
      return (
        fg: t.danger,
        bg: t.dangerSoft,
        border: t.danger.withValues(alpha: 0.32),
      );
    case A2ZTone.info:
      return (
        fg: t.info,
        bg: t.infoSoft,
        border: t.info.withValues(alpha: 0.30),
      );
    case A2ZTone.commerce:
      return (
        fg: t.commerce,
        bg: t.commerceSoft,
        border: t.commerceBorder,
      );
  }
}

/// مستويات الظل الثلاثة الرسمية.
enum A2ZShadowLevel { none, card, raised, floating }

/// ظل جاهز حسب المستوى (يتكيف فاتح/ليلي).
List<BoxShadow> a2zShadows(BuildContext context, A2ZShadowLevel level) {
  switch (level) {
    case A2ZShadowLevel.none:
      return const <BoxShadow>[];
    case A2ZShadowLevel.card:
      return A2ZShadow.card(context);
    case A2ZShadowLevel.raised:
      return A2ZShadow.raised(context);
    case A2ZShadowLevel.floating:
      return A2ZShadow.floating(context);
  }
}

/// سهم التقدم — ينعكس تلقائياً في RTL (للأمام = يسار).
IconData a2zChevron(BuildContext context) =>
    Directionality.of(context) == TextDirection.rtl
        ? Icons.chevron_left_rounded
        : Icons.chevron_right_rounded;

/// سهم الرجوع — ينعكس تلقائياً في RTL (الرجوع = يمين).
IconData a2zBackIcon(BuildContext context) =>
    Directionality.of(context) == TextDirection.rtl
        ? Icons.arrow_forward_rounded
        : Icons.arrow_back_rounded;
