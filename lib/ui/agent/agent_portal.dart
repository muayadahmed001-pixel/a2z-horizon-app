// ============================================================
// A2Z HORIZON — بوابة وكيل التغذية الفاخرة (تصميم v15.4 كامل)
// واجهة كاملة بشريط تنقل سفلي عائم من 5 تبويبات:
//   الرئيسية • الطلبات • المحفظة • السجل • المزيد
// جيوب الوكيل الثلاثة: التغذية • الاسترداد النقدي • التسويات
// لا خدمات أخرى ولا تغذية ذاتية — مفعّلة للوكيل حصراً
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import '../../core/constants.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../state/app_state.dart';
import '../common/premium.dart';
import '../common/widgets.dart';
import '../common/sheets.dart';
import '../notifications_screen.dart';

class AgentPortal extends StatefulWidget {
  const AgentPortal({super.key});

  @override
  State<AgentPortal> createState() => _AgentPortalState();
}

class _AgentPortalState extends State<AgentPortal> {
  int _tab = 0;
  String _requestFilter = 'PENDING';
  int _pendingCount = 0;
  int _unreadBadge = 0;
  bool _historyHasData = false;

  void _goTab(int t) {
    setState(() => _tab = t);
  }

  void _onPendingReported(int c) {
    if (c != _pendingCount) setState(() => _pendingCount = c);
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    if (app.unread != _unreadBadge) {
      _unreadBadge = app.unread;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
    }

    return Scaffold(
      // v15.4.1: كل شاشات الوكيل داخل المنطقة الآمنة SafeArea
      // (كانت تعتمد padding يدوي 54px هش تحت شريط الحالة)
      body: SafeArea(
        top: true,
        bottom: false,
        child: IndexedStack(
          index: _tab,
          children: [
            AgentHomeTab(
              pendingCount: _pendingCount,
              onGoTab: _goTab,
            ),
            AgentRequestsTab(
              filter: _requestFilter,
              onFilter: (f) => setState(() => _requestFilter = f),
              onPendingCount: _onPendingReported,
            ),
            AgentWalletTab(onGoHome: () => _goTab(0)),
            AgentHistoryTab(onDataChanged: (has) {
              if (has != _historyHasData) _historyHasData = has;
            }),
            AgentMoreTab(onGoTab: _goTab),
          ],
        ),
      ),
      bottomNavigationBar: PremiumNavBar(
        currentIndex: _tab,
        onTap: _goTab,
        destinations: [
          const PremiumNavDestination(
            icon: Icons.space_dashboard_outlined,
            activeIcon: Icons.space_dashboard_rounded,
            label: 'الرئيسية',
          ),
          PremiumNavDestination(
            icon: Icons.pending_actions_outlined,
            activeIcon: Icons.pending_actions_rounded,
            label: 'الطلبات',
            badge: _pendingCount,
          ),
          const PremiumNavDestination(
            icon: Icons.account_balance_wallet_outlined,
            activeIcon: Icons.account_balance_wallet_rounded,
            label: 'المحفظة',
          ),
          const PremiumNavDestination(
            icon: Icons.history_outlined,
            activeIcon: Icons.history_rounded,
            label: 'السجل',
          ),
          const PremiumNavDestination(
            icon: Icons.menu_outlined,
            activeIcon: Icons.menu_rounded,
            label: 'المزيد',
          ),
        ],
      ),
    );
  }
}

// ============================================================
// التبويب 1: الرئيسية — ملخص جيوب الوكيل + إجراءات سريعة + تنبيهات
// ============================================================
class AgentHomeTab extends StatelessWidget {
  final int pendingCount;
  final ValueChanged<int> onGoTab;
  const AgentHomeTab({super.key, required this.pendingCount, required this.onGoTab});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final me = app.me;
    if (me == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final cs = Theme.of(context).colorScheme;

    return RefreshIndicator(
      color: cs.primary,
      onRefresh: () async => app.bump(),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(0, 0, 0, 28),
        children: [
          // ============ الترويسة المتدرجة الفاخرة ============
          _AgentHeroHeader(name: me.name, phone: me.phone),

          Padding(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ============ الإجراءات السريعة ============
                PremiumSectionHead(
                  icon: Icons.bolt_rounded,
                  title: 'الإجراءات السريعة',
                  sub: 'نفّذ عملياتك اليومية بلمسة واحدة',
                ),
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 10),
                  decoration: BoxDecoration(
                    color: cs.surface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: cs.outline.withValues(alpha: 0.6)),
                    boxShadow: [
                      BoxShadow(
                        color: Theme.of(context).brightness == Brightness.dark
                            ? Colors.black.withValues(alpha: 0.25)
                            : Colors.black.withValues(alpha: 0.05),
                        blurRadius: 14,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _HomeQuickAction(
                        icon: Icons.south_west_rounded,
                        label: 'تغذية عميل',
                        tint: cs.primary,
                        onTap: () => onGoTab(2),
                      ),
                      _HomeQuickAction(
                        icon: Icons.north_east_rounded,
                        label: 'استرداد نقدي',
                        tint: const Color(0xFFB45309),
                        onTap: () => onGoTab(2),
                      ),
                      _HomeQuickAction(
                        icon: Icons.pending_actions_rounded,
                        label: 'الطلبات',
                        tint: const Color(0xFF0284C7),
                        badge: pendingCount,
                        onTap: () => onGoTab(1),
                      ),
                      _HomeQuickAction(
                        icon: Icons.sync_alt_rounded,
                        label: 'التسويات',
                        tint: const Color(0xFF2E7D32),
                        onTap: () => onGoTab(2),
                      ),
                    ],
                  ),
                ).animate().fadeIn(duration: const Duration(milliseconds: 420)).slideY(begin: 0.10, end: 0, curve: Curves.easeOut),

                const SizedBox(height: 18),

                // ============ تنبيه الطلبات المعلقة ============
                if (pendingCount > 0)
                  PremiumAlert(
                    type: PremiumAlertType.warning,
                    title: 'لديك $pendingCount طلب معلق بحاجة لقرارك',
                    message: 'طلبات تغذية واسترداد من المستخدمين بانتظار اعتمادك — نفّذها فوراً لخدمة عملائك.',
                    action: TextButton(
                      onPressed: () => onGoTab(1),
                      child: const Text('مراجعة ←', style: TextStyle(fontWeight: FontWeight.w900)),
                    ),
                  ).animate().fadeIn(duration: const Duration(milliseconds: 400))
                else
                  PremiumAlert(
                    type: PremiumAlertType.success,
                    title: 'كل الطلبات منجزة — أحسنت',
                    message: 'لا توجد طلبات معلقة حالياً. ستظهر الطلبات الجديدة هنا فور وصولها.',
                  ).animate().fadeIn(duration: const Duration(milliseconds: 400)),

                const SizedBox(height: 18),

                // ============ ملخص محفظة الوكيل ============
                _HomeWalletSummary(),

                const SizedBox(height: 18),

                // ============ قواعد الوكيل ============
                PremiumAlert(
                  type: PremiumAlertType.info,
                  title: 'قواعد محفظة الوكيل',
                  message: 'التغذية تخصم من جليبتك وتضيف لجيب المستخدم، والاسترداد عكس ذلك مع صرفك النقدي. لا يمكنك التغذية لحسابك الشخصي مطلقاً — كل حركة تسجل بقيد مزدوج فوري.',
                ),

                const SizedBox(height: 18),

                // ============ آخر الحركات ============
                _HomeRecentHistory(onGoAll: () => onGoTab(3)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// إجراء سريع في الرئيسية
class _HomeQuickAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color tint;
  final int badge;
  final VoidCallback onTap;
  const _HomeQuickAction({
    required this.icon,
    required this.label,
    required this.tint,
    required this.onTap,
    this.badge = 0,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        onTap();
      },
      behavior: HitTestBehavior.opaque,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color: tint.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: tint.withValues(alpha: 0.22)),
                ),
                child: Icon(icon, color: tint, size: 24),
              ),
              if (badge > 0)
                Positioned(
                  top: -5,
                  right: -7,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    constraints: const BoxConstraints(minWidth: 18),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEF4444),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: cs.surface, width: 1.4),
                    ),
                    child: Text(
                      '$badge',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, color: Colors.white, height: 1.2),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: cs.onSurface),
          ),
        ],
      ),
    );
  }
}

