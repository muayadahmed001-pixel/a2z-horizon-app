// ============================================================
// A2Z HORIZON — طبقة البنوك والتسوية والمطابقة (Screen 14)
// مطابقة كاملة 1:1 مع Next.js (admin-banking.tsx)
// 1) المحافظ الرقابية الست  2) سجل البنوك  3) دفعات التسوية  4) المطابقة البنكية
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';
import 'admin_fx_clearing_view.dart';
import 'admin_treasury_view.dart';

class AdminBankingView extends StatefulWidget {
  const AdminBankingView({super.key});

  @override
  State<AdminBankingView> createState() => _AdminBankingViewState();
}

class _AdminBankingViewState extends State<AdminBankingView> {
  int _activeTab = 0; // 0 = المحافظ الست, 1 = سجل البنوك, 2 = دفعات التسوية, 3 = المطابقة البنكية

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();

    return Scaffold(
      appBar: A2ZAppBar(
        title: 'المصرفية والخزينة الرقابية',
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'تحديث البيانات',
            onPressed: () => app.bump(),
          ),
        ],
      ),
      body: Column(
        children: [
          // REQ العميل 30/11: مدخل خزينة الرسوم والمطالبات — مطالبات الإيداع وطلبات الصرف والرسوم المعلقة (2107)
          _TreasuryEntryCard(
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AdminTreasuryView())),
          ),
          // شريط التبويبات — v16.45 QA: شرائح أفقية → قائمة منسدلة واحدة
          Container(
            color: A2Z.surfaceOf(context),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: DropdownButtonFormField<int>(
              key: ValueKey('banking-tab-$_activeTab'),
              initialValue: _activeTab,
              isExpanded: true,
              borderRadius: BorderRadius.circular(14),
              decoration: InputDecoration(
                labelText: 'تبويب طبقة المصرفية',
                prefixIcon: const Icon(Icons.dashboard_rounded, size: 18),
                filled: true,
                fillColor: A2Z.softBgOf(context),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
              ),
              items: [
                DropdownMenuItem(
                  value: 0,
                  child: Row(children: [
                    const Icon(Icons.account_balance_wallet_rounded, size: 17),
                    const SizedBox(width: 8),
                    Expanded(child: Text('المحافظ الرقابية الست')),
                  ]),
                ),
                DropdownMenuItem(
                  value: 1,
                  child: Row(children: [
                    const Icon(Icons.account_balance_rounded, size: 17),
                    const SizedBox(width: 8),
                    Expanded(child: Text('سجل البنوك والحسابات')),
                  ]),
                ),
                DropdownMenuItem(
                  value: 2,
                  child: Row(children: [
                    const Icon(Icons.payments_rounded, size: 17),
                    const SizedBox(width: 8),
                    Expanded(child: Text('دفعات التسوية')),
                  ]),
                ),
                DropdownMenuItem(
                  value: 3,
                  child: Row(children: [
                    const Icon(Icons.fact_check_rounded, size: 17),
                    const SizedBox(width: 8),
                    Expanded(child: Text('المطابقة البنكية')),
                  ]),
                ),
                DropdownMenuItem(
                  value: 4,
                  child: Row(children: [
                    const Icon(Icons.currency_exchange_rounded, size: 17),
                    const SizedBox(width: 8),
                    Expanded(child: Text('المقاصة وسحب الأرباح')),
                  ]),
                ),
              ],
              onChanged: (v) {
                if (v == null) return;
                setState(() => _activeTab = v);
              },
            ),
          ),
          Divider(height: 1, color: A2Z.lineOf(context)),

          // محتوى التبويب المختار
          Expanded(
            child: RefreshIndicator(
              onRefresh: () async => app.bump(),
              child: IndexedStack(
                index: _activeTab,
                children: const [
                  _CustodyPocketsTab(),
                  _BanksRegistryTab(),
                  _SettlementsTab(),
                  _ReconciliationTab(),
                  _PayoutsAndClearingTab(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// مدخل خزينة الرسوم والمطالبات — بطاقة تنقل واحدة أعلى طبقة المصرفية
// ============================================================
class _TreasuryEntryCard extends StatelessWidget {
  final VoidCallback onTap;
  const _TreasuryEntryCard({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    // v16.4.7 إصلاح لون: كانت البطاقة بلون كهرماني/ذهبي عتيق يخالف ثيم
    // التطبيق الأزرق الملكي — صارت بلون الثيم المتكيف (فاتح/ليلي)
    final tint = cs.primary;
    return Semantics(
      button: true,
      label: 'خزينة الرسوم والمطالبات',
      child: Material(
        color: A2Z.surfaceOf(context),
        child: InkWell(
          onTap: onTap,
          child: Container(
            margin: const EdgeInsets.fromLTRB(16, 12, 16, 10),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            constraints: const BoxConstraints(minHeight: 56),
            decoration: BoxDecoration(
              color: tint.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: tint.withValues(alpha: 0.35)),
            ),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(color: tint.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(10)),
                  child: Icon(Icons.volunteer_activism_rounded, color: tint, size: 19),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('خزينة الرسوم والمطالبات', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.inkOf(context))),
                      Text(
                        'مطالبات الإيداع وطلبات الصرف والرسوم المعلقة',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontFamily: 'A2Z', fontSize: 10.5, color: A2Z.ink3Of(context)),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_left_rounded, color: cs.onSurfaceVariant, size: 22),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ============================================================
// 1) المحافظ الرقابية الست (توجيه العميل الحرفي)
// ============================================================
class _CustodyPocketsTab extends StatelessWidget {
  const _CustodyPocketsTab();

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();

    return FutureBuilder<MonitoringWallets>(
      future: app.repo.bankingOverview(),
      builder: (context, snap) {
        if (!snap.hasData) {
          return const LoadingView(label: 'جارٍ تجميع أرصدة المحافظ الرقابية…');
        }

        final data = snap.data!;
        final goldGrams = (data.savingsGrams['goldGrams'] as double? ?? 0.0);
        final silverGrams = (data.savingsGrams['silverGrams'] as double? ?? 0.0);
        final goldVals = (data.savingsGrams['goldValueByCurrency'] as List? ?? []);
        final silVals = (data.savingsGrams['silverValueByCurrency'] as List? ?? []);

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // ترويسة
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF0A1F44), Color(0xFF1565C0)],
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                ),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  Text(
                    'المحافظ الرقابية الست — عين الإدارة على كل ريال',
                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 15),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'توجيه العميل: شاشات منفصلة تكشف أي خلل فوراً دون أن يمس ميزان المراجعة — مجمَّعة من الدفتر مباشرة',
                    style: TextStyle(color: Colors.white70, fontSize: 11),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // البطاقات الست
            // 1) رصيد قابل للتسوية — التجار
            _buildPocketCard(
                        context: context,
              icon: Icons.storefront,
              color: A2Z.okOf(context),
              title: 'رصيد قابل للتسوية — التجار',
              content: Column(
                children: data.merchantSettleable.isEmpty
                    ? [Text('لا مستحقات حالياً', style: TextStyle(color: A2Z.ink3Of(context), fontSize: 11))]
                    : data.merchantSettleable.map((m) {
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text('${m['wallets']} مركز تاجر', style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context), fontWeight: FontWeight.w700)),
                              Text(
                                Money.fmt((m['amount'] as int? ?? 0), cur: m['currency'] as String, withSymbol: true),
                                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: A2Z.inkOf(context), fontFamily: 'monospace'),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
              ),
            ),
            const SizedBox(height: 12),

            // 2) رصيد مزودي الخدمات
            _buildPocketCard(
                        context: context,
              icon: Icons.account_balance,
              color: A2Z.primaryOf(context),
              title: 'رصيد مزودي الخدمات (فواتير)',
              content: Column(
                children: data.providerBalances.isEmpty
                    ? [Text('لا أرصدة مزودين', style: TextStyle(color: A2Z.ink3Of(context), fontSize: 11))]
                    : data.providerBalances.map((p) {
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              StatusChip('قابل للتسديد', tone: 'ok', small: true),
                              Text(
                                Money.fmt((p['settleable'] as int? ?? 0), cur: p['currency'] as String, withSymbol: true),
                                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: A2Z.inkOf(context), fontFamily: 'monospace'),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
              ),
            ),
            const SizedBox(height: 12),

            // 3) إجمالي التسويات المنفذة
            _buildPocketCard(
                        context: context,
              icon: Icons.check_circle_outline,
              color: A2Z.okOf(context),
              title: 'إجمالي التسويات المنفذة (المحروقة)',
              content: Column(
                children: data.totalSettled.isEmpty
                    ? [Text('لا تسويات منفذة بعد', style: TextStyle(color: A2Z.ink3Of(context), fontSize: 11))]
                    : data.totalSettled.map((s) {
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text('${s['batches']} دفعة بنكية', style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context), fontWeight: FontWeight.w700)),
                              Text(
                                Money.fmt((s['amount'] as int? ?? 0), cur: s['currency'] as String, withSymbol: true),
                                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: A2Z.okOf(context), fontFamily: 'monospace'),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
              ),
            ),
            const SizedBox(height: 12),

            // 4) إجمالي التغذية والاسترداد
            _buildPocketCard(
                        context: context,
              icon: Icons.swap_vert,
              color: A2Z.primaryOf(context),
              title: 'إجمالي التغذية والاسترداد (دائن مقابل مدين)',
              content: Column(
                children: data.totalDepositWithdraw.isEmpty
                    ? [Text('لا حركات بعد', style: TextStyle(color: A2Z.ink3Of(context), fontSize: 11))]
                    : data.totalDepositWithdraw.map((d) {
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Column(
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text('تغذية (دائن)', style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context), fontWeight: FontWeight.w700)),
                                  Text(
                                    '+${Money.fmt((d['deposits'] as int? ?? 0), cur: d['currency'] as String, withSymbol: true)}',
                                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900, color: A2Z.primaryOf(context), fontFamily: 'monospace'),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text('استرداد (مدين)', style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context), fontWeight: FontWeight.w700)),
                                  Text(
                                    '-${Money.fmt((d['withdraws'] as int? ?? 0), cur: d['currency'] as String, withSymbol: true)}',
                                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900, color: A2Z.destructiveOf(context), fontFamily: 'monospace'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );
                      }).toList(),
              ),
            ),
            const SizedBox(height: 12),

            // 5) المبدَّل والمصروف
            _buildPocketCard(
                        context: context,
              icon: Icons.currency_exchange,
              color: A2Z.primaryOf(context),
              title: 'المبدَّل والمصروف من الجيوب',
              content: Column(
                children: data.exchangedSpent.isEmpty
                    ? [Text('لا حركات بعد', style: TextStyle(color: A2Z.ink3Of(context), fontSize: 11))]
                    : data.exchangedSpent.map((e) {
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Flexible(
                                child: Text('تبديل: ${Money.fmt((e['exchanged'] as int? ?? 0), cur: e['currency'] as String, withSymbol: true)}',
                                    style: TextStyle(fontSize: 11, color: A2Z.primaryOf(context), fontWeight: FontWeight.w700), maxLines: 1, overflow: TextOverflow.ellipsis),
                              ),
                              Text('صرف: ${Money.fmt((e['spent'] as int? ?? 0), cur: e['currency'] as String, withSymbol: true)}',
                                  style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context), fontWeight: FontWeight.w700)),
                            ],
                          ),
                        );
                      }).toList(),
              ),
            ),
            const SizedBox(height: 12),

            // 6) المدخرات بالجرامات مقابل القيمة
            _buildPocketCard(
                        context: context,
              icon: Icons.savings_outlined,
              color: A2Z.warnOf(context),
              title: 'رصيد المدخرات — جرامات وقيمة حية',
              content: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: A2Z.warnSoftOf(context),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: A2Z.warnOf(context).withValues(alpha: 0.35)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
              Text(' ذهب العملاء', style: TextStyle(fontWeight: FontWeight.w900, color: A2Z.warnOf(context), fontSize: 12)),
                            Text('${goldGrams.toStringAsFixed(3)} غ', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: A2Z.warnOf(context), fontFamily: 'monospace')),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: goldVals.map((v) {
                            return Text(
                              '${Money.fmtInt((v['value'] as int? ?? 0))} ${v['currency']}',
                              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: A2Z.warnOf(context)),
                            );
                          }).toList(),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: A2Z.softBgOf(context),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: A2Z.lineOf(context)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
              Text(' فضة العملاء', style: TextStyle(fontWeight: FontWeight.w900, color: A2Z.inkSoftOf(context), fontSize: 12)),
                            Text('${silverGrams.toStringAsFixed(3)} غ', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: A2Z.inkSoftOf(context), fontFamily: 'monospace')),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: silVals.map((v) {
                            return Text(
                              '${Money.fmtInt((v['value'] as int? ?? 0))} ${v['currency']}',
                              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: A2Z.inkSoftOf(context)),
                            );
                          }).toList(),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            if (data.reservedTotal.isNotEmpty) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: A2Z.infoSoftOf(context),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: A2Z.infoOf(context).withValues(alpha: 0.35)),
                ),
                child: Row(
                  children: [
                    Icon(SectionHead.iconForEmoji('💠'), size: 16, color: A2Z.primaryOf(context)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'الأموال المحجوزة حالياً لخدمات قيد الإغلاق: ${data.reservedTotal.map((r) => "${Money.fmt((r['amount'] as int? ?? 0), cur: r['currency'] as String, withSymbol: true)} (${r['count']} حجز)").join(" • ")} — محمية من أي صرف آخر',
                        style: TextStyle(fontSize: 11, color: A2Z.primaryOf(context), fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 14),
            Center(
              child: Text(
                'أرصدة مجمَّعة من الدفتر المحاسبي مباشرة — لا مصدر ثاني',
                style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context), fontWeight: FontWeight.w600),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildPocketCard({
    required BuildContext context,
    required IconData icon,
    required Color color,
    required String title,
    required Widget content,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: A2Z.lineOf(context)),
        boxShadow: A2Z.shadowCardOf(context),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
                child: Icon(icon, color: color, size: 18),
              ),
              const SizedBox(width: 8),
              Text(title, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.inkOf(context))),
            ],
          ),
          const SizedBox(height: 10),
          Divider(height: 1, color: A2Z.softBgOf(context)),
          const SizedBox(height: 8),
          content,
        ],
      ),
    );
  }
}

