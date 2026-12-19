// ============================================================
// A2Z HORIZON — الضوابط والرقابة التشغيلية (Screen 18)
// مطابقة كاملة 1:1 مع Next.js (OpsFallbackAdmin + LimitsAdmin + SanctionsAdmin + RatesAdmin + HaltsAdmin)
// 0) احتياط الأدمن: إيقاف تغذية الحساب مؤقتاً (نقدي فقط) + سقوف التغذية/الاسترداد/التسوية/النقدي
// 1) الحدود وسقوف العمليات بالمكافئ الدولاري وفحص المعاملة
// 2) قائمة العقوبات وحظر العمليات مع التدقيق
// 3) أسعار الصرف والمعادن بالحساب التبادلي الحي
// 4) سجل التوقف وقاطع الدائرة وإعادة تشغيل النظام
// ============================================================

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/format.dart';
import '../../core/product_templates.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';

class AdminControlsView extends StatefulWidget {
  final VoidCallback? onBack;
  const AdminControlsView({super.key, this.onBack});

  @override
  State<AdminControlsView> createState() => _AdminControlsViewState();
}

class _AdminControlsViewState extends State<AdminControlsView> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('الضوابط والرقابة التشغيلية', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
        leading: widget.onBack != null
            ? IconButton(icon: const Icon(Icons.arrow_back), onPressed: widget.onBack)
            : null,
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          // v15.4.1: الألوان من tabBarTheme الموحد
          indicatorWeight: 3,
          tabs: const [
            Tab(text: 'احتياط التشغيل'),
            Tab(text: 'الحدود التشغيلية'),
            Tab(text: 'قائمة العقوبات'),
            Tab(text: 'أسعار الصرف والمعادن'),
            Tab(text: 'قاطع الدائرة والتوقف'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: const [
          _OpsFallbackTab(),
          _LimitsTab(),
          _SanctionsTab(),
          _RatesTab(),
          _HaltsTab(),
        ],
      ),
    );
  }
}

// ============================================================
// التبويب 1: الحدود التشغيلية (LimitsAdmin)
// ============================================================
class _LimitsTab extends StatefulWidget {
  const _LimitsTab();

  @override
  State<_LimitsTab> createState() => _LimitsTabState();
}

class _LimitsTabState extends State<_LimitsTab> {
  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();

