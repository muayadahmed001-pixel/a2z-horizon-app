// ============================================================
// A2Z HORIZON — العقد الموحد للورقات السفلية (Bottom Sheets)
// ناتج تدقيق من الألف إلى الياء (v15.4.2):
//   1) لا قصّ للمحتوى: isScrollControlled + سقف ارتفاع 92% + تمرير داخلي
//   2) لا دفن تحت الكيبورد: حشوة viewInsets ديناميكية
//   3) لا لمس لشريط النظام: حشوة viewPadding السفلية دائماً
//   4) ذيل ثابت اختياري (footer) للأزرار فوق المحتوى المتمرر
//   5) تدهور آمن على الويب (لا شريط نظام → الحشوات تصفّر نفسها)
// ============================================================
import 'package:flutter/material.dart';

/// الواجهة القانونية لفتح أي ورقة سفلية في التطبيق.
/// استبدل `showModalBottomSheet` بها في كل كود جديد.
class A2ZBottomSheet {
  A2ZBottomSheet._();

  static Future<T?> show<T>({
    required BuildContext context,
    required WidgetBuilder builder,
    String? title,
    String? subtitle,
    IconData? titleIcon,
    Widget? footer,
    Color? backgroundColor,
    Color? barrierColor,
    bool isDismissible = true,
    bool enableDrag = true,
    double maxHeightFactor = 0.92,
    bool showDragHandle = true,
  }) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      isDismissible: isDismissible,
      enableDrag: enableDrag,
      backgroundColor: backgroundColor ?? cs.surface,
      barrierColor: barrierColor ?? Colors.black.withValues(alpha: 0.55),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) {
        return A2ZSheetBody(
          maxHeightFactor: maxHeightFactor,
          showDragHandle: showDragHandle,
          title: title,
          subtitle: subtitle,
          titleIcon: titleIcon,
          footer: footer,
          child: builder(sheetCtx),
        );
      },
    );
  }
}

/// جسم الورقة الآمن — يلف أي محتوى بـ:
/// سقف ارتفاع + تمرير داخلي + وعي بالكيبورد + حشوة المنطقة الآمنة.
/// يمكن استخدامه داخل `showModalBottomSheet` القديمة عند الحاجة فقط.
class A2ZSheetBody extends StatelessWidget {
  const A2ZSheetBody({
    super.key,
    required this.child,
    this.title,
    this.subtitle,
    this.titleIcon,
    this.footer,
    this.backgroundColor,
    this.maxHeightFactor = 0.92,
    this.showDragHandle = true,
    this.scrollPaddingHorizontal = 16,
  });

  final Widget child;
  final String? title;
  final String? subtitle;
  final IconData? titleIcon;
  final Widget? footer;
  final Color? backgroundColor;
  final double maxHeightFactor;
  final bool showDragHandle;
  final double scrollPaddingHorizontal;

  @override
  Widget build(BuildContext context) {
    final MediaQueryData mq = MediaQuery.of(context);
    final ColorScheme cs = Theme.of(context).colorScheme;
    final bool hasHeader = title != null || subtitle != null;

    // v15.4.2-hotpfix: Flexible يجب أن يكون ابناً مباشراً للـ Column
    // (وضعه داخل Padding يرمي ParentData error وقت التشغيل — الورقة تظهر فارغة)
    final Widget body = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showDragHandle)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Center(
              child: Container(
                width: 44,
                height: 4,
                decoration: BoxDecoration(
                  color: cs.onSurfaceVariant.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
          ),
        if (hasHeader)
          Padding(
            padding: EdgeInsets.fromLTRB(20, showDragHandle ? 8 : 16, 20, 10),
            child: Row(
              children: [
                if (titleIcon != null) ...[
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: cs.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    alignment: Alignment.center,
                    child: Icon(titleIcon, size: 19, color: cs.primary),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (title != null)
                        Text(
                          title!,
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 15.5,
                            color: cs.onSurface,
                          ),
                        ),
                      if (subtitle != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitle!,
                          style: TextStyle(
                            fontSize: 11,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        Flexible(
          child: SingleChildScrollView(
            // الكيبورد: نرفع آخر المحتوى فوقه دائماً — لا دفن أبداً
            padding: EdgeInsets.fromLTRB(
              scrollPaddingHorizontal,
              0,
              scrollPaddingHorizontal,
              mq.viewInsets.bottom + mq.padding.bottom + 12,
            ),
            child: child,
          ),
        ),
        if (footer != null)
          Padding(
            padding: EdgeInsets.fromLTRB(
                scrollPaddingHorizontal, 8, scrollPaddingHorizontal, mq.padding.bottom + 12),
            child: footer!,
          ),
      ],
    );

    return Padding(
      padding: EdgeInsets.only(bottom: mq.viewInsets.bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: mq.size.height * maxHeightFactor),
        child: body,
      ),
    );
  }
}
