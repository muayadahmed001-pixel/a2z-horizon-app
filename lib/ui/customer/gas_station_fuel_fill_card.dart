// ============================================================
// A2Z HORIZON — بطاقة وحاسبة تعبئة الوقود الذكية لمحطات البترول
// تلبي توجيه العميل زياد في تعديلات 10 (Message 4):
// "المستخدم يدخل كم المبلغ والنظام يحسب له عدد اللترات، ويقتصر عمل موظف المحطة على الموافقة فقط مع اختصارات سريعة"
// ============================================================

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/widgets.dart';
import 'customer_order_tracking_view.dart';

class GasStationFuelFillCard extends StatefulWidget {
  final Store store;

  const GasStationFuelFillCard({super.key, required this.store});

  @override
  State<GasStationFuelFillCard> createState() => _GasStationFuelFillCardState();
}

class _GasStationFuelFillCardState extends State<GasStationFuelFillCard> {
  // نوع الوقود: 'PETROL' (بنزين) أو 'DIESEL' (ديزل)
  String _fuelType = 'PETROL';
  final int _petrolPricePerLiter = 600; // 600 ر.ي للتر
  final int _dieselPricePerLiter = 500; // 500 ر.ي للتر

  int _selectedAmount = 10000; // القيمة المبدئية 10,000 ر.ي
  final TextEditingController _amountCtrl = TextEditingController(text: '10000');
  final TextEditingController _vehiclePlateCtrl = TextEditingController();
  String _payMethod = 'WALLET'; // WALLET / CASH
  bool _submitting = false;

  @override
  void dispose() {
    _amountCtrl.dispose();
    _vehiclePlateCtrl.dispose();
    super.dispose();
  }

  int get _currentPricePerLiter => _fuelType == 'PETROL' ? _petrolPricePerLiter : _dieselPricePerLiter;

  double get _calculatedLiters {
    if (_currentPricePerLiter <= 0) return 0.0;
    return _selectedAmount / _currentPricePerLiter;
  }

  void _setPresetAmount(int amt) {
    setState(() {
      _selectedAmount = amt;
      _amountCtrl.text = amt.toString();
    });
  }

  Future<void> _submitFuelOrder() async {
    final app = context.read<AppState>();
    final me = app.me;
    if (me == null) {
      A2ZToast.error(context, 'يرجى تسجيل الدخول أولاً لإتمام طلب تعبئة الوقود');
      return;
    }

    if (_selectedAmount < 1000) {
      A2ZToast.error(context, 'الحد الأدنى لطلب التعبئة هو 1,000 ر.ي');
      return;
    }

    setState(() => _submitting = true);

    try {
      final fuelLabel = _fuelType == 'PETROL' ? 'بنزين سوبر ممتاز 95' : 'ديزل عالي الكفاءة';
      final plate = _vehiclePlateCtrl.text.trim();
      final fuelNote = 'تعبئة $fuelLabel — ${_calculatedLiters.toStringAsFixed(2)} لتر بمبلغ ${Money.fmt(_selectedAmount * 100)} ر.ي'
          '${plate.isNotEmpty ? " • مركبة: $plate" : ""}';

      // 1. جلب أول منتج بنزين/ديزل من المتجر أو إنشاء بند الطلب
      final prods = await app.repo.products(widget.store.id);
      final fuelProd = prods.where((p) =>
          _fuelType == 'PETROL'
              ? (p.name.contains('بنزين') || p.name.contains('وقود'))
              : (p.name.contains('ديزل') || p.name.contains('وقود'))).firstOrNull ?? (prods.isNotEmpty ? prods.first : null);

      if (fuelProd != null) {
        // تفريغ السلة القديمة وإضافة وقود التعبئة
        await app.orders.addToCart(me.id, fuelProd.id, 1);
      }

      // 2. إتمام الشراء والدفع
      final checkoutRes = await app.orders.checkout(
        userId: me.id,
        address: 'تعبئة مباشرة بمضخة ${widget.store.name} — ${widget.store.city}',
        paymentMethod: _payMethod,
        note: fuelNote,
      );

      if (!mounted) return;
      setState(() => _submitting = false);

      if (!checkoutRes.ok) {
        A2ZToast.error(context, checkoutRes.message);
        return;
      }

      Order? completedOrder;
      final dynamic d = checkoutRes.data;
      if (d is Map && d['order'] is Order) {
        completedOrder = d['order'] as Order;
      } else if (d is Map && d['orderId'] != null) {
        completedOrder = await app.repo.order(d['orderId'] as int);
      }

      if (completedOrder != null) {
        _showFuelVoucherDialog(completedOrder, fuelLabel);
      } else {
        A2ZToast.success(context, 'تم إرسال طلب التعبئة للمحطة بنجاح ✓');
      }
      app.bump();
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      A2ZToast.error(context, e.toString());
    }
  }