/// ملخص مختصر لجيوب الوكيل في الرئيسية (بطاقات أفقية)
class _HomeWalletSummary extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final cs = Theme.of(context).colorScheme;
    return FutureBuilder<Map<String, dynamic>>(
      future: app.fetchAgentWallet(),
      builder: (context, snap) {
        // الهيكل يظهر فقط عند غياب البيانات — لا وميض عند كل تحديث
        if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
          return Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: cs.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: cs.outline.withValues(alpha: 0.6)),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonBox(width: 140, height: 13, radius: 6),
                SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(child: SkeletonBox(height: 58, radius: 14)),
                    SizedBox(width: 8),
                    Expanded(child: SkeletonBox(height: 58, radius: 14)),
                    SizedBox(width: 8),
                    Expanded(child: SkeletonBox(height: 58, radius: 14)),
                  ],
                ),
              ],
            ),
          );
        }
        if (snap.hasError || !snap.hasData) {
          return PremiumAlert(
            type: PremiumAlertType.danger,
            title: 'تعذر جلب محفظة الوكيل',
            message: 'تحقق من اتصالك بالخادم ثم اسحب الشاشة للأسفل للتحديث.',
          );
        }
        final data = snap.data!;
        final pockets = ((data['pockets'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        final pending = Map<String, dynamic>.from((data['pending'] as Map?) ?? {});
        final active = data['wallet']?['agentActive'] != false;
        final fundP = int.tryParse('${pending['fund']}') ?? 0;
        final refundP = int.tryParse('${pending['refund']}') ?? 0;
        final settleP = int.tryParse('${pending['settle']}') ?? 0;

        return PremiumCard(
          padding: const EdgeInsets.all(16),
          radius: 20,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [A2Z.gradA, A2Z.gradB],
                        begin: Alignment.topRight,
                        end: Alignment.bottomLeft,
                      ),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: const Icon(Icons.account_balance_wallet_rounded, color: Colors.white, size: 19),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'جيوبك — رصيدك المتاح',
                      style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5, height: 1.3),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: active
                          ? (Theme.of(context).brightness == Brightness.dark
                              ? const Color(0xFF4ADE80).withValues(alpha: 0.14)
                              : A2Z.okSoftOf(context))
                          : (Theme.of(context).brightness == Brightness.dark
                              ? const Color(0xFFF87171).withValues(alpha: 0.14)
                              : A2Z.badSoftOf(context)),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Text(
                      active ? 'مفعّلة' : 'موقوفة',
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w900,
                        color: active
                            ? (Theme.of(context).brightness == Brightness.dark ? const Color(0xFF4ADE80) : A2Z.okOf(context))
                            : (Theme.of(context).brightness == Brightness.dark ? const Color(0xFFF87171) : A2Z.destructiveOf(context)),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (pockets.isEmpty)
                Text(
                  'لا توجد جيوب بعد — تواصل مع الإدارة لتفعيل جليبتك',
                  style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
                )
              else
                Row(
                  children: pockets
                      .map((p) => Expanded(
                            child: _PocketTile(
                              currency: (p['currency'] ?? '').toString(),
                              balance: (p['cashBalance'] ?? '0').toString(),
                            ),
                          ))
                      .toList(),
                ),
              if (fundP + refundP + settleP > 0) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 7,
                  runSpacing: 7,
                  children: [
                    if (fundP > 0) _MiniPendingChip(label: 'تغذية', count: fundP),
                    if (refundP > 0) _MiniPendingChip(label: 'استرداد', count: refundP),
                    if (settleP > 0) _MiniPendingChip(label: 'تسويات', count: settleP),
                  ],
                ),
              ],
            ],
          ),
        ).animate().fadeIn(duration: const Duration(milliseconds: 450)).slideY(begin: 0.08, end: 0, curve: Curves.easeOut);
      },
    );
  }
}

class _MiniPendingChip extends StatelessWidget {
  final String label;
  final int count;
  const _MiniPendingChip({required this.label, required this.count});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final c = isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: c.withValues(alpha: isDark ? 0.14 : 0.10),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: c.withValues(alpha: 0.30)),
      ),
      child: Text(
        '$label: $count',
        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900, color: c),
      ),
    );
  }
}

/// جيب واحد داخل الملخص
class _PocketTile extends StatelessWidget {
  final String currency;
  final String balance;
  const _PocketTile({required this.currency, required this.balance});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 3),
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [A2Z.gradB, A2Z.gradC],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(color: A2Z.gradB.withValues(alpha: 0.28), blurRadius: 10, offset: const Offset(0, 4)),
        ],
      ),
      child: Column(
        children: [
          Text(
            currency.isEmpty ? '—' : (Currencies.symbols[currency] ?? currency),
            style: const TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 5),
          FittedBox(
            child: Text(
              ServerAmt.fmt(balance),
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 15.5),
            ),
          ),
        ],
      ),
    );
  }
}

