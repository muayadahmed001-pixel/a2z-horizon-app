// ============================================================
// A2Z Design Language 2.0 — الزر الموحد
// ستة أنماط (أساسي/ثانوي/محدد/نصي/خطر/تجاري) + ثلاثة أحجام + تحميل.
// هدف لمس ≥ 48، يراعي RTL وتكبير الخط وتعطيل الحركة.
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme.dart';

/// أنماط الزر الرسمية.
enum A2ZButtonVariant {
  /// أزرق A2Z — الإجراء الأساسي العام.
  primary,

  /// حاوية أزرق فاتح (Tonal) — إجراء ثانوي بارز.
  secondary,

  /// إطار فقط — إجراء محايد.
  outline,

  /// نص فقط — إجراء خفيف.
  ghost,

  /// أحمر — إجراءات الحذف/الإلغاء الخطرة.
  danger,

  /// تدرج برتقالي — الشراء/التاجر.
  commerce,
}

/// أحجام الزر: صغير 48 / متوسط 52 / كبير 56 (ارتفاع أدنى).
enum A2ZButtonSize { sm, md, lg }

class A2ZButton extends StatelessWidget {
  const A2ZButton({
    super.key,
    required this.label,
    this.onPressed,
    this.variant = A2ZButtonVariant.primary,
    this.size = A2ZButtonSize.md,
    this.icon,
    this.iconEnd = false,
    this.loading = false,
    this.fullWidth = false,
    this.enabled = true,
    this.tooltip,
    this.semanticLabel,
  });

  final String label;
  final VoidCallback? onPressed;
  final A2ZButtonVariant variant;
  final A2ZButtonSize size;

  /// أيقونة اختيارية تظهر قبل النص (أو بعده عند [iconEnd]).
  final IconData? icon;
  final bool iconEnd;
  final bool loading;
  final bool fullWidth;

  /// تعطيل صريح حتى لو كان [onPressed] موجوداً.
  final bool enabled;
  final String? tooltip;
  final String? semanticLabel;

  bool get _isEnabled => enabled && onPressed != null && !loading;

  double get _minHeight {
    switch (size) {
      case A2ZButtonSize.sm:
        return 48;
      case A2ZButtonSize.md:
        return 52;
      case A2ZButtonSize.lg:
        return 56;
    }
  }

  double get _hPad {
    switch (size) {
      case A2ZButtonSize.sm:
        return 14;
      case A2ZButtonSize.md:
        return 20;
      case A2ZButtonSize.lg:
        return 24;
    }
  }

  double get _fontSize {
    switch (size) {
      case A2ZButtonSize.sm:
        return 13;
      case A2ZButtonSize.md:
        return 14;
      case A2ZButtonSize.lg:
        return 15;
    }
  }

  double get _iconSize {
    switch (size) {
      case A2ZButtonSize.sm:
        return 17;
      case A2ZButtonSize.md:
        return 19;
      case A2ZButtonSize.lg:
        return 20;
    }
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final A2ZTokens t = A2ZTokens.of(context);
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final double radius = size == A2ZButtonSize.sm
        ? A2ZRadius.sm
        : (size == A2ZButtonSize.lg ? A2ZRadius.lg : A2ZRadius.md);

    late final Color bg;
    late final Color fg;
    Color borderColor = Colors.transparent;
    Gradient? gradient;
    List<BoxShadow>? shadows;

    if (!_isEnabled) {
      bg = variant == A2ZButtonVariant.ghost ||
              variant == A2ZButtonVariant.outline
          ? Colors.transparent
          : cs.surfaceContainerHighest;
      fg = cs.onSurfaceVariant.withValues(alpha: 0.55);
      borderColor = cs.outline.withValues(alpha: 0.5);
    } else {
      switch (variant) {
        case A2ZButtonVariant.primary:
          bg = cs.primary;
          fg = cs.onPrimary;
          shadows = _tintedShadow(context, cs.primary);
        case A2ZButtonVariant.secondary:
          bg = cs.primaryContainer;
          fg = cs.onPrimaryContainer;
        case A2ZButtonVariant.outline:
          bg = Colors.transparent;
          fg = cs.primary;
          borderColor = cs.outline;
        case A2ZButtonVariant.ghost:
          bg = Colors.transparent;
          fg = cs.primary;
        case A2ZButtonVariant.danger:
          bg = cs.error;
          fg = cs.onError;
          shadows = _tintedShadow(context, cs.error);
        case A2ZButtonVariant.commerce:
          bg = t.commerce;
          fg = t.onCommerce;
          gradient = A2Z.commerceGradientOf(context);
          shadows = _tintedShadow(context, t.commerce);
      }
    }
    // في الوضع الليلي نقلل الظل الملون ونستخدم ظلاً داكناً محايداً.
    if (isDark && shadows != null) {
      shadows = A2ZShadow.card(context);
    }

    final Widget? spinner = loading
        ? SizedBox(
            width: _iconSize,
            height: _iconSize,
            child: CircularProgressIndicator(strokeWidth: 2.2, color: fg),
          )
        : null;
    final Widget? leadingIcon = icon != null && !loading
        ? Icon(icon, size: _iconSize, color: fg)
        : null;

    final List<Widget> children = <Widget>[
      if (spinner != null) ...[spinner, const SizedBox(width: 8)],
      if (leadingIcon != null && !iconEnd) ...[
        leadingIcon,
        const SizedBox(width: 8),
      ],
      Flexible(
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: _fontSize,
            fontWeight: FontWeight.w800,
            color: fg,
            height: 1.2,
          ),
        ),
      ),
      if (leadingIcon != null && iconEnd) ...[
        const SizedBox(width: 8),
        leadingIcon,
      ],
    ];

    final Widget surface = AnimatedContainer(
      duration: A2ZMotion.durationOf(context, A2ZMotion.fast),
      curve: A2ZMotion.curveOf(context),
      constraints: BoxConstraints(minHeight: _minHeight),
      decoration: BoxDecoration(
        color: gradient == null ? bg : null,
        gradient: gradient,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: borderColor),
        boxShadow: shadows,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: _isEnabled
              ? () {
                  try {
                    HapticFeedback.selectionClick();
                  } catch (_) {}
                  onPressed!.call();
                }
              : null,
          borderRadius: BorderRadius.circular(radius),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: _hPad, vertical: 12),
            child: Row(
              mainAxisSize: fullWidth ? MainAxisSize.max : MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: children,
            ),
          ),
        ),
      ),
    );

    final Widget sized = fullWidth
        ? SizedBox(width: double.infinity, child: surface)
        : surface;

    final Widget semantics = Semantics(
      button: true,
      enabled: _isEnabled,
      label: semanticLabel ?? label,
      child: ExcludeSemantics(child: sized),
    );

    if (tooltip != null) {
      return Tooltip(message: tooltip!, child: semantics);
    }
    return semantics;
  }

  List<BoxShadow> _tintedShadow(BuildContext context, Color color) {
    return <BoxShadow>[
      BoxShadow(
        color: color.withValues(alpha: 0.28),
        blurRadius: 14,
        offset: const Offset(0, 5),
      ),
    ];
  }
}
