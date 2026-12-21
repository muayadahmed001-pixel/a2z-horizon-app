import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../../core/pos_auth_code.dart';
import '../../core/theme.dart';
import '../../state/app_state.dart';
import '../common/media_helpers.dart';
import '../customer/server_market_view.dart' show serverRows, serverText, serverMoney, serverJson, serverSelect;

/// A real branch-catalog checkout. Never uses the local POS ledger.
class ServerPosCartView extends StatefulWidget {
  const ServerPosCartView({super.key});
  @override
  State<ServerPosCartView> createState() => _ServerPosCartViewState();
}

class _ServerPosCartViewState extends State<ServerPosCartView> {
  final api = ApiClient.instance;
  final phone = TextEditingController(), code = TextEditingController(), cash = TextEditingController(), deposit = TextEditingController();
  List<Map<String, dynamic>> branches = [], products = [], lines = [];
  Map<String, dynamic>? quote, receipt, sales, pending;
  String? branch, error, recoveryKey, recoveryKind;
  int recoveryExpiry = 0;
  String method = 'CASH', search = '';
  bool busy = false;
  int? account;
  bool get valid => mounted && account != null && context.read<AppState>().me?.id == account;
  bool get locked => busy || pending != null || recoveryKey != null;
  String get storageKey => 'server_pos_cart_pending_v1_${account ?? 0}';
  String get currency => branches.where((b) => b['id'] == branch).map((b) => serverText(b, 'currency')).firstOrNull ?? '';
  @override
  void initState() {
    super.initState();
    account = context.read<AppState>().me?.id;
    WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) run(load); });
  }
  @override
  void dispose() { phone.dispose(); code.dispose(); cash.dispose(); deposit.dispose(); super.dispose(); }
  Future<void> run(Future<void> Function() fn) async {
    if (!valid || busy) return;
    setState(() { busy = true; error = null; });
    try { await fn(); }
    catch (e) { if (valid) setState(() => error = e.toString()); }
    finally { if (mounted) setState(() => busy = false); }
  }
  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = serverJson(prefs.getString(storageKey));
    if (valid && saved is Map && saved['key'] is String) {
      setState(() {
        recoveryKey = saved['key']; recoveryExpiry = (saved['expiry'] as num?)?.toInt() ?? 0;
        recoveryKind = saved['kind']?.toString();
        // Cash deposit payload has no customer PIN or personal data; safe retry on restart.
        if (recoveryKind == 'deposit' && saved['request'] is Map) pending = Map<String, dynamic>.from(saved['request']);
      });
      await checkReceipt();
    }
    final res = await api.get('/pos/branches');
    if (valid) setState(() => branches = serverRows(res['branches']));
  }
  Future<void> saveKey(String key, int expiry, String kind, Map<String, dynamic>? request) async {
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setString(storageKey, jsonEncode({'key': key, 'expiry': expiry, 'kind': kind, if (kind == 'deposit') 'request': request}))) {
      throw Exception('تعذر حفظ مفتاح الاستعادة؛ لم يُرسل الطلب');
    }
    if (valid) setState(() { recoveryKey = key; recoveryExpiry = expiry; recoveryKind = kind; });
  }
  Future<void> clearKey() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(storageKey);
    if (valid) setState(() { recoveryKey = null; recoveryExpiry = 0; recoveryKind = null; pending = null; });
  }
  Future<void> checkReceipt() async {
    if (recoveryKey == null) return;
    final res = await api.get('/pos/operation-status', queryParameters: {'key': recoveryKey});
    if (!valid) return;
    if (res['found'] == true && res['receipt'] is Map) {
      setState(() { receipt = Map<String, dynamic>.from(res['receipt']); quote = null; lines = []; code.clear(); });
      await clearKey();
    }
  }
  Future<void> selectBranch(String? id) async {
    if (id == null || locked) return;
    await run(() async {
      final res = await api.get('/pos/products', queryParameters: {'branchId': id});
      final history = await api.get('/pos/sales', queryParameters: {'branchId': id});
      if (valid) setState(() { branch = id; products = serverRows(res['products']); sales = history; lines = []; quote = null; receipt = null; });
    });
  }
  void invalidate() { quote = null; receipt = null; }
  Future<void> add(Map<String, dynamic> p) async {
    if (locked) return;
    final variants = serverRows(p['variants']);
    final attrs = serverJson(p['attributesJson']);
    final cfg = attrs is Map ? serverJson(attrs['_meth']) : null;
    final methodId = cfg is Map ? cfg['id']?.toString() : null;
    if (p['isSpecialPrice'] == true || p['stockType'] == 'TIME' || (methodId != null && !['variants_color', 'food_cafe', 'unit_general'].contains(methodId))) {
      setState(() => error = 'هذا المنتج يحتاج مسار تسعير أو حجز خاص، غير متاح في نقطة البيع المتصلة حالياً.');
      return;
    }
    String? variant, selection;
    final groups = p['pricingType'] == 'OPTIONS' ? serverRows(serverJson(p['optionsJson'])) : <Map<String, dynamic>>[];
    final choices = cfg is Map ? serverRows(cfg[methodId == 'food_cafe' ? 'mealOptions' : 'multiUnits']).where((v) => v['e'] != false).toList() : <Map<String, dynamic>>[];
    final addons = cfg is Map ? serverRows(cfg['addons']).where((v) => v['e'] != false).toList() : <Map<String, dynamic>>[];
    final chosen = <String, String>{}, extras = <String>{};
    if (variants.isNotEmpty || groups.isNotEmpty || choices.isNotEmpty || addons.isNotEmpty) {
      final accepted = await showDialog<bool>(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, change) => AlertDialog(
        title: Text(serverText(p, 'name')),
        content: SizedBox(width: 420, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (variants.isNotEmpty) serverSelect(ctx, 'التشكيلة', variant, {for (final v in variants.where((v) => (num.tryParse(serverText(v, 'stockSteps')) ?? 0) > 0)) serverText(v, 'id'): serverText(v, 'label')}, (v) => change(() => variant = v), Icons.style_rounded),
          if (choices.isNotEmpty) serverSelect(ctx, methodId == 'food_cafe' ? 'الحجم' : 'الوحدة', selection, {for (final v in choices) serverText(v, 'n'): serverText(v, 'n')}, (v) => change(() => selection = v), Icons.tune_rounded),
          for (final g in groups) Padding(padding: const EdgeInsets.only(top: 8), child: serverSelect(ctx, serverText(g, 'title'), chosen[serverText(g, 'title')], {for (final v in serverRows(g['options'])) serverText(v, 'name'): serverText(v, 'name')}, (v) => change(() { if (v != null) chosen[serverText(g, 'title')] = v; }), Icons.tune_rounded)),
          for (final e in addons) CheckboxListTile(title: Text(serverText(e, 'n')), value: extras.contains(serverText(e, 'n')), onChanged: (v) => change(() { if (v == true) { extras.add(serverText(e, 'n')); } else { extras.remove(serverText(e, 'n')); } })),
        ]))),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: (variants.isNotEmpty && variant == null) || (choices.isNotEmpty && selection == null) || groups.any((g) => g['required'] != false && !chosen.containsKey(serverText(g, 'title'))) ? null : () => Navigator.pop(ctx, true), child: const Text('إضافة'))],
      )));
      if (accepted != true || !valid) return;
    }
    final options = <String, dynamic>{if (methodId != null) 'method': methodId, if (selection != null) (methodId == 'food_cafe' ? 'mealOption' : 'unit'): selection,
      if (groups.isNotEmpty) 'selections': chosen, if (extras.isNotEmpty) 'addons': extras.toList()..sort()};
    final optionText = options.isEmpty ? null : jsonEncode(options);
    final i = lines.indexWhere((l) => l['productId'] == p['id'] && l['variantId'] == variant && l['optionsJson'] == optionText);
    setState(() {
      if (i < 0) {
        lines.add({'productId': p['id'], 'variantId': variant, 'optionsJson': optionText, 'quantity': 1, 'name': p['name'], 'variantLabel': variants.where((v) => v['id'] == variant).map((v) => v['label']).firstOrNull});
      } else {
        lines[i]['quantity'] = (lines[i]['quantity'] as int) + 1;
      }
      invalidate();
    });
  }
  void qty(int index, int delta) {
    setState(() {
      final next = (lines[index]['quantity'] as int) + delta;
      if (next <= 0) { lines.removeAt(index); } else if (next <= 999) { lines[index]['quantity'] = next; }
      invalidate();
    });
  }
  Map<String, dynamic> get request => {'branchWalletId': branch, 'paymentMethod': method, if (method == 'SPLIT') 'cashAmount': cash.text.trim(),
    'items': lines.map((l) => {'productId': l['productId'], 'variantId': l['variantId'], 'quantity': l['quantity'], 'optionsJson': l['optionsJson']}).toList()};
  Future<void> preview() => run(() async {
    final res = await api.post('/pos/cart-sale', data: {...request, 'confirm': false});
    if (valid) setState(() { quote = res; receipt = null; });
  });
  Future<void> confirm() => run(() async {
    if (pending == null) {
      if (quote == null) return;
      if (method != 'CASH' && (phone.text.trim().isEmpty || posAuthCodeFromQr(code.text.trim()) == null)) throw Exception('أدخل هاتف العميل ورمز تفويض الجزء الرقمي');
      final key = serverText(quote!, 'idempotencyKey');
      final expiry = (quote!['expiresAt'] as num).toInt();
      final accepted = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
        title: const Text('تأكيد الفاتورة'), content: Text('الإجمالي: ${serverMoney(quote!['total'])} $currency\nنقداً: ${serverMoney(quote!['cashAmount'])}\nرقمياً: ${serverMoney(quote!['digitalAmount'])}'),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('تنفيذ'))]));
      if (accepted != true || !valid) return;
      final payload = {...request, 'confirm': true, 'quoteToken': quote!['quoteToken'], if (method != 'CASH') 'customerPhone': phone.text.trim(), if (method != 'CASH') 'authCode': code.text.trim()};
      await saveKey(key, expiry, 'sale', null);
      if (!valid) return;
      setState(() => pending = payload);
    }
    await sendPending();
  });
  Future<void> sendPending() async {
    if (pending == null || recoveryKey == null) return;
    final isDeposit = recoveryKind == 'deposit';
    Map<String, dynamic> res;
    try {
      res = await api.post(isDeposit ? '/pos/deposit-cash' : '/pos/cart-sale', data: pending, idempotencyKey: recoveryKey);
    } on ApiException catch (e) {
      if (valid && [400, 403, 404].contains(e.statusCode)) {
        await clearKey(); setState(() => quote = null);
      }
      rethrow;
    }
    if (!valid) return;
    if (isDeposit ? res['entry'] is! Map : res['recorded'] != true) throw Exception('لم يصل إيصال مؤكد؛ تحقق من النتيجة');
    setState(() { receipt = res; if (!isDeposit) lines = []; quote = null; code.clear(); });
    await clearKey();
    if (branch != null) {
      final res = await api.get('/pos/sales', queryParameters: {'branchId': branch});
      if (valid) setState(() => sales = res);
    }
  }
  Future<void> depositCash() => run(() async {
    if (branch == null) return;
    final amount = deposit.text.trim();
    if (!RegExp(r'^\d+(\.\d{1,8})?$').hasMatch(amount) || (double.tryParse(amount) ?? 0) <= 0) throw Exception('أدخل مبلغ الإيداع');
    final yes = await showDialog<bool>(context: context, builder: (c) => AlertDialog(title: const Text('اعتماد الإيداع النقدي'), content: Text('أكد أن مبلغ $amount $currency أُودع فعلياً في البنك.'),
      actions: [TextButton(onPressed: () => Navigator.pop(c,false), child: const Text('إلغاء')), FilledButton(onPressed: () => Navigator.pop(c,true), child: const Text('اعتماد'))]));
    if (yes != true || !valid) return;
    final payload = {'branchWalletId': branch, 'amount': amount};
    await saveKey(ApiClient.generateIdempotencyKey(), 0, 'deposit', payload);
    if (!valid) return;
    setState(() => pending = payload);
    await sendPending();
  });
  @override
  Widget build(BuildContext context) {
    if (context.watch<AppState>().me?.id != account || account == null) return const Scaffold(body: Center(child: Text('انتهت جلسة الحساب')));
    return PopScope(canPop: !busy, child: Scaffold(
      appBar: AppBar(title: const Text('سلة نقطة البيع المتصلة'), actions: [IconButton(tooltip: 'تحديث', onPressed: locked ? null : () => run(load), icon: const Icon(Icons.refresh_rounded))]),
      body: SafeArea(child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 720), child: ListView(padding: const EdgeInsets.all(16), children: [
        if (busy) const LinearProgressIndicator(),
        if (error != null) Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Semantics(liveRegion: true, child: Text(error!, style: TextStyle(color: A2Z.destructiveOf(context))))),
        if (recoveryKey != null) Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(children: [
          const Text('عملية قيد التحقق؛ لا تبدأ عملية أخرى قبل استعادة الإيصال.'),
          OutlinedButton(onPressed: busy ? null : () => run(checkReceipt), child: const Text('التحقق من الإيصال')),
          if (pending != null) FilledButton(onPressed: busy ? null : () => run(sendPending), child: const Text('إعادة المحاولة بنفس المفتاح')),
          if (recoveryKind == 'sale') TextButton(onPressed: busy ? null : () => run(() async {
            if (DateTime.now().millisecondsSinceEpoch < recoveryExpiry + 180000) throw Exception('انتظر انتهاء المعاينة والمهلة ثم تحقق مجدداً');
            await checkReceipt(); if (valid && recoveryKey != null) { await clearKey(); setState(() => quote = null); }
          }), child: const Text('التحقق بعد انتهاء المهلة')),
        ]))),
        if (receipt != null) Card(child: ListTile(leading: Icon(Icons.check_circle_outline, color: A2Z.okOf(context)), title: const Text('تم تأكيد العملية'), subtitle: SelectableText('${receipt!['receiptId'] ?? receipt!['entry']?['entryNumber'] ?? ''}\n${serverMoney(receipt!['total'] ?? receipt!['deposited'])} ${receipt!['currency'] ?? ''}'))),
        const SizedBox(height: 12),
        serverSelect(context, 'الفرع', branch, {for (final b in branches) serverText(b,'id'): '${b['name']} · ${b['currency']}'}, locked ? null : selectBranch, Icons.storefront_rounded),
        if (branch != null) ...[
          const SizedBox(height: 12),
          Text('الكتالوج', style: Theme.of(context).textTheme.titleLarge),
          TextField(enabled: !locked, onChanged: (v) => setState(() => search = v), decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'بحث بالاسم أو الباركود')),
          if (products.isEmpty) const Padding(padding: EdgeInsets.all(12), child: Text('لا توجد منتجات متاحة في هذا الفرع')),
          for (final p in products.where((p) => '${p['name']} ${p['barcode'] ?? ''}'.toLowerCase().contains(search.toLowerCase())))
            Card(child: ListTile(leading: ProductMediaImage(category: serverText(p,'category'), name: serverText(p,'name'), imageUrl: serverText(p,'imageUrl')), title: Text(serverText(p,'name')), subtitle: Text('السعر الأساسي ${serverMoney(p['price'])} $currency'), trailing: IconButton(tooltip: 'إضافة', onPressed: locked ? null : () => add(p), icon: const Icon(Icons.add_circle_outline_rounded)))),
          const SizedBox(height: 16),
          Text('السلة (${lines.length})', style: Theme.of(context).textTheme.titleLarge),
          if (lines.isEmpty) const Text('أضف أصنافاً من الكتالوج'),
          for (int i = 0; i < lines.length; i++) Card(child: ListTile(title: Text('${lines[i]['name']}'), subtitle: Text(lines[i]['variantLabel']?.toString() ?? ''),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [IconButton(tooltip: 'إنقاص', onPressed: locked ? null : () => qty(i,-1), icon: const Icon(Icons.remove)), Text('${lines[i]['quantity']}'), IconButton(tooltip: 'زيادة', onPressed: locked ? null : () => qty(i,1), icon: const Icon(Icons.add))]))),
          const SizedBox(height: 12),
          serverSelect(context, 'وسيلة الدفع', method, const {'CASH':'نقدي','DIGITAL':'رقمي','SPLIT':'مجزأ'}, locked ? null : (v) => setState(() { method = v ?? 'CASH'; invalidate(); }), Icons.payments_rounded),
          if (method == 'SPLIT') TextField(controller: cash, enabled: !locked, onChanged: (_) => setState(invalidate), keyboardType: const TextInputType.numberWithOptions(decimal:true), decoration: InputDecoration(labelText: 'الجزء النقدي $currency')),
          const SizedBox(height: 10),
          OutlinedButton.icon(onPressed: locked || lines.isEmpty ? null : preview, icon: const Icon(Icons.receipt_long_rounded), label: const Text('معاينة السعر النهائي')),
          if (quote != null) Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final l in serverRows(quote!['lines'])) ListTile(dense:true, title: Text('${l['name']} × ${l['quantity']}'), trailing: Text('${serverMoney(l['lineTotal'])} $currency')),
            Text('الإجمالي: ${serverMoney(quote!['total'])} $currency', style: Theme.of(context).textTheme.titleLarge),
            Text('نقداً: ${serverMoney(quote!['cashAmount'])} · رقمياً: ${serverMoney(quote!['digitalAmount'])}'),
            if (method != 'CASH') ...[
              const Text('اطلب من العميل تفويض الجزء الرقمي الظاهر أعلاه فقط.'),
              TextField(controller: phone, enabled: !locked, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'هاتف العميل')),
              TextField(controller: code, enabled: !locked, keyboardType: TextInputType.number, maxLength:6, decoration: const InputDecoration(labelText: 'رمز التفويض')),
            ],
            FilledButton(onPressed: locked ? null : confirm, child: const Text('تأكيد البيع وخصم المخزون')),
          ]))),
          const Divider(),
          Text('الإيداع والمبيعات', style: Theme.of(context).textTheme.titleLarge),
          ListTile(title: const Text('نقدي غير مودع (جميع الأيام)'), trailing: Text('${serverMoney(sales?['cashPendingDeposit'])} $currency')),
          TextField(controller: deposit, enabled: !locked, keyboardType: const TextInputType.numberWithOptions(decimal:true), decoration: const InputDecoration(labelText: 'مبلغ الإيداع الفعلي في البنك')),
          OutlinedButton(onPressed: locked ? null : depositCash, child: const Text('اعتماد إيداع النقد')),
        ],
      ])))),
    ));
  }
}
