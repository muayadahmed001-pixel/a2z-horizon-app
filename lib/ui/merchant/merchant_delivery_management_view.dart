// ============================================================
// A2Z HORIZON — واجهة إدارة التوصيل وأسطول الكباتن
// شاشة مستقلة مخصصة لزر "التوصيل" في لوحة إدارة التاجر
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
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
  final double _deliveryRadiusKm = 12.0;
  String _fleetMode = 'A2Z_FLEET'; // 'A2Z_FLEET' or 'SELF_FLEET'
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
  }
  void _reload() {
    final app = context.read<AppState>();
    _load = Future.wait([
      app.repo.myStores(app.me!.id),
      app.repo.ordersForMerchantUser(app.me!.id, limit: 100),
    ]);
  }

  @override
  void dispose() {
    _minFreeCtrl.dispose();
    _customFeeCtrl.dispose();
    super.dispose();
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

          final activeStore = _selectedStoreId != null
              ? stores.firstWhere((s) => s.id == _selectedStoreId, orElse: () => stores.first)
              : (stores.isNotEmpty ? stores.first : null);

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
                      color: const Color(0xFF0D47A1),
                      bgColor: const Color(0xFFEFF6FF),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _buildMetricCard(
                      title: 'التوصيل المجاني',
                      value: activeStore != null ? '${activeStore.minFreeDelivery ~/ 100} ر.ي' : '1,000 ر.ي',
                      subtitle: 'للطلبات المؤهلة',
                      icon: Icons.card_giftcard_rounded,
                      color: const Color(0xFF059669),
                      bgColor: const Color(0xFFECFDF5),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _buildMetricCard(
                      title: 'المسلّمة بنجاح',
                      value: '${completedDeliveryOrders.length}',
                      subtitle: 'تمت مصادقة PIN',
                      icon: Icons.verified_rounded,
                      color: const Color(0xFF7C3AED),
                      bgColor: const Color(0xFFF5F3FF),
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
                      color: Colors.black.withValues(alpha: 0.03),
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
                            color: const Color(0xFF0D47A1).withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(Icons.tune_rounded, color: Color(0xFF0D47A1), size: 20),
                        ),
                        const SizedBox(width: 10),
                        const Text(
                          'إعدادات وسياسة التوصيل للمتجر',
                          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14.5, color: Color(0xFF1E293B)),
                        ),
                      ],
                    ),
                    const Divider(height: 24),

                    // 1) أنواع الطلب والاستلام المعتمدة بالمتجر
                    const Text('أنواع الطلب والاستلام المعتمدة:', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilterChip(
                          selected: _allowDelivery,
                          label: const Text('توصيل لموقع العميل 🛵'),
                          selectedColor: const Color(0xFFDBEAFE),
                          checkmarkColor: const Color(0xFF0D47A1),
                          onSelected: (v) => setState(() => _allowDelivery = v),
                        ),
                        FilterChip(
                          selected: _allowPickup,
                          label: const Text('استلام سفري من المحل 🛍️'),
                          selectedColor: const Color(0xFFDBEAFE),
                          checkmarkColor: const Color(0xFF0D47A1),
                          onSelected: (v) => setState(() => _allowPickup = v),
                        ),
                        FilterChip(
                          selected: _allowDineIn,
                          label: const Text('حجز طاولة ومحلي 🍽️'),
                          selectedColor: const Color(0xFFDBEAFE),
                          checkmarkColor: const Color(0xFF0D47A1),
                          onSelected: (v) => setState(() => _allowDineIn = v),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // 2) سياسة تسعير التوصيل (مجاني، مدفوع، أو الاثنين معاً)
                    const Text('سياسة تسعير التوصيل للتاجر:', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: ChoiceChip(
                            selected: _pricingPolicy == 'FREE_ONLY',
                            label: const Text('مجاني بالكامل', style: TextStyle(fontSize: 11)),
                            onSelected: (_) => setState(() => _pricingPolicy = 'FREE_ONLY'),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: ChoiceChip(
                            selected: _pricingPolicy == 'PAID_ONLY',
                            label: const Text('مدفوع برسوم', style: TextStyle(fontSize: 11)),
                            onSelected: (_) => setState(() => _pricingPolicy = 'PAID_ONLY'),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: ChoiceChip(
                            selected: _pricingPolicy == 'BOTH',
                            label: const Text('مجاني ومدفوع معاً', style: TextStyle(fontSize: 11)),
                            onSelected: (_) => setState(() => _pricingPolicy = 'BOTH'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // خيار أسطول التوصيل
                    const Text('نمط أسطول التوصيل المعتمد:', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            onTap: () => setState(() => _fleetMode = 'A2Z_FLEET'),
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
                              decoration: BoxDecoration(
                                color: _fleetMode == 'A2Z_FLEET' ? const Color(0xFFEFF6FF) : Colors.white,
                                border: Border.all(
                                  color: _fleetMode == 'A2Z_FLEET' ? const Color(0xFF0D47A1) : const Color(0xFFCBD5E1),
                                  width: _fleetMode == 'A2Z_FLEET' ? 1.8 : 1,
                                ),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Column(
                                children: [
                                  Icon(Icons.electric_moped_rounded,
                                      color: _fleetMode == 'A2Z_FLEET' ? const Color(0xFF0D47A1) : Colors.grey.shade600,
                                      size: 24),
                                  const SizedBox(height: 4),
                                  Text(
                                    'كباتن منصة A2Z',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 11.5,
                                      color: _fleetMode == 'A2Z_FLEET' ? const Color(0xFF0D47A1) : Colors.grey.shade800,
                                    ),
                                  ),
                                  const Text('توزيع آلي فوري', style: TextStyle(fontSize: 10, color: Colors.grey)),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: InkWell(
                            onTap: () => setState(() => _fleetMode = 'SELF_FLEET'),
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
                              decoration: BoxDecoration(
                                color: _fleetMode == 'SELF_FLEET' ? const Color(0xFFEFF6FF) : Colors.white,
                                border: Border.all(
                                  color: _fleetMode == 'SELF_FLEET' ? const Color(0xFF0D47A1) : const Color(0xFFCBD5E1),
                                  width: _fleetMode == 'SELF_FLEET' ? 1.8 : 1,
                                ),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Column(
                                children: [
                                  Icon(Icons.store_mall_directory_rounded,
                                      color: _fleetMode == 'SELF_FLEET' ? const Color(0xFF0D47A1) : Colors.grey.shade600,
                                      size: 24),
                                  const SizedBox(height: 4),
                                  Text(
                                    'توصيل المتجر الذاتي',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 11.5,
                                      color: _fleetMode == 'SELF_FLEET' ? const Color(0xFF0D47A1) : Colors.grey.shade800,
                                    ),
                                  ),
                                  const Text('كباتن خاصين بالمتجر', style: TextStyle(fontSize: 10, color: Colors.grey)),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // تنبيه ذكي لنطاق التاجر مقابل أسطول المنصة
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEFF6FF),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFBFDBFE)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.info_outline, color: Color(0xFF1E40AF), size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'داخل نطاق ${_deliveryRadiusKm.toStringAsFixed(0)} كم يغطيه أسطول المتجر، وخارج هذا النطاق أو للطلبات المجمعة يتولاه كباتن منصة A2Z تلقائياً.',
                              style: const TextStyle(fontSize: 11, color: Color(0xFF1E40AF), fontWeight: FontWeight.w700),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // نطاق التوصيل بالكيلومتر (عرض فقط — لا يوجد حقل مخزّن للنطاق بعد)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('نطاق التغطية الجغرافية:', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                          decoration: BoxDecoration(
                            color: A2Z.softBgOf(context),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            'مرجعي: ${_deliveryRadiusKm.toStringAsFixed(0)} كم من المتجر',
                            style: TextStyle(color: A2Z.inkOf(context), fontWeight: FontWeight.w800, fontSize: 11.5),
                          ),
                        ),
                      ],
                    ),
                    // النطاق غير مدعوم في updateStoreDelivery (يحفظ minFreeDelivery فقط) — معطّل بصراحة
                    Slider(
                      value: _deliveryRadiusKm,
                      min: 3.0,
                      max: 30.0,
                      divisions: 27,
                      activeColor: const Color(0xFF0D47A1),
                      inactiveColor: A2Z.lineOf(context),
                      label: '${_deliveryRadiusKm.toInt()} كم',
                      onChanged: null,
                    ),
                    Text(
                      'تحديد نطاق التغطية من الخريطة سيُحفظ عند ربط الخريطة — الحد الأدنى للتوصيل المجاني أدناه يُحفظ فعلياً',
                      style: TextStyle(fontSize: 10.5, color: A2Z.inkSoftOf(context)),
                    ),
                    const SizedBox(height: 10),

                    // الحد الأدنى للتوصيل المجاني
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
                              prefixIcon: const Icon(Icons.attach_money_rounded, size: 20, color: Color(0xFF0D47A1)),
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
                                  final amountVal = int.tryParse(_minFreeCtrl.text.trim()) ?? 1000;
                                  final amountCents = amountVal * 100;
                                  setState(() => _isSavingSettings = true);
                                  await app.repo.updateStoreDelivery(
                                    ownerId: me.id,
                                    storeId: activeStore.id,
                                    minFreeDelivery: amountCents,
                                  );
                                  if (!context.mounted) return;
                                  setState(() => _isSavingSettings = false);
                                  // يُحفظ فعلياً الحد الأدنى للتوصيل المجاني فقط (لا يوجد حقل للنطاق/الأسطول بعد)
                                  toast(context, 'تم حفظ الحد الأدنى للتوصيل المجاني للمتجر ✓');
                                  app.bump();
                                },
                          icon: _isSavingSettings
                              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                              : const Icon(Icons.save_rounded, size: 18),
                          label: const Text('حفظ الإعدادات', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF0D47A1),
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
                          color: _selectedTab == 0 ? const Color(0xFF0D47A1) : Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: _selectedTab == 0 ? const Color(0xFF0D47A1) : const Color(0xFFCBD5E1),
                          ),
                        ),
                        child: Text(
                          'الطلبات الجارية والتوصيل (${activeDeliveryOrders.length})',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 12.5,
                            color: _selectedTab == 0 ? Colors.white : const Color(0xFF334155),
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
                          color: _selectedTab == 1 ? const Color(0xFF0D47A1) : Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: _selectedTab == 1 ? const Color(0xFF0D47A1) : const Color(0xFFCBD5E1),
                          ),
                        ),
                        child: Text(
                          'المكتملة والمسلّمة (${completedDeliveryOrders.length})',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 12.5,
                            color: _selectedTab == 1 ? Colors.white : const Color(0xFF334155),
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
              Text(title, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: color)),
              Icon(icon, color: color, size: 18),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: color),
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
          color: isInDelivery ? const Color(0xFF60A5FA) : A2Z.lineOf(context),
          width: isInDelivery ? 1.5 : 1.0,
        ),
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
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0D47A1).withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.receipt_rounded, color: Color(0xFF0D47A1), size: 18),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    ord.code,
                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: Color(0xFF0D47A1)),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: isDelivered
                      ? const Color(0xFFD1FAE5)
                      : (isInDelivery ? const Color(0xFFDBEAFE) : const Color(0xFFFEF3C7)),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  isDelivered
                      ? 'تم التسليم بنجاح ✓'
                      : (isInDelivery ? 'في الطريق للعميل 🛵' : 'قيد التحضير والتجهيز 🍳'),
                  style: TextStyle(
                    color: isDelivered
                        ? const Color(0xFF065F46)
                        : (isInDelivery ? const Color(0xFF1E40AF) : const Color(0xFF92400E)),
                    fontWeight: FontWeight.w800,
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
              const Icon(Icons.location_on_outlined, size: 16, color: Color(0xFF64748B)),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  ord.address.isNotEmpty ? ord.address : 'عنوان محلي غير محدد',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF334155)),
                ),
              ),
            ],
          ),
          if (ord.note.isNotEmpty) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                const Icon(Icons.speaker_notes_outlined, size: 15, color: Color(0xFF64748B)),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'ملاحظة العميل: ${ord.note}',
                    style: const TextStyle(fontSize: 11, color: Color(0xFF64748B), fontStyle: FontStyle.italic),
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
                  const Text('إجمالي الطلب:', style: TextStyle(fontSize: 10.5, color: Color(0xFF64748B))),
                  Text(
                    '${Money.fmt(ord.total)} ر.ي',
                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14.5, color: Color(0xFF0D47A1)),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFCBD5E1)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.key_rounded, size: 14, color: Color(0xFF0D47A1)),
                    const SizedBox(width: 6),
                    Text(
                      'رمز التسليم: ${ord.deliveryPin}',
                      style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12, color: Color(0xFF0D47A1)),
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
                const CircleAvatar(
                  radius: 14,
                  backgroundColor: Color(0xFF0D47A1),
                  child: Icon(Icons.person, size: 16, color: Colors.white),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ord.riderId == null
                      ? const Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('كابتن التوصيل المعين', style: TextStyle(fontSize: 10, color: Color(0xFF64748B))),
                            Text('لم يُعيَّن كابتن بعد', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 11.5)),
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
                                const Text('كابتن التوصيل المعين', style: TextStyle(fontSize: 10, color: Color(0xFF64748B))),
                                Text(
                                  snap.connectionState == ConnectionState.waiting && !snap.hasData
                                      ? 'جارٍ جلب بيانات الكابتن…'
                                      : (name == null || name.isEmpty ? 'لم يُعيَّن كابتن بعد' : '$name ($phone)'),
                                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 11.5),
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
                            : () async {
                                // فتح تطبيق الاتصال برقم الكابتن الحقيقي
                                try {
                                  final ok = await launchUrl(Uri(scheme: 'tel', path: phone));
                                  if (!ok && context.mounted) toast(context, 'تعذر فتح تطبيق الاتصال على هذا الجهاز', error: true);
                                } catch (_) {
                                  if (!context.mounted) return;
                                  toast(context, 'تعذر فتح تطبيق الاتصال — اتصل بالكابتن على $phone', error: true);
                                }
                              },
                        icon: const Icon(Icons.phone_in_talk_rounded, color: Color(0xFF059669), size: 20),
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
          Icon(icon, size: 48, color: const Color(0xFF94A3B8)),
          const SizedBox(height: 12),
          Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: Color(0xFF334155))),
          const SizedBox(height: 6),
          Text(subtitle, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B))),
        ],
      ),
    );
  }
}
