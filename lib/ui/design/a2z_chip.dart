// ============================================================
// A2Z Design Language 2.0 — الرقاقات والشارات والصور الرمزية
// ============================================================
import 'package:flutter/material.dart';

import '../../core/theme.dart';
import 'foundation.dart';

/// نوع الرقاقة: فلتر (اختيار متعدد) / اختيار (واحد) / حالة (قراءة فقط).
enum A2ZChipKind { filter, choice, status }

class A2ZChip extends StatelessWidget {
  const A2ZChip({
    super.key,
    required this.label,
    this.onTap,
    this.selected = false,
    this.kind = A2ZChipKind.filter,
    this.tone = A2ZTone.primary,
    this.icon,
    this.count,
    this.dense = false,
  });

  final String label;
  final VoidCallback? onTap;
  final bool selected;
  final A2ZChipKind kind;
  final A2ZTone tone;
  final IconData? icon;
  final int? count;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final ({Color fg, Color bg, Color border}) c =
        a2zToneColors(context, tone);
    final bool isStatus = kind == A2ZChipKind.status;

    // Hairline: الرقاقة المحددة تُميَّز بحدّ بلون الهوية وسطح محايد (بلا تعبئة)؛
    // رقاقة الحالة تبقى بطبقة دلالية ناعمة لأنها قراءة فقط لا اختيار.
    final Color bg = isStatus ? c.bg : cs.surface;
    final Color fg = isStatus || selected ? c.fg : cs.onSurfaceVariant;
    final Color border = isStatus
        ? c.border
        : (selected ? c.fg : cs.outline.withValues(alpha: 0.7));

    final Widget chip = AnimatedContainer(
      duration: A2ZMotion.durationOf(context, A2ZMotion.fast),
      curve: A2ZMotion.curveOf(context),
      constraints: const BoxConstraints(minHeight: 48),
      padding: EdgeInsets.symmetric(
        horizontal: dense ? 10 : 14,
        vertical: 8,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(A2ZRadius.full),
        border: Border.all(color: border, width: selected ? 1.4 : 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (icon != null) ...[
            Icon(icon, size: dense ? 14 : 16, color: fg),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: dense ? 11.5 : 12.5,
                fontWeight: FontWeight.w700,
                color: fg,
              ),
            ),
          ),
          if (count != null && count! > 0) ...[
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: selected || isStatus
                    ? fg.withValues(alpha: 0.14)
                    : cs.primary.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(A2ZRadius.full),
              ),
              child: Text(
                count! > 99 ? '99+' : '$count',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: selected || isStatus ? fg : cs.primary,
                ),
              ),
            ),
          ],
        ],
      ),
    );

    if (onTap == null) return chip;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(A2ZRadius.full),
          child: chip,
        ),
      ),
    );
  }
}

/// شارة: نقطة / رقم / نص — مع إمكانية تعليقها على عنصر ([child]).
class A2ZBadge extends StatelessWidget {
  const A2ZBadge({
    super.key,
    this.count,
    this.label,
    this.dot = false,
    this.tone = A2ZTone.danger,
    this.child,
  });

  final int? count;
  final String? label;
  final bool dot;
  final A2ZTone tone;

  /// عند تمريره تُعلّق الشارة أعلى بداية العنصر.
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final ({Color fg, Color bg, Color border}) c =
        a2zToneColors(context, tone);

    final String? text = label ??
        (count == null ? null : (count! > 99 ? '99+' : '$count'));
    final bool hasText = !dot && text != null && text.isNotEmpty;

    final Widget badge = Container(
      constraints: BoxConstraints(
        minWidth: dot ? 10 : 18,
        minHeight: dot ? 10 : 18,
      ),
      padding: hasText
          ? const EdgeInsets.symmetric(horizontal: 5, vertical: 2)
          : EdgeInsets.zero,
      decoration: BoxDecoration(
        color: c.fg,
        borderRadius: BorderRadius.circular(A2ZRadius.full),
        border: Border.all(color: cs.surface, width: 1.5),
      ),
      alignment: Alignment.center,
      child: hasText
          ? Text(
              text,
              maxLines: 1,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: cs.surface,
                height: 1.1,
              ),
            )
          : null,
    );

    if (child == null) return badge;
    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        child!,
        PositionedDirectional(top: -5, start: -5, child: badge),
      ],
    );
  }
}

/// صورة رمزية: صورة شبكية أو الأحرف الأولى بألوان مشتقة من الاسم.
class A2ZAvatar extends StatelessWidget {
  const A2ZAvatar({
    super.key,
    this.name = '',
    this.imageUrl,
    this.size = 44,
    this.circle = true,
    this.tone,
  });

  final String name;
  final String? imageUrl;
  final double size;
  final bool circle;
  final A2ZTone? tone;

  static const List<A2ZTone> _tones = <A2ZTone>[
    A2ZTone.primary,
    A2ZTone.success,
    A2ZTone.commerce,
    A2ZTone.info,
    A2ZTone.warning,
    A2ZTone.danger,
  ];

  String get _initials {
    final List<String> parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return '؟';
    if (parts.length == 1) return parts.first.characters.first;
    return parts.first.characters.first + parts[1].characters.first;
  }

  A2ZTone get _derivedTone {
    if (tone != null) return tone!;
    if (name.isEmpty) return A2ZTone.neutral;
    final int sum =
        name.codeUnits.fold<int>(0, (int a, int b) => a + b);
    return _tones[sum % _tones.length];
  }

  @override
  Widget build(BuildContext context) {
    final ({Color fg, Color bg, Color border}) c =
        a2zToneColors(context, _derivedTone);
    final BorderRadius radius = BorderRadius.circular(
      circle ? size : A2ZRadius.md,
    );

    Widget fallback = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: c.bg,
        borderRadius: radius,
        border: Border.all(color: c.border),
      ),
      child: Text(
        _initials,
        maxLines: 1,
        style: TextStyle(
          fontSize: size * 0.36,
          fontWeight: FontWeight.w600,
          color: c.fg,
        ),
      ),
    );

    final String url = imageUrl?.trim() ?? '';
    if (url.isEmpty) return fallback;

    return ClipRRect(
      borderRadius: radius,
      child: Image.network(
        url,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => fallback,
      ),
    );
  }
}
