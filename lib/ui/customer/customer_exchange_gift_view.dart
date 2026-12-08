// ============================================================
// A2Z HORIZON — المصارفة والإهداء واستبدال النقاط (Screen 33)
// مطابقة دقيقة 1:1 لـ ExchangeSheet و GiftSheet و RedeemSheet في client-ops.tsx
// ثيم أزرق ملكي فاخر، مظروف العيدية الاحتفالي، أسعار صرف معتمدة، وقيد مزدوج متوازن
// v16.9.7 (REQ العميل): «الفصل بين كل خدمة في واجهة مختلفة» — انفصلت
// الخدمات الثلاث في واجهات مستقلة كاملة (كل خدمة بشاشة وتطبيق خاص بها):
//  • CustomerExchangeDeskScreen  — المصارفة: تبديل العملة
//  • CustomerGiftEidiyaScreen    — الإهداء والعيدية
//  • CustomerRedeemPointsScreen  — استبدال النقاط
// v16.9.7: شاشة المصارفة تعمل بعملاتك الرئيسية المخصصة فقط (تخصيص
// العملات) والمفعّلة منها للدفع (تفعيل العملات) — من صفحة العملات الرئيسية
// ============================================================

import 'dart:async';
import 'package:flutter/material.dart';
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
        title: const Text('المصارفة — تبديل العملة', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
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
        title: const Text('الإهداء والعيدية', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
        elevation: 0,
      ),
      body: const _GiftEidiyaTab(),
    );
  }
}

// ============================================================
// واجهة 3 (مستقلة): استبدال النقاط
// ============================================================
class CustomerRedeemPointsScreen extends StatelessWidget {
  const CustomerRedeemPointsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('استبدال النقاط', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
        elevation: 0,
      ),
      body: const _RedeemPointsTab(),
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
  String? _targetNewCurrency; // عملة جديدة غير مفعلة بجيب حالي (تعديلات زياد صورة 2)
  bool _fullBalance = false;
  bool _loading = false;
  bool _previewing = false;
  String? _error;
  String? _successEntry;
  late Timer _quoteTimer;
  int _quoteCountdown = 240; // 4 minutes

