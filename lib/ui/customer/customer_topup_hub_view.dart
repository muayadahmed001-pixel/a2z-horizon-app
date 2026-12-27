// ============================================================
// A2Z HORIZON — «الشحن والسداد» (Topup & Payment Services — v16.5)
// REQ العميل: «اسم الخدمة في التطبيق الشحن والسداد وتدخل عليها يوجد
// أشياء أخرى داخلها — أريد نفس الطريقة بالضبط» — مستوحى من تحليل
// تطبيق المحافظ (com.ahd.jaib) عبر الهندسة العكسية بأداة REA:
//   • شاشة كتالوج واحدة: الشحن (مشغّلو الاتصالات) + السداد (الفواتير)
//   • كل مشغّل بطاقة فيها اسم + شعار + بادئة الأرقام المتوقعة
//   • الضغط على المشغّل يفتح شاشة الدفع الكاملة (رقم + باقات سريعة +
//     تأكيد + إيصال برقم القيد) — نفس آلية PayBillScreen المعتمدة
//   • الكتالوج من قاعدة الجهاز (مزودو الخدمة) ويُزامن من الخادم
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/pay_pin.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';
import '../design/a2z_feedback.dart';
import 'customer_life_pages.dart';

/// خريطة بادئات أرقام مشغّلي الاتصالات اليمنيين (تلميح تحقق ناعم —
/// كما في تطبيق المحافظ: startWith/lenghtNum تُحقق في الواجهة قبل الدفع)
const Map<String, List<String>> _operatorPrefixes = {
  'واي للاتصالات (Y)': ['77', '78'],
  'يمن موبايل': ['73'],
  'سبأفون': ['73', '71'],
  'يو للاتصالات (YOU)': ['70', '71'],
};

class CustomerTopupHubView extends StatelessWidget {
  const CustomerTopupHubView({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('الشحن والسداد', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 17)),
          elevation: 0,
          bottom: const TabBar(
            indicatorWeight: 3,
            tabs: [
              Tab(height: 44, icon: Icon(Icons.phone_android_rounded, size: 18), text: 'الشحن'),
              Tab(height: 44, icon: Icon(Icons.receipt_long_rounded, size: 18), text: 'السداد'),
            ],
          ),
        ),
        body: const TabBarView(
          children: [
            _TopupTab(),
            _PaymentsTab(),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// تبويب الشحن: مشغّلو الاتصالات والباقات
// ============================================================
class _TopupTab extends StatelessWidget {
  const _TopupTab();

  Future<void> _openOperator(BuildContext context, BillProvider p) async {
    final prefixes = _operatorPrefixes[p.name];
    if (prefixes != null && prefixes.isNotEmpty) {
      // تلميح ناعم قبل فتح شاشة الدفع — مثل تطبيقات المحافظ (startWith)
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 3),
          backgroundColor: A2Z.primaryOf(context),
          content: Text(
            'أرقام ${p.name} تبدأ بـ ${prefixes.join(' أو ')} — تأكد من رقم المشترك قبل الشحن',
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
          ),
        ),
      );
    }
    final ok = await PayPin.ensureUnlocked(context, reason: 'أدخل رمز الدفع لبدء عملية الشحن');
    if (!ok || !context.mounted) return;
    Navigator.push(context, MaterialPageRoute(builder: (_) => PayBillScreen(provider: p)));
  }

