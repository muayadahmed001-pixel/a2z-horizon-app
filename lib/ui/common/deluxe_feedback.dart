// ============================================================
// A2Z HORIZON — نظام الإشعارات والنوافذ المنبثقة الفاخرة (Deluxe Feedback & Alerts)
// نوافذ منبثقة، بطاقات توست عائمة، تنبيهات زجاجية، وأيقونات FontAwesome احترافية
// ============================================================
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/theme.dart';

enum ToastType { success, error, warning, info }

/// هل يحتوي النص أحرفاً عربية؟ — يُستخدم لتحديد اتجاه عرض سطر المبلغ:
/// الأرقام/اللاتينية تُعرض LTR، والجمل العربية تبقى باتجاهها الطبيعي (RTL).
bool _hasArabic(String s) => RegExp(r'[\u0600-\u06FF]').hasMatch(s);

class A2ZToast {
  A2ZToast._();

  static void show(
    BuildContext context,
    String message, {
    String? title,
    ToastType type = ToastType.info,
    Duration duration = const Duration(milliseconds: 2800),
  }) {
    try {
      HapticFeedback.lightImpact();
    } catch (_) {}

    final overlay = Overlay.maybeOf(context);
    if (overlay == null) {
      // Fallback to ScaffoldMessenger if overlay is not available
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: type == ToastType.error
              ? const Color(0xFFC62828)
              : type == ToastType.success
                  ? const Color(0xFF10B981)
                  : const Color(0xFF0F2B48),
        ),
      );
      return;
    }

    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (ctx) => _DeluxeToastWidget(
        title: title,
        message: message,
        type: type,
        duration: duration,
        onDismiss: () {
          if (entry.mounted) entry.remove();
        },
      ),
    );

    overlay.insert(entry);
  }

  static void success(BuildContext context, String message, {String? title}) =>
      show(context, message, title: title, type: ToastType.success);

  static void error(BuildContext context, String message, {String? title}) =>
      show(context, message, title: title, type: ToastType.error, duration: const Duration(milliseconds: 3800));

  static void warning(BuildContext context, String message, {String? title}) =>
      show(context, message, title: title, type: ToastType.warning);

  static void info(BuildContext context, String message, {String? title}) =>
      show(context, message, title: title, type: ToastType.info);
}

class _DeluxeToastWidget extends StatefulWidget {
  final String? title;
  final String message;
  final ToastType type;
  final Duration duration;
  final VoidCallback onDismiss;

  const _DeluxeToastWidget({
    this.title,
    required this.message,
    required this.type,
    required this.duration,
    required this.onDismiss,
  });

  @override
  State<_DeluxeToastWidget> createState() => _DeluxeToastWidgetState();
}

