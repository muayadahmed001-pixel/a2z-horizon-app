// ============================================================
// A2Z HORIZON — بوابة التاجر: لوحة القيادة • الطلبات • القائمة • المحفظة • الشجرة
// (مطابقة حرفية 100% مع Next.js: merchant-portal.tsx, merchant-orders.tsx, merchant-menu.tsx)
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:convert' show base64Encode, base64Decode;
import 'package:provider/provider.dart';
import '../../core/constants.dart';
import '../../core/emvco_qr.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/engine.dart' show hashPassword;
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/image_pick_sheet.dart';
import '../common/media_helpers.dart';
import '../common/widgets.dart';
import '../common/geo_qr_views.dart';
import '../design/a2z_responsive.dart';
import '../common/sheets.dart';
import '../common/premium.dart';
import '../common/settings.dart';
import '../notifications_screen.dart';
import 'merchant_reports_settlements_view.dart';
import 'merchant_shift_handover_view.dart';
import 'merchant_suppliers_payouts_view.dart';
import 'merchant_supply_procurement_view.dart';
import 'merchant_sales_analytics_view.dart';
import 'merchant_staff_view.dart';
// شاشات التاجر الخادمية — تظهر فقط عند جلسة خادم متصلة (hasServerSession)
import 'server_products_view.dart';
import 'merchant_categories_view.dart';
import 'merchant_inventory_locations_view.dart';
import 'merchant_purchase_orders_view.dart';
import 'merchant_supplier_invoices_view.dart';
import 'merchant_branches_view.dart';
import 'merchant_supply_workspace_view.dart';
import 'merchant_refunds_view.dart';
import 'merchant_chat_discount_view.dart';
// v16.18: صندوق وارد دردشات الزبائن — ردود الفريق بصلاحيات المالك
import 'merchant_chat_inbox_view.dart';
// v16.17.1 نظام ١-٢-٣: ثلاث شاشات Scaffold مستقلة تماماً — لا شاشة مدمجة
// v16.32 — مسار طرق البيع الست المطابق للملف المرجعي المعتمد (١ إدخال، ٢ كميات، ٣ تسعير)
import 'method_step1_view.dart';
import 'method_step2_view.dart';
import 'method_step3_view.dart';
import 'step123_shared.dart' show k123Blue, k123Emerald, k123Amber;
import 'merchant_delivery_management_view.dart';
import 'merchant_coupons_management_view.dart';
import 'merchant_promotions_offers_view.dart';
// v16.20 — الإعلانات بالنقاط: محفظة النقاط + إعلان بنطاق ومدة
import 'merchant_ads_points_view.dart';
import 'merchant_modifiers_view.dart';
import 'merchant_pending_view.dart';

// المناطق اليمنية لتسجيل المتجر (تصميم مرجعي IMG-0041)
const List<String> kYemenRegions = [
  'صنعاء', 'عدن', 'تعز', 'الحديدة', 'حضرموت', 'إب', 'ذمار', 'حجة', 'صعدة', 'البيضاء',
  'المحويت', 'ريمة', 'الجوف', 'مأرب', 'عمران', 'لحج', 'أبين', 'شبوة', 'المهرة', 'سقطرى',
];

// ألوان ودلالات حالات الطلب (متكيفة مع الوضع الليلي)
({String label, Color color, Color soft}) orderStatusMetaOf(String status, BuildContext context) {
  switch (status) {
    case 'PENDING':
      return (label: 'بانتظار التأكيد', color: A2Z.warnOf(context), soft: A2Z.warnSoftOf(context));
    case 'CONFIRMED':
      return (label: 'مؤكد', color: A2Z.infoOf(context), soft: A2Z.infoSoftOf(context));
    case 'IN_DELIVERY':
      return (label: 'قيد التوصيل', color: A2Z.primaryOf(context), soft: A2Z.infoSoftOf(context));
    case 'DELIVERED':
      return (label: 'تم التسليم', color: A2Z.okOf(context), soft: A2Z.okSoftOf(context));
    case 'CANCELLED':
      return (label: 'ملغي', color: A2Z.destructiveOf(context), soft: A2Z.badSoftOf(context));
  }
  return (label: status, color: A2Z.brandTextOf(context), soft: A2Z.softBgOf(context));
}

/// v16.46.5 (QA r2-20): سجل «المركز الرئيسي» لسياق «كافة الفروع مجمّعة».
/// سياق المجمّع (activeStoreId == null) كان يعرض أول صف من جدول stores —
/// وقد يكون فرعاً بعيداً (معرفات الخادم الكبيرة تُدرج بعد المركز المحلي أو
/// تحل محله) فيظل المركز الرئيسي STR-XXXX غير قابل للوصول والإعدادات تُفتح
/// على صف الفرع الفارغ (الهاتف/الدوام بلا قيم). الحل: سياق المجمّع يُجسَّد
/// بسجل المركز نفسه (type=HQ) — وإن غاب سجل المركز نُرجع أول متجر تراجعاً
/// حتى لا تنهار الشاشات.
Store? hqStoreOf(List<Store> stores) {
  for (final s in stores) {
    if (!s.isBranch) return s;
  }
  return stores.isEmpty ? null : stores.first;
}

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
        onGoTab: (t) => setState(() => tab = t),
      ),
    ];
    return Scaffold(
      body: SafeArea(child: IndexedStack(index: tab, children: tabs)),
      // v15.4: شريط التنقل الفاخر الموحد — مؤشر منزلق متوهج + زجاجية واعية بالثيم
      // v16.46.5 (QA r2-21): شارة «الطلبات» كانت عدّاد الإشعارات غير المقروءة
      // (app.unread) فيقرؤها التاجر «طلب واحد» بينما القائمة (0) في كل الفروع
      // والفلاتر — مصدران مختلفان لنفس العدّاد الظاهر. الآن الشارة من نفس
      // استعلام القائمة (ordersForMerchantUser بنطاق الفرع النشط) ومَنْطِقها:
      // «بانتظار التأكيد» — فتطابق العدّاد الذي يعرضه الفلتر نفسه.
      bottomNavigationBar: A2ZMemoFuture<int>(
        reloadToken: activeStoreId,
        loader: () async {
          final orders = await app.repo.ordersForMerchantUser(app.me!.id);
          final scoped = activeStoreId != null
              ? orders.where((o) => o.storeId == activeStoreId).toList()
              : orders;
          return scoped.where((o) => o.status == OrderStatus.pending).length;
        },
        builder: (context, snap) {
          final pendingBadge = snap.data ?? 0;
          return PremiumNavBar(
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
                badge: pendingBadge,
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
                icon: Icons.settings_outlined,
                activeIcon: Icons.settings_rounded,
                label: 'الإعدادات',
              ),
            ],
          );
        },
      ),
    );
  }
}

// ============================================================
// شاشات ومودالات الفروع والتوثيق وهوية المتجر (الجزء 2)
// ============================================================

/// نسخ رابط المتجر وكوده إلى الحافظة فعلياً (بدل رسالة شكلية)
Future<void> _copyStoreLink(BuildContext context, Store store) async {
  final storeRef = store.remoteId ?? store.id.toString();
  final text = 'https://a2z.market/s/$storeRef\nكود المتجر: STR-$storeRef\n${store.name}';
  try {
    await Clipboard.setData(ClipboardData(text: text));
    if (!context.mounted) return;
    toast(context, 'تم نسخ الرابط وكود المتجر');
  } catch (_) {
    if (!context.mounted) return;
    toast(context, 'تعذر النسخ إلى الحافظة — الرابط: https://a2z.market/s/${store.remoteId ?? store.id}', error: true);
  }
}

void showStoreQrModal(BuildContext context, Store store) {
  showModalBottomSheet(
    context: context,
    barrierLabel: 'إغلاق',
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
            decoration: BoxDecoration(color: A2Z.lineOf(context), borderRadius: BorderRadius.circular(10)),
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
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 17, color: A2Z.inkOf(context)),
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
                boxShadow: A2Z.shadowCardOf(context),
                border: Border.all(color: A2Z.primaryOf(context).withValues(alpha: 0.2), width: 2),
              ),
              child: QrVisual(
                // v16.9: حمولة EMVCo MPM (نمط جيب وكاش ONE) — تعمل مع أي POS
                // مستقبلي وتحمل اسم المتجر ومدينته داخل الرمز نفسه
                text: EmvcoQr.buildMpm(
                  merchantName: store.name,
                  merchantCity: 'اليمن',
                  merchantAccount: 'STORE-${store.id}',
                ),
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
                        style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: A2Z.brandTextOf(context)),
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
                    Text('STR-${store.id.toString().padLeft(4, '0')}', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: A2Z.brandTextOf(context), fontFamily: 'monospace')),
                  ],
                ),
                Container(height: 24, width: 1, color: A2Z.lineOf(context)),
                Column(
                  children: [
                    Text('معرّف ID', style: TextStyle(fontSize: 10.5, color: A2Z.inkSoftOf(context))),
                    const SizedBox(height: 2),
                    Text('#${store.id}', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: A2Z.brandTextOf(context))),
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
      label: const Text('مشاركة رابط وكود المتجر ', style: TextStyle(fontWeight: FontWeight.w600)),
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

/// سطر معلومات (تسمية + قيمة) في نافذة بيانات المتجر
Widget _infoLine(BuildContext context, String label, String value) {
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 110,
          child: Text(label, style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context), fontWeight: FontWeight.w700)),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(value, style: TextStyle(fontSize: 13, color: A2Z.inkOf(context), fontWeight: FontWeight.w600), textDirection: TextDirection.rtl),
        ),
      ],
    ),
  );
}

/// نافذة بيانات المتجر/الفرع — بديل مختصر لمواقع متفرقة: الاسم، الكود، النوع، الحالة،
/// نطاق التوصيل والإحداثيات + إجراءين فعليين (رمز QR / نسخ الرابط)
void showStoreInfoDialog(BuildContext context, Store store) {
  showDialog(
    context: context,
    barrierLabel: 'إغلاق',
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Row(
        children: [
          Icon(Icons.storefront_rounded, color: A2Z.brandTextOf(context)),
          const SizedBox(width: 8),
          Expanded(
            child: Text('بيانات المتجر', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16, color: A2Z.inkOf(context))),
          ),
          StatusChip(store.isOpen == 1 ? 'مفتوح' : 'مغلق', tone: store.isOpen == 1 ? 'ok' : 'bad', small: true),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _infoLine(ctx, 'اسم المنشأة', store.name),
          _infoLine(ctx, 'كود المتجر', 'STR-${store.id.toString().padLeft(4, '0')}'),
          _infoLine(ctx, 'النوع', store.isBranch ? 'فرع تابع للمركز الرئيسي' : 'المركز الرئيسي'),
          _infoLine(ctx, 'المدينة / المنطقة', store.city),
          _infoLine(ctx, 'نطاق التوصيل', '${store.deliveryRadiusKm} كم من مركز الفرع'),
          if (store.lat != null && store.lng != null)
            _infoLine(ctx, 'الموقع المسجل', 'خط العرض ${store.lat!.toStringAsFixed(4)} • خط الطول ${store.lng!.toStringAsFixed(4)}'),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 12), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                  onPressed: () {
                    Navigator.pop(ctx);
                    showStoreQrModal(context, store);
                  },
                  icon: const Icon(Icons.qr_code_2_rounded, size: 18),
                  label: const Text('رمز QR', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: A2Z.primaryOf(context),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: () {
                    Navigator.pop(ctx);
                    _copyStoreLink(context, store);
                  },
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  label: const Text('نسخ الرابط', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5)),
                ),
              ),
            ],
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text('إغلاق', style: TextStyle(color: A2Z.inkSoftOf(context)))),
      ],
    ),
  );
}

