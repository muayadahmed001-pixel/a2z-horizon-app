// ============================================================
// A2Z Design Language 2.0 — الورقات السفلية
// showA2ZSheet: عقد موحد (سقف ارتفاع، تمرير، كيبورد، منطقة آمنة).
// A2ZSheetHeader: مقبض سحب + عنوان + إجراء اختياري.
// ============================================================
import 'package:flutter/material.dart';

import '../../core/theme.dart';

/// رأس الورقة السفلية الموحد.
class A2ZSheetHeader extends StatelessWidget {
  const A2ZSheetHeader({
    super.key,
    this.title,
    this.subtitle,
    this.icon,
    this.action,
    this.showClose = true,
    this.onClose,
    this.showDragHandle = true,
  });

  final String? title;
  final String? subtitle;
  final IconData? icon;

  /// إجراء إضافي بجانب العنوان (قبل زر الإغلاق).
  final Widget? action;
  final bool showClose;
  final VoidCallback? onClose;
  final bool showDragHandle;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final bool hasTitle = (title ?? '').isNotEmpty;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (showDragHandle)
          Padding(
            padding: const EdgeInsets.only(top: 10, bottom: 6),
            child: Center(
              child: Container(
                width: 44,
                height: 4,
                decoration: BoxDecoration(
                  color: cs.onSurfaceVariant.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(A2ZRadius.full),
                ),
              ),
            ),
          ),
        if (hasTitle || icon != null || action != null || showClose)
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(20, 4, 12, 10),
            child: Row(
              children: <Widget>[
                if (icon != null) ...[
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: cs.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(A2ZRadius.sm),
                    ),
                    alignment: Alignment.center,
                    child: Icon(icon, size: 20, color: cs.primary),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      if (hasTitle)
                        Text(
                          title!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                            color: cs.onSurface,
                            height: 1.25,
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
                if (action != null) action!,
                if (showClose)
                  IconButton(
                    tooltip: 'إغلاق',
                    onPressed: onClose ?? () => Navigator.maybePop(context),
                    icon: const Icon(Icons.close_rounded, size: 20),
                  ),
              ],
            ),
          ),
        Divider(height: 1, color: cs.outline.withValues(alpha: 0.6)),
      ],
    );
  }
}

/// فتح ورقة سفلية موحدة — استبدل `showModalBottomSheet` بها.
Future<T?> showA2ZSheet<T>(
  BuildContext context, {
  String? title,
  String? subtitle,
  IconData? icon,
  Widget? action,
  Widget? footer,
  required Widget child,
  bool isDismissible = true,
  bool enableDrag = true,
  double maxHeightFactor = 0.92,
  bool showClose = true,
}) {
  final MediaQueryData mq = MediaQuery.of(context);
  final ColorScheme cs = Theme.of(context).colorScheme;
  final bool reduce = mq.disableAnimations;

  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    isDismissible: isDismissible,
    enableDrag: enableDrag,
    useSafeArea: true,
    barrierLabel: 'إغلاق',
    backgroundColor: cs.surface,
    shape: const RoundedRectangleBorder(borderRadius: A2ZRadius.sheetTop),
    sheetAnimationStyle: reduce
        ? const AnimationStyle(
            duration: Duration.zero,
            reverseDuration: Duration.zero,
          )
        : const AnimationStyle(
            duration: Duration(milliseconds: 220),
            reverseDuration: Duration(milliseconds: 160),
          ),
    builder: (BuildContext sheetCtx) {
      final double bottomInset = MediaQuery.paddingOf(sheetCtx).bottom;
      return Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(sheetCtx).bottom,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheetCtx).height * maxHeightFactor,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              A2ZSheetHeader(
                title: title,
                subtitle: subtitle,
                icon: icon,
                action: action,
                showClose: showClose,
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(20, 14, 20, 12 + bottomInset),
                  child: child,
                ),
              ),
              if (footer != null)
                Padding(
                  padding: EdgeInsets.fromLTRB(20, 4, 20, 12 + bottomInset),
                  child: footer,
                ),
            ],
          ),
        ),
      );
    },
  );
}
