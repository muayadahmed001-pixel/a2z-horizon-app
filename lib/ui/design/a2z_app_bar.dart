// ============================================================
// A2Z Design Language 2.0 — الشريط العلوي ورأس القسم
// A2ZAppBar: عادي / كبير / شفاف + زر رجوع RTL + إجراءات.
// A2ZSectionHeader: عنوان + وصف + «عرض الكل».
// ============================================================
import 'package:flutter/material.dart';

import '../../core/theme.dart';
import 'foundation.dart';

class A2ZAppBar extends StatelessWidget implements PreferredSizeWidget {
  const A2ZAppBar({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.automaticallyImplyLeading = true,
    this.actions,
    this.centerTitle,
    this.transparent = false,
    this.large = false,
    this.bottom,
    this.backgroundColor,
    this.onBack,
  });

  final String title;
  final String? subtitle;

  /// عنصر بديل لزر الرجوع.
  final Widget? leading;
  final bool automaticallyImplyLeading;
  final List<Widget>? actions;
  final bool? centerTitle;

  /// خلفية شفافة (فوق صور/تدرجات).
  final bool transparent;

  /// نمط العنوان الكبير (ارتفاع أكبر وخط H1 قابل للطي مع التمرير اليدوي).
  final bool large;
  final PreferredSizeWidget? bottom;
  final Color? backgroundColor;
  final VoidCallback? onBack;

  static const double _regularHeight = 56;
  static const double _largeHeight = 92;

  @override
  Size get preferredSize => Size.fromHeight(
        (large ? _largeHeight : _regularHeight) +
            (bottom?.preferredSize.height ?? 0),
      );

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final bool canPop = Navigator.canPop(context);
    final double height = large ? _largeHeight : _regularHeight;

    Widget? leadingWidget = leading;
    if (leadingWidget == null && automaticallyImplyLeading && canPop) {
      leadingWidget = IconButton(
        tooltip: 'رجوع',
        icon: Icon(a2zBackIcon(context), size: 22),
        onPressed: onBack ?? () => Navigator.maybePop(context),
      );
    }

    final TextStyle titleStyle = large
        ? A2ZType.h1(context, color: cs.onSurface, weight: FontWeight.w700)
        : TextStyle(
            fontSize: 16.5,
            fontWeight: FontWeight.w700,
            color: cs.onSurface,
          );

    return AppBar(
      toolbarHeight: height,
      backgroundColor: transparent ? Colors.transparent : backgroundColor,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: centerTitle ?? !large,
      leading: leadingWidget,
      automaticallyImplyLeading: false,
      actions: actions,
      bottom: bottom,
      title: large
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: titleStyle,
                ),
                if ((subtitle ?? '').isNotEmpty)
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
              ],
            )
          : ((subtitle ?? '').isEmpty
              ? Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: titleStyle,
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: titleStyle,
                    ),
                    Text(
                      subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                )),
    );
  }
}

/// رأس قسم: عنوان + وصف اختياري + إجراء «عرض الكل» أو عنصر مخصص.
class A2ZSectionHeader extends StatelessWidget {
  const A2ZSectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.actionLabel = 'عرض الكل',
    this.onAction,
    this.trailing,
    this.padding = const EdgeInsets.only(top: A2ZSpace.sm, bottom: A2ZSpace.sm),
  });

  final String title;
  final String? subtitle;
  final IconData? icon;
  final String actionLabel;
  final VoidCallback? onAction;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    return Padding(
      padding: padding,
      child: Row(
        children: <Widget>[
          if (icon != null) ...[
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: cs.primary.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(A2ZRadius.sm),
              ),
              alignment: Alignment.center,
              child: Icon(icon, size: 18, color: cs.primary),
            ),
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
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: cs.onSurface,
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
                      height: 1.4,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null)
            trailing!
          else if (onAction != null)
            TextButton.icon(
              onPressed: onAction,
              iconAlignment: IconAlignment.end,
              icon: Icon(a2zChevron(context), size: 18),
              label: Text(
                actionLabel,
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
              ),
            ),
        ],
      ),
    );
  }
}
