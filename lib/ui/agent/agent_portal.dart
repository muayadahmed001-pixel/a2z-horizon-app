// ============================================================
// A2Z HORIZON — بوابة وكيل التغذية الفاخرة (تصميم v15.4 كامل)
// واجهة كاملة بشريط تنقل سفلي عائم من 5 تبويبات:
//   الرئيسية • الطلبات • المحفظة • السجل • الإعدادات
// جيوب الوكيل الثلاثة: التغذية • الاسترداد النقدي • التسويات
// لا خدمات أخرى ولا تغذية ذاتية — مفعّلة للوكيل حصراً
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:provider/provider.dart';
import '../../core/constants.dart';
import '../../core/format.dart';
import '../../core/pay_pin.dart';
import '../../core/server_meta.dart';
import '../../core/theme.dart';
import '../../data/models.dart' show User, OpResult;
import '../../state/app_state.dart';
import '../common/premium.dart';
import '../common/settings.dart';
import '../common/fee_summary.dart';
import '../common/widgets.dart';
import '../common/sheets.dart';
import 'agent_limits_sheet.dart';
import 'agent_accounts_sheet.dart';
import 'agent_request_chat.dart';
import 'agent_cash_code_sheet.dart';
import '../notifications_screen.dart';

/// تسميات عربية لعمليات جليبة الوكيل — الخادم يُرجع أكواداً خامة (AGENT_FUND_USER…)
/// ولا يجوز أن تظهر للمستخدم كرمز تقني
const Map<String, String> _agentOpLabels = {
  'AGENT_FUND_USER': 'تغذية عميل',
  'AGENT_REFUND_USER': 'استرداد رصيد لعميل',
  'AGENT_SETTLE_IN': 'تسليم سيولة للإدارة',
  'AGENT_SETTLE_OUT': 'صرف سيولة من الإدارة',
  'AGENT_TOPUP': 'تمويل جليبة من الإدارة',
  'AGENT_DEDUCT': 'خصم إداري من الإدارة',
  'AGENT_FUND': 'اعتماد طلب تغذية',
  'AGENT_REFUND': 'اعتماد طلب استرداد',
};

/// هل الكود يُمثّل عملية تُخفّض الجليبة (خروج)؟ — للتلوين والإشارة في السجل
bool _agentOpIsOut(String op) => op == 'AGENT_FUND_USER' || op == 'AGENT_SETTLE_OUT' || op == 'AGENT_DEDUCT';

/// رسالة خطأ ودّية: رسائل الخادم الخام (INSUFFICIENT_BALANCE / AGENT_…) تُستبدل بنص مفهوم
String _friendlyMsg(String? raw, String fallback) {
  final m = (raw ?? '').trim();
  if (m.isEmpty) return fallback;
  if (m.contains('_') && RegExp(r'^[A-Z0-9_:\- ]+$').hasMatch(m)) return fallback;
  return m;
}

/// v16.46.5 — سياسة الخادم الحالية (refund-user → 503 دائمة):
/// نص refundUnavailableReason كما يعيده الخادم في كل استجابة
const String kAgentRefundUnavailableReason =
    'الاسترداد عبر الوكيل غير متاح مؤقتاً حتى إثبات تسليم النقد أو التحويل الخارجي والتسوية.';

/// v16.46.5 — مسار الاعتماد الذرّي للنقد المستلم فعلياً فقط (approve v2):
/// نص رسالة الخادم عند محاولة اعتماد غير النقد
const String kAgentCashOnlyApprovalReason =
    'هذا المسار للنقد المستلم فعلياً فقط؛ الاسترداد والطرق الخارجية غير متاحة هنا';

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
  // وضع بطاقة العمليات المباشرة في المحفظة (0 = تغذية، 1 = استرداد) — يُضبط من الإعدادات
  int _walletMode = 0;

  void _goTab(int t) {
    setState(() => _tab = t);
  }

  /// فتح المحفظة مع وضع محدد (تغذية/استرداد) — من صفحة الإعدادات
  void _openWallet(int mode) {
    setState(() {
      _walletMode = mode;
      _tab = 2;
    });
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
              onOpenWallet: _openWallet,
            ),
            AgentRequestsTab(
              filter: _requestFilter,
              onFilter: (f) => setState(() => _requestFilter = f),
              onPendingCount: _onPendingReported,
            ),
            AgentWalletTab(
              initialMode: _walletMode,
              onModeChanged: (m) => _walletMode = m,
              onGoHome: () => _goTab(0),
            ),
            AgentHistoryTab(onDataChanged: (has) {
              if (has != _historyHasData) _historyHasData = has;
            }),
            AgentSettingsTab(
              pendingCount: _pendingCount,
              onGoTab: _goTab,
              onOpenWallet: _openWallet,
            ),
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
            icon: Icons.settings_outlined,
            activeIcon: Icons.settings_rounded,
            label: 'الإعدادات',
          ),
        ],
      ),
    );
  }
}

// ============================================================
// التبويب 1: الرئيسية — ملخص جيوب الوكيل + إجراءات سريعة + تنبيهات
// ============================================================
class AgentHomeTab extends StatefulWidget {
  final int pendingCount;
  final ValueChanged<int> onGoTab;
  /// فتح المحفظة بوضع محدد (0 = تغذية، 1 = استرداد) — كان «استرداد الرصيد» يفتح وضع التغذية
  final void Function(int mode) onOpenWallet;
  const AgentHomeTab({super.key, required this.pendingCount, required this.onGoTab, required this.onOpenWallet});

  @override
  State<AgentHomeTab> createState() => _AgentHomeTabState();
}

class _AgentHomeTabState extends State<AgentHomeTab> {
  /// v16.46.3 (PERF-ROLES): يعاد تركيب محتوى الرئيسية عند السحب فقط فيعيد
  /// القسمان (المحفظة/آخر الحركات) طلبيهما — لا مع كل notify كما كان.
  int _reload = 0;

