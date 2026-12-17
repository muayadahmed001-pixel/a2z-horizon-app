// ============================================================
// A2Z HORIZON — شاشة إعدادات المنظومة والسياسات والحدود التشغيلية
// v16: القراءة والحفظ من الخادم حصرياً (admin/settings + admin/limits)
// نهاية الإعدادات الشبحية المحلية — نقطة الحقيقة الوحيدة هي الخادم
// التصميم على القالب المعتمد: نمط إعدادات الوكيل الاحترافي theme-aware
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';
import '../common/premium.dart';
import '../common/sheets.dart';

/// المفاتيح المسموح تعديلها من الواجهة — قائمة بيضاء حاسمة
const List<String> kEditableSettingKeys = [
  'vpn_required',
  'fee_market_pct',
  'fee_cashier_pct',
  'metal_lock_hours',
  'aml_threshold_usd',
];

/// تسميات عربية لحقول قواعد الحدود — الرموز الخامة (DAILY / VERIFIED / PER_TX…) لا تظهر للمدير
const Map<String, String> _kRulePeriodLabels = {
  'PER_TX': 'لكل عملية',
  'DAILY': 'يومياً',
  'WEEKLY': 'أسبوعياً',
  'MONTHLY': 'شهرياً',
  'YEARLY': 'سنوياً',
  'ALL_TIME': 'منذ الإنشاء',
};
const Map<String, String> _kRuleKycLabels = {
  'ANY': 'أي حالة',
  'NONE': 'غير موثق',
  'UNVERIFIED': 'غير موثق',
  'PENDING': 'بانتظار التوثيق',
  'SUBMITTED': 'توثيق قيد المراجعة',
  'VERIFIED': 'موثق',
  'REJECTED': 'توثيق مرفوض',
};
const Map<String, String> _kRuleOpLabels = {
  'WITHDRAW': 'سحب نقدي',
  'TRANSFER': 'تحويل',
  'DEPOSIT': 'إيداع',
  'CURRENCY_EXCHANGE': 'تبديل عملة',
  'METAL_BUY': 'شراء معدن',
  'METAL_SELL': 'بيع معدن',
  'FAMILY_FUND': 'تغذية عائلية',
  'PURCHASE': 'تسوق',
  'BILL_PAYMENT': 'دفع فاتورة',
};

String _periodLabel(dynamic p) {
  final s = p == null ? '' : '$p';
  if (s.isEmpty || s == 'null') return '—';
  return _kRulePeriodLabels[s] ?? s;
}

String _kycLabel(dynamic k) {
  final s = k == null ? '' : '$k';
  if (s.isEmpty || s == 'null') return 'أي حالة';
  return _kRuleKycLabels[s] ?? s;
}
String _ruleOpLabel(Map<String, dynamic> rule) {
  final l = (rule['operationLabel'] ?? '').toString();
  if (l.isNotEmpty) return l;
  return _kRuleOpLabels['${rule['operationType']}'] ?? 'عملية';
}

class AdminSystemSettingsView extends StatefulWidget {
  final VoidCallback? onBack;
  /// عرض «الحدود التشغيلية» قبل السياسات — عند القدوم من عنصر «الحدود» في الإعدادات
  final bool limitsFirst;

  const AdminSystemSettingsView({super.key, this.onBack, this.limitsFirst = false});

  @override
  State<AdminSystemSettingsView> createState() => _AdminSystemSettingsViewState();
}

