// ============================================================
// A2Z Design Language 2.0 — البطاقات الإحصائية وصفوف القوائم والعدّاد
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme.dart';
import 'a2z_card.dart';
import 'foundation.dart';

/// بطاقة إحصائية: أيقونة + تسمية + قيمة + مؤشر اتجاه/وصف.
class A2ZStatTile extends StatelessWidget {
  const A2ZStatTile({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.sub,
    this.trend,
    this.trendUp = true,
    this.tone = A2ZTone.primary,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;
  final String? sub;
  final String? trend;
  final bool trendUp;
  final A2ZTone tone;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final ({Color fg, Color bg, Color border}) c = a2zToneColors(context, tone);
    return A2ZCard(
      onTap: onTap,
      shadow: A2ZShadowLevel.card,
      padding: const EdgeInsets.all(A2ZSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: c.bg,
                  borderRadius: BorderRadius.circular(A2ZRadius.sm),
                ),
                alignment: Alignment.center,
                child: Icon(icon, size: 17, color: c.fg),
              ),
              const SizedBox(width: A2ZSpace.sm),
              Expanded(
                child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: cs.onSurfaceVariant,
                    height: 1.3,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: A2ZSpace.md),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              value,
              maxLines: 1,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w900,
                color: cs.onSurface,
              ),
            ),
          ),
          if ((sub ?? '').isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              sub!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                color: cs.onSurfaceVariant,
                height: 1.35,
              ),
            ),
          ],
          if ((trend ?? '').isNotEmpty) ...[
            const SizedBox(height: A2ZSpace.sm),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  trendUp
                      ? Icons.trending_up_rounded
                      : Icons.trending_down_rounded,
                  size: 15,
                  color: trendUp ? A2ZTokens.of(context).success : A2ZTokens.of(context).danger,
                ),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    trend!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: trendUp
                          ? A2ZTokens.of(context).success
                          : A2ZTokens.of(context).danger,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// صف قائمة موحد (قائمة/إعدادات/إجراء) مع سهم RTL اختياري.
class A2ZListTile extends StatelessWidget {
  const A2ZListTile({
    super.key,
    this.leading,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.chevron = false,
    this.danger = false,
    this.dense = false,
    this.padding = const EdgeInsets.symmetric(horizontal: A2ZSpace.md, vertical: A2ZSpace.sm),
  });

  final Widget? leading;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool chevron;
  final bool danger;
  final bool dense;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final Color titleColor = danger ? cs.error : cs.onSurface;
    const double radius = A2ZRadius.md;

    final Widget row = ConstrainedBox(
      constraints: BoxConstraints(minHeight: dense ? 48 : 56),
      child: Padding(
        padding: padding,
        child: Row(
          children: <Widget>[
            if (leading != null) ...[
              leading!,
              const SizedBox(width: A2ZSpace.md),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: dense ? 13 : 14,
                      fontWeight: FontWeight.w700,
                      color: titleColor,
                      height: 1.3,
                    ),
                  ),
                  if ((subtitle ?? '').isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: cs.onSurfaceVariant,
                        height: 1.35,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: A2ZSpace.sm),
              trailing!,
            ],
            if (chevron) ...[
              const SizedBox(width: 4),
              Icon(
                a2zChevron(context),
                size: 20,
                color: danger ? cs.error : cs.onSurfaceVariant,
              ),
            ],
          ],
        ),
      ),
    );

    if (onTap == null) return row;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(radius),
        child: row,
      ),
    );
  }
}

/// عدّاد كمية (+/-) مع قيمة قابلة للتعديل اليدوي وحدود دنيا/عليا.
class A2ZStepper extends StatefulWidget {
  const A2ZStepper({
    super.key,
    required this.value,
    this.min = 0,
    this.max = 9999,
    this.step = 1,
    this.onChanged,
    this.editable = true,
    this.compact = false,
    this.suffix,
    this.semanticLabel,
  });

  final int value;
  final int min;
  final int max;
  final int step;
  final ValueChanged<int>? onChanged;
  final bool editable;