void showBranchVerificationRequiredDialog(BuildContext context, User me) {
  showDialog(
    context: context,
    barrierLabel: 'إغلاق',
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Row(
        children: [
          Icon(Icons.verified_user_outlined, color: A2Z.warnOf(context), size: 28),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'توثيق النشاط التجاري مطلوب',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: A2Z.inkOf(context)),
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
     label: const Text('استكمال التوثيق التجاري الآن ', style: TextStyle(fontWeight: FontWeight.w600)),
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
    barrierLabel: 'إغلاق',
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
                  decoration: BoxDecoration(color: A2Z.lineOf(context), borderRadius: BorderRadius.circular(10)),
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
                      style: TextStyle(fontWeight: FontWeight.w600, fontSize: 17, color: A2Z.inkOf(context)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'توثيق المنشأة بالسجل التجاري الرسمي يتيح فتح فروع متعددة ومحافظ فرعية غير محدودة',
                style: TextStyle(fontSize: 11.5, color: A2Z.inkSoftOf(context), height: 1.4),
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
                              fontWeight: FontWeight.w600,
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
        child: const Text('اعتماد التوثيق التجاري وفتح الفروع ', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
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
    barrierLabel: 'إغلاق',
    isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: Container(
          padding: const EdgeInsets.all(22),
          constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.9),
          child: ListView(
            children: [
              Row(
                children: [
                  Icon(Icons.construction_rounded, size: 22, color: A2Z.primaryOf(context)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text('انضم بنشاطك — تسجيل مركز / فرع تاجر جديد', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text('المطاعم • الصيدليات • السوبرماركت • الموردون والخدمات', style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context))),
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
                          color: selectedKind == 'STORES' ? Theme.of(context).colorScheme.primaryContainer : A2Z.surfaceOf(context),
                          border: Border.all(color: selectedKind == 'STORES' ? A2Z.primaryOf(context) : A2Z.lineOf(context)),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          children: [
                            Icon(SectionHead.iconForEmoji('🏪'), size: 20, color: A2Z.primaryOf(context)),
                            SizedBox(height: 4),
                            Text('محلات ومتاجر', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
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
                          color: selectedKind == 'SUPPLIERS' ? Theme.of(context).colorScheme.primaryContainer : A2Z.surfaceOf(context),
                          border: Border.all(color: selectedKind == 'SUPPLIERS' ? A2Z.primaryOf(context) : A2Z.lineOf(context)),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          children: [
                            Icon(SectionHead.iconForEmoji('🔧'), size: 20, color: A2Z.primaryOf(context)),
                            SizedBox(height: 4),
                            Text('موردين وأعمال', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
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
                          color: selectedKind == 'LEGAL' ? Theme.of(context).colorScheme.primaryContainer : A2Z.surfaceOf(context),
                          border: Border.all(color: selectedKind == 'LEGAL' ? A2Z.primaryOf(context) : A2Z.lineOf(context)),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          children: [
                            Icon(SectionHead.iconForEmoji('⚖️'), size: 20, color: A2Z.primaryOf(context)),
                            SizedBox(height: 4),
                            Text('استشارات', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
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
                            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12, color: A2Z.inkOf(context)),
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
                  toast(context, enteredStreet.isEmpty ? 'أُنشئ الفرع «$branchName» تحت المركز الرئيسي' : 'أُنشئ الفرع «$branchName» — الشارع/الحي لم يُحفظ بعد، أبلغ الإدارة بالعنوان');
                  app.bump();
                },
        child: const Text('تأكيد فتح وتسجيل الفرع '),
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
  static const Color kStorePrimaryBlue = A2Z.gradC;
  static const Color kStoreSkyBlue = Color(0xFF60A5FA);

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
              app.repo.ordersForMerchantUser(me.id, limit: 100),
              // v16.17 نظام ١-٢-٣: عدادات المنتجات الحية (الكل/بدون كمية/بانتظار التسعير)
              app.repo.allMerchantProducts(me.id),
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
              // v16.17: منتجات كل متاجر التاجر — تُفلتر بعد تعريف المتجر النشط
              final allMyProducts = snap.data![3] as List<Product>;

              final primaryStore = hqStoreOf(stores);
              final activeStore = widget.activeStoreId != null
                  ? stores.firstWhere((s) => s.id == widget.activeStoreId, orElse: () => primaryStore!)
                  : primaryStore;

              // v16.17: منتجات المتجر النشط لعدادات قسم ١-٢-٣
              final storeProducts123 = activeStore == null
                  ? allMyProducts
                  : allMyProducts.where((p) => p.storeId == activeStore.id).toList();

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
                        // أيقونات اليسار: تبديل البوابة + الوضع الليلي (حقيقي)
                        Row(
                          children: [
                            const PortalSwitchPill(),
                            const SizedBox(width: 12),
                            // تبديل حقيقي محفوظ بدل الرسالة الشكلية — مع tooltip للقارئ
                            _buildAppBarCircleBtn(
                              icon: app.isNight ? Icons.wb_sunny_rounded : Icons.nightlight_round,
                              tooltip: app.isNight ? 'الوضع الفاتح' : 'الوضع الليلي',
                              onTap: app.toggleTheme,
                            ),
                          ],
                        ),

                        // الشعار A2Z — لون واعٍ بالثيم (كان أزرقاً داكناً يختفي في الوضع الليلي)
                        // v16.21 (إصلاح CI): Expanded+Center+FittedBox — الشعار يتقلص
                        // قليلاً عند ضيق العرض ويتوسط في المساحة المتبقية، والشكل
                        // على الشاشات الواسعة كما هو تماماً.
                        Expanded(
                          child: Center(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                'A2Z',
                                style: TextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.w600,
                                  color: A2Z.primaryOf(context),
                                  letterSpacing: 2.5,
                                ),
                              ),
                            ),
                          ),
                        ),

                        // أيقونات اليمين: الإعدادات والإشعارات فقط
                        // v16.24 (طلب العميل الصريح): حُذف زر الخروج السريع من
                        // الترويسة — لم يطلبه العميل؛ الخروج يبقى في مكانه الأصلي
                        // داخل صفحة الإعدادات كما في بقية البوابات.
                        Row(
                          children: [
                            _buildAppBarCircleBtn(
                              icon: Icons.settings_outlined,
                              tooltip: 'الإعدادات',
                              onTap: () => widget.onGoTab(4),
                            ),
                            const SizedBox(width: 12),
                            _buildAppBarCircleBtn(
                              icon: Icons.notifications_none_rounded,
                              tooltip: 'الإشعارات',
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
                              label: const Text('تسجيل منشأة جديدة', style: TextStyle(fontWeight: FontWeight.w600)),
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
                      gradient: const LinearGradient(
                        colors: [Color(0xFF0F1E36), Color(0xFF1E3A8A)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: A2ZShadow.card(context),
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
                                    const Icon(Icons.badge_outlined, color: kStoreSkyBlue, size: 16),
                                    const SizedBox(width: 6),
                                    Text(
                                      'كود المتجر: STR-${activeStore.id.toString().padLeft(4, '0')}',
                                      style: const TextStyle(color: Color(0xFFBBBBBB), fontSize: 12, fontWeight: FontWeight.bold),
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
          toast(context, next ? 'فُتح المتجر لاستقبال الطلبات ' : 'أُغلق المتجر مؤقتاً ');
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
                            // أيقونة QR المربعة البيضاء — مع tooltip ووصف للقارئ
                            Tooltip(
                              message: 'رمز QR للمتجر',
                              child: InkWell(
                                onTap: () => showStoreQrModal(context, activeStore),
                                borderRadius: BorderRadius.circular(10),
                                child: Container(
                                  width: 44,
                                  height: 44,
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: const Icon(Icons.qr_code_2_rounded, color: Colors.black, size: 24),
                                ),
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
                            fontWeight: FontWeight.w600,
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
                              // v16.18: صندوق وارد دردشات الزبائن — الرد من التاجر
                              // أو الفريق المخوّل (الاستفسارات تظل متاحة داخل الصندوق)
                              onTap: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => MerchantChatInboxView(
                                      storeId: activeStore.id,
                                      storeName: activeStore.name,
                                      onOpenInquiries: () => _showChatDialog(context, activeStore),
                                    ),
                                  ),
                                );
                              },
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
                            icon: Icons.campaign_rounded,
                            label: 'الإعلانات',
                            // v16.47.4 (بلاغ العميل ٠١/٠١ — الإعلانات لا تعمل):
                            // كان يفتح بلا متجر فتظهر «لا يوجد متجر محدد» دائماً.
                            // المتجر النشط نفسه المستخدم لزر المبيعات المجاور.
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => MerchantAdsPointsView(
                                  storeId: activeStore?.id,
                                  storeName: activeStore?.name ?? '',
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // ============ 3.5) نظام إدارة المنتجات ١ - ٢ - ٣ (v16.17) ============
                  // الملف المرجعي للعميل: ثلاث بطاقات منفصلة بعدادات حية
                  _build123Section(context, app, storeProducts123, activeStore),

                  // ============ 4) الشبكة البيضاء (3 أعمدة / 9 أزرار = 3×3) ============
                  // v16.29.1 (QA): أُزيل زر «الإعلانات» المكرر منها — الزر الذهبي أعلاه هو المسار الوحيد
                  Container(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                    child: LayoutBuilder(
                      builder: (context, constraints) => GridView.count(
                      crossAxisCount: A2ZResponsive.gridColumns(
                        constraints.maxWidth,
                        // v16.40 (بلاغ العميل): الشبكة البيضاء 3 أعمدة دائماً حتى على
                        // الهاتف — كانت عمودين فيضعف توزيع الأدوات التسع (3×3) بينما
                        // صف الأزرار الذهبية أعلاها ثلاثة.
                        compact: 3,
                        medium: 3,
                        expanded: 3,
                      ),
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      childAspectRatio: 0.96,
                      children: [
                        // ===== أدوات الفريق والتوصيل والخصومات أسفل بطاقات ١-٢-٣ =====
                        // (أقسام الإدخال والطعام والوجبات وفئات المنتجات والمنتجات
                        //  والكميات والتسعير حُذفت نهائياً — نظام ١-٢-٣ أعلاه هو الإدخال الوحيد)
                        _buildWhiteBtn(
                          icon: Icons.groups_rounded,
                          label: 'الفريق',
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => MerchantStaffView(initialStoreId: activeStore?.id),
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
                        // v16.20 — زر «الإعلانات» بالنقاط: زر ذهبي واحد أعلاه (بجوار الفروع/التقارير/المبيعات)
                        // — أُزيل النسخة البيضاء المكررة (QA)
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
                          label: 'إضافة منشأة جديدة',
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
                        boxShadow: A2Z.shadowCardOf(context),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'مبيعات اليوم — ${now.day}/${now.month}/${now.year}',
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: A2Z.inkSoftOf(context)),
                              ),
                              const SizedBox(height: 4),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.baseline,
                                textBaseline: TextBaseline.alphabetic,
                                children: [
                                  Text(
                                    Money.fmt(todayRevenue),
                                    style: TextStyle(color: A2Z.brandTextOf(context), fontWeight: FontWeight.w600, fontSize: 24),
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
                                child: Text(
                                  todaysOrders.isEmpty
                                      ? 'لا طلبات اليوم'
                                      : (todaysOrders.length == 1 ? 'طلب واحد اليوم' : (todaysOrders.length == 2 ? 'طلبان اليوم' : '+${todaysOrders.length} طلبات اليوم')),
                                  style: TextStyle(color: A2Z.okOf(context), fontWeight: FontWeight.w600, fontSize: 11),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(color: A2Z.softBgOf(context), borderRadius: BorderRadius.circular(12)),
                                child: Text(
                                  activeNowCount == 0 ? 'لا طلبات نشطة الآن' : (activeNowCount == 1 ? 'طلب واحد نشط الآن' : '$activeNowCount طلبات نشطة الآن'),
                                  style: TextStyle(color: A2Z.brandTextOf(context), fontWeight: FontWeight.w600, fontSize: 11),
                                ),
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
                        Row(
                          children: [
                            Icon(SectionHead.iconForEmoji('🧾'), size: 18, color: A2Z.primaryOf(context)),
                            SizedBox(width: 8),
                            Text('أحدث الطلبات', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                          ],
                        ),
                        Tooltip(
                          message: 'عرض كل طلبات المتجر',
                          child: TextButton(
                            // v16.29.1 (QA): ارتفاع لمس ≥44 مع tooltip
                            style: TextButton.styleFrom(minimumSize: const Size(64, 44), padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8)),
                            onPressed: () => widget.onGoTab(1),
                            child: const Text('عرض الكل ←'),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  if (latestOrders.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 20),
           child: EmptyState(icon: '', title: 'لا طلبات بعد', sub: 'عند وصول أول طلب لمتجرك سيظهر هنا فوراً'),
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
                                    // طلبات الخادم تُنَفَّذ عليه أولاً (ويب/جهاز آخر) وإلا المحرك المحلي
                                    final sr = await app.serverOrderAction(o.id, 'confirm');
                                    final r = sr ?? await app.orders.merchantConfirm(merchantUserId: me.id, orderId: o.id);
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

  // ---------- أزرار الشريط العلوي (tooltip + مساحة لمس 44dp) ----------
  Widget _buildAppBarCircleBtn({required IconData icon, required VoidCallback onTap, required String tooltip, int badgeCount = 0}) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Badge(
          isLabelVisible: badgeCount > 0,
          label: Text('$badgeCount'),
          child: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: A2Z.softBgOf(context),
              shape: BoxShape.circle,
              border: Border.all(color: A2Z.lineOf(context)),
            ),
            alignment: Alignment.center,
            child: Icon(icon, color: A2Z.brandTextOf(context), size: 20),
          ),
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
          boxShadow: A2ZShadow.card(context),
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
                fontWeight: FontWeight.w600,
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
          boxShadow: A2Z.shadowCardOf(context),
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
      barrierLabel: 'إغلاق',
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
      const Text('فروع ومراكز منشأتك ', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 17), textAlign: TextAlign.center),
            const SizedBox(height: 6),
            Text('اختر الفرع للتحكم بمنتجاته ومبيعاته ومحفظته التشغيلية', style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context)), textAlign: TextAlign.center),
            const Divider(height: 24),
            ListTile(
              leading: Icon(Icons.hub_rounded, color: A2Z.primaryOf(context)),
              title: const Text('كافة الفروع مجمّعة', style: TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text('المركز الرئيسي • ${stores.length} فروع ومراكز', style: const TextStyle(fontSize: 11.5)),
              trailing: widget.activeStoreId == null ? Icon(Icons.check_circle_rounded, color: A2Z.primaryOf(context)) : null,
              onTap: () {
                widget.onSelectStore(null);
                Navigator.pop(ctx);
              },
            ),
            const Divider(height: 12),
            ...stores.map((s) => ListTile(
                  leading: Icon(s.isBranch ? Icons.storefront_rounded : Icons.store_rounded, color: kStorePrimaryBlue),
                  title: Text(s.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text('${s.city} • ${s.isBranch ? "فرع" : "رئيسي"} • رصيد: ${Money.fmt(s.balance, withSymbol: true)}', style: const TextStyle(fontSize: 11.5)),
                  trailing: widget.activeStoreId == s.id ? Icon(Icons.check_circle_rounded, color: A2Z.primaryOf(context)) : null,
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
              label: const Text('إضافة فرع تجاري جديد'),
              style: FilledButton.styleFrom(backgroundColor: A2Z.primaryOf(context)),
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
    final app = context.read<AppState>();
    showDialog(
      context: context,
      barrierLabel: 'إغلاق',
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(Icons.location_on_rounded, color: A2Z.brandTextOf(context)),
            const SizedBox(width: 8),
            // merge(v16.53.1): تباعد main + وزن فرعنا 600 (تمريرة التصميم v16.46.2)
            Expanded(child: Text('موقع الفرع والخريطة ', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16, color: A2Z.inkOf(context)))),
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
              store.lat != null && store.lng != null
                  ? 'الإحداثيات الجغرافية المسجلة: ${store.lat!.toStringAsFixed(4)}° N, ${store.lng!.toStringAsFixed(4)}° E'
                  : 'الإحداثيات الجغرافية المسجلة: —° N, —° E',
              style: TextStyle(fontSize: 11, fontFamily: 'monospace', color: A2Z.inkSoftOf(context)),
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
                      'تحديد الموقع من الخريطة يُحفظ في حساب المتجر على الخادم ويُستخدم للتحقق من نطاق التوصيل',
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
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إغلاق')),
          FilledButton.icon(
            onPressed: store.remoteId == null
                ? null
                : () {
                    Navigator.pop(ctx);
                    showModalBottomSheet(
                      context: context,
                      isScrollControlled: true,
                      backgroundColor: Colors.transparent,
                      builder: (_) => A2ZMapPickerSheet(
                        initialLat: store.lat ?? kYemenDefaultLat,
                        initialLng: store.lng ?? kYemenDefaultLng,
                        onConfirm: (point) async {
                          final result = await app.updateRemoteStoreLocation(
                            store: store,
                            lat: point.lat,
                            lng: point.lng,
                          );
                          if (context.mounted) toast(context, result.message, error: !result.ok);
                        },
                      ),
                    );
                  },
            icon: const Icon(Icons.my_location_rounded),
            label: const Text('تحديث موقع GPS'),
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
    final publicStoreId = store.remoteId ?? store.id.toString();
    final link = 'https://a2z.market/s/$publicStoreId';
    showDialog(
      context: context,
      barrierLabel: 'إغلاق',
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(Icons.share_rounded, color: A2Z.brandTextOf(context)),
            const SizedBox(width: 8),
      Expanded(child: Text('مشاركة رابط المتجر ', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16, color: A2Z.inkOf(context)))),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('رابط متجرك المباشر للتسوق والطلبات — كود المتجر: STR-${(store.remoteId ?? store.id.toString())}', style: TextStyle(fontSize: 12, color: A2Z.inkSoftOf(context))),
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
      barrierLabel: 'إغلاق',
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
        Flexible(child: Text('محادثات واستفسارات الزبائن ', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 17, color: A2Z.inkOf(context)))),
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
      barrierLabel: 'إغلاق',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              Icon(Icons.star_rounded, color: A2Z.warnOf(context)),
              const SizedBox(width: 8),
       Expanded(child: Text('تقييم المتجر ورضا العملاء ', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16, color: A2Z.inkOf(context)))),
            ],
          ),
          // المتوسط والعدد يُحسبان من تقييمات طلبات المتجر الفعلية (clientRating)
          content: FutureBuilder<List<Order>>(
            future: app.repo.ordersForMerchantUser(app.me!.id),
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
         child: EmptyState(icon: '', title: 'لا تقييمات بعد', sub: 'تقييمات عملائك بعد تسليم طلباتهم ستظهر هنا بمتوسطها الحقيقي'),
                );
              }
              final avg = rated.fold<double>(0, (sum, o) => sum + o.clientRating!) / rated.length;
              final full = avg.floor();
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(avg.toStringAsFixed(1), style: TextStyle(fontSize: 38, fontWeight: FontWeight.w600, color: A2Z.brandTextOf(context))),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(5, (i) {
                      final icon = i < full ? Icons.star : (i < avg ? Icons.star_half : Icons.star_border_rounded);
                      return Icon(icon, color: A2Z.warnOf(context), size: 20);
                    }),
                  ),
                  const SizedBox(height: 6),
                  Text('استناداً إلى ${countAr(rated.length, one: 'تقييم واحد موثّق', two: 'تقييمين موثّقين', few: 'تقييمات موثّقة', many: 'تقييماً موثّقاً')} من المشترين', style: TextStyle(fontSize: 11.5, color: A2Z.inkSoftOf(context))),
                  const SizedBox(height: 12),
                  if (rated.length >= 10 && avg >= 4.0)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(color: A2Z.warnSoftOf(context), borderRadius: BorderRadius.circular(10)),
           child: Text(' شارة متجر موثوق وعالي الجودة في المنطقة', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: A2Z.warnOf(context))),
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
      barrierLabel: 'إغلاق',
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => A2ZSheetBody(
        scrollPaddingHorizontal: 22,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
      const Text('خيارات وإعدادات المتجر ', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 17), textAlign: TextAlign.center),
            const SizedBox(height: 16),
            ListTile(
              leading: Icon(Icons.qr_code_2_rounded, color: A2Z.primaryOf(context)),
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
     toast(context, next ? 'فُتح المتجر ' : 'أُغلق المتجر ');
                  app.bump();
                }
              },
            ),
            // v16.13 (طلب العميل 8/12): المزيد = تعديل الاسم + صورة الخلفية +
            // أوقات الدوام + رقم الهاتف — الزبون يرى المتاجر المفتوحة فقط حسب الدوام
            ListTile(
              leading: Icon(Icons.settings_rounded, color: A2Z.primaryOf(context)),
              title: const Text('إعدادات المتجر (الاسم، الهاتف، الدوام، الخلفية)', style: TextStyle(fontWeight: FontWeight.w700)),
              subtitle: const Text('اسم المتجر، رقم الهاتف، أوقات الفتح والإغلاق، صورة الخلفية', style: TextStyle(fontSize: 11)),
              onTap: () {
                Navigator.pop(ctx);
                if (store != null) _showStoreSettingsSheet(context, app, store);
              },
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // v16.13 إعدادات المتجر — الاسم + الهاتف + أوقات الدوام + صورة الخلفية
  // الدوام يتحكم بظهور المتجر للزبون في السوق: المغلق لا يظهر في البحث
  // ============================================================
  Future<void> _showStoreSettingsSheet(BuildContext context, AppState app, Store store) async {
    final nameCtrl = TextEditingController(text: store.name);
    final phoneCtrl = TextEditingController(text: store.phone);
    final fromCtrl = TextEditingController(text: store.hours.from);
    final toCtrl = TextEditingController(text: store.hours.to);
    bool alwaysOpen = store.hours.alwaysOpen;
    String backgroundImage = store.backgroundImage;
    bool bgBusy = false;
    bool saving = false;
    // v16.29.1 (QA): أخطاء صيغة وقت الدوام تظهر تحت الحقل ولا تُحفظ بصمت
    String? hoursFromErr;
    String? hoursToErr;

    await showModalBottomSheet(
      context: context,
      barrierLabel: 'إغلاق',
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => A2ZSheetBody(
          scrollPaddingHorizontal: 22,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('إعدادات المتجر ', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 17), textAlign: TextAlign.center),
              const SizedBox(height: 14),
              TextField(
                controller: nameCtrl,
                maxLength: 40,
                decoration: const InputDecoration(labelText: 'اسم المتجر', border: OutlineInputBorder(), isDense: true, counterText: '', prefixIcon: Icon(Icons.storefront_rounded)),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: phoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'رقم هاتف المتجر — يظهر للزبائن للاتصال والواتساب', border: OutlineInputBorder(), isDense: true, prefixIcon: Icon(Icons.phone_rounded)),
              ),
              const SizedBox(height: 12),
              Text('أوقات الدوام — خارج الدوام يختفي المتجر من بحث وسوق الزبائن', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: A2Z.inkSoftOf(context))),
              const SizedBox(height: 8),
              Row(
                children: [
                  // v16.46.5 (QA r2 — a11y): المفتاح يُعلن باسمه لا «مفتاح تشغيل» فحسب
                  Semantics(
                    label: 'دوام متواصل 24 ساعة',
                    toggled: alwaysOpen,
                    child: Switch(
                      value: alwaysOpen,
                      onChanged: (v) => setSheet(() => alwaysOpen = v),
                      activeThumbColor: A2Z.primaryOf(context),
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Expanded(child: Text('دوام متواصل 24 ساعة', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700))),
                ],
              ),
              if (!alwaysOpen)
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: fromCtrl,
                        keyboardType: TextInputType.datetime,
                        // v16.29.1 (QA): تسمية صريحة بصيغة HH:mm + خطأ تحت الحقل
                        decoration: InputDecoration(
                          labelText: 'وقت الفتح (HH:mm)',
                          hintText: '08:00',
                          errorText: hoursFromErr,
                          errorMaxLines: 2,
                          border: const OutlineInputBorder(),
                          isDense: true,
                          prefixIcon: const Icon(Icons.wb_sunny_outlined, size: 18),
                        ),
                        onChanged: (_) => setSheet(() => hoursFromErr = null),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: toCtrl,
                        keyboardType: TextInputType.datetime,
                        decoration: InputDecoration(
                          labelText: 'وقت الإغلاق (HH:mm)',
                          hintText: '22:00',
                          errorText: hoursToErr,
                          errorMaxLines: 2,
                          border: const OutlineInputBorder(),
                          isDense: true,
                          prefixIcon: const Icon(Icons.nightlight_round, size: 18),
                        ),
                        onChanged: (_) => setSheet(() => hoursToErr = null),
                      ),
                    ),
                  ],
                ),
              const SizedBox(height: 12),
              Text('صورة خلفية المتجر — تظهر في أعلى صفحة المتجر للزبون', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: A2Z.inkSoftOf(context))),
              const SizedBox(height: 8),
              Row(
                children: [
                  Container(
                    width: 92,
                    height: 56,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: A2Z.lineOf(context)),
                      color: A2Z.softBgOf(context),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: backgroundImage.isNotEmpty
                        ? Stack(
                            fit: StackFit.expand,
                            children: [
                              Image.memory(
                                base64Decode(backgroundImage.split(',').last),
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => const Center(child: Icon(Icons.broken_image_outlined, size: 20)),
                              ),
                              Positioned(
                                top: 2,
                                left: 2,
                                child: InkWell(
                                  onTap: () => setSheet(() => backgroundImage = ''),
                                  child: CircleAvatar(radius: 9, backgroundColor: A2Z.destructiveOf(context), child: Icon(Icons.close, size: 11, color: Theme.of(context).brightness == Brightness.dark ? Colors.black : Colors.white)),
                                ),
                              ),
                            ],
                          )
                        : Center(child: Icon(Icons.image_outlined, size: 22, color: A2Z.ink3Of(context))),
                  ),
                  const SizedBox(width: 10),
                  TextButton.icon(
                    // v16.29.1 (QA): ارتفاع لمس ≥44 (كان 32)
                    style: TextButton.styleFrom(minimumSize: const Size(0, 44), padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8)),
                    onPressed: bgBusy
                        ? null
                        : () async {
                            setSheet(() => bgBusy = true);
                            try {
                              // v16.16.1: ورقة اختيار المصدر — المعرض أو الكاميرا (طلب العميل)
                              final f = await A2ZImagePick.pick(context, maxWidth: 1200, imageQuality: 60);
                              if (f == null) {
                                setSheet(() => bgBusy = false);
                                return;
                              }
                              final bytes = await f.readAsBytes();
                              if (bytes.length > 300 * 1024) {
                                if (ctx.mounted) {
                                  setSheet(() => bgBusy = false);
                                  toast(ctx, 'حجم الصورة كبير — اختر صورة أخف', error: true);
                                }
                                return;
                              }
                              setSheet(() {
                                backgroundImage = 'data:image/jpeg;base64,${base64Encode(bytes)}';
                                bgBusy = false;
                              });
                            } catch (_) {
                              setSheet(() => bgBusy = false);
                            }
                          },
                    icon: bgBusy ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.upload_rounded, size: 17),
                    label: const Text('اختيار الخلفية', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                // v16.29.1 (QA): ارتفاع ≥44 صريح (كان 42)
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48), tapTargetSize: MaterialTapTargetSize.padded),
                icon: saving ? SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Theme.of(context).colorScheme.onPrimary)) : const Icon(Icons.save_rounded, size: 18),
                label: const Text('حفظ الإعدادات', style: TextStyle(fontWeight: FontWeight.w600)),
                onPressed: saving
                    ? null
                    : () async {
                        final name = nameCtrl.text.trim();
                        if (name.length < 2) {
                          toast(ctx, 'اسم المتجر قصير جداً', error: true);
                          return;
                        }
                        // v16.46.5 (QA r2-13): هاتف فارغ يُرفض قبل الحفظ — كان
                        // يُمرَّر فراغاً فيُخزن فوق هاتف المتجر الحالي (خطر
                        // «الحفظ فوق بيانات فارغة» الذي أبلغ عنه الاختبار البشري)
                        final phone = phoneCtrl.text.trim();
                        if (phone.isEmpty || RegExp(r'^[0-9]{4,15}$').hasMatch(phone) == false) {
                          toast(ctx, 'أدخل رقم هاتف المتجر (4-15 رقماً) — يظهر للزبائن للاتصال', error: true);
                          return;
                        }
                        String hours = '';
                        if (alwaysOpen) {
                          hours = const StoreHours(alwaysOpen: true).encode();
                        } else {
                          // v16.29.1 (QA/P1): صيغة الوقت HH:mm تُتحقق فعلياً — القيمة الخاطئة
                          // (مثل «8») كانت تُحفظ كنص دوام فارغ فيُلغى الدوام مع توست نجاح
                          final f = _tryNormalizeHour(fromCtrl.text.trim());
                          final t = _tryNormalizeHour(toCtrl.text.trim());
                          if (f == null || t == null) {
                            setSheet(() {
                              hoursFromErr = f == null ? 'صيغة خاطئة — مثال: 08:00' : null;
                              hoursToErr = t == null ? 'صيغة خاطئة — مثال: 22:00' : null;
                            });
                            toast(ctx, 'لم يُحفظ الدوام: أدخل وقتي الفتح والإغلاق بصيغة الساعة:الدقائق (HH:mm) مثل 08:00 و 22:00', error: true);
                            return;
                          }
                          hours = StoreHours(from: f, to: t).encode();
                        }
                        setSheet(() => saving = true);
                        final r = await app.repo.updateStoreProfile(
                          ownerId: app.me!.id,
                          storeId: store.id,
                          name: name,
                          phone: phone,
                          backgroundImage: backgroundImage,
                          hoursJson: hours,
                        );
                        if (!ctx.mounted) return;
                        Navigator.pop(ctx);
                        toast(context, r.message, error: !r.ok);
                        app.bump();
                      },
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  // ============================================================
  // v16.17 — قسم إدارة المنتجات (١ - ٢ - ٣): الملف المرجعي للعميل
  // ثلاث بطاقات منفصلة بألوان مستقلة وعدادات حية، كل واحدة تفتح خطوتها
  // مباشرة في شاشة النظام الثلاثي، مع نافذة «كيف يعمل؟» الشارحة.
  // ============================================================
  Widget _build123Section(BuildContext context, AppState app, List<Product> products, Store? store) {
    final total = products.length;
    final zeroQty = products.where((p) => p.tracksQuantity && p.stock <= 0).length;
    final unpriced = products.where((p) => p.price <= 0).length;

    Widget card({
      required int step,
      required Color color,
      required Color softBg,
      required IconData icon,
      required String label,
      required String counter,
      required bool counterAlert,
    }) {
      return Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              // v16.17.1: كل بطاقة تفتح شاشة Scaffold مستقلة بذاتها مباشرة —
              // لا شاشة مدمجة ولا TabBar ولا مرور عبر خطوة أخرى
              builder: (_) => step == 1
                  ? MethodStep1View(initialStoreId: store?.id)
                  : step == 2
                      ? MethodStep2View(initialStoreId: store?.id)
                      : MethodStep3View(initialStoreId: store?.id),
            ),
          ),
          child: Container(
            padding: const EdgeInsets.fromLTRB(10, 14, 10, 12),
            decoration: BoxDecoration(
              color: A2Z.surfaceOf(context),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: color.withValues(alpha: 0.25), width: 1.6),
              boxShadow: A2Z.shadowCardOf(context),
            ),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Column(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(color: softBg, borderRadius: BorderRadius.circular(14)),
                      child: Icon(icon, size: 24, color: color),
                    ),
                    const SizedBox(height: 8),
                    Text(label, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, height: 1.25, color: A2Z.inkOf(context))),
                    const SizedBox(height: 4),
                    Text(
                      counter,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: counterAlert ? A2Z.warnOf(context) : A2Z.ink3Of(context)),
                    ),
                  ],
                ),
                Positioned(
                  top: -8,
                  right: -4,
                  child: Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(color: color, shape: BoxShape.circle, boxShadow: A2ZShadow.card(context)),
                    alignment: Alignment.center,
                    child: Text(['١', '٢', '٣'][step - 1], style: TextStyle(color: color.computeLuminance() > 0.38 ? A2Z.ink : Colors.white, fontSize: 11, fontWeight: FontWeight.w600)),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('إدارة المنتجات (١ - ٢ - ٣)', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: A2Z.inkSoftOf(context))),
              // v16.29.1 (QA): مساحة لمس ≥44dp مع tooltip (كانت padding 6/3 ≈ 22dp)
              Tooltip(
                message: 'شرح نظام إدارة المنتجات ١ - ٢ - ٣',
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: _showHowItWorks123,
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.help_outline_rounded, size: 16, color: A2Z.primary),
                        SizedBox(width: 4),
                        Text('كيف يعمل؟', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: A2Z.primary)),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              card(
                step: 1,
                color: k123Blue,
                softBg: k123Blue.withValues(alpha: 0.08),
                icon: Icons.add_box_rounded,
                label: 'إدخال المنتج',
                counter: '$total منتج',
                counterAlert: false,
              ),
              const SizedBox(width: 10),
              card(
                step: 2,
                color: k123Emerald,
                softBg: k123Emerald.withValues(alpha: 0.08),
                icon: Icons.inventory_2_outlined,
                label: 'الكميات',
                counter: zeroQty > 0 ? '$zeroQty بدون كمية' : 'الكل محدث',
                counterAlert: zeroQty > 0,
              ),
              const SizedBox(width: 10),
              card(
                step: 3,
                color: k123Amber,
                softBg: k123Amber.withValues(alpha: 0.10),
                icon: Icons.sell_outlined,
                label: 'التسعير والبيع',
                counter: unpriced > 0 ? '$unpriced بانتظار السعر' : 'الكل مسعّر',
                counterAlert: unpriced > 0,
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// نافذة «كيف يعمل؟» — شرح النظام الثلاثي بألوانه كما في الملف المرجعي
  void _showHowItWorks123() {
    Widget block(String step, Color color, Color softBg, String title, String body) => Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: softBg, borderRadius: BorderRadius.circular(14)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('$step. $title', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: color)),
              const SizedBox(height: 4),
              Text(body, style: TextStyle(fontSize: 11, height: 1.6, color: A2Z.inkSoftOf(context))),
            ],
          ),
        );
    showDialog(
      context: context,
      barrierLabel: 'إغلاق',
      builder: (ctx) => AlertDialog(
        title: Text('نظام ١ - ٢ - ٣ البسيط', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: A2Z.primaryOf(context))),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            block('١', k123Blue, k123Blue.withValues(alpha: 0.06), 'إدخال المنتج:', 'اختر الرمز (وجبات، لحوم، ملابس، أحذية…) وأدخل الاسم والصورة واحفظ — المقاسات والألوان تُفعَّل تلقائياً لرموز الموضة.'),
            const SizedBox(height: 8),
            block('٢', k123Emerald, k123Emerald.withValues(alpha: 0.07), 'الكميات:', 'حدّد الكمية المتوفرة لكل منتج — تُحفظ مع كل تغيير.'),
            const SizedBox(height: 8),
            block('٣', k123Amber, k123Amber.withValues(alpha: 0.09), 'التسعير والبيع:', 'اختر وحدة البيع (كيلو، حبة، نفر…) وضع سعر التجزئة والجملة وجملة الجملة — عند الحفظ يظهر المنتج للزبائن في القائمة.'),
          ],
        ),
        actions: [
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: A2Z.primaryOf(context)),
            onPressed: () => Navigator.pop(ctx),
            child: const Text('فهمت، لنبدأ'),
          ),
        ],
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
    final meta = orderStatusMetaOf(order.status, context);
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
              child: Text(order.code, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 11.5, color: A2Z.primary)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      // v16.19 (تدقيق): شريحة الحالة + النص المجاور فاضا 32px
                      // في بلاطة الطلب — الشريحة تُلف والزمن يُقتطع عند ضيق المساحة
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(color: meta.soft, borderRadius: BorderRadius.circular(6)),
                          child: Text(meta.label, overflow: TextOverflow.ellipsis, style: TextStyle(color: meta.color, fontSize: 10, fontWeight: FontWeight.w600)),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Flexible(child: Text(elapsedText, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context)))),
                    ],
                  ),
                  const SizedBox(height: 3),
                  // v16.29.1 (QA): توحيد المبلغ مع بطاقة الطلب — grandTotal (شامل التوصيل) بتسمية صريحة
                  Text(
                    // merge(v16.53.1): عملة الطلب من main (عرض فقط) + وزن فرعنا 600
                    'الإجمالي شامل التوصيل: ${Money.fmt(order.grandTotal, withSymbol: true, cur: order.currency)}',
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
                  ),
                  Text('الدفع: ${order.isPrepaid ? "محفظة" : "نقدي"}', style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context))),
                ],
              ),
            ),
            if (order.status == OrderStatus.pending)
              Tooltip(
                message: 'تأكيد استلام الطلب وبدء تحضيره',
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: A2Z.primary,
                    // v16.29.1 (QA): ارتفاع ≥44 وتسمية بلا رموز
                    minimumSize: const Size(72, 44),
                    tapTargetSize: MaterialTapTargetSize.padded,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  onPressed: onQuickConfirm,
                  child: const Text('تأكيد', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
                ),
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
        DropdownButtonFormField<String?>(
          key: ValueKey('inquiries-filter-$_filter'),
          initialValue: _filter,
          isExpanded: true,
          borderRadius: BorderRadius.circular(14),
          decoration: InputDecoration(
            labelText: 'تصفية الاستفسارات',
            prefixIcon: const Icon(Icons.filter_list_rounded),
            filled: true,
            fillColor: A2Z.softBgOf(context),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          ),
          items: [
            DropdownMenuItem<String?>(
              value: null,
              child: Row(children: [
                const Icon(Icons.list_alt_rounded, size: 17),
                const SizedBox(width: 8),
                const Expanded(child: Text('الكل')),
              ]),
            ),
            DropdownMenuItem<String?>(
              value: 'OPEN',
              child: Row(children: [
                const Icon(Icons.schedule_rounded, size: 17),
                const SizedBox(width: 8),
                const Expanded(child: Text('بانتظار الرد')),
              ]),
            ),
            DropdownMenuItem<String?>(
              value: 'ANSWERED',
              child: Row(children: [
                const Icon(Icons.reply_rounded, size: 17),
                const SizedBox(width: 8),
                const Expanded(child: Text('تم الرد ')),
              ]),
            ),
          ],
          onChanged: (v) => setState(() => _filter = v),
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
        return const EmptyState(icon: '', title: 'لا توجد استفسارات حالياً', sub: 'أي سؤال من عميل في السوق سيظهر هنا للرد الفوري');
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
                                    Text(q.userName ?? 'عميل', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                                    Text('${q.userPhone ?? ''} • ${Dates.ago(q.createdAt)}', style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context))),
                                  ],
                                ),
                              ),
                              StatusChip(
                                answered ? 'تم الرد' : (q.status == 'CLOSED' ? 'مغلق' : 'بانتظار الرد'),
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
      barrierLabel: 'إغلاق',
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
              Text('الرد على استفسار ${q.userName ?? "العميل"}', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
              const SizedBox(height: 6),
              Text('سؤال العميل: «${q.message}»', style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context))),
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
        child: const Text('إرسال الرد للعميل '),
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
 SectionDef(id: 'مطاعم وأقسام', label: 'مطاعم وأقسام', icon: '', methodLabel: 'أقسام وطاولات', hint: 'أكواد طاولات وشاشات أقسام', activities: ['مطاعم', 'مطعم']),
  // سوبرماركت
  SectionDef(id: 'مواد غذائية', label: 'مواد غذائية', icon: '🛒', methodLabel: 'بالباركود', hint: 'رقم تسلسلي جاهز', activities: ['سوبرماركت', 'محطات وقود', 'خدمات وتجهيزات']),
  SectionDef(id: 'فواكه وخضار', label: 'فواكه وخضار', icon: '🍎', methodLabel: 'بالوزن', hint: 'تسعير بالكيلو غرام', activities: ['سوبرماركت']),
  SectionDef(id: 'مخبوزات', label: 'مخبوزات', icon: '🥖', methodLabel: 'بالوزن', hint: 'خبز طازج يومياً', activities: ['سوبرماركت', 'مطاعم', 'مطعم']),
  SectionDef(id: 'ألبان وأجبان', label: 'ألبان وأجبان', icon: '🥛', methodLabel: 'بالباركود', hint: 'مبردة ومعلبة', activities: ['سوبرماركت']),
  // صيدليات
 SectionDef(id: 'أدوية', label: 'أدوية', icon: '', methodLabel: 'بالباركود', hint: 'دواء برقم تسلسلي', activities: ['صيدليات', 'صيدلية']),
  SectionDef(id: 'عناية شخصية', label: 'عناية شخصية', icon: '🧴', methodLabel: 'بالباركود', hint: 'شامبو ومعجون وكريمات', activities: ['صيدليات', 'صيدلية', 'سوبرماركت']),
  SectionDef(id: 'مستلزمات طبية', label: 'مستلزمات طبية', icon: '🩹', methodLabel: 'بالباركود', hint: 'شاش وقطن وسرنجات', activities: ['صيدليات', 'صيدلية']),
  // عام
 SectionDef(id: 'عام', label: 'أخرى/عام', icon: '', methodLabel: 'حر', hint: 'أي طريقة إدخال'),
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