  @override
  Widget build(BuildContext context) {
    // يشاهد me فقط (هوية الكائن تتغير عند تحديث الحساب) بدل كل حالة التطبيق
    final User? me = context.select<AppState, User?>((AppState s) => s.me);
    if (me == null) {
      return const Scaffold(body: LoadingView(label: 'جارٍ تحميل حسابك…'));
    }
    final cs = Theme.of(context).colorScheme;

    return RefreshIndicator(
      color: cs.primary,
      onRefresh: () async {
        context.read<AppState>().bump();
        if (mounted) setState(() => _reload++);
      },
      child: KeyedSubtree(
        key: ValueKey<int>(_reload),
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
                    boxShadow: A2Z.shadowCardOf(context),
                  ),
                  child: Wrap(
                    alignment: WrapAlignment.spaceEvenly,
                    spacing: 14,
                    runSpacing: 16,
                    children: [
                      _HomeQuickAction(
                        icon: Icons.south_west_rounded,
                        label: 'تغذية عميل',
                        tint: cs.primary,
                        onTap: () => widget.onOpenWallet(0),
                      ),
                      _HomeQuickAction(
                        icon: Icons.north_east_rounded,
                        label: 'استرداد الرصيد',
                        tint: A2Z.warnOf(context),
                        onTap: () => widget.onOpenWallet(1),
                      ),
                      _HomeQuickAction(
                        icon: Icons.pending_actions_rounded,
                        label: 'الطلبات',
                        tint: A2Z.infoOf(context),
                        badge: widget.pendingCount,
                        onTap: () => widget.onGoTab(1),
                      ),
                      _HomeQuickAction(
                        icon: Icons.key_rounded,
                        label: 'صرف كود نقدي',
                        tint: A2Z.primaryOf(context),
                        onTap: () => showAgentCashCodeSheet(context),
                      ),
                      _HomeQuickAction(
                        icon: Icons.sync_alt_rounded,
                        label: 'التسويات',
                        tint: A2Z.okOf(context),
                        onTap: () => widget.onGoTab(2),
                      ),
                    ],
                  ),
                ).animate().fadeIn(duration: const Duration(milliseconds: 420)).slideY(begin: 0.10, end: 0, curve: Curves.easeOut),

                const SizedBox(height: 18),

                // ============ تنبيه الطلبات المعلقة ============
                if (widget.pendingCount > 0)
                  PremiumAlert(
                    type: PremiumAlertType.warning,
                    title: 'لديك ${widget.pendingCount} طلب معلق بحاجة لقرارك',
                    message: 'طلبات تغذية واسترداد من المستخدمين بانتظار اعتمادك — نفّذها فوراً لخدمة عملائك.',
                    action: TextButton(
                      onPressed: () => widget.onGoTab(1),
                      child: const Text('مراجعة ←', style: TextStyle(fontWeight: FontWeight.w600)),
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
                _HomeWalletSummary(reloadToken: widget.pendingCount),

                const SizedBox(height: 18),

                // ============ قاعدة السند — مطابقة الاسم (REQ 30/11) ============
                const _AgentRuleBanner(),

                const SizedBox(height: 18),

                // ============ قواعد الوكيل ============
                PremiumAlert(
                  type: PremiumAlertType.info,
                  title: 'قواعد محفظة الوكيل',
                  message: 'التغذية تخصم من جليبتك وتضيف لجيب المستخدم، والاسترداد عكس ذلك مع صرفك النقدي. لا يمكنك التغذية لحسابك الشخصي مطلقاً — كل حركة تسجل بقيد مزدوج فوري.',
                ),

                const SizedBox(height: 18),

                // ============ آخر الحركات ============
                _HomeRecentHistory(onGoAll: () => widget.onGoTab(3), reloadToken: widget.pendingCount),
              ],
            ),
          ),
        ],
        ),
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
    // دلالة زر لقارئ الشاشة (GestureDetector وحده لا يُعلن كزر)
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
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
                      color: A2Z.destructiveOf(context),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: cs.surface, width: 1.4),
                    ),
                    child: Text(
                      '$badge',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w600, color: Theme.of(context).colorScheme.surface, height: 1.2),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: cs.onSurface),
          ),
        ],
      ),
      ),
    );
  }
}

/// ملخص مختصر لجيوب الوكيل في الرئيسية (بطاقات أفقية)
class _HomeWalletSummary extends StatelessWidget {
  /// v16.46.3 (PERF-ROLES): يُعاد جلب المحفظة عند تغيّره (عدد المعلقة من
  /// الرئيسية) وعند إعادة تركيب القسم (سحب التحديث) — لا مع كل notify.
  final Object? reloadToken;
  const _HomeWalletSummary({this.reloadToken});

  @override
  Widget build(BuildContext context) {
    // v16.46.3 (PERF-ROLES): كان FutureBuilder(future: app.fetchAgentWallet()) في
    // build يعيد طلب GET للمحفظة مع كل notify (استطلاع كل ٢٥ ث وكل حركة).
    final app = context.read<AppState>();
    final cs = Theme.of(context).colorScheme;
    return A2ZMemoFuture<Map<String, dynamic>>(
      reloadToken: reloadToken,
      loader: () => app.fetchAgentWallet(),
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
                      style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5, height: 1.3),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: active
                          ? (Theme.of(context).brightness == Brightness.dark
                              ? A2Z.okOf(context).withValues(alpha: 0.14)
                              : A2Z.okSoftOf(context))
                          : (Theme.of(context).brightness == Brightness.dark
                              ? A2Z.destructiveOf(context).withValues(alpha: 0.14)
                              : A2Z.badSoftOf(context)),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Text(
                      active ? 'مفعّلة' : 'موقوفة',
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w600,
                        color: active
                            ? (Theme.of(context).brightness == Brightness.dark ? A2Z.okOf(context) : A2Z.okOf(context))
                            : (Theme.of(context).brightness == Brightness.dark ? A2Z.destructiveOf(context) : A2Z.destructiveOf(context)),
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
    final c = A2Z.warnOf(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: c.withValues(alpha: isDark ? 0.14 : 0.10),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: c.withValues(alpha: 0.30)),
      ),
      child: Text(
        '$label: $count',
        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: c),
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
        boxShadow: A2ZShadow.card(context),
      ),
      child: Column(
        children: [
          Text(
            currency.isEmpty ? '—' : (Currencies.symbolOf(currency)),
            style: const TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 5),
          FittedBox(
            child: Text(
              ServerAmt.fmt(balance),
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 15.5),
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

  /// v16.46.3 (PERF-ROLES): يعاد الجلب عند السحب (إعادة تركيب القسم) أو تغيّر العدد.
  final Object? reloadToken;
  const _HomeRecentHistory({required this.onGoAll, this.reloadToken});

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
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
            child: const Text('عرض الكل ←', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
          ),
        ),
        PremiumCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: A2ZMemoFuture<List<Map<String, dynamic>>>(
            reloadToken: reloadToken,
            loader: () => app.fetchAgentHistory(),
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
class AgentRequestsTab extends StatefulWidget {
  final String filter;
  final ValueChanged<String> onFilter;
  final ValueChanged<int> onPendingCount;
  const AgentRequestsTab({super.key, required this.filter, required this.onFilter, required this.onPendingCount});

  @override
  State<AgentRequestsTab> createState() => _AgentRequestsTabState();
}

class _AgentRequestsTabState extends State<AgentRequestsTab> {
  /// v16.46.3 (PERF-ROLES): يُعاد جلب الطلبات عند السحب أو بعد اعتماد/رفض —
  /// كان FutureBuilder(future: app.fetchAgentRequests()) في build يعيد طلب GET
  /// مع كل notify (استطلاع كل ٢٥ ث، كل مزامنة وكل حركة) ويومض التحميل.
  int _reload = 0;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return A2ZMemoRefresh<List<Map<String, dynamic>>>(
      color: cs.primary,
      reloadToken: (widget.filter, _reload),
      onRefresh: () async => context.read<AppState>().bump(),
      loader: () => context.read<AppState>().fetchAgentRequests(),
      builder: (context, snap) {
        // بلّغ الشريط بعدد المعلقة عند وصول البيانات
        if (snap.hasData) {
          final c = snap.data!.where((r) => (r['status'] ?? '') == 'PENDING').length;
          WidgetsBinding.instance.addPostFrameCallback((_) => widget.onPendingCount(c));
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
              const PremiumSectionHead(icon: Icons.pending_actions_rounded, title: 'طلبات التغذية والاسترداد', sub: 'اعتمد أو ارفض — التنفيذ فوري بقيد مزدوج'),
              PremiumAlert(
                type: PremiumAlertType.danger,
                title: 'تعذر جلب الطلبات',
                message: 'تحقق من الاتصال بالخادم ثم اسحب للأسفل للتحديث.',
              ),
            ],
          );
        } else {
          final all = snap.data ?? [];
          final requests = widget.filter == 'ALL' ? all : all.where((r) => (r['status'] ?? '') == widget.filter).toList();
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
                  PremiumFilterChip(label: 'المعلقة', active: widget.filter == 'PENDING', count: cPending, onTap: () => widget.onFilter('PENDING')),
                  PremiumFilterChip(label: 'المنفذة', active: widget.filter == 'APPROVED', count: cApproved, onTap: () => widget.onFilter('APPROVED')),
                  PremiumFilterChip(label: 'المرفوضة', active: widget.filter == 'REJECTED', count: cRejected, onTap: () => widget.onFilter('REJECTED')),
                  PremiumFilterChip(label: 'الكل', active: widget.filter == 'ALL', onTap: () => widget.onFilter('ALL')),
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
                      child: _RequestCard(request: r, onChanged: () { if (mounted) setState(() => _reload++); }),
                    )),
              const SizedBox(height: 16),
              PremiumAlert(
                type: PremiumAlertType.info,
                title: 'كيف يعمل الاعتماد؟',
                message: 'الاعتماد متاح لطلبات التغذية النقدية (تسليم نقداً بيد اليد) حصراً: خصم من جليبتك وإضافة لجيب المستخدم بقيد مزدوج ذرّي واحد، ويتطلب مرجع سند استلام النقد وإقرارك بالاستلام. طلبات الاسترداد تُرفض أو تبقى معلقة حتى تفعيل مسارها. لا يمكن التغذية لحسابك الشخصي مطلقاً.',
              ),
            ],
          );
        }
        return body;
      },
    );
  }
}

