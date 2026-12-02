// ============================================================
// A2Z HORIZON — تبويب «الخدمات» (v16.9.1 — REQ العميل)
// يُفتح من زر «المزيد» في الشاشة الرئيسية — ثلاثة تبويبات:
// الخدمات (تخصيص العملات + المالية + التسوق) • العائلة • حسابي
// زر «ترتيب الخدمات بالسحب» داخل تبويب الخدمات أسفل الشبكات
// (انتقل من أعلى الصفحة — أعلى الصفحة نظيفة الآن)
// — «الاسترداد» له زر مختصر داخل بطاقة المستخدم أصلاً
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/theme.dart';
import '../../state/app_state.dart';
import '../common/join_flow_sheet.dart';
import '../common/picker_sheet.dart';
import '../common/widgets.dart';
import 'payment_methods_page.dart';
import 'vouchers_page.dart';
import 'gift_basket_page.dart';
import 'pfo_page.dart';
import '../notifications_screen.dart';
import 'customer_account_view.dart';
import 'customer_life_pages.dart';
import 'customer_wallet_pages.dart';
import 'customer_exchange_gift_view.dart';
import 'customer_topup_hub_view.dart';
import 'customer_family_pockets_view.dart';
import 'customer_ops.dart';
import 'customer_split_bill_view.dart';
import 'funding_hub.dart';
import 'agent_request_sheets.dart';
import 'redeem_requests_page.dart';
// v16.9 — مكتمل تقرير المحافظ اليمنية
import 'customer_sada_requests_page.dart';
import 'customer_limits_hub_page.dart';
import 'customer_devices_page.dart';
import 'customer_tutorials_page.dart';
import 'customer_privacy_account_page.dart';
import 'customer_cash_code_page.dart';
import 'customer_offline_sms_sheet.dart';
// v16.7 — خدمات الهندسة العكسية للمحافظ اليمنية
import 'customer_money_boxes_page.dart';
import 'customer_expenses_page.dart';
import 'customer_virtual_card_page.dart';
import 'customer_loyalty_page.dart';
import 'customer_airtime_advance_page.dart';

/// بلاطة خدمة شبكية — الهوية الرسمية: أيقونة في صندوق ملوّن + عنوان + سطر فرعي
class ServiceGridTile extends StatelessWidget {
  final IconData icon;
  final Color tint;
  final String label;
  final String? sub;
  final VoidCallback onTap;

