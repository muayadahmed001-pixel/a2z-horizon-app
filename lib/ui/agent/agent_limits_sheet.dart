// ============================================================
// A2Z HORIZON — حدود الوكيل الذاتية وعمولاته (REQ صاحب التطبيق 30/11)
// «الوكيل يدخل حدود المتاح عنده للتغذية والاسترداد من صفحة الوكيل نفسه»
//   • AgentLimitsView: قراءة موحّدة لاستجابة /agent/my-limits
//     (limits[] لكل عملة + نسب العمولة + balances[] مع الحد الذاتي والمستخدم اليوم)
//   • AgentLimitsCard: بطاقة «حدودي المتاحة للعملاء» — المتاح للتغذية/الاسترداد
//     لكل عملة (يُحسب في العميل) + عمولتي + رسوم المنصة (قراءة فقط)
//   • showAgentLimitsSheet: ورقة ضبط الحدود اليومية (تغذية/استرداد/تسوية) لكل عملة
//     + نسب عمولة التغذية والاسترداد بسقف تفرضه الإدارة (لا يمكن أن تتجاوز 5%)
// ============================================================
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:provider/provider.dart';

import '../../core/constants.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../state/app_state.dart';
import '../common/premium.dart';
import '../common/sheets.dart';
import '../common/widgets.dart';
import '../customer/funding_hub.dart';

/// عملات البدء عندما لا توجد حدود محفوظة بعد
const List<String> kAgentDefaultCurrencies = ['YER', 'SAR', 'USD'];

/// سقف العمولة الافتراضي إن لم يُرسله الخادم (1% أو 1.5% و1% للمنصة و5% للوكيل سقف)
const double kAgentDefaultMaxFeePct = 5;

double _num(dynamic v) => double.tryParse('${v ?? ''}'.replaceAll(',', '')) ?? 0;

/// عرض مبلغ من نص الخادم مع رمز العملة (YER بلا كسور)
String _amt(dynamic v, String cur) => ServerAmt.withCur((v ?? '0').toString(), cur);

/// رسالة ودّية: الرسائل الخام الخادمية (ALL_CAPS) تُستبدل بنص مفهوم
String _friendly(String? raw, String fallback) {
  final m = (raw ?? '').trim();
  if (m.isEmpty) return fallback;
  if (m.contains('_') && RegExp(r'^[A-Z0-9_:\- ]+$').hasMatch(m)) return fallback;
  return m;
}

/// وصف «بماذا هو مقيّد؟» من إشارة الخادم المختصرة — null = لا وصف
String? _limitedByText(String? v) => switch ((v ?? '').toString().toUpperCase()) {
      'BALANCE' || 'POCKET' || 'CASH' => 'مقيّد برصيدك',
      'SELF_LIMIT' || 'SELF' || 'LIMIT' || 'DAILY' => 'مقيّد بحدك اليومي',
      _ => null,
    };

/// قراءة موحّدة لاستجابة /agent/my-limits — تُخزَّن مؤقتاً في حالة تبويب المحفظة
/// وتُمرَّر لبطاقة الحدود وبطاقة التسوية وورقة الضبط (بلا وميض عند الفتح)
class AgentLimitsView {
  final List<Map<String, dynamic>> limits;
  final List<Map<String, dynamic>> balances;
  final double feedFeePct;
  final double refundFeePct;
  final double platformFeePct;
  final double settlePlatformFeePct;
  final double maxAgentFeePct;

  /// العملات: اتحاد limits[] و balances[] بترتيب الظهور — أو الافتراضية YER/SAR/USD
  final List<String> currencies;

  const AgentLimitsView._({
    required this.limits,
    required this.balances,
    required this.feedFeePct,
    required this.refundFeePct,
    required this.platformFeePct,
    required this.settlePlatformFeePct,
    required this.maxAgentFeePct,
    required this.currencies,
  });

