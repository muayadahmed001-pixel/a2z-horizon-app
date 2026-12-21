// ============================================================
// A2Z HORIZON — واجهة خيارات الإضافات والتخصيص (Modifiers)
// شاشة مستقلة مخصصة لزر "الإضافات" في لوحة إدارة التاجر
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/format.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';
import '../../core/theme.dart';

/// صيغة عربية سليمة للعدد مع الكلمة (نفس منطق بوابة التاجر): 1 → one • 2 → two • 3-10 → "$n few" • غير ذلك → "$n many"
String _countAr(int n, {required String one, required String two, required String few, required String many}) {
  if (n == 1) return one;
  if (n == 2) return two;
  if (n >= 3 && n <= 10) return '$n $few';
  return '$n $many';
}

class MerchantModifiersView extends StatefulWidget {
  final int? storeId;
  const MerchantModifiersView({super.key, this.storeId});

  @override
  State<MerchantModifiersView> createState() => _MerchantModifiersViewState();
}

class _MerchantModifiersViewState extends State<MerchantModifiersView> {
  int? _activeStoreId;

  @override
  void initState() {
    super.initState();
    _activeStoreId = widget.storeId;
  }

  void _showAddModifierModal(BuildContext context, List<Store> stores) {
    final app = context.read<AppState>();
    final titleCtrl = TextEditingController();
    final priceCtrl = TextEditingController(text: '300');
    String selectedCat = 'إضافات';
    int? selectedStoreId = _activeStoreId ?? (stores.isNotEmpty ? stores.first.id : null);
    bool saving = false; // v16.18.4 (QA): منع الضغط المزدوج أثناء الحفظ

    final categories = ['إضافات', 'تغليف', 'أحجام', 'نكهات', 'عام'];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setMState) => Container(
          height: MediaQuery.of(ctx).size.height * 0.75,
          decoration: BoxDecoration(
            color: A2Z.surfaceOf(ctx),
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 44,
                    height: 4,
                    decoration: BoxDecoration(color: A2Z.lineOf(ctx), borderRadius: BorderRadius.circular(4)),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Icon(Icons.tune_rounded, color: A2Z.primaryOf(ctx), size: 24),
                    const SizedBox(width: 8),
                    Text('إضافة خيار تخصيص جديد', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: A2Z.inkOf(ctx))),
                  ],
                ),
                const SizedBox(height: 6),
                Text('تتيح الإضافات للمتسوق تخصيص طلبه مثل التغليف والنكهات', style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(ctx))),
                const Divider(height: 24),

                if (stores.isNotEmpty) ...[
                  const Text('المتجر / الفرع:', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<int?>(
                    initialValue: selectedStoreId,
                    decoration: InputDecoration(
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    ),
                    items: stores.map((s) => DropdownMenuItem<int?>(value: s.id, child: Text(s.name))).toList(),
                    onChanged: (v) => setMState(() => selectedStoreId = v),
                  ),
                  const SizedBox(height: 14),
                ],

                TextField(
                  controller: titleCtrl,
                  decoration: InputDecoration(
                    labelText: 'اسم الإضافة أو الخيار *',
                    hintText: 'مثال: تغليف هدايا فاخر أو صوص خاص',
                    prefixIcon: Icon(Icons.edit_note_rounded, color: A2Z.primaryOf(context)),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
                const SizedBox(height: 12),

                DropdownButtonFormField<String>(
                  initialValue: selectedCat,
                  decoration: InputDecoration(
                    labelText: 'تصنيف الإضافة',
                    prefixIcon: Icon(Icons.category_outlined, color: A2Z.primaryOf(context)),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  items: categories.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
                  onChanged: (v) {
                    if (v != null) setMState(() => selectedCat = v);
                  },
                ),
                const SizedBox(height: 12),

                // v16.18.4 (QA): أرقام فقط (لا سالب ولا نص) + تحقق من السعر عند الحفظ
                TextField(
                  controller: priceCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(8)],
                  decoration: InputDecoration(
                    labelText: 'سعر الإضافة الإضافي (ر.ي)',
                    hintText: '300 (أدخل 0 إذا كان مجانياً)',
                    prefixIcon: Icon(Icons.attach_money_rounded, color: A2Z.primaryOf(context)),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
                const SizedBox(height: 22),

                FilledButton.icon(
                  // v16.18.4 (QA): تعطيل الزر أثناء الحفظ لمنع التكرار + مؤشر انتظار + بلا رموز
                  onPressed: saving
                      ? null
                      : () async {
                          final title = titleCtrl.text.trim();
                          if (title.isEmpty) {
                            toast(ctx, 'يرجى كتابة اسم الإضافة', error: true);
                            return;
                          }
                          final sid = selectedStoreId;
                          if (sid == null) {
                            toast(ctx, 'يرجى اختيار المتجر', error: true);
                            return;
                          }
                          final riyals = int.tryParse(priceCtrl.text.trim());
                          if (riyals == null || riyals < 0) {
                            toast(ctx, 'أدخل سعراً صحيحاً بالريال — 0 تعني مجاني', error: true);
                            return;
                          }
                          setMState(() => saving = true);
                          final extraPriceVal = riyals * 100;

                          final res = await app.repo.createModifier(
                            storeId: sid,
                            title: title,
                            extraPrice: extraPriceVal,
                            category: selectedCat,
                          );

                          if (!ctx.mounted) return;
                          if (!res.ok) {
                            setMState(() => saving = false);
                            toast(ctx, res.message, error: true);
                            return;
                          }
                          Navigator.pop(ctx);
                          toast(context, res.message);
                          setState(() {});
                          app.bump();
                        },
                  icon: saving
                      ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Theme.of(context).colorScheme.onPrimary))
                      : const Icon(Icons.check_circle_rounded),
                  label: const Text('حفظ وإتاحة الخيار للمتسوقين', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
                  style: FilledButton.styleFrom(
                    backgroundColor: A2Z.primaryOf(context),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final me = app.me;
    if (me == null) {
      return const Scaffold(body: Center(child: Text('يرجى تسجيل الدخول أولاً')));
    }

    return Scaffold(
      // v16.18.4 (QA): عنوان عربي خالص (كان فيه «(Modifiers)» إنجليزية)
      appBar: A2ZAppBar(title: 'خيارات الإضافات والتخصيص'),
      floatingActionButton: FutureBuilder<List<Store>>(
        future: app.repo.myStores(me.id),
        builder: (context, snap) {
          final stores = snap.data ?? [];
          return FloatingActionButton.extended(
            onPressed: () => _showAddModifierModal(context, stores),
            backgroundColor: A2Z.primaryOf(context),
            foregroundColor: Theme.of(context).colorScheme.onPrimary,
            icon: const Icon(Icons.add),
            label: const Text('إضافة خيار جديد', style: TextStyle(fontWeight: FontWeight.w800)),
          );
        },
      ),
      body: FutureBuilder<List<dynamic>>(
        future: Future.wait([
          app.repo.myStores(me.id),
        ]),
        builder: (context, snap) {
          // دورة 23: كان الفشل يترك LoadingView للأبد (لا فرع hasError أصلاً) — الآن
          // بطاقة الخطأ المعتمدة مع زر إعادة المحاولة يعيد إنشاء المستقبل بإعادة البناء.
          if (snap.hasError) {
            return ErrorRetryCard(
              label: 'تعذر تحميل المتاجر وخيارات التخصيص',
              error: '${snap.error}',
              onRetry: () => setState(() {}),
            );
          }
          if (!snap.hasData) {
            return const LoadingView(label: 'جارٍ جلب خيارات الإضافات…');
          }

          final stores = snap.data![0] as List<Store>;
          final activeStore = _activeStoreId != null
              ? stores.firstWhere((s) => s.id == _activeStoreId, orElse: () => stores.first)
              : (stores.isNotEmpty ? stores.first : null);

          if (activeStore == null) {
            return const Center(child: Text('لا يوجد متجر نشط'));
          }

          return FutureBuilder<List<ProductModifier>>(
            future: app.repo.storeModifiers(activeStore.id),
            builder: (context, mSnap) {
              // دورة 23: فشل تشكيلات المتجر كان يظهر «لا توجد خيارات» (بيانات
              // ?? قائمة فارغة) بلا تمييز عن الفارغ الحقيقي — الآن بطاقة خطأ
              // مع إعادة المحاولة، وانتظار يظهر دواراً بدل ومضة حالة الفراغ.
              if (mSnap.hasError) {
                return ErrorRetryCard(
                  label: 'تعذر تحميل خيارات تخصيص المتجر',
                  error: '${mSnap.error}',
                  onRetry: () => setState(() {}),
                );
              }
              if (mSnap.connectionState == ConnectionState.waiting && !mSnap.hasData) {
                return const LoadingView(label: 'جارٍ جلب خيارات المتجر…');
              }
              final modifiers = mSnap.data ?? [];
              final activeCount = modifiers.where((m) => m.active == 1).length;

              return ListView(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                children: [
                  // 1) محدد الفرع
                  if (stores.length > 1) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                      decoration: BoxDecoration(
                        color: A2Z.surfaceOf(context),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: A2Z.lineOf(context)),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<int>(
                          isExpanded: true,
                          value: activeStore.id,
                          items: stores.map((s) {
                            return DropdownMenuItem<int>(
                              value: s.id,
                              child: Row(
                                children: [
                                  Icon(Icons.storefront_rounded, size: 18, color: A2Z.primaryOf(context)),
                                  const SizedBox(width: 8),
                                  Text('${s.name} (${s.isBranch ? "فرع" : "المركز الرئيسي"})',
                                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                                ],
                              ),
                            );
                          }).toList(),
                          onChanged: (val) {
                            if (val != null) setState(() => _activeStoreId = val);
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],

                  // 2) مؤشرات الإضافات
                  Row(
                    children: [
                      Expanded(
                        child: _buildMetric(
                          title: 'إجمالي الخيارات',
                          value: Money.fmtInt(modifiers.length),
                          subtitle: 'خيارات مسجلة',
                          icon: Icons.tune_rounded,
                          color: A2Z.primaryOf(context),
                          bgColor: A2Z.infoSoftOf(context),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _buildMetric(
                          title: 'المتاحة للطلب',
                          // v16.18.4 (QA): صياغة عربية للعدد + فواصل آلاف
                          value: '${Money.fmtInt(activeCount)} ${_countAr(activeCount, one: 'مفعلة', two: 'مفعلتان', few: 'مفعلات', many: 'مفعلة')}',
                          subtitle: 'تظهر للمتسوقين',
                          icon: Icons.check_circle_outline_rounded,
                          color: A2Z.okOf(context),
                          bgColor: A2Z.okSoftOf(context),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // 3) عنوان القائمة
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('خيارات التخصيص للمتجر:', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14.5, color: A2Z.inkSoftOf(context))),
                      // v16.18.4 (QA): صياغة عربية للعدد + فواصل آلاف
                      Text('${Money.fmtInt(modifiers.length)} ${_countAr(modifiers.length, one: 'خيار واحد', two: 'خياران', few: 'خيارات', many: 'خياراً')}',
                          style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context), fontWeight: FontWeight.bold)),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // 4) بطاقات الإضافات
                  if (modifiers.isEmpty)
                    Container(
                      margin: const EdgeInsets.symmetric(vertical: 24),
                      padding: const EdgeInsets.all(32),
                      decoration: BoxDecoration(
                        // v16.18.4 (QA): ألوان السمة بدل الأبيض الثابت (وضع داكن)
                        color: A2Z.surfaceOf(context),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: A2Z.lineOf(context)),
                      ),
                      child: Column(
                        children: [
                          Icon(Icons.tune_rounded, size: 48, color: A2Z.mutedOf(context)),
                          const SizedBox(height: 12),
                          Text('لا توجد خيارات تخصيص حتى الآن', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: A2Z.inkOf(context))),
                          const SizedBox(height: 6),
                          Text('اضغط على «إضافة خيار جديد» لإضافة تغليف هدايا، نكهات إضافية، أو أحجام خاصة.',
                              textAlign: TextAlign.center, style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context))),
                        ],
                      ),
                    )
                  else
                    ...modifiers.map((m) => _buildModifierCard(context, app, m)),
                  const SizedBox(height: 60),
                ],
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildMetric({
    required String title,
    required String value,
    required String subtitle,
    required IconData icon,
    required Color color,
    required Color bgColor,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(title, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: color)),
              Icon(icon, color: color, size: 18),
            ],
          ),
          const SizedBox(height: 6),
          Text(value, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: color)),
          const SizedBox(height: 2),
          Text(subtitle, style: TextStyle(fontSize: 9.5, color: color.withValues(alpha: 0.8))),
        ],
      ),
    );
  }

  Widget _buildModifierCard(BuildContext context, AppState app, ProductModifier m) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        // v16.18.4 (QA): ألوان السمة بدل الأبيض الثابت (وضع داكن)
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: A2Z.lineOf(context)),
        boxShadow: [
          BoxShadow(
            color: A2Z.inkOf(context).withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: A2Z.primaryOf(context).withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(Icons.tune_rounded, color: A2Z.primaryOf(context), size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    // v16.18.4 (QA): Expanded لمنع overflow مع الأسماء الطويلة
                    Expanded(
                      child: Text(
                        m.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: A2Z.inkOf(context)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: A2Z.softBgOf(context),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(m.category, style: TextStyle(fontSize: 10, color: A2Z.ink3Of(context), fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  m.extraPrice > 0 ? '+${Money.fmt(m.extraPrice)} ر.ي' : 'مجاني',
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 13,
                    color: m.extraPrice > 0 ? A2Z.primaryOf(context) : A2Z.okOf(context),
                  ),
                ),
              ],
            ),
          ),
          Switch(
            value: m.active == 1,
            activeThumbColor: A2Z.primaryOf(context),
            onChanged: (val) async {
              await app.repo.toggleModifier(m.id, val);
              setState(() {});
              app.bump();
            },
          ),
          IconButton(
            onPressed: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (dCtx) => AlertDialog(
                  title: const Text('حذف الخيار'),
                  content: Text('هل أنت متأكد من حذف خيار (${m.title})؟'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(dCtx, false), child: const Text('إلغاء')),
                    FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: A2Z.destructiveOf(context)),
                      onPressed: () => Navigator.pop(dCtx, true),
                      child: const Text('نعم، احذف'),
                    ),
                  ],
                ),
              );
              if (ok == true) {
                await app.repo.deleteModifier(m.id);
                if (!context.mounted) return;
                toast(context, 'تم حذف الخيار «${m.title}»');
                setState(() {});
                app.bump();
              }
            },
            icon: Icon(Icons.delete_outline_rounded, color: A2Z.destructiveOf(context), size: 20),
            tooltip: 'حذف الخيار',
          ),
        ],
      ),
    );
  }
}