    return RefreshIndicator(
      onRefresh: () async => app.bump(),
      child: FutureBuilder<List<dynamic>>(
        future: Future.wait([
          app.repo.limitRules(),
          app.repo.providerReconcileStats(),
          app.repo.idempotencyStats(),
        ]),
        builder: (context, snap) {
          if (!snap.hasData) return const LoadingView(label: 'جارٍ جلب الحدود التشغيلية…');
          final rules = snap.data![0] as List<LimitRule>;
          final recon = snap.data![1] as Map<String, Object?>;
          final idem = snap.data![2] as Map<String, int>;

          final activeCount = rules.where((r) => r.active).length;
          final matchedCount = (recon['confirmedIntentsCount'] as int?) ?? 0;

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // لافتة
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF0D47A1), Color(0xFF1976D2)],
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                  ),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    Icon(Icons.tune_rounded, size: 26, color: A2Z.primaryOf(context)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('الحدود التشغيلية — سقوف العمليات المالية', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13.5)),
                          SizedBox(height: 2),
                          Text(
                            'سقوف يومية وشهرية بالمكافئ الدولاري — تُفحص داخل معاملة القيد نفسها لمنع التجاوز بالتزامن',
                            style: TextStyle(color: Colors.white70, fontSize: 10.5),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // v16.14: قوالب المنتجات وحدود الصور — إعدادات النظام القابلة للتعديل
              const _ProductTemplatesCard(),

              const SizedBox(height: 14),

              // MiniStats
              Row(
                children: [
                  _statTile('قواعد نشطة', '$activeCount / ${rules.length}', '🎚️', A2Z.primaryOf(context)),
                  const SizedBox(width: 8),
                  _statTile('تسوية المزود', 'مطابقة ($matchedCount نية)', '🔗', A2Z.okOf(context)),
                  const SizedBox(width: 8),
                  _statTile('Idempotency', '${idem["completed"]} ناجح', '🔑', A2Z.primaryOf(context)),
                ],
              ),
              const SizedBox(height: 16),

              // قائمة القواعد
              ...rules.map((r) {
                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(color: r.active ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.45) : Theme.of(context).colorScheme.outline),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                r.operationLabel,
                                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: r.active ? A2Z.okSoftOf(context) : A2Z.badSoftOf(context),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                r.active ? 'مفعّلة' : 'معطلة',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  color: r.active ? A2Z.okOf(context) : A2Z.destructiveOf(context),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Text(
                              'الدورة: ${r.period == "DAILY" ? "يومي" : r.period == "MONTHLY" ? "شهري" : "لكل عملية"}',
                              style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context), fontWeight: FontWeight.w700),
                            ),
                            if (r.kycStatus != null) ...[
                              Text(' • التوثيق: ${r.kycStatus == "VERIFIED" ? "موثّق" : "غير موثّق"}', style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context), fontWeight: FontWeight.w700)),
                            ],
                            if (r.subjectType != null) ...[
                              Text(' • الكيان: ${r.subjectType == "MERCHANT" ? "تاجر" : "عميل"}', style: TextStyle(fontSize: 11, color: A2Z.primaryOf(context), fontWeight: FontWeight.w800)),
                            ],
                          ],
                        ),
                        const Divider(height: 18),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('السقف الأعلى المسموح:', style: TextStyle(fontSize: 10, color: A2Z.ink3Of(context), fontWeight: FontWeight.w700)),
                                Text('${Money.fmtInt(r.maxAmountUsd.round())}\$ أمريكي', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: A2Z.primaryOf(context))),
                              ],
                            ),
                            if (r.minAmountUsd > 0)
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text('الحد الأدنى للعملية:', style: TextStyle(fontSize: 10, color: A2Z.ink3Of(context), fontWeight: FontWeight.w700)),
                                  Text('${Money.fmtInt(r.minAmountUsd.round())}\$ (One Cash)', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: A2Z.warnOf(context))),
                                ],
                              ),
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: A2Z.softBgOf(context),
                                foregroundColor: A2Z.primaryOf(context),
                                elevation: 0,
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              ),
                              onPressed: () => _showEditLimitModal(context, r),
                              icon: const Icon(Icons.edit, size: 14),
                              label: const Text('تعديل الحد', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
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
      ),
    );
  }

  void _showEditLimitModal(BuildContext context, LimitRule r) {
    final app = context.read<AppState>();
    final maxCtrl = TextEditingController(text: r.maxAmountUsd.toStringAsFixed(0));
    final minCtrl = TextEditingController(text: r.minAmountUsd.toStringAsFixed(0));
    bool active = r.active;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setSheetState) {
          return Container(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 20,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
            ),
            decoration: BoxDecoration(
              color: A2Z.surfaceOf(context),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(width: 40, height: 4, decoration: BoxDecoration(color: A2Z.lineOf(context), borderRadius: BorderRadius.circular(2))),
                ),
                const SizedBox(height: 16),
                Text('تعديل حد «${r.operationLabel}»', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                const SizedBox(height: 2),
                Text('الدورة: ${r.period} • الحساب بالمكافئ الدولاري الموحد', style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context))),
                const SizedBox(height: 16),

                TextField(
                  controller: maxCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'السقف الأعلى بالمكافئ الدولاري (US\$)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
                ),
                const SizedBox(height: 12),

                TextField(
                  controller: minCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'الحد الأدنى للعملية الواحدة (US\$) — نمط One Cash',
                    helperText: '0 = بلا حد أدنى — يمنع تفتيت المبالغ الصغيرة',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14),
                ),
                const SizedBox(height: 12),

                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('القاعدة مفعّلة — تفحص كل عملية', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                  subtitle: Text('عند التعطيل لن يتم اعتراض العمليات بهذا السقف', style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context))),
                  value: active,
                  activeThumbColor: A2Z.okOf(context),
                  onChanged: (v) => setSheetState(() => active = v),
                ),
                const SizedBox(height: 16),

                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: A2Z.primaryOf(context),
                    foregroundColor: Theme.of(context).colorScheme.onPrimary,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: () async {
                    // QA: كان الإدخال الفارغ/الخاطئ يُحفظ بصمت بالقيمة القديمة مع رسالة نجاح
                    final maxVal = double.tryParse(maxCtrl.text.trim().replaceAll(',', ''));
                    final minTxt = minCtrl.text.trim().replaceAll(',', '');
                    final minVal = minTxt.isEmpty ? null : double.tryParse(minTxt);
                    if (maxVal == null || maxVal <= 0) {
                      toast(ctx, 'أدخل السقف الأعلى رقماً موجباً بالدولار', error: true);
                      return;
                    }
                    if (minTxt.isNotEmpty && minVal == null) {
                      toast(ctx, 'الحد الأدنى غير صالح — اتركه فارغاً أو أدخل رقماً', error: true);
                      return;
                    }
                    if (minVal != null && (minVal < 0 || minVal > maxVal)) {
                      toast(ctx, 'الحد الأدنى لا يمكن أن يكون سالباً ولا أن يتجاوز السقف', error: true);
                      return;
                    }
                    final minStored = minVal ?? r.minAmountUsd;
                    Navigator.pop(ctx);
                    final messenger = ScaffoldMessenger.of(context);
                    try {
                      final res = await app.repo.updateLimitRule(
                        id: r.id,
                        maxAmountUsd: maxVal,
                        minAmountUsd: minStored,
                        active: active,
                        adminId: app.me?.id ?? 1,
                      );
                      messenger.showSnackBar(SnackBar(content: Text(res.message), backgroundColor: A2Z.okOf(context)));
                      app.bump();
                    } catch (_) {
                      messenger.showSnackBar(SnackBar(content: Text('تعذر حفظ الضابط — تحقق من الاتصال وحاول مجدداً'), backgroundColor: A2Z.destructiveOf(context)));
                    }
                  },
                  child: const Text('حفظ الحد التشغيلي', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _statTile(String label, String value, String icon, Color col) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: A2Z.surfaceOf(context), borderRadius: BorderRadius.circular(12), border: Border.all(color: A2Z.lineOf(context))),
        child: Column(
          children: [
            Icon(SectionHead.iconForEmoji(icon), size: 20, color: col), // QA: أيقونة Material بدل إيموجي
            const SizedBox(height: 4),
            Text(value, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12, color: col), textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis),
            Text(label, style: TextStyle(fontSize: 9.5, color: A2Z.ink3Of(context), fontWeight: FontWeight.w700)),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// التبويب 2: قائمة العقوبات (SanctionsAdmin)
// ============================================================
class _SanctionsTab extends StatefulWidget {
  const _SanctionsTab();

  @override
  State<_SanctionsTab> createState() => _SanctionsTabState();
}

class _SanctionsTabState extends State<_SanctionsTab> {
  final _nameCtrl = TextEditingController();
  final _reasonCtrl = TextEditingController();

  @override
  void dispose() {
    _nameCtrl.dispose();
    _reasonCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();

    return RefreshIndicator(
      onRefresh: () async => app.bump(),
      child: FutureBuilder<List<Sanction>>(
        future: app.repo.sanctions(),
        builder: (context, snap) {
          if (!snap.hasData) return const LoadingView(label: 'جارٍ جلب قائمة العقوبات…');
          if (snap.hasError) return ErrorRetryCard(label: 'تعذر تحميل قائمة العقوبات', error: snap.error, onRetry: () => app.bump()); // QA: دوّار أبدي عند الخطأ
          final list = snap.data ?? [];

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // لافتة
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF991B1B), Color(0xFFDC2626)],
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                  ),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    Icon(SectionHead.iconForEmoji('🚫'), size: 26, color: A2Z.destructiveOf(context)),
                    SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('قائمة العقوبات والحظر المالي', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13.5)),
                          SizedBox(height: 2),
                          Text(
                            'كل اسم هنا يُحظر فوراً من أي عملية إيداع أو تحويل أو سحب — تُفحص القائمة قبل كل عملية',
                            style: TextStyle(color: Colors.white70, fontSize: 10.5),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // نموذج إضافة اسم للعقوبات
              Card(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: A2Z.destructiveOf(context).withValues(alpha: 0.35))),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text('إدراج شخص في قائمة العقوبات', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5)),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _nameCtrl,
                        decoration: const InputDecoration(labelText: 'الاسم الكامل (كما في الهوية)', border: OutlineInputBorder(), isDense: true),
                        style: const TextStyle(fontSize: 12),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _reasonCtrl,
                        decoration: const InputDecoration(labelText: 'سبب الإدراج (مثال: قرار هيئة الرقابة)', border: OutlineInputBorder(), isDense: true),
                        style: const TextStyle(fontSize: 12),
                      ),
                      const SizedBox(height: 12),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: A2Z.destructiveOf(context),
                          foregroundColor: Theme.of(context).colorScheme.onPrimary,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        onPressed: () => _confirmAdd(context),
                        icon: const Icon(Icons.block, size: 16),
                        label: const Text('إدراج في القائمة', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5)),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // قائمة المعاقبين
       const SectionHead(icon: '', title: 'الأسماء المحظورة حالياً', sub: 'تُفحص الأسماء والأرقام تلقائياً عند تنفيذ القيود'),
              if (list.isEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Center(
                      child: Column(
                        children: [
                          Icon(SectionHead.iconForEmoji('🛡️'), size: 32, color: A2Z.okOf(context)),
                          const SizedBox(height: 8),
                          const Text('القائمة نظيفة — لا أسماء محظورة حالياً', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13)),
                          const SizedBox(height: 2),
                          Text('كل عمليات المنصة تخضع للفحص التلقائي قبل التنفيذ', style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context))),
                        ],
                      ),
                    ),
                  ),
                )
              else
                ...list.map((s) {
                  return Card(
                    margin: const EdgeInsets.only(top: 8),
                    color: A2Z.badSoftOf(context),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: A2Z.destructiveOf(context).withValues(alpha: 0.35))),
                    child: ListTile(
                      leading: CircleAvatar(backgroundColor: A2Z.badSoftOf(context), child: Icon(SectionHead.iconForEmoji('🚫'), size: 16, color: A2Z.destructiveOf(context))),
                      title: Text(s.fullName.isNotEmpty ? s.fullName : s.phone, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13)),
                      subtitle: Text('${s.country} • السبب: ${s.reason}', style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context))),
                      trailing: TextButton(
                        style: TextButton.styleFrom(foregroundColor: A2Z.destructiveOf(context)),
                        onPressed: () => _confirmRemove(context, s),
                        child: const Text('إزالة', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 11.5)),
                      ),
                    ),
                  );
                }),
            ],
          );
        },
      ),
    );
  }

  void _confirmAdd(BuildContext context) {
    final name = _nameCtrl.text.trim();
    final reason = _reasonCtrl.text.trim();
    if (name.isEmpty) return;

    final app = context.read<AppState>();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تأكيد إدراج الاسم بالعقوبات'),
        content: Text('سيتم حظر «$name» من كل عمليات المنصة فوراً وتدوين العملية بسجل التدقيق.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: A2Z.destructiveOf(context), foregroundColor: Theme.of(context).colorScheme.onPrimary),
            onPressed: () async {
              Navigator.pop(ctx);
              final messenger = ScaffoldMessenger.of(context);
              try {
                final res = await app.repo.addSanction(
                  fullName: name,
                  reason: reason.isNotEmpty ? reason : 'قرار عقوبات رقابي',
                  adminId: app.me?.id ?? 1,
                );
                _nameCtrl.clear();
                _reasonCtrl.clear();
                messenger.showSnackBar(SnackBar(content: Text(res.message), backgroundColor: A2Z.okOf(context)));
                app.bump();
              } catch (_) {
                messenger.showSnackBar(SnackBar(content: Text('تعذر حفظ الضابط — تحقق من الاتصال وحاول مجدداً'), backgroundColor: A2Z.destructiveOf(context)));
              }
            },
            child: const Text('إدراج نهائي'),
          ),
        ],
      ),
    );
  }

  void _confirmRemove(BuildContext context, Sanction s) {
    final app = context.read<AppState>();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إزالة من قائمة العقوبات'),
        content: Text('هل تريد إزالة «${s.fullName.isNotEmpty ? s.fullName : s.phone}» من قائمة العقوبات واستعادة نشاطه؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: A2Z.okOf(context), foregroundColor: Theme.of(context).colorScheme.onPrimary),
            onPressed: () async {
              Navigator.pop(ctx);
              final messenger = ScaffoldMessenger.of(context);
              try {
                final res = await app.repo.removeSanction(s.id, app.me?.id ?? 1);
                messenger.showSnackBar(SnackBar(content: Text(res.message), backgroundColor: A2Z.okOf(context)));
                app.bump();
              } catch (_) {
                messenger.showSnackBar(SnackBar(content: Text('تعذر حفظ الضابط — تحقق من الاتصال وحاول مجدداً'), backgroundColor: A2Z.destructiveOf(context)));
              }
            },
            child: const Text('إزالة واستعادة الحساب'),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// التبويب 3: أسعار الصرف والمعادن (RatesAdmin)
// ============================================================
class _RatesTab extends StatefulWidget {
  const _RatesTab();

  @override
  State<_RatesTab> createState() => _RatesTabState();
}

class _RatesTabState extends State<_RatesTab> {
  String _fxFrom = 'USD';
  String _fxTo = 'YER';
  final _fxRateCtrl = TextEditingController(text: '530');

  String _metalType = 'GOLD';
  String _metalCur = 'YER';
  final _metalPriceCtrl = TextEditingController(text: '62000');

  @override
  void dispose() {
    _fxRateCtrl.dispose();
    _metalPriceCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();

    return RefreshIndicator(
      onRefresh: () async => app.bump(),
      child: FutureBuilder<List<dynamic>>(
        future: Future.wait([
          app.repo.allFxRates(),
          app.repo.allMetalPrices(),
        ]),
        builder: (context, snap) {
          if (!snap.hasData) return const LoadingView(label: 'جارٍ جلب الأسعار…');
          final rates = snap.data![0] as List<RateRow>;
          final metals = snap.data![1] as List<MetalPriceRow>;

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // كارت تحديث أسعار الصرف
              Card(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: A2Z.primaryOf(context).withValues(alpha: 0.35))),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Icon(SectionHead.iconForEmoji('💱'), size: 20, color: A2Z.primaryOf(context)),
                          SizedBox(width: 8),
                          Text('تحديث أسعار الصرف (FX)', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text('يُحدَّث بالاتجاهين — السعر العكسي يُحسب تلقائياً بدقة', style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context))),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: _fxFrom,
                              decoration: const InputDecoration(labelText: 'من عملة', border: OutlineInputBorder(), isDense: true),
                              items: const [
                                DropdownMenuItem(value: 'USD', child: Text('USD')),
                                DropdownMenuItem(value: 'YER', child: Text('YER')),
                                DropdownMenuItem(value: 'SAR', child: Text('SAR')),
                              ],
                              onChanged: (v) => setState(() => _fxFrom = v!),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: _fxTo,
                              decoration: const InputDecoration(labelText: 'إلى عملة', border: OutlineInputBorder(), isDense: true),
                              items: const [
                                DropdownMenuItem(value: 'YER', child: Text('YER')),
                                DropdownMenuItem(value: 'USD', child: Text('USD')),
                                DropdownMenuItem(value: 'SAR', child: Text('SAR')),
                              ],
                              onChanged: (v) => setState(() => _fxTo = v!),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _fxRateCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(labelText: 'سعر الصرف المعتمد', border: OutlineInputBorder(), isDense: true),
                        style: const TextStyle(fontWeight: FontWeight.w900),
                      ),
                      const SizedBox(height: 12),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(backgroundColor: A2Z.primaryOf(context), foregroundColor: Theme.of(context).colorScheme.onPrimary),
                        onPressed: () async {
                          final rVal = double.tryParse(_fxRateCtrl.text.trim().replaceAll(',', ''));
                          if (rVal == null || rVal <= 0) {
                            toast(context, 'أدخل سعر صرف موجباً أولاً', error: true); // QA: كان رجوعاً صامتاً
                            return;
                          }
                          final messenger = ScaffoldMessenger.of(context);
                          try {
                            final res = await app.repo.updateFxRate(
                              from: _fxFrom,
                              to: _fxTo,
                              rate: rVal,
                              adminId: app.me?.id ?? 1,
                            );
                            messenger.showSnackBar(SnackBar(content: Text(res.message), backgroundColor: A2Z.okOf(context)));
                            app.bump();
                          } catch (_) {
                            messenger.showSnackBar(SnackBar(content: Text('تعذر حفظ الضابط — تحقق من الاتصال وحاول مجدداً'), backgroundColor: A2Z.destructiveOf(context)));
                          }
                        },
                        child: const Text('تحديث سعر الصرف وحساب العكسي', style: TextStyle(fontWeight: FontWeight.w900)),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // كارت تحديث أسعار المعادن
              Card(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: A2Z.warnOf(context).withValues(alpha: 0.35))),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Icon(SectionHead.iconForEmoji('🪙'), size: 20, color: A2Z.primaryOf(context)),
                          SizedBox(width: 8),
                          Text('تحديث سعر غرام المعدن الرسمي', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text('سعر شراء وبيع الذهب والفضة لجميع محافظ المنصة', style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context))),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: _metalType,
                              decoration: const InputDecoration(labelText: 'المعدن', border: OutlineInputBorder(), isDense: true),
                              items: const [
                                DropdownMenuItem(value: 'GOLD', child: Text('ذهب عيار 24')),
                                DropdownMenuItem(value: 'SILVER', child: Text('فضة نقية')),
                              ],
                              onChanged: (v) => setState(() => _metalType = v!),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: _metalCur,
                              decoration: const InputDecoration(labelText: 'العملة', border: OutlineInputBorder(), isDense: true),
                              items: const [
                                DropdownMenuItem(value: 'YER', child: Text('YER')),
                                DropdownMenuItem(value: 'SAR', child: Text('SAR')),
                                DropdownMenuItem(value: 'USD', child: Text('USD')),
                              ],
                              onChanged: (v) => setState(() => _metalCur = v!),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _metalPriceCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(labelText: 'السعر للغرام الواحد', border: OutlineInputBorder(), isDense: true),
                        style: const TextStyle(fontWeight: FontWeight.w900),
                      ),
                      const SizedBox(height: 12),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(backgroundColor: A2Z.warnOf(context), foregroundColor: ThemeData.estimateBrightnessForColor(A2Z.warnOf(context)) == Brightness.dark ? Colors.white : Colors.black),
                        onPressed: () async {
                          final pVal = double.tryParse(_metalPriceCtrl.text.trim().replaceAll(',', ''));
                          if (pVal == null || pVal <= 0) {
                            toast(context, 'أدخل سعر الغرام رقماً موجباً أولاً', error: true); // QA: كان رجوعاً صامتاً
                            return;
                          }
                          final messenger = ScaffoldMessenger.of(context);
                          try {
                            final res = await app.repo.updateMetalPrice(
                              metalType: _metalType,
                              currency: _metalCur,
                              pricePerGram: pVal,
                              adminId: app.me?.id ?? 1,
                            );
                            messenger.showSnackBar(SnackBar(content: Text(res.message), backgroundColor: A2Z.okOf(context)));
                            app.bump();
                          } catch (_) {
                            messenger.showSnackBar(SnackBar(content: Text('تعذر حفظ الضابط — تحقق من الاتصال وحاول مجدداً'), backgroundColor: A2Z.destructiveOf(context)));
                          }
                        },
                        child: const Text('تحديث سعر المعدن', style: TextStyle(fontWeight: FontWeight.w900)),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // ملخص الأسعار المعمول بها الآن
       const SectionHead(icon: '', title: 'الأسعار السارية الآن في النظام', sub: 'تُسعَّر بها كل عمليات التبادل والشراء'),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text('أسعار الصرف الرسمية:', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: rates.map((r) {
                          return Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(color: A2Z.softBgOf(context), borderRadius: BorderRadius.circular(8)),
                            child: Text(
                              '${r.fromCurrency} → ${r.toCurrency}: ${r.rate >= 1 ? r.rate.toStringAsFixed(2) : r.rate.toStringAsFixed(5)}',
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, fontFamily: 'monospace'),
                            ),
                          );
                        }).toList(),
                      ),
                      const Divider(height: 20),
                      const Text('أسعار المعادن للغرام:', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: metals.map((m) {
                          return Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: m.metalType == 'GOLD' ? A2Z.warnSoftOf(context) : A2Z.softBgOf(context),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '${m.metalType == "GOLD" ? "ذهب" : "فضة"} (${m.currency}): ${Money.fmt((m.pricePerGram * 100).round(), cur: m.currency)}',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: m.metalType == 'GOLD' ? A2Z.warnOf(context) : A2Z.inkSoftOf(context),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

// ============================================================
// التبويب 4: سجل التوقف وقاطع الدائرة (HaltsAdmin)
// ============================================================
class _HaltsTab extends StatelessWidget {
  const _HaltsTab();

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();

    return RefreshIndicator(
      onRefresh: () async => app.bump(),
      child: FutureBuilder<List<Map<String, Object?>>>(
        future: app.repo.systemHalts(),
        builder: (context, snap) {
          if (!snap.hasData) return const LoadingView(label: 'جارٍ جلب سجل التوقف…');
          if (snap.hasError) return ErrorRetryCard(label: 'تعذر تحميل سجل التوقفات', error: snap.error, onRetry: () => app.bump()); // QA: دوّار أبدي عند الخطأ
          final halts = snap.data ?? [];

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // لافتة
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF0D47A1), Color(0xFF1976D2)],
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                  ),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    Icon(SectionHead.iconForEmoji('🛑'), size: 26, color: A2Z.destructiveOf(context)),
                    SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('سجل قاطع الدائرة وحالات التوقف', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13.5)),
                          SizedBox(height: 2),
                          Text(
                            'أي فشل في أي فحص رقابي يوقف النظام فوراً لحماية الأمانات — السجلات خالدة ولا تُمحى',
                            style: TextStyle(color: Colors.white70, fontSize: 10.5),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              if (halts.isEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
                    child: Column(
                      children: [
                        Icon(SectionHead.iconForEmoji('🟢'), size: 38, color: A2Z.okOf(context)),
                        const SizedBox(height: 12),
                        const Text('لا حالات توقف — قاطع الدائرة سليم والنظام يعمل بنجاح', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
                        const SizedBox(height: 4),
                        Text('لم يتم تسجيل أي تعليق أو خرق محاسبي في دفتر الأستاذ', style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context))),
                      ],
                    ),
                  ),
                )
              else
                ...halts.map((h) {
                  final isResolved = (h['isResolved'] as int? ?? 0) == 1;
                  final checkName = (h['checkName'] as String?) ?? 'فحص رقابي';
                  final details = (h['details'] as String?) ?? '';
                  final createdAt = (h['createdAt'] as String?) ?? '';
                  final hid = h['id'] as int;

                  return Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    color: isResolved ? A2Z.surfaceOf(context) : A2Z.badSoftOf(context),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(color: isResolved ? A2Z.lineOf(context) : A2Z.destructiveOf(context).withValues(alpha: 0.35)),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
               Text(isResolved ? '✔' : '', style: const TextStyle(fontSize: 18)),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(checkName, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5)),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: isResolved ? A2Z.okSoftOf(context) : A2Z.badSoftOf(context),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  isResolved ? 'معالَج' : 'توقف نشط',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    color: isResolved ? A2Z.okOf(context) : A2Z.destructiveOf(context),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(details, style: TextStyle(fontSize: 11.5, color: A2Z.inkSoftOf(context))),
                          const SizedBox(height: 6),
                          Text('التاريخ: ${createdAt.split("T").first}', style: TextStyle(fontSize: 10, color: A2Z.ink3Of(context))),
                          if (!isResolved) ...[
                            const SizedBox(height: 10),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(backgroundColor: A2Z.destructiveOf(context), foregroundColor: Theme.of(context).colorScheme.onPrimary),
                              onPressed: () async {
                                final messenger = ScaffoldMessenger.of(context);
                                try {
                                  final res = await app.repo.resolveHalt(hid, 'معالجة يدوية من مركز القيادة', app.me?.id ?? 1);
                                  messenger.showSnackBar(SnackBar(content: Text(res.message), backgroundColor: A2Z.okOf(context)));
                                  app.bump();
                                } catch (_) {
                                  messenger.showSnackBar(SnackBar(content: Text('تعذر حفظ الضابط — تحقق من الاتصال وحاول مجدداً'), backgroundColor: A2Z.destructiveOf(context)));
                                }
                              },
                              child: const Text('معالجة التوقف وإعادة التشغيل', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12)),
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                }),
            ],
          );
        },
      ),
    );
  }
}