// ============================================================
// بطاقة طلب احترافية مع أزرار الاعتماد/الرفض
// ============================================================
class _RequestCard extends StatefulWidget {
  final Map<String, dynamic> request;

  /// v16.46.3 (PERF-ROLES): يُستدعى بعد الاعتماد/الرفض لتعيد القائمة الجلب
  /// (لم تعد تُجلب تلقائياً مع كل notify).
  final VoidCallback? onChanged;
  const _RequestCard({required this.request, this.onChanged});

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

  Color _statusColor(String s, BuildContext context) {
    switch (s) {
      case 'PENDING':
        return A2Z.warnOf(context);
      case 'APPROVED':
        return A2Z.okOf(context);
      case 'REJECTED':
        return A2Z.destructiveOf(context);
      case 'CANCELLED':
      default:
        return A2Z.inkSoftOf(context);
    }
  }

  /// هل الاعتماد النقدي متاح لهذا الطلب؟ — عقد الخادم v16.46.5: PENDING +
  /// FUND + CASH + عميل موثق + بلا قيد سابق؛ الحقل cashApprovalAvailable
  /// يصل من requests/my-requests، وعند غيابه (خادم أقدم) نطبق الشروط نفسها محلياً.
  bool get _cashApprovalAvailable {
    final r = widget.request;
    if (r['cashApprovalAvailable'] != null) return r['cashApprovalAvailable'] == true;
    return r['type'] == 'FUND' && '${r['method'] ?? 'CASH'}' == 'CASH' && r['kycVerified'] != false;
  }

  /// سبب تعذر الاعتماد — نص رسالة الخادم نفسه حيث وُجد
  String get _approvalBlockReason {
    final r = widget.request;
    if (r['type'] != 'FUND') {
      return (r['refundUnavailableReason'] ?? kAgentRefundUnavailableReason).toString();
    }
    if ('${r['method'] ?? 'CASH'}' != 'CASH') return kAgentCashOnlyApprovalReason;
    return 'توثيق حساب العميل شرط لاعتماد التغذية النقدية';
  }

  Future<void> _decide(bool approve) async {
    final app = context.read<AppState>();
    if (!approve) {
      final note = await _askNote();
      if (note == null) return;
      setState(() => _busy = true);
      final r = await app.agentReject('${widget.request['id']}', note: note);
      if (!mounted) return;
      setState(() => _busy = false);
      toast(context, _friendlyMsg(r.message, 'تعذر رفض الطلب — تحقق من الاتصال'), error: !r.ok);
      if (r.ok) {
        HapticFeedback.mediumImpact();
        widget.onChanged?.call();
      }
      return;
    }
    final r = await _approveAtomic();
    if (r == null || !mounted) return;
    toast(context, _friendlyMsg(r.message, 'تعذر اعتماد الطلب — تحقق من الاتصال'), error: !r.ok);
    if (r.ok) {
      HapticFeedback.mediumImpact();
      widget.onChanged?.call();
    }
  }