/// آخر الحركات في الرئيسية (3 عناصر + عرض الكل)
class _HomeRecentHistory extends StatelessWidget {
  final VoidCallback onGoAll;
  const _HomeRecentHistory({required this.onGoAll});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PremiumSectionHead(
          icon: Icons.receipt_long_rounded,
          title: 'آخر الحركات',
          sub: 'أحدث القيود على جليبتك',
          action: TextButton(
            onPressed: onGoAll,
            child: const Text('عرض الكل ←', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900)),
          ),
        ),
        PremiumCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: FutureBuilder<List<Map<String, dynamic>>>(
            future: app.fetchAgentHistory(),
            builder: (context, snap) {
              if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
                return const Padding(padding: EdgeInsets.all(12), child: SkeletonList(count: 3));
              }
              if (snap.hasError) {
                return const Padding(
                  padding: EdgeInsets.all(12),
                  child: PremiumAlert(
                    type: PremiumAlertType.danger,
                    title: 'تعذر جلب آخر الحركات',
                    message: 'تحقق من اتصالك ثم اسحب الرئيسية للأسفل للتحديث.',
                  ),
                );
              }
              final list = snap.data ?? [];
              if (list.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.all(14),
                  child: Text(
                    'لا قيود بعد — أول تغذية أو تسوية ستظهر هنا',
                    style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
                    textAlign: TextAlign.center,
                  ),
                );
              }
              final recent = list.take(3).toList();
              return Column(
                children: recent.map((e) => _HistoryTile(entry: e, dense: true)).toList(),
              );
            },
          ),
        ),
      ],
    );
  }
}

// ============================================================
// التبويب 2: الطلبات — فلترة + اعتماد/رفض
// ============================================================
class AgentRequestsTab extends StatelessWidget {
  final String filter;
  final ValueChanged<String> onFilter;
  final ValueChanged<int> onPendingCount;
  const AgentRequestsTab({super.key, required this.filter, required this.onFilter, required this.onPendingCount});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final cs = Theme.of(context).colorScheme;
    return RefreshIndicator(
      color: cs.primary,
      onRefresh: () async => app.bump(),
      child: FutureBuilder<List<Map<String, dynamic>>>(
        future: app.fetchAgentRequests(),
        builder: (context, snap) {
          // بلّغ الشريط بعدد المعلقة عند وصول البيانات
          if (snap.hasData) {
            final c = snap.data!.where((r) => (r['status'] ?? '') == 'PENDING').length;
            WidgetsBinding.instance.addPostFrameCallback((_) => onPendingCount(c));
          }
          Widget body;
          if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
            body = ListView(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
              children: const [
                PremiumSectionHead(icon: Icons.pending_actions_rounded, title: 'طلبات التغذية والاسترداد', sub: 'جارٍ الجلب…'),
                SkeletonListTile(),
                SkeletonListTile(),
                SkeletonListTile(),
                SkeletonListTile(),
              ],
            );
          } else if (snap.hasError) {
            body = ListView(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
              children: [
                const PremiumSectionHead(icon: Icons.pending_actions_rounded, title: 'طلبات التغذية والاسترداد', sub: 'اعتمد أو ارفض بضغطة'),
                PremiumAlert(
                  type: PremiumAlertType.danger,
                  title: 'تعذر جلب الطلبات',
                  message: 'تحقق من الاتصال بالخادم ثم اسحب للأسفل للتحديث.',
                ),
              ],
            );
          } else {
            final all = snap.data ?? [];
            final requests = filter == 'ALL' ? all : all.where((r) => (r['status'] ?? '') == filter).toList();
            final cPending = all.where((r) => (r['status'] ?? '') == 'PENDING').length;
            final cApproved = all.where((r) => (r['status'] ?? '') == 'APPROVED').length;
            final cRejected = all.where((r) => (r['status'] ?? '') == 'REJECTED').length;
            body = ListView(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
              children: [
                PremiumSectionHead(
                  icon: Icons.pending_actions_rounded,
                  title: 'طلبات التغذية والاسترداد',
                  sub: 'اعتمد أو ارفض — التنفيذ فوري بقيد مزدوج',
                ),
                Wrap(
                  spacing: 7,
                  runSpacing: 7,
                  children: [
                    PremiumFilterChip(label: 'المعلقة', active: filter == 'PENDING', count: cPending, onTap: () => onFilter('PENDING')),
                    PremiumFilterChip(label: 'المنفذة', active: filter == 'APPROVED', count: cApproved, onTap: () => onFilter('APPROVED')),
                    PremiumFilterChip(label: 'المرفوضة', active: filter == 'REJECTED', count: cRejected, onTap: () => onFilter('REJECTED')),
                    PremiumFilterChip(label: 'الكل', active: filter == 'ALL', onTap: () => onFilter('ALL')),
                  ],
                ),
                const SizedBox(height: 14),
                if (requests.isEmpty)
                  PremiumEmpty(
                    icon: Icons.mark_email_read_rounded,
                    title: 'لا توجد طلبات في هذا التصنيف',
                    sub: 'الطلبات الجديدة من المستخدمين ستظهر هنا مباشرة',
                  )
                else
                  ...requests.map((r) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _RequestCard(request: r),
                      )),
                const SizedBox(height: 16),
                PremiumAlert(
                  type: PremiumAlertType.info,
                  title: 'كيف يعمل الاعتماد؟',
                  message: 'الاعتماد ينفذ قيداً مزدوجاً حقيقياً فوراً: التغذية خصم من جليبتك وإضافة لجيب المستخدم، والاسترداد العكس مع صرفك النقدي. لا يمكن التغذية لحسابك الشخصي مطلقاً.',
                ),
              ],
            );
          }
          return body;
        },
      ),
    );
  }
}

// ============================================================
// بطاقة طلب احترافية مع أزرار الاعتماد/الرفض
// ============================================================
class _RequestCard extends StatefulWidget {
  final Map<String, dynamic> request;
  const _RequestCard({required this.request});

  @override
  State<_RequestCard> createState() => _RequestCardState();
}

class _RequestCardState extends State<_RequestCard> {
  bool _busy = false;

  String _statusLabel(String s) {
    switch (s) {
      case 'PENDING':
        return 'بانتظار الموافقة';
      case 'APPROVED':
        return 'نُفذت';
      case 'REJECTED':
        return 'مرفوضة';
      case 'CANCELLED':
        return 'ألغاها المستخدم';
      default:
        return s;
    }
  }

  Color _statusColor(String s, bool dark) {
    switch (s) {
      case 'PENDING':
        return dark ? const Color(0xFFFBBF24) : const Color(0xFFB45309);
      case 'APPROVED':
        return dark ? const Color(0xFF4ADE80) : const Color(0xFF2E7D32);
      case 'REJECTED':
        return dark ? const Color(0xFFF87171) : const Color(0xFFC62828);
      case 'CANCELLED':
        return dark ? const Color(0xFF9FB3D1) : const Color(0xFF64748B);
      default:
        return dark ? const Color(0xFFC9D7EC) : const Color(0xFF475569);
    }
  }

