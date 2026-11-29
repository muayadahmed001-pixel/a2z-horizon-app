// ============================================================
// A2Z HORIZON — بوابة الكاشير (نقطة البيع): بيع رقمي بتفويض العميل +
// بيع نقدي + إيداع المبيعات في بنك الأمانة
// ============================================================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/media_helpers.dart';
import '../common/widgets.dart';
import '../common/sheets.dart';
import '../common/premium.dart';
import '../merchant/merchant_shift_handover_view.dart';
import '../notifications_screen.dart';
import 'pos_catalog_view.dart';

class PosPortal extends StatefulWidget {
  const PosPortal({super.key});

  @override
  State<PosPortal> createState() => _PosPortalState();
}

class _PosPortalState extends State<PosPortal> {
  int tab = 0;

  @override
  Widget build(BuildContext context) {
    final tabs = [const _PosSell(), const _PosSales(), const _PosInquiries(), const _PosDeposit(), const _PosMore()];
    return Scaffold(
      body: SafeArea(child: IndexedStack(index: tab, children: tabs)),
      // v15.4: شريط التنقل الفاخر الموحد — متسق مع كل البوابات
      bottomNavigationBar: PremiumNavBar(
        currentIndex: tab,
        onTap: (i) => setState(() => tab = i),
        destinations: const [
          PremiumNavDestination(icon: Icons.point_of_sale_outlined, activeIcon: Icons.point_of_sale_rounded, label: 'نقطة البيع'),
          PremiumNavDestination(icon: Icons.receipt_outlined, activeIcon: Icons.receipt_rounded, label: 'المبيعات'),
          PremiumNavDestination(icon: Icons.chat_bubble_outline_rounded, activeIcon: Icons.chat_bubble_rounded, label: 'الاستفسارات'),
          PremiumNavDestination(icon: Icons.savings_outlined, activeIcon: Icons.savings_rounded, label: 'الإيداع البنكي'),
          PremiumNavDestination(icon: Icons.more_horiz, activeIcon: Icons.more_rounded, label: 'المزيد'),
        ],
      ),
    );
  }
}

// ==================== البيع ====================
class _PosSell extends StatefulWidget {
  const _PosSell();

  @override
  State<_PosSell> createState() => _PosSellState();
}

class _PosSellState extends State<_PosSell> {
  String _topMode = 'DIRECT_POS'; // DIRECT_POS (بيع فوري) / SYSTEM_ORDERS (طلبات عبر النظام)
  final Map<int, Set<int>> _matchedItemIds = {};
  String mode = 'DIGITAL'; // DIGITAL / CASH / SPLIT
  final phone = TextEditingController();
  final authCode = TextEditingController();
  final amount = TextEditingController();
  final splitCash = TextEditingController();
  final splitWallet = TextEditingController();
  final couponCtrl = TextEditingController();
  final barcodeCtrl = TextEditingController();
  final tableNumCtrl = TextEditingController(text: '4');
  String orderType = 'DINE_IN'; // DINE_IN, TAKEAWAY
  int couponDiscount = 0;
  int cartTotal = 0;
  final List<PosCartLine> _posCart = [];

  void _addToCart(Product p) {
    setState(() {
      final existing = _posCart.where((line) => line.product.id == p.id).firstOrNull;
      if (existing != null) {
        if (existing.qty < p.stock) existing.qty++;
      } else {
        _posCart.add(PosCartLine(product: p));
      }
      _syncAmount();
    });
  }

  void _incCart(int productId) {
    setState(() {
      final line = _posCart.where((l) => l.product.id == productId).firstOrNull;
      if (line != null && line.qty < line.product.stock) {
        line.qty++;
        _syncAmount();
      }
    });
  }

  void _decCart(int productId) {
    setState(() {
      final line = _posCart.where((l) => l.product.id == productId).firstOrNull;
      if (line != null) {
        if (line.qty > 1) {
          line.qty--;
        } else {
          _posCart.remove(line);
        }
        _syncAmount();
      }
    });
  }

  void _removeCart(int productId) {
    setState(() {
      _posCart.removeWhere((l) => l.product.id == productId);
      _syncAmount();
    });
  }

  void _clearCart() {
    setState(() {
      _posCart.clear();
      _syncAmount();
    });
  }

  void _syncAmount() {
    final total = _posCart.fold(0, (sum, i) => sum + i.total);
    amount.text = total > 0 ? Money.fmt(total) : '';
  }

