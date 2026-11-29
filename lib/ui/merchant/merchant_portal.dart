// ============================================================
// A2Z HORIZON — بوابة التاجر: لوحة القيادة • الطلبات • القائمة • المحفظة • الشجرة
// (مطابقة حرفية 100% مع Next.js: merchant-portal.tsx, merchant-orders.tsx, merchant-menu.tsx)
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/constants.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/engine.dart' show hashPassword;
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/media_helpers.dart';
import '../common/widgets.dart';
import '../common/sheets.dart';
import '../common/premium.dart';
import '../notifications_screen.dart';
import 'merchant_reports_settlements_view.dart';
import 'merchant_shift_handover_view.dart';
import 'merchant_suppliers_payouts_view.dart';
import 'merchant_supply_procurement_view.dart';
import 'merchant_sales_analytics_view.dart';
import 'merchant_staff_view.dart';
import 'merchant_inventory_stock_view.dart';
import 'merchant_products_catalog_view.dart';
import 'merchant_categories_view.dart';
import 'merchant_delivery_management_view.dart';
import 'merchant_coupons_management_view.dart';
import 'merchant_promotions_offers_view.dart';
import 'merchant_modifiers_view.dart';

// المناطق اليمنية لتسجيل المتجر (تصميم مرجعي IMG-0041)
const List<String> kYemenRegions = [
  'صنعاء', 'عدن', 'تعز', 'الحديدة', 'حضرموت', 'إب', 'ذمار', 'حجة', 'صعدة', 'البيضاء',
  'المحويت', 'ريمة', 'الجوف', 'مأرب', 'عمران', 'لحج', 'أبين', 'شبوة', 'المهرة', 'سقطرى',
];

// ألوان ودلالات حالات الطلب
const Map<String, ({String label, Color color, Color soft})> kOrderStatusMeta = {
  'PENDING': (label: 'بانتظار التأكيد', color: Color(0xFFF59E0B), soft: Color(0xFFFEF3C7)),
  'CONFIRMED': (label: 'مؤكد', color: Color(0xFF0284C7), soft: Color(0xFFE0F2FE)),
  'IN_DELIVERY': (label: 'قيد التوصيل', color: Color(0xFF1D4ED8), soft: Color(0xFFDBEAFE)),
  'DELIVERED': (label: 'تم التسليم', color: Color(0xFF10B981), soft: Color(0xFFD1FAE5)),
  'CANCELLED': (label: 'ملغي', color: Color(0xFFEF4444), soft: Color(0xFFFEE2E2)),
};

class MerchantPortal extends StatefulWidget {
  const MerchantPortal({super.key});

  @override
  State<MerchantPortal> createState() => _MerchantPortalState();
}

class _MerchantPortalState extends State<MerchantPortal> {
  int tab = 0;
  int? activeStoreId; // null = كافة الفروع والمركز الرئيسي

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final tabs = [
      _MerchantHome(
        activeStoreId: activeStoreId,
        onSelectStore: (id) => setState(() => activeStoreId = id),
        onGoTab: (t) => setState(() => tab = t),
      ),
      _MerchantOrders(
        activeStoreId: activeStoreId,
        onSelectStore: (id) => setState(() => activeStoreId = id),
      ),
      _MerchantMenu(
        activeStoreId: activeStoreId,
        onSelectStore: (id) => setState(() => activeStoreId = id),
      ),
      _MerchantWallet(
        activeStoreId: activeStoreId,
      ),
      _MerchantMore(
        activeStoreId: activeStoreId,
        onSelectStore: (id) => setState(() => activeStoreId = id),
      ),
    ];
    return Scaffold(
      body: SafeArea(child: IndexedStack(index: tab, children: tabs)),
      // v15.4: شريط التنقل الفاخر الموحد — مؤشر منزلق متوهج + زجاجية واعية بالثيم
      bottomNavigationBar: PremiumNavBar(
        currentIndex: tab,
        onTap: (i) => setState(() => tab = i),
        destinations: [
          const PremiumNavDestination(
            icon: Icons.dashboard_outlined,
            activeIcon: Icons.dashboard_rounded,
            label: 'الرئيسية',
          ),
          PremiumNavDestination(
            icon: Icons.receipt_long_outlined,
            activeIcon: Icons.receipt_long_rounded,
            label: 'الطلبات',
            badge: app.unread,
          ),
          const PremiumNavDestination(
            icon: Icons.restaurant_menu,
            activeIcon: Icons.menu_book_rounded,
            label: 'القائمة',
          ),
          const PremiumNavDestination(
            icon: Icons.account_balance_wallet_outlined,
            activeIcon: Icons.account_balance_wallet_rounded,
            label: 'المحفظة',
          ),
          const PremiumNavDestination(
            icon: Icons.more_horiz,
            activeIcon: Icons.more_rounded,
            label: 'المزيد',
          ),
        ],
      ),
    );
  }
}

// ============================================================
// شاشات ومودالات الفروع والتوثيق وهوية المتجر (الجزء 2)
// ============================================================

/// نسخ رابط المتجر وكوده إلى الحافظة فعلياً (بدل رسالة شكلية)
Future<void> _copyStoreLink(BuildContext context, Store store) async {
  final text = 'https://a2z.market/s/${store.id}\nكود المتجر: STR-${store.id.toString().padLeft(4, '0')}\n${store.name}';
  try {
    await Clipboard.setData(ClipboardData(text: text));
    if (!context.mounted) return;
    toast(context, 'تم نسخ الرابط وكود المتجر');
  } catch (_) {
    if (!context.mounted) return;
    toast(context, 'تعذر النسخ إلى الحافظة — الرابط: https://a2z.market/s/${store.id}', error: true);
  }
}

void showStoreQrModal(BuildContext context, Store store) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (ctx) => Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 48,
            height: 5,
            decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(10)),
          ),
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.qr_code_2_rounded, color: A2Z.brandTextOf(context), size: 28),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'رمز كود المتجر للتسوق الذاتي',
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17, color: A2Z.inkOf(context)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'يمسح المتسوق هذا الرمز للدخول مباشرة إلى متجرك في السوق وإتمام التسوق الذاتي',
            style: TextStyle(fontSize: 11.5, color: A2Z.inkSoftOf(context)),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          Center(
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 16, offset: const Offset(0, 4)),
                ],
                border: Border.all(color: const Color(0xFF0D47A1).withValues(alpha: 0.2), width: 2),
              ),
              child: QrVisual(
                text: 'A2Z-STORE-${store.id}',
                size: 180,
              ),
            ),
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: A2Z.softBgOf(context),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: A2Z.lineOf(context)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                Flexible(
                  child: Column(
                    children: [
                      Text('اسم المنشأة', style: TextStyle(fontSize: 10.5, color: A2Z.inkSoftOf(context))),
                      const SizedBox(height: 2),
                      Text(
                        store.name,
                        style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.brandTextOf(context)),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
                Container(height: 24, width: 1, color: A2Z.lineOf(context)),
                Column(
                  children: [
                    Text('رقم المتجر', style: TextStyle(fontSize: 10.5, color: A2Z.inkSoftOf(context))),
                    const SizedBox(height: 2),
                    Text('STR-${store.id.toString().padLeft(4, '0')}', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.brandTextOf(context), fontFamily: 'monospace')),
                  ],
                ),
                Container(height: 24, width: 1, color: A2Z.lineOf(context)),
                Column(
                  children: [
                    Text('معرّف ID', style: TextStyle(fontSize: 10.5, color: A2Z.inkSoftOf(context))),
                    const SizedBox(height: 2),
                    Text('#${store.id}', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.brandTextOf(context))),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: () {
              Navigator.pop(ctx);
              // نسخ فعلي للرابط + كود المتجر إلى الحافظة
              _copyStoreLink(context, store);
            },
            icon: const Icon(Icons.share_rounded),
            label: const Text('مشاركة رابط وكود المتجر 📲', style: TextStyle(fontWeight: FontWeight.w800)),
            style: FilledButton.styleFrom(
              backgroundColor: A2Z.primaryOf(context),
              minimumSize: const Size.fromHeight(48),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),
          const SizedBox(height: 10),
        ],
      ),
    ),
  );
}

void showBranchVerificationRequiredDialog(BuildContext context, User me) {
  showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Row(
        children: [
          const Icon(Icons.verified_user_outlined, color: Color(0xFFF59E0B), size: 28),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'توثيق النشاط التجاري مطلوب',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: A2Z.inkOf(context)),
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'نظام A2Z يتيح إدارة فرع ومحفظة تجارية واحدة قبل التوثيق.',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: A2Z.inkOf(context)),
          ),
          const SizedBox(height: 8),
          Text(
            'لإضافة فروع إضافية ومحافظ تابعة جديدة، يشترط استكمال التوثيق التجاري ورفع السجل التجاري والترخيص الرسمي للمنشأة.',
            style: TextStyle(fontSize: 12, color: A2Z.inkSoftOf(context), height: 1.5),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text('لاحقاً', style: TextStyle(color: A2Z.inkSoftOf(context))),
        ),
        FilledButton.icon(
          onPressed: () {
            Navigator.pop(ctx);
            showCommercialVerificationSheet(context, context.read<AppState>(), me);
          },
          style: FilledButton.styleFrom(
            backgroundColor: A2Z.primaryOf(context),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          icon: const Icon(Icons.assignment_turned_in_rounded, size: 18),
          label: const Text('استكمال التوثيق التجاري الآن 📜', style: TextStyle(fontWeight: FontWeight.w800)),
        ),
      ],
    ),
  );
}