  /// v16.46.5 — الاعتماد الذرّي (approve v2): حوار مرجع السند + إقرار استلام
  /// النقد + معاينة قيم المطابقة (expected*)، ثم استدعاء الخادم بالجسم الكامل.
  /// null = تراجع الوكيل قبل التنفيذ (حوار/رمز الدفع) — لا رسالة ولا قيد.
  Future<OpResult?> _approveAtomic() async {
    final r = widget.request;
    final cur = '${r['currency']}';
    final amountRaw = '${r['amount']}';
    final ref = await _askCashReceipt(cur: cur, amountRaw: amountRaw);
    if (ref == null || !mounted) return null;
    // نفس رمز الدفع السري المعمول به في العمليات المالية إن كان مفعّلاً
    final unlocked = await PayPin.ensureUnlocked(
      context,
      reason: 'اعتماد طلب التغذية\n${feeAmt(amountRaw, cur)} إلى ${r['customerName'] ?? 'المستخدم'}',
    );
    if (!unlocked || !mounted) return null;
    setState(() => _busy = true);
    try {
      return await context.read<AppState>().agentApprove(
            requestId: '${r['id']}',
            expectedAgentWalletId: '${r['agentWalletId']}',
            expectedCustomerUserId: '${r['customerUserId']}',
            expectedCurrency: cur,
            expectedAmount: amountRaw,
            cashReceiptRef: ref,
          );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// حوار الاعتماد: مرجع سند استلام النقد + إقرار الاستلام + معاينة قيم
  /// المطابقة التي ستُرسل كما هي (المبلغ نص الطلب نفسه — مقارنة نصية بالخادم)
  Future<String?> _askCashReceipt({required String cur, required String amountRaw}) async {
    final r = widget.request;
    final refCtrl = TextEditingController();
    bool confirmed = false;
    String? refError;
    final res = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('اعتماد طلب التغذية', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${r['requestNumber'] ?? ''} • ${r['customerName'] ?? 'المستخدم'} • ${feeAmt(amountRaw, cur)}',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Theme.of(ctx).colorScheme.onSurface, height: 1.4),
                ),
                const SizedBox(height: 4),
                Text(
                  'سيُخصم ${feeAmt(amountRaw, cur)} من جليبتك ويُضاف لجيب العميل بقيد مزدوج ذرّي واحد — الرسوم والإيصال والطلب تُحدَّث معاً أو لا يُنفَّذ شيء.',
                  style: TextStyle(fontSize: 11, color: Theme.of(ctx).colorScheme.onSurfaceVariant, height: 1.5),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: refCtrl,
                  textDirection: TextDirection.ltr,
                  maxLength: 128,
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9_-]'))],
                  decoration: InputDecoration(
                    labelText: 'مرجع سند استلام النقد *',
                    helperText: 'رقم إيصال/سند استلامك من العميل (4–128 حرفاً: حروف إنجليزية وأرقام و - و _)؛ يُستعمل مرة واحدة',
                    helperMaxLines: 2,
                    counterText: '',
                    errorText: refError,
                    errorMaxLines: 2,
                    filled: true,
                  ),
                ),
                const SizedBox(height: 8),
                InkWell(
                  onTap: () => setD(() => confirmed = !confirmed),
                  borderRadius: BorderRadius.circular(12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        checked: confirmed,
                        button: true,
                        label: 'إقرار استلام النقد',
                        child: Checkbox(value: confirmed, onChanged: (v) => setD(() => confirmed = v ?? false)),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Text(
                            'أُقر أنني استلمت ${feeAmt(amountRaw, cur)} من العميل نقداً فعلاً',
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Theme.of(ctx).colorScheme.onSurface, height: 1.5),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('تراجع')),
            // الزر معطّل حتى يُقرّ الوكيل باستلام النقد — حالة ظاهرة لا صمت
            FilledButton(
              onPressed: !confirmed
                  ? null
                  : () {
                      final ref = refCtrl.text.trim();
                      if (!isValidAgentCashReceiptRef(ref)) {
                        setD(() => refError = 'المرجع 4–128 حرفاً: حروف إنجليزية وأرقام و - و _ حصراً');
                        return;
                      }
                      Navigator.pop(ctx, ref);
                    },
              child: const Text('اعتماد وتنفيذ'),
            ),
          ],
        ),
      ),
    );
    refCtrl.dispose();
    return res;
  }

  Future<String?> _askNote() async {
    final ctrl = TextEditingController();
    final res = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('سبب الرفض (اختياري)', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
        content: TextField(
          controller: ctrl,
          maxLines: 2,
          maxLength: 300,
          decoration: const InputDecoration(labelText: 'سبب الرفض (اختياري)', hintText: 'مثال: الجليبة غير كافية حالياً — جرب لاحقاً', counterText: ''),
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
    final accent = isFund ? cs.primary : A2Z.warnOf(context);
    final sColor = _statusColor(status, context);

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
                      isFund ? 'طلب تغذية — ${r['customerName'] ?? customer['fullName'] ?? ''}' : 'طلب استرداد الرصيد — ${r['customerName'] ?? customer['fullName'] ?? ''}',
                      style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: cs.onSurface, height: 1.3),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${r['requestNumber'] ?? ''} • ${r['customerPhone'] ?? customer['phone'] ?? ''} • ${(r['kycVerified'] == true) ? 'موثق' : 'غير موثق'}',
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
                        style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5, color: accent),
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
                    style: TextStyle(fontSize: 10, color: cs.onSurfaceVariant, fontStyle: FontStyle.normal),
                  ),
                ),
            ],
          ),
          if ((r['entryNumber'] ?? '').toString().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'قيد: ${r['entryNumber']}',
              style: TextStyle(fontSize: 10.5, color: isDark ? const Color(0xFF90CAF9) : A2Z.gradB, fontWeight: FontWeight.w600),
            ),
          ],
          // ============ سند التحويل (بنكي/محفظة) — قاعدة مطابقة الاسم REQ 30/11 ============
          if (status == 'PENDING' && '${r['method']}' != 'CASH' && isFund) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: (r['nameMatchOk'] == false)
                    ? A2Z.destructiveOf(context).withValues(alpha: 0.08)
                    : A2Z.okSoftOf(context),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: (r['nameMatchOk'] == false) ? A2Z.destructiveOf(context).withValues(alpha: 0.45) : A2Z.okOf(context).withValues(alpha: 0.35)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('رقم العملية/السند: ${r['operationRef'] ?? '—'}', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: cs.onSurface)),
                  Text('اسم المُحوّل: ${r['senderName'] ?? '—'}', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: cs.onSurface)),
                  if (r['nameMatchOk'] == false)
                    Text('تحذير: اسم المُحوّل لا يطابق اسم العميل المسجل — لا تعتمد قبل التأكد (الإيقاف أو الغرامة)', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: A2Z.destructiveOf(context), height: 1.4)),
                ],
              ),
            ),
          ],
          // ============ تفصيل الرسوم لطلبات الاسترداد (REQ 30/11) ============
          if (!isFund && (r['netAmount'] ?? '').toString().isNotEmpty && ((r['feePlatform'] ?? '0').toString() != '0' || (r['feeAgent'] ?? '0').toString() != '0')) ...[
            const SizedBox(height: 8),
            FeeBreakdownCard(
              title: 'تفصيل الاسترداد',
              icon: Icons.calculate_outlined,
              lines: [
                FeeLine('المبلغ المطلوب صرفه نقداً', feeAmt(r['amount'], '${r['currency']}')),
                FeeLine('رسوم المنصة (تُقيد في 2107)', feeAmt(r['feePlatform'], '${r['currency']}'), negative: true),
                FeeLine('عمولتك', feeAmt(r['feeAgent'], '${r['currency']}'), negative: true),
                FeeLine('الصافي الذي تصرفه', feeAmt(r['netAmount'], '${r['currency']}'), emphasized: true),
              ],
            ),
          ],
          const SizedBox(height: 8),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton.icon(
              onPressed: () => showAgentRequestChatSheet(context, r, onSent: () {
                // v16.46.3: إرسال رسالة يعيد جلب القائمة صراحةً (لم تعد تتبع كل notify)
                context.read<AppState>().bump();
                widget.onChanged?.call();
              }),
              icon: const Icon(Icons.chat_bubble_outline_rounded, size: 16),
              label: const Text('سجل الدردشة', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
            ),
          ),
          if (status == 'PENDING') ...[
            const SizedBox(height: 12),
            // ============ الاعتماد النقدي متاح حصراً (FUND + CASH + موثق) ============
            if (_cashApprovalAvailable) ...[
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _busy ? null : () => _decide(false),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: A2Z.destructiveOf(context),
                        side: BorderSide(color: A2Z.destructiveOf(context).withValues(alpha: 0.45)),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      icon: const Icon(Icons.close_rounded, size: 17),
                      label: const Text('رفض', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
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
            ] else ...[
              // الاسترداد والطرق الخارجية لا تُعتمد هنا — السبب بنص الخادم
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: A2Z.warnOf(context).withValues(alpha: isDark ? 0.10 : 0.08),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: A2Z.warnOf(context).withValues(alpha: 0.30)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.block_rounded, size: 15, color: A2Z.warnOf(context)),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _approvalBlockReason,
                        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: cs.onSurfaceVariant, height: 1.45),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : () => _decide(false),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: A2Z.destructiveOf(context),
                    side: BorderSide(color: A2Z.destructiveOf(context).withValues(alpha: 0.45)),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  icon: const Icon(Icons.close_rounded, size: 17),
                  label: const Text('رفض الطلب', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                ),
              ),
            ],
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
  /// الوضع الابتدائي لبطاقة العمليات المباشرة (0 = تغذية، 1 = استرداد)
  final int initialMode;
  /// يُستدعى عندما يبدّل الوكيل الوضع داخل المحفظة لتبقى الإعدادات متزامنة
  final ValueChanged<int>? onModeChanged;
  const AgentWalletTab({super.key, required this.onGoHome, this.initialMode = 0, this.onModeChanged});

  @override
  State<AgentWalletTab> createState() => _AgentWalletTabState();
}

class _AgentWalletTabState extends State<AgentWalletTab> {
  late int _directMode; // 0 = تغذية، 1 = استرداد

  /// v16.46.3 (PERF-ROLES): يُعاد جلب الجيوب/التسويات عند السحب أو بعد عملية
  /// مباشرة/طلب تسوية — كان FutureBuilder في build يعيد طلبين GET مع كل notify.
  int _reload = 0;

  @override
  void initState() {
    super.initState();
    _directMode = widget.initialMode;
  }

  @override
  void didUpdateWidget(covariant AgentWalletTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    // فتح المحفظة من الإعدادات بوضع محدد (تغذية/استرداد)
    if (oldWidget.initialMode != widget.initialMode) _directMode = widget.initialMode;
  }

  void _setMode(int i) {
    setState(() => _directMode = i);
    widget.onModeChanged?.call(i);
  }

  @override
  Widget build(BuildContext context) {
    // يشاهد me فقط بدل كل حالة التطبيق (الجيوب لها طلبها المحفوظ أدناه)
    final User? me = context.select<AppState, User?>((AppState s) => s.me);
    final cs = Theme.of(context).colorScheme;
    return RefreshIndicator(
      color: cs.primary,
      onRefresh: () async {
        context.read<AppState>().bump();
        if (mounted) setState(() => _reload++);
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
        children: [
          PremiumSectionHead(
            icon: Icons.account_balance_wallet_rounded,
            title: 'محفظة الوكيل',
            sub: 'الجيوب الثلاثة والعمليات المباشرة والتسويات',
          ),

          // ============ تفصيل الجيوب ============
          // (me مطلوب فقط لعرض الاسم في رأس المحفظة؛ الجيوب من الطلب المحفوظ)
          _PocketsDetail(reloadToken: (me?.id, _reload)),
          const SizedBox(height: 14),

          // ============ قاعدة السند — مطابقة الاسم (REQ 30/11) ============
          const _AgentRuleBanner(),
          const SizedBox(height: 14),

          // ============ حدودي المتاحة + حساباتي (REQ 30/11) ============
          _AgentLimitsSection(),
          const SizedBox(height: 18),

          // ============ العمليات المباشرة ============
          PremiumSectionHead(
            icon: Icons.bolt_rounded,
            title: 'عمليات مباشرة برقم الهاتف',
            sub: 'تغذية عميل أو صرف استرداد رصيد فوري',
          ),
          PremiumSegmented(
            options: const [
              ('تغذية عميل', Icons.south_west_rounded),
              ('استرداد الرصيد', Icons.north_east_rounded),
            ],
            index: _directMode,
            onChanged: _setMode,
          ),
          const SizedBox(height: 12),
          _DirectOpCard(
            key: ValueKey('direct-$_directMode'),
            mode: _directMode == 0 ? 'FUND' : 'REFUND',
            onChanged: () {
              if (mounted) setState(() => _reload++);
            },
          ),
          const SizedBox(height: 18),

          // ============ التسويات مع الإدارة ============
          PremiumSectionHead(
            icon: Icons.sync_alt_rounded,
            title: 'التسويات مع الإدارة',
            sub: 'حركة السيولة الفعلية بينك وبين الإدارة',
          ),
          _SettleRequestCard(
            onChanged: () {
              if (mounted) setState(() => _reload++);
            },
          ),
          const SizedBox(height: 14),
          _SettlementsList(reloadToken: _reload),
        ],
      ),
    );
  }
}