  void _openBarcodeDialog(List<Product> products) {
    showDialog(
      context: context,
      builder: (_) => PosBarcodeScannerDialog(
        availableProducts: products,
        onProductScanned: (p) {
          _addToCart(p);
          toast(context, '🔊 Beep! تم مسح: ${p.name}');
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final me = app.me!;
    return Scaffold(
      appBar: A2ZAppBar(
        title: 'نقطة البيع (POS)',
        actions: [
          IconButton(
            icon: const Icon(Icons.pause_circle_outline),
            tooltip: 'الطلبات المعلقة',
            onPressed: () => _showHeldOrders(context),
          ),
        ],
      ),
      body: FutureBuilder<List<dynamic>>(
        future: Future.wait([
          app.repo.myStoresOf(me.id),
          app.repo.storeStaffProducts(me.id),
          app.orders.posCurrentShift(me.id),
          app.orders.posHeldOrders(me.id),
          app.repo.sales(cashierId: me.id),
          app.repo.orders(),
        ]),
        builder: (context, snap) {
          if (!snap.hasData) return const LoadingView();
          final stores = snap.data![0] as List<Store>;
          final products = snap.data![1] as List<Product>;
          final currentShift = snap.data![2] as PosShift?;
          final heldOrders = snap.data![3] as List<PosHeldOrder>;
          final sales = snap.data![4] as List<CashierSale>;
          final allOrders = (snap.data!.length > 5 ? snap.data![5] : <Order>[]) as List<Order>;

          if (stores.isEmpty) return const EmptyState(icon: '🏪', title: 'لا متجر مرتبط بك', sub: 'اطلب من مالك المتجر إضافتك ككاشير');
          final store = stores.first;
          final systemOrders = allOrders.where((o) => o.storeId == store.id).toList();
          final pendingCount = systemOrders.where((o) => o.status == OrderStatus.pending).length;
          final feeBps = 150; // عمولة 1.5%

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // ============ 0) وضعا العمل الرئيسيان (الجزء 7 — طلب صريح) ============
              Container(
                margin: const EdgeInsets.only(bottom: 14),
                child: Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() => _topMode = 'DIRECT_POS'),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          decoration: BoxDecoration(
                            color: _topMode == 'DIRECT_POS' ? A2Z.primary : Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: _topMode == 'DIRECT_POS' ? A2Z.primary : A2Z.lineOf(context), width: 1.5),
                            boxShadow: _topMode == 'DIRECT_POS'
                                ? [BoxShadow(color: A2Z.primary.withValues(alpha: 0.2), blurRadius: 8, offset: const Offset(0, 3))]
                                : [],
                          ),
                          child: Column(
                            children: [
                              Icon(Icons.point_of_sale, color: _topMode == 'DIRECT_POS' ? Colors.white : A2Z.inkOf(context), size: 22),
                              const SizedBox(height: 4),
                              Text(
                                'البيع الفوري / المباشر ⚡',
                                style: TextStyle(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 12,
                                  color: _topMode == 'DIRECT_POS' ? Colors.white : A2Z.inkOf(context),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() => _topMode = 'SYSTEM_ORDERS'),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          decoration: BoxDecoration(
                            color: _topMode == 'SYSTEM_ORDERS' ? A2Z.primary : Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: _topMode == 'SYSTEM_ORDERS' ? A2Z.primary : A2Z.lineOf(context), width: 1.5),
                            boxShadow: _topMode == 'SYSTEM_ORDERS'
                                ? [BoxShadow(color: A2Z.primary.withValues(alpha: 0.2), blurRadius: 8, offset: const Offset(0, 3))]
                                : [],
                          ),
                          child: Column(
                            children: [
                              Badge(
                                isLabelVisible: pendingCount > 0,
                                label: Text('$pendingCount'),
                                child: Icon(Icons.shopping_bag_outlined, color: _topMode == 'SYSTEM_ORDERS' ? Colors.white : A2Z.inkOf(context), size: 22),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'الطلبات عبر النظام 📦',
                                style: TextStyle(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 12,
                                  color: _topMode == 'SYSTEM_ORDERS' ? Colors.white : A2Z.inkOf(context),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              if (_topMode == 'SYSTEM_ORDERS') ...[
                ..._buildSystemOrdersCards(context, app, store, systemOrders, me),
              ] else ...[
              // ============ 1) شريط الوردية (Shift Bar) ============
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: currentShift != null ? A2Z.okSoftOf(context) : A2Z.warnSoftOf(context),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: currentShift != null ? A2Z.okOf(context) : A2Z.warnOf(context)),
                ),
                child: Row(
                  children: [
                    Icon(currentShift != null ? Icons.lock_open : Icons.lock_clock, color: currentShift != null ? A2Z.okOf(context) : A2Z.warnOf(context), size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(
                          currentShift != null ? 'وردية الكاشير نشطة 🟢' : 'لا توجد وردية مفتوحة 🟡',
                          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: currentShift != null ? A2Z.okOf(context) : A2Z.warnOf(context)),
                        ),
                        if (currentShift != null)
                          Text('رصيد بداية الدرج: ${Money.fmt(currentShift.openingFloat, withSymbol: true)}', style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context))),
                      ]),
                    ),
                    if (currentShift != null) ...[
                      TextButton(
                        style: TextButton.styleFrom(foregroundColor: A2Z.primary, padding: const EdgeInsets.symmetric(horizontal: 4)),
                        onPressed: () => _showInterimXReportDialog(context, currentShift, sales),
                        child: const Text('تقرير X'),
                      ),
                      TextButton(
                        style: TextButton.styleFrom(foregroundColor: A2Z.destructiveOf(context), padding: const EdgeInsets.symmetric(horizontal: 4)),
                        onPressed: () => _showCloseShiftDialog(context, app, currentShift),
                        child: const Text('إغلاق (Z)'),
                      ),
                    ] else
                      TextButton(
                        style: TextButton.styleFrom(foregroundColor: A2Z.okOf(context), padding: const EdgeInsets.symmetric(horizontal: 8)),
                        onPressed: () => _showOpenShiftDialog(context, app, store.id),
                        child: const Text('فتح وردية'),
                      ),
                    IconButton(
                      icon: const Icon(Icons.fullscreen, color: A2Z.primary, size: 20),
                      tooltip: 'كشف الوردية الموسع والتسليم',
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const MerchantShiftHandoverView()),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // ============ 2) لوحة المبيعات الرئيسية ============
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Row(
                      children: [
                        StoreMediaAvatar(category: store.category, name: store.name, size: 28, borderRadius: 8),
                        const SizedBox(width: 8),
                        Expanded(child: Text(store.name, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15))),
                        if (heldOrders.isNotEmpty)
                          Badge(
                            label: Text('${heldOrders.length}'),
                            child: IconButton(
                              icon: const Icon(Icons.pause_presentation, color: A2Z.primary),
                              tooltip: 'الطلبات المعلقة',
                              onPressed: () => _showHeldOrders(context),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(value: 'DIGITAL', icon: Icon(Icons.qr_code), label: Text('رقمي')),
                        ButtonSegment(value: 'CASH', icon: Icon(Icons.payments), label: Text('نقدي')),
                        ButtonSegment(value: 'SPLIT', icon: Icon(Icons.call_split), label: Text('مجزأ ⚡')),
                      ],
                      selected: {mode},
                      onSelectionChanged: (m) {
                        setState(() {
                          mode = m.first;
                          if (mode == 'SPLIT') {
                            final total = Money.parse(amount.text);
                            splitCash.text = Money.fmt(total ~/ 2);
                            splitWallet.text = Money.fmt(total - (total ~/ 2));
                          }
                        });
                      },
                    ),

                    if (mode == 'DIGITAL') ...[
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: A2Z.primary,
                          side: const BorderSide(color: A2Z.primary),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                        onPressed: () => _openCameraQrScanner(context, app),
                        icon: const Icon(Icons.qr_code_scanner),
                        label: const Text('مسح كود العميل بالكاميرا 📷 (فوري)', style: TextStyle(fontWeight: FontWeight.w800)),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: phone,
                        keyboardType: TextInputType.phone,
                        decoration: const InputDecoration(labelText: 'رقم هاتف العميل', prefixIcon: Icon(Icons.phone_outlined)),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: authCode,
                        keyboardType: TextInputType.number,
                        maxLength: 6,
                        decoration: const InputDecoration(labelText: 'رمز التفويض (6 خانات من المحفظة)', prefixIcon: Icon(Icons.lock_outline), counterText: ''),
                      ),
                    ] else if (mode == 'SPLIT') ...[
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: splitCash,
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              decoration: const InputDecoration(labelText: 'نقداً بالدرج (ر.ي)', prefixIcon: Icon(Icons.payments)),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: splitWallet,
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              decoration: const InputDecoration(labelText: 'من المحفظة (ر.ي)', prefixIcon: Icon(Icons.wallet)),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: phone,
                              keyboardType: TextInputType.phone,
                              decoration: const InputDecoration(labelText: 'هاتف العميل', prefixIcon: Icon(Icons.phone)),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: authCode,
                              keyboardType: TextInputType.number,
                              maxLength: 6,
                              decoration: const InputDecoration(labelText: 'رمز التفويض', prefixIcon: Icon(Icons.pin), counterText: ''),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: couponCtrl,
                              decoration: const InputDecoration(labelText: 'كوبون خصم (اختياري)', prefixIcon: Icon(Icons.confirmation_number_outlined)),
                            ),
                          ),
                          const SizedBox(width: 8),
                          FilledButton.tonal(
                            onPressed: () async {
                              final total = Money.parse(amount.text);
                              final res = await app.orders.applyCoupon(code: couponCtrl.text, cartTotal: total, storeId: store.id);
                              if (!context.mounted) return;
                              toast(context, res.message, error: !res.ok);
                              if (res.ok) {
                                setState(() {
                                  couponDiscount = (res.data['discount'] as int?) ?? 0;
                                });
                              }
                            },
                            child: const Text('تطبيق'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: orderType,
                              decoration: const InputDecoration(labelText: 'نوع الطلب'),
                              items: const [
                                DropdownMenuItem(value: 'DINE_IN', child: Text('محلي 🍽️')),
                                DropdownMenuItem(value: 'TAKEAWAY', child: Text('سفري 🛍️')),
                              ],
                              onChanged: (v) => setState(() => orderType = v ?? 'DINE_IN'),
                            ),
                          ),
                          if (orderType == 'DINE_IN') ...[
                            const SizedBox(width: 8),
                            SizedBox(
                              width: 100,
                              child: TextField(
                                controller: tableNumCtrl,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(labelText: 'طاولة #'),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ] else ...[
                      Padding(
                        padding: EdgeInsets.symmetric(vertical: 10),
                        child: Text('💵 بيع نقدي: يُسجل في الدرج فقط — ويُطابق تلقائياً بتقرير الوردية Z', style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context))),
                      ),
                    ],

                    const SizedBox(height: 10),
                    TextField(
                      controller: amount,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: 'المبلغ الإجمالي للفاتورة (ر.ي)',
                        prefixIcon: const Icon(Icons.receipt_long),
                        suffixText: couponDiscount > 0 ? 'خصم: ${Money.fmt(couponDiscount, withSymbol: true)}' : null,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: mode == 'SPLIT' ? Colors.teal : A2Z.primary,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 13),
                            ),
                            onPressed: () async {
                              final amt = Money.parse(amount.text);
                              if (amt <= 0) {
                                toast(context, 'أدخل مبلغاً صحيحاً', error: true);
                                return;
                              }
                              final fee = mode == 'DIGITAL' ? (amt * feeBps ~/ 10000) : 0;
                              final ok = await confirmMoney(
                                context,
                                title: mode == 'SPLIT' ? 'إتمام الدفع المجزأ' : (mode == 'DIGITAL' ? 'تنفيذ البيع الرقمي' : 'تسجيل بيع نقدي'),
                                amountLine: mode == 'SPLIT'
                                    ? 'إجمالي الفاتورة: ${Money.fmt(amt, withSymbol: true)}'
                                    : (mode == 'DIGITAL' ? 'حسم ${Money.fmt(amt, withSymbol: true)} من العميل' : 'تسجيل ${Money.fmt(amt, withSymbol: true)} نقداً بالدرج'),
                                confirmLabel: 'تنفيذ وطباعة 🖨️',
                              );
                              if (!ok || !context.mounted) return;

                              OpResult r;
                              if (mode == 'SPLIT') {
                                final cashVal = Money.parse(splitCash.text);
                                final walletVal = Money.parse(splitWallet.text);
                                final tbl = int.tryParse(tableNumCtrl.text);
                                r = await app.orders.posSplitPayment(
                                  cashierId: me.id,
                                  storeId: store.id,
                                  cashAmount: cashVal,
                                  walletAmount: walletVal,
                                  authCode: authCode.text,
                                  customerPhone: phone.text,
                                  items: products.isNotEmpty ? [{'productId': products.first.id, 'qty': 1}] : [],
                                  couponCode: couponCtrl.text.isEmpty ? null : couponCtrl.text,
                                  discountAmount: couponDiscount,
                                  orderType: orderType,
                                  tableNumber: tbl,
                                );
                              } else if (mode == 'DIGITAL') {
                                r = await app.orders.posDigitalSale(
                                  cashierId: me.id,
                                  storeId: store.id,
                                  customerPhone: phone.text,
                                  amount: amt,
                                  authCode: authCode.text,
                                  idemKey: 'pos:${me.id}:${DateTime.now().millisecondsSinceEpoch}',
                                );
                              } else {
                                r = await app.orders.posCashSale(cashierId: me.id, storeId: store.id, amount: amt);
                              }

                              if (!context.mounted) return;
                              toast(context, r.message, error: !r.ok);
                              if (r.ok) {
                                final saleCode = (r.data['saleCode'] ?? r.data['code'] ?? 'POS-${DateTime.now().millisecondsSinceEpoch % 10000}') as String;
                                _showThermalReceipt(
                                  context: context,
                                  store: store,
                                  code: saleCode,
                                  amt: amt,
                                  fee: fee,
                                  saleMode: mode,
                                  custPhone: phone.text,
                                  cashPart: mode == 'SPLIT' ? Money.parse(splitCash.text) : (mode == 'CASH' ? amt : 0),
                                  walletPart: mode == 'SPLIT' ? Money.parse(splitWallet.text) : (mode == 'DIGITAL' ? amt : 0),
                                  discount: couponDiscount,
                                  orderType: orderType,
                                  tableNumber: int.tryParse(tableNumCtrl.text),
                                );
                                phone.clear();
                                authCode.clear();
                                amount.clear();
                                splitCash.clear();
                                splitWallet.clear();
                                couponCtrl.clear();
                                couponDiscount = 0;
                                app.bump();
                              }
                            },
                            icon: const Icon(Icons.bolt),
                            label: const Text('تنفيذ وطباعة 🖨️', style: TextStyle(fontWeight: FontWeight.w900)),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 13)),
                            onPressed: () {
                              final amt = Money.parse(amount.text);
                              if (amt <= 0) {
                                toast(context, 'أدخل مبلغاً أولاً لتعليق الطلب', error: true);
                                return;
                              }
                              _parkCurrentOrder(context, app, store.id, amt);
                            },
                            icon: const Icon(Icons.pause, size: 18),
                            label: const Text('تعليق ⏸️'),
                          ),
                        ),
                      ],
                    ),
                  ]),
                ),
              ),

              const SizedBox(height: 14),

              // ============ 3) لوحة سلة الطلب الحية (Toast-POS Cart) ============
              if (_posCart.isNotEmpty) ...[
                PosCartPanel(
                  cart: _posCart,
                  onIncrement: _incCart,
                  onDecrement: _decCart,
                  onRemove: _removeCart,
                  onClear: _clearCart,
                  onCheckout: () {
                    // التمرير مباشرة لزر التحصيل والتأكيد
                    toast(context, 'تم تجهيز السلة بإجمالي ${amount.text} ر.ي — اختر طريقة الدفع بالأعلى ثم اضغط تنفيذ');
                  },
                ),
                const SizedBox(height: 14),
              ],

              // ============ 4) كتالوج الأصناف الذكي وشبكة المنتجات السريعة ============
              const SectionHead(
                icon: '🧺',
                title: 'كتالوج أصناف المتجر السريع',
                sub: 'تصنيفات فورية • بحث بالاسم أو الباركود • إضافة مباشرة للسلة',
              ),
              const SizedBox(height: 8),
              PosCatalogPanel(
                products: products,
                cartQty: {for (final line in _posCart) line.product.id: line.qty},
                onAddToCart: _addToCart,
                onOpenScanner: () => _openBarcodeDialog(products),
              ),
            ],
          ],
        );
      },
    ),
  );
}

  List<Widget> _buildSystemOrdersCards(BuildContext context, AppState app, Store store, List<Order> orders, User me) {
    if (orders.isEmpty) {
      return [
        const SizedBox(height: 50),
        const EmptyState(
          icon: '📦',
          title: 'لا توجد طلبات عبر النظام',
          sub: 'أي طلب يدفعه العميل عبر المنصة سيظهر هنا فوراً للموافقة والمطابقة والتغليف',
        ),
      ];
    }
    return [
      SectionHead(
        icon: '📦',
        title: 'الطلبات عبر النظام (${orders.length})',
        sub: 'طلبات مدفوعة مسبقاً عبر المنظومة ومحجوزة في أمانة المنصة حتى التسليم',
      ),
      ...orders.map((o) => _SystemOrderCard(
            order: o,
            me: me,
            store: store,
            matchedIds: _matchedItemIds[o.id] ?? <int>{},
            onToggleItem: (itemId) {
              setState(() {
                final set = _matchedItemIds.putIfAbsent(o.id, () => <int>{});
                if (set.contains(itemId)) {
                  set.remove(itemId);
                } else {
                  set.add(itemId);
                }
              });
            },
          )),
    ];
  }

  void _openCameraQrScanner(BuildContext context, AppState app) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Container(
        height: 480,
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            const Text('ماسح QR محفظة العميل 📷', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
            const SizedBox(height: 4),
            Text('وجّه الكاميرا نحو باركود المحفظة أو رمز التفويض للعميل', style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context))),
            const SizedBox(height: 20),
            // إطار الكاميرا التخيلي مع خط المسح
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.black,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: A2Z.primary, width: 2),
                ),
                alignment: Alignment.center,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    const Icon(Icons.qr_code_2, size: 140, color: Colors.white24),
                    Container(
                      width: 180,
                      height: 180,
                      decoration: BoxDecoration(
                        border: Border.all(color: const Color(0xFF90CAF9), width: 2),
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    const Positioned(
                      bottom: 16,
                      child: Text('جارٍ البحث عن الرمز…', style: TextStyle(color: Color(0xFF90CAF9), fontSize: 12, fontWeight: FontWeight.w700)),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Text('محاكاة مسح كود عميل تجريبي:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () async {
                      final codes = await app.repo.activeAuthCodes(3); // سارة
                      Navigator.pop(ctx);
                      phone.text = '770000003';
                      if (codes.isNotEmpty) {
                        authCode.text = codes.first['code'] as String;
                      } else {
                        final r = await app.eng.createPosAuthCode(userId: 3, amount: 200000);
                        authCode.text = (r.data['code'] ?? '888999') as String;
                      }
                      toast(context, 'تم مسح محفظة العميل: سارة العمري ✅');
                    },
                    child: const Text('مسح كود سارة'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () async {
                      final codes = await app.repo.activeAuthCodes(1); // زياد
                      Navigator.pop(ctx);
                      phone.text = '770000001';
                      if (codes.isNotEmpty) {
                        authCode.text = codes.first['code'] as String;
                      } else {
                        final r = await app.eng.createPosAuthCode(userId: 1, amount: 500000);
                        authCode.text = (r.data['code'] ?? '777666') as String;
                      }
                      toast(context, 'تم مسح محفظة العميل: زياد الشميري ✅');
                    },
                    child: const Text('مسح كود زياد'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _showThermalReceipt({
    required BuildContext context,
    required Store store,
    required String code,
    required int amt,
    required int fee,
    required String saleMode,
    required String custPhone,
    int cashPart = 0,
    int walletPart = 0,
    int discount = 0,
    String orderType = 'DINE_IN',
    int? tableNumber,
  }) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        contentPadding: const EdgeInsets.all(16),
        content: Container(
          width: 320,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 10)],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              StoreMediaAvatar(category: store.category, name: store.name, size: 48, borderRadius: 12),
              const SizedBox(height: 8),
              Text(store.name, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17, color: Colors.black)),
              const Text('فاتورة مبيعات إلكترونية معتمدة 80mm', style: TextStyle(fontSize: 11, color: Colors.black54)),
              const Divider(color: Colors.black45, thickness: 1, height: 20),
              KV('رقم الإيصال', code, bold: true),
              KV('التاريخ', Dates.fmtDate(DateTime.now().toIso8601String())),
              KV('نوع الطلب', orderType == 'DINE_IN' ? 'محلي (طاولة #${tableNumber ?? 1}) 🍽️' : 'سفري 🛍️'),
              KV('طريقة الدفع', saleMode == 'SPLIT' ? 'دفع مجزأ (كاش + محفظة)' : (saleMode == 'DIGITAL' ? 'محفظة رقمية A2Z' : 'نقداً')),
              if (custPhone.isNotEmpty) KV('العميل', custPhone),
              const Divider(color: Colors.black45, thickness: 1, height: 16),
              if (saleMode == 'SPLIT') ...[
                if (cashPart > 0) KV('مدفوع نقداً بالدرج', Money.fmt(cashPart, withSymbol: true)),
                if (walletPart > 0) KV('مخصوم من المحفظة', Money.fmt(walletPart, withSymbol: true)),
                if (discount > 0) KV('خصم كوبون الترويج', '- ${Money.fmt(discount, withSymbol: true)}'),
                const Divider(color: Colors.black26, height: 12),
              ],
              KV('المبلغ الإجمالي', Money.fmt(amt, withSymbol: true), bold: true),
              if (fee > 0) KV('عمولة المنصة', Money.fmt(fee, withSymbol: true)),
              const SizedBox(height: 12),
              // باركود التحقق
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(border: Border.all(color: Colors.black26), borderRadius: BorderRadius.circular(8)),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.qr_code, size: 36, color: Colors.black87),
                    const SizedBox(width: 8),
                    Column(crossAxisAlignment: CrossAxisAlignment.start, children: const [
                      Text('A2Z VERIFIED RECEIPT', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: Colors.black)),
                      Text('ضمان الأمانة البنكية 100%', style: TextStyle(fontSize: 9.5, color: Colors.black54)),
                    ]),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(backgroundColor: A2Z.primary, foregroundColor: Colors.white),
                      onPressed: () {
                        Navigator.pop(ctx);
                        toast(context, 'تم إرسال أمر الطباعة إلى الطابعة الحرارية 80mm 🖨️');
                      },
                      icon: const Icon(Icons.print, size: 16),
                      label: const Text('طباعة'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        toast(context, 'تمت مشاركة الفاتورة عبر واتساب 📲');
                      },
                      icon: const Icon(Icons.share, size: 16),
                      label: const Text('واتساب'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showInterimXReportDialog(BuildContext context, PosShift shift, List<CashierSale> sales) {
    final shiftSales = sales.where((s) => s.storeId == shift.storeId).toList();
    final cashSales = shiftSales.where((s) => s.saleType == 'CASH' || s.saleType == 'SPLIT').fold<int>(0, (a, s) => a + s.amount);
    final digitalSales = shiftSales.where((s) => s.saleType == 'DIGITAL' || s.saleType == 'SPLIT').fold<int>(0, (a, s) => a + s.amount);
    final totalSales = shiftSales.fold<int>(0, (a, s) => a + s.amount);
    final expectedDrawerCash = shift.openingFloat + cashSales;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تقرير X المؤقت (منتصف الوردية) 📊'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('فحص فوري لأرصدة الدرج ومبيعات الوردية دون إغلاقها', style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context))),
            const Divider(height: 18),
            KV('رصيد بداية الدرج', Money.fmt(shift.openingFloat, withSymbol: true)),
            KV('مبيعات نقدية (درج)', Money.fmt(cashSales, withSymbol: true)),
            KV('مبيعات رقمية (محفظة)', Money.fmt(digitalSales, withSymbol: true)),
            KV('إجمالي المبيعات المحققة', Money.fmt(totalSales, withSymbol: true), bold: true),
            const Divider(height: 18),
            KV('النقد المتوقع في الدرج الآن', Money.fmt(expectedDrawerCash, withSymbol: true), bold: true),
            KV('عدد فواتير البيع', '${shiftSales.length} فاتورة'),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إغلاق المعاينة'),
          ),
        ],
      ),
    );
  }

  void _parkCurrentOrder(BuildContext context, AppState app, int storeId, int amt) async {
    final labelCtrl = TextEditingController(text: 'عميل ${DateTime.now().minute}:${DateTime.now().second}');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تعليق الطلب الحالى'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('سيتم حفظ هذا الطلب في قائمة المعلقات للعودة إليه لاحقاً'),
            const SizedBox(height: 10),
            TextField(controller: labelCtrl, decoration: const InputDecoration(labelText: 'تسمية الطلب (مثال: طاولة 4 / عميل الشاورما)')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('تأكيد التعليق')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final r = await app.orders.posParkOrder(
      cashierId: app.me!.id,
      storeId: storeId,
      customerPhone: phone.text,
      label: labelCtrl.text.trim(),
      total: amt,
      itemsJson: '[]',
    );
    if (!context.mounted) return;
    toast(context, r.message, error: !r.ok);
    if (r.ok) {
      phone.clear();
      authCode.clear();
      amount.clear();
      app.bump();
    }
  }

  void _showHeldOrders(BuildContext context) {
    final app = context.read<AppState>();
    // v15.4.2: عقد الورقة الموحد — قائمة الطلبات المعلقة تُمرر ولا تُقص
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => FutureBuilder<List<PosHeldOrder>>(
        future: app.orders.posHeldOrders(app.me!.id),
        builder: (ctx, snap) {
          final list = snap.data ?? [];
          if (list.isEmpty) {
            return const Padding(
              padding: EdgeInsets.all(24),
              child: EmptyState(icon: '⏸️', title: 'لا توجد طلبات معلقة حالياً'),
            );
          }
          return A2ZSheetBody(
            scrollPaddingHorizontal: 16,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('الطلبات المعلقة (المحفوظة مؤقتاً)', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16), textAlign: TextAlign.center),
                const SizedBox(height: 12),
                ...list.map((h) => Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: const Icon(Icons.pause_circle, color: A2Z.primary),
                        title: Text(h.label, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5)),
                        subtitle: Text('المبلغ: ${Money.fmt(h.total, withSymbol: true)}'),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: Icon(Icons.play_arrow, color: A2Z.okOf(context)),
                              tooltip: 'استئناف الطلب',
                              onPressed: () async {
                                amount.text = Money.fmt(h.total);
                                if (h.customerPhone != null) phone.text = h.customerPhone!;
                                await app.orders.posDeleteHeldOrder(h.id);
                                if (!ctx.mounted) return;
                                Navigator.pop(ctx);
                                toast(context, 'تم استئناف طلب «${h.label}»');
                                app.bump();
                              },
                            ),
                            IconButton(
                              icon: Icon(Icons.delete_outline, color: A2Z.destructiveOf(context)),
                              tooltip: 'حذف',
                              onPressed: () async {
                                await app.orders.posDeleteHeldOrder(h.id);
                                if (!ctx.mounted) return;
                                Navigator.pop(ctx);
                                toast(context, 'تم حذف الطلب المعلق');
                                app.bump();
                              },
                            ),
                          ],
                        ),
                      ),
                    )),
              ],
            ),
          );
        },
      ),
    );
  }

  void _showOpenShiftDialog(BuildContext context, AppState app, int storeId) {
    final floatCtrl = TextEditingController(text: '50000');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('فتح وردية جديدة للكاشير'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('أدخل رصيد بداية الدرج (العهدة النقدية الافتتاحية)'),
            const SizedBox(height: 10),
            TextField(controller: floatCtrl, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'الرصيد الابتدائي (ر.ي)')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () async {
              final amt = Money.parse(floatCtrl.text);
              final r = await app.orders.posOpenShift(cashierId: app.me!.id, storeId: storeId, openingFloat: amt);
              if (!ctx.mounted) return;
              Navigator.pop(ctx);
              toast(context, r.message, error: !r.ok);
              app.bump();
            },
            child: const Text('بدء الوردية'),
          ),
        ],
      ),
    );
  }

  void _showCloseShiftDialog(BuildContext context, AppState app, PosShift shift) {
    final cashCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إغلاق الوردية (Z-Report) 📊'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('قم بعدّ النقد الفعلي الموجود في الدرج الآن وأدخله هنا لحساب العجز أو الفائض'),
            const SizedBox(height: 10),
            TextField(controller: cashCtrl, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'النقد الفعلي بالدرج (ر.ي)')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('تراجع')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: A2Z.destructiveOf(context)),
            onPressed: () async {
              final amt = Money.parse(cashCtrl.text);
              final r = await app.orders.posCloseShift(cashierId: app.me!.id, shiftId: shift.id, closingCash: amt);
              if (!ctx.mounted) return;
              Navigator.pop(ctx);
              toast(context, r.message, error: !r.ok);
              app.bump();
            },
            child: const Text('تأكيد الإغلاق وتوليد Z-Report'),
          ),
        ],
      ),
    );
  }
}

