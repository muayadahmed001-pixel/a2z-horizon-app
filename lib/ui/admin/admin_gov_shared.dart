// ============================================================
// A2Z HORIZON — عناصر مشتركة لشاشات حوكمة الإدارة الخادمية
// (بوابات اللوحات الرقابية، العقوبات، إغلاق الحسابات، التوقفات،
//  مراجعات المزودين، مراجع الريال الإقليمية)
// المشتركة: بوابة جلسة الإدارة + شريط متابعة العمليات ثنائية
// الطور مع استطلاع دوري + بطاقات KPI + رقائق الحالة.
// ============================================================
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants.dart';
import '../../core/network/api_client.dart';
import '../../core/theme.dart';
import '../../data/api/admin_gov_api.dart';
import '../../state/app_state.dart';
import '../common/server_ui_kit.dart';

// ============================================================
// 1) بوابة جلسة الإدارة — الشاشات الخادمية للإدارة فقط
// ============================================================

/// تحقق جلسة خادمية + دور ADMIN — وإلا تُعرض لافتة تفسيرية.
/// (هذه الشاشات تقرأ من REST الإداري مباشرة ولا تعمل محلياً)
bool govIsAdminSession(BuildContext context) {
  final app = context.read<AppState>();
  return app.hasServerSession && app.me?.role == Roles.admin;
}

/// لفّة المحتوى ببوابة الإدارة — تبقي الشاشة حية وتعرض لافتة إن
/// لم تتحقق الجلسة بدل تنفيذ أي طلب إداري.
class GovGate extends StatelessWidget {
  final Widget child;
  const GovGate({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final ok = govIsAdminSession(context);
    if (ok) return child;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: const [
        ServerNotice(
          message:
              'هذه الشاشة تعمل بجلسة إدارية متصلة بالخادم فقط — سجّل الدخول بحساب إدارة على الخادم ثم أعد فتحها.',
        ),
      ],
    );
  }
}

/// شاشة كاملة خلف بوابة الإدارة مع شريط علوي A2Z موحد
class GovPage extends StatelessWidget {
  final String title;
  final Widget body;
  final List<Widget>? actions;
  final Widget? floatingActionButton;

  const GovPage({
    super.key,
    required this.title,
    required this.body,
    this.actions,
    this.floatingActionButton,
  });

  @override
  Widget build(BuildContext context) {
    return ServerPage(
      title: title,
      actions: actions,
      body: GovGate(child: body),
      floatingActionButton: floatingActionButton,
    );
  }
}

/// أول 12 حرفاً من بصمة سداسية (أمان قصر النص دون استثناءات عند الفراغ)
String serverHashShort(dynamic value) {
  final s = serverTextOf(value).trim();
  return s.length <= 12 ? s : s.substring(0, 12);
}

// ============================================================
// 2) رقائق الحالة الملونة
// ============================================================
class GovStateChip extends StatelessWidget {
  final String? status;
  final bool? overridden; // فرض لون صريح (نجاح/فشل)
  const GovStateChip({super.key, required this.status, this.overridden});

  @override
  Widget build(BuildContext context) {
    final kind = overridden == null ? govStateOf(status) : (overridden! ? GovStateKind.ok : GovStateKind.bad);
    late final Color fg;
    late final Color bg;
    switch (kind) {
      case GovStateKind.ok:
        fg = A2Z.okOf(context);
        bg = A2Z.okSoftOf(context);
        break;
      case GovStateKind.warn:
        fg = A2Z.warnOf(context);
        bg = A2Z.warnSoftOf(context);
        break;
      case GovStateKind.bad:
        fg = A2Z.destructiveOf(context);
        bg = A2Z.badSoftOf(context);
        break;
      case GovStateKind.idle:
        fg = A2Z.ink3Of(context);
        bg = A2Z.softBgOf(context);
        break;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: fg.withValues(alpha: 0.35)),
      ),
      child: Text(
        govStatusLabel(status),
        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900, color: fg),
      ),
    );
  }
}

// ============================================================
// 3) بطاقة KPI رقابية
// ============================================================
class GovKpiCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color? accent;
  final String? sub;

  const GovKpiCard({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.accent,
    this.sub,
  });

  @override
  Widget build(BuildContext context) {
    final color = accent ?? A2Z.primaryOf(context);
    return ServerCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(9)),
                child: Icon(icon, size: 15, color: color),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                  style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context), fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17, color: color, fontFamily: 'A2Z'),
          ),
          if (sub != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(sub!, style: TextStyle(fontSize: 9.5, color: A2Z.ink3Of(context))),
            ),
        ],
      ),
    );
  }
}

/// شبكة KPI متجاوبة (2 أو 3 أعمدة حسب العرض)
class GovKpiGrid extends StatelessWidget {
  final List<Widget> cards;
  const GovKpiGrid({super.key, required this.cards});

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.of(context).size.width >= 640;
    return GridView.count(
      crossAxisCount: wide ? 4 : 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 1.62,
      children: cards,
    );
  }
}

