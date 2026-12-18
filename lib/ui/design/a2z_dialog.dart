// ============================================================
// A2Z Design Language 2.0 — الحوارات
// A2ZDialog + showA2ZConfirmDialog + showA2ZInfoDialog
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme.dart';
import 'a2z_button.dart';

class A2ZDialog extends StatelessWidget {
  const A2ZDialog({
    super.key,
    required this.title,
    this.message,
    this.icon,
    this.confirmLabel,
    this.cancelLabel,
    this.onConfirm,
    this.onCancel,
    this.danger = false,
    this.content,
  });

  final String title;
  final String? message;
  final IconData? icon;
  final String? confirmLabel;
  final String? cancelLabel;
  final VoidCallback? onConfirm;
  final VoidCallback? onCancel;
  final bool danger;

  /// محتوى إضافي بين الرسالة والأزرار (حقول إدخال، مبالغ...).
  final Widget? content;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final A2ZTokens t = A2ZTokens.of(context);
    final Color accent = danger ? t.danger : cs.primary;

    return Dialog(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 420),
        decoration: BoxDecoration(
          color: cs.surface,
          borderRadius: BorderRadius.circular(A2ZRadius.xl),
          border: Border.all(
            color: accent.withValues(alpha: 0.35),
            width: 1.2,
          ),
          boxShadow: A2ZShadow.floating(context),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(A2ZSpace.xxl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (icon != null) ...[
                Center(
                  child: Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: danger ? t.dangerSoft : cs.primaryContainer,
                      border: Border.all(
                        color: accent.withValues(alpha: 0.4),
                        width: 1.5,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      icon,
                      size: 26,
                      color: danger ? t.danger : cs.primary,
                    ),
                  ),
                ),
                const SizedBox(height: A2ZSpace.lg),
              ],
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  color: cs.onSurface,
                  height: 1.3,
                ),
              ),
              if ((message ?? '').isNotEmpty) ...[
                const SizedBox(height: A2ZSpace.sm),
                Text(
                  message!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13.5,
                    color: cs.onSurfaceVariant,
                    height: 1.55,
                  ),
                ),
              ],
              if (content != null) ...[
                const SizedBox(height: A2ZSpace.lg),
                content!,
              ],
              const SizedBox(height: A2ZSpace.xxl),
              Row(
                children: <Widget>[
                  if (cancelLabel != null) ...[
                    Expanded(
                      child: A2ZButton(
                        label: cancelLabel!,
                        variant: A2ZButtonVariant.outline,
                        onPressed: onCancel,
                        fullWidth: true,
                      ),
                    ),
                    const SizedBox(width: A2ZSpace.md),
                  ],
                  Expanded(
                    child: A2ZButton(
                      label: confirmLabel ?? 'حسناً',
                      variant: danger
                          ? A2ZButtonVariant.danger
                          : A2ZButtonVariant.primary,
                      onPressed: onConfirm,
                      fullWidth: true,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// حوار تأكيد — يعيد `true` عند التأكيد و`false` عند الإلغاء/الإغلاق.
Future<bool> showA2ZConfirmDialog(
  BuildContext context, {
  required String title,
  String? message,
  String confirmLabel = 'تأكيد',
  String cancelLabel = 'إلغاء',
  bool danger = false,
  IconData? icon,
  Widget? content,
}) async {
  try {
    HapticFeedback.mediumImpact();
  } catch (_) {}
  final bool? result = await showDialog<bool>(
    context: context,
    barrierLabel: 'إغلاق',
    barrierColor: Colors.black.withValues(alpha: 0.55),
    builder: (BuildContext ctx) => A2ZDialog(
      title: title,
      message: message,
      icon: icon ?? (danger ? Icons.warning_amber_rounded : Icons.help_outline_rounded),
      confirmLabel: confirmLabel,
      cancelLabel: cancelLabel,
      danger: danger,
      content: content,
      onCancel: () => Navigator.pop(ctx, false),
      onConfirm: () => Navigator.pop(ctx, true),
    ),
  );
  return result ?? false;
}

/// حوار معلومات/نجاح/خطأ بزر واحد.
Future<void> showA2ZInfoDialog(
  BuildContext context, {
  required String title,
  String? message,
  String confirmLabel = 'حسناً',
  IconData? icon,
  bool danger = false,
  Widget? content,
}) {
  return showDialog<void>(
    context: context,
    barrierLabel: 'إغلاق',
    barrierColor: Colors.black.withValues(alpha: 0.55),
    builder: (BuildContext ctx) => A2ZDialog(
      title: title,
      message: message,
      icon: icon ?? (danger ? Icons.error_outline_rounded : Icons.info_outline_rounded),
      confirmLabel: confirmLabel,
      danger: danger,
      content: content,
      onConfirm: () => Navigator.pop(ctx),
    ),
  );
}