void showCommercialVerificationSheet(BuildContext context, AppState app, User me) {
  final regCtrl = TextEditingController();
  final taxCtrl = TextEditingController();
  String bizType = 'مؤسسة فردية';

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 20,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 48,
                  height: 5,
                  decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(10)),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Icon(Icons.workspace_premium_rounded, color: A2Z.brandTextOf(context), size: 28),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'التوثيق التجاري للمنشأة والفروع',
                      style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17, color: A2Z.inkOf(context)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              const Text(
                'توثيق المنشأة بالسجل التجاري الرسمي يتيح فتح فروع متعددة ومحافظ فرعية غير محدودة',
                style: TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
              ),
              const Divider(height: 24),

              TextField(
                controller: regCtrl,
                decoration: const InputDecoration(
                  labelText: 'رقم السجل التجاري *',
                  hintText: 'مثال: 01/23456',
                  prefixIcon: Icon(Icons.badge_outlined),
                ),
              ),
              const SizedBox(height: 12),

              TextField(
                controller: taxCtrl,
                decoration: const InputDecoration(
                  labelText: 'الرقم الضريبي / البطاقة الضريبية',
                  hintText: 'مثال: 900123456',
                  prefixIcon: Icon(Icons.receipt_long_outlined),
                ),
              ),
              const SizedBox(height: 12),

              DropdownButtonFormField<String>(
                initialValue: bizType,
                decoration: const InputDecoration(labelText: 'نوع الكيان التجاري *'),
                items: const [
                  DropdownMenuItem(value: 'مؤسسة فردية', child: Text('مؤسسة فردية')),
                  DropdownMenuItem(value: 'شركة تضامنية', child: Text('شركة تضامنية')),
                  DropdownMenuItem(value: 'شركة ذات مسؤولية محدودة (ذ.م.م)', child: Text('شركة ذات مسؤولية محدودة (ذ.م.م)')),
                  DropdownMenuItem(value: 'مكتب مهني / استشاري', child: Text('مكتب مهني / استشاري')),
                ],
                onChanged: (v) {
                  if (v != null) setS(() => bizType = v);
                },
              ),
              const SizedBox(height: 14),

              // وثيقة السجل التجاري والترخيص — لا يوجد رفع ملفات بعد: نصرّح بذلك بدل ادعاء الإرفاق
              Container(
                padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
                decoration: BoxDecoration(
                  color: A2Z.softBgOf(context),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: A2Z.lineOf(context),
                    width: 1.5,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.upload_file_outlined,
                      color: A2Z.brandTextOf(context),
                      size: 26,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'صورة السجل التجاري وترخيص البلدية — إرفاق لاحقاً من لوحة الإدارة',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 12.5,
                              color: A2Z.inkOf(context),
                            ),
                          ),
                          Text(
                            'لن يُسجَّل أي مستند هنا؛ يُطلب منك رفع النسخة الممسوحة عند مراجعة الإدارة للطلب',
                            style: TextStyle(fontSize: 10.5, color: A2Z.inkSoftOf(context)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              FilledButton(
                onPressed: () async {
                  if (regCtrl.text.trim().isEmpty) {
                    toast(ctx, 'يرجى إدخال رقم السجل التجاري', error: true);
                    return;
                  }
                  final res = await app.repo.submitCommercialKyc(
                    userId: me.id,
                    commercialRegNo: regCtrl.text.trim(),
                    taxNo: taxCtrl.text.trim().isEmpty ? 'لا يوجد' : taxCtrl.text.trim(),
                    businessType: bizType,
                    // لا يوجد ملف مرفق فعلاً — يُسجَّل نص صريح بذلك بدل اسم ملف وهمي
                    documentRef: 'المستند غير مرفق — بانتظار الرفع من لوحة الإدارة',
                  );
                  if (!ctx.mounted) return;
                  Navigator.pop(ctx);
                  toast(context, res.message, error: !res.ok);
                  if (res.ok) {
                    await app.refresh();
                    app.bump();
                  }
                },
                style: FilledButton.styleFrom(
                  backgroundColor: A2Z.primaryOf(context),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: const Text('اعتماد التوثيق التجاري وفتح الفروع 🚀', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

void showCreateHqDialog(BuildContext context, AppState app, User me) {
  final name = TextEditingController();
  final city = TextEditingController(text: 'صنعاء');
  final street = TextEditingController();
  String selectedKind = 'STORES';
  String selectedRegion = 'صنعاء';

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: Container(
          padding: const EdgeInsets.all(22),
          constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.9),
          child: ListView(
            children: [
              const Row(
                children: [
                  Text('🏗️', style: TextStyle(fontSize: 22)),
                  SizedBox(width: 8),
                  Text('انضم بنشاطك — تسجيل مركز / فرع تاجر جديد', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                ],
              ),
              const SizedBox(height: 4),
              Text('تصميم مرجعي معتمد: مطاعم • صيدليات • سوبرماركت • موردين وأعمال', style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context))),
              const Divider(height: 20),

              // بطاقات نوع مقدم الخدمة
              Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: () => setS(() => selectedKind = 'STORES'),
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: selectedKind == 'STORES' ? A2Z.primaryContainer : A2Z.surfaceOf(context),
                          border: Border.all(color: selectedKind == 'STORES' ? A2Z.primary : Colors.grey.shade300),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Column(
                          children: [
                            Text('🏪', style: TextStyle(fontSize: 20)),
                            SizedBox(height: 4),
                            Text('محلات ومتاجر', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: InkWell(
                      onTap: () => setS(() => selectedKind = 'SUPPLIERS'),
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: selectedKind == 'SUPPLIERS' ? A2Z.primaryContainer : A2Z.surfaceOf(context),
                          border: Border.all(color: selectedKind == 'SUPPLIERS' ? A2Z.primary : Colors.grey.shade300),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Column(
                          children: [
                            Text('🔧', style: TextStyle(fontSize: 20)),
                            SizedBox(height: 4),
                            Text('موردين وأعمال', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: InkWell(
                      onTap: () => setS(() => selectedKind = 'LEGAL'),
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: selectedKind == 'LEGAL' ? A2Z.primaryContainer : A2Z.surfaceOf(context),
                          border: Border.all(color: selectedKind == 'LEGAL' ? A2Z.primary : Colors.grey.shade300),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Column(
                          children: [
                            Text('⚖️', style: TextStyle(fontSize: 20)),
                            SizedBox(height: 4),
                            Text('استشارات', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              TextField(controller: name, decoration: const InputDecoration(labelText: 'اسم المنشأة أو الفرع التجاري *')),
              const SizedBox(height: 10),

              DropdownButtonFormField<String>(
                initialValue: selectedRegion,
                decoration: const InputDecoration(labelText: 'المحافظة / المنطقة *'),
                items: kYemenRegions.map((r) => DropdownMenuItem(value: r, child: Text(r))).toList(),
                onChanged: (v) {
                  if (v != null) setS(() => selectedRegion = v);
                },
              ),
              const SizedBox(height: 10),

              TextField(controller: city, decoration: const InputDecoration(labelText: 'المدينة *')),
              const SizedBox(height: 10),

              TextField(controller: street, decoration: const InputDecoration(labelText: 'الشارع / الحي (مثال: شارع الستين)')),
              const SizedBox(height: 12),

              // صورة واجهة النشاط — لا يوجد رفع فعلي بعد: نص صريح بدل ادعاء الإرفاق
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: A2Z.softBgOf(context),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: A2Z.lineOf(context)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.add_a_photo_outlined, color: A2Z.brandTextOf(context)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'صورة واجهة النشاط التجاري (اللافتة) — إرفاق لاحقاً من لوحة الإدارة',
                            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12, color: A2Z.inkOf(context)),
                          ),
                          Text(
                            'لا يُرفق أي ملف من هنا • السجل التجاري والترخيص يُرفعان في قسم التوثيق',
                            style: TextStyle(fontSize: 10, color: A2Z.inkSoftOf(context)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              FilledButton(
                onPressed: () async {
                  final bizName = name.text.trim();
                  if (bizName.isEmpty) {
                    toast(ctx, 'اكتب اسم المنشأة أو الفرع', error: true);
                    return;
                  }
                  final enteredCity = city.text.trim();
                  final enteredStreet = street.text.trim();
                  final stores = await app.repo.myStores(app.me!.id);
                  if (!ctx.mounted) return;
                  if (stores.isEmpty) {
                    // لا متجر بعد → لا يُنشأ أي متجر من هنا؛ يُرسل طلب انضمام حقيقي تراجعه الإدارة
                    final res = await app.repo.submitJoinRequest(
                      userId: me.id,
                      applicantName: me.name,
                      phone: me.phone,
                      username: me.username,
                      password: 'A2z#Req${DateTime.now().millisecondsSinceEpoch}',
                      bizName: bizName,
                      topCategory: selectedKind == 'SUPPLIERS' ? 'موردون وأعمال' : (selectedKind == 'LEGAL' ? 'استشارات' : 'متاجر ومحلات'),
                      activityType: selectedKind == 'STORES' ? 'محلات ومتاجر' : (selectedKind == 'SUPPLIERS' ? 'موردين وأعمال' : 'استشارات'),
                      city: enteredCity.isEmpty ? selectedRegion : enteredCity,
                      street: enteredStreet.isEmpty ? '$selectedRegion — يُحدد لاحقاً' : enteredStreet,
                      mapCoords: null,
                      licenseImageRef: null,
                    );
                    if (!ctx.mounted) return;
                    Navigator.pop(ctx);
                    toast(context, res.ok ? 'أُرسل طلب فتح النشاط للإدارة — سيتم التواصل معك بعد المراجعة' : res.message, error: !res.ok);
                    if (res.ok) app.bump();
                    return;
                  }
                  // يملك متجراً → إنشاء فرع حقيقي تحت المركز الرئيسي (العنوان يُدوَّن في الاسم حتى يدعم النظام عنوان الفرع)
                  final branchName = enteredCity.isNotEmpty && enteredCity != stores.first.city ? '$bizName — $enteredCity' : bizName;
                  try {
                    await app.repo.createBranch(ownerId: me.id, name: branchName, parentId: stores.first.id);
                  } catch (_) {
                    if (!ctx.mounted) return;
                    toast(ctx, 'تعذر إنشاء الفرع — تأكد أنك مالك المركز الرئيسي', error: true);
                    return;
                  }
                  if (!ctx.mounted) return;
                  Navigator.pop(ctx);
                  toast(context, enteredStreet.isEmpty ? 'أُنشئ الفرع «$branchName» تحت المركز الرئيسي ✓' : 'أُنشئ الفرع «$branchName» ✓ — الشارع/الحي لم يُحفظ بعد، أبلغ الإدارة بالعنوان');
                  app.bump();
                },
                child: const Text('تأكيد فتح وتسجيل الفرع 🚀'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}




// ============================================================
// الشاشة 7: لوحة القيادة الحية (OverviewTab — merchant-portal.tsx)
// ============================================================
class _MerchantHome extends StatefulWidget {
  final int? activeStoreId;
  final ValueChanged<int?> onSelectStore;
  final ValueChanged<int> onGoTab;
  const _MerchantHome({
    this.activeStoreId,
    required this.onSelectStore,
    required this.onGoTab,
  });

  @override
  State<_MerchantHome> createState() => _MerchantHomeState();
}

class _MerchantHomeState extends State<_MerchantHome> {
  static const Color kStorePrimaryBlue = Color(0xFF0D47A1);
  static const Color kStoreSkyBlue = Color(0xFF60A5FA);
  static const Color kStoreDarkCard = Color(0xFF151515);

  String _elapsedLabel(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'الآن';
    if (diff.inMinutes < 60) return 'منذ ${diff.inMinutes} دقيقة';
    if (diff.inHours < 24) return 'منذ ${diff.inHours} ساعة';
    return 'منذ ${diff.inDays} يوم';
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final me = app.me!;
    final now = DateTime.now();
    final startOfToday = DateTime(now.year, now.month, now.day);

    // SafeArea واحد يكفي: البوابة الأب (MerchantPortal) تغلّف IndexedStack بـ SafeArea بالفعل
    return Scaffold(
      body: RefreshIndicator(
          onRefresh: () async => app.bump(),
          child: FutureBuilder<List<dynamic>>(
            future: Future.wait([
              app.repo.merchantStats(me.id),
              app.repo.myStores(me.id),
              app.repo.orders(merchantId: me.id, limit: 100),
            ]),
            builder: (context, snap) {
              if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
                return const LoadingView(label: 'جارٍ تحميل لوحة قيادة المتجر…');
              }
              if (snap.hasError) {
                return ErrorRetryCard(label: 'تعذر تحميل البيانات', onRetry: () => context.read<AppState>().bump());
              }
              final stores = snap.data![1] as List<Store>;
              final allOrders = snap.data![2] as List<Order>;

              final primaryStore = stores.isNotEmpty ? stores.first : null;
              final activeStore = widget.activeStoreId != null
                  ? stores.firstWhere((s) => s.id == widget.activeStoreId, orElse: () => primaryStore!)
                  : primaryStore;

              final scopedOrders = widget.activeStoreId != null
                  ? allOrders.where((o) => o.storeId == widget.activeStoreId).toList()
                  : allOrders;

              final todaysOrders = scopedOrders.where((o) {
                final dt = DateTime.tryParse(o.createdAt);
                return dt != null && dt.isAfter(startOfToday) && o.status != OrderStatus.cancelled;
              }).toList();
              final todayRevenue = todaysOrders.fold<int>(0, (sum, o) => sum + o.total);
              final activeNowCount = scopedOrders.where((o) => [OrderStatus.pending, OrderStatus.confirmed, OrderStatus.inDelivery].contains(o.status)).length;
              final latestOrders = scopedOrders.take(5).toList();

              return ListView(
                padding: EdgeInsets.zero,
                children: [
                  // ============ 1) شريط التنقل العلوي (AppBar) ============
                  // v15.4.1: خلفية theme-aware بدل كريمي ثابت ينفجر في الوضع الليلي
                  Container(
                    color: A2Z.surfaceOf(context),
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        // أيقونات اليسار: تبديل البوابة + الوضع الليلي (حقيقي) واللغة
                        Row(
                          children: [
                            // إصلاح طلب المستخدم: زر واضح للتنقل بين لوحة العمل والمحفظة
                            const PortalSwitchPill(),
                            const SizedBox(width: 12),
                            // إصلاح زر الثيم: تبديل حقيقي محفوظ بدل الرسالة الشكلية
                            _buildAppBarCircleBtn(
                              icon: app.isNight ? Icons.wb_sunny_rounded : Icons.nightlight_round,
                              onTap: app.toggleTheme,
                            ),
                          ],
                        ),

                        // الشعار الملكي A2Z
                        const Text(
                          'A2Z',
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w900,
                            color: kStorePrimaryBlue,
                            letterSpacing: 2.5,
                          ),
                        ),

                        // أيقونات اليمين: الإعدادات والإشعارات
                        Row(
                          children: [
                            _buildAppBarCircleBtn(
                              icon: Icons.settings_outlined,
                              onTap: () => widget.onGoTab(4),
                            ),
                            const SizedBox(width: 12),
                            _buildAppBarCircleBtn(
                              icon: Icons.notifications_none_rounded,
                              badgeCount: app.unread,
                              onTap: () async {
                                await Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationsScreen()));
                                app.bump();
                              },
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  // ============ 2) كرت المتجر (البطاقة السوداء الفاخرة) ============
                  // بدون متجر: حالة فارغة صريحة بدل معرّف واسم وهميين
                  if (activeStore == null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                      child: Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: A2Z.surfaceOf(context),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: A2Z.lineOf(context)),
                        ),
                        child: Column(
                          children: [
                            const EmptyState(
                              icon: '🏪',
                              title: 'لا يوجد متجر بعد',
                              sub: 'سجّل منشأتك التجارية وانتظر موافقة الإدارة لتفعيل لوحة المتجر والمحفظة التجارية',
                            ),
                            FilledButton.icon(
                              onPressed: () => showCreateHqDialog(context, app, me),
                              icon: const Icon(Icons.add_business_rounded, size: 18),
                              label: const Text('تسجيل منشأة جديدة', style: TextStyle(fontWeight: FontWeight.w800)),
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                  Container(
                    margin: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: kStoreDarkCard,
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.25),
                          blurRadius: 20,
                          offset: const Offset(0, 10),
                        ),
                      ],
                    ),
                    child: Column(
                      children: [
                        // الجزء العلوي: المعرف والحالة + كود الـ QR
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Icon(Icons.account_circle, color: kStoreSkyBlue, size: 16),
                                    const SizedBox(width: 6),
                                    Text(
                                      'ID: SM-${activeStore.id.toString().padLeft(6, '0')}',
                                      style: const TextStyle(color: Color(0xFFAAAAAA), fontSize: 12, fontWeight: FontWeight.bold),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                // مفتاح فتح/إغلاق بمساحة لمس ≥ 44dp مع تأكيد عند الإغلاق
                                Row(
                                  children: [
                                    Switch(
                                      value: activeStore.isOpen == 1,
                                      activeThumbColor: A2Z.okOf(context),
                                      onChanged: (next) async {
                                        if (!next) {
                                          final ok = await A2ZDialogs.confirm(
                                            context,
                                            title: 'إغلاق المتجر مؤقتاً',
                                            message: 'لن تستقبل طلبات جديدة حتى تعيد فتح المتجر. الطلبات الجارية تُنجز كالمعتاد.',
                                            confirmLabel: 'إغلاق المتجر',
                                            cancelLabel: 'تراجع',
                                            danger: true,
                                            icon: Icons.storefront_rounded,
                                          );
                                          if (!ok || !context.mounted) return;
                                        }
                                        await app.repo.setStoreOpen(me.id, activeStore.id, next);
                                        if (!context.mounted) return;
                                        toast(context, next ? 'فُتح المتجر لاستقبال الطلبات 🟢' : 'أُغلق المتجر مؤقتاً 🔴');
                                        app.bump();
                                      },
                                    ),
                                    Text(
                                      activeStore.isOpen == 1 ? 'متاح الآن' : 'مغلق حالياً',
                                      style: TextStyle(
                                        color: activeStore.isOpen == 1 ? A2Z.okOf(context) : A2Z.destructiveOf(context),
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            // أيقونة QR المربعة البيضاء
                            InkWell(
                              onTap: () => showStoreQrModal(context, activeStore),
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Icon(Icons.qr_code_2_rounded, color: Colors.black, size: 24),
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 18),

                        // اسم المتجر باللون الأبيض الملكي فائق الوضوح
                        Text(
                          activeStore.name,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 21,
                            fontWeight: FontWeight.w900,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 3),
                        Text(
                          widget.activeStoreId == null
                              ? 'المركز الرئيسي • كافة الفروع مجمّعة (${stores.length})'
                              : '${activeStore.isBranch ? "فرع تجاري" : "المركز الرئيسي"} • ${activeStore.city}',
                          style: TextStyle(color: Colors.white.withValues(alpha: 0.65), fontSize: 11.5),
                          textAlign: TextAlign.center,
                        ),

                        const SizedBox(height: 20),

                        // إجراءات المتجر (5 أزرار دائرية)
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            _buildStoreActionCircle(
                              icon: Icons.more_horiz,
                              label: 'المزيد',
                              onTap: () => _showStoreOptionsModal(context, app, activeStore, stores),
                            ),
                            _buildStoreActionCircle(
                              icon: Icons.location_on_outlined,
                              label: 'الموقع',
                              onTap: () => _showLocationDialog(context, activeStore),
                            ),
                            _buildStoreActionCircle(
                              icon: Icons.share_outlined,
                              label: 'مشاركة',
                              onTap: () => _showShareDialog(context, activeStore),
                            ),
                            _buildStoreActionCircle(
                              icon: Icons.chat_bubble_outline,
                              label: 'المحادثة',
                              onTap: () => _showChatDialog(context, activeStore),
                            ),
                            _buildStoreActionCircle(
                              icon: Icons.star_outline,
                              label: 'التقييم',
                              onTap: () => _showRatingDialog(context, activeStore),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  // ============ 3) الشبكة الذهبية (4 أزرار ذهبية فخمة) ============
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    margin: const EdgeInsets.only(bottom: 16),
                    child: Row(
                      children: [
                        Expanded(
                          child: _buildGoldBtn(
                            icon: Icons.storefront_rounded,
                            label: 'الفروع',
                            onTap: () => _showBranchesSheet(context, app, stores, activeStore, me),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _buildGoldBtn(
                            icon: Icons.receipt_long_rounded,
                            label: 'التقارير',
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const MerchantReportsSettlementsView(),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _buildGoldBtn(
                            icon: Icons.bar_chart_rounded,
                            label: 'المبيعات',
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => MerchantSalesAnalyticsView(initialStoreId: activeStore?.id),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _buildGoldBtn(
                            icon: Icons.account_balance_wallet_rounded,
                            label: 'المحفظة',
                            onTap: () => widget.onGoTab(3),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // ============ 4) الشبكة البيضاء (3 أعمدة / 12 زر) ============
                  Container(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                    child: GridView.count(
                      crossAxisCount: 3,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      childAspectRatio: 0.96,
                      children: [
                        _buildWhiteBtn(
                          icon: Icons.people_alt_outlined,
                          label: 'الموظفين',
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => MerchantStaffView(initialStoreId: activeStore?.id),
                            ),
                          ),
                        ),
                        _buildWhiteBtn(
                          icon: Icons.layers_outlined,
                          label: 'الكميات',
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => MerchantInventoryStockView(initialStoreId: activeStore?.id),
                            ),
                          ),
                        ),
                        _buildWhiteBtn(
                          icon: Icons.inventory_2_outlined,
                          label: 'المنتجات',
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => MerchantProductsCatalogView(initialStoreId: activeStore?.id),
                            ),
                          ),
                        ),
                        _buildWhiteBtn(
                          icon: Icons.category_outlined,
                          label: 'التصنيفات',
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => MerchantCategoriesView(initialStoreId: activeStore?.id),
                            ),
                          ),
                        ),
                        _buildWhiteBtn(
                          icon: Icons.local_shipping_outlined,
                          label: 'التوصيل',
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => MerchantDeliveryManagementView(store: activeStore),
                            ),
                          ),
                        ),
                        _buildWhiteBtn(
                          icon: Icons.confirmation_number_outlined,
                          label: 'الخصومات والقسائم',
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => MerchantCouponsManagementView(storeId: activeStore?.id),
                            ),
                          ),
                        ),
                        _buildWhiteBtn(
                          icon: Icons.local_offer_outlined,
                          label: 'العروض',
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => MerchantPromotionsOffersView(storeId: activeStore?.id),
                            ),
                          ),
                        ),
                        _buildWhiteBtn(
                          icon: Icons.delivery_dining_outlined,
                          label: 'الموردين',
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => const MerchantSuppliersPayoutsView()),
                          ),
                        ),
                        _buildWhiteBtn(
                          icon: Icons.menu_book_outlined,
                          label: 'دفتر العهدة',
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => const MerchantShiftHandoverView()),
                          ),
                        ),
                        _buildWhiteBtn(
                          icon: Icons.tune_outlined,
                          label: 'الإضافات',
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => MerchantModifiersView(storeId: activeStore?.id),
                            ),
                          ),
                        ),
                        _buildWhiteBtn(
                          icon: Icons.business_outlined,
                          label: 'إضافة منشأة تجاري جديد',
                          onTap: () => showCreateHqDialog(context, app, me),
                        ),
                        _buildWhiteBtn(
                          icon: Icons.add_business_outlined,
                          label: 'إضافة فرع جديد',
                          onTap: () {
                            if (me.kyc != 'VERIFIED') {
                              showBranchVerificationRequiredDialog(context, me);
                            } else {
                              showCreateHqDialog(context, app, me);
                            }
                          },
                        ),
                      ],
                    ),
                  ),

                  // ============ 5) ملخص مبيعات اليوم والطلبات الحديثة ============
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: A2Z.surfaceOf(context),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: A2Z.lineOf(context)),
                        boxShadow: [
                          BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 10, offset: const Offset(0, 2)),
                        ],
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '💰 مبيعات اليوم — ${now.day}/${now.month}/${now.year}',
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: A2Z.inkSoftOf(context)),
                              ),
                              const SizedBox(height: 4),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.baseline,
                                textBaseline: TextBaseline.alphabetic,
                                children: [
                                  Text(
                                    Money.fmt(todayRevenue),
                                    style: TextStyle(color: A2Z.brandTextOf(context), fontWeight: FontWeight.w900, fontSize: 24),
                                  ),
                                  const SizedBox(width: 4),
                                  Text('ر.ي', style: TextStyle(color: A2Z.inkSoftOf(context), fontSize: 12, fontWeight: FontWeight.bold)),
                                ],
                              ),
                            ],
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(color: A2Z.okSoftOf(context), borderRadius: BorderRadius.circular(12)),
                                child: Text('+${todaysOrders.length} طلبات', style: TextStyle(color: A2Z.okOf(context), fontWeight: FontWeight.w800, fontSize: 11)),
                              ),
                              const SizedBox(height: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(color: A2Z.softBgOf(context), borderRadius: BorderRadius.circular(12)),
                                child: Text('$activeNowCount نشطة الآن ⚡', style: TextStyle(color: A2Z.brandTextOf(context), fontWeight: FontWeight.w800, fontSize: 11)),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 18),

                  // أحدث الطلبات
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Row(
                          children: [
                            Text('🧾', style: TextStyle(fontSize: 18)),
                            SizedBox(width: 8),
                            Text('أحدث الطلبات', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                          ],
                        ),
                        TextButton(onPressed: () => widget.onGoTab(1), child: const Text('عرض الكل ←')),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  if (latestOrders.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 20),
                      child: EmptyState(icon: '📦', title: 'لا طلبات بعد', sub: 'عند وصول أول طلب لمتجرك سيظهر هنا فوراً'),
                    )
                  else
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Column(
                        children: latestOrders
                            .map((o) => _LatestOrderTile(
                                  order: o,
                                  elapsedText: _elapsedLabel(DateTime.tryParse(o.createdAt) ?? DateTime.now()),
                                  onQuickConfirm: () async {
                                    final r = await app.orders.merchantConfirm(merchantUserId: me.id, orderId: o.id);
                                    if (!context.mounted) return;
                                    toast(context, r.message, error: !r.ok);
                                    if (r.ok) app.bump();
                                  },
                                ))
                            .toList(),
                      ),
                    ),
                  const SizedBox(height: 24),
                ],
              );
            },
          ),
        ),
      );
  }

  // ---------- أزرار الشريط العلوي ----------
  Widget _buildAppBarCircleBtn({required IconData icon, required VoidCallback onTap, int badgeCount = 0}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(22),
      child: Badge(
        isLabelVisible: badgeCount > 0,
        label: Text('$badgeCount'),
        child: Container(
          width: 44,
          height: 44,
          decoration: const BoxDecoration(
            color: kStoreDarkCard,
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: Icon(icon, color: kStoreSkyBlue, size: 18),
        ),
      ),
    );
  }

  // ---------- أزرار كرت المتجر الدائرية الخمسة ----------
  Widget _buildStoreActionCircle({required IconData icon, required String label, required VoidCallback onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(22),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0xFF444444)),
            ),
            alignment: Alignment.center,
            child: Icon(icon, color: const Color(0xFFAAAAAA), size: 19),
          ),
          const SizedBox(height: 5),
          Text(label, style: const TextStyle(color: Color(0xFF888888), fontSize: 10, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  // ---------- شبكة الأزرار الرئيسية (الأزرق الملكي الفاخر) ----------
  Widget _buildGoldBtn({required IconData icon, required String label, required VoidCallback onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(15),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
        decoration: BoxDecoration(
          color: kStorePrimaryBlue,
          borderRadius: BorderRadius.circular(15),
          boxShadow: [
            BoxShadow(
              color: kStorePrimaryBlue.withValues(alpha: 0.35),
              blurRadius: 6,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: Colors.white, size: 21),
            const SizedBox(height: 6),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                fontSize: 12,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  // ---------- الشبكة البيضاء ----------
  Widget _buildWhiteBtn({required IconData icon, required String label, required VoidCallback onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(15),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 6),
        decoration: BoxDecoration(
          color: A2Z.surfaceOf(context),
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: A2Z.lineOf(context)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 10,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: A2Z.inkOf(context), size: 23),
            const SizedBox(height: 8),
            Text(
              label,
              style: TextStyle(
                color: A2Z.inkOf(context),
                fontWeight: FontWeight.w700,
                fontSize: 11.5,
                height: 1.25,
              ),
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }


  // ============ المودالات والنوافذ التفاعلية ============

  void _showBranchesSheet(BuildContext context, AppState app, List<Store> stores, Store? activeStore, User me) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('فروع ومراكز منشأتك 🏪', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17), textAlign: TextAlign.center),
            const SizedBox(height: 6),
            Text('اختر الفرع للتحكم بمنتجاته ومبيعاته ومحفظته التشغيلية', style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context)), textAlign: TextAlign.center),
            const Divider(height: 24),
            ListTile(
              leading: const Icon(Icons.hub_rounded, color: Color(0xFF0D47A1)),
              title: const Text('كافة الفروع مجمّعة', style: TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text('المركز الرئيسي • ${stores.length} فروع ومراكز', style: const TextStyle(fontSize: 11.5)),
              trailing: widget.activeStoreId == null ? const Icon(Icons.check_circle_rounded, color: Color(0xFF0D47A1)) : null,
              onTap: () {
                widget.onSelectStore(null);
                Navigator.pop(ctx);
              },
            ),
            const Divider(height: 12),
            ...stores.map((s) => ListTile(
                  leading: Icon(s.isBranch ? Icons.storefront_rounded : Icons.store_rounded, color: kStorePrimaryBlue),
                  title: Text(s.name, style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text('${s.city} • ${s.isBranch ? "فرع" : "رئيسي"} • رصيد: ${Money.fmt(s.balance, withSymbol: true)}', style: const TextStyle(fontSize: 11.5)),
                  trailing: widget.activeStoreId == s.id ? const Icon(Icons.check_circle_rounded, color: Color(0xFF0D47A1)) : null,
                  onTap: () {
                    widget.onSelectStore(s.id);
                    Navigator.pop(ctx);
                  },
                )),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () {
                Navigator.pop(ctx);
                if (me.kyc != 'VERIFIED') {
                  showBranchVerificationRequiredDialog(context, me);
                } else {
                  showCreateHqDialog(context, app, me);
                }
              },
              icon: const Icon(Icons.add_business_rounded),
              label: const Text('إضافة فرع تجاري جديد ＋'),
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFF0D47A1)),
            ),
          ],
        ),
      ),
    );
  }

  void _showLocationDialog(BuildContext context, Store? store) {
    if (store == null) {
      toast(context, 'لا يوجد متجر بعد — سجّل منشأتك أولاً', error: true);
      return;
    }
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(Icons.location_on_rounded, color: A2Z.brandTextOf(context)),
            const SizedBox(width: 8),
            Expanded(child: Text('موقع الفرع والخريطة 📍', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: A2Z.inkOf(context)))),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('المنشأة: ${store.name}', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: A2Z.inkOf(context))),
            const SizedBox(height: 6),
            Text('المدينة / المنطقة: ${store.city}', style: TextStyle(fontSize: 12, color: A2Z.inkSoftOf(context))),
            const SizedBox(height: 6),
            Text(
              'الإحداثيات الجغرافية المسجلة: ${store.lat?.toStringAsFixed(4) ?? "—"}° N, ${store.lng?.toStringAsFixed(4) ?? "—"}° E',
              style: const TextStyle(fontSize: 11, fontFamily: 'monospace', color: Colors.blueGrey),
            ),
            const SizedBox(height: 6),
            Text('نطاق التوصيل المعتمد: ${store.deliveryRadiusKm} كم من مركز الفرع', style: TextStyle(fontSize: 11.5, color: A2Z.inkSoftOf(context))),
            const SizedBox(height: 14),
            Container(
              height: 100,
              decoration: BoxDecoration(
                color: A2Z.softBgOf(context),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: A2Z.lineOf(context)),
              ),
              alignment: Alignment.center,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.map_outlined, size: 36, color: A2Z.brandTextOf(context)),
                    const SizedBox(height: 4),
                    Text(
                      'تحديد الموقع من الخريطة سيُحفظ عند الاتصال — لا يُحفظ أي إحداثي من هذه النافذة',
                      style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context), fontWeight: FontWeight.bold),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إغلاق'),
          ),
        ],
      ),
    );
  }

  void _showShareDialog(BuildContext context, Store? store) {
    if (store == null) {
      toast(context, 'لا يوجد متجر بعد — سجّل منشأتك أولاً', error: true);
      return;
    }
    final link = 'https://a2z.market/s/${store.id}';
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(Icons.share_rounded, color: A2Z.brandTextOf(context)),
            const SizedBox(width: 8),
            Expanded(child: Text('مشاركة رابط المتجر 📲', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: A2Z.inkOf(context)))),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('رابط متجرك المباشر للتسوق والطلبات — وكود المتجر: STR-${store.id.toString().padLeft(4, '0')}', style: TextStyle(fontSize: 12, color: A2Z.inkSoftOf(context))),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(color: A2Z.softBgOf(context), borderRadius: BorderRadius.circular(10), border: Border.all(color: A2Z.lineOf(context))),
              child: Text(link, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: A2Z.brandTextOf(context))),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إغلاق')),
          FilledButton.icon(
            onPressed: () {
              Navigator.pop(ctx);
              // نسخ فعلي إلى الحافظة (رابط + كود المتجر)
              _copyStoreLink(context, store);
            },
            icon: const Icon(Icons.copy_rounded, size: 16),
            label: const Text('نسخ الرابط'),
          ),
        ],
      ),
    );
  }

  void _showChatDialog(BuildContext context, Store? store) {
    if (store == null) {
      toast(context, 'لا يوجد متجر بعد — سجّل منشأتك أولاً', error: true);
      return;
    }
    // v15.4.2: عقد الورقة الموحد — استفسارات حقيقية من جدول inquiries مع رد فعلي
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => A2ZSheetBody(
        scrollPaddingHorizontal: 22,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.chat_bubble_rounded, color: A2Z.brandTextOf(context)),
                const SizedBox(width: 8),
                Flexible(child: Text('محادثات واستفسارات الزبائن 💬', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17, color: A2Z.inkOf(context)))),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'استفسارات العملاء الحية حول منتجات «${store.name}» — اضغط «رد على العميل» للإجابة',
              style: TextStyle(fontSize: 12, color: A2Z.inkSoftOf(context)),
              textAlign: TextAlign.center,
            ),
            const Divider(height: 24),
            SizedBox(
              height: MediaQuery.of(ctx).size.height * 0.5,
              child: _MerchantInquiriesList(storeId: store.id),
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('إغلاق')),
          ],
        ),
      ),
    );
  }

  void _showRatingDialog(BuildContext context, Store? store) {
    if (store == null) {
      toast(context, 'لا يوجد متجر بعد — سجّل منشأتك أولاً', error: true);
      return;
    }
    final app = context.read<AppState>();
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              const Icon(Icons.star_rounded, color: Color(0xFFF59E0B)),
              const SizedBox(width: 8),
              Expanded(child: Text('تقييم المتجر ورضا العملاء ⭐', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: A2Z.inkOf(context)))),
            ],
          ),
          // المتوسط والعدد يُحسبان من تقييمات طلبات المتجر الفعلية (clientRating)
          content: FutureBuilder<List<Order>>(
            future: app.repo.orders(merchantId: app.me!.id, storeId: store.id),
            builder: (context, snap) {
              if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
                return const SizedBox(height: 160, child: LoadingView(label: 'جارٍ حساب التقييمات…'));
              }
              if (snap.hasError) {
                return SizedBox(
                  height: 200,
                  child: ErrorRetryCard(label: 'تعذر تحميل التقييمات', onRetry: () => setS(() {})),
                );
              }
              final rated = (snap.data ?? []).where((o) => o.clientRating != null).toList();
              if (rated.isEmpty) {
                return const SizedBox(
                  height: 240,
                  child: EmptyState(icon: '⭐', title: 'لا تقييمات بعد', sub: 'تقييمات عملائك بعد تسليم طلباتهم ستظهر هنا بمتوسطها الحقيقي'),
                );
              }
              final avg = rated.fold<double>(0, (sum, o) => sum + o.clientRating!) / rated.length;
              final full = avg.floor();
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(avg.toStringAsFixed(1), style: TextStyle(fontSize: 38, fontWeight: FontWeight.w900, color: A2Z.brandTextOf(context))),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(5, (i) {
                      final icon = i < full ? Icons.star : (i < avg ? Icons.star_half : Icons.star_border_rounded);
                      return Icon(icon, color: A2Z.warnOf(context), size: 20);
                    }),
                  ),
                  const SizedBox(height: 6),
                  Text('استناداً إلى ${rated.length} تقييماً موثقاً من المشترين', style: TextStyle(fontSize: 11.5, color: A2Z.inkSoftOf(context))),
                  const SizedBox(height: 12),
                  if (rated.length >= 10 && avg >= 4.0)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(color: A2Z.warnSoftOf(context), borderRadius: BorderRadius.circular(10)),
                      child: Text('🏅 شارة متجر موثوق وعالي الجودة في المنطقة', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: A2Z.warnOf(context))),
                    )
                  else
                    Text(
                      'تظهر شارة الجودة عند 10 تقييمات فأكثر بمتوسط 4.0 فأعلى',
                      style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context)),
                      textAlign: TextAlign.center,
                    ),
                ],
              );
            },
          ),
          actions: [
            FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('تم')),
          ],
        ),
      ),
    );
  }

  void _showStoreOptionsModal(BuildContext context, AppState app, Store? store, List<Store> stores) {
    // v15.4.2: عقد الورقة الموحد
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => A2ZSheetBody(
        scrollPaddingHorizontal: 22,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('خيارات وإعدادات المتجر ⚙️', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17), textAlign: TextAlign.center),
            const SizedBox(height: 16),
            ListTile(
              leading: const Icon(Icons.qr_code_2_rounded, color: Color(0xFF0D47A1)),
              title: const Text('عرض كود QR للمتجر', style: TextStyle(fontWeight: FontWeight.w700)),
              onTap: () {
                Navigator.pop(ctx);
                if (store != null) showStoreQrModal(context, store);
              },
            ),
            ListTile(
              leading: const Icon(Icons.hub_rounded, color: kStorePrimaryBlue),
              title: const Text('تبديل الفرع الحالي', style: TextStyle(fontWeight: FontWeight.w700)),
              onTap: () {
                Navigator.pop(ctx);
                _showBranchesSheet(context, app, stores, store, app.me!);
              },
            ),
            ListTile(
              leading: Icon(Icons.store_rounded, color: A2Z.okOf(context)),
              title: Text(store?.isOpen == 1 ? 'إغلاق المتجر مؤقتاً' : 'فتح المتجر لاستقبال الطلبات', style: const TextStyle(fontWeight: FontWeight.w700)),
              onTap: () async {
                Navigator.pop(ctx);
                if (store != null) {
                  final next = !(store.isOpen == 1);
                  if (!next) {
                    // الإغلاق يمنع الطلبات الجديدة — تأكيد صريح قبل التنفيذ
                    final ok = await A2ZDialogs.confirm(
                      context,
                      title: 'إغلاق المتجر مؤقتاً',
                      message: 'لن تستقبل طلبات جديدة حتى تعيد فتح المتجر. الطلبات الجارية تُنجز كالمعتاد.',
                      confirmLabel: 'إغلاق المتجر',
                      cancelLabel: 'تراجع',
                      danger: true,
                      icon: Icons.storefront_rounded,
                    );
                    if (!ok || !context.mounted) return;
                  }
                  await app.repo.setStoreOpen(app.me!.id, store.id, next);
                  if (!context.mounted) return;
                  toast(context, next ? 'فُتح المتجر 🟢' : 'أُغلق المتجر 🔴');
                  app.bump();
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}

// بلاطة الطلب السريع في الرئيسية
class _LatestOrderTile extends StatelessWidget {
  final Order order;
  final String elapsedText;
  final VoidCallback onQuickConfirm;

  const _LatestOrderTile({required this.order, required this.elapsedText, required this.onQuickConfirm});

  @override
  Widget build(BuildContext context) {
    final meta = kOrderStatusMeta[order.status] ?? (label: order.status, color: A2Z.brandTextOf(context), soft: A2Z.softBgOf(context));
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(color: A2Z.primaryContainer, borderRadius: BorderRadius.circular(8)),
              child: Text(order.code, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 11.5, color: A2Z.primary)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(color: meta.soft, borderRadius: BorderRadius.circular(6)),
                        child: Text(meta.label, style: TextStyle(color: meta.color, fontSize: 10, fontWeight: FontWeight.w800)),
                      ),
                      const SizedBox(width: 6),
                      Text(elapsedText, style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context))),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${Money.fmt(order.total, withSymbol: true)} • ${order.isPrepaid ? "محفظة" : "نقدي"}',
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
                  ),
                ],
              ),
            ),
            if (order.status == OrderStatus.pending)
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: A2Z.primary,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                onPressed: onQuickConfirm,
                child: const Text('✓ تأكيد', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 11.5)),
              ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// قائمة استفسارات العملاء لمتجر التاجر — بيانات حقيقية (repo.storeInquiries)
