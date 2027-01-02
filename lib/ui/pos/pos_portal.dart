// ============================================================
// A2Z HORIZON — بوابة الكاشير (نقطة البيع): بيع رقمي بتفويض العميل +
// بيع نقدي + إيداع المبيعات في بنك الأمانة
// ============================================================
import 'dart:convert';

import 'package:flutter/foundation.dart' show kDebugMode, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/constants.dart';
import '../../core/format.dart';
import '../../core/network/api_client.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import 'pos_printer.dart';
import '../common/media_helpers.dart';
import '../common/widgets.dart';
import '../common/sheets.dart';
import '../common/premium.dart';
import '../common/settings.dart';
import '../merchant/merchant_shift_handover_view.dart';
// v16.18: دردشات الزبائن — للكاشير ومن يمنحه المالك صلاحية الرد
import '../merchant/merchant_chat_inbox_view.dart';
import 'pos_catalog_view.dart';
import 'server_pos_view.dart';
import 'server_returns_view.dart';
import 'pos_invoices_view.dart';
import 'pos_inquiries_view.dart';
import 'pos_deposited_cash_view.dart';
import 'pos_stock_consume_view.dart';
import 'external_pos_view.dart';
import 'market_tracked_location_view.dart';

class PosPortal extends StatefulWidget {
  const PosPortal({super.key});

  @override
  State<PosPortal> createState() => _PosPortalState();
}

class _PosPortalState extends State<PosPortal> {
  int tab = 0;

