// ============================================================
// A2Z HORIZON — واجهة الخصومات وقسائم التخفيض (إدارة كاملة)
// شاشة مستقلة مخصصة لزر "الخصومات والقسائم" في لوحة إدارة التاجر
// v16.20 — نموذج إنشاء كامل: نوع الخصم (نسبة/مبلغ ثابت)، الحد الأدنى،
// الحد الأقصى، حدود الاستخدام (كلي/لكل زبون)، مدة الصلاحية
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/format.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';
import '../../core/theme.dart';
import 'server_coupons_view.dart';

/// وضع مزدوج: الجلسة الخادمية = المصدر الكنسي (coupons-list/save/delete)
/// وبدونها تظل الشاشة تعمل بالمحرك المحلي كما هي.
class MerchantCouponsManagementView extends StatefulWidget {
  final int? storeId;
  const MerchantCouponsManagementView({super.key, this.storeId});

  @override
  State<MerchantCouponsManagementView> createState() => _MerchantCouponsManagementViewState();
}

class _MerchantCouponsManagementViewState extends State<MerchantCouponsManagementView> {
  int? _activeStoreId;
  // future مخزن + حالة خطأ مرئية (نمط شقيقاته من الشاشات)
  Future<List<dynamic>>? _load;

  @override
  void initState() {
    super.initState();
    _activeStoreId = widget.storeId;
    _reload();
  }

  void _reload() {
    final app = context.read<AppState>();
    final me = app.me;
    if (me == null || _activeStoreId == null) {
      _load = Future.value(<dynamic>[<Store>[], <Coupon>[]]);
      return;
    }
    _load = Future.wait([
      app.repo.myStores(me.id),
      app.repo.storeCoupons(_activeStoreId!),
    ]);
  }

  // ============ نموذج إنشاء قسيمة (نموذج كامل بقواعد v16.20) ============
  void _showAddCouponModal(BuildContext context, List<Store> stores) {
    final app = context.read<AppState>();
    final codeCtrl = TextEditingController();
    final titleCtrl = TextEditingController();
    final percentCtrl = TextEditingController(text: '15');
    final amountCtrl = TextEditingController(text: '1000'); // بالريال — مبلغ ثابت
    final minOrderCtrl = TextEditingController(); // بالريال
    final maxDiscountCtrl = TextEditingController(text: '2000'); // بالريال
    final maxUsesCtrl = TextEditingController(); // 0 = بلا حد
    final perUserLimitCtrl = TextEditingController(); // 0 = بلا حد
    bool isPercent = true; // نوع الخصم: نسبة مئوية أو مبلغ ثابت
    int? expiryDays; // null = بلا انتهاء
    int? targetStoreId = _activeStoreId ?? (stores.isNotEmpty ? stores.first.id : null);
    final expiryOptions = <int?, String>{
      null: 'بلا انتهاء (صالح دائماً)',
      1: 'يوم واحد',
      3: '3 أيام',
      7: 'أسبوع (7 أيام)',
      14: 'أسبوعان (14 يوماً)',
      30: 'شهر (30 يوماً)',
    };

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setMState) => Container(
          height: MediaQuery.of(ctx).size.height * 0.9,
          decoration: BoxDecoration(
            color: A2Z.surfaceOf(ctx),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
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
                    decoration: BoxDecoration(color: A2Z.lineOf(context), borderRadius: BorderRadius.circular(4)),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Icon(Icons.confirmation_number_rounded, color: A2Z.primaryOf(context), size: 24),
                    SizedBox(width: 8),
                    Text('إنشاء قسيمة تخفيض جديدة ', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'كود خاص بمتجرك فقط، لا يُقبل في متجر آخر — يُطبَّق على طلبات هذا المتجر وحده',
                  style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context)),
                ),
                const Divider(height: 24),

