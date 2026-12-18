// ============================================================
// A2Z Design Language 2.0 — شريط حالة الشبكة
// offline / online / syncing مع إجراء إعادة المحاولة.
// ============================================================
import 'package:flutter/material.dart';

import '../../core/theme.dart';

enum A2ZNetworkStatus { offline, online, syncing }

class A2ZNetworkBanner extends StatelessWidget {
  const A2ZNetworkBanner({
    super.key,
    this.status = A2ZNetworkStatus.offline,
    this.message,
    this.onRetry,
    this.retryLabel = 'إعادة المحاولة',
  });

  final A2ZNetworkStatus status;
  final String? message;
  final VoidCallback? onRetry;
  final String retryLabel;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final A2ZTokens t = A2ZTokens.of(context);

    late final Color fg;
    late final Color bg;
    late final Color border;
    late final IconData icon;
    late final String text;
    final bool showSpinner = status == A2ZNetworkStatus.syncing;

    switch (status) {
      case A2ZNetworkStatus.offline:
        fg = t.danger;
        bg = t.dangerSoft;
        border = t.danger.withValues(alpha: 0.30);
        icon = Icons.wifi_off_rounded;
        text = message ?? 'لا يوجد اتصال بالإنترنت — تعمل الآن بالبيانات المحفوظة.';
      case A2ZNetworkStatus.online:
        fg = t.success;
        bg = t.successSoft;
        border = t.success.withValues(alpha: 0.30);
        icon = Icons.wifi_rounded;
        text = message ?? 'تم استعادة الاتصال بالإنترنت.';
      case A2ZNetworkStatus.syncing:
        fg = cs.primary;
        bg = cs.primaryContainer.withValues(alpha: 0.65);
        border = cs.primary.withValues(alpha: 0.28);
        icon = Icons.sync_rounded;
        text = message ?? 'جارٍ مزامنة بياناتك…';
    }

    return AnimatedContainer(
      duration: A2ZMotion.durationOf(context, A2ZMotion.base),
      curve: A2ZMotion.curveOf(context),
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsetsDirectional.fromSTEB(14, 6, 8, 6),
      decoration: BoxDecoration(
        color: bg,
        border: Border(bottom: BorderSide(color: border)),
      ),
      child: Row(
        children: <Widget>[
          if (showSpinner)
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2, color: fg),
            )
          else
            Icon(icon, size: 19, color: fg),
          const SizedBox(width: A2ZSpace.sm),
          Expanded(
            child: Text(
              text,
              // سطران بحد أقصى بنقاط — الشريط مؤشر حالة لا يُتاح له النمو
              // غير المحدود: رسالة طويلة واحدة تزحزح المحتوى تحتها على
              // الشاشات الصغيرة (شاهدنا بطاقة مهمة الكابتن تختفي عن الرسم).
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: fg,
                height: 1.35,
              ),
            ),
          ),
          if (onRetry != null)
            TextButton(
              onPressed: onRetry,
              style: TextButton.styleFrom(
                foregroundColor: fg,
                minimumSize: const Size(48, 48),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                textStyle: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
              child: Text(retryLabel),
            ),
        ],
      ),
    );
  }
}
