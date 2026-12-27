// ============================================================
// A2Z HORIZON — الإشعارات (مشتركة لكل الأدوار)
// v16.40 (المرحلة أ): إعادة بناء الشاشة على نظام التصميم
// A2Z Design Language 2.0 — رأس موحد، تبويبات (الكل/غير المقروءة)،
// بطاقات إشعارات بشارات دلالية، حالات فراغ/خطأ/تحميل موحدة،
// دعم كامل للوضع الفاتح والليلي وRTL.
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../data/models.dart';
import '../state/app_state.dart';
import 'design/a2z_app_bar.dart';
import 'design/a2z_card.dart';
import 'design/a2z_feedback.dart';
import 'design/a2z_navigation.dart';
import 'design/a2z_page_scaffold.dart';
import 'design/foundation.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  Future<List<NotificationRow>>? _future;
  bool _markingAll = false;

  /// 0 = الكل، 1 = غير المقروءة فقط.
  int _filter = 0;

  /// v16.46.3 (PERF-ROLES): تعليم تفاؤلي — الإشعار يظهر مقروءاً فور الضغطة
  /// قبل أن يكتمل الطلب؛ بعد إعادة التحميل تُصحَّح الحالة من القاعدة (ويعود
  /// غير مقروء إن فشل التعليم) مع توست خطأ.
  final Set<int> _optimisticRead = <int>{};

  bool _isRead(NotificationRow n) => n.read == 1 || _optimisticRead.contains(n.id);

  @override
  void initState() {
    super.initState();
    _future = context.read<AppState>().repo.notifications(context.read<AppState>().me!.id);
  }

  /// يعيد الصفوف المحمّلة (أو null عند الخطأ) ليتحقق التعليم التفاؤلي منها.
  Future<List<NotificationRow>?> _reload() async {
    final app = context.read<AppState>();
    final Future<List<NotificationRow>> next = app.repo.notifications(app.me!.id);
    setState(() {
      _future = next;
    });
    // ننتظر انتهاء التحميل حتى يعمل مؤشر السحب للتحديث (RefreshIndicator)
    try {
      return await next;
    } catch (_) {
      return null;
    }
  }

  Future<void> _markAll() async {
    if (_markingAll) return;
    final app = context.read<AppState>();
    setState(() => _markingAll = true);
    try {
      await app.markAllNotificationsRead();
      await _reload();
      if (!mounted) return;
      showA2ZToast(context, 'تم تعليم كل الإشعارات مقروءة', type: A2ZToastType.success);
    } catch (_) {
      if (!mounted) return;
      showA2ZToast(context, 'تعذر تحديث الإشعارات', type: A2ZToastType.error);
    } finally {
      if (mounted) setState(() => _markingAll = false);
    }
  }

  Future<void> _open(NotificationRow n) async {
    final app = context.read<AppState>();
    if (n.read != 1) setState(() => _optimisticRead.add(n.id));
    await app.markNotificationRead(n);
    if (!mounted) return;
    // التحميل يُصحِّح الحالة من القاعدة: مقروءة بعد نجاح الطلب، أو غير
    // مقروءة (تراجع تلقائي) إن فشل — مع توست يوضح السبب.
    final List<NotificationRow>? rows = await _reload();
    if (!mounted || n.read == 1) return;
    if (rows == null || rows.any((NotificationRow r) => r.id == n.id && r.read != 1)) {
      showA2ZToast(context, 'تعذر تعليم الإشعار مقروءاً', type: A2ZToastType.error);
    }
    setState(() => _optimisticRead.remove(n.id));
  }

  @override
  Widget build(BuildContext context) {
    return A2ZPageScaffold(
      appBar: A2ZAppBar(
        title: 'الإشعارات',
        actions: <Widget>[
          TextButton(
            onPressed: _markingAll ? null : _markAll,
            child: _markingAll
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text(
                    'تعليم الكل مقروءاً',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
          ),
          const SizedBox(width: A2ZSpace.xs),
        ],
      ),
      body: FutureBuilder<List<NotificationRow>>(
        future: _future,
        builder: (BuildContext context, AsyncSnapshot<List<NotificationRow>> snap) {
          // لا تُظهر «لا إشعارات» أثناء التحميل أو عند الخطأ
          if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
            return ListView(
              padding: const EdgeInsets.all(A2ZSpace.lg),
              children: <Widget>[
                const A2ZSkeleton(width: 120, height: 14),
                const SizedBox(height: A2ZSpace.md),
                A2ZCard(
                  padding: const EdgeInsets.all(A2ZSpace.lg),
                  child: A2ZSkeletonList(count: 5),
                ),
              ],
            );
          }
          if (snap.hasError) {
            return Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(A2ZSpace.lg),
                child: A2ZErrorState(
                  message: 'تعذر تحميل الإشعارات',
                  onRetry: _reload,
                ),
              ),
            );
          }
          final List<NotificationRow> all = snap.data ?? const <NotificationRow>[];
          final int unread = all.where((NotificationRow n) => !_isRead(n)).length;

          if (all.isEmpty) {
            return RefreshIndicator(
              onRefresh: _reload,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.symmetric(vertical: A2ZSpace.xxxl),
                children: const <Widget>[
                  A2ZEmptyState(
                    icon: Icons.notifications_none_rounded,
                    title: 'لا إشعارات بعد',
                    message: 'كل حركة مالية أو طلب ستصلك هنا فوراً',
                  ),
                ],
              ),
            );
          }

          final List<NotificationRow> visible = _filter == 1
              ? all.where((NotificationRow n) => !_isRead(n)).toList()
              : all;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const SizedBox(height: A2ZSpace.sm),
              A2ZFilterTabs(
                tabs: <A2ZFilterTab>[
                  A2ZFilterTab('الكل', count: all.length),
                  A2ZFilterTab(
                    'غير المقروءة',
                    icon: Icons.mark_email_unread_outlined,
                    count: unread,
                  ),
                ],
                selectedIndex: _filter,
                onChanged: (int i) => setState(() => _filter = i),
              ),
              const SizedBox(height: A2ZSpace.sm),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: _reload,
                  child: visible.isEmpty
                      ? ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.symmetric(vertical: A2ZSpace.xl),
                          children: const <Widget>[
                            A2ZEmptyState(
                              icon: Icons.mark_email_read_outlined,
                              title: 'لا توجد إشعارات غير مقروءة',
                              message: 'قرأت كل شيء — إشعاراتك الجديدة ستظهر هنا.',
                              compact: true,
                            ),
                          ],
                        )
                      : ListView.builder(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(
                            A2ZSpace.lg,
                            A2ZSpace.xs,
                            A2ZSpace.lg,
                            A2ZSpace.xxxl,
                          ),
                          itemCount: visible.length,
                          itemBuilder: (BuildContext context, int i) =>
                              _NotificationCard(
                            item: visible[i],
                            unread: !_isRead(visible[i]),
                            onTap: () => _open(visible[i]),
                          ),
                        ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _NotificationCard extends StatelessWidget {
  const _NotificationCard({required this.item, required this.unread, required this.onTap});

  final NotificationRow item;

  /// حالة «غير مقروء» المعروضة (تشمل التعليم التفاؤلي قبل اكتمال الطلب).
  final bool unread;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    return A2ZCard(
      margin: const EdgeInsets.only(bottom: A2ZSpace.sm),
      padding: const EdgeInsets.symmetric(
        horizontal: A2ZSpace.lg,
        vertical: A2ZSpace.md,
      ),
      onTap: onTap,
      accent: unread ? cs.primary : null,
      selected: unread,
      semanticLabel: '${unread ? 'غير مقروء: ' : ''}${item.title}',
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _NotificationIcon(type: item.type, unread: unread),
          const SizedBox(width: A2ZSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        item.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: unread ? FontWeight.w600 : FontWeight.w500,
                          fontSize: 13.5,
                          height: 1.35,
                          color: cs.onSurface,
                        ),
                      ),
                    ),
                    if (unread) ...<Widget>[
                      const SizedBox(width: A2ZSpace.sm),
                      Container(
                        width: 9,
                        height: 9,
                        margin: const EdgeInsets.only(top: 5),
                        decoration: BoxDecoration(
                          color: cs.primary,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ],
                  ],
                ),
                if (item.body.isNotEmpty) ...<Widget>[
                  const SizedBox(height: A2ZSpace.xs),
                  Text(
                    item.body,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.6,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ],
                const SizedBox(height: A2ZSpace.sm),
                Row(
                  children: <Widget>[
                    Icon(
                      Icons.schedule_rounded,
                      size: 13,
                      color: A2Z.ink3Of(context),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      Dates.ago(item.createdAt),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: A2Z.ink3Of(context),
                      ),
                    ),
                    const Spacer(),
                    Text(
                      unread ? 'جديد' : 'مقروء',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: unread ? cs.primary : A2Z.ink3Of(context),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// أيقونة الإشعار داخل مربع ملون حسب النوع (دلالات نظام التصميم).
class _NotificationIcon extends StatelessWidget {
  const _NotificationIcon({required this.type, required this.unread});

  final String type;
  final bool unread;

  @override
  Widget build(BuildContext context) {
    final (IconData icon, A2ZTone tone) = _iconFor(type);
    final ({Color fg, Color bg, Color border}) c = a2zToneColors(context, tone);
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: c.bg,
        borderRadius: BorderRadius.circular(A2ZRadius.md),
        border: Border.all(color: c.border.withValues(alpha: unread ? 0.9 : 0.45)),
      ),
      alignment: Alignment.center,
      child: Icon(
        icon,
        color: c.fg.withValues(alpha: unread ? 1 : 0.72),
        size: 22,
      ),
    );
  }

  static (IconData, A2ZTone) _iconFor(String type) => switch (type) {
        'order' => (Icons.inventory_2_outlined, A2ZTone.primary),
        'wallet' => (Icons.account_balance_wallet_outlined, A2ZTone.success),
        'pos' => (Icons.point_of_sale_outlined, A2ZTone.info),
        'refund' => (Icons.undo_rounded, A2ZTone.warning),
        'family' => (Icons.family_restroom_rounded, A2ZTone.commerce),
        'reward' => (Icons.emoji_events_outlined, A2ZTone.warning),
        'device' => (Icons.devices_rounded, A2ZTone.neutral),
        _ => (Icons.notifications_outlined, A2ZTone.info),
      };
}