// ==================== بطاقة الطلب عبر النظام للكاشير ====================
class _SystemOrderCard extends StatelessWidget {
  final Order order;
  final User me;
  final Store store;
  final Set<int> matchedIds;
  final void Function(int) onToggleItem;

  const _SystemOrderCard({
    required this.order,
    required this.me,
    required this.store,
    required this.matchedIds,
    required this.onToggleItem,
  });

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: order.status == OrderStatus.pending ? A2Z.primary : A2Z.lineOf(context),
          width: order.status == OrderStatus.pending ? 1.5 : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // العنوان والحالة
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: A2Z.royalSoft,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        order.code,
                        style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: A2Z.primary),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      order.orderType == 'DINE_IN' ? 'محلي 🍽️' : (order.orderType == 'TAKEAWAY' ? 'سفري 🛍️' : 'توصيل 🛵'),
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
                StatusChip(
                  OrderStatus.labels[order.status] ?? order.status,
                  tone: orderStatusTone(order.status),
                  small: true,
                ),
              ],
            ),
            const SizedBox(height: 10),

            // شريط إثبات الدفع عبر النظام
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFF0FDF4),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFF86EFAC)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.verified, color: Color(0xFF16A34A), size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'مدفوع مسبقاً عبر النظام (${Money.fmt(order.total + order.deliveryFee, withSymbol: true)}) — المبلغ محجوز بالأمانة',
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF15803D)),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),

            // تفاصيل العنوان أو الطاولة
            if (order.address.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    Icon(Icons.location_on_outlined, size: 16, color: A2Z.ink3Of(context)),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(order.address, style: const TextStyle(fontSize: 12, color: A2Z.ink2)),
                    ),
                  ],
                ),
              ),
            if (order.note.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    Icon(Icons.notes, size: 16, color: A2Z.ink3Of(context)),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text('ملاحظة: ${order.note}', style: TextStyle(fontSize: 12, color: A2Z.inkSoftOf(context), fontStyle: FontStyle.italic)),
                    ),
                  ],
                ),
              ),

            const Divider(height: 16),

            // قائمة الأصناف مع مطابقة الكاشير
            const Text('الأصناف ومطابقة الكاشير للتغليف:', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
            const SizedBox(height: 8),
            FutureBuilder<List<OrderItem>>(
              future: app.repo.orderItems(order.id),
              builder: (ctx, itemSnap) {
                final items = itemSnap.data ?? [];
                if (items.isEmpty) {
                  return Text('جارٍ تحميل الأصناف…', style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context)));
                }
                final allMatched = items.isNotEmpty && items.every((it) => matchedIds.contains(it.id));
                return Column(
                  children: [
                    ...items.map((it) {
                      final isChecked = matchedIds.contains(it.id);
                      return InkWell(
                        onTap: () => onToggleItem(it.id),
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 6),
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: isChecked ? const Color(0xFFEFF6FF) : Colors.grey.shade50,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: isChecked ? const Color(0xFF93C5FD) : Colors.grey.shade200),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                isChecked ? Icons.check_box : Icons.check_box_outline_blank,
                                color: isChecked ? A2Z.primary : Colors.grey,
                                size: 20,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text('${it.name} ×${it.qty}', style: TextStyle(fontWeight: isChecked ? FontWeight.w800 : FontWeight.w600, fontSize: 12.5)),
                              ),
                              Text(Money.fmt(it.price * it.qty, withSymbol: true), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12, fontFamily: 'A2Z')),
                            ],
                          ),
                        ),
                      );
                    }),
                    const SizedBox(height: 10),

                    // أزرار اتخاذ القرار للكاشير
                    if (order.status == OrderStatus.pending)
                      FilledButton.icon(
                        style: FilledButton.styleFrom(backgroundColor: A2Z.primary, padding: const EdgeInsets.symmetric(vertical: 12)),
                        onPressed: () async {
                          final res = await app.orders.merchantConfirm(merchantUserId: me.id, orderId: order.id);
                          toast(context, res.message, error: !res.ok);
                          if (res.ok) app.bump();
                        },
                        icon: const Icon(Icons.check_circle_outline),
                        label: const Text('موافقة وتأكيد الطلب 🛎️', style: TextStyle(fontWeight: FontWeight.w900)),
                      )
                    else if (order.status == OrderStatus.confirmed)
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: allMatched ? const Color(0xFF16A34A) : Colors.grey.shade600,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                        onPressed: () async {
                          if (!allMatched) {
                            toast(context, 'يرجى مطابقة وتحديد جميع الأصناف أولاً للتأكد من اكتمال الطلب', error: true);
                            return;
                          }
                          final res = await app.orders.merchantSetKitchenStage(merchantUserId: me.id, orderId: order.id, stage: 'READY_FOR_PICKUP');
                          toast(context, res.message, error: !res.ok);
                          if (res.ok) app.bump();
                        },
                        icon: const Icon(Icons.inventory_2_outlined),
                        label: Text(allMatched ? 'إتمام التغليف والجاهزية للتسليم 📦' : 'مطابقة جميع الأصناف لإتمام التغليف (${matchedIds.length}/${items.length})', style: const TextStyle(fontWeight: FontWeight.w900)),
                      )
                    else if (order.stage == 'READY_FOR_PICKUP')
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(color: A2Z.okSoftOf(context), borderRadius: BorderRadius.circular(10)),
                        alignment: Alignment.center,
                        child: Text('✅ تم التغليف — الطلب جاهز بانتظار استلام الكابتن أو العميل 🛵', style: TextStyle(color: A2Z.okOf(context), fontWeight: FontWeight.w800, fontSize: 12)),
                      )
                    else if (order.status == OrderStatus.inDelivery)
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(color: A2Z.royalSoft, borderRadius: BorderRadius.circular(10)),
                        alignment: Alignment.center,
                        child: const Text('🛵 الطلب مع الكابتن الآن — متوجه للعميل', style: TextStyle(color: A2Z.primary, fontWeight: FontWeight.w800, fontSize: 12)),
                      )
                    else if (order.status == OrderStatus.delivered)
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(color: A2Z.okSoftOf(context), borderRadius: BorderRadius.circular(10)),
                        alignment: Alignment.center,
                        child: Text('🎉 تم التسليم واكتمال الضمان المالي', style: TextStyle(color: A2Z.okOf(context), fontWeight: FontWeight.w800, fontSize: 12)),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

