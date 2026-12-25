// ============================================================
// A2Z HORIZON — الاسترداد والتحصيل وتغذية العملاء (خادمية)
// تغطي: request-refund / refund-requests / execute-refund (موقوف —
// موافقة العميل الموثقة شرط) / fund-user (تغذية جيب عميل من فرع).
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme.dart';
import '../../data/api/merchant_api.dart';
import '../../state/app_state.dart';
import '../common/server_ui_kit.dart';
import '../common/widgets.dart' show StatusChip;
import 'server_merchant_shared.dart';

const _refundStatusLabels = {
  'PENDING': 'بانتظار موافقة العميل',
  'APPROVED': 'مُوافق ونُفذ',
  'REJECTED': 'رفض العميل',
};

class MerchantRefundsView extends StatefulWidget {
  const MerchantRefundsView({super.key, this.initialStoreId});
  final String? initialStoreId;

  @override
  State<MerchantRefundsView> createState() => _MerchantRefundsViewState();
}

class _MerchantRefundsViewState extends State<MerchantRefundsView>
    with MerchantServerScreenState {
  final api = MerchantApi.instance;
  List<ServerStoreRow> stores = [];
  ServerStoreRow? store;
  List<Map<String, dynamic>> requests = [];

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
    final reqs = await api.refundRequests();
    if (sessionValid) setState(() => requests = serverRows(reqs['requests']));
  }

  Future<void> selectStore(ServerStoreRow? s) async {
    if (s == null) return;
    setState(() => store = s);
  }

  // ================== طلب تحصيل/استرداد ==================
  Future<void> _requestRefund() async {
    if (store == null) return;
    final phone = TextEditingController(), amount = TextEditingController(), note = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.xl)),
        title: const Text('طلب تحصيل/استرداد من زبون', style: TextStyle(fontWeight: FontWeight.w900)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('الفرع: ${store!.branchName} • ${store!.currency}', style: const TextStyle(fontSize: 12.5)),
            const SizedBox(height: 10),
            TextField(controller: phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'هاتف الزبون *', prefixIcon: Icon(Icons.phone_rounded))),
            const SizedBox(height: 8),
            TextField(controller: amount, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'المبلغ *', prefixIcon: Icon(Icons.payments_outlined))),
            const SizedBox(height: 8),
            TextField(controller: note, decoration: const InputDecoration(labelText: 'ملاحظة للعميل (اختياري)', prefixIcon: Icon(Icons.notes_outlined))),
            const SizedBox(height: 8),
            const Text('لن يُنفذ التحصيل إلا بعد معاينة يوقّعها العميل وموافقته الصريحة', style: TextStyle(fontSize: 11, color: Colors.grey, height: 1.4)),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md))),
            child: const Text('إرسال الطلب', style: TextStyle(fontWeight: FontWeight.w900)),
          ),
        ],
      ),
    );
    final phoneText = phone.text.trim();
    final amountText = amount.text.trim();
    final noteText = note.text.trim();
    phone.dispose();
    amount.dispose();
    note.dispose();
    if (ok != true || !mounted || phoneText.isEmpty || amountText.isEmpty) return;
    await run(() async {
      await api.requestRefund(
        branchWalletId: store!.branchWalletId,
        customerPhone: phoneText,
        amount: amountText,
        note: noteText.isEmpty ? null : noteText,
        idempotencyKey: MerchantApi.newKey(),
      );
      final reqs = await api.refundRequests();
      if (sessionValid) setState(() => requests = serverRows(reqs['requests']));
    });
  }

  // ================== تغذية جيب عميل ==================
  Future<void> _fundUser() async {
    if (store == null) return;
    final pocket = TextEditingController(), amount = TextEditingController(), note = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.xl)),
        title: const Text('تغذية جيب عميل من الفرع', style: TextStyle(fontWeight: FontWeight.w900)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('يدفع الفرع من رصيده مباشرة إلى جيب العميل ( نفس عملة الجيب )', style: const TextStyle(fontSize: 12.5)),
            const SizedBox(height: 10),
            TextField(controller: pocket, decoration: const InputDecoration(labelText: 'معرّف جيب العميل (Pocket ID) *', prefixIcon: Icon(Icons.account_balance_wallet_rounded))),
            const SizedBox(height: 8),
            TextField(controller: amount, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'المبلغ *', prefixIcon: Icon(Icons.payments_outlined))),
            const SizedBox(height: 8),
            TextField(controller: note, decoration: const InputDecoration(labelText: 'ملاحظة (اختياري)', prefixIcon: Icon(Icons.notes_outlined))),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md))),
            child: const Text('تنفيذ التغذية', style: TextStyle(fontWeight: FontWeight.w900)),
          ),
        ],
      ),
    );
    final pocketText = pocket.text.trim();
    final amountText = amount.text.trim();
    final noteText = note.text.trim();
    pocket.dispose();
    amount.dispose();
    note.dispose();
    if (ok != true || !mounted || pocketText.isEmpty || amountText.isEmpty) return;
    await run(() async {
      final res = await api.fundUser(
        branchWalletId: store!.branchWalletId,
        toPocketId: pocketText,
        amount: amountText,
        note: noteText.isEmpty ? null : noteText,
        idempotencyKey: MerchantApi.newKey(),
      );
      final entry = res['entry'] is Map ? Map<String, dynamic>.from(res['entry'] as Map) : null;
      if (!mounted || entry == null) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.xl)),
          title: const Text('تمت التغذية', style: TextStyle(fontWeight: FontWeight.w900)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ServerInfoRow(label: 'رقم القيد', value: serverText(entry, 'entryNumber'), icon: Icons.book_rounded),
              ServerInfoRow(label: 'المبلغ', value: amountText, icon: Icons.payments_outlined),
            ],
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md))),
              child: const Text('تم', style: TextStyle(fontWeight: FontWeight.w900)),
            ),
          ],
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    if (context.watch<AppState>().me?.id == null) {
      return const Scaffold(body: Center(child: Text('انتهت جلسة الحساب')));
    }
    return ServerPage(
      title: 'الاسترداد والتغذية',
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
                MerchantStorePicker(stores: stores, selected: store?.id, onChanged: selectStore),
                const SizedBox(height: 12),
                ServerNotice(
                  message:
                      'تنفيذ الاسترداد (execute-refund) موقوف من مسار التاجر القديم — يلزم موافقة العميل على معاينة موقعة؛ يُنفذ من جانب العميل حصراً.',
                  error: false,
                ),
                const SizedBox(height: 12),
                ServerSectionHeader(
                  title: 'طلبات الاسترداد/التحصيل من فروعي',
                  icon: Icons.undo_rounded,
                  subtitle: 'لا يُعاد مبلغ إلا بموافقة العميل الصريحة',
                ),
                const SizedBox(height: 4),
                if (requests.isEmpty && !busy)
                  const ServerEmpty(title: 'لا توجد طلبات استرداد', icon: Icons.undo_rounded),
                ...requests.map((r) {
                  final status = serverText(r, 'status');
                  return ServerCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          Container(
                            width: 30,
                            height: 30,
                            decoration: BoxDecoration(color: A2Z.softBgOf(context), borderRadius: BorderRadius.circular(9)),
                            child: Icon(Icons.person_outline_rounded, size: 16, color: A2Z.primaryOf(context)),
                          ),
                          const SizedBox(width: 8),
                          Expanded(child: Text(serverText(r, 'customerName'), style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5, color: A2Z.inkOf(context)))),
                          StatusChip(_refundStatusLabels[status] ?? status, tone: status == 'APPROVED' ? 'ok' : (status == 'REJECTED' ? 'bad' : 'warn'), small: true),
                        ]),
                        const SizedBox(height: 6),
                        ServerInfoRow(label: 'المبلغ', value: '${serverMoney(r['amount'])} ${serverText(r, 'currency')}', valueColor: A2Z.goldDark, icon: Icons.payments_outlined),
                        if (serverText(r, 'note').isNotEmpty) ServerInfoRow(label: 'ملاحظة', value: serverText(r, 'note'), icon: Icons.notes_outlined),
                        ServerInfoRow(label: 'أُنشئ', value: serverText(r, 'createdAt').split('T').first, icon: Icons.schedule_rounded),
                      ],
                    ),
                  );
                }),
                const SizedBox(height: 16),
                Row(children: [
                  Expanded(child: ServerPrimaryButton(label: 'طلب تحصيل جديد', icon: Icons.request_quote_rounded, onPressed: busy || store == null ? null : _requestRefund)),
                ]),
                const SizedBox(height: 8),
                ServerSecondaryButton(label: 'تغذية جيب عميل من الفرع', icon: Icons.volunteer_activism_outlined, onPressed: busy || store == null ? null : _fundUser),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
