// ============================================================
// A2Z HORIZON — مستويات الولاء والنقاط (v16.7 — ناتج الهندسة العكسية
// لتطبيق كاش ONE)
// «Earn points and enjoy exclusive benefits — برونزي/فضي/ذهبي/بلاتيني»
// — نقاط لكل عملية + مستويات بمزايا + شريط التقدم للمستوى القادم
//   + قواعد الربح — v16.21 (قاعدة العميل): النقاط لا تُستبدل نقداً؛ تُجمع
//   من المشتريات وتُستخدم داخل المنصة فقط (بطاقة القفل في مكافآتي)
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';
import '../design/a2z_feedback.dart';

class LoyaltyPage extends StatefulWidget {
  const LoyaltyPage({super.key});

  @override
  State<LoyaltyPage> createState() => _LoyaltyPageState();
}

class _LoyaltyPageState extends State<LoyaltyPage> {
  LoyaltyInfo? _info;
  bool _loading = true;

  static const tiers = [
    ('BRONZE', 'برونزي', 0, Icons.circle_outlined, Color(0xFF92400E)),
    ('SILVER', 'فضي', 1000, Icons.adjust_rounded, Color(0xFF64748B)),
    ('GOLD', 'ذهبي', 5000, Icons.workspace_premium_rounded, A2Z.gold), // v16.42: ذهب الهوية بدل كهرمان B45309 (برونزي 92400E يبقى — لون معدن البرونز نفسه)
    ('PLATINUM', 'بلاتيني', 15000, Icons.verified_rounded, Color(0xFF155E75)),
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final app = context.read<AppState>();
      final info = await app.fin.loyaltyInfo(app.me!.id);
      if (!mounted) return;
      setState(() {
        _info = info;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Color _tierColor(String tier) => tiers.firstWhere((t) => t.$1 == tier, orElse: () => tiers.first).$5;

  IconData _tierIcon(String tier) => tiers.firstWhere((t) => t.$1 == tier, orElse: () => tiers.first).$4;

  /// ألوان المستويات هوية ثابتة (ذهبي/فضي/برونزي/بلاتيني) — تُفتَّح في الوضع
  /// الليلي حين تُرسم كنص/أيقونة فوق سطح الصفحة للحفاظ على التباين.
  Color _tierAccent(BuildContext context, Color base) =>
      Theme.of(context).brightness == Brightness.dark ? Color.lerp(base, Colors.white, 0.55)! : base;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: cs.surface,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: SubPageHeader(
                icon: Icons.workspace_premium_rounded,
                title: 'النقاط والمستويات',
                sub: 'اجمع النقاط واستمتع بمزايا مستواك — نمط كاش ONE',
                onBack: () => Navigator.pop(context),
              ),
            ),
            Expanded(
              child: _loading
                  // v16.46.3: هيكل بطاقات بدل الدوار — بطاقة المستوى وسلّمه
                  // صورتان ثابتتان في الصفحة، فنرسمهما بصناديق A2ZSkeleton
                  ? const Padding(
                      padding: EdgeInsets.fromLTRB(16, 8, 16, 32),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          A2ZSkeleton(height: 150, radius: 18),
                          SizedBox(height: 14),
                          A2ZSkeleton(height: 110, radius: 18),
                        ],
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                        children: [
                          if (_info != null) ...[
                            _buildTierCard(context, _info!),
                            const SizedBox(height: 14),
                            _buildTierLadder(context, _info!),
                            const SizedBox(height: 14),
                            _buildRules(context),
                            const SizedBox(height: 14),
                          ],
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTierCard(BuildContext context, LoyaltyInfo info) {
    final color = _tierColor(info.tier);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [color, color.withValues(alpha: 0.75)], begin: Alignment.topRight, end: Alignment.bottomLeft),
        borderRadius: BorderRadius.circular(22),
        boxShadow: A2ZShadow.raised(context),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(16)),
                child: Icon(_tierIcon(info.tier), color: Colors.white, size: 30),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('مستواك الحالي: ${info.tierLabelAr}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 16)),
                    Text('نقاطك المتاحة ${Money.fmtInt(info.points)} نقطة', style: const TextStyle(color: Color(0xFFFFF8E1), fontSize: 12, fontFamily: 'A2Z')),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: info.tierProgress,
              minHeight: 10,
              backgroundColor: Colors.white.withValues(alpha: 0.25),
              valueColor: const AlwaysStoppedAnimation(A2Z.gold), // v16.42: ذهب الهوية
            ),
          ),
          const SizedBox(height: 8),
          Text(
            info.nextTier == null
                ? 'وصلت أعلى مستوى — مبروك'
                : 'تحتاج ${Money.fmtInt((info.nextTierFloor! - info.points).clamp(0, 1 << 62))} نقطة إضافية للمستوى ${info.nextTierLabelAr}',
            style: const TextStyle(color: Colors.white, fontSize: 11.5),
          ),
        ],
      ),
    );
  }

  Widget _buildTierLadder(BuildContext context, LoyaltyInfo info) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: cs.outline.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('سلّم المستويات', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: A2Z.inkOf(context))),
          const SizedBox(height: 10),
          ...tiers.map((t) {
            final reached = info.points >= t.$3;
            final isCurrent = t.$1 == info.tier;
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  Icon(t.$4, size: 20, color: reached ? _tierAccent(context, t.$5) : cs.outline),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(t.$2, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5, color: reached ? _tierAccent(context, t.$5) : A2Z.ink3Of(context))),
                            if (isCurrent) ...[
                              const SizedBox(width: 8),
                              StatusChip('مستواك', tone: 'ok', small: true),
                            ],
                          ],
                        ),
                        Text('${Money.fmtInt(t.$3)}+ نقطة', style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context), fontFamily: 'A2Z')),
                      ],
                    ),
                  ),
                  Icon(reached ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                      size: 18, color: reached ? A2Z.okOf(context) : cs.outline),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildRules(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: cs.outline.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('كيف تكسب النقاط؟', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: A2Z.inkOf(context))),
          const SizedBox(height: 10),
          _ruleRow(context, Icons.shopping_bag_outlined, 'كل عملية شراء من السوق', 'نقاط حسب قيمة العملية'),
          _ruleRow(context, Icons.mobile_friendly_rounded, 'شحن الرصيد والسداد', 'نقاط على كل عملية'),
          _ruleRow(context, Icons.group_add_rounded, 'دعوة صديق جديد', 'نقاط مكافأة على التفعيل'),
          _ruleRow(context, Icons.star_rounded, 'الترقية إلى مستوى أعلى', 'مزايا أكثر مع كل مستوى'),
          const SizedBox(height: 8),
          Text('النقاط لا تُستبدل نقداً — تُجمع من مشترياتك (كاش باك 1%) وتُستخدم داخل المنصة فقط.',
              style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context))),
        ],
      ),
    );
  }

  Widget _ruleRow(BuildContext context, IconData icon, String title, String sub) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)),
            child: Icon(icon, size: 17, color: cs.primary),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5, color: A2Z.inkOf(context))),
                Text(sub, style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context))),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