// ورد فعلي (repo.replyToInquiry) بنمط _PosInquiries في بوابة الكاشير
// ============================================================
class _MerchantInquiriesList extends StatefulWidget {
  final int storeId;
  const _MerchantInquiriesList({required this.storeId});

  @override
  State<_MerchantInquiriesList> createState() => _MerchantInquiriesListState();
}

class _MerchantInquiriesListState extends State<_MerchantInquiriesList> {
  String? _filter; // null = الكل، OPEN، ANSWERED
  int _reloadKey = 0;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              ChoiceChip(label: const Text('الكل'), selected: _filter == null, onSelected: (_) => setState(() => _filter = null)),
              const SizedBox(width: 8),
              ChoiceChip(label: const Text('بانتظار الرد ⏳'), selected: _filter == 'OPEN', onSelected: (_) => setState(() => _filter = 'OPEN')),
              const SizedBox(width: 8),
              ChoiceChip(label: const Text('تم الرد ✅'), selected: _filter == 'ANSWERED', onSelected: (_) => setState(() => _filter = 'ANSWERED')),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Expanded(
          child: FutureBuilder<List<StoreInquiry>>(
            future: app.repo.storeInquiries(storeId: widget.storeId, status: _filter),
            builder: (context, snap) {
              if (snap.connectionState == ConnectionState.waiting && !snap.hasData) return const LoadingView();
              if (snap.hasError) {
                return ErrorRetryCard(label: 'تعذر تحميل الاستفسارات', onRetry: () => setState(() => _reloadKey++));
              }
              final inqs = snap.data ?? [];
              if (inqs.isEmpty) {
                return const EmptyState(icon: '💬', title: 'لا توجد استفسارات حالياً', sub: 'أي سؤال من عميل في السوق سيظهر هنا للرد الفوري');
              }
              return ListView.builder(
                shrinkWrap: true,
                itemCount: inqs.length,
                itemBuilder: (context, i) {
                  final q = inqs[i];
                  final answered = q.status == 'ANSWERED';
                  return Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(q.userName ?? 'عميل', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                                    Text('${q.userPhone ?? ''} • ${Dates.ago(q.createdAt)}', style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context))),
                                  ],
                                ),
                              ),
                              StatusChip(
                                answered ? 'تم الرد ✅' : (q.status == 'CLOSED' ? 'مغلق' : 'بانتظار الرد ⏳'),
                                tone: answered ? 'ok' : 'warn',
                                small: true,
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(color: A2Z.softBgOf(context), borderRadius: BorderRadius.circular(10), border: Border.all(color: A2Z.lineOf(context))),
                            child: Text(q.message, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: A2Z.inkOf(context))),
                          ),
                          if (q.reply != null && q.reply!.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(color: A2Z.okSoftOf(context), borderRadius: BorderRadius.circular(8)),
                              child: Text('ردك: ${q.reply}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: A2Z.okOf(context))),
                            ),
                          ],
                          const SizedBox(height: 8),
                          Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(visualDensity: VisualDensity.compact),
                              onPressed: q.status == 'CLOSED' ? null : () => _replyDialog(context, app, q),
                              icon: const Icon(Icons.reply, size: 16),
                              label: Text(q.reply == null ? 'رد على العميل' : 'تعديل الرد', style: const TextStyle(fontSize: 12)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  void _replyDialog(BuildContext context, AppState app, StoreInquiry q) {
    final replyCtrl = TextEditingController(text: q.reply ?? '');
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: Container(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('الرد على استفسار ${q.userName ?? "العميل"}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
              const SizedBox(height: 6),
              Text('سؤال العميل: «${q.message}»', style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context), fontStyle: FontStyle.italic)),
              const SizedBox(height: 12),
              TextField(
                controller: replyCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'اكتب ردك الوافي هنا',
                  hintText: 'مثال: نعم متوفر حالياً وجاهز للطلب الفوري...',
                ),
              ),
              const SizedBox(height: 14),
              FilledButton(
                onPressed: () async {
                  final text = replyCtrl.text.trim();
                  if (text.isEmpty) {
                    toast(ctx, 'اكتب نص الرد', error: true);
                    return;
                  }
                  // رد فعلي يُخزَّن في جدول inquiries ويُعلَّم الاستفسار كمُجاب
                  final res = await app.repo.replyToInquiry(inquiryId: q.id, repliedByUserId: app.me!.id, reply: text);
                  if (!ctx.mounted) return;
                  Navigator.pop(ctx);
                  toast(context, res.message, error: !res.ok);
                  if (res.ok) {
                    app.bump();
                    if (mounted) setState(() => _reloadKey++);
                  }
                },
                child: const Text('إرسال الرد للعميل 🚀'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================
// الشاشة 8: قائمة المنتجات والتسعير والجرد (MenuTab — merchant-menu.tsx)
// ============================================================
class SectionDef {
  final String id;
  final String label;
  final String icon;
  final String methodLabel;
  final String hint;
  final List<String>? activities;

  const SectionDef({
    required this.id,
    required this.label,
    required this.icon,
    required this.methodLabel,
    required this.hint,
    this.activities,
  });
}

const List<SectionDef> kMerchantSections = [
  // مطاعم
  SectionDef(id: 'مشروبات', label: 'مشروبات', icon: '🥤', methodLabel: 'بالباركود', hint: 'عصائر ومشروبات ساخنة', activities: ['مطاعم', 'مطعم', 'كافيه', 'سوبرماركت', 'محطات وقود']),
  SectionDef(id: 'مقبلات وسلطات', label: 'مقبلات وسلطات', icon: '🥗', methodLabel: 'أقسام وطاولات', hint: 'تقدم كأطباق جانبية', activities: ['مطاعم', 'مطعم', 'كافيه']),
  SectionDef(id: 'مشاوي ولحوم', label: 'مشاوي ولحوم', icon: '🍢', methodLabel: 'بالوزن', hint: 'تسعير بالكيلو غرام', activities: ['مطاعم', 'مطعم']),
  SectionDef(id: 'وجبات رئيسية', label: 'وجبات رئيسية', icon: '🍛', methodLabel: 'أقسام وطاولات', hint: 'مندي/كبسة/فحسة…', activities: ['مطاعم', 'مطعم']),
  SectionDef(id: 'حلويات', label: 'حلويات', icon: '🍰', methodLabel: 'أقسام وطاولات', hint: 'بف وبسبوسة وكيك', activities: ['مطاعم', 'مطعم', 'كافيه']),
  SectionDef(id: 'مطاعم وأقسام', label: 'مطاعم وأقسام', icon: '🍽️', methodLabel: 'أقسام وطاولات', hint: 'أكواد طاولات وشاشات أقسام', activities: ['مطاعم', 'مطعم']),
  // سوبرماركت
  SectionDef(id: 'مواد غذائية', label: 'مواد غذائية', icon: '🛒', methodLabel: 'بالباركود', hint: 'رقم تسلسلي جاهز', activities: ['سوبرماركت', 'محطات وقود', 'خدمات وتجهيزات']),
  SectionDef(id: 'فواكه وخضار', label: 'فواكه وخضار', icon: '🍎', methodLabel: 'بالوزن', hint: 'تسعير بالكيلو غرام', activities: ['سوبرماركت']),
  SectionDef(id: 'مخبوزات', label: 'مخبوزات', icon: '🥖', methodLabel: 'بالوزن', hint: 'خبز طازج يومياً', activities: ['سوبرماركت', 'مطاعم', 'مطعم']),
  SectionDef(id: 'ألبان وأجبان', label: 'ألبان وأجبان', icon: '🥛', methodLabel: 'بالباركود', hint: 'مبردة ومعلبة', activities: ['سوبرماركت']),
  // صيدليات
  SectionDef(id: 'أدوية', label: 'أدوية', icon: '💊', methodLabel: 'بالباركود', hint: 'دواء برقم تسلسلي', activities: ['صيدليات', 'صيدلية']),
  SectionDef(id: 'عناية شخصية', label: 'عناية شخصية', icon: '🧴', methodLabel: 'بالباركود', hint: 'شامبو ومعجون وكريمات', activities: ['صيدليات', 'صيدلية', 'سوبرماركت']),
  SectionDef(id: 'مستلزمات طبية', label: 'مستلزمات طبية', icon: '🩹', methodLabel: 'بالباركود', hint: 'شاش وقطن وسرنجات', activities: ['صيدليات', 'صيدلية']),
  // عام
  SectionDef(id: 'عام', label: 'أخرى/عام', icon: '📦', methodLabel: 'حر', hint: 'أي طريقة إدخال'),
];

List<SectionDef> sectionsFor(String? activity) {
  final act = (activity ?? '').trim();
  if (act.isEmpty) return kMerchantSections;
  final filtered = kMerchantSections.where((s) => s.activities == null || s.activities!.any((a) => act.contains(a))).toList();
  return filtered.isEmpty ? kMerchantSections : filtered;
}

const List<String> kGeneralUnits = [
  'قطعة', 'حبة', 'كرتون', 'نص كرتون', 'صحن', 'باكت', 'كيلو', 'نص كيلو', 'غرام', 'درزن', 'صندوق', 'علبة', 'لتر', 'متر', 'وجبة', 'كوب', 'طبق'
];

String generateProductBarcode() {
  final now = DateTime.now();
  final part = (now.millisecondsSinceEpoch % 1000000000).toString().padLeft(9, '0');
  return '629$part';
}

class _MerchantMenu extends StatefulWidget {
  final int? activeStoreId;
  final ValueChanged<int?>? onSelectStore;
  const _MerchantMenu({this.activeStoreId, this.onSelectStore});

  @override
  State<_MerchantMenu> createState() => _MerchantMenuState();
}

class _MerchantMenuState extends State<_MerchantMenu> {
  String _selectedCategory = 'all';
  String _search = '';
  String _viewMode = 'cards'; // 'cards' vs 'quantities'

  void _showPrintBarcodeDialog(BuildContext context, List<Product> products) {
    final barcodeItems = products.where((p) => p.barcode.isNotEmpty).toList();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Container(
        height: MediaQuery.of(ctx).size.height * 0.85,
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Row(
                  children: [
                    Text('🖨️', style: TextStyle(fontSize: 22)),
                    SizedBox(width: 8),
                    Text('طباعة ملصقات الباركود', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                  ],
                ),
                IconButton(icon: const Icon(Icons.close), tooltip: 'إغلاق', onPressed: () => Navigator.pop(ctx)),
              ],
            ),
            Text('معاينة ملصقات الباركود الجاهزة للطباعة واللصق على المنتجات', style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context))),
            const Divider(height: 20),
            if (barcodeItems.isEmpty)
              const Expanded(child: EmptyState(icon: '🏷️', title: 'لا توجد منتجات بباركود', sub: 'فعّل توليد الباركود التلقائي عند إضافة منتج'))
            else
              Expanded(
                child: GridView.builder(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, childAspectRatio: 1.4, crossAxisSpacing: 10, mainAxisSpacing: 10),
                  itemCount: barcodeItems.length,
                  itemBuilder: (ctx, i) {
                    final item = barcodeItems[i];
                    return Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        border: Border.all(color: Colors.grey.shade300),
                        borderRadius: BorderRadius.circular(10),
                        color: Colors.white,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(item.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 11), maxLines: 1, overflow: TextOverflow.ellipsis),
                          const SizedBox(height: 6),
                          // رسم خطوط باركود مبسطة
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: List.generate(18, (idx) {
                              final w = (idx % 3 == 0) ? 2.5 : 1.2;
                              return Container(
                                margin: const EdgeInsets.symmetric(horizontal: 1.2),
                                width: w,
                                height: 28,
                                color: Colors.black,
                              );
                            }),
                          ),
                          const SizedBox(height: 4),
                          Text(item.barcode, style: const TextStyle(fontFamily: 'monospace', fontSize: 10, letterSpacing: 1.5)),
                          Text(Money.fmt(item.price, withSymbol: true), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 10.5, color: A2Z.primary)),
                        ],
                      ),
                    );
                  },
                ),
              ),
            FilledButton.icon(
              onPressed: () {
                Navigator.pop(ctx);
                toast(context, 'أُرسلت الملصقات لطابعة الباركود 🖨️');
              },
              icon: const Icon(Icons.print),
              label: Text('طباعة ${barcodeItems.length} ملصق'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return Scaffold(
      appBar: A2ZAppBar(title: 'قائمة المنتجات والتسعير', actions: [
        IconButton(
          icon: const Icon(Icons.print_outlined),
          tooltip: 'طباعة الباركود',
          onPressed: () async {
            final prods = await app.repo.allMerchantProducts(app.me!.id);
            if (!context.mounted) return;
            _showPrintBarcodeDialog(context, prods);
          },
        ),
        IconButton(
          icon: const Icon(Icons.add_circle, color: A2Z.primary),
          tooltip: 'إضافة صنف جديد',
          onPressed: () async {
            final stores = await app.repo.myStores(app.me!.id);
            if (!context.mounted) return;
            if (stores.isEmpty) {
              toast(context, 'لا يوجد متجر مسجل لك حالياً', error: true);
              return;
            }
            _editProduct(context, null, stores, stores.first.category);
          },
        ),
      ]),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: A2Z.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('منتج جديد', style: TextStyle(fontWeight: FontWeight.w800)),
        onPressed: () async {
          final stores = await app.repo.myStores(app.me!.id);
          if (!context.mounted) return;
          if (stores.isEmpty) {
            toast(context, 'لا يوجد متجر مسجل لك حالياً', error: true);
            return;
          }
          _editProduct(context, null, stores, stores.first.category);
        },
      ),
      body: RefreshIndicator(
        onRefresh: () async => app.bump(),
        child: FutureBuilder<List<dynamic>>(
          future: Future.wait([app.repo.myStores(app.me!.id), app.repo.allMerchantProducts(app.me!.id)]),
          builder: (context, snap) {
            if (snap.connectionState == ConnectionState.waiting && !snap.hasData) return const LoadingView(label: 'جارٍ تحميل القائمة…');
            if (snap.hasError) {
              return ErrorRetryCard(label: 'تعذر تحميل البيانات', onRetry: () => context.read<AppState>().bump());
            }
            final stores = snap.data![0] as List<Store>;
            final allProducts = snap.data![1] as List<Product>;
            final scopedProducts = widget.activeStoreId != null
                ? allProducts.where((p) => p.storeId == widget.activeStoreId).toList()
                : allProducts;
            final primaryStore = stores.isNotEmpty ? stores.first : null;
            final activeStore = widget.activeStoreId != null
                ? stores.firstWhere((s) => s.id == widget.activeStoreId, orElse: () => primaryStore!)
                : primaryStore;
            final storeCategory = activeStore?.category ?? (stores.isNotEmpty ? stores.first.category : '');
            final availableSections = sectionsFor(storeCategory);

            final filtered = scopedProducts.where((p) {
              final matchCat = _selectedCategory == 'all' || p.category == _selectedCategory;
              final q = _search.trim().toLowerCase();
              final matchSearch = q.isEmpty ||
                  p.name.toLowerCase().contains(q) ||
                  p.barcode.toLowerCase().contains(q) ||
                  p.category.toLowerCase().contains(q);
              return matchCat && matchSearch;
            }).toList();

            final lowStockCount = scopedProducts.where((p) => p.isLowStock).length;

            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (stores.length > 1 && widget.onSelectStore != null) ...[
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        ChoiceChip(
                          label: const Text('كافة الفروع', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 11)),
                          selected: widget.activeStoreId == null,
                          onSelected: (_) => widget.onSelectStore!(null),
                        ),
                        const SizedBox(width: 6),
                        ...stores.map((s) => Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: ChoiceChip(
                            label: Text(s.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 11)),
                            selected: widget.activeStoreId == s.id,
                            onSelected: (_) => widget.onSelectStore!(s.id),
                          ),
                        )),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                // 1. شريط البحث
                TextField(
                  onChanged: (v) => setState(() => _search = v),
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search),
                    hintText: 'ابحث باسم المنتج، الفئة أو الباركود…',
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
                const SizedBox(height: 12),

                // 2. زر التبديل بين كروت الأصناف والكميات والعروض
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'cards', icon: Icon(Icons.grid_view, size: 18), label: Text('كروت الأصناف')),
                    ButtonSegment(value: 'quantities', icon: Icon(Icons.inventory_2, size: 18), label: Text('الكميات والتوريد')),
                    ButtonSegment(value: 'offers', icon: Icon(Icons.local_offer, size: 18), label: Text('العروض والقسائم')),
                  ],
                  selected: {_viewMode},
                  onSelectionChanged: (set) => setState(() => _viewMode = set.first),
                ),
                const SizedBox(height: 12),

                if (_viewMode != 'offers') ...[
                  // 3. شريط كروت أقسام النشاط التجاري
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: ChoiceChip(
                            label: const Text('الكل 🧺'),
                            selected: _selectedCategory == 'all',
                            onSelected: (_) => setState(() => _selectedCategory = 'all'),
                          ),
                        ),
                        ...availableSections.map((sec) => Padding(
                              padding: const EdgeInsets.only(left: 6),
                              child: ChoiceChip(
                                avatar: Text(sec.icon),
                                label: Text('${sec.label} (${sec.methodLabel})'),
                                selected: _selectedCategory == sec.id,
                                onSelected: (_) => setState(() => _selectedCategory = sec.id),
                              ),
                            )),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                ],

                // 4. محتوى العرض بحسب الوضع المختار
                if (_viewMode == 'offers') ...[
                  _buildOffersAndCouponsSection(context, app, activeStore?.id ?? (stores.isNotEmpty ? stores.first.id : 1), scopedProducts),
                ] else if (_viewMode == 'quantities') ...[
                  if (lowStockCount > 0)
                    Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.amber.shade50,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.amber.shade400),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.warning_amber_rounded, color: Colors.amber, size: 24),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'تنبيه: يوجد $lowStockCount منتجات قاربت على النفاد أو وصلت لحد إعادة التوريد!',
                              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: Colors.amber.shade900),
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (filtered.isEmpty)
                    const EmptyState(icon: '📦', title: 'لا توجد منتجات مطابقة', sub: 'جرب تغيير كلمة البحث أو الفئة')
                  else
                    ...filtered.map((p) => _InventoryRow(
                          p: p,
                          onAdjust: (delta) async {
                            final r = await app.repo.adjustProductStock(ownerId: app.me!.id, productId: p.id, delta: delta);
                            if (!context.mounted) return;
                            toast(context, r.message, error: !r.ok);
                            if (r.ok) app.bump();
                          },
                          onEdit: () => _editProduct(context, p, stores, storeCategory),
                        )),
                ] else ...[
                  if (filtered.isEmpty)
                    const EmptyState(icon: '🍽️', title: 'لا توجد أصناف هنا', sub: 'أضف أول صنف في هذا القسم عبر زر (+) أدناه')
                  else
                    ...filtered.map((p) => Card(
                          margin: const EdgeInsets.only(bottom: 10),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () => _editProduct(context, p, stores, storeCategory),
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      ProductMediaImage(category: p.category, name: p.name, size: 52, borderRadius: 12),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                                                ),
                                                if (p.isLowStock)
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                    decoration: BoxDecoration(color: Colors.amber.shade100, borderRadius: BorderRadius.circular(6)),
                                                    child: Text('قرب النفاد', style: TextStyle(color: Colors.amber.shade900, fontSize: 10, fontWeight: FontWeight.w800)),
                                                  ),
                                              ],
                                            ),
                                            const SizedBox(height: 3),
                                            Row(
                                              children: [
                                                Flexible(
                                                  child: Text(
                                                    'الوحدة: ${p.unit} ${p.unitPackQty > 1 ? "(العبوة: ${p.unitPackQty} حبة)" : ""}',
                                                    style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context), fontWeight: FontWeight.w600),
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                Text('• المخزون: ${p.stock}', style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context))),
                                                if (p.barcode.isNotEmpty) ...[
                                                  const SizedBox(width: 8),
                                                  Flexible(
                                                    child: Text('• ${p.barcode}', style: TextStyle(fontSize: 10, color: A2Z.ink3Of(context), fontFamily: 'monospace'), maxLines: 1, overflow: TextOverflow.ellipsis),
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Switch(
                                        value: p.active == 1,
                                        onChanged: (_) async {
                                          await app.repo.toggleProduct(app.me!.id, p.id);
                                          app.bump();
                                        },
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  const Divider(height: 1),
                                  const SizedBox(height: 8),
                                  // شرائح الأسعار الثلاثية (تجزئة / جملة / جملة الجملة)
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    crossAxisAlignment: WrapCrossAlignment.center,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(color: const Color(0xFFEFF6FF), borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFFBFDBFE))),
                                        child: Text(
                                          'تجزئة: ${Money.fmt(p.price, withSymbol: true)}',
                                          style: const TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF0D47A1), fontSize: 11.5),
                                        ),
                                      ),
                                      if (p.hasWholesale)
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                          decoration: BoxDecoration(color: const Color(0xFFF0FDF4), borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFFBBF7D0))),
                                          child: Text(
                                            'جملة: ${Money.fmt(p.wholesalePrice, withSymbol: true)} (من ${p.wholesaleMinQty} ${p.unit})',
                                            style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF166534), fontSize: 11),
                                          ),
                                        ),
                                      if (p.hasBulk)
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                          decoration: BoxDecoration(color: const Color(0xFFFAF5FF), borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFFE9D5FF))),
                                          child: Text(
                                            'جملة الجملة: ${Money.fmt(p.bulkPrice, withSymbol: true)} (من ${p.bulkMinQty} ${p.unit})',
                                            style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF7E22CE), fontSize: 11),
                                          ),
                                        ),
                                    ],
                                  ),
                                  if (p.supplierName.isNotEmpty || p.needsReorder) ...[
                                    const SizedBox(height: 6),
                                    Row(
                                      children: [
                                        if (p.supplierName.isNotEmpty)
                                          Expanded(
                                            child: Text(
                                              'المورد: ${p.supplierName} • التكلفة: ${Money.fmt(p.costPrice, withSymbol: true)}',
                                              style: TextStyle(fontSize: 10.5, color: Colors.grey.shade700, fontWeight: FontWeight.w600),
                                            ),
                                          ),
                                        if (p.needsReorder)
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                            decoration: BoxDecoration(color: Colors.red.shade50, borderRadius: BorderRadius.circular(6), border: Border.all(color: Colors.red.shade200)),
                                            child: Text('طلب توريد 🚚 (وصل للحد ${p.reorderLevel})', style: TextStyle(color: Colors.red.shade800, fontSize: 9.5, fontWeight: FontWeight.w800)),
                                          ),
                                      ],
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        )),
                ],
                const SizedBox(height: 60),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildOffersAndCouponsSection(BuildContext context, AppState app, int storeId, List<Product> scopedProducts) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // أزرار العمليات
        Row(
          children: [
            Expanded(
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF1E40AF),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                icon: const Icon(Icons.local_offer_outlined, size: 18),
                label: const Text('إضافة عرض ترويجي 🏷️', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
                onPressed: () => _showCreateOfferDialog(context, app, storeId, scopedProducts),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF0F766E),
                  side: const BorderSide(color: Color(0xFF99F6E4), width: 1.5),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  backgroundColor: const Color(0xFFF0FDFA),
                ),
                icon: const Icon(Icons.confirmation_number_outlined, size: 18),
                label: const Text('إنشاء قسيمة تخفيض 🎟️', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
                onPressed: () => _showCreateCouponDialog(context, app, storeId),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),

        // 1. قسم العروض الترويجية الحية
        const Row(
          children: [
            Icon(Icons.local_offer, color: A2Z.royalBlue, size: 18),
            SizedBox(width: 8),
            Text(
              'العروض الترويجية الحية للمتجر (تظهر للمتسوقين بالسوق)',
              style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.navyDark),
            ),
          ],
        ),
        const SizedBox(height: 8),
        FutureBuilder<List<MerchantOffer>>(
          future: app.repo.merchantOffers(storeId),
          builder: (context, snap) {
            if (snap.connectionState == ConnectionState.waiting && !snap.hasData) return const LoadingView();
            if (snap.hasError) {
              return ErrorRetryCard(label: 'تعذر تحميل البيانات', onRetry: () => context.read<AppState>().bump());
            }
            final offers = snap.data!;
            if (offers.isEmpty) {
              return Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: A2Z.surfaceOf(context),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: A2Z.lineOf(context)),
                ),
                child: Column(
                  children: [
                    Icon(Icons.local_offer_outlined, size: 36, color: A2Z.ink3Of(context)),
                    SizedBox(height: 8),
                    Text('لا توجد عروض ترويجية نشطة حالياً لهذا المتجر', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                    SizedBox(height: 4),
                    Text('أضف عروض تخفيض أو حزم ترويجية لتظهر فوراً في ترويسة السوق وجذب عملاء أكثر', style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context)), textAlign: TextAlign.center),
                  ],
                ),
              );
            }
            return Column(
              children: offers.map((off) {
                final prod = scopedProducts.where((p) => p.id == off.productId).firstOrNull;
                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    leading: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEFF6FF),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.campaign, color: A2Z.royalBlue, size: 22),
                    ),
                    title: Row(
                      children: [
                        Expanded(
                          child: Text(off.title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5)),
                        ),
                        if (off.badgeText.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFEF2F2),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: const Color(0xFFFECACA)),
                            ),
                            child: Text(off.badgeText, style: const TextStyle(color: Color(0xFFDC2626), fontSize: 10, fontWeight: FontWeight.w900)),
                          ),
                      ],
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (off.desc.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(off.desc, style: const TextStyle(fontSize: 11.5, color: A2Z.ink2)),
                        ],
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 8,
                          children: [
                            if (prod != null)
                              Text('المنتج: ${prod.name}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: A2Z.royalBlue)),
                            if (off.discountPercent > 0)
                              Text('خصم: ${off.discountPercent}%', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF16A34A))),
                            if (off.offerPrice != null && off.offerPrice! > 0)
                              Text('سعر العرض: ${Money.fmt(off.offerPrice!, withSymbol: true)}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF2563EB))),
                          ],
                        ),
                      ],
                    ),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline, color: Colors.red, size: 20),
                      tooltip: 'حذف العرض',
                      onPressed: () async {
                        final ok = await showDialog<bool>(
                          context: context,
                          builder: (c) => AlertDialog(
                            title: const Text('حذف العرض'),
                            content: const Text('هل أنت متأكد من حذف هذا العرض الترويجي؟'),
                            actions: [
                              TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
                              FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('حذف')),
                            ],
                          ),
                        );
                        if (ok == true) {
                          await app.repo.deleteMerchantOffer(off.id);
                          app.bump();
                        }
                      },
                    ),
                  ),
                );
              }).toList(),
            );
          },
        ),
        const SizedBox(height: 20),

        // 2. قسم قسائم وكوبونات المتجر
        const Row(
          children: [
            Icon(Icons.confirmation_number, color: Color(0xFF0F766E), size: 18),
            SizedBox(width: 8),
            Text(
              'قسائم وتخفيضات المتجر (كوبونات الشراء)',
              style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.navyDark),
            ),
          ],
        ),
        const SizedBox(height: 8),
        FutureBuilder<List<Coupon>>(
          future: app.repo.storeCoupons(storeId),
          builder: (context, snap) {
            if (snap.connectionState == ConnectionState.waiting && !snap.hasData) return const LoadingView();
            if (snap.hasError) {
              return ErrorRetryCard(label: 'تعذر تحميل البيانات', onRetry: () => context.read<AppState>().bump());
            }
            final coupons = snap.data!;
            if (coupons.isEmpty) {
              return Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: A2Z.surfaceOf(context),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: A2Z.lineOf(context)),
                ),
                child: Column(
                  children: [
                    Icon(Icons.confirmation_number_outlined, size: 36, color: A2Z.ink3Of(context)),
                    SizedBox(height: 8),
                    Text('لا توجد كوبونات تخفيض مخصصة لهذا المتجر', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                    SizedBox(height: 4),
                    Text('أنشئ كود خصم خاص لعملائك ليستخدموه عند الدفع في المتجر', style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context)), textAlign: TextAlign.center),
                  ],
                ),
              );
            }
            return Column(
              children: coupons.map((c) {
                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    leading: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF0FDFA),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFF99F6E4)),
                      ),
                      child: const Icon(Icons.qr_code, color: Color(0xFF0F766E), size: 22),
                    ),
                    title: Row(
                      children: [
                        Text(c.code, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14, fontFamily: 'monospace', color: Color(0xFF0F766E))),
                        const SizedBox(width: 8),
                        if (c.title.isNotEmpty)
                          Expanded(
                            child: Text('(${c.title})', style: const TextStyle(fontSize: 11.5, color: A2Z.ink2), overflow: TextOverflow.ellipsis),
                          ),
                      ],
                    ),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(color: const Color(0xFFDCFCE7), borderRadius: BorderRadius.circular(6)),
                            child: Text(
                              c.discountPercent > 0 ? 'خصم ${c.discountPercent}%' : 'خصم ${Money.fmt(c.discountAmount, withSymbol: true)}',
                              style: const TextStyle(color: Color(0xFF166534), fontSize: 10.5, fontWeight: FontWeight.w800),
                            ),
                          ),
                          if (c.minOrder > 0) ...[
                            const SizedBox(width: 8),
                            Text('الحد الأدنى: ${Money.fmt(c.minOrder, withSymbol: true)}', style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context))),
                          ],
                        ],
                      ),
                    ),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline, color: Colors.red, size: 20),
                      tooltip: 'حذف القسيمة',
                      onPressed: () async {
                        final ok = await showDialog<bool>(
                          context: context,
                          builder: (c) => AlertDialog(
                            title: const Text('حذف القسيمة'),
                            content: const Text('هل أنت متأكد من حذف هذه القسيمة؟'),
                            actions: [
                              TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
                              FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('حذف')),
                            ],
                          ),
                        );
                        if (ok == true) {
                          await app.repo.deleteMerchantCoupon(c.id);
                          app.bump();
                        }
                      },
                    ),
                  ),
                );
              }).toList(),
            );
          },
        ),
      ],
    );
  }

  void _showCreateOfferDialog(BuildContext context, AppState app, int storeId, List<Product> products) {
    int? selectedProductId = products.isNotEmpty ? products.first.id : null;
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final discountPercentCtrl = TextEditingController();
    final offerPriceCtrl = TextEditingController();
    final badgeCtrl = TextEditingController(text: 'عرض خاص ⚡');
    int durationDays = 7;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: Container(
            padding: const EdgeInsets.all(20),
            constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.85),
            child: ListView(
              children: [
                const Text('إضافة عرض ترويجي جديد 🏷️', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16), textAlign: TextAlign.center),
                const SizedBox(height: 14),
                if (products.isNotEmpty) ...[
                  DropdownButtonFormField<int>(
                    initialValue: selectedProductId,
                    decoration: const InputDecoration(labelText: 'اختر المنتج المشمول بالعرض *', prefixIcon: Icon(Icons.shopping_bag_outlined)),
                    items: products.map((p) => DropdownMenuItem(value: p.id, child: Text('${p.name} (${Money.fmt(p.price, withSymbol: true)})'))).toList(),
                    onChanged: (v) {
                      setModal(() {
                        selectedProductId = v;
                        final p = products.firstWhere((item) => item.id == v);
                        if (titleCtrl.text.isEmpty) {
                          titleCtrl.text = 'عرض ترويجي على ${p.name}';
                        }
                      });
                    },
                  ),
                  const SizedBox(height: 12),
                ],
                TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'عنوان العرض *', hintText: 'مثال: تخفيض العيد أو اشترِ ووفر')),
                const SizedBox(height: 12),
                TextField(controller: descCtrl, decoration: const InputDecoration(labelText: 'تفاصيل العرض (اختياري)', hintText: 'مثال: يسري حتى نهاية الشهر لجميع العملاء')),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: discountPercentCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(labelText: 'نسبة الخصم %', hintText: 'مثال: 15'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: offerPriceCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(labelText: 'أو السعر المخفض (ر.ي)', hintText: 'مثال: 1200'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(controller: badgeCtrl, decoration: const InputDecoration(labelText: 'نص الشارة التسويقية', hintText: 'مثال: خصم 20% أو عرض محدود')),
                const SizedBox(height: 12),
                DropdownButtonFormField<int>(
                  initialValue: durationDays,
                  decoration: const InputDecoration(labelText: 'مدة سريان العرض'),
                  items: const [
                    DropdownMenuItem(value: 3, child: Text('3 أيام')),
                    DropdownMenuItem(value: 7, child: Text('أسبوع واحد (7 أيام)')),
                    DropdownMenuItem(value: 14, child: Text('أسبوعين (14 يوماً)')),
                    DropdownMenuItem(value: 30, child: Text('شهر كامل (30 يوماً)')),
                  ],
                  onChanged: (v) {
                    if (v != null) setModal(() => durationDays = v);
                  },
                ),
                const SizedBox(height: 18),
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: A2Z.primary, padding: const EdgeInsets.symmetric(vertical: 14)),
                  onPressed: () async {
                    if (titleCtrl.text.trim().isEmpty) {
                      toast(ctx, 'يرجى إدخال عنوان العرض', error: true);
                      return;
                    }
                    final r = await app.repo.createMerchantOffer(
                      storeId: storeId,
                      title: titleCtrl.text.trim(),
                      desc: descCtrl.text.trim(),
                      productId: selectedProductId,
                      discountPercent: (double.tryParse(discountPercentCtrl.text.trim()) ?? 0.0).toInt(),
                      offerPrice: offerPriceCtrl.text.trim().isNotEmpty ? Money.parse(offerPriceCtrl.text.trim()) : null,
                      badgeText: badgeCtrl.text.trim().isNotEmpty ? badgeCtrl.text.trim() : 'عرض خاص 🔥',
                      durationDays: durationDays,
                    );
                    if (!ctx.mounted) return;
                    toast(ctx, r.message, error: !r.ok);
                    if (r.ok) {
                      app.bump();
                      Navigator.pop(ctx);
                    }
                  },
                  child: const Text('نشر العرض في السوق 🚀', style: TextStyle(fontWeight: FontWeight.w800)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showCreateCouponDialog(BuildContext context, AppState app, int storeId) {
    final codeCtrl = TextEditingController(text: 'SAVE${DateTime.now().millisecond % 900 + 100}');
    final titleCtrl = TextEditingController(text: 'خصم ترحيبي');
    final discountCtrl = TextEditingController(text: '10');
    final minOrderCtrl = TextEditingController(text: '5000');
    String discountType = 'percent';
    int durationDays = 30;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: Container(
            padding: const EdgeInsets.all(20),
            constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.85),
            child: ListView(
              children: [
                const Text('إنشاء قسيمة تخفيض (كوبون) 🎟️', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16), textAlign: TextAlign.center),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: codeCtrl,
                        textCapitalization: TextCapitalization.characters,
                        decoration: const InputDecoration(labelText: 'رمز الكود (مثال: A2Z20)', prefixIcon: Icon(Icons.qr_code)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.tonal(
                      onPressed: () {
                        codeCtrl.text = 'PROMO${(100 + (DateTime.now().microsecondsSinceEpoch % 900))}';
                        setModal(() {});
                      },
                      child: const Text('توليد ⚡', style: TextStyle(fontSize: 12)),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'وصف أو عنوان القسيمة', hintText: 'مثال: خصم خاص لعملاء المتجر')),
                const SizedBox(height: 12),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'percent', label: Text('نسبة مئوية (%)')),
                    ButtonSegment(value: 'amount', label: Text('مبلغ نقدي (ر.ي)')),
                  ],
                  selected: {discountType},
                  onSelectionChanged: (set) => setModal(() => discountType = set.first),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: discountCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: discountType == 'percent' ? 'نسبة الخصم (%) *' : 'مبلغ الخصم (ر.ي) *',
                    hintText: discountType == 'percent' ? 'مثال: 15' : 'مثال: 1000',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: minOrderCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'الحد الأدنى للطلب لتفعيل القسيمة (ر.ي)', hintText: 'مثال: 5000'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<int>(
                  initialValue: durationDays,
                  decoration: const InputDecoration(labelText: 'مدة الصلاحية التقديرية'),
                  items: const [
                    DropdownMenuItem(value: 7, child: Text('7 أيام')),
                    DropdownMenuItem(value: 14, child: Text('14 يوماً')),
                    DropdownMenuItem(value: 30, child: Text('شهر واحد (30 يوماً)')),
                    DropdownMenuItem(value: 90, child: Text('3 أشهر (90 يوماً)')),
                  ],
                  onChanged: (v) {
                    if (v != null) setModal(() => durationDays = v);
                  },
                ),
                const SizedBox(height: 18),
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: const Color(0xFF0F766E), padding: const EdgeInsets.symmetric(vertical: 14)),
                  onPressed: () async {
                    if (codeCtrl.text.trim().isEmpty) {
                      toast(ctx, 'يرجى إدخال كود القسيمة', error: true);
                      return;
                    }
                    final val = double.tryParse(discountCtrl.text.trim()) ?? 0.0;
                    final isPercent = discountType == 'percent';
                    final r = await app.repo.createMerchantCoupon(
                      code: codeCtrl.text.trim().toUpperCase(),
                      storeId: storeId,
                      title: titleCtrl.text.trim(),
                      discountPercent: isPercent ? val.toInt() : 0,
                      discountAmount: isPercent ? 0 : (val * 100).toInt(),
                      minOrder: Money.parse(minOrderCtrl.text.trim()),
                    );
                    if (!ctx.mounted) return;
                    toast(ctx, r.message, error: !r.ok);
                    if (r.ok) {
                      app.bump();
                      Navigator.pop(ctx);
                    }
                  },
                  child: const Text('تفعيل وحفظ القسيمة 🎟️', style: TextStyle(fontWeight: FontWeight.w800)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _editProduct(BuildContext context, Product? p, List<Store> stores, String storeCategory, {int? initialStoreId}) {
    final availableSections = sectionsFor(storeCategory);
    int assignedStoreId = p?.storeId ?? (initialStoreId ?? (stores.isNotEmpty ? stores.first.id : 1));
    final name = TextEditingController(text: p?.name ?? '');
    final price = TextEditingController(text: p == null ? '' : Money.fmt(p.price));
    final wholesalePrice = TextEditingController(text: (p == null || p.wholesalePrice == 0) ? '' : Money.fmt(p.wholesalePrice));
    final wholesaleMinQty = TextEditingController(text: '${p?.wholesaleMinQty ?? 6}');
    final bulkPrice = TextEditingController(text: (p == null || p.bulkPrice == 0) ? '' : Money.fmt(p.bulkPrice));
    final bulkMinQty = TextEditingController(text: '${p?.bulkMinQty ?? 24}');
    final stock = TextEditingController(text: p == null ? '' : '${p.stock}');
    final minStock = TextEditingController(text: '${p?.minStockAlert ?? 5}');
    final emoji = TextEditingController(text: p?.emoji ?? '📦');
    final desc = TextEditingController(text: p?.desc ?? '');
    final barcode = TextEditingController(text: p?.barcode ?? '');
    final unit = TextEditingController(text: p?.unit ?? 'قطعة');
    final unitPackQty = TextEditingController(text: '${p?.unitPackQty ?? 1}');
    final supplierName = TextEditingController(text: p?.supplierName ?? '');
    final costPrice = TextEditingController(text: (p == null || p.costPrice == 0) ? '' : Money.fmt(p.costPrice));
    final reorderLevel = TextEditingController(text: '${p?.reorderLevel ?? 10}');
    String selectedCat = p?.category.isNotEmpty == true ? p!.category : (availableSections.firstOrNull?.id ?? 'عام');

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: Container(
            padding: const EdgeInsets.all(20),
            constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.90),
            child: ListView(
              children: [
                Text(p == null ? 'إضافة منتج وتحديد شرائح التسعير' : 'تعديل الصنف وشرائح الأسعار',
                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17), textAlign: TextAlign.center),
                const SizedBox(height: 14),

                if (stores.length > 1) ...[
                  DropdownButtonFormField<int>(
                    initialValue: stores.any((s) => s.id == assignedStoreId) ? assignedStoreId : stores.first.id,
                    decoration: const InputDecoration(labelText: 'الفرع التابع له الصنف *', prefixIcon: Icon(Icons.storefront_outlined)),
                    items: stores.map((s) => DropdownMenuItem(
                      value: s.id,
                      child: Text('${s.name} (${s.isBranch ? 'فرع' : 'المركز الرئيسي'})'),
                    )).toList(),
                    onChanged: (v) {
                      if (v != null) setModalState(() => assignedStoreId = v);
                    },
                  ),
                  const SizedBox(height: 12),
                ],

                DropdownButtonFormField<String>(
                  initialValue: availableSections.any((s) => s.id == selectedCat) ? selectedCat : (availableSections.firstOrNull?.id ?? 'عام'),
                  decoration: const InputDecoration(labelText: 'قسم الصنف (حسب نشاط المتجر)'),
                  items: availableSections.map((s) => DropdownMenuItem(value: s.id, child: Text('${s.icon} ${s.label} (${s.methodLabel})'))).toList(),
                  onChanged: (v) {
                    if (v != null) setModalState(() => selectedCat = v);
                  },
                ),
                const SizedBox(height: 12),

                Row(children: [
                  SizedBox(width: 64, child: TextField(controller: emoji, textAlign: TextAlign.center, decoration: const InputDecoration(labelText: 'رمز'))),
                  const SizedBox(width: 10),
                  Expanded(child: TextField(controller: name, decoration: const InputDecoration(labelText: 'اسم المنتج *'))),
                ]),
                const SizedBox(height: 16),

                // قسم شرائح التسعير التنازلية الثلاثية (تجزئة / جملة / جملة الجملة)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: A2Z.softBgOf(context),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: A2Z.lineOf(context)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.sell_outlined, size: 16, color: A2Z.royalBlue),
                          SizedBox(width: 6),
                          Text('شرائح التسعير المرنة (تتغير حسب كمية طلب الزبون)', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12, color: A2Z.navyDark)),
                        ],
                      ),
                      const SizedBox(height: 10),
                      // 1. سعر التجزئة
                      TextField(
                        controller: price,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(
                          labelText: 'سعر التجزئة المباشر (ر.ي) *',
                          prefixIcon: Icon(Icons.shopping_bag_outlined, color: A2Z.royalBlue),
                        ),
                      ),
                      const SizedBox(height: 10),
                      // 2. شريحة الجملة
                      Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: TextField(
                              controller: wholesalePrice,
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              decoration: const InputDecoration(labelText: 'سعر الجملة (ر.ي)', hintText: 'اختياري'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 2,
                            child: TextField(
                              controller: wholesaleMinQty,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(labelText: 'أقل كمية للجملة', hintText: '6'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      // 3. شريحة جملة الجملة
                      Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: TextField(
                              controller: bulkPrice,
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              decoration: const InputDecoration(labelText: 'سعر جملة الجملة (ر.ي)', hintText: 'اختياري كبار المشترين'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 2,
                            child: TextField(
                              controller: bulkMinQty,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(labelText: 'أقل كمية لجملة الجملة', hintText: '24'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // فصل وحدة البيع عن كمية العبوة
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: A2Z.softBgOf(context),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: A2Z.lineOf(context)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.straighten, size: 16, color: Color(0xFF0F766E)),
                          SizedBox(width: 6),
                          Text('الوحدة وسعة العبوة (فصل الوحدة عن الكمية)', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12, color: A2Z.navyDark)),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: TextField(
                              controller: unit,
                              decoration: const InputDecoration(labelText: 'اسم وحدة البيع (مثلاً: كرتون، حبة، درزن، باكت)'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 2,
                            child: TextField(
                              controller: unitPackQty,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(labelText: 'سعة العبوة بالقطع', hintText: '1'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: kGeneralUnits
                              .map((u) => Padding(
                                    padding: const EdgeInsets.only(left: 6),
                                    child: ActionChip(
                                      label: Text(u, style: const TextStyle(fontSize: 11)),
                                      onPressed: () {
                                        unit.text = u;
                                        setModalState(() {});
                                      },
                                    ),
                                  ))
                              .toList(),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // سلسلة الإمداد وإعادة التوريد (المورد والتكلفة وحد التوريد)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: A2Z.softBgOf(context),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: A2Z.lineOf(context)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.local_shipping_outlined, size: 16, color: Color(0xFFB45309)),
                          SizedBox(width: 6),
                          Text('سلسلة الإمداد والمورد وحد إعادة التوريد', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12, color: A2Z.navyDark)),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: supplierName,
                        decoration: const InputDecoration(labelText: 'اسم المورد أو الشركة الموردة (اختياري)', hintText: 'مثال: شركة هائل سعيد أنعم'),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: costPrice,
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              decoration: const InputDecoration(labelText: 'سعر الشراء / التكلفة (ر.ي)', hintText: 'اختياري لحساب الأرباح'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: reorderLevel,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(labelText: 'حد إعادة التوريد', hintText: '10'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // المخزون والباركود والوصف
                Row(children: [
                  Expanded(
                    child: TextField(
                      controller: stock,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'الكمية الحالية بالمخزون *'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: minStock,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'تنبيه قرب النفاد (أقل من)'),
                    ),
                  ),
                ]),
                const SizedBox(height: 12),

                Row(children: [
                  Expanded(
                    child: TextField(
                      controller: barcode,
                      decoration: const InputDecoration(labelText: 'الباركود التسلسلي (اختياري)'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.tonalIcon(
                    onPressed: () {
                      final generated = generateProductBarcode();
                      barcode.text = generated;
                      setModalState(() {});
                    },
                    icon: const Icon(Icons.qr_code, size: 16),
                    label: const Text('توليد تلقائي ⚡', style: TextStyle(fontSize: 12)),
                  ),
                ]),
                const SizedBox(height: 12),

                TextField(controller: desc, decoration: const InputDecoration(labelText: 'وصف المنتج (اختياري)')),
                const SizedBox(height: 18),

                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: A2Z.primary, padding: const EdgeInsets.symmetric(vertical: 14)),
                  onPressed: () async {
                    final app = ctx.read<AppState>();
                    if (app.me == null) return;
                    if (stores.isEmpty) {
                      toast(ctx, 'لا يوجد متجر — تأكد من موافقة الإدارة', error: true);
                      return;
                    }
                    final r = await app.repo.upsertProduct(
                      ownerId: app.me!.id,
                      storeId: p?.storeId ?? assignedStoreId,
                      productId: p?.id,
                      name: name.text,
                      category: selectedCat,
                      price: Money.parse(price.text),
                      wholesalePrice: Money.parse(wholesalePrice.text),
                      wholesaleMinQty: int.tryParse(wholesaleMinQty.text) ?? 6,
                      bulkPrice: Money.parse(bulkPrice.text),
                      bulkMinQty: int.tryParse(bulkMinQty.text) ?? 24,
                      stock: int.tryParse(stock.text) ?? 0,
                      minStockAlert: int.tryParse(minStock.text) ?? 5,
                      unit: unit.text.isEmpty ? 'قطعة' : unit.text,
                      unitPackQty: int.tryParse(unitPackQty.text) ?? 1,
                      supplierName: supplierName.text.trim(),
                      costPrice: Money.parse(costPrice.text),
                      reorderLevel: int.tryParse(reorderLevel.text) ?? 10,
                      barcode: barcode.text,
                      emoji: emoji.text,
                      desc: desc.text,
                    );
                    if (!ctx.mounted) return;
                    toast(ctx, r.message, error: !r.ok);
                    if (r.ok) {
                      app.bump();
                      Navigator.pop(ctx);
                    }
                  },
                  child: const Text('حفظ المنتج والتسعير وسلسلة الإمداد ✅', style: TextStyle(fontWeight: FontWeight.w800)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _InventoryRow extends StatelessWidget {
  final Product p;
  final ValueChanged<int> onAdjust;
  final VoidCallback onEdit;

  const _InventoryRow({required this.p, required this.onAdjust, required this.onEdit});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Column(
          children: [
            Row(
              children: [
                ProductMediaImage(category: p.category, name: p.name, size: 40, borderRadius: 10),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5)),
                          ),
                          if (p.needsReorder)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(color: Colors.red.shade50, borderRadius: BorderRadius.circular(6), border: Border.all(color: Colors.red.shade200)),
                              child: Text('طلب توريد 🚚 (حد: ${p.reorderLevel})', style: TextStyle(color: Colors.red.shade800, fontSize: 9.5, fontWeight: FontWeight.w800)),
                            ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${p.category.isEmpty ? "عام" : p.category} • الوحدة: ${p.unit} ${p.unitPackQty > 1 ? "(العبوة: ${p.unitPackQty} حبة)" : ""}',
                        style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context)),
                      ),
                      if (p.supplierName.isNotEmpty || p.costPrice > 0) ...[
                        const SizedBox(height: 2),
                        Text(
                          '${p.supplierName.isNotEmpty ? "المورد: ${p.supplierName}" : ""} ${p.costPrice > 0 ? "• التكلفة: ${Money.fmt(p.costPrice, withSymbol: true)}" : ""}',
                          style: TextStyle(fontSize: 10.5, color: Colors.grey.shade700, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                StatusChip(
                  p.stock == 0 ? 'نفد ❌' : (p.isLowStock ? 'قرب النفاد ⚠️' : 'متوفر ✅'),
                  tone: p.stock == 0 ? 'bad' : (p.isLowStock ? 'warn' : 'ok'),
                  small: true,
                ),
                IconButton(icon: const Icon(Icons.edit_outlined, size: 18), tooltip: 'تعديل الصنف', onPressed: onEdit),
              ],
            ),
            const Divider(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                OutlinedButton(
                  style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4)),
                  onPressed: () => onAdjust(-10),
                  child: const Text('-10'),
                ),
                const SizedBox(width: 6),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4)),
                  onPressed: () => onAdjust(-1),
                  child: const Text('-1'),
                ),
                const SizedBox(width: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  decoration: BoxDecoration(
                    color: p.needsReorder ? Colors.red.shade50 : (p.isLowStock ? Colors.amber.shade100 : A2Z.primaryContainer),
                    borderRadius: BorderRadius.circular(8),
                    border: p.needsReorder ? Border.all(color: Colors.red.shade200) : null,
                  ),
                  child: Text(
                    '${p.stock} ${p.unit}',
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 14,
                      color: p.needsReorder ? Colors.red.shade800 : (p.isLowStock ? Colors.amber.shade900 : A2Z.primary),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4)),
                  onPressed: () => onAdjust(1),
                  child: const Text('+1'),
                ),
                const SizedBox(width: 6),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4)),
                  onPressed: () => onAdjust(10),
                  child: const Text('+10'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// الشاشة 9: إدارة الطلبات والمطبخ KDS (OrdersTab — merchant-orders.tsx)
// ============================================================
class _MerchantOrders extends StatefulWidget {
  final int? activeStoreId;
  final ValueChanged<int?>? onSelectStore;
  const _MerchantOrders({this.activeStoreId, this.onSelectStore});

  @override
  State<_MerchantOrders> createState() => _MerchantOrdersState();
}

class _MerchantOrdersState extends State<_MerchantOrders> {
  String _filter = 'ALL';
  int _viewMode = 0; // 0 = كل الطلبات, 1 = شاشة المطبخ KDS

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final me = app.me!;

    return Scaffold(
      appBar: A2ZAppBar(title: 'الطلبات والمطبخ KDS'),
      body: RefreshIndicator(
        onRefresh: () async => app.bump(),
        child: FutureBuilder<List<dynamic>>(
          future: Future.wait([
            app.repo.orders(merchantId: me.id),
            app.repo.branchDrivers(me.id),
            app.repo.myStores(me.id),
          ]),
          builder: (context, snap) {
            if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
              return const LoadingView(label: 'جارٍ تحميل الطلبات…');
            }
            if (snap.hasError) {
              return ErrorRetryCard(label: 'تعذر تحميل البيانات', onRetry: () => context.read<AppState>().bump());
            }
            final rawOrders = (snap.data?[0] as List<Order>?) ?? [];
            final drivers = (snap.data?[1] as List<User>?) ?? [];
            final stores = (snap.data?[2] as List<Store>?) ?? [];

            final allOrders = widget.activeStoreId != null
                ? rawOrders.where((o) => o.storeId == widget.activeStoreId).toList()
                : rawOrders;
            final kitchenOrders = allOrders.where((o) => o.status == OrderStatus.confirmed && o.stage != 'DELIVERED').toList();

            final counts = {
              'ALL': allOrders.length,
              'PENDING': allOrders.where((o) => o.status == OrderStatus.pending).length,
              'CONFIRMED': allOrders.where((o) => o.status == OrderStatus.confirmed).length,
              'IN_DELIVERY': allOrders.where((o) => o.status == OrderStatus.inDelivery).length,
              'DELIVERED': allOrders.where((o) => o.status == OrderStatus.delivered).length,
              'CANCELLED': allOrders.where((o) => o.status == OrderStatus.cancelled).length,
            };

            final filteredOrders = _filter == 'ALL' ? allOrders : allOrders.where((o) => o.status == _filter).toList();

            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (stores.length > 1 && widget.onSelectStore != null) ...[
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        ChoiceChip(
                          label: const Text('كافة الفروع', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 11)),
                          selected: widget.activeStoreId == null,
                          onSelected: (_) => widget.onSelectStore!(null),
                        ),
                        const SizedBox(width: 6),
                        ...stores.map((s) => Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: ChoiceChip(
                            label: Text(s.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 11)),
                            selected: widget.activeStoreId == s.id,
                            onSelected: (_) => widget.onSelectStore!(s.id),
                          ),
                        )),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                SegmentedButton<int>(
                  segments: [
                    ButtonSegment(value: 0, icon: const Icon(Icons.list_alt), label: Text('قائمة الطلبات (${allOrders.length})')),
                    ButtonSegment(value: 1, icon: const Icon(Icons.soup_kitchen_outlined), label: Text('شاشة KDS (${kitchenOrders.length})')),
                  ],
                  selected: {_viewMode},
                  onSelectionChanged: (s) => setState(() => _viewMode = s.first),
                ),
                const SizedBox(height: 14),

                if (_viewMode == 0) ...[
                  // فلاتر الحالات مع العدادات الحية
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _buildFilterChip('ALL', 'الكل (${counts["ALL"]})'),
                        _buildFilterChip('PENDING', 'بانتظار التأكيد (${counts["PENDING"]})'),
                        _buildFilterChip('CONFIRMED', 'مؤكد (${counts["CONFIRMED"]})'),
                        _buildFilterChip('IN_DELIVERY', 'قيد التوصيل (${counts["IN_DELIVERY"]})'),
                        _buildFilterChip('DELIVERED', 'تم التسليم (${counts["DELIVERED"]})'),
                        _buildFilterChip('CANCELLED', 'ملغي (${counts["CANCELLED"]})'),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (filteredOrders.isEmpty)
                    const EmptyState(icon: '📦', title: 'لا توجد طلبات في هذا القسم', sub: 'الطلبات المطابقة لحالتك المختارة ستظهر هنا')
                  else
                    ...filteredOrders.map((o) => _FullOrderCard(
                          order: o,
                          drivers: drivers,
                          onRefresh: () => app.bump(),
                        )),
                ] else ...[
                  // شاشة KDS — تذاكر المطبخ لكل الطلبات المؤكدة (لا توجد محطات قابلة للربط بالأصناف بعد)
                  const SizedBox(height: 4),
                  if (kitchenOrders.isEmpty)
                    const EmptyState(icon: '🍳', title: 'لا تذاكر مطبخ نشطة', sub: 'الطلبات المؤكدة ستظهر هنا كتذاكر تحضير فورية لطاقم المطبخ')
                  else
                    ...kitchenOrders.map((o) => _KitchenCard(o: o)),
                ],
                const SizedBox(height: 40),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildFilterChip(String key, String label) {
    return Padding(
      padding: const EdgeInsets.only(left: 6),
      child: ChoiceChip(
        label: Text(label, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
        selected: _filter == key,
        onSelected: (_) => setState(() => _filter = key),
      ),
    );
  }
}

// بطاقة الطلب الكاملة مع إجراءات التأكيد، تعيين السائق، والإلغاء مع الاسترداد
class _FullOrderCard extends StatelessWidget {
  final Order order;
  final List<User> drivers;
  final VoidCallback onRefresh;

  const _FullOrderCard({required this.order, required this.drivers, required this.onRefresh});

  String _elapsedLabel(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'الآن';
    if (diff.inMinutes < 60) return 'منذ ${diff.inMinutes} دقيقة';
    if (diff.inHours < 24) return 'منذ ${diff.inHours} ساعة';
    return 'منذ ${diff.inDays} يوم';
  }

  void _showAssignDriverSheet(BuildContext context, AppState app) {
    // v15.4.2: عقد الورقة الموحد — قائمة الكباتن تُمرر ولا تُقص
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => A2ZSheetBody(
        scrollPaddingHorizontal: 20,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Row(
              children: [
                Text('🛵', style: TextStyle(fontSize: 22)),
                SizedBox(width: 8),
                Text('إسناد الطلب لكابتن توصيل', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
              ],
            ),
            const SizedBox(height: 4),
            Text('اختر أحد كباتن التوصيل المسجلين على فرعك لتوصيل الطلب ${order.code}', style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context))),
            const Divider(height: 20),
            if (drivers.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: EmptyState(icon: '🛵', title: 'لا يوجد كباتن مسجلين', sub: 'أضف كابتن توصيل من قسم «فريقي» في تبويب المزيد'),
              )
            else
              ...drivers.map((d) => ListTile(
                    leading: const CircleAvatar(backgroundColor: Color(0xFFE0F2FE), child: Text('🛵')),
                    title: Text(d.name, style: const TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: Text(d.phone, style: const TextStyle(fontSize: 11)),
                    trailing: FilledButton.tonal(
                      child: const Text('إسناد'),
                      onPressed: () async {
                        final r = await app.orders.merchantAssignDriver(
                          merchantUserId: app.me!.id,
                          orderId: order.id,
                          driverUserId: d.id,
                        );
                        if (!context.mounted) return;
                        Navigator.pop(ctx);
                        toast(context, r.message, error: !r.ok);
                        if (r.ok) onRefresh();
                      },
                    ),
                  )),
          ],
        ),
      ),
    );
  }

  void _confirmCancelOrder(BuildContext context, AppState app) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إلغاء واسترداد الطلب ↩️'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('هل أنت متأكد من إلغاء الطلب ${order.code}؟'),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: A2Z.badSoftOf(context), borderRadius: BorderRadius.circular(10)),
              child: Text(
                order.isPrepaid
                    ? 'سيتم استرداد ${Money.fmt(order.grandTotal, withSymbol: true)} فوراً إلى محفظة العميل من حساب الأمانات وإعادة كافة الأصناف للمخزون.'
                    : 'سيتم إلغاء الطلب وإعادة كافة الأصناف إلى مخزون المتجر.',
                style: TextStyle(fontSize: 11.5, color: A2Z.destructiveOf(context), fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('رجوع')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: A2Z.destructiveOf(context)),
            onPressed: () async {
              Navigator.pop(ctx);
              final r = await app.orders.merchantCancelOrder(merchantUserId: app.me!.id, orderId: order.id);
              if (!context.mounted) return;
              toast(context, r.message, error: !r.ok);
              if (r.ok) onRefresh();
            },
            child: const Text('تأكيد الإلغاء والاسترداد'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final meta = kOrderStatusMeta[order.status] ?? (label: order.status, color: A2Z.brandTextOf(context), soft: A2Z.softBgOf(context));

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // شريط العنوان: الكود + اسم الزبون + الحالة
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(color: A2Z.primaryContainer, borderRadius: BorderRadius.circular(8)),
                  child: Text(order.code, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12, color: A2Z.primary)),
                ),
                const SizedBox(width: 8),
                Expanded(
                  // userById لا يرمي استثناءً إذا لم يوجد العميل (بدل repo.user)
                  child: FutureBuilder<User?>(
                    future: app.repo.userById(order.customerId),
                    builder: (context, snap) {
                      final c = snap.data;
                      return Text(c?.name ?? (snap.connectionState == ConnectionState.done ? 'عميل' : '…'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13), maxLines: 1, overflow: TextOverflow.ellipsis);
                    },
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: meta.soft, borderRadius: BorderRadius.circular(8)),
                  child: Text(meta.label, style: TextStyle(color: meta.color, fontSize: 11, fontWeight: FontWeight.w800)),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // نوع الطلب والوقت المنقضي وطريقة الدفع (كل نص قابل للانكماش لمنع تجاوز الصف)
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(color: A2Z.softBgOf(context), borderRadius: BorderRadius.circular(6)),
                  child: Text(
                    order.orderType == 'DINE_IN' ? 'طاولة #${order.tableNumber ?? 1} 🪑' : (order.orderType == 'TAKEAWAY' ? 'سفري 🛍️' : 'توصيل 🛵'),
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: A2Z.brandTextOf(context)),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text('⏱️ ${_elapsedLabel(DateTime.tryParse(order.createdAt) ?? DateTime.now())}', style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context)), maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
                const SizedBox(width: 8),
                // الدفع: isPrepaid يوحّد WALLET/DIGITAL كمحفظة، وCASH كنقداً
                Flexible(
                  child: Text(
                    order.isPrepaid ? 'مدفوع (محفظة)' : 'نقداً عند التسليم',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: order.isPrepaid ? A2Z.okOf(context) : A2Z.warnOf(context)),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                  ),
                ),
              ],
            ),
            const Divider(height: 16),

            // قائمة الأصناف
            FutureBuilder<List<OrderItem>>(
              future: app.repo.orderItems(order.id),
              builder: (context, snap) {
                final items = snap.data ?? [];
                return Text(
                  items.map((i) => '${i.name} ×${i.qty}').join(' • '),
                  style: TextStyle(fontSize: 12, color: A2Z.inkOf(context)),
                );
              },
            ),
            const SizedBox(height: 8),

            // الإجمالي وعمولة المنصة — عمولة المنصة داخل Expanded حتى لا تتجاوز الصف
            Row(
              children: [
                Flexible(
                  child: Text(
                    'الإجمالي: ${Money.fmt(order.grandTotal, withSymbol: true)}',
                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: A2Z.primary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'عمولة المنصة: ${Money.fmt(order.commission, withSymbol: true)}',
                    style: TextStyle(fontSize: 10.5, color: A2Z.inkSoftOf(context)),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                  ),
                ),
              ],
            ),

            if (order.riderId != null) ...[
              const SizedBox(height: 6),
              FutureBuilder<User?>(
                future: app.repo.userById(order.riderId!),
                builder: (context, snap) {
                  final rider = snap.data;
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(color: A2Z.softBgOf(context), borderRadius: BorderRadius.circular(8)),
                    child: Row(
                      children: [
                        Icon(Icons.directions_bike, size: 16, color: A2Z.brandTextOf(context)),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            rider == null ? 'السائق المعين: …' : 'السائق المعين: ${rider.name} (${rider.phone})',
                            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: A2Z.brandTextOf(context)),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],

            if (order.note.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text('📝 ملاحظة: ${order.note}', style: TextStyle(fontSize: 11.5, color: A2Z.warnOf(context))),
            ],

            // أزرار الإجراءات التفاعلية
            const SizedBox(height: 12),
            if (order.status == OrderStatus.pending) ...[
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: A2Z.primary),
                      onPressed: () async {
                        final r = await app.orders.merchantConfirm(merchantUserId: app.me!.id, orderId: order.id);
                        if (!context.mounted) return;
                        toast(context, r.message, error: !r.ok);
                        if (r.ok) onRefresh();
                      },
                      icon: const Icon(Icons.check, size: 16),
                      label: const Text('تأكيد الطلب'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(foregroundColor: A2Z.destructiveOf(context)),
                    onPressed: () => _confirmCancelOrder(context, app),
                    child: const Text('إلغاء'),
                  ),
                ],
              ),
            ] else if (order.status == OrderStatus.confirmed || order.status == OrderStatus.inDelivery) ...[
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(foregroundColor: A2Z.brandTextOf(context)),
                      onPressed: () => _showAssignDriverSheet(context, app),
                      icon: const Icon(Icons.person_pin, size: 16),
                      label: Text(order.riderId == null ? 'تعيين سائق 🛵' : 'تغيير السائق'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(foregroundColor: A2Z.destructiveOf(context)),
                    onPressed: () => _confirmCancelOrder(context, app),
                    child: const Text('إلغاء واسترداد'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// تذكرة المطبخ KDS
class _KitchenCard extends StatefulWidget {
  final Order o;
  const _KitchenCard({required this.o});

  @override
  State<_KitchenCard> createState() => _KitchenCardState();
}

class _KitchenCardState extends State<_KitchenCard> {
  final Set<int> _checkedItems = {};

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final o = widget.o;
    final isPrep = o.stage == 'PREPARING';
    final isReady = o.stage == 'READY_FOR_PICKUP';

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(o.code, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.primary)),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(color: A2Z.softBgOf(context), borderRadius: BorderRadius.circular(6)),
                  child: Text(
                    o.orderType == 'DINE_IN' ? 'طاولة #${o.tableNumber ?? 1} 🪑' : (o.orderType == 'TAKEAWAY' ? 'سفري 🛍️' : 'توصيل 🛵'),
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: A2Z.brandTextOf(context)),
                  ),
                ),
                const Spacer(),
                StatusChip(isPrep ? 'قيد التحضير 🍳' : (isReady ? 'جاهز 🛍️' : 'جديد'),
                    tone: isPrep ? 'warn' : (isReady ? 'ok' : 'info'), small: true),
              ],
            ),
            const Divider(height: 18),
            FutureBuilder<List<OrderItem>>(
              future: app.repo.orderItems(o.id),
              builder: (ctx, snap) {
                final items = snap.data ?? [];
                return Column(
                  children: items.map((it) {
                    final checked = _checkedItems.contains(it.id);
                    return CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      value: checked,
                      onChanged: (v) => setState(() {
                        if (v == true) {
                          _checkedItems.add(it.id);
                        } else {
                          _checkedItems.remove(it.id);
                        }
                      }),
                      title: Text(
                        '${it.name} × ${it.qty}',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                          decoration: checked ? TextDecoration.lineThrough : null,
                          color: checked ? A2Z.inkSoftOf(context) : A2Z.inkOf(context),
                        ),
                      ),
                    );
                  }).toList(),
                );
              },
            ),
            if (o.note.isNotEmpty) ...[
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: A2Z.warnSoftOf(context), borderRadius: BorderRadius.circular(8)),
                child: Text('ملاحظة العميل: ${o.note}', style: TextStyle(fontSize: 11.5, color: A2Z.warnOf(context), fontWeight: FontWeight.w700)),
              ),
            ],
            const SizedBox(height: 12),
            if (!isPrep && !isReady)
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: A2Z.warnOf(context)),
                onPressed: () async {
                  final r = await app.orders.merchantSetKitchenStage(merchantUserId: app.me!.id, orderId: o.id, stage: 'PREPARING');
                  if (!context.mounted) return;
                  toast(context, r.message, error: !r.ok);
                  if (r.ok) app.bump();
                },
                icon: const Icon(Icons.soup_kitchen_outlined),
                label: const Text('بدء التحضير الآن 🍳'),
              )
            else if (isPrep)
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: A2Z.okOf(context)),
                onPressed: () async {
                  final r = await app.orders.merchantSetKitchenStage(merchantUserId: app.me!.id, orderId: o.id, stage: 'READY_FOR_PICKUP');
                  if (!context.mounted) return;
                  toast(context, r.message, error: !r.ok);
                  if (r.ok) app.bump();
                },
                icon: const Icon(Icons.check_circle_outline),
                label: const Text('اكتمل التحضير — جاهز للتسليم للكابتن ✅'),
              )
            else
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: A2Z.okSoftOf(context), borderRadius: BorderRadius.circular(10)),
                child: Text('الطلب جاهز على الكاونتر — بانتظار استلام الكابتن 🛵',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: A2Z.okOf(context), fontWeight: FontWeight.w800, fontSize: 12.5)),
              ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// المحفظة والمالية وسداد الموردين B2B (merchant-portal.tsx)
