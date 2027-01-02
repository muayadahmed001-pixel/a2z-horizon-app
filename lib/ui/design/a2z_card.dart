// ============================================================
// A2Z Design Language 2.0 — البطاقة الموحدة
// سطح + حد + ظل اختياري + ضغطة + حالة تحديد + شريط لوني جانبي.
// ============================================================
import 'package:flutter/material.dart';

import '../../core/theme.dart';
import 'foundation.dart';

class A2ZCard extends StatelessWidget {
  const A2ZCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(A2ZSpace.lg),
    this.margin,
    this.shadow = A2ZShadowLevel.card,
    this.onTap,
    this.selected = false,
    this.accent,
    this.color,
    this.borderColor,
    this.radius = A2ZRadius.lg,
    this.semanticLabel,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final A2ZShadowLevel shadow;
  final VoidCallback? onTap;

  /// حالة اختيار: حد أساسي وخلفية مصبوغة خفيفة.
  final bool selected;

  /// شريط لوني جانبي (بداية السطر حسب اتجاه اللغة).
  final Color? accent;
  final Color? color;
  final Color? borderColor;
  final double radius;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final Color surface = color ?? cs.surface;
    final Color bg = selected
        ? Color.alphaBlend(cs.primary.withValues(alpha: 0.06), surface)
        : surface;
    final Color border = borderColor ??
        (selected
            ? cs.primary
            : cs.outline.withValues(alpha: 0.65));

    Widget body = Padding(padding: padding, child: child);
    if (accent != null) {
      body = IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Container(width: 4, color: accent),
            Expanded(child: body),
          ],
        ),
      );
    }
    if (onTap != null) {
      body = Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(radius),
          child: body,
        ),
      );
    }

    final Widget card = AnimatedContainer(
      duration: A2ZMotion.durationOf(context, A2ZMotion.fast),
      curve: A2ZMotion.curveOf(context),
      margin: margin,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: border, width: selected ? 1.6 : 1),
        boxShadow: a2zShadows(context, shadow),
      ),
      child: body,
    );

    if (semanticLabel == null) return card;
    return Semantics(
      container: true,
      label: semanticLabel,
      button: onTap != null,
      selected: selected,
      child: card,
    );
  }
}