                if (stores.length > 1) ...[
                  const Text('المتجر / الفرع المطبق عليه القسيمة:', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<int?>(
                    initialValue: targetStoreId,
                    decoration: InputDecoration(
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    ),
                    items: stores.map((s) => DropdownMenuItem<int?>(value: s.id, child: Text(s.name))).toList(),
                    onChanged: (v) => setMState(() => targetStoreId = v),
                  ),
                  const SizedBox(height: 14),
                ],

                // ---- الكود ----
                TextField(
                  controller: codeCtrl,
                  textCapitalization: TextCapitalization.characters,
                  decoration: InputDecoration(
                    labelText: 'كود القسيمة (بالأحرف اللاتينية أو الأرقام) *',
                    hintText: 'مثال: RAMADAN20 أو SAVE15',
                    helperText: 'يُحوَّل تلقائياً إلى أحرف كبيرة — ٣ أحرف على الأقل',
                    prefixIcon: Icon(Icons.tag_rounded, color: A2Z.primaryOf(context)),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
                const SizedBox(height: 12),

                // ---- الاسم ----
                TextField(
                  controller: titleCtrl,
                  decoration: InputDecoration(
                    labelText: 'اسم القسيمة أو المناسبة',
                    hintText: 'مثال: خصم موسم العيد للزبائن المميزين',
                    prefixIcon: Icon(Icons.edit_note_rounded, color: A2Z.primaryOf(context)),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
                const SizedBox(height: 16),

                // ---- نوع الخصم: نسبة مئوية أو مبلغ ثابت ----
                const Text('نوع الخصم:', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
                const SizedBox(height: 8),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: true, label: Text('نسبة مئوية %'), icon: Icon(Icons.percent_rounded, size: 16)),
                    ButtonSegment(value: false, label: Text('مبلغ ثابت ر.ي'), icon: Icon(Icons.attach_money_rounded, size: 16)),
                  ],
                  selected: {isPercent},
                  onSelectionChanged: (sel) => setMState(() => isPercent = sel.first),
                ),
                const SizedBox(height: 12),

                if (isPercent) ...[
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: percentCtrl,
                          onTap: () => selectAllOnTap(percentCtrl),
                          keyboardType: TextInputType.number,
                          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                          decoration: InputDecoration(
                            labelText: 'نسبة الخصم % *',
                            hintText: '15',
                            helperText: 'من 1% إلى 90% — من قيمة الطلب',
                            prefixIcon: Icon(Icons.percent_rounded, color: A2Z.primaryOf(context)),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: maxDiscountCtrl,
                          onTap: () => selectAllOnTap(maxDiscountCtrl),
                          keyboardType: TextInputType.number,
                          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                          decoration: InputDecoration(
                            labelText: 'الحد الأقصى للخصم (ر.ي)',
                            hintText: '2000',
                            helperText: 'فارغ = حد تلقائي 5000 ر.ي',
                            prefixIcon: Icon(Icons.safety_check_rounded, color: A2Z.primaryOf(context)),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                      ),
                    ],
                  ),
                ] else ...[
                  TextField(
                    controller: amountCtrl,
                    onTap: () => selectAllOnTap(amountCtrl),
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: InputDecoration(
                      labelText: 'مبلغ الخصم الثابت (ر.ي) *',
                      hintText: '1000',
                      helperText: 'خصم مباشر من قيمة الطلب بالريال',
                      prefixIcon: Icon(Icons.attach_money_rounded, color: A2Z.primaryOf(context)),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ],
                const SizedBox(height: 12),

                // ---- الحد الأدنى للطلب ----
                TextField(
                  controller: minOrderCtrl,
                  onTap: () => selectAllOnTap(minOrderCtrl),
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: InputDecoration(
                    labelText: 'الحد الأدنى للطلب (ر.ي)',
                    hintText: '0 = بلا حد أدنى',
                    helperText: 'لا يُطبَّق الكود إلا إذا بلغ الطلب هذا المبلغ',
                    prefixIcon: Icon(Icons.shopping_bag_outlined, color: A2Z.primaryOf(context)),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
                const SizedBox(height: 16),

                // ---- حدود الاستخدام ----
                const Text('حدود الاستخدام:', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: maxUsesCtrl,
                        onTap: () => selectAllOnTap(maxUsesCtrl),
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        decoration: InputDecoration(
                          labelText: 'الحد الكلي للاستخدام',
                          hintText: '0',
                          helperText: '0 = بلا حد كلي',
                          prefixIcon: Icon(Icons.all_inclusive_rounded, color: A2Z.primaryOf(context)),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: perUserLimitCtrl,
                        onTap: () => selectAllOnTap(perUserLimitCtrl),
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        decoration: InputDecoration(
                          labelText: 'حد الاستخدام لكل زبون',
                          hintText: '0',
                          helperText: '0 = بلا حد لكل زبون',
                          prefixIcon: Icon(Icons.person_outline_rounded, color: A2Z.primaryOf(context)),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // ---- مدة الصلاحية ----
                const Text('مدة صلاحية الكود:', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
                const SizedBox(height: 8),
                DropdownButtonFormField<int?>(
                  initialValue: expiryDays,
                  decoration: InputDecoration(
                    helperText: 'تبدأ الصلاحية من لحظة الإنشاء',
                    prefixIcon: Icon(Icons.event_available_rounded, color: A2Z.primaryOf(context)),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  ),
                  items: expiryOptions.entries
                      .map((e) => DropdownMenuItem<int?>(value: e.key, child: Text(e.value)))
                      .toList(),
                  onChanged: (v) => setMState(() => expiryDays = v),
                ),
                const SizedBox(height: 22),

                FilledButton.icon(
                  onPressed: () async {
                    final cleanCode = codeCtrl.text.trim().toUpperCase();
                    if (cleanCode.length < 3) {
                      toast(ctx, 'الكود قصير جداً — ٣ أحرف على الأقل', error: true);
                      return;
                    }
                    if (targetStoreId == null) {
                      toast(ctx, 'يرجى اختيار المتجر', error: true);
                      return;
                    }
                    // قيم النوعين بالهللة (×100) والنسبة صحيحة مباشرة
                    final pct = isPercent ? (int.tryParse(percentCtrl.text.trim()) ?? 0) : 0;
                    final amount = isPercent ? 0 : (int.tryParse(amountCtrl.text.trim()) ?? 0) * 100;
                    if (isPercent && (pct < 1 || pct > 90)) {
                      toast(ctx, 'نسبة الخصم يجب أن تكون بين 1% و 90%', error: true);
                      return;
                    }
                    if (!isPercent && amount <= 0) {
                      toast(ctx, 'أدخل مبلغ الخصم الثابت بالريال', error: true);
                      return;
                    }
                    final minOrd = (int.tryParse(minOrderCtrl.text.trim()) ?? 0) * 100;
                    // الحد الأقصى: فارغ = الحد الافتراضي 5000 ر.ي (يحمي من الخصم الصفري في المحرك)
                    final maxDiscParsed = int.tryParse(maxDiscountCtrl.text.trim()) ?? 0;
                    final maxDisc = isPercent ? (maxDiscParsed > 0 ? maxDiscParsed * 100 : 500000) : 0;
                    final maxUses = int.tryParse(maxUsesCtrl.text.trim()) ?? 0;
                    final perUser = int.tryParse(perUserLimitCtrl.text.trim()) ?? 0;

                    final res = await app.repo.createMerchantCoupon(
                      storeId: targetStoreId!,
                      code: cleanCode,
                      title: titleCtrl.text.trim().isNotEmpty
                          ? titleCtrl.text.trim()
                          : (isPercent ? 'قسيمة خصم $pct%' : 'قسيمة خصم ${Money.fmt(amount)} ر.ي'),
                      discountPercent: pct,
                      discountAmount: amount,
                      minOrder: minOrd,
                      maxDiscount: maxDisc,
                      maxUses: maxUses,
                      perUserLimit: perUser,
                      expiresDays: expiryDays,
                    );

                    if (!ctx.mounted) return;
                    Navigator.pop(ctx);
                    toast(context, res.message, error: !res.ok);
                    if (res.ok) {
                      setState(_reload);
                      app.bump();
                    }
                  },
                  icon: const Icon(Icons.check_circle_rounded),
                  label: const Text('اعتماد وطرح القسيمة الآن ', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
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
    if (app.hasServerSession) {
      // شاشة الخادم الكاملة — المصدر الكنسي عند وجود جلسة متصلة
      return ServerCouponsView(initialStoreId: widget.storeId?.toString());
    }
    final me = app.me;
    if (me == null) {
      return const Scaffold(body: Center(child: Text('يرجى تسجيل الدخول أولاً')));
    }

    return Scaffold(
      appBar: A2ZAppBar(title: 'الخصومات وقسائم التخفيض'),
      floatingActionButton: FutureBuilder<List<Store>>(
        future: app.repo.myStores(me.id),
        builder: (context, snap) {
          final stores = snap.data ?? [];
          return FloatingActionButton.extended(
            onPressed: stores.isEmpty ? null : () => _showAddCouponModal(context, stores),
            backgroundColor: A2Z.primaryOf(context),
            foregroundColor: Theme.of(context).colorScheme.onPrimary,
            icon: const Icon(Icons.add),
            label: const Text('قسيمة جديدة', style: TextStyle(fontWeight: FontWeight.w800)),
          );
        },
      ),
      body: FutureBuilder<List<dynamic>>(
        future: _load,
        builder: (context, snap) {
          if (snap.hasError) {
            return ErrorRetryCard(label: 'تعذر جلب قسائم التخفيض', error: '${snap.error}', onRetry: () => setState(_reload));
          }
          if (!snap.hasData) {
            return const LoadingView(label: 'جارٍ جلب قسائم التخفيض والخصومات…');
          }

          final stores = snap.data![0] as List<Store>;
          final storeCoupons = snap.data![1] as List<Coupon>;

          final activeStore = _activeStoreId != null
              ? stores.firstWhere((s) => s.id == _activeStoreId, orElse: () => stores.first)
              : (stores.isNotEmpty ? stores.first : null);

          // قسائم المتجر النشط فقط — القسيمة كود خاص بمتجر واحد
          final coupons = activeStore != null
              ? storeCoupons.where((c) => c.storeId == activeStore.id).toList()
              : <Coupon>[];

          final totalUsage = coupons.fold<int>(0, (sum, c) => sum + c.usedCount);
          final activeCount = coupons.where((c) => c.active == 1 && !c.isExpired).length;

          if (stores.isEmpty) {
            return const EmptyState(
              icon: Icons.storefront_outlined,
              title: 'لا يوجد متجر مسجل',
              sub: 'سجّل منشأتك التجارية أولاً ثم عد لإنشاء قسائم الخصم',
            );
          }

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
                      value: activeStore?.id,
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
                        setState(_reload);
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 14),
              ],

              // 2) مؤشرات القسائم
              Row(
                children: [
                  Expanded(
                    child: _buildMetric(
                      title: 'قسائم نشطة',
                      value: '$activeCount',
                      subtitle: 'من أصل ${coupons.length} قسيمة',
                      icon: Icons.confirmation_number_outlined,
                      color: A2Z.primaryOf(context),
                      bgColor: A2Z.infoSoftOf(context),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _buildMetric(
                      title: 'استخدامات الزبائن',
                      value: '$totalUsage عملية',
                      subtitle: 'تم تطبيق الخصم',
                      icon: Icons.people_outline_rounded,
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
                  Text('قسائم المتجر الحالية:', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14.5, color: A2Z.inkOf(context))),
                  Text('${coupons.length} قسيمة', style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context), fontWeight: FontWeight.bold)),
                ],
              ),
              const SizedBox(height: 10),

              // 4) بطاقات القسائم
              if (coupons.isEmpty)
                Container(
                  margin: const EdgeInsets.symmetric(vertical: 24),
                  padding: const EdgeInsets.all(32),
                  decoration: BoxDecoration(
                    color: A2Z.surfaceOf(context),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: A2Z.lineOf(context)),
                  ),
                  child: Column(
                    children: [
                      Icon(Icons.confirmation_number_outlined, size: 48, color: A2Z.ink3Of(context)),
                      SizedBox(height: 12),
                      Text('لا توجد قسائم تخفيض حالية', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: A2Z.inkSoftOf(context))),
                      SizedBox(height: 6),
                      Text('اضغط على "قسيمة جديدة" لإنشاء كود خصم ترويجي لزبائن متجرك.',
                          textAlign: TextAlign.center, style: TextStyle(fontSize: 11.5, color: A2Z.inkSoftOf(context))),
                    ],
                  ),
                )
              else
                ...coupons.map((c) => _buildCouponCard(context, app, c)),
              const SizedBox(height: 60),
            ],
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

  // ============ بطاقة قسيمة واحدة — تفاصيل القواعد كاملة ============
  Widget _buildCouponCard(BuildContext context, AppState app, Coupon c) {
    final bool live = c.active == 1 && !c.isExpired;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: A2Z.lineOf(context)),
        boxShadow: [
          BoxShadow(
            color: A2Z.softBgOf(context),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // الكود + نسخ
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: A2Z.infoSoftOf(context),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: A2Z.infoOf(context)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.tag_rounded, size: 15, color: A2Z.primaryOf(context)),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          c.code,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15, letterSpacing: 1.2, color: A2Z.primaryOf(context)),
                        ),
                      ),
                      const SizedBox(width: 8),
                      InkWell(
                        onTap: () {
                          Clipboard.setData(ClipboardData(text: c.code));
                          toast(context, 'تم نسخ كود القسيمة: ${c.code} ');
                        },
                        child: Icon(Icons.copy_rounded, size: 15, color: A2Z.inkSoftOf(context)),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // حالة الكود: نشط / منتهي
              StatusChip(
                live ? 'نشط' : 'منتهي',
                tone: live ? 'ok' : 'mute',
                small: true,
              ),
            ],
          ),
          if (c.title.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(c.title, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: A2Z.inkOf(context))),
          ],
          const SizedBox(height: 8),

          // نوع الخصم وقيمته المنسقة
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: A2Z.warnSoftOf(context),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  c.discountAmount > 0
                      ? '${c.kindLabel} — ${Money.fmt(c.discountAmount, withSymbol: true)}'
                      : c.kindLabel,
                  style: TextStyle(color: A2Z.warnOf(context), fontWeight: FontWeight.w800, fontSize: 12),
                ),
              ),
              const SizedBox(width: 8),
              if (c.discountPercent > 0 && c.maxDiscount > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: A2Z.softBgOf(context),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    'بحد أقصى ${Money.fmt(c.maxDiscount, withSymbol: true)}',
                    style: TextStyle(color: A2Z.inkSoftOf(context), fontWeight: FontWeight.w700, fontSize: 11),
                  ),
                ),
            ],
          ),

          const Divider(height: 18),

          // تفاصيل القواعد
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (c.minOrder > 0)
                Text('الحد الأدنى للطلب: ${Money.fmt(c.minOrder, withSymbol: true)}',
                    style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context))),
              if (c.minOrder > 0) const SizedBox(height: 2),
              Text(
                c.maxUses > 0
                    ? 'استُخدم ${c.usedCount} مرة — الحد الكلي ${c.usedCount}/${c.maxUses}'
                    : 'استُخدم ${c.usedCount} مرة',
                style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context)),
              ),
              const SizedBox(height: 2),
              Text(
                c.perUserLimit > 0 ? 'لكل زبون: ${c.perUserLimit} مرة' : 'بلا حد لكل زبون',
                style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context)),
              ),
              const SizedBox(height: 2),
              Row(
                children: [
                  Icon(Icons.event_outlined, size: 13, color: A2Z.inkSoftOf(context)),
                  const SizedBox(width: 4),
                  Text(
                    c.expiresAt != null ? 'ينتهي: ${Dates.fmtDate(c.expiresAt!)}' : 'بلا انتهاء',
                    style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context)),
                  ),
                ],
              ),
              if (c.boundUserId != null) ...[
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: A2Z.destructiveOf(context).withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: A2Z.destructiveOf(context).withValues(alpha: 0.35)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.person_pin_rounded, size: 13, color: A2Z.destructiveOf(context)),
                      SizedBox(width: 4),
                      Text('كود شخصي من دردشة — زبون واحد فقط',
                          style: TextStyle(color: A2Z.destructiveOf(context), fontWeight: FontWeight.w700, fontSize: 10.5)),
                    ],
                  ),
                ),
              ],
            ],
          ),

          const Divider(height: 18),

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // v16.21: العدّاد أعلاه يغني عن التكرار هنا — رمز استخدام مختصر فقط
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(color: A2Z.softBgOf(context), borderRadius: BorderRadius.circular(8)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.redeem_outlined, size: 12, color: A2Z.inkSoftOf(context)),
                    const SizedBox(width: 3),
                    Text(c.maxUses > 0 ? '${c.usedCount}/${c.maxUses}' : '${c.usedCount}',
                        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: A2Z.inkSoftOf(context))),
                  ],
                ),
              ),
              IconButton(
                onPressed: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (dCtx) => AlertDialog(
                      title: const Text('حذف القسيمة'),
                      content: Text('هل أنت متأكد من حذف القسيمة (${c.code})؟ لن يتمكن الزبائن من استخدامها بعد الآن.'),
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
                    await app.repo.deleteMerchantCoupon(c.id);
                    if (!context.mounted) return;
                    toast(context, 'تم حذف القسيمة بنجاح');
                    setState(_reload);
                    app.bump();
                  }
                },
                icon: Icon(Icons.delete_outline_rounded, color: A2Z.destructiveOf(context), size: 20),
                tooltip: 'حذف القسيمة',
              ),
            ],
          ),
        ],
      ),
    );
  }
}