  Future<void> _decide(bool approve) async {
    final app = context.read<AppState>();
    String? note;
    if (!approve) {
      note = await _askNote();
      if (note == null) return;
    } else {
      final okGo = await confirmMoney(
        context,
        title: widget.request['type'] == 'FUND' ? 'اعتماد طلب التغذية' : 'اعتماد طلب الاسترداد',
        amountLine: widget.request['type'] == 'FUND'
            ? 'سيُخصم ${ServerAmt.fmt('${widget.request['amount']}')} ${widget.request['currency']} من جليبتك ويُضاف لجيب ${widget.request['customer']?['fullName'] ?? 'المستخدم'}'
            : 'سيُخصم ${ServerAmt.fmt('${widget.request['amount']}')} ${widget.request['currency']} من جيب ${widget.request['customer']?['fullName'] ?? 'المستخدم'} وتصرفه نقداً',
        confirmLabel: 'اعتماد وتنفيذ',
      );
      if (!okGo) return;
    }
    setState(() => _busy = true);
    final r = approve
        ? await app.agentApprove('${widget.request['id']}', note: note)
        : await app.agentReject('${widget.request['id']}', note: note);
    if (!mounted) return;
    setState(() => _busy = false);
    toast(context, r.message, error: !r.ok);
    if (r.ok) HapticFeedback.mediumImpact();
  }

  Future<String?> _askNote() async {
    final ctrl = TextEditingController();
    final res = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('سبب الرفض (اختياري)', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
        content: TextField(
          controller: ctrl,
          maxLines: 2,
          decoration: const InputDecoration(hintText: 'مثال: الجليبة غير كافية حالياً — جرب لاحقاً'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            style: FilledButton.styleFrom(backgroundColor: A2Z.destructiveOf(context)),
            child: const Text('رفض الطلب'),
          ),
        ],
      ),
    );
    return res;
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.request;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cs = Theme.of(context).colorScheme;
    final isFund = r['type'] == 'FUND';
    final status = (r['status'] ?? '').toString();
    final customer = Map<String, dynamic>.from((r['customer'] as Map?) ?? {});
    final accent = isFund
        ? cs.primary
        : (isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309));
    final sColor = _statusColor(status, isDark);

    return PremiumCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: isDark ? 0.16 : 0.10),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  isFund ? Icons.south_west_rounded : Icons.north_east_rounded,
                  color: accent,
                  size: 21,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isFund ? 'طلب تغذية — ${customer['fullName'] ?? ''}' : 'طلب استرداد نقدي — ${customer['fullName'] ?? ''}',
                      style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: cs.onSurface, height: 1.3),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${r['requestNumber'] ?? ''} • ${customer['phone'] ?? ''}',
                      style: TextStyle(fontSize: 10.5, color: cs.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              // المبلغ في نهاية الصف: FittedBox داخل سقف عرض نسبي حتى لا يفيض على الشاشات
              // الضيقة — دون Flexible حتى لا يُقتطع نصف عرض عمود العنوان (Expanded شقيق)
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.36),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FittedBox(
                      alignment: AlignmentDirectional.centerEnd,
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '${ServerAmt.fmt('${r['amount']}')} ${r['currency']}',
                        style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14.5, color: accent),
                      ),
                    ),
                    const SizedBox(height: 3),
                    PremiumStatusBadge(label: _statusLabel(status), color: sColor),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 9),
          Row(
            children: [
              Icon(_methodIcon('${r['method']}'), size: 14, color: cs.onSurfaceVariant),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  'التسليم: ${_methodLabel('${r['method']}')}',
                  style: TextStyle(fontSize: 10.5, color: cs.onSurfaceVariant, fontWeight: FontWeight.w700),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const Spacer(),
              if ((r['customerNote'] ?? '').toString().isNotEmpty)
                Flexible(
                  child: Text(
                    '${r['customerNote']}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 10, color: cs.onSurfaceVariant, fontStyle: FontStyle.italic),
                  ),
                ),
            ],
          ),
          if ((r['entryNumber'] ?? '').toString().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'قيد: ${r['entryNumber']}',
              style: TextStyle(fontSize: 10.5, color: isDark ? const Color(0xFF90CAF9) : A2Z.gradB, fontWeight: FontWeight.w900),
            ),
          ],
          if (status == 'PENDING') ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _busy ? null : () => _decide(false),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: isDark ? const Color(0xFFF87171) : A2Z.destructiveOf(context),
                      side: BorderSide(color: (isDark ? const Color(0xFFF87171) : A2Z.destructiveOf(context)).withValues(alpha: 0.45)),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    icon: const Icon(Icons.close_rounded, size: 17),
                    label: const Text('رفض', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: PremiumGradientButton(
                    label: _busy ? 'جارٍ التنفيذ…' : 'اعتماد وتنفيذ',
                    icon: Icons.check_rounded,
                    busy: _busy,
                    onPressed: _busy ? null : () => _decide(true),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    ).animate().fadeIn(duration: const Duration(milliseconds: 320)).slideY(begin: 0.06, end: 0, curve: Curves.easeOut);
  }

  IconData _methodIcon(String m) {
    switch (m) {
      case 'BANK':
        return Icons.account_balance_rounded;
      case 'EWALLET':
        return Icons.smartphone_rounded;
      default:
        return Icons.payments_rounded;
    }
  }

  String _methodLabel(String m) {
    switch (m) {
      case 'BANK':
        return 'تحويل بنكي';
      case 'EWALLET':
        return 'محفظة إلكترونية';
      default:
        return 'نقداً بيد اليد';
    }
  }
}

// ============================================================
// التبويب 3: المحفظة — الجيوب + العمليات المباشرة + التسويات
// ============================================================
class AgentWalletTab extends StatefulWidget {
  final VoidCallback onGoHome;
  const AgentWalletTab({super.key, required this.onGoHome});

  @override
  State<AgentWalletTab> createState() => _AgentWalletTabState();
}

class _AgentWalletTabState extends State<AgentWalletTab> {
  int _directMode = 0; // 0 = تغذية، 1 = استرداد

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final cs = Theme.of(context).colorScheme;
    return RefreshIndicator(
      color: cs.primary,
      onRefresh: () async => app.bump(),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
        children: [
          PremiumSectionHead(
            icon: Icons.account_balance_wallet_rounded,
            title: 'محفظة الوكيل',
            sub: 'الجيوب الثلاثة والعمليات المباشرة والتسويات',
          ),

          // ============ تفصيل الجيوب ============
          _PocketsDetail(),
          const SizedBox(height: 18),

          // ============ العمليات المباشرة ============
          PremiumSectionHead(
            icon: Icons.bolt_rounded,
            title: 'عمليات مباشرة برقم الهاتف',
            sub: 'تغذية عميل أو صرف استرداد نقدي فوري',
          ),
          PremiumSegmented(
            options: const [
              ('تغذية عميل', Icons.south_west_rounded),
              ('استرداد نقدي', Icons.north_east_rounded),
            ],
            index: _directMode,
            onChanged: (i) => setState(() => _directMode = i),
          ),
          const SizedBox(height: 12),
          _DirectOpCard(key: ValueKey('direct-$_directMode'), mode: _directMode == 0 ? 'FUND' : 'REFUND'),
          const SizedBox(height: 18),

          // ============ التسويات مع الإدارة ============
          PremiumSectionHead(
            icon: Icons.sync_alt_rounded,
            title: 'التسويات مع الإدارة',
            sub: 'حركة السيولة الفعلية بينك وبين الإدارة',
          ),
          const _SettleRequestCard(),
          const SizedBox(height: 14),
          _SettlementsList(),
        ],
      ),
    );
  }
}

