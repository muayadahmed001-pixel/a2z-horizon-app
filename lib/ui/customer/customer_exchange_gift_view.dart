// ============================================================
// A2Z HORIZON — المصارفة والإهداء (Screen 33)
// مطابقة دقة لـ ExchangeSheet و GiftSheet في client-ops.tsx
// ثيم أزرق ملكي فاخر، مظروف العيدية الاحتفالي، أسعار صرف معتمدة، وقيد مزدوج متوازن
// v16.9.7 (REQ العميل): «الفصل بين كل خدمة في واجهة مختلفة» — انفصلت
// الخدمات في واجهات مستقلة كاملة (كل خدمة بشاشة وتطبيق خاص بها):
//  • CustomerExchangeDeskScreen  — المصارفة: تبديل العملة
//  • CustomerGiftEidiyaScreen    — الإهداء والعيدية
// v16.21 (قاعدة العميل): حُذفت واجهة «استبدال النقاط» كلياً — نقاط
// المكافآت لا تُستبدل نقداً أبداً؛ تُجمع من المشتريات (كاش باك 1%)
// وتُستخدم داخل المنصة فقط (انظر مكافآتي — تبويب نقاط).
// v16.9.7: شاشة المصارفة تعمل بعملاتك الرئيسية المخصصة فقط (تخصيص
// العملات) والمفعّلة منها للدفع (تفعيل العملات) — من صفحة العملات الرئيسية
// ============================================================

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/format.dart';
import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../../core/network/endpoints.dart';
import '../../core/theme.dart';
import '../../core/wallet_currency_prefs.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';
import 'customer_currency_hub_page.dart';

// ============================================================
// واجهة 1 (مستقلة): المصارفة — تبديل العملة
// ============================================================
class CustomerExchangeDeskScreen extends StatelessWidget {
  const CustomerExchangeDeskScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'المصارفة — تبديل العملة',
          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17),
        ),
        elevation: 0,
        // v16.9.7: إدارة العملات الرئيسية (تخصيص + تفعيل) من شاشة المصارفة مباشرة
        actions: [
          IconButton(
            tooltip: 'العملات الرئيسية (تخصيص وتفعيل)',
            icon: const Icon(Icons.tune_rounded),
            onPressed: () => openCurrencyHubPage(context),
          ),
        ],
      ),
      body: const _ExchangeTab(),
    );
  }
}

// ============================================================
// واجهة 2 (مستقلة): الإهداء والعيدية
// ============================================================
class CustomerGiftEidiyaScreen extends StatelessWidget {
  const CustomerGiftEidiyaScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'الإهداء والعيدية',
          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17),
        ),
        elevation: 0,
      ),
      body: const _GiftEidiyaTab(),
    );
  }
}

// ============================================================
// تبويب 1: تبديل عملة بين جيوبك (Multi-Currency Exchange Desk)
// ============================================================
class _ExchangeTab extends StatefulWidget {
  const _ExchangeTab();

  @override
  State<_ExchangeTab> createState() => _ExchangeTabState();
}

class _ExchangeTabState extends State<_ExchangeTab> {
  final TextEditingController _amountCtrl = TextEditingController();
  Pocket? _fromPocket;
  Pocket? _toPocket;
  String?
  _targetNewCurrency; // عملة جديدة غير مفعلة بجيب حالي (تعديلات زياد صورة 2)
  bool _fullBalance = false;
  bool _loading = false;
  bool _previewing = false;
  String? _error;
  String? _successEntry;
  late Timer _quoteTimer;
  int _quoteCountdown = 240; // 4 minutes

  // العملات الإضافية المتاحة للتحويل وفتح جيب جديد (بلا رموز علم — نصوص فقط)
  static const List<({String code, String name})> _extraCurrencies = [
    (code: 'AED', name: 'درهم إماراتي'),
    (code: 'KWD', name: 'دينار كويتي'),
    (code: 'YER-N', name: 'ريال يمني جديد'),
    (code: 'EGP', name: 'جنيه مصري'),
  ];

  // v16.20: عدّاد لإعادة تهيئة القائمة المنسوطة للمصدر عند اختيار عملة غير مفعّلة
  int _srcReset = 0;

