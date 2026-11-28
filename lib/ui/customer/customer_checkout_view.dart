// ============================================================
// A2Z HORIZON — شاشة إتمام الطلب والدفع متعدد الجيوب (Screen 32)
// مطابقة دقيقة 1:1 لـ CheckoutView في client-market.tsx
// حسابات القيد المزدوج الحقيقي 1101=2101، محدد الخريطة، ودعم العملات الثلاث
// ============================================================

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/geo_qr_views.dart';
import '../common/widgets.dart';
import 'customer_order_tracking_view.dart';

class CustomerCheckoutView extends StatefulWidget {
  final Store? store;

  const CustomerCheckoutView({super.key, this.store});

  @override
  State<CustomerCheckoutView> createState() => _CustomerCheckoutViewState();
}

class _CustomerCheckoutViewState extends State<CustomerCheckoutView> {
  List<Map<String, Object?>> _items = [];
  bool _loading = true;
  String _payMethod = 'DIGITAL'; // DIGITAL, CASH, OTHER
  String _fulfillmentType = 'DELIVERY'; // DELIVERY, PICKUP, DINE_IN
  final TextEditingController _payerNameCtrl = TextEditingController();
  final TextEditingController _addressCtrl = TextEditingController(text: 'صنعاء — شارع حدة — جوار مركز الكمبيوتر');
  final TextEditingController _couponCtrl = TextEditingController();

  Pocket? _selectedPocket;
  List<Pocket> _cashPockets = [];
  Map<String, dynamic>? _previewData;
  bool _reviewing = false;
  bool _submitting = false;
  String? _error;

  // الخريطة والموقع
  double? _deliveryLat = 15.3480;
  double? _deliveryLng = 44.1910;

  // نتيجة نجاح الطلب
  Order? _completedOrder;

  @override
  void initState() {
    super.initState();
    _loadCart();
  }