// ==================== المبيعات ====================
class _PosSales extends StatelessWidget {
  const _PosSales();

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return Scaffold(
      appBar: A2ZAppBar(title: 'مبيعاتي'),
      body: RefreshIndicator(
        onRefresh: () async => app.bump(),
        child: FutureBuilder<List<CashierSale>>(
          future: app.repo.sales(cashierId: app.me!.id),
          builder: (context, snap) {
            final sales = snap.data ?? [];
            if (sales.isEmpty) return const EmptyState(icon: '🧾', title: 'لا مبيعات بعد');
            final digital = sales.where((s) => s.saleType == 'DIGITAL').fold<int>(0, (a, s) => a + s.amount);
            final cash = sales.where((s) => s.saleType == 'CASH').fold<int>(0, (a, s) => a + s.amount);
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Row(children: [
                  Expanded(child: StatTile(icon: '💳', label: 'رقمي اليوم', value: Money.fmt(digital, withSymbol: true))),
                  const SizedBox(width: 10),
                  Expanded(child: StatTile(icon: '💵', label: 'نقدي بالدرج', value: Money.fmt(cash, withSymbol: true), tone: A2Z.warnOf(context))),
                ]),
                const SizedBox(height: 14),
                ...sales.map((s) => TxRow(
                      icon: s.saleType == 'DIGITAL' ? '💳' : '💵',
                      title: '${s.code} • ${s.saleType == "DIGITAL" ? "بيع رقمي" : "بيع نقدي"}',
                      sub: s.fee > 0 ? 'عمولة ${Money.fmt(s.fee, withSymbol: true)}' : 'نقد في الدرج',
                      amount: s.amount,
                      trailing: Dates.ago(s.createdAt),
                    )),
              ],
            );
          },
        ),
      ),
    );
  }
}

