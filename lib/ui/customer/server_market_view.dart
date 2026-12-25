// The online market never falls back to SQLite for a server order.
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/network/api_client.dart';
import '../../core/network/endpoints.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme.dart';
import '../../state/app_state.dart';
import '../common/media_helpers.dart';
import '../common/server_ui_kit.dart';

List<Map<String, dynamic>> serverRows(dynamic value) => value is List
    ? value.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList()
    : <Map<String, dynamic>>[];
dynamic serverJson(dynamic value) {
  if (value is String && value.trim().isNotEmpty) {
    try { return jsonDecode(value); } catch (_) { return null; }
  }
  return value;
}
String serverText(Map<String, dynamic> row, String key) => row[key]?.toString() ?? '';
String serverMoney(dynamic value) {
  final text = value?.toString() ?? '—';
  return text.contains('.') ? text.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '') : text;
}

Widget serverSelect(BuildContext context, String label, String? value,
    Map<String, String> choices, ValueChanged<String?>? change, IconData icon) {
  return DropdownButtonFormField<String>(
    key: ValueKey('$label-$value'), initialValue: choices.containsKey(value) ? value : null,
    isExpanded: true, borderRadius: BorderRadius.circular(14),
    decoration: InputDecoration(labelText: label, prefixIcon: Icon(icon),
      filled: true, fillColor: A2Z.softBgOf(context)),
    items: choices.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis))).toList(),
    onChanged: change,
  );
}

class ServerMarketView extends StatefulWidget {
  const ServerMarketView({super.key, this.initialStoreId, this.initialProductId});
  final String? initialStoreId, initialProductId;
  @override
  State<ServerMarketView> createState() => _ServerMarketViewState();
}