  factory AgentLimitsView.parse(Map<String, dynamic>? raw) {
    List<Map<String, dynamic>> rows(dynamic list) =>
        ((list as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final lim = rows(raw?['limits']);
    final bal = rows(raw?['balances']);
    final curs = <String>[];
    for (final l in lim) {
      final c = (l['currency'] ?? '').toString();
      if (c.isNotEmpty && !curs.contains(c)) curs.add(c);
    }
    for (final b in bal) {
      final c = (b['currency'] ?? '').toString();
      if (c.isNotEmpty && !curs.contains(c)) curs.add(c);
    }
    final maxPct = _num(raw?['maxAgentFeePct']);
    return AgentLimitsView._(
      limits: lim,
      balances: bal,
      feedFeePct: _num(raw?['feedFeePct']),
      refundFeePct: _num(raw?['refundFeePct']),
      platformFeePct: _num(raw?['platformFeePct']),
      settlePlatformFeePct: _num(raw?['settlePlatformFeePct']),
      maxAgentFeePct: maxPct > 0 ? maxPct : kAgentDefaultMaxFeePct,
      currencies: curs.isEmpty ? List.of(kAgentDefaultCurrencies) : curs,
    );
  }

  Map<String, dynamic>? limitFor(String cur) {
    for (final l in limits) {
      if ((l['currency'] ?? '').toString() == cur) return l;
    }
    return null;
  }

  Map<String, dynamic>? balanceFor(String cur) {
    for (final b in balances) {
      if ((b['currency'] ?? '').toString() == cur) return b;
    }
    return null;
  }

  double feedLimitFor(String cur) => _num(limitFor(cur)?['feedLimit']);
  double refundLimitFor(String cur) => _num(limitFor(cur)?['refundLimit']);
  double settleLimitFor(String cur) => _num(limitFor(cur)?['settleLimit']);

  /// رصيد التغذية (الجليبة) للعملة — 0 إن لم يوجد جيب
  double balanceForAmount(String cur) => _num(balanceFor(cur)?['balance']);

  /// المتاح للتغذية = الأصغر بين الرصيد والمتبقي من الحد الذاتي اليومي (الحد 0 = بلا حد ذاتي)
  double feedAvailableFor(String cur) {
    final b = balanceFor(cur);
    if (b == null) return 0;
    final balance = _num(b['balance']);
    final self = _num(b['selfLimit']);
    final used = _num(b['usedToday']);
    if (self <= 0) return math.max(0, balance);
    return math.max(0, math.min(balance, self - used));
  }

  /// المستخدم اليوم من الحد الذاتي للتغذية
  double feedUsedTodayFor(String cur) => _num(balanceFor(cur)?['usedToday']);

  /// الحد الذاتي للتغذية من صف الرصيد (0 = بلا حد ذاتي)
  double selfLimitFor(String cur) => _num(balanceFor(cur)?['selfLimit']);

  /// سبب التقييد من إشارة الخادم (limitedBy) — null = بلا وصف
  String? limitedByTextFor(String cur) => _limitedByText(balanceFor(cur)?['limitedBy']);

  /// المتاح للاسترداد = المتبقي من حد الاسترداد اليومي — null = غير محدود (الحد 0)
  double? refundAvailableFor(String cur) {
    final lim = refundLimitFor(cur);
    if (lim <= 0) return null;
    final used = _num(balanceFor(cur)?['refundUsedToday'] ?? 0);
    return math.max(0, lim - used);
  }
}

// ============================================================
// بطاقة «حدودي المتاحة للعملاء» — في تبويب المحفظة
// ============================================================
class AgentLimitsCard extends StatelessWidget {
  final AgentLimitsView? limits;
  final bool loading;
  final VoidCallback? onAdjust;
  final VoidCallback? onRetry;
  const AgentLimitsCard({super.key, this.limits, this.loading = false, this.onAdjust, this.onRetry});

  @override
  Widget build(BuildContext context) {
    final data = limits;
    if (data == null) {
      if (loading) return const SkeletonBox(height: 210, radius: 20);
      return PremiumAlert(
        type: PremiumAlertType.danger,
        title: 'تعذر جلب حدودك وعمولاتك',
        message: 'تحقق من اتصالك بالخادم ثم أعد المحاولة.',
        action: onRetry == null
            ? null
            : TextButton(
                onPressed: onRetry,
                child: const Text('إعادة المحاولة', style: TextStyle(fontWeight: FontWeight.w900)),
              ),
      );
    }
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final feedTint = isDark ? const Color(0xFF4ADE80) : const Color(0xFF2E7D32);
    final refundTint = isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309);

    return PremiumCard(
      padding: const EdgeInsets.all(14),
      radius: 20,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: cs.primary.withValues(alpha: isDark ? 0.18 : 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(Icons.tune_rounded, color: cs.primary, size: 20),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'حدودي المتاحة للعملاء',
                      style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, height: 1.3),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'ما يراه عملاؤك متاحاً منك اليوم في كل عملة',
                      style: TextStyle(fontSize: 10.5, height: 1.4),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          for (final cur in data.currencies)
            _LimitCurrencyRow(cur: cur, data: data, feedTint: feedTint, refundTint: refundTint),
          const SizedBox(height: 4),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text('عمولتي:', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900)),
              _PctChip(label: 'التغذية', pct: data.feedFeePct, color: cs.primary),
              _PctChip(label: 'الاسترداد', pct: data.refundFeePct, color: refundTint),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(Icons.lock_rounded, size: 14, color: cs.onSurfaceVariant),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'رسوم المنصة: ${pctText(data.platformFeePct)}% (من الإدارة) — سقف عمولتك ${pctText(data.maxAgentFeePct)}%',
                  style: TextStyle(fontSize: 10.5, color: cs.onSurfaceVariant, height: 1.45),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: onAdjust,
            style: OutlinedButton.styleFrom(
              foregroundColor: cs.primary,
              side: BorderSide(color: cs.primary.withValues(alpha: 0.4)),
              padding: const EdgeInsets.symmetric(vertical: 10),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            icon: const Icon(Icons.edit_rounded, size: 17),
            label: const Text('ضبط الحدود والعمولات', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5)),
          ),
        ],
      ),
    ).animate().fadeIn(duration: const Duration(milliseconds: 380)).slideY(begin: 0.06, end: 0, curve: Curves.easeOut);
  }
}