/// تفصيل جيوب الوكيل بشكل كامل
class _PocketsDetail extends StatelessWidget {
  /// v16.46.3 (PERF-ROLES): يعاد الجلب عند تغيّر الرمز (سحب/عملية مباشرة)
  /// أو إعادة التركيب — لا مع كل notify كما كان.
  final Object? reloadToken;
  const _PocketsDetail({this.reloadToken});

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    return A2ZMemoFuture<Map<String, dynamic>>(
      reloadToken: reloadToken,
      loader: () => app.fetchAgentWallet(),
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
                  boxShadow: A2ZShadow.raised(context),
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
                            'جيب ${Currencies.nameOf((p['currency'] ?? '').toString())}',
                            style: const TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 3),
                          FittedBox(
                            child: Text(
                              '${ServerAmt.fmt((p['cashBalance'] ?? '0').toString())} ${(p['currency'] ?? '').toString()}',
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 18),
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
                        style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w600, color: Colors.white),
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

  /// v16.46.3 (PERF-ROLES): بعد نجاح العملية يعيد الجيوب والقوائم الجلب صراحةً.
  final VoidCallback? onChanged;
  const _DirectOpCard({super.key, required this.mode, this.onChanged});

  @override
  State<_DirectOpCard> createState() => _DirectOpCardState();
}

class _DirectOpCardState extends State<_DirectOpCard> {
  final _phoneCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  final _receiptRefCtrl = TextEditingController();
  String _currency = 'YER';
  bool _busy = false;
  String? _receiptRefError;

  @override
  void dispose() {
    _phoneCtrl.dispose();
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    _receiptRefCtrl.dispose();
    super.dispose();
  }

  /// v16.46.5 (عقد الخادم): التغذية النقدية بمرحلتين — المرحلة 1 معاينة موثّقة
  /// (feed-user-review) ثم ورقة مراجعة ومرحلة 2 تنفيذ (feed-user-v3). الاسترداد
  /// المباشر موقوف على الخادم نهائياً — بطاقة الاسترداد تعرض السياسة فقط.
  Future<void> _preview() async {
    if (_busy) return;
    final phone = _phoneCtrl.text.trim().replaceAll(RegExp(r'\D'), '');
    final amount = _amountCtrl.text.trim().replaceAll(',', '');
    final ref = _receiptRefCtrl.text.trim();
    final note = _noteCtrl.text.trim();
    if (!isValidAgentPhone(phone)) {
      toast(context, 'أدخل رقم هاتف العميل كما هو مسجل (4–15 رقماً)', error: true);
      return;
    }
    if (!isValidAgentAmountString(amount, checkMax: false)) {
      toast(context, 'أدخل مبلغاً صحيحاً أكبر من صفر — بلا فواصل آلاف ولا صفر بادئ', error: true);
      return;
    }
    if ((double.tryParse(amount) ?? 0) > kAgentFeedMaxAmount) {
      toast(context, 'المبلغ يتجاوز الحد الأعلى للتغذية الواحدة (2,000,000)', error: true);
      return;
    }
    if (!isValidAgentCashReceiptRef(ref)) {
      setState(() => _receiptRefError = 'المرجع 4–128 حرفاً: حروف إنجليزية وأرقام و - و _ حصراً');
      return;
    }
    setState(() => _receiptRefError = null);
    if (!isValidAgentNote(note)) {
      toast(context, 'الملاحظة لا تتجاوز 200 حرفاً وبلا أسطر تحكم', error: true);
      return;
    }
    final app = context.read<AppState>();
    setState(() => _busy = true);
    final r = await app.agentFeedUserReview(
      phone: phone,
      currency: _currency,
      amount: amount,
      cashReceiptRef: ref,
      note: note.isEmpty ? null : note,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (!r.ok) {
      HapticFeedback.heavyImpact();
      toast(context, _friendlyMsg(r.message, 'تعذرت المعاينة — تحقق من الاتصال ثم أعد المحاولة'), error: true);
      return;
    }
    final retry = await A2ZBottomSheet.show<String>(
      context: context,
      title: 'معاينة التغذية النقدية',
      subtitle: 'راجع التفاصيل ثم نفّذ — لا قيد مالي قبل التنفيذ',
      titleIcon: Icons.fact_check_outlined,
      builder: (_) => _FeedPreviewSheet(
        preview: r.data,
        phone: phone,
        currency: _currency,
        amount: amount,
        cashReceiptRef: ref,
        note: note.isEmpty ? null : note,
        onExecuted: () {
          _phoneCtrl.clear();
          _amountCtrl.clear();
          _noteCtrl.clear();
          _receiptRefCtrl.clear();
          widget.onChanged?.call();
        },
      ),
    );
    // 409 أو أي فشل تنفيذ داخل الورقة: «إعادة المعاينة» تُعيد المرحلة 1
    // (المعاينة صلاحيتها 5 دقائق وتتغير مع أي حركة على الجيوب)
    if (retry == 'retry' && mounted) await _preview();
  }

  @override
  Widget build(BuildContext context) {
    final isFund = widget.mode == 'FUND';
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isFund ? cs.primary : A2Z.warnOf(context);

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
                  isFund ? 'تغذية مباشرة لعميل برقم هاتفه' : 'استرداد رصيد مباشر لعميل',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: cs.onSurface),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            isFund
                ? 'تأكد أن العميل سلّمك المبلغ نقداً فعلاً وأدخل رقم سند الاستلام — التغذية تتم بمعاينة موثّقة ثم تنفيذ بإقرار استلام النقد'
                : 'الاسترداد النقدي عبر الوكيل موقوف على الخادم — لا تُنفَّذ أي عملية من هذه البطاقة',
            style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant, height: 1.55),
          ),
          // ============ وضع الاسترداد: سياسة الخادم + زر معطّل ============
          if (!isFund) ...[
            const SizedBox(height: 12),
            PremiumAlert(
              type: PremiumAlertType.warning,
              title: 'الاسترداد المباشر غير متاح حالياً',
              message: 'الاسترداد عبر الوكيل غير متاح مؤقتاً حتى إثبات تسليم النقد أو التحويل الخارجي والتسوية. البديل: العميل يطلب الاسترداد من تطبيقه عبر مسارات المنصة المتاحة — وطلبات الاسترداد التي تصلك قرارك فيها الرفض أو إبقاؤها معلقة.',
            ),
            const SizedBox(height: 12),
            PremiumGradientButton(
              label: 'صرف الاسترداد الآن',
              icon: Icons.local_shipping_rounded,
              color: accent,
              colorEnd: isDark ? A2Z.gold : A2Z.goldDark,
              onPressed: null,
            ),
          ],
          // ============ وضع التغذية: معاينة → إقرار → تنفيذ ============
          if (isFund) ...[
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
                    // v16.53.7 (دين IX1 02/01): المنسدل المغلق كان يرسم نص العنصر
                    // المحدد بعرضه الذاتي داخل Row بلا Flexible في خانة InputDecorator
                    // فيفيض يميناً (68px على جوال 390) — isExpanded يقيّد النص بعرض
                    // الحقل، وellipsis يبقيه سطراً واحداً بدل الالتفاف/الفيض
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: 'العملة',
                      prefixIcon: const Icon(Icons.currency_exchange_rounded, size: 20),
                      filled: true,
                      fillColor: A2Z.softBgOf(context),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)),
                    ),
                    items: Currencies.all
                        .map((c) => DropdownMenuItem(
                              value: c,
                              child: Text(
                                '${Currencies.nameOf(c)} ($c)',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12.5),
                              ),
                            ))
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
                    // أرقام فقط (وكسور عشرية للعملات غير اليمنية) — كانت الحروف تُقبل ثم يفشل التحليل
                    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(Money.allowsDecimals(_currency) ? r'[0-9.,]' : r'[0-9,]'))],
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
              controller: _receiptRefCtrl,
              textDirection: TextDirection.ltr,
              maxLength: 128,
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9_-]'))],
              decoration: InputDecoration(
                labelText: 'مرجع سند استلام النقد *',
                helperText: 'رقم إيصال/سند استلامك من العميل — حروف إنجليزية وأرقام و - و _ (4–128)؛ يُستعمل مرة واحدة',
                helperMaxLines: 2,
                counterText: '',
                errorText: _receiptRefError,
                errorMaxLines: 2,
                prefixIcon: const Icon(Icons.receipt_long_rounded, size: 20),
                filled: true,
                fillColor: A2Z.softBgOf(context),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _noteCtrl,
              maxLines: 2,
              maxLength: 200,
              decoration: InputDecoration(
                labelText: 'ملاحظة (اختياري)',
                counterText: '',
                filled: true,
                fillColor: A2Z.softBgOf(context),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)),
              ),
            ),
            const SizedBox(height: 14),
            PremiumGradientButton(
              label: _busy ? 'جارٍ إعداد المعاينة…' : 'معاينة التغذية',
              icon: Icons.fact_check_outlined,
              color: accent,
              colorEnd: A2Z.gradB,
              busy: _busy,
              onPressed: _busy ? null : _preview,
            ),
          ],
        ],
      ),
    ).animate(key: ValueKey('card-${widget.mode}')).fadeIn(duration: const Duration(milliseconds: 300)).slideY(begin: 0.05, end: 0, curve: Curves.easeOut);
  }
}

