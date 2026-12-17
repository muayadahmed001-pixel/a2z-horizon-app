// ============================================================
// A2Z HORIZON — الإشعارات (مشتركة لكل الأدوار)
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/format.dart';
import '../core/theme.dart';
import '../data/models.dart';
import '../state/app_state.dart';
import 'common/widgets.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  Future<List<NotificationRow>>? _future;
  bool _markingAll = false;

  @override
  void initState() {
    super.initState();
    _future = context.read<AppState>().repo.notifications(context.read<AppState>().me!.id);
  }

  Future<void> _reload() async {
    final app = context.read<AppState>();
    setState(() {
      _future = app.repo.notifications(app.me!.id);
    });
  }

  Future<void> _markAll() async {
    if (_markingAll) return;
    final app = context.read<AppState>();
    setState(() => _markingAll = true);
    try {
      await app.markAllNotificationsRead();
      await _reload();
      if (!mounted) return;
      toast(context, 'تم تعليم كل الإشعارات مقروءة');
    } catch (_) {
      if (!mounted) return;
      toast(context, 'تعذر تحديث الإشعارات', error: true);
    } finally {
      if (mounted) setState(() => _markingAll = false);
    }
  }

  Future<void> _open(NotificationRow n) async {
    final app = context.read<AppState>();
    await app.markNotificationRead(n);
    if (!mounted) return;
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: A2ZAppBar(
        title: 'الإشعارات',
        actions: [
          TextButton(
            onPressed: _markingAll ? null : _markAll,
            child: _markingAll
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('تعليم الكل مقروءاً'),
          ),
        ],
      ),
      body: FutureBuilder<List<NotificationRow>>(
        future: _future,
        builder: (context, snap) {
          // لا تُظهر «لا إشعارات» أثناء التحميل أو عند الخطأ
          if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
            return const LoadingView();
          }
          if (snap.hasError) {
            return ErrorRetryCard(
              label: 'تعذر تحميل الإشعارات',
              onRetry: _reload,
            );
          }
          final list = snap.data ?? [];
          if (list.isEmpty) {
            return const EmptyState(
              icon: Icons.notifications_none_rounded,
              title: 'لا إشعارات بعد',
              sub: 'كل حركة مالية أو طلب ستصلك هنا فوراً',
            );
          }
          return RefreshIndicator(
            onRefresh: _reload,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: list
                  .map((n) => Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        color: n.read == 1 ? A2Z.surfaceOf(context) : A2Z.secondaryContainer.withValues(alpha: 0.35),
                        child: ListTile(
                          // لمس الإشعار يعلمه مقروءاً (محلياً + الخادم)
                          onTap: () => _open(n),
                          // أيقونة مادية بدل الإيموجي (قاعدة: لا إيموجي في الواجهة)
                          leading: _leadingIcon(n.type, n.read == 1),
                          title: Text(n.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: A2Z.inkOf(context))),
                          subtitle: Text(n.body,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 12, height: 1.6, color: A2Z.inkSoftOf(context))),
                          trailing: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 72),
                            child: Text(Dates.ago(n.createdAt),
                                maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10, color: A2Z.inkSoftOf(context))),
                          ),
                        ),
                      ))
                  .toList(),
            ),
          );
        },
      ),
    );
  }

  (IconData, Color) _iconFor(String type) => switch (type) {
        'order' => (Icons.inventory_2_outlined, const Color(0xFF7C3AED)),
        'wallet' => (Icons.account_balance_wallet_outlined, const Color(0xFF059669)),
        'pos' => (Icons.point_of_sale_outlined, const Color(0xFF0284C7)),
        'refund' => (Icons.undo_rounded, const Color(0xFFD97706)),
        'family' => (Icons.family_restroom_rounded, const Color(0xFFDB2777)),
        'reward' => (Icons.emoji_events_outlined, const Color(0xFFB45309)),
        'device' => (Icons.devices_rounded, const Color(0xFF334155)),
        _ => (Icons.notifications_outlined, const Color(0xFF2563EB)),
      };

  /// أيقونة الإشعار: دائرة ملونة باهتة للقراءة، أقوى للمقروء
  Widget _leadingIcon(String type, bool read) {
    final (icon, tint) = _iconFor(type);
    return Container(
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        color: tint.withValues(alpha: read ? 0.10 : 0.18),
        borderRadius: BorderRadius.circular(13),
      ),
      alignment: Alignment.center,
      child: Icon(icon, color: read ? tint.withValues(alpha: 0.7) : tint, size: 22),
    );
  }
}
