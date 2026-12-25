// ============================================================
// A2Z HORIZON — التسليم المؤكد (مخزون متتبع بالموقع)
// سلسلة C201: طلب المشتري مراجعة موقع الصنف ← اختيار المالك
// للموقع (مراجعة موقعة) ← تحقق المشتري من الإثبات الحالي.
// + تسعير مكتب التوصيل المعلوماتي + إثبات مزود التوصيل (تحدي/تحقق)
// + الشراء المتتبع المراجع (معاينة ← تأكيد ← استعادة الإيصال).
// ============================================================
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:geolocator/geolocator.dart';
import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../../core/network/endpoints.dart';
import '../../core/theme.dart';
import '../../state/app_state.dart';
import '../../data/api/pos_market_api.dart';
import 'server_returns_view.dart' show shortRef;
import '../common/server_ui_kit.dart';

/// شاشة التسليم المؤكد: موقع متتبع • مكتب توصيل • إثبات مزود • شراء متتبع
class MarketTrackedLocationView extends StatefulWidget {
  const MarketTrackedLocationView({super.key});
  @override
  State<MarketTrackedLocationView> createState() => _MarketTrackedLocationViewState();
}

class _MarketTrackedLocationViewState extends State<MarketTrackedLocationView> with SingleTickerProviderStateMixin {
  late final TabController tabs = TabController(length: 4, vsync: this);
  bool get hasSession => context.watch<AppState>().hasServerSession;

  @override
  void dispose() {
    tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ServerPage(
      title: 'التسليم المؤكد',
      body: !hasSession
          ? ListView(padding: const EdgeInsets.all(16), children: const [
              ServerNotice(message: 'مسارات التسليم المؤكد تتطلب جلسة خادم نشطة — سجّل الدخول ثم أعد المحاولة.'),
            ])
          : Column(children: [
              TabBar(
                controller: tabs,
                isScrollable: true,
                labelColor: A2Z.primaryOf(context),
                tabs: const [
                  Tab(icon: Icon(Icons.travel_explore_rounded, size: 18), text: 'موقع متتبع'),
                  Tab(icon: Icon(Icons.local_shipping_outlined, size: 18), text: 'مكتب التوصيل'),
                  Tab(icon: Icon(Icons.verified_user_outlined, size: 18), text: 'إثبات المزود'),
                  Tab(icon: Icon(Icons.shopping_cart_checkout_rounded, size: 18), text: 'شراء متتبع'),
                ],
              ),
              Expanded(
                child: TabBarView(
                  controller: tabs,
                  children: const [_LocationChainTab(), _OfficeQuoteTab(), _DispatchEvidenceTab(), _TrackedCheckoutTab()],
                ),
              ),
            ]),
    );
  }
}

/// ---------- تبويب سلسلة الموقع المتتبع ----------
class _LocationChainTab extends StatefulWidget {
  const _LocationChainTab();
  @override
  State<_LocationChainTab> createState() => _LocationChainTabState();
}

class _LocationChainTabState extends State<_LocationChainTab> {
  final api = PosMarketApi.instance;
  final storeCtrl = TextEditingController();
  final branchCtrl = TextEditingController();
  final productCtrl = TextEditingController();
  final variantCtrl = TextEditingController();
  final qtyCtrl = TextEditingController();
  // حقول مراجعة المالك
  final ownerLocationCtrl = TextEditingController();
  final ownerRevisionCtrl = TextEditingController();
  final ownerHashCtrl = TextEditingController();
  final ownerCellStockCtrl = TextEditingController();
  // حقول تحقق المشتري
  final referenceCtrl = TextEditingController();
  final ownerNonceCtrl = TextEditingController();
  final ownerProofCtrl = TextEditingController();
  bool busy = false;
  String? error;
  Map<String, dynamic>? requestRes;
  Map<String, dynamic>? ownerRes;
  Map<String, dynamic>? verifyRes;

  @override
  void dispose() {
    storeCtrl.dispose();
    branchCtrl.dispose();
    productCtrl.dispose();
    variantCtrl.dispose();
    qtyCtrl.dispose();
    ownerLocationCtrl.dispose();
    ownerRevisionCtrl.dispose();
    ownerHashCtrl.dispose();
    ownerCellStockCtrl.dispose();
    referenceCtrl.dispose();
    ownerNonceCtrl.dispose();
    ownerProofCtrl.dispose();
    super.dispose();
  }

  Map<String, dynamic>? get requestBody {
    final req = requestRes == null ? null : serverMap(requestRes!['request']);
    if (req == null) return null;
    return Map<String, dynamic>.from(req);
  }

  Future<void> run(Future<void> Function() fn) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await fn();
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Map<String, dynamic> requestInput() {
    final qty = int.tryParse(qtyCtrl.text.trim()) ?? 0;
    if (qty < 1) throw Exception('أدخل عدد خطوات الكمية (رقم صحيح موجب)');
    return {
      'storeId': storeCtrl.text.trim(),
      'branchWalletId': branchCtrl.text.trim(),
      'productId': productCtrl.text.trim(),
      'variantId': variantCtrl.text.trim().isEmpty ? null : variantCtrl.text.trim(),
      'quantitySteps': qty,
    };
  }