// ============================================================
// 2) سجل البنوك والحسابات بالأغراض المعتمدة
// ============================================================
class _BanksRegistryTab extends StatelessWidget {
  const _BanksRegistryTab();

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();

    return FutureBuilder<List<BankAccount>>(
      future: app.repo.bankAccounts(),
      builder: (context, snap) {
        if (!snap.hasData) {
          return const LoadingView(label: 'جارٍ جلب سجل البنوك والحسابات…');
        }

        final accounts = snap.data!;

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Container(
              padding: EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: A2Z.softBgOf(context),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: A2Z.lineOf(context)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
         Text(' الحسابات البنكية بالأغراض المعتمدة', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: A2Z.inkOf(context))),
                  SizedBox(height: 4),
                  Text('أمانة العملاء / تسوية محلي / تسوية عابر للحدود / تشغيل المنصة — أرقام مقنعة فقط', style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context))),
                ],
              ),
            ),
            const SizedBox(height: 14),

            ...accounts.map((a) {
              final purposeNames = {
                'TRUST': 'أمانة العملاء',
                'LOCAL_SETTLEMENT': 'تسوية محلي',
                'CROSS_BORDER_SETTLEMENT': 'تسوية عابر للحدود',
                'OPERATING': 'تشغيل الشركة',
              };
              final purposeColors = {
                'TRUST': A2Z.okOf(context),
                'LOCAL_SETTLEMENT': A2Z.primaryOf(context),
                'CROSS_BORDER_SETTLEMENT': A2Z.primaryOf(context),
                'OPERATING': A2Z.warnOf(context),
              };
              final pColor = purposeColors[a.accountPurpose] ?? A2Z.inkSoftOf(context);

              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(color: A2Z.lineOf(context)),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Row(
                              children: [
                                Icon(Icons.account_balance, color: A2Z.primaryOf(context), size: 20),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    a.bankName,
                                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5, color: A2Z.inkOf(context)),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: pColor.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: pColor.withValues(alpha: 0.3)),
                            ),
                            child: Text(
                              purposeNames[a.accountPurpose] ?? a.accountPurpose,
                              style: TextStyle(color: pColor, fontSize: 10, fontWeight: FontWeight.w800),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('الدولة: ${a.countryCode} • رقم: ${a.maskedAccountNumber}', style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context))),
                          StatusChip(a.connectionStatus == 'CONNECTED' ? 'متصل' : 'غير متصل', tone: a.connectionStatus == 'CONNECTED' ? 'ok' : 'muted', small: true),
                        ],
                      ),
                      const Divider(height: 18),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('رصيد كشف البنك الرسمي', style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context))),
                              Text(
                                Money.fmt(a.currentBalance, cur: a.currency, withSymbol: true),
                                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: A2Z.inkOf(context), fontFamily: 'monospace'),
                              ),
                            ],
                          ),
                          FilledButton.tonalIcon(
                            onPressed: () => _openUpdateBalanceSheet(context, app, a),
                            icon: const Icon(Icons.edit_note, size: 16),
                            label: const Text('تحديث الكشف', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            }),
          ],
        );
      },
    );
  }

  void _openUpdateBalanceSheet(BuildContext context, AppState app, BankAccount a) {
    final ctrl = TextEditingController(text: Money.fmtInt(a.currentBalance ~/ 100));

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom, left: 20, right: 20, top: 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.account_balance, color: A2Z.primaryOf(context)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'تحديث رصيد كشف البنك — ${a.bankName}',
                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'أدخل الرصيد الفعلي من كشف البنك الرسمي (${a.currency}) — يُستخدم مدخلاً للمطابقة البنكية، ولا يعدل أي قيد دفتري',
              style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context)),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: ctrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: 'رصيد كشف الحساب (${a.currency})',
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 18),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: A2Z.inkOf(context), padding: const EdgeInsets.symmetric(vertical: 14)),
              onPressed: () async {
                final txt = ctrl.text.replaceAll(',', '').trim();
                final val = double.tryParse(txt);
                if (txt.isEmpty || val == null) {
                  // QA: كان الفراغ يُحفظ صفراً بصمت
                  toast(ctx, 'أدخل رصيد كشف الحساب أولاً', error: true);
                  return;
                }
                final minor = (val * 100).round();
                final res = await app.repo.updateBankAccountStatement(a.id, minor);
                if (!ctx.mounted) return;
                Navigator.pop(ctx);
                toast(context, res.message, error: !res.ok);
                app.bump();
              },
              child: const Text('حفظ رصيد الكشف', style: TextStyle(fontWeight: FontWeight.w900)),
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// 3) دفعات التسوية — دورة الحياة الكاملة
// ============================================================
class _SettlementsTab extends StatefulWidget {
  const _SettlementsTab();