/// صف عملة واحد: المتاح للتغذية / المتاح للاسترداد + وصف الحد الذاتي
class _LimitCurrencyRow extends StatelessWidget {
  final String cur;
  final AgentLimitsView data;
  final Color feedTint;
  final Color refundTint;
  const _LimitCurrencyRow({required this.cur, required this.data, required this.feedTint, required this.refundTint});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final limitedBy = data.limitedByTextFor(cur);
    final feedAvail = data.feedAvailableFor(cur);
    final refundAvail = data.refundAvailableFor(cur);
    final self = data.selfLimitFor(cur);
    final used = data.feedUsedTodayFor(cur);
    final dim = feedAvail <= 0;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: A2Z.softBgOf(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: cs.outline.withValues(alpha: isDark ? 0.35 : 0.55)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(7)),
                child: Text(
                  cur,
                  textDirection: TextDirection.ltr,
                  style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900, color: cs.primary),
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  Currencies.names[cur] ?? cur,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: cs.onSurface),
                ),
              ),
              if (limitedBy != null)
                Text(limitedBy, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: cs.onSurfaceVariant)),
            ],
          ),
          const SizedBox(height: 10),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _AvailColumn(
                    label: 'المتاح للتغذية',
                    value: _amt(feedAvail, cur),
                    color: dim ? cs.onSurfaceVariant : feedTint,
                  ),
                ),
                VerticalDivider(width: 1, thickness: 1, color: cs.outline.withValues(alpha: 0.45)),
                const SizedBox(width: 10),
                Expanded(
                  child: _AvailColumn(
                    label: 'المتاح للاسترداد',
                    value: refundAvail == null ? 'غير محدود' : _amt(refundAvail, cur),
                    color: refundTint,
                    unlimited: refundAvail == null,
                  ),
                ),
              ],
            ),
          ),
          if (self > 0) ...[
            const SizedBox(height: 7),
            Text(
              'حدك اليومي للتغذية ${_amt(self, cur)} — استخدمت اليوم ${_amt(used, cur)}',
              style: TextStyle(fontSize: 10, color: cs.onSurfaceVariant, height: 1.4),
            ),
          ],
        ],
      ),
    );
  }
}