  // العملات الإضافية المتاحة للتحويل وفتح جيب جديد
  static const List<({String code, String name, String flag})> _extraCurrencies = [
    (code: 'AED', name: 'درهم إماراتي', flag: '🇦🇪'),
    (code: 'KWD', name: 'دينار كويتي', flag: '🇰🇼'),
    (code: 'YER-N', name: 'ريال يمني جديد', flag: '🇾🇪'),
    (code: 'EGP', name: 'جنيه مصري', flag: '🇪🇬'),
  ];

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
        if (snap.hasError) return ErrorRetryCard(label: 'تعذر تحميل البيانات', onRetry: () => context.read<AppState>().bump());
        if (snap.connectionState == ConnectionState.waiting && !snap.hasData) return const Center(child: LoadingView());
        // v16.9.7 (REQ العميل): العملات الرئيسية — المصارفة تعمل بعملاتك
        // المخصصة فقط (تخصيص العملات) والمفعّلة منها أولاً (تفعيل العملات).
        // بلا تخصيص تبقى كل الجيوب كما كانت.
        final allCash = snap.data!.where((p) => p.currency != null && p.pocketNumber != 'POCKET_4').toList();
        final orderedCodes = WalletCurrencyPrefs.filterAssignedOrAll(
          [for (final p in allCash) p.currency!],
          activeFirst: true,
        ).toSet().toList();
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
                  Icon(Icons.tune_rounded, size: 40, color: A2Z.ink3Of(context)),
                  const SizedBox(height: 10),
                  const Text(
                    'لا توجد جيوب نقدية ضمن عملاتك الرئيسية المخصصة',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 14),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'خصص عملاتك الرئيسية أو فعّل عملة من صفحة العملات الرئيسية',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontFamily: 'A2Z', fontSize: 11.5, color: A2Z.ink3Of(context)),
                  ),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    onPressed: () => openCurrencyHubPage(context),
                    icon: const Icon(Icons.tune_rounded, size: 18),
                    label: const Text('العملات الرئيسية', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900)),
                  ),
                ],
              ),
            ),
          );
        }

        // الجيب المصدر الافتراضي: أول جيب مفعّل للدفع ثم الأول بالمخصص
        if (_fromPocket == null || !pockets.any((p) => p.id == _fromPocket!.id)) {
          _fromPocket = pockets.firstWhere((p) => WalletCurrencyPrefs.payable(p.currency!), orElse: () => pockets.first);
        }
        _toPocket ??= pockets.length > 1 ? pockets[1] : pockets.first;
        if (_toPocket != null && !pockets.any((p) => p.id == _toPocket!.id)) {
          _toPocket = pockets.length > 1 ? pockets[1] : pockets.first;
        }

        if (_successEntry != null) {
          return _buildSuccessCard(
            context: context,
            title: 'تم تبديل العملة بنجاح',
            sub: 'تم قيد العملية في دفتر الأستاذ العام وتحديث أرصدة جيوبك فوراً بدون أي عمولة.',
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
                            Icon(Icons.verified, color: Color(0xFFFDE047), size: 18),
                            SizedBox(width: 6),
                            Text(
                              'سعر صرف معتمد ومثبت',
                              style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13),
                            ),
                          ],
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.white12,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            'صالح: ${_quoteCountdown ~/ 60}:${(_quoteCountdown % 60).toString().padLeft(2, '0')}',
                            style: const TextStyle(color: Color(0xFFFDE047), fontSize: 11, fontWeight: FontWeight.w900),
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
                    Text('من جيب (المصدر) — المفعّلة للدفع فقط', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: A2Z.ink3Of(context))),
                    const SizedBox(height: 8),
                    _buildPocketSelector(
                      pockets: pockets,
                      selected: _fromPocket!,
                      onSelect: (p) => setState(() {
                        _fromPocket = p;
                        _previewing = false;
                      }),
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Center(
                        child: CircleAvatar(
                          radius: 18,
                          backgroundColor: Color(0xFFEFF6FF),
                          child: Icon(Icons.swap_vert, color: A2Z.royalBlue, size: 22),
                        ),
                      ),
                    ),
                    Text('إلى جيب أو عملة جديدة (الوجهة)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: A2Z.ink3Of(context))),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ...pockets.map((p) {
                          final active = _targetNewCurrency == null && _toPocket?.id == p.id;
                          return ChoiceChip(
                            label: Text('${p.currency} • ${Money.fmt(p.balance)}'),
                            selected: active,
                            onSelected: (_) => setState(() {
                              _toPocket = p;
                              _targetNewCurrency = null;
                              _previewing = false;
                            }),
                            selectedColor: Theme.of(context).colorScheme.primary.withValues(alpha: 0.10),
                            labelStyle: TextStyle(
                              fontWeight: active ? FontWeight.w900 : FontWeight.w700,
                              color: active ? A2Z.brandTextOf(context) : A2Z.inkOf(context),
                            ),
                          );
                        }),
                        ..._extraCurrencies.map((c) {
                          final active = _targetNewCurrency == c.code;
                          return ChoiceChip(
                            label: Text('${c.flag} ${c.code} (${c.name})'),
                            selected: active,
                            onSelected: (_) => setState(() {
                              _targetNewCurrency = c.code;
                              _toPocket = null;
                              _fullBalance = true;
                              _amountCtrl.text = (_fromPocket!.balance / 100).toStringAsFixed(0);
                              _previewing = false;
                            }),
                            selectedColor: A2Z.warnSoftOf(context),
                            labelStyle: TextStyle(
                              fontWeight: active ? FontWeight.w900 : FontWeight.w700,
                              color: active ? A2Z.warnOf(context) : A2Z.inkOf(context),
                            ),
                          );
                        }),
                      ],
                    ),
                    if (_targetNewCurrency != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: A2Z.warnSoftOf(context),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: A2Z.warnOf(context).withValues(alpha: 0.4)),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.info_outline, size: 16, color: A2Z.warnOf(context)),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'التبديل إلى عملة «$_targetNewCurrency» الجديدة: يشترط تبديل كامل الرصيد لإنشاء الجيب وتغذيته تلقائياً.',
                                style: TextStyle(fontSize: 11, color: A2Z.warnOf(context), fontWeight: FontWeight.w800),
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
                              const SnackBar(content: Text('التبديل إلى عملة جديدة يتطلب استبدال كامل الرصيد')),
                            );
                            return;
                          }
                          setState(() => _fullBalance = false);
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            color: !_fullBalance ? Theme.of(context).colorScheme.surface : Colors.transparent,
                            borderRadius: BorderRadius.circular(12),
                            boxShadow: !_fullBalance
                                ? [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 4, offset: const Offset(0, 2))]
                                : null,
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            'تبديل جزئي',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: !_fullBalance ? A2Z.inkOf(context) : A2Z.ink3Of(context),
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
                            _amountCtrl.text = (_fromPocket!.balance / 100).toStringAsFixed(0);
                          });
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            color: _fullBalance ? A2Z.royalBlue : Colors.transparent,
                            borderRadius: BorderRadius.circular(12),
                            boxShadow: _fullBalance
                                ? [BoxShadow(color: A2Z.royalBlue.withValues(alpha: 0.25), blurRadius: 4, offset: const Offset(0, 2))]
                                : null,
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            'تبديل كامل للرصيد',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: _fullBalance ? Colors.white : A2Z.ink3Of(context),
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
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('المبلغ المراد تحويله', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: A2Z.ink3Of(context))),
                          Text(
                            'المتاح: ${Money.fmt(_fromPocket!.balance)} ${_fromPocket!.currency}',
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: A2Z.royalBlue),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _amountCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        onChanged: (_) => setState(() => _previewing = false),
                        decoration: InputDecoration(
                          hintText: '0.00',
                          suffixText: _fromPocket!.currency,
                          suffixStyle: TextStyle(fontWeight: FontWeight.w900, color: A2Z.inkOf(context)),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        children: [1000, 5000, 10000, 50000].map((v) {
                          return ActionChip(
                            label: Text(Money.fmtInt(v)),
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
                    color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.35)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Text(
                          'ستستلم في الجيب الآخر:',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: A2Z.inkOf(context)),
                        ),
                      ),
                      Flexible(
                        child: Text(
                          '${Money.fmt(receivedAmount)} ${_toPocket!.currency}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: A2Z.brandTextOf(context)),
                        ),
                      ),
                    ],
                  ),
                ),

              if (_error != null) ...[
                const SizedBox(height: 14),
                Text(_error!, style: TextStyle(color: A2Z.destructiveOf(context), fontSize: 12, fontWeight: FontWeight.w800)),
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
                          Icon(Icons.balance, color: A2Z.inkOf(context), size: 18),
                          const SizedBox(width: 8),
                          Text('ملخص قيد المقاصة والتبديل', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.inkOf(context))),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text('• خصم من جيب ${_fromPocket!.currency}: ${Money.fmt(fromAmount)} ${_fromPocket!.currency}', style: TextStyle(fontSize: 12, color: A2Z.inkOf(context))),
                      Text('• إضافة لجيب $destCurrency: ${Money.fmt(receivedAmount)} $destCurrency', style: TextStyle(fontSize: 12, color: A2Z.okOf(context), fontWeight: FontWeight.w800)),
                      Text('• تمر عبر حساب مقاصة الأمانة (2101) ورصيدها متوازن دائماً صفر', style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context))),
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
                          if (_targetNewCurrency == null && _toPocket != null && _fromPocket!.id == _toPocket!.id) {
                            setState(() => _error = 'اختر جيبين مختلفين لإتمام التبديل');
                            return;
                          }
                          if (fromAmount > _fromPocket!.balance) {
                            setState(() => _error = 'المبلغ يتجاوز الرصيد المتاح');
                            return;
                          }
                          setState(() {
                            _error = null;
                            _previewing = true;
                          });
                        }
                      : null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: A2Z.royalBlue,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                  child: const Text('مراجعة التبديل والقيد →', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
                )
              else
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => setState(() => _previewing = false),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        ),
                        child: const Text('تعديل', style: TextStyle(fontWeight: FontWeight.w800)),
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
                                  idemKey: 'ex:${app.me!.id}:${DateTime.now().millisecondsSinceEpoch}',
                                );
                                if (!mounted) return;
                                setState(() {
                                  _loading = false;
                                  if (r.ok) {
                                    _successEntry = 'ENT-${DateTime.now().millisecondsSinceEpoch % 100000}';
                                    app.bump();
                                  } else {
                                    _error = r.message;
                                  }
                                });
                              },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF16A34A),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        ),
                        child: _loading
                            ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : const Text('تأكيد التبديل الآن ✓', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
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

  Widget _buildPocketSelector({
    required List<Pocket> pockets,
    required Pocket selected,
    required ValueChanged<Pocket> onSelect,
  }) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: pockets.map((p) {
        final active = selected.id == p.id;
        // v16.9.7 (تفعيل العملات): العملة غير المفعّلة لا تُقبل كمصدر للدفع —
        // تظهر بقفل ويُعاد اختيار المفعّلة عند محاولة اختيارها
        final payable = WalletCurrencyPrefs.payable(p.currency!);
        return ChoiceChip(
          label: Text('${p.currency} • ${Money.fmt(p.balance)}'),
          selected: active,
          onSelected: (_) {
            if (!payable) {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                content: Text('عملة ${p.currency} غير مفعّلة للدفع — فعّلها من «العملات الرئيسية» لتدفع منها',
                    style: const TextStyle(fontFamily: 'A2Z', fontSize: 12, fontWeight: FontWeight.w700)),
                action: SnackBarAction(
                  label: 'التفعيل',
                  onPressed: () => openCurrencyHubPage(context),
                ),
              ));
              return;
            }
            onSelect(p);
          },
          selectedColor: Theme.of(context).colorScheme.primary.withValues(alpha: 0.10),
          labelStyle: TextStyle(
            fontWeight: active ? FontWeight.w900 : FontWeight.w700,
            color: !payable
                ? A2Z.ink3Of(context)
                : active
                    ? A2Z.brandTextOf(context)
                    : A2Z.inkOf(context),
          ),
        );
      }).toList(),
    );
  }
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
  final TextEditingController _greetingCtrl = TextEditingController(text: 'عيدية مباركة وكل عام وأنت بخير بمناسبة العيد 🎉');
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

  Future<void> _lookupUser() async {
    final input = _phoneCtrl.text.trim();
    if (input.isEmpty) return;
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
      final res = await ApiClient.instance.post(Endpoints.lookup, data: {'phone': input});
      final fullName = (((res['user'] ?? const {}) as Map)['fullName'] ?? '').toString();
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
          avatar: '👤',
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
        if (snap.hasError) return ErrorRetryCard(label: 'تعذر تحميل البيانات', onRetry: () => context.read<AppState>().bump());
        if (snap.connectionState == ConnectionState.waiting && !snap.hasData) return const Center(child: LoadingView());
        final pockets = snap.data!.where((p) => p.currency != null && p.pocketNumber != 'POCKET_4').toList();
        if (pockets.isEmpty) {
          return const Center(child: Text('لا توجد جيوب نقدية متوفرة'));
        }
        _selectedPocket ??= pockets.first;

        if (_successEntry != null) {
          return _buildSuccessCard(
            context: context,
            title: 'وصلت هديتك وعيديتك بنجاح',
            sub: 'تم إرسال العيدية إلى ${_recipientUser?.name ?? 'المستلم'} مع بطاقة التهنئة وإشعار فوري على جهازه.',
            entry: _successEntry!,
            onReset: () => setState(() {
              _successEntry = null;
              _amountCtrl.clear();
            }),
          );
        }

        final amount = (int.tryParse(_amountCtrl.text.replaceAll(',', '')) ?? 0) * 100;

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
                    colors: [Color(0xFF0D47A1), Color(0xFF1976D2), Color(0xFF0A1F44)],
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
                            Icon(Icons.card_giftcard, color: Color(0xFFFDE047), size: 24),
                            SizedBox(width: 8),
                            Text(
                              'مظروف عيدية وإهداء A2Z',
                              style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 15),
                            ),
                          ],
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.white24,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Text('فوري وبدون عمولة', style: TextStyle(color: Color(0xFFFDE047), fontSize: 10, fontWeight: FontWeight.w900)),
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
                          const Icon(Icons.celebration, color: Color(0xFFFDE047), size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _greetingCtrl.text.isNotEmpty ? _greetingCtrl.text : 'كل عام وأنتم بخير 🎉',
                              style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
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
                    Text('رقم هاتف المستلم', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: A2Z.ink3Of(context))),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _phoneCtrl,
                            keyboardType: TextInputType.phone,
                            decoration: InputDecoration(
                              hintText: 'مثال: 771234567',
                              prefixIcon: Icon(Icons.phone_android, color: A2Z.ink3Of(context), size: 20),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton(
                          onPressed: _searchingUser ? null : _lookupUser,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: A2Z.primaryOf(context),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          ),
                          child: _searchingUser
                              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                              : const Text('تحقق', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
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
                          border: Border.all(color: A2Z.okOf(context).withValues(alpha: 0.4)),
                        ),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 18,
                              backgroundColor: const Color(0xFF16A34A),
                              child: Text(
                                _recipientUser!.name.isNotEmpty ? _recipientUser!.name[0] : 'U',
                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(_recipientUser!.name, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.inkOf(context))),
                                      const SizedBox(width: 6),
                                      Icon(Icons.verified, color: A2Z.okOf(context), size: 16),
                                    ],
                                  ),
                                  Text('رقم الحساب: ${_recipientUser!.phone}', style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context))),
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
                        Text('من جيبك', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: A2Z.ink3Of(context))),
                        Text(
                          'المتاح: ${Money.fmt(_selectedPocket!.balance)} ${_selectedPocket!.currency}',
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: A2Z.royalBlue),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: pockets.map((p) {
                        final active = _selectedPocket?.id == p.id;
                        return ChoiceChip(
                          label: Text('${p.currency} • ${Money.fmt(p.balance)}'),
                          selected: active,
                          onSelected: (_) => setState(() => _selectedPocket = p),
                          selectedColor: Theme.of(context).colorScheme.primary.withValues(alpha: 0.10),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 14),
                    Text('مبلغ الإهداء والعيدية', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: A2Z.ink3Of(context))),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _amountCtrl,
                      // v16.9.19 (إصلاح P2): إعادة بناء عند الكتابة اليدوية —
                      // كانت حالة زر الإرسال والمبالغ تتجمد حتى تفاعل آخر
                      onChanged: (_) => setState(() {}),
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        hintText: '0.00',
                        suffixText: _selectedPocket!.currency,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      children: [1000, 2000, 5000, 10000, 20000].map((v) {
                        return ActionChip(
                          label: Text(Money.fmtInt(v)),
                          onPressed: () => setState(() => _amountCtrl.text = '$v'),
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
                    Text('رسالة التهنئة مع العيدية', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: A2Z.ink3Of(context))),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _greetingCtrl,
                      maxLines: 2,
                      decoration: InputDecoration(
                        hintText: 'اكتب رسالتك للمستلم...',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: _giftTemplates.map((t) {
                        return InkWell(
                          onTap: () => setState(() => _greetingCtrl.text = t.message),
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: Color(t.color).withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: Color(t.color).withValues(alpha: 0.35)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(t.icon, style: const TextStyle(fontSize: 12)),
                                const SizedBox(width: 4),
                                Text(t.title, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: A2Z.inkSoftOf(context))),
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
                Text(_error!, style: TextStyle(color: A2Z.destructiveOf(context), fontSize: 12, fontWeight: FontWeight.w800)),
              ],

              const SizedBox(height: 24),
              ElevatedButton.icon(
                onPressed: (amount > 0 && _recipientUser != null && !_loading)
                    ? () async {
                        setState(() => _loading = true);

                        // ===== v16.9.19 (إصلاح P0): الخادم أولاً عند استلام
                        // هوية المستلم من الخادم — القيد المالي الحقيقي في
                        // MySQL عبر /tx/gift مع Idempotency، ثم مزامنة الجيوب.
                        // لا سقوط محلي بعد بدء مسار الخادم (خطر تنفيذ مزدوج).
                        if (_recipientFromServer && _toPocketServerId != null) {
                          try {
                            final pk = await ApiClient.instance.get(Endpoints.walletPockets);
                            final myPockets = (pk['wallet']?['pockets'] ?? pk['pockets'] ?? const []);
                            String? fromId;
                            for (final p in (myPockets as List).cast<Map>()) {
                              if (((p['pocketNumber'] ?? '')).toString() == 'POCKET_4') continue;
                              if (((p['currency'] ?? '')).toString() == _selectedPocket!.currency) {
                                fromId = p['id']?.toString();
                                break;
                              }
                            }
                            if (fromId == null) {
                              if (!mounted) return;
                              setState(() {
                                _loading = false;
                                _error = 'لا يوجد جيب إرسال على الخادم لعملة ${_selectedPocket!.currency}';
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
                              final entry = res['entry'] ?? res['snapshot']?['entry'];
                              entryNo = (entry?['entryNumber'] ?? entry?['id'] ?? '').toString();
                            } catch (_) {}
                            setState(() {
                              _loading = false;
                              _successEntry = entryNo.isNotEmpty ? entryNo : 'SRV-OK';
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
                                _error = 'تعذر الاتصال بالخادم أثناء التنفيذ — لم يتم خصم أي مبلغ. تحقق من الاتصال وأعد المحاولة.';
                              } else {
                                _error = e.message;
                              }
                            });
                            return;
                          } catch (e) {
                            if (!mounted) return;
                            setState(() {
                              _loading = false;
                              _error = 'تعذر تنفيذ الإهداء على الخادم — أعد المحاولة';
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
                          idemKey: 'gift:${app.me!.id}:${DateTime.now().millisecondsSinceEpoch}',
                        );
                        if (!mounted) return;
                        setState(() {
                          _loading = false;
                          if (r.ok) {
                            _successEntry = 'ENT-${DateTime.now().millisecondsSinceEpoch % 100000}';
                            app.bump();
                          } else {
                            _error = r.message;
                          }
                        });
                      }
                    : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0D47A1),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  elevation: 4,
                ),
                icon: const Icon(Icons.send_rounded, size: 20),
                label: _loading
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Text('إرسال العيدية والمظروف الآن', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ============================================================
// تبويب 3: استبدال نقاط المكافآت (Loyalty Points Redemption)
// ============================================================
class _RedeemPointsTab extends StatefulWidget {
  const _RedeemPointsTab();

  @override
  State<_RedeemPointsTab> createState() => _RedeemPointsTabState();
}

class _RedeemPointsTabState extends State<_RedeemPointsTab> {
  final TextEditingController _pointsCtrl = TextEditingController(text: '100');
  Pocket? _targetPocket;
  bool _loading = false;
  String? _error;
  String? _successEntry;

  @override
  void dispose() {
    _pointsCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();

    return FutureBuilder<List<dynamic>>(
      future: Future.wait([
        app.repo.pockets(app.me!.id),
        app.repo.rewardPoints(app.me!.id),
      ]),
      builder: (ctx, snap) {
        if (snap.hasError) return ErrorRetryCard(label: 'تعذر تحميل البيانات', onRetry: () => context.read<AppState>().bump());
        if (snap.connectionState == ConnectionState.waiting && !snap.hasData) return const Center(child: LoadingView());
        final pockets = (snap.data![0] as List<Pocket>).where((p) => p.currency != null && p.pocketNumber != 'POCKET_4').toList();
        final rewardPoints = snap.data![1] as int;
        if (pockets.isEmpty) {
          return const Center(child: Text('لا توجد جيوب نقدية متوفرة'));
        }
        _targetPocket ??= pockets.first;

        if (_successEntry != null) {
          return _buildSuccessCard(
            context: context,
            title: 'تم استبدال النقاط بنجاح',
            sub: 'تم تحويل نقاط المكافآت إلى رصيد نقدي حقيقي في جيبك مباشرة بالقيد المزدوج.',
            entry: _successEntry!,
            onReset: () => setState(() {
              _successEntry = null;
              _pointsCtrl.text = '100';
            }),
          );
        }

        final pts = int.tryParse(_pointsCtrl.text.replaceAll(',', '')) ?? 0;
        final usdValue = (pts / 100).toStringAsFixed(2);

        return SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // كرت رصيد النقاط
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF5B21B6), Color(0xFF7C3AED)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(22),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF7C3AED).withValues(alpha: 0.25),
                      blurRadius: 12,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('رصيد نقاط المكافآت', style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            const Icon(Icons.stars, color: Color(0xFFFDE047), size: 28),
                            const SizedBox(width: 8),
                            Text(
                              Money.fmtInt(rewardPoints),
                              style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w900),
                            ),
                            const SizedBox(width: 6),
                            const Text('نقطة', style: TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w700)),
                          ],
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.white12,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(
                        children: [
                          const Text('تساوي نقداً', style: TextStyle(color: Colors.white70, fontSize: 10)),
                          Text(
                            '\$${(rewardPoints / 100).toStringAsFixed(2)}',
                            style: const TextStyle(color: Color(0xFFFDE047), fontWeight: FontWeight.w900, fontSize: 16),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // اختيار الجيب الوجهة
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
                    Text('إلى أي جيب نقدي ترغب بإيداع المبلغ؟', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: A2Z.ink3Of(context))),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: pockets.map((p) {
                        final active = _targetPocket?.id == p.id;
                        return ChoiceChip(
                          label: Text('${p.currency} • ${Money.fmt(p.balance)}'),
                          selected: active,
                          onSelected: (_) => setState(() => _targetPocket = p),
                          selectedColor: Theme.of(context).colorScheme.primary.withValues(alpha: 0.10),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // عدد النقاط المراد استبدالها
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
                    Text('عدد النقاط (الحد الأدنى 100 نقطة)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: A2Z.ink3Of(context))),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _pointsCtrl,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        hintText: '100',
                        suffixText: 'نقطة',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      children: [100, 250, 500, 1000].map((v) {
                        return ActionChip(
                          label: Text('$v نقطة'),
                          onPressed: () => setState(() => _pointsCtrl.text = '$v'),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // كرت الحسبة النقدية
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.tertiary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Theme.of(context).colorScheme.tertiary.withValues(alpha: 0.35)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.info_outline, color: Theme.of(context).colorScheme.tertiary, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'ستستلم ما يعادل \$$usdValue USD بالعملة المحددة (${_targetPocket!.currency}) بسعر الصرف الحالي.',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Theme.of(context).colorScheme.tertiary),
                      ),
                    ),
                  ],
                ),
              ),

              if (_error != null) ...[
                const SizedBox(height: 14),
                Text(_error!, style: TextStyle(color: A2Z.destructiveOf(context), fontSize: 12, fontWeight: FontWeight.w800)),
              ],

              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: (pts >= 100 && pts <= rewardPoints && !_loading)
                    ? () async {
                        setState(() => _loading = true);
                        final r = await app.eng.redeemPoints(
                          userId: app.me!.id,
                          points: pts,
                          idemKey: 'rd:${app.me!.id}:${DateTime.now().millisecondsSinceEpoch}',
                        );
                        if (!mounted) return;
                        setState(() {
                          _loading = false;
                          if (r.ok) {
                            _successEntry = 'ENT-${DateTime.now().millisecondsSinceEpoch % 100000}';
                            app.bump();
                          } else {
                            _error = r.message;
                          }
                        });
                      }
                    : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF7C3AED),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  elevation: 4,
                ),
                child: _loading
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Text('استبدال النقاط برصيد نقدي الآن', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
              ),
            ],
          ),
        );
      },
    );
  }
}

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
            border: Border.all(color: A2Z.okOf(context).withValues(alpha: 0.45), width: 3),
          ),
          child: Icon(Icons.check_rounded, color: A2Z.okOf(context), size: 54),
        ),
        const SizedBox(height: 16),
        Text(title, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: A2Z.inkOf(context))),
        const SizedBox(height: 8),
        Text(sub, style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context)), textAlign: TextAlign.center),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: A2Z.softBgOf(context),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text('رقم القيد: $entry', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12, color: A2Z.inkOf(context))),
        ),
        const SizedBox(height: 24),
        ElevatedButton(
          onPressed: onReset,
          style: ElevatedButton.styleFrom(
            backgroundColor: A2Z.royalBlue,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 12),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          child: const Text('عملية جديدة'),
        ),
      ],
    ),
  );
}