  /// مضغوط: بلا إطار خارجي (أزرار 48 فقط).
  final bool compact;
  final String? suffix;
  final String? semanticLabel;

  @override
  State<A2ZStepper> createState() => _A2ZStepperState();
}

class _A2ZStepperState extends State<A2ZStepper> {
  late final TextEditingController _ctrl;
  bool _editing = false;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: '${widget.value}');
  }

  @override
  void didUpdateWidget(covariant A2ZStepper oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_editing && widget.value != oldWidget.value) {
      _ctrl.text = '${widget.value}';
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  bool get _enabled => widget.onChanged != null;
  bool get _canDec => _enabled && widget.value > widget.min;
  bool get _canInc => _enabled && widget.value < widget.max;

  int _clampValue(int v) => v < widget.min ? widget.min : (v > widget.max ? widget.max : v);

  void _set(int raw) {
    final int next = _clampValue(raw);
    if (next != widget.value) {
      try {
        HapticFeedback.selectionClick();
      } catch (_) {}
      widget.onChanged?.call(next);
    }
  }

  void _commit() {
    final int? parsed = int.tryParse(
      _ctrl.text.replaceAll(RegExp(r'[^0-9]'), ''),
    );
    setState(() => _editing = false);
    if (parsed != null) {
      final int next = _clampValue(parsed);
      _ctrl.text = '$next';
      if (next != widget.value) widget.onChanged?.call(next);
    } else {
      _ctrl.text = '${widget.value}';
    }
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final double btn = 48;
    final double valueWidth = widget.compact ? 44 : 56;

    final Widget valueWidget = _editing
        ? SizedBox(
            width: valueWidth,
            height: 40,
            child: TextField(
              controller: _ctrl,
              autofocus: true,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              inputFormatters: <TextInputFormatter>[
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(6),
              ],
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w900,
                color: cs.onSurface,
              ),
              decoration: const InputDecoration(
                isDense: true,
                contentPadding: EdgeInsets.symmetric(vertical: 8),
                counterText: '',
              ),
              onSubmitted: (_) => _commit(),
              onTapOutside: (_) {
                FocusScope.of(context).unfocus();
                _commit();
              },
            ),
          )
        : Semantics(
            label: widget.semanticLabel ?? 'الكمية',
            value: '${widget.value}',
            child: InkWell(
              onTap: widget.editable && _enabled
                  ? () => setState(() => _editing = true)
                  : null,
              borderRadius: BorderRadius.circular(A2ZRadius.sm),
              child: ConstrainedBox(
                constraints: BoxConstraints(minWidth: valueWidth, minHeight: 44),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      Text(
                        '${widget.value}',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          color: _enabled ? cs.onSurface : cs.onSurfaceVariant,
                          height: 1.15,
                        ),
                      ),
                      if ((widget.suffix ?? '').isNotEmpty)
                        Text(
                          widget.suffix!,
                          style: TextStyle(
                            fontSize: 10,
                            color: cs.onSurfaceVariant,
                            height: 1.2,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          );

    final Widget controls = Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        _StepButton(
          icon: Icons.remove_rounded,
          tooltip: 'إنقاص',
          size: btn,
          enabled: _canDec,
          onTap: () => _set(widget.value - widget.step),
        ),
        valueWidget,
        _StepButton(
          icon: Icons.add_rounded,
          tooltip: 'زيادة',
          size: btn,
          enabled: _canInc,
          onTap: () => _set(widget.value + widget.step),
        ),
      ],
    );

    if (widget.compact) return controls;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(A2ZRadius.full),
        border: Border.all(color: cs.outline),
      ),
      child: controls,
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({
    required this.icon,
    required this.tooltip,
    required this.size,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final double size;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        enabled: enabled,
        label: tooltip,
        child: Material(
          color: Colors.transparent,
          shape: const CircleBorder(),
          child: InkWell(
            onTap: enabled ? onTap : null,
            customBorder: const CircleBorder(),
            child: SizedBox(
              width: size,
              height: size,
              child: Icon(
                icon,
                size: 20,
                color: enabled
                    ? cs.primary
                    : cs.onSurfaceVariant.withValues(alpha: 0.4),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
