// ============================================================
// A2Z HORIZON — العوائد من العمليات (رسوم المنصة) للإدارة
// v16.51 (طلب العميل): جيب تجميع رسوم المنصة — 1% من كل طلب
// يقبله التاجر (ذاتي/سفري/توصيل) تنتقل لحظة القبول، و0.5% من
// العميل على طلبات التوصيل — رصيد قابل للتسوية.
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';
import '../design/a2z_page_scaffold.dart';

class AdminPlatformRevenueView extends StatefulWidget {
  const AdminPlatformRevenueView({super.key});

  @override
  State<AdminPlatformRevenueView> createState() => _AdminPlatformRevenueViewState();
}

class _AdminPlatformRevenueViewState extends State<AdminPlatformRevenueView> {
  List<JournalEntry>? _fees;

  Future<void> _load() async {
    final app = context.read<AppState>();
    final me = app.me;
    if (me == null) return;
    final rows = await app.repo.entries(actorId: me.id, limit: 500);
    if (!mounted) return;
    setState(() {
      _fees = rows.where((e) => e.note.contains('رسوم المنصة')).toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final fees = _fees;
    final total = fees?.fold<int>(0, (s, e) => s + e.amount) ?? 0;
    return A2ZPageScaffold(
      appBar: A2ZAppBar(title: 'العوائد من العمليات'),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // بطاقة الرصيد القابل للتسوية
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                gradient: A2Z.goldGradient,
                borderRadius: BorderRadius.circular(18),
                boxShadow: [
                  BoxShadow(
                    color: A2Z.goldDark.withValues(alpha: 0.3),
                    blurRadius: 14,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.savings_rounded, color: Colors.white, size: 20),
                      SizedBox(width: 8),
                      Text(
                        'جيب العوائد من العمليات',
                        style: TextStyle(
                            color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    fees == null ? '…' : Money.fmt(total, withSymbol: true),
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                      fontSize: 30,
                      fontFamily: 'A2Z',
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'رصيد قابل للتسوية — 1% من كل طلب يقبلُه التاجر لحظة قبوله + 0.5% من العميل على طلبات التوصيل',
                    style: TextStyle(color: Colors.white70, fontSize: 10.5, height: 1.5),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // مؤشرات
            Row(
              children: [
                Expanded(
                  child: _metric(
                    context,
                    title: 'عدد العمليات الخاضعة',
                    value: '${fees?.length ?? 0}',
                    subtitle: 'طلبات مقبولة عبر المنصة',
                    icon: Icons.receipt_long_rounded,
                    color: A2Z.primaryOf(context),
                    bg: A2Z.infoSoftOf(context),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _metric(
                    context,
                    title: 'متوسط الرسوم',
                    value: fees == null || fees.isEmpty
                        ? '—'
                        : Money.fmt(total ~/ fees.length),
                    subtitle: 'لكل عملية',
                    icon: Icons.trending_up_rounded,
                    color: A2Z.okOf(context),
                    bg: A2Z.okSoftOf(context),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),

            const Text('سجل العوائد:',
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
            const SizedBox(height: 8),
            if (fees == null)
              const Padding(
                padding: EdgeInsets.all(40),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (fees.isEmpty)
              const EmptyState(
                icon: '💰',
                title: 'لا عوائد بعد',
                sub: 'أول رسوم منصة ستصل لحظة قبول التاجر أول طلب عبر المنصة',
              )
            else
              ...fees.map((e) => Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      dense: true,
                      leading: Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: A2Z.okSoftOf(context),
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: Icon(Icons.percent_rounded, color: A2Z.okOf(context), size: 19),
                      ),
                      title: Text(
                        e.note,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5),
                      ),
                      subtitle: Text(Dates.ago(e.createdAt),
                          style: const TextStyle(fontSize: 11)),
                      trailing: Text(
                        '+${Money.fmt(e.amount, withSymbol: true)}',
                        style: TextStyle(
                            fontWeight: FontWeight.w900, fontSize: 12.5, color: A2Z.okOf(context)),
                      ),
                    ),
                  )),
            if (app.me == null)
              const EmptyState(icon: '🔒', title: 'انتهت جلسة الحساب', sub: 'سجّل الدخول مجدداً'),
          ],
        ),
      ),
    );
  }

  Widget _metric(BuildContext context,
      {required String title, required String value, required String subtitle, required IconData icon, required Color color, required Color bg}) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(child: Text(title, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: color))),
              Icon(icon, color: color, size: 17),
            ],
          ),
          const SizedBox(height: 6),
          Text(value, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: color)),
          const SizedBox(height: 2),
          Text(subtitle, style: TextStyle(fontSize: 9.5, color: color.withValues(alpha: 0.8))),
        ],
      ),
    );
  }
}