  Future<void> sendRequest() => run(() async {
        final res = await api.trackedLocationRequest(
            storeId: storeCtrl.text.trim(),
            branchWalletId: branchCtrl.text.trim(),
            productId: productCtrl.text.trim(),
            variantId: variantCtrl.text.trim().isEmpty ? null : variantCtrl.text.trim(),
            quantitySteps: int.tryParse(qtyCtrl.text.trim()) ?? 0);
        setState(() {
          requestRes = res;
          ownerRes = null;
          verifyRes = null;
        });
      });

  Future<void> ownerReview() => run(() async {
        final req = requestBody;
        if (req == null) throw Exception('أرسل طلب المراجعة أولاً');
        final nonce = serverText(requestRes!, 'requestNonce');
        final proof = serverText(requestRes!, 'requestProof');
        final body = {
          'request': req,
          'requestNonce': nonce,
          'requestProof': proof,
          'locationId': ownerLocationCtrl.text.trim(),
          'expectedAllocationRevision': int.tryParse(ownerRevisionCtrl.text.trim()) ?? 0,
          'expectedAllocationHash': ownerHashCtrl.text.trim(),
          'expectedCellStock': int.tryParse(ownerCellStockCtrl.text.trim()) ?? 0,
        };
        final res = await api.trackedLocationOwnerReview(body);
        final handoff = serverMap(res['handoff']);
        setState(() => ownerRes = res);
        if (handoff != null) {
          // تعبئة حقول التحقق تلقائياً من تسليم المالك
          referenceCtrl.text = serverText(handoff, 'locationReference');
          ownerNonceCtrl.text = serverText(handoff, 'ownerReviewNonce');
          ownerProofCtrl.text = serverText(handoff, 'ownerReviewProof');
        }
      });

  Future<void> verify() => run(() async {
        final req = requestBody;
        if (req == null) throw Exception('أرسل طلب المراجعة أولاً');
        final handoff = serverMap(ownerRes?['handoff']);
        if (handoff == null) throw Exception('أكمل مراجعة المالك للموقع أولاً');
        final body = {
          'request': req,
          'requestNonce': serverText(handoff, 'requestNonce'),
          'requestProof': serverText(handoff, 'requestProof'),
          'locationReference': referenceCtrl.text.trim().isNotEmpty ? referenceCtrl.text.trim() : serverText(handoff, 'locationReference'),
          'ownerReviewNonce': ownerNonceCtrl.text.trim().isNotEmpty ? ownerNonceCtrl.text.trim() : serverText(handoff, 'ownerReviewNonce'),
          'ownerReviewProof': ownerProofCtrl.text.trim().isNotEmpty ? ownerProofCtrl.text.trim() : serverText(handoff, 'ownerReviewProof'),
        };
        final res = await api.trackedLocationVerify(body);
        setState(() => verifyRes = res);
      });

