import 'package:flutter/material.dart';
import 'server_pos_cart_view.dart';
import '../merchant/server_inventory_view.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:provider/provider.dart';
import '../../core/network/api_client.dart';
import '../../core/network/endpoints.dart';
import '../../core/network/api_exception.dart';
import '../../core/pos_auth_code.dart';
import '../../core/theme.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';
import '../customer/server_market_view.dart' show serverRows, serverText, serverMoney, serverSelect;

/// Cross-device authorization and direct financial POS sale, not inventory checkout.
class ServerPosView extends StatefulWidget {
  const ServerPosView({super.key, required this.cashier});
  final bool cashier;
  @override
  State<ServerPosView> createState() => _ServerPosViewState();
}

class _ServerPosViewState extends State<ServerPosView> {
  final api = ApiClient.instance;
  final amount = TextEditingController(), phone = TextEditingController(), code = TextEditingController();
  List<Map<String, dynamic>> branches = [], pockets = [];
  String? branch, pocket, error, key;
  Map<String, dynamic>? result, pending;
  bool busy = false;
  int? account;
  bool get validAccount => mounted && account != null && context.read<AppState>().me?.id == account;
  bool get locked => busy || pending != null;
  @override
  void initState() {
    super.initState();
    account = context.read<AppState>().me?.id;
    WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) load(); });
  }
  @override
  void dispose() { amount.dispose(); phone.dispose(); code.dispose(); super.dispose(); }

  Future<void> run(Future<void> Function() fn) async {
    if (busy || !validAccount) return;
    setState(() { busy = true; error = null; });
    try { await fn(); }
    catch (e) { if (validAccount) setState(() => error = e.toString()); }
    finally { if (mounted) setState(() => busy = false); }
  }
  Future<void> load() => run(() async {
    final b = await api.get(widget.cashier ? '/pos/branches' : Endpoints.stores);
    final p = widget.cashier ? null : await api.get(Endpoints.walletPockets);
    if (!validAccount) return;
    setState(() {
      branches = serverRows(b[widget.cashier ? 'branches' : 'stores']);
      pockets = serverRows(p?['wallet'] is Map ? p!['wallet']['pockets'] : p?['pockets'])
        .where((p) => p['pocketNumber'] != 'POCKET_4' && p['currency'] != null).toList();
      branch = null; pocket = null;
    });
  });
  String get currency => branches.where((b) => b['id'] == branch).map((b) => serverText(b, 'currency')).firstOrNull ?? '';
  Future<void> submit() => run(() async {
    if (branch == null) throw Exception('اختر الفرع');
    final text = amount.text.trim();
    if (!RegExp(r'^\d+(\.\d{1,8})?$').hasMatch(text) || (double.tryParse(text) ?? 0) <= 0) throw Exception('أدخل مبلغاً صحيحاً بعملة الفرع');
    if (!widget.cashier) {
      if (pocket == null) throw Exception('اختر جيب الدفع بعملة الفرع');
      final res = await api.post('/pos/payment-auth', data: {'storeId': branch, 'pocketId': pocket, 'amount': text});
      if (validAccount) setState(() => result = res);
      return;
    }
    if (pending == null) {
      if (phone.text.trim().isEmpty || posAuthCodeFromQr(code.text.trim()) == null) throw Exception('أدخل رقم العميل ورمز التفويض الصحيح');
      final confirmed = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
        title: const Text('تأكيد البيع الرقمي'), content: Text('خصم $text $currency من محفظة العميل ${phone.text.trim()}؟'),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('تنفيذ البيع'))],
      ));
      if (confirmed != true || !validAccount) return;
      setState(() {
        key = ApiClient.generateIdempotencyKey();
        pending = {'branchWalletId': branch, 'customerPhone': phone.text.trim(), 'authCode': code.text.trim(), 'amount': text};
      });
    }
    Map<String, dynamic> res;
    try {
      res = await api.post('/pos/digital-sale', data: pending, idempotencyKey: key);
    } on ApiException catch (e) {
      // A validation/authorization rejection rolls back the atomic sale;
      // transport failures keep the immutable request for same-key retry.
      if (validAccount && [400, 403, 404].contains(e.statusCode)) setState(() { pending = null; key = null; });
      rethrow;
    }
    if (!validAccount) return;
    if (res['entry'] is! Map) throw Exception('لم يصل إيصال مؤكد. أعد طلب النتيجة.');
    setState(() { result = res; pending = null; key = null; code.clear(); });
    await context.read<AppState>().refresh();
  });
  Future<void> scan() async {
    final value = await showDialog<String>(context: context, builder: (ctx) {
      bool accepted = false;
      return AlertDialog(title: const Text('مسح رمز التفويض'),
        content: SizedBox(width: 280, height: 280, child: MobileScanner(onDetect: (capture) {
          if (accepted) return;
          for (final b in capture.barcodes) {
            final v = posAuthCodeFromQr(b.rawValue);
            if (v != null) { accepted = true; Navigator.pop(ctx, v); break; }
          }
        })), actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء'))]);
    });
    if (validAccount && value != null) setState(() => code.text = value);
  }
  @override
  Widget build(BuildContext context) {
    final current = context.watch<AppState>().me?.id;
    return PopScope(canPop: !busy, child: Scaffold(
      appBar: AppBar(title: Text(widget.cashier ? 'بيع رقمي متصل' : 'تفويض دفع متصل'),
        actions: [IconButton(onPressed: locked ? null : load, tooltip: 'تحديث', icon: const Icon(Icons.refresh))]),
      body: current != account || account == null ? const Center(child: Text('انتهت جلسة الحساب'))
        : SafeArea(child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 540), child: ListView(
          padding: const EdgeInsets.all(20), children: [
            if (busy) const LinearProgressIndicator(),
            const Icon(Icons.verified_user_outlined, size: 46),
            const SizedBox(height: 12),
            Text(widget.cashier ? 'تحصيل مبلغ معتمد من العميل' : 'حدد الفرع والمبلغ والجيب قبل مشاركة الرمز',
              style: Theme.of(context).textTheme.titleLarge, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            Text(widget.cashier ? 'هذا المسار يسجل عملية دفع رقمية، ولا يخصم أصناف الكتالوج من المخزون.' : 'رمز صالح لمرة واحدة لمدة خمس دقائق، وللمبلغ والفرع المحددين فقط. إصدار رمز جديد يلغي القديم.'),
            if (widget.cashier) Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: FilledButton.icon(onPressed: locked ? null : () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ServerPosCartView())), icon: const Icon(Icons.shopping_cart_checkout_rounded), label: const Text('فتح سلة البيع والمخزون المتصلة')),
            ),
            if (widget.cashier) OutlinedButton.icon(onPressed:locked?null:()=>Navigator.of(context).push(MaterialPageRoute(builder:(_)=>const ServerInventoryView(initialSupply:true))),icon:const Icon(Icons.account_balance_wallet_outlined),label:const Text('طلبات التوريد المالي')),
            const SizedBox(height: 16),
            serverSelect(context, 'الفرع', branch, {for (final b in branches) serverText(b, 'id'): '${b['name'] ?? b['id']} · ${b['currency'] ?? ''}'},
              locked ? null : (v) => setState(() { branch = v; pocket = null; result = null; }), Icons.store_outlined),
            if (!widget.cashier) ...[
              const SizedBox(height: 12),
              serverSelect(context, 'جيب الدفع', pocket, {for (final p in pockets.where((p) => p['currency'] == currency)) serverText(p, 'id'): '${p['currency']} · ${serverMoney(p['cashBalance'])}'},
                locked ? null : (v) => setState(() { pocket = v; result = null; }), Icons.account_balance_wallet_outlined),
            ],
            const SizedBox(height: 12),
            TextField(controller: amount, enabled: !locked, onChanged: (_) => setState(() => result = null),
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: 'المبلغ $currency', prefixIcon: const Icon(Icons.payments_outlined))),
            if (widget.cashier) ...[
              const SizedBox(height: 12),
              TextField(controller: phone, enabled: !locked, keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'رقم هاتف العميل', prefixIcon: Icon(Icons.phone_outlined))),
              const SizedBox(height: 12),
              TextField(controller: code, enabled: !locked, keyboardType: TextInputType.number, maxLength: 6,
                decoration: InputDecoration(labelText: 'رمز التفويض', prefixIcon: const Icon(Icons.pin_outlined),
                  suffixIcon: IconButton(onPressed: locked ? null : scan, tooltip: 'مسح QR', icon: const Icon(Icons.qr_code_scanner)))),
            ],
            if (error != null) Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Semantics(liveRegion: true, child: Text(error!, style: TextStyle(color: A2Z.destructiveOf(context))))),
            const SizedBox(height: 16),
            FilledButton(onPressed: busy ? null : submit, child: Text(pending != null ? 'إعادة طلب النتيجة بنفس المفتاح' : widget.cashier ? 'مراجعة وتنفيذ البيع' : 'إصدار رمز التفويض')),
            if (pending != null) const Text('لا تنشئ عملية أخرى حتى تتأكد من النتيجة. يمكنك إعادة طلب الإيصال بنفس المفتاح.'),
            if (result != null) Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(children: [
              if (widget.cashier) ...[
                Icon(Icons.check_circle_outline, color: A2Z.okOf(context), size: 36),
                const Text('تم تأكيد البيع'),
                SelectableText('القيد: ${result!['entry']['entryNumber']}'),
              ] else ...[
                Text('${result!['storeName']} · ${serverMoney(result!['amount'])} ${result!['currency']}'),
                QrVisual(text: serverText(result!, 'authCode'), size: 176),
                SelectableText(serverText(result!, 'authCode'), style: Theme.of(context).textTheme.headlineMedium),
                const Text('شارك الرمز مع الكاشير المعتمد فقط'),
              ],
            ]))),
          ],
        )))),
    ));
  }
}
