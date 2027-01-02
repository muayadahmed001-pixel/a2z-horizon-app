// ============================================================
// A2Z Design Language 2.0 — شريط حالة الشبكة
// offline / online / syncing مع إجراء إعادة المحاولة.
// ============================================================
import 'package:flutter/material.dart';

import '../../core/network/api_client.dart';
import '../../core/theme.dart';

enum A2ZNetworkStatus { offline, online, syncing }

class A2ZNetworkBanner extends StatefulWidget {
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
  State<A2ZNetworkBanner> createState() => _A2ZNetworkBannerState();
}

class _A2ZNetworkBannerState extends State<A2ZNetworkBanner> {
  /// v16.46.5 (QA r2 — مشترك): شريط «وضع عدم الاتصال» كان يظل معلقاً بعد عودة
  /// الخادم (استجابات 200) حتى يضغط المستخدم «إعادة المحاولة» يدوياً — مصدر
  /// الشريط (app.serverOnline) لا يُعاد تقييمه إلا عند تحديث كامل للحالة.
  /// الحل: الشريط يستمع بنفسه إلى ApiClient.serverOnline (العارض الذي يقلبه
  /// أي 2xx) ويختفي لحظة التحول الفعلي انقطاع→عودة. نمط التحول شرط أساسي:
  /// إن لم يُرصد انقطاع فعلي (جلسة محلية بلا خادم أصلاً) يبقى الشريط كما
  /// كان — رسالة «بياناتك محلية» مقصودة في الوضع المحلي.
  bool _observedOutage = false;
  bool _recovered = false;

  bool get _isOffline => widget.status == A2ZNetworkStatus.offline;

  @override
  void initState() {
    super.initState();
    if (!_isOffline) return;
    _observedOutage = !ApiClient.serverOnline.value;
    ApiClient.serverOnline.addListener(_onServerOnlineChanged);
  }

  @override
  void dispose() {
    if (_isOffline) ApiClient.serverOnline.removeListener(_onServerOnlineChanged);
    super.dispose();
  }

  void _onServerOnlineChanged() {
    if (!mounted || !_isOffline) return;
    final online = ApiClient.serverOnline.value;
    if (!online) {
      _observedOutage = true;
      return;
    }
    if (_observedOutage) {
      // عودة حقيقية بعد انقطاع مرصود (أي 2xx صفّرها العميل الموحد) — يختفي
      // الشريط فوراً بلا انتظار زر «إعادة المحاولة».
      setState(() => _recovered = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isOffline && _recovered) {
      // الخادم عاد فعلاً (استجابة ناجحة عبر العميل الموحد) — لا مكان لشريط
      // «وضع عدم الاتصال» فوق بوابة عاملة على خادم مستجيب.
      return const SizedBox.shrink();
    }
    final ColorScheme cs = Theme.of(context).colorScheme;
    final A2ZTokens t = A2ZTokens.of(context);

    late final Color fg;
    late final Color bg;
    late final Color border;
    late final IconData icon;
    late final String text;
    final bool showSpinner = widget.status == A2ZNetworkStatus.syncing;

    switch (widget.status) {
      case A2ZNetworkStatus.offline:
        fg = t.danger;
        bg = t.dangerSoft;
        border = t.danger.withValues(alpha: 0.30);
        icon = Icons.wifi_off_rounded;
        text = widget.message ?? 'لا يوجد اتصال بالإنترنت — تعمل الآن بالبيانات المحفوظة.';
      case A2ZNetworkStatus.online:
        fg = t.success;
        bg = t.successSoft;
        border = t.success.withValues(alpha: 0.30);
        icon = Icons.wifi_rounded;
        text = widget.message ?? 'تم استعادة الاتصال بالإنترنت.';
      case A2ZNetworkStatus.syncing:
        fg = cs.primary;
        bg = cs.primaryContainer.withValues(alpha: 0.65);
        border = cs.primary.withValues(alpha: 0.28);
        icon = Icons.sync_rounded;
        text = widget.message ?? 'جارٍ مزامنة بياناتك…';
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
          if (widget.onRetry != null)
            TextButton(
              onPressed: widget.onRetry,
              style: TextButton.styleFrom(
                foregroundColor: fg,
                minimumSize: const Size(48, 48),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                textStyle: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              child: Text(widget.retryLabel),
            ),
        ],
      ),
    );
  }
}