class _AvailColumn extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final bool unlimited;
  const _AvailColumn({required this.label, required this.value, required this.color, this.unlimited = false});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontSize: 10.5, color: cs.onSurfaceVariant, fontWeight: FontWeight.w700)),
        const SizedBox(height: 3),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text(
            // المبلغ رقمي (LTR) — «غير محدود» نص عربي باتجاه السياق
            value,
            textDirection: unlimited ? null : TextDirection.ltr,
            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14.5, color: color),
          ),
        ),
      ],
    );
  }
}

/// شارة نسبة صغيرة: «التغذية 1%»
class _PctChip extends StatelessWidget {
  final String label;
  final double pct;
  final Color color;
  const _PctChip({required this.label, required this.pct, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: color.withValues(alpha: 0.30)),
      ),
      child: Text(
        '$label ${pctText(pct)}%',
        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900, color: color),
      ),
    );
  }
}

// ============================================================
// الورقة: ضبط الحدود والعمولات
// ============================================================
void showAgentLimitsSheet(BuildContext context, {AgentLimitsView? initial, VoidCallback? onSaved}) {
  A2ZBottomSheet.show(
    context: context,
    title: 'ضبط الحدود والعمولات',
    subtitle: 'حدودك اليومية لكل عملة (0 = بلا حد ذاتي) وعمولتك بسقف الإدارة',
    titleIcon: Icons.tune_rounded,
    builder: (_) => _AgentLimitsSheet(initial: initial, onSaved: onSaved),
  );
}

/// نص أولي لحقل حد من نص الخادم — بلا فواصل لتوافق منسّق الإدخال
String _initialAmt(double v, String cur) =>
    v <= 0 ? '0' : ServerAmt.fmt(v.toStringAsFixed(2), cur: cur).replaceAll(',', '');

/// قراءة حد من حقل — null = غير صالح (سالب/غير رقم)
double? _parseLimit(String raw) {
  final t = raw.trim().replaceAll(',', '');
  if (t.isEmpty) return 0;
  final d = double.tryParse(t);
  if (d == null || d < 0 || !d.isFinite) return null;
  return d;
}

/// نص الحد المُرسل للخادم — YER أرقام صحيحة، وباقي العملات بمنزلتين كحد أقصى
String _limitToSend(double d, String cur) {
  if (Money.inputDecimals(cur) == 0) return d.round().toString();
  return d == d.truncateToDouble() ? d.toInt().toString() : d.toStringAsFixed(2);
}

class _AgentLimitsSheet extends StatefulWidget {
  final AgentLimitsView? initial;
  final VoidCallback? onSaved;
  const _AgentLimitsSheet({this.initial, this.onSaved});

  @override
  State<_AgentLimitsSheet> createState() => _AgentLimitsSheetState();
}

class _AgentLimitsSheetState extends State<_AgentLimitsSheet> {
  AgentLimitsView? _data;
  bool _loading = false;
  bool _saving = false;
  String? _loadError;
  final Map<String, TextEditingController> _feed = {};
  final Map<String, TextEditingController> _refund = {};
  final Map<String, TextEditingController> _settle = {};
  final _feedPctCtrl = TextEditingController();
  final _refundPctCtrl = TextEditingController();
  String? _feedPctError;
  String? _refundPctError;