// ============================================================
// التبويب 0: احتياط التشغيل (REQ العميل 2/12)
// «أعمل احتياطك بالأدمن — تقدر توقف تغذية الحساب مؤقتاً وتخليها نقدي
// فقط، وتعمل سقف للعمليات النقدية خاصة لكل متجر، وسقف لعمليات
// التغذية خاص لكل مستخدم، وكذلك الاسترداد والتسوية»
// التنفيذ على الخادم: src/lib/engine/ops-guard.ts — هنا لوحة التحكم
// ============================================================
class _OpsFallbackTab extends StatefulWidget {
  const _OpsFallbackTab();

  @override
  State<_OpsFallbackTab> createState() => _OpsFallbackTabState();
}

class _OpsFallbackTabState extends State<_OpsFallbackTab> {
  bool _loading = true;
  String? _error;

  bool _topupEnabled = true;
  final Map<String, TextEditingController> _capCtrls = {
    'TOPUP_CAP_PER_USER_DAILY_USD': TextEditingController(),
    'REDEEM_CAP_PER_USER_DAILY_USD': TextEditingController(),
    'MERCHANT_SETTLE_CAP_PER_STORE_DAILY_USD': TextEditingController(),
    'AGENT_SETTLE_CAP_DAILY_USD': TextEditingController(),
    'POS_CASH_SALE_CAP_PER_STORE_DAILY': TextEditingController(),
  };
  bool _saving = false;

