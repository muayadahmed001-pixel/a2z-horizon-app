// ============================================================
// A2Z HORIZON — صفحات العميل: الذهب والفضة • سجل القيود • مكافآتي
// • موافقاتي • حسابي (توثيق/حدود/خروج)
// ============================================================
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/constants.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';
import '../design/a2z_feedback.dart';
import '../common/sheets.dart';
// v16.21 (واجهات العميل): تبويب «قسائم 🎁» في مكافآتي — بطاقات ومسح المطالبة من صفحة القسائم
import 'server_consent_view.dart';
import 'vouchers_page.dart';
import 'customer_account_view.dart';

/// REQ العميل 30/11: بطاقة خزنة المدخرات (الجيب 4) مخفية مؤقتاً من واجهة العميل —
/// الكود والبيانات محفوظة؛ يُعاد إظهارها بجعل القيمة true.
const bool kShowSavingsVault = false;

// ==================== الذهب والفضة (مطابقة 1:1 لـ client-metals.tsx) ====================
class MetalsPage extends StatefulWidget {
  const MetalsPage({super.key});

  @override
  State<MetalsPage> createState() => _MetalsPageState();
}

class _KaratInfo {
  final String id;
  final String label;
  final String sub;
  final double purity;
  final bool isSilver;

  const _KaratInfo({
    required this.id,
    required this.label,
    required this.sub,
    required this.purity,
    required this.isSilver,
  });
}

const _karats = [
  _KaratInfo(
    id: 'SILVER',
    label: 'فضة',
    sub: 'Silver',
    purity: 1.0,
    isSilver: true,
  ),
  _KaratInfo(
    id: 'K12',
    label: 'عيار 12',
    sub: '12K',
    purity: 0.50,
    isSilver: false,
  ),
  _KaratInfo(
    id: 'K18',
    label: 'عيار 18',
    sub: '18K',
    purity: 0.75,
    isSilver: false,
  ),
  _KaratInfo(
    id: 'K24',
    label: 'عيار 24',
    sub: 'نقاء 999',
    purity: 1.0,
    isSilver: false,
  ),
];

class _MetalsPageState extends State<MetalsPage> {
  String _karatId = 'K24';
  String _tradeMode = 'buy'; // 'buy' or 'sell'
  final _amountCtrl = TextEditingController();
  int? _selectedPocketId;
  bool _busy = false;
  bool _showPreview = false;

  @override
  void dispose() {
    _amountCtrl.dispose();
    super.dispose();
  }

  void _showSettlementSheet(BuildContext context, Map<String, dynamic> data) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _SettlementSheet(data: data),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final me = app.me!;