  const ServiceGridTile({
    super.key,
    required this.icon,
    required this.tint,
    required this.label,
    this.sub,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: cs.outline.withValues(alpha: 0.7)),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: tint.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(13),
                ),
                alignment: Alignment.center,
                child: Icon(icon, size: 22, color: tint),
              ),
              const SizedBox(height: 8),
              Flexible(
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'A2Z',
                    fontSize: 11.5,
                    fontWeight: FontWeight.w900,
                    color: cs.onSurface,
                    height: 1.25,
                  ),
                ),
              ),
              if (sub != null && sub!.isNotEmpty) ...[
                const SizedBox(height: 3),
                Flexible(
                  child: Text(
                    sub!,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'A2Z',
                      fontSize: 9.5,
                      color: cs.onSurfaceVariant,
                      height: 1.3,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// عنوان قسم داخل صفحة الخدمات — نفس لغة التصميم (شريط لوني + عنوان)
class ServicesSectionHead extends StatelessWidget {
  final String title;
  const ServicesSectionHead(this.title, {super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 8),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 16,
            decoration: BoxDecoration(
              color: cs.primary,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            title,
            style: TextStyle(
              fontFamily: 'A2Z',
              fontSize: 14,
              fontWeight: FontWeight.w900,
              color: cs.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}

class CustomerServicesView extends StatefulWidget {
  /// تُستدعى للانتقال إلى تبويب السوق (0-رئيسية 1-سوق 2-أنشطة) —
  /// تُغلق صفحة «المزيد» وتُبدّل التبويب في البوابة
  final VoidCallback? onOpenMarket;

  const CustomerServicesView({super.key, this.onOpenMarket});

  @override
  State<CustomerServicesView> createState() => _CustomerServicesViewState();
}

class _CustomerServicesViewState extends State<CustomerServicesView> {
  String _q = '';
  // v16.9: ترتيب الخدمات بالسحب (نمط محفظتي) — ترتيب محفوظ محلياً
  List<String> _order = [];

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      if (!mounted) return;
      setState(() {
        _order = p.getStringList('a2z_services_order') ?? [];
      });
    });
  }

  Future<void> _saveOrder(List<String> order) async {
    setState(() => _order = order);
    final p = await SharedPreferences.getInstance();
    await p.setStringList('a2z_services_order', order);
  }

  /// إعادة ترتيب البلاطات حسب الترتيب المحفوظ (الغير مذكور يحفظ ترتيبه الأصلي)
  List<Widget> _sortedTiles(List<Widget> tiles) {
    if (_order.isEmpty) return tiles;
    int rank(Widget w, int fallback) {
      if (w is ServiceGridTile) {
        final i = _order.indexOf(w.label);
        if (i >= 0) return i;
      }
      return 100000 + fallback;
    }
    final indexed = tiles.asMap().entries.toList();
    indexed.sort((a, b) => rank(a.value, a.key).compareTo(rank(b.value, b.key)));
    return indexed.map((e) => e.value).toList();
  }

  /// ورقة ترتيب الخدمات بالسحب — ReorderableListView مع حفظ فوري
  Future<void> _openReorderSheet(BuildContext context, List<String> labels) async {
    if (labels.length < 2) return;
    final items = List<String>.from(labels);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.75),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
        decoration: BoxDecoration(
          color: Theme.of(ctx).colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Icon(Icons.swap_vert_rounded, size: 20, color: Theme.of(ctx).colorScheme.primary),
                const SizedBox(width: 8),
                Text('ترتيب الخدمات بالسحب', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: A2Z.inkOf(ctx))),
                const Spacer(),
                TextButton(
                  onPressed: () {
                    _saveOrder(items);
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content: Text('حُفظ ترتيب خدماتك — سيبقى ثابتاً بعد كل فتح', style: TextStyle(fontWeight: FontWeight.w700)),
                      behavior: SnackBarBehavior.floating,
                    ));
                  },
                  child: const Text('حفظ', style: TextStyle(fontWeight: FontWeight.w900)),
                ),
              ],
            ),
            Text('اسحب أي خدمة وأفلتها في المكان الذي تريده — نمط محفظتي', style: TextStyle(fontSize: 11, color: A2Z.ink3Of(ctx))),
            const SizedBox(height: 8),
            Flexible(
              child: ReorderableListView.builder(
                shrinkWrap: true,
                itemCount: items.length,
                onReorder: (oldIndex, newIndex) {
                  setState(() {});
                  if (newIndex > oldIndex) newIndex--;
                  final moved = items.removeAt(oldIndex);
                  items.insert(newIndex, moved);
                },
                itemBuilder: (ctx, i) => Container(
                  key: ValueKey('svc_$i-${items[i]}'),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                  child: Row(
                    children: [
                      Icon(Icons.drag_handle_rounded, size: 18, color: A2Z.ink3Of(ctx)),
                      const SizedBox(width: 8),
                      Expanded(child: Text(items[i], style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: A2Z.inkOf(ctx)))),
                      Text('${i + 1}', style: TextStyle(fontSize: 11, color: A2Z.ink3Of(ctx))),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // تعريف الخدمة: تُفلتر بالبحث ثم تُرسم في شبكات حسب الأقسام
  bool _match(String label, String sub) {
    final q = normalizeArabic(_q.trim());
    if (q.isEmpty) return true;
    return normalizeArabic(label).contains(q) || normalizeArabic(sub).contains(q);
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final me = app.me;
    if (me == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    // ---------- المالية ----------
    final finance = <Widget>[
      if (_match('تغذية الحساب إيداع رصيد وكيل بنك محفظة', ''))
        ServiceGridTile(
          icon: Icons.add_card_rounded,
          tint: const Color(0xFF059669),
          label: 'تغذية الحساب',
          sub: 'وكيل • بنك • محفظة',
          onTap: () => showFundingHubSheet(context),
        ),
      if (_match('استرداد نقدي وكيل', ''))
        ServiceGridTile(
          icon: Icons.storefront_rounded,
          tint: const Color(0xFFC2410C),
          label: 'استرداد عبر وكيل',
          sub: 'نقداً بيد اليد',
          onTap: () => showAgentRefundRequestSheet(context),
        ),
      if (_match('استرداد بنك محفظة تحويل', ''))
        ServiceGridTile(
          icon: Icons.account_balance_rounded,
          tint: const Color(0xFF0F766E),
          label: 'استرداد لبنك/محفظة',
          sub: 'بعد اعتماد الإدارة',
          onTap: () => showRedeemRequestSheet(context),
        ),
      if (_match('طلباتي الوكلاء متابعة إلغاء', ''))
        ServiceGridTile(
          icon: Icons.playlist_add_check_rounded,
          tint: A2Z.primary,
          label: 'طلباتي لدى الوكلاء',
          sub: 'متابعة وإلغاء',
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MyAgentRequestsPage())),
        ),
      if (_match('مطالبات إيداع سجل تتبع', ''))
        ServiceGridTile(
          icon: Icons.history_edu_rounded,
          tint: A2Z.primary,
          label: 'مطالباتي السابقة',
          sub: 'تتبع الحالة',
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RedeemAndDepositsPage())),
        ),
      if (_match('إهداء عيدية مظروف هدية', ''))
        ServiceGridTile(
          icon: Icons.card_giftcard_rounded,
          tint: const Color(0xFFB45309),
          label: 'إهداء وعيدية',
          sub: 'مظروف فوري',
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CustomerExchangeGiftView(initialTab: 1))),
        ),
      if (_match('تبديل عملات صرافة عملة', ''))
        ServiceGridTile(
          icon: Icons.currency_exchange_rounded,
          tint: const Color(0xFFB45309),
          label: 'تبديل العملات',
          sub: 'صرافة فورية',
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CustomerExchangeGiftView(initialTab: 0))),
        ),
      if (_match('نقاط مكافآت استبدال ولاء', ''))
        ServiceGridTile(
          icon: Icons.stars_rounded,
          tint: const Color(0xFF7C3AED),
          label: 'استبدال النقاط',
          sub: 'نقاط لنقد',
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CustomerExchangeGiftView(initialTab: 2))),
        ),
      if (_match('نقاط مستويات ولاء برونزي فضي ذهبي', ''))
        ServiceGridTile(
          icon: Icons.workspace_premium_rounded,
          tint: const Color(0xFFB45309),
          label: 'النقاط والمستويات',
          sub: 'برونزي ← بلاتيني',
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LoyaltyPage())),
        ),
      if (_match('حصالة ادخار هدف saving وفرات', ''))
        ServiceGridTile(
          icon: Icons.savings_rounded,
          tint: const Color(0xFF0F766E),
          label: 'حصالات الإدخار',
          sub: 'ادخر لهدفك',
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MoneyBoxesPage())),
        ),
      // v16.8 (REQ العميل): إدارة المصروفات — تسجيل وتصنيف وموازنة شهرية
      if (_match('مصروف expenses إدارة موازنة categories', ''))
        ServiceGridTile(
          icon: Icons.pie_chart_rounded,
          tint: const Color(0xFF7C2D12),
          label: 'إدارة المصروفات',
          sub: 'سجّل واتبع موازنتك',
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CustomerExpensesPage())),
        ),
      // ============================================================
      // v16.9 — مكتمل تقرير المحافظ اليمنية (خدمات جديدة)
      // ============================================================
      if (_match('طلب سداد جمع أموال مطالبة جماعية فردية', ''))
        ServiceGridTile(
          icon: Icons.request_quote_rounded,
          tint: const Color(0xFF0E7490),
          label: 'طلب سداد',
          sub: 'مطالبة فردية أو جماعية',
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CustomerSadaRequestsPage())),
        ),
      if (_match('حدودي سقوف حدود limits استهلاك', ''))
        ServiceGridTile(
          icon: Icons.speed_rounded,
          tint: const Color(0xFF15803D),
          label: 'حدودي وسقوف حسابي',
          sub: 'شاهد استهلاكك اليومي',
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CustomerLimitsHubPage())),
        ),
      if (_match('استرداد نقدي كود وكيل صراف cash code', ''))
        ServiceGridTile(
          icon: Icons.local_atm_rounded,
          tint: const Color(0xFFB45309),
          label: 'الاسترداد النقدي بالكود',
          sub: 'كود آمن للوكيل — 6 ساعات',
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CustomerCashCodePage())),
        ),
      if (_match('أجهزتي أجهزة موثوقة devices جهاز', ''))
        ServiceGridTile(
          icon: Icons.devices_rounded,
          tint: const Color(0xFF334155),
          label: 'أجهزتي الموثوقة',
          sub: 'حد 3 أجهزة برمز تفعيل',
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CustomerDevicesPage())),
        ),
      if (_match('دروس فيديو تعليم tutorials شروحات', ''))
        ServiceGridTile(
          icon: Icons.ondemand_video_rounded,
          tint: const Color(0xFF7C3AED),
          label: 'الدروس بالفيديو',
          sub: 'تعلّم كل خدمة بدقائق',
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CustomerTutorialsPage())),
        ),
      if (_match('خصوصية رقم بديل alias حذف حساب حسابي', ''))
        ServiceGridTile(
          icon: Icons.privacy_tip_rounded,
          tint: const Color(0xFF1D4ED8),
          label: 'الخصوصية والحساب',
          sub: 'الرقم البديل + حذف الحساب',
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CustomerPrivacyAccountPage())),
        ),
      if (_match('بدون نت أوفلاين طوارئ رسالة sms offline', ''))
        ServiceGridTile(
          icon: Icons.portable_wifi_off_rounded,
          tint: const Color(0xFF92400E),
          label: 'الوضع بدون نت (SMS)',
          sub: 'رسالة طوارئ موحدة — نمط كاش ONE',
          onTap: () => showOfflineSmsSheet(context),
        ),
      if (_match('بطاقة افتراضية فيزا اونلاين virtual', ''))
        ServiceGridTile(
          icon: Icons.credit_card_rounded,
          tint: const Color(0xFF334155),
          label: 'البطاقة الافتراضية',
          sub: 'شراء وتسوق أونلاين',
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const VirtualCardPage())),
        ),
      if (_match('سلفة شحن دفعة مقدمة advance قرض صغير', ''))
        ServiceGridTile(
          icon: Icons.bolt_rounded,
          tint: const Color(0xFF92400E),
          label: 'سلفة الشحن',
          sub: 'اشحن الآن وسدد لاحقاً',
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AirtimeAdvancePage())),
        ),
      if (_match('تقسيم فاتورة جماعي دفع', ''))
        ServiceGridTile(
          icon: Icons.call_split_rounded,
          tint: A2Z.primary,
          label: 'تقسيم الفاتورة',
          sub: 'دفع جماعي',
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CustomerSplitBillView())),
        ),
      if (_match('رمز تفويض نقطة بيع pos', ''))
        ServiceGridTile(
          icon: Icons.point_of_sale_rounded,
          tint: const Color(0xFF0F766E),
          label: 'رمز POS',
          sub: 'دفع عند الكاشير',
          onTap: () => showPosAuthSheet(context),
        ),
      if (_match('ضمان مالي معلق p2p معاملة', ''))
        ServiceGridTile(
          icon: Icons.shield_rounded,
          tint: const Color(0xFF047857),
          label: 'الضمان المالي',
          sub: 'P2P Escrow',
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const EscrowPage())),
        ),
      // النظام المالي الموسع (REQ العميل 2/12)
      if (_match('وسائل الدفع محفظة بنك بطاقة حسابات', ''))
        ServiceGridTile(
          icon: Icons.credit_card_rounded,
          tint: const Color(0xFF7C3AED),
          label: 'وسائل الدفع',
          sub: 'محفظة • بنك • بطاقة',
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PaymentMethodsPage())),
        ),
      if (_match('قسائم قسيمة هدية تسويقية رمز', ''))
        ServiceGridTile(
          icon: Icons.local_offer_rounded,
          tint: const Color(0xFFDC2626),
          label: 'القسائم',
          sub: 'إهداء ورموز دفع',
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const VouchersPage())),
        ),
      if (_match('إهداء سلة مشتريات هدية تسوق توصيل', ''))
        ServiceGridTile(
          icon: Icons.shopping_basket_rounded,
          tint: const Color(0xFFB45309),
          label: 'إهداء سلة مشتريات',
          sub: 'هدية بقيمة محجوزة',
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const GiftBasketPage())),
        ),
      if (_match('الدفع عن الآخرين سقف طلب دفع', ''))
        ServiceGridTile(
          icon: Icons.volunteer_activism_rounded,
          tint: const Color(0xFF059669),
          label: 'الدفع عن الآخرين',
          sub: 'سقف وقائمة مسموح لهم',
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PayForOthersPage())),
        ),
    ];

    // ---------- التسوق والخدمات ----------
    final shopping = <Widget>[
      if (_match('السوق متجر تسوق طلبات', ''))
        ServiceGridTile(
          icon: Icons.storefront_rounded,
          tint: A2Z.primary,
          label: 'السوق والتسوق',
          sub: 'متاجر وطلبات',
          onTap: widget.onOpenMarket ?? () {},
        ),
      if (_match('شحن سداد رصيد باقات فواتير', ''))
        ServiceGridTile(
          icon: Icons.phone_android_rounded,
          tint: const Color(0xFF059669),
          label: 'الشحن والسداد',
          sub: 'رصيد وباقات وفواتير',
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CustomerTopupHubView())),
        ),
      if (_match('واي فاي كروت إنترنت فواتير', ''))
        ServiceGridTile(
          icon: Icons.wifi_rounded,
          tint: const Color(0xFF0F766E),
          label: 'شبكات الواي فاي',
          sub: 'كروت وشبكات',
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const BillsPage(initialCategory: 'إنترنت'))),
        ),
      if (_match('شحن تطبيقات ألعاب اشتراكات', ''))
        ServiceGridTile(
          icon: Icons.sports_esports_rounded,
          tint: const Color(0xFFB45309),
          label: 'شحن التطبيقات',
          sub: 'ألعاب واشتراكات',
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const BillsPage(initialCategory: 'ألعاب وتطبيقات'))),
        ),
      if (_match('ذهب فضة خزنة معادن', ''))
        ServiceGridTile(
          icon: Icons.workspace_premium_rounded,
          tint: A2Z.gold,
          label: 'الذهب والفضة',
          sub: 'خزنة المعادن',
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MetalsPage())),
        ),
      if (_match('امسح وادفع qr نقاط بيع', ''))
        ServiceGridTile(
          icon: Icons.qr_code_scanner_rounded,
          tint: A2Z.primary,
          label: 'امسح وادفع',
          sub: 'QR نقاط البيع',
          onTap: () => showQrPaymentDialog(context, phone: me.phone, name: me.name),
        ),
      if (_match('سجل العمليات قيود مالية', ''))
        ServiceGridTile(
          icon: Icons.receipt_long_rounded,
          tint: A2Z.primary,
          label: 'سجل العمليات',
          sub: 'قيود مالية',
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LedgerPage())),
        ),
    ];

    // ---------- العائلة ----------
    final family = <Widget>[
      if (_match('حساب عائلي مصروفات مخصصات', ''))
        ServiceGridTile(
          icon: Icons.family_restroom_rounded,
          tint: const Color(0xFFB45309),
          label: 'مصروفات العائلة',
          sub: 'مخصصات ورقابة',
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CustomerFamilyPocketsView())),
        ),
      if (_match('عائلة أفراد أبناء', ''))
        ServiceGridTile(
          icon: Icons.supervisor_account_rounded,
          tint: A2Z.primary,
          label: 'إدارة العائلة',
          sub: 'أفراد وصلاحيات',
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const FamilyPage())),
        ),
    ];

    // ---------- حسابي ----------
    final account = <Widget>[
      if (_match('توثيق هوية kyc سيلفي', ''))
        ServiceGridTile(
          icon: Icons.verified_user_rounded,
          tint: const Color(0xFF047857),
          label: 'توثيق الهوية',
          sub: 'رفع الحدود',
          onTap: () {
            final appNow = context.read<AppState>();
            final meNow = appNow.me;
            if (meNow == null) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: const Text('سجّل الدخول أولاً', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w700)),
                  backgroundColor: const Color(0xFF0A1F44),
                  behavior: SnackBarBehavior.floating,
                  duration: const Duration(seconds: 2),
                ),
              );
              return;
            }
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => CustomerKycScreen(
                  me: meNow,
                  onKycSubmitted: () async {
                    await appNow.refresh();
                  },
                ),
              ),
            );
          },
        ),
      if (_match('انضم نشاط تجار منشأة سجل', ''))
        ServiceGridTile(
          icon: Icons.store_mall_directory_rounded,
          tint: const Color(0xFFD97706),
          label: 'انضم بنشاطك',
          sub: 'سجّل منشأتك',
          onTap: () => JoinFlowSheet.show(context),
        ),
      // بعد حذف الدرج الجانبي: سداد الفواتير العام وموافقاتي هنا لضمان الوصول
      if (_match('سداد فواتير كهرباء ماء اتصالات', ''))
        ServiceGridTile(
          icon: Icons.receipt_long_rounded,
          tint: const Color(0xFF0E7490),
          label: 'سداد الفواتير',
          sub: 'كهرباء وماء واتصالات',
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const BillsPage())),
        ),
      if (_match('موافقاتي إذن موافقة صلاحيات', ''))
        ServiceGridTile(
          icon: Icons.fact_check_rounded,
          tint: const Color(0xFF7C3AED),
          label: 'موافقاتي',
          sub: 'الأذونات المعلّقة',
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ConsentsPage())),
        ),
      if (_match('إشعارات تنبيهات', ''))
        ServiceGridTile(
          icon: Icons.notifications_rounded,
          tint: A2Z.primary,
          label: 'الإشعارات',
          sub: '${app.unread} غير مقروءة',
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationsScreen())),
        ),
    ];

    // ---------- تخصيص عملات الحساب (v16.5 — REQ العميل) ----------
    // «تبديل عملات الجيوب الثلاثة تكون منفصل: جزئي أو كلي؛ وإضافة عملة
    // جديدة تكون لحالها — وهي تغيير عملة الجيب بعملة جديدة كلياً»
    final currencies = <Widget>[
      if (_match('تبديل جزئي كلي جيوب عملات صرافة', ''))
        ServiceGridTile(
          icon: Icons.swap_horiz_rounded,
          tint: const Color(0xFFB45309),
          label: 'تبديل بين الجيوب',
          sub: 'جزئي أو كلي — YER/SAR/USD',
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CustomerExchangeGiftView(initialTab: 0))),
        ),
      if (_match('إضافة عملة جديدة استبدال جيب يمني جديد قديم', ''))
        ServiceGridTile(
          icon: Icons.add_circle_outline_rounded,
          tint: const Color(0xFF059669),
          label: 'إضافة عملة جديدة',
          sub: 'استبدال عملة جيب كلياً — يمني جديد/قديم',
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CustomerExchangeGiftView(initialTab: 0))),
        ),
    ];

    List<String> labelsOf(List<Widget> tiles) => [
          for (final t in tiles)
            if (t is ServiceGridTile) t.label,
        ];

    // v16.9.1: تسميات خدمات تبويب «الخدمات» فقط — لورقة الترتيب بالسحب
    final servicesLabels = [
      ...labelsOf(_sortedTiles(currencies)),
      ...labelsOf(_sortedTiles(finance)),
      ...labelsOf(_sortedTiles(shopping)),
    ];

    Widget grid(String title, List<Widget> tiles) {
      if (tiles.isEmpty) return const SizedBox.shrink();
      final sorted = _sortedTiles(tiles);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ServicesSectionHead(title),
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 0.92,
            children: sorted,
          ),
        ],
      );
    }

    Widget noResults() => Padding(
          padding: const EdgeInsets.symmetric(vertical: 48),
          child: Column(
            children: [
              Icon(Icons.search_off_rounded, size: 44, color: A2Z.ink3Of(context)),
              const SizedBox(height: 12),
              Text(
                'لا توجد خدمة بهذا الاسم — جرّب كلمة أقصر',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'A2Z',
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: A2Z.ink3Of(context),
                ),
              ),
            ],
          ),
        );

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        backgroundColor: A2Z.bgOf(context),
        appBar: AppBar(
          // v16.9.1: الصفحة أصبحت «تبويب الخدمات» — يُفتح من زر «المزيد» في الشاشة الرئيسية
          // أعلى الصفحة نظيفة: زر الترتيب بالسحب انتقل داخل تبويب الخدمات
          title: const Text('الخدمات', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
          elevation: 0,
        ),
        body: Column(
          children: [
            // البحث الفوري مثبّت أعلى الجسم — يعمل على كل التبويبات الثلاثة
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
              child: TextField(
                onChanged: (v) => setState(() => _q = v),
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: 'ابحث عن خدمة… تغذية، إهداء، ذهب، عائلة، عملات',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _q.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () => setState(() => _q = ''),
                        ),
                  filled: true,
                  fillColor: A2Z.surfaceOf(context),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                ),
              ),
            ),
            // شريط التبويبات الثلاثة (نمط التطبيق الموحّد من الثيم)
            const TabBar(
              tabs: [
                Tab(text: 'الخدمات'),
                Tab(text: 'العائلة'),
                Tab(text: 'حسابي'),
              ],
            ),
            Expanded(
              child: TabBarView(
                children: [
                  // ===== تبويب الخدمات: تخصيص العملات + المالية + التسوق =====
                  SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (currencies.isEmpty && finance.isEmpty && shopping.isEmpty)
                          noResults()
                        else ...[
                          grid('تخصيص عملات الحساب', currencies),
                          grid('المالية والتحويلات', finance),
                          grid('التسوق والخدمات', shopping),
                          // v16.9.1: زر الترتيب بالسحب داخل تبويب الخدمات —
                          // أسفل الشبكات بدل أعلى الصفحة (REQ العميل)
                          const SizedBox(height: 16),
                          _ReorderPill(
                            labels: servicesLabels,
                            onOpen: () => _openReorderSheet(context, servicesLabels),
                          ),
                        ],
                      ],
                    ),
                  ),
                  // ===== تبويب العائلة =====
                  SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (family.isEmpty) noResults() else grid('العائلة', family),
                      ],
                    ),
                  ),
                  // ===== تبويب حسابي =====
                  SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (account.isEmpty) noResults() else grid('حسابي', account),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// v16.9.1: زر الترتيب بالسحب — حبة (Pill) رفيعة داخل تبويب «الخدمات»
// أسفل الشبكات بدل أيقونة أعلى الصفحة (REQ العميل)
class _ReorderPill extends StatelessWidget {
  final List<String> labels;
  final VoidCallback onOpen;

  const _ReorderPill({required this.labels, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    if (labels.length < 2) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    return Center(
      child: Material(
        color: cs.surface,
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          onTap: onOpen,
          borderRadius: BorderRadius.circular(22),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: cs.outline.withValues(alpha: 0.6)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.swap_vert_rounded, size: 16, color: cs.primary),
                const SizedBox(width: 7),
                Text(
                  'ترتيب الخدمات بالسحب',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: cs.onSurface),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