  static const Map<String, String> _capLabels = {
    'TOPUP_CAP_PER_USER_DAILY_USD': 'سقف التغذية اليومي لكل مستخدم',
    'REDEEM_CAP_PER_USER_DAILY_USD': 'سقف الاسترداد اليومي لكل مستخدم',
    'MERCHANT_SETTLE_CAP_PER_STORE_DAILY_USD': 'سقف التسوية اليومي لكل متجر',
    'AGENT_SETTLE_CAP_DAILY_USD': 'سقف تسوية الوكيل اليومي',
    'POS_CASH_SALE_CAP_PER_STORE_DAILY': 'سقف المبيعات النقدية اليومي لكل متجر',
  };
  static const Map<String, String> _capHints = {
    'TOPUP_CAP_PER_USER_DAILY_USD': 'مكافئ دولار — مثال: 200',
    'REDEEM_CAP_PER_USER_DAILY_USD': 'مكافئ دولار — مثال: 150',
    'MERCHANT_SETTLE_CAP_PER_STORE_DAILY_USD': 'مكافئ دولار — مثال: 1000',
    'AGENT_SETTLE_CAP_DAILY_USD': 'مكافئ دولار — مثال: 2000',
    'POS_CASH_SALE_CAP_PER_STORE_DAILY': 'بعملة المتجر نفسها — مثال: 150000',
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in _capCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final app = context.read<AppState>();
      final settings = await app.adminFetchServerSettings();
      final map = {for (final s in settings) '${s['key']}': '${s['value']}'};
      if (!mounted) return;
      setState(() {
        final raw = (map['OPS_TOPUP_ENABLED'] ?? 'true').trim().toLowerCase();
        _topupEnabled = raw != 'false' && raw != '0' && raw != 'no';
        for (final key in _capCtrls.keys) {
          final v = double.tryParse(map[key] ?? '') ?? 0;
          _capCtrls[key]!.text = v == 0 ? '0' : _prettyNum(v);
        }
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'تعذر جلب الإعدادات من الخادم — تحقق من الاتصال ثم أعد المحاولة';
        _loading = false;
      });
    }
  }

  String _prettyNum(double v) => v == v.truncateToDouble() ? v.toInt().toString() : v.toString();

  Future<void> _toggleTopup(bool enabled) async {
    setState(() => _topupEnabled = enabled);
    try {
      final app = context.read<AppState>();
      final res = await app.adminSetServerSetting('OPS_TOPUP_ENABLED', enabled ? 'true' : 'false');
      if (!mounted) return;
      if (res.ok) {
        A2ZToast.success(
          context,
          enabled
              ? 'أُعيدت تغذية الحساب — كل القنوات تعمل الآن'
              : 'أُوقفت تغذية الحساب مؤقتاً — الدفع نقدي فقط (احتياط مفعل)',
        );
      } else {
        setState(() => _topupEnabled = !enabled);
        A2ZToast.error(context, res.message);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _topupEnabled = !enabled);
      A2ZToast.error(context, 'فشل الحفظ على الخادم — أعد المحاولة');
    }
  }

  Future<void> _saveCaps() async {
    setState(() => _saving = true);
    try {
      final app = context.read<AppState>();
      for (final entry in _capCtrls.entries) {
        final v = double.tryParse(entry.value.text.trim().replaceAll(',', '')) ?? 0;
        if (v < 0) throw 'السقوف لا تقبل قيماً سالبة';
        final res = await app.adminSetServerSetting(entry.key, v.toString());
        if (!res.ok) throw res.message;
      }
      if (!mounted) return;
      A2ZToast.success(context, 'حُفظت السقوف اليومية — تُفحص داخل معاملة كل عملية');
    } catch (e) {
      if (!mounted) return;
      A2ZToast.error(context, e is String ? e : 'فشل حفظ السقوف — تحقق من القيم والاتصال');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13)),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('إعادة المحاولة'),
            ),
          ],
        ),
      );
    }

    final cs = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // ===== 1) قاطع التغذية (نقدي فقط) =====
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: _topupEnabled ? A2Z.okSoftOf(context) : A2Z.badSoftOf(context),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: _topupEnabled ? A2Z.okOf(context).withValues(alpha: 0.5) : A2Z.destructiveOf(context).withValues(alpha: 0.5),
              width: 1.4,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: cs.surface,
                      borderRadius: BorderRadius.circular(13),
                      border: Border.all(color: A2Z.lineOf(context)),
                    ),
                    child: Icon(
                      _topupEnabled ? Icons.savings_rounded : Icons.do_not_disturb_on_rounded,
                      color: _topupEnabled ? A2Z.okOf(context) : A2Z.destructiveOf(context),
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _topupEnabled ? 'تغذية الحساب مفعّلة' : 'التغذية موقوفة — نقدي فقط',
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 14.5,
                            color: _topupEnabled ? A2Z.okOf(context) : A2Z.destructiveOf(context),
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          _topupEnabled
                              ? 'الوكلاء والبنك والمحافظ الإلكترونية يستقبلون التغذية طبيعياً'
                              : 'كل قنوات التغذية مرفوضة فوراً: طلب الوكيل، البنك، المحفظة، الإيداع المباشر — والبيع والدفع نقدي',
                          style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context), height: 1.5),
                        ),
                      ],
                    ),
                  ),
                  Switch(
                    value: !_topupEnabled,
                    activeThumbColor: A2Z.destructiveOf(context),
                    onChanged: (v) => _toggleTopup(!v),
                  ),
                ],
              ),
              if (!_topupEnabled) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  decoration: BoxDecoration(
                    color: cs.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: A2Z.lineOf(context)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.info_outline_rounded, size: 15, color: A2Z.warnOf(context)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'احتياط حي: العميل يرى لافتة «التغذية موقوفة — الدفع نقدي فقط» في مركز التغذية فوراً',
                          style: TextStyle(fontSize: 10.5, color: A2Z.inkSoftOf(context), height: 1.5),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 18),

        // ===== 2) السقوف اليومية =====
        Row(
          children: [
            Icon(Icons.speed_rounded, size: 18, color: cs.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'السقوف اليومية (احتياط الأدمن)',
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: A2Z.inkOf(context)),
              ),
            ),
            Text(
              '0 = بلا سقف',
              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: A2Z.ink3Of(context)),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'تُفحص داخل معاملة كل عملية على الخادم: التغذية والاسترداد لكل مستخدم، والتسوية والنقدي لكل متجر/وكيل — بالمكافئ الدولاري الموحد (عدا سقف المبيعات النقدية بعملة المتجر).',
          style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context), height: 1.6),
        ),
        const SizedBox(height: 12),
        ..._capCtrls.keys.map((key) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: TextField(
                controller: _capCtrls[key],
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                textAlign: TextAlign.right,
                style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w800, fontSize: 14),
                decoration: InputDecoration(
                  labelText: _capLabels[key],
                  hintText: _capHints[key],
                  helperText: 'اكتب 0 لتعطيل السقف تماماً',
                  prefixIcon: const Icon(Icons.shield_outlined, size: 20),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                ),
              ),
            )),
        const SizedBox(height: 6),
        FilledButton.icon(
          onPressed: _saving ? null : _saveCaps,
          style: FilledButton.styleFrom(
            backgroundColor: cs.primary,
            foregroundColor: cs.onPrimary,
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
          icon: _saving
              ? SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: cs.onPrimary))
              : const Icon(Icons.save_rounded, size: 19),
          label: Text(_saving ? 'جارٍ الحفظ…' : 'حفظ السقوف اليومية'),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: A2Z.warnSoftOf(context),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: A2Z.warnOf(context).withValues(alpha: 0.4)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.lock_clock_rounded, size: 16, color: A2Z.warnOf(context)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'كل تغيير هنا يسجل في سجل التدقيق (SYSTEM_SETTING_SET) باسم حسابك — والسقوف تعمل بلا إعادة تشغيل وتنطبق فوراً على كل البوابات.',
                  style: TextStyle(fontSize: 10.5, color: A2Z.inkSoftOf(context), height: 1.6),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}