class _AdminSystemSettingsViewState extends State<AdminSystemSettingsView> {
  bool _isLoading = true;
  String? _error;
  Map<String, String> _settings = {};
  List<Map<String, dynamic>> _rules = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    final app = context.read<AppState>();
    try {
      final settings = await app.adminFetchServerSettings();
      final rules = await app.adminFetchServerLimits();
      if (!mounted) return;
      setState(() {
        _settings = {for (final s in settings) '${s['key']}': '${s['value']}'};
        _rules = rules;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'تعذر جلب الإعدادات من الخادم — تحقق من الاتصال ثم أعد المحاولة';
        _isLoading = false;
      });
    }
  }

  String _valueOf(String key, String fallback) {
    final v = _settings[key];
    if (v == null || v.isEmpty) return fallback;
    return v;
  }

  // ==================== حفظ إعداد ====================
  Future<void> _saveSetting(String key, String value, {String? successMsg}) async {
    final app = context.read<AppState>();
    final r = await app.adminSetServerSetting(key, value);
    if (!mounted) return;
    toast(context, r.ok ? (successMsg ?? r.message) : r.message, error: !r.ok);
    if (r.ok) await _load();
  }

  // ==================== ورقة تعديل قيمة رقمية ====================
  Future<void> _editNumericSheet({
    required String title,
    required String sub,
    required String current,
    required double min,
    required double max,
    required String suffix,
    required String key,
    bool integer = false,
  }) async {
    final c = TextEditingController(text: current);
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: A2ZSheetBody(
          title: title,
          subtitle: sub,
          titleIcon: Icons.tune_rounded,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: c,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                textDirection: TextDirection.ltr,
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,4}'))],
                decoration: InputDecoration(
                  labelText: 'القيمة الجديدة ($suffix)',
                  filled: true,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'النطاق المسموح: $min — $max $suffix • الحفظ يُطبق فوراً على الخادم ويُسجل في التدقيق',
                style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(ctx)),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () {
                  final raw = c.text.trim().replaceAll(',', '');
                  final v = double.tryParse(raw);
                  Navigator.pop(ctx);
                  if (v == null || v < min || v > max) {
                    // QA: حدود النطاق بفواصل آلاف + رسالة واضحة
                    String rng(num x) => x == x.truncateToDouble() ? Money.fmtInt(x.toInt()) : x.toString();
                    toast(context, 'القيمة المدخلة غير صالحة — النطاق المسموح: ${rng(min)} إلى ${rng(max)} $suffix', error: true);
                    return;
                  }
                  final out = integer ? v.round().toString() : v.toString();
                  _saveSetting(key, out);
                },
                icon: const Icon(Icons.save_rounded, size: 18),
                label: const Text('حفظ على الخادم', style: TextStyle(fontWeight: FontWeight.w900)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ==================== تبديل VPN ====================
  // سياسة عامة تُلزم كل المستخدمين — تأكيد صريح قبل التبديل (كانت تتبدل بضغطة واحدة)
  Future<void> _toggleVpn(bool val) async {
    final ok = await A2ZDialogs.confirm(
      context,
      title: val ? 'تفعيل اشتراط VPN؟' : 'إلغاء اشتراط VPN؟',
      message: val
          ? 'سيُلزم كل مستخدمي التطبيق بالاتصال عبر VPN قبل المتابعة — يسري على كل الأجهزة فوراً.'
          : 'سيُسمح بالدخول المباشر بلا VPN لكل المستخدمين — يسري على كل الأجهزة فوراً.',
      confirmLabel: val ? 'تفعيل الاشتراط' : 'إلغاء الاشتراط',
      danger: !val,
      icon: Icons.vpn_lock_rounded,
    );
    if (!ok || !mounted) return;
    await _saveSetting(
      'vpn_required',
      val ? '1' : '0',
      successMsg: val ? 'فُعّل اشتراط VPN على الخادم — يسري على كل المستخدمين' : 'أُلغي اشتراط VPN على الخادم',
    );
  }

  // ==================== ورقة تعديل قاعدة حد ====================
  Future<void> _editLimitSheet(Map<String, dynamic> rule) async {
    final maxC = TextEditingController(text: '${rule['maxAmountUsd']}');
    final minC = TextEditingController(text: '${rule['minAmountUsd']}');
    bool active = rule['active'] == true;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: A2ZSheetBody(
            title: 'تعديل سقف تشغيلي',
            subtitle: '${_ruleOpLabel(rule)} • ${_periodLabel(rule['period'])}',
            titleIcon: Icons.linear_scale_rounded,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Theme.of(ctx).colorScheme.primary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'النطاق: ${rule['subjectType'] == 'MERCHANT' ? 'محافظ التجار' : (rule['subjectType'] == 'USER' ? 'محافظ العملاء' : 'عام')} • التوثيق: ${_kycLabel(rule['kycStatus'])} • الفترة: ${_periodLabel(rule['period'])} — السقف بالمكافئ الدولاري',
                    style: TextStyle(fontSize: 11, color: Theme.of(ctx).colorScheme.onSurface, height: 1.4),
                    textAlign: TextAlign.center,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: maxC,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  textDirection: TextDirection.ltr,
                  decoration: const InputDecoration(labelText: 'السقف الأعلى (USD)', filled: true, border: OutlineInputBorder()),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: minC,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  textDirection: TextDirection.ltr,
                  decoration: const InputDecoration(labelText: 'الحد الأدنى للعملية (USD) — 0 يعني بلا حد أدنى', filled: true, border: OutlineInputBorder()),
                ),
                const SizedBox(height: 10),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: active,
                  activeThumbColor: Theme.of(ctx).colorScheme.primary,
                  title: Text('القاعدة مفعّلة', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: A2Z.inkOf(ctx))),
                  onChanged: (v) => setS(() => active = v),
                ),
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: () {
                    final maxRaw = double.tryParse(maxC.text.trim().replaceAll(',', ''));
                    final minRaw = double.tryParse(minC.text.trim().replaceAll(',', ''));
                    Navigator.pop(ctx);
                    if (maxRaw == null || maxRaw <= 0) {
                      toast(context, 'السقف يجب أن يكون رقماً موجباً', error: true);
                      return;
                    }
                    if (minRaw != null && minRaw < 0) {
                      toast(context, 'الحد الأدنى لا يمكن أن يكون سالباً — اتركه فارغاً أو أدخل صفراً', error: true);
                      return;
                    }
                    if (minRaw != null && minRaw > maxRaw) {
                      toast(context, 'الحد الأدنى لا يمكن أن يتجاوز السقف', error: true);
                      return;
                    }
                    _saveLimit(rule, maxRaw.toStringAsFixed(2), minRaw?.toStringAsFixed(2), active);
                  },
                  icon: const Icon(Icons.save_rounded, size: 18),
                  label: const Text('حفظ القاعدة على الخادم', style: TextStyle(fontWeight: FontWeight.w900)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _saveLimit(Map<String, dynamic> rule, String max, String? min, bool active) async {
    final app = context.read<AppState>();
    final r = await app.adminUpdateServerLimit(
      id: '${rule['id']}',
      maxAmountUsd: max,
      minAmountUsd: min,
      active: active,
    );
    if (!mounted) return;
    toast(context, r.message, error: !r.ok);
    if (r.ok) await _load();
  }

  // ==================== الواجهة ====================
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: A2ZAppBar(title: 'إعدادات المنظومة والسياسات', subtitle: 'القراءة والحفظ من الخادم — تُطبق على كل الأجهزة فوراً'),
      body: _isLoading
          ? const LoadingView(label: 'جارٍ جلب إعدادات الخادم…')
          : _error != null
              ? _buildError(cs)
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      _buildServerBanner(cs),
                      const SizedBox(height: 16),
                      if (widget.limitsFirst) ...[
                        _buildLimitsSection(cs),
                        const SizedBox(height: 20),
                        _buildPoliciesSection(cs),
                      ] else ...[
                        _buildPoliciesSection(cs),
                        const SizedBox(height: 20),
                        _buildLimitsSection(cs),
                      ],
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
    );
  }

  Widget _buildError(ColorScheme cs) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.cloud_off_rounded, size: 44, color: A2Z.destructiveOf(context)),
            const SizedBox(height: 12),
            Text(
              _error ?? '',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: A2Z.inkSoftOf(context), height: 1.5),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('إعادة المحاولة'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildServerBanner(ColorScheme cs) {
    return PremiumCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(10)),
            child: Icon(Icons.cloud_done_rounded, color: cs.primary, size: 22),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('متصل بقاعدة الحقيقة الوحيدة', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: A2Z.inkOf(context))),
                const SizedBox(height: 2),
                Text(
                  'كل تعديل يُحفظ على الخادم ويُقيد في سجل التدقيق — لا إعدادات محلية من هذا الإصدار',
                  style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context), height: 1.4),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ==================== تبويب السياسات والرسوم ====================
  Widget _buildPoliciesSection(ColorScheme cs) {
    final vpn = _valueOf('vpn_required', '0') == '1' || _valueOf('vpn_required', '0') == 'true';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const PremiumSectionHead(
          icon: Icons.tune_rounded,
          title: 'السياسات والرسوم العامة',
          sub: 'اشتراط VPN • عمولات المنصة • أقفال الحماية • عتبة AML',
        ),
        PremiumCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            children: [
              // اشتراط VPN — مفتاح فوري
              SwitchListTile(
                value: vpn,
                activeThumbColor: cs.primary,
                secondary: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: vpn ? cs.primary.withValues(alpha: 0.10) : Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(Icons.vpn_lock_rounded, color: vpn ? cs.primary : Theme.of(context).colorScheme.onSurfaceVariant, size: 22),
                ),
                title: Text('اشتراط تفعيل VPN للعمل', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900, color: A2Z.inkOf(context))),
                subtitle: Text(
                  vpn ? 'مفعّل: يلزم كل المستخدمين باتصال آمن قبل المتابعة' : 'معطل: مسموح بالدخول المباشر',
                  style: TextStyle(fontSize: 10.5, color: vpn ? A2Z.okOf(context) : A2Z.ink3Of(context), fontWeight: FontWeight.w700),
                ),
                onChanged: (v) => _toggleVpn(v),
              ),
              Divider(height: 1, color: cs.outline.withValues(alpha: 0.5)),
              _policyTile(
                icon: Icons.percent_rounded,
                title: 'عمولة طلبات السوق الرقمية',
                sub: 'نسبة المنصة المقتطعة تلقائياً لحساب الخزينة عند التسليم',
                keyName: 'fee_market_pct',
                current: _valueOf('fee_market_pct', '5'),
                min: 0, max: 15, suffix: '%',
                tint: cs.primary,
              ),
              Divider(height: 1, color: cs.outline.withValues(alpha: 0.5)),
              _policyTile(
                icon: Icons.point_of_sale_rounded,
                title: 'رسوم كاشير نقاط البيع (POS)',
                sub: 'رسم تحصيل مبيعات الكاشير الرقمية من محافظ العملاء',
                keyName: 'fee_cashier_pct',
                current: _valueOf('fee_cashier_pct', '1'),
                min: 0, max: 5, suffix: '%',
                tint: A2Z.okOf(context),
              ),
              Divider(height: 1, color: cs.outline.withValues(alpha: 0.5)),
              _policyTile(
                icon: Icons.lock_clock_rounded,
                title: 'مدة قفل بيع الذهب والفضة',
                sub: 'المدة الإلزامية التي تمنع بيع المعدن بعد شرائه — حماية للمدخرات',
                keyName: 'metal_lock_hours',
                current: _valueOf('metal_lock_hours', '24'),
                min: 1, max: 72, suffix: 'ساعة',
                tint: A2Z.warnOf(context),
                integer: true,
              ),
              Divider(height: 1, color: cs.outline.withValues(alpha: 0.5)),
              _policyTile(
                icon: Icons.security_rounded,
                title: 'عتبة مراقبة غسل الأموال (AML)',
                sub: 'العمليات الفردية التي تتجاوز هذا المكافئ الدولاري تخضع للرقابة اللحظية',
                keyName: 'aml_threshold_usd',
                current: _valueOf('aml_threshold_usd', '5000'),
                min: 500, max: 10000, suffix: '\$',
                tint: A2Z.destructiveOf(context),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _policyTile({
    required IconData icon,
    required String title,
    required String sub,
    required String keyName,
    required String current,
    required double min,
    required double max,
    required String suffix,
    required Color tint,
    bool integer = false,
  }) {
    final cs = Theme.of(context).colorScheme;
    return PremiumListTile(
      icon: icon,
      iconTint: tint,
      title: title,
      sub: sub,
      trailing: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: cs.primary.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: cs.primary.withValues(alpha: 0.25)),
        ),
        child: Text(
          '$current $suffix',
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: cs.primary),
        ),
      ),
      onTap: () => _editNumericSheet(
        title: title,
        sub: 'القيمة الحالية: $current $suffix',
        current: current,
        min: min,
        max: max,
        suffix: suffix,
        key: keyName,
        integer: integer,
      ),
    );
  }

  // ==================== تبويب الحدود التشغيلية ====================
  Widget _buildLimitsSection(ColorScheme cs) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const PremiumSectionHead(
          icon: Icons.linear_scale_rounded,
          title: 'الحدود التشغيلية',
          sub: 'سقوف العمليات بالمكافئ الدولاري — حسب النوع والتوثيق والفترة',
        ),
        if (_rules.isEmpty)
          PremiumCard(
            padding: const EdgeInsets.all(18),
            child: Column(
              children: [
                Icon(Icons.inbox_rounded, size: 30, color: A2Z.ink3Of(context)),
                const SizedBox(height: 8),
                Text(
                  'لا قواعد حدود مسجلة على الخادم بعد',
                  style: TextStyle(fontSize: 12.5, color: A2Z.inkSoftOf(context), fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                Text(
                  'أنشئ قواعد الحدود عبر بذر النظام أو أضفها من الخادم مباشرة',
                  style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context)),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          )
        else
          PremiumCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: [
                for (int i = 0; i < _rules.length; i++) ...[
                  _limitTile(_rules[i]),
                  if (i < _rules.length - 1) Divider(height: 1, color: cs.outline.withValues(alpha: 0.5)),
                ],
              ],
            ),
          ),
      ],
    );
  }

  Widget _limitTile(Map<String, dynamic> rule) {
    final cs = Theme.of(context).colorScheme;
    final active = rule['active'] == true;
    final subject = rule['subjectType'] == 'MERCHANT'
        ? 'تجار'
        : (rule['subjectType'] == 'USER' ? 'عملاء' : 'عام');
    return PremiumListTile(
      icon: Icons.speed_rounded,
      iconTint: active ? cs.primary : Theme.of(context).colorScheme.onSurfaceVariant,
      title: '${_ruleOpLabel(rule)} — $subject',
      sub: 'الفترة: ${_periodLabel(rule['period'])} • التوثيق: ${_kycLabel(rule['kycStatus'])} • ${active ? 'مفعّلة' : 'معطلة'}',
      trailing: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            '${rule['maxAmountUsd']} \$',
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900, color: cs.primary),
          ),
          Text(
            'أدنى ${rule['minAmountUsd']} \$',
            style: TextStyle(fontSize: 9.5, color: A2Z.ink3Of(context)),
          ),
        ],
      ),
      onTap: () => _editLimitSheet(rule),
    );
  }
}
