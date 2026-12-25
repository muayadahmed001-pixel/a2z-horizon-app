// ============================================================
// A2Z HORIZON — إدارة الكوبونات والخصومات للتاجر
// يغطي: coupons-list / coupon-save / coupon-delete — بحدود الخادم
// (نسبة حتى 90%، أكواد المحادثات الموثقة محمية من الحذف).
// v16.50: إعادة بناء الواجهة بهوية A2Z — مؤشرات، بطاقة تذكرة بارزة
// (الكود + شارة الخصم + حالة الاستخدام)، ونموذج ورقة سفلية موحد.
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/theme.dart';
import '../../data/api/merchant_api.dart';
import '../../state/app_state.dart';
import '../common/server_ui_kit.dart';
import '../common/widgets.dart' show toast;
import '../customer/server_market_view.dart' show serverSelect;
import 'server_merchant_shared.dart';

class ServerCouponsView extends StatefulWidget {
  const ServerCouponsView({super.key, this.initialStoreId});
  final String? initialStoreId;

  @override
  State<ServerCouponsView> createState() => _ServerCouponsViewState();
}

class _ServerCouponsViewState extends State<ServerCouponsView>
    with MerchantServerScreenState {
  final api = MerchantApi.instance;
  List<ServerStoreRow> stores = [];
  ServerStoreRow? store;
  List<Map<String, dynamic>> coupons = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => run(load));
  }

  Future<void> load() async {
    final res = await api.myStores();
    if (!sessionValid) return;
    setState(() => stores = merchantStoresOf(res));
    final target = stores.any((s) => s.id == (store?.id ?? widget.initialStoreId))
        ? (store?.id ?? widget.initialStoreId)
        : (stores.isEmpty ? null : stores.first.id);
    store = stores.isEmpty ? null : stores.firstWhere((s) => s.id == target, orElse: () => stores.first);
    if (store != null) await fetchCoupons();
  }

  Future<void> selectStore(ServerStoreRow? s) async {
    if (s == null || busy) return;
    setState(() {
      store = s;
      coupons = [];
    });
    await run(fetchCoupons);
  }

  Future<void> fetchCoupons() async {
    if (store == null) return;
    final res = await api.couponsList(store!.id);
    if (sessionValid) setState(() => coupons = serverRows(res['coupons']));
  }

  Future<void> _createCoupon() async {
    if (store == null) return;
    final result = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _CouponForm(),
    );
    if (result == null || !mounted) return;
    await run(() async {
      await api.couponSave(
        storeId: store!.id,
        code: result['code'] as String,
        title: result['title'] as String?,
        discountPercent: result['discountPercent'] as int?,
        discountAmount: result['discountAmount'] as String?,
        maxDiscount: result['maxDiscount'] as String?,
        minOrder: result['minOrder'] as String?,
        maxUses: result['maxUses'] as int?,
        perUserLimit: result['perUserLimit'] as int?,
        expiresDays: result['expiresDays'] as int?,
        idempotencyKey: MerchantApi.newKey(),
      );
      await fetchCoupons();
      if (mounted) toast(context, 'تم إنشاء كود الخصم «${result['code']}»');
    });
  }

  Future<void> _deleteCoupon(Map<String, dynamic> c) async {
    if (c['personalChat'] == true) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.xl)),
        title: Text('حذف كود ${serverText(c, 'code')}', style: const TextStyle(fontWeight: FontWeight.w900)),
        content: const Text('سيُحذف الكود مع سجل استخداماته نهائياً.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('رجوع')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: A2Z.destructiveOf(ctx),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md)),
            ),
            child: const Text('حذف نهائي', style: TextStyle(fontWeight: FontWeight.w900)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await run(() async {
      await api.couponDelete(id: serverText(c, 'id'), storeId: store!.id, idempotencyKey: MerchantApi.newKey());
      await fetchCoupons();
      if (mounted) toast(context, 'تم حذف الكود');
    });
  }

  @override
  Widget build(BuildContext context) {
    if (context.watch<AppState>().me?.id == null) {
      return const Scaffold(body: Center(child: Text('انتهت جلسة الحساب')));
    }
    final activeCount = coupons.where((c) => c['active'] == true).length;
    final totalUses = coupons.fold<int>(0, (s, c) => s + serverInt(c['usedCount']));
    return ServerPage(
      title: 'الكوبونات والخصومات',
      actions: [
        IconButton(
          tooltip: 'تحديث',
          onPressed: busy ? null : () => run(load),
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
      floatingActionButton: store != null
          ? FloatingActionButton.extended(
              onPressed: busy ? null : _createCoupon,
              backgroundColor: A2Z.primaryOf(context),
              foregroundColor: Theme.of(context).colorScheme.onPrimary,
              icon: const Icon(Icons.add_rounded),
              label: const Text('كود جديد', style: TextStyle(fontWeight: FontWeight.w800)),
            )
          : null,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              children: [
                if (busy) const LinearProgressIndicator(),
                if (error != null) ServerNotice(message: error!),
                MerchantStorePicker(stores: stores, selected: store?.id, onChanged: selectStore),
                const SizedBox(height: 12),
                if (store != null) ...[
                  // 1) مؤشرات الكوبونات
                  Row(
                    children: [
                      Expanded(
                        child: _couponMetric(
                          context: context,
                          title: 'أكواد مفعّلة',
                          value: '$activeCount',
                          subtitle: 'يعمل مع زبائنك الآن',
                          icon: Icons.confirmation_number_rounded,
                          color: A2Z.primaryOf(context),
                          bgColor: A2Z.infoSoftOf(context),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _couponMetric(
                          context: context,
                          title: 'مرات الاستخدام',
                          value: '$totalUses',
                          subtitle: 'استفادوا من الخصومات',
                          icon: Icons.redeem_rounded,
                          color: A2Z.okOf(context),
                          bgColor: A2Z.okSoftOf(context),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const ServerSectionHeader(
                    title: 'أكواد خصم متجري',
                    icon: Icons.confirmation_number_rounded,
                    subtitle: 'أكواد المحادثات الشخصية محمية من الحذف',
                  ),
                  const SizedBox(height: 10),
                  if (coupons.isEmpty && !busy)
                    Container(
                      margin: const EdgeInsets.symmetric(vertical: 20),
                      padding: const EdgeInsets.all(32),
                      decoration: BoxDecoration(
                        color: A2Z.surfaceOf(context),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: A2Z.lineOf(context)),
                      ),
                      child: Column(
                        children: [
                          Icon(Icons.confirmation_number_outlined, size: 48, color: A2Z.ink3Of(context)),
                          const SizedBox(height: 12),
                          Text('لا توجد كوبونات بعد',
                              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: A2Z.inkSoftOf(context))),
                          const SizedBox(height: 6),
                          Text('اضغط «كود جديد» واصنع خصومات تجذب الزبائن لمتجرك.',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 11.5, color: A2Z.inkSoftOf(context))),
                        ],
                      ),
                    )
                  else
                    ...coupons.map((c) => _buildCouponCard(context, c)),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _couponMetric({
    required BuildContext context,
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

  // ============ بطاقة كوبون — تذكرة بارزة بالكود وشارة الخصم ============
  Widget _buildCouponCard(BuildContext context, Map<String, dynamic> c) {
    final percent = serverInt(c['discountPercent']);
    final amount = serverMoney(c['discountAmount']);
    final personal = c['personalChat'] == true;
    final active = c['active'] == true;
    final used = serverInt(c['usedCount']);
    final maxUses = serverInt(c['maxUses']);
    final currency = serverText(store!.row, 'currency');
    final title = serverText(c, 'title');
    final expiresAt = serverText(c, 'expiresAt');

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
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: personal ? A2Z.warnSoftOf(context) : A2Z.infoSoftOf(context),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  personal ? Icons.chat_rounded : Icons.percent_rounded,
                  size: 20,
                  color: personal ? A2Z.warnOf(context) : A2Z.primaryOf(context),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      serverText(c, 'code'),
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.w900,
                        fontSize: 15,
                        color: A2Z.inkOf(context),
                        letterSpacing: 1,
                      ),
                    ),
                    if (title.isNotEmpty)
                      Text(title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context), fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
              // شارة الخصم البارزة
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  gradient: A2Z.goldGradient,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  personal ? 'خصم محادثة' : (percent > 0 ? '$percent%' : '$amount $currency'),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: 14,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              // حالة التفعيل
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: active ? A2Z.okSoftOf(context) : A2Z.softBgOf(context),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  active ? 'مفعّل' : 'موقوف',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: active ? A2Z.okOf(context) : A2Z.ink3Of(context),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // الاستخدام
              Icon(Icons.replay_rounded, size: 13, color: A2Z.ink3Of(context)),
              const SizedBox(width: 4),
              Text('استُخدم $used مرة${maxUses > 0 ? ' من $maxUses' : ''}',
                  style: TextStyle(fontSize: 11, color: A2Z.inkSoftOf(context), fontWeight: FontWeight.w700)),
              const Spacer(),
              if (!personal)
                IconButton(
                  onPressed: busy ? null : () => _deleteCoupon(c),
                  icon: Icon(Icons.delete_outline_rounded, color: A2Z.destructiveOf(context), size: 20),
                  tooltip: 'حذف الكود',
                ),
            ],
          ),
          // شريط تقدم الاستخدام
          if (maxUses > 0) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: (used / maxUses).clamp(0.0, 1.0),
                minHeight: 5,
                backgroundColor: A2Z.softBgOf(context),
                color: used >= maxUses ? A2Z.warnOf(context) : A2Z.primaryOf(context),
              ),
            ),
          ],
          const SizedBox(height: 6),
          Row(
            children: [
              Icon(Icons.shopping_cart_outlined, size: 13, color: A2Z.ink3Of(context)),
              const SizedBox(width: 4),
              Text('الحد الأدنى للطلب: ${serverMoney(c['minOrder'])} $currency',
                  style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context))),
              if (expiresAt.isNotEmpty) ...[
                const Spacer(),
                Icon(Icons.event_busy_rounded, size: 13, color: A2Z.ink3Of(context)),
                const SizedBox(width: 4),
                Text('ينتهي ${expiresAt.split('T').first}',
                    style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context))),
              ],
            ],
          ),
          if (personal) ...[
            const SizedBox(height: 4),
            Text('خصم محادثة موثق — يُدار من شاشة خصم المحادثة',
                style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context), fontStyle: FontStyle.italic)),
          ],
        ],
      ),
    );
  }
}