class _ServerMarketViewState extends State<ServerMarketView> {
  final api = ApiClient.instance;
  List<Map<String, dynamic>> stores = [], products = [];
  Map<String, dynamic>? cart, quote, pending, receipt;
  String? selected, pocket, office;
  String payment = 'CASH', delivery = 'PLATFORM_DELIVERY', search = '';
  List<Map<String, dynamic>> pockets = [], offices = [];
  final address = TextEditingController(), coupon = TextEditingController();
  double? lat, lng;
  bool busy = false, checkout = false;
  String? error;
  int? account;
  String? recoveryKey;
  int recoveryExpiresAt = 0;
  String get recoveryStorage => 'server_checkout_pending_v2_${account ?? 0}';
  Future<void> saveRecovery() async {
    final prefs = await SharedPreferences.getInstance();
    final key = serverText(quote!, 'idempotencyKey');
    final expires = (quote!['expiresAt'] as num).toInt();
    if (!await prefs.setString(recoveryStorage, jsonEncode({'key': key, 'expiresAt': expires}))) {
      throw Exception('تعذر حفظ مفتاح استعادة الطلب؛ لم يُرسل التأكيد.');
    }
    if (sameAccount) setState(() { recoveryKey = key; recoveryExpiresAt = expires; });
  }
  Future<void> clearRecovery() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(recoveryStorage);
    if (sameAccount) setState(() { recoveryKey = null; recoveryExpiresAt = 0; });
  }
  Future<void> checkRecovery() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = serverJson(prefs.getString(recoveryStorage));
    if (stored is! Map || stored['key'] is! String || stored['expiresAt'] is! num) return;
    if (!sameAccount) return;
    setState(() { recoveryKey = stored['key'] as String; recoveryExpiresAt = (stored['expiresAt'] as num).toInt(); });
    final status = await api.get('/market/checkout-status', queryParameters: {'key': recoveryKey});
    if (!sameAccount) return;
    if (status['found'] == true && status['receipt'] is Map && status['receipt']['order'] is Map) {
      setState(() { receipt = Map<String, dynamic>.from(status['receipt']['order']); attempted = false; checkout = false; quote = null; pending = null; });
      await clearRecovery();
    }
  }
  @override
  void initState() {
    super.initState();
    account = context.read<AppState>().me?.id;
    WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) load(); });
  }
  bool get sameAccount => mounted && account != null && context.read<AppState>().me?.id == account;
  @override
  void dispose() { address.dispose(); coupon.dispose(); super.dispose(); }

  Future<void> run(Future<void> Function() body) async {
    if (busy || !sameAccount) return;
    setState(() { busy = true; error = null; });
    try { await body(); }
    catch (e) { if (sameAccount) setState(() => error = e.toString()); }
    finally { if (mounted) setState(() => busy = false); }
  }
  Future<void> load() => run(() async {
    await checkRecovery();
    final res = await api.get(Endpoints.stores);
    final c = await api.get(Endpoints.cart);
    if (!sameAccount) return;
    setState(() { stores = serverRows(res['stores']); cart = c; });
    final target = selected ?? widget.initialStoreId;
    if (target != null && stores.any((s) => s['id'] == target)) {
      await fetchProducts(target);
    } else if (target != null && sameAccount) {
      setState(() { selected = null; products = []; error = 'المتجر المحدد غير متاح حالياً'; });
    }
  });
  Future<void> fetchProducts(String id) async {
    final res = await api.get(Endpoints.products, queryParameters: {'storeId': id});
    if (sameAccount) {
      setState(() {
        products = serverRows(res['products']);
        final index = products.indexWhere((p) => p['id'] == widget.initialProductId);
        if (index > 0) products.insert(0, products.removeAt(index));
        selected = id; search = '';
      });
    }
  }
  Future<void> refreshCart() async {
    final c = await api.get(Endpoints.cart);
    if (sameAccount) setState(() { cart = c; quote = null; });
  }
  Future<void> add(Map<String, dynamic> p) async {
    final variants = serverRows(p['variants']);
    String? variant;
    if (variants.isNotEmpty) {
      variant = await showDialog<String>(context: context, builder: (ctx) => SimpleDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.xl)),
        title: const Text('اختر التشكيلة', style: TextStyle(fontWeight: FontWeight.w900)),
        children: variants.map((v) => SimpleDialogOption(
          onPressed: (num.tryParse(serverText(v, 'stockSteps')) ?? 0) > 0
              ? () => Navigator.pop(ctx, serverText(v, 'id')) : null,
          child: Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(serverText(v, 'label'))),
        )).toList(),
      ));
      if (variant == null || !sameAccount) return;
    }
    final attrs = serverJson(p['attributesJson']);
    final cfg = attrs is Map ? serverJson(attrs['_meth']) : null;
    final method = cfg is Map ? cfg['id']?.toString() : null;
    if (method != null && !['variants_color', 'food_cafe', 'unit_general'].contains(method)) {
      setState(() => error = 'طريقة البيع بالقياس الخاص غير متاحة في الشراء المتصل بعد.');
      return;
    }
    final groups = p['pricingType'] == 'OPTIONS' ? serverRows(serverJson(p['optionsJson'])) : <Map<String, dynamic>>[];
    final methods = cfg is Map ? serverRows(cfg[method == 'food_cafe' ? 'mealOptions' : 'multiUnits']).where((r) => r['e'] != false).toList() : <Map<String, dynamic>>[];
    final addons = cfg is Map ? serverRows(cfg['addons']).where((r) => r['e'] != false).toList() : <Map<String, dynamic>>[];
    final options = <String, dynamic>{if (method != null) 'method': method};
    if (groups.isNotEmpty || methods.isNotEmpty || addons.isNotEmpty) {
      String? selection;
      final selections = <String, String>{};
      final extras = <String>{};
      final ok = await showDialog<bool>(context: context, builder: (ctx) => StatefulBuilder(
        builder: (ctx, change) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.xl)),
          title: Text(serverText(p, 'name'), style: const TextStyle(fontWeight: FontWeight.w900)),
          content: SizedBox(width: 420, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (methods.isNotEmpty) serverSelect(ctx, method == 'food_cafe' ? 'حجم الوجبة' : 'الوحدة', selection,
              {for (final m in methods) serverText(m, 'n'): serverText(m, 'n')},
              (v) => change(() => selection = v), Icons.tune),
            for (final group in groups) Padding(padding: const EdgeInsets.only(top: 10), child: serverSelect(ctx,
              serverText(group, 'title'), selections[serverText(group, 'title')],
              {for (final o in serverRows(group['options'])) serverText(o, 'name'): serverText(o, 'name')},
              (v) => change(() { if (v != null) selections[serverText(group, 'title')] = v; }), Icons.tune)),
            if (addons.isNotEmpty) const Padding(padding: EdgeInsets.only(top: 12), child: Text('إضافات اختيارية', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13))),
            for (final extra in addons) CheckboxListTile(contentPadding: EdgeInsets.zero,
              value: extras.contains(serverText(extra, 'n')), title: Text(serverText(extra, 'n')),
              onChanged: (v) => change(() { if (v == true) { extras.add(serverText(extra, 'n')); } else { extras.remove(serverText(extra, 'n')); } })),
          ]))),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء', style: TextStyle(fontWeight: FontWeight.w800))),
            FilledButton(onPressed: (methods.isNotEmpty && selection == null) ||
              groups.any((g) => g['required'] != false && !selections.containsKey(serverText(g, 'title')))
              ? null : () => Navigator.pop(ctx, true),
              style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md))),
              child: const Text('إضافة', style: TextStyle(fontWeight: FontWeight.w900))),
          ],
        ),
      ));
      if (ok != true || !sameAccount) return;
      if (selection != null) options[method == 'food_cafe' ? 'mealOption' : 'unit'] = selection;
      if (groups.isNotEmpty) options['selections'] = selections;
      if (extras.isNotEmpty) options['addons'] = extras.toList()..sort();
    }
    await run(() async {
      await api.post(Endpoints.cartAdd, data: {'productId': p['id'], 'quantity': 1,
        'sawwaq': true, if (variant != null) 'variantId': variant, if (options.isNotEmpty) 'optionsJson': options});
      await refreshCart();
    });
  }
  Future<void> update(Map<String, dynamic> item, int quantity) => run(() async {
    await api.post(Endpoints.cartUpdate, data: {'cartId': item['id'], 'productId': item['productId'], 'quantity': quantity});
    await refreshCart();
  });
  Future<void> openCheckout() => run(() async {
    final p = await api.get(Endpoints.walletPockets);
    final o = await api.get(Endpoints.marketDeliveryOffices);
    if (!sameAccount) return;
    setState(() {
      pockets = serverRows(p['wallet'] is Map ? p['wallet']['pockets'] : p['pockets'])
          .where((p) => p['currency'] != null && p['pocketNumber'] != 'POCKET_4').toList();
      offices = serverRows(o['offices']);
      if (!pockets.any((p) => p['id'] == pocket)) pocket = pockets.isEmpty ? null : serverText(pockets.first, 'id');
      checkout = true; quote = null;
    });
  });
  void changed(VoidCallback change) => setState(() { change(); quote = null; });
  Future<void> locate() => run(() async {
    if (!await Geolocator.isLocationServiceEnabled()) throw Exception('فعّل خدمة الموقع أولاً');
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
    if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) throw Exception('اسمح بالوصول إلى موقع التسليم');
    final position = await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(
      accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 20)));
    if (sameAccount) changed(() { lat = position.latitude; lng = position.longitude; });
  });
  Map<String, dynamic> intent() => {
    'paymentMethod': payment, 'deliveryMode': delivery,
    if (payment == 'DIGITAL') 'pocketId': pocket,
    if (delivery == 'PLATFORM_DELIVERY' && office != null && office!.isNotEmpty) 'deliveryOfficeId': office,
    if (delivery != 'SELF_SHOPPING') 'address': address.text.trim(),
    if (delivery != 'SELF_SHOPPING' && lat != null && lng != null) ...{'deliveryLat': lat, 'deliveryLng': lng},
    if (coupon.text.trim().isNotEmpty) 'couponCode': coupon.text.trim(),
  };
  Future<void> preview() => run(() async {
    if (payment == 'DIGITAL' && pocket == null) throw Exception('اختر جيب الدفع');
    if (delivery != 'SELF_SHOPPING' && address.text.trim().isEmpty) throw Exception('أدخل عنوان التسليم');
    if (delivery == 'MERCHANT_DELIVERY' && lat == null) throw Exception('حدد موقع التسليم');
    final request = intent();
    final res = await api.post(Endpoints.checkout, data: {...request, 'confirm': false});
    if (!sameAccount) return;
    if (serverText(res, 'quoteToken').isEmpty || serverText(res, 'idempotencyKey').isEmpty) throw Exception('الخادم يحتاج تحديثاً لتأكيد الطلب بأمان');
    setState(() { quote = res; pending = {...request, 'quoteToken': res['quoteToken'], 'confirm': true}; });
  });
  bool attempted = false;
  Future<void> confirm() => run(() async {
    if (quote == null || pending == null) return;
    await saveRecovery();
    if (!sameAccount) return;
    setState(() => attempted = true);
    Map<String, dynamic> res;
    try {
      res = await api.post(Endpoints.checkout, data: pending, idempotencyKey: serverText(quote!, 'idempotencyKey'));
    } on ApiException catch (e) {
      if (sameAccount && e.statusCode == 409 && e.message.startsWith('تغيرت السلة')) {
        setState(() { attempted = false; quote = null; pending = null; });
        await clearRecovery();
      }
      rethrow;
    }
    if (!sameAccount) return;
    if (res['order'] is! Map) throw Exception('لم تصل نتيجة مؤكدة. أعد المحاولة بنفس المفتاح.');
    setState(() { receipt = Map<String, dynamic>.from(res['order']); attempted = false; quote = null; pending = null; checkout = false; });
    await clearRecovery();
    // Receipt is not discarded if a subsequent refresh fails.
    await context.read<AppState>().refresh();
    await refreshCart();
  });

  @override
  Widget build(BuildContext context) {
    final current = context.watch<AppState>().me?.id;
    final items = serverRows(cart?['items']);
    final locked = busy || attempted || recoveryKey != null;
    return PopScope(
      canPop: !busy,
      child: ServerPage(
        title: checkout ? 'مراجعة الطلب' : 'السوق المتصل',
        actions: [IconButton(tooltip: 'تحديث', onPressed: busy ? null : load, icon: const Icon(Icons.refresh_rounded)),
          IconButton(tooltip: 'السلة', onPressed: locked || items.isEmpty ? null : openCheckout, icon: const Icon(Icons.shopping_bag_outlined))],
        body: current != account || account == null
            ? const Center(child: Text('انتهت جلسة الحساب. افتح السوق مجدداً.', style: TextStyle(fontWeight: FontWeight.w800)))
            : SafeArea(child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 760),
                child: Column(children: [
                  if (busy) const LinearProgressIndicator(),
                  if (error != null) Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 0), child: Semantics(liveRegion: true,
                    child: ServerNotice(message: error!))),
                  Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 8), children: [
                    if (receipt != null) ServerCard(borderColor: A2Z.okOf(context).withValues(alpha: 0.45),
                      child: Row(children: [
                        Container(width: 42, height: 42, decoration: BoxDecoration(color: A2Z.okSoftOf(context), shape: BoxShape.circle),
                          child: Icon(Icons.check_circle, color: A2Z.okOf(context), size: 26)),
                        const SizedBox(width: 12),
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('تم تأكيد الطلب', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: A2Z.inkOf(context))),
                          const SizedBox(height: 3),
                          Text('رقم الطلب: ${receipt!['orderNumber']}\nالإجمالي: ${serverMoney(receipt!['total'])}',
                            style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context), height: 1.45)),
                        ])),
                        IconButton(tooltip: 'إغلاق الإيصال', onPressed: () => setState(() => receipt = null), icon: const Icon(Icons.close)),
                      ])),
                    if (recoveryKey != null && !attempted) ServerCard(borderColor: A2Z.warnOf(context).withValues(alpha: 0.45),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        const ServerSectionHeader(title: 'استعادة نتيجة طلب سابق', icon: Icons.restore_page_outlined,
                          subtitle: 'أوقفنا إنشاء طلب جديد حتى يتحقق الخادم من نتيجة المحاولة السابقة.'),
                        const SizedBox(height: 12),
                        FilledButton.icon(onPressed: busy ? null : () => run(checkRecovery), icon: const Icon(Icons.receipt_long_outlined, size: 18),
                          style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md))),
                          label: const Text('التحقق من الإيصال', style: TextStyle(fontWeight: FontWeight.w900))),
                        const SizedBox(height: 8),
                        OutlinedButton(onPressed: busy ? null : () => run(() async {
                          // Quote expires in 5 min; allow a 3 min grace window
                          // for the serializable transaction/retries before checking again.
                          if (DateTime.now().millisecondsSinceEpoch < recoveryExpiresAt + 180000) {
                            throw Exception('انتظر انتهاء مهلة المعاينة والتسوية ثم أعد التحقق.');
                          }
                          await checkRecovery();
                          if (!sameAccount) return;
                          if (recoveryKey != null) {
                            await clearRecovery();
                            await refreshCart();
                          }
                        }), style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md))),
                          child: const Text('إعادة التحقق بعد انتهاء المهلة', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13))),
                      ])),
                    if (checkout) ...[
                      const ServerSectionHeader(title: 'الاستلام والدفع', icon: Icons.local_shipping_outlined,
                        subtitle: 'حدد طريقة الاستلام والدفع ثم اطلب معاينة السعر قبل التأكيد'),
                      const SizedBox(height: 12),
                      ServerCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        serverSelect(context, 'طريقة الاستلام', delivery, const {
                          'PLATFORM_DELIVERY': 'توصيل المنصة', 'MERCHANT_DELIVERY': 'توصيل المتجر', 'SELF_SHOPPING': 'التسوق الذاتي',
                        }, locked ? null : (v) => changed(() => delivery = v!), Icons.local_shipping_outlined),
                        if (delivery == 'PLATFORM_DELIVERY') ...[
                          const SizedBox(height: 10),
                          serverSelect(context, 'مكتب التوصيل', office ?? '', {'': 'التوصيل الافتراضي', for (final o in offices) serverText(o, 'id'): '${o['name']} · ${o['city']}'},
                            locked ? null : (v) => changed(() => office = v), Icons.store_mall_directory_outlined),
                        ],
                        if (delivery != 'SELF_SHOPPING') ...[
                          const SizedBox(height: 10),
                          TextField(controller: address, enabled: !locked, maxLength: 200, onChanged: (_) => changed(() {}),
                            decoration: InputDecoration(labelText: 'عنوان التسليم', prefixIcon: const Icon(Icons.location_on_outlined),
                              filled: true, fillColor: A2Z.softBgOf(context))),
                          const SizedBox(height: 8),
                          ServerSecondaryButton(label: lat == null ? 'تحديد الموقع' : 'تم تحديد الموقع — تحديث', icon: Icons.my_location,
                            onPressed: locked ? null : locate),
                        ],
                        const SizedBox(height: 10),
                        serverSelect(context, 'الدفع', payment, const {'CASH': 'نقداً عند الاستلام', 'DIGITAL': 'المحفظة الرقمية'},
                          locked ? null : (v) => changed(() => payment = v!), Icons.payments_outlined),
                        if (payment == 'DIGITAL') ...[
                          const SizedBox(height: 10),
                          serverSelect(context, 'جيب الدفع', pocket, {for (final p in pockets) serverText(p, 'id'): '${p['currency']} · ${serverMoney(p['cashBalance'])}'},
                            locked ? null : (v) => changed(() => pocket = v), Icons.account_balance_wallet_outlined),
                        ],
                        const SizedBox(height: 10),
                        TextField(controller: coupon, enabled: !locked, onChanged: (_) => changed(() {}),
                          decoration: InputDecoration(labelText: 'كوبون الخصم (اختياري)', prefixIcon: const Icon(Icons.local_offer_outlined),
                            filled: true, fillColor: A2Z.softBgOf(context))),
                      ])),
                      if (quote != null) ServerCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        const ServerSectionHeader(title: 'ملخص الخادم', icon: Icons.receipt_long_outlined),
                        const SizedBox(height: 8),
                        for (final pair in const [('subtotal','المشتريات بعد الخصم'), ('discount','الخصم'), ('deliveryFee','أجرة التوصيل'), ('total','الإجمالي')])
                          if (pair.$1 == 'total')
                            Container(padding: const EdgeInsets.only(top: 10), decoration: BoxDecoration(
                              border: Border(top: BorderSide(color: A2Z.lineOf(context)))),
                              child: Row(children: [
                                Text(pair.$2, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: A2Z.inkOf(context))),
                                const Spacer(),
                                Text.rich(TextSpan(children: [
                                  TextSpan(text: serverMoney(quote![pair.$1]), style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 18, color: A2Z.goldDark)),
                                  TextSpan(text: ' ${quote!['currency']}', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: A2Z.ink3Of(context))),
                                ])),
                              ]))
                          else
                            ServerInfoRow(label: pair.$2, value: '${serverMoney(quote![pair.$1])} ${quote!['currency']}',
                              icon: const {'subtotal': Icons.receipt_outlined, 'discount': Icons.discount_outlined, 'deliveryFee': Icons.local_shipping_outlined}[pair.$1]),
                        if (payment == 'DIGITAL') ...[
                          const SizedBox(height: 4),
                          ServerInfoRow(label: 'خصم المشتريات الآن', value: '${serverMoney(quote!['debitAmount'])} ${quote!['pocketCurrency']}',
                            icon: Icons.account_balance_wallet_outlined, valueColor: A2Z.primaryOf(context)),
                          if ((num.tryParse(serverText(quote!, 'deliveryFeeHeld')) ?? 0) > 0)
                            ServerNotice(message: 'سيُحجز ${serverMoney(quote!['deliveryFeeHeld'])} ${quote!['deliveryFeeHoldCurrency']} من جيب بعملة الطلب حتى التسليم. يُحرر الحجز عند الإلغاء.', error: false)
                          else const ServerNotice(message: 'أجرة التوصيل عند التسليم (إن وجدت).', error: false),
                        ],
                        const SizedBox(height: 6),
                        ServerPrimaryButton(label: attempted ? 'إعادة طلب النتيجة بنفس المفتاح' : 'تأكيد الشراء',
                          icon: Icons.shopping_cart_checkout, onPressed: busy ? null : confirm),
                        if (attempted) ...[
                          const SizedBox(height: 8),
                          const ServerNotice(message: 'النتيجة غير مؤكدة. لا تبدأ شراءً آخر حتى تتحقق من النتيجة.', error: false),
                        ],
                        if (attempted) ServerSecondaryButton(label: 'التحقق من إيصال الطلب', icon: Icons.receipt_long_outlined,
                          onPressed: busy ? null : () => run(() async {
                          final status = await api.get('/market/checkout-status', queryParameters: {'key': quote!['idempotencyKey']});
                          if (status['found'] != true) throw Exception('لم يظهر إيصال مؤكد بعد — أعد المحاولة بنفس المفتاح.');
                          if (!sameAccount) return;
                          final r = status['receipt'];
                          if (r is! Map || r['order'] is! Map) throw Exception('تعذر قراءة الإيصال');
                          setState(() { receipt = Map<String, dynamic>.from(r['order']); attempted = false; quote = null; pending = null; checkout = false; });
                          await clearRecovery();
                          await refreshCart();
                        })),
                      ])),
                      if (!attempted) ...[
                        ServerSecondaryButton(label: quote == null ? 'معاينة السعر النهائي' : 'تحديث المعاينة', icon: Icons.price_check_outlined,
                          onPressed: busy ? null : preview),
                        TextButton.icon(onPressed: busy ? null : () => changed(() => checkout = false), icon: const Icon(Icons.arrow_back_rounded, size: 18),
                          label: const Text('العودة إلى السلة', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13))),
                      ],
                    ] else ...[
                      const ServerSectionHeader(title: 'المتاجر', icon: Icons.storefront_outlined,
                        subtitle: 'اختر المتجر ثم أضف منتجاته إلى السلة'),
                      const SizedBox(height: 12),
                      serverSelect(context, 'اختر المتجر', selected, {for (final s in stores) serverText(s, 'id'): '${s['name']} · ${s['city']}'},
                        locked ? null : (v) { if (v != null) run(() => fetchProducts(v)); }, Icons.storefront_outlined),
                      if (stores.isEmpty && !busy) const ServerEmpty(title: 'لا توجد متاجر متاحة. حدّث القائمة لإعادة المحاولة.', icon: Icons.storefront_outlined),
                      if (selected != null) ...[
                        const SizedBox(height: 12),
                        TextField(onChanged: (v) => setState(() => search = v), decoration: InputDecoration(labelText: 'ابحث في منتجات المتجر',
                          prefixIcon: const Icon(Icons.search), filled: true, fillColor: A2Z.softBgOf(context))),
                        const SizedBox(height: 10),
                        for (final p in products.where((p) => serverText(p, 'name').contains(search)))
                          ServerCard(child: Row(children: [
                            ProductMediaImage(category: serverText(p, 'category'), name: serverText(p, 'name'), imageUrl: serverText(p, 'imageUrl')),
                            const SizedBox(width: 12),
                            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(serverText(p, 'name'), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: A2Z.inkOf(context))),
                              const SizedBox(height: 3),
                              Text.rich(TextSpan(children: [
                                TextSpan(text: 'السعر الأساسي: ', style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context))),
                                TextSpan(text: serverMoney(p['price']), style: const TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 14, color: A2Z.goldDark)),
                                TextSpan(text: ' ${p['currency'] ?? ''}', style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context))),
                              ])),
                            ])),
                            const SizedBox(width: 8),
                            IconButton.filled(tooltip: 'إضافة إلى السلة',
                              onPressed: locked || (num.tryParse(serverText(p, 'stock')) ?? 0) <= 0 ? null : () => add(p),
                              icon: const Icon(Icons.add_shopping_cart_rounded),
                              style: IconButton.styleFrom(minimumSize: const Size(44, 44), padding: EdgeInsets.zero,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(A2ZRadius.md)))),
                          ])),
                        if (products.isEmpty && !busy) const ServerEmpty(title: 'لا توجد منتجات متاحة في هذا المتجر.'),
                      ],
                      const SizedBox(height: 20),
                      const ServerSectionHeader(title: 'السلة المتصلة', icon: Icons.shopping_bag_outlined,
                        subtitle: 'راجع الأصناف والكميات قبل متابعة الطلب'),
                      const SizedBox(height: 12),
                      if (items.isEmpty) const ServerEmpty(title: 'سلتك فارغة', icon: Icons.shopping_bag_outlined),
                      for (final item in items) ServerCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          Expanded(child: Text(serverText(item, 'name'), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: A2Z.inkOf(context)))),
                          IconButton(tooltip: 'حذف الصنف', onPressed: locked ? null : () => update(item, 0), icon: const Icon(Icons.delete_outline)),
                        ]),
                        Row(children: [
                          Expanded(child: Text(item['validationError']?.toString() ?? '${serverMoney(item['lineTotal'])} ${item['storeCurrency'] ?? ''}',
                            style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w700, fontSize: 12.5,
                              color: item['validationError'] != null ? A2Z.destructiveOf(context) : A2Z.ink3Of(context)))),
                          Container(padding: const EdgeInsets.all(2), decoration: BoxDecoration(color: A2Z.softBgOf(context),
                            borderRadius: BorderRadius.circular(A2ZRadius.full)),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              IconButton(tooltip: 'إنقاص الكمية', onPressed: locked ? null : () => update(item, (item['quantity'] as num).toInt() - 1), icon: const Icon(Icons.remove)),
                              SizedBox(width: 34, child: Text('${item['quantity']}', textAlign: TextAlign.center,
                                style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 15, color: A2Z.inkOf(context)))),
                              IconButton(tooltip: 'زيادة الكمية', onPressed: locked ? null : () => update(item, (item['quantity'] as num).toInt() + 1), icon: const Icon(Icons.add)),
                            ])),
                        ]),
                      ])),
                      if (cart?['checkoutBlocked'] == true) const ServerNotice(message: 'صحح الأصناف غير المتاحة قبل إتمام الطلب.', error: false),
                    ],
                  ])),
                  if (!checkout && items.isNotEmpty) Padding(padding: const EdgeInsets.all(16),
                    child: ServerPrimaryButton(label: 'متابعة الطلب · ${serverMoney(cart?['subtotal'])}', icon: Icons.arrow_forward,
                      onPressed: locked || cart?['checkoutBlocked'] == true ? null : openCheckout)),
                ])))),
      ),
    );
  }
}