/// تفصيل جيوب الوكيل بشكل كامل
class _PocketsDetail extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return FutureBuilder<Map<String, dynamic>>(
      future: app.fetchAgentWallet(),
      builder: (context, snap) {
        // الهيكل يظهر فقط عند غياب البيانات — لا وميض عند كل تحديث
        if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
          return const Padding(padding: EdgeInsets.only(top: 4), child: SkeletonBox(height: 120, radius: 20));
        }
        if (snap.hasError || !snap.hasData) {
          return PremiumAlert(
            type: PremiumAlertType.danger,
            title: 'تعذر جلب محفظة الوكيل',
            message: 'تحقق من اتصالك بالخادم ثم اسحب للتحديث.',
          );
        }
        final data = snap.data!;
        final pockets = ((data['pockets'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        final active = data['wallet']?['agentActive'] != false;
        if (pockets.isEmpty) {
          return PremiumAlert(
            type: PremiumAlertType.warning,
            title: 'لا توجد جيوب مفعّلة',
            message: 'تواصل مع إدارة المنصة لتفعيل جليبة الوكيل وجيوبها الثلاثة.',
          );
        }
        return Column(
          children: [
            for (final p in pockets)
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      A2Z.gradA,
                      A2Z.gradB,
                      A2Z.gradC,
                    ],
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                  ),
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: [
                    BoxShadow(color: A2Z.gradB.withValues(alpha: 0.30), blurRadius: 14, offset: const Offset(0, 5)),
                  ],
                ),
                child: Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: const Icon(Icons.savings_rounded, color: Colors.white, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'جيب ${Currencies.names[(p['currency'] ?? '').toString()] ?? (p['currency'] ?? '')}',
                            style: const TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 3),
                          FittedBox(
                            child: Text(
                              '${ServerAmt.fmt((p['cashBalance'] ?? '0').toString())} ${(p['currency'] ?? '').toString()}',
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 18),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                      decoration: BoxDecoration(
                        color: active ? Colors.white.withValues(alpha: 0.18) : Colors.white24,
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Text(
                        active ? 'مفعّل' : 'موقوف',
                        style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, color: Colors.white),
                      ),
                    ),
                  ],
                ),
              ).animate().fadeIn(duration: const Duration(milliseconds: 380)).slideY(begin: 0.06, end: 0, curve: Curves.easeOut),
          ],
        );
      },
    );
  }
}

// ============================================================
// بطاقة العملية المباشرة (تغذية / استرداد)
// ============================================================
class _DirectOpCard extends StatefulWidget {
  final String mode;
  const _DirectOpCard({super.key, required this.mode});

  @override
  State<_DirectOpCard> createState() => _DirectOpCardState();
}

class _DirectOpCardState extends State<_DirectOpCard> {
  final _phoneCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  String _currency = 'YER';
  bool _busy = false;

  @override
  void dispose() {
    _phoneCtrl.dispose();
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final phone = _phoneCtrl.text.trim().replaceAll(RegExp(r'\D'), '');
    final amount = _amountCtrl.text.trim().replaceAll(',', '');
    if (phone.length < 4) {
      toast(context, 'أدخل رقم هاتف صحيحاً للمستخدم', error: true);
      return;
    }
    final amt = double.tryParse(amount);
    if (amt == null || amt <= 0) {
      toast(context, 'أدخل مبلغاً صحيحاً أكبر من صفر', error: true);
      return;
    }
    final app = context.read<AppState>();
    final okGo = await confirmMoney(
      context,
      title: widget.mode == 'FUND' ? 'تأكيد التغذية المباشرة' : 'تأكيد الاسترداد النقدي',
      amountLine: widget.mode == 'FUND'
          ? 'سيُخصم $amount $_currency من جليبتك ويُضاف لجيب العميل $phone'
          : 'سيُخصم $amount $_currency من جيب العميل $phone وتصرفه نقداً',
      confirmLabel: widget.mode == 'FUND' ? 'تنفيذ التغذية' : 'صرف الاسترداد',
    );
    if (!okGo) return;
    setState(() => _busy = true);
    final r = widget.mode == 'FUND'
        ? await app.agentFeedUser(phone: phone, currency: _currency, amount: amount, note: _noteCtrl.text.trim())
        : await app.agentRefundUser(phone: phone, currency: _currency, amount: amount, note: _noteCtrl.text.trim());
    if (!mounted) return;
    setState(() => _busy = false);
    toast(context, r.message, error: !r.ok);
    if (r.ok) {
      HapticFeedback.mediumImpact();
      _amountCtrl.clear();
      _noteCtrl.clear();
      _phoneCtrl.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isFund = widget.mode == 'FUND';
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isFund ? cs.primary : (isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309));

    return PremiumCard(
      radius: 20,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: isDark ? 0.16 : 0.10),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  isFund ? Icons.south_west_rounded : Icons.north_east_rounded,
                  color: accent,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  isFund ? 'تغذية مباشرة لعميل برقم هاتفه' : 'استرداد نقدي مباشر لعميل',
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: cs.onSurface),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            isFund
                ? 'تأكد أن العميل سلّمك المبلغ نقدياً أو بنكياً أو عبر محفظته الإلكترونية قبل التنفيذ'
                : 'سلّم العميل المبلغ نقداً بيد اليد ثم نفّذ — يخصم من جيبه وترتفع جليبتك',
            style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant, height: 1.55),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _phoneCtrl,
            keyboardType: TextInputType.phone,
            textDirection: TextDirection.ltr,
            decoration: InputDecoration(
              labelText: 'رقم هاتف العميل',
              prefixIcon: const Icon(Icons.phone_rounded, size: 20),
              filled: true,
              fillColor: A2Z.softBgOf(context),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                flex: 2,
                child: DropdownButtonFormField<String>(
                  initialValue: _currency,
                  decoration: InputDecoration(
                    labelText: 'العملة',
                    prefixIcon: const Icon(Icons.currency_exchange_rounded, size: 20),
                    filled: true,
                    fillColor: A2Z.softBgOf(context),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)),
                  ),
                  items: Currencies.all
                      .map((c) => DropdownMenuItem(value: c, child: Text('${Currencies.names[c]} ($c)', style: const TextStyle(fontSize: 12.5))))
                      .toList(),
                  onChanged: (v) => setState(() => _currency = v ?? 'YER'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 3,
                child: TextField(
                  controller: _amountCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  textDirection: TextDirection.ltr,
                  decoration: InputDecoration(
                    labelText: 'المبلغ',
                    prefixIcon: const Icon(Icons.payments_rounded, size: 20),
                    filled: true,
                    fillColor: A2Z.softBgOf(context),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _noteCtrl,
            maxLines: 2,
            decoration: InputDecoration(
              labelText: 'ملاحظة (اختياري)',
              filled: true,
              fillColor: A2Z.softBgOf(context),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)),
            ),
          ),
          const SizedBox(height: 14),
          PremiumGradientButton(
            label: isFund ? 'تنفيذ التغذية الآن' : 'صرف الاسترداد الآن',
            icon: isFund ? Icons.bolt_rounded : Icons.local_shipping_rounded,
            color: accent,
            colorEnd: isFund ? A2Z.gradB : (isDark ? const Color(0xFFB45309) : const Color(0xFF92400E)),
            busy: _busy,
            onPressed: _busy ? null : _submit,
          ),
        ],
      ),
    ).animate(key: ValueKey('card-${widget.mode}')).fadeIn(duration: const Duration(milliseconds: 300)).slideY(begin: 0.05, end: 0, curve: Curves.easeOut);
  }
}