  @override
  void dispose() {
    _payerNameCtrl.dispose();
    _addressCtrl.dispose();
    _couponCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadCart() async {
    final app = context.read<AppState>();
    setState(() => _loading = true);
    final me = app.me;
    if (me == null) {
      if (!mounted) return;
      setState(() {
        _items = [];
        _cashPockets = [];
        _loading = false;
        _error = 'يرجى تسجيل الدخول أولاً لإتمام الطلب';
      });
      return;
    }

    final list = await app.orders.cartDetailed(me.id);
    final pockets = await app.repo.pockets(me.id);
    final cash = pockets.where((p) => p.currency != null && p.pocketNumber != 'POCKET_4').toList();

    Pocket? initialPocket;
    if (cash.isNotEmpty) {
      initialPocket = cash.firstWhere(
        (p) => p.currency == 'YER',
        orElse: () => cash.first,
      );
    }

    final savedAddrs = await app.repo.savedAddresses(me.id);
    if (savedAddrs.isNotEmpty) {
      final def = savedAddrs.firstWhere((a) => a.isDefault, orElse: () => savedAddrs.first);
      final formatted = '${def.city} — ${def.street}${def.details.isNotEmpty ? " — ${def.details}" : ""}';
      _addressCtrl.text = formatted;
    }

    if (!mounted) return;
    setState(() {
      _items = list;
      _cashPockets = cash;
      _selectedPocket = initialPocket;
      _loading = false;
    });
  }

  int get _subtotalYer {
    int s = 0;
    for (final it in _items) {
      final p = (it['price'] as int?) ?? 0;
      final q = (it['qty'] as int?) ?? 0;
      s += p * q;
    }
    return s;
  }

  int get _deliveryFeeYer {
    if (_fulfillmentType != 'DELIVERY') return 0;
    if (widget.store != null && widget.store!.minFreeDelivery > 0 && _subtotalYer >= widget.store!.minFreeDelivery) {
      return 0;
    }
    return 100000; // 1,000 YER
  }

  int get _totalYer => _subtotalYer + _deliveryFeeYer;

  Future<void> _runReview() async {
    final app = context.read<AppState>();
    setState(() {
      _reviewing = true;
      _error = null;
    });

    final me = app.me;
    if (me == null) {
      setState(() {
        _error = 'يرجى تسجيل الدخول أولاً';
        _reviewing = false;
      });
      return;
    }

    try {
      try {
        final apiRes = await app.checkoutOrder(
          confirm: false,
          paymentMethod: _payMethod == 'CASH' ? 'CASH' : 'DIGITAL',
          pocketId: _selectedPocket?.id.toString(),
          address: _addressCtrl.text.trim(),
        );
        if (apiRes.ok && apiRes.data.isNotEmpty) {
          if (!mounted) return;
          setState(() {
            _previewData = apiRes.data;
            _reviewing = false;
          });
          return;
        }
      } catch (e) {
        debugPrint('Checkout preview API error, falling back to local: $e');
      }

      final res = await app.orders.previewCheckout(
        userId: me.id,
        pocketId: _payMethod == 'DIGITAL' ? _selectedPocket?.id : null,
        paymentMethod: _payMethod == 'CASH' ? 'CASH' : 'WALLET',
        couponCode: _couponCtrl.text.trim().isNotEmpty ? _couponCtrl.text.trim() : null,
      );

      if (!mounted) return;
      if (res['ok'] == false) {
        setState(() {
          _error = (res['message'] as String?) ?? 'تعذر مراجعة الطلب';
          _reviewing = false;
        });
        return;
      }

      setState(() {
        _previewData = res;
        _reviewing = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _reviewing = false;
      });
    }
  }

  Future<void> _submitOrder() async {
    final app = context.read<AppState>();
    setState(() {
      _submitting = true;
      _error = null;
    });

    final me = app.me;
    if (me == null) {
      setState(() {
        _error = 'يرجى تسجيل الدخول أولاً لإتمام الطلب';
        _submitting = false;
      });
      return;
    }

    try {
      try {
        final apiRes = await app.checkoutOrder(
          confirm: true,
          paymentMethod: _payMethod == 'CASH' ? 'CASH' : 'DIGITAL',
          pocketId: _selectedPocket?.id.toString(),
          address: _addressCtrl.text.trim(),
          deliveryLat: _deliveryLat,
          deliveryLng: _deliveryLng,
          payerName: _payerNameCtrl.text.trim().isEmpty ? null : _payerNameCtrl.text.trim(),
        );
        if (apiRes.ok && apiRes.data['order'] != null) {
          final oMap = apiRes.data['order'] as Map<String, dynamic>;
          final parsedOrder = Order.fromMap({
            ...oMap,
            'address': _addressCtrl.text.trim(),
            'paymentMethod': _payMethod == 'CASH' ? 'CASH' : 'DIGITAL',
          });
          if (!mounted) return;
          setState(() {
            _completedOrder = parsedOrder;
            _submitting = false;
          });
          app.bump();
          return;
        }
      } catch (e) {
        debugPrint('Checkout API error, falling back to local: $e');
      }

      final res = await app.orders.checkout(
        userId: me.id,
        pocketId: _payMethod == 'DIGITAL' ? _selectedPocket?.id : null,
        paymentMethod: _payMethod == 'CASH' ? 'CASH' : 'WALLET',
        couponCode: _couponCtrl.text.trim().isNotEmpty ? _couponCtrl.text.trim() : null,
        address: _addressCtrl.text.trim(),
        deliveryLat: _deliveryLat,
        deliveryLng: _deliveryLng,
        note: '${_fulfillmentType == "PICKUP" ? "[استلام سفري من المحل 🛍️] " : _fulfillmentType == "DINE_IN" ? "[حجز محلي / طاولة 🍽️] " : "[توصيل 🛵] "}${_payMethod == "OTHER" ? "الدافع: ${_payerNameCtrl.text.trim()}" : ""}'.trim(),
      );

      if (!mounted) return;
      if (!res.ok) {
        setState(() {
          _error = res.message;
          _submitting = false;
        });
        return;
      }

      Order? ord;
      final dynamic d = res.data;
      if (d is Map && d['order'] is Order) {
        ord = d['order'] as Order;
      } else if (d is Map && d['orderId'] != null) {
        ord = await app.repo.order(d['orderId'] as int);
      }
      if (ord == null) {
        throw Exception(res.message.isNotEmpty ? res.message : 'تعذر تحميل بيانات الطلب');
      }
      setState(() {
        _completedOrder = ord;
        _submitting = false;
      });
      app.bump();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _submitting = false;
      });
    }
  }

  void _openMapPicker() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => A2ZMapPickerSheet(
        initialLat: _deliveryLat ?? 15.3480,
        initialLng: _deliveryLng ?? 44.1910,
        onConfirm: (loc) {
          setState(() {
            _deliveryLat = loc.lat;
            _deliveryLng = loc.lng;
          });
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        body: Center(child: LoadingView()),
      );
    }

    if (_completedOrder != null) {
      return _buildSuccessScreen();
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text('إتمام الطلب والدفع', style: TextStyle(fontWeight: FontWeight.w900)),
        backgroundColor: A2Z.navyDark,
        foregroundColor: Colors.white,
        centerTitle: true,
      ),
      body: _items.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.shopping_cart_outlined, size: 72, color: Color(0xFFCBD5E1)),
                    const SizedBox(height: 16),
                    Text('سلة التسوق فارغة', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: A2Z.inkOf(context))),
                    const SizedBox(height: 8),
                    Text('تصفح أصناف المتجر وأضف ما ترغب به لإتمام الشراء', style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context))),
                    const SizedBox(height: 20),
                    ElevatedButton(
                      onPressed: () => Navigator.pop(context),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: A2Z.royalBlue,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      child: const Text('تصفح المتاجر'),
                    ),
                  ],
                ),
              ),
            )
          : SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // بطاقة الأصناف في السلة
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.receipt_long, color: A2Z.royalBlue, size: 20),
                                const SizedBox(width: 8),
                                Text(
                                  'أصناف الطلب (${_items.length})',
                                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: A2Z.navyDark),
                                ),
                              ],
                            ),
                            if (widget.store != null)
                              Text(
                                widget.store!.name,
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: A2Z.ink3Of(context)),
                              ),
                          ],
                        ),
                        const Divider(height: 24),
                        ..._items.map((it) {
                          final p = (it['price'] as int?) ?? 0;
                          final q = (it['qty'] as int?) ?? 0;
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        (it['name'] as String?) ?? '',
                                        style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: A2Z.inkOf(context)),
                                      ),
                                      Text(
                                        '${Money.fmt(p)} ر.ي × $q',
                                        style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context)),
                                      ),
                                    ],
                                  ),
                                ),
                                Text(
                                  '${Money.fmt(p * q)} ر.ي',
                                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.inkOf(context)),
                                ),
                              ],
                            ),
                          );
                        }),
                        const Divider(height: 24),

                        // الحسابات المالية
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('المجموع الفرعي', style: TextStyle(fontSize: 13, color: A2Z.ink2)),
                            Text('${Money.fmt(_subtotalYer)} ر.ي', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('أجرة التوصيل', style: TextStyle(fontSize: 13, color: A2Z.ink2)),
                            _deliveryFeeYer == 0
                                ? const Text('مجاني ✓', style: TextStyle(color: Color(0xFF16A34A), fontWeight: FontWeight.w900, fontSize: 13))
                                : Text('${Money.fmt(_deliveryFeeYer)} ر.ي', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                          ],
                        ),
                        if (widget.store != null && widget.store!.minFreeDelivery > 0 && _subtotalYer < widget.store!.minFreeDelivery)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: const Color(0xFFEFF6FF),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                'أضف بقيمة ${Money.fmt(widget.store!.minFreeDelivery - _subtotalYer)} ر.ي ليصبح التوصيل مجانياً',
                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: A2Z.royalBlue),
                              ),
                            ),
                          ),
                        const Divider(height: 24),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('الإجمالي المستحق', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: A2Z.navyDark)),
                            Text(
                              '${Money.fmt(_totalYer)} ر.ي',
                              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: A2Z.royalBlue),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // نوع استلام وتنفيذ الطلب (توصيل، سفري، محلي)
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.directions_bike_rounded, color: A2Z.royalBlue, size: 20),
                            SizedBox(width: 8),
                            Text(
                              'طريقة استلام وتنفيذ الطلب',
                              style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: A2Z.navyDark),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            _buildFulfillmentOption(
                              id: 'DELIVERY',
                              title: 'توصيل للموقع',
                              sub: 'عبر الكابتن 🛵',
                              icon: Icons.delivery_dining_rounded,
                            ),
                            const SizedBox(width: 8),
                            _buildFulfillmentOption(
                              id: 'PICKUP',
                              title: 'استلام سفري',
                              sub: 'بدون رسوم 🛍️',
                              icon: Icons.shopping_bag_outlined,
                            ),
                            const SizedBox(width: 8),
                            _buildFulfillmentOption(
                              id: 'DINE_IN',
                              title: 'حجز محلي',
                              sub: 'طاولة بالمتجر 🍽️',
                              icon: Icons.table_restaurant_rounded,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // عنوان وموقع التوصيل
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.location_on, color: A2Z.royalBlue, size: 20),
                            SizedBox(width: 8),
                            Text(
                              'عنوان التوصيل',
                              style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: A2Z.navyDark),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _addressCtrl,
                          decoration: InputDecoration(
                            labelText: 'العنوان التفصيلي',
                            hintText: 'المدينة — الحي — الشارع — أقرب معلم...',
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          ),
                        ),
                        const SizedBox(height: 10),
                        InkWell(
                          onTap: _openMapPicker,
                          borderRadius: BorderRadius.circular(14),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF0FDF4),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: const Color(0xFFBBF7D0)),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  children: [
                                    const Icon(Icons.pin_drop, color: Color(0xFF16A34A), size: 20),
                                    const SizedBox(width: 8),
                                    Text(
                                      _deliveryLat != null ? 'موقعك محدد بدقة على الخريطة' : 'حدد موقعك على الخريطة',
                                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF166534)),
                                    ),
                                  ],
                                ),
                                Text(
                                  _deliveryLat != null
                                      ? '${_deliveryLat!.toStringAsFixed(4)}, ${_deliveryLng!.toStringAsFixed(4)}'
                                      : 'خريطة ←',
                                  style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context)),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // طريقة الدفع
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.payment, color: A2Z.royalBlue, size: 20),
                            SizedBox(width: 8),
                            Text('طريقة الدفع', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: A2Z.navyDark)),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            _buildPayMethodOption('DIGITAL', 'من رصيدي', 'خصم فوري', Icons.account_balance_wallet),
                            const SizedBox(width: 8),
                            _buildPayMethodOption('CASH', 'نقدي', 'عند الاستلام', Icons.money),
                            const SizedBox(width: 8),
                            _buildPayMethodOption('OTHER', 'شخص آخر', 'يدفع عني', Icons.people_alt_outlined),
                          ],
                        ),
                        if (_payMethod == 'OTHER') ...[
                          const SizedBox(height: 12),
                          TextField(
                            controller: _payerNameCtrl,
                            decoration: InputDecoration(
                              labelText: 'اسم الشخص الذي سيدفع عنك',
                              hintText: 'مثال: محمد صالح',
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            ),
                          ),
                        ],
                        if (_payMethod == 'CASH') ...[
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFEF3C7),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0xFFFDE68A)),
                            ),
                            child: const Row(
                              children: [
                                Icon(Icons.info_outline, color: Color(0xFFB45309), size: 18),
                                SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'الدفع نقداً للكابتن أو التاجر عند استلام الطلب',
                                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF92400E)),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        if (_payMethod == 'DIGITAL') ...[
                          const SizedBox(height: 16),
                          const Text(
                            'ادفع من أي جيب تريده — التحويل تلقائي بسعر الصرف الحالي:',
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: A2Z.ink2),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: _cashPockets.map((p) {
                              final active = _selectedPocket?.id == p.id;
                              final isFx = p.currency != 'YER';
                              return GestureDetector(
                                onTap: () => setState(() {
                                  _selectedPocket = p;
                                  _previewData = null;
                                }),
                                child: Container(
                                  width: (MediaQuery.of(context).size.width - 72) / 2,
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: active ? const Color(0xFFEFF6FF) : Colors.white,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: active ? A2Z.royalBlue : const Color(0xFFE2E8F0),
                                      width: active ? 1.5 : 1.0,
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Text(
                                            'جيب ${p.pocketNumber.replaceFirst('POCKET_', '')}',
                                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: A2Z.ink2),
                                          ),
                                          if (isFx)
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFFDBEAFE),
                                                borderRadius: BorderRadius.circular(6),
                                              ),
                                              child: const Text('تحويل آلي', style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.w900, color: A2Z.royalBlue)),
                                            ),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        '${Money.fmt(p.balance)} ${p.currency}',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w900,
                                          fontSize: 12.5,
                                          color: active ? A2Z.royalBlue : A2Z.inkOf(context),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                          if (_selectedPocket != null && _selectedPocket!.currency != 'YER') ...[
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: const Color(0xFFEFF6FF),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: const Color(0xFFBFDBFE)),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.currency_exchange, color: A2Z.royalBlue, size: 18),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'سيُخصم من جيب ${_selectedPocket!.currency} ما يعادل ${_totalYer ~/ 100} ر.ي بسعر الصرف المعتمد دون أي عمولة إضافية',
                                      style: const TextStyle(fontSize: 11, color: A2Z.royalBlue, fontWeight: FontWeight.w700),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // كود القسيمة
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.confirmation_number_outlined, color: A2Z.ink3Of(context), size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: _couponCtrl,
                            decoration: InputDecoration(
                              hintText: 'رمز القسيمة أو كود الخصم (اختياري)',
                              hintStyle: TextStyle(fontSize: 12, color: A2Z.ink3Of(context)),
                              border: InputBorder.none,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            _previewData = null;
                            _runReview();
                          },
                          child: const Text('تطبيق', style: TextStyle(fontWeight: FontWeight.w900)),
                        ),
                      ],
                    ),
                  ),

                  if (_error != null) ...[
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF2F2),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFFECACA)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.error_outline, color: Color(0xFFDC2626), size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(_error!, style: const TextStyle(fontSize: 12, color: Color(0xFFB91C1C), fontWeight: FontWeight.w700)),
                          ),
                        ],
                      ),
                    ),
                  ],

                  // ملخص القيد المزدوج للمراجعة
                  if (_previewData != null) ...[
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: const Color(0xFFCBD5E1)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(Icons.balance, color: A2Z.navyDark, size: 18),
                              SizedBox(width: 8),
                              Text('ملخص العملية المحاسبية', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: A2Z.navyDark)),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('إجمالي الطلب:', style: TextStyle(fontSize: 12, color: A2Z.ink2)),
                              Text('${Money.fmt(_previewData!['totalYer'] ?? _totalYer)} ر.ي', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12)),
                            ],
                          ),
                          if (_previewData!['discount'] != null && (_previewData!['discount'] as int) > 0)
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text('الخصم المطبق:', style: TextStyle(fontSize: 12, color: Color(0xFF16A34A))),
                                Text('-${Money.fmt(_previewData!['discount'])} ر.ي', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12, color: Color(0xFF16A34A))),
                              ],
                            ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('أجرة التوصيل للكابتن:', style: TextStyle(fontSize: 12, color: A2Z.ink2)),
                              Text('${Money.fmt(_previewData!['deliveryFee'] ?? _deliveryFeeYer)} ر.ي', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12)),
                            ],
                          ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Flexible(
                                child: Text(
                                  'رسوم المنصة المتدرجة (على التاجر حصراً):',
                                  style: TextStyle(fontSize: 12, color: A2Z.ink2),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Text('${Money.fmt(_previewData!['commission'] ?? 0)} ر.ي', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12, color: Color(0xFF0D47A1))),
                            ],
                          ),
                          if (_previewData!['pocketCurrency'] != null && _previewData!['pocketCurrency'] != 'YER') ...[
                            const Divider(height: 16),
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: const Color(0xFFEFF6FF),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: const Color(0xFF93C5FD)),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      const Flexible(
                                        child: Text(
                                          'سعر الصرف المعتمد للمقاصة:',
                                          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF1E40AF)),
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      Text('1 ${_previewData!['pocketCurrency']} = ${(_previewData!['exchangeRate'] as num?)?.toStringAsFixed(2) ?? '—'} ر.ي', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, color: Color(0xFF1E40AF))),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Flexible(
                                        child: Text(
                                          'المبلغ المعادل المخصوم من جيب ${_previewData!['pocketCurrency']}:',
                                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF1E40AF)),
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      Text('${Money.fmt(_previewData!['debitAmount'])} ${_previewData!['pocketCurrency']}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: Color(0xFF1E40AF))),
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text('الرصيد بعد الخصم: ${Money.fmt(_previewData!['balanceAfter'])} ${_previewData!['pocketCurrency']}', style: TextStyle(fontSize: 11, color: Colors.blue.shade900)),
                                ],
                              ),
                            ),
                          ],
                          const Divider(height: 16),
                          Text(
                            'المعادلة الذهبية: أمانة العملاء (مدين) = أمانة التاجر + أمانة الكابتن + إيراد المنصة',
                            style: TextStyle(fontSize: 10.5, color: A2Z.ink3Of(context), fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: 24),
                  // أزرار المراجعة والتأكيد
                  if (_previewData == null)
                    ElevatedButton(
                      onPressed: _reviewing ? null : _runReview,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: A2Z.royalBlue,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        elevation: 4,
                      ),
                      child: _reviewing
                          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Text('مراجعة الطلب والمحاسبة →', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                    )
                  else
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => setState(() => _previewData = null),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: A2Z.ink2,
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                            ),
                            child: const Text('رجوع وتعديل', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 2,
                          child: ElevatedButton(
                            onPressed: _submitting ? null : _submitOrder,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF16A34A),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                              elevation: 4,
                            ),
                            child: _submitting
                                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                : const Text('تأكيد الطلب والدفع ✓', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
    );
  }

  Widget _buildFulfillmentOption({
    required String id,
    required String title,
    required String sub,
    required IconData icon,
  }) {
    final active = _fulfillmentType == id;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() {
          _fulfillmentType = id;
          _previewData = null;
        }),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
          decoration: BoxDecoration(
            color: active ? const Color(0xFFEFF6FF) : const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: active ? A2Z.royalBlue : const Color(0xFFE2E8F0),
              width: active ? 1.5 : 1.0,
            ),
          ),
          child: Column(
            children: [
              Icon(icon, color: active ? A2Z.royalBlue : A2Z.ink3Of(context), size: 22),
              const SizedBox(height: 4),
              Text(
                title,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: active ? FontWeight.w900 : FontWeight.w700,
                  color: active ? A2Z.navyDark : A2Z.inkOf(context),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                sub,
                style: TextStyle(fontSize: 9.5, color: active ? A2Z.royalBlue : A2Z.ink3Of(context)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPayMethodOption(String id, String title, String sub, IconData icon) {
    final active = _payMethod == id;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() {
          _payMethod = id;
          _previewData = null;
        }),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
          decoration: BoxDecoration(
            color: active ? const Color(0xFFEFF6FF) : const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: active ? A2Z.royalBlue : const Color(0xFFE2E8F0),
              width: active ? 1.5 : 1.0,
            ),
          ),
          child: Column(
            children: [
              Icon(icon, color: active ? A2Z.royalBlue : A2Z.ink3Of(context), size: 22),
              const SizedBox(height: 6),
              Text(
                title,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: active ? FontWeight.w900 : FontWeight.w700,
                  color: active ? A2Z.navyDark : A2Z.inkOf(context),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                sub,
                style: TextStyle(fontSize: 9.5, color: active ? A2Z.royalBlue : A2Z.ink3Of(context)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSuccessScreen() {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text('إيصال الطلب', style: TextStyle(fontWeight: FontWeight.w900)),
        backgroundColor: A2Z.navyDark,
        foregroundColor: Colors.white,
        automaticallyImplyLeading: false,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: const Color(0xFFF0FDF4),
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFFBBF7D0), width: 3),
              ),
              child: const Icon(Icons.check_rounded, color: Color(0xFF16A34A), size: 54),
            ),
            const SizedBox(height: 16),
            const Text('تم إتمام الطلب بنجاح!', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: A2Z.navyDark)),
            const SizedBox(height: 4),
            Text('تم تسجيل القيد المزدوج وحجز أمانة الطلب بنجاح', style: TextStyle(fontSize: 13, color: A2Z.ink3Of(context))),
            const SizedBox(height: 24),

            // بطاقة تفاصيل الإيصال
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('رقم الطلب:', style: TextStyle(fontSize: 13, color: A2Z.ink3Of(context))),
                      Text(_completedOrder!.code, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: A2Z.royalBlue)),
                    ],
                  ),
                  const Divider(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('رمز تسليم الكابتن (PIN):', style: TextStyle(fontSize: 13, color: A2Z.ink3Of(context))),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEFF6FF),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFF93C5FD)),
                        ),
                        child: Text(
                          _completedOrder!.deliveryPin,
                          style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16, letterSpacing: 4, color: Color(0xFF0D47A1)),
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('الإجمالي المدفوع:', style: TextStyle(fontSize: 13, color: A2Z.ink3Of(context))),
                      Text('${Money.fmt(_completedOrder!.total + _completedOrder!.deliveryFee)} ر.ي', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: A2Z.navyDark)),
                    ],
                  ),
                  const Divider(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('طريقة الدفع:', style: TextStyle(fontSize: 13, color: A2Z.ink3Of(context))),
                      Text(
                        _completedOrder!.paymentMethod == 'WALLET' ? 'رقمي من المحفظة (أمانة)' : 'نقدي عند الاستلام',
                        style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: A2Z.inkOf(context)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 28),

            // أزرار الانتقال
            ElevatedButton.icon(
              onPressed: () {
                Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(
                    builder: (_) => CustomerOrderTrackingView(orderId: _completedOrder!.id),
                  ),
                );
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: A2Z.royalBlue,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 24),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                minimumSize: const Size.fromHeight(50),
              ),
              icon: const Icon(Icons.two_wheeler, size: 22),
              label: const Text('تتبع مسار الطلب والكابتن مباشرة →', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () => Navigator.pop(context),
              style: OutlinedButton.styleFrom(
                foregroundColor: A2Z.navyDark,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                minimumSize: const Size.fromHeight(48),
              ),
              child: const Text('متابعة التسوق', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
            ),
          ],
        ),
      ),
    );
  }
}