// ==================== الإيداع البنكي ====================
class _PosDeposit extends StatelessWidget {
  const _PosDeposit();

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final amount = TextEditingController();
    return Scaffold(
      appBar: A2ZAppBar(title: 'إيداع المبيعات النقدية'),
      body: FutureBuilder<List<dynamic>>(
        future: Future.wait([app.repo.myStoresOf(app.me!.id), app.repo.sales(cashierId: app.me!.id)]),
        builder: (context, snap) {
          if (!snap.hasData) return const LoadingView();
          final stores = snap.data![0] as List<Store>;
          final sales = snap.data![1] as List<CashierSale>;
          final undeposited = sales.where((s) => s.saleType == 'CASH').fold<int>(0, (a, s) => a + s.amount);
          if (stores.isEmpty) return const EmptyState(icon: '🏪', title: 'لا متجر مرتبط بك');
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(gradient: A2Z.brandGradient, borderRadius: BorderRadius.circular(20)),
                child: Column(children: [
                  const Text('نقد بالدرج (مبيعات نقدية مسجلة)', style: TextStyle(color: Colors.white, fontSize: 12.5)),
                  const SizedBox(height: 6),
                  Text(Money.fmt(undeposited, withSymbol: true), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 28, fontFamily: 'A2Z')),
                  const SizedBox(height: 6),
                  Text('الإيداع يحوّل النقد إلى محفظة التاجر عبر بنك الأمانة (قيد مزدوج)', style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 11)),
                ]),
              ),
              const SizedBox(height: 16),
              TextField(controller: amount, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'مبلغ الإيداع (ر.ي)', prefixIcon: Icon(Icons.savings))),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: () async {
                  final amt = Money.parse(amount.text);
                  if (amt <= 0) {
                    toast(context, 'أدخل مبلغاً صحيحاً', error: true);
                    return;
                  }
                  final ok = await confirmMoney(context, title: 'إيداع في بنك الأمانة',
                      amountLine: Money.fmt(amt, withSymbol: true),
                      sub: 'قيد: مدين بنوك الأمانة / دائن أمانة العملاء (محفظة التاجر)', confirmLabel: 'إيداع');
                  if (!ok || !context.mounted) return;
                  final r = await app.orders.cashDeposit(cashierId: app.me!.id, storeId: stores.first.id, amount: amt);
                  if (!context.mounted) return;
                  toast(context, r.message, error: !r.ok);
                  if (r.ok) app.bump();
                },
                icon: const Icon(Icons.account_balance),
                label: const Text('إيداع الآن'),
              ),
            ],
          );
        },
      ),
    );
  }
}