  @override
  void initState() {
    super.initState();
    final init = widget.initial;
    if (init != null) {
      _apply(init);
    } else {
      _load();
    }
  }

  @override
  void dispose() {
    _disposeControllers();
    _feedPctCtrl.dispose();
    _refundPctCtrl.dispose();
    super.dispose();
  }

  void _disposeControllers() {
    for (final c in [..._feed.values, ..._refund.values, ..._settle.values]) {
      c.dispose();
    }
    _feed.clear();
    _refund.clear();
    _settle.clear();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final raw = await context.read<AppState>().fetchAgentMyLimits();
      if (!mounted) return;
      setState(() {
        _loading = false;
        _apply(AgentLimitsView.parse(raw));
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = 'تعذر جلب حدودك الحالية — تحقق من الاتصال ثم أعد المحاولة.';
      });
    }
  }

  /// تعبئة الحقول من بيانات الخادم (تُستدعى داخل setState أو initState)
  void _apply(AgentLimitsView v) {
    _disposeControllers();
    _data = v;
    for (final cur in v.currencies) {
      _feed[cur] = TextEditingController(text: _initialAmt(v.feedLimitFor(cur), cur));
      _refund[cur] = TextEditingController(text: _initialAmt(v.refundLimitFor(cur), cur));
      _settle[cur] = TextEditingController(text: _initialAmt(v.settleLimitFor(cur), cur));
    }
    _feedPctCtrl.text = pctText(v.feedFeePct);
    _refundPctCtrl.text = pctText(v.refundFeePct);
  }

  String? _validatePct(String raw, double max) {
    final t = raw.trim();
    if (t.isEmpty) return null;
    final d = double.tryParse(t);
    if (d == null || d < 0 || !d.isFinite) return 'أدخل نسبة صحيحة (صفر أو أكثر)';
    if (d > max) return 'لا يمكن أن تتجاوز ${pctText(max)}%';
    return null;
  }

  Future<void> _save() async {
    final data = _data;
    if (data == null || _saving) return;
    final maxPct = data.maxAgentFeePct;
    final fErr = _validatePct(_feedPctCtrl.text, maxPct);
    final rErr = _validatePct(_refundPctCtrl.text, maxPct);
    final badLimit = data.currencies.any((c) =>
        _parseLimit(_feed[c]?.text ?? '') == null ||
        _parseLimit(_refund[c]?.text ?? '') == null ||
        _parseLimit(_settle[c]?.text ?? '') == null);
    setState(() {
      _feedPctError = fErr;
      _refundPctError = rErr;
    });
    if (fErr != null || rErr != null) {
      toast(context, fErr ?? rErr!, error: true);
      return;
    }
    if (badLimit) {
      toast(context, 'أدخل مبالغ حدود صحيحة — 0 تعني بلا حد ذاتي', error: true);
      return;
    }
    setState(() => _saving = true);
    final limits = <Map<String, String>>[
      for (final c in data.currencies)
        {
          'currency': c,
          'feedLimit': _limitToSend(_parseLimit(_feed[c]!.text)!, c),
          'refundLimit': _limitToSend(_parseLimit(_refund[c]!.text)!, c),
          'settleLimit': _limitToSend(_parseLimit(_settle[c]!.text)!, c),
        },
    ];
    final feedPct = double.tryParse(_feedPctCtrl.text.trim()) ?? 0;
    final refundPct = double.tryParse(_refundPctCtrl.text.trim()) ?? 0;
    final r = await context.read<AppState>().saveAgentMyLimits(
          limits: limits,
          feedFeePct: pctText(feedPct),
          refundFeePct: pctText(refundPct),
        );
    if (!mounted) return;
    setState(() => _saving = false);
    toast(context, _friendly(r.message, r.ok ? 'حُفظت حدودك وعمولاتك' : 'تعذر الحفظ — تحقق من الاتصال'), error: !r.ok);
    if (r.ok) {
      widget.onSaved?.call();
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final data = _data;
    if (_loading && data == null) {
      return const Column(
        children: [
          SkeletonBox(height: 64, radius: 14),
          SizedBox(height: 12),
          SkeletonBox(height: 120, radius: 14),
          SizedBox(height: 12),
          SkeletonBox(height: 120, radius: 14),
        ],
      );
    }
    if (data == null) {
      return PremiumAlert(
        type: PremiumAlertType.danger,
        title: 'تعذر جلب حدودك',
        message: _loadError ?? 'تحقق من اتصالك بالخادم ثم أعد المحاولة.',
        action: TextButton(
          onPressed: _load,
          child: const Text('إعادة المحاولة', style: TextStyle(fontWeight: FontWeight.w900)),
        ),
      );
    }
    final maxPct = data.maxAgentFeePct;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // سقف العمولة من الإدارة
        PremiumAlert(
          type: PremiumAlertType.warning,
          title: 'لا يمكن أن تتجاوز ${pctText(maxPct)}%',
          message: 'عمولة التغذية والاسترداد معاً بسقف واحد تفرضه الإدارة — أي قيمة أعلى تُرفض قبل الحفظ.',
        ),
        const SizedBox(height: 10),
        HubInfoLine(
          icon: Icons.lock_rounded,
          text: 'رسوم المنصة: ${pctText(data.platformFeePct)}% (من الإدارة) — تُخصم فوق عمولتك ولا يمكن تعديلها من هنا.',
        ),
        const SizedBox(height: 12),

        // حدود كل عملة
        for (final cur in data.currencies) ...[
          HubSectionHeader('${Currencies.names[cur] ?? cur} ($cur)'),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: HubAmountField(controller: _feed[cur]!, currency: cur, label: 'حد التغذية اليومي'),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: HubAmountField(controller: _refund[cur]!, currency: cur, label: 'حد الاسترداد اليومي'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          HubAmountField(
            controller: _settle[cur]!,
            currency: cur,
            label: 'حد التسوية',
            helperText: '0 = بلا حد ذاتي — رسوم المنصة على التسوية ${pctText(data.settlePlatformFeePct)}% ويُقيد الصافي في جليبتك',
          ),
          const SizedBox(height: 14),
        ],

        // نسب العمولة
        const HubSectionHeader('عمولتي على العملات'),
        const SizedBox(height: 6),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _PctField(
                controller: _feedPctCtrl,
                label: 'عمولة التغذية %',
                errorText: _feedPctError,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _PctField(
                controller: _refundPctCtrl,
                label: 'عمولة الاسترداد %',
                errorText: _refundPctError,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'الحدود اليومية تُصفَّر مع بداية اليوم • 0 في أي حد = بلا حد ذاتي • الحدود تظهر لعملائك فور الحفظ',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 10.5, color: cs.onSurfaceVariant, height: 1.5),
        ),
        const SizedBox(height: 14),
        PremiumGradientButton(
          label: 'حفظ الحدود والعمولات',
          icon: Icons.save_rounded,
          busy: _saving,
          onPressed: _saving ? null : _save,
        ),
      ],
    );
  }
}

/// حقل نسبة مئوية (أرقام وفاصلة عشرية فقط) مع خطأ مضمّن
class _PctField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final String? errorText;
  const _PctField({required this.controller, required this.label, this.errorText});

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      textDirection: TextDirection.ltr,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[\d.]'))],
      style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 15),
      decoration: InputDecoration(
        labelText: label,
        suffixText: '%',
        errorText: errorText,
        errorMaxLines: 2,
        filled: true,
        fillColor: A2Z.softBgOf(context),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }
}