// ============================================================
// 4) شريط متابعة عملية ثنائية الطور — مع استطلاع دوري قابل للإلغاء
// ============================================================
/// شريط متابعة العملية: رقم المفتاح + الحالة + تحديث يدوي + استطلاع
/// تلقائي كل 5 ثوانٍ (يُلغى في dispose). يُستخدم بعد إرسال قرار
/// مراجعة قد يبقى معلقاً (مراجعة الإدارة على الخادم).
class GovOpStatusBanner extends StatefulWidget {
  /// العملية المُرسلة (المفتاح + الجسد + مسار الحالة)
  final GovOperation operation;

  /// مستقبل الحالة — يستدعى بمفتاح العملية عند كل استطلاع
  final Future<Map<String, dynamic>> Function(String key) poller;

  /// عند اكتمال العملية (found=true) — لإظهار/تحديث الإيصال
  final void Function(Map<String, dynamic> status)? onCompleted;

  /// عند إلغاء النية (void) بنجاح
  final VoidCallback? onVoided;

  const GovOpStatusBanner({
    super.key,
    required this.operation,
    required this.poller,
    this.onCompleted,
    this.onVoided,
  });

  @override
  State<GovOpStatusBanner> createState() => _GovOpStatusBannerState();
}

class _GovOpStatusBannerState extends State<GovOpStatusBanner> {
  Timer? _timer;
  Map<String, dynamic>? _status;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _poll();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _poll());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _poll() async {
    if (!mounted || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final status = await widget.poller(widget.operation.key);
      if (!mounted) return;
      setState(() => _status = status);
      if (serverBool(status['found'])) {
        _timer?.cancel();
        widget.onCompleted?.call(status);
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final found = _status != null && serverBool(_status!['found']);
    final voided = _status != null && serverBool(_status!['voided']);
    return ServerCard(
      color: A2Z.warnSoftOf(context),
      borderColor: A2Z.warnOf(context).withValues(alpha: 0.4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.pending_actions_rounded, size: 17, color: A2Z.warnOf(context)),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  widget.operation.label,
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5, color: A2Z.inkOf(context)),
                ),
              ),
              if (_busy)
                const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
              else
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'تحديث الحالة',
                  onPressed: _poll,
                  icon: Icon(Icons.refresh_rounded, size: 17, color: A2Z.warnOf(context)),
                ),
            ],
          ),
          const SizedBox(height: 6),
          ServerInfoRow(label: 'مفتاح العملية', value: widget.operation.key, icon: Icons.vpn_key_rounded),
          ServerInfoRow(
            label: 'الحالة',
            value: found
                ? 'مكتملة على الخادم — الإيصال جاهز'
                : voided
                    ? 'نية ملغاة (منع التنفيذ)'
                    : 'قيد التنفيذ أو بانتظار الاكتمال',
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                _error!,
                style: TextStyle(fontSize: 10.5, color: A2Z.destructiveOf(context)),
              ),
            ),
          if (found && widget.onCompleted != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: ServerSecondaryButton(label: 'اعرض الإيصال وحدّث الشاشة', onPressed: () => widget.onCompleted!(_status!)),
            ),
        ],
      ),
    );
  }
}

// ============================================================
// 5) حالة تحميل/فراغ/خطأ موحّدة للشاشات الخادمية
// ============================================================
class GovLoading extends StatelessWidget {
  final String label;
  const GovLoading(this.label, {super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 12),
            Text(label, style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context), fontWeight: FontWeight.w700)),
          ],
        ),
      ),
    );
  }
}

class GovErrorCard extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const GovErrorCard({super.key, required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return ServerCard(
      color: A2Z.badSoftOf(context),
      borderColor: A2Z.destructiveOf(context).withValues(alpha: 0.35),
      child: Column(
        children: [
          Icon(Icons.cloud_off_rounded, size: 30, color: A2Z.destructiveOf(context)),
          const SizedBox(height: 8),
          Text(
            'تعذر الاتصال بخادم الإدارة',
            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: A2Z.destructiveOf(context)),
          ),
          const SizedBox(height: 6),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context), height: 1.5),
          ),
          const SizedBox(height: 12),
          ServerPrimaryButton(label: 'إعادة المحاولة', icon: Icons.refresh_rounded, onPressed: onRetry),
        ],
      ),
    );
  }
}

// ============================================================
// 6) لافتة وضع عدم الاتصال بالخادم (قاطع الدائرة في ApiClient)
// ============================================================
class GovOfflineNotice extends StatelessWidget {
  const GovOfflineNotice({super.key});

  @override
  Widget build(BuildContext context) {
    if (!ApiClient.isServerSuspectedOffline) return const SizedBox.shrink();
    final reason = ApiClient.lastServerFailureReason ?? 'انقطاع مؤقت بالشبكة';
    return ServerNotice(message: 'وضع عدم الاتصال: $reason', error: true);
  }
}

/// استطلاع ثنائي الطور مبسط للاستخدام داخل شاشات المراجعة:
/// [poll] يستدعى دورياً كل 5 ثوانٍ حتى يعود found=true فيوقف الاستطلاع.
mixin GovOpPolling<T extends StatefulWidget> on State<T> {
  Timer? _govPollTimer;

  void govStartPolling(void Function() tick, {Duration interval = const Duration(seconds: 5)}) {
    _govPollTimer?.cancel();
    _govPollTimer = Timer.periodic(interval, (_) {
      if (mounted) tick();
    });
  }

  void govStopPolling() => _govPollTimer?.cancel();

  @override
  void dispose() {
    _govPollTimer?.cancel();
    super.dispose();
  }
}