  void _showFuelVoucherDialog(Order order, String fuelLabel) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF0A0F1E),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: const BorderSide(color: Color(0xFF1E3A8A), width: 1.5),
        ),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFF10B981).withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.local_gas_station_rounded, color: Color(0xFF10B981), size: 24),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'سند تعبئة الوقود الفوري',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFF1E293B),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFF334155)),
              ),
              child: Column(
                children: [
                  const Text('رمز اعتماد المضخة لعامل المحطة (PIN)',
                      style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0F172A),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFF38BDF8), width: 1.5),
                    ),
                    child: Text(
                      order.deliveryPin,
                      style: const TextStyle(
                        color: Color(0xFF38BDF8),
                        fontWeight: FontWeight.w900,
                        fontSize: 26,
                        letterSpacing: 6,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'رقم السند: ${order.code}',
                    style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('نوع الوقود:', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12)),
                Text(fuelLabel, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12)),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('كمية الوقود المحسوبة:', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12)),
                Text('${_calculatedLiters.toStringAsFixed(2)} لتر',
                    style: const TextStyle(color: Color(0xFF34D399), fontWeight: FontWeight.w900, fontSize: 13)),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('المبلغ الإجمالي:', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12)),
                Text('${Money.fmt(_selectedAmount * 100)} ر.ي',
                    // v16.39 (بلاغ العميل): ذهب الهوية بدل الكهرماني الدخيل — مبلغ مالي على بطاقة فاتحة
                    style: const TextStyle(color: A2Z.goldDark, fontWeight: FontWeight.w900, fontSize: 14)),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFF1E3A8A).withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Row(
                children: [
                  Icon(Icons.info_outline, color: Color(0xFF60A5FA), size: 16),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'أظهر هذا الرمز لعامل المضخة للبدء بالصب ومصادقة التعبئة بنقرة واحدة.',
                      style: TextStyle(color: Color(0xFF93C5FD), fontSize: 10.5),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إغلاق', style: TextStyle(color: Colors.white70)),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => CustomerOrderTrackingView(orderId: order.id)),
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF2563EB),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: const Text('تتبع السند مباشرة', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0F172A), Color(0xFF1E293B)],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFF38BDF8).withValues(alpha: 0.4), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0284C7).withValues(alpha: 0.15),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // رأس الحاسبة
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0xFF0284C7), Color(0xFF0369A1)]),
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: [
                    BoxShadow(color: const Color(0xFF0284C7).withValues(alpha: 0.3), blurRadius: 8, offset: const Offset(0, 3)),
                  ],
                ),
                child: const Icon(Icons.local_gas_station_rounded, color: Colors.white, size: 24),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Text(
                          'حاسبة تعبئة الوقود الذكية',
                          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 15),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0369A1),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text('محطة وقود',
                              style: TextStyle(color: Color(0xFFBAE6FD), fontSize: 9.5, fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                    const Text(
                      'أدخل المبلغ ليحسب النظام عدد اللترات تلقائياً وتعتمدها المضخة فوراً',
                      style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // خيار نوع الوقود (بنزين أو ديزل)
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: () => setState(() => _fuelType = 'PETROL'),
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
                    decoration: BoxDecoration(
                      color: _fuelType == 'PETROL' ? const Color(0xFF0369A1) : const Color(0xFF0F172A),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: _fuelType == 'PETROL' ? const Color(0xFF38BDF8) : const Color(0xFF334155),
                        width: _fuelType == 'PETROL' ? 1.8 : 1,
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.local_gas_station_rounded, size: 16, color: A2Z.primaryOf(context)),
                        const SizedBox(width: 6),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('بنزين سوبر 95',
                                style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 12)),
                            Text('$_petrolPricePerLiter ر.ي / لتر',
                                style: const TextStyle(color: Color(0xFFBAE6FD), fontSize: 10)),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: InkWell(
                  onTap: () => setState(() => _fuelType = 'DIESEL'),
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
                    decoration: BoxDecoration(
                      color: _fuelType == 'DIESEL' ? const Color(0xFF0369A1) : const Color(0xFF0F172A),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: _fuelType == 'DIESEL' ? const Color(0xFF38BDF8) : const Color(0xFF334155),
                        width: _fuelType == 'DIESEL' ? 1.8 : 1,
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.oil_barrel_rounded, size: 16, color: A2Z.primaryOf(context)),
                        const SizedBox(width: 6),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('ديزل عالي الكفاءة',
                                style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 12)),
                            Text('$_dieselPricePerLiter ر.ي / لتر',
                                style: const TextStyle(color: Color(0xFFBAE6FD), fontSize: 10)),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // شريط أزرار الاختصارات السريعة (3,000 / 5,000 / 10,000 / 20,000 / 50,000 / فل تانكي)
          const Text('اختصارات المبالغ السريعة:',
              style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildPresetChip(3000, '3,000 ر.ي 🏍️ (دباب)'),
                _buildPresetChip(5000, '5,000 ر.ي 🚗 (صغيرة)'),
                _buildPresetChip(10000, '10,000 ر.ي 🚙 (صالون)'),
                _buildPresetChip(20000, '20,000 ر.ي 🛻 (شاص)'),
                _buildPresetChip(50000, '50,000 ر.ي 🚛 (شاحنة)'),
                _buildPresetChip(35000, 'فلّ التانكي ⛽'),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // حقل إدخال المبلغ يدوياً
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFF0F172A),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFF334155)),
            ),
            child: TextField(
              controller: _amountCtrl,
              keyboardType: TextInputType.number,
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16),
              onChanged: (val) {
                final amt = int.tryParse(val) ?? 0;
                setState(() => _selectedAmount = amt);
              },
              decoration: const InputDecoration(
                labelText: 'أو اكتب المبلغ المراد تعبئته بالريال اليمني',
                labelStyle: TextStyle(color: Color(0xFF94A3B8), fontSize: 11.5),
                border: InputBorder.none,
                suffixText: 'ر.ي',
                suffixStyle: TextStyle(color: Color(0xFF38BDF8), fontWeight: FontWeight.bold),
              ),
            ),
          ),
          const SizedBox(height: 14),

          // صندوق العرض المحسوب: كمية اللترات المحسوبة في الوقت الحقيقي
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF0284C7).withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFF0284C7).withValues(alpha: 0.4)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('كمية الوقود المحسوبة بدقة:',
                        style: TextStyle(color: Color(0xFFBAE6FD), fontSize: 11, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 4),
                    Text(
                      '${_calculatedLiters.toStringAsFixed(2)} لتر',
                      style: const TextStyle(
                        color: Color(0xFF38BDF8),
                        fontWeight: FontWeight.w900,
                        fontSize: 24,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0F172A),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF38BDF8).withValues(alpha: 0.5)),
                  ),
                  child: Column(
                    children: [
                      const Text('سعر اللتر المعتمد',
                          style: TextStyle(color: Color(0xFF94A3B8), fontSize: 9.5)),
                      Text(
                        '$_currentPricePerLiter ر.ي',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // خيار طريقة الدفع: من المحفظة أو نقداً
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: () => setState(() => _payMethod = 'WALLET'),
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      color: _payMethod == 'WALLET' ? const Color(0xFF1E3A8A) : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: _payMethod == 'WALLET' ? const Color(0xFF38BDF8) : const Color(0xFF334155),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.account_balance_wallet_rounded,
                            size: 14, color: _payMethod == 'WALLET' ? const Color(0xFF38BDF8) : Colors.grey),
                        const SizedBox(width: 4),
                        Text('خصم من المحفظة (أمانة)',
                            style: TextStyle(
                              color: _payMethod == 'WALLET' ? Colors.white : Colors.grey,
                              fontSize: 10.5,
                              fontWeight: FontWeight.bold,
                            )),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: InkWell(
                  onTap: () => setState(() => _payMethod = 'CASH'),
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      color: _payMethod == 'CASH' ? const Color(0xFF1E3A8A) : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: _payMethod == 'CASH' ? const Color(0xFF38BDF8) : const Color(0xFF334155),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.money_rounded,
                            size: 14, color: _payMethod == 'CASH' ? const Color(0xFF38BDF8) : Colors.grey),
                        const SizedBox(width: 4),
                        Text('نقداً لموظف المحطة',
                            style: TextStyle(
                              color: _payMethod == 'CASH' ? Colors.white : Colors.grey,
                              fontSize: 10.5,
                              fontWeight: FontWeight.bold,
                            )),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // زر إرسال طلب التعبئة للمحطة
          ElevatedButton.icon(
            onPressed: _submitting ? null : _submitFuelOrder,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0284C7),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              elevation: 4,
            ),
            icon: _submitting
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                : const Icon(Icons.flash_on_rounded, size: 20),
            label: Text(
              _submitting ? 'جارٍ اعتماد سند التعبئة…' : 'طلب تعبئة الوقود الفوري (${_calculatedLiters.toStringAsFixed(1)} لتر) ⚡',
              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPresetChip(int amt, String label) {
    final active = _selectedAmount == amt;
    return Padding(
      padding: const EdgeInsets.only(left: 6),
      child: InkWell(
        onTap: () => _setPresetAmount(amt),
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: active ? const Color(0xFF0284C7) : const Color(0xFF1E293B),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: active ? const Color(0xFF38BDF8) : const Color(0xFF334155),
              width: active ? 1.5 : 1,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: active ? Colors.white : const Color(0xFFCBD5E1),
              fontSize: 11,
              fontWeight: active ? FontWeight.w900 : FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}