  @override
  Widget build(BuildContext context) {
    final sku = serverMap(requestRes?['sku']);
    final handoff = serverMap(ownerRes?['handoff']);
    final verifiedSku = serverMap(verifyRes?['sku']);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        if (busy) const LinearProgressIndicator(),
        const SizedBox(height: 6),
        ServerSectionHeader(
          title: 'سلسلة إثبات موقع المخزون المتتبع',
          icon: Icons.travel_explore_rounded,
          subtitle: 'المشتري يطلب المراجعة ← المالك يختار موقعاً موثقاً ← المشتري يتحقق من الإثبات الحالي — دون حجز أو دفع',
        ),
        const SizedBox(height: 12),
        ServerCard(
          child: Column(children: [
            TextField(controller: storeCtrl, enabled: !busy, decoration: const InputDecoration(labelText: 'معرف المتجر (Store ID)', prefixIcon: Icon(Icons.storefront_outlined))),
            const SizedBox(height: 8),
            TextField(controller: branchCtrl, enabled: !busy, decoration: const InputDecoration(labelText: 'معرف فرع التاجر (Branch Wallet ID)', prefixIcon: Icon(Icons.store_outlined))),
            const SizedBox(height: 8),
            TextField(controller: productCtrl, enabled: !busy, decoration: const InputDecoration(labelText: 'معرف الصنف (Product ID)', prefixIcon: Icon(Icons.inventory_2_outlined))),
            const SizedBox(height: 8),
            TextField(controller: variantCtrl, enabled: !busy, decoration: const InputDecoration(labelText: 'معرف التشكيلة (اتركه فارغاً إن لا تشكيلة)', prefixIcon: Icon(Icons.style_outlined))),
            const SizedBox(height: 8),
            TextField(controller: qtyCtrl, enabled: !busy, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'الكمية بخطوات المخزون', prefixIcon: Icon(Icons.numbers_outlined))),
            const SizedBox(height: 10),
            ServerPrimaryButton(label: 'طلب مراجعة موقع الصنف', icon: Icons.send_outlined, onPressed: busy ? null : sendRequest),
          ]),
        ),
        if (error != null) ServerNotice(message: error!),
        if (requestRes != null) ...[
          const SizedBox(height: 10),
          ServerCard(
            borderColor: A2Z.primaryOf(context).withValues(alpha: 0.35),
            child: Column(children: [
              Row(children: [
                Icon(Icons.outbox_outlined, size: 15, color: A2Z.primaryOf(context)),
                const SizedBox(width: 6),
                Expanded(child: Text('طلب المراجعة صادر', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.primaryOf(context)))),
              ]),
              if (sku != null) ...[
                ServerInfoRow(label: 'الصنف', value: serverText(sku, 'productName')),
                ServerInfoRow(label: 'التشكيلة', value: serverText(sku, 'variantLabel').isEmpty ? '—' : serverText(sku, 'variantLabel')),
                ServerInfoRow(label: 'الكمية', value: '${serverText(sku, 'quantitySteps')} ${serverText(sku, 'unit')}'),
                ServerInfoRow(label: 'خطوة الوحدة', value: serverText(sku, 'unitStep')),
              ],
              ServerInfoRow(label: 'المرحلة', value: serverText(requestRes!, 'phase')),
              ServerInfoRow(label: 'تنتهي المراجعة', value: serverText(requestRes!, 'requestExpiresAt'), icon: Icons.schedule),
              const SizedBox(height: 4),
              CopyableBlock(label: 'requestNonce', text: serverText(requestRes!, 'requestNonce')),
              CopyableBlock(label: 'requestProof', text: serverText(requestRes!, 'requestProof')),
              ServerNotice(error: false, message: 'الخطوة التالية للمالك: أدخل بيانات موقعك المسجل (معرف الموقع والمراجعة والبصمة والرصيد) لإصدار المراجعة الموقعة.'),
            ]),
          ),
          const SizedBox(height: 10),
          ServerCard(
            borderColor: A2Z.warnOf(context).withValues(alpha: 0.4),
            child: Column(children: [
              ServerSectionHeader(title: 'مراجعة المالك واختيار الموقع', icon: Icons.warehouse_outlined, subtitle: 'القيم من سجل توزيع مخزونك: معرف الموقع + مراجعة التوزيع + بصمته + رصيد الخلية'),
              const SizedBox(height: 8),
              TextField(controller: ownerLocationCtrl, enabled: !busy, decoration: const InputDecoration(labelText: 'معرف الموقع (Location ID)', prefixIcon: Icon(Icons.place_outlined))),
              const SizedBox(height: 8),
              TextField(controller: ownerRevisionCtrl, enabled: !busy, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'مراجعة التوزيع المتوقعة', prefixIcon: Icon(Icons.history_edu_outlined))),
              const SizedBox(height: 8),
              TextField(controller: ownerHashCtrl, enabled: !busy, decoration: const InputDecoration(labelText: 'بصمة التوزيع (64 خانة سداسية)', prefixIcon: Icon(Icons.fingerprint))),
              const SizedBox(height: 8),
              TextField(controller: ownerCellStockCtrl, enabled: !busy, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'رصيد الخلية المتوقع', prefixIcon: Icon(Icons.inventory_2_outlined))),
              const SizedBox(height: 10),
              ServerPrimaryButton(label: 'إصدار المراجعة الموقعة للموقع', icon: Icons.verified_outlined, onPressed: busy ? null : ownerReview),
            ]),
          ),
        ],
        if (ownerRes != null) ...[
          const SizedBox(height: 10),
          ServerCard(
            borderColor: A2Z.okOf(context).withValues(alpha: 0.4),
            child: Column(children: [
              Row(children: [
                Icon(Icons.workspace_premium_outlined, size: 15, color: A2Z.okOf(context)),
                const SizedBox(width: 6),
                Expanded(child: Text('مراجعة المالك صدرت — ${serverText(ownerRes!, 'phase')}', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.okOf(context)))),
              ]),
              if (handoff != null) ...[
                CopyableBlock(label: 'locationReference', text: serverText(handoff, 'locationReference')),
                CopyableBlock(label: 'ownerReviewNonce', text: serverText(handoff, 'ownerReviewNonce')),
                CopyableBlock(label: 'ownerReviewProof', text: serverText(handoff, 'ownerReviewProof')),
              ],
              ServerInfoRow(label: 'تنتهي', value: serverText(ownerRes!, 'reviewExpiresAt'), icon: Icons.schedule),
              const SizedBox(height: 8),
              TextField(controller: referenceCtrl, enabled: !busy, decoration: const InputDecoration(labelText: 'مرجع الموقع (locationReference — معبأ تلقائياً)', prefixIcon: Icon(Icons.link_outlined))),
              const SizedBox(height: 8),
              TextField(controller: ownerNonceCtrl, enabled: !busy, decoration: const InputDecoration(labelText: 'nonce مراجعة المالك (معبأ تلقائياً)', prefixIcon: Icon(Icons.tag))),
              const SizedBox(height: 8),
              TextField(controller: ownerProofCtrl, enabled: !busy, decoration: const InputDecoration(labelText: 'إثبات مراجعة المالك (معبأ تلقائياً)', prefixIcon: Icon(Icons.fingerprint))),
              const SizedBox(height: 10),
              ServerPrimaryButton(label: 'تحقق المشتري من الإثبات الحالي', icon: Icons.fact_check_outlined, onPressed: busy ? null : verify),
            ]),
          ),
        ],
        if (verifyRes != null) ...[
          const SizedBox(height: 10),
          ServerCard(
            borderColor: A2Z.okOf(context).withValues(alpha: 0.6),
            child: Column(children: [
              Row(children: [
                Icon(Icons.verified_rounded, size: 18, color: A2Z.okOf(context)),
                const SizedBox(width: 6),
                Expanded(child: Text(serverText(verifyRes!, 'phase'), style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.okOf(context)))),
              ]),
              if (verifiedSku != null) ServerInfoRow(label: 'الصنف', value: '${serverText(verifiedSku, 'productName')} ×${serverText(verifiedSku, 'quantitySteps')}'),
              ServerInfoRow(label: 'لوحظ في', value: serverText(verifyRes!, 'observedAt')),
              ServerInfoRow(label: 'ينتهي الإثبات', value: serverText(verifyRes!, 'expiresAt')),
              ServerNotice(error: false, message: 'الإثبات صالح لحظياً (point-in-time) — استخدمه فوراً في الشراء المتتبع من تبويب «شراء متتبع».'),
            ]),
          ),
        ],
      ],
    );
  }
}