/// v16.14 بطاقة قوالب إدخال المنتجات — حدود الصور لكل نشاط تجاري تُعدَّل
/// من إعدادات النظام (مفتاح photos متبوعاً بمعرف النشاط) ولا تُثبَّت في الكود.
/// حدود الملابس 6 والأحذية 4 والأثاث 8 و360°… والأنشطة الجديدة تُضاف
/// كسجل بيانات في محرك القوالب دون كود واجهة جديد.
class _ProductTemplatesCard extends StatefulWidget {
  const _ProductTemplatesCard();

  @override
  State<_ProductTemplatesCard> createState() => _ProductTemplatesCardState();
}

class _ProductTemplatesCardState extends State<_ProductTemplatesCard> {
  Map<String, String>? _settings;

  Future<void> _load() async {
    final app = context.read<AppState>();
    final settings = await app.repo.systemSettingsAll();
    if (!mounted) return;
    setState(() => _settings = settings);
  }

  Future<void> _setLimit(String kind, int value) async {
    final app = context.read<AppState>();
    await app.repo.setSystemSetting('photos.$kind', value.toString());
    if (!mounted) return;
    toast(context, 'حد صور «$kind» أصبح $value صورة');
    _load();
  }

  @override
  void initState() {
    super.initState();
    Future.microtask(_load);
  }

