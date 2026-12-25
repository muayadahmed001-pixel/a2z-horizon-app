// ============================================================
// A2Z HORIZON — إدارة الكوبونات الخادمية للتاجر
// تغطي: coupons-list / coupon-save / coupon-delete — بحدود الخادم
// (نسبة حتى 90%، أكواد المحادثات الموثقة محمية من الحذف).
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme.dart';
import '../../data/api/merchant_api.dart';
import '../../state/app_state.dart';
import '../common/server_ui_kit.dart';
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
    final result = await showDialog<Map<String, dynamic>>(context: context, builder: (_) => const _CouponForm());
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
    });
  }

  @override
  Widget build(BuildContext context) {
    if (context.watch<AppState>().me?.id == null) {
      return const Scaffold(body: Center(child: Text('انتهت جلسة الحساب')));
    }
    return ServerPage(
      title: 'الكوبونات والخصومات (خادمية)',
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
              icon: const Icon(Icons.add_rounded),
              label: const Text('كود جديد', style: TextStyle(fontWeight: FontWeight.w900)),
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
                  const ServerSectionHeader(
                    title: 'أكواد خصم متجري',
                    icon: Icons.confirmation_number_rounded,
                    subtitle: 'أكواد المحادثات الشخصية تظهر مموهة ومحمية من الحذف',
                  ),
                  const SizedBox(height: 4),
                  if (coupons.isEmpty && !busy)
                    const ServerEmpty(title: 'لا توجد كوبونات بعد', icon: Icons.confirmation_number_outlined),
                  ...coupons.map((c) {
                    final percent = serverInt(c['discountPercent']);
                    final amount = serverMoney(c['discountAmount']);
                    final personal = c['personalChat'] == true;
                    final active = c['active'] == true;
                    return ServerCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            Container(
                              width: 30,
                              height: 30,
                              decoration: BoxDecoration(color: A2Z.softBgOf(context), borderRadius: BorderRadius.circular(9)),
                              child: Icon(personal ? Icons.chat_rounded : Icons.percent_rounded, size: 16, color: A2Z.primaryOf(context)),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                serverText(c, 'code'),
                                style: TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w900, fontSize: 15, color: A2Z.inkOf(context)),
                              ),
                            ),
                            Text(
                              personal ? 'خصم محادثة' : (percent > 0 ? '$percent%' : '$amount ${serverText(store!.row, 'currency')}'),
                              style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: A2Z.goldDark),
                            ),
                          ]),
                          const SizedBox(height: 6),
                          if (serverText(c, 'title').isNotEmpty) ServerInfoRow(label: 'العنوان', value: serverText(c, 'title'), icon: Icons.title_rounded),
                          ServerInfoRow(label: 'الحالة', value: active ? 'مفعل' : 'موقوف', icon: Icons.toggle_on_outlined),
                          if (!personal && percent == 0)
                            ServerInfoRow(label: 'سقف الخصم', value: serverMoney(c['maxDiscount']), icon: Icons.vertical_align_top_rounded),
                          ServerInfoRow(label: 'الحد الأدنى للطلب', value: serverMoney(c['minOrder']), icon: Icons.shopping_cart_outlined),
                          ServerInfoRow(
                            label: 'الاستخدام',
                            value: '${serverInt(c['usedCount'])} من ${serverInt(c['maxUses']) == 0 ? '∞' : serverInt(c['maxUses'])}',
                            icon: Icons.replay_rounded,
                          ),
                          if (serverInt(c['perUserLimit']) > 0)
                            ServerInfoRow(label: 'لكل زبون', value: '${serverInt(c['perUserLimit'])}', icon: Icons.person_outline_rounded),
                          if (serverText(c, 'expiresAt').isNotEmpty)
                            ServerInfoRow(label: 'ينتهي', value: serverText(c, 'expiresAt').split('T').first, icon: Icons.event_busy_rounded),
                          const SizedBox(height: 8),
                          if (!personal)
                            ServerSecondaryButton(
                              label: 'حذف الكود',
                              icon: Icons.delete_outline_rounded,
                              onPressed: busy ? null : () => _deleteCoupon(c),
                            ),
                          if (personal)
                            ServerInfoRow(
                              label: 'ملاحظة',
                              value: 'خصم محادثة موثق — يُدار من شاشة خصم المحادثة',
                              valueColor: A2Z.ink3Of(context),
                              icon: Icons.lock_outline_rounded,
                            ),
                        ],
                      ),
                    );
                  }),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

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
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.xl)),
      title: const Text('كود خصم جديد', style: TextStyle(fontWeight: FontWeight.w900)),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(controller: code, decoration: dec('الكود (3-24 حرفاً لاتينية)', Icons.pin_rounded)),
              const SizedBox(height: 8),
              TextField(controller: title, decoration: dec('عنوان الكوبون (اختياري)', Icons.title_rounded)),
              const SizedBox(height: 12),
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
                    onChanged: (v) => setState(() => percent = v.round()),
                  ),
                  TextField(controller: maxDiscount, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: dec('سقف الخصم (اختياري)', Icons.vertical_align_top_rounded)),
                ])
              else
                TextField(controller: amount, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: dec('مبلغ الخصم الثابت *', Icons.payments_outlined)),
              const SizedBox(height: 8),
              TextField(controller: minOrder, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: dec('الحد الأدنى للطلب (اختياري)', Icons.shopping_cart_outlined)),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(child: TextField(controller: maxUses, keyboardType: TextInputType.number, decoration: dec('حد الاستخدام الكلي', Icons.all_inclusive_rounded))),
                const SizedBox(width: 8),
                Expanded(child: TextField(controller: perUserLimit, keyboardType: TextInputType.number, decoration: dec('حد لكل زبون', Icons.person_outline_rounded))),
              ]),
              const SizedBox(height: 8),
              TextField(controller: expiresDays, keyboardType: TextInputType.number, decoration: dec('صلاحية بالأيام (اختياري)', Icons.event_rounded)),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
        FilledButton(
          onPressed: () {
            final clean = code.text.trim().toUpperCase();
            if (clean.length < 3) return;
            if (clean.startsWith('A2ZCHAT-')) return;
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
          style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md))),
          child: const Text('إنشاء الكود', style: TextStyle(fontWeight: FontWeight.w900)),
        ),
      ],
    );
  }
}