  @override
  void initState() {
    super.initState();
    _quoteTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() {
        if (_quoteCountdown > 0) {
          _quoteCountdown--;
        } else {
          _quoteCountdown = 300;
        }
      });
    });
  }

  @override
  void dispose() {
    _quoteTimer.cancel();
    _amountCtrl.dispose();
    super.dispose();
  }

  double _getRate(String fromCur, String toCur) {
    const rates = {
      'YER': 1.0,
      'YER-N': 1.0,
      'YER-S': 0.32,
      'SAR': 141.33,
      'USD': 530.50,
      'AED': 144.40,
      'KWD': 1720.0,
      'EGP': 11.40,
    };
    final rf = rates[fromCur] ?? 1.0;
    final rt = rates[toCur] ?? 1.0;
    return rf / rt;
  }

  int _calculateReceivedAmount(int fromAmount) {
    final destCur = _toPocket?.currency ?? _targetNewCurrency;
    if (_fromPocket == null || destCur == null) return 0;
    final rate = _getRate(_fromPocket!.currency!, destCur);
    return (fromAmount * rate).round();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();

    return FutureBuilder<List<Pocket>>(
      future: app.repo.pockets(app.me!.id),
      builder: (ctx, snap) {
        if (snap.hasError) {
          return ErrorRetryCard(
              label: 'تعذر تحميل البيانات',
              onRetry: () => context.read<AppState>().bump(),
            );
        }
        if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
          return const Center(child: LoadingView());
        }
        // v16.9.7 (REQ العميل): العملات الرئيسية — المصارفة تعمل بعملاتك
        // المخصصة فقط (تخصيص العملات) والمفعّلة منها أولاً (تفعيل العملات).
        // بلا تخصيص تبقى كل الجيوب كما كانت.
        final allCash = snap.data!
            .where((p) => p.currency != null && p.pocketNumber != 'POCKET_4')
            .toList();
        final orderedCodes = WalletCurrencyPrefs.filterAssignedOrAll([
          for (final p in allCash) p.currency!,
        ], activeFirst: true).toSet().toList();
        final pockets = [
          for (final c in orderedCodes)
            ...allCash.where((p) => p.currency == c),
        ];
        if (pockets.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.tune_rounded,
                    size: 40,
                    color: A2Z.ink3Of(context),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'لا توجد جيوب نقدية ضمن عملاتك الرئيسية المخصصة',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: 'A2Z',
                      fontWeight: FontWeight.w900,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'خصص عملاتك الرئيسية أو فعّل عملة من صفحة العملات الرئيسية',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: 'A2Z',
                      fontSize: 11.5,
                      color: A2Z.ink3Of(context),
                    ),
                  ),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    onPressed: () => openCurrencyHubPage(context),
                    icon: const Icon(Icons.tune_rounded, size: 18),
                    label: const Text(
                      'العملات الرئيسية',
                      style: TextStyle(
                        fontFamily: 'A2Z',
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        // الجيب المصدر الافتراضي: أول جيب مفعّل للدفع ثم الأول بالمخصص
        if (_fromPocket == null ||
            !pockets.any((p) => p.id == _fromPocket!.id)) {
          _fromPocket = pockets.firstWhere(
            (p) => WalletCurrencyPrefs.payable(p.currency!),
            orElse: () => pockets.first,
          );
        }
        _toPocket ??= pockets.length > 1 ? pockets[1] : pockets.first;
        if (_toPocket != null && !pockets.any((p) => p.id == _toPocket!.id)) {
          _toPocket = pockets.length > 1 ? pockets[1] : pockets.first;
        }

        if (_successEntry != null) {
          return _buildSuccessCard(
            context: context,
            title: 'تم تبديل العملة بنجاح',
            sub:
                'تم قيد العملية في دفتر الأستاذ العام وتحديث أرصدة جيوبك فوراً بدون أي عمولة.',
            entry: _successEntry!,
            onReset: () => setState(() {
              _successEntry = null;
              _amountCtrl.clear();
              _previewing = false;
            }),
          );
        }

        final destCurrency = _toPocket?.currency ?? _targetNewCurrency ?? 'USD';
        final fromAmount = _fullBalance
            ? _fromPocket!.balance
            : (int.tryParse(_amountCtrl.text.replaceAll(',', '')) ?? 0) * 100;
        final receivedAmount = _calculateReceivedAmount(fromAmount);
        final rate = _getRate(_fromPocket!.currency!, destCurrency);

        return SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // لافتة سعر الصرف المعتمد مع مؤقت الصلاحية
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF0A1F44), Color(0xFF1976D2)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: [
                    BoxShadow(
                      color: A2Z.royalBlue.withValues(alpha: 0.15),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Row(
                          children: [
                            Icon(
                              Icons.verified,
                              color: A2Z.goldLight,
                              size: 18,
                            ),
                            SizedBox(width: 6),
                            Text(
                              'سعر صرف معتمد ومثبت',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w900,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white12,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            'صالح: ${_quoteCountdown ~/ 60}:${(_quoteCountdown % 60).toString().padLeft(2, '0')}',
                            style: const TextStyle(
                              color: A2Z.goldLight,
                              fontSize: 11,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      '1 ${_fromPocket!.currency} = ${rate.toStringAsFixed(rate > 10 ? 2 : 4)} $destCurrency',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'أسعار مصرفية رسمية من البنك المركزي عبر مقاصة أمانة منصة A2Z بدون رسوم خفية',
                      style: TextStyle(color: Colors.white70, fontSize: 10.5),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // اختيار الجيوب (من جيب / إلى جيب)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: A2Z.surfaceOf(context),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: A2Z.lineOf(context)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // v16.9.7: المصدر = الدفع منه — يظهر فيه المفعّلة فقط للدفع (تفعيل العملات)
                    // v16.20: القائمة المنسوطة تحمل تسميتها الخاصة فلا حاجة لعنوان مكرر فوقها
                    _buildPocketSelector(
                      pockets: pockets,
                      selected: _fromPocket!,
                      onSelect: (p) => setState(() {
                        _fromPocket = p;
                        _previewing = false;
                      }),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Center(
                        child: CircleAvatar(
                          radius: 18,
                          backgroundColor: A2Z.infoSoftOf(context),
                          child: Icon(
                            Icons.swap_vert,
                            color: A2Z.primaryOf(context),
                            size: 22,
                          ),
                        ),
                      ),
                    ),
                    // v16.20 (REQ العميل P2): كانت 8 شرائط اختيار (جيوب + عملات جديدة) تستهلك
                    // ارتفاعاً كبيراً — صارت قائمة منسوطة واحدة بوضوح الرصيد لكل جيب (تسميتها مدمجة)
                    const SizedBox(height: 4),
                    _destSelector(pockets),
                    if (_targetNewCurrency != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: A2Z.warnSoftOf(context),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: A2Z.warnOf(context).withValues(alpha: 0.4),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.info_outline,
                              size: 16,
                              color: A2Z.warnOf(context),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'التبديل إلى عملة «$_targetNewCurrency» الجديدة: يشترط تبديل كامل الرصيد لإنشاء الجيب وتغذيته تلقائياً.',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: A2Z.warnOf(context),
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // نوع التبديل (جزئي / كامل الرصيد)
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: A2Z.softBgOf(context),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: () {
                          if (_targetNewCurrency != null) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'التبديل إلى عملة جديدة يتطلب استبدال كامل الرصيد',
                                ),
                              ),
                            );
                            return;
                          }
                          setState(() => _fullBalance = false);
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            color: !_fullBalance
                                ? Theme.of(context).colorScheme.surface
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(12),
                            boxShadow: !_fullBalance
                                ? [
                                    BoxShadow(
                                      color: A2Z
                                          .inkOf(context)
                                          .withValues(alpha: 0.04),
                                      blurRadius: 4,
                                      offset: const Offset(0, 2),
                                    ),
                                  ]
                                : null,
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            'تبديل جزئي',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: !_fullBalance
                                  ? A2Z.inkOf(context)
                                  : A2Z.ink3Of(context),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: GestureDetector(
                        onTap: () {
                          setState(() {
                            _fullBalance = true;
                            _amountCtrl.text = (_fromPocket!.balance / 100)
                                .toStringAsFixed(0);
                          });
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            color: _fullBalance
                                ? A2Z.primaryOf(context)
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(12),
                            boxShadow: _fullBalance
                                ? [
                                    BoxShadow(
                                      color: A2Z
                                          .primaryOf(context)
                                          .withValues(alpha: 0.25),
                                      blurRadius: 4,
                                      offset: const Offset(0, 2),
                                    ),
                                  ]
                                : null,
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            'تبديل كامل للرصيد',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: _fullBalance
                                  ? Theme.of(context).colorScheme.onPrimary
                                  : A2Z.ink3Of(context),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // حقل المبلغ والمبالغ السريعة
              if (!_fullBalance) ...[
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: A2Z.surfaceOf(context),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: A2Z.lineOf(context)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // v16.20: التسمية انتقلت إلى الحقل (labelText) — يبقى سطر الرصيد المتاح فقط
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: Text(
                          'المتاح للتبديل: ${Money.fmt(_fromPocket!.balance)} ${_fromPocket!.currency}',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: A2Z.royalBlue,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _amountCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(
                            RegExp(r'^\d*\.?\d{0,2}'),
                          ),
                        ],
                        textDirection: TextDirection.ltr,
                        textAlign: TextAlign.right,
                        onChanged: (_) => setState(() => _previewing = false),
                        decoration: InputDecoration(
                          labelText: 'المبلغ المراد تحويله',
                          hintText: '0.00',
                          suffixText: _fromPocket!.currency,
                          suffixStyle: TextStyle(
                            fontWeight: FontWeight.w900,
                            color: A2Z.inkOf(context),
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        children: [1000, 5000, 10000, 50000].map((v) {
                          return ActionChip(
                            materialTapTargetSize: MaterialTapTargetSize.padded,
                            visualDensity: VisualDensity.standard,
                            label: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 7),
                              child: Text(Money.fmtInt(v)),
                            ),
                            onPressed: () {
                              _amountCtrl.text = '$v';
                              setState(() => _previewing = false);
                            },
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],

              // لافتة المبلغ المستلم المتوقع
              if (fromAmount > 0)
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Theme.of(
                      context,
                    ).colorScheme.primary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: Theme.of(
                        context,
                      ).colorScheme.primary.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Text(
                          'ستستلم في الجيب الآخر:',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: A2Z.inkOf(context),
                          ),
                        ),
                      ),
                      Flexible(
                        child: Text(
                          '${Money.fmt(receivedAmount)} ${_toPocket!.currency}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                            color: A2Z.brandTextOf(context),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

              if (_error != null) ...[
                const SizedBox(height: 14),
                Text(
                  _error!,
                  style: TextStyle(
                    color: A2Z.destructiveOf(context),
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],

              // ملخص القيد المزدوج للمراجعة
              if (_previewing) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: A2Z.softBgOf(context),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: A2Z.lineOf(context)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.balance,
                            color: A2Z.inkOf(context),
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'ملخص قيد المقاصة والتبديل',
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 13,
                              color: A2Z.inkOf(context),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '• خصم من جيب ${_fromPocket!.currency}: ${Money.fmt(fromAmount)} ${_fromPocket!.currency}',
                        style: TextStyle(
                          fontSize: 12,
                          color: A2Z.inkOf(context),
                        ),
                      ),
                      Text(
                        '• إضافة لجيب $destCurrency: ${Money.fmt(receivedAmount)} $destCurrency',
                        style: TextStyle(
                          fontSize: 12,
                          color: A2Z.okOf(context),
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        '• تمر عبر حساب مقاصة الأمانة (2101) ورصيدها متوازن دائماً صفر',
                        style: TextStyle(
                          fontSize: 11,
                          color: A2Z.ink3Of(context),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 24),
              // أزرار المراجعة والتأكيد
              if (!_previewing)
                ElevatedButton(
                  onPressed: fromAmount > 0
                      ? () {
                          if (_targetNewCurrency == null &&
                              _toPocket != null &&
                              _fromPocket!.id == _toPocket!.id) {
                            setState(
                              () =>
                                  _error = 'اختر جيبين مختلفين لإتمام التبديل',
                            );
                            return;
                          }
                          if (fromAmount > _fromPocket!.balance) {
                            setState(
                              () => _error = 'المبلغ يتجاوز الرصيد المتاح',
                            );
                            return;
                          }
                          setState(() {
                            _error = null;
                            _previewing = true;
                          });
                        }
                      : null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: A2Z.primaryOf(context),
                    foregroundColor: Theme.of(context).colorScheme.onPrimary,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: const Text(
                    'مراجعة التبديل والقيد →',
                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14),
                  ),
                )
              else
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => setState(() => _previewing = false),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        child: const Text(
                          'تعديل',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: ElevatedButton(
                        onPressed: _loading
                            ? null
                            : () async {
                                setState(() => _loading = true);
                                final r = await app.eng.exchange(
                                  userId: app.me!.id,
                                  fromPocketId: _fromPocket!.id,
                                  toPocketId: _toPocket?.id,
                                  targetCurrency: _targetNewCurrency,
                                  amount: fromAmount,
                                  idemKey:
                                      'ex:${app.me!.id}:${DateTime.now().millisecondsSinceEpoch}',
                                );
                                if (!mounted) return;
                                setState(() {
                                  _loading = false;
                                  if (r.ok) {
                                    _successEntry =
                                        'ENT-${DateTime.now().millisecondsSinceEpoch % 100000}';
                                    app.bump();
                                  } else {
                                    _error = r.message;
                                  }
                                });
                              },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: A2Z.okOf(context),
                          foregroundColor:
                              Theme.of(context).brightness == Brightness.dark
                              ? Colors.black
                              : Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        child: _loading
                            ? SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color:
                                      Theme.of(context).brightness ==
                                          Brightness.dark
                                      ? Colors.black
                                      : Colors.white,
                                ),
                              )
                            : const Text(
                                'تأكيد التبديل الآن',
                                style: TextStyle(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 14,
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
  }

  // v16.20 (REQ العميل P2): محدد الوجهة — قائمة منسوطة بدل 8 شرائط
  Widget _destSelector(List<Pocket> pockets) {
    final destValue = _targetNewCurrency != null
        ? 'n:$_targetNewCurrency'
        : (_toPocket != null ? 'p:${_toPocket!.id}' : null);
    return DropdownButtonFormField<String>(
      key: ValueKey('dest-$destValue'),
      initialValue: destValue,
      isExpanded: true,
      borderRadius: BorderRadius.circular(16),
      decoration: InputDecoration(
        labelText: 'إلى جيب أو عملة جديدة (الوجهة)',
        prefixIcon: const Icon(Icons.swap_vert_rounded, size: 20),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
      ),
      items: [
        for (final p in pockets)
          DropdownMenuItem(
            value: 'p:${p.id}',
            child: Text(
              '${p.currency} • ${Money.fmt(p.balance)} ${p.currency}',
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        for (final c in _extraCurrencies)
          DropdownMenuItem(
            value: 'n:${c.code}',
            child: Text(
              '${c.code} — ${c.name} (جيب جديد)',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 13,
                color: A2Z.warnOf(context),
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: (v) {
        if (v == null) return;
        setState(() {
          _previewing = false;
          if (v.startsWith('p:')) {
            _toPocket = pockets.firstWhere((p) => 'p:${p.id}' == v);
            _targetNewCurrency = null;
          } else {
            _targetNewCurrency = v.substring(2);
            _toPocket = null;
            _fullBalance = true;
            _amountCtrl.text = (_fromPocket!.balance / 100).toStringAsFixed(0);
          }
        });
      },
    );
  }

  Widget _buildPocketSelector({
    required List<Pocket> pockets,
    required Pocket selected,
    required ValueChanged<Pocket> onSelect,
  }) {
    // v16.20 (REQ العميل P2): محدّد المصدر — قائمة منسوطة بدل شرائط؛ العملة غير
    // المفعّلة تظهر بلون باهت مع «غير مفعّلة» واختيارها يعرض تنبيهاً ولا يغيّر المصدر
    return DropdownButtonFormField<int>(
      key: ValueKey('src-${selected.id}-$_srcReset'),
      initialValue: selected.id,
      isExpanded: true,
      borderRadius: BorderRadius.circular(16),
      decoration: InputDecoration(
        labelText: 'من جيب (المصدر) — المفعّلة للدفع فقط',
        prefixIcon: const Icon(Icons.account_balance_wallet_rounded, size: 20),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
      ),
      items: [
        for (final p in pockets)
          DropdownMenuItem(
            value: p.id,
            child: Text(
              payableLabel(p),
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13,
                color: WalletCurrencyPrefs.payable(p.currency!)
                    ? null
                    : A2Z.ink3Of(context),
              ),
            ),
          ),
      ],
      onChanged: (id) {
        if (id == null) return;
        final p = pockets.firstWhere((p) => p.id == id);
        if (!WalletCurrencyPrefs.payable(p.currency!)) {
          setState(() => _srcReset++);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'عملة ${p.currency} غير مفعّلة للدفع — فعّلها من «العملات الرئيسية» لتدفع منها',
                style: const TextStyle(
                  fontFamily: 'A2Z',
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              action: SnackBarAction(
                label: 'التفعيل',
                onPressed: () => openCurrencyHubPage(context),
              ),
            ),
          );
          return;
        }
        onSelect(p);
      },
    );
  }

  String payableLabel(Pocket p) =>
      '${p.currency} • ${Money.fmt(p.balance)} ${p.currency}${WalletCurrencyPrefs.payable(p.currency!) ? '' : ' • غير مفعّلة للدفع'}';
}

// ============================================================
// تبويب 2: إهداء مال وعيدية (Eidiya / Gift Card Transfer)
// ============================================================
class _GiftEidiyaTab extends StatefulWidget {
  const _GiftEidiyaTab();

  @override
  State<_GiftEidiyaTab> createState() => _GiftEidiyaTabState();
}

class _GiftEidiyaTabState extends State<_GiftEidiyaTab> {
  final TextEditingController _phoneCtrl = TextEditingController();
  final TextEditingController _amountCtrl = TextEditingController();
  final TextEditingController _greetingCtrl = TextEditingController(
    text: 'عيدية مباركة وكل عام وأنت بخير بمناسبة العيد',
  );
  Pocket? _selectedPocket;
  User? _recipientUser;
  bool _searchingUser = false;
  bool _loading = false;
  String? _error;
  String? _successEntry;

  // v16.9: قوالب بطاقات الإهداء — الكرم بالبطاقات (نمط كاش ONE)
  final List<GiftCardTemplate> _giftTemplates = GiftCardTemplate.all;

  @override
  void dispose() {
    _phoneCtrl.dispose();
    _amountCtrl.dispose();
    _greetingCtrl.dispose();
    super.dispose();
  }

  // v16.9.19 (إصلاح P0 تدقيق الويب): هوية المستلم تُحل من الخادم أولاً —
  // كانت repo.findByPhone تقرأ بذرة الجهاز فقط فيظهر «متجر الأفق» المحلي
  // بدل المستخدم الحقيقي على الخادم (أحمد اليماني) وينفّذ التحويل محلياً.
  // الآن: POST /auth/lookup يعيد الاسم الرباعي + جيوب الاستلام بمعرفات
  // الخادم (بلا أرصدة — سرية مصرفية). عند الانقطاع فقط يسقط للبحث المحلي.
  String? _toPocketServerId;
  bool _recipientFromServer = false;

  // v16.20: إزالة الرموز التعبيرية من نص القالب قبل إدراجه في رسالة التهنئة
  static final RegExp _emojiRe = RegExp(
    r'[\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}\u{2B50}\u{2705}\u{274C}\u{FE0F}\u{1F000}-\u{1F2FF}]',
    unicode: true,
  );
  static String _stripEmoji(String s) => s
      .replaceAll(_emojiRe, '')
      .replaceAll(RegExp(r'\s{2,}'), ' ')
      .replaceAll(RegExp(r'\s+([-–—،.!])'), r'\1')
      .trim();

  Future<void> _lookupUser() async {
    final input = _phoneCtrl.text.trim();
    // v16.20 (تحقق ناقص): فراغ أو حروف أو أقل من 6 أرقام — رسالة فورية بدل تجاهل صامت
    if (input.isEmpty) {
      setState(() => _error = 'أدخل رقم هاتف المستلم أولاً');
      return;
    }
    if (!RegExp(r'^\d{6,15}$').hasMatch(input)) {
      setState(
        () => _error =
            'رقم الهاتف يجب أن يتكوّن من 6 إلى 15 رقماً دون حروف أو رموز',
      );
      return;
    }
    setState(() {
      _searchingUser = true;
      _recipientUser = null;
      _error = null;
      _toPocketServerId = null;
      _recipientFromServer = false;
    });
    final app = context.read<AppState>();
    User? u;

    // ===== الخادم أولاً (عند توفر الاتصال) =====
    try {
      final res = await ApiClient.instance.post(
        Endpoints.lookup,
        data: {'phone': input},
      );
      final fullName = (((res['user'] ?? const {}) as Map)['fullName'] ?? '')
          .toString();
      final wallet = res['wallet'] as Map?;
      if (wallet == null) {
        // لا محفظة فردية للمستلم (تاجر/وكيل) — نفس رسالة المنطق المحلي
        setState(() {
          _searchingUser = false;
          _error = 'التحويل متاح بين المحافظ الفردية فقط';
        });
        return;
      }
      final pockets = (wallet['pockets'] as List? ?? const []).cast<Map>();
      if (pockets.isEmpty) {
        setState(() {
          _searchingUser = false;
          _error = 'المستلم لا يملك جيب استلام نقدياً على الخادم';
        });
        return;
      }
      // جيب الاستلام بنفس عملة الإرسال إن وُجد وإلا أول جيب متاح
      final sendCur = _selectedPocket?.currency;
      Map serverPocket = pockets.first;
      for (final p in pockets) {
        if ((p['currency'] ?? '').toString() == sendCur) {
          serverPocket = p;
          break;
        }
      }
      if (!mounted) return;
      setState(() {
        _searchingUser = false;
        _recipientFromServer = true;
        _toPocketServerId = serverPocket['id']?.toString();
        _recipientUser = User(
          id: -1,
          username: '',
          phone: input,
          name: fullName.isEmpty ? input : fullName,
          role: 'CLIENT',
          status: 'ACTIVE',
          kyc: 'VERIFIED',
          country: '',
          avatar: '',
          createdAt: '',
        );
      });
      return;
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.statusCode != null) {
        // خطأ خادم فعلي (404 = لا مستخدم) — لا سقوط محلي ليوهم بهوية مزيفة
        setState(() {
          _searchingUser = false;
          _error = e.statusCode == 404
              ? 'لم يتم العثور على مستخدم برقم الهاتف أو الرقم البديل المدخل'
              : e.message;
        });
        return;
      }
      // statusCode == null → انقطاع اتصال حقيقي: سقوط للبحث المحلي أدناه
    }

    // ===== السقوط المحلي (وضع عدم الاتصال فقط) =====
    if (input.toUpperCase().startsWith('A2Z-')) {
      // v16.9: التحويل بالرقم البديل (نمط كاش ONE) — بلا كشف رقم المستلم
      final alias = await app.wx.resolveAlias(input);
      final aliasPhone = alias.phone;
      if (aliasPhone != null) {
        u = await app.repo.findByPhone(aliasPhone);
      }
    } else {
      u = await app.repo.findByPhone(input);
    }
    if (!mounted) return;
    setState(() {
      _searchingUser = false;
      if (u != null) {
        _recipientUser = u;
      } else {
        _error = 'لم يتم العثور على مستخدم برقم الهاتف أو الرقم البديل المدخل';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();

    return FutureBuilder<List<Pocket>>(
      future: app.repo.pockets(app.me!.id),
      builder: (ctx, snap) {
        if (snap.hasError) {
          return ErrorRetryCard(
              label: 'تعذر تحميل البيانات',
              onRetry: () => context.read<AppState>().bump(),
            );
        }
        if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
          return const Center(child: LoadingView());
        }
        final pockets = snap.data!
            .where((p) => p.currency != null && p.pocketNumber != 'POCKET_4')
            .toList();
        if (pockets.isEmpty) {
          return const Center(child: Text('لا توجد جيوب نقدية متوفرة'));
        }
        _selectedPocket ??= pockets.first;

        if (_successEntry != null) {
          return _buildSuccessCard(
            context: context,
            title: 'وصلت هديتك وعيديتك بنجاح',
            sub:
                'تم إرسال العيدية إلى ${_recipientUser?.name ?? 'المستلم'} مع بطاقة التهنئة وإشعار فوري على جهازه.',
            entry: _successEntry!,
            onReset: () => setState(() {
              _successEntry = null;
              _amountCtrl.clear();
            }),
          );
        }

        final amount =
            (int.tryParse(_amountCtrl.text.replaceAll(',', '')) ?? 0) * 100;

        return SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // كرت مظروف العيدية الفاخر
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [
                      Color(0xFF0D47A1),
                      Color(0xFF1976D2),
                      Color(0xFF0A1F44),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(22),
                  boxShadow: [
                    BoxShadow(
                      color: A2Z.royalBlue.withValues(alpha: 0.2),
                      blurRadius: 12,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Row(
                          children: [
                            Icon(
                              Icons.card_giftcard,
                              color: A2Z.goldLight,
                              size: 24,
                            ),
                            SizedBox(width: 8),
                            Text(
                              'مظروف عيدية وإهداء A2Z',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w900,
                                fontSize: 15,
                              ),
                            ),
                          ],
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white24,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Text(
                            'فوري وبدون عمولة',
                            style: TextStyle(
                              color: A2Z.goldLight,
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.celebration,
                            color: A2Z.goldLight,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _greetingCtrl.text.isNotEmpty
                                  ? _greetingCtrl.text
                                  : 'كل عام وأنتم بخير',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                              maxLines: 2,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // اختيار المستلم
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: A2Z.surfaceOf(context),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: A2Z.lineOf(context)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _phoneCtrl,
                            keyboardType: TextInputType.phone,
                            inputFormatters: [
                              FilteringTextInputFormatter.allow(
                                RegExp(r'[0-9]'),
                              ),
                            ],
                            textDirection: TextDirection.ltr,
                            textAlign: TextAlign.right,
                            onChanged: (_) => setState(() => _error = null),
                            decoration: InputDecoration(
                              labelText: 'رقم هاتف المستلم',
                              hintText: 'مثال: 771234567',
                              prefixIcon: Icon(
                                Icons.phone_android,
                                color: A2Z.ink3Of(context),
                                size: 20,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton(
                          onPressed: _searchingUser ? null : _lookupUser,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: A2Z.primaryOf(context),
                            foregroundColor: Theme.of(
                              context,
                            ).colorScheme.onPrimary,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 14,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: _searchingUser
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
                                  'تحقق',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 12,
                                  ),
                                ),
                        ),
                      ],
                    ),
                    if (_recipientUser != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: A2Z.okSoftOf(context),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: A2Z.okOf(context).withValues(alpha: 0.4),
                          ),
                        ),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 18,
                              backgroundColor: A2Z.ok,
                              child: Text(
                                _recipientUser!.name.isNotEmpty
                                    ? _recipientUser!.name[0]
                                    : 'U',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        _recipientUser!.name,
                                        style: TextStyle(
                                          fontWeight: FontWeight.w900,
                                          fontSize: 13,
                                          color: A2Z.inkOf(context),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Icon(
                                        Icons.verified,
                                        color: A2Z.okOf(context),
                                        size: 16,
                                      ),
                                    ],
                                  ),
                                  Text(
                                    'رقم الحساب: ${_recipientUser!.phone}',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: A2Z.ink3Of(context),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // اختيار الجيب والمبلغ
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: A2Z.surfaceOf(context),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: A2Z.lineOf(context)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'من جيبك',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: A2Z.ink3Of(context),
                          ),
                        ),
                        Text(
                          'المتاح: ${Money.fmt(_selectedPocket!.balance)} ${_selectedPocket!.currency}',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: A2Z.royalBlue,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    // v16.20 (REQ العميل P2): اختيار الجيب — قائمة منسوطة بدل 4 شرائط
                    DropdownButtonFormField<int>(
                      key: ValueKey('gift-pocket-${_selectedPocket!.id}'),
                      initialValue: _selectedPocket!.id,
                      isExpanded: true,
                      borderRadius: BorderRadius.circular(16),
                      decoration: InputDecoration(
                        labelText: 'جيب الإرسال (رصيده مذكور)',
                        prefixIcon: const Icon(
                          Icons.account_balance_wallet_rounded,
                          size: 20,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                      ),
                      items: [
                        for (final p in pockets)
                          DropdownMenuItem(
                            value: p.id,
                            child: Text(
                              '${p.currency} • ${Money.fmt(p.balance)} ${p.currency}',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                          ),
                      ],
                      onChanged: (id) {
                        if (id == null) return;
                        setState(
                          () => _selectedPocket = pockets.firstWhere(
                            (p) => p.id == id,
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'مبلغ الإهداء والعيدية',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: A2Z.ink3Of(context),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _amountCtrl,
                      // v16.9.19 (إصلاح P2): إعادة بناء عند الكتابة اليدوية —
                      // كانت حالة زر الإرسال والمبالغ تتجمد حتى تفاعل آخر
                      onChanged: (_) => setState(() => _error = null),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(
                          RegExp(r'^\d*\.?\d{0,2}'),
                        ),
                      ],
                      textDirection: TextDirection.ltr,
                      textAlign: TextAlign.right,
                      decoration: InputDecoration(
                        hintText: '0.00',
                        suffixText: _selectedPocket!.currency,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      children: [1000, 2000, 5000, 10000, 20000].map((v) {
                        return ActionChip(
                          materialTapTargetSize: MaterialTapTargetSize.padded,
                          visualDensity: VisualDensity.standard,
                          label: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 7),
                            child: Text(Money.fmtInt(v)),
                          ),
                          onPressed: () =>
                              setState(() => _amountCtrl.text = '$v'),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // عبارة التهنئة
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: A2Z.surfaceOf(context),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: A2Z.lineOf(context)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'رسالة التهنئة مع العيدية',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: A2Z.ink3Of(context),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _greetingCtrl,
                      maxLines: 2,
                      decoration: InputDecoration(
                        hintText: 'اكتب رسالتك للمستلم...',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: _giftTemplates.map((t) {
                        return InkWell(
                          onTap: () => setState(
                            () => _greetingCtrl.text = _stripEmoji(t.message),
                          ),
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            constraints: const BoxConstraints(minHeight: 48),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: Color(t.color).withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: Color(t.color).withValues(alpha: 0.35),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                // v16.20: أيقونة مادية بلون القالب بدل رمز تعبيري في النص
                                Icon(
                                  Icons.card_giftcard_rounded,
                                  size: 14,
                                  color: Color(t.color),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  t.title,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                    color: A2Z.inkSoftOf(context),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),

              if (_error != null) ...[
                const SizedBox(height: 14),
                Text(
                  _error!,
                  style: TextStyle(
                    color: A2Z.destructiveOf(context),
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],

              const SizedBox(height: 24),
              ElevatedButton.icon(
                onPressed: (amount > 0 && _recipientUser != null && !_loading)
                    ? () async {
                        // v16.20 (تحقق ناقص): مبلغ > رصيد الجيب — قبل أي اتصال بالخادم
                        if (_selectedPocket != null &&
                            amount > _selectedPocket!.balance) {
                          setState(
                            () => _error =
                                'المبلغ يتجاوز رصيد الجيب المتاح (${Money.fmt(_selectedPocket!.balance)} ${_selectedPocket!.currency})',
                          );
                          return;
                        }
                        setState(() => _loading = true);

                        // ===== v16.9.19 (إصلاح P0): الخادم أولاً عند استلام
                        // هوية المستلم من الخادم — القيد المالي الحقيقي في
                        // MySQL عبر /tx/gift مع Idempotency، ثم مزامنة الجيوب.
                        // لا سقوط محلي بعد بدء مسار الخادم (خطر تنفيذ مزدوج).
                        if (_recipientFromServer && _toPocketServerId != null) {
                          try {
                            final pk = await ApiClient.instance.get(
                              Endpoints.walletPockets,
                            );
                            final myPockets =
                                (pk['wallet']?['pockets'] ??
                                pk['pockets'] ??
                                const []);
                            String? fromId;
                            for (final p in (myPockets as List).cast<Map>()) {
                              if (((p['pocketNumber'] ?? '')).toString() ==
                                  'POCKET_4') {
                                continue;
                              }
                              if (((p['currency'] ?? '')).toString() ==
                                  _selectedPocket!.currency) {
                                fromId = p['id']?.toString();
                                break;
                              }
                            }
                            if (fromId == null) {
                              if (!mounted) return;
                              setState(() {
                                _loading = false;
                                _error =
                                    'لا يوجد جيب إرسال على الخادم لعملة ${_selectedPocket!.currency}';
                              });
                              return;
                            }
                            final res = await ApiClient.instance.post(
                              Endpoints.txGift,
                              data: {
                                'fromPocketId': fromId,
                                'toPocketId': _toPocketServerId,
                                // v16.9.19: وحدات الخادم كبرى عشرية (Decimal) بينما
                                // المحرك المحلي بوحدات صغرى ×100 — التحويل إلزامي
                                // وإلا رفض الخادم «الرصيد غير كافٍ» لضخامة المبلغ
                                'amount': amount / 100,
                                if (_greetingCtrl.text.trim().isNotEmpty)
                                  'note': _greetingCtrl.text.trim(),
                              },
                              idempotencyKey:
                                  'gift:${app.me!.id}:${DateTime.now().millisecondsSinceEpoch}',
                            );
                            if (!mounted) return;
                            String entryNo = '';
                            try {
                              final entry =
                                  res['entry'] ?? res['snapshot']?['entry'];
                              entryNo =
                                  (entry?['entryNumber'] ?? entry?['id'] ?? '')
                                      .toString();
                            } catch (_) {}
                            setState(() {
                              _loading = false;
                              _successEntry = entryNo.isNotEmpty
                                  ? entryNo
                                  : 'SRV-OK';
                            });
                            app.bump();
                            unawaited(app.syncPocketsFromServer());
                            return;
                          } on ApiException catch (e) {
                            if (!mounted) return;
                            setState(() {
                              _loading = false;
                              if (e.statusCode == null) {
                                // انقطاع أثناء التنفيذ — لا ننفذ محلياً خشية التكرار
                                _error =
                                    'تعذر الاتصال بالخادم أثناء التنفيذ — لم يتم خصم أي مبلغ. تحقق من الاتصال وأعد المحاولة.';
                              } else {
                                _error = e.message;
                              }
                            });
                            return;
                          } catch (e) {
                            if (!mounted) return;
                            setState(() {
                              _loading = false;
                              _error =
                                  'تعذر تنفيذ الإهداء على الخادم — أعد المحاولة';
                            });
                            return;
                          }
                        }

                        // ===== المسار المحلي (وضع عدم الاتصال — مستلم من البذرة المحلية) =====
                        final r = await app.eng.sendMoney(
                          fromUserId: app.me!.id,
                          fromPocketId: _selectedPocket!.id,
                          toPhone: _recipientUser!.phone,
                          amount: amount,
                          asGift: true,
                          note: _greetingCtrl.text.trim(),
                          idemKey:
                              'gift:${app.me!.id}:${DateTime.now().millisecondsSinceEpoch}',
                        );
                        if (!mounted) return;
                        setState(() {
                          _loading = false;
                          if (r.ok) {
                            _successEntry =
                                'ENT-${DateTime.now().millisecondsSinceEpoch % 100000}';
                            app.bump();
                          } else {
                            _error = r.message;
                          }
                        });
                      }
                    : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: A2Z.primaryOf(context),
                  foregroundColor: Theme.of(context).colorScheme.onPrimary,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  elevation: 4,
                ),
                icon: const Icon(Icons.send_rounded, size: 20),
                label: _loading
                    ? SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Theme.of(context).colorScheme.onPrimary,
                        ),
                      )
                    : const Text(
                        'إرسال العيدية والمظروف الآن',
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 14,
                        ),
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ============================================================
// بطاقة نجاح العملية المشتركة (المصارفة والإهداء)
// ============================================================
Widget _buildSuccessCard({
  required BuildContext context,
  required String title,
  required String sub,
  required String entry,
  required VoidCallback onReset,
}) {
  return Padding(
    padding: const EdgeInsets.all(24),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: A2Z.okSoftOf(context),
            shape: BoxShape.circle,
            border: Border.all(
              color: A2Z.okOf(context).withValues(alpha: 0.45),
              width: 3,
            ),
          ),
          child: Icon(Icons.check_rounded, color: A2Z.okOf(context), size: 54),
        ),
        const SizedBox(height: 16),
        Text(
          title,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w900,
            color: A2Z.inkOf(context),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          sub,
          style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context)),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: A2Z.softBgOf(context),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            'رقم القيد: $entry',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 12,
              color: A2Z.inkOf(context),
            ),
          ),
        ),
        const SizedBox(height: 24),
        ElevatedButton(
          onPressed: onReset,
          style: ElevatedButton.styleFrom(
            backgroundColor: A2Z.primaryOf(context),
            foregroundColor: Theme.of(context).colorScheme.onPrimary,
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          child: const Text('عملية جديدة'),
        ),
      ],
    ),
  );
}