/// ---------- تبويب تسعير مكتب التوصيل ----------
class _OfficeQuoteTab extends StatefulWidget {
  const _OfficeQuoteTab();
  @override
  State<_OfficeQuoteTab> createState() => _OfficeQuoteTabState();
}

class _OfficeQuoteTabState extends State<_OfficeQuoteTab> {
  final api = PosMarketApi.instance;
  final storeCtrl = TextEditingController();
  final officeCtrl = TextEditingController();
  final latCtrl = TextEditingController();
  final lngCtrl = TextEditingController();
  bool busy = false;
  String? error;
  Map<String, dynamic>? quoteRes;
  Position? position;

  @override
  void dispose() {
    storeCtrl.dispose();
    officeCtrl.dispose();
    latCtrl.dispose();
    lngCtrl.dispose();
    super.dispose();
  }

  Future<void> run(Future<void> Function() fn) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await fn();
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> useGps() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) throw Exception('خدمة الموقع معطلة على الجهاز');
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) throw Exception('إذن الموقع مرفوض');
      final pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 15)));
      setState(() {
        position = pos;
        latCtrl.text = pos.latitude.toStringAsFixed(7);
        lngCtrl.text = pos.longitude.toStringAsFixed(7);
      });
    } catch (e) {
      setState(() => error = e.toString());
    }
  }

  Future<void> quote() => run(() async {
        final lat = latCtrl.text.trim();
        final lng = lngCtrl.text.trim();
        if (lat.isEmpty || lng.isEmpty) throw Exception('حدد إحداثيات التسليم (استخدم GPS أو أدخلها)');
        final res = await api.deliveryOfficeQuote(
            storeId: storeCtrl.text.trim(), deliveryLat: lat, deliveryLng: lng, officeId: officeCtrl.text.trim().isEmpty ? null : officeCtrl.text.trim());
        setState(() => quoteRes = res);
      });

  @override
  Widget build(BuildContext context) {
    final quotes = serverRows(quoteRes?['quotes']);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        if (busy) const LinearProgressIndicator(),
        const SizedBox(height: 6),
        ServerSectionHeader(
          title: 'تسعير معلوماتي لتوصيل مكتب المنصة',
          icon: Icons.local_shipping_outlined,
          subtitle: 'عرض مسبق للدفع فقط — لا يشغّل مكتباً ولا يحجز سائقاً ولا يُنشئ طلباً (INFORMATIONAL_PRECHECKOUT)',
        ),
        const SizedBox(height: 12),
        ServerCard(
          child: Column(children: [
            TextField(controller: storeCtrl, enabled: !busy, decoration: const InputDecoration(labelText: 'معرف المتجر (يدعم توصيل المنصة)', prefixIcon: Icon(Icons.storefront_outlined))),
            const SizedBox(height: 8),
            TextField(controller: officeCtrl, enabled: !busy, decoration: const InputDecoration(labelText: 'معرف مكتب بعينه (اختياري)', prefixIcon: Icon(Icons.local_shipping_outlined))),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: TextField(controller: latCtrl, enabled: !busy, keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true), decoration: const InputDecoration(labelText: 'خط العرض', prefixIcon: Icon(Icons.my_location)))),
              const SizedBox(width: 8),
              Expanded(child: TextField(controller: lngCtrl, enabled: !busy, keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true), decoration: const InputDecoration(labelText: 'خط الطول', prefixIcon: Icon(Icons.location_on_outlined)))),
            ]),
            const SizedBox(height: 8),
            ServerSecondaryButton(label: 'استخدام موقعي الحالي (GPS)', icon: Icons.gps_fixed_rounded, onPressed: busy ? null : useGps),
            const SizedBox(height: 8),
            ServerPrimaryButton(label: 'اطلب عروض التوصيل', icon: Icons.request_quote_outlined, onPressed: busy ? null : quote),
          ]),
        ),
        if (error != null) ServerNotice(message: error!),
        if (quoteRes != null) ...[
          const SizedBox(height: 10),
          ServerCard(
            child: Column(children: [
              ServerInfoRow(label: 'المتجر', value: serverText(quoteRes!, 'storeName')),
              ServerInfoRow(label: 'العملة', value: serverMoney(quoteRes!['currency'])),
              ServerInfoRow(label: 'السياسة', value: serverText(quoteRes!, 'policy')),
              ServerInfoRow(label: 'نوع العرض', value: serverText(quoteRes!, 'quoteType')),
              ServerInfoRow(label: 'متاح؟', value: quoteRes!['quoteAvailable'] == true ? 'نعم' : 'لا — ${serverText(quoteRes!, 'reason')}', valueColor: quoteRes!['quoteAvailable'] == true ? A2Z.okOf(context) : A2Z.warnOf(context)),
              if (quoteRes!['candidatesTruncated'] == true) ServerInfoRow(label: 'المكاتب المتجاوزة', value: 'قائمة المرشحين مقتطعة (20 كحد أقصى)'),
            ]),
          ),
          const SizedBox(height: 10),
          if (quotes.isEmpty) const ServerEmpty(title: 'لا عرض متاح الآن', sub: 'لا مكتب معتمد مطابق للمنطقة والعملة حالياً', icon: Icons.local_shipping_outlined),
          ...quotes.map((q) => ServerCard(
                borderColor: A2Z.gold.withValues(alpha: 0.4),
                child: Column(children: [
                  Row(children: [
                    Icon(Icons.local_shipping_rounded, size: 16, color: A2Z.primaryOf(context)),
                    const SizedBox(width: 6),
                    Expanded(child: Text(serverText(q, 'officeName'), style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5, color: A2Z.inkOf(context)))),
                    Text('${serverMoney(q['fee'])} ${serverMoney(quoteRes!['currency'])}',
                        style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.inkOf(context))),
                  ]),
                  ServerInfoRow(label: 'المنطقة', value: '${serverText(q, 'zoneCode')} · ${serverText(q, 'city')} ${serverText(q, 'subarea')}'.trim(), icon: Icons.map_outlined),
                  ServerInfoRow(label: 'الوقت المتوقع', value: '${serverText(q, 'etaMinMinutes')}-${serverText(q, 'etaMaxMinutes')} دقيقة', icon: Icons.schedule),
                  ServerInfoRow(label: 'الموافقة مراجعة', value: serverText(q, 'approvalReviewedAt')),
                  CopyableBlock(label: 'quoteId', text: serverText(q, 'quoteId')),
                  CopyableBlock(label: 'quoteProof', text: serverText(q, 'quoteProof')),
                  ServerInfoRow(label: 'ينتهي', value: serverText(q, 'expiresAt'), icon: Icons.schedule),
                ]),
              )),
        ],
      ],
    );
  }
}