// ==================== المزيد ====================
class _PosMore extends StatelessWidget {
  const _PosMore();

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return Scaffold(
      appBar: A2ZAppBar(title: 'حساب الكاشير'),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(child: ListTile(
            leading: Text(app.me!.avatar, style: const TextStyle(fontSize: 26)),
            title: Text(app.me!.name, style: const TextStyle(fontWeight: FontWeight.w800)),
            subtitle: Text('${app.me!.phone} • كاشير', style: const TextStyle(fontSize: 12)),
          )),
          const SizedBox(height: 12),
          ListTile(
            leading: const Icon(Icons.notifications_none),
            title: const Text('الإشعارات'),
            trailing: app.unread > 0 ? Badge(label: Text('${app.unread}')) : null,
            onTap: () async {
              await Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationsScreen()));
              app.bump();
            },
          ),
          if (app.availablePortals.length > 1) ...[
            const SizedBox(height: 12),
            const Text('تبديل البوابة 🔄', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
            const SizedBox(height: 6),
            ...app.availablePortals.where((p) => p != 'pos').map((p) {
              final titles = {
                'client': 'محفظتي الشخصية 👤',
                'merchant': 'بوابة التاجر 🏪',
                'driver': 'بوابة الكابتن 🛵',
                'admin': 'لوحة الإدارة العامة 🛡️',
              };
              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  title: Text(titles[p] ?? p, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5)),
                  trailing: const Icon(Icons.arrow_forward_ios, size: 14),
                  onTap: () => app.setPortal(p),
                ),
              );
            }),
          ],
          const Divider(),
          FilledButton.icon(
            onPressed: () async => context.read<AppState>().logout(),
            style: FilledButton.styleFrom(backgroundColor: A2Z.destructiveOf(context)),
            icon: const Icon(Icons.logout),
            label: const Text('تسجيل الخروج'),
          ),
        ],
      ),
    );
  }
}

