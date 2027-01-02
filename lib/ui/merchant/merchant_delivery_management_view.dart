// ============================================================
// A2Z HORIZON — واجهة إدارة التوصيل وأسطول الكباتن
// شاشة مستقلة مخصصة لزر "التوصيل" في لوحة إدارة التاجر
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';

class MerchantDeliveryManagementView extends StatefulWidget {
  final Store? store;
  const MerchantDeliveryManagementView({super.key, this.store});

  @override
  State<MerchantDeliveryManagementView> createState() => _MerchantDeliveryManagementViewState();
}

class _MerchantDeliveryManagementViewState extends State<MerchantDeliveryManagementView> {
  // إصلاح تدقيق الويب: future مخزن + حالة خطأ مرئية
  Future<List<dynamic>>? _load;

  int? _selectedStoreId;
  int _selectedTab = 0; // 0: الطلبات النشطة, 1: التوصيلات المكتملة
  final TextEditingController _minFreeCtrl = TextEditingController();
  // v16.31 (طلب العميل): مناطق توصيل المتجر — لكل منطقة رسوم/حد مجاني/وقت تقريبي
  List<DeliveryZone> _zones = [];

  /// v16.46.3 (PERF-ROLES): تبديل تفعيل المنطقة تفاؤلي — المفتاح ينتقل فوراً
  /// وتُكتب القاعدة بالخلفية؛ عند الفشل يُعاد المفتاح لوضعه ويظهر توست.
  /// (كان المفتاح ينتظر اكتمال الكتابة وإعادة التحميل قبل أن يتحرك.)
  final Map<int, bool> _zoneActiveOverride = <int, bool>{};
  double _deliveryRadiusKm = 15.0;
  bool _supportsMerchantDelivery = true;
  bool _supportsPlatformDelivery = true;
  int? _syncedStoreId;
  bool _isSavingSettings = false;
  String _pricingPolicy = 'BOTH'; // 'FREE_ONLY', 'PAID_ONLY', 'BOTH'
  final TextEditingController _customFeeCtrl = TextEditingController(text: '1000');
  bool _allowDelivery = true;
  bool _allowPickup = true;
  bool _allowDineIn = true;

  @override
  void initState() {
    super.initState();
    _selectedStoreId = widget.store?.id;
    final minFree = widget.store?.minFreeDelivery ?? 100000;
    _minFreeCtrl.text = (minFree ~/ 100).toString();
    _reload();
    _loadZones();
  }
  void _reload() {
    final app = context.read<AppState>();
    _load = Future.wait([
      app.repo.myStores(app.me!.id),
      app.repo.ordersForMerchantUser(app.me!.id, limit: 100),
    ]);
  }

  /// v16.31: جلب مناطق التوصيل للمتجر المحدد
  Future<void> _loadZones() async {
    final app = context.read<AppState>();
    final sid = _selectedStoreId ?? widget.store?.id;
    if (sid == null) return;
    final zones = await app.repo.deliveryZones(sid, activeOnly: false);
    // القاعدة هي المرجع: بعد التحميل تسقط القيم التفاؤلية المؤقتة
    if (mounted) {
      setState(() {
        _zones = zones;
        _zoneActiveOverride.clear();
      });
    }
  }

  @override
  void dispose() {
    _minFreeCtrl.dispose();
    _customFeeCtrl.dispose();
    super.dispose();
  }

