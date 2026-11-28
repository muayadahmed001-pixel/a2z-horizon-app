// ============================================================
// A2Z HORIZON — واجهة العروض الترويجية والصفقات
// شاشة مستقلة مخصصة لزر "العروض" في لوحة إدارة التاجر
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/format.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';

class MerchantPromotionsOffersView extends StatefulWidget {
  final int? storeId;
  const MerchantPromotionsOffersView({super.key, this.storeId});

  @override
  State<MerchantPromotionsOffersView> createState() => _MerchantPromotionsOffersViewState();
}

class _MerchantPromotionsOffersViewState extends State<MerchantPromotionsOffersView> {
  int? _activeStoreId;
  // إصلاح تدقيق الويب: future مخزن + حالة خطأ مرئية
  Future<List<dynamic>>? _load;

  @override
  void initState() {
    super.initState();
    _activeStoreId = widget.storeId;
    _reload();
  }

  void _reload() {
    final app = context.read<AppState>();
    _load = Future.wait([
      app.repo.myStores(app.me!.id),
      app.repo.allActiveOffers(),
    ]);
  }

  void _showAddOfferModal(BuildContext context, List<Store> stores, List<Product> products) {
    final app = context.read<AppState>();
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final discountPercentCtrl = TextEditingController(text: '20');
    final offerPriceCtrl = TextEditingController();
    final badgeCtrl = TextEditingController(text: 'عرض خاص 🔥');
    int? selectedStoreId = _activeStoreId ?? (stores.isNotEmpty ? stores.first.id : null);
    int? selectedProductId;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setMState) {
          final storeProducts = selectedStoreId != null
              ? products.where((p) => p.storeId == selectedStoreId).toList()
              : products;

          return Container(
            height: MediaQuery.of(ctx).size.height * 0.88,
            decoration: const BoxDecoration(
              color: Colors.white,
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
                      decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(4)),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Row(
                    children: [
                      Icon(Icons.local_offer_rounded, color: Color(0xFF0D47A1), size: 24),
                      SizedBox(width: 8),
                      Text('إضافة عرض ترويجي جديد 🏷️', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const Text('ستظهر العروض في لافتة المتجر بالسوق لجذب آلاف الزبائن', style: TextStyle(fontSize: 11.5, color: Colors.grey)),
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
                      onChanged: (v) => setMState(() {
                        selectedStoreId = v;
                        selectedProductId = null;
                      }),
                    ),
                    const SizedBox(height: 14),
                  ],

                  TextField(
                    controller: titleCtrl,
                    decoration: InputDecoration(
                      labelText: 'عنوان العرض *',
                      hintText: 'مثال: وجبة التوفير العائلية أو خصم الصيف',
                      prefixIcon: const Icon(Icons.campaign_rounded, color: Color(0xFF0D47A1)),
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
                      prefixIcon: const Icon(Icons.description_outlined, color: Color(0xFF0D47A1)),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // اختيار المنتج إن وُجد
                  const Text('ربط العرض بمنتج معين (اختياري):', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<int?>(
                    initialValue: selectedProductId,
                    decoration: InputDecoration(
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    ),
                    items: [
                      const DropdownMenuItem<int?>(value: null, child: Text('عرض عام على المتجر')),
                      ...storeProducts.map((p) => DropdownMenuItem<int?>(
                            value: p.id,
                            child: Text('${p.name} (${Money.fmt(p.price)} ر.ي)'),
                          )),
                    ],
                    onChanged: (v) => setMState(() => selectedProductId = v),
                  ),
                  const SizedBox(height: 14),

                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: discountPercentCtrl,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: 'نسبة الخصم %',
                            hintText: '20',
                            prefixIcon: const Icon(Icons.percent_rounded, color: Color(0xFF0D47A1)),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: offerPriceCtrl,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: 'سعر العرض المباشر (ر.ي)',
                            hintText: 'اختياري',
                            prefixIcon: const Icon(Icons.attach_money_rounded, color: Color(0xFF0D47A1)),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  TextField(
                    controller: badgeCtrl,
                    decoration: InputDecoration(
                      labelText: 'شارة العرض البارزة',
                      hintText: 'مثال: عرض خاص 🔥 أو تخفيض حصري ⚡',
                      prefixIcon: const Icon(Icons.stars_rounded, color: Color(0xFF0D47A1)),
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
                      final discPct = int.tryParse(discountPercentCtrl.text.trim()) ?? 0;
                      final offPrice = offerPriceCtrl.text.trim().isNotEmpty
                          ? (int.tryParse(offerPriceCtrl.text.trim()) ?? 0) * 100
                          : null;

                      final res = await app.repo.createMerchantOffer(
                        storeId: selectedStoreId!,
                        title: titleCtrl.text.trim(),
                        desc: descCtrl.text.trim(),
                        productId: selectedProductId,
                        discountPercent: discPct,
                        offerPrice: offPrice,
                        badgeText: badgeCtrl.text.trim().isNotEmpty ? badgeCtrl.text.trim() : 'عرض خاص 🔥',
                      );

                      if (!ctx.mounted) return;
                      Navigator.pop(ctx);
                      toast(context, res.message, error: !res.ok);
                      if (res.ok) {
                        setState(() {});
                        app.bump();
                      }
                    },
                    icon: const Icon(Icons.check_circle_rounded),
                    label: const Text('نشر العرض الترويجي الآن 🚀', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF0D47A1),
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
    final me = app.me;
    if (me == null) {
      return const Scaffold(body: Center(child: Text('يرجى تسجيل الدخول أولاً')));
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0D47A1),
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Text(
          'العروض الترويجية والصفقات 🏷️',
          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
        ),
      ),
      floatingActionButton: FutureBuilder<List<dynamic>>(
        future: Future.wait([
          app.repo.myStores(me.id),
          app.repo.allMerchantProducts(me.id),
        ]),
        builder: (context, snap) {
          final stores = (snap.data?[0] as List<Store>?) ?? [];
          final products = (snap.data?[1] as List<Product>?) ?? [];
          return FloatingActionButton.extended(
            onPressed: () => _showAddOfferModal(context, stores, products),
            backgroundColor: const Color(0xFF0D47A1),
            foregroundColor: Colors.white,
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

          final activeStore = _activeStoreId != null
              ? stores.firstWhere((s) => s.id == _activeStoreId, orElse: () => stores.first)
              : (stores.isNotEmpty ? stores.first : null);

          final storeOffers = activeStore != null
              ? allOffers.where((o) => o.storeId == activeStore.id).toList()
              : allOffers;

          return ListView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            children: [
              // 1) محدد الفرع
              if (stores.length > 1) ...[
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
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
                              const Icon(Icons.storefront_rounded, size: 18, color: Color(0xFF0D47A1)),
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

              // 2) مؤشرات العروض
              Row(
                children: [
                  Expanded(
                    child: _buildMetric(
                      title: 'العروض النشطة',
                      value: '${storeOffers.length}',
                      subtitle: 'معروضة للزبائن',
                      icon: Icons.local_offer_rounded,
                      color: const Color(0xFF0D47A1),
                      bgColor: const Color(0xFFEFF6FF),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _buildMetric(
                      title: 'متوسط الخصم',
                      value: storeOffers.isNotEmpty
                          ? '${(storeOffers.fold<int>(0, (s, o) => s + o.discountPercent) / storeOffers.length).round()}%'
                          : '0%',
                      subtitle: 'توفير للزبائن',
                      icon: Icons.discount_rounded,
                      color: const Color(0xFF059669),
                      bgColor: const Color(0xFFECFDF5),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // 3) عنوان القائمة
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('قائمة العروض والصفقات الحالية:', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14.5, color: Color(0xFF1E293B))),
                  Text('${storeOffers.length} عرض نشط', style: const TextStyle(fontSize: 12, color: Colors.grey, fontWeight: FontWeight.bold)),
                ],
              ),
              const SizedBox(height: 10),

              // 4) بطاقات العروض
              if (storeOffers.isEmpty)
                Container(
                  margin: const EdgeInsets.symmetric(vertical: 24),
                  padding: const EdgeInsets.all(32),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: const Column(
                    children: [
                      Icon(Icons.local_offer_outlined, size: 48, color: Color(0xFF94A3B8)),
                      SizedBox(height: 12),
                      Text('لا توجد عروض ترويجية حالياً', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: Color(0xFF334155))),
                      SizedBox(height: 6),
                      Text('اضغط على "عرض جديد" لإنشاء صفقات ترويجية وشارات متميزة لزبائن متجرك.',
                          textAlign: TextAlign.center, style: TextStyle(fontSize: 11.5, color: Color(0xFF64748B))),
                    ],
                  ),
                )
              else
                ...storeOffers.map((o) => _buildOfferCard(context, app, o)),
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

  Widget _buildOfferCard(BuildContext context, AppState app, MerchantOffer o) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFCBD5E1)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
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
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xFF93C5FD)),
                ),
                child: Text(
                  o.badgeText,
                  style: const TextStyle(color: Color(0xFF0D47A1), fontWeight: FontWeight.w800, fontSize: 11.5),
                ),
              ),
              if (o.discountPercent > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF3C7),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    'خصم ${o.discountPercent}%',
                    style: const TextStyle(color: Color(0xFF92400E), fontWeight: FontWeight.w800, fontSize: 11.5),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),

          Text(
            o.title,
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: Color(0xFF1E293B)),
          ),
          if (o.desc.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(o.desc, style: const TextStyle(fontSize: 12, color: Color(0xFF64748B))),
          ],
          const Divider(height: 20),

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              if (o.offerPrice != null)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('السعر في العرض:', style: TextStyle(fontSize: 10.5, color: Color(0xFF64748B))),
                    Text(
                      '${Money.fmt(o.offerPrice!)} ر.ي',
                      style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: Color(0xFF0D47A1)),
                    ),
                  ],
                )
              else
                const Text('عرض ترويجي عام على المتجر', style: TextStyle(fontSize: 11.5, color: Color(0xFF64748B), fontWeight: FontWeight.w700)),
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
                          style: FilledButton.styleFrom(backgroundColor: Colors.red),
                          onPressed: () => Navigator.pop(dCtx, true),
                          child: const Text('نعم، احذف'),
                        ),
                      ],
                    ),
                  );
                  if (ok == true) {
                    await app.repo.deleteMerchantOffer(o.id);
                    if (!context.mounted) return;
                    toast(context, 'تم حذف العرض بنجاح ✓');
                    setState(() {});
                    app.bump();
                  }
                },
                icon: const Icon(Icons.delete_outline_rounded, color: Colors.red, size: 20),
                tooltip: 'حذف العرض',
              ),
            ],
          ),
        ],
      ),
    );
  }
}
