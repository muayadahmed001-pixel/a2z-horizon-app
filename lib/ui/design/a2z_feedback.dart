// ============================================================
// A2Z Design Language 2.0 — التغذية الراجعة
// A2ZToast + A2ZEmptyState + A2ZErrorState + A2ZSkeleton + A2ZLoadingView
// ============================================================
import 'package:flutter/material.dart';

import '../../core/theme.dart';
import 'a2z_button.dart';

/// أنواع رسائل التوست.
enum A2ZToastType { success, error, info, warning }

/// توست موحد عائم بأيقونة — يعتمد SnackBar العائم للثيم.
void showA2ZToast(
  BuildContext context,
  String message, {
  A2ZToastType type = A2ZToastType.info,
  Duration duration = const Duration(milliseconds: 3000),
  String? actionLabel,
  VoidCallback? onAction,
}) {
  final ColorScheme cs = Theme.of(context).colorScheme;
  final A2ZTokens t = A2ZTokens.of(context);

  late final IconData icon;
  late final Color accent;
  switch (type) {
    case A2ZToastType.success:
      icon = Icons.check_circle_rounded;
      accent = t.success;
    case A2ZToastType.error:
      icon = Icons.error_rounded;
      accent = t.danger;
    case A2ZToastType.info:
      icon = Icons.info_rounded;
      accent = t.info;
    case A2ZToastType.warning:
      icon = Icons.warning_amber_rounded;
      accent = t.warning;
  }

  final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        duration: duration,
        backgroundColor: cs.inverseSurface,
        content: Row(
          children: <Widget>[
            Icon(icon, size: 20, color: accent),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: TextStyle(
                  color: cs.onInverseSurface,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
        action: actionLabel == null || onAction == null
            ? null
            : SnackBarAction(
                label: actionLabel,
                textColor: accent,
                onPressed: onAction,
              ),
      ),
    );
}

/// حالة فراغ: أيقونة في دائرة ناعمة + عنوان + رسالة + إجراء اختياري.
class A2ZEmptyState extends StatelessWidget {
  const A2ZEmptyState({
    super.key,
    this.icon = Icons.inbox_rounded,
    required this.title,
    this.message,
    this.actionLabel,
    this.onAction,
    this.action,
    this.compact = false,
  });

  final IconData icon;
  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;

  /// إجراء مخصص بدل زر [actionLabel].
  final Widget? action;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final double circle = compact ? 64 : 76;
    return Center(
      child: Padding(
        padding: EdgeInsets.symmetric(
          vertical: compact ? A2ZSpace.xl : A2ZSpace.xxxl,
          horizontal: A2ZSpace.xxl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: circle,
              height: circle,
              decoration: BoxDecoration(
                color: cs.primary.withValues(alpha: 0.09),
                shape: BoxShape.circle,
                border: Border.all(
                  color: cs.primary.withValues(alpha: 0.20),
                ),
              ),
              alignment: Alignment.center,
              child: Icon(icon, size: circle * 0.45, color: cs.primary),
            ),
            const SizedBox(height: A2ZSpace.lg),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w800,
                color: cs.onSurface,
              ),
            ),
            if ((message ?? '').isNotEmpty) ...[
              const SizedBox(height: A2ZSpace.sm),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  color: cs.onSurfaceVariant,
                  height: 1.6,
                ),
              ),
            ],
            if (action != null) ...[
              const SizedBox(height: A2ZSpace.lg),
              action!,
            ] else if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: A2ZSpace.lg),
              A2ZButton(
                label: actionLabel!,
                onPressed: onAction,
                variant: A2ZButtonVariant.secondary,
                icon: Icons.add_rounded,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// حالة خطأ: أيقونة خطر + رسالة + زر إعادة المحاولة.
class A2ZErrorState extends StatelessWidget {
  const A2ZErrorState({
    super.key,
    this.icon = Icons.cloud_off_rounded,
    this.message = 'تعذّر تحميل البيانات. تحقّق من الاتصال وحاول مجدداً.',
    this.retryLabel = 'إعادة المحاولة',
    this.onRetry,
    this.compact = false,
  });

  final IconData icon;
  final String message;
  final String retryLabel;
  final VoidCallback? onRetry;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final A2ZTokens t = A2ZTokens.of(context);
    final ColorScheme cs = Theme.of(context).colorScheme;
    final double circle = compact ? 64 : 76;
    return Center(
      child: Padding(
        padding: EdgeInsets.symmetric(
          vertical: compact ? A2ZSpace.xl : A2ZSpace.xxxl,
          horizontal: A2ZSpace.xxl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: circle,
              height: circle,
              decoration: BoxDecoration(
                color: t.dangerSoft,
                shape: BoxShape.circle,
                border: Border.all(color: t.danger.withValues(alpha: 0.28)),
              ),
              alignment: Alignment.center,
              child: Icon(icon, size: circle * 0.45, color: t.danger),
            ),
            const SizedBox(height: A2ZSpace.lg),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: cs.onSurfaceVariant,
                height: 1.6,
              ),
            ),
            if (onRetry != null) ...[
              const SizedBox(height: A2ZSpace.lg),
              A2ZButton(
                label: retryLabel,
                onPressed: onRetry,
                variant: A2ZButtonVariant.outline,
                icon: Icons.refresh_rounded,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// هيكل تحميل واحد (Shimmer مبسّط بمتحكم واحد، بلا حزم خارجية).
class A2ZSkeleton extends StatefulWidget {
  const A2ZSkeleton({
    super.key,
    this.width,
    this.height = 16,
    this.radius = 8,
    this.circle = false,
  });

  final double? width;
  final double height;
  final double radius;
  final bool circle;

  @override
  State<A2ZSkeleton> createState() => _A2ZSkeletonState();
}

class _A2ZSkeletonState extends State<A2ZSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1300),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (A2ZMotion.reduced(context)) {
      _ctrl.stop();
    } else if (!_ctrl.isAnimating) {
      _ctrl.repeat();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool reduce = A2ZMotion.reduced(context);
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (BuildContext context, Widget? _) {
        return _SkeletonBox(
          t: _ctrl.value,
          reduced: reduce,
          width: widget.width,
          height: widget.height,
          radius: widget.radius,
          circle: widget.circle,
        );
      },
    );
  }
}

/// قائمة هياكل تحميل (متحكم واحد لكل القائمة).
class A2ZSkeletonList extends StatefulWidget {
  const A2ZSkeletonList({
    super.key,
    this.count = 4,
    this.showAvatar = true,
    this.itemHeight = 64,
  });

  final int count;
  final bool showAvatar;
  final double itemHeight;

  @override
  State<A2ZSkeletonList> createState() => _A2ZSkeletonListState();
}

class _A2ZSkeletonListState extends State<A2ZSkeletonList>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1300),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (A2ZMotion.reduced(context)) {
      _ctrl.stop();
    } else if (!_ctrl.isAnimating) {
      _ctrl.repeat();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool reduce = A2ZMotion.reduced(context);
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (BuildContext context, Widget? _) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (int i = 0; i < widget.count; i++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: A2ZSpace.sm),
                child: Row(
                  children: <Widget>[
                    if (widget.showAvatar) ...[
                      _SkeletonBox(
                        t: _ctrl.value,
                        reduced: reduce,
                        width: 44,
                        height: 44,
                        radius: 12,
                      ),
                      const SizedBox(width: A2ZSpace.md),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          _SkeletonBox(
                            t: _ctrl.value,
                            reduced: reduce,
                            width: double.infinity,
                            height: 13,
                            radius: 6,
                          ),
                          const SizedBox(height: 7),
                          _SkeletonBox(
                            t: _ctrl.value,
                            reduced: reduce,
                            width: 130,
                            height: 10,
                            radius: 6,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: A2ZSpace.md),
                    _SkeletonBox(
                      t: _ctrl.value,
                      reduced: reduce,
                      width: 54,
                      height: 14,
                      radius: 6,
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

class _SkeletonBox extends StatelessWidget {
  const _SkeletonBox({
    required this.t,
    required this.reduced,
    this.width,
    this.height = 16,
    this.radius = 8,
    this.circle = false,
  });

  final double t;
  final bool reduced;
  final double? width;
  final double height;
  final double radius;
  final bool circle;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final bool isDark = cs.brightness == Brightness.dark;
    final Color base = cs.onSurface.withValues(alpha: isDark ? 0.08 : 0.06);
    final Color highlight = cs.onSurface.withValues(alpha: isDark ? 0.16 : 0.015);

    final double s1 = t <= 0.25 ? 0 : (t >= 1.25 ? 1 : t - 0.25);
    final double s2 = t <= 0 ? 0 : (t >= 1 ? 1 : t);
    final double s3 = t <= -0.25 ? 0 : (t >= 0.75 ? 1 : t + 0.25);

    return Container(
      width: circle ? height : width,
      height: height,
      decoration: BoxDecoration(
        color: reduced ? base : null,
        gradient: reduced
            ? null
            : LinearGradient(
                colors: <Color>[base, highlight, base],
                stops: <double>[s1, s2, s3],
                begin: AlignmentDirectional.centerStart,
                end: AlignmentDirectional.centerEnd,
              ),
        borderRadius: circle ? null : BorderRadius.circular(radius),
        shape: circle ? BoxShape.circle : BoxShape.rectangle,
      ),
    );
  }
}

/// شاشة/قسم تحميل موحد.
class A2ZLoadingView extends StatelessWidget {
  const A2ZLoadingView({super.key, this.label});

  final String? label;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(A2ZSpace.xxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const SizedBox(
              width: 30,
              height: 30,
              child: CircularProgressIndicator(strokeWidth: 2.6),
            ),
            if ((label ?? '').isNotEmpty) ...[
              const SizedBox(height: A2ZSpace.md),
              Text(
                label!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: cs.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