// ============================================================
class _MerchantWallet extends StatefulWidget {
  final int? activeStoreId;
  const _MerchantWallet({this.activeStoreId});

  @override
  State<_MerchantWallet> createState() => _MerchantWalletState();
}

class _MerchantWalletState extends State<_MerchantWallet> {
  int? _selectedStoreId;

  @override
  void initState() {
    super.initState();
    _selectedStoreId = widget.activeStoreId;
  }

  @override
  void didUpdateWidget(covariant _MerchantWallet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.activeStoreId != oldWidget.activeStoreId) {
      setState(() => _selectedStoreId = widget.activeStoreId);
    }
  }

  void _showB2BPaymentSheet(BuildContext context, AppState app) {
    final toPhone = TextEditingController();
    final amount = TextEditingController();
    final note = TextEditingController();
    List<Map<String, dynamic>>? previewLines;
    String recipientName = '';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: Container(
            padding: const EdgeInsets.all(22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Row(
                  children: [
                    Text('🤝', style: TextStyle(fontSize: 22)),
                    SizedBox(width: 8),
                    Text('سداد الموردين — تاجر لتاجر B2B', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                  ],
                ),
                const SizedBox(height: 4),
                Text('ادفع لموردك التاجر مباشرة من أمانات متجرك إلى أمانات مركزه بعملة واحدة (نمط One Cash)', style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context))),
                const Divider(height: 20),
                TextField(controller: toPhone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'هاتف مالك مركز المورد *', hintText: '770000009')),
                const SizedBox(height: 10),
                TextField(controller: amount, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'المبلغ (ر.ي) *')),
                const SizedBox(height: 10),
                TextField(controller: note, decoration: const InputDecoration(labelText: 'البيان / رقم الفاتورة (اختياري)')),
                const SizedBox(height: 14),
                if (previewLines != null) ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: Colors.blue.shade50, borderRadius: BorderRadius.circular(12)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('📋 ملخص السداد لمورد «$recipientName»:', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
                        const SizedBox(height: 6),
                        ...previewLines!.map((l) => Text('• ${l["account"]} (${l["side"]}): ${l["amount"]} ${l["currency"]} — ${l["accountName"]}',
                            style: const TextStyle(fontFamily: 'monospace', fontSize: 11))),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                ],
                if (previewLines == null)
                  FilledButton(
                    onPressed: () async {
                      final val = Money.parse(amount.text);
                      if (val <= 0 || toPhone.text.trim().isEmpty) {
                        toast(ctx, 'أكمل رقم الهاتف والمبلغ', error: true);
                        return;
                      }
                      final r = await app.orders.b2bPay(
                        fromMerchantId: app.me!.id,
                        toPhone: toPhone.text.trim(),
                        amount: val,
                        note: note.text,
                        preview: true,
                      );
                      if (!ctx.mounted) return;
                      if (!r.ok) {
                        toast(ctx, r.message, error: true);
                        return;
                      }
                      setS(() {
                        previewLines = (r.data['preview'] as List?)?.cast<Map<String, dynamic>>();
                        recipientName = (r.data['toName'] as String?) ?? '';
                      });
                    },
                    child: const Text('معاينة القيد المزدوج للسداد →'),
                  )
                else
                  FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: const Color(0xFF10B981)),
                    onPressed: () async {
                      final val = Money.parse(amount.text);
                      final r = await app.orders.b2bPay(
                        fromMerchantId: app.me!.id,
                        toPhone: toPhone.text.trim(),
                        amount: val,
                        note: note.text,
                        preview: false,
                      );
                      if (!ctx.mounted) return;
                      Navigator.pop(ctx);
                      toast(context, r.message, error: !r.ok);
                      if (r.ok) app.bump();
                    },
                    child: const Text('تأكيد السداد المباشر للمورد 🚀'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // تسوية وسحب رصيد المتجر للبنك
  void _showPayoutDialog(BuildContext context, AppState app, Store store) {
    final amountCtrl = TextEditingController();
    // لا بيانات بنكية وهمية — يُدخلها التاجر بنفسه ويُتحقق منها قبل الإرسال
    final bankCtrl = TextEditingController();
    final ibanCtrl = TextEditingController();
    String method = 'BANK';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: Container(
            padding: const EdgeInsets.all(22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const CircleAvatar(backgroundColor: Color(0xFFE0F2FE), child: Icon(Icons.account_balance, color: Color(0xFF0D47A1))),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('تسوية وسحب الأرباح للبنك 🏦', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                          Text('رصيد المتجر التجاري المتاح: ${Money.fmt(store.balance, withSymbol: true)}',
                              style: const TextStyle(fontSize: 12, color: Color(0xFF10B981), fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ),
                  ],
                ),
                const Divider(height: 24),
                DropdownButtonFormField<String>(
                  initialValue: method,
                  decoration: const InputDecoration(labelText: 'طريقة استلام الحوالة / التسوية'),
                  items: const [
                    DropdownMenuItem(value: 'BANK', child: Text('حساب بنكي / آيبان رسمي')),
                    DropdownMenuItem(value: 'WALLET', child: Text('محفظة بنكية (كريمي جوال / ون كاش / فلوسك)')),
                    DropdownMenuItem(value: 'AGENT', child: Text('صرافة معتمدة (النجم / الامتياز / التضامن)')),
                  ],
                  onChanged: (v) {
                    if (v != null) setS(() => method = v);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: bankCtrl,
                  decoration: const InputDecoration(labelText: 'اسم البنك أو شبكة الصرافة *'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: ibanCtrl,
                  keyboardType: TextInputType.text,
                  decoration: const InputDecoration(labelText: 'رقم الحساب / الآيبان / رقم المحفظة *', hintText: 'مثال: YE9200100000000012345678'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: amountCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: 'المبلغ المطلوب سحبه (ر.ي) *',
                    suffixIcon: TextButton(
                      onPressed: () {
                        amountCtrl.text = (store.balance / 100).toStringAsFixed(0);
                      },
                      child: const Text('كامل الرصيد', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: const Color(0xFF0D47A1), padding: const EdgeInsets.symmetric(vertical: 14)),
                  icon: const Icon(Icons.send_rounded),
                  label: const Text('تقديم طلب التسوية البنكية الآن', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                  onPressed: () async {
                    final val = Money.parse(amountCtrl.text);
                    final bank = bankCtrl.text.trim();
                    final iban = ibanCtrl.text.trim();
                    if (val <= 0 || bank.isEmpty || iban.length < 10) {
                      toast(ctx, 'يرجى إكمال بيانات البنك ورقم الحساب/الآيبان (10 أحرف على الأقل) والمبلغ', error: true);
                      return;
                    }
                    if (val > store.balance) {
                      toast(ctx, 'المبلغ المطلوب أكبر من رصيد المتجر المتاح', error: true);
                      return;
                    }
                    final res = await app.orders.requestStorePayout(
                      merchantId: app.me!.id,
                      storeId: store.id,
                      amountMinor: val,
                      bankName: bank,
                      iban: iban,
                      payoutMethod: method,
                    );
                    if (!ctx.mounted) return;
                    Navigator.pop(ctx);
                    toast(context, res.message, error: !res.ok);
                    if (res.ok) app.bump();
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // توريد مبيعات الفرع إلى المركز الرئيسي
  void _showBranchSupplyDialog(BuildContext context, AppState app, Store branchStore, List<Store> allStores) {
    final eligibleHqs = allStores.where((s) => s.id != branchStore.id).toList();
    if (eligibleHqs.isEmpty) {
      toast(context, 'لا يوجد مركز رئيسي أو فروع أخرى مسجلة لهذا التاجر لتوريد الرصيد إليها', error: true);
      return;
    }

    int targetHqId = eligibleHqs.first.id;
    final amountCtrl = TextEditingController();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: Container(
            padding: const EdgeInsets.all(22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const CircleAvatar(backgroundColor: Color(0xFFFEF3C7), child: Icon(Icons.sync_alt, color: Color(0xFFD97706))),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('توريد رصيد المبيعات للمركز الرئيسي 🏢', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                          Text('من: «${branchStore.name}» (رصيده: ${Money.fmt(branchStore.balance, withSymbol: true)})',
                              style: const TextStyle(fontSize: 12, color: Color(0xFF4B5563))),
                        ],
                      ),
                    ),
                  ],
                ),
                const Divider(height: 24),
                DropdownButtonFormField<int>(
                  initialValue: targetHqId,
                  decoration: const InputDecoration(labelText: 'إلى المركز الرئيسي / الفرع المستلم'),
                  items: eligibleHqs
                      .map((s) => DropdownMenuItem<int>(
                            value: s.id,
                            child: Text('${s.name} (${s.type == "HQ" ? "المركز الرئيسي" : "فرع"}) — رصيده: ${Money.fmt(s.balance, withSymbol: true)}',
                                style: const TextStyle(fontSize: 13)),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setS(() => targetHqId = v);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: amountCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: 'مبلغ التوريد (ر.ي) *',
                    suffixIcon: TextButton(
                      onPressed: () {
                        amountCtrl.text = (branchStore.balance / 100).toStringAsFixed(0);
                      },
                      child: const Text('كامل المبيعات', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: const Color(0xFFF3F4F6), borderRadius: BorderRadius.circular(10)),
                  child: const Row(
                    children: [
                      Icon(Icons.info_outline, size: 16, color: Color(0xFF4B5563)),
                      SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'يتم قيد التوريد فوراً بموجب قيد مزدوج معتمد (مدين 2101 الفرع / دائن 2101 المركز) ويُحدّث رصيد الفرعين تلقائياً.',
                          style: TextStyle(fontSize: 11, color: Color(0xFF4B5563)),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: const Color(0xFF10B981), padding: const EdgeInsets.symmetric(vertical: 14)),
                  icon: const Icon(Icons.check_circle_outline),
                  label: const Text('تأكيد تنفيذ التوريد بنجاح 🚀', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                  onPressed: () async {
                    final val = Money.parse(amountCtrl.text);
                    if (val <= 0) {
                      toast(ctx, 'أدخل مبلغ التوريد بشكل صحيح', error: true);
                      return;
                    }
                    if (val > branchStore.balance) {
                      toast(ctx, 'المبلغ المطلوب توريده أكبر من رصيد الفرع', error: true);
                      return;
                    }
                    final res = await app.repo.transferBranchRevenueDirect(
                      branchStoreId: branchStore.id,
                      hqStoreId: targetHqId,
                      amount: val,
                    );
                    if (!ctx.mounted) return;
                    Navigator.pop(ctx);
                    toast(context, res.message, error: !res.ok);
                    if (res.ok) app.bump();
                  },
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
    final me = app.me!;

    return Scaffold(
      appBar: A2ZAppBar(title: 'محفظة النشاط التجاري'),
      body: RefreshIndicator(
        onRefresh: () async => app.bump(),
        child: FutureBuilder<List<dynamic>>(
          future: Future.wait([
            app.repo.myStores(me.id),
            app.repo.entries(actorId: me.id, limit: 40),
            app.repo.supplyRequests(),
          ]),
          builder: (context, snap) {
            if (!snap.hasData) return const LoadingView();
            final stores = snap.data![0] as List<Store>;
            final entries = snap.data![1] as List<JournalEntry>;
            final supplies = snap.data![2] as List<SupplyRequest>;

            // في حال عدم وجود أي متجر مسجل للمستخدم بعد
            if (stores.isEmpty) {
              return ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  const EmptyState(
                    icon: '🏪',
                    title: 'لا يوجد متجر تجاري مسجل',
                    sub: 'قم بتسجيل منشأتك التجارية أو تفعيل نشاطك للحصول على محفظة النشاط التجاري الموحدة',
                  ),
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: () {
                      app.setPortal('client');
                      toast(context, 'تم التبديل إلى المحفظة الشخصية 👤');
                    },
                    icon: const Icon(Icons.person_outline),
                    label: const Text('التبديل إلى المحفظة الشخصية متعددة الجيوب'),
                  ),
                ],
              );
            }

            // تحديد المتجر المختار للعرض
            final currentStore = stores.firstWhere(
              (s) => s.id == _selectedStoreId,
              orElse: () => stores.first,
            );

            final isBranch = currentStore.type == 'BRANCH' || currentStore.parentId != null;

            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // محدد الفروع إذا كان لدى التاجر أكثر من فرع / مركز
                if (stores.length > 1) ...[
                  Row(
                    children: [
                      const Icon(Icons.storefront, size: 16, color: Color(0xFF0D47A1)),
                      const SizedBox(width: 6),
                      const Text('اختر الفرع لعرض محفظته:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF1F2937))),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: stores.map((s) {
                        final isSel = s.id == currentStore.id;
                        return Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: ChoiceChip(
                            selected: isSel,
                            selectedColor: const Color(0xFF0D47A1),
                            backgroundColor: A2Z.surfaceOf(context),
                            side: BorderSide(color: A2Z.lineOf(context)),
                            label: Text(
                              '${s.name} ${s.type == "HQ" ? "(الرئيسي)" : "(فرع)"}',
                              style: TextStyle(
                                color: isSel ? Colors.white : A2Z.inkOf(context),
                                fontWeight: isSel ? FontWeight.w800 : FontWeight.normal,
                                fontSize: 12,
                              ),
                            ),
                            onSelected: (_) => setState(() => _selectedStoreId = s.id),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: 14),
                ],

                // ==================== بطاقة محفظة النشاط التجاري (جيب واحد موحد) ====================
                Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF0B192C), Color(0xFF1E3E62), Color(0xFF001F3F)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF0D47A1).withValues(alpha: 0.25),
                        blurRadius: 18,
                        offset: const Offset(0, 8),
                      ),
                    ],
                    border: Border.all(color: const Color(0xFFD4AF37).withValues(alpha: 0.35), width: 1.5),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // الصف العلوي: اسم المتجر + البادج + كود المتجر
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(currentStore.emoji.isNotEmpty ? currentStore.emoji : '🏪', style: const TextStyle(fontSize: 20)),
                              ),
                              const SizedBox(width: 10),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    currentStore.name,
                                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16),
                                  ),
                                  Text(
                                    isBranch ? 'فرع تجاري تابع' : 'المركز الرئيسي للنشاط',
                                    style: const TextStyle(color: Color(0xFF93C5FD), fontSize: 11, fontWeight: FontWeight.w600),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: const Color(0xFF10B981).withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.5)),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.verified, size: 13, color: Color(0xFF10B981)),
                                SizedBox(width: 4),
                                Text('نشاط موثق', style: TextStyle(color: Color(0xFF10B981), fontSize: 11, fontWeight: FontWeight.bold)),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),

                      // رصيد مبيعات النشاط التجاري الموحد (جيب واحد تجاري)
                      const Text(
                        'رصيد مبيعات النشاط التجاري (Commercial Balance)',
                        style: TextStyle(color: Color(0xFFE2E8F0), fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(
                            Money.fmt(currentStore.balance, withSymbol: false),
                            style: const TextStyle(
                              color: Color(0xFFFFD700),
                              fontWeight: FontWeight.w900,
                              fontSize: 32,
                              letterSpacing: 0.5,
                              fontFamily: 'A2Z',
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Text(
                            'ريال يمني (YER)',
                            style: TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(Icons.lock_clock, size: 13, color: Colors.white.withValues(alpha: 0.6)),
                          const SizedBox(width: 4),
                          Text(
                            'محفظة تجارية بجيب واحد موحد • مبيعات إلكترونية معتمدة',
                            style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 11),
                          ),
                        ],
                      ),
                      const Divider(height: 28, color: Colors.white24),

                      // أزرار العمليات التجارية الأساسية الأربعة
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          // 1. سحب وتسوية للبنك
                          _buildStoreActionBtn(
                            icon: Icons.account_balance,
                            label: 'تسوية للبنك',
                            color: const Color(0xFF60A5FA),
                            onTap: () => _showPayoutDialog(context, app, currentStore),
                          ),
                          // 2. توريد للمركز الرئيسي
                          _buildStoreActionBtn(
                            icon: Icons.sync_alt,
                            label: 'توريد للمركز',
                            color: const Color(0xFFFBBF24),
                            onTap: () => _showBranchSupplyDialog(context, app, currentStore, stores),
                          ),
                          // 3. سداد الموردين B2B
                          _buildStoreActionBtn(
                            icon: Icons.handshake,
                            label: 'سداد مورد B2B',
                            color: const Color(0xFF34D399),
                            onTap: () => _showB2BPaymentSheet(context, app),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // زر التحويل للمحفظة الشخصية متعددة الجيوب (بناءً على طلب العميل وزياد)
                Card(
                  elevation: 1,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: Colors.blue.shade100)),
                  child: ListTile(
                    leading: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(color: const Color(0xFFEBF5FF), borderRadius: BorderRadius.circular(12)),
                      child: const Icon(Icons.switch_account_rounded, color: Color(0xFF0D47A1)),
                    ),
                    title: const Text('التبديل إلى المحفظة الشخصية 👤', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5)),
                    subtitle: const Text('العودة إلى حسابك الشخصي والجيوب النقدية الأربعة (ريال، سعودي، دولار، ذهب)', style: TextStyle(fontSize: 11)),
                    trailing: const Icon(Icons.arrow_forward_ios, size: 14, color: Color(0xFF0D47A1)),
                    onTap: () {
                      app.setPortal('client');
                      toast(context, 'تم التبديل إلى محفظتك الشخصية 👤');
                    },
                  ),
                ),
                const SizedBox(height: 16),

                // سجل التوريدات السابقة بين الفروع
                if (supplies.isNotEmpty) ...[
                  const SectionHead(icon: '🏢', title: 'سجل توريد مبيعات الفروع للمركز', sub: 'حركات التوريد المنفذة وقيد التدقيق'),
                  ...supplies.take(5).map((sup) {
                    final isExec = sup.status == 'EXECUTED';
                    return Card(
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: isExec ? const Color(0xFFD1FAE5) : const Color(0xFFFEF3C7),
                          child: Icon(isExec ? Icons.check_circle : Icons.pending, color: isExec ? const Color(0xFF10B981) : const Color(0xFFD97706), size: 20),
                        ),
                        title: Text('توريد مبيعات: ${Money.fmt(sup.amount, withSymbol: true, cur: sup.currency)}',
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                        subtitle: Text(
                          'من فرع #${sup.branchStoreId} إلى مركز #${sup.hqStoreId} • ${sup.status == "EXECUTED" ? "تم التنفيذ واعتماد القيد" : "قيد المراجعة"}',
                          style: const TextStyle(fontSize: 11),
                        ),
                        trailing: Text(Dates.ago(sup.createdAt), style: const TextStyle(fontSize: 10, color: Colors.grey)),
                      ),
                    );
                  }),
                  const SizedBox(height: 16),
                ],

                // سجل الحركات المحاسبية للمتجر
                const SectionHead(icon: '📒', title: 'حركات النشاط التجاري والمبيعات', sub: 'إيداعات مبيعات المنصة، التسويات البنكية وسداد الموردين'),
                if (entries.isEmpty) const EmptyState(icon: '📒', title: 'لا حركات بعد', sub: 'عند إتمام أول طلب مبيعات يُودع صافي مبيعاتك هنا تلقائياً'),
                ...entries.map((e) => TxRow(
                      icon: '📘',
                      title: '${Ops.labels[e.opType] ?? e.opType} • ${e.code}',
                      sub: e.note,
                      amount: e.opType == Ops.purchase || e.opType == Ops.cashDeposit || e.opType == Ops.deposit ? e.amount : -e.amount,
                      trailing: Dates.ago(e.createdAt),
                    )),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildStoreActionBtn({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Column(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.12),
                shape: BoxShape.circle,
                border: Border.all(color: color.withValues(alpha: 0.4), width: 1.2),
              ),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(height: 6),
            Text(label, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// المزيد: الشجرة، الموظفين، التسجيل المرجعي، وطلبات السحب
// ============================================================
class _MerchantMore extends StatelessWidget {
  final int? activeStoreId;
  final ValueChanged<int?>? onSelectStore;
  const _MerchantMore({this.activeStoreId, this.onSelectStore});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final me = app.me!;
    return Scaffold(
      appBar: A2ZAppBar(title: 'المزيد والإعدادات'),
      body: FutureBuilder<List<dynamic>>(
        future: Future.wait([
          app.repo.myStores(me.id),
          app.repo.storeStaffWithPermissions(me.id),
          app.repo.consentsForMerchant(me.id),
        ]),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
            return const LoadingView(label: 'جارٍ تحميل الإعدادات…');
          }
          if (snap.hasError) {
            return ErrorRetryCard(label: 'تعذر تحميل البيانات', onRetry: () => context.read<AppState>().bump());
          }
          final stores = (snap.data?[0] as List<Store>?) ?? [];
          final staff = (snap.data?[1] as List<StaffMemberInfo>?) ?? [];
          final consents = (snap.data?[2] as List<RefundConsent>?) ?? [];
          final primaryStore = stores.isNotEmpty ? stores.first : null;

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // ============ v15.4.1: كارت التاجر — بتصميم إعدادات الوكيل الاحترافي ============
              PremiumCard(
                radius: 20,
                child: Row(
                  children: [
                    Container(
                      width: 54,
                      height: 54,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [A2Z.gradA, A2Z.gradC],
                          begin: Alignment.topRight,
                          end: Alignment.bottomLeft,
                        ),
                        borderRadius: BorderRadius.circular(17),
                        boxShadow: [
                          BoxShadow(color: A2Z.gradB.withValues(alpha: 0.30), blurRadius: 12, offset: const Offset(0, 4)),
                        ],
                      ),
                      alignment: Alignment.center,
                      child: Text(me.avatar, style: const TextStyle(fontSize: 26)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(me.name, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15.5, color: Theme.of(context).colorScheme.onSurface)),
                          const SizedBox(height: 3),
                          Text(
                            me.phone,
                            textDirection: TextDirection.ltr,
                            style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              PremiumStatusBadge(
                                label: 'تاجر معتمد',
                                color: A2Z.okOf(context),
                              ),
                              const SizedBox(width: 6),
                              PremiumStatusBadge(
                                label: me.isVerified ? 'موثق تجارياً' : 'غير موثق',
                                color: me.isVerified ? A2Z.okOf(context) : A2Z.warnOf(context),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // بطاقة التوثيق التجاري والترخيص الرسمي (Part 2 - Rule 2 & Rule 3)
              Card(
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(
                    color: (me.isVerified ? A2Z.okOf(context) : A2Z.warnOf(context)).withValues(alpha: 0.5),
                    width: 1.5,
                  ),
                ),
                color: me.isVerified ? A2Z.okSoftOf(context) : A2Z.warnSoftOf(context),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: (me.isVerified ? A2Z.okOf(context) : A2Z.warnOf(context)).withValues(alpha: 0.15),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              me.isVerified ? Icons.verified_user_rounded : Icons.pending_actions_rounded,
                              color: me.isVerified ? A2Z.okOf(context) : A2Z.warnOf(context),
                              size: 24,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        me.isVerified ? 'موثق تجارياً معتمد' : 'حساب تجاري غير موثق',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w900,
                                          fontSize: 14.5,
                                          color: me.isVerified ? A2Z.okOf(context) : A2Z.warnOf(context),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Icon(
                                      me.isVerified ? Icons.check_circle_rounded : Icons.warning_amber_rounded,
                                      size: 16,
                                      color: me.isVerified ? A2Z.okOf(context) : A2Z.warnOf(context),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  me.isVerified
                                      ? 'السجل التجاري والترخيص معتمد • فتح الفروع والعمليات البنكية متاح'
                                      : 'ارفع السجل التجاري والترخيص البلدي لفتح الفروع المتعددة وتوسيع السحب البنكي',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: A2Z.inkSoftOf(context),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: me.isVerified
                            ? OutlinedButton.icon(
                                onPressed: () => showCommercialVerificationSheet(context, app, me),
                                icon: Icon(Icons.description_outlined, size: 16, color: A2Z.okOf(context)),
                                label: Text('عرض وتحديث بيانات التوثيق التجاري', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: A2Z.okOf(context))),
                                style: OutlinedButton.styleFrom(
                                  side: BorderSide(color: A2Z.okOf(context).withValues(alpha: 0.5)),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                ),
                              )
                            : FilledButton.icon(
                                onPressed: () => showCommercialVerificationSheet(context, app, me),
                                icon: const Icon(Icons.assignment_turned_in_rounded, size: 16),
                                label: const Text('توثيق الحساب التجاري الآن', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                                style: FilledButton.styleFrom(
                                  backgroundColor: A2Z.warnOf(context),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                ),
                              ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // الشجرة التجارية والفروع (Part 2 - Rule 2, 4, 5)
              PremiumSectionHead(
                icon: Icons.storefront_rounded,
                title: 'فروعي ومراكزي',
                sub: 'إدارة شبكة الفروع التجارية والتسوق الذاتي',
                action: TextButton.icon(
                  onPressed: () {
                    if (!me.isVerified && stores.isNotEmpty) {
                      showBranchVerificationRequiredDialog(context, me);
                    } else {
                      showCreateHqDialog(context, app, me);
                    }
                  },
                  icon: const Icon(Icons.add_business, size: 16),
                  label: const Text('فرع جديد'),
                ),
              ),
              ...stores.map((s) {
                final storeCode = 'STR-${s.id.toString().padLeft(4, '0')}';
                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(
                      color: activeStoreId == s.id ? Theme.of(context).colorScheme.primary : Theme.of(context).colorScheme.outline,
                      width: activeStoreId == s.id ? 1.5 : 1,
                    ),
                  ),
                  child: ListTile(
                    leading: StoreMediaAvatar(category: s.category, name: s.name, size: 40, borderRadius: 10),
                    title: Row(
                      children: [
                        Expanded(
                          child: Text(s.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.30)),
                          ),
                          child: Text(
                            storeCode,
                            style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900, color: Theme.of(context).colorScheme.primary, fontFamily: 'monospace'),
                          ),
                        ),
                      ],
                    ),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${s.isBranch ? 'فرع تجاري' : 'المركز الرئيسي'} • ${s.city} • معرف: #${s.id}',
                            style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context)),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              InkWell(
                                onTap: () => showStoreQrModal(context, s),
                                borderRadius: BorderRadius.circular(8),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: A2Z.softBgOf(context),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: A2Z.lineOf(context)),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.qr_code_2_rounded, size: 14, color: Theme.of(context).colorScheme.primary),
                                      const SizedBox(width: 4),
                                      Text('كود المتجر وQR', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Theme.of(context).colorScheme.primary)),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    trailing: Switch(
                      value: s.isOpen == 1,
                      onChanged: (v) async {
                        await app.repo.setStoreOpen(me.id, s.id, v);
                        app.bump();
                      },
                    ),
                  ),
                );
              }),
              const SizedBox(height: 16),

              // فريقي وصلاحيات العمليات (Part 2 - Rule 7)
              PremiumSectionHead(
                icon: Icons.groups_rounded,
                title: 'فريقي وصلاحيات العمليات',
                sub: 'صلاحيات مستقلة لكل موظف: المبيعات، التحويل، السحب، التسوية',
                action: TextButton.icon(
                  onPressed: () => _addStaff(context, stores),
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('إضافة موظف'),
                ),
              ),
              if (staff.isEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text('لم يتم إضافة موظفين بعد. اضغط "إضافة موظف" لتعيين فريق العمل وتحديد صلاحياتهم المستقلة.', style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context))),
                  ),
                ),
              ...staff.map((s) => Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: Theme.of(context).colorScheme.outline)),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(color: A2Z.softBgOf(context), shape: BoxShape.circle),
                                alignment: Alignment.center,
                                child: Text(s.avatar, style: const TextStyle(fontSize: 20)),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(s.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5), maxLines: 1, overflow: TextOverflow.ellipsis),
                                    Text(
                                      '${Roles.labels[s.roleType] ?? s.roleType} • ${s.phone} • ${s.storeName.isNotEmpty ? s.storeName : "المركز الرئيسي"}',
                                      style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context)),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                              // قائمة إجراءات الموظف: إزالة الدور بتأكيد خطر
                              PopupMenuButton<String>(
                                tooltip: 'خيارات الموظف',
                                icon: Icon(Icons.more_vert_rounded, size: 20, color: A2Z.inkSoftOf(context)),
                                onSelected: (v) {
                                  if (v == 'remove') _removeStaffRole(context, app, s);
                                },
                                itemBuilder: (_) => const [
                                  PopupMenuItem(
                                    value: 'remove',
                                    child: Text('إزالة الدور', style: TextStyle(color: Color(0xFFC62828), fontWeight: FontWeight.w700)),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          const Divider(height: 1),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              _PermissionBadge(label: 'المبيعات والطلبات', active: s.canViewSales, icon: Icons.storefront),
                              _PermissionBadge(label: 'التحويل', active: s.canWalletTransfer, icon: Icons.swap_horiz),
                              _PermissionBadge(label: 'السحب البنكي', active: s.canWalletWithdraw, icon: Icons.account_balance),
                              _PermissionBadge(label: 'التسوية والإقفال', active: s.canSettlement, icon: Icons.balance),
                            ],
                          ),
                        ],
                      ),
                    ),
                  )),
              const SizedBox(height: 16),

              // ============ v15.4.1: التنقل السريع — مجموعة إعدادات احترافية theme-aware ============
              PremiumCard(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  children: [
                    PremiumListTile(
                      icon: Icons.handshake_outlined,
                      iconTint: Theme.of(context).colorScheme.primary,
                      title: 'الموردون والتوريدات وسحب الأرباح',
                      sub: 'سداد الموردين • توريدات الفروع للمركز • طلبات السحب البنكي',
                      trailing: const Icon(Icons.chevron_left_rounded, size: 22),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const MerchantSuppliersPayoutsView()),
                      ),
                    ),
                    Divider(height: 1, color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.5)),
                    PremiumListTile(
                      icon: Icons.local_shipping_rounded,
                      iconTint: Theme.of(context).colorScheme.primary,
                      title: 'التوريد من الفرع للمركز والمشتريات B2B',
                      sub: 'طلب التوريد • موافقة مدير الصندوق الحصرية • قيود الأمانة 2103',
                      trailing: const Icon(Icons.chevron_left_rounded, size: 22),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const MerchantSupplyProcurementView()),
                      ),
                    ),
                    Divider(height: 1, color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.5)),
                    PremiumListTile(
                      icon: Icons.analytics_rounded,
                      iconTint: A2Z.okOf(context),
                      title: 'التقارير الرقابية والتسويات اليومية',
                      sub: 'المعادلات الرقابية • مبيعات الفروع الرقمية والنقدية • تسوية المركز',
                      trailing: const Icon(Icons.chevron_left_rounded, size: 22),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const MerchantReportsSettlementsView()),
                      ),
                    ),
                    Divider(height: 1, color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.5)),
                    PremiumListTile(
                      icon: Icons.receipt_long_rounded,
                      iconTint: A2Z.warnOf(context),
                      title: 'وردية اليوم وجرد النقدية (Z-Report)',
                      sub: 'متابعة الكاشير • جرد الدرج والعهدة • تسليم المناوب وإغلاق الوردية',
                      trailing: const Icon(Icons.chevron_left_rounded, size: 22),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const MerchantShiftHandoverView()),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // طلبات سحب الأرباح والتسويات للبنك / المحفظة / الوكيل (Rule 6)
              if (primaryStore != null) ...[
                PremiumSectionHead(
                  icon: Icons.account_balance_rounded,
                  title: 'سحب الأرباح والتسويات',
                  sub: 'رصيد الفرع التشغيلي: ${Money.fmt(primaryStore.balance, withSymbol: true)} • تحويل لبنك/محفظة/وكيل',
                ),
                FutureBuilder<List<StorePayoutRequest>>(
                  future: app.repo.storePayoutRequests(storeId: primaryStore.id),
                  builder: (ctx, snapR) {
                    final reqs = snapR.data ?? [];
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ...reqs.map((r) => Card(
                              margin: const EdgeInsets.only(bottom: 8),
                              child: ListTile(
                                dense: true,
                                leading: Icon(
                                  r.payoutMethod == 'WALLET' ? Icons.phone_android : (r.payoutMethod == 'AGENT' ? Icons.local_atm : Icons.account_balance),
                                  color: A2Z.primary,
                                  size: 22,
                                ),
                                title: Text('طلب تسوية ${Money.fmt(r.amount, withSymbol: true)}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                                subtitle: Text('${r.bankName} • ${r.accountIban}', style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context))),
                                trailing: StatusChip(
                                  r.status == 'APPROVED' ? 'تم الصرف ✅' : (r.status == 'REJECTED' ? 'مرفوض ❌' : 'قيد التدقيق ⏳'),
                                  tone: r.status == 'APPROVED' ? 'ok' : (r.status == 'REJECTED' ? 'bad' : 'warn'),
                                  small: true,
                                ),
                              ),
                            )),
                        OutlinedButton.icon(
                          onPressed: () => _showRequestPayoutDialog(context, app, primaryStore),
                          icon: const Icon(Icons.send_to_mobile),
                          label: const Text('طلب تسوية وسحب أرباح الفرع 🏦', style: TextStyle(fontWeight: FontWeight.w800)),
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 16),
              ],

              // طلبات الاسترداد المعلقة
              const PremiumSectionHead(
                icon: Icons.undo_rounded,
                title: 'طلبات الاسترداد',
                sub: 'لا يُعاد مبلغ إلا بموافقة العميل',
              ),
              ...consents.map((rc) => Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      leading: const Icon(Icons.undo),
                      title: Text('${Money.fmt(rc.amount, withSymbol: true)} — ${rc.note}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                      trailing: StatusChip(
                        rc.status == 'PENDING' ? 'بانتظار العميل' : (rc.status == 'APPROVED' ? 'نُفذ' : 'رُفض'),
                        tone: rc.status == 'PENDING' ? 'warn' : (rc.status == 'APPROVED' ? 'ok' : 'bad'),
                        small: true,
                      ),
                    ),
                  )),
              const SizedBox(height: 16),

              // تبديل البوابة
              if (app.availablePortals.length > 1) ...[
                const PremiumSectionHead(
                  icon: Icons.swap_horiz_rounded,
                  title: 'تبديل البوابة',
                  sub: 'الانتقال إلى إحدى بواباتك الأخرى',
                ),
                PremiumCard(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    children: [
                      ...app.availablePortals.where((p) => p != 'merchant').map((p) {
                        final titles = {
                          'client': ('محفظتي الشخصية', Icons.account_balance_wallet_rounded, const Color(0xFF0284C7)),
                          'pos': ('نقطة البيع الكاشير', Icons.point_of_sale_rounded, A2Z.primary),
                          'driver': ('بوابة الكابتن', Icons.two_wheeler_rounded, const Color(0xFF6A1B9A)),
                          'admin': ('لوحة الإدارة العامة', Icons.admin_panel_settings_rounded, const Color(0xFF2E7D32)),
                        }[p];
                        return Column(
                          children: [
                            PremiumListTile(
                              icon: titles?.$2 ?? Icons.dashboard_rounded,
                              iconTint: titles?.$3 ?? A2Z.primary,
                              title: titles?.$1 ?? p,
                              sub: 'اضغط للانتقال الفوري',
                              trailing: const Icon(Icons.chevron_left_rounded, size: 22),
                              onTap: () => app.setPortal(p),
                            ),
                            Divider(height: 1, color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.5)),
                          ],
                        );
                      }),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
              ],

              const SizedBox(height: 12),
              // الخروج — نفس تصميم إعدادات الوكيل، مع تأكيد خطر قبل إنهاء الجلسة
              PremiumCard(
                padding: EdgeInsets.zero,
                child: PremiumListTile(
                  icon: Icons.logout_rounded,
                  iconTint: A2Z.destructiveOf(context),
                  title: 'تسجيل الخروج',
                  sub: 'أغلق جلستك بأمان من هذا الجهاز',
                  trailing: const Icon(Icons.chevron_left_rounded, size: 22),
                  danger: true,
                  onTap: () async {
                    final ok = await A2ZDialogs.confirm(
                      context,
                      title: 'تسجيل الخروج',
                      message: 'ستُغلق جلستك على هذا الجهاز ويمكنك الدخول مجدداً في أي وقت. لن يُفقد أي من بيانات نشاطك.',
                      confirmLabel: 'تسجيل الخروج',
                      cancelLabel: 'تراجع',
                      danger: true,
                      icon: Icons.logout_rounded,
                    );
                    if (!ok || !context.mounted) return;
                    await app.logout();
                  },
                ),
              ),
              const SizedBox(height: 20),
            ],
          );
        },
      ),
    );
  }

  // إزالة دور موظف: تأكيد خطر ثم حذف سجل الدور (merchant_roles) بمعرّف السجل نفسه
  Future<void> _removeStaffRole(BuildContext context, AppState app, StaffMemberInfo s) async {
    final ok = await A2ZDialogs.confirm(
      context,
      title: 'إزالة دور الموظف',
      message: 'سيُسحب دور «${Roles.labels[s.roleType] ?? s.roleType}» من ${s.name} في ${s.storeName.isNotEmpty ? s.storeName : "المركز الرئيسي"}. لن يتمكن بعدها من الدخول إلى بوابة العمل بهذا الدور.',
      confirmLabel: 'إزالة الدور',
      cancelLabel: 'تراجع',
      danger: true,
      icon: Icons.person_remove_rounded,
    );
    if (!ok || !context.mounted) return;
    try {
      final row = await app.repo.staffPermissions(userId: s.userId, storeId: s.storeId);
      final entryId = row?['id'] as int?;
      if (!context.mounted) return;
      if (entryId == null) {
        toast(context, 'لم يُعثر على تسجيل الدور — ربما أُزيل مسبقاً', error: true);
        app.bump();
        return;
      }
      await app.repo.removeStaffRole(entryId);
      if (!context.mounted) return;
      toast(context, 'أُزيل دور الموظف من ${s.storeName.isNotEmpty ? s.storeName : "المركز الرئيسي"} ✓');
      app.bump();
    } catch (_) {
      if (!context.mounted) return;
      toast(context, 'تعذر إزالة الدور — أعد المحاولة', error: true);
    }
  }

  void _showRequestPayoutDialog(BuildContext context, AppState app, Store store) async {
    final me = app.me!;
    if (me.id != store.ownerId) {
      final perms = await app.repo.staffPermissions(userId: me.id, storeId: store.id);
      final canWithdraw = perms != null && (perms['canWalletWithdraw'] as int? ?? 0) == 1;
      if (!canWithdraw) {
        if (!context.mounted) return;
        toast(context, 'عذراً، صلاحية السحب البنكي مقتصرة على مالك المنشأة أو المفوضين بالسحب ⚠️', error: true);
        return;
      }
    }

    // لا بيانات مستلم وهمية — حقول فارغة يملؤها التاجر ويُتحقق منها قبل الإرسال
    final bankCtrl = TextEditingController();
    final ibanCtrl = TextEditingController();
    final amtCtrl = TextEditingController();
    String payoutMethod = 'BANK';

    if (!context.mounted) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: Container(
            padding: const EdgeInsets.all(22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('طلب تسوية وسحب أرباح المتجر 💳', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17), textAlign: TextAlign.center),
                const SizedBox(height: 6),
                Text('الرصيد التشغيلي المتاح للفرع: ${Money.fmt(store.balance, withSymbol: true)}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: A2Z.royalBlue), textAlign: TextAlign.center),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: ChoiceChip(
                        label: const Text('حساب بنكي 🏦', style: TextStyle(fontSize: 11)),
                        selected: payoutMethod == 'BANK',
                        onSelected: (v) {
                          if (v) setDialogState(() => payoutMethod = 'BANK');
                        },
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: ChoiceChip(
                        label: const Text('محفظة إلكترونية 📱', style: TextStyle(fontSize: 11)),
                        selected: payoutMethod == 'WALLET',
                        onSelected: (v) {
                          if (v) setDialogState(() => payoutMethod = 'WALLET');
                        },
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: ChoiceChip(
                        label: const Text('وكيل صرافة 🏢', style: TextStyle(fontSize: 11)),
                        selected: payoutMethod == 'AGENT',
                        onSelected: (v) {
                          if (v) setDialogState(() => payoutMethod = 'AGENT');
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: bankCtrl,
                  decoration: InputDecoration(
                    labelText: payoutMethod == 'BANK'
                        ? 'اسم البنك المستلم'
                        : payoutMethod == 'WALLET'
                            ? 'اسم المحفظة الإلكترونية'
                            : 'اسم شبكة الصرافة / الوكيل',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: ibanCtrl,
                  decoration: InputDecoration(
                    labelText: payoutMethod == 'BANK'
                        ? 'رقم الحساب / الآيبان IBAN'
                        : payoutMethod == 'WALLET'
                            ? 'رقم هاتف المحفظة المستلمة'
                            : 'اسم المستلم الثلاثي ورقم الهوية',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: amtCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'المبلغ المطلوب سحبه (ر.ي)', prefixIcon: Icon(Icons.payments)),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () async {
                    final amt = Money.parse(amtCtrl.text);
                    if (amt <= 0) {
                      toast(ctx, 'يرجى إدخال مبلغ صحيح', error: true);
                      return;
                    }
                    // تحقق من بيانات المستلم: اسم الجهة + رقم حساب/هاتف/هوية كافٍ الطول
                    final bank = bankCtrl.text.trim();
                    final account = ibanCtrl.text.trim();
                    final minLen = payoutMethod == 'WALLET' ? 9 : 10;
                    if (bank.isEmpty || account.length < minLen) {
                      toast(ctx, payoutMethod == 'WALLET'
                          ? 'أدخل اسم المحفظة ورقم هاتف المحفظة المستلمة (9 أرقام على الأقل)'
                          : 'أدخل اسم الجهة المستلمة ورقم الحساب/الآيبان ($minLen أحرف على الأقل)', error: true);
                      return;
                    }
                    if (amt > store.balance) {
                      toast(ctx, 'المبلغ المطلوب (${Money.fmt(amt, withSymbol: true)}) يتجاوز رصيد الفرع المتاح (${Money.fmt(store.balance, withSymbol: true)})', error: true);
                      return;
                    }
                    final ok = await confirmMoney(
                      context,
                      title: 'تأكيد طلب السحب',
                      amountLine: 'سحب ${Money.fmt(amt, withSymbol: true)} عبر $bank',
                      confirmLabel: 'إرسال طلب السحب',
                    );
                    if (!ok || !ctx.mounted) return;
                    final r = await app.orders.requestStorePayout(
                      merchantId: app.me!.id,
                      storeId: store.id,
                      amountMinor: amt,
                      bankName: bank,
                      iban: account,
                      payoutMethod: payoutMethod,
                    );
                    if (!ctx.mounted) return;
                    Navigator.pop(ctx);
                    toast(context, r.message, error: !r.ok);
                    if (r.ok) app.bump();
                  },
                  child: const Text('إرسال طلب التسوية للإدارة المالية 🚀'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _addStaff(BuildContext context, List<Store> stores) {
    final name = TextEditingController();
    final phone = TextEditingController();
    final pass = TextEditingController();
    String roleType = 'CASHIER';
    int? selectedStoreId = stores.isNotEmpty ? stores.first.id : null;
    bool canViewSales = true;
    bool canWalletTransfer = false;
    bool canWalletWithdraw = false;
    bool canSettlement = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: Container(
            padding: const EdgeInsets.all(20),
            constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.88),
            child: ListView(
              children: [
                const Text('إضافة عضو فريق وتحديد الصلاحيات', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17), textAlign: TextAlign.center),
                const SizedBox(height: 4),
                Text('الصلاحيات المالية مستقلة تماماً عن المسمى الوظيفي الإداري', style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context)), textAlign: TextAlign.center),
                const SizedBox(height: 14),
                TextField(controller: name, decoration: const InputDecoration(labelText: 'اسم الموظف *')),
                const SizedBox(height: 10),
                TextField(controller: phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'رقم هاتفه للدخول *')),
                const SizedBox(height: 10),
                TextField(controller: pass, obscureText: true, decoration: const InputDecoration(labelText: 'كلمة مرور مؤقتة (≥ 6 خانات) *')),
                const SizedBox(height: 12),
                const Text('الدور الوظيفي:', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
                const SizedBox(height: 6),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'CASHIER', label: Text('كاشير')),
                    ButtonSegment(value: 'DRIVER', label: Text('سائق')),
                    ButtonSegment(value: 'SUPERVISOR', label: Text('مشرف')),
                  ],
                  selected: {roleType},
                  onSelectionChanged: (s) => setS(() => roleType = s.first),
                ),
                const SizedBox(height: 12),
                if (stores.length > 1) ...[
                  DropdownButtonFormField<int>(
                    initialValue: selectedStoreId,
                    decoration: const InputDecoration(labelText: 'الفرع المعين فيه *'),
                    items: stores
                        .map((s) => DropdownMenuItem(
                              value: s.id,
                              child: Text('${s.name} (${s.isBranch ? "فرع" : "المركز الرئيسي"})'),
                            ))
                        .toList(),
                    onChanged: (v) => setS(() => selectedStoreId = v),
                  ),
                  const SizedBox(height: 12),
                ],
                const Divider(height: 20),
                const Text('صلاحيات العمليات المستقلة (مربعات اختيار مستقلة):', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5, color: Color(0xFF0D47A1))),
                const SizedBox(height: 6),
                CheckboxListTile(
                  dense: true,
                  title: const Text('الاطلاع على المبيعات والطلبات 📊', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                  subtitle: Text('رؤية الفواتير وشاشة الطلبات وتحضيرها', style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context))),
                  value: canViewSales,
                  onChanged: (v) => setS(() => canViewSales = v ?? true),
                  controlAffinity: ListTileControlAffinity.leading,
                  contentPadding: EdgeInsets.zero,
                ),
                CheckboxListTile(
                  dense: true,
                  title: const Text('التحويل من محفظة المتجر ⇄', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                  subtitle: Text('إجراء حوالات نقدية من محفظة المتجر للموردين', style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context))),
                  value: canWalletTransfer,
                  onChanged: (v) => setS(() => canWalletTransfer = v ?? false),
                  controlAffinity: ListTileControlAffinity.leading,
                  contentPadding: EdgeInsets.zero,
                ),
                CheckboxListTile(
                  dense: true,
                  title: const Text('طلب السحب البنكي للأرباح 🏦', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                  subtitle: Text('سحب أرباح المتجر للحساب البنكي الخارجي', style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context))),
                  value: canWalletWithdraw,
                  onChanged: (v) => setS(() => canWalletWithdraw = v ?? false),
                  controlAffinity: ListTileControlAffinity.leading,
                  contentPadding: EdgeInsets.zero,
                ),
                CheckboxListTile(
                  dense: true,
                  title: const Text('التسوية اليومية وإغلاق الوردية ⚖️', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                  subtitle: Text('تأكيد جرد النقدية وتصفير درج الكاشير Z-Report', style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context))),
                  value: canSettlement,
                  onChanged: (v) => setS(() => canSettlement = v ?? false),
                  controlAffinity: ListTileControlAffinity.leading,
                  contentPadding: EdgeInsets.zero,
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () async {
                    final app = ctx.read<AppState>();
                    if (name.text.trim().length < 3 || phone.text.trim().length < 7 || pass.text.length < 6) {
                      toast(ctx, 'أكمل البيانات (كلمة المرور ≥ 6 خانات)', error: true);
                      return;
                    }
                    if (stores.isEmpty) {
                      toast(ctx, 'لا يوجد متجر مسجل', error: true);
                      return;
                    }
                    final targetStoreId = selectedStoreId ?? stores.first.id;
                    try {
                      await app.repo.createStaffAccount(
                        ownerId: app.me!.id,
                        storeId: targetStoreId,
                        name: name.text.trim(),
                        phone: phone.text.trim(),
                        password: pass.text,
                        roleType: roleType,
                        hashedPassword: hashPassword(pass.text),
                        canViewSales: canViewSales,
                        canWalletTransfer: canWalletTransfer,
                        canWalletWithdraw: canWalletWithdraw,
                        canSettlement: canSettlement,
                      );
                      if (!ctx.mounted) return;
                      Navigator.pop(ctx);
                      toast(context, 'أُنشئ حساب الموظف بنجاح وحُفظت صلاحياته 🎉');
                      app.bump();
                    } catch (e) {
                      // رسالة ودية بدل نص الاستثناء الخام
                      final raw = e.toString();
                      if (ctx.mounted) {
                        toast(
                          ctx,
                          raw.contains('مسجل') ? 'رقم الهاتف مسجل مسبقاً لحساب آخر — استخدم رقماً مختلفاً' : 'تعذر إنشاء حساب الموظف — تحقق من البيانات وأنك مالك هذا الفرع',
                          error: true,
                        );
                      }
                    }
                  },
                  child: const Text('تأكيد إنشاء الحساب وتعيين الصلاحيات 🚀'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PermissionBadge extends StatelessWidget {
  final String label;
  final bool active;
  final IconData icon;
  const _PermissionBadge({required this.label, required this.active, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: active ? const Color(0xFFE8F5E9) : const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: active ? const Color(0xFFA5D6A7) : const Color(0xFFE2E8F0)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: active ? const Color(0xFF2E7D32) : Colors.grey.shade400),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: active ? FontWeight.w800 : FontWeight.w500,
              color: active ? const Color(0xFF1B5E20) : Colors.grey.shade500,
            ),
          ),
        ],
      ),
    );
  }
}