  @override
  Widget build(BuildContext context) {
    final tabs = [const _PosSell(), const _PosSales(), const _PosInquiries(), const _PosDeposit(), _PosMore(onGoTab: (t) => setState(() => tab = t))];
    return Scaffold(
      // bottom: false — شريط التنقل السفلي يحمي الحافة بنفسه (تجنّب حشوة مزدوجة)
      body: SafeArea(bottom: false, child: IndexedStack(index: tab, children: tabs)),
      // v15.4: شريط التنقل الفاخر الموحد — متسق مع كل البوابات
      bottomNavigationBar: PremiumNavBar(
        currentIndex: tab,
        onTap: (i) => setState(() => tab = i),
        destinations: const [
          PremiumNavDestination(icon: Icons.point_of_sale_outlined, activeIcon: Icons.point_of_sale_rounded, label: 'نقطة البيع'),
          PremiumNavDestination(icon: Icons.receipt_outlined, activeIcon: Icons.receipt_rounded, label: 'المبيعات'),
          PremiumNavDestination(icon: Icons.chat_bubble_outline_rounded, activeIcon: Icons.chat_bubble_rounded, label: 'الاستفسارات'),
          PremiumNavDestination(icon: Icons.savings_outlined, activeIcon: Icons.savings_rounded, label: 'الإيداع'),
          PremiumNavDestination(icon: Icons.settings_outlined, activeIcon: Icons.settings_rounded, label: 'الإعدادات'),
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
  final tableNumCtrl = TextEditingController(); // بلا افتراضي — يُطلب من الكاشير عند الحاجة
  String orderType = 'DINE_IN'; // DINE_IN, TAKEAWAY
  int couponDiscount = 0;
  int cartTotal = 0;
  final List<PosCartLine> _posCart = [];
  bool _charging = false; // قفل الازدواج: يُعطّل زر التنفيذ طوال إتمام العملية
  String? _idemKey; // مفتاح التماثل: يُولَّد مرة واحدة لكل فاتورة ويُعاد استخدامه عند إعادة المحاولة
  String? _idemFingerprint;
  final GlobalKey _payKey = GlobalKey(); // قسم التحصيل — هدف التمرير من زر «تحصيل الطلب»

  @override
  void dispose() {
    phone.dispose();
    authCode.dispose();
    amount.dispose();
    splitCash.dispose();
    splitWallet.dispose();
    couponCtrl.dispose();
    barcodeCtrl.dispose();
    tableNumCtrl.dispose();
    super.dispose();
  }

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

  String _chargeFingerprint() =>
      '$mode|${amount.text}|${phone.text}|${authCode.text}|${splitCash.text}|${splitWallet.text}|${couponCtrl.text}|$orderType|${tableNumCtrl.text}';

  /// مفتاح تماثل ثابت لنفس محتوى الفاتورة — إعادة المحاولة بعد خطأ لا تُخصم مرتين.
  /// أي تغيير في المحتوى (مبلغ/هاتف/رمز/نوع الدفع) يولّد مفتاحاً جديداً.
  String _idemKeyFor() {
    final fp = _chargeFingerprint();
    if (_idemKey == null || _idemFingerprint != fp) {
      _idemKey = 'pos:charge:${ApiClient.generateIdempotencyKey()}';
      _idemFingerprint = fp;
    }
    return _idemKey!;
  }

  /// تسلسل سلّة الطلب الحية إلى JSON عند التعليق (كانت تُحفظ كقائمة فارغة)
  String _encodeCartItems() => jsonEncode([
        for (final line in _posCart)
          {'productId': line.product.id, 'name': line.product.name, 'price': line.product.price, 'qty': line.qty},
      ]);

  /// إعادة بناء السلّة من الطلب المعلّق — الأصناف غير المتوفرة تُتجاهل ويُستأنف بالمبلغ والهاتف
  Future<void> _restoreHeldOrder(PosHeldOrder h) async {
    final app = context.read<AppState>();
    final products = await app.repo.storeStaffProducts(app.me!.id);
    final byId = {for (final p in products) p.id: p};
    final lines = <PosCartLine>[];
    try {
      final decoded = jsonDecode(h.itemsJson);
      if (decoded is List) {
        for (final e in decoded) {
          if (e is! Map) continue;
          final pid = e['productId'];
          final qty = e['qty'];
          final p = pid is int ? byId[pid] : null;
          if (p != null) lines.add(PosCartLine(product: p, qty: qty is int && qty > 0 ? qty : 1));
        }
      }
    } catch (_) {
      // بيانات قديمة أو غير صالحة → استئناف بالمبلغ والهاتف فقط
    }
    if (!mounted) return;
    setState(() {
      _posCart
        ..clear()
        ..addAll(lines);
      if (lines.isNotEmpty) {
        _syncAmount();
      } else {
        amount.text = Money.fmt(h.total);
      }
      final ph = h.customerPhone;
      if (ph != null && ph.isNotEmpty) phone.text = ph;
    });
  }

  /// تمرير حقيقي إلى قسم التحصيل في لوحة المبيعات
  void _scrollToPayment() {
    final target = _payKey.currentContext;
    if (target != null) {
      Scrollable.ensureVisible(target, alignment: 0.05, duration: const Duration(milliseconds: 450), curve: Curves.easeInOut);
    }
  }

  /// تنفيذ البيع/التحصيل — المسار المشترك لزر «تنفيذ البيع» في لوحة المبيعات
  /// ولزر «تحصيل الطلب» من السلة (v16.46.5 — QA POS #1): تحقق من المدخلات،
  /// تأكيد مالي، تنفيذ في المحرك، إيصال حراري، ثم تفريغ السلة.
  /// [sheetContext] = سياق ورقة التحصيل إن فُتح التحصيل من السلة: يعرض التوست
  /// والتأكيد فوق الورقة، وتُغلق الورقة قبل فتح الإيصال.
  Future<void> _executeCharge(
    BuildContext context, {
    required AppState app,
    required User me,
    required Store store,
    required int feeBps,
    BuildContext? sheetContext,
  }) async {
    final feedback = sheetContext ?? context;
    final amt = Money.parse(amount.text);
    if (amt <= 0) {
      toast(feedback, 'أدخل مبلغاً صحيحاً', error: true);
      return;
    }
    if (mode == 'SPLIT' && orderType == 'DINE_IN' && tableNumCtrl.text.trim().isEmpty) {
      toast(feedback, 'أدخل رقم الطاولة أو اختر نوع طلب «سفري»', error: true);
      return;
    }
    // تحقق قبل شاشة التأكيد: أجزاء الدفع المجزأ يجب أن تساوي الفاتورة، والخصم من المحفظة يتطلب رمز تفويض
    if (mode == 'SPLIT') {
      final cashVal = Money.parse(splitCash.text);
      final walletVal = Money.parse(splitWallet.text);
      if (cashVal <= 0 || walletVal <= 0) {
        // الدفع المجزأ = جزء نقدي + جزء من المحفظة؛ الدفع النقدي وحده له وضع «نقدي»
        toast(feedback, cashVal <= 0 ? 'أدخل الجزء النقدي للدفع المجزأ' : 'أدخل المبلغ المخصوم من المحفظة — للدفع النقدي فقط اختر «نقدي»', error: true);
        return;
      }
      if (walletVal > 0 && phone.text.trim().isEmpty) {
        toast(feedback, 'أدخل رقم هاتف العميل للدفع من المحفظة', error: true);
        return;
      }
      if (walletVal > 0 && authCode.text.trim().length != 6) {
        toast(feedback, 'أدخل رمز تفويض العميل المكوّن من 6 أرقام للدفع من المحفظة', error: true);
        return;
      }
      if (cashVal + walletVal + couponDiscount != amt) {
        toast(feedback, 'مجموع النقد (${Money.fmt(cashVal)}) والمحفظة (${Money.fmt(walletVal)}) لا يساوي إجمالي الفاتورة (${Money.fmt(amt)})', error: true);
        return;
      }
    }
    if (mode == 'DIGITAL') {
      if (phone.text.trim().isEmpty) {
        toast(feedback, 'أدخل رقم هاتف العميل', error: true);
        return;
      }
      if (authCode.text.trim().length != 6) {
        toast(feedback, 'أدخل رمز تفويض العميل المكوّن من 6 أرقام', error: true);
        return;
      }
    }
    final fee = mode == 'DIGITAL' ? (amt * feeBps ~/ 10000) : 0;
    final ok = await confirmMoney(
      feedback,
      title: mode == 'SPLIT' ? 'إتمام الدفع المجزأ' : (mode == 'DIGITAL' ? 'تنفيذ البيع الرقمي' : 'تسجيل بيع نقدي'),
      amountLine: mode == 'SPLIT'
          ? 'إجمالي الفاتورة: ${Money.fmt(amt, withSymbol: true)}'
          : (mode == 'DIGITAL' ? 'حسم ${Money.fmt(amt, withSymbol: true)} من العميل' : 'تسجيل ${Money.fmt(amt, withSymbol: true)} نقداً بالدرج'),
      confirmLabel: 'تنفيذ البيع',
    );
    if (!ok) return;

    // قفل الازدواج: الزر يُعطَّل حتى تنتهي العملية (finally)
    setState(() => _charging = true);
    try {
      OpResult r;
      if (mode == 'SPLIT') {
        final cashVal = Money.parse(splitCash.text);
        final walletVal = Money.parse(splitWallet.text);
        final tbl = int.tryParse(tableNumCtrl.text.trim());
        r = await app.orders.posSplitPayment(
          cashierId: me.id,
          storeId: store.id,
          cashAmount: cashVal,
          walletAmount: walletVal,
          authCode: authCode.text,
          customerPhone: phone.text,
          // الأصناف الحقيقية من السلة (كان أول صنف ×1 دائماً) → خصم المخزون الصحيح
          items: [for (final line in _posCart) {'productId': line.product.id, 'qty': line.qty}],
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
          // مفتاح تماثل ثابت لنفس الفاتورة — إعادة المحاولة لا تُخصم مرتين
          idemKey: _idemKeyFor(),
          // خصم المخزون الفعلي من السلة (P0 — كان المبلغ فقط)
          items: [for (final line in _posCart) {'productId': line.product.id, 'qty': line.qty}],
        );
      } else {
        r = await app.orders.posCashSale(
          cashierId: me.id,
          storeId: store.id,
          amount: amt,
          // خصم المخزون الفعلي من السلة (P0 — كان المبلغ فقط)
          items: [for (final line in _posCart) {'productId': line.product.id, 'qty': line.qty}],
        );
      }

      if (!feedback.mounted) return;
      toast(feedback, r.message, error: !r.ok);
      if (r.ok) {
        _idemKey = null;
        _idemFingerprint = null;
        // رقم الفاتورة الحقيقي — من بيانات النتيجة أو مستخرج من نص الرسالة
        // (البيع النقدي/الرقمي لا يرجعان saleCode؛ كان يُعرض رقم عشوائي
        // لا يوجد في أي سجل فيتعذر التحقق من الإيصال)
        final saleCode = _saleCodeOf(r);
        // أغلق ورقة التحصيل إن كانت مفتوحة — الإيصال يفتح فوق لوحة المبيعات
        if (sheetContext != null && sheetContext.mounted) Navigator.of(sheetContext).pop();
        if (!mounted) return;
        _showThermalReceipt(
          context: context,
          store: store,
          code: saleCode,
          amt: amt,
          fee: fee,
          saleMode: mode,
          custPhone: mode == 'CASH' ? '' : phone.text,
          cashPart: mode == 'SPLIT' ? Money.parse(splitCash.text) : (mode == 'CASH' ? amt : 0),
          walletPart: mode == 'SPLIT' ? Money.parse(splitWallet.text) : (mode == 'DIGITAL' ? amt : 0),
          discount: couponDiscount,
          orderType: mode == 'CASH' ? 'DINE_IN' : orderType,
          tableNumber: mode == 'CASH' ? null : int.tryParse(tableNumCtrl.text.trim()),
        );
        setState(() {
          _posCart.clear();
          phone.clear();
          authCode.clear();
          amount.clear();
          splitCash.clear();
          splitWallet.clear();
          couponCtrl.clear();
          couponDiscount = 0;
          tableNumCtrl.clear();
          orderType = 'DINE_IN';
        });
        app.bump();
      }
    } catch (_) {
      // لا نعرض الخطأ الخام — رسالة عربية واضحة؛ إعادة المحاولة تستخدم نفس مفتاح التماثل
      if (!feedback.mounted) return;
      toast(feedback, 'تعذر إتمام العملية — حاول مرة أخرى', error: true);
    } finally {
      if (mounted) setState(() => _charging = false);
    }
  }

  /// ورقة تحصيل الطلب (v16.46.5 — QA POS #1): زر «تحصيل الطلب» في السلة كان
  /// يكتفي بتمرير وتلميح «اختر طريقة الدفع في لوحة المبيعات»؛ الآن يفتح ورقة
  /// تحصيل حقيقية — طريقة الدفع وحقولها وزر التنفيذ بنفس مسار لوحة المبيعات
  /// (_executeCharge) — الكاشير يُحصّل من مكان واحد دون البحث عن اللوحة.
  void _collectOrder(
    BuildContext context, {
    required AppState app,
    required User me,
    required Store store,
    required int feeBps,
  }) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      barrierLabel: 'إغلاق',
      backgroundColor: A2Z.surfaceOf(context),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => A2ZSheetBody(
          scrollPaddingHorizontal: 20,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('تحصيل الطلب', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 17), textAlign: TextAlign.center),
              const SizedBox(height: 4),
              Text(
                '${_posCart.fold<int>(0, (a, l) => a + l.qty)} قطعة في ${_posCart.length} أصناف • ${Money.fmt(_posCart.fold<int>(0, (a, l) => a + l.total), withSymbol: true)}',
                style: TextStyle(fontSize: 12, color: A2Z.ink3Of(ctx)),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              const Text('طريقة الدفع', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
              const SizedBox(height: 6),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'DIGITAL', icon: Icon(Icons.qr_code), label: Text('رقمي')),
                  ButtonSegment(value: 'CASH', icon: Icon(Icons.payments), label: Text('نقدي')),
                  ButtonSegment(value: 'SPLIT', icon: Icon(Icons.call_split), label: Text('مجزأ')),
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
                  setSheet(() {});
                },
              ),
              const SizedBox(height: 12),
              if (mode == 'DIGITAL') ...[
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
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: splitCash,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(labelText: 'النقد (ر.ي)', prefixIcon: Icon(Icons.payments)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: splitWallet,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(labelText: 'المحفظة (ر.ي)', prefixIcon: Icon(Icons.wallet)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: phone,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'هاتف العميل', prefixIcon: Icon(Icons.phone)),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: authCode,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  decoration: const InputDecoration(labelText: 'رمز التفويض', prefixIcon: Icon(Icons.pin), counterText: ''),
                ),
              ] else
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Text('بيع نقدي: يُسجل في درج النقد ويظهر في تقرير إغلاق الوردية', style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(ctx))),
                ),
              const SizedBox(height: 6),
              Text(
                'الإجمالي المستحق: ${Money.fmt(Money.parse(amount.text), withSymbol: true)}',
                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: mode == 'SPLIT' ? A2Z.infoOf(context) : A2Z.primary,
                  foregroundColor: mode == 'SPLIT' ? Theme.of(context).colorScheme.onPrimary : Colors.white,
                  minimumSize: const Size(0, 48),
                  padding: const EdgeInsets.symmetric(vertical: 13),
                ),
                onPressed: _charging
                    ? null
                    : () => _executeCharge(
                          context,
                          app: app,
                          me: me,
                          store: store,
                          feeBps: feeBps,
                          sheetContext: ctx,
                        ),
                icon: _charging ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.bolt),
                label: Text(_charging ? 'جارٍ التنفيذ…' : 'تنفيذ البيع', style: const TextStyle(fontWeight: FontWeight.w600)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openBarcodeDialog(List<Product> products) {
    showDialog(
      context: context,
      builder: (_) => PosBarcodeScannerDialog(
        availableProducts: products,
        onProductScanned: (p) {
          _addToCart(p);
          toast(context, 'أُضيف «${p.name}» إلى السلة');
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
        title: 'نقطة البيع',
        actions: [
          IconButton(
            icon: const Icon(Icons.pause_circle_outline),
            tooltip: 'طلبات مؤجلة (مسودات محفوظة أثناء الخدمة)',
            onPressed: () => _showHeldOrders(context),
          ),
          if (app.hasServerSession) PopupMenuButton<String>(
            tooltip: 'خيارات نقطة البيع',
            icon: const Icon(Icons.more_vert_rounded),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            onSelected: (value) {
              if (value == 'server-pos') {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const ServerPosView(cashier: true)),
                );
              }
            },
            itemBuilder: (ctx) => const [
              PopupMenuItem(
                value: 'server-pos',
                child: Row(
                  children: [
                    Icon(Icons.cloud_done_rounded, size: 20, color: Color(0xFF1976D2)),
                    SizedBox(width: 10),
                    Text('البيع الرقمي المتصل', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: A2ZMemoFuture<List<dynamic>>(
        // v16.46.5: عدّاد البيانات المتزامن — الوردية/المبيعات تتغير بأوامر المحرك
        // المحلية وbump() يزوده فوراً (serverGeneration لا يزاد إلا بعد refresh
        // الكامل — وفي الاختبار بلا خادم لا يكتمل).
        reloadToken: app.dataVersion,
        // v16.46.5 (QA POS #2): الاستعلام كان يُعاد مع كل إعادة بناء (كل ضغطة منتج
        // في الكتالوج، كل إزالة/زيادة في السلة، كل notify من AppState) فتُستبدل
        // بيانات اللوحة وتُبنى شجرتها من جديد بعد كل حوار (الإيصال) — الآن
        // يُحمّل مرة عند التركيب ويُعاد فقط عند جيل مزامنة جديد (bump/الاستطلاع)
        // مع بقاء بيانات الدورة السابقة أثناء الانتظار: اللوحات وتمريرها يبقيان.
        loader: () => Future.wait([
          app.repo.myStoresOf(me.id),
          app.repo.storeStaffProducts(me.id),
          app.orders.posCurrentShift(me.id),
          app.orders.posHeldOrders(me.id),
          app.repo.sales(cashierId: me.id),
          app.repo.orders(),
          app.repo.entries(actorId: me.id, opType: Ops.cashDeposit, limit: 500),
        ]),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting && !snap.hasData) return const LoadingView();
          if (snap.hasError) return ErrorRetryCard(label: 'تعذر تحميل بيانات نقطة البيع', onRetry: () => app.bump());
          final stores = snap.data![0] as List<Store>;
          final products = snap.data![1] as List<Product>;
          final currentShift = snap.data![2] as PosShift?;
          final heldOrders = snap.data![3] as List<PosHeldOrder>;
          final sales = snap.data![4] as List<CashierSale>;
          final allOrders = (snap.data!.length > 5 ? snap.data![5] : <Order>[]) as List<Order>;
          final cashEntries = snap.data![6] as List<JournalEntry>;
          // النقد المتوقع في الدرج = رصيد البداية + المحصَّل نقداً (نقدي + الجزء النقدي من المجزأ) − ما أُودع في بنك الأمانة
          final expectedDrawer = currentShift == null ? 0 : _expectedDrawerCash(currentShift, sales, cashEntries);

     if (stores.isEmpty) return const EmptyState(icon: '', title: 'لا متجر مرتبط بك', sub: 'اطلب من مالك المتجر إضافتك ككاشير');
          final store = stores.first;
          // إصلاح: طلبات كل فروع الكاشير تُعرض — كان يُقتصر على الفرع الأول
          // فيضيع طلبات الفروع الأخرى المرتبطة بنفس الكاشير
          final storeIds = stores.map((s) => s.id).toSet();
          final systemOrders = allOrders.where((o) => storeIds.contains(o.storeId)).toList();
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
                            color: _topMode == 'DIRECT_POS' ? A2Z.primary : A2Z.surfaceOf(context),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: _topMode == 'DIRECT_POS' ? A2Z.primary : A2Z.lineOf(context), width: 1.5),
                            boxShadow: _topMode == 'DIRECT_POS'
                                ? A2Z.shadowCardOf(context)
                                : [],
                          ),
                          child: Column(
                            children: [
                              Icon(Icons.point_of_sale, color: _topMode == 'DIRECT_POS' ? Colors.white : A2Z.inkOf(context), size: 22),
                              const SizedBox(height: 4),
                              Text(
                                'البيع الفوري / المباشر',
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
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
                            color: _topMode == 'SYSTEM_ORDERS' ? A2Z.primary : A2Z.surfaceOf(context),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: _topMode == 'SYSTEM_ORDERS' ? A2Z.primary : A2Z.lineOf(context), width: 1.5),
                            boxShadow: _topMode == 'SYSTEM_ORDERS'
                                ? A2Z.shadowCardOf(context)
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
                                'الطلبات عبر النظام',
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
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
                child: Column(
                  children: [
                    Row(
                      children: [
                        Icon(currentShift != null ? Icons.lock_open : Icons.lock_clock, color: currentShift != null ? A2Z.okOf(context) : A2Z.warnOf(context), size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(
                              currentShift != null ? 'وردية الكاشير نشطة' : 'لا توجد وردية مفتوحة',
                              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5, color: currentShift != null ? A2Z.okOf(context) : A2Z.warnOf(context)),
                            ),
                            if (currentShift != null)
                              Text('رصيد بداية الدرج: ${Money.fmt(currentShift.openingFloat, withSymbol: true)}', style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context))),
                          ]),
                        ),
                        IconButton(
                          icon: Icon(Icons.fullscreen, color: A2Z.primaryOf(context), size: 20),
                          tooltip: 'كشف الوردية الموسع والتسليم',
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => const MerchantShiftHandoverView()),
                          ),
                        ),
                      ],
                    ),
                    // صف الإجراءات بأهداف لمس ≥ 44dp (كانت أزرار نصية بارتفاع 32dp مزدحمة بجوار العنوان)
                    if (currentShift != null)
                      Row(
                        children: [
                          Expanded(
                            child: TextButton(
                              style: TextButton.styleFrom(foregroundColor: A2Z.primary, minimumSize: const Size(44, 44)),
                              onPressed: () => _PosSellState.showXReportDialog(context, currentShift, sales, entries: cashEntries),
                              child: const Text('تقرير X'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextButton(
                              style: TextButton.styleFrom(foregroundColor: A2Z.destructiveOf(context), minimumSize: const Size(44, 44)),
                              onPressed: () => _PosSellState.closeShiftDialog(context, app, currentShift, expectedCash: expectedDrawer),
                              child: const Text('إغلاق الوردية'),
                            ),
                          ),
                        ],
                      )
                    else
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: TextButton(
                          style: TextButton.styleFrom(foregroundColor: A2Z.okOf(context), minimumSize: const Size(44, 44)),
                          onPressed: () => _PosSellState.openShiftDialog(context, app, store.id),
                          child: const Text('فتح وردية'),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // ============ 2) لوحة المبيعات الرئيسية ============
              Card(
                key: _payKey,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Row(
                      children: [
                        StoreMediaAvatar(category: store.category, name: store.name, size: 28, borderRadius: 8),
                        const SizedBox(width: 8),
                        Expanded(child: Text(store.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15))),
                        if (heldOrders.isNotEmpty)
                          Badge(
                            label: Text('${heldOrders.length}'),
                            child: IconButton(
                              icon: const Icon(Icons.pause_presentation, color: A2Z.primary),
                              tooltip: 'طلبات مؤجلة (مسودات محفوظة أثناء الخدمة)',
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
            ButtonSegment(value: 'SPLIT', icon: Icon(Icons.call_split), label: Text('مجزأ')),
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
                          minimumSize: const Size(0, 44),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                        onPressed: () => _openCameraQrScanner(context, app),
                        icon: const Icon(Icons.qr_code_scanner),
            label: const Text('إدخال رمز تفويض العميل', style: TextStyle(fontWeight: FontWeight.w600)),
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
                              // تسمية قصيرة — كانت تُقتطع بالنقاط في حقل نصف العرض
                              decoration: const InputDecoration(labelText: 'النقد (ر.ي)', prefixIcon: Icon(Icons.payments)),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: splitWallet,
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              decoration: const InputDecoration(labelText: 'المحفظة (ر.ي)', prefixIcon: Icon(Icons.wallet)),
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
                            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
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
                DropdownMenuItem(value: 'DINE_IN', child: Text('محلي')),
                                DropdownMenuItem(value: 'TAKEAWAY', child: Text('سفري')),
                              ],
                              onChanged: (v) => setState(() => orderType = v ?? 'DINE_IN'),
                            ),
                          ),
                          if (orderType == 'DINE_IN') ...[
                            const SizedBox(width: 8),
                            SizedBox(
                              width: 120,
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
                        padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text('بيع نقدي: يُسجل في درج النقد ويظهر في تقرير إغلاق الوردية', style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context))),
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
                              backgroundColor: mode == 'SPLIT' ? A2Z.infoOf(context) : A2Z.primary,
                              foregroundColor: mode == 'SPLIT' ? Theme.of(context).colorScheme.onPrimary : Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 13),
                            ),
                            onPressed: _charging
                                ? null
                                : () => _executeCharge(context, app: app, me: me, store: store, feeBps: feeBps),
                            icon: _charging ? SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: mode == 'SPLIT' ? Theme.of(context).colorScheme.onPrimary : Colors.white)) : const Icon(Icons.bolt),
              label: Text(_charging ? 'جارٍ التنفيذ…' : 'تنفيذ البيع', style: const TextStyle(fontWeight: FontWeight.w600)),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 4)),
                            onPressed: () {
                              final amt = Money.parse(amount.text);
                              if (amt <= 0) {
                                toast(context, 'أدخل مبلغاً أولاً لتعليق الطلب', error: true);
                                return;
                              }
                              _parkCurrentOrder(context, app, store.id, amt);
                            },
                            icon: const Icon(Icons.pause, size: 16),
                            // حجم الزر ثلث العرض — النص كان يلتف على سطرين فيرتفع الزر عن زر «تنفيذ البيع»
                            label: const FittedBox(fit: BoxFit.scaleDown, child: Text('تعليق الطلب')),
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
                    // v16.46.5 (QA POS #1): الزر يفتح ورقة التحصيل مباشرة — طريقة
                    // الدفع وحقولها وزر التنفيذ في مكان واحد (نفس مسار لوحة المبيعات)؛
                    // التلميح يبقى فقط لو لم يكن هناك ما يُحصَّل أصلاً.
                    if (_posCart.isEmpty) {
                      _scrollToPayment();
                      toast(context, 'اختر طريقة الدفع في لوحة المبيعات ثم اضغط «تنفيذ»');
                      return;
                    }
                    _collectOrder(context, app: app, me: me, store: store, feeBps: feeBps);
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

  /// إدخال رمز تفويض المحفظة يدوياً — المسح بالكاميرا غير مفعّل في هذا الإصدار،
  /// لذا نعرض إدخالاً صادقاً بدل إطار كاميرا وهمي وأزرار عملاء تجريبية (الديمو في وضع التطوير فقط).
  void _openCameraQrScanner(BuildContext context, AppState app) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      barrierLabel: 'إغلاق',
      backgroundColor: A2Z.surfaceOf(context),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(20, 16, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
      const Text('رمز تفويض محفظة العميل', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 17), textAlign: TextAlign.center),
            const SizedBox(height: 4),
            Text(
              'أدخل رمز التفويض المكوّن من 6 أرقام الذي يظهر في محفظة العميل',
              style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context)),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: authCode,
              autofocus: true,
              keyboardType: TextInputType.number,
              maxLength: 6,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w600, letterSpacing: 8),
              decoration: const InputDecoration(labelText: 'رمز التفويض (6 خانات)', prefixIcon: Icon(Icons.pin), counterText: ''),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'رقم هاتف العميل', prefixIcon: Icon(Icons.phone_outlined)),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () {
                if (authCode.text.trim().length != 6) {
                  toast(ctx, 'أدخل رمز التفويض المكوّن من 6 أرقام', error: true);
                  return;
                }
                Navigator.pop(ctx);
              },
              icon: const Icon(Icons.check_rounded),
              label: const Text('استخدام الرمز'),
            ),
            if (kDebugMode) ...[
              const SizedBox(height: 16),
              const Text('محاكاة مسح كود عميل تجريبي (وضع التطوير فقط):', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700), textAlign: TextAlign.center),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () async {
                        final codes = await app.repo.activeAuthCodes(3); // سارة
                        if (!ctx.mounted) return;
                        Navigator.pop(ctx);
                        phone.text = '770000003';
                        if (codes.isNotEmpty) {
                          authCode.text = codes.first['code'] as String;
                        } else {
                          final r = await app.eng.createPosAuthCode(userId: 3, amount: 200000);
                          authCode.text = (r.data['code'] ?? '888999') as String;
                        }
                        if (!context.mounted) return;
            toast(context, 'تم مسح محفظة العميل: سارة العمري');
                      },
                      child: const Text('مسح كود سارة'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () async {
                        final codes = await app.repo.activeAuthCodes(1); // زياد
                        if (!ctx.mounted) return;
                        Navigator.pop(ctx);
                        phone.text = '770000001';
                        if (codes.isNotEmpty) {
                          authCode.text = codes.first['code'] as String;
                        } else {
                          final r = await app.eng.createPosAuthCode(userId: 1, amount: 500000);
                          authCode.text = (r.data['code'] ?? '777666') as String;
                        }
                        if (!context.mounted) return;
            toast(context, 'تم مسح محفظة العميل: زياد الشميري');
                      },
                      child: const Text('مسح كود زياد'),
                    ),
                  ),
                ],
              ),
            ],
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
    final orderTypeLabel = orderType == 'DINE_IN' ? (tableNumber != null ? 'محلي (طاولة #$tableNumber)' : 'محلي') : 'سفري';
    final payLabel = saleMode == 'SPLIT' ? 'مجزأ (نقد + محفظة)' : (saleMode == 'DIGITAL' ? 'محفظة رقمية A2Z' : 'نقداً');
    // نص الفاتورة كاملاً — يُنسخ للحافظة (طباعة) ويُشارك عبر واتساب
    final receiptText = StringBuffer()
      ..writeln('${store.name} — فاتورة مبيعات معتمدة')
      ..writeln('رقم الإيصال: $code')
      ..writeln('التاريخ: ${Dates.fmtFull(DateTime.now().toIso8601String())}')
      ..writeln('نوع الطلب: $orderTypeLabel')
      ..writeln('طريقة الدفع: $payLabel')
      ..writeln('المبلغ الإجمالي: ${Money.fmt(amt, withSymbol: true)}')
      ..writeln('عمولة المنصة: ${Money.fmt(fee, withSymbol: true)}')
      ..writeln('إيصال موثّق من منصة A2Z');
    final receipt = receiptText.toString();

    // v16.5.1 (REQ العميل): الطابعة الحرارية بلوتوث — الفاتورة القابلة
    // للطباعة تُصوَّر من RepaintBoundary وتُرسل raster ESC/POS فتُطبع
    // العربية بلا تشويه على أي طابعة حرارية
    final GlobalKey receiptPrintKey = GlobalKey();
    showDialog(
      context: context,
      barrierLabel: 'إغلاق',
      builder: (ctx) => AlertDialog(
        contentPadding: const EdgeInsets.all(16),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إغلاق')),
        ],
        // ورق الفاتورة الحرارية أبيض دائماً (محاكاة ورق 80mm) — ليس خلفية بطاقة
        content: RepaintBoundary(
          key: receiptPrintKey,
          child: Container(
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
              Text(store.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 17, color: Colors.black)),
              const Text('فاتورة مبيعات معتمدة', style: TextStyle(fontSize: 11, color: Colors.black54)),
              const Divider(color: Colors.black45, thickness: 1, height: 20),
              // رقم الإيصال على سطر واحد (كان يلتف على سطرين داخل السطر الثنائي)
              Row(
                children: [
                  const Expanded(child: Text('رقم الإيصال', style: TextStyle(fontSize: 12, color: Colors.black54))),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(code, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: Colors.black)),
                    ),
                  ),
                ],
              ),
              KV('التاريخ', Dates.fmtDate(DateTime.now().toIso8601String())),
              KV('نوع الطلب', orderTypeLabel),
              KV('طريقة الدفع', payLabel),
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
              // v16.19 (تدقيق): الصف فاض 25px على اليمين داخل ورق 80mm —
              // النصان يلتفان بدل الثبات عند عرض طبيعي
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(border: Border.all(color: Colors.black26), borderRadius: BorderRadius.circular(8)),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.qr_code, size: 36, color: Colors.black87),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: const [
                        Text('إيصال موثّق — A2Z', overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: Colors.black)),
                        Text('يُتحقق منه برقم الإيصال', overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 9.5, color: Colors.black54)),
                      ]),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              // v16.5.1: زر الطباعة على الطابعة الحرارية بلوتوث (REQ العميل)
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.black87,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 44),
                ),
                onPressed: () async {
                  // الويب لا يملك بلوتوث ولا طابعة حرارية — رسالة صادقة بلا خطأ
                  if (kIsWeb) {
                    toast(context, 'الطباعة الحرارية تعمل من تطبيق الجوال/التابلت فقط — من المتصفح انسخ نص الفاتورة أو شاركه عبر واتساب');
                    return;
                  }
                  try {
                    if (!await PosPrinter.isBluetoothOn()) {
                      toast(context, 'فعّل البلوتوث أولاً لطباعة الفاتورة', error: true);
                      return;
                    }
                    if (!await PosPrinter.isConnected()) {
                      // لا طابعة موصولة: افتح ورقة اختيار الطابعة ثم أكمل إن وُصلت
                      await showModalBottomSheet(
      barrierLabel: 'إغلاق',
                        context: ctx,
                        isScrollControlled: true,
                        backgroundColor: Theme.of(ctx).colorScheme.surface,
                        shape: const RoundedRectangleBorder(
                          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                        ),
                        builder: (_) => const PosPrinterSettingsSheet(),
                      );
                      if (!await PosPrinter.isConnected()) return;
                    }
                    final png = await captureRepaintBoundaryAsPng(receiptPrintKey);
                    await PosPrinter.printPngBytes(png);
                    if (!ctx.mounted) return;
                    toast(ctx, 'أُرسلت الفاتورة إلى الطابعة «${PosPrinter.connectedName ?? ''}»');
                  } catch (e) {
                    if (!ctx.mounted) return;
                    toast(ctx, 'تعذرت الطباعة — تحقق من الطابعة والاتصال ثم أعد المحاولة', error: true);
                  }
                },
                icon: const Icon(Icons.print_rounded, size: 18),
                label: Text(kIsWeb ? 'طباعة الفاتورة (جهاز)' : 'طباعة على الطابعة الحرارية', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
              ),
              // المتصفح لا يدعم البلوتوث: توضيح مكتوب بجوار الزر بدل رسالة خطأ عند الضغط
              if (kIsWeb)
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text(
                    'الطباعة الحرارية تعمل من تطبيق الجوال/التابلت — من المتصفح انسخ نص الفاتورة أو شاركه عبر واتساب',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 10.5, color: Colors.black54),
                  ),
                ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(backgroundColor: A2Z.primary, foregroundColor: Colors.white, minimumSize: const Size(0, 44)),
                      // صادق: لا طابعة موصولة — ننسخ نص الفاتورة كاملاً للحافظة
                      onPressed: () async {
                        Navigator.pop(ctx);
                        try {
                          await Clipboard.setData(ClipboardData(text: receipt));
                        } catch (_) {}
                        if (!context.mounted) return;
                        toast(context, 'نُسخ نص الفاتورة للحافظة — ألصقه للطباعة أو المشاركة');
                      },
                      icon: const Icon(Icons.copy_rounded, size: 16),
                      label: const Text('نسخ الفاتورة'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
                      // فتح واتساب فعلياً بنص الفاتورة (wa.me) — مع رسالة عربية عند التعثر
                      onPressed: () async {
                        Navigator.pop(ctx);
                        try {
                          final launched = await launchUrl(
                            Uri.parse('https://wa.me/?text=${Uri.encodeComponent(receipt)}'),
                            mode: LaunchMode.externalApplication,
                          );
                          if (!launched && context.mounted) {
                            toast(context, 'تعذر فتح واتساب — تأكد من تثبيته على الجهاز', error: true);
                          }
                        } catch (_) {
                          if (!context.mounted) return;
                          toast(context, 'تعذر فتح واتساب — تأكد من تثبيته على الجهاز', error: true);
                        }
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
      ),
    );
  }

  /// تقرير X المؤقت — ثابت ليُفتح من شريط الوردية ومن صفحة الإعدادات؛
  /// يحسب مبيعات الوردية الحالية فقط منذ فتحها، والجزء النقدي من المجزأ من قيود التحصيل (SALE)، والإيداعات تُخصم من نقد الدرج
  static void showXReportDialog(BuildContext context, PosShift shift, List<CashierSale> sales, {List<JournalEntry> entries = const []}) {
    final since = DateTime.tryParse(shift.openedAt);
    final shiftSales = _shiftSales(sales, shift);
    final cashSales = _cashCollected(sales, entries, since: since);
    final splitTotal = shiftSales.where((s) => s.saleType == 'SPLIT').fold<int>(0, (a, s) => a + s.amount);
    final splitCash = shiftSales.where((s) => s.saleType == 'SPLIT').fold<int>(0, (a, s) => a + s.cashPart);
    final splitWallet = splitTotal - splitCash;
    final digitalSales = shiftSales.where((s) => s.saleType == 'DIGITAL').fold<int>(0, (a, s) => a + s.amount) + (splitWallet < 0 ? 0 : splitWallet);
    final totalSales = shiftSales.fold<int>(0, (a, s) => a + s.amount);
    final deposits = _sumCashDeposits(entries, since: since);
    final expectedDrawerCash = shift.openingFloat + cashSales - deposits;

    showDialog(
      context: context,
      barrierLabel: 'إغلاق',
      builder: (ctx) => AlertDialog(
        scrollable: true,
    title: const Text('تقرير X المؤقت (منتصف الوردية)'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('فحص فوري لأرصدة الدرج ومبيعات الوردية الحالية دون إغلاقها', style: TextStyle(fontSize: 11.5, color: A2Z.ink3Of(context))),
            const Divider(height: 18),
            KV('رصيد بداية الدرج', Money.fmt(shift.openingFloat, withSymbol: true)),
            KV('مبيعات نقدية (درج)', Money.fmt(cashSales, withSymbol: true)),
            KV('مبيعات رقمية (محفظة)', Money.fmt(digitalSales, withSymbol: true)),
            KV('إجمالي المبيعات المحققة', Money.fmt(totalSales, withSymbol: true), bold: true),
            const Divider(height: 18),
            if (deposits > 0) KV('إيداعات بنك الأمانة', '- ${Money.fmt(deposits, withSymbol: true)}'),
            KV('النقد المتوقع في الدرج الآن', Money.fmt(expectedDrawerCash, withSymbol: true), bold: true),
            KV('عدد فواتير البيع', '${shiftSales.length} فاتورة'),
          ],
        ),
        actions: [
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إغلاق المعاينة'),
          ),
        ],
      ),
    );
  }

  void _parkCurrentOrder(BuildContext context, AppState app, int storeId, int amt) async {
    // تسمية افتراضية مفهومة في قائمة المعلقات (كانت «عميل 3:27» بالدقيقة والثانية)
    final now = DateTime.now();
    final labelCtrl = TextEditingController(text: 'طلب ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}');
    final ok = await showDialog<bool>(
      context: context,
      barrierLabel: 'إغلاق',
      builder: (ctx) => AlertDialog(
        title: const Text('تعليق الطلب الحالي'),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('سيتم حفظ هذا الطلب في قائمة المعلقات للعودة إليه لاحقاً'),
            const SizedBox(height: 10),
            TextField(controller: labelCtrl, decoration: const InputDecoration(labelText: 'تسمية الطلب (مثال: طاولة 4 / عميل الشاورما)')),
          ],
        ),
        actions: [
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('تأكيد التعليق'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    // المتحكم متروك لـ GC — لا يُتلف أثناء انيميشن إغلاق الحوار (الـ TextField ما زال حياً)
    final label = labelCtrl.text.trim();
    if (label.isEmpty) {
      toast(context, 'اكتب تسمية للطلب المعلق (مثال: طاولة 4 / عميل الشاورما)', error: true);
      return;
    }
    // نحفظ محتوى السلّة الحقيقية (كانت تُحفظ كقائمة فارغة) لاستعادتها عند الاستئناف
    final r = await app.orders.posParkOrder(
      cashierId: app.me!.id,
      storeId: storeId,
      customerPhone: phone.text,
      label: label,
      total: amt,
      itemsJson: _encodeCartItems(),
    );
    if (!context.mounted) return;
    toast(context, r.message, error: !r.ok);
    if (r.ok) {
      // تفريغ السلّة والحقول بالكامل حتى لا تُباع مرة أخرى
      _clearCart();
      setState(() {
        phone.clear();
        authCode.clear();
        amount.clear();
        splitCash.clear();
        splitWallet.clear();
        couponCtrl.clear();
        couponDiscount = 0;
        tableNumCtrl.clear();
        orderType = 'DINE_IN';
      });
      app.bump();
    }
  }

  void _showHeldOrders(BuildContext context) {
    final app = context.read<AppState>();
    // v15.4.2: عقد الورقة الموحد — قائمة الطلبات المعلقة تُمرر ولا تُقص
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      barrierLabel: 'إغلاق',
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => FutureBuilder<List<PosHeldOrder>>(
          future: app.orders.posHeldOrders(app.me!.id),
          builder: (ctx, snap) {
            if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
              return const Padding(padding: EdgeInsets.all(24), child: LoadingView());
            }
            if (snap.hasError) {
              return ErrorRetryCard(label: 'تعذر تحميل الطلبات المعلقة', onRetry: () => setSheetState(() {}));
            }
            final list = snap.data ?? [];
            if (list.isEmpty) {
              return const Padding(
                padding: EdgeInsets.all(24),
                child: EmptyState(icon: Icons.pause_circle_outline, title: 'لا توجد طلبات مؤجلة — زر «تعليق الطلب» أثناء إعداد فاتورة يحفظها هنا لاستئنافها لاحقاً'),
              );
            }
            return A2ZSheetBody(
              scrollPaddingHorizontal: 16,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('الطلبات المعلقة (المحفوظة مؤقتاً)', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16), textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  ...list.map((h) => Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          leading: const Icon(Icons.pause_circle, color: A2Z.primary),
                          title: Text(h.label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                          subtitle: Text('المبلغ: ${Money.fmt(h.total, withSymbol: true)}'),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: Icon(Icons.play_arrow, color: A2Z.okOf(context)),
                                tooltip: 'استئناف الطلب',
                                onPressed: () async {
                                  await app.orders.posDeleteHeldOrder(h.id);
                                  if (!ctx.mounted) return;
                                  Navigator.pop(ctx);
                                  // إعادة بناء السلّة من itemsJson (الأصناف + المبلغ + الهاتف)
                                  await _restoreHeldOrder(h);
                                  if (!context.mounted) return;
                                  toast(context, 'تم استئناف طلب «${h.label}»');
                                  app.bump();
                                },
                              ),
                              IconButton(
                                icon: Icon(Icons.delete_outline, color: A2Z.destructiveOf(context)),
                                tooltip: 'حذف',
                                onPressed: () async {
                                  final confirmed = await A2ZDialogs.confirm(
                                    ctx,
                                    title: 'حذف الطلب المعلق',
                                    message: 'سيُحذف طلب «${h.label}» (${Money.fmt(h.total, withSymbol: true)}) نهائياً ولا يمكن استرجاعه.',
                                    confirmLabel: 'حذف نهائي',
                                    danger: true,
                                  );
                                  if (!confirmed || !ctx.mounted) return;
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
      ),
    );
  }

  /// فتح وردية — ثابت ليُستدعى من شريط الوردية ومن صفحة الإعدادات
  static void openShiftDialog(BuildContext context, AppState app, int storeId) {
    final floatCtrl = TextEditingController(); // بلا افتراضي — يُدخل الرصيد الفعلي (0 مسموح)
    var saving = false; // قفل الازدواج: يُحفظ خارج builder حتى لا يُعاد ضبطه عند إعادة البناء
    showDialog(
      context: context,
      barrierLabel: 'إغلاق',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) {
          return AlertDialog(
        scrollable: true,
        title: const Text('فتح وردية جديدة للكاشير'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('أدخل رصيد بداية الدرج (العهدة النقدية الافتتاحية)'),
            const SizedBox(height: 10),
            TextField(controller: floatCtrl, autofocus: true, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'الرصيد الابتدائي (ر.ي)')),
          ],
        ),
        actions: [
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: saving ? null : () => Navigator.pop(ctx),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            // قفل الازدواج: الزر يُعطَّل أثناء الحفظ فلا تُفتح وردية مرتين بالضغط المزدوج
            onPressed: saving
                ? null
                : () async {
                    final amt = Money.parse(floatCtrl.text);
                    if (floatCtrl.text.trim().isEmpty || amt < 0) {
                      toast(ctx, 'أدخل رصيد بداية الدرج (أدخل 0 إذا لم يوجد نقد)', error: true);
                      return;
                    }
                    setDlg(() => saving = true);
                    final r = await app.orders.posOpenShift(cashierId: app.me!.id, storeId: storeId, openingFloat: amt);
                    if (!ctx.mounted) return;
                    Navigator.pop(ctx);
                    toast(context, r.message, error: !r.ok);
                    app.bump();
                  },
            child: const Text('بدء الوردية'),
          ),
        ],
      );
        },
      ),
    );
  }

  /// إقفال الوردية — يتطلب عدّ النقد الفعلي (لا يقبل حقلاً فارغاً) ويعرض النقد المتوقع للمقارنة
  static void closeShiftDialog(BuildContext context, AppState app, PosShift shift, {int expectedCash = 0}) {
    // v16.46.5 (QA POS #3): حقل العدّ يُعبأ مسبقاً بالنقد المتوقع (أغلب الإغلاقات
    // بلا عجز) بقيمة مرئية ومعلَنة — كانت القيمة في واجهة الجرد تكتب خفية فتصدم
    // الكاشير (50000 تصبح 5120000). اللمس يظلل الكل فالعدّ الفعلي يستبدلها مباشرة.
    final cashCtrl = TextEditingController(text: expectedCash > 0 ? Money.fmt(expectedCash) : '');
    var closing = false; // قفل الازدواج: يُحفظ خارج builder حتى لا يُعاد ضبطه عند إعادة البناء
    showDialog(
      context: context,
      barrierLabel: 'إغلاق',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) {
          return AlertDialog(
    scrollable: true,
    title: const Text('إغلاق الوردية وتقرير Z'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('عُدّ النقد الفعلي في الدرج الآن وأدخله ليُحسب الفائض أو العجز ويُقفل سجل الوردية. لا يمكن التراجع بعد الإغلاق.'),
            // يُعرض دائماً — رصيد 0 معلومة يحتاجها الكاشير أيضاً
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('النقد المتوقع في الدرج: ${Money.fmt(expectedCash, withSymbol: true)}', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5, color: A2Z.okOf(context))),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: cashCtrl,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              // ظلل القيمة المعُبأة عند اللمس — الكتابة تستبدلها ولا تلتصق بها
              onTap: () => cashCtrl.selection = TextSelection(baseOffset: 0, extentOffset: cashCtrl.text.length),
              decoration: InputDecoration(
                labelText: 'النقد الفعلي بالدرج (ر.ي)',
                helperText: 'معبأ بالنقد المتوقع ${Money.fmt(expectedCash, withSymbol: true)} — اكتب عدّك الفعلي ليحل محله',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: closing ? null : () => Navigator.pop(ctx),
            child: const Text('تراجع'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: A2Z.destructiveOf(context), minimumSize: const Size(0, 44)),
            // قفل الازدواج: الإغلاق عملية غير قابلة للتراجع — ضغطتان قد تقفلان/تسجلان مرتين
            onPressed: closing
                ? null
                : () async {
                    final txt = cashCtrl.text.trim();
                    if (txt.isEmpty || Money.parse(txt) < 0) {
                      toast(ctx, 'أدخل النقد الفعلي المعدود في الدرج (أدخل 0 إذا لم يوجد نقد)', error: true);
                      return;
                    }
                    setDlg(() => closing = true);
                    final r = await app.orders.posCloseShift(cashierId: app.me!.id, shiftId: shift.id, closingCash: Money.parse(txt));
                    if (!ctx.mounted) return;
                    Navigator.pop(ctx);
                    toast(context, r.message, error: !r.ok);
                    app.bump();
                  },
            child: const Text('تأكيد إغلاق الوردية'),
          ),
        ],
      );
        },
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
            // v16.19 (تدقيق): تجاوز 13px — رمز الطلب ونوعه يمتدان بلا قيد
            // أمام شريحة الحالة؛ النوع الآن داخل نفس الصف مع لفّ مرن.
            Row(
              children: [
                Flexible(
                  child: Row(
                    children: [
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: A2Z.royalSoft,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            order.code,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: A2Z.primary),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          order.orderType == 'DINE_IN' ? 'محلي' : (order.orderType == 'TAKEAWAY' ? 'سفري' : 'توصيل'),
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                StatusChip(
                  OrderStatus.labels[order.status] ?? order.status,
                  tone: orderStatusTone(order.status),
                  small: true,
                ),
              ],
            ),
            const SizedBox(height: 10),

            // v16.19 (تدقيق): شريط «مدفوع مسبقاً» كان يظهر لكل الطلبات عبر
            // النظام ولو كان الدفع عند الاستلام (CASH) — العميل يدفع للكابتن،
            // فلا شيء محجوز بالأمانة. الآن لكل طريقة دفع نصها الصادق.
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: order.isPrepaid ? A2Z.okSoftOf(context) : A2Z.warnSoftOf(context),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: (order.isPrepaid ? A2Z.okOf(context) : A2Z.warnOf(context)).withValues(alpha: 0.35)),
              ),
              child: Row(
                children: [
                  Icon(order.isPrepaid ? Icons.verified : Icons.payments, color: order.isPrepaid ? A2Z.okOf(context) : A2Z.warnOf(context), size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      order.isPrepaid
                          ? 'مدفوع مسبقاً عبر النظام (${Money.fmt(order.total + order.deliveryFee, withSymbol: true)}) — المبلغ محجوز بالأمانة'
                          : 'الدفع عند الاستلام (${Money.fmt(order.total + order.deliveryFee, withSymbol: true)}) — يُحصَّل نقداً عند التسليم',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: order.isPrepaid ? A2Z.okOf(context) : A2Z.warnOf(context)),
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
                      child: Text(order.address, style: TextStyle(fontSize: 12, color: A2Z.inkSoftOf(context))),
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
                      child: Text('ملاحظة: ${order.note}', style: TextStyle(fontSize: 12, color: A2Z.inkSoftOf(context))),
                    ),
                  ],
                ),
              ),

            const Divider(height: 16),

            // قائمة الأصناف مع مطابقة الكاشير
            const Text('الأصناف ومطابقة الكاشير للتغليف:', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5)),
            const SizedBox(height: 8),
            FutureBuilder<List<OrderItem>>(
              future: app.repo.orderItems(order.id),
              builder: (ctx, itemSnap) {
                if (itemSnap.connectionState == ConnectionState.waiting && !itemSnap.hasData) {
                  return const Padding(padding: EdgeInsets.symmetric(vertical: 10), child: LoadingView(label: 'جارٍ تحميل الأصناف…'));
                }
                if (itemSnap.hasError) {
                  return ErrorRetryCard(label: 'تعذر تحميل أصناف الطلب', onRetry: () => app.bump());
                }
                final items = itemSnap.data ?? [];
                if (items.isEmpty) {
                  return Text('لا أصناف مسجلة لهذا الطلب', style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context)));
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
                            color: isChecked ? A2Z.primary.withValues(alpha: 0.08) : A2Z.softBgOf(context),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: isChecked ? A2Z.primary.withValues(alpha: 0.45) : A2Z.lineOf(context)),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                isChecked ? Icons.check_box : Icons.check_box_outline_blank,
                                color: isChecked ? A2Z.primary : A2Z.ink3Of(context),
                                size: 20,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text('${it.name} ×${it.qty}', style: TextStyle(fontWeight: isChecked ? FontWeight.w600 : FontWeight.w500, fontSize: 12.5)),
                              ),
                              Text(Money.fmt(it.lineTotal, withSymbol: true), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12, fontFamily: 'A2Z')),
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
            label: const Text('موافقة وتأكيد الطلب', style: TextStyle(fontWeight: FontWeight.w600)),
                      )
                    else if (order.status == OrderStatus.confirmed)
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: allMatched ? A2Z.okOf(context) : A2Z.ink3Of(context),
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
            label: Text(allMatched ? 'إتمام التغليف والجاهزية للتسليم' : 'مطابقة جميع الأصناف لإتمام التغليف (${matchedIds.length}/${items.length})', style: const TextStyle(fontWeight: FontWeight.w600)),
                      )
                    else if (order.stage == 'READY_FOR_PICKUP')
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(color: A2Z.okSoftOf(context), borderRadius: BorderRadius.circular(10)),
                        alignment: Alignment.center,
      child: Text('تم التغليف — الطلب جاهز بانتظار استلام الكابتن أو العميل', style: TextStyle(color: A2Z.okOf(context), fontWeight: FontWeight.w600, fontSize: 12)),
                      )
                    else if (order.status == OrderStatus.inDelivery)
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(color: A2Z.royalSoft, borderRadius: BorderRadius.circular(10)),
                        alignment: Alignment.center,
            child: const Text('الطلب مع الكابتن الآن — متوجه للعميل', style: TextStyle(color: A2Z.primary, fontWeight: FontWeight.w600, fontSize: 12)),
                      )
                    else if (order.status == OrderStatus.delivered)
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(color: A2Z.okSoftOf(context), borderRadius: BorderRadius.circular(10)),
                        alignment: Alignment.center,
            child: Text('تم التسليم واكتمال الضمان المالي', style: TextStyle(color: A2Z.okOf(context), fontWeight: FontWeight.w600, fontSize: 12)),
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
/// رقم فاتورة البيع من نتيجة العملية: بيانات saleCode/code، وإلا يُستخرج من نص الرسالة
/// (البيع النقدي/الرقمي يذكران الرمز في رسالة النجاح ولا يرجعانه في data).
String _saleCodeOf(OpResult r) {
  final d = r.data;
  if (d['saleCode'] != null) return d['saleCode'].toString();
  if (d['code'] != null) return d['code'].toString();
  final m = RegExp(r'\b[A-Z]{2,3}-\d{6,}-\d+\b').firstMatch(r.message);
  return m?.group(0) ?? '—';
}