/// ---------- تبويب إثبات مزود التوصيل ----------
class _DispatchEvidenceTab extends StatefulWidget {
  const _DispatchEvidenceTab();
  @override
  State<_DispatchEvidenceTab> createState() => _DispatchEvidenceTabState();
}

class _DispatchEvidenceTabState extends State<_DispatchEvidenceTab> {
  final api = PosMarketApi.instance;
  final reviewInputCtrl = TextEditingController();
  final receiptIdCtrl = TextEditingController();
  final receiptProofCtrl = TextEditingController();
  final dispatcherCtrl = TextEditingController();
  final driverCtrl = TextEditingController();
  final challengeJsonCtrl = TextEditingController();
  final attestationJsonCtrl = TextEditingController();
  bool busy = false;
  String? error;
  Map<String, dynamic>? challengeRes;
  Map<String, dynamic>? verifyRes;

  @override
  void dispose() {
    reviewInputCtrl.dispose();
    receiptIdCtrl.dispose();
    receiptProofCtrl.dispose();
    dispatcherCtrl.dispose();
    driverCtrl.dispose();
    challengeJsonCtrl.dispose();
    attestationJsonCtrl.dispose();
    super.dispose();
  }

  Future<void> run(Future<void> Function() fn) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await fn();
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }


  Future<void> challenge() => run(() async {
        final reviewInput = _parseJson(reviewInputCtrl.text.trim(), 'مراجعة تخطيط الطلب (JSON)');
        final res = await api.officeDispatchEvidence({
          'phase': 'CHALLENGE',
          'reviewInput': reviewInput,
          'planningReceiptId': receiptIdCtrl.text.trim(),
          'planningReceiptProof': receiptProofCtrl.text.trim(),
          'dispatcherUserId': dispatcherCtrl.text.trim(),
          'driverUserId': driverCtrl.text.trim(),
        });
        setState(() {
          challengeRes = res;
          verifyRes = null;
          final ch = serverMap(res['challenge']);
          if (ch != null) challengeJsonCtrl.text = jsonEncode(ch);
        });
      });

  Future<void> verify() => run(() async {
        final reviewInput = _parseJson(reviewInputCtrl.text.trim(), 'مراجعة تخطيط الطلب (JSON)');
        final challenge = _parseJson(challengeJsonCtrl.text.trim(), 'التحدي (JSON من مرحلة التحدي)');
        final attestation = _parseJson(attestationJsonCtrl.text.trim(), 'إقرار المزود الموقع (JSON)');
        final res = await api.officeDispatchEvidence({
          'phase': 'VERIFY',
          'reviewInput': reviewInput,
          'planningReceiptId': receiptIdCtrl.text.trim(),
          'planningReceiptProof': receiptProofCtrl.text.trim(),
          'dispatcherUserId': dispatcherCtrl.text.trim(),
          'driverUserId': driverCtrl.text.trim(),
          'challenge': challenge,
          'attestation': attestation,
        });
        setState(() => verifyRes = res);
      });

  dynamic _parseJson(String text, String label) {
    if (text.isEmpty) throw Exception('أدخل $label');
    try {
      return jsonDecode(text);
    } catch (_) {
      throw Exception('$label غير صالح JSON');
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        if (busy) const LinearProgressIndicator(),
        const SizedBox(height: 6),
        ServerSectionHeader(
          title: 'إثبات مزود التوصيل (Ed25519)',
          icon: Icons.verified_user_outlined,
          subtitle: 'تحدي موقّع من الخادم ثم إقرار موقّع من مزود التوصيل — إثبات معلوماتي فقط مرتبط بمراجعة تخطيط الطلب الحالية',
        ),
        const SizedBox(height: 12),
        ServerCard(
          child: Column(children: [
            TextField(controller: reviewInputCtrl, enabled: !busy, maxLines: 4, minLines: 2, decoration: const InputDecoration(labelText: 'مدخل مراجعة التخطيط (JSON)', prefixIcon: Icon(Icons.reviews_outlined), alignLabelWithHint: true)),
            const SizedBox(height: 8),
            TextField(controller: receiptIdCtrl, enabled: !busy, decoration: const InputDecoration(labelText: 'معرف إيصال التخطيط', prefixIcon: Icon(Icons.receipt_outlined))),
            const SizedBox(height: 8),
            TextField(controller: receiptProofCtrl, enabled: !busy, decoration: const InputDecoration(labelText: 'إثبات إيصال التخطيط', prefixIcon: Icon(Icons.fingerprint))),
            const SizedBox(height: 8),
            TextField(controller: dispatcherCtrl, enabled: !busy, decoration: const InputDecoration(labelText: 'معرف مرسِل التوصيل', prefixIcon: Icon(Icons.support_agent_outlined))),
            const SizedBox(height: 8),
            TextField(controller: driverCtrl, enabled: !busy, decoration: const InputDecoration(labelText: 'معرف السائق', prefixIcon: Icon(Icons.delivery_dining_outlined))),
            const SizedBox(height: 10),
            ServerPrimaryButton(label: 'إصدار تحدي المزود', icon: Icons.gavel_outlined, onPressed: busy ? null : challenge),
          ]),
        ),
        if (error != null) ServerNotice(message: error!),
        if (challengeRes != null) ...[
          const SizedBox(height: 10),
          ServerCard(
            borderColor: A2Z.warnOf(context).withValues(alpha: 0.4),
            child: Column(children: [
              Row(children: [
                Icon(Icons.quiz_outlined, size: 15, color: A2Z.warnOf(context)),
                const SizedBox(width: 6),
                Expanded(child: Text(serverText(challengeRes!, 'evidenceState'), style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.warnOf(context)))),
              ]),
              ServerInfoRow(label: 'المكتب', value: serverText(challengeRes!, 'officeId')),
              ServerInfoRow(label: 'إيصال التخطيط', value: shortRef(serverText(challengeRes!, 'planningReceiptId'))),
              ServerInfoRow(label: 'المهايئ', value: serverText(challengeRes!, 'adapterId')),
              const SizedBox(height: 6),
              Text('التحدي (أرسله لمزود التوصيل للتوقيع):', style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context))),
              const SizedBox(height: 4),
              CopyableBlock(label: 'challenge', text: jsonEncode(serverMap(challengeRes!['challenge']) ?? const {})),
            ]),
          ),
          const SizedBox(height: 10),
          ServerCard(
            child: Column(children: [
              TextField(controller: challengeJsonCtrl, enabled: !busy, maxLines: 3, decoration: const InputDecoration(labelText: 'التحدي (JSON — معبأ تلقائياً)', prefixIcon: Icon(Icons.data_object))),
              const SizedBox(height: 8),
              TextField(controller: attestationJsonCtrl, enabled: !busy, maxLines: 4, minLines: 2, decoration: const InputDecoration(labelText: 'إقرار المزود الموقع (JSON): receiptId, requestDigest, declaration, acceptedAtMs, signature', prefixIcon: Icon(Icons.draw_outlined), alignLabelWithHint: true)),
              const SizedBox(height: 10),
              ServerPrimaryButton(label: 'تحقق من إقرار المزود', icon: Icons.verified_outlined, onPressed: busy ? null : verify),
            ]),
          ),
        ],
        if (verifyRes != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: ServerCard(
              borderColor: A2Z.okOf(context).withValues(alpha: 0.5),
              child: Column(children: [
                Row(children: [
                  Icon(Icons.verified_rounded, size: 18, color: A2Z.okOf(context)),
                  const SizedBox(width: 6),
                  Expanded(child: Text(serverText(verifyRes!, 'evidenceState'), style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.okOf(context)))),
                ]),
                ServerInfoRow(label: 'إقرار المزود مؤكد؟', value: verifyRes!['providerDeclarationVerified'] == true ? 'نعم' : 'لا'),
                ServerInfoRow(label: 'إيصال المزود', value: shortRef(serverText(verifyRes!, 'providerReceiptId'))),
                ServerInfoRow(label: 'قبول المزود', value: serverText(verifyRes!, 'providerAcceptedAt')),
                ServerInfoRow(label: 'ينتهي الإثبات', value: serverText(verifyRes!, 'evidenceExpiresAt')),
                ServerNotice(error: false, message: 'إثبات قراءة فقط — لا ينشئ طلباً أو إسناد سائق أو تسوية.'),
              ]),
            ),
          ),
      ],
    );
  }
}