class _DeluxeToastWidgetState extends State<_DeluxeToastWidget> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _fade;
  late final Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 320));
    _fade = CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic);
    _slide = Tween<Offset>(begin: const Offset(0, 0.4), end: Offset.zero).animate(
      CurvedAnimation(parent: _ctrl, curve: Curves.easeOutBack),
    );

    _ctrl.forward();

    Future.delayed(widget.duration, () {
      if (mounted) {
        _ctrl.reverse().then((_) {
          if (mounted) widget.onDismiss();
        });
      }
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Color get _accentColor {
    switch (widget.type) {
      case ToastType.success:
        return const Color(0xFF10B981); // Emerald
      case ToastType.error:
        return const Color(0xFFEF4444); // Crimson
      case ToastType.warning:
        return A2Z.warnOf(context); // v16.42: تحذير الهوية بدل كهرمان F59E0B الدخيل
      case ToastType.info:
        return A2Z.primaryOf(context);
    }
  }

  IconData get _icon {
    switch (widget.type) {
      case ToastType.success:
        return Icons.check_circle_rounded;
      case ToastType.error:
        return Icons.error_rounded;
      case ToastType.warning:
        return Icons.warning_rounded;
      case ToastType.info:
        return Icons.info_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return Positioned(
      // أسفل الشاشة فوق شريط التنقل العائم: الإشعارات العلوية كانت تغطي ترويسة التطبيق
      bottom: media.padding.bottom + 92,
      left: 16,
      right: 16,
      child: FadeTransition(
        opacity: _fade,
        child: SlideTransition(
          position: _slide,
          child: Material(
            color: Colors.transparent,
            child: GestureDetector(
              onTap: () {
                _ctrl.reverse().then((_) => widget.onDismiss());
              },
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.35),
                      blurRadius: 24,
                      offset: const Offset(0, 10),
                    ),
                    BoxShadow(
                      color: _accentColor.withValues(alpha: 0.15),
                      blurRadius: 16,
                      spreadRadius: 1,
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                      decoration: BoxDecoration(
                        color: const Color(0xE80D1F38), // Midnight glass
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: _accentColor.withValues(alpha: 0.45),
                          width: 1.2,
                        ),
                      ),
                      child: Row(
                        children: [
                          // Glowing Icon Badge
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: _accentColor.withValues(alpha: 0.18),
                              border: Border.all(color: _accentColor.withValues(alpha: 0.5), width: 1.5),
                            ),
                            child: Center(
                              child: Icon(_icon, color: _accentColor, size: 18),
                            ),
                          ),
                          const SizedBox(width: 14),
                          // Content
                          Expanded(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (widget.title != null) ...[
                                  Text(
                                    widget.title!,
                                    style: TextStyle(
                                      color: _accentColor,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: 0.2,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                ],
                                Text(
                                  widget.message,
                                  style: const TextStyle(
                                    color: Color(0xFFF1F5F9),
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    height: 1.35,
                                  ),
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          // Dismiss hint
                          Icon(Icons.close_rounded, size: 16, color: Colors.white.withValues(alpha: 0.4)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ============================================================
// النوافذ المنبثقة الملكية (Deluxe Dialogs)
// ============================================================
class A2ZDialogs {
  A2ZDialogs._();

  /// نافذة تأكيد عملية مع تفاصيل مالية أو تحذيرية
  static Future<bool> confirm(
    BuildContext context, {
    required String title,
    required String message,
    String? subMessage,
    String? amountLine,
    String confirmLabel = 'تأكيد ومتابعة',
    String cancelLabel = 'تراجع',
    bool danger = false,
    IconData? icon,
  }) async {
    try {
      HapticFeedback.mediumImpact();
    } catch (_) {}

    final result = await showGeneralDialog<bool>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'إغلاق',
      barrierColor: Colors.black.withValues(alpha: 0.65),
      transitionDuration: const Duration(milliseconds: 280),
      pageBuilder: (ctx, anim1, anim2) => const SizedBox.shrink(),
      transitionBuilder: (ctx, anim, _, child) {
        final cs = Theme.of(ctx).colorScheme;
        final bool isDark = Theme.of(ctx).brightness == Brightness.dark;
        final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutBack);
        return ScaleTransition(
          scale: Tween<double>(begin: 0.88, end: 1.0).animate(curved),
          child: FadeTransition(
            opacity: anim,
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
              child: Dialog(
                backgroundColor: Colors.transparent,
                insetPadding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
                child: Container(
                  constraints: const BoxConstraints(maxWidth: 420),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF0F2038) : cs.surface, // كحلي ليلي / أبيض نهاري حسب الثيم
                    borderRadius: BorderRadius.circular(26),
                    border: Border.all(
                      color: danger
                          ? const Color(0xFFEF4444).withValues(alpha: 0.6)
                          : (isDark ? cs.primary.withValues(alpha: 0.35) : A2Z.lineOf(ctx)),
                      width: 1.5,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.5),
                        blurRadius: 32,
                        offset: const Offset(0, 16),
                      ),
                      BoxShadow(
                        color: (danger ? const Color(0xFFEF4444) : cs.primary).withValues(alpha: 0.15),
                        blurRadius: 20,
                      ),
                    ],
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(22),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Icon Ring
                        Center(
                          child: Container(
                            width: 58,
                            height: 58,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: LinearGradient(
                                colors: danger
                                    ? [const Color(0xFFEF4444).withValues(alpha: 0.25), const Color(0xFF991B1B).withValues(alpha: 0.1)]
                                    : [cs.primary, cs.primary.withValues(alpha: 0.65)],
                                begin: Alignment.topRight,
                                end: Alignment.bottomLeft,
                              ),
                              border: Border.all(
                                color: danger ? const Color(0xFFEF4444) : cs.primary.withValues(alpha: 0.4),
                                width: 1.8,
                              ),
                            ),
                            child: Center(
                              child: Icon(
                                (icon is IconData ? icon : null) ?? (danger ? Icons.warning_rounded : Icons.shield_rounded),
                                color: danger ? const Color(0xFFEF4444) : Colors.white,
                                size: 24,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        // Title
                        Text(
                          title,
                          style: TextStyle(
                            color: A2Z.inkOf(ctx),
                            fontSize: 17,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.2,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 10),
                        // Amount Line or Highlight
                        if (amountLine != null && amountLine.isNotEmpty) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            decoration: BoxDecoration(
                              color: danger ? const Color(0x30EF4444) : A2Z.softBgOf(ctx),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: danger ? const Color(0x60EF4444) : A2Z.lineOf(ctx),
                              ),
                            ),
                            child: Text(
                              amountLine,
                              style: TextStyle(
                                color: danger ? const Color(0xFFFCA5A5) : A2Z.primaryOf(ctx),
                                fontWeight: FontWeight.w900,
                                fontSize: 15,
                              ),
                              textAlign: TextAlign.center,
                              // فرض LTR على جملة عربية كان يعكس ترتيب كلماتها
                              textDirection: _hasArabic(amountLine) ? null : TextDirection.ltr,
                            ),
                          ),
                          const SizedBox(height: 10),
                        ],
                        // Message
                        Text(
                          message,
                          style: TextStyle(
                            color: A2Z.inkSoftOf(ctx),
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            height: 1.5,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        if (subMessage != null && subMessage.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(
                            subMessage,
                            style: TextStyle(
                              color: A2Z.mutedOf(ctx),
                              fontSize: 11.5,
                              fontWeight: FontWeight.w400,
                              height: 1.4,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                        const SizedBox(height: 22),
                        // Actions
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed: () => Navigator.pop(ctx, false),
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(0, 44),
                                  padding: const EdgeInsets.symmetric(vertical: 12),
                                  side: BorderSide(color: A2Z.lineOf(ctx)),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                ),
                                child: Text(
                                  cancelLabel,
                                  style: TextStyle(color: A2Z.inkSoftOf(ctx), fontWeight: FontWeight.w700, fontSize: 13),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Container(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(14),
                                  gradient: danger
                                      ? const LinearGradient(colors: [Color(0xFFEF4444), Color(0xFFB91C1C)])
                                      : const LinearGradient(colors: [A2Z.gradA, A2Z.gradB]),
                                  boxShadow: [
                                    BoxShadow(
                                      color: (danger ? const Color(0xFFEF4444) : cs.primary).withValues(alpha: 0.35),
                                      blurRadius: 12,
                                      offset: const Offset(0, 4),
                                    ),
                                  ],
                                ),
                                child: ElevatedButton(
                                  onPressed: () => Navigator.pop(ctx, true),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.transparent,
                                    shadowColor: Colors.transparent,
                                    minimumSize: const Size(0, 44),
                                    padding: const EdgeInsets.symmetric(vertical: 12),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                  ),
                                  child: Text(
                                    confirmLabel,
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w900,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );

    return result ?? false;
  }

  /// ورقة سفلية فاخرة بنمط Glassmorphism
  static Future<T?> sheet<T>(
    BuildContext context, {
    required String title,
    String? subTitle,
    Widget? leadingIcon,
    required Widget child,
  }) {
    return showModalBottomSheet<T>(
      context: context,
      // v16.30 (QA): تسمية عربية لقارئ الشاشة بدل «رفض» الافتراضية
      barrierLabel: 'إغلاق',
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final cs = Theme.of(ctx).colorScheme;
        final bool isLight = Theme.of(ctx).brightness == Brightness.light;
        final Color surface = cs.surface;
        final Color titleColor = A2Z.inkOf(ctx);
        final Color subColor = isLight ? cs.onSurfaceVariant : const Color(0xFF94A3B8);
        final Color accent = cs.primary;
        final Color dividerColor = isLight ? cs.outline.withValues(alpha: 0.45) : const Color(0x306090D0);
        // الكيبورد: نرفع الورقة فوق viewInsets مرة واحدة + منطقة آمنة سفلية
        return Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
            child: SafeArea(
              top: false,
              child: Container(
                constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.88),
                decoration: BoxDecoration(
                  color: surface,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                  border: Border.all(color: accent.withValues(alpha: 0.45), width: 1.2),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.6),
                      blurRadius: 36,
                      offset: const Offset(0, -10),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Drag handle
                    Center(
                      child: Container(
                        margin: const EdgeInsets.only(top: 10, bottom: 6),
                        width: 44,
                        height: 4,
                        decoration: BoxDecoration(
                          color: subColor.withValues(alpha: 0.5),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    // Header
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                      child: Row(
                        children: [
                          if (leadingIcon != null) ...[
                            leadingIcon,
                            const SizedBox(width: 10),
                          ],
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  title,
                                  style: TextStyle(
                                    color: titleColor,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                                if (subTitle != null) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    subTitle,
                                    style: TextStyle(
                                      color: subColor,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'إغلاق',
                            icon: Icon(Icons.close_rounded, size: 18, color: subColor),
                            onPressed: () => Navigator.pop(ctx),
                            style: IconButton.styleFrom(
                              backgroundColor: subColor.withValues(alpha: 0.08),
                              shape: const CircleBorder(),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Divider(color: dividerColor, height: 1),
                    Flexible(child: child),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