// ==================== الاستفسارات والرد على العملاء ====================
class _PosInquiries extends StatefulWidget {
  const _PosInquiries();

  @override
  State<_PosInquiries> createState() => _PosInquiriesState();
}

class _PosInquiriesState extends State<_PosInquiries> {
  String? filterStatus; // null, 'OPEN', 'ANSWERED'

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return Scaffold(
      appBar: A2ZAppBar(title: 'استفسارات العملاء'),
      body: FutureBuilder<List<dynamic>>(
        future: Future.wait([
          app.repo.myStoresOf(app.me!.id),
        ]),
        builder: (ctx, snap) {
          if (!snap.hasData) return const LoadingView();
          final stores = snap.data![0] as List<Store>;
          if (stores.isEmpty) return const EmptyState(icon: '🏪', title: 'لا متجر مرتبط بك');
          final store = stores.first;

          return FutureBuilder<List<StoreInquiry>>(
            future: app.repo.storeInquiries(storeId: store.id, status: filterStatus),
            builder: (ctx2, snapInq) {
              final inqs = snapInq.data ?? [];
              return RefreshIndicator(
                onRefresh: () async => app.bump(),
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        gradient: A2Z.brandGradient,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Row(
                        children: [
                          const Text('💬', style: TextStyle(fontSize: 28)),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('استفسارات متجر ${store.name}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 15)),
                                const SizedBox(height: 2),
                                Text('رد على أسئلة العملاء فورياً لزيادة المبيعات ورضا الزبائن', style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 11)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          ChoiceChip(
                            label: const Text('الكل'),
                            selected: filterStatus == null,
                            onSelected: (_) => setState(() => filterStatus = null),
                          ),
                          const SizedBox(width: 8),
                          ChoiceChip(
                            label: const Text('بانتظار الرد ⏳'),
                            selected: filterStatus == 'OPEN',
                            onSelected: (_) => setState(() => filterStatus = 'OPEN'),
                          ),
                          const SizedBox(width: 8),
                          ChoiceChip(
                            label: const Text('تم الرد ✅'),
                            selected: filterStatus == 'ANSWERED',
                            onSelected: (_) => setState(() => filterStatus = 'ANSWERED'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (inqs.isEmpty)
                      const EmptyState(icon: '💬', title: 'لا توجد استفسارات حالياً', sub: 'أي سؤال من عميل في السوق سيظهر هنا للرد الفوري'),
                    ...inqs.map((q) => Card(
                          margin: const EdgeInsets.only(bottom: 12),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    CircleAvatar(
                                      radius: 16,
                                      backgroundColor: A2Z.primaryContainer,
                                      child: const Text('👤', style: TextStyle(fontSize: 16)),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(q.userName ?? 'عميل', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5)),
                                          Text(q.userPhone ?? '', style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context))),
                                        ],
                                      ),
                                    ),
                                    StatusChip(
                                      q.status == 'ANSWERED' ? 'تم الرد ✅' : (q.status == 'CLOSED' ? 'مغلق' : 'بانتظار الرد ⏳'),
                                      tone: q.status == 'ANSWERED' ? 'ok' : 'warn',
                                      small: true,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF8FAFC),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: A2Z.lineOf(context)),
                                  ),
                                  child: Text(
                                    q.message,
                                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: A2Z.inkOf(context)),
                                  ),
                                ),
                                if (q.reply != null && q.reply!.isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  Container(
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color: A2Z.okSoftOf(context),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(color: A2Z.okOf(context).withValues(alpha: 0.3)),
                                    ),
                                    child: Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        const Text('💬 ', style: TextStyle(fontSize: 13)),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text('ردك:', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 11, color: A2Z.okOf(context))),
                                              Text(q.reply!, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: Color(0xFF14532D))),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 10),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: [
                                    if (q.status != 'CLOSED')
                                      OutlinedButton(
                                        onPressed: () async {
                                          await app.orders.closeStoreInquiry(inquiryId: q.id);
                                          app.bump();
                                        },
                                        style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
                                        child: const Text('إغلاق', style: TextStyle(fontSize: 11)),
                                      ),
                                    const SizedBox(width: 8),
                                    FilledButton.icon(
                                      onPressed: () => _replyDialog(context, app, q),
                                      style: FilledButton.styleFrom(visualDensity: VisualDensity.compact),
                                      icon: const Icon(Icons.reply, size: 16),
                                      label: Text(q.reply == null ? 'رد على العميل' : 'تعديل الرد', style: const TextStyle(fontSize: 12)),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        )),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  void _replyDialog(BuildContext context, AppState app, StoreInquiry q) {
    final replyCtrl = TextEditingController(text: q.reply ?? '');
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: Container(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('الرد على استفسار ${q.userName ?? "العميل"}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
              const SizedBox(height: 6),
              Text('سؤال العميل: "${q.message}"', style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context), fontStyle: FontStyle.italic)),
              const SizedBox(height: 12),
              TextField(
                controller: replyCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'اكتب ردك الوافي هنا',
                  hintText: 'مثال: نعم متوفر حالياً وجاهز للطلب الفوري...',
                ),
              ),
              const SizedBox(height: 14),
              FilledButton(
                onPressed: () async {
                  final text = replyCtrl.text.trim();
                  if (text.isEmpty) {
                    toast(ctx, 'اكتب نص الرد', error: true);
                    return;
                  }
                  final res = await app.orders.replyStoreInquiry(
                    inquiryId: q.id,
                    cashierUserId: app.me!.id,
                    reply: text,
                  );
                  if (!ctx.mounted) return;
                  Navigator.pop(ctx);
                  toast(context, res.message, error: !res.ok);
                  if (res.ok) app.bump();
                },
                child: const Text('إرسال الرد للعميل 🚀'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