  @override
  State<_SettlementsTab> createState() => _SettlementsTabState();
}

class _SettlementsTabState extends State<_SettlementsTab> {
  String _country = 'YE';
  String _currency = 'YER';
  final _feeCtrl = TextEditingController(text: '0');
  bool _building = false;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // بطاقة بناء دفعة تسوية تجار
        Container(
          padding: const EdgeInsets.all(16),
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
                children: [
                  Icon(SectionHead.iconForEmoji('📤'), size: 18, color: A2Z.primaryOf(context)),
                  SizedBox(width: 8),
                  Text('بناء دفعة تسوية تجار', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: A2Z.inkOf(context))),
                ],
              ),
              const SizedBox(height: 4),
              Text('تجميع المستحقات القابلة للتسوية لكل تاجر بربط تفصيلي — لا تلمس الأرصدة حتى مرحلة التنفيذ', style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context))),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _country,
                      decoration: const InputDecoration(labelText: 'الدولة', isDense: true),
                      items: const [
                        DropdownMenuItem(value: 'YE', child: Text('اليمن (YE)')),
                        DropdownMenuItem(value: 'SA', child: Text('السعودية (SA)')),
                        DropdownMenuItem(value: 'AE', child: Text('الإمارات (AE)')),
                      ],
                      onChanged: (v) {
                        if (v == null) return;
                        setState(() {
                          _country = v;
                          _currency = v == 'YE' ? 'YER' : (v == 'SA' ? 'SAR' : 'AED');
                        });
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _currency,
                      decoration: const InputDecoration(labelText: 'العملة', isDense: true),
                      items: const [
                        DropdownMenuItem(value: 'YER', child: Text('YER')),
                        DropdownMenuItem(value: 'SAR', child: Text('SAR')),
                        DropdownMenuItem(value: 'AED', child: Text('AED')),
                        DropdownMenuItem(value: 'USD', child: Text('USD')),
                      ],
                      onChanged: (v) => setState(() => _currency = v ?? 'YER'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              // QA: حقل عمولة البنك كان مفقوداً من الواجهة (_feeCtrl بلا حقل) — يُعرض الآن بتسمية واضحة
              TextField(
                controller: _feeCtrl,
                keyboardType: TextInputType.number,
                textDirection: TextDirection.ltr,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(5)],
                decoration: const InputDecoration(
                  labelText: 'عمولة البنك (نقطة أساس — 100 = 1%)',
                  prefixIcon: Icon(Icons.percent_rounded, size: 20),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: A2Z.inkOf(context), padding: const EdgeInsets.symmetric(vertical: 12)),
                onPressed: _building
                    ? null
                    : () async {
                        setState(() => _building = true);
                        final feeTxt = _feeCtrl.text.trim();
                        final feeBps = int.tryParse(feeTxt);
                        if (feeTxt.isEmpty || feeBps == null || feeBps < 0 || feeBps > 10000) {
                          // QA: قيم سالبة/فارغة كانت تُمرَّر كصفر بصمت
                          toast(context, 'أدخل عمولة البنك كنقطة أساس بين 0 و10000 (100 = 1%)', error: true);
                          return;
                        }
                        final res = await app.repo.buildSettlementBatch(country: _country, currency: _currency, bankFeeBps: feeBps);
                        setState(() => _building = false);
                        if (!context.mounted) return;
                        toast(context, res.message, error: !res.ok);
                        if (res.ok) app.bump();
                      },
                icon: const Icon(Icons.send, size: 16),
                label: Text(_building ? 'جارٍ البناء…' : 'بناء دفعة التسوية', style: const TextStyle(fontWeight: FontWeight.w800)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // سجل دفعات التسوية
    const SectionHead(icon: '', title: 'سجل دفعات التسوية', sub: 'دورة الحياة: انتظار ➔ تقديم ➔ إقرار البنك ➔ تنفيذ نهائي وحرق الرصيد'),
        FutureBuilder<List<SettlementBatch>>(
          future: app.repo.settlementBatches(),
          builder: (context, snap) {
            // QA: «لا توجد» كان يظهر أثناء التحميل أو عند فشل الاستعلام
            if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
              return const Padding(padding: EdgeInsets.symmetric(vertical: 16), child: LoadingView(label: 'جارٍ التحميل…'));
            }
            if (snap.hasError) {
              return ErrorRetryCard(label: 'تعذر تحميل دفعات التسوية', onRetry: () => app.bump());
            }
            final batches = snap.data ?? [];
            if (batches.isEmpty) {
              return Card(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(
                    child: Text('لا توجد دفعات تسوية بعد — ابنِ أول دفعة من مستحقات التجار أعلاه', style: TextStyle(color: A2Z.ink3Of(context), fontSize: 12)),
                  ),
                ),
              );
            }

            return Column(
              children: batches.map((b) => _buildBatchCard(context, app, b)).toList(),
            );
          },
        ),
      ],
    );
  }

  Widget _buildBatchCard(BuildContext context, AppState app, SettlementBatch b) {
    final statusMap = {
      'PENDING': {'text': 'بانتظار التقديم', 'tone': 'muted'},
      'SUBMITTED': {'text': 'مُقدَّم للبنك', 'tone': 'info'},
      'ACKNOWLEDGED': {'text': 'إقرار البنك', 'tone': 'warn'},
      'SETTLED': {'text': 'مُسوّى نهائياً', 'tone': 'ok'},
    };
    final sInfo = statusMap[b.status] ?? {'text': b.status, 'tone': 'muted'};

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(b.batchNumber, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13, fontFamily: 'monospace')),
                StatusChip(sInfo['text']!, tone: sInfo['tone']!, small: true),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('${b.merchantCount} تاجر • إجمالي:', style: TextStyle(fontSize: 11.5, color: A2Z.inkSoftOf(context))),
                Text(
                  Money.fmt(b.grossAmount, cur: b.currencyFrom, withSymbol: true),
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5, color: A2Z.inkOf(context), fontFamily: 'monospace'),
                ),
              ],
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('صافي الصرف لبنوك التجار:', style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context))),
                Text(
                  Money.fmt(b.netAmount, cur: b.currencyFrom, withSymbol: true),
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5, color: A2Z.okOf(context), fontFamily: 'monospace'),
                ),
              ],
            ),
            if (b.batchReference != null) ...[
              const SizedBox(height: 4),
              Text('مرجع البنك: ${b.batchReference}', style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context), fontFamily: 'monospace')),
            ],
            const Divider(height: 16),

            // أزرار دورة الحياة
            Row(
              children: [
                if (b.status == 'PENDING')
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: A2Z.primaryOf(context)),
                      onPressed: () async {
                        final res = await app.repo.submitSettlementBatch(b.id);
                        if (!context.mounted) return;
                        toast(context, res.message, error: !res.ok);
                        app.bump();
                      },
                      icon: const Icon(Icons.send, size: 16),
                      label: const Text('تقديم للبنك'),
                    ),
                  ),
                if (b.status == 'SUBMITTED')
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: A2Z.warnOf(context)),
                      onPressed: () async {
                        final ref = 'ACK-${DateTime.now().millisecondsSinceEpoch.toRadixString(36).toUpperCase()}';
                        final res = await app.repo.acknowledgeSettlementBatch(b.id, ref);
                        if (!context.mounted) return;
                        toast(context, res.message, error: !res.ok);
                        app.bump();
                      },
                      icon: const Icon(Icons.check, size: 16),
                      label: const Text('تسجيل إقرار البنك'),
                    ),
                  ),
                if (b.status == 'ACKNOWLEDGED')
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: A2Z.okOf(context)),
                      onPressed: () async {
                        final ok = await confirmMoney(
                          context,
                          title: 'تنفيذ التسوية المحاسبية',
                          amountLine: 'حرق الرصيد الرقمي وصرف ${Money.fmt(b.netAmount, cur: b.currencyFrom, withSymbol: true)} لبنوك التجار',
                          confirmLabel: 'تنفيذ التسوية الآن',
                        );
                        if (!ok || !context.mounted) return;
                        final res = await app.repo.executeSettlementBatch(b.id, app.me!.id);
                        if (!context.mounted) return;
                        toast(context, res.message, error: !res.ok);
                        app.bump();
                      },
                      icon: const Icon(Icons.flash_on, size: 16),
           label: const Text('تنفيذ التسوية وحرق الرصيد '),
                    ),
                  ),
                if (b.status == 'SETTLED')
                  Expanded(
                    child: Center(
                      child: Text('تمت التسوية بنجاح واستقرت القيود بالدفتر', style: TextStyle(color: A2Z.okOf(context), fontSize: 11, fontWeight: FontWeight.w800)),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// 4) المطابقة البنكية (رصيد الدفتر 1101 مقابل كشف البنك)
// ============================================================
class _ReconciliationTab extends StatefulWidget {
  const _ReconciliationTab();

  @override
  State<_ReconciliationTab> createState() => _ReconciliationTabState();
}

class _ReconciliationTabState extends State<_ReconciliationTab> {
  int? _selectedAccountId;
  bool _running = false;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // تشغيل مطابقة بنكية
        Container(
          padding: const EdgeInsets.all(16),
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
                children: [
                  Icon(SectionHead.iconForEmoji('🔍'), size: 18, color: A2Z.primaryOf(context)),
                  SizedBox(width: 8),
                  Text('تشغيل مطابقة بنكية', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: A2Z.inkOf(context))),
                ],
              ),
              const SizedBox(height: 4),
              Text('رصيد الدفتر (1101) مقابل كشف البنك — كل فرق يولّد بنداً مصنفاً بمسؤول وسبب وحالة معالجة', style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context))),
              const SizedBox(height: 12),
              FutureBuilder<List<BankAccount>>(
                future: app.repo.bankAccounts(),
                builder: (context, snap) {
                  final accounts = snap.data ?? [];
                  if (accounts.isEmpty) return const SizedBox.shrink();
                  _selectedAccountId ??= accounts.first.id;

                  return DropdownButtonFormField<int>(
                    initialValue: _selectedAccountId,
                    decoration: const InputDecoration(labelText: 'الحساب البنكي المراد مطابقته', isDense: true),
                    // v16.4.7 إصلاح: النص المحدد كان يفيض خارج حدود الحقل (كان يظهر
                    // «سلامي» خارج الإطار) — selectedItemBuilder يقيّد العرض مع حذف
                    // بحدود الحقل، وقائمة القائمة تعرض الاسم الكامل مع حذف أيضاً
                    selectedItemBuilder: (context) => accounts
                        .map((a) => Text(
                              '${a.bankName} (${a.currency})',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w800),
                            ))
                        .toList(),
                    items: accounts.map((a) {
                      return DropdownMenuItem<int>(
                        value: a.id,
                        child: Text(
                          '${a.bankName} (${a.currency}) — ${a.accountPurpose}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                    }).toList(),
                    onChanged: (v) => setState(() => _selectedAccountId = v),
                  );
                },
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: A2Z.inkOf(context), padding: const EdgeInsets.symmetric(vertical: 12)),
                onPressed: _running
                    ? null
                    : () async {
                        if (_selectedAccountId == null) return;
                        setState(() => _running = true);
                        final res = await app.repo.runReconciliation(_selectedAccountId!, app.me!.id);
                        setState(() => _running = false);
                        if (!context.mounted) return;
                        toast(context, res.message, error: !res.ok);
                        app.bump();
                      },
                icon: const Icon(Icons.manage_search, size: 18),
                label: Text(_running ? 'جارٍ الفحص والمطابقة…' : 'تشغيل المطابقة البنكية الآن', style: const TextStyle(fontWeight: FontWeight.w800)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // سجل التشغيلات السابقة
    const SectionHead(icon: '', title: 'سجل تشغيلات المطابقة', sub: 'لا تصفير لفروقات بلا مستند وموافقة وسجل تدقيق'),
        FutureBuilder<List<ReconciliationRun>>(
          future: app.repo.reconciliationRuns(),
          builder: (context, snap) {
            // QA: «لا توجد» كان يظهر أثناء التحميل أو عند فشل الاستعلام
            if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
              return const Padding(padding: EdgeInsets.symmetric(vertical: 16), child: LoadingView(label: 'جارٍ التحميل…'));
            }
            if (snap.hasError) {
              return ErrorRetryCard(label: 'تعذر تحميل تشغيلات المطابقة', onRetry: () => app.bump());
            }
            final runs = snap.data ?? [];
            if (runs.isEmpty) {
              return Card(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(
                    child: Text('لا توجد تشغيلات سابقة — شغّل أول مطابقة أعلاه', style: TextStyle(color: A2Z.ink3Of(context), fontSize: 12)),
                  ),
                ),
              );
            }

            return Column(
              children: runs.map((r) => _buildRunCard(context, app, r)).toList(),
            );
          },
        ),
      ],
    );
  }

  Widget _buildRunCard(BuildContext context, AppState app, ReconciliationRun r) {
    final isMatched = r.differenceAmount == 0;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(r.runNumber, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13, fontFamily: 'monospace')),
                StatusChip(isMatched ? 'مكتملة ومطابقة' : 'تتطلب مراجعة', tone: isMatched ? 'ok' : 'warn', small: true),
              ],
            ),
            const SizedBox(height: 6),
            Text('${r.bankName} • فترة حتى ${r.periodEnd}', style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context))),
            const SizedBox(height: 10),

            // شبكة الإحصائيات الأربعة
            Row(
              children: [
                _miniStatTile('رصيد الدفتر (1101)', Money.fmt(r.systemBalance, cur: r.currency, withSymbol: true), A2Z.primaryOf(context)),
                const SizedBox(width: 8),
                _miniStatTile('رصيد كشف البنك', Money.fmt(r.bankBalance, cur: r.currency, withSymbol: true), A2Z.inkOf(context)),
              ],
            ),
            if (!isMatched) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: A2Z.badSoftOf(context), borderRadius: BorderRadius.circular(10), border: Border.all(color: A2Z.destructiveOf(context).withValues(alpha: 0.35))),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('فرق المطابقة المرصود:', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 11.5, color: A2Z.destructiveOf(context))),
                    Text(
                      Money.fmt(r.differenceAmount.abs(), cur: r.currency, withSymbol: true),
                      style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.destructiveOf(context), fontFamily: 'monospace'),
                    ),
                  ],
                ),
              ),
              if (r.reviewNote == null) ...[
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () => _openReviewDialog(context, app, r),
                  icon: const Icon(Icons.rate_review, size: 16),
                  label: const Text('إقرار ومراجعة الفرق بمبرر'),
                ),
              ] else ...[
                const SizedBox(height: 8),
                Text('مبرر المراجعة: ${r.reviewNote} (${r.reviewedBy})', style: TextStyle(fontSize: 10.5, color: A2Z.okOf(context), fontWeight: FontWeight.w700)),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _miniStatTile(String label, String val, Color c) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(color: A2Z.softBgOf(context), borderRadius: BorderRadius.circular(10), border: Border.all(color: A2Z.lineOf(context))),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: TextStyle(fontSize: 10, color: A2Z.inkSoftOf(context))),
            const SizedBox(height: 2),
            Text(val, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: c, fontFamily: 'monospace')),
          ],
        ),
      ),
    );
  }

  void _openReviewDialog(BuildContext context, AppState app, ReconciliationRun r) {
    final noteCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('مراجعة فرق المطابقة'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('الفرق المرصود: ${Money.fmt(r.differenceAmount.abs(), cur: r.currency, withSymbol: true)}'),
            const SizedBox(height: 10),
            TextField(
              controller: noteCtrl,
              decoration: const InputDecoration(labelText: 'سبب ومبرر الفرق (رسوم بنكية/عمليات معلقة)', border: OutlineInputBorder()),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () async {
              if (noteCtrl.text.trim().isEmpty) return;
              final res = await app.repo.submitReconciliationReview(r.id, noteCtrl.text.trim(), app.me!.id);
              if (!ctx.mounted) return;
              Navigator.pop(ctx);
              toast(context, res.message, error: !res.ok);
              app.bump();
            },
            child: const Text('حفظ واعتماد'),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// 5) سحب أرباح المتاجر وغرفة المقاصة ACH
// ============================================================
class _PayoutsAndClearingTab extends StatelessWidget {
  const _PayoutsAndClearingTab();

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // ============ غرفة المقاصة الآلية ACH ============
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF0D47A1), Color(0xFF1976D2)],
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
            ),
            borderRadius: BorderRadius.circular(16),
            boxShadow: A2Z.shadowCardOf(context),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(SectionHead.iconForEmoji('⚡'), size: 26, color: A2Z.primaryOf(context)),
                  SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('غرفة المقاصة الآلية اليومية (ACH Netting)', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 14)),
                        Text('تسوية وتصفية مبيعات اليوم لجميع المتاجر وحسابات الضمانات', style: TextStyle(color: Colors.white70, fontSize: 11)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: A2Z.warnOf(context),
                  foregroundColor: Theme.of(context).colorScheme.onPrimary,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                onPressed: () async {
                  final ok = await confirmMoney(
                    context,
                    title: 'تشغيل دورة المقاصة الآلية',
                    amountLine: 'تصفية وتسوية مبيعات اليوم لجميع المتاجر النشطة',
                    confirmLabel: 'بدء دورة المقاصة الآن',
                  );
                  if (!ok || !context.mounted) return;
                  final r = await app.orders.runAutomatedClearing(adminId: app.me!.id);
                  if (!context.mounted) return;
                  toast(context, r.message, error: !r.ok);
                  if (r.ok) app.bump();
                },
                icon: const Icon(Icons.flash_on),
        label: const Text('تشغيل دورة المقاصة ACH الآن ', style: TextStyle(fontWeight: FontWeight.w900)),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Colors.white70),
                  padding: const EdgeInsets.symmetric(vertical: 11),
                ),
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const AdminFxClearingView()),
                  );
                },
                icon: const Icon(Icons.currency_exchange_rounded, size: 18),
        label: const Text('فتح مركز المقاصة الشامل وشهادة النزاهة ', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),

        // ============ طلبات سحب أرباح المتاجر للحسابات البنكية ============
        const SectionHead(icon: '🏦', title: 'طلبات سحب الأرباح البنكية للمتاجر', sub: 'صرف الأرباح لحسابات الآيبان والتسوية مع بنك الأمانة'),
        FutureBuilder<List<StorePayoutRequest>>(
          future: app.repo.storePayoutRequests(status: 'PENDING'),
          builder: (ctx, snap) {
            // QA: «لا توجد» كان يظهر أثناء التحميل أو عند فشل الاستعلام
            if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
              return const Padding(padding: EdgeInsets.symmetric(vertical: 16), child: LoadingView(label: 'جارٍ التحميل…'));
            }
            if (snap.hasError) {
              return ErrorRetryCard(label: 'تعذر تحميل طلبات سحب الأرباح', onRetry: () => app.bump());
            }
            final list = snap.data ?? [];
            if (list.isEmpty) {
              return Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Icon(Icons.check_circle_outline, color: A2Z.okOf(context), size: 20),
                      SizedBox(width: 10),
                      Text('لا توجد طلبات سحب أرباح معلقة حالياً — الحسابات مستقرة', style: TextStyle(fontSize: 12, color: A2Z.inkSoftOf(context))),
                    ],
                  ),
                ),
              );
            }
            return Column(
              children: list.map((req) => Card(
                margin: const EdgeInsets.only(bottom: 10),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(color: A2Z.infoSoftOf(context), borderRadius: BorderRadius.circular(10)),
                            child: Icon(Icons.account_balance, color: A2Z.primaryOf(context), size: 20),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('${req.bankName} • IBAN: ${req.accountIban}', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: A2Z.inkOf(context))),
                                Text('طلب سحب رقم #${req.id} • ${Dates.ago(req.createdAt)}', style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context))),
                              ],
                            ),
                          ),
                          Text(
                            Money.fmt(req.amount, cur: req.currency, withSymbol: true),
                            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, fontFamily: 'monospace', color: A2Z.primaryOf(context)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(foregroundColor: A2Z.destructiveOf(context)),
                              onPressed: () async {
                                final ok = await confirmMoney(
                                  context,
                                  title: 'رفض طلب السحب #${req.id}',
                                  amountLine: 'هل أنت متأكد من رفض طلب تحويل ${Money.fmt(req.amount, cur: req.currency, withSymbol: true)}؟',
                                  confirmLabel: 'تأكيد الرفض',
                                );
                                if (!ok || !context.mounted) return;
                                final r = await app.orders.adminApproveStorePayout(adminId: app.me!.id, payoutId: req.id, approve: false);
                                if (!context.mounted) return;
                                toast(context, r.message, error: !r.ok);
                                if (r.ok) app.bump();
                              },
                              icon: const Icon(Icons.close, size: 16),
               label: const Text('رفض '),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(backgroundColor: A2Z.okOf(context)),
                              onPressed: () async {
                                final ok = await confirmMoney(
                                  context,
                                  title: 'اعتماد وصرف الأرباح #${req.id}',
                                  amountLine: 'تحويل ${Money.fmt(req.amount, cur: req.currency, withSymbol: true)} إلى ${req.bankName}',
                                  confirmLabel: 'اعتماد وصرف بنكي',
                                );
                                if (!ok || !context.mounted) return;
                                final r = await app.orders.adminApproveStorePayout(adminId: app.me!.id, payoutId: req.id, approve: true);
                                if (!context.mounted) return;
                                toast(context, r.message, error: !r.ok);
                                if (r.ok) app.bump();
                              },
                              icon: const Icon(Icons.check, size: 16),
               label: const Text('اعتماد وصرف '),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              )).toList(),
            );
          },
        ),
      ],
    );
  }
}