// ============================================================
// ورقة معاينة التغذية النقدية (المرحلة 2 من عقد الخادم الحالي)
// تعرض هوية العميل + الرسوم والصافي + رصيد جيبتك + إقرار استلام
// النقد، ثم تنفّذ feed-user-v3 بمفتاح العملية العائد من المعاينة نفسها.
// ============================================================
class _FeedPreviewSheet extends StatefulWidget {
  final Map<String, dynamic> preview;
  final String phone;
  final String currency;
  final String amount;
  final String cashReceiptRef;
  final String? note;

  /// بعد نجاح التنفيذ: تفريغ نموذج البطاقة الأم وإعادة جلب الجيوب/السجل
  final VoidCallback? onExecuted;
  const _FeedPreviewSheet({
    required this.preview,
    required this.phone,
    required this.currency,
    required this.amount,
    required this.cashReceiptRef,
    this.note,
    this.onExecuted,
  });

  @override
  State<_FeedPreviewSheet> createState() => _FeedPreviewSheetState();
}

class _FeedPreviewSheetState extends State<_FeedPreviewSheet> {
  bool _confirmed = false;
  bool _busy = false;
  String? _error;

  String _s(String k) => ServerResponse.str(widget.preview[k]);

  /// متبقي صلاحية المعاينة (expiresAt من الخادم بالميلي ثانية — صلاحيتها 5 دقائق)
  String _expiryLine() {
    final ms = int.tryParse('${widget.preview['expiresAt']}') ?? 0;
    final mins = ((ms - DateTime.now().millisecondsSinceEpoch) / 60000).ceil();
    if (mins <= 0) return 'انتهت صلاحية هذه المعاينة — أغلقها وأعد المعاينة من البطاقة';
    return 'صلاحية هذه المعاينة $mins دقيقة';
  }

