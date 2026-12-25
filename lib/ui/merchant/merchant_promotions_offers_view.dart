import 'dart:convert';
// ============================================================
// A2Z HORIZON — واجهة العروض الترويجية والصفقات (عروض لكل منتج)
// شاشة مستقلة مخصصة لزر "العروض" في لوحة إدارة التاجر
// v16.20 — عرض لعدة منتجات دفعة واحدة + إنهاء بالتاريخ أو بالكمية
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/format.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';
import '../../core/theme.dart';
import 'server_offers_view.dart';

class MerchantPromotionsOffersView extends StatefulWidget {
  final int? storeId;
  const MerchantPromotionsOffersView({super.key, this.storeId});

  @override
  State<MerchantPromotionsOffersView> createState() => _MerchantPromotionsOffersViewState();
}

class _MerchantPromotionsOffersViewState extends State<MerchantPromotionsOffersView> {
  int? _activeStoreId;
  // future مخزن + حالة خطأ مرئية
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
    if (me == null) {
      _load = Future.value(<dynamic>[<Store>[], <MerchantOffer>[], <Product>[]]);
      return;
    }
    _load = Future.wait([
      app.repo.myStores(me.id),
      app.repo.allActiveOffers(),
      app.repo.allMerchantProducts(me.id),
    ]);
  }

  // ============ نموذج عرض جديد — لعدة منتجات دفعة واحدة ============
  void _showAddOfferModal(BuildContext context, List<Store> stores, List<Product> products) {
    final app = context.read<AppState>();
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final badgeCtrl = TextEditingController(text: 'عرض خاص');
    final qtyLimitCtrl = TextEditingController(); // حد الكمية
    int? selectedStoreId = _activeStoreId ?? (stores.isNotEmpty ? stores.first.id : null);
    // اختيار متعدد: معرّفات المنتجات المحددة + حقل سعر العرض لكل منتج
    final selectedProductIds = <int>{};
    final offerPriceCtrls = <int, TextEditingController>{};
    String offerMode = 'SINGLE'; // SINGLE | BUNDLE
    final bundlePriceCtrl = TextEditingController();

    // وضع مدة العرض: بالتاريخ و/أو بالكمية — يجوز الجمع بينهما
    bool byDate = true;
    bool byQuantity = false;
    DateTime startAt = DateTime.now();
    DateTime? endAt;

    // خريطة منتجات المتجر المحدد للاستعلام السريع
    Map<int, Product> productsOf(int sid) => {
          for (final p in products.where((p) => p.storeId == sid)) p.id: p,
        };

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setMState) {
          final storeProducts = selectedStoreId != null
              ? products.where((p) => p.storeId == selectedStoreId).toList()
              : products;

          // معاينة نسبة الخصم لمنتج محدد من سعر العرض المُدخل
          int previewPercent(Product p, TextEditingController ctrl) {
            final v = int.tryParse(ctrl.text.trim()) ?? 0;
            if (v <= 0 || v >= p.price ~/ 100) return 0;
            return ((1 - (v * 100) / p.price) * 100).round();
          }

          return Container(
            height: MediaQuery.of(ctx).size.height * 0.92,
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
                      Icon(Icons.local_offer_rounded, color: A2Z.primaryOf(context), size: 24),
                      SizedBox(width: 8),
                      Text('إضافة عرض ترويجي جديد ', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text('ستظهر العروض في لافتة المتجر بالسوق لجذب آلاف الزبائن', style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context))),
                  const Divider(height: 24),

                  if (stores.length > 1) ...[
                    const Text('المتجر / الفرع:', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
                    const SizedBox(height: 6),
                    DropdownButtonFormField<int?>(
                      initialValue: selectedStoreId,
                      decoration: InputDecoration(
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      ),
                      items: stores.map((s) => DropdownMenuItem<int?>(value: s.id, child: Text(s.name))).toList(),
                      onChanged: (v) => setMState(() {
                        selectedStoreId = v;
                        selectedProductIds.clear();
                      }),
                    ),
                    const SizedBox(height: 14),
                  ],

                  TextField(
                    controller: titleCtrl,
                    decoration: InputDecoration(
                      labelText: 'عنوان العرض *',
                      hintText: 'مثال: وجبة التوفير العائلية أو خصم الصيف',
                      prefixIcon: Icon(Icons.campaign_rounded, color: A2Z.primaryOf(context)),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                  const SizedBox(height: 12),

                  TextField(
                    controller: descCtrl,
                    maxLines: 2,
                    decoration: InputDecoration(
                      labelText: 'تفاصيل ووصف العرض',
                      hintText: 'اكتب وصفاً جذاباً لمحتوى العرض أو الشروط',
                      prefixIcon: Icon(Icons.description_outlined, color: A2Z.primaryOf(context)),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // ---- نوع العرض: منفرد أم باقة مجمعة ----
                  DropdownButtonFormField<String>(
                    key: ValueKey('offer-mode-$offerMode'),
                    initialValue: offerMode,
                    isExpanded: true,
                    borderRadius: BorderRadius.circular(14),
                    decoration: InputDecoration(
                      labelText: 'نوع العرض الترويجي:',
                      prefixIcon: const Icon(Icons.local_offer_rounded),
                      filled: true,
                      fillColor: A2Z.softBgOf(ctx),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    items: [
                      DropdownMenuItem(
                        value: 'SINGLE',
                        child: Row(children: [
                          const Icon(Icons.inventory_2_outlined, size: 17),
                          const SizedBox(width: 8),
                          const Expanded(child: Text('عرض لمنتجات منفردة')),
                        ]),
                      ),
                      DropdownMenuItem(
                        value: 'BUNDLE',
                        child: Row(children: [
                          const Icon(Icons.layers_rounded, size: 17),
                          const SizedBox(width: 8),
                          const Expanded(child: Text('باقة منتجات مجمّعة')),
                        ]),
                      ),
                    ],
                    onChanged: (v) {
                      if (v == null) return;
                      setMState(() => offerMode = v);
                    },
                  ),
                  const SizedBox(height: 14),

                  // ---- اختيار المنتجات (متعدد) مع السعر الأساسي ----
                  Text('المنتجات المشمولة بالعرض * (${selectedProductIds.length} محدد):',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
                  const SizedBox(height: 4),
                  Text(
                      offerMode == 'BUNDLE'
                          ? 'حدد منتجين على الأقل لتجميعهما في باقة بسعر واحد خاص'
                          : 'حدد منتجاً أو أكثر — لكل منتج سعر عرض خاص، وينشأ عرض مستقل لكل منتج',
                      style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context))),
                  const SizedBox(height: 8),
                  if (storeProducts.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: A2Z.warnSoftOf(context),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text('لا توجد منتجات في هذا المتجر بعد — أضف منتجاتك أولاً من نظام ١-٢-٣',
                          style: TextStyle(fontSize: 11.5, color: A2Z.warnOf(context))),
                    )
                  else
                    Container(
                      decoration: BoxDecoration(
                        border: Border.all(color: A2Z.lineOf(context)),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        children: [
                          for (final p in storeProducts)
                            Container(
                              padding: const EdgeInsets.fromLTRB(6, 4, 12, 8),
                              decoration: BoxDecoration(
                                  border: Border(bottom: BorderSide(color: A2Z.lineOf(context))),
                                ),
                              child: Column(
                                children: [
                                  CheckboxListTile(
                                    dense: true,
                                    controlAffinity: ListTileControlAffinity.leading,
                                    value: p.price > 0 && selectedProductIds.contains(p.id),
                                    onChanged: p.price <= 0
                                        ? (checked) => toast(ctx, '«${p.name}» سعره 0 — لا يمكن إنشاء عرض على صنف بلا سعر أساسي', error: true)
                                        : (checked) => setMState(() {
                                            if (checked == true) {
                                              selectedProductIds.add(p.id);
                                              offerPriceCtrls[p.id] ??= TextEditingController();
                                            } else {
                                              selectedProductIds.remove(p.id);
                                            }
                                          }),
                                    title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                                    subtitle: Text(
                                      p.price <= 0
                                          ? 'السعر الأساسي 0 ر.ي — غير مؤهل للعروض'
                                          : 'السعر الأساسي: ${Money.fmt(p.price, withSymbol: true)}',
                                      style: TextStyle(fontSize: 11, color: p.price <= 0 ? A2Z.destructiveOf(context) : A2Z.inkSoftOf(context)),
                                    ),
                                  ),
                                  // حقل سعر العرض + معاينة الخصم للمنتج المحدد (في الوضع المنفرد)
                                  if (offerMode == 'SINGLE' && selectedProductIds.contains(p.id)) ...[
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(18, 0, 18, 0),
                                      child: Row(
                                        children: [
                                          Expanded(
                                            child: TextField(
                                              controller: (offerPriceCtrls[p.id] ??= TextEditingController()),
                                              keyboardType: TextInputType.number,
                                              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                                              onChanged: (_) => setMState(() {}), // تحديث معاينة الخصم حية
                                              decoration: InputDecoration(
                                                isDense: true,
                                                labelText: 'سعر العرض لـ «${p.name}» (ر.ي) *',
                                                hintText: 'أقل من ${Money.fmtInt(p.price ~/ 100)}',
                                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          if (previewPercent(p, offerPriceCtrls[p.id]!) > 0)
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                              decoration: BoxDecoration(
                                                color: A2Z.okSoftOf(context),
                                                borderRadius: BorderRadius.circular(20),
                                                border: Border.all(color: A2Z.okOf(context).withValues(alpha: 0.4)),
                                              ),
                                              child: Text(
                                                'خصم ${previewPercent(p, offerPriceCtrls[p.id]!)}%',
                                                style: TextStyle(
                                                    color: A2Z.okOf(context), fontWeight: FontWeight.w800, fontSize: 11.5),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 16),

                  if (offerMode == 'BUNDLE' && selectedProductIds.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Builder(builder: (_) {
                      final pMap = productsOf(selectedStoreId!);
                      final sumHalala = selectedProductIds.fold<int>(0, (s, id) => s + (pMap[id]?.price ?? 0));
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'مجموع أسعار المنتجات المختارة: ${Money.fmt(sumHalala, withSymbol: true)}',
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: A2Z.ink3Of(ctx)),
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            controller: bundlePriceCtrl,
                            keyboardType: TextInputType.number,
                            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                            decoration: InputDecoration(
                              labelText: 'سعر الباقة المجمّعة (ر.ي) *',
                              hintText: 'أقل من ${Money.fmtInt(sumHalala ~/ 100)}',
                              prefixIcon: Icon(Icons.layers_rounded, color: A2Z.primaryOf(context)),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                          ),
                        ],
                      );
                    }),
                  ],
                  // ---- طريقة إنهاء العرض: بالتاريخ و/أو بالكمية ----
                  const Text('طريقة تحديد مدة العرض (تحدد متى ينتهي):',
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: CheckboxListTile(
                          dense: true,
                          controlAffinity: ListTileControlAffinity.leading,
                          value: byDate,
                          onChanged: (v) => setMState(() => byDate = v ?? false),
                          title: const Text('بالتاريخ', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
                        ),
                      ),
                      Expanded(
                        child: CheckboxListTile(
                          dense: true,
                          controlAffinity: ListTileControlAffinity.leading,
                          value: byQuantity,
                          onChanged: (v) => setMState(() => byQuantity = v ?? false),
                          title: const Text('بالكمية', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
                        ),
                      ),
                    ],
                  ),

                  // بالتاريخ: تاريخا البداية والنهاية
                  if (byDate) ...[
                    Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            onTap: () async {
                              final picked = await showDatePicker(
                                context: ctx,
                                initialDate: startAt,
                                firstDate: DateTime.now().subtract(const Duration(days: 1)),
                                lastDate: DateTime.now().add(const Duration(days: 365)),
                              );
                              if (picked != null) setMState(() => startAt = picked);
                            },
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                              decoration: BoxDecoration(
                                border: Border.all(color: A2Z.lineOf(context)),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                children: [
                                  Icon(Icons.play_circle_outline_rounded, size: 18, color: A2Z.primaryOf(context)),
                                  const SizedBox(width: 6),
                                  Flexible(child: Text('يبدأ: ${Dates.fmtDate(startAt.toIso8601String())}',
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700))),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: InkWell(
                            onTap: () async {
                              final picked = await showDatePicker(
                                context: ctx,
                                initialDate: endAt ?? startAt.add(const Duration(days: 7)),
                                firstDate: startAt,
                                lastDate: DateTime.now().add(const Duration(days: 365)),
                              );
                              if (picked != null) setMState(() => endAt = picked);
                            },
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                              decoration: BoxDecoration(
                                border: Border.all(color: A2Z.lineOf(context)),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                children: [
                                  Icon(Icons.event_busy_rounded, size: 18, color: A2Z.primaryOf(context)),
                                  const SizedBox(width: 6),
                                  Flexible(
                                      child: Text(
                                          'ينتهي: ${endAt == null ? 'اضغط للتحديد' : Dates.fmtDate(endAt!.toIso8601String())}',
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700))),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text('العرض يعمل ضمن هذه الفترة الزمنية فقط',
                        style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context))),
                    const SizedBox(height: 12),
                  ],

                  // بالكمية: حد الكمية المتاحة بسعر العرض
                  if (byQuantity) ...[
                    TextField(
                      controller: qtyLimitCtrl,
                      onTap: () => selectAllOnTap(qtyLimitCtrl),
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: InputDecoration(
                        labelText: 'حد الكمية المباعة بسعر العرض *',
                        hintText: 'مثال: 50',
                        helperText: 'نفاد الكمية يوقف العرض ويرجع السعر الأصلي تلقائياً',
                        prefixIcon: Icon(Icons.inventory_2_outlined, color: A2Z.primaryOf(context)),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text('بلا تواريخ محددة: العرض يُنشأ لحد أقصى 30 يوماً أو حتى نفاد الكمية',
                        style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context))),
                    const SizedBox(height: 12),
                  ],

                  TextField(
                    controller: badgeCtrl,
                    onTap: () => selectAllOnTap(badgeCtrl),
                    decoration: InputDecoration(
                      labelText: 'شارة العرض البارزة',
                      hintText: 'مثال: عرض خاص أو تخفيض حصري',
                      prefixIcon: Icon(Icons.stars_rounded, color: A2Z.primaryOf(context)),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                  const SizedBox(height: 22),

                  FilledButton.icon(
                    onPressed: () async {
                      if (titleCtrl.text.trim().isEmpty) {
                        toast(ctx, 'يرجى كتابة عنوان العرض', error: true);
                        return;
                      }
                      if (selectedStoreId == null) {
                        toast(ctx, 'يرجى اختيار المتجر', error: true);
                        return;
                      }
                      if (selectedProductIds.isEmpty) {
                        toast(ctx, 'حدد منتجاً واحداً على الأقل للعرض', error: true);
                        return;
                      }
                      if (!byDate && !byQuantity) {
                        toast(ctx, 'اختر طريقة تحديد المدة: بالتاريخ أو بالكمية (أو كليهما)', error: true);
                        return;
                      }
                      if (byDate && endAt == null) {
                        toast(ctx, 'حدد تاريخ انتهاء العرض', error: true);
                        return;
                      }
                      if (byDate && !endAt!.isAfter(startAt)) {
                        toast(ctx, 'تاريخ النهاية يجب أن يكون بعد تاريخ البداية', error: true);
                        return;
                      }
                      int? qtyLimit;
                      if (byQuantity) {
                        qtyLimit = int.tryParse(qtyLimitCtrl.text.trim()) ?? 0;
                        if (qtyLimit <= 0) {
                          toast(ctx, 'أدخل حد الكمية (رقماً أكبر من صفر)', error: true);
                          return;
                        }
                      }

                      // حساب المدة والبداية من التواريخ (بلا تواريخ: نافذة 30 يوماً)
                      // v16.21 (تقرير اختبار UI): منتقي التاريخ يعيد منتصف الليل —
                      // الفرق من «الآن» يقسَّم بالأيام ويُقرَّب لأعلى حتى يشمل اليوم
                      // الأخير كاملاً (اختيار ١٤→٢١ = ٧ أيام لا ٦)
                      final int durationDays = byDate
                          ? ((endAt!.difference(DateTime.now()).inHours) / 24).ceil().clamp(1, 365)
                          : 30;
                      final String? startsAtIso = byDate ? DateTime.now().toIso8601String() : null;

                      final productMap = productsOf(selectedStoreId!);
                      var okCount = 0;
                      var totalToCreate = 0;
                      String? lastError;

                      if (offerMode == 'BUNDLE') {
                        if (selectedProductIds.length < 2) {
                          toast(ctx, 'الباقة المجمعة تتطلب اختيار منتجين على الأقل', error: true);
                          return;
                        }
                        final sumHalala = selectedProductIds.fold<int>(0, (s, id) => s + (productMap[id]?.price ?? 0));
                        final bundleVal = int.tryParse(bundlePriceCtrl.text.trim()) ?? 0;
                        if (sumHalala <= 0 || bundleVal <= 0) {
                          toast(ctx, 'أدخل سعر الباقة الصحيح (أكبر من صفر)', error: true);
                          return;
                        }
                        final bundleHalala = bundleVal * 100;
                        if (bundleHalala >= sumHalala) {
                          toast(ctx, 'سعر الباقة يجب أن يكون أقل من مجموع أسعار الأصناف', error: true);
                          return;
                        }
                        final pct = ((1 - bundleHalala / sumHalala) * 100).round().clamp(1, 99);
                        totalToCreate = 1;
                        final res = await app.repo.createMerchantOffer(
                          storeId: selectedStoreId!,
                          title: titleCtrl.text.trim(),
                          desc: descCtrl.text.trim(),
                          productId: selectedProductIds.first,
                          discountPercent: pct,
                          offerPrice: bundleHalala,
                          badgeText: badgeCtrl.text.trim().isNotEmpty ? badgeCtrl.text.trim() : 'باقة توفير',
                          durationDays: durationDays,
                          startsAtIso: startsAtIso,
                          quantityLimit: qtyLimit,
                          offerMode: 'BUNDLE',
                          bundleProductIds: jsonEncode(selectedProductIds.toList()),
                        );
                        if (res.ok) {
                          okCount = 1;
                        } else {
                          lastError = res.message;
                        }
                      } else {
                        final payloads = <({int productId, int offerPriceHalala, int percent})>[];
                        for (final pid in selectedProductIds) {
                          final p = productMap[pid];
                          if (p == null) continue;
                          if (p.price <= 0) {
                            toast(ctx, '«${p.name}» سعره 0 — لا يمكن إنشاء عرض عليه', error: true);
                            return;
                          }
                          final ctrl = offerPriceCtrls[pid];
                          final v = int.tryParse((ctrl?.text ?? '').trim()) ?? 0;
                          if (v <= 0) {
                            toast(ctx, 'أدخل سعر العرض للمنتج «${p.name}»', error: true);
                            return;
                          }
                          final offerHalala = v * 100;
                          if (offerHalala >= p.price) {
                            toast(ctx, 'سعر العرض يجب أن يكون أقل من السعر الأساسي — «${p.name}»', error: true);
                            return;
                          }
                          final pct = ((1 - offerHalala / p.price) * 100).round();
                          payloads.add((
                            productId: pid,
                            offerPriceHalala: offerHalala,
                            percent: pct < 1 ? 1 : (pct > 99 ? 99 : pct),
                          ));
                        }
                        if (payloads.isEmpty) {
                          toast(ctx, 'تعذر تجهيز بيانات العرض — تحقق من المنتجات', error: true);
                          return;
                        }
                        totalToCreate = payloads.length;
                        for (final pl in payloads) {
                          final res = await app.repo.createMerchantOffer(
                            storeId: selectedStoreId!,
                            title: titleCtrl.text.trim(),
                            desc: descCtrl.text.trim(),
                            productId: pl.productId,
                            discountPercent: pl.percent,
                            offerPrice: pl.offerPriceHalala,
                            badgeText: badgeCtrl.text.trim().isNotEmpty ? badgeCtrl.text.trim() : 'عرض خاص',
                            durationDays: durationDays,
                            startsAtIso: startsAtIso,
                            quantityLimit: qtyLimit,
                            offerMode: 'SINGLE',
                          );
                          if (res.ok) {
                            okCount++;
                          } else {
                            lastError = res.message;
                          }
                        }
                      }

                      if (!ctx.mounted) return;
                      Navigator.pop(ctx);
                      if (okCount == totalToCreate && totalToCreate > 0) {
                        toast(context, 'تم نشر $okCount ${okCount == 1 ? 'عرض' : 'عروض'} بنجاح');
                      } else if (okCount > 0) {
                        toast(context, 'نجح $okCount و فشل ${totalToCreate - okCount} — ${lastError ?? ''}', warning: true);
                      } else {
                        toast(context, lastError ?? 'تعذر إنشاء العروض', error: true);
                      }
                      if (okCount > 0) {
                        setState(_reload);
                        app.bump();
                      }
                    },
                    icon: const Icon(Icons.check_circle_rounded),
                    label: const Text('نشر العروض الترويجية الآن ', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
                    style: FilledButton.styleFrom(
                      backgroundColor: A2Z.primaryOf(context),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    if (app.hasServerSession) {
      // الجلسة المتصلة: مسار العروض الخادمي الموقّع (review ← write)
      return ServerOffersView(initialStoreId: widget.storeId?.toString());
    }
    final me = app.me;
    if (me == null) {
      return const Scaffold(body: Center(child: Text('يرجى تسجيل الدخول أولاً')));
    }

    return Scaffold(
      appBar: A2ZAppBar(title: 'العروض الترويجية والصفقات'),
      floatingActionButton: FutureBuilder<List<dynamic>>(
        future: Future.wait([
          app.repo.myStores(me.id),
          app.repo.allMerchantProducts(me.id),
        ]),
        builder: (context, snap) {
          final stores = (snap.data?[0] as List<Store>?) ?? [];
          final products = (snap.data?[1] as List<Product>?) ?? [];
          return FloatingActionButton.extended(
            onPressed: stores.isEmpty ? null : () => _showAddOfferModal(context, stores, products),
            backgroundColor: A2Z.primaryOf(context),
            foregroundColor: Theme.of(context).colorScheme.onPrimary,
            icon: const Icon(Icons.add),
            label: const Text('عرض جديد', style: TextStyle(fontWeight: FontWeight.w800)),
          );
        },
      ),
      body: FutureBuilder<List<dynamic>>(
        future: _load,
        builder: (context, snap) {
          if (snap.hasError) {
            return ErrorRetryCard(label: 'تعذر جلب العروض الترويجية', error: '${snap.error}', onRetry: () => setState(_reload));
          }
          if (!snap.hasData) {
            return const LoadingView(label: 'جارٍ جلب العروض الترويجية…');
          }

          final stores = snap.data![0] as List<Store>;
          final allOffers = snap.data![1] as List<MerchantOffer>;
          final products = snap.data![2] as List<Product>;

          final activeStore = _activeStoreId != null
              ? stores.firstWhere((s) => s.id == _activeStoreId, orElse: () => stores.first)
              : (stores.isNotEmpty ? stores.first : null);

          final storeOffers = activeStore != null
              ? allOffers.where((o) => o.storeId == activeStore.id).toList()
              : allOffers;

          // خريطة أسماء المنتجات وأسعارها الأساسية للعرض في البطاقات
          final productMap = {for (final p in products) p.id: p};

          if (stores.isEmpty) {
            return const EmptyState(
              icon: Icons.storefront_outlined,
              title: 'لا يوجد متجر مسجل',
              sub: 'سجّل منشأتك التجارية أولاً ثم عد لإنشاء العروض',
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

              // 2) مؤشرات العروض
              Row(
                children: [
                  Expanded(
                    child: _buildMetric(
                      title: 'العروض الحية',
                      value: '${storeOffers.where((o) => o.liveNow).length}',
                      subtitle: 'تعمل الآن للزبائن',
                      icon: Icons.local_offer_rounded,
                      color: A2Z.primaryOf(context),
                      bgColor: A2Z.infoSoftOf(context),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _buildMetric(
                      title: 'إجمالي المبيعات بالعرض',
                      value: '${storeOffers.fold<int>(0, (s, o) => s + o.soldCount)}',
                      subtitle: 'قطع بيعت بسعر العرض',
                      icon: Icons.shopping_cart_checkout_rounded,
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
                  Text('قائمة العروض والصفقات الحالية:', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14.5, color: A2Z.inkOf(context))),
                  Text('${storeOffers.length} عرض', style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context), fontWeight: FontWeight.bold)),
                ],
              ),
              const SizedBox(height: 10),

              // 4) بطاقات العروض
              if (storeOffers.isEmpty)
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
                      Icon(Icons.local_offer_outlined, size: 48, color: A2Z.ink3Of(context)),
                      SizedBox(height: 12),
                      Text('لا توجد عروض ترويجية حالياً', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: A2Z.inkSoftOf(context))),
                      SizedBox(height: 6),
                      Text('اضغط على "عرض جديد" لإنشاء صفقات ترويجية وشارات متميزة لزبائن متجرك.',
                          textAlign: TextAlign.center, style: TextStyle(fontSize: 11.5, color: A2Z.inkSoftOf(context))),
                    ],
                  ),
                )
              else
                ...storeOffers.map((o) => _buildOfferCard(context, app, o, productMap)),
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

  // ============ بطاقة عرض واحد — السعر الأساسي مشطوب + سعر العرض ============
  Widget _buildOfferCard(BuildContext context, AppState app, MerchantOffer o, Map<int, Product> productMap) {
    final product = o.productId != null ? productMap[o.productId] : null;
    final qtyLeft = o.quantityLimit != null ? (o.quantityLimit! - o.soldCount) : null;
    final soldOut = qtyLeft != null && qtyLeft <= 0;

    // شريط السعر: الأساسي مشطوب ← سعر العرض + نسبة الخصم
    Widget priceBlock;
    if (product != null && o.offerPrice != null) {
      priceBlock = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            Money.fmt(product.price, withSymbol: true),
            style: TextStyle(
                fontSize: 13, color: A2Z.ink3Of(context), decoration: TextDecoration.lineThrough, decorationColor: A2Z.ink3Of(context)),
          ),
          const SizedBox(width: 8),
          Text(
            Money.fmt(o.offerPrice!, withSymbol: true),
            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: A2Z.primaryOf(context)),
          ),
          const SizedBox(width: 8),
          if (o.discountPercent > 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(color: A2Z.warnSoftOf(context), borderRadius: BorderRadius.circular(20)),
              child: Text(
                'خصم ${o.discountPercent}%',
                style: TextStyle(color: A2Z.warnOf(context), fontWeight: FontWeight.w800, fontSize: 11),
              ),
            ),
        ],
      );
    } else {
      priceBlock = o.offerPrice != null
          ? Text('سعر العرض: ${Money.fmt(o.offerPrice!, withSymbol: true)}',
              style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: A2Z.primaryOf(context)))
          : Text('عرض ترويجي عام على المتجر',
              style: TextStyle(fontSize: 11.5, color: A2Z.inkSoftOf(context), fontWeight: FontWeight.w700));
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: A2Z.infoSoftOf(context),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: A2Z.infoOf(context)),
                  ),
                  child: Text(
                    o.badgeText,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: A2Z.primaryOf(context), fontWeight: FontWeight.w800, fontSize: 11.5),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // حالة العرض: يعمل الآن / منتهي / نفدت الكمية
              StatusChip(
                o.liveNow ? 'يعمل الآن' : (soldOut ? 'نفدت الكمية' : 'منتهي'),
                tone: o.liveNow ? 'ok' : 'mute',
                small: true,
              ),
            ],
          ),
          const SizedBox(height: 10),

          Row(
            children: [
              Expanded(
                child: Text(
                  o.title,
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: A2Z.inkOf(context)),
                ),
              ),
              if (o.isBundle)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: A2Z.primaryOf(context).withValues(alpha: 0.10), borderRadius: BorderRadius.circular(8)),
                  child: Text('باقة (${o.bundleIdsList.length} أصناف)',
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: A2Z.primaryOf(context))),
                ),
            ],
          ),
          if (product != null) ...[
            const SizedBox(height: 4),
            Row(
              children: [
                Icon(Icons.inventory_2_outlined, size: 14, color: A2Z.inkSoftOf(context)),
                const SizedBox(width: 4),
                Text('المنتج: ${product.name}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: A2Z.inkSoftOf(context))),
              ],
            ),
          ],
          if (o.desc.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(o.desc, style: TextStyle(fontSize: 12, color: A2Z.inkSoftOf(context))),
          ],
          const SizedBox(height: 10),
          priceBlock,
          const Divider(height: 20),

          // تفاصيل المدة والكمية والمبيعات
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.timer_outlined, size: 13, color: A2Z.inkSoftOf(context)),
                        const SizedBox(width: 4),
                        Text(
                          o.liveNow ? 'ينتهي بعد ${o.daysLeft} يوم' : (soldOut ? 'توقف بنفاد الكمية' : 'انتهى العرض'),
                          style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context)),
                        ),
                      ],
                    ),
                    if (o.quantityLimit != null) ...[
                      const SizedBox(height: 2),
                      Text('متبقي: ${qtyLeft! < 0 ? 0 : qtyLeft} من ${o.quantityLimit}',
                          style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context))),
                    ],
                    const SizedBox(height: 2),
                    Text('بيع ${o.soldCount} ${o.productId != null ? 'وحدة' : 'مرة'} بسعر العرض',
                        style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context))),
                  ],
                ),
              ),
              IconButton(
                onPressed: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (dCtx) => AlertDialog(
                      title: const Text('حذف العرض'),
                      content: Text('هل أنت متأكد من حذف العرض (${o.title})؟'),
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
                    await app.repo.deleteMerchantOffer(o.id);
                    if (!context.mounted) return;
                    toast(context, 'تم حذف العرض بنجاح');
                    setState(_reload);
                    app.bump();
                  }
                },
                icon: Icon(Icons.delete_outline_rounded, color: A2Z.destructiveOf(context), size: 20),
                tooltip: 'حذف العرض',
              ),
            ],
          ),
        ],
      ),
    );
  }
}