// ============================================================
// بطاقة طلب التسوية مع الإدارة
// ============================================================
class _SettleRequestCard extends StatefulWidget {
  const _SettleRequestCard();

  @override
  State<_SettleRequestCard> createState() => _SettleRequestCardState();
}

class _SettleRequestCardState extends State<_SettleRequestCard> {
  String _direction = 'IN';
  String _currency = 'YER';
  final _amountCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final amount = _amountCtrl.text.trim().replaceAll(',', '');
    final amt = double.tryParse(amount);
    if (amt == null || amt <= 0) {
      toast(context, 'أدخل مبلغاً صحيحاً', error: true);
      return;
    }
    final app = context.read<AppState>();
    final okGo = await confirmMoney(
      context,
      title: 'تأكيد طلب التسوية',
      amountLine: _direction == 'IN'
          ? 'سلّمت الإدارة $amount $_currency محصّلة — سترتفع جليبتك بعد اعتماد الإدارة'
          : 'طلبت صرف $amount $_currency لك — ستنخفض الجليبة بعد صرفها',
      confirmLabel: 'إرسال الطلب',
    );
    if (!okGo) return;
    setState(() => _busy = true);
    final r = await app.agentSettleRequest(direction: _direction, currency: _currency, amount: amount, note: _noteCtrl.text.trim());
    if (!mounted) return;
    setState(() => _busy = false);
    toast(context, r.message, error: !r.ok);
    if (r.ok) {
      HapticFeedback.mediumImpact();
      _amountCtrl.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return PremiumCard(
      radius: 20,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'تسوية مع الإدارة — حركة السيولة الفعلية',
            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: cs.onSurface),
          ),
          const SizedBox(height: 5),
          Text(
            'سلّمت الإدارة نقوداً محصّلة → ترتفع جليبتك • طلبت صرف سيولة لك → تنخفض الجليبة بعد صرفها',
            style: TextStyle(fontSize: 10.5, color: cs.onSurfaceVariant, height: 1.55),
          ),
          const SizedBox(height: 12),
          PremiumSegmented(
            options: const [
              ('سلّمت الإدارة (رفع)', Icons.upload_rounded),
              ('طلبت صرفاً (خفض)', Icons.download_rounded),
            ],
            index: _direction == 'IN' ? 0 : 1,
            onChanged: (i) => setState(() => _direction = i == 0 ? 'IN' : 'OUT'),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _currency,
                  decoration: InputDecoration(
                    labelText: 'العملة',
                    filled: true,
                    fillColor: A2Z.softBgOf(context),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)),
                  ),
                  items: Currencies.all
                      .map((c) => DropdownMenuItem(value: c, child: Text(c, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5))))
                      .toList(),
                  onChanged: (v) => setState(() => _currency = v ?? 'YER'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: TextField(
                  controller: _amountCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  textDirection: TextDirection.ltr,
                  decoration: InputDecoration(
                    labelText: 'المبلغ',
                    filled: true,
                    fillColor: A2Z.softBgOf(context),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _noteCtrl,
            maxLines: 2,
            decoration: InputDecoration(
              labelText: 'ملاحظة للإدارة (اختياري)',
              filled: true,
              fillColor: A2Z.softBgOf(context),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)),
            ),
          ),
          const SizedBox(height: 12),
          PremiumGradientButton(
            label: 'إرسال طلب التسوية للإدارة',
            icon: Icons.send_rounded,
            busy: _busy,
            onPressed: _busy ? null : _submit,
          ),
        ],
      ),
    );
  }
}

/// سجل التسويات
class _SettlementsList extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: app.fetchAgentSettlements(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
          return const SkeletonList(count: 3);
        }
        if (snap.hasError) {
          return PremiumAlert(
            type: PremiumAlertType.danger,
            title: 'تعذر جلب سجل التسويات',
            message: 'تحقق من اتصالك ثم اسحب للأسفل للتحديث.',
          );
        }
        final list = snap.data ?? [];
        if (list.isEmpty) {
          return PremiumEmpty(
            icon: Icons.sync_alt_rounded,
            title: 'لا تسويات بعد',
            sub: 'سجّل أول تسوية مع الإدارة من الأعلى',
          );
        }
        return Column(
          children: list.map((s) {
            final dir = s['direction'] == 'IN';
            final status = (s['status'] ?? '').toString();
            final color = status == 'PENDING'
                ? (isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309))
                : (status == 'APPROVED'
                    ? (isDark ? const Color(0xFF4ADE80) : const Color(0xFF2E7D32))
                    : (isDark ? const Color(0xFFF87171) : A2Z.destructiveOf(context)));
            final statusLabel = status == 'PENDING' ? 'بانتظار الإدارة' : (status == 'APPROVED' ? 'نُفذت' : 'مرفوضة');
            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: cs.surface,
                borderRadius: BorderRadius.circular(15),
                border: Border.all(color: cs.outline.withValues(alpha: 0.6)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: isDark ? 0.14 : 0.10),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Icon(
                      dir ? Icons.upload_rounded : Icons.download_rounded,
                      color: color,
                      size: 19,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          dir ? 'تسليم سيولة للإدارة (رفع الجليبة)' : 'طلب صرف سيولة من الإدارة',
                          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12, color: cs.onSurface),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${Dates.fmtDate((s['createdAt'] ?? '').toString())} ${s['entryNumber'] != null ? '• قيد ${s['entryNumber']}' : ''}',
                          style: TextStyle(fontSize: 10, color: cs.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        '${ServerAmt.fmt('${s['amount']}')} ${s['currency']}',
                        style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5, color: cs.onSurface),
                      ),
                      const SizedBox(height: 3),
                      PremiumStatusBadge(label: statusLabel, color: color),
                    ],
                  ),
                ],
              ),
            );
          }).toList(),
        );
      },
    );
  }
}