/// ---------- تبويب الشراء المتتبع ----------
class _TrackedCheckoutTab extends StatefulWidget {
  const _TrackedCheckoutTab();
  @override
  State<_TrackedCheckoutTab> createState() => _TrackedCheckoutTabState();
}

class _TrackedCheckoutTabState extends State<_TrackedCheckoutTab> {
  final api = PosMarketApi.instance;
  final http = ApiClient.instance;
  final handoffCtrl = TextEditingController();
  String? pocketId;
  List<Map<String, dynamic>> pockets = [];
  bool busy = false;
  String? error;
  Map<String, dynamic>? reviewRes;
  Map<String, dynamic>? receiptRes;
  Map<String, dynamic>? pendingOp;
  Timer? poller;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) loadPockets();
    });
  }

  @override
  void dispose() {
    poller?.cancel();
    handoffCtrl.dispose();
    super.dispose();
  }

  Future<void> loadPockets() async {
    try {
      final p = await http.get(Endpoints.walletPockets);
      if (!mounted) return;
      setState(() {
        pockets = serverRows(p['wallet'] is Map ? p['wallet']['pockets'] : p['pockets'])
            .where((pk) => pk['currency'] != null && pk['pocketNumber'] != 'POCKET_4')
            .toList();
      });
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    }
  }

  Future<void> run(Future<void> Function() fn) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await fn();
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  dynamic _parseJson(String text, String label) {
    if (text.isEmpty) throw Exception('أدخل $label');
    try {
      return jsonDecode(text);
    } catch (_) {
      throw Exception('$label غير صالح JSON');
    }
  }

  Map<String, dynamic> handoff() {
    final parsed = _parseJson(handoffCtrl.text.trim(), 'تسليم المالك (handoff JSON من سلسلة الموقع المتتبع)');
    if (parsed is! Map) throw Exception('تسليم المالك يجب أن يكون كائن JSON');
    return Map<String, dynamic>.from(parsed);
  }

  Future<void> review() => run(() async {
        if (pocketId == null) throw Exception('اختر جيب الدفع بعملة USD');
        final res = await api.trackedCheckoutReview(handoff: handoff(), pocketId: pocketId!);
        setState(() {
          reviewRes = res;
          receiptRes = null;
        });
      });

  Future<void> confirm() => run(() async {
        if (pocketId == null) throw Exception('اختر جيب الدفع بعملة USD');
        final ho = handoff();
        final ownerNonce = ho['ownerReviewNonce']?.toString() ?? '';
        if (!validOperationKey(ownerNonce)) throw Exception('تسليم المالك يجب أن يتضمن ownerReviewNonce صالحاً');
        try {
          final res = await api.trackedCheckoutConfirm(
              handoff: ho,
              pocketId: pocketId!,
              quoteNonce: serverText(reviewRes!, 'quoteNonce'),
              quoteProof: serverText(reviewRes!, 'quoteProof'),
              idempotencyKey: ownerNonce);
          setState(() {
            receiptRes = res;
            reviewRes = null;
          });
        } on ApiException catch (e) {
          if (e.statusCode == null) {
            setState(() => pendingOp = {'key': ownerNonce, 'requestHash': serverText(reviewRes!, 'confirmationRequestHash')});
            poller?.cancel();
            poller = Timer.periodic(const Duration(seconds: 6), (_) => pollStatus());
            return;
          }
          rethrow;
        }
      });

  Future<void> pollStatus() async {
    if (pendingOp == null) return;
    try {
      final res = await api.trackedCheckoutPurchaseReceiptStatus(pendingOp!['key'].toString(), pendingOp!['requestHash'].toString());
      if (mounted && res['found'] == true) {
        setState(() {
          receiptRes = serverMap(res['receipt']) ?? res;
          pendingOp = null;
        });
        poller?.cancel();
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final sku = serverMap(reviewRes?['sku'] ?? receiptRes?['sku']);
    final usdPockets = pockets.where((p) => p['currency'] == 'USD').toList();
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        if (busy) const LinearProgressIndicator(),
        const SizedBox(height: 6),
        ServerSectionHeader(
          title: 'الشراء المتتبع المراجع (USD رقمي)',
          icon: Icons.shopping_cart_checkout_rounded,
          subtitle: 'يستخدم تسليم المالك المتحقق منه — معاينة موقعة ثم تأكيد بمفتاح مراجعة المالك نفسه (مرة واحدة)',
        ),
        const SizedBox(height: 12),
        ServerCard(
          child: Column(children: [
            TextField(
                controller: handoffCtrl,
                enabled: !busy,
                maxLines: 5,
                minLines: 3,
                decoration: const InputDecoration(
                    labelText: 'تسليم المالك (handoff JSON من سلسلة الموقع المتتبع)', prefixIcon: Icon(Icons.input), alignLabelWithHint: true)),
            const SizedBox(height: 8),
            if (usdPockets.isEmpty)
              const ServerNotice(message: 'لا جيب USD متاح للدفع — الشراء المتتبع يدعم USD رقمي فقط حالياً.'),
            if (usdPockets.isNotEmpty)
              DropdownButtonFormField<String>(
                initialValue: pocketId,
                isExpanded: true,
                borderRadius: BorderRadius.circular(14),
                items: [
                  for (final p in usdPockets)
                    DropdownMenuItem(
                        value: serverText(p, 'id'),
                        child: Text("USD · ${serverMoney(p['cashBalance'])} (${serverText(p, 'pocketNumber')})", style: const TextStyle(fontSize: 12.5)))
                ],
                onChanged: busy ? null : (v) => setState(() => pocketId = v),
                decoration: const InputDecoration(labelText: 'جيب الدفع (USD)', prefixIcon: Icon(Icons.account_balance_wallet_outlined)),
              ),
            const SizedBox(height: 10),
            ServerPrimaryButton(label: 'معاينة الشراء المتتبع', icon: Icons.visibility_outlined, onPressed: busy || pocketId == null ? null : review),
          ]),
        ),
        if (error != null) ServerNotice(message: error!),
        if (reviewRes != null) ...[
          const SizedBox(height: 10),
          ServerCard(
            borderColor: A2Z.primaryOf(context).withValues(alpha: 0.35),
            child: Column(children: [
              Row(children: [
                Icon(Icons.fact_check_outlined, size: 15, color: A2Z.primaryOf(context)),
                const SizedBox(width: 6),
                Expanded(child: Text('معاينة موقعة (غير مدفوعة)', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.primaryOf(context)))),
              ]),
              if (sku != null) ServerInfoRow(label: 'الصنف', value: serverText(sku, 'productName')),
              ServerInfoRow(label: 'الإجمالي', value: '${serverMoney(reviewRes!['total'])} USD', icon: Icons.payments_outlined),
              ServerInfoRow(label: 'سعر الوحدة', value: serverMoney(reviewRes!['unitPrice'])),
              ServerInfoRow(label: 'نقاط المكافأة', value: serverText(reviewRes!, 'rewardPoints'), icon: Icons.stars_outlined),
              ServerInfoRow(label: 'أجرة التوصيل', value: serverMoney(reviewRes!['deliveryFee'])),
              ServerInfoRow(label: 'الخصم', value: serverMoney(reviewRes!['discount'])),
              ServerInfoRow(label: 'ينتهي', value: serverText(reviewRes!, 'expiresAt'), icon: Icons.schedule),
              CopyableBlock(label: 'quoteNonce', text: serverText(reviewRes!, 'quoteNonce')),
              CopyableBlock(label: 'quoteProof', text: serverText(reviewRes!, 'quoteProof')),
              ServerNotice(error: false, message: 'التأكيد يستخدم مفتاح مراجعة المالك (ownerReviewNonce) نفسه — لمرة واحدة فقط.'),
              const SizedBox(height: 8),
              ServerPrimaryButton(label: 'تأكيد الشراء ودفع الجيب', icon: Icons.paypal_outlined, onPressed: busy ? null : confirm),
            ]),
          ),
        ],
        if (pendingOp != null)
          Container(
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: A2Z.warnSoftOf(context),
              borderRadius: BorderRadius.circular(A2ZRadius.md),
              border: Border.all(color: A2Z.warnOf(context).withValues(alpha: 0.35)),
            ),
            child: Row(children: [
              Icon(Icons.sync_rounded, size: 18, color: A2Z.warnOf(context)),
              const SizedBox(width: 8),
              Expanded(
                  child: Text('الشراء مرسل بمفتاح مراجعة المالك — استطلاع الإيصال كل 6 ثوانٍ',
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: A2Z.warnOf(context), height: 1.4))),
              IconButton(onPressed: pollStatus, icon: const Icon(Icons.refresh, size: 18)),
            ]),
          ),
        if (receiptRes != null) ...[
          const SizedBox(height: 10),
          ServerCard(
            borderColor: A2Z.okOf(context).withValues(alpha: 0.55),
            child: Column(children: [
              Row(children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(color: A2Z.okSoftOf(context), shape: BoxShape.circle),
                  child: Icon(Icons.check_circle_outline, color: A2Z.okOf(context), size: 24),
                ),
                const SizedBox(width: 10),
                Expanded(child: Text('تم الشراء المتتبع', style: TextStyle(fontFamily: 'A2Z', fontWeight: FontWeight.w900, fontSize: 15, color: A2Z.inkOf(context)))),
              ]),
              ServerInfoRow(label: 'رقم الطلب', value: serverText(receiptRes!, 'orderNumber'), icon: Icons.receipt_long_outlined),
              ServerInfoRow(label: 'معرف الطلب', value: shortRef(serverText(receiptRes!, 'orderId'))),
              ServerInfoRow(label: 'قيد الدفع', value: serverText(receiptRes!, 'entryNumber'), icon: Icons.menu_book),
              ServerInfoRow(label: 'الإجمالي', value: '${serverMoney(receiptRes!['total'])} ${serverMoney(receiptRes!['currency'])}'),
              ServerInfoRow(label: 'الكمية', value: serverText(receiptRes!, 'quantity')),
              ServerInfoRow(label: 'نقاط المكافأة', value: serverText(receiptRes!, 'rewardPoints'), icon: Icons.stars_outlined),
              ServerInfoRow(label: 'حالة الطلب عند التنفيذ', value: serverText(receiptRes!, 'statusAtCommit')),
              ServerInfoRow(label: 'الدفع مرتكب؟', value: receiptRes!['paymentCommitted'] == true ? 'نعم' : 'لا'),
              ServerInfoRow(label: 'المخزون مرتكب؟', value: receiptRes!['stockCommitted'] == true ? 'نعم' : 'لا'),
            ]),
          ),
        ],
      ],
    );
  }
}

/// كتلة نصية قابلة للنسخ (معرفات وإثباتات)
class CopyableBlock extends StatelessWidget {
  final String label;
  final String text;
  const CopyableBlock({super.key, required this.label, required this.text});

  @override
  Widget build(BuildContext context) {
    if (text.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: A2Z.softBgOf(context),
          borderRadius: BorderRadius.circular(A2ZRadius.md),
        ),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: TextStyle(fontSize: 9.5, color: A2Z.ink3Of(context), fontWeight: FontWeight.w800)),
              const SizedBox(height: 2),
              SelectableText(text, maxLines: 3, style: TextStyle(fontSize: 10.5, color: A2Z.inkSoftOf(context), fontFamily: 'monospace')),
            ]),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: 'نسخ',
            onPressed: () {
              Clipboard.setData(ClipboardData(text: text));
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('نُسخ'), duration: Duration(milliseconds: 800)));
            },
            icon: const Icon(Icons.copy, size: 16),
          ),
        ]),
      ),
    );
  }
}
