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

class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return Scaffold(
      appBar: A2ZAppBar(
        title: 'الإشعارات',
        actions: [
          TextButton(
            onPressed: () async {
              // v16.1: الخادم ثم المحلي — بلا إعادة جلب كاملة
              await app.markAllNotificationsRead();
            },
            child: const Text('تعليم الكل مقروءاً'),
          ),
        ],
      ),
      body: FutureBuilder<List<NotificationRow>>(
        future: app.repo.notifications(app.me!.id),
        builder: (context, snap) {
          final list = snap.data ?? [];
          if (list.isEmpty) return const EmptyState(icon: '🔔', title: 'لا إشعارات بعد', sub: 'كل حركة مالية أو طلب ستصلك هنا فوراً');
          return ListView(
            padding: const EdgeInsets.all(16),
            children: list
                .map((n) => Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      color: n.read == 1 ? A2Z.surfaceOf(context) : A2Z.secondaryContainer.withValues(alpha: 0.4),
                      child: ListTile(
                        leading: Text(_emoji(n.type), style: const TextStyle(fontSize: 20)),
                        title: Text(n.title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5)),
                        subtitle: Text(n.body, style: TextStyle(fontSize: 12, height: 1.6, color: A2Z.ink3Of(context))),
                        trailing: Text(Dates.ago(n.createdAt), style: TextStyle(fontSize: 10, color: A2Z.inkSoftOf(context))),
                      ),
                    ))
                .toList(),
          );
        },
      ),
    );
  }

  String _emoji(String type) => switch (type) {
        'order' => '📦',
        'wallet' => '💰',
        'pos' => '🧾',
        'refund' => '↩️',
        'family' => '👨‍👩‍👧',
        _ => '🔔',
      };
}