bool _isSameDayKey(String iso, String dayKey) {
  final d = DateTime.tryParse(iso);
  return d != null && Dates.dayKey(d) == dayKey;
}

/// مبيعات الوردية الحالية فقط (منذ فتحها) — كان التقرير يجمع كل مبيعات الكاشير في كل الورديات
List<CashierSale> _shiftSales(List<CashierSale> sales, PosShift shift) {
  final opened = DateTime.tryParse(shift.openedAt);
  return sales.where((s) {
    if (s.storeId != shift.storeId) return false;
    final t = DateTime.tryParse(s.createdAt);
    return opened == null || t == null || !t.isBefore(opened);
  }).toList();
}

bool _since(String iso, DateTime? since) {
  if (since == null) return true;
  final t = DateTime.tryParse(iso);
  return t == null || !t.isBefore(since);
}

/// إيداعات بنك الأمانة الفعلية للكاشير (refType = CASH_DEPOSIT) — تُخصم من نقد الدرج
int _sumCashDeposits(List<JournalEntry> entries, {DateTime? since}) =>
    entries.where((e) => e.refType == 'CASH_DEPOSIT' && _since(e.createdAt, since)).fold<int>(0, (a, e) => a + e.amount);

/// النقد المحصَّل في الدرج = المبيعات النقدية + الجزء النقدي من الدفع المجزأ.
/// v16.19 (تدقيق): الجزء النقدي من المجزأ صار يُخزَّن في عمود cashPart في سطر
/// البيع نفسه (كان يُقيد فوراً في دفتر الكاشير بقيد SALE ثم يُقيد مرة ثانية
/// عند إيداع الدرج — ازدواج يقيس الاثنين مرتين).
int _cashCollected(List<CashierSale> sales, List<JournalEntry> entries, {DateTime? since}) {
  final cashSales = sales.where((s) => s.saleType == 'CASH' && _since(s.createdAt, since)).fold<int>(0, (a, s) => a + s.amount);
  final splitCash = sales.where((s) => s.saleType == 'SPLIT' && _since(s.createdAt, since)).fold<int>(0, (a, s) => a + s.cashPart);
  return cashSales + splitCash;
}