// ============================================================
// التبويب 4: السجل — قيود جليبة الوكيل
// ============================================================
class AgentHistoryTab extends StatelessWidget {
  final ValueChanged<bool> onDataChanged;
  const AgentHistoryTab({super.key, required this.onDataChanged});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final cs = Theme.of(context).colorScheme;
    return RefreshIndicator(
      color: cs.primary,
      onRefresh: () async => app.bump(),
      child: FutureBuilder<List<Map<String, dynamic>>>(
        future: app.fetchAgentHistory(),
        builder: (context, snap) {
          if (snap.hasData) {
            WidgetsBinding.instance.addPostFrameCallback((_) => onDataChanged(snap.data!.isNotEmpty));
          }
          Widget body;
          if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
            body = ListView(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
              children: const [
                PremiumSectionHead(icon: Icons.history_rounded, title: 'سجل القيود', sub: 'جارٍ الجلب…'),
                SkeletonListTile(),
                SkeletonListTile(),
                SkeletonListTile(),
                SkeletonListTile(),
              ],
            );
          } else if (snap.hasError) {
            body = ListView(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
              children: const [
                PremiumSectionHead(icon: Icons.history_rounded, title: 'سجل القيود', sub: 'كل حركات جليبتك بقيد مزدوج موثق'),
                PremiumAlert(
                  type: PremiumAlertType.danger,
                  title: 'تعذر جلب سجل القيود',
                  message: 'تحقق من الاتصال بالخادم ثم اسحب للأسفل للتحديث.',
                ),
              ],
            );
          } else {
            final list = snap.data ?? [];
            body = ListView(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
              children: [
                PremiumSectionHead(
                  icon: Icons.history_rounded,
                  title: 'سجل القيود',
                  sub: 'كل حركات جليبتك بقيد مزدوج موثق',
                ),
                if (list.isEmpty)
                  PremiumEmpty(
                    icon: Icons.history_rounded,
                    title: 'لا قيود بعد',
                    sub: 'أول تغذية أو استرداد أو تسوية ستظهر هنا مباشرة',
                  )
                else
                  ...list.map((e) => _HistoryTile(entry: e)),
              ],
            );
          }
          return body;
        },
      ),
    );
  }
}