// نص مبلغ اختياري → وحدات صغرى (0 إذا كان فارغاً أو غير صالح بدل -1)
int _moneyOrZero(String input) {
  final v = Money.parse(input);
  return v < 0 ? 0 : v;
}

/// v16.29.1 (QA/P1): تحقق صارم من وقت الدوام بصيغة HH:mm (ساعة 00-23 ودقائق 00-59).
/// يقبل «8:00» ويرجّعه «08:00»؛ يرفض «8» أو «25:00» أو «08:60» ويرجع null.
String? _tryNormalizeHour(String input) {
  final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(input.trim());
  if (m == null) return null;
  final h = int.parse(m.group(1)!);
  final min = int.parse(m.group(2)!);
  if (h > 23 || min > 59) return null;
  return '${h.toString().padLeft(2, '0')}:${min.toString().padLeft(2, '0')}';
}

/// صيغة عربية سليمة للعدد مع الكلمة: 1 → one • 2 → two • 3-10 → "$n few" • غير ذلك → "$n many"
/// مثال: countAr(3, one: 'منتج واحد', two: 'منتجان', few: 'منتجات', many: 'منتجاً') = "3 منتجات"
String countAr(int n, {required String one, required String two, required String few, required String many}) {
  if (n == 1) return one;
  if (n == 2) return two;
  if (n >= 3 && n <= 10) return '$n $few';
  return '$n $many';
}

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
      barrierLabel: 'إغلاق',
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => Container(
        height: MediaQuery.of(ctx).size.height * 0.85,
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.print_rounded, size: 22, color: A2Z.primaryOf(context)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('ملصقات الباركود', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16, color: A2Z.inkOf(context))),
                ),
                IconButton(icon: const Icon(Icons.close), tooltip: 'إغلاق', onPressed: () => Navigator.pop(ctx)),
              ],
            ),
            Text(
              'معاينة ملصقات جاهزة للطباعة على طابعة ملصقات — أو انسخ الأكواد إلى الحافظة',
              style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context)),
            ),
            const Divider(height: 20),
            if (barcodeItems.isEmpty)
       const Expanded(child: EmptyState(icon: '', title: 'لا توجد منتجات بباركود', sub: 'اضغط «توليد تلقائي» في محرر المنتج لإنشاء باركود لكل صنف'))
            else
              Expanded(
                child: GridView.builder(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, childAspectRatio: 1.4, crossAxisSpacing: 10, mainAxisSpacing: 10),
                  itemCount: barcodeItems.length,
                  itemBuilder: (ctx, i) {
                    final item = barcodeItems[i];
                    // ملصق ورقي أبيض بنص أسود صريح (يبقى مقروءاً في الوضع الليلي أيضاً)
                    return Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        border: Border.all(color: Colors.grey.shade400),
                        borderRadius: BorderRadius.circular(10),
                        color: Colors.white,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(item.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 11, color: Colors.black), maxLines: 1, overflow: TextOverflow.ellipsis),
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
                          Text(item.barcode, style: const TextStyle(fontFamily: 'monospace', fontSize: 10, letterSpacing: 1.5, color: Colors.black87)),
                          Text(Money.fmt(item.price, withSymbol: true), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 10.5, color: A2Z.primary)),
                        ],
                      ),
                    );
                  },
                ),
              ),
            const SizedBox(height: 12),
            // لا يوجد اتصال بطابعة بعد — نُصرّح بذلك ونقدّم بديلاً فعلياً: نسخ الأكواد إلى الحافظة
            FilledButton.icon(
              onPressed: barcodeItems.isEmpty
                  ? null
                  : () async {
                      final text = barcodeItems.map((p) => '${p.name}\t${p.barcode}\t${Money.fmt(p.price)}').join('\n');
                      try {
                        await Clipboard.setData(ClipboardData(text: text));
                        if (!ctx.mounted) return;
                        Navigator.pop(ctx);
                        toast(context, 'نُسخت ${countAr(barcodeItems.length, one: 'كود واحد', two: 'كودان', few: 'أكواد', many: 'كوداً')} إلى الحافظة');
                      } catch (_) {
                        if (!ctx.mounted) return;
                        toast(ctx, 'تعذر النسخ إلى الحافظة على هذا الجهاز', error: true);
                      }
                    },
              icon: const Icon(Icons.copy_rounded),
              label: Text('نسخ ${countAr(barcodeItems.length, one: 'كود الباركود', two: 'كودي الباركود', few: 'أكواد الباركود', many: 'كود باركود')}'),
            ),
            const SizedBox(height: 8),
            Text(
              'الطباعة المباشرة من التطبيق غير متاحة بعد — لن يُرسل أي شيء إلى طابعة.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context)),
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
      // v16.18.4 (QA): أُزيل زر AppBar «إضافة صنف جديد» المكرر — يبقى FAB «منتج جديد» وحده (مسار واحد للإضافة)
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
      ]),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: A2Z.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('منتج جديد', style: TextStyle(fontWeight: FontWeight.w600)),
        onPressed: () async {
          final stores = await app.repo.myStores(app.me!.id);
          if (!context.mounted) return;
          if (stores.isEmpty) {
            toast(context, 'لا يوجد متجر مسجل لك حالياً', error: true);
            return;
          }
          // v16.46.5 (QA r2-20): منتج جديد في سياق المجمّع يُسجَّل على المركز
          // الرئيسي (سجل HQ) لا على أول فرع في الجدول
          final hq = hqStoreOf(stores)!;
          _editProduct(context, null, stores, hq.category, initialStoreId: hq.id);
        },
      ),
      body: RefreshIndicator(
        onRefresh: () async => app.bump(),
        child: FutureBuilder<List<dynamic>>(
          future: Future.wait([
            app.repo.myStores(app.me!.id),
            app.repo.allMerchantProducts(app.me!.id),
            // خدمة الأقسام: أقسام المتجر النشط من القاعدة (ترتيب التاجر المحفوظ)
            widget.activeStoreId != null ? app.repo.sectionsOfStore(widget.activeStoreId!) : Future.value(<StoreSection>[]),
          ]),
          builder: (context, snap) {
            if (snap.connectionState == ConnectionState.waiting && !snap.hasData) return const LoadingView(label: 'جارٍ تحميل القائمة…');
            if (snap.hasError) {
              return ErrorRetryCard(label: 'تعذر تحميل البيانات', onRetry: () => context.read<AppState>().bump());
            }
            final stores = snap.data![0] as List<Store>;
            final allProducts = snap.data![1] as List<Product>;
            final dbSections = (snap.data!.length > 2 ? snap.data![2] as List<StoreSection> : <StoreSection>[]).where((s) => s.isActive).toList();
            final scopedProducts = widget.activeStoreId != null
                ? allProducts.where((p) => p.storeId == widget.activeStoreId).toList()
                : allProducts;
            final primaryStore = hqStoreOf(stores);
            final activeStore = widget.activeStoreId != null
                ? stores.firstWhere((s) => s.id == widget.activeStoreId, orElse: () => primaryStore!)
                : primaryStore;
            final storeCategory = activeStore?.category ?? (stores.isNotEmpty ? hqStoreOf(stores)!.category : '');
            final availableSections = sectionsFor(storeCategory);
            // خدمة الأقسام: اختيار قسم حقيقي من القاعدة يُصفّي المنتجات بـ sectionId
            final selectedDbSection = _selectedCategory.startsWith('sec-') ? int.tryParse(_selectedCategory.substring(4)) : null;

            final filtered = scopedProducts.where((p) {
              final matchCat = _selectedCategory == 'all' ||
                  (selectedDbSection != null ? p.sectionId == selectedDbSection : p.category == _selectedCategory);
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
                  // دورة 21 (مواصفة التوحيد #2): منتقي الفروع — من صف شرائح قابل للقص إلى قائمة منسدلة
                  DropdownButtonFormField<int?>(
                    key: ValueKey('menu-branch-${widget.activeStoreId}'),
                    initialValue: widget.activeStoreId,
                    isExpanded: true,
                    borderRadius: BorderRadius.circular(14),
                    decoration: InputDecoration(
                      labelText: 'فرع المتجر',
                      prefixIcon: const Icon(Icons.storefront_rounded),
                      filled: true,
                      fillColor: A2Z.softBgOf(context),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    items: [
                      DropdownMenuItem<int?>(
                        value: null,
                        child: Text(
                          scopedProducts.isEmpty
                              ? 'كافة الفروع (لا منتجات)'
                              : (scopedProducts.length == 1
                                  ? 'كافة الفروع (منتج واحد)'
                                  : (scopedProducts.length == 2
                                      ? 'كافة الفروع (منتجان)'
                                      : 'كافة الفروع (${scopedProducts.length} منتجات)')),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      ...stores.map((s) => DropdownMenuItem<int?>(
                        value: s.id,
                        child: Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                      )),
                    ],
                    onChanged: (v) => widget.onSelectStore!(v),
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
                  // 3. منتقي أقسام النشاط التجاري — أقسام المتجر الحقيقية أولاً ثم فئات النشاط
                  DropdownButtonFormField<String>(
                    key: ValueKey('menu-section-filter-$_selectedCategory'),
                    initialValue: _selectedCategory,
                    isExpanded: true,
                    borderRadius: BorderRadius.circular(14),
                    decoration: InputDecoration(
                      labelText: 'تصفية حسب القسم',
                      prefixIcon: const Icon(Icons.category_outlined),
                      filled: true,
                      fillColor: A2Z.softBgOf(context),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    items: [
                      DropdownMenuItem(
                        value: 'all',
                        child: Row(children: [
                          const Icon(Icons.label_rounded, size: 17),
                          const SizedBox(width: 8),
                          const Expanded(child: Text('الكل ')),
                        ]),
                      ),
                      for (final sec in dbSections)
                        DropdownMenuItem(
                          value: 'sec-${sec.id}',
                          child: Row(children: [
                            const Icon(Icons.label_rounded, size: 17),
                            const SizedBox(width: 8),
                            Expanded(child: Text(sec.name, maxLines: 1, overflow: TextOverflow.ellipsis)),
                          ]),
                        ),
                      for (final sec in availableSections)
                        DropdownMenuItem(
                          value: sec.id,
                          child: Row(children: [
                            const Icon(Icons.label_rounded, size: 17),
                            const SizedBox(width: 8),
                            Expanded(child: Text('${sec.label} (${sec.methodLabel})', maxLines: 1, overflow: TextOverflow.ellipsis)),
                          ]),
                        ),
                    ],
                    onChanged: (v) {
                      if (v == null) return;
                      setState(() => _selectedCategory = v);
                    },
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
                        color: A2Z.warnSoftOf(context),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: A2Z.warnOf(context).withValues(alpha: 0.5)),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.warning_amber_rounded, color: A2Z.warnOf(context), size: 24),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'تنبيه: ${countAr(lowStockCount, one: 'منتج واحد', two: 'منتجان', few: 'منتجات', many: 'منتجاً')} قارب على النفاد أو وصل لحد إعادة التوريد',
                              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: A2Z.warnOf(context)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (filtered.isEmpty)
          const EmptyState(icon: '', title: 'لا توجد منتجات مطابقة', sub: 'جرب تغيير كلمة البحث أو الفئة')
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
          const EmptyState(icon: '', title: 'لا توجد أصناف هنا', sub: 'أضف أول صنف في هذا القسم عبر زر (+) أدناه')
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
                                      ProductMediaImage(category: p.category, name: p.name, size: 52, borderRadius: 12, dataImage: (p.displayImage.startsWith('data:') || p.displayImage.startsWith('http')) ? p.displayImage : null),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                                                ),
                                                if (p.isLowStock)
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                    decoration: BoxDecoration(color: A2Z.warnSoftOf(context), borderRadius: BorderRadius.circular(6)),
                                                    child: Text('قرب النفاد', style: TextStyle(color: A2Z.warnOf(context), fontSize: 10, fontWeight: FontWeight.w600)),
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
                                      // مفتاح التوفر — وصف واضح للقارئ (كان مفتاحاً بلا اسم)
                                      Tooltip(
                                        message: p.active == 1 ? 'متاح للبيع — اضغط لإخفائه عن المتسوقين' : 'مخفي عن المتسوقين — اضغط لإتاحته',
                                        child: Switch(
                                          value: p.active == 1,
                                          activeThumbColor: A2Z.okOf(context),
                                          onChanged: (_) async {
                                            await app.repo.toggleProduct(app.me!.id, p.id);
                                            if (!context.mounted) return;
                      toast(context, p.active == 1 ? 'أُخفي «${p.name}» عن المتسوقين' : 'أُتيح «${p.name}» للبيع ');
                                            app.bump();
                                          },
                                        ),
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
                                        decoration: BoxDecoration(color: Theme.of(context).colorScheme.primaryContainer, borderRadius: BorderRadius.circular(8)),
                                        child: Text(
                                          'تجزئة: ${Money.fmt(p.price, withSymbol: true)}',
                                          style: TextStyle(fontWeight: FontWeight.w600, color: Theme.of(context).colorScheme.onPrimaryContainer, fontSize: 11.5),
                                        ),
                                      ),
                                      if (p.hasWholesale)
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                          decoration: BoxDecoration(color: A2Z.okSoftOf(context), borderRadius: BorderRadius.circular(8)),
                                          child: Text(
                                            'جملة: ${Money.fmt(p.wholesalePrice, withSymbol: true)} (من ${p.wholesaleMinQty} ${p.unit})',
                                            style: TextStyle(fontWeight: FontWeight.w600, color: A2Z.okOf(context), fontSize: 11),
                                          ),
                                        ),
                                      if (p.hasBulk)
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                          decoration: BoxDecoration(color: Theme.of(context).colorScheme.tertiaryContainer, borderRadius: BorderRadius.circular(8)),
                                          child: Text(
                                            'جملة الجملة: ${Money.fmt(p.bulkPrice, withSymbol: true)} (من ${p.bulkMinQty} ${p.unit})',
                                            style: TextStyle(fontWeight: FontWeight.w600, color: Theme.of(context).colorScheme.onTertiaryContainer, fontSize: 11),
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
                                              style: TextStyle(fontSize: 10.5, color: A2Z.inkSoftOf(context), fontWeight: FontWeight.w600),
                                            ),
                                          ),
                                        if (p.needsReorder)
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                            decoration: BoxDecoration(color: A2Z.badSoftOf(context), borderRadius: BorderRadius.circular(6)),
                      child: Text('طلب توريد (وصل للحد ${p.reorderLevel})', style: TextStyle(color: A2Z.destructiveOf(context), fontSize: 9.5, fontWeight: FontWeight.w600)),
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
                  backgroundColor: A2Z.primaryOf(context),
                  foregroundColor: Theme.of(context).colorScheme.onPrimary,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                icon: const Icon(Icons.local_offer_outlined, size: 18),
        label: const Text('إضافة عرض ترويجي ', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5)),
                onPressed: () => _showCreateOfferDialog(context, app, storeId, scopedProducts),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: A2Z.okOf(context),
                  side: BorderSide(color: A2Z.okOf(context).withValues(alpha: 0.5), width: 1.5),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  backgroundColor: A2Z.okSoftOf(context),
                ),
                icon: const Icon(Icons.confirmation_number_outlined, size: 18),
        label: const Text('إنشاء قسيمة تخفيض ', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5)),
                onPressed: () => _showCreateCouponDialog(context, app, storeId),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),

        // 1. قسم العروض الترويجية الحية — عنوان واعٍ بالثيم (كان كحلياً ثابتاً يختفي ليلاً)
        Row(
          children: [
            Icon(Icons.local_offer, color: A2Z.brandTextOf(context), size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'العروض الترويجية الحية للمتجر (تظهر للمتسوقين بالسوق)',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: A2Z.inkOf(context)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        FutureBuilder<List<MerchantOffer>>(
          future: app.repo.merchantOffers(storeId),
          builder: (context, snap) {
            if (snap.connectionState == ConnectionState.waiting && !snap.hasData) return const LoadingView();
            if (snap.hasError) {
              return ErrorRetryCard(label: 'تعذر تحميل العروض', onRetry: () => context.read<AppState>().bump());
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
                    Text('لا توجد عروض ترويجية نشطة حالياً لهذا المتجر', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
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
                        color: Theme.of(context).colorScheme.primaryContainer,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(Icons.campaign, color: Theme.of(context).colorScheme.onPrimaryContainer, size: 22),
                    ),
                    title: Row(
                      children: [
                        Expanded(
                          child: Text(off.title, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5, color: A2Z.inkOf(context))),
                        ),
                        if (off.badgeText.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: A2Z.badSoftOf(context),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(off.badgeText, style: TextStyle(color: A2Z.destructiveOf(context), fontSize: 10, fontWeight: FontWeight.w600)),
                          ),
                      ],
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (off.desc.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(off.desc, style: TextStyle(fontSize: 11.5, color: A2Z.inkSoftOf(context))),
                        ],
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 8,
                          children: [
                            if (prod != null)
                              Text('المنتج: ${prod.name}', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: A2Z.brandTextOf(context))),
                            if (off.discountPercent > 0)
                              Text('خصم: ${off.discountPercent}%', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: A2Z.okOf(context))),
                            if (off.offerPrice != null && off.offerPrice! > 0)
                              Text('سعر العرض: ${Money.fmt(off.offerPrice!, withSymbol: true)}', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: A2Z.brandTextOf(context))),
                          ],
                        ),
                      ],
                    ),
                    trailing: IconButton(
                      icon: Icon(Icons.delete_outline, color: A2Z.destructiveOf(context), size: 20),
                      tooltip: 'حذف العرض',
                      onPressed: () async {
                        final ok = await A2ZDialogs.confirm(
                          context,
                          title: 'حذف العرض',
                          message: 'هل أنت متأكد من حذف العرض «${off.title}»؟ سيختفي فوراً من السوق ولن يستطيع العملاء الاستفادة منه.',
                          confirmLabel: 'حذف العرض',
                          cancelLabel: 'تراجع',
                          danger: true,
                          icon: Icons.delete_outline,
                        );
                        if (ok) {
                          await app.repo.deleteMerchantOffer(off.id);
                          if (!context.mounted) return;
                          toast(context, 'حُذف العرض');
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

        // 2. قسم قسائم وكوبونات المتجر — عنوان واعٍ بالثيم
        Row(
          children: [
            Icon(Icons.confirmation_number, color: A2Z.okOf(context), size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'قسائم وتخفيضات المتجر (كوبونات الشراء)',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: A2Z.inkOf(context)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        FutureBuilder<List<Coupon>>(
          future: app.repo.storeCoupons(storeId),
          builder: (context, snap) {
            if (snap.connectionState == ConnectionState.waiting && !snap.hasData) return const LoadingView();
            if (snap.hasError) {
              return ErrorRetryCard(label: 'تعذر تحميل القسائم', onRetry: () => context.read<AppState>().bump());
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
                    Text('لا توجد كوبونات تخفيض مخصصة لهذا المتجر', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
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
                        color: A2Z.okSoftOf(context),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(Icons.qr_code, color: A2Z.okOf(context), size: 22),
                    ),
                    title: Row(
                      children: [
                        Flexible(
                          child: Text(c.code, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14, fontFamily: 'monospace', color: A2Z.okOf(context)), maxLines: 1, overflow: TextOverflow.ellipsis),
                        ),
                        const SizedBox(width: 8),
                        if (c.title.isNotEmpty)
                          Expanded(
                            child: Text('(${c.title})', style: TextStyle(fontSize: 11.5, color: A2Z.inkSoftOf(context)), overflow: TextOverflow.ellipsis),
                          ),
                      ],
                    ),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Row(
                        children: [
                          Flexible(
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(color: A2Z.okSoftOf(context), borderRadius: BorderRadius.circular(6)),
                              child: Text(
                                c.discountPercent > 0 ? 'خصم ${c.discountPercent}%' : 'خصم ${Money.fmt(c.discountAmount, withSymbol: true)}',
                                style: TextStyle(color: A2Z.okOf(context), fontSize: 10.5, fontWeight: FontWeight.w600),
                              ),
                            ),
                          ),
                          if (c.minOrder > 0) ...[
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text('الحد الأدنى: ${Money.fmt(c.minOrder, withSymbol: true)}', style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context)), maxLines: 1, overflow: TextOverflow.ellipsis),
                            ),
                          ],
                        ],
                      ),
                    ),
                    trailing: IconButton(
                      icon: Icon(Icons.delete_outline, color: A2Z.destructiveOf(context), size: 20),
                      tooltip: 'حذف القسيمة',
                      onPressed: () async {
                        final ok = await A2ZDialogs.confirm(
                          context,
                          title: 'حذف القسيمة',
                          message: 'هل أنت متأكد من حذف القسيمة «${c.code}»؟ لن يتمكن العملاء من استخدامها بعد الحذف.',
                          confirmLabel: 'حذف القسيمة',
                          cancelLabel: 'تراجع',
                          danger: true,
                          icon: Icons.delete_outline,
                        );
                        if (ok) {
                          await app.repo.deleteMerchantCoupon(c.id);
                          if (!context.mounted) return;
                          toast(context, 'حُذفت القسيمة');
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
    final badgeCtrl = TextEditingController(text: 'عرض خاص');
    int durationDays = 7;

    showModalBottomSheet(
      context: context,
      barrierLabel: 'إغلاق',
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: Container(
            padding: const EdgeInsets.all(20),
            constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.85),
            child: ListView(
              children: [
        const Text('إضافة عرض ترويجي جديد ', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16), textAlign: TextAlign.center),
                const SizedBox(height: 14),
                if (products.isNotEmpty) ...[
                  DropdownButtonFormField<int>(
                    initialValue: selectedProductId,
                    decoration: const InputDecoration(labelText: 'اختر المنتج المشمول بالعرض *', prefixIcon: Icon(Icons.shopping_bag_outlined)),
                    items: products.map((p) => DropdownMenuItem(value: p.id, child: Text('${p.name} (${Money.fmt(p.price, withSymbol: true)})'))).toList(),
                    onChanged: (v) {
                      // v قد يكون null عند إلغاء الاختيار — كان firstWhere يرمي استثناءً حينها
                      if (v == null) return;
                      final p = products.where((item) => item.id == v).firstOrNull;
                      if (p == null) return;
                      setModal(() {
                        selectedProductId = v;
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
                    final pct = (double.tryParse(discountPercentCtrl.text.trim()) ?? 0.0).toInt();
                    final offerPrice = offerPriceCtrl.text.trim().isNotEmpty ? Money.parse(offerPriceCtrl.text.trim()) : null;
                    // عرض بلا خصم ولا سعر مخفض = لا قيمة للعميل — نمنعه بصريحة
                    if (pct <= 0 && (offerPrice == null || offerPrice <= 0)) {
                      toast(ctx, 'أدخل نسبة الخصم أو السعر المخفض ليكون للعرض قيمة', error: true);
                      return;
                    }
                    if (pct > 100) {
                      toast(ctx, 'نسبة الخصم لا يمكن أن تتجاوز 100%', error: true);
                      return;
                    }
                    if (offerPrice != null && offerPrice < 0) {
                      toast(ctx, 'السعر المخفض غير صالح', error: true);
                      return;
                    }
                    final r = await app.repo.createMerchantOffer(
                      storeId: storeId,
                      title: titleCtrl.text.trim(),
                      desc: descCtrl.text.trim(),
                      productId: selectedProductId,
                      discountPercent: pct,
                      offerPrice: offerPrice,
                      badgeText: badgeCtrl.text.trim().isNotEmpty ? badgeCtrl.text.trim() : 'عرض خاص',
                      durationDays: durationDays,
                    );
                    if (!ctx.mounted) return;
                    toast(ctx, r.message, error: !r.ok);
                    if (r.ok) {
                      app.bump();
                      Navigator.pop(ctx);
                    }
                  },
         child: const Text('نشر العرض في السوق ', style: TextStyle(fontWeight: FontWeight.w600)),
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
      barrierLabel: 'إغلاق',
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: Container(
            padding: const EdgeInsets.all(20),
            constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.85),
            child: ListView(
              children: [
        const Text('إنشاء قسيمة تخفيض (كوبون) ', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16), textAlign: TextAlign.center),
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
           child: const Text('توليد ', style: TextStyle(fontSize: 12)),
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
                  style: FilledButton.styleFrom(backgroundColor: A2Z.okOf(context), padding: const EdgeInsets.symmetric(vertical: 14)),
                  onPressed: () async {
                    if (codeCtrl.text.trim().isEmpty) {
                      toast(ctx, 'يرجى إدخال كود القسيمة', error: true);
                      return;
                    }
                    final val = double.tryParse(discountCtrl.text.trim()) ?? 0.0;
                    final isPercent = discountType == 'percent';
                    if (val <= 0) {
                      toast(ctx, isPercent ? 'أدخل نسبة الخصم (مثال: 10)' : 'أدخل مبلغ الخصم بالريال', error: true);
                      return;
                    }
                    if (isPercent && val > 100) {
                      toast(ctx, 'نسبة الخصم لا يمكن أن تتجاوز 100%', error: true);
                      return;
                    }
                    final minOrder = Money.parse(minOrderCtrl.text.trim());
                    if (minOrderCtrl.text.trim().isNotEmpty && minOrder <= 0) {
                      toast(ctx, 'الحد الأدنى للطلب غير صالح — اتركه فارغاً أو أدخل رقماً صحيحاً', error: true);
                      return;
                    }
                    final r = await app.repo.createMerchantCoupon(
                      code: codeCtrl.text.trim().toUpperCase(),
                      storeId: storeId,
                      title: titleCtrl.text.trim(),
                      discountPercent: isPercent ? val.toInt() : 0,
                      discountAmount: isPercent ? 0 : (val * 100).toInt(),
                      minOrder: minOrder < 0 ? 0 : minOrder,
                    );
                    if (!ctx.mounted) return;
                    toast(ctx, r.message, error: !r.ok);
                    if (r.ok) {
                      app.bump();
                      Navigator.pop(ctx);
                    }
                  },
         child: const Text('تفعيل وحفظ القسيمة ', style: TextStyle(fontWeight: FontWeight.w600)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _editProduct(BuildContext context, Product? p, List<Store> stores, String storeCategory, {int? initialStoreId}) async {
    final availableSections = sectionsFor(storeCategory);
    // v16.46.5 (QA r2-20): الافتراضي للمجمّع هو سجل المركز الرئيسي (HQ) لا
    // أول صف — معرفات الخادم الكبيرة قد تجعل أول صف فرعاً فينتهي الصنف الجديد
    // إلى فرع لا يراه التاجر في السياق المجمّع للمركز.
    int assignedStoreId = p?.storeId ?? (initialStoreId ?? (stores.isNotEmpty ? hqStoreOf(stores)!.id : 1));
    // خدمة الأقسام: أقسام المتجر الحقيقية من القاعدة — تظهر للعميل بترتيب التاجر
    List<StoreSection> dbSections = const <StoreSection>[];
    Future<void> reloadDbSections() async {
      final app = context.read<AppState>();
      try {
        dbSections = await app.repo.sectionsOfStore(assignedStoreId);
      } catch (_) {
        dbSections = const <StoreSection>[];
      }
    }
    await reloadDbSections();
    int? selectedSectionId = p?.sectionId;
    if (selectedSectionId != null && !dbSections.any((s) => s.id == selectedSectionId)) selectedSectionId = null;
    final name = TextEditingController(text: p?.name ?? '');
    // v16.46.5 (تصحيح ما بعد التعبئة المسبقة): حقل السعر بوحدة الريال نفسها
    // التي حُفظ بها (600 ر.ي) — Money.fmt يقسم على 100 (وحدات صغرى) فكان
    // يعرض 600 كـ«6» وإعادة الحفظ تفسد السعر.
    final price = TextEditingController(text: p == null ? '' : '${p.price}');
    final wholesalePrice = TextEditingController(text: (p == null || p.wholesalePrice == 0) ? '' : '${p.wholesalePrice}');
    final wholesaleMinQty = TextEditingController(text: '${p?.wholesaleMinQty ?? 6}');
    final bulkPrice = TextEditingController(text: (p == null || p.bulkPrice == 0) ? '' : '${p.bulkPrice}');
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
      barrierLabel: 'إغلاق',
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: Container(
            padding: const EdgeInsets.all(20),
            constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.90),
            child: ListView(
              children: [
                // v16.18.4 (QA): زر إغلاق واضح للورقة (كان بلا إغلاق صريح) + تسمية tooltip
                Row(
                  children: [
                    // محاذاة وسطية للعنوان (قائد بنفس عرض زر الإغلاق)
                    const SizedBox(width: 48),
                    Expanded(
                      child: Text(p == null ? 'إضافة منتج وتحديد شرائح التسعير' : 'تعديل الصنف وشرائح الأسعار',
                          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 17), textAlign: TextAlign.center),
                    ),
                    IconButton(
                      tooltip: 'إغلاق بدون حفظ',
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => Navigator.of(ctx).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                if (stores.length > 1) ...[
                  DropdownButtonFormField<int>(
                    isExpanded: true,
                    initialValue: stores.any((s) => s.id == assignedStoreId) ? assignedStoreId : stores.first.id,
                    decoration: const InputDecoration(labelText: 'الفرع التابع له الصنف *', prefixIcon: Icon(Icons.storefront_outlined)),
                    items: stores.map((s) => DropdownMenuItem(
                      value: s.id,
                      child: Text('${s.name} (${s.isBranch ? 'فرع' : 'المركز الرئيسي'})'),
                    )).toList(),
                    onChanged: (v) {
                      if (v != null) {
                        setModalState(() => assignedStoreId = v);
                        // الأقسام تتبع المتجر: إعادة التحميل وتفريغ القسم إن لم يخص المتجر الجديد
                        reloadDbSections().then((_) {
                          if (selectedSectionId != null && !dbSections.any((s) => s.id == selectedSectionId)) {
                            setModalState(() => selectedSectionId = null);
                          } else {
                            setModalState(() {});
                          }
                        });
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                ],

                // خدمة الأقسام (v16.10): القسم التنظيمي الحقيقي المأخوذ من قاعدة الأقسام —
                // يحدد مكان ظهور المنتج للعميل بترتيب التاجر (نفس القسم يظهر في لوحة الأقسام)
                DropdownButtonFormField<int?>(
                  key: ValueKey('product-section-$assignedStoreId'),
                  initialValue: dbSections.any((s) => s.id == selectedSectionId) ? selectedSectionId : null,
                  decoration: const InputDecoration(
                    labelText: 'قسم المتجر التنظيمي (يظهر للعملاء)',
                    prefixIcon: Icon(Icons.category_outlined),
                    helperText: 'تُدار من خدمة «الأقسام» — إن لم تجد قسماً فأنشئه هناك أولاً',
                    helperMaxLines: 2,
                  ),
                  items: [
                    const DropdownMenuItem<int?>(value: null, child: Text('بلا قسم — يظهر ضمن «أخرى»')),
                    for (final s in dbSections)
                      DropdownMenuItem<int?>(value: s.id, child: Text('${s.emoji} ${s.name}${s.isActive ? '' : ' (مخفي)'}')),
                  ],
                  onChanged: (v) {
                    setModalState(() => selectedSectionId = v);
                  },
                ),
                const SizedBox(height: 12),

                // v16.46.5: isExpanded يمنع فيض القسم (QA r2-23 — فائض 90px يميناً
                // مع تسميات الأقسام الطويلة يقاطع الحوار ويكسر الاختبار والواجهة)
                DropdownButtonFormField<String>(
                  isExpanded: true,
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
                      Row(
                        children: [
                          Icon(Icons.sell_outlined, size: 16, color: A2Z.brandTextOf(context)),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text('شرائح التسعير المرنة (تتغير حسب كمية طلب الزبون)', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12, color: A2Z.inkOf(context))),
                          ),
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
                      Row(
                        children: [
                          Icon(Icons.straighten, size: 16, color: A2Z.okOf(context)),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text('الوحدة وسعة العبوة (فصل الوحدة عن الكمية)', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12, color: A2Z.inkOf(context))),
                          ),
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
                      Row(
                        children: [
                          Icon(Icons.local_shipping_outlined, size: 16, color: A2Z.warnOf(context)),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text('سلسلة الإمداد والمورد وحد إعادة التوريد', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12, color: A2Z.inkOf(context))),
                          ),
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
          label: const Text('توليد تلقائي ', style: TextStyle(fontSize: 12)),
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
                    if (name.text.trim().isEmpty) {
                      toast(ctx, 'اكتب اسم المنتج', error: true);
                      return;
                    }
                    if (price.text.trim().isEmpty || Money.parse(price.text) <= 0) {
                      toast(ctx, 'أدخل سعر التجزئة بشكل صحيح', error: true);
                      return;
                    }
                    // المبالغ الاختيارية الفارغة تُخزَّن 0 بدل -1 (Money.parse يرجع -1 للنص الفارغ)
                    final wPrice = _moneyOrZero(wholesalePrice.text);
                    final bPrice = _moneyOrZero(bulkPrice.text);
                    if (wPrice > 0 && wPrice >= Money.parse(price.text)) {
                      toast(ctx, 'سعر الجملة يجب أن يكون أقل من سعر التجزئة', error: true);
                      return;
                    }
                    if (bPrice > 0 && bPrice >= (wPrice > 0 ? wPrice : Money.parse(price.text))) {
                      toast(ctx, 'سعر جملة الجملة يجب أن يكون الأقل', error: true);
                      return;
                    }
                    final r = await app.repo.upsertProduct(
                      ownerId: app.me!.id,
                      storeId: p?.storeId ?? assignedStoreId,
                      productId: p?.id,
                      name: name.text,
                      category: selectedCat,
                      sectionId: selectedSectionId,
                      price: Money.parse(price.text),
                      wholesalePrice: wPrice,
                      wholesaleMinQty: int.tryParse(wholesaleMinQty.text) ?? 6,
                      bulkPrice: bPrice,
                      bulkMinQty: int.tryParse(bulkMinQty.text) ?? 24,
                      stock: int.tryParse(stock.text) ?? 0,
                      minStockAlert: int.tryParse(minStock.text) ?? 5,
                      unit: unit.text.isEmpty ? 'قطعة' : unit.text,
                      unitPackQty: int.tryParse(unitPackQty.text) ?? 1,
                      supplierName: supplierName.text.trim(),
                      costPrice: _moneyOrZero(costPrice.text),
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
         child: const Text('حفظ المنتج والتسعير وسلسلة الإمداد ', style: TextStyle(fontWeight: FontWeight.w600)),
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
                ProductMediaImage(category: p.category, name: p.name, size: 40, borderRadius: 10, dataImage: (p.displayImage.startsWith('data:') || p.displayImage.startsWith('http')) ? p.displayImage : null),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                          ),
                          if (p.needsReorder)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(color: A2Z.badSoftOf(context), borderRadius: BorderRadius.circular(6)),
               child: Text('طلب توريد (حد: ${p.reorderLevel})', style: TextStyle(color: A2Z.destructiveOf(context), fontSize: 9.5, fontWeight: FontWeight.w600)),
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
                          style: TextStyle(fontSize: 10.5, color: A2Z.inkSoftOf(context), fontWeight: FontWeight.w600),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                StatusChip(
                  // v16.18.4 (QA): بلا إيموجي — اللون (tone) يعبّر عن الحالة
                  p.stock == 0 ? 'نفد' : (p.isLowStock ? 'قرب النفاد' : 'متوفر'),
                  tone: p.stock == 0 ? 'bad' : (p.isLowStock ? 'warn' : 'ok'),
                  small: true,
                ),
                IconButton(icon: const Icon(Icons.edit_outlined, size: 18), tooltip: 'تعديل الصنف', onPressed: onEdit),
              ],
            ),
            const Divider(height: 12),
            // أزرار تعديل الكمية — هدف لمس ≥ 44dp (كانت ~26dp) + tooltip لكل زر + شارة كمية قابلة للانكماش
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _adjBtn(label: '-10', tooltip: 'خصم 10 من المخزون', onTap: () => onAdjust(-10)),
                const SizedBox(width: 6),
                _adjBtn(label: '-1', tooltip: 'خصم قطعة واحدة', onTap: () => onAdjust(-1)),
                const SizedBox(width: 10),
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: p.needsReorder
                          ? A2Z.badSoftOf(context)
                          : (p.isLowStock ? A2Z.warnSoftOf(context) : Theme.of(context).colorScheme.primaryContainer),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '${p.stock} ${p.unit}',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                          color: p.needsReorder
                              ? A2Z.destructiveOf(context)
                              : (p.isLowStock ? A2Z.warnOf(context) : Theme.of(context).colorScheme.onPrimaryContainer),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                _adjBtn(label: '+1', tooltip: 'إضافة قطعة واحدة', onTap: () => onAdjust(1)),
                const SizedBox(width: 6),
                _adjBtn(label: '+10', tooltip: 'إضافة 10 إلى المخزون', onTap: () => onAdjust(10)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static Widget _adjBtn({required String label, required String tooltip, required VoidCallback onTap}) {
    return OutlinedButton(
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        minimumSize: const Size(44, 40),
        tapTargetSize: MaterialTapTargetSize.padded,
        visualDensity: VisualDensity.standard,
      ),
      onPressed: onTap,
      child: Tooltip(message: tooltip, child: Text(label)),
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
      appBar: A2ZAppBar(title: 'الطلبات والمطبخ'),
      body: RefreshIndicator(
        onRefresh: () async => app.bump(),
        child: FutureBuilder<List<dynamic>>(
          future: Future.wait([
            app.repo.ordersForMerchantUser(me.id),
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
                  // دورة 21 (مواصفة التوحيد #2): منتقي الفروع كان صف شرائح أفقياً قابلاً للقص —
                  // صار قائمة منسدلة واحدة تعرض كل الفروع بلا تمرير.
                  DropdownButtonFormField<int?>(
                    key: ValueKey('orders-branch-${widget.activeStoreId}'),
                    initialValue: widget.activeStoreId,
                    isExpanded: true,
                    borderRadius: BorderRadius.circular(14),
                    decoration: InputDecoration(
                      labelText: 'فرع المتجر',
                      prefixIcon: const Icon(Icons.storefront_rounded),
                      filled: true,
                      fillColor: A2Z.softBgOf(context),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    items: [
                      DropdownMenuItem<int?>(
                        value: null,
                        child: Text(
                          allOrders.isEmpty
                              ? 'كافة الفروع (لا طلبات)'
                              : (allOrders.length == 1
                                  ? 'كافة الفروع (طلب واحد)'
                                  : (allOrders.length == 2
                                      ? 'كافة الفروع (طلبان)'
                                      : 'كافة الفروع (${allOrders.length} طلبات)')),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      ...stores.map((s) => DropdownMenuItem<int?>(
                        value: s.id,
                        child: Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                      )),
                    ],
                    onChanged: (v) => widget.onSelectStore!(v),
                  ),
                  const SizedBox(height: 12),
                ],
                SegmentedButton<int>(
                  segments: [
                    ButtonSegment(value: 0, icon: const Icon(Icons.list_alt), label: Text('قائمة الطلبات (${allOrders.length})')),
                    ButtonSegment(value: 1, icon: const Icon(Icons.soup_kitchen_outlined), label: Text('شاشة المطبخ (${kitchenOrders.length})')),
                  ],
                  selected: {_viewMode},
                  onSelectionChanged: (s) => setState(() => _viewMode = s.first),
                ),
                const SizedBox(height: 14),

                if (_viewMode == 0) ...[
                  // دورة 21 (مواصفة التوحيد #2): فلاتر الحالات الست كانت صف شرائح أفقياً قابلاً للقص
                  // مع عدادات حية — صارت قائمة منسدلة واحدة بنفس العدادات (نفس نمط تصفية
                  // الفواتير وسجل الحركات في دورة 20).
                  DropdownButtonFormField<String>(
                    key: ValueKey('order-status-filter-$_filter'),
                    initialValue: _filter,
                    isExpanded: true,
                    borderRadius: BorderRadius.circular(14),
                    decoration: InputDecoration(
                      labelText: 'تصفية الطلبات حسب الحالة',
                      prefixIcon: const Icon(Icons.filter_list_rounded),
                      filled: true,
                      fillColor: A2Z.softBgOf(context),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    items: [
                      DropdownMenuItem(value: 'ALL', child: _filterOption(Icons.list_alt_rounded, 'الكل', counts['ALL']!)),
                      DropdownMenuItem(value: 'PENDING', child: _filterOption(Icons.schedule_rounded, 'بانتظار التأكيد', counts['PENDING']!)),
                      DropdownMenuItem(value: 'CONFIRMED', child: _filterOption(Icons.check_circle_outline_rounded, 'مؤكد', counts['CONFIRMED']!)),
                      DropdownMenuItem(value: 'IN_DELIVERY', child: _filterOption(Icons.two_wheeler_rounded, 'قيد التوصيل', counts['IN_DELIVERY']!)),
                      DropdownMenuItem(value: 'DELIVERED', child: _filterOption(Icons.task_alt_rounded, 'تم التسليم', counts['DELIVERED']!)),
                      DropdownMenuItem(value: 'CANCELLED', child: _filterOption(Icons.cancel_outlined, 'ملغي', counts['CANCELLED']!)),
                    ],
                    onChanged: (v) => setState(() => _filter = v ?? 'ALL'),
                  ),
                  const SizedBox(height: 14),
                  if (filteredOrders.isEmpty)
          const EmptyState(icon: '', title: 'لا توجد طلبات في هذا القسم', sub: 'الطلبات المطابقة لحالتك المختارة ستظهر هنا')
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
          const EmptyState(icon: '', title: 'لا تذاكر مطبخ نشطة', sub: 'الطلبات المؤكدة ستظهر هنا كتذاكر تحضير فورية لطاقم المطبخ')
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

  /// صف خيار تصفية الحالة داخل القائمة المنسدلة: أيقونة + الاسم + العداد الحي
  Widget _filterOption(IconData icon, String label, int count) {
    return Row(
      children: [
        Icon(icon, size: 17),
        const SizedBox(width: 8),
        Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis)),
        Text('($count)', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 11.5)),
      ],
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
      barrierLabel: 'إغلاق',
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => A2ZSheetBody(
        scrollPaddingHorizontal: 20,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(SectionHead.iconForEmoji('🛵'), size: 22, color: A2Z.primaryOf(context)),
                SizedBox(width: 8),
                Text('إسناد الطلب لكابتن توصيل', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
              ],
            ),
            const SizedBox(height: 4),
            Text('اختر أحد كباتن التوصيل المسجلين على فرعك لتوصيل الطلب ${order.code}', style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context))),
            const Divider(height: 20),
            if (drivers.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
        child: EmptyState(icon: '', title: 'لا يوجد كباتن مسجلين', sub: 'أضف كابتن توصيل من قسم «الموظفون والصلاحيات» في الإعدادات'),
              )
            else
              ...drivers.map((d) => ListTile(
                    leading: CircleAvatar(backgroundColor: A2Z.infoSoftOf(context), child: Icon(SectionHead.iconForEmoji('🛵'), size: 16, color: A2Z.primaryOf(context))),
                    title: Text(d.name, style: const TextStyle(fontWeight: FontWeight.w600)),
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
      barrierLabel: 'إغلاق',
      builder: (ctx) => AlertDialog(
    title: const Text('إلغاء واسترداد الطلب '),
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
                    ? 'سيتم استرداد ${Money.fmt(order.grandTotal, withSymbol: true, cur: order.currency)} فوراً إلى محفظة العميل من حساب الأمانات وإعادة كافة الأصناف للمخزون.'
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
              // طلبات الخادم تُلغى عبر الخادم (استرداد ذري وإعادة مخزون هناك) وإلا المحرك المحلي
              final sr = await app.serverOrderAction(order.id, 'cancel');
              final r = sr ?? await app.orders.merchantCancelOrder(merchantUserId: app.me!.id, orderId: order.id);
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
    final meta = orderStatusMetaOf(order.status, context);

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
                  decoration: BoxDecoration(color: A2Z.primaryOf(context).withValues(alpha: 0.10), borderRadius: BorderRadius.circular(8)),
                  child: Text(order.code, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12, color: A2Z.brandTextOf(context))),
                ),
                const SizedBox(width: 8),
                Expanded(
                  // userById لا يرمي استثناءً إذا لم يوجد العميل (بدل repo.user)
                  child: FutureBuilder<User?>(
                    future: app.repo.userById(order.customerId),
                    builder: (context, snap) {
                      final c = snap.data;
                      return Text(c?.name ?? (snap.connectionState == ConnectionState.done ? 'عميل' : '…'), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13), maxLines: 1, overflow: TextOverflow.ellipsis);
                    },
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: meta.soft, borderRadius: BorderRadius.circular(8)),
                  child: Text(meta.label, style: TextStyle(color: meta.color, fontSize: 11, fontWeight: FontWeight.w600)),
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
                    order.orderType == 'DINE_IN' ? 'طاولة #${order.tableNumber ?? 1}' : (order.orderType == 'TAKEAWAY' ? 'سفري' : 'توصيل'),
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: A2Z.brandTextOf(context)),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  // دورة 21 (مواصفة التوحيد #4): إيموجي الساعة ⏱️ نُصاً → أيقونة Material
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.schedule_rounded, size: 13, color: A2Z.ink3Of(context)),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(_elapsedLabel(DateTime.tryParse(order.createdAt) ?? DateTime.now()), style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context)), maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                    ],
                  ),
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
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      items.map((i) => '${i.name} ×${i.qty}').join(' • '),
                      style: TextStyle(fontSize: 12, color: A2Z.inkOf(context)),
                    ),
                    // v16.12: أوامر الزبون الكتابية/الصوتية على بنود الطلب
                    for (final i in items)
                      if (i.note.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: Text(
                            'ملاحظة ${i.name}: ${i.note}',
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: A2Z.warnOf(context)),
                          ),
                        ),
                  ],
                );
              },
            ),
            const SizedBox(height: 8),

            // الإجمالي وعمولة المنصة — عمولة المنصة داخل Expanded حتى لا تتجاوز الصف
            // v16.29.1 (QA): تسمية موحّدة «الإجمالي شامل التوصيل» (grandTotal) وسطران بلا اقتطاع
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  flex: 3,
                  child: Text(
                    // merge(v16.53.1): عملة الطلب من main (عرض فقط) + وزن فرعنا 600
                    'الإجمالي شامل التوصيل: ${Money.fmt(order.grandTotal, withSymbol: true, cur: order.currency)}',
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: A2Z.primary),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: Text(
                    'عمولة المنصة: ${Money.fmt(order.commission, withSymbol: true, cur: order.currency)}',
                    style: TextStyle(fontSize: 10.5, color: A2Z.inkSoftOf(context)),
                    maxLines: 2,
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
       Text(' ملاحظة: ${order.note}', style: TextStyle(fontSize: 11.5, color: A2Z.warnOf(context))),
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
                        final sr = await app.serverOrderAction(order.id, 'confirm');
                        final r = sr ?? await app.orders.merchantConfirm(merchantUserId: app.me!.id, orderId: order.id);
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
           label: Text(order.riderId == null ? 'تعيين سائق ' : 'تغيير السائق'),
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
                Text(o.code, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: A2Z.primary)),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(color: A2Z.softBgOf(context), borderRadius: BorderRadius.circular(6)),
                  child: Text(
                    o.orderType == 'DINE_IN' ? 'طاولة #${o.tableNumber ?? 1}' : (o.orderType == 'TAKEAWAY' ? 'سفري' : 'توصيل'),
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: A2Z.brandTextOf(context)),
                  ),
                ),
                const Spacer(),
                StatusChip(isPrep ? 'قيد التحضير' : (isReady ? 'جاهز' : 'جديد'),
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
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                          decoration: checked ? TextDecoration.lineThrough : null,
                          color: checked ? A2Z.inkSoftOf(context) : A2Z.inkOf(context),
                        ),
                      ),
                      // v16.12: أمر الزبون على هذا البند (كتابة أو صوت)
                      subtitle: it.note.isNotEmpty
                          ? Text(
                              'ملاحظة: ${it.note}',
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: A2Z.warnOf(context)),
                            )
                          : null,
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
        label: const Text('بدء التحضير الآن '),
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
        label: const Text('اكتمل التحضير — جاهز للتسليم للكابتن '),
              )
            else
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: A2Z.okSoftOf(context), borderRadius: BorderRadius.circular(10)),
        child: Text('الطلب جاهز على الكاونتر — بانتظار استلام الكابتن ',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: A2Z.okOf(context), fontWeight: FontWeight.w600, fontSize: 12.5)),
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
      barrierLabel: 'إغلاق',
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          // تمرير آمن: المحتوى (3 حقول + معاينة + زر) كان يتجاوز ارتفاع الورقة عند فتح لوحة المفاتيح
          child: SingleChildScrollView(
            child: Container(
              padding: const EdgeInsets.all(22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(SectionHead.iconForEmoji('🤝'), size: 22, color: A2Z.primaryOf(context)),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text('سداد الموردين — تاجر لتاجر', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text('ادفع لمورّدك التاجر مباشرة من محفظتك الرئيسية إلى محفظته بالريال اليمني، وسيصله إشعار فوري بالسداد.',
                      style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context))),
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
                      decoration: BoxDecoration(color: A2Z.softBgOf(context), borderRadius: BorderRadius.circular(12), border: Border.all(color: A2Z.lineOf(context))),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
             Text(' ملخص السداد لمورد «$recipientName»:', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12, color: A2Z.inkOf(context))),
                          const SizedBox(height: 6),
                          // نعرض المعنى بلغة التاجر بدل أكواد الحسابات المحاسبية (مدين/دائن 2106)
                          ...previewLines!.map((l) {
                            final debit = '${l["side"]}' == 'DEBIT';
                            return Text(
                              '• ${debit ? "يُخصم من" : "يُضاف إلى"} ${l["accountName"]}: ${l["amount"]} ${l["currency"]}',
                              style: TextStyle(fontFamily: 'A2Z', fontSize: 12, color: debit ? A2Z.destructiveOf(context) : A2Z.okOf(context)),
                            );
                          }),
                          const SizedBox(height: 4),
                          Text('يُخصم المبلغ من محفظتك فوراً ولا يمكن التراجع بعد التنفيذ.', style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context))),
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
                      child: const Text('مراجعة تفاصيل السداد ←'),
                    )
                  else
                    FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: A2Z.okOf(context)),
                      onPressed: () async {
                        final val = Money.parse(amount.text);
                        // عملية مالية لا رجعة فيها — تأكيد صريح بالمبلغ والمستلم قبل التنفيذ
                        final ok = await confirmMoney(
                          ctx,
                          title: 'تأكيد سداد المورد',
                          amountLine: '${Money.fmt(val, withSymbol: true)} إلى $recipientName',
                          sub: 'سيُخصم المبلغ من محفظتك الرئيسية ويُضاف إلى محفظة المورد فوراً.',
                          confirmLabel: 'تأكيد السداد',
                        );
                        if (!ok || !ctx.mounted) return;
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
                      child: const Text('تأكيد السداد للمورد'),
                    ),
                ],
              ),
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
      barrierLabel: 'إغلاق',
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: SingleChildScrollView(
            child: Container(
              padding: const EdgeInsets.all(22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      CircleAvatar(backgroundColor: A2Z.softBgOf(context), child: Icon(Icons.account_balance, color: A2Z.brandTextOf(context))),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('تسوية وسحب الأرباح للبنك', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16, color: A2Z.inkOf(context))),
                            Text('رصيد المتجر التجاري المتاح: ${Money.fmt(store.balance, withSymbol: true)}',
                                style: TextStyle(fontSize: 12, color: A2Z.okOf(context), fontWeight: FontWeight.bold)),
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
                      suffixIcon: Tooltip(
                        message: 'تعبئة كامل الرصيد المتاح',
                        // v16.29.1 (QA): ارتفاع لمس ≥44 (كان 40)
                        child: TextButton(
                          style: TextButton.styleFrom(minimumSize: const Size(0, 44), padding: const EdgeInsets.symmetric(horizontal: 10)),
                          onPressed: () {
                            amountCtrl.text = (store.balance / 100).toStringAsFixed(0);
                          },
                          child: const Text('كامل الرصيد', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: A2Z.primaryOf(context), padding: const EdgeInsets.symmetric(vertical: 14)),
                    icon: const Icon(Icons.send_rounded),
                    label: const Text('إرسال طلب التسوية', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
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
                      // طلب سحب مالي — تأكيد صريح بالمبلغ والجهة المستلمة قبل الإرسال
                      final ok = await confirmMoney(
                        ctx,
                        title: 'تأكيد طلب التسوية',
                        amountLine: 'سحب ${Money.fmt(val, withSymbol: true)} عبر $bank',
                        sub: 'يُراجع الطلب من المالية قبل الصرف، وسيصلك إشعار بالاعتماد أو الرفض.',
                        confirmLabel: 'إرسال الطلب',
                      );
                      if (!ok || !ctx.mounted) return;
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
      barrierLabel: 'إغلاق',
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: SingleChildScrollView(
            child: Container(
              padding: const EdgeInsets.all(22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      CircleAvatar(backgroundColor: A2Z.warnSoftOf(context), child: Icon(Icons.sync_alt, color: A2Z.warnOf(context))),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
              Text('توريد رصيد المبيعات للمركز الرئيسي ', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16, color: A2Z.inkOf(context))),
                            Text('من: «${branchStore.name}» (رصيده: ${Money.fmt(branchStore.balance, withSymbol: true)})',
                                style: TextStyle(fontSize: 12, color: A2Z.inkSoftOf(context))),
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
                              child: Text('${s.name} (${s.isBranch ? "فرع" : "المركز الرئيسي"}) — رصيده: ${Money.fmt(s.balance, withSymbol: true)}',
                                  style: TextStyle(fontSize: 13, color: A2Z.inkOf(context))),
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
                      suffixIcon: Tooltip(
                        message: 'تعبئة كامل مبيعات الفرع المتاحة',
                        // v16.29.1 (QA): ارتفاع لمس ≥44 (كان 40)
                        child: TextButton(
                          style: TextButton.styleFrom(minimumSize: const Size(0, 44), padding: const EdgeInsets.symmetric(horizontal: 10)),
                          onPressed: () {
                            amountCtrl.text = (branchStore.balance / 100).toStringAsFixed(0);
                          },
                          child: const Text('كامل المبيعات', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  // شرح بلغة التاجر بدل مصطلحات القيد المزدوج وأرقام الحسابات (مدين 2101 / دائن 2101)
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: A2Z.softBgOf(context), borderRadius: BorderRadius.circular(10), border: Border.all(color: A2Z.lineOf(context))),
                    child: Row(
                      children: [
                        Icon(Icons.info_outline, size: 16, color: A2Z.inkSoftOf(context)),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'يُخصم المبلغ من رصيد هذا الفرع ويُضاف إلى رصيد الفرع المستلم فوراً، وتُسجَّل الحركة في سجلّي الفرعين.',
                            style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context)),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: A2Z.okOf(context), padding: const EdgeInsets.symmetric(vertical: 14)),
                    icon: const Icon(Icons.check_circle_outline),
                    label: const Text('توريد المبلغ', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                    onPressed: () async {
                      final val = Money.parse(amountCtrl.text);
                      if (val <= 0) {
                        toast(ctx, 'أدخل مبلغ التوريد بشكل صحيح', error: true);
                        return;
                      }
                      // v16.29.1 (QA/P1): رصيد الفرع يُقرأ طازجاً من قاعدة البيانات قبل الإرسال
                      // (رصيد الكائن الممرَّر قد يكون قديماً بعد توريد أو عملية سابقة)
                      final freshBranch = await app.repo.store(branchStore.id);
                      if (val > freshBranch.balance) {
                        if (!ctx.mounted) return;
                        toast(ctx, 'المبلغ المطلوب توريده (${Money.fmt(val, withSymbol: true)}) يتجاوز رصيد الفرع المتاح (${Money.fmt(freshBranch.balance, withSymbol: true)})', error: true);
                        return;
                      }
                      final targetName = eligibleHqs.where((s) => s.id == targetHqId).firstOrNull?.name ?? 'الفرع المستلم';
                      // حركة مالية بين الفرعين — تأكيد صريح قبل التنفيذ
                      final ok = await confirmMoney(
                        ctx,
                        title: 'تأكيد توريد المبلغ',
                        amountLine: '${Money.fmt(val, withSymbol: true)} من «${branchStore.name}» إلى «$targetName»',
                        sub: 'يُخصم المبلغ من رصيد الفرع ويُضاف للمستلم فوراً.',
                        confirmLabel: 'تأكيد التوريد',
                      );
                      if (!ok || !ctx.mounted) return;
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
            // حالة خطأ صريحة بدل سبينر لا ينتهي عند فشل قاعدة البيانات
            if (snap.hasError) {
              return ErrorRetryCard(label: 'تعذر تحميل المحفظة', onRetry: () => context.read<AppState>().bump());
            }
            if (!snap.hasData) return const LoadingView(label: 'جارٍ تحميل المحفظة…');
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
           toast(context, 'تم التبديل إلى المحفظة الشخصية ');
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
                  DropdownButtonFormField<int>(
                    key: ValueKey('wallet-branch-$_selectedStoreId'),
                    initialValue: currentStore.id,
                    isExpanded: true,
                    borderRadius: BorderRadius.circular(14),
                    decoration: InputDecoration(
                      labelText: 'اختر الفرع لعرض محفظته:',
                      prefixIcon: const Icon(Icons.storefront_rounded),
                      filled: true,
                      fillColor: A2Z.softBgOf(context),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    items: [
                      for (final s in stores)
                        DropdownMenuItem(
                          value: s.id,
                          child: Row(children: [
                            const Icon(Icons.storefront_rounded, size: 17),
                            const SizedBox(width: 8),
                            Expanded(child: Text('${s.name} ${s.type == "HQ" ? "(الرئيسي)" : "(فرع)"}', maxLines: 1, overflow: TextOverflow.ellipsis)),
                          ]),
                        ),
                    ],
                    onChanged: (v) {
                      if (v == null) return;
                      setState(() => _selectedStoreId = v);
                    },
                  ),
                  const SizedBox(height: 14),
                ],

                // ==================== بطاقة محفظة النشاط التجاري (جيب واحد موحد) ====================
                Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [A2Z.gradB, A2Z.gradA], // أزرق ملكي متوافق مع الهوية الجديدة
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: A2ZShadow.card(context),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.18), width: 1.5),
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
                child: Text(currentStore.emoji.isNotEmpty ? currentStore.emoji : '', style: const TextStyle(fontSize: 20)),
                              ),
                              const SizedBox(width: 10),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    currentStore.name,
                                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 16),
                                  ),
                                  Text(
                                    isBranch ? 'فرع تجاري تابع' : 'المركز الرئيسي للنشاط',
                                    style: TextStyle(color: A2Z.infoOf(context), fontSize: 11, fontWeight: FontWeight.w600),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          // شارة التوثيق تعكس حالة الحساب فعلياً (كانت "موثق" ثابتة لكل التاجر)
                          Builder(
                            builder: (context) {
                              final verified = me.isVerified;
                              return Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(verified ? Icons.verified : Icons.hourglass_top_rounded, size: 13, color: Colors.white),
                                    const SizedBox(width: 4),
                                    Text(verified ? 'نشاط موثق' : (me.kyc == 'SUBMITTED' ? 'توثيق قيد المراجعة' : 'غير موثق'),
                                        style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                                  ],
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),

                      // رصيد مبيعات النشاط التجاري الموحد (جيب واحد تجاري)
                      Text(
                        'رصيد مبيعات النشاط التجاري',
                        style: TextStyle(color: A2Z.lineOf(context), fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(
                            Money.fmt(currentStore.balance, withSymbol: false),
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                              fontSize: 32,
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
                      // v16.19 (تدقيق): الأربعة أزرار كان يتجاوز عرضها صف Row
                      // الثابت (36px) على شاشة الهاتف — التفاف شبكي 2×2 مرن
                      Wrap(
                        alignment: WrapAlignment.spaceAround,
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          // 1. سحب وتسوية للبنك
                          _buildStoreActionBtn(
                            icon: Icons.account_balance,
                            label: 'تسوية للبنك',
                            color: A2Z.infoOf(context),
                            onTap: () => _showPayoutDialog(context, app, currentStore),
                          ),
                          // 2. توريد للمركز الرئيسي
                          _buildStoreActionBtn(
                            icon: Icons.sync_alt,
                            label: 'توريد للمركز',
                            color: A2Z.gradB,
                            filled: true, // زر أبيض بأيقونة زرقاء بدل الذهبي
                            onTap: () => _showBranchSupplyDialog(context, app, currentStore, stores),
                          ),
                          // 3. سداد الموردين
                          _buildStoreActionBtn(
                            icon: Icons.handshake,
                            label: 'سداد الموردين',
                            color: A2Z.okOf(context),
                            onTap: () => _showB2BPaymentSheet(context, app),
                          ),
                          // 4. الرصيد المستحق — تسوية في أي وقت (REQ العميل 2/12)
                          _buildStoreActionBtn(
                            icon: Icons.pending_actions_rounded,
                            label: 'رصيد مستحق',
                            // دورة 21 (مواصفة التوحيد #1): كان كهرماني دخيل FBBF24 — ذهب الهوية
                            color: A2Z.gold,
                            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MerchantPendingView())),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // v16.50 (طلب العميل): التسويات والتقارير داخل محفظة التاجر —
                // جزء من لوحة تحكم النشاط لا شاشة منفصلة عنها
                A2ZSettingsGroup(
                  icon: Icons.receipt_long_rounded,
                  title: 'التسويات والتقارير',
                  subtitle: 'مطابقة أرصدة الفروع • تسوية المبيعات • تحليلات النشاط',
                  tiles: [
                    A2ZSettingsTile(
                      icon: Icons.request_quote_outlined,
                      title: 'التسويات اليومية وسحب الأرباح',
                      subtitle: 'مطابقة أرصدة الفروع • تسوية المبيعات • تمويل المركز',
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const MerchantReportsSettlementsView()),
                      ),
                    ),
                    // merge(v16.53.1): جهة main — بلاطة «تحليلات المبيعات» تغلق مجموعة
                    // «التسويات والتقارير» (v16.50). جهة فرعنا كانت بقايا بطاقة «التبديل إلى
                    // المحفظة الشخصية» القديمة أعلى المحفظة؛ main نقلها إلى أسفل المحفظة
                    // (انظر «v16.50: التبديل للمحفظة الشخصية في أسفل المحفظة») ونُقل إليها
                    // وزن فرعنا 600 هناك بدل تكرار البطاقة.
                    A2ZSettingsTile(
                      icon: Icons.analytics_outlined,
                      title: 'تحليلات المبيعات',
                      subtitle: 'إجمالي المبيعات وصافي الأرباح وتوزيع طرق الدفع',
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => MerchantSalesAnalyticsView(initialStoreId: currentStore.id)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // سجل التوريدات السابقة بين الفروع
                if (supplies.isNotEmpty) ...[
         const SectionHead(icon: '', title: 'سجل توريد مبيعات الفروع للمركز', sub: 'حركات التوريد المنفذة وقيد التدقيق'),
                  ...supplies.take(5).map((sup) {
                    final isExec = sup.status == 'EXECUTED';
                    final branchName = stores.where((s) => s.id == sup.branchStoreId).firstOrNull?.name;
                    final hqName = stores.where((s) => s.id == sup.hqStoreId).firstOrNull?.name;
                    return Card(
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: isExec ? A2Z.okSoftOf(context) : A2Z.warnSoftOf(context),
                          child: Icon(isExec ? Icons.check_circle : Icons.pending, color: isExec ? A2Z.okOf(context) : A2Z.warnOf(context), size: 20),
                        ),
                        title: Text('توريد مبيعات: ${Money.fmt(sup.amount, withSymbol: true, cur: sup.currency)}',
                            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: A2Z.inkOf(context))),
                        subtitle: Text(
                          'من ${branchName ?? "الفرع رقم ${sup.branchStoreId}"} إلى ${hqName ?? "المركز رقم ${sup.hqStoreId}"} • ${sup.status == "EXECUTED" ? "تم التنفيذ" : "قيد المراجعة"}',
                          style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context)),
                        ),
                        trailing: Text(Dates.ago(sup.createdAt), style: TextStyle(fontSize: 10, color: A2Z.ink3Of(context))),
                      ),
                    );
                  }),
                  const SizedBox(height: 16),
                ],

                // سجل الحركات المحاسبية للمتجر
                const SectionHead(icon: '📒', title: 'حركات النشاط التجاري والمبيعات', sub: 'إيداعات مبيعات المنصة، التسويات البنكية وسداد الموردين'),
                if (entries.isEmpty) const EmptyState(icon: '📒', title: 'لا حركات بعد', sub: 'بعد تسوية الطلبات المسلّمة يُودَع صافي مبيعاتك هنا ويظهر سجل الحركات'),
                ...entries.map((e) => TxRow(
                      icon: '📘',
                      title: '${Ops.labels[e.opType] ?? e.opType} • ${e.code}',
                      sub: e.note,
                      amount: e.opType == Ops.purchase || e.opType == Ops.cashDeposit || e.opType == Ops.deposit ? e.amount : -e.amount,
                      trailing: Dates.ago(e.createdAt),
                    )),
                const SizedBox(height: 16),
                // v16.50: التبديل للمحفظة الشخصية في أسفل المحفظة — لم يعد
                // بطاقة بارزة أعلى الشاشة (كانت تعطي إحساس تطبيق منفصل)
                Card(
                  elevation: 1,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: A2Z.lineOf(context))),
                  child: ListTile(
                    leading: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(color: A2Z.softBgOf(context), borderRadius: BorderRadius.circular(12)),
                      child: Icon(Icons.switch_account_rounded, color: A2Z.brandTextOf(context)),
                    ),
                    // merge(v16.53.1): الوزن 600 هو التعديل الوحيد لفرعنا على هذه البطاقة
                    title: Text('التبديل إلى المحفظة الشخصية', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5, color: A2Z.inkOf(context))),
                    subtitle: Text('العودة إلى حسابك الشخصي والجيوب النقدية الأربعة (ريال، سعودي، دولار، ذهب)', style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context))),
                    trailing: Icon(Icons.chevron_right_rounded, size: 20, color: A2Z.brandTextOf(context)),
                    onTap: () {
                      app.setPortal('client');
                      toast(context, 'تم التبديل إلى محفظتك الشخصية');
                    },
                  ),
                ),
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
    bool filled = false, // خلفية بيضاء صلبة مع أيقونة زرقاء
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
                color: filled ? Colors.white : Colors.white.withValues(alpha: 0.12),
                shape: BoxShape.circle,
                border: Border.all(color: filled ? Colors.white : color.withValues(alpha: 0.4), width: 1.2),
              ),
              child: Icon(icon, color: filled ? A2Z.gradB : color, size: 22),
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
// المزيد: صفحة الإعدادات الموحّدة (A2ZSettingsScaffold) — ترويسة حساب +
// مجموعات دور التاجر (المتجر / الفريق / المال / العمليات) + الإعدادات العامة المشتركة
// ============================================================
class _MerchantMore extends StatelessWidget {
  final int? activeStoreId;
  final ValueChanged<int?>? onSelectStore;
  final ValueChanged<int>? onGoTab;
  const _MerchantMore({this.activeStoreId, this.onSelectStore, this.onGoTab});

  /// فتح/إغلاق فرع — نفس تأكيد الإغلاق المستخدم في الرئيسية (كان المفتاح هنا ينفذ دون تأكيد)
  Future<void> _toggleStoreOpen(BuildContext context, AppState app, Store s) async {
    final next = !(s.isOpen == 1);
    if (!next) {
      final ok = await A2ZDialogs.confirm(
        context,
        title: 'إغلاق المتجر مؤقتاً',
        message: 'لن يستقبل «${s.name}» طلبات جديدة حتى تعيد فتحه. الطلبات الجارية تُنجز كالمعتاد.',
        confirmLabel: 'إغلاق المتجر',
        cancelLabel: 'تراجع',
        danger: true,
        icon: Icons.storefront_rounded,
      );
      if (!ok || !context.mounted) return;
    }
    await app.repo.setStoreOpen(app.me!.id, s.id, next);
    if (!context.mounted) return;
 toast(context, next ? 'فُتح «${s.name}» لاستقبال الطلبات ' : 'أُغلق «${s.name}» مؤقتاً ');
    app.bump();
  }

  void _openVerifiedOnly(BuildContext context, AppState app, User me) {
    if (me.kyc != 'VERIFIED') {
      showBranchVerificationRequiredDialog(context, me);
    } else {
      showCreateHqDialog(context, app, me);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final me = app.me!;

    return A2ZSettingsScaffold(
      title: 'الإعدادات',
      children: [
        // ============ ترويسة الحساب (نفس التصميم في كل البوابات) ============
        _MerchantProfileHeader(me: me, activeStoreId: activeStoreId),

        // ============ المجموعات الخاصة بدور التاجر ============
        FutureBuilder<List<dynamic>>(
          future: Future.wait([
            app.repo.myStores(me.id),
            app.repo.storeStaffWithPermissions(me.id),
            app.repo.consentsForMerchant(me.id),
            app.repo.ordersForMerchantUser(me.id),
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
            final orders = (snap.data?[3] as List<Order>?) ?? [];
            // v16.46.5 (QA r2-20): «المزيد/الإعدادات» تعمل على سجل المركز الرئيسي
            // نفسه (type=HQ) في سياق «كافة الفروع مجمّعة» — لا أول صف قد يكون فرعاً
            final primaryStore = hqStoreOf(stores);
            final pendingOrders = orders.where((o) => o.status == OrderStatus.pending).length;

            VoidCallback push(Widget page) => () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

            if (stores.isEmpty) {
              return Column(
                children: [
                  A2ZSettingsGroup(
                    icon: Icons.storefront_rounded,
                    title: 'المتجر',
                    subtitle: 'لا يوجد نشاط مسجل بعد',
                    tiles: [
                      A2ZSettingsTile(
                        icon: Icons.add_business_rounded,
                        title: 'تسجيل منشأة جديدة',
                        subtitle: 'سجّل منشأتك التجارية وانتظر موافقة الإدارة لتفعيل لوحة المتجر',
                        onTap: () => showCreateHqDialog(context, app, me),
                      ),
                      A2ZSettingsTile(
                        icon: Icons.verified_user_outlined,
                        title: 'التوثيق التجاري',
                        subtitle: me.kyc == 'VERIFIED' ? 'السجل التجاري معتمد' : 'أدخل رقم السجل التجاري لفتح الفروع والعمليات البنكية',
                        badge: me.kyc == 'VERIFIED' ? 'موثّق' : null,
                        onTap: () => showCommercialVerificationSheet(context, app, me),
                      ),
                    ],
                  ),
                  A2ZSettingsGroup(
                    icon: Icons.groups_rounded,
                    title: 'الفريق',
                    tiles: [
                      A2ZSettingsTile(
                        icon: Icons.menu_book_outlined,
                        title: 'الورديات والعهدة',
                        subtitle: 'فتح وردية، جرد الدرج، وتسليم المناوب',
                        onTap: push(const MerchantShiftHandoverView()),
                      ),
                    ],
                  ),
                ],
              );
            }

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ---------- المتجر ----------
                A2ZSettingsGroup(
                  icon: Icons.storefront_rounded,
                  title: 'المتجر',
                  subtitle: stores.length > 1 ? '${stores.length} فروع ومراكز — اضغط على أي فرع لعرض بياناته' : 'بيانات المتجر وحالة العمل',
                  tiles: [
                    for (final s in stores)
                      A2ZSettingsTile(
                        icon: s.isBranch ? Icons.storefront_outlined : Icons.store_rounded,
                        title: s.name,
                        subtitle:
                            '${s.isBranch ? "فرع" : "المركز الرئيسي"} • ${s.city} • ${s.isOpen == 1 ? "مفتوح لاستقبال الطلبات" : "مغلق مؤقتاً"} • كود STR-${s.id.toString().padLeft(4, '0')}',
                        onTap: () => showStoreInfoDialog(context, s),
                        trailing: Tooltip(
                          message: s.isOpen == 1 ? 'مفتوح — اضغط للإغلاق المؤقت' : 'مغلق — اضغط للفتح',
                          child: Switch(value: s.isOpen == 1, activeThumbColor: A2Z.okOf(context), onChanged: (_) => _toggleStoreOpen(context, app, s)),
                        ),
                      ),
                    A2ZSettingsTile(
                      icon: Icons.qr_code_2_rounded,
                      title: 'رمز QR ورابط المتجر',
                      subtitle: 'رمز التسوق الذاتي ونسخ رابط المتجر وكوده للمشاركة',
                      onTap: primaryStore == null ? null : () => showStoreQrModal(context, primaryStore),
                    ),
                    A2ZSettingsTile(
                      icon: Icons.verified_user_outlined,
                      title: 'التوثيق التجاري',
                      subtitle: me.kyc == 'VERIFIED'
                          ? 'السجل التجاري معتمد • فتح الفروع والعمليات البنكية متاح'
                          : (me.kyc == 'SUBMITTED' ? 'طلب التوثيق قيد مراجعة الإدارة' : 'أدخل رقم السجل التجاري لفتح الفروع المتعددة وتوسيع السحب البنكي'),
                      badge: me.kyc == 'VERIFIED' ? 'موثّق' : (me.kyc == 'SUBMITTED' ? 'قيد المراجعة' : null),
                      onTap: () => showCommercialVerificationSheet(context, app, me),
                    ),
                    A2ZSettingsTile(
                      icon: Icons.add_business_rounded,
                      title: 'إضافة فرع جديد',
                      subtitle: me.kyc == 'VERIFIED' ? 'فتح فرع جديد تحت المركز الرئيسي' : 'يتطلب استكمال التوثيق التجاري أولاً',
                      onTap: () => _openVerifiedOnly(context, app, me),
                    ),
                  ],
                ),

                // ---------- الفريق ----------
                A2ZSettingsGroup(
                  icon: Icons.groups_rounded,
                  title: 'الفريق',
                  subtitle: 'الموظفون وصلاحياتهم والورديات',
                  tiles: [
                    A2ZSettingsTile(
                      icon: Icons.badge_outlined,
                      title: 'الموظفون والصلاحيات',
                      subtitle: 'صلاحيات مستقلة لكل موظف: المبيعات، التحويل، السحب، التسوية',
                      badge: countAr(staff.length, one: 'موظف واحد', two: 'موظفان', few: 'موظفين', many: 'موظفاً'),
                      onTap: push(MerchantStaffView(initialStoreId: primaryStore?.id)),
                    ),
                    A2ZSettingsTile(
                      icon: Icons.person_add_alt_1_rounded,
                      title: 'إضافة موظف',
                      subtitle: 'إنشاء حساب بمسمى وظيفي وصلاحيات عمليات محددة',
                      onTap: () => _addStaff(context, stores),
                    ),
                    A2ZSettingsTile(
                      icon: Icons.menu_book_outlined,
                      title: 'الورديات والعهدة',
                      subtitle: 'فتح وردية، جرد الدرج، تسليم المناوب وإغلاق الوردية',
                      onTap: push(const MerchantShiftHandoverView()),
                    ),
                    // v16.50: دمج شاشات الخادم في مجموعاتها الطبيعية بدل مجموعة منفصلة
                    if (app.hasServerSession)
                      A2ZSettingsTile(
                        icon: Icons.business_rounded,
                        title: 'الفروع والمراكز',
                        subtitle: 'عرض شجرتك وأرصدتها — فتح فرع تحت مركزك',
                        onTap: push(const MerchantBranchesView()),
                      ),
                  ],
                ),
                if (staff.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                    child: Text('أعضاء الفريق الحاليون', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: A2Z.inkSoftOf(context))),
                  ),
                  ...staff.map((s) => _StaffCard(s: s, onRemove: () => _removeStaffRole(context, app, s))),
                  const SizedBox(height: 22),
                ],

                // ---------- المال ----------
                A2ZSettingsGroup(
                  icon: Icons.account_balance_wallet_rounded,
                  title: 'المال',
                  subtitle: 'المحفظة • التسويات • الموردون • تحليلات المبيعات',
                  tiles: [
                    A2ZSettingsTile(
                      icon: Icons.account_balance_wallet_outlined,
                      title: 'محفظة النشاط التجاري',
                      subtitle: 'رصيد المركز: ${Money.fmt(primaryStore!.balance, withSymbol: true)} • سداد الموردين وتوريد الفروع',
                      onTap: onGoTab == null ? null : () => onGoTab!(3),
                    ),
                    A2ZSettingsTile(
                      icon: Icons.receipt_long_rounded,
                      title: 'التسويات اليومية وسحب الأرباح',
                      subtitle: 'مطابقة أرصدة الفروع • تسوية المبيعات • تمويل المركز',
                      onTap: push(const MerchantReportsSettlementsView()),
                    ),
                    A2ZSettingsTile(
                      icon: Icons.send_to_mobile_rounded,
                      title: 'طلب تسوية وسحب أرباح',
                      subtitle: 'تحويل إلى بنك / محفظة إلكترونية / وكيل صرافة — يراجعه المالية',
                      onTap: () => _showRequestPayoutDialog(context, app, primaryStore),
                    ),
                    A2ZSettingsTile(
                      icon: Icons.handshake_outlined,
                      title: 'الموردون والتوريدات',
                      subtitle: 'سداد الموردين • توريد مبيعات الفروع للمركز • طلبات السحب',
                      onTap: push(const MerchantSuppliersPayoutsView()),
                    ),
                    A2ZSettingsTile(
                      icon: Icons.local_shipping_rounded,
                      title: 'التوريد من الفرع للمركز والمشتريات',
                      subtitle: 'طلب توريد • موافقة مسؤول الصندوق • تحديث أرصدة الفروع',
                      onTap: push(const MerchantSupplyProcurementView()),
                    ),
                    A2ZSettingsTile(
                      icon: Icons.analytics_outlined,
                      title: 'تحليلات المبيعات',
                      subtitle: 'إجمالي المبيعات وصافي الأرباح وتوزيع طرق الدفع',
                      onTap: push(MerchantSalesAnalyticsView(initialStoreId: primaryStore.id)),
                    ),
                    // v16.50: عمليات الموردين الخادمية داخل قسم المال
                    if (app.hasServerSession) ...[
                      A2ZSettingsTile(
                        icon: Icons.list_alt_outlined,
                        title: 'أوامر الشراء',
                        subtitle: 'طلبات الشراء من الموردين بإنشاء ومراجعة واستلام',
                        onTap: push(const MerchantPurchaseOrdersView()),
                      ),
                      A2ZSettingsTile(
                        icon: Icons.receipt_long_outlined,
                        title: 'فواتير الموردين',
                        subtitle: 'إصدار الفواتير وسدادها بقيد مالي موثق',
                        onTap: push(const MerchantSupplierInvoicesView()),
                      ),
                      A2ZSettingsTile(
                        icon: Icons.alt_route_rounded,
                        title: 'توريد مبيعات الفروع',
                        subtitle: 'طلب توريد رصيد الفرع للمركز بموافقة مسؤول الصندوق',
                        onTap: push(const MerchantSupplyWorkspaceView()),
                      ),
                      A2ZSettingsTile(
                        icon: Icons.undo_rounded,
                        title: 'الاسترداد والتغذية',
                        subtitle: 'تحصيل بموافقة العميل • تغذية جيب عميل من رصيد الفرع',
                        onTap: push(const MerchantRefundsView()),
                      ),
                    ],
                  ],
                ),
                FutureBuilder<List<StorePayoutRequest>>(
                    future: app.repo.storePayoutRequests(storeId: primaryStore.id),
                    builder: (ctx, snapR) {
                      final reqs = snapR.data ?? [];
                      if (reqs.isEmpty) return const SizedBox.shrink();
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                            child: Text('طلبات السحب السابقة', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: A2Z.inkSoftOf(context))),
                          ),
                          ...reqs.map((r) => Card(
                                margin: const EdgeInsets.only(bottom: 8),
                                child: ListTile(
                                  dense: true,
                                  leading: Icon(
                                    r.payoutMethod == 'WALLET' ? Icons.phone_android : (r.payoutMethod == 'AGENT' ? Icons.local_atm : Icons.account_balance),
                                    color: A2Z.brandTextOf(context),
                                    size: 22,
                                  ),
                                  title: Text('طلب تسوية ${Money.fmt(r.amount, withSymbol: true)}', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: A2Z.inkOf(context))),
                                  subtitle: Text('${r.bankName} • ${r.accountIban}', style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context))),
                                  trailing: StatusChip(
                                    r.status == 'APPROVED' ? 'تم الصرف' : (r.status == 'REJECTED' ? 'مرفوض' : 'قيد التدقيق'),
                                    tone: r.status == 'APPROVED' ? 'ok' : (r.status == 'REJECTED' ? 'bad' : 'warn'),
                                    small: true,
                                  ),
                                ),
                              )),
                          const SizedBox(height: 14),
                        ],
                      );
                    },
                  ),

                // ---------- العمليات ----------
                A2ZSettingsGroup(
                  icon: Icons.receipt_long_rounded,
                  title: 'العمليات',
                  subtitle: 'الطلبات • المنتجات • المخزن • التوصيل • العروض • الإعلانات',
                  tiles: [
                    A2ZSettingsTile(
                      icon: Icons.receipt_long_outlined,
                      title: 'الطلبات والمطبخ',
                      subtitle: 'تأكيد الطلبات، إسناد الكابتن، وشاشة المطبخ',
                      badge: pendingOrders > 0 ? '$pendingOrders بانتظار التأكيد' : null,
                      onTap: onGoTab == null ? null : () => onGoTab!(1),
                    ),
                    A2ZSettingsTile(
                      icon: Icons.restaurant_menu_rounded,
                      title: 'المنتجات والتسعير',
                      subtitle: 'شرائح الأسعار، الوحدات، الباركود والعروض والقسائم',
                      onTap: onGoTab == null ? null : () => onGoTab!(2),
                    ),
                    A2ZSettingsTile(
                      icon: Icons.local_shipping_outlined,
                      title: 'التوصيل',
                      subtitle: 'سياسة التوصيل، أسطول الكباتن والطلبات الجارية',
                      onTap: push(MerchantDeliveryManagementView(store: primaryStore)),
                    ),
                    A2ZSettingsTile(
                      icon: Icons.local_offer_outlined,
                      title: 'العروض الترويجية',
                      subtitle: 'عروض تظهر للمتسوقين في السوق',
                      onTap: push(MerchantPromotionsOffersView(storeId: primaryStore.id)),
                    ),
                    A2ZSettingsTile(
                      icon: Icons.confirmation_number_outlined,
                      title: 'الكوبونات والخصومات',
                      subtitle: 'أكواد خصم خاصة بعملائك',
                      onTap: push(MerchantCouponsManagementView(storeId: primaryStore.id)),
                    ),
                    // v16.20 — الإعلانات بالنقاط: صفحة كاملة بالمحفظة والإعلانات
                    A2ZSettingsTile(
                      icon: Icons.campaign_rounded,
                      title: 'الإعلانات بالنقاط',
                      subtitle: 'محفظة النقاط وإعلانات بميزان النطاق والمدة',
                      onTap: push(MerchantAdsPointsView(storeId: primaryStore.id, storeName: primaryStore.name)),
                    ),
                    A2ZSettingsTile(
                      icon: Icons.tune_rounded,
                      title: 'الإضافات والتخصيص',
                      subtitle: 'خيارات إضافية تظهر للعميل عند الطلب (حجم، صوص، تغليف)',
                      onTap: push(MerchantModifiersView(storeId: primaryStore.id)),
                    ),
                    // v16.50: إدارة القائمة الخادمية داخل العمليات
                    if (app.hasServerSession) ...[
                      A2ZSettingsTile(
                        icon: Icons.inventory_2_outlined,
                        title: 'المنتجات والمسودات',
                        subtitle: 'القائمة الكاملة • محرر المنتجات • مسودات ١-٢-٣ • التسعير',
                        onTap: push(const ServerProductsView()),
                      ),
                      A2ZSettingsTile(
                        icon: Icons.dashboard_outlined,
                        title: 'الأقسام والفئات',
                        subtitle: 'أقسام القائمة بترتيبها المحفوظ + فئات المنتجات',
                        onTap: push(const MerchantCategoriesView(initialStoreId: null)),
                      ),
                      A2ZSettingsTile(
                        icon: Icons.warehouse_rounded,
                        title: 'مواقع المخزون والجرد',
                        subtitle: 'سجل المواقع • الجرد الفعلي بالعد والاعتماد • توزيع الأصناف',
                        onTap: push(const MerchantInventoryLocationsView()),
                      ),
                      A2ZSettingsTile(
                        icon: Icons.chat_rounded,
                        title: 'خصم المحادثة الموثق',
                        subtitle: 'سعر خاص لزبون عبر خيط المتجر — 48 ساعة وحد استخدام واحد',
                        onTap: push(const MerchantChatDiscountView()),
                      ),
                    ],
                  ],
                ),

                // ---------- طلبات الاسترداد ----------
                if (consents.isNotEmpty)
                  A2ZSettingsGroup(
                    icon: Icons.undo_rounded,
                    title: 'طلبات الاسترداد',
                    subtitle: 'لا يُعاد مبلغ إلا بموافقة العميل',
                    tiles: [
                      for (final rc in consents)
                        A2ZSettingsTile(
                          icon: Icons.undo_rounded,
                          title: '${Money.fmt(rc.amount, withSymbol: true)} — ${rc.note}',
                          subtitle: Dates.ago(rc.createdAt),
                          trailing: StatusChip(
                            rc.status == 'PENDING' ? 'بانتظار العميل' : (rc.status == 'APPROVED' ? 'نُفذ' : 'رُفض'),
                            tone: rc.status == 'PENDING' ? 'warn' : (rc.status == 'APPROVED' ? 'ok' : 'bad'),
                            small: true,
                          ),
                        ),
                    ],
                  ),
              ],
            );
          },
        ),

        // ============ الإعدادات العامة المشتركة (ثيم، إشعارات، تبديل البوابة، دعم، خروج) ============
        const A2ZCommonSettings(portalLabel: 'التاجر'),
        const A2ZVersionFooter(),
      ],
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
      toast(context, 'أُزيل دور الموظف من ${s.storeName.isNotEmpty ? s.storeName : "المركز الرئيسي"}');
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
    toast(context, 'عذراً، صلاحية السحب البنكي مقتصرة على مالك المنشأة أو المفوضين بالسحب ', error: true);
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
      barrierLabel: 'إغلاق',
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
        const Text('طلب تسوية وسحب أرباح المتجر ', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 17), textAlign: TextAlign.center),
                const SizedBox(height: 6),
                Text('الرصيد التشغيلي المتاح للفرع: ${Money.fmt(store.balance, withSymbol: true)}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: A2Z.royalBlue), textAlign: TextAlign.center),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: ValueKey('payout-method-$payoutMethod'),
                  initialValue: payoutMethod,
                  isExpanded: true,
                  borderRadius: BorderRadius.circular(14),
                  decoration: InputDecoration(
                    labelText: 'طريقة السحب',
                    prefixIcon: const Icon(Icons.payments_rounded),
                    filled: true,
                    fillColor: A2Z.softBgOf(context),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  items: [
                    DropdownMenuItem(
                      value: 'BANK',
                      child: Row(children: [
                        const Icon(Icons.account_balance, size: 17),
                        const SizedBox(width: 8),
                        const Expanded(child: Text('حساب بنكي')),
                      ]),
                    ),
                    DropdownMenuItem(
                      value: 'WALLET',
                      child: Row(children: [
                        const Icon(Icons.phone_android, size: 17),
                        const SizedBox(width: 8),
                        const Expanded(child: Text('محفظة إلكترونية ')),
                      ]),
                    ),
                    DropdownMenuItem(
                      value: 'AGENT',
                      child: Row(children: [
                        const Icon(Icons.local_atm, size: 17),
                        const SizedBox(width: 8),
                        const Expanded(child: Text('وكيل صرافة ')),
                      ]),
                    ),
                  ],
                  onChanged: (v) {
                    if (v == null) return;
                    setDialogState(() => payoutMethod = v);
                  },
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
         child: const Text('إرسال طلب التسوية للإدارة المالية '),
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
      barrierLabel: 'إغلاق',
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: Container(
            padding: const EdgeInsets.all(20),
            constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.88),
            child: ListView(
              children: [
                const Text('إضافة عضو فريق وتحديد الصلاحيات', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 17), textAlign: TextAlign.center),
                const SizedBox(height: 4),
                Text('الصلاحيات المالية مستقلة تماماً عن المسمى الوظيفي الإداري', style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context)), textAlign: TextAlign.center),
                const SizedBox(height: 14),
                TextField(controller: name, decoration: const InputDecoration(labelText: 'اسم الموظف *')),
                const SizedBox(height: 10),
                TextField(controller: phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'رقم هاتفه للدخول *')),
                const SizedBox(height: 10),
                TextField(controller: pass, obscureText: true, decoration: const InputDecoration(labelText: 'كلمة مرور مؤقتة (≥ 6 خانات) *')),
                const SizedBox(height: 12),
                const Text('الدور الوظيفي:', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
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
                Text('صلاحيات العمليات المستقلة (مربعات اختيار مستقلة):', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5, color: A2Z.brandTextOf(context))),
                const SizedBox(height: 6),
                CheckboxListTile(
                  dense: true,
         title: const Text('الاطلاع على المبيعات والطلبات ', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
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
                  title: const Text('طلب السحب البنكي للأرباح', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                  subtitle: Text('سحب أرباح المتجر للحساب البنكي الخارجي', style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context))),
                  value: canWalletWithdraw,
                  onChanged: (v) => setS(() => canWalletWithdraw = v ?? false),
                  controlAffinity: ListTileControlAffinity.leading,
                  contentPadding: EdgeInsets.zero,
                ),
                CheckboxListTile(
                  dense: true,
         title: const Text('التسوية اليومية وإغلاق الوردية ', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                  subtitle: Text('تأكيد جرد النقدية وإغلاق درج الكاشير في نهاية الوردية', style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context))),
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
           toast(context, 'أُنشئ حساب الموظف بنجاح وحُفظت صلاحياته ');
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
         child: const Text('تأكيد إنشاء الحساب وتعيين الصلاحيات '),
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
    // ألوان واعية بالثيم: الصلاحية الممنوحة خضراء، وغير الممنوحة بلون محايد مقروء ليلاً ونهاراً
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: active ? A2Z.okSoftOf(context) : A2Z.softBgOf(context),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: active ? A2Z.okOf(context).withValues(alpha: 0.35) : A2Z.lineOf(context)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: active ? A2Z.okOf(context) : A2Z.ink3Of(context)),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: active ? FontWeight.w600 : FontWeight.w500,
              color: active ? A2Z.okOf(context) : A2Z.ink3Of(context),
            ),
          ),
        ],
      ),
    );
  }
}

