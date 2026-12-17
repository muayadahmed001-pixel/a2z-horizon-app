// ============================================================
// A2Z HORIZON — تبويب «الخدمات / المزيد» (v16.9.6 — تنظيف REQ العميل)
// يُفتح من زر «المزيد» في عنوان قسم خدمات الشاشة الرئيسية — 3 تبويبات:
// الخدمات (حساباتي والتمويل + العملات + النقاط والأجهزة + التسوق) •
// العائلة • حسابي — حُذفت المكررات والحصالة (ممنوعة)، وانتقل الحساب
// التجاري وتوثيق الحساب والخصوصية إلى الإعدادات بطلب العميل
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/theme.dart';
import '../../state/app_state.dart';
import '../common/picker_sheet.dart';
import '../common/widgets.dart';
import 'payment_methods_page.dart';
import 'customer_life_pages.dart';
import 'customer_wallet_pages.dart';
import 'customer_exchange_gift_view.dart';
import 'customer_currency_hub_page.dart';
import 'customer_topup_hub_view.dart';
import 'customer_family_pockets_view.dart';
import 'funding_hub.dart';
// v16.9.6 (REQ العميل): تنظيف «المزيد» — بقي: حساباتي + تغذية الحساب +
// إهداء وعيدية + الاسترداد النقدي + عملاتي + تبديل العملات + الأجهزة +
// التسوق — النقاط والحصالة ممنوعتان (v16.9.11 REQ العميل) والمكررات
// حُذفت والتجاري/التوثيق انتقلا للإعدادات
import 'customer_devices_page.dart';
import 'customer_cash_code_page.dart';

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
                // إغلاق واضح للورقة — كانت تُغلق بال scrim فقط
                IconButton(
                  tooltip: 'إغلاق',
                  icon: const Icon(Icons.close_rounded, size: 20),
                  onPressed: () => Navigator.pop(ctx),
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
                  // الترتيب داخل قائمة الورقة نفسها — لا setState على صفحة الخدمات
                  // (كان يعيد بناء الصفحة بلا داعٍ ولا يحدّث الورقة)
                  if (newIndex > oldIndex) newIndex--;
                  final moved = items.removeAt(oldIndex);
                  items.insert(newIndex, moved);
                },
                // مفاتيح ثابتة على نص الخدمة — كان الفهرس داخل المفتاح فيتغير
                // بعد كل سحب فتفقد القائمة هوية العناصر
                itemBuilder: (ctx, i) => Container(
                  key: ValueKey('svc_${items[i]}'),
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

    // ---------- المالية (v16.9.6 — تنظيف REQ العميل) ----------
    // «بالنسبة لخيارات المزيد نضفها» — بقي هنا: حساباتي (الخيار الأول) +
    // تغذية الحساب + إهداء وعيدية + الاسترداد النقدي (التدفق المعتمد بالكود).
    // حُذفت المكررات: استرداد عبر وكيل/لبنك، طلباتي لدى الوكلاء، مطالباتي
    // السابقة، طلب سداد، حدودي وسقوف، إدارة المصروفات، البطاقة الافتراضية،
    // سلفة الشحن، تقسيم الفاتورة، رمز POS، الضمان المالي، وسائل الدفع
    // (صارت «حساباتي»)، القسائم، إهداء سلة، الدفع عن الآخرين، بدون نت،
    // الخصوصية والحساب (انتقلت للإعدادات) — والحصالة ممنوعة حُذفت نهائياً
    final finance = <Widget>[
      // v16.9.6 (REQ العميل — الخيار الأول): «حساباتي» — تدخل بيانات حساباتك
      // (بنك الكريمي • وان كاش • جيب • جوالي) وتحفظها لتستخدمها فوراً في
      // التغذية والدفع والاسترداد عبر الـ API بلا إدخالها في كل مرة
      if (_match('حساباتي حسابات محفوظة كريمي وان كاش جيب جوالي وسائل دفع', ''))
        ServiceGridTile(
          icon: Icons.account_balance_wallet_rounded,
          tint: const Color(0xFF059669),
          label: 'حساباتي',
          sub: 'كريمي • وان كاش • جيب • جوالي',
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PaymentMethodsPage())),
        ),
      if (_match('تغذية الحساب إيداع رصيد وكيل بنك محفظة', ''))
        ServiceGridTile(
          icon: Icons.add_card_rounded,
          tint: const Color(0xFF0F766E),
          label: 'تغذية الحساب',
          sub: 'وكيل • بنك • محفظة • من حساباتي',
          onTap: () => showFundingHubSheet(context),
        ),
      if (_match('إهداء عيدية مظروف هدية', ''))
        ServiceGridTile(
          icon: Icons.card_giftcard_rounded,
          tint: const Color(0xFFB45309),
          label: 'إهداء وعيدية',
          sub: 'مظروف فوري',
          // v16.9.7: كل خدمة في واجهة مختلفة — الإهداء والعيدية واجهة مستقلة
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CustomerGiftEidiyaScreen())),
        ),
      if (_match('استرداد نقدي كود وكيل صراف cash code', ''))
        ServiceGridTile(
          icon: Icons.local_atm_rounded,
          tint: const Color(0xFFC2410C),
          label: 'الاسترداد النقدي',
          sub: 'كود آمن لدى الوكيل — 6 ساعات',
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CustomerCashCodePage())),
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

    // ---------- حسابي (v16.9.6 — تنظيف REQ العميل) ----------
    // توثيق الهوية والحساب التجاري مكانهم الإعدادات («مكانهم في الاعدادات
    // والان مكررين»)، سداد الفواتير مكرر مع قسم التسوق، والإشعارات لها زر
    // في الرأس — بقي موافقاتي فقط هنا
    final account = <Widget>[
      if (_match('موافقاتي إذن موافقة صلاحيات', ''))
        ServiceGridTile(
          icon: Icons.fact_check_rounded,
          tint: const Color(0xFF7C3AED),
          label: 'موافقاتي',
          sub: 'الأذونات المعلّقة',
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ConsentsPage())),
        ),
    ];

    // ---------- العملات (v16.9.7 — «الي بانحتاجه عملاتي وتبديل العملات» + «الفصل بين كل خدمة في واجهة مختلفة») ----------
    // بلاطة «عملاتي» = صفحة العملات الرئيسية (تخصيص وتفعيل منفصلان) —
    // وبلاطة «تبديل العملات» = شاشة المصارفة المستقلة
    final currencies = <Widget>[
      if (_match('عملاتي جيوب العملات إضافة عملة تخصيص تفعيل رئيسية', ''))
        ServiceGridTile(
          icon: Icons.account_balance_wallet_outlined,
          tint: const Color(0xFFB45309),
          label: 'عملاتي',
          sub: 'تخصيص وتفعيل العملات',
          onTap: () => openCurrencyHubPage(context),
        ),
      if (_match('تبديل عملات صرافة عملة مصارفة', ''))
        ServiceGridTile(
          icon: Icons.currency_exchange_rounded,
          tint: const Color(0xFF0E7490),
          label: 'تبديل العملات',
          sub: 'صرافة فورية',
          // v16.9.7: شاشة المصارفة المستقلة (انفصلت عن الإهداء والنقاط)
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CustomerExchangeDeskScreen())),
        ),
    ];

    // ---------- الأجهزة والأمان (v16.9.11 — REQ العميل: «النقاط والحصاله
    // مانحتاجها وممنوع» — حُذفت بلاطة النقاط نهائياً من «المزيد»؛
    // المكافآت تبقى من شريطي السوق/الأنشطة) ----------
    final pointsDevices = <Widget>[
      if (_match('أجهزتي أجهزة موثوقة devices جهاز', ''))
        ServiceGridTile(
          icon: Icons.devices_rounded,
          tint: const Color(0xFF334155),
          label: 'أجهزتي الموثوقة',
          sub: 'حد 3 أجهزة برمز تفعيل',
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CustomerDevicesPage())),
        ),
    ];

    List<String> labelsOf(List<Widget> tiles) => [
          for (final t in tiles)
            if (t is ServiceGridTile) t.label,
        ];

    // v16.9.6: تسميات خدمات تبويب «الخدمات» فقط — لورقة الترتيب بالسحب
    final servicesLabels = [
      ...labelsOf(_sortedTiles(finance)),
      ...labelsOf(_sortedTiles(currencies)),
      ...labelsOf(_sortedTiles(pointsDevices)),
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
                          tooltip: 'مسح البحث',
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
                        if (currencies.isEmpty && finance.isEmpty && pointsDevices.isEmpty && shopping.isEmpty)
                          noResults()
                        else ...[
                          grid('حساباتي والتمويل', finance),
                          grid('العملات', currencies),
                          grid('الأجهزة والأمان', pointsDevices),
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
      child: Semantics(
        button: true,
        label: 'ترتيب الخدمات بالسحب',
        excludeSemantics: true,
        child: Material(
          color: cs.surface,
          borderRadius: BorderRadius.circular(22),
          child: InkWell(
            onTap: onOpen,
            borderRadius: BorderRadius.circular(22),
            child: Container(
              // هدف لمس ≥ 44dp (كان ~36dp)
              constraints: const BoxConstraints(minHeight: 44),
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
      ),
    );
  }
}