/// صف قيد واحد — يُستخدم في السجل والرئيسية
class _HistoryTile extends StatelessWidget {
  final Map<String, dynamic> entry;
  final bool dense;
  const _HistoryTile({required this.entry, this.dense = false});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final e = entry;
    final op = (e['operationType'] ?? '').toString();
    final isFund = op == 'AGENT_FUND_USER';
    final isSettleIn = op == 'AGENT_SETTLE_IN';
    final isSettleOut = op == 'AGENT_SETTLE_OUT';
    final label = Ops.labels[op] ?? op;
    final icon = isFund
        ? Icons.south_west_rounded
        : isSettleIn
            ? Icons.upload_rounded
            : isSettleOut
                ? Icons.download_rounded
                : Icons.north_east_rounded;
    final color = isFund || isSettleIn
        ? (isDark ? const Color(0xFF4ADE80) : const Color(0xFF2E7D32))
        : (isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309));

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: dense ? 12 : 14, vertical: dense ? 9 : 7),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: color.withValues(alpha: isDark ? 0.14 : 0.10),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: color, size: 19),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5, color: cs.onSurface),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  '${e['entryNumber'] ?? ''} • ${(e['description'] ?? '').toString()}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10.5, color: cs.onSurfaceVariant),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          // المبلغ في نهاية الصف: FittedBox داخل سقف عرض نسبي حتى لا يفيض على الشاشات
          // الضيقة — دون Flexible حتى لا يُقتطع نصف عرض عمود العنوان (Expanded شقيق)
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.34),
            child: FittedBox(
              alignment: AlignmentDirectional.centerEnd,
              fit: BoxFit.scaleDown,
              child: Text(
                '${ServerAmt.fmt('${e['amountTo']}')} ${e['currencyTo'] ?? ''}',
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5, color: color),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// التبويب 5: المزيد — الحساب والإعدادات والدعم
// ============================================================
class AgentMoreTab extends StatelessWidget {
  final ValueChanged<int> onGoTab;
  const AgentMoreTab({super.key, required this.onGoTab});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final cs = Theme.of(context).colorScheme;
    final me = app.me;
    if (me == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
      children: [
        PremiumSectionHead(icon: Icons.settings_rounded, title: 'المزيد والإعدادات', sub: 'حسابك وتفضيلاتك ومساعدتك'),

        // ============ بطاقة الحساب ============
        PremiumCard(
          radius: 20,
          child: Row(
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [A2Z.gradA, A2Z.gradC],
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                  ),
                  borderRadius: BorderRadius.circular(17),
                  boxShadow: [
                    BoxShadow(color: A2Z.gradB.withValues(alpha: 0.30), blurRadius: 12, offset: const Offset(0, 4)),
                  ],
                ),
                alignment: Alignment.center,
                child: Text(
                  me.name.isNotEmpty ? me.name.characters.first : 'أ',
                  style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      me.name,
                      style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15.5, color: cs.onSurface),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      me.phone,
                      textDirection: TextDirection.ltr,
                      style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        PremiumStatusBadge(
                          label: 'وكيل تغذية معتمد',
                          color: isDark ? const Color(0xFF4ADE80) : A2Z.okOf(context),
                        ),
                        const SizedBox(width: 6),
                        PremiumStatusBadge(
                          label: me.isVerified ? 'موثق' : 'غير موثق',
                          color: me.isVerified
                              ? (isDark ? const Color(0xFF4ADE80) : A2Z.okOf(context))
                              : (isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ).animate().fadeIn(duration: const Duration(milliseconds: 380)).slideY(begin: 0.06, end: 0, curve: Curves.easeOut),

        const SizedBox(height: 16),

        // ============ التفضيلات ============
        PremiumCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            children: [
              PremiumListTile(
                icon: isDark ? Icons.wb_sunny_rounded : Icons.nightlight_round,
                iconTint: isDark ? const Color(0xFFFBBF24) : const Color(0xFF6366F1),
                title: 'الوضع الليلي',
                sub: isDark ? 'مفعّل حالياً — اضغط للتحول للفاتح' : 'غير مفعّل — اضغط للتحول لليلي',
                trailing: Switch(
                  value: app.isNight,
                  activeThumbColor: cs.primary,
                  onChanged: (_) => app.toggleTheme(),
                ),
                onTap: () => app.toggleTheme(),
              ),
              Divider(height: 1, color: cs.outline.withValues(alpha: 0.5)),
              PremiumListTile(
                icon: Icons.notifications_rounded,
                iconTint: cs.primary,
                title: 'الإشعارات',
                sub: app.unread > 0 ? 'لديك ${app.unread} إشعار غير مقروء' : 'كل الإشعارات مقروءة',
                trailing: Badge(
                  isLabelVisible: app.unread > 0,
                  label: Text('${app.unread}'),
                  child: const Icon(Icons.chevron_left_rounded, size: 22),
                ),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationsScreen())),
              ),
              Divider(height: 1, color: cs.outline.withValues(alpha: 0.5)),
              PremiumListTile(
                icon: Icons.swap_horiz_rounded,
                iconTint: const Color(0xFF2E7D32),
                title: 'تبديل البوابة',
                sub: 'انتقل بين لوحات عملك المختلفة',
                trailing: const PortalSwitchPill(),
                onTap: () => const PortalSwitchPill().openPortalSheet(context),
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),

        // ============ اختصارات ============
        PremiumCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            children: [
              PremiumListTile(
                icon: Icons.pending_actions_rounded,
                iconTint: const Color(0xFF0284C7),
                title: 'طلباتي المعلقة',
                sub: 'راجع طلبات التغذية والاسترداد',
                trailing: const Icon(Icons.chevron_left_rounded, size: 22),
                onTap: () => onGoTab(1),
              ),
              Divider(height: 1, color: cs.outline.withValues(alpha: 0.5)),
              PremiumListTile(
                icon: Icons.account_balance_wallet_rounded,
                iconTint: A2Z.primary,
                title: 'محفظتي وجيوبها',
                sub: 'الجيوب والعمليات المباشرة والتسويات',
                trailing: const Icon(Icons.chevron_left_rounded, size: 22),
                onTap: () => onGoTab(2),
              ),
              Divider(height: 1, color: cs.outline.withValues(alpha: 0.5)),
              PremiumListTile(
                icon: Icons.support_agent_rounded,
                iconTint: const Color(0xFF2E7D32),
                title: 'الدعم والمساعدة',
                sub: 'فريق الدعم جاهز لمساعدتك في أي وقت',
                trailing: const Icon(Icons.chevron_left_rounded, size: 22),
                onTap: () => _showSupportSheet(context),
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),

        // ============ الخروج ============
        PremiumCard(
          padding: EdgeInsets.zero,
          child: PremiumListTile(
            icon: Icons.logout_rounded,
            iconTint: isDark ? const Color(0xFFF87171) : A2Z.destructiveOf(context),
            title: 'تسجيل الخروج',
            sub: 'أغلق جلستك بأمان من هذا الجهاز',
            trailing: const Icon(Icons.chevron_left_rounded, size: 22),
            danger: true,
            onTap: () => _confirmLogout(context, app),
          ),
        ),

        const SizedBox(height: 18),
        // الإصدار الفعلي من package_info_plus بدل رقم مكتوب يدوياً
        Center(
          child: FutureBuilder<PackageInfo>(
            future: PackageInfo.fromPlatform(),
            builder: (context, snap) {
              final v = snap.data;
              return Text(
                v == null
                    ? 'A2Z Horizon • بوابة وكيل التغذية'
                    : 'A2Z Horizon • بوابة وكيل التغذية — إصدار ${v.version} (${v.buildNumber})',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 10.5, color: cs.onSurfaceVariant.withValues(alpha: 0.8)),
              );
            },
          ),
        ),
      ],
    );
  }

  void _showSupportSheet(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    // v15.4.2: عقد الورقة الموحد — تمرير + منطقة آمنة دائماً
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: cs.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => A2ZSheetBody(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: cs.primary.withValues(alpha: 0.10),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.support_agent_rounded, color: cs.primary, size: 26),
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'الدعم والمساعدة',
                textAlign: TextAlign.center,
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
              ),
              const SizedBox(height: 8),
              Text(
                'إذا واجهت أي مشكلة في التغذية أو الاسترداد أو التسويات تواصل مع إدارة المنصة مباشرة وسيتم الرد عليك في أقرب وقت.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, height: 1.7, color: cs.onSurfaceVariant),
              ),
              const SizedBox(height: 16),
              PremiumListTile(
                icon: Icons.chat_bubble_rounded,
                title: 'محادثة الإدارة',
                sub: 'إشعارات وردود الإدارة — تابع حالة طلباتك',
                onTap: () {
                  Navigator.pop(ctx);
                  // شاشة الإشعارات/الدعم الفعلية بدل إغلاق الورقة برسالة
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationsScreen()));
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _confirmLogout(BuildContext context, AppState app) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تسجيل الخروج', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
        content: const Text('هل أنت متأكد من رغبتك في الخروج من حسابك؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              app.logout();
            },
            style: FilledButton.styleFrom(backgroundColor: A2Z.destructiveOf(context)),
            child: const Text('خروج'),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// الترويسة المتدرجة للرئيسية
// ============================================================
class _AgentHeroHeader extends StatelessWidget {
  final String name;
  final String phone;
  const _AgentHeroHeader({required this.name, required this.phone});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      // v15.4.1: padding علوي مخفّض — SafeArea على مستوى البوابة يتكفل بشريط الحالة
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
      decoration: BoxDecoration(
        gradient: isDark
            ? const LinearGradient(
                colors: [Color(0xFF0D2744), A2Z.gradC],
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
              )
            : A2Z.royalBlueGradient,
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(30)),
        boxShadow: [
          BoxShadow(color: A2Z.gradB.withValues(alpha: 0.35), blurRadius: 22, offset: const Offset(0, 8)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white.withValues(alpha: 0.30)),
                ),
                alignment: Alignment.center,
                child: Text(
                  name.isNotEmpty ? name.characters.first : 'أ',
                  style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w900),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'أهلاً بك في محفظة الوكيل',
                      style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      name,
                      style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w900),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: Badge(
                  isLabelVisible: app.unread > 0,
                  label: Text('${app.unread}'),
                  child: const Icon(Icons.notifications_rounded, color: Colors.white),
                ),
                tooltip: 'الإشعارات',
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationsScreen())),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
            ),
            child: Row(
              children: [
                const Icon(Icons.shield_rounded, color: Colors.white, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'رصيدك المتاح محفوظ بأمان — كل حركة تُسجَّل فوراً',
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.92), fontSize: 10.5, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ).animate().fadeIn(duration: const Duration(milliseconds: 360)).slideY(begin: -0.04, end: 0, curve: Curves.easeOut);
  }
}