  Future<void> _execute() async {
    if (_busy || !_confirmed) return;
    // نفس رمز الدفع السري المعمول به في العمليات المالية إن كان مفعّلاً
    final unlocked = await PayPin.ensureUnlocked(
      context,
      reason: 'تنفيذ التغذية النقدية\n${feeAmt(widget.preview['grossAmount'], widget.currency)} إلى ${_s('customerName')}',
    );
    if (!unlocked || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final r = await context.read<AppState>().agentFeedUserExecute(
          idempotencyKey: _s('idempotencyKey'),
          phone: widget.phone,
          currency: widget.currency,
          amount: widget.amount,
          cashReceiptRef: widget.cashReceiptRef,
          reviewToken: _s('reviewToken'),
          note: widget.note,
        );
    if (!mounted) return;
    if (r.ok) {
      Navigator.pop(context);
      HapticFeedback.mediumImpact();
      toast(context, _friendlyMsg(r.message, 'تمت التغذية'));
      widget.onExecuted?.call();
      return;
    }
    HapticFeedback.heavyImpact();
    setState(() {
      _busy = false;
      _error = r.message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final cur = widget.currency;
    final gross = feeAmt(widget.preview['grossAmount'], cur);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // هوية العميل كما أعادها الخادم (الاسم + آخر 4 أرقام من هاتفه)
        Row(
          children: [
            Icon(Icons.badge_outlined, size: 18, color: cs.primary),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'العميل: ${_s('customerName')} — هاتفه ينتهي بـ ${_s('phoneHint')}',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: cs.onSurface, height: 1.5),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text('المرجع: ${widget.cashReceiptRef} • العملة: $cur', style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant)),
        const SizedBox(height: 10),
        // تفصيل الرسوم والصافي كما حسبها الخادم (لا يُعاد حسابها محلياً)
        FeeBreakdownCard(
          title: 'تفصيل التغذية',
          icon: Icons.calculate_outlined,
          lines: [
            FeeLine('المبلغ المستلم نقداً', gross),
            FeeLine('رسوم المنصة', feeAmt(widget.preview['feePlatform'], cur), negative: true),
            FeeLine('عمولتك', feeAmt(widget.preview['feeAgent'], cur), negative: true),
            FeeLine('ما يُضاف لجيب العميل', feeAmt(widget.preview['netAmount'], cur), emphasized: true),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'جليبتك الآن: ${feeAmt(widget.preview['agentCashBalance'], cur)} • المحجوز منها: ${feeAmt(widget.preview['agentReservedBalance'], cur)}',
          style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 4),
        Text(_expiryLine(), style: TextStyle(fontSize: 11, color: A2Z.warnOf(context), fontWeight: FontWeight.w600)),
        const SizedBox(height: 12),
        // إقرار استلام النقد — شرط التنفيذ (confirmCashReceived على الخادم)
        InkWell(
          onTap: _busy ? null : () => setState(() => _confirmed = !_confirmed),
          borderRadius: BorderRadius.circular(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                checked: _confirmed,
                button: true,
                label: 'إقرار استلام النقد',
                child: Checkbox(
                  value: _confirmed,
                  onChanged: _busy ? null : (v) => setState(() => _confirmed = v ?? false),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    'أُقر أنني استلمت $gross من العميل نقداً فعلاً وأتحمل مسؤولية صحة المرجع المسجل',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: cs.onSurface, height: 1.5),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 10),
          PremiumAlert(
            type: PremiumAlertType.danger,
            title: 'لم يُنفَّذ التنفيذ',
            message: _error!,
          ),
          const SizedBox(height: 8),
          // 409 (تغيرت/انتهت المعاينة) أو أي فشل آخر: أعد المرحلة 1 من البطاقة
          OutlinedButton.icon(
            onPressed: _busy ? null : () => Navigator.pop(context, 'retry'),
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('إعادة المعاينة', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
          ),
        ],
        const SizedBox(height: 14),
        PremiumGradientButton(
          label: _busy ? 'جارٍ التنفيذ…' : 'تنفيذ التغذية الآن',
          icon: Icons.bolt_rounded,
          busy: _busy,
          onPressed: (_busy || !_confirmed) ? null : _execute,
        ),
      ],
    );
  }
}

// ============================================================
// بطاقة طلب التسوية مع الإدارة
// ============================================================
class _SettleRequestCard extends StatefulWidget {
  const _SettleRequestCard({this.onChanged});

  /// يُستدعى بعد نجاح إرسال طلب التسوية — ليعيد الأب تحميل قائمة التسويات.
  final VoidCallback? onChanged;

  @override
  State<_SettleRequestCard> createState() => _SettleRequestCardState();
}

class _SettleRequestCardState extends State<_SettleRequestCard> {
  String _direction = 'IN';
  String _currency = 'YER';
  final _amountCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  bool _busy = false;
  AgentLimitsView? _limits;
  String? _limitError;

  @override
  void initState() {
    super.initState();
    _loadLimits();
  }

  Future<void> _loadLimits() async {
    try {
      final raw = await context.read<AppState>().fetchAgentMyLimits();
      if (!mounted) return;
      setState(() => _limits = AgentLimitsView.parse(raw));
    } catch (_) {}
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final amount = _amountCtrl.text.trim().replaceAll(',', '');
    final amt = double.tryParse(amount);
    if (amt == null || !amt.isFinite || amt <= 0) {
      toast(context, 'أدخل مبلغاً صحيحاً', error: true);
      return;
    }
    // REQ 30/11: حد التسوية الذاتي — لا تجاوز لما حدده الوكيل لنفسه
    final lim = _limits?.limitFor(_currency);
    final settleLimit = double.tryParse((lim?['settleLimit'] ?? '0').toString().replaceAll(',', '')) ?? 0;
    final limitLabel = ServerAmt.fmt(settleLimit.toStringAsFixed(settleLimit.truncateToDouble() == settleLimit ? 0 : 2), cur: _currency);
    if (settleLimit > 0 && amt > settleLimit) {
      setState(() => _limitError = 'يتجاوز حد التسوية الذي حددته ($limitLabel $_currency) — عدّله من «ضبط الحدود والعمولات»');
      return;
    }
    setState(() => _limitError = null);
    final app = context.read<AppState>();
    final amtLabel = ServerAmt.fmt(amount, cur: _currency);
    final okGo = await confirmMoney(
      context,
      title: 'تأكيد طلب التسوية',
      amountLine: _direction == 'IN'
          ? 'سلّمت الإدارة $amtLabel $_currency محصّلة — سترتفع جليبتك بعد اعتماد الإدارة'
          : 'طلبت صرف $amtLabel $_currency لك — ستنخفض الجليبة بعد صرفها',
      confirmLabel: 'إرسال الطلب',
    );
    if (!okGo || !mounted) return;
    setState(() => _busy = true);
    final r = await app.agentSettleRequest(direction: _direction, currency: _currency, amount: amount, note: _noteCtrl.text.trim());
    if (!mounted) return;
    setState(() => _busy = false);
    toast(context, _friendlyMsg(r.message, 'تعذر إرسال طلب التسوية — تحقق من الاتصال'), error: !r.ok);
    if (r.ok) {
      widget.onChanged?.call();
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
            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: cs.onSurface),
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
                  // v16.53.7 (دين IX1 02/01): نفس فيض حقل العملة أعلاه — المنسدل
                  // المغلق بلا قيد عرض يفيض في خانة InputDecorator على الهواتف
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: 'العملة',
                    filled: true,
                    fillColor: A2Z.softBgOf(context),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)),
                  ),
                  items: Currencies.all
                      .map((c) => DropdownMenuItem(
                            value: c,
                            child: Text(
                              '${Currencies.nameOf(c)} ($c)',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5),
                            ),
                          ))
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
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(Money.allowsDecimals(_currency) ? r'[0-9.,]' : r'[0-9,]'))],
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
          // رسوم المنصة على التسوية + حد التسوية الذاتي (REQ 30/11)
          if (_limits != null) ...[
            Builder(builder: (context) {
              final lim = _limits!.limitFor(_currency);
              final v = double.tryParse((lim?['settleLimit'] ?? '0').toString().replaceAll(',', '')) ?? 0;
              final pct = _limits!.settlePlatformFeePct;
              return Text(
                'رسوم المنصة على التسوية: ${pct.truncateToDouble() == pct ? pct.toStringAsFixed(0) : pct.toStringAsFixed(2)}% — يُقيد الصافي في جليبتك${v > 0 ? ' • حد التسوية الذي حددته: ${v.toStringAsFixed(v.truncateToDouble() == v ? 0 : 2)} $_currency' : ''}',
                style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant, fontWeight: FontWeight.w700, height: 1.5),
              );
            }),
            const SizedBox(height: 8),
          ],
          if (_limitError != null) ...[
            Text(_limitError!, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: A2Z.destructiveOf(context))),
            const SizedBox(height: 8),
          ],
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
  /// v16.46.3 (PERF-ROLES): يعاد الجلب عند تغيّر الرمز (سحب/طلب تسوية) — لا مع كل notify.
  final Object? reloadToken;
  const _SettlementsList({this.reloadToken});

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return A2ZMemoFuture<List<Map<String, dynamic>>>(
      reloadToken: reloadToken,
      loader: () => app.fetchAgentSettlements(),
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
                ? A2Z.warnOf(context)
                : (status == 'APPROVED' ? A2Z.okOf(context) : A2Z.destructiveOf(context));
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
                          style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12, color: cs.onSurface),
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
                        style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5, color: cs.onSurface),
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
// ============================================================
// REQ العميل 30/11 — قاعدة السند + قسم الحدود والحسابات الذاتية
// ============================================================

/// قاعدة مطابقة الاسم: قبول تحويل من حساب آخر عرضة للإيقاف أو الغرامة
class _AgentRuleBanner extends StatelessWidget {
  const _AgentRuleBanner();

  @override
  Widget build(BuildContext context) {
    return PremiumAlert(
      type: PremiumAlertType.warning,
      title: 'قاعدة السند — مطابقة الاسم',
      message:
          'اسم المُحوِّل في أي سند بنكي أو محفظة يجب أن يطابق اسم العميل الرباعي المسجل ورقم هاتفه. قبول تحويل من حساب شخص آخر مخالفة تعرّضك للإيقاف أو الغرامة. كل طلب يُحفظ بسجل دردشة بدل الملاحظة.',
    );
  }
}

/// قسم «حدودي المتاحة للعملاء» + «حساباتي» — الوكيل يضبط حدود نفسه من صفحته
class _AgentLimitsSection extends StatefulWidget {
  @override
  State<_AgentLimitsSection> createState() => _AgentLimitsSectionState();
}