  // v16.20 (P1 تكرار عنصر): مزودو الاتصالات يُزرعون من مصدرين (db.dart + seed.dart)
  // بأسماء متقاربة — «يمن موبايل» و«يمن موبايل 4G/5G»، «سبأفون» و«سبأفون (SabaFon)»
  // فيظهر المشغّل مرتين. نُبقي نسخة واحدة لكل مشغّل: الأكثر استخداماً ثم صاحبة تلميح البادئات.
  static List<BillProvider> _dedupeTelecom(List<BillProvider> list) {
    String key(String n) => n
        .replaceAll(RegExp(r'\s*\([^)]*\)'), '')
        .replaceAll(RegExp(r'\s*\dG/\dG'), '')
        .replaceAll(' ', '')
        .trim();
    final byKey = <String, List<BillProvider>>{};
    for (final p in list) {
      byKey.putIfAbsent(key(p.name), () => []).add(p);
    }
    final out = <BillProvider>[];
    for (final g in byKey.values) {
      final withHint = g.where((p) => _operatorPrefixes.containsKey(p.name)).toList();
      final pool = withHint.isNotEmpty ? withHint : g;
      pool.sort((a, b) => b.myUsage.compareTo(a.myUsage));
      out.add(pool.first);
    }
    // نحافظ على ترتيب المعرفات الأصلي (المعروض للعميل)
    out.sort((a, b) => a.id.compareTo(b.id));
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final me = app.me;
    if (me == null) return const Center(child: Text('سجّل الدخول أولاً'));

    return FutureBuilder<List<BillProvider>>(
      future: app.repo.providersWithUsage(me.id),
      builder: (ctx, snap) {
        if (snap.hasError) {
          return ErrorRetryCard(label: 'تعذر تحميل مشغّلي الشحن', onRetry: () => app.bump());
        }
        if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
          // v16.46.3: هيكل قائمة بدل الدوار — المشغّلون بطاقات معروفة الشكل
          return const Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 24),
            child: A2ZSkeletonList(count: 4),
          );
        }
        final telecom = _dedupeTelecom((snap.data ?? []).where((p) => p.category == 'اتصالات').toList());
        final mostUsed = [...telecom]..sort((a, b) => b.myUsage.compareTo(a.myUsage));

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
          children: [
            const SectionHead(
              icon: Icons.phone_android_rounded,
              title: 'شحن رصيد وباقات',
              sub: 'اختر المشغّل ثم أدخل الرقم واختر الباقة — الخصم فوري من جيبك',
            ),
            const SizedBox(height: 10),
            if (telecom.isEmpty)
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: A2Z.surfaceOf(context),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: A2Z.lineOf(context)),
                ),
                child: const Text('لا يوجد مشغّلو اتصالات بعد — سيظهرون هنا تلقائياً', textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5)),
              )
            else
              ...mostUsed.map((p) {
                final prefixes = _operatorPrefixes[p.name];
                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: Material(
                    color: A2Z.surfaceOf(context),
                    borderRadius: BorderRadius.circular(16),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => _openOperator(context, p),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: A2Z.lineOf(context)),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 46,
                              height: 46,
                              decoration: BoxDecoration(
                                color: A2Z.primary.withValues(alpha: 0.10),
                                borderRadius: BorderRadius.circular(13),
                              ),
                              alignment: Alignment.center,
                              child: Icon(SectionHead.iconForEmoji(p.emoji), size: 22, color: A2Z.primary),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(p.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14), maxLines: 1, overflow: TextOverflow.ellipsis),
                                  const SizedBox(height: 3),
                                  Text(
                                    prefixes != null
                                        ? 'أرقام تبدأ بـ ${prefixes.join(' / ')} • باقات ورصيد فوري'
                                        : 'شحن رصيد وباقات فوري',
                                    style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context)),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                            if (p.myUsage > 0) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: A2Z.primary.withValues(alpha: 0.08),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  'شحنته ${p.myUsage}×',
                                  style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w600),
                                ),
                              ),
                            ],
                            const SizedBox(width: 4),
                            const Icon(Icons.chevron_left_rounded, size: 22, color: A2Z.ink3),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: A2Z.okSoftOf(context),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: A2Z.okOf(context).withValues(alpha: 0.35)),
              ),
              child: Row(
                children: [
                  Icon(Icons.verified_rounded, size: 18, color: A2Z.okOf(context)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'كل عملية شحن تُقيَّد في دفتر الأستاذ ويصلك إيصال برقم القيد — ولا يمكن إلغاؤها بعد التأكيد.',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: A2Z.okOf(context), height: 1.4),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

// ============================================================
// تبويب السداد: فئات الفواتير والخدمات
// ============================================================
class _PaymentsTab extends StatelessWidget {
  const _PaymentsTab();

  static const List<({String cat, String emoji, String sub})> _cats = [
  (cat: 'كهرباء', emoji: '', sub: 'فواتير الكهرباء العامة'),
    (cat: 'مياه', emoji: '💧', sub: 'فواتير المياه المحلية'),
    (cat: 'إنترنت', emoji: '📶', sub: 'ADSL وشركات الإنترنت'),
    (cat: 'غاز', emoji: '🔥', sub: 'أسطوانات الغاز المنزلي'),
    (cat: 'ألعاب وتطبيقات', emoji: '🎮', sub: 'شحن الألعاب والاشتراكات'),
  ];

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      children: [
        const SectionHead(
          icon: Icons.receipt_long_rounded,
          title: 'سداد الفواتير',
          sub: 'كهرباء ومياه وإنترنت وغاز — فوراً وبأمان',
        ),
        const SizedBox(height: 10),
        ..._cats.map((c) => Container(
              margin: const EdgeInsets.only(bottom: 10),
              child: Material(
                color: A2Z.surfaceOf(context),
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => BillsPage(initialCategory: c.cat)),
                  ),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: A2Z.lineOf(context)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 46,
                          height: 46,
                          decoration: BoxDecoration(
                            color: A2Z.primary.withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(13),
                          ),
                          alignment: Alignment.center,
                          child: Icon(SectionHead.iconForEmoji(c.emoji), size: 22, color: A2Z.primary),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(c.cat, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                              const SizedBox(height: 3),
                              Text(c.sub, style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context)), maxLines: 1, overflow: TextOverflow.ellipsis),
                            ],
                          ),
                        ),
                        const Icon(Icons.chevron_left_rounded, size: 22, color: A2Z.ink3),
                      ],
                    ),
                  ),
                ),
              ),
            )),
      ],
    );
  }
}