/// نموذج إنشاء كود خصم — ورقة سفلية بنمط A2Z الموحد.
class _CouponForm extends StatefulWidget {
  const _CouponForm();

  @override
  State<_CouponForm> createState() => _CouponFormState();
}

class _CouponFormState extends State<_CouponForm> {
  final code = TextEditingController(), title = TextEditingController(), amount = TextEditingController(),
      maxDiscount = TextEditingController(), minOrder = TextEditingController(),
      maxUses = TextEditingController(), perUserLimit = TextEditingController(), expiresDays = TextEditingController();
  String kind = 'percent'; // percent | amount
  int percent = 10;

  @override
  void dispose() {
    for (final c in [code, title, amount, maxDiscount, minOrder, maxUses, perUserLimit, expiresDays]) {
      c.dispose();
    }
    super.dispose();
  }

  InputDecoration dec(String label, IconData icon) => InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon),
        filled: true,
        fillColor: A2Z.softBgOf(context),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(A2ZRadius.md)),
      );

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: A2Z.surfaceOf(context),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(context).viewInsets.bottom + 20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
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
                const SizedBox(width: 8),
                const Text('كود خصم جديد', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
              ],
            ),
            const SizedBox(height: 6),
            Text('شاركه مع زبائنك — يُطبَّق الخصم تلقائياً عند الدفع',
                style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context))),
            const Divider(height: 24),
            TextField(
              controller: code,
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9]'))],
              textCapitalization: TextCapitalization.characters,
              decoration: dec('الكود (3-24 حرفاً لاتينية) *', Icons.pin_rounded),
            ),
            const SizedBox(height: 10),
            TextField(controller: title, decoration: dec('عنوان الكوبون (اختياري)', Icons.title_rounded)),
            const SizedBox(height: 14),
            serverSelect(context, 'نوع الخصم', kind, const {
              'percent': 'نسبة مئوية',
              'amount': 'مبلغ ثابت',
            }, (v) => setState(() => kind = v ?? 'percent'), Icons.percent_rounded),
            const SizedBox(height: 10),
            if (kind == 'percent')
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('النسبة: $percent%', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13)),
                Slider(
                  value: percent.toDouble(),
                  min: 1,
                  max: 90,
                  divisions: 89,
                  label: '$percent%',
                  activeColor: A2Z.primary,
                  onChanged: (v) => setState(() => percent = v.round()),
                ),
                TextField(controller: maxDiscount, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: dec('سقف الخصم (اختياري)', Icons.vertical_align_top_rounded)),
              ])
            else
              TextField(controller: amount, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: dec('مبلغ الخصم الثابت *', Icons.payments_outlined)),
            const SizedBox(height: 10),
            TextField(controller: minOrder, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: dec('الحد الأدنى للطلب (اختياري)', Icons.shopping_cart_outlined)),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: TextField(controller: maxUses, keyboardType: TextInputType.number, decoration: dec('حد الاستخدام الكلي', Icons.all_inclusive_rounded))),
              const SizedBox(width: 8),
              Expanded(child: TextField(controller: perUserLimit, keyboardType: TextInputType.number, decoration: dec('حد لكل زبون', Icons.person_outline_rounded))),
            ]),
            const SizedBox(height: 10),
            TextField(controller: expiresDays, keyboardType: TextInputType.number, decoration: dec('صلاحية بالأيام (اختياري)', Icons.event_rounded)),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: () {
                final clean = code.text.trim().toUpperCase();
                if (clean.length < 3) {
                  toast(context, 'أدخل كوداً من 3 أحرف على الأقل', error: true);
                  return;
                }
                if (clean.startsWith('A2ZCHAT-')) {
                  toast(context, 'هذا البادئة محجوزة لأكواد المحادثات — اختر كوداً آخر', error: true);
                  return;
                }
                Navigator.pop(context, {
                  'code': clean,
                  'title': title.text.trim(),
                  'discountPercent': kind == 'percent' ? percent : null,
                  'discountAmount': kind == 'amount' ? amount.text.trim() : null,
                  'maxDiscount': kind == 'percent' ? maxDiscount.text.trim() : amount.text.trim(),
                  'minOrder': minOrder.text.trim(),
                  'maxUses': int.tryParse(maxUses.text.trim()) ?? 0,
                  'perUserLimit': int.tryParse(perUserLimit.text.trim()) ?? 0,
                  'expiresDays': int.tryParse(expiresDays.text.trim()) ?? 0,
                });
              },
              icon: const Icon(Icons.check_circle_rounded),
              label: const Text('إنشاء الكود', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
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
  }
}