/// كرت موظف داخل إعدادات التاجر — نفس بيانات كرت "فريقي" السابق (الدور، الفرع، الصلاحيات، إزالة الدور)
class _StaffCard extends StatelessWidget {
  final StaffMemberInfo s;
  final VoidCallback? onRemove;
  const _StaffCard({required this.s, this.onRemove});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: cs.outline)),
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
                      Text(s.name, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5, color: A2Z.inkOf(context)), maxLines: 1, overflow: TextOverflow.ellipsis),
                      Text(
                        '${Roles.labels[s.roleType] ?? s.roleType} • ${s.phone} • ${s.storeName.isNotEmpty ? s.storeName : "المركز الرئيسي"}',
                        style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context)),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                if (onRemove != null)
                  PopupMenuButton<String>(
                    tooltip: 'خيارات الموظف',
                    icon: Icon(Icons.more_vert_rounded, size: 20, color: A2Z.inkSoftOf(context)),
                    onSelected: (v) {
                      if (v == 'remove') onRemove!();
                    },
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        value: 'remove',
                        child: Text('إزالة الدور', style: TextStyle(color: A2Z.destructiveOf(context), fontWeight: FontWeight.w700)),
                      ),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: 8),
            const Divider(height: 1),
            const SizedBox(height: 8),
            // v16.46.5 (QA r2-08): كانت الأشرطة الأربع تُعرض كلها (الممنوطة
            // منها بخلفية خضراء والباقية محايدة) فتقرأها عين التاجر «كل
            // الصلاحيات ممنوحة» رغم أنه منح اثنتين فقط. الآن: الممنوحة فقط —
            // وبلا أي صلاحية مالية يُعلن ذلك صراحة بدل صف فارغ.
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                if (s.canViewSales) _PermissionBadge(label: 'المبيعات والطلبات', active: true, icon: Icons.storefront),
                if (s.canWalletTransfer) _PermissionBadge(label: 'التحويل', active: true, icon: Icons.swap_horiz),
                if (s.canWalletWithdraw) _PermissionBadge(label: 'السحب البنكي', active: true, icon: Icons.account_balance),
                if (s.canSettlement) _PermissionBadge(label: 'التسوية والإقفال', active: true, icon: Icons.balance),
                if (!s.canViewSales && !s.canWalletTransfer && !s.canWalletWithdraw && !s.canSettlement)
                  Text('لا صلاحيات مالية ممنوحة لهذا الموظف', style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context))),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// ترويسة حساب التاجر في الإعدادات — تقرأ رصيد المركز/الفرع المختار من المستودع