/// رصيد النقد المتوقع في درج الوردية = رصيد البداية + المحصَّل نقداً − ما أُودع في بنك الأمانة
int _expectedDrawerCash(PosShift shift, List<CashierSale> sales, List<JournalEntry> entries) {
  final since = DateTime.tryParse(shift.openedAt);
  return shift.openingFloat + _cashCollected(sales, entries, since: since) - _sumCashDeposits(entries, since: since);
}

class _PosSales extends StatelessWidget {
  const _PosSales();

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final cashierId = app.me!.id;
    return Scaffold(
      appBar: A2ZAppBar(title: 'مبيعاتي'),
      body: RefreshIndicator(
        onRefresh: () async => app.bump(),
        child: FutureBuilder<List<dynamic>>(
          // المبيعات + قيود الإيداع النقدية للكاشير (لحساب النقد المتبقي في الدرج فعلياً)
          future: Future.wait([
            app.repo.sales(cashierId: cashierId),
            app.repo.entries(actorId: cashierId, opType: Ops.cashDeposit, limit: 500),
          ]),
          builder: (context, snap) {
            if (snap.connectionState == ConnectionState.waiting && !snap.hasData) return const LoadingView();
            if (snap.hasError) return ErrorRetryCard(label: 'تعذر تحميل المبيعات', onRetry: () => app.bump());
            final sales = snap.data![0] as List<CashierSale>;
            final deposits = _sumCashDeposits(snap.data![1] as List<JournalEntry>);
      if (sales.isEmpty) return const EmptyState(icon: '', title: 'لا مبيعات بعد');
            // «رقمي اليوم»: مبيعات اليوم فقط (كانت تجمع كل الأزمنة)
            final todayKey = Dates.todayKey();
            final digital = sales
                .where((s) => s.saleType == 'DIGITAL' && _isSameDayKey(s.createdAt, todayKey))
                .fold<int>(0, (a, s) => a + s.amount);
            // «نقد بالدرج»: المبيعات النقدية + الجزء النقدي من المجزأ − ما أُودع فعلياً
            // (نفس معادلة تبويب الإيداع وتقرير X — كان الجزء النقدي من المجزأ يُهمل هنا فاختلف الرقمان)
            final cashCollected = _cashCollected(sales, const []);
            final cashInDrawer = cashCollected - deposits;
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Row(children: [
         Expanded(child: StatTile(icon: '', label: 'رقمي اليوم', value: Money.fmt(digital, withSymbol: true), sub: 'بيع رقمي مسجّل اليوم')),
                  const SizedBox(width: 10),
                  Expanded(
                    child: StatTile(
                      icon: '💵',
                      label: 'نقد بالدرج',
                      value: Money.fmt(cashInDrawer, withSymbol: true),
                      sub: 'محصّل ${Money.fmt(cashCollected, withSymbol: true)} • مُودع ${Money.fmt(deposits, withSymbol: true)}',
                      tone: A2Z.warnOf(context),
                    ),
                  ),
                ]),
                const SizedBox(height: 14),
                ...sales.map((s) => TxRow(
                      icon: s.saleType == 'CASH' ? '💵' : '💳',
                      title: '${s.code} • ${s.saleType == "DIGITAL" ? "بيع رقمي" : (s.saleType == "SPLIT" ? "دفع مجزأ" : "بيع نقدي")}',
                      sub: s.fee > 0
                          ? 'عمولة ${Money.fmt(s.fee, withSymbol: true)}'
                          : (s.saleType == 'SPLIT' ? 'جزء نقدي + جزء من المحفظة' : 'نقد في الدرج'),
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
/// StatefulWidget (كانت StatelessWidget تُنشئ المتحكم داخل build فيُمسح المبلغ عند أي إعادة بناء)
class _PosDeposit extends StatefulWidget {
  const _PosDeposit();

  @override
  State<_PosDeposit> createState() => _PosDepositState();
}

class _PosDepositState extends State<_PosDeposit> {
  final _amountCtrl = TextEditingController();
  bool _depositing = false;

  @override
  void dispose() {
    _amountCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final cashierId = app.me!.id;
    return Scaffold(
      appBar: A2ZAppBar(title: 'إيداع المبيعات النقدية'),
      body: FutureBuilder<List<dynamic>>(
        future: Future.wait([
          app.repo.myStoresOf(cashierId),
          app.repo.sales(cashierId: cashierId),
          app.repo.entries(actorId: cashierId, opType: Ops.cashDeposit, limit: 500),
        ]),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting && !snap.hasData) return const LoadingView();
          if (snap.hasError) return ErrorRetryCard(label: 'تعذر تحميل بيانات الإيداع', onRetry: () => app.bump());
          final stores = snap.data![0] as List<Store>;
          final sales = snap.data![1] as List<CashierSale>;
          final deposited = _sumCashDeposits(snap.data![2] as List<JournalEntry>);
          // نقد الدرج = المبيعات النقدية + الجزء النقدي من المجزأ − ما أُودع فعلياً
          // (v16.19: الجزء النقدي للمجزأ من عمود cashPart)
          final cashCollected = sales.where((s) => s.saleType == 'CASH').fold<int>(0, (a, s) => a + s.amount) +
              sales.where((s) => s.saleType == 'SPLIT').fold<int>(0, (a, s) => a + s.cashPart);
          final undeposited = cashCollected - deposited;
     if (stores.isEmpty) return const EmptyState(icon: '', title: 'لا متجر مرتبط بك');
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(gradient: A2Z.brandGradient, borderRadius: BorderRadius.circular(20)),
                child: Column(children: [
                  const Text('نقد بالدرج (مبيعات نقدية بعد خصم الإيداعات)', style: TextStyle(color: Colors.white, fontSize: 12.5)),
                  const SizedBox(height: 6),
                  Text(Money.fmt(undeposited, withSymbol: true), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 28, fontFamily: 'A2Z')),
                  const SizedBox(height: 6),
                  Text('محصّل ${Money.fmt(cashCollected, withSymbol: true)} • مُودع ${Money.fmt(deposited, withSymbol: true)}', style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 11.5)),
                  const SizedBox(height: 4),
                  Text('يُحوَّل النقد المودَع إلى محفظة التاجر عبر بنك الأمانة', style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 11)),
                ]),
              ),
              const SizedBox(height: 16),
              TextField(controller: _amountCtrl, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'مبلغ الإيداع (ر.ي)', prefixIcon: Icon(Icons.savings))),
              const SizedBox(height: 14),
              FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
                onPressed: _depositing
                    ? null
                    : () async {
                        final amt = Money.parse(_amountCtrl.text);
                        if (amt <= 0) {
                          toast(context, 'أدخل مبلغاً صحيحاً', error: true);
                          return;
                        }
                        final ok = await confirmMoney(context, title: 'إيداع في بنك الأمانة',
                            amountLine: Money.fmt(amt, withSymbol: true),
                            sub: 'يُخصم المبلغ من نقد الدرج ويُضاف إلى محفظة التاجر', confirmLabel: 'إيداع');
                        if (!ok || !context.mounted) return;
                        setState(() => _depositing = true);
                        try {
                          final r = await app.orders.cashDeposit(cashierId: cashierId, storeId: stores.first.id, amount: amt);
                          if (!context.mounted) return;
                          toast(context, r.message, error: !r.ok);
                          if (r.ok) {
                            _amountCtrl.clear();
                            app.bump();
                          }
                        } catch (_) {
                          if (!context.mounted) return;
                          toast(context, 'تعذر إتمام الإيداع — حاول مرة أخرى', error: true);
                        } finally {
                          if (mounted) setState(() => _depositing = false);
                        }
                      },
                icon: const Icon(Icons.account_balance),
                label: Text(_depositing ? 'جارٍ الإيداع…' : 'إيداع الآن'),
              ),
            ],
          );
        },
      ),
    );
  }
}