  // ============================================================
  // v16.31 — بلاطة منطقة توصيل: الاسم + الرسوم/المجاني + حد الطلب + الوقت
  // ============================================================
  Widget _zoneTile(DeliveryZone z) {
    final free = z.isFree;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: A2Z.softBgOf(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: A2Z.lineOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(free ? Icons.check_circle_rounded : Icons.paid_rounded, size: 18, color: free ? A2Z.okOf(context) : A2Z.primaryOf(context)),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  z.name,
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: A2Z.inkOf(context)),
                ),
              ),
              Switch(
                value: _zoneActiveOverride[z.id] ?? z.isActive,
                activeThumbColor: A2Z.okOf(context),
                onChanged: (v) async {
                  setState(() => _zoneActiveOverride[z.id] = v);
                  try {
                    await context.read<AppState>().repo.toggleDeliveryZone(z.id, v);
                  } catch (_) {
                    if (!mounted) return;
                    setState(() => _zoneActiveOverride.remove(z.id));
                    toast(context, 'تعذر تحديث حالة منطقة التوصيل', error: true);
                    return;
                  }
                  await _loadZones();
                },
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            free
                ? 'توصيل مجاني${z.minFree > 0 ? ' — عند طلب من ${Money.fmt(z.minFree, withSymbol: true)}' : ' دون حد أدنى'}'
                : 'رسوم التوصيل: ${Money.fmt(z.fee, withSymbol: true)}${z.minFree > 0 ? ' — مجاني عند طلب من ${Money.fmt(z.minFree, withSymbol: true)}' : ''}',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: free ? A2Z.okOf(context) : A2Z.primaryOf(context)),
          ),
          const SizedBox(height: 2),
          Row(
            children: [
              Expanded(
                child: Text(
                  'الوقت التقريبي: ${z.etaMinutes} دقيقة',
                  style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context), fontWeight: FontWeight.w700),
                ),
              ),
              IconButton(
                tooltip: 'تعديل المنطقة',
                icon: Icon(Icons.edit_rounded, size: 18, color: A2Z.primaryOf(context)),
                onPressed: () => _openZoneSheet(null, existing: z),
              ),
              IconButton(
                tooltip: 'حذف المنطقة',
                icon: Icon(Icons.delete_outline_rounded, size: 18, color: A2Z.destructiveOf(context)),
                onPressed: () async {
                  final app = context.read<AppState>();
                  final ok = await A2ZDialogs.confirm(
                    context,
                    title: 'حذف منطقة «${z.name}»',
                    message: 'لن يستطيع العملاء اختيار هذه المنطقة للتوصيل بعد الحذف.',
                    confirmLabel: 'حذف',
                    danger: true,
                  );
                  if (!ok) return;
                  await app.repo.deleteDeliveryZone(z.id, app.me!.id);
                  await _loadZones();
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// ورقة إضافة/تعديل منطقة توصيل: الاسم + الرسوم + حد الطلب المجاني + الوقت
  Future<void> _openZoneSheet(Store? store, {DeliveryZone? existing}) async {
    final app = context.read<AppState>();
    final sid = _selectedStoreId ?? store?.id;
    if (sid == null) {
      toast(context, 'حدد المتجر أولاً', error: true);
      return;
    }
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final feeCtrl = TextEditingController(text: existing == null ? '1000' : (existing.fee ~/ 100).toString());
    final minFreeCtrl = TextEditingController(text: existing == null ? '' : (existing.minFree ~/ 100).toString());
    final etaCtrl = TextEditingController(text: existing == null ? '35' : existing.etaMinutes.toString());
    bool active = existing?.isActive ?? true;
    bool busy = false;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      barrierLabel: 'إغلاق',
      backgroundColor: A2Z.surfaceOf(context),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom, top: 16, left: 16, right: 16),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(existing == null ? Icons.add_location_alt_rounded : Icons.edit_location_rounded, color: A2Z.primaryOf(ctx), size: 22),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(existing == null ? 'إضافة منطقة توصيل' : 'تعديل منطقة «${existing.name}»',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: A2Z.inkOf(ctx))),
                    ),
                    IconButton(tooltip: 'إغلاق', icon: const Icon(Icons.close_rounded), onPressed: busy ? null : () => Navigator.pop(ctx)),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'اسم المنطقة / المحافظة *',
                    hintText: 'مثال: صنعاء — حي الجامعة أو عدن — كريتر',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: feeCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'رسوم التوصيل (ر.ي) — 0 = توصيل مجاني',
                    hintText: 'مثال: 1000',
                    prefixIcon: Icon(Icons.paid_rounded, size: 20),
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: minFreeCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'حد الطلب ليصبح التوصيل مجانياً (ر.ي — اختياري)',
                    hintText: 'مثال: 5000 — اتركه فارغاً بلا حد',
                    prefixIcon: Icon(Icons.card_giftcard_rounded, size: 20),
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: etaCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'الوقت التقريبي للتوصيل (بالدقائق) *',
                    hintText: 'مثال: 35',
                    prefixIcon: Icon(Icons.schedule_rounded, size: 20),
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('المنطقة مفعّلة (يراها العملاء)', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: A2Z.inkOf(ctx))),
                  value: active,
                  activeThumbColor: A2Z.okOf(ctx),
                  onChanged: (v) => setSheet(() => active = v),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 46)),
                  onPressed: busy
                      ? null
                      : () async {
                          final name = nameCtrl.text.trim();
                          if (name.length < 2) {
                            toast(ctx, 'أدخل اسم المنطقة', error: true);
                            return;
                          }
                          final fee = (int.tryParse(feeCtrl.text.trim()) ?? -1) * 100;
                          final minFreeVal = (int.tryParse(minFreeCtrl.text.trim()) ?? 0) * 100;
                          final eta = int.tryParse(etaCtrl.text.trim()) ?? -1;
                          if (fee < 0) {
                            toast(ctx, 'أدخل رسوم توصيل صحيحة (0 للمجاني)', error: true);
                            return;
                          }
                          if (eta < 5) {
                            toast(ctx, 'أدخل الوقت التقريبي (5 دقائق على الأقل)', error: true);
                            return;
                          }
                          setSheet(() => busy = true);
                          final r = await app.repo.upsertDeliveryZone(
                            id: existing?.id,
                            ownerId: app.me!.id,
                            storeId: sid,
                            name: name,
                            fee: fee,
                            minFree: minFreeVal,
                            etaMinutes: eta,
                            isActive: active,
                          );
                          if (!ctx.mounted) return;
                          setSheet(() => busy = false);
                          toast(ctx, r.message, error: !r.ok);
                          if (r.ok) {
                            Navigator.pop(ctx);
                            await _loadZones();
                          }
                        },
                  icon: busy ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.save_rounded, size: 18),
                  label: Text(existing == null ? 'إضافة المنطقة' : 'حفظ التعديلات', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                ),
                const SizedBox(height: 24),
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
      // v15.4.1: A2ZAppBar الموحد — كان النص كحلياً فوق خلفية زرقاء داكنة (غير مرئي)
      appBar: A2ZAppBar(
        title: 'إدارة التوصيل وأسطول الكباتن',
        subtitle: widget.store?.name ?? 'متجر المنصة التجاري',
      ),
      body: FutureBuilder<List<dynamic>>(
        future: _load,
        builder: (context, snap) {
          if (snap.hasError) {
            return ErrorRetryCard(label: 'تعذر تحميل بيانات التوصيل', error: '${snap.error}', onRetry: () => setState(_reload));
          }
          if (!snap.hasData) {
            return const LoadingView(label: 'جارٍ تحميل بيانات التوصيل والأسطول…');
          }

          final stores = snap.data![0] as List<Store>;
          final allOrders = snap.data![1] as List<Order>;

          // لا تستدعِ stores.first عندما يعيد الخادم قائمة فارغة؛ احتفظ
          // بسجل الشاشة الممرر إن وجد واعرض حالة فارغة بدلاً من انهيار البوابة.
          final Store? activeStore = stores.isEmpty
              ? widget.store
              : (_selectedStoreId != null
                  ? stores.where((s) => s.id == _selectedStoreId).firstOrNull ?? stores.first
                  : stores.first);
          if (activeStore != null && _syncedStoreId != activeStore.id) {
            _syncedStoreId = activeStore.id;
            _supportsMerchantDelivery = activeStore.supportsMerchantDelivery;
            _supportsPlatformDelivery = activeStore.supportsPlatformDelivery;
            _deliveryRadiusKm = activeStore.deliveryRadiusKm <= 0
                ? 15.0
                : activeStore.deliveryRadiusKm.toDouble().clamp(3.0, 50.0);
            _minFreeCtrl.text = (activeStore.minFreeDelivery ~/ 100).toString();
            _loadZones();
          }

          final storeOrders = activeStore != null
              ? allOrders.where((o) => o.storeId == activeStore.id).toList()
              : allOrders;

          final activeDeliveryOrders = storeOrders.where((o) =>
              [OrderStatus.confirmed, OrderStatus.inDelivery, OrderStatus.pending].contains(o.status)).toList();

          final completedDeliveryOrders = storeOrders.where((o) =>
              o.status == OrderStatus.delivered).toList();

          return ListView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            children: [
              // 1) محدد الفرع إن وُجد أكثر من فرع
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
                              Text(
                                '${s.name} (${s.isBranch ? "فرع" : "المركز الرئيسي"})',
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setState(() {
                            _selectedStoreId = val;
                            final s = stores.firstWhere((st) => st.id == val);
                            _minFreeCtrl.text = (s.minFreeDelivery ~/ 100).toString();
                          });
                        }
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 14),
              ],

              // 2) بطاقات المؤشرات السريعة للتوصيل
              Row(
                children: [
                  Expanded(
                    child: _buildMetricCard(
                      title: 'طلبات جارية',
                      value: '${activeDeliveryOrders.length}',
                      subtitle: 'تحت التجهيز والتوصيل',
                      icon: Icons.two_wheeler_rounded,
                      color: A2Z.primaryOf(context),
                      bgColor: A2Z.infoSoftOf(context),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _buildMetricCard(
                      title: 'التوصيل المجاني',
                      value: activeStore != null ? '${activeStore.minFreeDelivery ~/ 100} ر.ي' : '1,000 ر.ي',
                      subtitle: 'للطلبات المؤهلة',
                      icon: Icons.card_giftcard_rounded,
                      color: A2Z.okOf(context),
                      bgColor: A2Z.okSoftOf(context),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _buildMetricCard(
                      title: 'المسلّمة بنجاح',
                      value: '${completedDeliveryOrders.length}',
                      subtitle: 'تمت مصادقة PIN',
                      icon: Icons.verified_rounded,
                      color: A2Z.primaryOf(context),
                      bgColor: A2Z.primaryOf(context).withValues(alpha: 0.08),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // 3) بطاقة إعدادات التوصيل والنطاق الجغرافي
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: A2Z.surfaceOf(context),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: A2Z.lineOf(context)),
                  boxShadow: [
                    BoxShadow(
                      color: A2Z.softBgOf(context),
                      blurRadius: 10,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: A2Z.primaryOf(context).withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(Icons.tune_rounded, color: A2Z.primaryOf(context), size: 20),
                        ),
                        const SizedBox(width: 10),
                        // v16.26 CI: بلا const — A2Z.inkOf(context) استدعاء دالة
                        // لا يُقيَّم في تعبير ثابت (const_eval_method_invocation)
                        Text(
                          'إعدادات وسياسة التوصيل للمتجر',
                          style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5, color: A2Z.inkOf(context)),
                        ),
                      ],
                    ),
                    const Divider(height: 24),

                    // 1) أنواع الطلب والاستلام المعتمدة بالمتجر
                    const Text('أنواع الطلب والاستلام المعتمدة:', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilterChip(
                          selected: _allowDelivery,
             label: const Text('توصيل لموقع العميل '),
                          labelStyle: TextStyle(color: _allowDelivery ? A2Z.brandTextOf(context) : A2Z.inkOf(context), fontWeight: _allowDelivery ? FontWeight.w600 : FontWeight.w500),
                          selectedColor: A2Z.infoSoftOf(context),
                          checkmarkColor: A2Z.primaryOf(context),
                          onSelected: (v) => setState(() => _allowDelivery = v),
                        ),
                        FilterChip(
                          selected: _allowPickup,
                          label: const Text('استلام سفري من المحل'),
                          labelStyle: TextStyle(color: _allowPickup ? A2Z.brandTextOf(context) : A2Z.inkOf(context), fontWeight: _allowPickup ? FontWeight.w600 : FontWeight.w500),
                          selectedColor: A2Z.infoSoftOf(context),
                          checkmarkColor: A2Z.primaryOf(context),
                          onSelected: (v) => setState(() => _allowPickup = v),
                        ),
                        FilterChip(
                          selected: _allowDineIn,
             label: const Text('حجز طاولة ومحلي '),
                          labelStyle: TextStyle(color: _allowDineIn ? A2Z.brandTextOf(context) : A2Z.inkOf(context), fontWeight: _allowDineIn ? FontWeight.w600 : FontWeight.w500),
                          selectedColor: A2Z.infoSoftOf(context),
                          checkmarkColor: A2Z.primaryOf(context),
                          onSelected: (v) => setState(() => _allowDineIn = v),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // 2) سياسة تسعير التوصيل (مجاني، مدفوع، أو الاثنين معاً)
                    // دورة 24 (مواصفة التوحيد #2): كانت 3 شرائح ChoiceChip في صف
                    // واحد — خيارات 3+ تُعرض قائمة منسدلة واحدة بنمط مدة الإعلان
                    // المعتمد في دورة 23.
                    const Text('سياسة تسعير التوصيل للتاجر:', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      key: ValueKey('delivery-pricing-$_pricingPolicy'),
                      initialValue: _pricingPolicy,
                      isExpanded: true,
                      borderRadius: BorderRadius.circular(14),
                      decoration: InputDecoration(
                        labelText: 'سياسة تسعير التوصيل',
                        prefixIcon: const Icon(Icons.local_shipping_rounded),
                        filled: true,
                        fillColor: A2Z.softBgOf(context),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'FREE_ONLY',
                          child: Row(
                            children: [
                              Icon(Icons.card_giftcard_rounded, size: 17),
                              SizedBox(width: 8),
                              Expanded(child: Text('مجاني بالكامل — بلا رسوم توصيل')),
                            ],
                          ),
                        ),
                        DropdownMenuItem(
                          value: 'PAID_ONLY',
                          child: Row(
                            children: [
                              Icon(Icons.paid_rounded, size: 17),
                              SizedBox(width: 8),
                              Expanded(child: Text('مدفوع برسوم لكل طلب')),
                            ],
                          ),
                        ),
                        DropdownMenuItem(
                          value: 'BOTH',
                          child: Row(
                            children: [
                              Icon(Icons.done_all_rounded, size: 17),
                              SizedBox(width: 8),
                              Expanded(child: Text('مجاني ومدفوع معاً حسب المنطقة')),
                            ],
                          ),
                        ),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _pricingPolicy = v);
                      },
                    ),
                    const SizedBox(height: 16),

                    // خيارات التوصيل المعتمدة للمتجر (توصيل التاجر / توصيل المنصة)
                    Text('آليات التوصيل المتاحة لعملاء المتجر:',
                        style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5, color: A2Z.inkOf(context))),
                    const SizedBox(height: 8),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('تفعيل توصيل المتجر المباشر', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: A2Z.inkOf(context))),
                      subtitle: Text('توصيل الطلبات بواسطة كباتن المتجر الخاصين (سلة متجر واحد)', style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context))),
                      value: _supportsMerchantDelivery,
                      activeThumbColor: A2Z.primary,
                      onChanged: (v) => setState(() => _supportsMerchantDelivery = v),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('تفعيل التوصيل عبر مكاتب المنصة', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: A2Z.inkOf(context))),
                      subtitle: Text('يتيح للعميل الجمع بين متجرك ومتاجر أخرى في طلب موحد', style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context))),
                      value: _supportsPlatformDelivery,
                      activeThumbColor: A2Z.primary,
                      onChanged: (v) => setState(() => _supportsPlatformDelivery = v),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: A2Z.softBgOf(context),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: A2Z.lineOf(context)),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.info_outline, color: A2Z.primaryOf(context), size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              // إصلاح CI: activeStore nullable — نقرأ النطاق من
                              // الحقل المتزامن مع الخادم (يُحدَّث في build عند
                              // وجود activeStore) بدل قراءة المتغير المعلن nullable.
                              (activeStore == null || activeStore.deliveryRadiusKm <= 0)
                                  ? 'لم يُحدد نطاق التغطية بعد — حدده أدناه وسجّل موقع الفرع أولاً قبل تفعيل توصيل المتجر'
                                  : 'داخل نطاق ${_deliveryRadiusKm.toStringAsFixed(0)} كم يغطيه أسطول المتجر عند التفعيل، والطلبات متعددة المتاجر تُوجّه لمكاتب المنصة المعتمدة.',
                              style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context), fontWeight: FontWeight.w700),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('نطاق التغطية الجغرافية للمتجر:', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: A2Z.inkOf(context))),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                          decoration: BoxDecoration(
                            color: A2Z.softBgOf(context),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            '${_deliveryRadiusKm.toStringAsFixed(0)} كم',
                            style: TextStyle(color: A2Z.inkOf(context), fontWeight: FontWeight.w600, fontSize: 11.5),
                          ),
                        ),
                      ],
                    ),
                    Slider(
                      value: _deliveryRadiusKm,
                      min: 3.0,
                      max: 50.0,
                      divisions: 47,
                      activeColor: A2Z.primaryOf(context),
                      inactiveColor: A2Z.lineOf(context),
                      label: '${_deliveryRadiusKm.toInt()} كم',
                      onChanged: (v) => setState(() => _deliveryRadiusKm = v),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _minFreeCtrl,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: 'الحد الأدنى للتوصيل المجاني (ر.ي)',
                              labelStyle: const TextStyle(fontSize: 12),
                              hintText: 'مثال: 1000',
                              prefixIcon: Icon(Icons.attach_money_rounded, size: 20, color: A2Z.primaryOf(context)),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        FilledButton.icon(
                          onPressed: _isSavingSettings || activeStore == null
                              ? null
                              : () async {
                                  final amountVal = int.tryParse(_minFreeCtrl.text.trim()) ?? 0;
                                  final amountCents = amountVal * 100;
                                  setState(() => _isSavingSettings = true);
                                  final result = await app.updateRemoteStoreDeliverySettings(
                                    store: activeStore,
                                    minFreeDelivery: amountCents,
                                    supportsMerchantDelivery: _supportsMerchantDelivery,
                                    supportsPlatformDelivery: _supportsPlatformDelivery,
                                    deliveryRadiusKm: _deliveryRadiusKm.round(),
                                  );
                                  if (!context.mounted) return;
                                  setState(() => _isSavingSettings = false);
                                  toast(context, result.message, error: !result.ok);
                                  if (result.ok) app.bump();
                                },
                          icon: _isSavingSettings
                              ? SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Theme.of(context).colorScheme.onPrimary))
                              : const Icon(Icons.save_rounded, size: 18),
                          label: const Text('حفظ الإعدادات', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5)),
                          style: FilledButton.styleFrom(
                            backgroundColor: A2Z.primaryOf(context),
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // 3.5) v16.31 (طلب العميل): مناطق التوصيل — مجاني/مدفوع لكل منطقة
              // برسومها وحد الطلب المجاني والوقت التقريبي للتوصيل
              Container(
                padding: const EdgeInsets.all(18),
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
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: A2Z.primaryOf(context).withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(Icons.map_rounded, color: A2Z.primaryOf(context), size: 20),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'مناطق التوصيل (المحافظات/الأحياء)',
                            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5, color: A2Z.inkOf(context)),
                          ),
                        ),
                        TextButton.icon(
                          style: TextButton.styleFrom(minimumSize: const Size(0, 44)),
                          onPressed: () => _openZoneSheet(activeStore),
                          icon: const Icon(Icons.add_location_alt_rounded, size: 18),
                          label: const Text('إضافة منطقة', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'التوصيل المجاني: أدخل مناطقه وحدّ الطلب المطلوب. التوصيل المدفوع: رسومه ومناطقه والوقت التقريبي — يراها العميل عند الطلب.',
                      style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context), height: 1.5),
                    ),
                    const SizedBox(height: 10),
                    if (_zones.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: A2Z.softBgOf(context),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: A2Z.lineOf(context)),
                        ),
                        child: Text(
                          'لم تُضف مناطق بعد — بلا مناطق يستخدم طلب التاجر رسوم التوصيل العامة للمنصة (أو المجاني فوق حد الطلب أعلاه).',
                          style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context), height: 1.5),
                        ),
                      )
                    else
                      ..._zones.map((z) => _zoneTile(z)),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // 4) أزرار تبديل الطلبات
              Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: () => setState(() => _selectedTab = 0),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        decoration: BoxDecoration(
                          color: _selectedTab == 0 ? A2Z.primaryOf(context) : A2Z.surfaceOf(context),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: _selectedTab == 0 ? A2Z.primaryOf(context) : A2Z.lineOf(context),
                          ),
                        ),
                        child: Text(
                          'الطلبات الجارية والتوصيل (${activeDeliveryOrders.length})',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 12.5,
                            color: _selectedTab == 0 ? Theme.of(context).colorScheme.onPrimary : A2Z.inkOf(context),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: InkWell(
                      onTap: () => setState(() => _selectedTab = 1),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        decoration: BoxDecoration(
                          color: _selectedTab == 1 ? A2Z.primaryOf(context) : A2Z.surfaceOf(context),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: _selectedTab == 1 ? A2Z.primaryOf(context) : A2Z.lineOf(context),
                          ),
                        ),
                        child: Text(
                          'المكتملة والمسلّمة (${completedDeliveryOrders.length})',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 12.5,
                            color: _selectedTab == 1 ? Theme.of(context).colorScheme.onPrimary : A2Z.inkOf(context),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // 5) عرض الطلبات حسب التبويب
              if (_selectedTab == 0) ...[
                if (activeDeliveryOrders.isEmpty)
                  _buildEmptyState(
                    title: 'لا توجد طلبات قيد التوصيل حالياً',
                    subtitle: 'الطلبات الجديدة التي يتم اعتمادها ستظهر هنا للتجهيز والتسليم للكابتن.',
                    icon: Icons.check_circle_outline_rounded,
                  )
                else
                  ...activeDeliveryOrders.map((ord) => _buildOrderDeliveryCard(context, app, ord)),
              ] else ...[
                if (completedDeliveryOrders.isEmpty)
                  _buildEmptyState(
                    title: 'لا توجد توصيلات مكتملة حتى الآن',
                    subtitle: 'الطلبات التي تم تسليمها للزبائن والتحقق من رمز PIN الخاص بها تظهر هنا.',
                    icon: Icons.history_rounded,
                  )
                else
                  ...completedDeliveryOrders.map((ord) => _buildOrderDeliveryCard(context, app, ord)),
              ],
              const SizedBox(height: 40),
            ],
          );
        },
      ),
    );
  }

  Widget _buildMetricCard({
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
              Text(title, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: color)),
              Icon(icon, color: color, size: 18),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: color),
          ),
          const SizedBox(height: 2),
          Text(subtitle, style: TextStyle(fontSize: 9.5, color: color.withValues(alpha: 0.8))),
        ],
      ),
    );
  }

  Widget _buildOrderDeliveryCard(BuildContext context, AppState app, Order ord) {
    final isDelivered = ord.status == OrderStatus.delivered;
    final isInDelivery = ord.status == OrderStatus.inDelivery;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isInDelivery ? A2Z.infoOf(context) : A2Z.lineOf(context),
          width: isInDelivery ? 1.5 : 1.0,
        ),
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
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: A2Z.primaryOf(context).withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(Icons.receipt_rounded, color: A2Z.primaryOf(context), size: 18),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    ord.code,
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: A2Z.primaryOf(context)),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: isDelivered
                      ? A2Z.okSoftOf(context)
                      : (isInDelivery ? A2Z.infoSoftOf(context) : A2Z.warnSoftOf(context)),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  // دورة 21 (مواصفة التوحيد #4): إيموجيات 🛵/🍳 محذوفة (✓ محرف نصي يبقى)
                  isDelivered
                      ? 'تم التسليم بنجاح ✓'
                      : (isInDelivery ? 'في الطريق للعميل' : 'قيد التحضير والتجهيز'),
                  style: TextStyle(
                    color: isDelivered
                        ? A2Z.okOf(context)
                        : (isInDelivery ? A2Z.infoOf(context) : A2Z.warnOf(context)),
                    fontWeight: FontWeight.w600,
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ),
          const Divider(height: 20),

          // تفاصيل العنوان والعميل
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.location_on_outlined, size: 16, color: A2Z.inkSoftOf(context)),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  ord.address.isNotEmpty ? ord.address : 'عنوان محلي غير محدد',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: A2Z.inkSoftOf(context)),
                ),
              ),
            ],
          ),
          if (ord.note.isNotEmpty) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                Icon(Icons.speaker_notes_outlined, size: 15, color: A2Z.inkSoftOf(context)),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'ملاحظة العميل: ${ord.note}',
                    style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context)),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),

          // الإجمالي ورمز PIN
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('إجمالي الطلب:', style: TextStyle(fontSize: 10.5, color: A2Z.inkSoftOf(context))),
                  Text(
                    '${Money.fmt(ord.total)} ر.ي',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5, color: A2Z.primaryOf(context)),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: A2Z.softBgOf(context),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: A2Z.lineOf(context)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.key_rounded, size: 14, color: A2Z.primaryOf(context)),
                    const SizedBox(width: 6),
                    Text(
                      'رمز التسليم: ${ord.deliveryPin}',
                      style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12, color: A2Z.primaryOf(context)),
                    ),
                  ],
                ),
              ),
            ],
          ),

          // الكابتن المعين — يُستخرج من riderId بدل نص ثابت
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: A2Z.softBgOf(context),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: A2Z.lineOf(context)),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 14,
                  backgroundColor: A2Z.primaryOf(context),
                  child: Icon(Icons.person, size: 16, color: Theme.of(context).colorScheme.onPrimary),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ord.riderId == null
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('كابتن التوصيل المعين', style: TextStyle(fontSize: 10, color: A2Z.inkSoftOf(context))),
                            Text('لم يُعيَّن كابتن بعد', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 11.5)),
                          ],
                        )
                      : FutureBuilder<User?>(
                          future: app.repo.userById(ord.riderId!),
                          builder: (context, snap) {
                            final rider = snap.data;
                            final name = rider?.name;
                            final phone = rider?.phone ?? '';
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('كابتن التوصيل المعين', style: TextStyle(fontSize: 10, color: A2Z.inkSoftOf(context))),
                                Text(
                                  snap.connectionState == ConnectionState.waiting && !snap.hasData
                                      ? 'جارٍ جلب بيانات الكابتن…'
                                      : (name == null || name.isEmpty ? 'لم يُعيَّن كابتن بعد' : '$name ($phone)'),
                                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 11.5),
                                ),
                              ],
                            );
                          },
                        ),
                ),
                if (ord.riderId != null)
                  FutureBuilder<User?>(
                    future: app.repo.userById(ord.riderId!),
                    builder: (context, snap) {
                      final phone = snap.data?.phone ?? '';
                      return IconButton(
                        onPressed: phone.isEmpty
                            ? null
                            // v16.46.5 (QA rider #2): المساعد المشترك — على
                            // الويب يُنسخ رقم الكابتن بدل رابط tel:
                            : () => a2zLaunchCall(context, phone),
                        icon: Icon(Icons.phone_in_talk_rounded, color: A2Z.okOf(context), size: 20),
                        tooltip: phone.isEmpty ? 'اتصال بالكابتن' : 'اتصال بالكابتن $phone',
                      );
                    },
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState({required String title, required String subtitle, required IconData icon}) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 24),
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: A2Z.lineOf(context)),
      ),
      child: Column(
        children: [
          Icon(icon, size: 48, color: A2Z.ink3Of(context)),
          const SizedBox(height: 12),
          Text(title, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: A2Z.inkSoftOf(context))),
          const SizedBox(height: 6),
          Text(subtitle, textAlign: TextAlign.center, style: TextStyle(fontSize: 11.5, color: A2Z.inkSoftOf(context))),
        ],
      ),
    );
  }
}