class _AgentLimitsSectionState extends State<_AgentLimitsSection> {
  AgentLimitsView? _limits;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    setState(() => _loading = true);
    try {
      final raw = await context.read<AppState>().fetchAgentMyLimits();
      if (!mounted) return;
      setState(() {
        _limits = AgentLimitsView.parse(raw);
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AgentLimitsCard(
          limits: _limits,
          loading: _loading,
          onRetry: _reload,
          onAdjust: () => showAgentLimitsSheet(
            context,
            initial: _limits,
            onSaved: () {
              _reload();
            },
          ),
        ),
        const SizedBox(height: 12),
        AgentAccountsLive(
          compact: true,
          onManage: () => showAgentAccountsSheet(context, onChanged: () {}),
        ),
      ],
    );
  }
}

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
    // اسم العملية بالعربية — الكود الخام لا يظهر أبداً (fallback نص عام لا AGENT_*)
    final label = Ops.labels[op] ?? _agentOpLabels[op] ?? 'عملية على الجليبة';
    // اتجاه الأثر على الجليبة: من إشارة الخادم (effect) إن وُجدت، وإلا من نوع العملية
    // (التغذية تخصم من الجليبة، والاسترداد يضيف إليها)
    final effect = int.tryParse('${e['effect'] ?? ''}');
    final directed = effect != null || _agentOpLabels.containsKey(op);
    final isOut = effect != null ? effect < 0 : _agentOpIsOut(op);
    final sign = !directed ? '' : (isOut ? '-' : '+');
    final icon = isFund
        ? Icons.south_west_rounded
        : isSettleIn
            ? Icons.upload_rounded
            : isSettleOut
                ? Icons.download_rounded
                : Icons.north_east_rounded;
    final color = !directed
        ? cs.onSurface
        : isOut
            ? A2Z.warnOf(context)
            : A2Z.okOf(context);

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
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5, color: cs.onSurface),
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
                '$sign${ServerAmt.fmt('${e['amountTo']}')} ${e['currencyTo'] ?? ''}',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5, color: color),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// التبويب 5: الإعدادات — صفحة الإعدادات الموحّدة (نفس مكونات كل الأدوار)
// ترويسة الحساب + مجموعات (الجليبة / الطلبات / المساعدة) + الإعدادات العامة + الإصدار
// ============================================================
class AgentSettingsTab extends StatelessWidget {
  final int pendingCount;
  final ValueChanged<int> onGoTab;
  /// فتح المحفظة بوضع محدد: 0 = تغذية عميل، 1 = استرداد نقدي
  final void Function(int mode) onOpenWallet;
  const AgentSettingsTab({super.key, required this.pendingCount, required this.onGoTab, required this.onOpenWallet});

  /// سطر أرصدة الجيوب في ترويسة الحساب — من محفظة الوكيل الحقيقية
  static String? _balanceLine(Map<String, dynamic>? data) {
    if (data == null) return null;
    final pockets = ((data['pockets'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    if (pockets.isEmpty) return 'لا توجد جيوب مفعّلة بعد — تواصل مع الإدارة';
    return pockets
        .map((p) {
          final cur = (p['currency'] ?? '').toString();
          return '${ServerAmt.fmt((p['cashBalance'] ?? '0').toString())} ${Currencies.symbolOf(cur)}';
        })
        .join(' • ');
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final me = app.me;
    if (me == null) {
      return const Scaffold(body: LoadingView(label: 'جارٍ تحميل حسابك…'));
    }
    final cs = Theme.of(context).colorScheme;
    final refundTint = A2Z.warnOf(context);

    return A2ZSettingsScaffold(
      title: 'الإعدادات',
      children: [
        // ============ ترويسة الحساب ============
        FutureBuilder<Map<String, dynamic>>(
          future: app.fetchAgentWallet(),
          builder: (context, snap) => A2ZProfileHeader(
            name: me.name,
            phone: me.phone,
            roleLabel: 'وكيل تغذية معتمد',
            kyc: me.kyc,
            balanceLine: _balanceLine(snap.data),
          ),
        ),

        // ============ الجليبة ============
        A2ZSettingsGroup(
          icon: Icons.account_balance_wallet_rounded,
          title: 'الجليبة',
          subtitle: 'جيوبك الثلاثة والعمليات المباشرة والتسويات',
          tiles: [
            A2ZSettingsTile(
              icon: Icons.south_west_rounded,
              title: 'تغذية عميل',
              subtitle: 'تخصم من جليبتك وتضاف لجيب العميل برقم هاتفه',
              tint: cs.primary,
              onTap: () => onOpenWallet(0),
            ),
            A2ZSettingsTile(
              icon: Icons.north_east_rounded,
              title: 'استرداد الرصيد',
              subtitle: 'تخصم من جيب العميل وتصرف نقداً وترتفع جليبتك',
              tint: refundTint,
              onTap: () => onOpenWallet(1),
            ),
            A2ZSettingsTile(
              icon: Icons.sync_alt_rounded,
              title: 'التسويات مع الإدارة',
              subtitle: 'سلّمت سيولة محصّلة أو طلبت صرفاً — تابع حالة طلباتك',
              tint: A2Z.okOf(context),
              onTap: () => onOpenWallet(0),
            ),
            A2ZSettingsTile(
              icon: Icons.savings_rounded,
              title: 'محفظتي وجيوبها',
              subtitle: 'أرصدة الجيوب الثلاثة بالعملات الثلاث',
              tint: A2Z.primary,
              onTap: () => onOpenWallet(0),
            ),
          ],
        ),

        // ============ حدودي وحساباتي (REQ 30/11) ============
        A2ZSettingsGroup(
          icon: Icons.tune_rounded,
          title: 'حدودي وحساباتي (للعملاء)',
          subtitle: 'حدود التغذية والاسترداد التي يراها العملاء وحساباتك البنكية والمحافظ',
          tiles: [
            A2ZSettingsTile(
              icon: Icons.tune_rounded,
              title: 'ضبط الحدود والعمولات',
              subtitle: 'حد التغذية والاسترداد والتسوية لكل عملة + عمولتك (سقف 5%)',
              onTap: () => showAgentLimitsSheet(context),
            ),
            A2ZSettingsTile(
              icon: Icons.credit_card_rounded,
              title: 'حساباتي البنكية والمحافظ',
              subtitle: 'حسابات استلام تحويلات العملاء — الاسم مقفل على اسمك المسجل',
              onTap: () => showAgentAccountsSheet(context),
            ),
          ],
        ),

        // ============ الطلبات ============
        A2ZSettingsGroup(
          icon: Icons.pending_actions_rounded,
          title: 'الطلبات',
          subtitle: 'طلبات التغذية والاسترداد الواردة من المستخدمين',
          tiles: [
            A2ZSettingsTile(
              icon: Icons.pending_actions_rounded,
              title: 'طلباتي المعلقة',
              subtitle: 'راجع واعتمد أو ارفض — التنفيذ فوري بقيد مزدوج',
              tint: A2Z.infoOf(context),
              badge: pendingCount > 0 ? '$pendingCount معلق' : null,
              onTap: () => onGoTab(1),
            ),
            A2ZSettingsTile(
              icon: Icons.history_rounded,
              title: 'سجل القيود',
              subtitle: 'كل حركات جليبتك بأرقام القيود المحاسبية',
              tint: A2Z.primary,
              onTap: () => onGoTab(3),
            ),
          ],
        ),

        // ============ المساعدة ============
        A2ZSettingsGroup(
          icon: Icons.support_agent_rounded,
          title: 'المساعدة',
          subtitle: 'دعم مخصص لعمليات التغذية والاسترداد والتسويات',
          tiles: [
            A2ZSettingsTile(
              icon: Icons.chat_bubble_rounded,
              title: 'دعم الوكلاء ومحادثة الإدارة',
              subtitle: 'إشعارات وردود الإدارة — تابع حالة طلباتك',
              tint: A2Z.okOf(context),
              onTap: () => _showSupportSheet(context),
            ),
          ],
        ),

        // ============ الإعدادات العامة المشتركة (ثيم/إشعارات/تبديل البوابة/دعم/خروج) ============
        const A2ZCommonSettings(portalLabel: 'الوكيل'),
        const A2ZVersionFooter(),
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
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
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
        boxShadow: A2ZShadow.raised(context),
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
                  style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'محفظة الوكيل',
                      style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      name,
                      style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w600),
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
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.92), fontSize: 10.5, fontWeight: FontWeight.w600),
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