  @override
  Widget build(BuildContext context) {
    final settings = _settings ?? const {};
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: A2Z.lineOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.category_rounded, size: 20, color: A2Z.primaryOf(context)),
              const SizedBox(width: 8),
              Expanded(
                child: Text('قوالب إدخال المنتجات — حدود الصور لكل نشاط', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.inkOf(context))),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text('عدد الصور المسموح لكل نشاط — قابلة للتعديل فوراً ويسري على كل المتاجر', style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context))),
          const SizedBox(height: 10),
          for (final t in kProductTemplates)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  Text(t.emoji, style: const TextStyle(fontSize: 16)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      t.label,
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: A2Z.inkOf(context)),
                    ),
                  ),
                  Text(
                    t.axes.isEmpty ? 'بلا تشكيلات' : 'تشكيلات: ${t.axes.map((a) => a.label).join('×')}',
                    style: TextStyle(fontSize: 9.5, color: A2Z.ink3Of(context)),
                  ),
                  const SizedBox(width: 10),
                  IconButton(
                    // QA: كان compact (هدف ~32dp) → 44dp
                    tooltip: 'تقليل حد الصور',
                    style: IconButton.styleFrom(fixedSize: const Size(44, 44), minimumSize: const Size(44, 44), padding: const EdgeInsets.all(10)),
                    icon: const Icon(Icons.remove_circle_outline_rounded, size: 20),
                    onPressed: () {
                      final cur = photoLimitForTemplate(t.id, settings);
                      if (cur > 1) _setLimit(t.id, cur - 1);
                    },
                  ),
                  Text(
                    '${photoLimitForTemplate(t.id, settings)}',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: A2Z.primaryOf(context)),
                  ),
                  IconButton(
                    tooltip: 'زيادة حد الصور',
                    style: IconButton.styleFrom(fixedSize: const Size(44, 44), minimumSize: const Size(44, 44), padding: const EdgeInsets.all(10)),
                    icon: const Icon(Icons.add_circle_outline_rounded, size: 20),
                    onPressed: () {
                      final cur = photoLimitForTemplate(t.id, settings);
                      if (cur < 12) _setLimit(t.id, cur + 1);
                    },
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
