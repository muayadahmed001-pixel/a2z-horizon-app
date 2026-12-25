// ============================================================
// A2Z HORIZON — خصومات المحادثة الموثقة للتاجر
// تغطي: chat-discount-create / chat-discount-revoke /
// chat-discount-operation-status — خصم شخصي 48 ساعة لزبون عبر
// خيط المتجر، بدون كود يظهر للبائع (الزبون وحده يرى الكود).
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme.dart';
import '../../data/api/merchant_api.dart';
import '../../state/app_state.dart';
import '../common/server_ui_kit.dart';
import 'server_merchant_shared.dart';

class MerchantChatDiscountView extends StatefulWidget {
  const MerchantChatDiscountView({super.key, this.initialStoreId, this.initialCustomerId});
  final String? initialStoreId;
  final String? initialCustomerId;

  @override
  State<MerchantChatDiscountView> createState() => _MerchantChatDiscountViewState();
}

class _MerchantChatDiscountViewState extends State<MerchantChatDiscountView>
    with MerchantServerScreenState {
  final api = MerchantApi.instance;
  List<ServerStoreRow> stores = [];
  ServerStoreRow? store;

  final customerCtrl = TextEditingController(), amountCtrl = TextEditingController();

  String? opKey;
  Map<String, dynamic>? lastReceipt;

  @override
  void initState() {
    super.initState();
    customerCtrl.text = widget.initialCustomerId ?? '';
    WidgetsBinding.instance.addPostFrameCallback((_) => run(load));
  }

  @override
  void dispose() {
    customerCtrl.dispose();
    amountCtrl.dispose();
    super.dispose();
  }

  Future<void> load() async {
    final res = await api.myStores();
    if (!sessionValid) return;
    setState(() => stores = merchantStoresOf(res));
    final target = stores.any((s) => s.id == (store?.id ?? widget.initialStoreId))
        ? (store?.id ?? widget.initialStoreId)
        : (stores.isEmpty ? null : stores.first.id);
    store = stores.isEmpty ? null : stores.firstWhere((s) => s.id == target, orElse: () => stores.first);
  }

  Future<void> _create() async {
    if (store == null) return;
    final customerId = customerCtrl.text.trim();
    final amount = amountCtrl.text.trim();
    if (customerId.isEmpty || (double.tryParse(amount) ?? 0) <= 0) {
      setState(() => error = 'أدخل معرّف الزبون ومبلغ الخصم');
      return;
    }
    await run(() async {
      final key = MerchantApi.newKey();
      final res = await api.chatDiscountCreate(
        storeId: store!.id,
        customerId: customerId,
        currency: store!.currency,
        amount: amount,
        idempotencyKey: key,
      );
      if (!mounted) return;
      setState(() {
        opKey = key;
        lastReceipt = res;
      });
    });
  }

  Future<void> _revoke() async {
    if (store == null || lastReceipt == null) return;
    final couponId = serverText(lastReceipt!, 'couponId');
    if (couponId.isEmpty) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.xl)),
        title: const Text('إلغاء خصم المحادثة', style: TextStyle(fontWeight: FontWeight.w900)),
        content: const Text('يُلغى الخصم إن لم يُستعمل ولم ينته. الكود نفسه يبقى محفوظاً بالسجل.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('رجوع')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md))),
            child: const Text('إلغاء الخصم', style: TextStyle(fontWeight: FontWeight.w900)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await run(() async {
      final key = MerchantApi.newKey();
      final res = await api.chatDiscountRevoke(
        storeId: store!.id,
        customerId: serverText(lastReceipt!, 'customerId'),
        couponId: couponId,
        currency: store!.currency,
        idempotencyKey: key,
      );
      if (!mounted) return;
      setState(() {
        opKey = key;
        lastReceipt = res;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    if (context.watch<AppState>().me?.id == null) {
      return const Scaffold(body: Center(child: Text('انتهت جلسة الحساب')));
    }
    final currency = store?.currency ?? '';
    return ServerPage(
      title: 'خصم المحادثة الموثق',
      actions: [
        IconButton(
          tooltip: 'تحديث',
          onPressed: busy ? null : () => run(load),
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              children: [
                if (busy) const LinearProgressIndicator(),
                if (error != null) ServerNotice(message: error!),
                MerchantStorePicker(stores: stores, selected: store?.id, onChanged: (s) => setState(() => store = s)),
                const SizedBox(height: 12),
                const ServerSectionHeader(
                  title: 'إنشاء سعر خاص عبر المحادثة',
                  icon: Icons.chat_rounded,
                  subtitle: 'خصم بمبلغ ثابت لزبون واحد — 48 ساعة صلاحية، بحد استخدام واحد',
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: customerCtrl,
                  decoration: InputDecoration(
                    labelText: 'معرّف الزبون (ID) *',
                    prefixIcon: const Icon(Icons.person_outline_rounded),
                    filled: true,
                    fillColor: A2Z.softBgOf(context),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(A2ZRadius.md)),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: amountCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: 'مبلغ الخصم *${currency.isEmpty ? '' : ' ($currency)'}',
                    prefixIcon: const Icon(Icons.payments_outlined),
                    filled: true,
                    fillColor: A2Z.softBgOf(context),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(A2ZRadius.md)),
                  ),
                ),
                const SizedBox(height: 10),
                ServerPrimaryButton(
                  label: 'إنشاء الخصم الموقّع',
                  icon: Icons.verified_rounded,
                  onPressed: busy || store == null ? null : _create,
                ),
                const SizedBox(height: 12),
                if (opKey != null)
                  MerchantOpBanner(
                    operationKey: opKey!,
                    statusFn: api.chatDiscountOperationStatus,
                    title: 'خصم محادثة',
                    receiptSummary: (r) =>
                        '${r['status'] == 'CREATED' ? 'نشِط خصم' : 'حالة: ${r['status']}'} — مبلغ ${serverMoney(r['amount'])} '
                        '${r['currency']} — الحد الأدنى للطلب ${serverMoney(r['minOrder'])} — ينتهي ${r['expiresAt']}',
                    onResolved: () {},
                  ),
                if (lastReceipt != null) ...[
                  const SizedBox(height: 6),
                  ServerCard(
                    borderColor: A2Z.okOf(context).withValues(alpha: 0.4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ServerInfoRow(label: 'الحالة', value: serverText(lastReceipt!, 'status'), icon: Icons.info_outline_rounded),
                        if (serverText(lastReceipt!, 'amount').isNotEmpty)
                          ServerInfoRow(label: 'المبلغ', value: serverMoney(lastReceipt!['amount']), icon: Icons.payments_outlined),
                        ServerInfoRow(label: 'الزبون', value: serverText(lastReceipt!, 'customerId'), icon: Icons.person_outline_rounded),
                        if (serverText(lastReceipt!, 'couponId').isNotEmpty)
                          ServerInfoRow(label: 'الخصم (ID)', value: serverText(lastReceipt!, 'couponId'), icon: Icons.confirmation_number_outlined),
                        ServerInfoRow(label: 'خيط المحادثة', value: serverText(lastReceipt!, 'threadKey'), icon: Icons.forum_outlined),
                        const SizedBox(height: 8),
                        if (serverText(lastReceipt!, 'status') == 'CREATED')
                          ServerSecondaryButton(
                            label: 'إلغاء الخصم',
                            icon: Icons.block_rounded,
                            onPressed: busy ? null : _revoke,
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  ServerNotice(
                    message:
                        'الكود لا يظهر هنا — يصل الزبون داخل خيط المحادثة فقط. نسخة الخصم تُقفل بالمفتاح أعلاه ويمكن التحقق منها لاحقاً.',
                    error: false,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