    return Scaffold(
      appBar: AppBar(
        title: const Text('الذهب والفضة (خزنة المدخرات)'),
        actions: [
          IconButton(
            tooltip: 'تحديث',
            icon: const Icon(Icons.refresh),
            onPressed: () => app.bump(),
          ),
        ],
      ),
      body: FutureBuilder<List<dynamic>>(
        future: Future.wait([
          app.fetchPockets(),
          app.repo.metals(me.id),
          app.repo.metalLocks(me.id),
          app.repo.metalEntries(me.id),
          app.eng.settings(),
        ]),
        builder: (context, snap) {
          if (snap.hasError) {
            return ErrorRetryCard(
                label: 'تعذر تحميل الخزنة والأسعار',
                onRetry: () => app.bump(),
              );
          }
          if (snap.connectionState == ConnectionState.waiting &&
              !snap.hasData) {
            return const LoadingView(label: 'جارٍ فتح الخزنة والأسعار…');
          }

          final pockets = snap.data![0] as List<Pocket>;
          final holdings = snap.data![1] as List<MetalHolding>;
          final locks = snap.data![2] as Map<String, DateTime>;
          final history = snap.data![3] as List<JournalEntry>;
          final settings = snap.data![4] as Map<String, String>;

          final goldPrice =
              int.tryParse(settings[SettingsKeys.goldPrice] ?? '') ?? 6200000;
          final silverPrice =
              int.tryParse(settings[SettingsKeys.silverPrice] ?? '') ?? 78000;

          final goldMilli = holdings
              .where((h) => h.metal == MetalType.gold)
              .fold<int>(0, (a, h) => a + h.milliGrams);
          final silverMilli = holdings
              .where((h) => h.metal == MetalType.silver)
              .fold<int>(0, (a, h) => a + h.milliGrams);

          final goldValueYer = (goldPrice * goldMilli / 1000).round();
          final silverValueYer = (silverPrice * silverMilli / 1000).round();
          final totalVaultValueYer = goldValueYer + silverValueYer;

          // الجيوب النقدية المتاحة للدفع والاستلام
          final cashPockets = pockets.where((p) => p.currency != null).toList();
          if (_selectedPocketId == null && cashPockets.isNotEmpty) {
            _selectedPocketId = cashPockets.first.id;
          }
          final activePocket = cashPockets.firstWhere(
            (p) => p.id == _selectedPocketId,
            orElse: () => cashPockets.first,
          );
          final activeCur = activePocket.currency ?? 'YER';

          // تحويل سعر الذهب والفضة لعملة الجيب المختار
          final double fx =
              double.tryParse(settings['fx_$activeCur'] ?? '') ?? 1.0;
          final curGoldPrice = activeCur == 'YER'
              ? goldPrice
              : ((goldPrice / fx) * 100).round();
          final curSilverPrice = activeCur == 'YER'
              ? silverPrice
              : ((silverPrice / fx) * 100).round();

          final currentKarat = _karats.firstWhere((k) => k.id == _karatId);
          final unitPriceInCur = currentKarat.isSilver
              ? curSilverPrice
              : (curGoldPrice * currentKarat.purity).round();

          final amountEntered = Money.parse(_amountCtrl.text);
          final physicalGrams = unitPriceInCur > 0
              ? (amountEntered * 1000 / unitPriceInCur) / 1000.0
              : 0.0;
          final pureGrams = currentKarat.isSilver
              ? physicalGrams
              : physicalGrams * currentKarat.purity;

          return RefreshIndicator(
            onRefresh: () async => app.bump(),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // ============ 1) محدد العيارات بأعلى الشاشة (فضة / 12 / 18 / 24) ============
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: A2Z.surfaceOf(context),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: A2Z.lineOf(context)),
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: _karats.map((k) {
                          final isSel = k.id == _karatId;
                          final price = k.isSilver
                              ? curSilverPrice
                              : (curGoldPrice * k.purity).round();
                          return Expanded(
                            child: GestureDetector(
                              onTap: () => setState(() => _karatId = k.id),
                              child: Container(
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 3,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 10,
                                  horizontal: 4,
                                ),
                                decoration: BoxDecoration(
                                  gradient: isSel ? A2Z.goldGradient : null,
                                  color: isSel ? null : A2Z.softBgOf(context),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: isSel
                                        ? A2Z.gold
                                        : Colors.transparent,
                                    width: 1.5,
                                  ),
                                ),
                                child: Column(
                                  children: [
                                    Text(
                                      k.label,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 12,
                                        color: isSel
                                            ? const Color(0xFF141005)
                                            : (k.isSilver
                                                  ? A2Z.ink3Of(context)
                                                  : A2Z.warnOf(context)),
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      k.sub,
                                      style: TextStyle(
                                        fontSize: 9.5,
                                        color: isSel
                                            ? Colors.black87
                                            : A2Z.inkSoftOf(context),
                                        fontFamily: 'A2Z',
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      Money.fmt(price, withSymbol: false),
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        fontFamily: 'A2Z',
                                        color: isSel
                                            ? Colors.black
                                            : A2Z.inkOf(context),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'سعر الغرام بالعيارات بعملة الجيب ($activeCur) — يتحدث لحظياً مع الخزنة',
                        style: TextStyle(
                          fontSize: 10.5,
                          color: A2Z.ink3Of(context),
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // ============ 2) بطاقة الكنز (خزنة المدخرات — الجيب 4) — مخفية بقرار العميل ============
                if (kShowSavingsVault) ...[
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [
                          A2Z.nightBg,
                          Color(0xFF0D2744),
                          A2Z.gradB,
                        ],
                        begin: Alignment.topRight,
                        end: Alignment.bottomLeft,
                      ),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(
                        color: A2Z.gold.withValues(alpha: 0.5),
                        width: 1.5,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.4),
                          blurRadius: 20,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: const [
                                Icon(
                                  Icons.workspace_premium_rounded,
                                  size: 24,
                                  color: A2Z.gold, // v16.42: ذهب الهوية بدل كهرمان دخيل
                                ),
                                SizedBox(width: 8),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'خزنة المدخرات — الجيب 4',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w600,
                                        fontSize: 15,
                                      ),
                                    ),
                                    Text(
                                      'ذهب وفضة حقيقية — محفوظة بالكامل باسمك',
                                      style: TextStyle(
                                        color: A2Z.gold,
                                        fontSize: 10,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                const Text(
                                  'القيمة الإجمالية (تقديرية)',
                                  style: TextStyle(
                                    color: Color(0xFFB0BEC5),
                                    fontSize: 9.5,
                                  ),
                                ),
                                Text(
                                  Money.fmt(
                                    totalVaultValueYer,
                                    withSymbol: true,
                                    cur: 'YER',
                                  ),
                                  style: const TextStyle(
                                    color: Color(0xFFFFF8E1),
                                    fontWeight: FontWeight.w600,
                                    fontSize: 15,
                                    fontFamily: 'A2Z',
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),

                        // بطاقتي حصيلة الذهب والفضة
                        Row(
                          children: [
                            Expanded(
                              child: Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.08),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: A2Z.gold.withValues(alpha: 0.3),
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        const Icon(
                                          Icons.workspace_premium_rounded,
                                          size: 13,
                                          color: A2Z.gold, // v16.42: ذهب الهوية
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          'الذهب الخالص',
                                          style: TextStyle(
                                            color: A2Z.gold, // v16.42: ذهب الهوية
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '${Grams.fmt(goldMilli)} غرام',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w600,
                                        fontSize: 16,
                                        fontFamily: 'A2Z',
                                      ),
                                    ),
                                    Text(
                                      '≈ ${Money.fmt(goldValueYer, withSymbol: true)}',
                                      style: const TextStyle(
                                        color: A2Z.goldLight, // v16.42: ذهب الهوية الفاتح
                                        fontSize: 10,
                                        fontFamily: 'A2Z',
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.08),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.2),
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        const Icon(
                                          Icons.grade_rounded,
                                          size: 13,
                                          color: Color(0xFFE2E8F0),
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          'الفضة',
                                          style: TextStyle(
                                            color: Color(0xFFE2E8F0),
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '${Grams.fmt(silverMilli)} غرام',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w600,
                                        fontSize: 16,
                                        fontFamily: 'A2Z',
                                      ),
                                    ),
                                    Text(
                                      '≈ ${Money.fmt(silverValueYer, withSymbol: true)}',
                                      style: const TextStyle(
                                        color: Color(0xFFCFD8DC),
                                        fontSize: 10,
                                        fontFamily: 'A2Z',
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),

                        // أقفال البيع التنازلية (Countdown Locks)
                        _CountdownLockTile(
                          label: 'بيع الذهب',
                          lastBuyAt: locks['GOLD'],
                          lockHours: 4,
                        ),
                        const SizedBox(height: 6),
                        _CountdownLockTile(
                          label: 'بيع الفضة',
                          lastBuyAt: locks['SILVER'],
                          lockHours: 4,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ],

                // ============ 3) كرت الشراء / البيع التفاعلي (المبلغ أولاً → تظهر الجرامات) ============
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: A2Z.surfaceOf(context),
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(color: A2Z.lineOf(context)),
                    boxShadow: A2Z.shadowCardOf(context),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // تبديل شراء / بيع
                      SegmentedButton<String>(
                        segments: [
                          ButtonSegment(
                            value: 'buy',
                            icon: const Icon(Icons.add_shopping_cart, size: 18),
                            label: Text(
                              'شراء ${currentKarat.label}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          ButtonSegment(
                            value: 'sell',
                            icon: const Icon(Icons.sell_outlined, size: 18),
                            label: Text(
                              'بيع ${currentKarat.label}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                        selected: {_tradeMode},
                        onSelectionChanged: (s) => setState(() {
                          _tradeMode = s.first;
                          _showPreview = false;
                        }),
                      ),
                      const SizedBox(height: 16),

                      // اختيار الجيب النقدي
                      DropdownButtonFormField<int>(
                        initialValue: _selectedPocketId,
                        decoration: InputDecoration(
                          labelText: _tradeMode == 'buy'
                              ? 'الدفع خصماً من الجيب'
                              : 'إيداع ناتج البيع في الجيب',
                          filled: true,
                          fillColor: A2Z.softBgOf(context),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        items: cashPockets.map((p) {
                          return DropdownMenuItem(
                            value: p.id,
                            child: Text(
                              'جيب ${p.number} — ${p.currency} (رصيدك: ${Money.fmt(p.balance, withSymbol: true, cur: p.currency ?? 'YER')})',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          );
                        }).toList(),
                        onChanged: (id) =>
                            setState(() => _selectedPocketId = id),
                      ),
                      const SizedBox(height: 14),

                      // إدخال المبلغ أولاً (Reverse Input)
                      TextField(
                        controller: _amountCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        // v16.47.2 (تقرير وكلاء الاختبار ٢٠٢٦/١٢/٢٩): الحقل كان
                        // يقبل حروفاً على الويب/الكمبيوتر — لوحة الأرقام وحدها لا
                        // تكفي خارج الجوال. أرقام ونقطة عشرية فقط (كنمط الجيب
                        // وحدود الوكيل)؛ أي إدخال فاسد تبطله حراسة الأزرار أصلاً.
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(RegExp(r'[\d.]')),
                        ],
                        onChanged: (_) => setState(() => _showPreview = false),
                        decoration: InputDecoration(
                          labelText: _tradeMode == 'buy'
                              ? 'المبلغ الذي تريد دفعه'
                              : 'المبلغ الذي تريد استلامه',
                          hintText: '0.00',
                          helperText:
                              'أدخل المبلغ وستُحسب الجرامات آلياً حسب سعر اللحظة',
                          suffixText: activeCur,
                          suffixStyle: const TextStyle(
                            fontWeight: FontWeight.w600,
                            color: A2Z.primary,
                          ),
                          filled: true,
                          fillColor: A2Z.softBgOf(context),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),

                      // مبالغ سريعة بنقرة واحدة
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children:
                            (activeCur == 'YER'
                                    ? [10000, 50000, 100000, 500000]
                                    : [20, 50, 100, 500])
                                .map((amt) {
                                  final label = Money.fmt(
                                    amt,
                                    withSymbol: true,
                                    cur: activeCur,
                                  );
                                  return Material(
                                    color: A2Z.softBgOf(context),
                                    borderRadius: BorderRadius.circular(24),
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(24),
                                      onTap: () => setState(() {
                                        _amountCtrl.text = (amt / 100)
                                            .toStringAsFixed(0);
                                        _showPreview = false;
                                      }),
                                      child: Container(
                                        height: 48,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                        ),
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                          borderRadius: BorderRadius.circular(
                                            24,
                                          ),
                                          border: Border.all(
                                            color: A2Z.lineOf(context),
                                          ),
                                        ),
                                        child: Text(
                                          label,
                                          style: const TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                })
                                .toList(),
                      ),
                      const SizedBox(height: 14),

                      // نتيجة الحساب التفاعلي للجرامات
                      if (amountEntered > 0 && unitPriceInCur > 0)
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: A2Z.infoSoftOf(context),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: A2Z
                                  .infoOf(context)
                                  .withValues(alpha: 0.45),
                            ),
                          ),
                          child: Column(
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    _tradeMode == 'buy'
                                        ? 'ستحصل على (${currentKarat.label}):'
                                        : 'ستبيع من (${currentKarat.label}):',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: A2Z.brandTextOf(context),
                                    ),
                                  ),
                                  Text(
                                    '${physicalGrams.toStringAsFixed(3)} غرام',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                      color: A2Z.brandTextOf(context),
                                      fontFamily: 'A2Z',
                                    ),
                                  ),
                                ],
                              ),
                              const Divider(height: 14),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Flexible(
                                    child: Text(
                                      'ما يعادله خالصاً في الخزنة (24K):',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: A2Z.ink3Of(context),
                                      ),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  Text(
                                    '${pureGrams.toStringAsFixed(4)} غرام',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      fontFamily: 'A2Z',
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Flexible(
                                    child: Text(
                                      'سعر غرام ${currentKarat.label} الآن:',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: A2Z.ink3Of(context),
                                      ),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  Text(
                                    '${Money.fmt(unitPriceInCur, withSymbol: true, cur: activeCur)}/غرام',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      fontFamily: 'A2Z',
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      const SizedBox(height: 16),

                      // معاينة القيد المالي
                      if (_showPreview)
                        Container(
                          margin: const EdgeInsets.only(bottom: 14),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: A2Z.softBgOf(context),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: A2Z.lineOf(context)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'معاينة القيد المزدوج قبل التأكيد:',
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 11.5,
                                ),
                              ),
                              const SizedBox(height: 6),
                              _ledgerLine(
                                acct: _tradeMode == 'buy'
                                    ? 'مدين: 2101 أمانات عملاء (جيب $activeCur)'
                                    : 'مدين: 2104 أمانات معادن',
                                amt: Money.fmt(
                                  amountEntered,
                                  withSymbol: true,
                                  cur: activeCur,
                                ),
                                isDebit: true,
                              ),
                              _ledgerLine(
                                acct: _tradeMode == 'buy'
                                    ? 'دائن: 2104 أمانات معادن (${currentKarat.label})'
                                    : 'دائن: 2101 أمانات عملاء (جيب $activeCur)',
                                amt: Money.fmt(
                                  amountEntered,
                                  withSymbol: true,
                                  cur: activeCur,
                                ),
                                isDebit: false,
                              ),
                            ],
                          ),
                        ),

                      // أزرار المعاينة والتأكيد
                      Row(
                        children: [
                          if (!_showPreview)
                            Expanded(
                              child: OutlinedButton(
                                onPressed: amountEntered <= 0
                                    ? null
                                    : () => setState(() => _showPreview = true),
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 12,
                                  ),
                                ),
                                child: const Text(
                                  'معاينة القيد →',
                                  style: TextStyle(fontWeight: FontWeight.w600),
                                ),
                              ),
                            ),
                          if (_showPreview) ...[
                            OutlinedButton(
                              onPressed: () =>
                                  setState(() => _showPreview = false),
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 12,
                                  horizontal: 16,
                                ),
                              ),
                              child: const Text('رجوع'),
                            ),
                            const SizedBox(width: 8),
                          ],
                          Expanded(
                            child: FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: _tradeMode == 'buy'
                                    ? A2Z.primaryOf(context)
                                    : A2Z.warnOf(context),
                                foregroundColor: Theme.of(
                                  context,
                                ).colorScheme.onPrimary,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 12,
                                ),
                              ),
                              onPressed: (amountEntered <= 0 || _busy)
                                  ? null
                                  : () async {
                                      setState(() => _busy = true);
                                      final milliGrams = (pureGrams * 1000)
                                          .round();
                                      final purityMilli =
                                          (currentKarat.purity * 1000).round();
                                      final metalType = currentKarat.isSilver
                                          ? MetalType.silver
                                          : MetalType.gold;

                                      final r = _tradeMode == 'buy'
                                          ? await app.eng.metalBuy(
                                              userId: me.id,
                                              metal: metalType,
                                              milliGrams: milliGrams,
                                              pocketId: _selectedPocketId,
                                              karatPurityMilli: purityMilli,
                                            )
                                          : await app.eng.metalSell(
                                              userId: me.id,
                                              metal: metalType,
                                              milliGrams: milliGrams,
                                              pocketId: _selectedPocketId,
                                              karatPurityMilli: purityMilli,
                                            );

                                      if (!context.mounted) return;
                                      setState(() => _busy = false);

                                      if (r.ok) {
                                        _amountCtrl.clear();
                                        _showPreview = false;
                                        app.bump();

                                        if (_tradeMode == 'buy') {
                                          _showSettlementSheet(context, {
                                            'entryCode':
                                                r.data['entryCode'] ??
                                                'JE-SETTLE',
                                            'karatLabel': currentKarat.label,
                                            'grams': physicalGrams
                                                .toStringAsFixed(3),
                                            'pureGrams': pureGrams
                                                .toStringAsFixed(4),
                                            'amount': Money.fmt(
                                              amountEntered,
                                              withSymbol: true,
                                              cur: activeCur,
                                            ),
                                          });
                                        } else {
                                          toast(context, r.message);
                                        }
                                      } else {
                                        toast(context, r.message, error: true);
                                      }
                                    },
                              child: _busy
                                  ? SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Theme.of(
                                          context,
                                        ).colorScheme.onPrimary,
                                      ),
                                    )
                                  : Text(
                                      _tradeMode == 'buy'
                                          ? 'تأكيد الشراء الفوري'
                                          : 'تأكيد البيع وحصاد المبلغ',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 14,
                                      ),
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),

                // ============ 4) سجل عمليات الذهب والفضة في نفس الشاشة (كما في Next.js) ============
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: A2Z.surfaceOf(context),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: A2Z.lineOf(context)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SectionHead(
                        icon: '📋',
                        title: 'سجل عمليات الذهب والفضة',
                        sub: 'عرض مباشر لجميع حركات البيع والشراء السابقة',
                      ),
                      if (history.isEmpty)
                        Padding(
                          padding: EdgeInsets.symmetric(vertical: 24),
                          child: Center(
                            child: Text(
                              'لا توجد عمليات بعد — ابدأ أول شراء لك من الأعلى',
                              style: TextStyle(
                                color: A2Z.ink3Of(context),
                                fontSize: 12,
                              ),
                            ),
                          ),
                        )
                      else
                        ...history.map((e) {
                          final isBuy = e.opType == Ops.metalBuy;
                          return Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: A2Z.softBgOf(context),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: A2Z.lineOf(context)),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 32,
                                  height: 32,
                                  decoration: BoxDecoration(
                                    color: isBuy
                                        ? A2Z.okSoftOf(context)
                                        : A2Z.warnSoftOf(context),
                                    shape: BoxShape.circle,
                                  ),
                                  alignment: Alignment.center,
                                  child: Icon(
                                    isBuy
                                        ? Icons.arrow_downward_rounded
                                        : Icons.arrow_upward_rounded,
                                    size: 14,
                                    color: isBuy
                                        ? A2Z.okOf(context)
                                        : A2Z.warnOf(context),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        isBuy ? 'شراء معدن' : 'بيع معدن',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 12.5,
                                        ),
                                      ),
                                      Text(
                                        '${e.code} • ${Dates.ago(e.createdAt)}',
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          color: A2Z.inkSoftOf(context),
                                          fontFamily: 'A2Z',
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Text(
                                  '${isBuy ? "-" : "+"}${Money.fmt(e.amount, withSymbol: true, cur: e.currency)}',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 12.5,
                                    color: isBuy
                                        ? A2Z.destructiveOf(context)
                                        : A2Z.okOf(context),
                                    fontFamily: 'A2Z',
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // ============ 5) لافتة القواعد والأمان ============
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: A2Z.primaryOf(context).withValues(alpha: 0.07),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: A2Z.primaryOf(context).withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.lock_rounded,
                        size: 16,
                        color: A2Z.brandTextOf(context),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'قواعد تحفظ أموالك: الذهب والفضة محفوظان بالكامل في خزنة آمنة باسمك. البيع متاح بعد 4 ساعات من الشراء (حماية من المضاربة اللحظية). التخزين بالغرام الخالص بكسور عشرية، والعرض بعملة العرض التي تختارها.',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: A2Z.brandTextOf(context),
                            height: 1.6,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _ledgerLine({
    required String acct,
    required String amt,
    required bool isDebit,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(acct, style: TextStyle(fontSize: 11, color: A2Z.inkOf(context))),
          Text(
            amt,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 11,
              fontFamily: 'A2Z',
              color: isDebit ? A2Z.destructiveOf(context) : A2Z.okOf(context),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// ويدجت قفل البيع التنازلي — CountdownLockTile
// ============================================================
class _CountdownLockTile extends StatefulWidget {
  final String label;
  final DateTime? lastBuyAt;
  final int lockHours;

  const _CountdownLockTile({
    required this.label,
    required this.lastBuyAt,
    this.lockHours = 4,
  });

  @override
  State<_CountdownLockTile> createState() => _CountdownLockTileState();
}

class _CountdownLockTileState extends State<_CountdownLockTile> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final last = widget.lastBuyAt;
    if (last == null) {
      return _row(widget.label, 'متاح للبيع الآن', true);
    }

    final unlockAt = last.add(Duration(hours: widget.lockHours));
    final remaining = unlockAt.difference(DateTime.now());

    if (remaining.isNegative) {
      return _row(widget.label, 'متاح للبيع الآن', true);
    }

    final h = remaining.inHours.toString().padLeft(2, '0');
    final m = (remaining.inMinutes % 60).toString().padLeft(2, '0');
    final s = (remaining.inSeconds % 60).toString().padLeft(2, '0');

    return _row(widget.label, 'قفل البيع مفتوح بعد $h:$m:$s', false);
  }

  Widget _row(String label, String status, bool isUnlocked) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          '$label:',
          style: const TextStyle(color: Color(0xFFB0BEC5), fontSize: 10.5),
        ),
        Text(
          status,
          style: TextStyle(
            color: isUnlocked
                ? A2Z.okOf(context)
                : A2Z.warnOf(context), // v16.42: دلالياً متكيفان بدل الدخيلين 81C784/FFB74D
            fontWeight: FontWeight.w600,
            fontSize: 10.5,
          ),
        ),
      ],
    );
  }
}

// ============================================================
// شاشة التسوية الفورية — SettlementSheet (خزنة التاجر → خزنة المنصة)
// ============================================================
class _SettlementSheet extends StatelessWidget {
  final Map<String, dynamic> data;

  const _SettlementSheet({required this.data});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFF14141D),
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 44,
              height: 5,
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Center(
            child: Container(
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: A2Z.gold.withValues(alpha: 0.18),
                border: Border.all(color: A2Z.gold, width: 2),
              ),
              alignment: Alignment.center,
              child: const Icon(Icons.hourglass_top_rounded, size: 32, color: A2Z.gold),
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'قيد التسوية — Under Settlement',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: A2Z.gold, // v16.42: ذهب الهوية بدل كهرمان E8C74A
              fontWeight: FontWeight.w600,
              fontSize: 17,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'اكتمل الشراء بنجاح — جارٍ تسوية المعدن',
            textAlign: TextAlign.center,
            style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11.5),
          ),
          const SizedBox(height: 18),

          // خط سير التسوية (خزنة التاجر ← خزنة المنصة)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                Column(
                  children: const [
                    Icon(
                      Icons.storefront_rounded,
                      size: 26,
                      color: Color(0xFFCFD8DC),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'خزنة التاجر',
                      style: TextStyle(
                        color: Color(0xFFCFD8DC),
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                Column(
                  children: const [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.monetization_on_rounded,
                          size: 14,
                          color: A2Z.gold,
                        ),
                        Icon(
                          Icons.arrow_back_rounded,
                          size: 12,
                          color: A2Z.gold,
                        ),
                        Icon(
                          Icons.arrow_back_rounded,
                          size: 12,
                          color: A2Z.gold,
                        ),
                        Icon(
                          Icons.arrow_back_rounded,
                          size: 12,
                          color: A2Z.gold,
                        ),
                      ],
                    ),
                    SizedBox(height: 4),
                    Text(
                      'تحويل فوري',
                      style: TextStyle(
                        color: A2Z.ok, // v16.42: أخضر الهوية بدل دخيل 81C784
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                Column(
                  children: const [
                    Icon(
                      Icons.account_balance_rounded,
                      size: 26,
                      color: Color(0xFFCFD8DC),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'خزنة المنصة',
                      style: TextStyle(
                        color: A2Z.ok, // v16.42: أخضر الهوية بدل دخيل 81C784
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // تفاصيل العملية
          _detailRow('رقم القيد:', data['entryCode'] ?? ''),
          _detailRow('العيار المشترى:', data['karatLabel'] ?? ''),
          _detailRow('الوزن المادي:', '${data['grams']} غرام'),
          _detailRow('الوزن الخالص:', '${data['pureGrams']} غرام'),
          _detailRow('المبلغ المدفوع:', data['amount'] ?? ''),
          const SizedBox(height: 14),

          const Text(
            'يتم تحويل المعدن من خزنة التاجر إلى خزنة المنصة المقابلة، ويظهر في محفظتك فور اكتمال التسوية. البيع متاح بعد 4 ساعات.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Color(0xFF94A3B8),
              fontSize: 10.5,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 18),

          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: A2Z.gradA,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            onPressed: () => Navigator.pop(context),
            child: const Text(
              'تم — عودة إلى الخزنة',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
            ),
          ),
        ],
      ),
    );
  }

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11.5),
          ),
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w600,
              fontSize: 12,
              fontFamily: 'A2Z',
            ),
          ),
        ],
      ),
    );
  }
}

// ==================== سجل القيود ====================
class LedgerPage extends StatelessWidget {
  const LedgerPage({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('سجل القيود')),
      body: FutureBuilder<List<JournalEntry>>(
        future: app.repo.entries(actorId: app.me!.id, limit: 150),
        builder: (context, snap) {
          if (snap.hasError) {
            return ErrorRetryCard(
                label: 'تعذر تحميل سجل القيود',
                onRetry: () => app.bump(),
              );
          }
          if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
            // v16.46.3: هيكل قائمة بدل الدوار — سجل القيود صفوف معروفة الشكل
            return const Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 24),
              child: A2ZSkeletonList(count: 5),
            );
          }
          final entries = snap.data ?? [];
          if (entries.isEmpty) {
            return const EmptyState(
                icon: '📒',
                title: 'لا قيود بعد',
                sub: 'كل عملية مالية تصدر قيداً موثقاً برقم JE',
              );
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const SectionHead(
                icon: '📒',
                title: 'دفترك المالي الكامل',
                sub: 'كل قيد موثق برقم فريد وأطراف مدين/دائن',
              ),
              ...entries.map(
                (e) => TxRow(
                  icon: _opEmoji(e.opType),
                  title: '${Ops.labels[e.opType] ?? e.opType} • ${e.code}',
                  sub: e.note,
                  amount: _signed(e),
                  trailing: Dates.ago(e.createdAt),
                  onTap: () => _showEntry(context, e),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  int _signed(JournalEntry e) {
    // اتجاه العرض: إيداع/استرداد/مبيعات داخلة موجبة؛ الباقي سالبة
    const positiveOps = [
      Ops.deposit,
      Ops.refund,
      Ops.metalSell,
      Ops.redeemReward,
      Ops.familyWithdraw,
    ];
    return positiveOps.contains(e.opType) ? e.amount : -e.amount;
  }

  String _opEmoji(String op) {
    return switch (op) {
      Ops.deposit => '⬇️',
      Ops.withdraw => '🏧',
      Ops.transfer => '⇄',
      Ops.gift => '🎁',
      Ops.purchase => '🛍️',
      Ops.metalBuy => '🥇',
      Ops.metalSell => '💰',
      Ops.exchange => '💱',
      Ops.billPayment => '🧾',
      Ops.refund => '↩️',
      Ops.familyFund => '👨‍👩‍👧',
      Ops.familyWithdraw => '👨‍👩‍👧',
      Ops.redeemReward => '🎁',
      Ops.cashierSale => '🧾',
      _ => '📘',
    };
  }

  void _showEntry(BuildContext context, JournalEntry e) {
    final app = context.read<AppState>();
    // v15.4.2: عقد الورقة الموحد — سطور القيد تُمرر ولا تُقص
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => FutureBuilder<List<JournalLine>>(
        future: app.repo.lines(e.id),
        builder: (ctx, snap) {
          final lines = snap.data ?? [];
          return A2ZSheetBody(
            scrollPaddingHorizontal: 20,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'قيد ${e.code}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 16,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 6),
                Text(
                  e.note,
                  style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context)),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                if (snap.connectionState == ConnectionState.waiting &&
                    !snap.hasData)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (snap.hasError)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 18),
                    child: Text(
                      'تعذر تحميل تفاصيل أطراف القيد. أغلق النافذة وحاول فتحها مجدداً.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        color: A2Z.destructiveOf(context),
                      ),
                    ),
                  )
                else if (lines.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 18),
                    child: Text(
                      'لا توجد سطور تفصيلية لهذا القيد.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        color: A2Z.ink3Of(context),
                      ),
                    ),
                  )
                else
                  ...lines.map(
                    (l) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(
                        children: [
                          Icon(
                            l.side == 'DEBIT'
                                ? Icons.arrow_circle_up
                                : Icons.arrow_circle_down,
                            size: 16,
                            color: l.side == 'DEBIT'
                                ? A2Z.destructiveOf(context)
                                : A2Z.okOf(context),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              '${Acct.names[l.accountCode] ?? l.accountCode} (${l.accountCode})',
                              style: const TextStyle(fontSize: 12.5),
                            ),
                          ),
                          Text(
                            '${l.side == 'DEBIT' ? 'مدين' : 'دائن'} ${Money.fmt(l.amount, withSymbol: true, cur: l.currency)}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: l.side == 'DEBIT'
                                  ? A2Z.destructiveOf(context)
                                  : A2Z.okOf(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (snap.hasData && !snap.hasError && lines.isNotEmpty) ...[
                  const Divider(height: 20),
                  KV(
                    'توازن الحسابات',
                    'مدين = دائن ✓',
                    vColor: A2Z.okOf(context),
                    bold: true,
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

// ==================== مكافآتي ====================
// v16.21 (واجهات العميل): تبويبان — «قسائم 🎁» (قسائمي من app.fin.myVouchers
// + زر «مسح قسيمة» للمطالبة برمز QR) و«نقاط ⭐» (الرصيد + باقات الإحالة
// + السجل). قاعدة العميل: النقاط لا تُستبدل نقداً أبداً — تُجمع من
// المشتريات (كاش باك 1%) وتُستخدم داخل المنصة؛ حُذف صف الاستبدال
// النقدي وسعر الصرف «1 نقطة = 0.01 ر.ي» كلياً.
class RewardsPage extends StatefulWidget {
  const RewardsPage({super.key});

  @override
  State<RewardsPage> createState() => _RewardsPageState();
}

class _RewardsPageState extends State<RewardsPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('مكافآتي')),
      body: Column(
        children: [
          Container(
            margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            decoration: BoxDecoration(
              color: cs.surfaceContainerHighest.withValues(alpha: 0.4),
              borderRadius: BorderRadius.circular(14),
            ),
            child: TabBar(
              controller: _tabs,
              dividerColor: Colors.transparent,
              labelStyle: const TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 12.5,
              ),
              tabs: const [
                Tab(text: 'قسائم', height: 48),
                Tab(text: 'نقاط', height: 48),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: [
                _buildVouchersTab(context, app),
                _buildPointsTab(context, app),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ============ تبويب «قسائم 🎁» — قسائمي + أكواد خصم المتاجر + مسح قسيمة ============
  Widget _buildVouchersTab(BuildContext context, AppState app) {
    return FutureBuilder<List<dynamic>>(
      future: Future.wait([
        app.fin.myVouchers(app.me!.id),
        app.repo.allActiveCoupons().catchError((Object _) => <Coupon>[]),
      ]),
      builder: (context, snap) {
        if (snap.hasError) {
          return ErrorRetryCard(
              label: 'تعذر تحميل القسائم',
              onRetry: () => app.bump(),
            );
        }
        if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
          return const LoadingView();
        }
        final me = app.me;
        final items = (snap.data?[0] as List<Voucher>?) ?? [];
        final promoCoupons = (snap.data?[1] as List<Coupon>?) ?? [];
        return RefreshIndicator(
          onRefresh: () async => app.bump(),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              // مسح قسيمة QR (مطالبة) + إرسال قسيمة (ورقة الإرسال في صفحة القسائم)
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      icon: const Icon(Icons.qr_code_scanner_rounded, size: 18),
                      label: const Text(
                        'مسح قسيمة',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                        ),
                      ),
                      onPressed: () => openVoucherClaimScanner(
                        context,
                        onClaimed: () => app.bump(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.send_rounded, size: 18),
                      label: const Text(
                        'إرسال قسيمة',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                        ),
                      ),
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const VouchersPage()),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              // أكواد الخصم والهدايا (نُقلت من السوق إلى المكافآت بناءً على طلب العميل)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.confirmation_number_rounded,
                        size: 18,
                        color: A2Z.primaryOf(context),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'أكواد الخصم والهدايا',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                          color: A2Z.inkOf(context),
                        ),
                      ),
                    ],
                  ),
                  Text(
                    '${promoCoupons.length} متاحة',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: A2Z.ink3Of(context),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (promoCoupons.isEmpty)
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: A2Z.surfaceOf(context),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: A2Z.lineOf(context)),
                  ),
                  child: Text(
                    'لا توجد أكواد خصم متاحة حالياً — تابع العروض الجديدة للحصول على قسائم حصرية',
                    style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context)),
                  ),
                )
              else
                SizedBox(
                  height: 132,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: promoCoupons.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 10),
                    itemBuilder: (ctx, i) {
                      final c = promoCoupons[i];
                      return Container(
                        width: MediaQuery.sizeOf(ctx).width - 32,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              A2Z.warnSoftOf(context),
                              A2Z.surfaceOf(context),
                            ],
                            begin: Alignment.topRight,
                            end: Alignment.bottomLeft,
                          ),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: A2Z.warnOf(context).withValues(alpha: 0.4),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  c.code,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13,
                                    color: A2Z.warnOf(context),
                                    fontFamily: 'monospace',
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: A2Z.destructive,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    'خصم ${c.discountPercent}%',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            Text(
                              c.title.isNotEmpty
                                  ? c.title
                                  : 'خصم خاص عند إتمام الطلب',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: A2Z.inkOf(context),
                              ),
                            ),
                            TextButton.icon(
                              style: TextButton.styleFrom(
                                minimumSize: const Size(0, 48),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                ),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              onPressed: () async {
                                await Clipboard.setData(
                                  ClipboardData(text: c.code),
                                );
                                if (!context.mounted) return;
                                toast(context, 'تم نسخ الكود ${c.code}');
                              },
                              icon: const Icon(Icons.copy_rounded, size: 14),
                              label: Text(
                                'نسخ الكود ←',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: A2Z.warnOf(context),
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              const SizedBox(height: 18),
              Text(
                'قسائمي المالية',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                  color: A2Z.inkOf(context),
                ),
              ),
              const SizedBox(height: 8),
              if (items.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: EmptyState(
                    icon: Icons.redeem_rounded,
                    title: 'لا قسائم مالية بعد',
                    sub:
                        'امسح رمز قسيمة QR لتضيفها لرصيدك — أو اهدِ قسيمة من صفحة القسائم',
                  ),
                )
              else
                for (final v in items)
                  VoucherCard(
                    v: v,
                    isSender: v.senderUserId == me?.id,
                    onChanged: () => app.bump(),
                  ),
            ],
          ),
        );
      },
    );
  }

  // ============ تبويب «نقاط ⭐» — الرصيد + الإحالات + السجل ============
  Widget _buildPointsTab(BuildContext context, AppState app) {
    return FutureBuilder<List<dynamic>>(
      future: Future.wait([
        app.repo.rewardPoints(app.me!.id),
        app.repo.rewardLogs(app.me!.id),
        app.repo.activeReferralPack(app.me!.id),
      ]),
      builder: (context, snap) {
        if (snap.hasError) {
          return ErrorRetryCard(
              label: 'تعذر تحميل بيانات المكافآت',
              onRetry: () => app.bump(),
            );
        }
        if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
          return const LoadingView();
        }
        final points = snap.data![0] as int;
        final logs = snap.data![1] as List<Map<String, Object?>>;
        final activePack = snap.data![2] as ReferralPack?;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // بطاقة رصيد النقاط — بلا سطر سعر الصرف: النقاط ليست نقداً
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: A2Z.brandGradient,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                children: [
                  const Text(
                    'رصيد نقاطك',
                    style: TextStyle(color: Colors.white, fontSize: 12.5),
                  ),
                  Text(
                    Money.fmtInt(points),
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                      fontSize: 34,
                      fontFamily: 'A2Z',
                    ),
                  ),
                  Text(
                    'تُجمع من مشترياتك (كاش باك 1%) وتُستخدم داخل المنصة',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.8),
                      fontSize: 11.5,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // v16.21 (قاعدة العميل): النقاط لا تُستبدل نقداً — قفل بديل صف الاستبدال
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: A2Z.warnOf(context).withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: A2Z.warnOf(context).withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.lock_rounded,
                    color: A2Z.warnOf(context),
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'النقاط لا تُستبدل نقداً — تُجمع من مشترياتك (كاش باك 1%) وتُستخدم داخل المنصة',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        height: 1.6,
                        color: A2Z.warnOf(context),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // باقات الإحالة ومكافأة اكتمال الباقة (Rule 8)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: A2Z.surfaceOf(context),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: A2Z.lineOf(context)),
                boxShadow: A2Z.shadowCardOf(context),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.military_tech_rounded,
                        color: A2Z.warnOf(context),
                        size: 22,
                      ),
                      SizedBox(width: 8),
                      Text(
                        'باقة مكافآت الإحالات',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                          color: A2Z.inkOf(context),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (activePack != null) ...[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'الهدف: ${activePack.targetCount} أصدقاء',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                        Text(
                          'المكافأة: ${Money.fmtInt(activePack.rewardPoints)} نقطة',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: A2Z.primaryOf(context),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: activePack.progress,
                        minHeight: 10,
                        backgroundColor: A2Z.lineOf(context),
                        valueColor: AlwaysStoppedAnimation<Color>(
                          A2Z.okOf(context),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '${activePack.currentCount} من ${activePack.targetCount} مكتمل',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: A2Z.inkSoftOf(context),
                          ),
                        ),
                        Text(
                          '${(activePack.progress * 100).toInt()}%',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: A2Z.okOf(context),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: A2Z.warnSoftOf(context),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        'قاعدة المكافأة: تُمنح النقاط دفعة واحدة حصراً بعد اكتمال انضمام وتأهيل كافة أفراد الباقة.',
                        style: TextStyle(
                          fontSize: 10.5,
                          color: A2Z.warnOf(context),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ] else ...[
                    const Text(
                      'اختر باقة إحالات واكسب نقاط المكافأة عند اكتمال الباقة كاملة:',
                      style: TextStyle(fontSize: 11.5, color: A2Z.ink2),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _buildPackChoice(
                          context,
                          app,
                          target: 5,
                          reward: 500,
                          label: 'باقة البداية (5)',
                        ),
                        _buildPackChoice(
                          context,
                          app,
                          target: 10,
                          reward: 1200,
                          label: 'باقة المحترف (10)',
                        ),
                        _buildPackChoice(
                          context,
                          app,
                          target: 25,
                          reward: 3500,
                          label: 'باقة النخبة (25)',
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 20),
            const SectionHead(icon: '', title: 'سجل النقاط'),
            ...logs.map(
              (l) => TxRow(
                icon: (l['kind'] as String) == 'REDEEM' ? '🎁' : '⭐',
                title: (l['note'] ?? '') as String,
                sub: (l['kind'] as String) == 'REDEEM' ? 'استبدال' : 'كسب نقاط',
                amount: (l['points'] as int?) ?? 0,
                currency: 'PTS',
                trailing: Dates.ago((l['createdAt'] ?? '') as String),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildPackChoice(
    BuildContext context,
    AppState app, {
    required int target,
    required int reward,
    required String label,
  }) {
    return InkWell(
      onTap: () async {
        final r = await app.repo.selectReferralPack(
          userId: app.me!.id,
          targetCount: target,
          rewardPoints: reward,
        );
        if (context.mounted) {
          toast(context, r.message, error: !r.ok);
          if (r.ok) app.bump();
        }
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: A2Z.softBgOf(context),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: A2Z.lineOf(context)),
        ),
        child: Column(
          children: [
            Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11),
            ),
            Text(
              '${Money.fmtInt(reward)} نقطة',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: A2Z.primaryOf(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ==================== موافقاتي (الاسترداد) ====================
// ==================== 12. موافقاتي (الاسترداد الصريح 1:1 مع ConsentsTab) ====================
class ConsentsPage extends StatefulWidget {
  const ConsentsPage({super.key});

  @override
  State<ConsentsPage> createState() => _ConsentsPageState();
}

class _ConsentsPageState extends State<ConsentsPage> {
  int? _resolvingId;
  bool? _resolvingApprove;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final me = app.me!;

    return Scaffold(
      appBar: AppBar(
        title: const Text('موافقاتي المعلقة'),
        actions: [
          IconButton(
            tooltip: 'تحديث',
            icon: const Icon(Icons.refresh),
            onPressed: () => app.bump(),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async => app.bump(),
        child: FutureBuilder<List<RefundConsent>>(
          future: app.repo.consentsForUser(me.id),
          builder: (context, snap) {
            if (snap.hasError) {
              return ErrorRetryCard(
                  label: 'تعذر تحميل الموافقات',
                  onRetry: () => app.bump(),
                );
            }
            if (snap.connectionState == ConnectionState.waiting &&
                !snap.hasData) {
              // v16.46.3: هيكل قائمة بدل الدوار — الموافقات بطاقات معروفة الشكل
              return const Padding(
                padding: EdgeInsets.fromLTRB(16, 16, 16, 24),
                child: A2ZSkeletonList(count: 3),
              );
            }
            final list = snap.data ?? [];
            final pending = list.where((c) => c.status == 'PENDING').toList();

            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const SectionHead(
                  icon: '🔔',
                  title: 'موافقاتي المعلقة',
                  sub:
                      'الاسترداد من محفظتك لا يُنفذ إلا بموافقتك الصريحة — حماية أموالك أولاً',
                ),
                const SizedBox(height: 12),
                // مدخل طلبات التحصيل المتصلة — يظهر فقط عند اتصال الخادم
                if (app.hasServerSession) ...[
                  Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(A2ZRadius.lg),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const ServerConsentView()),
                      ),
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: A2Z.surfaceOf(context),
                          borderRadius: BorderRadius.circular(A2ZRadius.lg),
                          border: Border.all(color: A2Z.lineOf(context)),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: A2Z.softBgOf(context),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(Icons.policy_outlined, size: 19, color: A2Z.primaryOf(context)),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'طلبات التحصيل المتصلة',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w900,
                                      fontSize: 13.5,
                                      color: A2Z.inkOf(context),
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'خصم من محفظتك لصالح التاجر — اعتماده أو رفضه',
                                    style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context)),
                                  ),
                                ],
                              ),
                            ),
                            Icon(Icons.chevron_left_rounded, color: A2Z.ink3Of(context)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
                if (pending.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(28),
                    decoration: BoxDecoration(
                      color: A2Z.surfaceOf(context),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: A2Z.lineOf(context)),
                    ),
                    child: Column(
                      children: [
                        Icon(
                          Icons.fact_check_rounded,
                          size: 44,
                          color: A2Z.okOf(context),
                        ),
                        SizedBox(height: 10),
                        Text(
                          'لا موافقات معلقة',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 16,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'ستظهر هنا طلبات الاسترداد التي تحتاج قرارك الصريح',
                          style: TextStyle(
                            fontSize: 12,
                            color: A2Z.ink3Of(context),
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  ...pending.map((rc) {
                    final isBusy = _resolvingId == rc.id;
                    return FutureBuilder<User>(
                      future: app.repo.user(rc.merchantId),
                      builder: (ctx, snapUser) {
                        final merchant = snapUser.data;
                        final merchantName = merchant?.name ?? 'متجر الأفق';

                        return Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                A2Z.warnSoftOf(context),
                                A2Z.surfaceOf(context),
                              ],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: A2Z
                                  .warnOf(context)
                                  .withValues(alpha: 0.45),
                              width: 1.5,
                            ),
                            boxShadow: A2ZShadow.card(context),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    width: 44,
                                    height: 44,
                                    decoration: BoxDecoration(
                                      // v16.39: تدرج ذهب الهوية بدل الكهرماني/البرتقالي الدخيل
                                      gradient: const LinearGradient(
                                        colors: [
                                          A2Z.gold,
                                          A2Z.goldDark,
                                        ],
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                      ),
                                      borderRadius: BorderRadius.circular(14),
                                      boxShadow: A2ZShadow.raised(context),
                                    ),
                                    alignment: Alignment.center,
                                    child: const Icon(
                                      Icons.replay_rounded,
                                      size: 22,
                                      color: Colors.white,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'طلب استرداد من $merchantName',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w600,
                                            fontSize: 13.5,
                                            color: A2Z.inkOf(context),
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          rc.note.isNotEmpty
                                              ? rc.note
                                              : 'تسليم نقدي / استرداد طلب',
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: A2Z.inkSoftOf(context),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: A2Z.warnSoftOf(context),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: A2Z
                                            .warnOf(context)
                                            .withValues(alpha: 0.5),
                                      ),
                                    ),
                                    child: Text(
                                      Money.fmt(rc.amount, withSymbol: true),
                                      style: TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 13,
                                        color: A2Z.warnOf(context),
                                        fontFamily: 'A2Z',
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 14),
                              Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton(
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: A2Z.destructiveOf(
                                          context,
                                        ),
                                        side: BorderSide(
                                          color: A2Z
                                              .destructiveOf(context)
                                              .withValues(alpha: 0.45),
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 11,
                                        ),
                                      ),
                                      onPressed: isBusy
                                          ? null
                                          : () => _resolveConsent(rc, false),
                                      child:
                                          isBusy && _resolvingApprove == false
                                          ? SizedBox(
                                              width: 16,
                                              height: 16,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                color: A2Z.destructiveOf(
                                                  context,
                                                ),
                                              ),
                                            )
                                          : const Text(
                                              'رفض',
                                              style: TextStyle(
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    flex: 2,
                                    child: FilledButton(
                                      style: FilledButton.styleFrom(
                                        backgroundColor: A2Z.primaryOf(context),
                                        foregroundColor: Theme.of(
                                          context,
                                        ).colorScheme.onPrimary,
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 11,
                                        ),
                                      ),
                                      onPressed: isBusy
                                          ? null
                                          : () => _resolveConsent(rc, true),
                                      child: isBusy && _resolvingApprove == true
                                          ? SizedBox(
                                              width: 16,
                                              height: 16,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                color: Theme.of(
                                                  context,
                                                ).colorScheme.onPrimary,
                                              ),
                                            )
                                          : const Text(
                                              'موافقة صريحة على الاسترداد',
                                              style: TextStyle(
                                                fontWeight: FontWeight.w600,
                                                fontSize: 12,
                                              ),
                                            ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    );
                  }),
              ],
            );
          },
        ),
      ),
    );
  }

  void _resolveConsent(RefundConsent rc, bool approve) async {
    final app = context.read<AppState>();
    final ok = await confirmMoney(
      context,
      title: approve ? 'موافقة على الاسترداد' : 'رفض طلب الاسترداد',
      amountLine: approve
          ? 'سيتم خصم ${Money.fmt(rc.amount, withSymbol: true)} من حساب التاجر وإعادته لك'
          : 'لن يتم تحريك أي مبالغ من المحفظة',
      confirmLabel: approve ? 'موافقة صريحة' : 'رفض الطلب',
      danger: !approve,
    );
    if (!ok || !mounted) return;

    setState(() {
      _resolvingId = rc.id;
      _resolvingApprove = approve;
    });

    final r = await app.orders.resolveRefund(
      userId: app.me!.id,
      consentId: rc.id,
      approve: approve,
    );
    if (!mounted) return;
    setState(() {
      _resolvingId = null;
      _resolvingApprove = null;
    });

    toast(context, r.message, error: !r.ok);
    if (r.ok) app.bump();
  }
}

// ==================== حسابي والتوثيق ====================
// تم تحويله وتطويره بالكامل إلى CustomerAccountView (مطابقة 1:1 لـ client-account.tsx)
class AccountPage extends StatelessWidget {
  const AccountPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const CustomerAccountView();
  }
}