// ==================== الإعدادات الموحّدة (نقطة البيع) ====================
/// صفحة إعدادات الكاشير على قالب الإعدادات الموحّد لكل الأدوار:
/// ترويسة الحساب → مجموعات الدور (الوردية • الفرع والمنتجات • المحادثات • النقدية) → الإعدادات العامة → الإصدار
class _PosMore extends StatelessWidget {
  const _PosMore({required this.onGoTab});

  /// الانتقال إلى تبويبات البوابة: 0 البيع • 1 المبيعات • 2 الاستفسارات • 3 الإيداع
  final ValueChanged<int> onGoTab;

  Future<List<dynamic>> _load(AppState app, int cashierId) => Future.wait([
        app.repo.myStoresOf(cashierId),
        app.orders.posCurrentShift(cashierId),
        app.repo.sales(cashierId: cashierId),
        app.repo.entries(actorId: cashierId, opType: Ops.cashDeposit, limit: 500),
      ]);

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final me = app.me!;
    return A2ZSettingsScaffold(
      title: 'الإعدادات',
      children: [
        FutureBuilder<List<dynamic>>(
          future: _load(app, me.id),
          builder: (context, snap) {
            final data = snap.data;
            final stores = data == null ? <Store>[] : data[0] as List<Store>;
            final shift = data == null ? null : data[1] as PosShift?;
            final sales = data == null ? <CashierSale>[] : data[2] as List<CashierSale>;
            final entries = data == null ? <JournalEntry>[] : data[3] as List<JournalEntry>;
            final drawer = shift == null ? 0 : _expectedDrawerCash(shift, sales, entries);
            final ok = A2Z.okOf(context);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                A2ZProfileHeader(
                  name: me.name,
                  phone: me.phone,
                  roleLabel: 'كاشير',
                  avatar: me.avatar,
                  kyc: me.kyc,
                  balanceLine: snap.hasError
                      ? 'تعذر تحميل رصيد الدرج — اسحب للتحديث'
                      : (shift == null ? 'لا توجد وردية مفتوحة بعد' : 'نقد الدرج المتوقع: ${Money.fmt(drawer, withSymbol: true)}'),
                ),
                // v16.5.1 (REQ العميل): الطابعة الحرارية بلوتوث — عتاد نقطة البيع
                A2ZSettingsGroup(
                  icon: Icons.print_outlined,
                  title: 'العتاد والطباعة',
                  subtitle: 'الطابعة الحرارية للفواتير — قارئ الباركود والكيبورد الفعليان يعملان مباشرة في حقول البيع',
                  tiles: [
                    A2ZSettingsTile(
                      icon: Icons.print_rounded,
                      title: 'الطابعة الحرارية بلوتوث',
                      subtitle: !PosPrinter.isSupported
                          ? 'الطباعة الحرارية تعمل من تطبيق الجوال/التابلت — المتصفح لا يدعم البلوتوث'
                          : PosPrinter.hasRememberedDevice
                          ? 'آخر طابعة: ${PosPrinter.connectedName ?? '—'} — إعادة الاتصال أو تغييرها'
                          : 'اختر الطابعة المقترنة ووصّلها ثم جرّب طباعة تجريبية',
                      onTap: () => showPosPrinterSettingsSheet(context),
                    ),
                  ],
                ),
                A2ZSettingsGroup(
                  icon: Icons.badge_outlined,
                  title: 'الوردية',
                  subtitle: shift == null ? 'لا توجد وردية مفتوحة' : 'وردية نشطة منذ ${Dates.fmtDate(shift.openedAt)} • رصيد البداية ${Money.fmt(shift.openingFloat, withSymbol: true)}',
                  tiles: [
                    if (shift == null)
                      A2ZSettingsTile(
                        icon: Icons.play_circle_outline,
                        title: 'فتح الوردية',
                        subtitle: stores.isEmpty ? 'اطلب من مالك المتجر إضافتك ككاشير أولاً' : 'أدخل رصيد بداية الدرج لبدء تسجيل المبيعات',
                        tint: ok,
                        onTap: stores.isEmpty ? null : () => _PosSellState.openShiftDialog(context, app, stores.first.id),
                      )
                    else ...[
                      A2ZSettingsTile(
                        icon: Icons.assessment_outlined,
                        title: 'تقرير X',
                        subtitle: 'أرصدة الدرج ومبيعات الوردية الحالية دون إغلاقها',
                        onTap: () => _PosSellState.showXReportDialog(context, shift, sales, entries: entries),
                      ),
                      A2ZSettingsTile(
                        icon: Icons.lock_clock,
                        title: 'إقفال الوردية وتقرير Z',
                        subtitle: 'عُدّ النقد الفعلي في الدرج وأدخله لإقفال سجل الوردية وحساب الفائض أو العجز',
                        danger: true,
                        onTap: () => _PosSellState.closeShiftDialog(context, app, shift, expectedCash: drawer),
                      ),
                    ],
                    A2ZSettingsTile(
                      icon: Icons.fullscreen,
                      title: 'كشف الوردية الموسع والتسليم',
                      subtitle: 'تفاصيل الورديات السابقة والتسليم النقدي',
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MerchantShiftHandoverView())),
                    ),
                  ],
                ),
                A2ZSettingsGroup(
                  icon: Icons.storefront_outlined,
                  title: 'الفرع والمنتجات',
                  tiles: [
                    A2ZSettingsTile(
                      icon: Icons.storefront_rounded,
                      title: stores.isEmpty ? 'لا متجر مرتبط بك' : stores.first.name,
                      subtitle: 'الكتالوج والمخزون والطلبات المدفوعة عبر النظام',
                      onTap: () => onGoTab(0),
                    ),
                    A2ZSettingsTile(
                      icon: Icons.receipt_long_outlined,
                      title: 'مبيعاتي',
                      subtitle: 'رقمي اليوم ونقد الدرج وسجل الفواتير',
                      onTap: () => onGoTab(1),
                    ),
                  ],
                ),
                A2ZSettingsGroup(
                  icon: Icons.chat_bubble_outline_rounded,
                  title: 'المحادثات',
                  tiles: [
                    A2ZSettingsTile(
                      icon: Icons.forum_outlined,
                      title: 'استفسارات العملاء',
                      subtitle: 'رد على أسئلة عملاء المتجر فوراً',
                      onTap: () => onGoTab(2),
                    ),
                  ],
                ),
                A2ZSettingsGroup(
                  icon: Icons.payments_outlined,
                  title: 'النقدية',
                  subtitle: 'نقد الدرج المتوقع: ${Money.fmt(drawer, withSymbol: true)}',
                  tiles: [
                    A2ZSettingsTile(
                      icon: Icons.savings_outlined,
                      title: 'الإيداع البنكي',
                      subtitle: 'إيداع نقد المبيعات في بنك الأمانة ليُضاف إلى محفظة التاجر',
                      onTap: () => onGoTab(3),
                    ),
                  ],
                ),
                // v16.49: أدوات الخادم المتصلة — مرتجعات وفواتير ومسارات مراجعة الخادم
                A2ZSettingsGroup(
                  icon: Icons.cloud_done_outlined,
                  title: 'أدوات الخادم المتصلة',
                  subtitle: app.hasServerSession
                      ? 'مرتجعات الفواتير والاستفسارات ومرتجع النقد المودع والمحطات الخارجية'
                      : 'سجّل الدخول بحسابك المتصل لتفعيل أدوات الخادم',
                  tiles: [
                    A2ZSettingsTile(
                      icon: Icons.replay_rounded,
                      title: 'مركز المرتجعات',
                      subtitle: 'مرتجع نقدي/رقمي/مختلط ومتتبع بالموقع + احتجاز وتسليم النقد',
                      tint: A2Z.primaryOf(context),
                      onTap: app.hasServerSession ? () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ServerReturnsView())) : null,
                    ),
                    A2ZSettingsTile(
                      icon: Icons.receipt_long_outlined,
                      title: 'فواتير نقطة البيع',
                      subtitle: 'سجل الفواتير الصادرة عنك بسطورها ومرتجعاتها',
                      onTap: app.hasServerSession ? () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PosInvoicesView())) : null,
                    ),
                    A2ZSettingsTile(
                      icon: Icons.forum_outlined,
                      title: 'استفسارات الخادم',
                      subtitle: 'استفسارات زبائن فروعك بالخادم — رد وإغلاق',
                      onTap: app.hasServerSession ? () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PosInquiriesView())) : null,
                    ),
                    A2ZSettingsTile(
                      icon: Icons.savings_outlined,
                      title: 'مرتجع النقد المودع',
                      subtitle: 'طلبات المرتجع للفواتير المودعة: اعتماد وحجز وإقرار وإعادة مخزون',
                      onTap: app.hasServerSession ? () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PosDepositedCashView())) : null,
                    ),
                    A2ZSettingsTile(
                      icon: Icons.inventory_2_outlined,
                      title: 'خصم المخزون والمواقع',
                      subtitle: 'خصم كميات بعد بيع خارج السلة + قراءة توزيع المواقع',
                      onTap: app.hasServerSession ? () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PosStockConsumeView())) : null,
                    ),
                    A2ZSettingsTile(
                      icon: Icons.travel_explore_rounded,
                      title: 'التسليم المؤكد',
                      subtitle: 'موقع متتبع + تسعير مكتب التوصيل + الشراء المتتبع',
                      onTap: app.hasServerSession ? () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MarketTrackedLocationView())) : null,
                    ),
                    A2ZSettingsTile(
                      icon: Icons.cable_outlined,
                      title: 'نقاط البيع الخارجية',
                      subtitle: 'ربط محطات خارجية وصلاحيات فواتيرها والدفع الداخلي التجريبي',
                      onTap: app.hasServerSession ? () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ExternalPosView())) : null,
                    ),
                  ],
                ),
                A2ZCommonSettings(portalLabel: 'نقطة البيع'),
                const A2ZVersionFooter(),
              ],
            );
          },
        ),
      ],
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
      appBar: A2ZAppBar(
        title: 'استفسارات العملاء',
        actions: [
          // v16.18: دخول دردشات الزبائن — للكاشير ومن يمنحه المالك صلاحية الرد
          IconButton(
            tooltip: 'دردشات الزبائن',
            icon: const Icon(Icons.forum_outlined, size: 20),
            onPressed: () async {
              try {
                final stores = await app.repo.myStoresOf(app.me!.id);
                if (stores.isEmpty) {
                  if (context.mounted) toast(context, 'لا متجر مرتبط بحسابك', error: true);
                  return;
                }
                if (!context.mounted) return;
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => MerchantChatInboxView(storeId: stores.first.id, storeName: stores.first.name),
                  ),
                );
              } catch (_) {
                if (context.mounted) toast(context, 'تعذر فتح الدردشات', error: true);
              }
            },
          ),
        ],
      ),
      body: FutureBuilder<List<dynamic>>(
        future: Future.wait([
          app.repo.myStoresOf(app.me!.id),
        ]),
        builder: (ctx, snap) {
          if (snap.connectionState == ConnectionState.waiting && !snap.hasData) return const LoadingView();
          if (snap.hasError) return ErrorRetryCard(label: 'تعذر تحميل بيانات المتجر', onRetry: () => app.bump());
          final stores = snap.data![0] as List<Store>;
     if (stores.isEmpty) return const EmptyState(icon: '', title: 'لا متجر مرتبط بك');
          final store = stores.first;

          return FutureBuilder<List<StoreInquiry>>(
            future: app.repo.storeInquiries(storeId: store.id, status: filterStatus),
            builder: (ctx2, snapInq) {
              if (snapInq.connectionState == ConnectionState.waiting && !snapInq.hasData) return const LoadingView();
              if (snapInq.hasError) return ErrorRetryCard(label: 'تعذر تحميل الاستفسارات', onRetry: () => app.bump());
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
                          Icon(SectionHead.iconForEmoji('💬'), size: 28, color: A2Z.primaryOf(context)),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('استفسارات متجر ${store.name}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 15)),
                                const SizedBox(height: 2),
                                Text('رد على أسئلة العملاء فورياً لزيادة المبيعات ورضا الزبائن', style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 11)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    // v16.45 QA: فلاتر حالة الاستفسار كشرائح أفقية → قائمة منسدلة واحدة
                    // ('ALL' تمثل القيمة الفارغة null — نفس سلوك الاستعلام السابق تماماً)
                    DropdownButtonFormField<String>(
                      key: ValueKey('inquiries-status-${filterStatus ?? 'ALL'}'),
                      initialValue: filterStatus ?? 'ALL',
                      isExpanded: true,
                      borderRadius: BorderRadius.circular(14),
                      decoration: InputDecoration(
                        labelText: 'فلتر حالة الاستفسار',
                        prefixIcon: const Icon(Icons.filter_list_rounded, size: 18),
                        filled: true,
                        fillColor: A2Z.softBgOf(context),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      items: [
                        DropdownMenuItem(
                          value: 'ALL',
                          child: Row(children: [
                            const Icon(Icons.list_alt_rounded, size: 17),
                            const SizedBox(width: 8),
                            Expanded(child: Text('الكل')),
                          ]),
                        ),
                        DropdownMenuItem(
                          value: 'OPEN',
                          child: Row(children: [
                            const Icon(Icons.schedule_rounded, size: 17),
                            const SizedBox(width: 8),
                            Expanded(child: Text('بانتظار الرد')),
                          ]),
                        ),
                        DropdownMenuItem(
                          value: 'ANSWERED',
                          child: Row(children: [
                            const Icon(Icons.check_circle_outline_rounded, size: 17),
                            const SizedBox(width: 8),
                            Expanded(child: Text('تم الرد')),
                          ]),
                        ),
                      ],
                      onChanged: (v) {
                        if (v == null) return;
                        setState(() => filterStatus = v == 'ALL' ? null : v);
                      },
                    ),
                    const SizedBox(height: 14),
                    if (inqs.isEmpty)
           const EmptyState(icon: '', title: 'لا توجد استفسارات حالياً', sub: 'أي سؤال من عميل في السوق سيظهر هنا للرد الفوري'),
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
                                      child: Icon(SectionHead.iconForEmoji('👤'), size: 16, color: A2Z.primaryOf(context)),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(q.userName ?? 'عميل', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                                          Text(q.userPhone ?? '', style: TextStyle(fontSize: 11, color: A2Z.ink3Of(context))),
                                        ],
                                      ),
                                    ),
                                    StatusChip(
                                      q.status == 'ANSWERED' ? 'تم الرد' : (q.status == 'CLOSED' ? 'مغلق' : 'بانتظار الرد'),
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
                                    color: A2Z.softBgOf(context),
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
                                        Icon(SectionHead.iconForEmoji('💬'), size: 13, color: A2Z.primaryOf(context)),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text('ردك:', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 11, color: A2Z.okOf(context))),
                                              Text(q.reply!, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: A2Z.okOf(context))),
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
                                        // إغلاق الاستفسار ب تأكيد + تغذية راجعة (كان يُغلق بصمت)
                                        onPressed: () async {
                                          final confirmed = await A2ZDialogs.confirm(
                                            ctx2,
                                            title: 'إغلاق الاستفسار',
                                            message: 'سيُغلق استفسار ${q.userName ?? "العميل"} ولن يتمكن من متابعة السؤال.',
                                            confirmLabel: 'إغلاق الاستفسار',
                                            danger: true,
                                          );
                                          if (!confirmed || !ctx2.mounted) return;
                                          final res = await app.orders.closeStoreInquiry(inquiryId: q.id);
                                          if (!ctx2.mounted) return;
                                          toast(ctx2, res.message, error: !res.ok);
                                          if (res.ok) app.bump();
                                        },
                                        // هدف لمس ≥ 44dp (كان الزر مضغوطاً 32dp)
                                        style: OutlinedButton.styleFrom(minimumSize: const Size(64, 44)),
                                        child: const Text('إغلاق', style: TextStyle(fontSize: 12)),
                                      ),
                                    const SizedBox(width: 8),
                                    FilledButton.icon(
                                      onPressed: () => _replyDialog(context, app, q),
                                      style: FilledButton.styleFrom(minimumSize: const Size(64, 44)),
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
      barrierLabel: 'إغلاق',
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
              Text('الرد على استفسار ${q.userName ?? "العميل"}', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
              const SizedBox(height: 6),
              Text('سؤال العميل: "${q.message}"', style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context))),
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
        child: const Text('إرسال الرد للعميل'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
