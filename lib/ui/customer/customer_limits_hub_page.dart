// ============================================================
// A2Z HORIZON — حدودي: حصالة عرض السقوف (v16.9)
// نمط كاش ONE: المستخدم يرى سقوفه اليومية ومستهلكه الفعلي والمتبقي
// — الحد اليومي للتحويل (حسب التوثيق)، سقف الاسترداد النقدي،
// الأجهزة الموثوقة، وحالة التوثيق مع خطوة الرفع.
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';
import 'customer_account_view.dart';

class CustomerLimitsHubPage extends StatefulWidget {
  const CustomerLimitsHubPage({super.key});

  @override
  State<CustomerLimitsHubPage> createState() => _CustomerLimitsHubPageState();
}

class _CustomerLimitsHubPageState extends State<CustomerLimitsHubPage> {
  bool _loading = true;
  Map<String, dynamic>? _data;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final app = context.read<AppState>();
      final d = await app.wx.limitsOverview(app.me!.id);
      if (!mounted) return;
      setState(() {
        _data = d;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final d = _data ?? const {};
    final limitYer = (d['limitYer'] as int?) ?? 0;
    final usedYer = (d['usedTodayYer'] as int?) ?? 0;
    final remainYer = (d['remainingYer'] as int?) ?? 0;
    final verified = (d['isVerified'] as bool?) ?? false;
    final progress = limitYer > 0 ? (usedYer / limitYer).clamp(0.0, 1.0).toDouble() : 0.0;
    final cashUsed = (d['cashCodeUsedYer'] as int?) ?? 0;
    final cashCap = (d['cashCodeCapYer'] as int?) ?? 0;
    final devices = (d['devicesActive'] as int?) ?? 0;
    final maxDevices = (d['maxDevices'] as int?) ?? 3;

    return Scaffold(
      backgroundColor: cs.surface,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: SubPageHeader(
                icon: Icons.speed_rounded,
                title: 'حدودي وسقوف حسابي',
                sub: 'نمط كاش ONE — سقوفك أمام عينك دائماً',
                onBack: () => Navigator.pop(context),
              ),
            ),
            Expanded(
              child: _loading
                  ? const LoadingView()
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                        children: [
                          // ---------- الحد اليومي للتحويل ----------
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              gradient: A2Z.balanceCardGradient,
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Icon(Icons.today_rounded, color: Colors.white70, size: 18),
                                    const SizedBox(width: 6),
                                    Text('استهلاك اليوم من حد التحويل', style: TextStyle(color: Colors.white70, fontSize: 12.5, fontWeight: FontWeight.w700)),
                                    const Spacer(),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(alpha: 0.18),
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                      child: Text(verified ? 'موثق ✓' : 'غير موثق', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Text(Money.fmt(usedYer, withSymbol: true, cur: 'YER'), style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w900)),
                                Text('من أصل ${Money.fmt(limitYer, withSymbol: true, cur: 'YER')}', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                                const SizedBox(height: 12),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child: LinearProgressIndicator(
                                    value: progress,
                                    minHeight: 10,
                                    backgroundColor: Colors.white24,
                                    valueColor: const AlwaysStoppedAnimation(Colors.white),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text('المتبقي اليوم: ${Money.fmt(remainYer, withSymbol: true, cur: 'YER')}', style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w800)),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),

                          // ---------- سقف الاسترداد النقدي ----------
                          _LimitCard(
                            context: context,
                            icon: Icons.local_atm_rounded,
                            tint: const Color(0xFFB45309),
                            title: 'الاسترداد النقدي بالكود',
                            line1: 'استُخدم اليوم: ${Money.fmt(cashUsed, withSymbol: true, cur: 'YER')}',
                            line2: 'السقف اليومي: ${Money.fmt(cashCap, withSymbol: true, cur: 'YER')}',
                            progress: cashCap > 0 ? (cashUsed / cashCap).clamp(0.0, 1.0) : 0.0,
                          ),
                          const SizedBox(height: 10),

                          // ---------- الأجهزة ----------
                          _LimitCard(
                            context: context,
                            icon: Icons.devices_rounded,
                            tint: const Color(0xFF0E7490),
                            title: 'الأجهزة الموثوقة',
                            line1: 'الأجهزة النشطة: $devices من $maxDevices',
                            line2: 'الجهاز الجديد يطلب رمز تفعيل يصل كرسالة نظام',
                            progress: maxDevices > 0 ? devices / maxDevices : 0.0,
                          ),
                          const SizedBox(height: 10),

                          // ---------- التوثيق ----------
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: verified ? A2Z.okSoftOf(context) : A2Z.warnSoftOf(context),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: verified ? A2Z.okOf(context).withValues(alpha: 0.4) : A2Z.warnOf(context).withValues(alpha: 0.4)),
                            ),
                            child: Row(
                              children: [
                                Icon(verified ? Icons.verified_rounded : Icons.workspace_premium_rounded, size: 22, color: verified ? A2Z.okOf(context) : A2Z.warnOf(context)),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(verified ? 'حسابك موثق — السقف الكامل مفعّل' : 'وثّق حسابك لرفع السقف',
                                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: A2Z.inkOf(context))),
                                      Text(
                                        verified
                                            ? 'التوثيق يحمي أموالك ويرفع حدود التحويل والاسترداد'
                                            : 'بطاقة/جواز/رخصة + سيلفي حي — يرفع الحد إلى السقف الكامل',
                                        style: TextStyle(fontSize: 11.5, color: A2Z.inkSoftOf(context)),
                                      ),
                                    ],
                                  ),
                                ),
                                if (!verified)
                                  FilledButton(
                                    style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 14)),
                                    onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CustomerAccountView())),
                                    child: const Text('توثيق', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            'السقوف تحمي أموالك: تجاوز السقف اليومي يُرفض تلقائياً، ورفع السقف يتطلب توثيق الهوية بنجاح.',
                            style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context), height: 1.6),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LimitCard extends StatelessWidget {
  final BuildContext context;
  final IconData icon;
  final Color tint;
  final String title;
  final String line1;
  final String line2;
  final double progress;

  const _LimitCard({
    required this.context,
    required this.icon,
    required this.tint,
    required this.title,
    required this.line1,
    required this.line2,
    required this.progress,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: A2Z.lineOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(color: tint.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(10)),
                child: Icon(icon, size: 18, color: tint),
              ),
              const SizedBox(width: 10),
              Text(title, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: A2Z.inkOf(context))),
            ],
          ),
          const SizedBox(height: 10),
          Text(line1, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: A2Z.inkOf(context))),
          Text(line2, style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context))),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: progress.clamp(0.0, 1.0),
              minHeight: 7,
              backgroundColor: A2Z.softBgOf(context),
              valueColor: AlwaysStoppedAnimation(tint),
            ),
          ),
        ],
      ),
    );
  }
}
