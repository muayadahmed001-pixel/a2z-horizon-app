// ============================================================
// A2Z HORIZON — الأمانة والتغطية بالعامية (Screen 15)
// مطابقة كاملة 1:1 مع Next.js (admin-amanah.tsx)
// جواب الأسئلة الأربعة بالعامية بدون لغة محاسبة:
// 1) كم دخل اليوم؟ 2) كم ينتظر التسوية؟ 3) كم انحرق؟ 4) كم محجوز؟
// + مطابقة غرام بغرام للمعادن + شهادة التغطية القابلة للطباعة
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/format.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';
import '../../core/theme.dart';

class AdminAmanahView extends StatelessWidget {
  const AdminAmanahView({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();

    return Scaffold(
      appBar: A2ZAppBar(
        title: 'الأمانة والتغطية الحقيقية',
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'تحديث الحسابات',
            onPressed: () => app.bump(),
          ),
        ],
      ),
      body: FutureBuilder<TrustOverviewData>(
        future: app.repo.trustOverview(),
        builder: (context, snap) {
          if (!snap.hasData) {
            return const LoadingView(label: 'جارٍ حساب الأمانة والتغطية بالعامية…');
          }

          final data = snap.data!;

          return RefreshIndicator(
            onRefresh: () async => app.bump(),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // ============ 1) البطاقة البطلة ============
                _buildHeroCard(context, data),
                const SizedBox(height: 18),

                // ============ 2) أرقام اليوم الأربعة بالعامية ============
                const SectionHead(
                  icon: '📊',
                  title: 'أرقام اليوم — ببساطة',
                  sub: 'كم دخل اليوم؟ وكم ينتظر التسوية؟ وكم انحرق؟ وكم محجوز؟',
                ),
                _buildFourNumbersGrid(context, data),
                const SizedBox(height: 20),

                // ============ 3) لكل عملة: اللي علينا مقابل اللي عندنا ============
                const SectionHead(
                  icon: '⚖️',
                  title: 'اللي علينا للناس — مقابل اللي عندنا فعلاً',
                  sub: 'لكل عملة: رصيد الناس في الجيوب = الفلوس الحقيقية المخصصة لهم',
                ),
                ...data.currencies.map((c) => _buildCurrencyTrustCard(context, c)),
                const SizedBox(height: 20),

                // ============ 4) المعادن بالخزائن + نقاط المكافآت ============
                _buildMetalsAndRewardsGrid(context, data),
                const SizedBox(height: 20),

                // ============ 5) كيف تقرأ هذه الشاشة ============
                _buildHowToReadCard(context),
                const SizedBox(height: 24),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildHeroCard(BuildContext context, TrustOverviewData data) {
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0A2A5E), Color(0xFF0D3A7A), Color(0xFF1D4FB8)],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0D3A7A).withValues(alpha: 0.4),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      padding: EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.shield, color: Color(0xFF6EE7B7), size: 22),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'الأمانة — كل رصيد رقمي عندنا مغطى بفلوس حقيقية',
                            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 8),
                    Text(
                      'اللي يشحن فلوسه — كاش باك، جيب، أي محفظة، أو بنك — فلوسه تدخل حساب الأمانة عندنا، ورصيده الرقمي في جيبه مغطى واحد لواحد. والتاجر أول ما يسوّي، رصيده الرقمي ينحرق ويستلم فلوسه الحقيقية. النظام مستحيل يصدر رصيد رقمي من غير تغطية — لو حاول، يوقف نفسه فوراً.',
                      style: const TextStyle(color: Color(0xFFDBEAFE), fontSize: 11.5, height: 1.45),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              FilledButton.tonalIcon(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: const Color(0xFF0A2A5E),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                ),
                onPressed: () => _openCertificateSheet(context, data),
                icon: const Icon(Icons.print, size: 16),
                label: const Text('شهادة التغطية', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 11.5)),
              ),
            ],
          ),

          const SizedBox(height: 16),

          // شريط الحالة والتطابق
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: data.allCovered
                  ? const Color(0xFF10B981).withValues(alpha: 0.2)
                  : A2Z.warnOf(context).withValues(alpha: 0.2), // v16.42: تحذير الهوية بدل كهرمان F59E0B
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: data.allCovered ? const Color(0xFF34D399) : const Color(0xFFFBBF24),
                width: 1.2,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  data.allCovered ? Icons.check_circle : Icons.warning_amber_rounded,
                  color: data.allCovered ? const Color(0xFF6EE7B7) : A2Z.warnOf(context), // v16.42: تحذير الهوية بدل كهرمان FCD34D
                  size: 24,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        data.allCovered
                            ? 'الرصيد الرقمي = الرصيد الحقيقي — متطابقة تماماً في كل العملات ✓'
                            : 'انتبه: هناك عملة لم تتطابق تغطيتها بالكامل — راجع الدفتر',
                        style: TextStyle(
                          color: data.allCovered ? const Color(0xFFD1FAE5) : A2Z.warnOf(context), // v16.42: تحذير الهوية بدل كهرمان FEF3C7
                          fontWeight: FontWeight.w900,
                          fontSize: 12.5,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        data.allCovered
                            ? 'كل ريال رقمي في أي جيب، وراه فلوس حقيقية موجودة فعلاً في البنوك — هذا كلام الدفتر نفسه.'
                            : 'النظام لا يوقف إلا إذا انكسرت القاعدة — الفروقات معروضة لكل عملة أدناه.',
                        style: const TextStyle(color: Colors.white70, fontSize: 10.5),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.black26,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    data.verificationSeal,
                    style: const TextStyle(color: Colors.white70, fontSize: 9.5, fontFamily: 'monospace', fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFourNumbersGrid(BuildContext context, TrustOverviewData data) {
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: 10,
      mainAxisSpacing: 10,
      childAspectRatio: 1.25,
      children: [
        // 1. التغذية اليوم
        _buildStatCard(
                    context: context,
          icon: '🌅',
          title: 'التغذية اليوم',
          sub: 'كم دخل اليوم من الشحن',
          color: A2Z.infoOf(context),
          content: data.fedToday.isEmpty
              ? Text('ما دخل شي اليوم بعد', style: TextStyle(color: A2Z.ink3Of(context), fontSize: 11))
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: data.fedToday.map((f) {
                    return Text(
                      '${Money.fmt((f['amount'] as int? ?? 0), cur: f['currency'] as String, withSymbol: true)} (${f['count']} عملية)',
                      style: TextStyle(fontWeight: FontWeight.w900, fontSize: 11.5, color: A2Z.inkOf(context), fontFamily: 'monospace'),
                    );
                  }).toList(),
                ),
        ),

        // 2. قاعد قبل التسوية
        _buildStatCard(
                    context: context,
          icon: '⏳',
          title: 'قاعد قبل التسوية',
          sub: 'حق التجار ينتظر التسوية',
          color: A2Z.warnOf(context),
          content: data.beforeSettlement.isEmpty
              ? Text('ما في مستحقات الآن', style: TextStyle(color: A2Z.ink3Of(context), fontSize: 11))
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: data.beforeSettlement.map((b) {
                    return Text(
                      '${Money.fmt((b['amount'] as int? ?? 0), cur: b['currency'] as String, withSymbol: true)} (${b['merchants']} تاجر)',
                      style: TextStyle(fontWeight: FontWeight.w900, fontSize: 11.5, color: A2Z.warnOf(context), fontFamily: 'monospace'),
                    );
                  }).toList(),
                ),
        ),

        // 3. انحرق بالتسويات
        _buildStatCard(
                    context: context,
          icon: '🔥',
          title: 'انحرق بالتسويات',
          sub: 'خرج للتجار فلوس حقيقية',
          color: A2Z.destructiveOf(context),
          content: data.burned.isEmpty
              ? Text('ما في تسويات بعد', style: TextStyle(color: A2Z.ink3Of(context), fontSize: 11))
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: data.burned.map((b) {
                    return Text(
                      '${Money.fmt((b['total'] as int? ?? 0), cur: b['currency'] as String, withSymbol: true)} (${b['batches']} دفعة)',
                      style: TextStyle(fontWeight: FontWeight.w900, fontSize: 11.5, color: A2Z.destructiveOf(context), fontFamily: 'monospace'),
                    );
                  }).toList(),
                ),
        ),

        // 4. محجوز الآن
        _buildStatCard(
                    context: context,
          icon: '🔒',
          title: 'محجوز الآن',
          sub: 'فلوس محبوسة لعمليات جارية',
          color: A2Z.primaryOf(context),
          content: data.reservedNow.isEmpty
              ? Text('ما في حجوزات — كله فاضي', style: TextStyle(color: A2Z.ink3Of(context), fontSize: 11))
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: data.reservedNow.map((r) {
                    return Text(
                      '${Money.fmt((r['amount'] as int? ?? 0), cur: r['currency'] as String, withSymbol: true)} (${r['count']} حجز)',
                      style: TextStyle(fontWeight: FontWeight.w900, fontSize: 11.5, color: A2Z.primaryOf(context), fontFamily: 'monospace'),
                    );
                  }).toList(),
                ),
        ),
      ],
    );
  }

  Widget _buildStatCard({
    required BuildContext context,
    required String icon,
    required String title,
    required String sub,
    required Color color,
    required Widget content,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: A2Z.lineOf(context)),
        boxShadow: A2Z.shadowCardOf(context),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Icon(SectionHead.iconForEmoji(icon), size: 16, color: color), // QA: أيقونة Material بدل إيموجي
              const SizedBox(width: 6),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12, color: A2Z.inkOf(context))),
                    Text(sub, style: TextStyle(fontSize: 9.5, color: A2Z.ink3Of(context))),
                  ],
                ),
              ),
            ],
          ),
          content,
        ],
      ),
    );
  }

  Widget _buildCurrencyTrustCard(BuildContext context, TrustCurrencyData c) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: A2Z.infoSoftOf(context),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        c.currency,
                        style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12, color: A2Z.primaryOf(context)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text('حساب الناس بعملة ${c.currency}', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.inkOf(context))),
                  ],
                ),
                StatusChip(c.covered ? 'متطابقة تماماً ✓' : 'يوجد فرق ⚠️', tone: c.covered ? 'ok' : 'warn', small: true),
              ],
            ),
            const SizedBox(height: 12),

            // المربعان المتقابلان: اللي علينا مقابل التغطية
            Row(
              children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: A2Z.softBgOf(context), borderRadius: BorderRadius.circular(12), border: Border.all(color: A2Z.lineOf(context))),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('اللي علينا للناس', style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context), fontWeight: FontWeight.w700)),
                        const SizedBox(height: 4),
                        Text(
                          Money.fmt(c.owedToPeople, cur: c.currency, withSymbol: true),
                          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: A2Z.inkOf(context), fontFamily: 'monospace'),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: A2Z.okSoftOf(context), borderRadius: BorderRadius.circular(12), border: Border.all(color: A2Z.okOf(context).withValues(alpha: 0.35))),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('تغطيتهم الحقيقية بالبنوك', style: TextStyle(fontSize: 11, color: A2Z.okOf(context), fontWeight: FontWeight.w700)),
                        const SizedBox(height: 4),
                        Text(
                          Money.fmt(c.coveringPeople, cur: c.currency, withSymbol: true),
                          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: A2Z.okOf(context), fontFamily: 'monospace'),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 10),
            // تفصيل اللي علينا
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: A2Z.softBgOf(context), borderRadius: BorderRadius.circular(10)),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Text('حق العملاء: ${Money.fmt(c.users, cur: c.currency, withSymbol: true)}', style: TextStyle(fontSize: 10.5, color: A2Z.inkSoftOf(context)), maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                      Text('حق التجار: ${Money.fmt(c.merchants, cur: c.currency, withSymbol: true)}', style: TextStyle(fontSize: 10.5, color: A2Z.inkSoftOf(context))),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Text('حق المزودين: ${Money.fmt(c.providers, cur: c.currency, withSymbol: true)}', style: TextStyle(fontSize: 10.5, color: A2Z.inkSoftOf(context)), maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                      Text('أجور التوصيل: ${Money.fmt(c.delivery, cur: c.currency, withSymbol: true)}', style: TextStyle(fontSize: 10.5, color: A2Z.inkSoftOf(context))),
                    ],
                  ),
                  // الأمانات المعلّقة (طلبات قيد التنفيذ/ضمانات سداد/أمولة محجوزة) —
                  // تظهر فقط عند وجودها حتى يظل مجموع المستحقات مطابقاً للبندين الكبيرين
                  if (c.pendingEscrow != 0) ...[
                    const SizedBox(height: 4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Text('أمانات معلّقة: ${Money.fmt(c.pendingEscrow, cur: c.currency, withSymbol: true)}', style: TextStyle(fontSize: 10.5, color: A2Z.inkSoftOf(context)), maxLines: 1, overflow: TextOverflow.ellipsis),
                        ),
                        if (c.agentFloat != 0)
                          Flexible(
                            child: Text('نقدية الوكلاء: ${Money.fmt(c.agentFloat, cur: c.currency, withSymbol: true)}', style: TextStyle(fontSize: 10.5, color: A2Z.inkSoftOf(context)), maxLines: 1, overflow: TextOverflow.ellipsis),
                          ),
                      ],
                    ),
                  ] else if (c.agentFloat != 0) ...[
                    const SizedBox(height: 4),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Text('نقدية الوكلاء: ${Money.fmt(c.agentFloat, cur: c.currency, withSymbol: true)}', style: TextStyle(fontSize: 10.5, color: A2Z.inkSoftOf(context))),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'الفلوس الحقيقية بالبنوك: ${Money.fmt(c.realMoneyAtBanks, cur: c.currency, withSymbol: true)}${c.agentFloat != 0 ? ' + نقدية الوكلاء: ${Money.fmt(c.agentFloat, cur: c.currency, withSymbol: true)}' : ''} (منها حصة المنصة: ${Money.fmt(c.ourOwnShare, cur: c.currency, withSymbol: true)})',
              style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context), fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMetalsAndRewardsGrid(BuildContext context, TrustOverviewData data) {
    final goldGrams = (data.metals['goldGrams'] as double? ?? 0.0);
    final vaultGold = (data.metals['vaultGoldGrams'] as double? ?? 0.0);
    final silverGrams = (data.metals['silverGrams'] as double? ?? 0.0);
    final vaultSil = (data.metals['vaultSilverGrams'] as double? ?? 0.0);
    final metalsMatched = goldGrams == vaultGold && silverGrams == vaultSil;

    final pts = (data.rewardPoints['points'] as int? ?? 0);
    final valUsd = (data.rewardPoints['valueUsd'] as String? ?? '0.00');
    final holders = (data.rewardPoints['holders'] as int? ?? 0);

    return Column(
      children: [
        // كارت المعادن
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: A2Z.surfaceOf(context),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: A2Z.lineOf(context)),
            boxShadow: A2Z.shadowCardOf(context),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Icon(SectionHead.iconForEmoji('🪙'), size: 18, color: A2Z.primaryOf(context)),
                      SizedBox(width: 8),
                      Text('ذهب الناس وفضتهم عندنا بالخزائن', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.inkOf(context))),
                    ],
                  ),
                  StatusChip(metalsMatched ? 'غرام بغرام ✓' : 'فرق بالغرامات ⚠️', tone: metalsMatched ? 'ok' : 'warn', small: true),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(color: A2Z.warnSoftOf(context), borderRadius: BorderRadius.circular(10)),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('ذهب الناس أمانة', style: TextStyle(fontSize: 10.5, color: A2Z.warnOf(context))),
                          Text('${goldGrams.toStringAsFixed(3)} غ', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.warnOf(context), fontFamily: 'monospace')),
                          Text('بالخزائن: ${vaultGold.toStringAsFixed(3)} غ', style: TextStyle(fontSize: 9.5, color: A2Z.warnOf(context))),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(color: A2Z.softBgOf(context), borderRadius: BorderRadius.circular(10)),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('فضة الناس أمانة', style: TextStyle(fontSize: 10.5, color: A2Z.inkSoftOf(context))),
                          Text('${silverGrams.toStringAsFixed(3)} غ', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.inkSoftOf(context), fontFamily: 'monospace')),
                          Text('بالخزائن: ${vaultSil.toStringAsFixed(3)} غ', style: TextStyle(fontSize: 9.5, color: A2Z.inkSoftOf(context))),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // كارت نقاط المكافآت
        Container(
          padding: EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: A2Z.surfaceOf(context),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: A2Z.lineOf(context)),
            boxShadow: A2Z.shadowCardOf(context),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(SectionHead.iconForEmoji('✨'), size: 18, color: A2Z.primaryOf(context)),
                  SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('نقاط المكافآت المستحقة للناس', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5, color: A2Z.inkOf(context))),
                      Text('عند $holders مستخدم • مغطاة من عمولات المنصة', style: TextStyle(fontSize: 10.5, color: A2Z.inkSoftOf(context))),
                    ],
                  ),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('${Money.fmtInt(pts)} نقطة', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.primaryOf(context), fontFamily: 'monospace')),
                  Text('\$$valUsd', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 11, color: A2Z.okOf(context), fontFamily: 'monospace')),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildHowToReadCard(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: A2Z.infoSoftOf(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: A2Z.infoOf(context).withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
     Text(' كيف تقرأ هذه الشاشة؟', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.primaryOf(context))),
          SizedBox(height: 6),
          Text('• التغذية اليوم: كل الأموال التي شحنها العملاء اليوم عبر البنوك والمحافظ للدخول في النظام.', style: TextStyle(fontSize: 11, color: A2Z.primaryOf(context), height: 1.4)),
          Text('• قاعد قبل التسوية: أرباح ومستحقات التجار الجالسة بأمان حتى يطلبوا سحبها كفلوس حقيقية.', style: TextStyle(fontSize: 11, color: A2Z.primaryOf(context), height: 1.4)),
          Text('• انحرق بالتسويات: المبالغ التي صُرفت للتجار فعلياً — أول ما تُصرف يحرق النظام رصيدها الرقمي فوراً.', style: TextStyle(fontSize: 11, color: A2Z.primaryOf(context), height: 1.4)),
          Text('• متطابقة: رصيد الناس في الجيوب يساوي تماماً الفلوس الحقيقية المخصصة لهم دون نقص هللة واحدة.', style: TextStyle(fontSize: 11, color: A2Z.primaryOf(context), height: 1.4)),
        ],
      ),
    );
  }

  void _openCertificateSheet(BuildContext context, TrustOverviewData data) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.85,
        maxChildSize: 0.95,
        minChildSize: 0.5,
        builder: (_, scrollCtrl) => Container(
          decoration: BoxDecoration(
            color: A2Z.surfaceOf(context),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: const EdgeInsets.all(20),
          child: ListView(
            controller: scrollCtrl,
            children: [
              Center(
                child: Container(width: 40, height: 4, decoration: BoxDecoration(color: A2Z.lineOf(context), borderRadius: BorderRadius.circular(2))),
              ),
              const SizedBox(height: 16),
              // رأس الشهادة الرسمي
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  border: Border.all(color: A2Z.inkOf(context), width: 2),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  children: [
                    Icon(Icons.verified, color: A2Z.primaryOf(context), size: 44),
                    const SizedBox(height: 8),
                    Text('منصة A2Z للمحافظ الرقمية', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: A2Z.primaryOf(context))),
                    Text('شهادة تغطية الرصيد والأمانة', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: A2Z.inkOf(context))),
                    Text('تُصدر آلياً من دفاتر النظام المحاسبية الخالدة', style: TextStyle(fontSize: 10.5, color: A2Z.inkSoftOf(context))),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(color: A2Z.softBgOf(context), borderRadius: BorderRadius.circular(12)),
                      child: Text(
                        'نشهد بأنه في هذا التاريخ، كل رصيد رقمي مُصدر في المنصة مغطى بالكامل بفلوس حقيقية موجودة في حسابات الأمانة لدى البنوك والمحافظ المعتمدة، وأن ذهب الناس وفضتهم موجودة غراماً بغرام في خزائن المنصة.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 11.5, color: A2Z.inkSoftOf(context), height: 1.5),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // جدول التغطية بالشهادة
                    Table(
                      border: TableBorder.all(color: A2Z.lineOf(context)),
                      children: [
                        TableRow(
                          decoration: BoxDecoration(color: A2Z.inkOf(context)),
                          children: [
                            Padding(padding: const EdgeInsets.all(8), child: Text('العملة', style: TextStyle(color: A2Z.surfaceOf(context), fontWeight: FontWeight.w800, fontSize: 11))),
                            Padding(padding: const EdgeInsets.all(8), child: Text('رصيد الناس', style: TextStyle(color: A2Z.surfaceOf(context), fontWeight: FontWeight.w800, fontSize: 11))),
                            Padding(padding: const EdgeInsets.all(8), child: Text('التغطية الحقيقية', style: TextStyle(color: A2Z.surfaceOf(context), fontWeight: FontWeight.w800, fontSize: 11))),
                            Padding(padding: const EdgeInsets.all(8), child: Text('الحالة', style: TextStyle(color: A2Z.surfaceOf(context), fontWeight: FontWeight.w800, fontSize: 11))),
                          ],
                        ),
                        ...data.currencies.map((c) {
                          final bool matched = c.owedToPeople == c.coveringPeople;
                          return TableRow(
                            children: [
                              Padding(padding: const EdgeInsets.all(8), child: Text(c.currency, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 11))),
                              Padding(padding: const EdgeInsets.all(8), child: Text(Money.fmt(c.owedToPeople), style: const TextStyle(fontSize: 11, fontFamily: 'monospace'))),
                              Padding(padding: const EdgeInsets.all(8), child: Text(Money.fmt(c.coveringPeople), style: TextStyle(fontSize: 11, fontFamily: 'monospace', color: A2Z.okOf(context)))),
                              // الحالة تُحسب من الأرقام الفعلية — لا تُكتب «مطابقة» ثابتة
                              Padding(
                                padding: const EdgeInsets.all(8),
                                child: Text(
                                  matched ? 'مطابقة ✓' : 'غير مطابقة ✗',
                                  style: TextStyle(color: matched ? A2Z.okOf(context) : A2Z.destructiveOf(context), fontWeight: FontWeight.w800, fontSize: 11),
                                ),
                              ),
                            ],
                          );
                        }),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text('الختم الرقمي: ${data.verificationSeal}', style: TextStyle(fontSize: 10, fontFamily: 'monospace', color: A2Z.inkSoftOf(context))),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: A2Z.primaryOf(context), padding: const EdgeInsets.symmetric(vertical: 14)),
                // لا توجد طباعة/تصدير فعلي في هذه النسخة — ننسخ نص الشهادة كاملاً إلى الحافظة بصدق
                onPressed: () async {
                  final buf = StringBuffer()
                    ..writeln('منصة A2Z للمحافظ الرقمية')
                    ..writeln('شهادة تغطية الرصيد والأمانة')
                    ..writeln('تُصدر آلياً من دفاتر النظام المحاسبية الخالدة')
                    ..writeln('نشهد بأنه في هذا التاريخ، كل رصيد رقمي مُصدر في المنصة مغطى بالكامل بفلوس حقيقية موجودة في حسابات الأمانة لدى البنوك والمحافظ المعتمدة، وأن ذهب الناس وفضتهم موجودة غراماً بغرام في خزائن المنصة.')
                    ..writeln('--------------------------------')
                    ..writeln('العملة | رصيد الناس | التغطية الحقيقية | الحالة');
                  for (final c in data.currencies) {
                    buf.writeln('${c.currency} | ${Money.fmt(c.owedToPeople)} | ${Money.fmt(c.coveringPeople)} | ${c.owedToPeople == c.coveringPeople ? "مطابقة" : "غير مطابقة"}');
                  }
                  buf
                    ..writeln('--------------------------------')
                    ..writeln('الختم الرقمي: ${data.verificationSeal}')
                    ..writeln('تاريخ النسخ: ${Dates.fmtFull(Dates.nowIso())}');
                  bool copied = false;
                  try {
                    await Clipboard.setData(ClipboardData(text: buf.toString()));
                    copied = true;
                  } catch (_) {}
                  if (!ctx.mounted) return;
                  Navigator.pop(ctx);
                  if (!context.mounted) return;
                  if (copied) {
                    toast(context, 'نُسخ نص الشهادة');
                  } else {
                    toast(context, 'تعذر النسخ إلى الحافظة — حاول مجدداً', error: true);
                  }
                },
                icon: const Icon(Icons.copy_all_rounded),
                label: const Text('نسخ نص الشهادة إلى الحافظة', style: TextStyle(fontWeight: FontWeight.w900)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