class _MerchantProfileHeader extends StatelessWidget {
  final User me;
  final int? activeStoreId;
  const _MerchantProfileHeader({required this.me, this.activeStoreId});

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    return FutureBuilder<List<Store>>(
      future: app.repo.myStores(me.id),
      builder: (context, snap) {
        final stores = snap.data ?? <Store>[];
        Store? store;
        if (stores.isNotEmpty) {
          // v16.46.5 (QA r2-20): سياق المجمّع يعرض رصيد المركز الرئيسي (سجل HQ)
          store = stores.where((s) => s.id == activeStoreId).firstOrNull ?? hqStoreOf(stores);
        }
        final String? balanceLine = store == null
            ? null
            : 'رصيد ${store.isBranch ? "الفرع" : "المركز"}: ${Money.fmt(store.balance, withSymbol: true)}';
        final roleLabel = stores.isEmpty
            ? 'تاجر'
            : (stores.length > 1 ? 'مالك نشاط بـ ${countAr(stores.length, one: 'فرع واحد', two: 'فرعين', few: 'فروع', many: 'فرعاً')}' : 'مالك نشاط تجاري');
        return A2ZProfileHeader(
          name: me.name,
          phone: me.phone,
          avatar: me.avatar,
          roleLabel: roleLabel,
          kyc: me.kyc,
          balanceLine: balanceLine,
          onTap: () => showCommercialVerificationSheet(context, app, me),
        );
      },
    );
  }
}

