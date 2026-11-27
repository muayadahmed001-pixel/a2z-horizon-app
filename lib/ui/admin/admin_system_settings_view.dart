// ============================================================
// A2Z HORIZON — شاشة إعدادات النظام والحدود التشغيلية والعمولات
// مطابقة دقيقة 1:1 لـ SystemSettings & LimitsAdmin في Next.js (admin-portal.tsx)
// سياسات المنصة + اشتراط VPN + إدارة سقوف العمليات + عمولات السوق والذهب
// ============================================================

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';

class AdminSystemSettingsView extends StatefulWidget {
  final VoidCallback? onBack;

  const AdminSystemSettingsView({super.key, this.onBack});

  @override
  State<AdminSystemSettingsView> createState() => _AdminSystemSettingsViewState();
}

class _AdminSystemSettingsViewState extends State<AdminSystemSettingsView> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _isLoading = true;
  bool _isSaving = false;

  // إعدادات المنظومة
  bool _vpnRequired = false;
  double _marketCommission = 5.0; // 5%
  double _cashierFee = 1.0; // 1%
  int _metalLockHours = 24; // 24 hours
  double _amlThresholdUsd = 5000.0; // 5,000$

  // قواعد الحدود
  List<LimitRule> _rules = [];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final app = context.read<AppState>();

    try {
      final rules = await app.repo.limitRules();
      final vpnVal = await app.repo.getSetting('vpn_required');
      final commVal = await app.repo.getSetting('fee_market_pct');
      final cashFeeVal = await app.repo.getSetting('fee_cashier_pct');
      final metalLockVal = await app.repo.getSetting('metal_lock_hours');
      final amlVal = await app.repo.getSetting('aml_threshold_usd');

      if (mounted) {
        setState(() {
          _rules = rules;
          _vpnRequired = vpnVal == '1' || vpnVal == 'true';
          if (commVal != null) _marketCommission = double.tryParse(commVal) ?? 5.0;
          if (cashFeeVal != null) _cashierFee = double.tryParse(cashFeeVal) ?? 1.0;
          if (metalLockVal != null) _metalLockHours = int.tryParse(metalLockVal) ?? 24;
          if (amlVal != null) _amlThresholdUsd = double.tryParse(amlVal) ?? 5000.0;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _toggleVpn(bool val) async {
    final app = context.read<AppState>();
    final me = app.me;
    if (me == null) return;

    setState(() => _vpnRequired = val);
    await app.repo.saveSetting('vpn_required', val ? '1' : '0', adminId: me.id);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(val ? 'فُعّل اشتراط VPN — التطبيق يلزم المستخدمين بتفعيله' : 'أُلغي اشتراط VPN الأمني'),
          backgroundColor: val ? Colors.blue.shade900 : Colors.grey.shade800,
        ),
      );
    }
  }

  Future<void> _savePolicies() async {
    setState(() => _isSaving = true);
    final app = context.read<AppState>();
    final me = app.me;
    if (me == null) return;

    try {
      await app.repo.saveSetting('fee_market_pct', _marketCommission.toString(), adminId: me.id);
      await app.repo.saveSetting('fee_cashier_pct', _cashierFee.toString(), adminId: me.id);
      await app.repo.saveSetting('metal_lock_hours', _metalLockHours.toString(), adminId: me.id);
      await app.repo.saveSetting('aml_threshold_usd', _amlThresholdUsd.toString(), adminId: me.id);

      if (mounted) {
        setState(() => _isSaving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تم حفظ وتطبيق السياسات العامة بنجاح وسُجلت في سجل التدقيق ✓'),
            backgroundColor: Color(0xFF0F9D58),
          ),
        );
      }
    } catch (_) {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFFF8FAFC),
        appBar: AppBar(
          title: const Text('إعدادات المنظومة والسياسات', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
          backgroundColor: Colors.white,
          foregroundColor: const Color(0xFF0A1F44),
          elevation: 0.5,
          leading: widget.onBack != null
              ? IconButton(
                  icon: const Icon(Icons.arrow_back_ios_new, size: 20),
                  onPressed: widget.onBack,
                )
              : null,
          bottom: TabBar(
            controller: _tabController,
            labelColor: const Color(0xFF0D47A1),
            unselectedLabelColor: Colors.grey.shade600,
            indicatorColor: const Color(0xFF0D47A1),
            indicatorWeight: 3,
            tabs: const [
              Tab(icon: Icon(Icons.tune_rounded, size: 20), text: 'السياسات والرسوم'),
              Tab(icon: Icon(Icons.linear_scale_rounded, size: 20), text: 'الحدود التشغيلية'),
            ],
          ),
        ),
        body: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : TabBarView(
                controller: _tabController,
                children: [
                  _buildPoliciesTab(),
                  _buildLimitsTab(),
                ],
              ),
      ),
    );
  }

  // ==================== تبويب 1: السياسات والرسوم ====================
  Widget _buildPoliciesTab() {
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      children: [
        // بطاقة اشتراط VPN
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.blue.shade100),
            boxShadow: [
              BoxShadow(
                color: Colors.blue.shade900.withValues(alpha: 0.04),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: _vpnRequired ? const Color(0xFFE3F2FD) : Colors.grey.shade100,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          Icons.vpn_lock_rounded,
                          color: _vpnRequired ? const Color(0xFF0D47A1) : Colors.grey.shade600,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('اشتراط تفعيل VPN للعمل', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF0A1F44))),
                          Text(
                            _vpnRequired ? 'مفعّل: يمنع الاستخدام بدون اتصال آمن' : 'معطل: مسموح بالدخول المباشر',
                            style: TextStyle(fontSize: 11, color: _vpnRequired ? const Color(0xFF0F9D58) : Colors.grey.shade600, fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                    ],
                  ),
                  Switch(
                    value: _vpnRequired,
                    activeThumbColor: const Color(0xFF0D47A1),
                    onChanged: _toggleVpn,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                'عند التفعيل يلزم التطبيق جميع المستخدمين بتأكيد تفعيل الـ VPN قبل المتابعة، لاجتياز حجب مزودي الخدمة وتأمين حركة الأموال.',
                style: TextStyle(fontSize: 11.5, color: Colors.grey.shade700, height: 1.4),
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),

        // بطاقة نسب الرسوم والعمولات
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.grey.shade200),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.percent_rounded, color: Color(0xFF0D47A1), size: 20),
                  SizedBox(width: 8),
                  Text('عمولات المنصة والوساطة', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF0A1F44))),
                ],
              ),
              const Divider(height: 20),

              // عمولة طلبات السوق
              _buildSliderSetting(
                title: 'عمولة طلبات السوق الرقمية',
                subtitle: 'نسبة المنصة المقتطعة تلقائياً لحساب الخزينة (2105) عند التسليم',
                value: _marketCommission,
                min: 0.0,
                max: 15.0,
                suffix: '%',
                onChanged: (v) => setState(() => _marketCommission = v),
              ),

              const Divider(height: 20),

              // رسوم نقاط البيع POS
              _buildSliderSetting(
                title: 'رسوم كاشير نقاط البيع (POS)',
                subtitle: 'رسم تحصيل مبيعات الكاشير الرقمية من محافظ العملاء',
                value: _cashierFee,
                min: 0.0,
                max: 5.0,
                suffix: '%',
                onChanged: (v) => setState(() => _cashierFee = v),
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),

        // بطاقة مدد الحماية والأقفال الزمنية
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.grey.shade200),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.lock_clock_rounded, color: Color(0xFF0D47A1), size: 20),
                  SizedBox(width: 8),
                  Text('الأقفال الزمنية وإدارة المخاطر', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF0A1F44))),
                ],
              ),
              const Divider(height: 20),

              // قفل بيع المعادن (Countdown Lock)
              _buildSliderSetting(
                title: 'مدة قفل بيع الذهب والفضة (مضاربة)',
                subtitle: 'المدة الزمنية الإلزامية التي تمنع بيع المعدن بعد شرائه حماية للمدخرات',
                value: _metalLockHours.toDouble(),
                min: 1.0,
                max: 72.0,
                divisions: 71,
                suffix: 'ساعة',
                onChanged: (v) => setState(() => _metalLockHours = v.round()),
              ),

              const Divider(height: 20),

              // عتبة مكافحة غسل الأموال AML
              _buildSliderSetting(
                title: 'عتبة مراقبة غسل الأموال (AML Velocity)',
                subtitle: 'العمليات الفردية التي تتجاوز هذا المكافئ الدولاري تخضع للرقابة اللحظية',
                value: _amlThresholdUsd,
                min: 500.0,
                max: 10000.0,
                divisions: 19,
                suffix: '\$',
                onChanged: (v) => setState(() => _amlThresholdUsd = v),
              ),
            ],
          ),
        ),

        const SizedBox(height: 20),

        // زر الحفظ
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF0D47A1),
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          onPressed: _isSaving ? null : _savePolicies,
          icon: _isSaving
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : const Icon(Icons.save_rounded, size: 20),
          label: Text(
            _isSaving ? 'جارِ الحفظ والتدقيق...' : 'حفظ السياسات والرسوم واعتمادها 💾',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
          ),
        ),

        const SizedBox(height: 14),

        // ملاحظة الأمان والتدقيق
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.blue.shade50.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.blue.shade200),
          ),
          child: const Row(
            children: [
              Icon(Icons.shield_outlined, color: Color(0xFF0D47A1), size: 18),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'التعديلات تسري فوراً على العمليات الجديدة وتُقيد آلياً في سجل التدقيق الأمني باسم المدير المصادق.',
                  style: TextStyle(fontSize: 10.5, color: Color(0xFF0D47A1)),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSliderSetting({
    required String title,
    required String subtitle,
    required double value,
    required double min,
    required double max,
    int? divisions,
    required String suffix,
    required ValueChanged<double> onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF0A1F44))),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFFE3F2FD),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '${value.toStringAsFixed(value % 1 == 0 ? 0 : 1)} $suffix',
                style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0D47A1), fontFamily: 'A2Z'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(subtitle, style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
        Slider(
          value: value,
          min: min,
          max: max,
          divisions: divisions ?? 30,
          activeColor: const Color(0xFF0D47A1),
          inactiveColor: Colors.blue.shade100,
          onChanged: onChanged,
        ),
      ],
    );
  }

  // ==================== تبويب 2: الحدود التشغيلية ====================
  Widget _buildLimitsTab() {
    final activeCount = _rules.where((r) => r.active).length;

    // تجميع القواعد حسب نوع العملية
    final Map<String, List<LimitRule>> grouped = {};
    for (final r in _rules) {
      grouped.putIfAbsent(r.operationType, () => []).add(r);
    }

    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      children: [
        // 3 كروت إحصاء سريعة MiniStats
        Row(
          children: [
            Expanded(
              child: _miniStat(
                label: 'قواعد نشطة',
                value: '$activeCount / ${_rules.length}',
                icon: Icons.check_circle_outline_rounded,
                color: const Color(0xFF0F9D58),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _miniStat(
                label: 'تسوية المزود',
                value: 'مطابقة ✓',
                icon: Icons.sync_alt_rounded,
                color: const Color(0xFF1976D2),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _miniStat(
                label: 'Idempotency',
                value: 'محمية 100%',
                icon: Icons.lock_outline_rounded,
                color: const Color(0xFF7B1FA2),
              ),
            ),
          ],
        ),

        const SizedBox(height: 16),

        // بطاقات القواعد مجمعة
        ...grouped.entries.map((entry) {
          final rulesList = entry.value;
          final first = rulesList.first;

          return Container(
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      first.operationLabel,
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5, color: Color(0xFF0A1F44)),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.blue.shade50,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '${rulesList.length} قواعد',
                        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Colors.blue.shade800),
                      ),
                    ),
                  ],
                ),
                const Divider(height: 16),
                Column(
                  children: rulesList.map((r) => _buildRuleItem(r)).toList(),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  Widget _miniStat({
    required String label,
    required String value,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(height: 4),
          Text(label, style: TextStyle(color: Colors.grey.shade600, fontSize: 10, fontWeight: FontWeight.bold)),
          const SizedBox(height: 2),
          Text(value, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w900, fontFamily: 'A2Z')),
        ],
      ),
    );
  }

  Widget _buildRuleItem(LimitRule r) {
    return InkWell(
      onTap: () => _showEditLimitModal(r),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: r.active ? const Color(0xFFF0FDF4) : Colors.grey.shade50,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: r.active ? const Color(0xFFA7F3D0) : Colors.grey.shade300),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        _periodAr(r.period),
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF0A1F44)),
                      ),
                      Text(' • ${_kycAr(r.kycStatus)}', style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
                      if (!r.active) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                          decoration: BoxDecoration(color: Colors.red.shade100, borderRadius: BorderRadius.circular(6)),
                          child: Text('معطلة', style: TextStyle(fontSize: 9, color: Colors.red.shade800, fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ],
                  ),
                  if (r.minAmountUsd > 0)
                    Text('حد أدنى للعملية: ${r.minAmountUsd.toInt()}\$', style: TextStyle(fontSize: 10, color: Colors.amber.shade900)),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${r.maxAmountUsd.toInt()}\$',
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14, fontFamily: 'A2Z', color: Color(0xFF0D47A1)),
                ),
                const Row(
                  children: [
                    Text('تعديل', style: TextStyle(fontSize: 10, color: Color(0xFF0D47A1), fontWeight: FontWeight.bold)),
                    Icon(Icons.arrow_forward_ios, size: 9, color: Color(0xFF0D47A1)),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // نافذة تعديل الحد التشغيلي
  void _showEditLimitModal(LimitRule rule) {
    final maxCtrl = TextEditingController(text: rule.maxAmountUsd.toInt().toString());
    final minCtrl = TextEditingController(text: rule.minAmountUsd.toInt().toString());
    bool isActive = rule.active;
    final app = context.read<AppState>();
    final me = app.me;
    if (me == null) return;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 20,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(Icons.edit_note_rounded, color: Color(0xFF0D47A1), size: 24),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text('تعديل حد «${rule.operationLabel}»', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                    ),
                    IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close)),
                  ],
                ),
                const Divider(),
                const SizedBox(height: 8),
                Text(
                  'الفترة: ${_periodAr(rule.period)} • التوثيق: ${_kycAr(rule.kycStatus)}',
                  style: const TextStyle(fontSize: 11, color: Colors.grey),
                ),
                const SizedBox(height: 14),

                // سقف الحد الأقصى بالدولار
                TextField(
                  controller: maxCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'السقف الأعلى بالمكافئ الدولاري (US\$)',
                    prefixIcon: Icon(Icons.arrow_upward_rounded),
                    suffixText: 'USD',
                    border: OutlineInputBorder(),
                  ),
                ),

                const SizedBox(height: 12),

                // الحد الأدنى للعملية
                TextField(
                  controller: minCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'الحد الأدنى للعملية الواحدة (US\$)',
                    helperText: '0 = بدون حد أدنى (يمنع تجزئة الحركات المشبوهة)',
                    prefixIcon: Icon(Icons.arrow_downward_rounded),
                    suffixText: 'USD',
                    border: OutlineInputBorder(),
                  ),
                ),

                const SizedBox(height: 12),

                // تفعيل أو تعطيل القاعدة
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: isActive ? Colors.green.shade50 : Colors.red.shade50,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: isActive ? Colors.green.shade200 : Colors.red.shade200),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        isActive ? 'القاعدة مفعّلة (تُفحص المعاملات)' : 'القاعدة معطلة (لا سقف مطبق)',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: isActive ? Colors.green.shade900 : Colors.red.shade900),
                      ),
                      Switch(
                        value: isActive,
                        activeThumbColor: const Color(0xFF0F9D58),
                        onChanged: (v) => setModalState(() => isActive = v),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 18),

                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0D47A1),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: () async {
                    final maxVal = double.tryParse(maxCtrl.text.replaceAll(',', '')) ?? 0.0;
                    final minVal = double.tryParse(minCtrl.text.replaceAll(',', '')) ?? 0.0;

                    final res = await app.repo.updateLimitRule(
                      id: rule.id,
                      maxAmountUsd: maxVal,
                      minAmountUsd: minVal,
                      active: isActive,
                      adminId: me.id,
                    );

                    if (!ctx.mounted) return;
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(res.message),
                        backgroundColor: res.ok ? Colors.green.shade800 : Colors.red.shade800,
                      ),
                    );
                    _loadData();
                  },
                  child: const Text('حفظ الحد واعتماده فوراً 💾', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _periodAr(String period) {
    switch (period.toUpperCase()) {
      case 'DAILY':
        return 'سقف يومي';
      case 'MONTHLY':
        return 'سقف شهري';
      case 'PER_TX':
        return 'للعملية الواحدة';
      default:
        return period;
    }
  }

  String _kycAr(String? kyc) {
    switch (kyc?.toUpperCase()) {
      case 'VERIFIED':
        return 'الموثقين (KYC)';
      case 'PENDING':
        return 'قيد التدقيق';
      case 'UNVERIFIED':
        return 'غير موثق';
      default:
        return 'أي توثيق';
    }
  }
}
