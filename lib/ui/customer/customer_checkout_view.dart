// ============================================================
// A2Z HORIZON — شاشة إتمام الطلب والدفع متعدد الجيوب (Screen 32)
// مطابقة دقيقة 1:1 لـ CheckoutView في client-market.tsx
// حسابات القيد المزدوج الحقيقي 1101=2101، محدد الخريطة، ودعم العملات الثلاث
// ============================================================

import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/format.dart';
import '../../data/engine_orders.dart' as eo;
import '../../core/wallet_currency_prefs.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../common/geo_qr_views.dart';
import '../common/widgets.dart';
import 'customer_order_tracking_view.dart';
import 'payment_methods_page.dart';
import '../../ui/design/a2z_design.dart';

/// نصوص دلالية موحدة لأزرار تعديل كمية المنتج في السلة.
/// فصلها كدالة نقية يسمح باختبارها دون تشغيل تدفق الدفع أو الطلب.
String customerCartQuantitySemanticsLabel({
  required String productName,
  required bool increase,
}) {
  final name = productName.trim().isEmpty ? 'المنتج' : productName.trim();
  return '${increase ? 'زيادة' : 'تقليل'} كمية $name';
}

String customerCartQuantitySemanticsValue(int quantity) =>
    'الكمية الحالية ${quantity < 0 ? 0 : quantity}';

/// يختار تخطيط بند السلة العمودي عندما لا تتسع الشاشة لصف التفاصيل والتحكم.
bool customerCartUsesCompactItemLayout(double availableWidth) =>
    availableWidth < 380;

/// يميز تعذر تحميل السلة عن كونها فارغة فعلياً.
bool customerCartShouldShowLoadError({
  required bool isEmpty,
  required bool hasError,
}) => isEmpty && hasError;

/// وصف موحد لخيار قابل للاختيار في شاشة إتمام الطلب.
String customerCheckoutOptionSemanticsLabel({
  required String title,
  String? detail,
  required bool selected,
  required bool enabled,
}) {
  final parts = <String>[title.trim()];
  final extra = detail?.trim();
  if (extra != null && extra.isNotEmpty) parts.add(extra);
  parts.add(selected ? 'محدد' : 'غير محدد');
  if (!enabled) parts.add('غير متاح');
  return parts.where((part) => part.isNotEmpty).join('، ');
}

/// وصف واضح للجيب المحدد لقارئ الشاشة، ويضم العملة والرصيد.
String customerCheckoutPocketSemanticsLabel({
  required String pocketNumber,
  required String currency,
  required String balance,
}) =>
    'جيب ${pocketNumber.replaceFirst('POCKET_', '')}، $currency، الرصيد $balance';

/// صياغة موحدة لقارئ الشاشة لصفوف ملخص فاتورة السلة.
String customerCartSummarySemanticsLabel({
  required String title,
  required String value,
  String? detail,
}) {
  final parts = <String>[title.trim(), value.trim()];
  final extra = detail?.trim();
  if (extra != null && extra.isNotEmpty) parts.add(extra);
  return parts.where((part) => part.isNotEmpty).join('، ');
}

/// وصف موحد لحقول إيصال الطلب بعد نجاح الإرسال.
String customerOrderReceiptSemanticsLabel({
  required String title,
  required String value,
}) {
  final heading = title.trim();
  final content = value.trim();
  return [heading, content].where((part) => part.isNotEmpty).join('، ');
}

class CustomerCheckoutView extends StatefulWidget {
  final Store? store;

  const CustomerCheckoutView({super.key, this.store});

  @override
  State<CustomerCheckoutView> createState() => _CustomerCheckoutViewState();
}

class _CustomerCheckoutViewState extends State<CustomerCheckoutView> {
  List<Map<String, Object?>> _items = [];
  bool _loading = true;
  bool _itemsExpanded = false; // v16.40: بطاقة الأصناف مدمجة قابلة للتوسيع
  String _payMethod = 'DIGITAL'; // DIGITAL, CASH, OTHER
  String _fulfillmentType = 'DELIVERY'; // DELIVERY, PICKUP, DINE_IN
  String _deliveryMode =
      'MERCHANT_DELIVERY'; // MERCHANT_DELIVERY | PLATFORM_DELIVERY | SELF_SHOPPING
  List<DeliveryOffice> _deliveryOffices = [];
  // v16.31 (طلب العميل): مناطق توصيل المتجر — الرسوم وحد الطلب المجاني
  // والوقت التقريبي لكل منطقة يحددها التاجر من إعدادات التوصيل
  List<DeliveryZone> _deliveryZones = [];
  DeliveryZone? _selectedZone;
  DeliveryOffice? _selectedOffice;
  bool _multiStoreCart = false;
  final TextEditingController _payerNameCtrl = TextEditingController();
  final TextEditingController _addressCtrl = TextEditingController();
  final TextEditingController _couponCtrl = TextEditingController();

  Pocket? _selectedPocket;
  List<Pocket> _cashPockets = [];
  Map<String, dynamic>? _previewData;
  bool _reviewing = false;
  bool _submitting = false;
  String? _error;
  // v16.20 — رسالة كود الخصم (تظهر منفصلة عن أخطاء الدفع كما في الخادم)
  String? _couponError;

  // النظام المالي الموسع (REQ العميل 2/12):
  // وسائل الدفع المضافة + الدفع المباشر + سلة الإهداء + القسيمة
  final TextEditingController _voucherCtrl = TextEditingController();
  List<PaymentMethod> _paymentMethods = [];
  PaymentMethod? _selectedPm; // وسيلة الدفع المختارة (محفظة/بنك)
  int? _directPayId; // نية الدفع المباشر بعد إثبات الوصول
  String? _directPayNumber; // رقم العملية DP-xxxx للعرض
  String? _directPayCode; // رمز التأكيد الذي أدخله المستخدم
  // v16.9.7 (REQ العميل): الدفع الفوري من محفظة مرتبطة — نجاح أمر التحويل
  bool _instantPaid = false;
  String? _instantPaidRef;
  List<GiftBasket> _giftBaskets = [];
  GiftBasket? _selectedGift;

  // الخريطة والموقع — لا إحداثيات مفترضة: تُملأ فقط عندما يحدد المستخدم موقعه
  double? _deliveryLat;
  double? _deliveryLng;

  // نتيجة نجاح الطلب
  Order? _completedOrder;

  // v16.52.1 (تحقيق فرق 1,300): الطلب متعدد المتاجر ينشئ طلباً لكل متجر —
  // الإيصال كان يعرض الطلب الأول فقط (إجماليه + أجرته) فيظهر للعميل مبلغ
  // أقل مما خُصم فعلاً. الآن تُحفظ كل الطلبات والمجموع الكلي من المحرك.
  List<Order> _completedAllOrders = const [];
  int _completedGrandTotal = 0;

  // v16.18: أجرة التوصيل من إعدادات القاعدة — تُقرأ عند فتح الدفع بدل الثابت
  int? _deliveryFeeSetting;

  @override
  void initState() {
    super.initState();
    _loadCart();
    // v16.21: إفراغ خانة الكود يمسح خطأه فوراً — لا يبقى الخطأ بعد تصحيح الخانة
    _couponCtrl.addListener(() {
      if (_couponCtrl.text.trim().isEmpty && _couponError != null && mounted) {
        setState(() => _couponError = null);
      }
    });
  }

  @override
  void dispose() {
    _payerNameCtrl.dispose();
    _addressCtrl.dispose();
    _couponCtrl.dispose();
    _voucherCtrl.dispose();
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

    try {
      final list = await app.orders.cartDetailed(me.id);
      // v16.18: أجرة التوصيل من القاعدة (delivery_fee) — التعديل من الإدارة يسري فوراً
      try {
        final s = await app.repo.settingsMap();
        _deliveryFeeSetting = int.tryParse(s['delivery_fee'] ?? '');
      } catch (_) {}
      final pockets = await app.repo.pockets(me.id);
      // v16.9.7 (REQ العميل): عملاتك الرئيسية المخصصة فقط — المفعّلة للدفع أولاً
      final allCash = pockets
          .where((p) => p.currency != null && p.pocketNumber != 'POCKET_4')
          .toList();
      final orderedCodes = WalletCurrencyPrefs.filterAssignedOrAll([
        for (final p in allCash) p.currency!,
      ], activeFirst: true).toSet().toList();
      final cash = [
        for (final c in orderedCodes) ...allCash.where((p) => p.currency == c),
      ];

      Pocket? initialPocket;
      if (cash.isNotEmpty) {
        // الأولوية للعملة المفعّلة للدفع (ترتيب العملات المخصصة) ثم الأول
        initialPocket = cash.firstWhere(
          (p) => WalletCurrencyPrefs.payable(p.currency!),
          orElse: () => cash.first,
        );
      }

      final savedAddrs = await app.repo.savedAddresses(me.id);
      if (savedAddrs.isNotEmpty) {
        final def = savedAddrs.firstWhere(
          (a) => a.isDefault,
          orElse: () => savedAddrs.first,
        );
        final formatted =
            '${def.city} — ${def.street}${def.details.isNotEmpty ? " — ${def.details}" : ""}';
        _addressCtrl.text = formatted;
      }

      // وسائل الدفع المضافة + سلات الإهداء المستلمة + مكاتب توصيل المنصة
      // v16.28 إصلاح جوهري: كانت try واحدة تجمع الثلاثة — أي فشل في أولها
      // (كان listPaymentMethods يرمي لاستعلام بلا whereArgs) يُسقط تحميل
      // مكاتب التوصيل كلها فلا تظهر في الدفع أبداً. الآن كل مصدر مستقل.
      List<PaymentMethod> pms = [];
      List<GiftBasket> gifts = [];
      List<DeliveryOffice> offices = [];
      try {
        pms = await app.fin.listPaymentMethods(me.id);
      } catch (_) {}
      try {
        gifts = (await app.fin.myGiftBaskets(
          me.id,
        )).where((g) => g.usable).toList();
      } catch (_) {}
      try {
        offices = await app.repo.deliveryOffices(activeOnly: true);
      } catch (_) {}
      final storeIds = list
          .map((e) => (e['storeId'] as int?) ?? 0)
          .where((id) => id > 0)
          .toSet();
      final isMulti = storeIds.length > 1;
      // v16.31: مناطق توصيل المتجر (إن حددها التاجر) — لطلب متجر واحد:
      // متجر الشاشة إن فُتحت منه، أو متجر السلة عند القدوم من السوق
      List<DeliveryZone> zones = [];
      final zoneStoreId =
          widget.store?.id ??
          (isMulti ? null : (storeIds.isEmpty ? null : storeIds.first));
      if (zoneStoreId != null) {
        try {
          zones = await app.repo.deliveryZones(zoneStoreId, activeOnly: true);
        } catch (_) {}
      }
      String resolvedMode = isMulti ? 'PLATFORM_DELIVERY' : app.shoppingMode;
      if (resolvedMode == 'SELF_SHOPPING') {
        _fulfillmentType = 'PICKUP';
      }
      DeliveryOffice? initialOffice;
      if (offices.isNotEmpty) {
        initialOffice =
            offices
                .where((o) => o.id == app.selectedDeliveryOfficeId)
                .firstOrNull ??
            offices.first;
      }

      if (!mounted) return;
      setState(() {
        _items = list;
        _cashPockets = cash;
        _selectedPocket = initialPocket;
        _paymentMethods = pms;
        _giftBaskets = gifts;
        _deliveryOffices = offices;
        _selectedOffice = initialOffice;
        _deliveryZones = zones;
        _selectedZone = zones.isNotEmpty ? zones.first : null;
        _multiStoreCart = isMulti;
        _deliveryMode = resolvedMode;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _items = [];
        _cashPockets = [];
        _loading = false;
        _error = _friendly(e);
      });
    }
  }

  int get _subtotalYer {
    int s = 0;
    for (final it in _items) {
      s += _lineTotal(it);
    }
    return s;
  }

  /// إصلاح تدقيق: سعر السطر = السعر الفعلي الذي سيحاسبه المحرك (عرض فعّال إن
  /// وُجد وإلا السعر الأساسي) × الكمية — كان السعر الأساسي فقط يخالف المحاسبة
  int _lineTotal(Map<String, Object?> it) {
    final p = (it['effPrice'] as int?) ?? (it['price'] as int?) ?? 0;
    final q = (it['qty'] as int?) ?? 0;
    return p * q;
  }

  /// v16.19 (تدقيق): نوع الطلب كما يُخزَّن في القاعدة — «استلام سفري» الشاشة
  /// هو TAKEAWAY (الاسم الذي تعرضه لوحة التاجر ونقطة البيع)
  String get _orderType {
    if (_deliveryMode == 'SELF_SHOPPING') return 'TAKEAWAY';
    return switch (_fulfillmentType) {
      'PICKUP' => 'TAKEAWAY',
      'DINE_IN' => 'DINE_IN',
      _ => 'DELIVERY',
    };
  }

  int get _deliveryFeeYer {
    if (_deliveryMode == 'SELF_SHOPPING' || _orderType != 'DELIVERY') return 0;
    if (_deliveryMode == 'PLATFORM_DELIVERY') {
      return _selectedOffice?.fee ?? _deliveryFeeSetting ?? 100000;
    }
    // نفس قاعدة المحرك: حدّ التوصيل المجاني يقارَن بالمجموع بعد الخصم
    final afterDiscount =
        _subtotalYer - ((_previewData?['discount'] as int?) ?? 0);
    // v16.31: للمنطقة رسومها وحدّها المجاني — تتقدم على إعداد المتجر العام
    if (_selectedZone != null) {
      final z = _selectedZone!;
      if (z.minFree > 0 && afterDiscount >= z.minFree) return 0;
      return z.fee;
    }
    if (widget.store != null &&
        widget.store!.minFreeDelivery > 0 &&
        afterDiscount >= widget.store!.minFreeDelivery) {
      return 0;
    }
    // v16.18: أجرة التوصيل من إعدادات القاعدة (delivery_fee) — لا ثابت في التطبيق
    return _deliveryFeeSetting ?? 100000;
  }

  /// v16.31: الوقت التقريبي للتوصيل حسب المنطقة (0 = غير محدد)
  int get _deliveryEtaMinutes => _selectedZone?.etaMinutes ?? 0;

  int get _totalYer =>
      _subtotalYer +
      _deliveryFeeYer -
      ((_previewData?['discount'] as int?) ?? 0);

  /// v16.18: تعديل كمية صنف من داخل السلة (+ / −) — «أكثر الزبائن يقرر عند الدفع زيادة أو إنقاص الكمية»
  Future<void> _changeCartQty(Map<String, Object?> it, int delta) async {
    final app = context.read<AppState>();
    if (app.me == null) return;
    final pid = (it['productId'] as int?) ?? 0;
    final vid = (it['variantId'] as int?) ?? 0;
    final cid = (it['cartId'] as int?) ?? 0;
    final cur = (it['qty'] as int?) ?? 0;
    final next = cur + delta;
    if (next < 0) return;
    try {
      await app.orders.setCartQty(
        app.me!.id,
        pid,
        next,
        variantId: vid,
        cartId: cid,
      );
      final list = await app.orders.cartDetailed(app.me!.id);
      if (!mounted) return;
      final storeIds = list
          .map((e) => (e['storeId'] as int?) ?? 0)
          .where((id) => id > 0)
          .toSet();
      final isMulti = storeIds.length > 1;
      setState(() {
        _items = list;
        _multiStoreCart = isMulti;
        if (isMulti) {
          _deliveryMode = 'PLATFORM_DELIVERY';
          _fulfillmentType = 'DELIVERY';
        }
        // تغيّرت السلة بعد المعاينة → الفاتورة المعروضة لم تعد صحيحة
        _previewData = null;
        _reviewing = false;
      });
      app.bump();
      if (next == 0) toast(context, 'أُزيل الصنف من السلة');
    } catch (e) {
      if (!mounted) return;
      // رسالة المخزون الواضحة من المحرك (مثلاً: الكمية تتجاوز المخزون المتاح)
      toast(context, e.toString(), error: true);
    }
  }

  /// v16.50 (طلب العميل): مصغّرة صورة المنتج لبند السلة — أولوية لصورة
  /// الخيار المحدد ثم صور المنتج (الرئيسية ثم الملتقطة) ثم إيموجي المنتج.
  Widget? _cartProductThumb(BuildContext context, Map<String, Object?> it) {
    final variantImage = (it['variantImage'] as String?) ?? '';
    final productImage = (it['productImage'] as String?) ?? '';
    String src = variantImage;
    if (src.isEmpty) {
      final imagesJson = (it['productImagesJson'] as String?) ?? '';
      if (imagesJson.trim().isNotEmpty) {
        try {
          final list = (jsonDecode(imagesJson) as List).cast<String>();
          if (list.isNotEmpty) src = list.first;
        } catch (_) {}
      }
    }
    if (src.isEmpty) src = productImage;

    const size = 46.0;
    Widget? img;
    if (src.startsWith('data:')) {
      try {
        final b64 = src.substring(src.indexOf(',') + 1);
        img = Image.memory(
          base64Decode(b64),
          width: size,
          height: size,
          fit: BoxFit.cover,
          gaplessPlayback: true,
          errorBuilder: (_, __, ___) => const SizedBox.shrink(),
        );
      } catch (_) {
        img = null;
      }
    } else if (src.startsWith('http')) {
      img = Image.network(
        src,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
      );
    } else if (src.isNotEmpty) {
      img = Image.asset(
        src,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
      );
    }

    final emoji = (it['emoji'] as String?) ?? '';
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: A2Z.softBgOf(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: A2Z.lineOf(context)),
      ),
      child: img ??
          Center(
            child: Text(
              emoji.isNotEmpty ? emoji : '🛒',
              style: const TextStyle(fontSize: 18),
            ),
          ),
    );
  }

  Widget _cartQtyStepper(int q, Map<String, Object?> it) {
    return Container(
      decoration: BoxDecoration(
        color: A2Z.bgOf(context),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: A2Z.lineOf(context)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // أزرار الكمية: تسمية وصول (tooltip) + هدف لمس 34 بدل 26 بلا تسمية
          Semantics(
            button: true,
            label: customerCartQuantitySemanticsLabel(
              productName: (it['name'] as String?) ?? '',
              increase: false,
            ),
            value: customerCartQuantitySemanticsValue(q),
            hint: 'اضغط لتقليل عدد القطع في السلة',
            onTap: () => _changeCartQty(it, -1),
            child: ExcludeSemantics(
              child: IconButton(
                tooltip: 'تقليل الكمية',
                onPressed: () => _changeCartQty(it, -1),
                icon: const Icon(Icons.remove_rounded, size: 16),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(
                  width: 44,
                  height: 44,
                ),
                style: IconButton.styleFrom(
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ),
          ),
          SizedBox(
            width: 30,
            child: Text(
              '$q',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: A2Z.inkOf(context),
              ),
            ),
          ),
          Semantics(
            button: true,
            label: customerCartQuantitySemanticsLabel(
              productName: (it['name'] as String?) ?? '',
              increase: true,
            ),
            value: customerCartQuantitySemanticsValue(q),
            hint: 'اضغط لزيادة عدد القطع في السلة',
            onTap: () => _changeCartQty(it, 1),
            child: ExcludeSemantics(
              child: IconButton(
                tooltip: 'زيادة الكمية',
                onPressed: () => _changeCartQty(it, 1),
                icon: Icon(
                  Icons.add_rounded,
                  size: 16,
                  color: A2Z.okOf(context),
                ),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(
                  width: 44,
                  height: 44,
                ),
                style: IconButton.styleFrom(
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// رسالة خطأ مفهومة للمستخدم بدل نص الاستثناء التقني
  String _friendly(Object e) {
    final raw = e
        .toString()
        .replaceFirst(RegExp(r'^\w*Exception:\s*'), '')
        .trim();
    if (raw.isEmpty) return 'تعذر إتمام العملية — حاول مرة أخرى';
    final hasArabic = RegExp(r'[\u0600-\u06FF]').hasMatch(raw);
    return hasArabic
        ? raw
        : 'تعذر إتمام العملية — تحقق من اتصالك وحاول مرة أخرى';
  }

  /// تحقق من اكتمال البيانات قبل المراجعة/الإرسال — رسائل واضحة بدل فشل صامت
  String? _validate() {
    if (_items.isEmpty) return 'سلتك فارغة — أضف أصنافاً أولاً';
    if (_deliveryMode == 'PLATFORM_DELIVERY' &&
        _deliveryOffices.isNotEmpty &&
        _selectedOffice == null) {
      return 'اختر مكتب توصيل المنصة المعتمد لإتمام الطلب';
    }
    if (_multiStoreCart && _payMethod != 'DIGITAL' && _payMethod != 'CASH') {
      return 'الطلبات متعددة المتاجر عبر مكاتب المنصة تدعم الدفع من المحفظة أو نقداً عند الاستلام';
    }
    if (_orderType == 'DELIVERY' &&
        _deliveryMode != 'SELF_SHOPPING' &&
        _addressCtrl.text.trim().length < 6) {
      return 'أدخل عنوان التوصيل بالتفصيل (المدينة — الحي — الشارع)';
    }
    if (_payMethod == 'DIGITAL' && _selectedPocket == null) {
      return 'لا يوجد جيب نشط للدفع — اشحن محفظتك أو اختر الدفع نقداً';
    }
    if ((_payMethod == 'EWALLET' || _payMethod == 'BANK') &&
        _selectedPm == null) {
      return _payMethod == 'EWALLET'
          ? 'اختر محفظتك الإلكترونية أو أضفها أولاً'
          : 'اختر حسابك البنكي أو أضفه أولاً';
    }
    if ((_payMethod == 'EWALLET' || _payMethod == 'BANK') &&
        _directPayId == null) {
      return 'أكمل خطوات الدفع المباشر: ودّع إلى حساب المنصة وأدخل رمز التأكيد الواصل إلى هاتفك';
    }
    if (_payMethod == 'GIFT' && _selectedGift == null) {
      return 'اختر سلة الإهداء المراد الدفع منها';
    }
    if (_payMethod == 'VOUCHER' && _voucherCtrl.text.trim().isEmpty) {
      return 'أدخل رمز القسيمة';
    }
    if (_payMethod == 'VOUCHER' && _selectedPocket == null) {
      return 'اختر الجيب الذي سيغطي الباقي بعد القسيمة';
    }
    return null;
  }

  Future<void> _runReview() async {
    final app = context.read<AppState>();
    final problem = _validate();
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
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
      // ملاحظة معمارية: الطلب يُنفَّذ على محرك الجهاز (أوفلاين-أولاً). مسار
      // «الخادم أولاً» السابق كان يعتمد سلة الخادم التي لا تُزامَن مع سلة
      // الجهاز (معرّفات الأصناف مختلفة) فكان يفشل دائماً برسالة «السلة فارغة»
      // ويسقط صامتاً — حُذف لأنه كان يضيف مهلة انتظار بلا وظيفة.
      final res = await app.orders.previewCheckout(
        userId: me.id,
        pocketId: _payMethod == 'DIGITAL' ? _selectedPocket?.id : null,
        paymentMethod: _payMethod == 'CASH' ? 'CASH' : 'WALLET',
        couponCode: _couponCtrl.text.trim().isNotEmpty
            ? _couponCtrl.text.trim()
            : null,
        orderType: _orderType,
        deliveryMode: _deliveryMode,
        // v16.31: منطقة التوصيل المختارة — رسومها تُحتسب في المعاينة
        deliveryZoneId: _deliveryMode == 'MERCHANT_DELIVERY'
            ? _selectedZone?.id
            : null,
        deliveryOfficeId: _deliveryMode == 'PLATFORM_DELIVERY'
            ? _selectedOffice?.id
            : null,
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
        _couponError = res['couponError'] as String?;
        _reviewing = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = _friendly(e);
        _reviewing = false;
      });
    }
  }

  Future<void> _submitOrder() async {
    final app = context.read<AppState>();
    // إصلاح تدقيق: ضغطتان سريعتان على «تأكيد الطلب» يجب ألا تنشئا طلبين
    if (_submitting) return;
    // v16.21 (اختبار UI): كود خصم غير صالح متبقٍّ في الخانة كان يحجب التأكيد
    // بصمت — الآن رسالة واضحة تلفت النظر إلى الخانة قبل المحاولة
    if (_couponCtrl.text.trim().isNotEmpty && _couponError != null) {
      toast(
        context,
        'كود الخصم غير صالح — أفرغ الخانة أو صحّح الكود ثم أعد التأكيد',
        error: true,
      );
      return;
    }
    final problem = _validate();
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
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
      // الطلب يُنفَّذ على محرك الجهاز (انظر الملاحظة في _runReview)
      final String serverPayMethod = switch (_payMethod) {
        'CASH' => 'CASH',
        'EWALLET' => 'EWALLET',
        'BANK' => 'BANK',
        'GIFT' => 'GIFT',
        'VOUCHER' => 'VOUCHER',
        _ => 'WALLET',
      };
      final res = await app.orders.checkout(
        userId: me.id,
        pocketId: (_payMethod == 'DIGITAL' || _payMethod == 'VOUCHER')
            ? _selectedPocket?.id
            : null,
        paymentMethod: serverPayMethod,
        couponCode: _couponCtrl.text.trim().isNotEmpty
            ? _couponCtrl.text.trim()
            : null,
        orderType: _orderType,
        deliveryMode: _deliveryMode,
        deliveryOfficeId: _deliveryMode == 'PLATFORM_DELIVERY'
            ? _selectedOffice?.id
            : null,
        // v16.31: منطقة التوصيل — الرسوم وحد الطلب المجاني من المنطقة نفسها
        deliveryZoneId: _deliveryMode == 'MERCHANT_DELIVERY'
            ? _selectedZone?.id
            : null,
        address: _deliveryMode == 'SELF_SHOPPING'
            ? 'تسوق ذاتي داخل المتجر'
            : _addressCtrl.text.trim(),
        deliveryLat: _deliveryLat,
        deliveryLng: _deliveryLng,
        directPayId: _directPayId,
        directPayCode: _directPayCode,
        giftBasketId: _selectedGift?.id,
        voucherCode: _voucherCtrl.text.trim().isNotEmpty
            ? _voucherCtrl.text.trim()
            : null,
        note:
            '${_deliveryMode == "SELF_SHOPPING"
                    ? "[تسوق ذاتي] "
                    : _deliveryMode == "PLATFORM_DELIVERY"
                    ? "[مكتب توصيل: ${_selectedOffice?.name ?? "المنصة"}] "
                    : _selectedZone != null
                    ? "[منطقة توصيل: ${_selectedZone!.name}] "
                    : ""}${_fulfillmentType == "PICKUP"
                    ? "[استلام سفري] "
                    : _fulfillmentType == "DINE_IN"
                    ? "[حجز محلي] "
                    : "[توصيل] "}${_payMethod == "OTHER" ? "الدافع: ${_payerNameCtrl.text.trim()}" : ""}'
                .trim(),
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
        throw Exception(
          res.message.isNotEmpty ? res.message : 'تعذر تحميل بيانات الطلب',
        );
      }
      setState(() {
        _completedOrder = ord;
        _completedAllOrders = (d is Map && d['orders'] is List)
            ? (d['orders'] as List).whereType<Order>().toList()
            : [if (ord != null) ord];
        _completedGrandTotal = _paidGrandTotal(d, ord);
        _submitting = false;
      });
      app.bump();
        // v16.53.0 (موافقة العميل): رفع الطلب للخادم — يراه التاجر والكابتن من أي جهاز
        unawaited(app.syncOrdersUp(_completedAllOrders).then((ok) {
          if (ok) app.bump();
        }));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = _friendly(e);
        _submitting = false;
      });
    }
  }

  /// المبلغ المدفوع فعلاً — لعقدَي المحرك المختلفين:
  /// • متاجر متعددة: `total` كلي شامل أجرة المكتب (أول طلب يحملها).
  /// • متجر واحد: `total` قيمة الأصناف بعد الخصم والأجرة في `deliveryFee` وحدها.
  /// v16.53.1 (كشفه اختبار C3): قراءة `total` وحده كانت تُسقط الأجرة من الإيصال.
  static int _paidGrandTotal(dynamic d, Order? ord) {
    if (d is Map && d['orders'] is List) return (d['total'] as int?) ?? 0;
    final o = ord;
    if (o == null) return 0;
    // merge(v16.53.1 ← main v16.51): رسم منصة التوصيل 0.5% على العميل يُخصم مع
    // الطلب (يُحسب لحظياً بلا عمود مخزّن) — الإيصال يعرض ما خُصم فعلاً.
    final platformFee = eo.customerDeliveryPlatformFee(o.total,
        isDelivery: o.orderType == 'DELIVERY' && o.deliveryMode != 'SELF_SHOPPING');
    return o.total + o.deliveryFee + platformFee;
  }

  void _openMapPicker() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => A2ZMapPickerSheet(
        initialLat: _deliveryLat,
        initialLng: _deliveryLng,
        onConfirm: (loc) {
          setState(() {
            _deliveryLat = loc.lat;
            _deliveryLng = loc.lng;
            _previewData = null;
            _error = null;
          });
        },
      ),
    );
  }

  Widget _buildCartLoadError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.cloud_off_rounded,
              size: 64,
              color: A2Z.destructiveOf(context),
            ),
            const SizedBox(height: 16),
            Text(
              'تعذر تحميل السلة',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: A2Z.inkOf(context),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _error ?? 'تحقق من اتصالك ثم حاول مرة أخرى',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: A2Z.ink3Of(context)),
            ),
            const SizedBox(height: 18),
            ElevatedButton.icon(
              onPressed: _loadCart,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('إعادة المحاولة'),
            ),
          ],
        ),
      ),
    );
  }

  /// v16.40: وسيلة الدفع (محفظة إلكترونية أو حساب بنكي) في قائمة منسدلة.
  Widget _paymentInstrumentDropdown() {
    final methods = _paymentMethods
        .where(
          (m) =>
              _payMethod == 'EWALLET' ? m.kind == 'EWALLET' : m.kind == 'BANK',
        )
        .toList();
    return Semantics(
      container: true,
      label: _payMethod == 'EWALLET'
          ? 'محفظتك الإلكترونية'
          : 'حسابك البنكي',
      child: DropdownButtonFormField<int>(
        key: ValueKey('pm-${_selectedPm?.id}'),
        initialValue: _selectedPm?.id,
        isExpanded: true,
        borderRadius: BorderRadius.circular(14),
        decoration: InputDecoration(
          labelText: _payMethod == 'EWALLET'
              ? 'اختر المحفظة الإلكترونية'
              : 'اختر الحساب البنكي',
          filled: true,
          fillColor: A2Z.softBgOf(context),
          prefixIcon: Icon(
            _payMethod == 'EWALLET'
                ? Icons.account_balance_wallet_rounded
                : Icons.account_balance_rounded,
            size: 20,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        items: [
          for (final m in methods)
            DropdownMenuItem<int>(
              value: m.id,
              child: Text(
                '${m.providerName} • ${m.maskedNumber}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: A2Z.inkOf(context),
                ),
              ),
            ),
        ],
        onChanged: (v) {
          final m = methods.where((x) => x.id == v).firstOrNull;
          if (m == null) return;
          setState(() {
            _selectedPm = m;
            _directPayId = null;
            _directPayCode = null;
            _directPayNumber = null;
            _instantPaid = false;
            _instantPaidRef = null;
            _previewData = null;
          });
        },
      ),
    );
  }

  /// v16.40: سلة الإهداء في قائمة منسدلة.
  Widget _giftBasketDropdown() {
    return Semantics(
      container: true,
      label: 'سلة الإهداء',
      child: DropdownButtonFormField<int>(
        key: ValueKey('gift-${_selectedGift?.id}'),
        initialValue: _selectedGift?.id,
        isExpanded: true,
        borderRadius: BorderRadius.circular(14),
        decoration: InputDecoration(
          labelText: 'اختر سلة الإهداء',
          filled: true,
          fillColor: A2Z.softBgOf(context),
          prefixIcon: const Icon(Icons.card_giftcard_rounded, size: 20),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        items: [
          for (final g in _giftBaskets)
            DropdownMenuItem<int>(
              value: g.id,
              child: Text(
                '${g.giftNumber} • متبقي ${Money.fmt(g.remaining)} ر.ي',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: A2Z.inkOf(context),
                ),
              ),
            ),
        ],
        onChanged: (v) {
          final g = _giftBaskets.where((x) => x.id == v).firstOrNull;
          if (g == null) return;
          setState(() {
            _selectedGift = g;
            _previewData = null;
          });
        },
      ),
    );
  }

  /// v16.40: آلية الشراء والتوصيل في قائمة منسدلة — بدل صفوف راديو.
  Widget _deliveryModeDropdown() {
    const defs = [
      (
        'MERCHANT_DELIVERY',
        'توصيل التاجر المباشر',
        'متجر واحد فقط',
        Icons.storefront_rounded,
      ),
      (
        'PLATFORM_DELIVERY',
        'مكاتب توصيل المنصة',
        'عدة متاجر معاً',
        Icons.delivery_dining_rounded,
      ),
      (
        'SELF_SHOPPING',
        'تسوق ذاتي داخل المتجر',
        '0 ر.ي رسوم توصيل',
        Icons.qr_code_scanner_rounded,
      ),
    ];
    return Semantics(
      container: true,
      label: 'آلية الشراء والتوصيل',
      child: DropdownButtonFormField<String>(
        key: ValueKey('delivery-mode-$_deliveryMode'),
        initialValue: _deliveryMode,
        isExpanded: true,
        borderRadius: BorderRadius.circular(14),
        decoration: InputDecoration(
          labelText: 'آلية الشراء والتوصيل',
          filled: true,
          fillColor: A2Z.softBgOf(context),
          prefixIcon: const Icon(Icons.local_shipping_outlined, size: 20),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        items: [
          for (final (mode, title, sub, icon) in defs)
            DropdownMenuItem<String>(
              value: mode,
              // خيارا التاجر والشراء الذاتي معطّلان لسلة متعددة المتاجر
              enabled: !(mode != 'PLATFORM_DELIVERY' && _multiStoreCart),
              child: Row(
                children: [
                  Icon(icon, size: 17, color: A2Z.ink3Of(context)),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      '$title • $sub',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: A2Z.inkOf(context),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
        onChanged: (v) {
          if (v == null) return;
          context.read<AppState>().setShoppingMode(v);
          setState(() {
            _deliveryMode = v;
            if (v == 'SELF_SHOPPING') {
              _fulfillmentType = 'PICKUP';
            } else if (_fulfillmentType == 'PICKUP' &&
                v == 'PLATFORM_DELIVERY') {
              _fulfillmentType = 'DELIVERY';
            }
            _previewData = null;
          });
        },
      ),
    );
  }

  /// v16.40: قائمة استلام/تنفيذ الطلب المنسدلة (توصيل للموقع/استلام سفري/حجز محلي)
  /// — تحل محل صفوف الراديو الأفقية/الرأسية القديمة.
  Widget _fulfillmentDropdown() {
    const defs = [
      ('DELIVERY', 'توصيل للموقع', 'عبر الكابتن', Icons.delivery_dining_rounded),
      ('PICKUP', 'استلام سفري', 'بدون رسوم', Icons.shopping_bag_outlined),
      ('DINE_IN', 'حجز محلي', 'طاولة بالمتجر', Icons.table_restaurant_rounded),
    ];
    return Semantics(
      container: true,
      label: 'طريقة استلام وتنفيذ الطلب',
      child: DropdownButtonFormField<String>(
        key: ValueKey('fulfillment-$_fulfillmentType'),
        initialValue: _fulfillmentType,
        isExpanded: true,
        borderRadius: BorderRadius.circular(14),
        decoration: InputDecoration(
          labelText: 'طريقة الاستلام وتنفيذ الطلب',
          filled: true,
          fillColor: A2Z.softBgOf(context),
          prefixIcon: const Icon(Icons.delivery_dining_rounded, size: 20),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        items: [
          for (final (id, title, sub, icon) in defs)
            DropdownMenuItem<String>(
              value: id,
              child: Row(
                children: [
                  Icon(icon, size: 17, color: A2Z.ink3Of(context)),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      '$title • $sub',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: A2Z.inkOf(context),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
        onChanged: (v) {
          if (v == null) return;
          setState(() {
            _fulfillmentType = v;
            _previewData = null;
          });
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: LoadingView()));
    }

    if (_completedOrder != null) {
      return _buildSuccessScreen();
    }

    return Scaffold(
      // v16.9.12 (REQ العميل): صفحة السلة كانت بثيم قديم (شريط كحلي ثابت
      // وألوان فاتحة ثابتة تنكسر بالوضع الليلي) — الآن كل الألوان من الثيم
      appBar: AppBar(
        title: const Text(
          'إتمام الطلب والدفع',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      body:
          customerCartShouldShowLoadError(
            isEmpty: _items.isEmpty,
            hasError: _error != null,
          )
          ? _buildCartLoadError()
          : _items.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.shopping_cart_outlined,
                      size: 72,
                      color: A2Z.mutedOf(context),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'سلة التسوق فارغة',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: A2Z.inkOf(context),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'تصفح أصناف المتجر وأضف ما ترغب به لإتمام الشراء',
                      style: TextStyle(
                        fontSize: 12,
                        color: A2Z.ink3Of(context),
                      ),
                    ),
                    const SizedBox(height: 20),
                    ElevatedButton(
                      onPressed: () => Navigator.pop(context),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: A2Z.primaryOf(context),
                        foregroundColor: Theme.of(
                          context,
                        ).colorScheme.onPrimary,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 12,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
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
                      color: A2Z.surfaceOf(context),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: A2Z.lineOf(context)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // v16.40 (بلاغ العميل «الطلب يظهر بشكل صغير بجانب اسم
                        // الطلب»): الترويسة تعرض ملخصاً مدمجاً (المبلغ) بجانب
                        // اسم الطلب مع زر توسيع/طي التفاصيل — التفاصيل الكاملة
                        // (الأسطر والكميات) مطوية افتراضياً لتوفر مساحة الشاشة.
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Flexible(
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.receipt_long,
                                    color: A2Z.royalBlue,
                                    size: 20,
                                  ),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Text(
                                      'أصناف الطلب (${_items.length})',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 15,
                                        color: A2Z.inkOf(context),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: A2Z.commerceSoftOf(context),
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: Text(
                                      '${Money.fmt(_subtotalYer)} ر.ي',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: A2Z.commerceOf(context),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (widget.store != null)
                                  Padding(
                                    padding: const EdgeInsetsDirectional.only(
                                      end: 4,
                                    ),
                                    child: Text(
                                      widget.store!.name,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: A2Z.ink3Of(context),
                                      ),
                                    ),
                                  ),
                                IconButton(
                                  tooltip: _itemsExpanded
                                      ? 'إخفاء تفاصيل الأصناف'
                                      : 'عرض تفاصيل الأصناف',
                                  icon: Icon(
                                    _itemsExpanded
                                        ? Icons.expand_less_rounded
                                        : Icons.expand_more_rounded,
                                    size: 20,
                                    color: A2Z.ink3Of(context),
                                  ),
                                  onPressed: () => setState(
                                    () => _itemsExpanded = !_itemsExpanded,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        const Divider(height: 24),
                        // v16.40: تفاصيل الأصناف تظهر عند التوسيع فقط
                        if (_itemsExpanded) ..._items.map((it) {
                          final p = (it['price'] as int?) ?? 0;
                          final q = (it['qty'] as int?) ?? 0;
                          // v16.11: المنتجات بخطوة زيادة (نص نفر) تُعرض بوحدتها الحقيقية
                          final step =
                              ((it['unitStep'] ?? 1) as num?)?.toDouble() ??
                              1.0;
                          final unit = (it['unit'] as String?) ?? '';
                          final qtyText =
                              step > 0 && step != 1.0 && unit.isNotEmpty
                              ? '$q (${"${q * step}".endsWith(".0") ? (q * step).round() : q * step} $unit)'
                              : '$q';
                          // v16.12: أمر الزبون الكتابي/الصوتي يظهر مع بند السلة
                          final itemNote =
                              ((it['note'] ?? '') as String?) ?? '';
                          final itemDetails = Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                (it['name'] as String?) ?? '',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                  color: A2Z.inkOf(context),
                                ),
                              ),
                              Text(
                                '${Money.fmt(p)} ر.ي × $qtyText',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: A2Z.ink3Of(context),
                                ),
                              ),
                              if (itemNote.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  // v16.40: إيموجي الملاحظة → أيقونة محادثة
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.chat_bubble_outline_rounded,
                                        size: 12,
                                        color: A2Z.warnOf(context),
                                      ),
                                      const SizedBox(width: 4),
                                      Expanded(
                                        child: Text(
                                          itemNote,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w700,
                                            color: A2Z.warnOf(context),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          );
                          // v16.18: المجموع + متدرج الكمية (+ / −) داخل السلة
                          final itemControls = Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                '${Money.fmt(p * q)} ر.ي',
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                  color: A2Z.inkOf(context),
                                ),
                              ),
                              const SizedBox(height: 6),
                              _cartQtyStepper(q, it),
                            ],
                          );
                          // v16.50 (طلب العميل): صورة المنتج مع بند السلة
                          final itemThumb = _cartProductThumb(context, it);
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: LayoutBuilder(
                              builder: (context, constraints) {
                                if (customerCartUsesCompactItemLayout(
                                  constraints.maxWidth,
                                )) {
                                  return Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          if (itemThumb != null) ...[
                                            itemThumb,
                                            const SizedBox(width: 10),
                                          ],
                                          Expanded(child: itemDetails),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      Align(
                                        alignment:
                                            AlignmentDirectional.centerEnd,
                                        child: itemControls,
                                      ),
                                    ],
                                  );
                                }
                                return Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    if (itemThumb != null) ...[
                                      itemThumb,
                                      const SizedBox(width: 10),
                                    ],
                                    Expanded(child: itemDetails),
                                    itemControls,
                                  ],
                                );
                              },
                            ),
                          );
                        }),
                        const Divider(height: 24),

                        // الحسابات المالية
                        Semantics(
                          container: true,
                          label: customerCartSummarySemanticsLabel(
                            title: 'المجموع الفرعي',
                            value: '${Money.fmt(_subtotalYer)} ريال يمني',
                          ),
                          child: ExcludeSemantics(
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  'المجموع الفرعي',
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: A2Z.ink2,
                                  ),
                                ),
                                Text(
                                  '${Money.fmt(_subtotalYer)} ر.ي',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Semantics(
                          container: true,
                          label: customerCartSummarySemanticsLabel(
                            title: 'أجرة التوصيل',
                            value: _deliveryFeeYer == 0
                                ? 'مجاني'
                                : '${Money.fmt(_deliveryFeeYer)} ريال يمني',
                            detail:
                                _deliveryEtaMinutes > 0 &&
                                    _orderType == 'DELIVERY'
                                ? 'الوقت التقريبي $_deliveryEtaMinutes دقيقة'
                                : null,
                          ),
                          child: ExcludeSemantics(
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  'أجرة التوصيل',
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: A2Z.ink2,
                                  ),
                                ),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (_deliveryEtaMinutes > 0 &&
                                        _orderType == 'DELIVERY')
                                      Text(
                                        '($_deliveryEtaMinutes دقيقة تقريباً)',
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          color: A2Z.ink3Of(context),
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    const SizedBox(width: 6),
                                    _deliveryFeeYer == 0
                                        ? Text(
                                            'مجاني',
                                            style: TextStyle(
                                              color: A2Z.okOf(context),
                                              fontWeight: FontWeight.w600,
                                              fontSize: 13,
                                            ),
                                          )
                                        : Text(
                                            '${Money.fmt(_deliveryFeeYer)} ر.ي',
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w600,
                                              fontSize: 13,
                                            ),
                                          ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (widget.store != null &&
                            widget.store!.minFreeDelivery > 0 &&
                            _subtotalYer < widget.store!.minFreeDelivery)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: Theme.of(
                                  context,
                                ).colorScheme.primary.withValues(alpha: 0.07),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                'أضف بقيمة ${Money.fmt(widget.store!.minFreeDelivery - _subtotalYer)} ر.ي ليصبح التوصيل مجانياً',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                              ),
                            ),
                          ),
                        const Divider(height: 24),
                        Semantics(
                          container: true,
                          label: customerCartSummarySemanticsLabel(
                            title: 'الإجمالي المستحق',
                            value: '${Money.fmt(_totalYer)} ريال يمني',
                          ),
                          child: ExcludeSemantics(
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'الإجمالي المستحق',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                    color: A2Z.inkOf(context),
                                  ),
                                ),
                                Text(
                                  '${Money.fmt(_totalYer)} ر.ي',
                                  style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w600,
                                    color: A2Z.royalBlue,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // آلية الشراء والتوصيل (توصيل التاجر / مكاتب توصيل المنصة / التسوق الذاتي)
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: A2Z.surfaceOf(context),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: A2Z.lineOf(context)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.local_shipping_outlined,
                              color: A2Z.royalBlue,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'آلية الشراء والتوصيل',
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 15,
                                color: A2Z.inkOf(context),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        if (_multiStoreCart)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: A2Z.warnSoftOf(context),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: A2Z
                                      .warnOf(context)
                                      .withValues(alpha: 0.45),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.store_mall_directory_rounded,
                                    size: 17,
                                    color: A2Z.warnOf(context),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'سلتك تجمع منتجات من عدة متاجر — تم تفعيل «مكاتب توصيل المنصة» تلقائياً.',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: A2Z.warnOf(context),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        // v16.40 (بلاغ العميل «أزرار راديو مثل آلية الشراء
                        // والتوصيل… قوائم منسدلة»): الآلية الثلاثة صارت قائمة
                        // منسدلة واحدة — القيم المعطّلة (تعدد المتاجر) لا تُختار.
                        _deliveryModeDropdown(),
                        if (_deliveryMode == 'PLATFORM_DELIVERY' &&
                            _deliveryOffices.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Text(
                            'اختر مكتب التوصيل المعتمد:',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: A2Z.inkOf(context),
                            ),
                          ),
                          const SizedBox(height: 8),
                          // (REQ العميل): أكثر من 3 مكاتب توصيل → قائمة منسدلة لتوفير ارتفاع الشاشة؛
                          // ثلاثة فما أقل تبقى صفوف غنية بالمعلومات (الاسم • المدينة • الوقت • التقييم • الرسوم)
                          if (_deliveryOffices.length > 3)
                            _deliveryOfficeDropdown(),
                          if (_deliveryOffices.length <= 3)
                            ..._deliveryOffices.map((off) {
                              final sel = _selectedOffice?.id == off.id;
                              final cs = Theme.of(context).colorScheme;
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 6),
                                child: Semantics(
                                  container: true,
                                  button: true,
                                  selected: sel,
                                  label: customerCheckoutOptionSemanticsLabel(
                                    title: off.name,
                                    detail:
                                        '${off.city}، ${off.estimatedTime}، رسوم التوصيل ${Money.fmt(off.fee)} ريال يمني',
                                    selected: sel,
                                    enabled: true,
                                  ),
                                  onTap: () {
                                    context
                                        .read<AppState>()
                                        .setSelectedDeliveryOffice(off.id);
                                    setState(() {
                                      _selectedOffice = off;
                                      _previewData = null;
                                    });
                                  },
                                  child: ExcludeSemantics(
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(12),
                                      onTap: () {
                                        context
                                            .read<AppState>()
                                            .setSelectedDeliveryOffice(off.id);
                                        setState(() {
                                          _selectedOffice = off;
                                          _previewData = null;
                                        });
                                      },
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 10,
                                        ),
                                        decoration: BoxDecoration(
                                          color: sel
                                              ? cs.primary.withValues(
                                                  alpha: 0.08,
                                                )
                                              : A2Z.bgOf(context),
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                          border: Border.all(
                                            color: sel
                                                ? cs.primary
                                                : A2Z.lineOf(context),
                                            width: sel ? 1.5 : 1,
                                          ),
                                        ),
                                        child: Row(
                                          children: [
                                            Icon(
                                              Icons.business_rounded,
                                              size: 18,
                                              color: sel
                                                  ? cs.primary
                                                  : A2Z.ink3Of(context),
                                            ),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    off.name,
                                                    style: TextStyle(
                                                      fontSize: 12,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      color: A2Z.inkOf(context),
                                                    ),
                                                  ),
                                                  Text(
                                                    '${off.city} • ${off.estimatedTime} • ★ ${off.rating.toStringAsFixed(1)}',
                                                    style: TextStyle(
                                                      fontSize: 10.5,
                                                      color: A2Z.ink3Of(
                                                        context,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            Text(
                                              '${Money.fmt(off.fee)} ر.ي',
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                                color: sel
                                                    ? cs.primary
                                                    : A2Z.inkOf(context),
                                                fontFamily: 'A2Z',
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            }),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // نوع استلام وتنفيذ الطلب (توصيل، سفري، محلي)
                  if (_deliveryMode != 'SELF_SHOPPING')
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: A2Z.surfaceOf(context),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: A2Z.lineOf(context)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.directions_bike_rounded,
                                color: A2Z.royalBlue,
                                size: 20,
                              ),
                              SizedBox(width: 8),
                              Text(
                                'طريقة استلام وتنفيذ الطلب',
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 15,
                                  color: A2Z.inkOf(context),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          // v16.40 (بلاغ العميل): خيارات الاستلام الثلاثة صارت قائمة
                          // منسدلة واحدة بدل صفوف راديو — توفير مساحة كبيرة على
                          // الهاتف وسلاسة استخدام؛ الاختيار يثبت الحالة ويمسح
                          // المعاينة كما كان، والقائمة تعرض الأيقونة والعنوان
                          // والوصف معاً.
                          _fulfillmentDropdown(),
                        ],
                      ),
                    ),
                  if (_deliveryMode != 'SELF_SHOPPING' &&
                      _orderType == 'DELIVERY') ...[
                    const SizedBox(height: 16),

                    // عنوان وموقع التوصيل
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: A2Z.surfaceOf(context),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: A2Z.lineOf(context)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.location_on,
                                color: A2Z.royalBlue,
                                size: 20,
                              ),
                              SizedBox(width: 8),
                              Text(
                                'عنوان التوصيل',
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 15,
                                  color: A2Z.inkOf(context),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _addressCtrl,
                            onChanged: (_) {
                              if (_previewData == null && _error == null) {
                                return;
                              }
                              setState(() {
                                _previewData = null;
                                _error = null;
                              });
                            },
                            decoration: InputDecoration(
                              labelText: 'العنوان التفصيلي',
                              hintText:
                                  'المدينة — الحي — الشارع — أقرب معلم...',
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Semantics(
                            container: true,
                            button: true,
                            label: _deliveryLat != null && _deliveryLng != null
                                ? 'موقع التوصيل، محدد على الخريطة، خط العرض ${_deliveryLat!.toStringAsFixed(4)}، خط الطول ${_deliveryLng!.toStringAsFixed(4)}'
                                : 'تحديد موقع التوصيل على الخريطة، لم يتم تحديد موقع بعد',
                            onTap: _openMapPicker,
                            child: ExcludeSemantics(
                              child: InkWell(
                                onTap: _openMapPicker,
                                borderRadius: BorderRadius.circular(14),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 12,
                                  ),
                                  decoration: BoxDecoration(
                                    color: A2Z.okSoftOf(context),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: A2Z
                                          .okOf(context)
                                          .withValues(alpha: 0.35),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Row(
                                        children: [
                                          Icon(
                                            Icons.pin_drop,
                                            color: A2Z.okOf(context),
                                            size: 20,
                                          ),
                                          const SizedBox(width: 8),
                                          Text(
                                            _deliveryLat != null
                                                ? 'موقعك محدد بدقة على الخريطة'
                                                : 'حدد موقعك على الخريطة',
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                              color: A2Z.okOf(context),
                                            ),
                                          ),
                                        ],
                                      ),
                                      Text(
                                        _deliveryLat != null
                                            ? '${_deliveryLat!.toStringAsFixed(4)}, ${_deliveryLng!.toStringAsFixed(4)}'
                                            : 'خريطة ←',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: A2Z.ink3Of(context),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                          // v16.31 (طلب العميل): مناطق التوصيل التي يغطيها المتجر —
                          // رسوم كل منطقة وحدّها المجاني ووقتها التقريبي
                          if (_deliveryMode == 'MERCHANT_DELIVERY' &&
                              _deliveryZones.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            DropdownButtonFormField<int>(
                              key: ValueKey('zone-${_selectedZone?.id}'),
                              initialValue: _selectedZone?.id,
                              isExpanded: true,
                              borderRadius: BorderRadius.circular(14),
                              decoration: InputDecoration(
                                labelText: 'منطقة التوصيل',
                                filled: true,
                                fillColor: A2Z.softBgOf(context),
                                prefixIcon: Icon(
                                  Icons.map_rounded,
                                  size: 20,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              items: [
                                for (final z in _deliveryZones)
                                  DropdownMenuItem<int>(
                                    value: z.id,
                                    child: Text(
                                      '${z.name}${z.isFree ? ' (مجاني)' : ' (${Money.fmt(z.fee)} ر.ي)'} • ${z.etaMinutes} دقيقة',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                        color: A2Z.inkOf(context),
                                      ),
                                    ),
                                  ),
                              ],
                              onChanged: (v) => setState(() {
                                _selectedZone = _deliveryZones
                                    .where((z) => z.id == v)
                                    .firstOrNull;
                                _previewData =
                                    null; // الفاتورة تعاد بمعاينة رسوم المنطقة الجديدة
                              }),
                            ),
                            if (_selectedZone != null) ...[
                              const SizedBox(height: 6),
                              Text(
                                _selectedZone!.isFree
                                    ? (_selectedZone!.minFree > 0
                                          ? 'توصيل مجاني في ${_selectedZone!.name} — عند طلب من ${Money.fmt(_selectedZone!.minFree, withSymbol: true)}'
                                          : 'توصيل مجاني في ${_selectedZone!.name}')
                                    : 'رسوم التوصيل لـ${_selectedZone!.name}: ${Money.fmt(_selectedZone!.fee, withSymbol: true)}${_selectedZone!.minFree > 0 ? ' — مجاني عند طلب من ${Money.fmt(_selectedZone!.minFree, withSymbol: true)}' : ''}',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  color: _selectedZone!.isFree
                                      ? A2Z.okOf(context)
                                      : A2Z.primaryOf(context),
                                ),
                              ),
                              Text(
                                'الوقت التقريبي للتوصيل: ${_selectedZone!.etaMinutes} دقيقة',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: A2Z.ink3Of(context),
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ],
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),

                  // طريقة الدفع
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: A2Z.surfaceOf(context),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: A2Z.lineOf(context)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.payment,
                              color: Theme.of(context).colorScheme.primary,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'طريقة الدفع',
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 15,
                                color: A2Z.inkOf(context),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        // v16.9.3 (REQ العميل): عرض احترافي بصفوف اختيار بنمط التطبيقات
                        // الصحيحة — مجموعات: من محفظتك • عند الاستلام • دفع مباشر
                        // (REQ العميل لاحقاً): سبع طرق الدفع في قائمة منسدلة —
                        // صفوف الراديو كانت تستهلك نحو 600px من ارتفاع الشاشة
                        Semantics(
                          container: true,
                          label: 'طريقة الدفع',
                          value: _payMethods
                              .firstWhere(
                                (method) => method.$1 == _payMethod,
                                orElse: () => _payMethods.first,
                              )
                              .$2,
                          child: _payMethodDropdown(),
                        ),
                        if (_payMethod == 'OTHER') ...[
                          const SizedBox(height: 12),
                          TextField(
                            controller: _payerNameCtrl,
                            decoration: InputDecoration(
                              labelText: 'اسم الشخص الذي سيدفع عنك',
                              hintText: 'مثال: محمد صالح',
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                            ),
                          ),
                        ],
                        if (_payMethod == 'CASH') ...[
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: A2Z.warnSoftOf(context),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: A2Z
                                    .warnOf(context)
                                    .withValues(alpha: 0.45),
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.info_outline,
                                  color: A2Z.warnOf(context),
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'الدفع نقداً للكابتن أو التاجر عند استلام الطلب',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: A2Z.warnOf(context),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        // ===== الدفع المباشر من المحفظة الإلكترونية/البنك — بدون تغذية =====
                        if (_payMethod == 'EWALLET' ||
                            _payMethod == 'BANK') ...[
                          const SizedBox(height: 12),
                          if (_paymentMethods
                              .where(
                                (m) => _payMethod == 'EWALLET'
                                    ? m.kind == 'EWALLET'
                                    : m.kind == 'BANK',
                              )
                              .isEmpty)
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: A2Z.warnSoftOf(context),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: A2Z
                                      .warnOf(context)
                                      .withValues(alpha: 0.45),
                                ),
                              ),
                              child: Column(
                                children: [
                                  Row(
                                    children: [
                                      Icon(
                                        _payMethod == 'EWALLET'
                                            ? Icons
                                                  .account_balance_wallet_rounded
                                            : Icons.account_balance_rounded,
                                        color: A2Z.warnOf(context),
                                        size: 18,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          _payMethod == 'EWALLET'
                                              ? 'لا توجد محفظة إلكترونية مضافة — أضف محفظتك (جوالي / ون كاش / جيب...)'
                                              : 'لا يوجد حساب بنكي مضاف — أضف حسابك البنكي',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                            color: A2Z.warnOf(context),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  OutlinedButton.icon(
                                    icon: const Icon(
                                      Icons.add_card_rounded,
                                      size: 16,
                                    ),
                                    label: const Text(
                                      'إضافة وسيلة دفع',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    onPressed: () async {
                                      await Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) =>
                                              const PaymentMethodsPage(),
                                        ),
                                      );
                                      if (!mounted) return;
                                      _reloadFinanceData();
                                    },
                                  ),
                                ],
                              ),
                            )
                          else ...[
                            // v16.40 (بلاغ العميل): وسيلة الدفع من المحفظة/البنك صارت قائمة
                            // منسدلة مرتبة بدل أزرار ChoiceChip منفصلة تستهلك
                            // مساحة أفقية ورأسية — الاختيار يحفظ كل الآثار
                            // الجانبية نفسها (مسح الدفع الفوري والمعاينة).
                            _paymentInstrumentDropdown(),
                            const SizedBox(height: 10),
                            // v16.9.7 (REQ العميل): الحساب المرتبط = الدفع الفوري بضغطة
                            // — السيرفر يرسل أمر التحويل للمحفظة وتُصدر النقاط لحظياً
                            if (_selectedPm?.isLinked == true) ...[
                              if (_instantPaid)
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: A2Z.okSoftOf(context),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: A2Z
                                          .okOf(context)
                                          .withValues(alpha: 0.45),
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.verified_rounded,
                                        color: A2Z.okOf(context),
                                        size: 18,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          'تم الدفع الفوري من ${_selectedPm!.providerName}${(_instantPaidRef ?? '').isNotEmpty ? ' — أمر تحويل $_instantPaidRef' : ''} — رصيدك اكتمل، أكمل الطلب الآن',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: A2Z.okOf(context),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                )
                              else ...[
                                FilledButton.icon(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: Theme.of(
                                      context,
                                    ).colorScheme.primary,
                                  ),
                                  icon: _submitting
                                      ? SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Theme.of(
                                              context,
                                            ).colorScheme.onPrimary,
                                          ),
                                        )
                                      : const Icon(
                                          Icons.bolt_rounded,
                                          size: 18,
                                        ),
                                  label: Text(
                                    'دفع فوري من ${_selectedPm!.providerName} — أمر تحويل يُنفَّذ عند تأكيد الطلب',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 12,
                                    ),
                                  ),
                                  onPressed: _submitting
                                      ? null
                                      : _instantPayFromLinked,
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'حسابك مرتبط ومفعّل — ما عاد تحتاج إدخال بيانات الحساب أو انتظار تأكيد يدوي',
                                  style: TextStyle(
                                    fontSize: 10,
                                    height: 1.5,
                                    color: A2Z.ink3Of(context),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                TextButton.icon(
                                  onPressed: _openDirectPayFlow,
                                  icon: const Icon(
                                    Icons.swap_horiz_rounded,
                                    size: 15,
                                  ),
                                  label: const Text(
                                    'أو استخدم الدفع اليدوي المباشر بدلاً من ذلك',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ] else if (_directPayId == null) ...[
                              if (_selectedPm != null &&
                                  _selectedPm!.kind == 'EWALLET')
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.link_rounded,
                                        size: 14,
                                        color: A2Z.ink3Of(context),
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          'اربط حسابك من «حساباتي» بكود التحقق أو عبر API — يصبح الدفع فورياً بعد الربط',
                                          style: TextStyle(
                                            fontSize: 10,
                                            height: 1.5,
                                            color: A2Z.ink3Of(context),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              FilledButton.icon(
                                icon: const Icon(Icons.bolt_rounded, size: 18),
                                label: const Text(
                                  'بدء الدفع المباشر — أسرع من التغذية',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 12,
                                  ),
                                ),
                                onPressed: _openDirectPayFlow,
                              ),
                            ] else
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: A2Z.okSoftOf(context),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: A2Z
                                        .okOf(context)
                                        .withValues(alpha: 0.45),
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Icon(
                                          Icons.verified_rounded,
                                          color: A2Z.okOf(context),
                                          size: 18,
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            'الدفع المباشر جاهز ($_directPayNumber) — أكمل الطلب لتأكيد الدفع للتاجر',
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w600,
                                              color: A2Z.okOf(context),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      'وُصل الدفع وأُرسل رمز التأكيد إلى هاتفك — عند إرسال الطلب يُصدر الخادم رصيداً مستحقاً للتاجر قابل للتسوية في أي وقت',
                                      style: TextStyle(
                                        fontSize: 10,
                                        height: 1.5,
                                        color: A2Z.ink3Of(context),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ],
                        // ===== الدفع من سلة الإهداء =====
                        if (_payMethod == 'GIFT') ...[
                          const SizedBox(height: 12),
                          if (_giftBaskets.isEmpty)
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: A2Z.warnSoftOf(context),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: A2Z
                                      .warnOf(context)
                                      .withValues(alpha: 0.45),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.shopping_basket_rounded,
                                    color: A2Z.warnOf(context),
                                    size: 18,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'لا توجد سلة إهداء متاحة — سلة الإهداء تصلك كمقدمة من شخص آخر بمعلوماتك (الاسم/الهاتف/العنوان)',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: A2Z.warnOf(context),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          if (_giftBaskets.isNotEmpty)
                            // v16.40: سلال الإهداء صارت قائمة منسدلة بدل أزرار
                            // منفصلة — عرض مرتب لا يأخذ مساحة كبيرة من الشاشة.
                            _giftBasketDropdown(),
                          if (_selectedGift != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Text(
                                'تدفع من سلة الإهداء ${_selectedGift!.giftNumber} — رمز إغلاق الطلب سيصل إلى هاتفك لِتسلمه لمندوب التوصيل',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: A2Z.ink3Of(context),
                                  height: 1.5,
                                ),
                              ),
                            ),
                        ],
                        // ===== الدفع بقسيمة =====
                        if (_payMethod == 'VOUCHER') ...[
                          const SizedBox(height: 12),
                          TextField(
                            controller: _voucherCtrl,
                            textDirection: TextDirection.ltr,
                            textCapitalization: TextCapitalization.characters,
                            decoration: const InputDecoration(
                              labelText: 'رمز القسيمة (مثال: A2Z-XXXXXXXX)',
                              prefixIcon: Icon(Icons.local_offer_rounded),
                              border: OutlineInputBorder(),
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'تدفع القسيمة جزءاً من المبلغ والباقي من الجيب المختار أدناه',
                            style: TextStyle(
                              fontSize: 10.5,
                              color: A2Z.ink3Of(context),
                            ),
                          ),
                          const SizedBox(height: 8),
                          _cashPockets.isEmpty
                              ? _pocketSelectionEmpty()
                              : _pocketDropdown(),
                        ],
                        if (_payMethod == 'DIGITAL') ...[
                          const SizedBox(height: 16),
                          Text(
                            'اختر الجيب الذي يُخصم منه — التحويل بين العملات تلقائي بسعر الصرف المعتمد',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: A2Z.ink3Of(context),
                            ),
                          ),
                          const SizedBox(height: 8),
                          _cashPockets.isEmpty
                              ? _pocketSelectionEmpty()
                              : _pocketDropdown(),
                          if (_selectedPocket != null &&
                              _selectedPocket!.currency != 'YER') ...[
                            const SizedBox(height: 4),
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: Theme.of(
                                  context,
                                ).colorScheme.primary.withValues(alpha: 0.07),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.primary.withValues(alpha: 0.3),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.currency_exchange,
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.primary,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'سيُخصم من جيب ${_selectedPocket!.currency} ما يعادل ${Money.fmt(_totalYer)} ر.ي بسعر الصرف المعتمد دون أي عمولة إضافية',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: Theme.of(
                                          context,
                                        ).colorScheme.primary,
                                        fontWeight: FontWeight.w700,
                                      ),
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
                      color: A2Z.surfaceOf(context),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: A2Z.lineOf(context)),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.confirmation_number_outlined,
                          color: A2Z.ink3Of(context),
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: _couponCtrl,
                            decoration: InputDecoration(
                              hintText: 'رمز القسيمة أو كود الخصم (اختياري)',
                              hintStyle: TextStyle(
                                fontSize: 12,
                                color: A2Z.ink3Of(context),
                              ),
                              border: InputBorder.none,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            _previewData = null;
                            _couponError = null;
                            _runReview();
                          },
                          child: const Text(
                            'تطبيق',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // v16.20 — رسالة كود الخصم: يظهر سبب الرفض فوراً (ربط المتجر/
                  // الصلاحية/الحدود/الشخصي) — بدون التطبيق الصامت
                  if (_couponError != null) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: A2Z.badSoftOf(context),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: A2Z
                              .destructiveOf(context)
                              .withValues(alpha: 0.4),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.sell_outlined,
                            color: A2Z.destructiveOf(context),
                            size: 17,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _couponError!,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: A2Z.destructiveOf(context),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ] else if (_previewData != null &&
                      (_previewData!['discount'] as int? ?? 0) > 0) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: A2Z.okSoftOf(context),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: A2Z.okOf(context).withValues(alpha: 0.35),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.verified_rounded,
                            color: A2Z.okOf(context),
                            size: 17,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'كود الخصم مُطبّق — الخصم ${Money.fmt(_previewData!['discount'] as int, withSymbol: true)}',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: A2Z.okOf(context),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  if (_error != null) ...[
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: A2Z.badSoftOf(context),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: A2Z
                              .destructiveOf(context)
                              .withValues(alpha: 0.4),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.error_outline,
                            color: A2Z.destructiveOf(context),
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _error!,
                              style: TextStyle(
                                fontSize: 12,
                                color: A2Z.destructiveOf(context),
                                fontWeight: FontWeight.w700,
                              ),
                            ),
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
                        color: A2Z.softBgOf(context),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: A2Z.lineOf(context)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(
                                Icons.receipt_long_rounded,
                                color: A2Z.primary,
                                size: 18,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'تفاصيل الفاتورة',
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                  color: A2Z.inkOf(context),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'إجمالي الطلب:',
                                style: TextStyle(fontSize: 12, color: A2Z.ink2),
                              ),
                              Text(
                                '${Money.fmt(_previewData!['grandYer'] ?? _totalYer)} ر.ي',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                          if (_previewData!['discount'] != null &&
                              (_previewData!['discount'] as int) > 0)
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  'الخصم المطبق:',
                                  style: TextStyle(fontSize: 12),
                                ),
                                Text(
                                  '-${Money.fmt(_previewData!['discount'])} ر.ي',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 12,
                                    color: A2Z.okOf(context),
                                  ),
                                ),
                              ],
                            ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'أجرة التوصيل:',
                                style: TextStyle(fontSize: 12, color: A2Z.ink2),
                              ),
                              Text(
                                '${Money.fmt(_previewData!['deliveryFee'] ?? _deliveryFeeYer)} ر.ي',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                          // v16.51 (طلب العميل): رسوم المنصة على العميل — 0.5%
                          // على طلبات التوصيل فقط، صفر للسفري والتسوق الذاتي
                          if (((_previewData!['customerPlatformFee'] as int?) ?? 0) > 0)
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  'رسوم المنصة (توصيل):',
                                  style: TextStyle(fontSize: 12, color: A2Z.ink2),
                                ),
                                Text(
                                  '${Money.fmt(_previewData!['customerPlatformFee'])} ر.ي',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 12,
                                    color: A2Z.warnOf(context),
                                  ),
                                ),
                              ],
                            ),
                          if (_previewData!['pocketCurrency'] != null &&
                              _previewData!['pocketCurrency'] != 'YER') ...[
                            const Divider(height: 16),
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: Theme.of(
                                  context,
                                ).colorScheme.primary.withValues(alpha: 0.07),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.primary.withValues(alpha: 0.3),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Flexible(
                                        child: Text(
                                          'سعر الصرف المعتمد للمقاصة:',
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.bold,
                                          ),
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      Text(
                                        '1 ${_previewData!['pocketCurrency']} = ${(_previewData!['exchangeRate'] as num?)?.toStringAsFixed(2) ?? '—'} ر.ي',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Flexible(
                                        child: Text(
                                          'المبلغ المعادل المخصوم من جيب ${_previewData!['pocketCurrency']}:',
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.bold,
                                          ),
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      Text(
                                        '${Money.fmt(_previewData!['debitAmount'])} ${_previewData!['pocketCurrency']}',
                                        style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'الرصيد بعد الخصم: ${Money.fmt(_previewData!['balanceAfter'])} ${_previewData!['pocketCurrency']}',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: A2Z.brandTextOf(context),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          const Divider(height: 16),
                          Text(
                            'المعادلة الذهبية: أمانة العملاء (مدين) = أمانة التاجر + أمانة الكابتن + إيراد المنصة',
                            style: TextStyle(
                              fontSize: 10.5,
                              color: A2Z.ink3Of(context),
                              fontWeight: FontWeight.w600,
                            ),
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
                        backgroundColor: A2Z.primaryOf(context),
                        foregroundColor: Theme.of(
                          context,
                        ).colorScheme.onPrimary,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        elevation: 4,
                      ),
                      child: _reviewing
                          ? SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Theme.of(context).colorScheme.onPrimary,
                              ),
                            )
                          : const Text(
                              'مراجعة الطلب والمحاسبة →',
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 15,
                              ),
                            ),
                    )
                  else
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () =>
                                setState(() => _previewData = null),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: A2Z.ink2,
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                            child: const Text(
                              'رجوع وتعديل',
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 2,
                          child: ElevatedButton(
                            onPressed: _submitting ? null : _submitOrder,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Theme.of(
                                context,
                              ).colorScheme.primary,
                              foregroundColor: Theme.of(
                                context,
                              ).colorScheme.onPrimary,
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                              elevation: 4,
                            ),
                            child: _submitting
                                ? SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.onPrimary,
                                    ),
                                  )
                                : const Text(
                                    'تأكيد الطلب والدفع ✓',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 15,
                                    ),
                                  ),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
    );
  }

  // ============================================================
  // v16.9.3 (REQ العميل): عرض طرق الدفع بنمط التطبيقات الصحيحة —
  // (REQ العميل لاحقاً) السبع طرق في قائمة منسقلة DropdownButtonFormField:
  // صفوف الاختيار كانت تستهلك نحو 600px من ارتفاع الشاشة. عناوين المجموعات
  // الثلاث تُعرض داخل القائمة كعناصر معطّلة (لا تُختار)، ووصف الخيار
  // المحدد يظهر أسفل الحقل. الوظيفة كما هي: كل تبديل يُعيد ضبط الحقول
  // التابعة (الوسيلة المضافة، السلة، الدفع المباشر، المعاينة) كما كان صف الراديو.
  // ============================================================

  /// خيارات الدفع: المعرّف + العنوان + الوصف + الأيقونة (بترتيب الراديو السابق)
  static const List<(String id, String title, String sub, IconData icon)>
  _payMethods = [
    (
      'DIGITAL',
      'من رصيدي',
      'خصم فوري من الجيب الذي تختاره',
      Icons.account_balance_wallet_rounded,
    ),
    (
      'GIFT',
      'سلة الإهداء',
      'الدفع من سلة هدية وصلتك',
      Icons.shopping_basket_rounded,
    ),
    (
      'VOUCHER',
      'قسيمة',
      'تغطي القسيمة جزءاً والباقي من جيبك',
      Icons.local_offer_rounded,
    ),
    ('CASH', 'نقدي', 'تدفع نقداً للكابتن أو التاجر', Icons.payments_rounded),
    (
      'OTHER',
      'شخص آخر يدفع عني',
      'يُكتب اسم الدافع ويُبلّغ به عند التسليم',
      Icons.people_alt_rounded,
    ),
    (
      'EWALLET',
      'محفظتي الإلكترونية',
      'جوالي / ون كاش / جيب — يصدر رصيد مستحق للتاجر',
      Icons.smartphone_rounded,
    ),
    (
      'BANK',
      'حسابي البنكي',
      'تحويل بنكي مباشر — يصدر رصيد مستحق للتاجر',
      Icons.account_balance_rounded,
    ),
  ];

  Widget _payMethodDropdown() {
    final selected = _payMethods.firstWhere(
      (method) => method.$1 == _payMethod,
      orElse: () => _payMethods.first,
    );
    return DropdownButtonFormField<String>(
      key: ValueKey('checkout-payment-$_payMethod'),
      initialValue: selected.$1,
      isExpanded: true,
      itemHeight: null,
      menuMaxHeight: 360,
      borderRadius: BorderRadius.circular(14),
      decoration: InputDecoration(
        labelText: 'طريقة الدفع',
        filled: true,
        fillColor: A2Z.softBgOf(context),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),
      selectedItemBuilder: (context) => _payMethods
          .map(
            (method) => Align(
              alignment: AlignmentDirectional.centerStart,
              child: Row(
                children: [
                  Icon(method.$4, size: 18, color: A2Z.primaryOf(context)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      method.$2,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: A2Z.inkOf(context),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          )
          .toList(),
      items: _payMethods
          .map(
            (method) => DropdownMenuItem<String>(
              value: method.$1,
              child: Row(
                children: [
                  Icon(method.$4, size: 19, color: A2Z.primaryOf(context)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          method.$2,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          method.$3,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10,
                            color: A2Z.ink3Of(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          )
          .toList(),
      onChanged: (v) {
        if (v == null) return;
        setState(() {
          _payMethod = v;
          _directPayId = null;
          _directPayCode = null;
          _directPayNumber = null;
          _selectedPm = null;
          _selectedGift = null;
          _previewData = null;
          _error = null;
        });
      },
    );
  }

  /// (REQ العميل): مكاتب التوصيل أكثر من 3 → قائمة منسقلة DropdownButtonFormField.
  /// تحتفظ بكل معلومات المكتب (المدينة • مدة التوصيل • التقييم • الرسوم) داخل
  /// القائمة وفي سطر التفاصيل أسفلها، وتُحدّث الاختيار في AppState كما كانت الصفوف.
  Widget _deliveryOfficeDropdown() {
    final cs = Theme.of(context).colorScheme;
    final off = _selectedOffice;
    return Semantics(
      container: true,
      label: 'مكتب التوصيل',
      value: off == null
          ? 'لم يتم اختيار مكتب'
          : '${off.name}، ${off.city}، رسوم التوصيل ${Money.fmt(off.fee)} ريال يمني',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DropdownButtonFormField<int>(
            initialValue: off?.id,
            isExpanded: true,
            borderRadius: BorderRadius.circular(14),
            decoration: InputDecoration(
              labelText: 'مكتب التوصيل',
              filled: true,
              fillColor: A2Z.softBgOf(context),
              prefixIcon: Icon(
                Icons.business_rounded,
                size: 20,
                color: cs.primary,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 14,
              ),
            ),
            items: _deliveryOffices
                .map(
                  (o) => DropdownMenuItem<int>(
                    value: o.id,
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            o.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: A2Z.inkOf(context),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${Money.fmt(o.fee)} ر.ي',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            fontFamily: 'A2Z',
                            color: o.id == off?.id
                                ? cs.primary
                                : A2Z.inkOf(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
                .toList(),
            onChanged: (id) {
              if (id == null) return;
              context.read<AppState>().setSelectedDeliveryOffice(id);
              setState(() {
                _selectedOffice =
                    _deliveryOffices.where((o) => o.id == id).firstOrNull ??
                    _selectedOffice;
                _previewData = null;
              });
            },
          ),
          if (off != null) ...[
            const SizedBox(height: 6),
            Text(
              '${off.city} • ${off.estimatedTime} • التقييم ${off.rating.toStringAsFixed(1)} من 5 • رسوم التوصيل ${Money.fmt(off.fee)} ر.ي',
              key: ValueKey('office-sub-${off.id}'),
              style: TextStyle(
                fontSize: 10.5,
                color: A2Z.ink3Of(context),
                height: 1.35,
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// صف جيب الدفع الرقمي — رمز العملة + الرصيد + شارة التحويل الآلي + مؤشر الاختيار
  Widget _pocketSelectionEmpty() => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Text(
      'لا توجد جيوب نقدية متاحة. اختر طريقة دفع أخرى أو أضف جيباً إلى محفظتك.',
      style: TextStyle(fontSize: 12, color: A2Z.warnOf(context)),
    ),
  );

  Widget _pocketDropdown() {
    final selected = _selectedPocket;
    return Semantics(
      container: true,
      label: 'جيب الدفع',
      value: selected == null
          ? 'لم يتم اختيار جيب'
          : customerCheckoutPocketSemanticsLabel(
              pocketNumber: selected.pocketNumber,
              currency: selected.currency ?? 'YER',
              balance: Money.fmt(
                selected.balance,
                withSymbol: true,
                cur: selected.currency ?? 'YER',
              ),
            ),
      child: DropdownButtonFormField<int>(
        key: ValueKey('checkout-pocket-${selected?.id ?? 'none'}'),
        initialValue: selected?.id,
        isExpanded: true,
        itemHeight: null,
        menuMaxHeight: 320,
        borderRadius: BorderRadius.circular(14),
        decoration: InputDecoration(
          labelText: 'الجيب الذي سيخصم منه',
          hintText: 'اختر الجيب',
          prefixIcon: Icon(
            Icons.account_balance_wallet_rounded,
            color: A2Z.primaryOf(context),
          ),
          filled: true,
          fillColor: A2Z.softBgOf(context),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 12,
          ),
        ),
        selectedItemBuilder: (context) => _cashPockets
            .map(
              (pocket) => Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  'جيب ${pocket.pocketNumber.replaceFirst('POCKET_', '')} • ${pocket.currency ?? 'YER'} • ${Money.fmt(pocket.balance, withSymbol: true, cur: pocket.currency ?? 'YER')}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: A2Z.inkOf(context),
                  ),
                ),
              ),
            )
            .toList(),
        items: _cashPockets
            .map(
              (pocket) => DropdownMenuItem<int>(
                value: pocket.id,
                child: Row(
                  children: [
                    Icon(
                      pocket.currency == 'YER'
                          ? Icons.account_balance_wallet_rounded
                          : Icons.currency_exchange_rounded,
                      size: 19,
                      color: A2Z.primaryOf(context),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'جيب ${pocket.pocketNumber.replaceFirst('POCKET_', '')} • ${pocket.currency ?? 'YER'}',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            'الرصيد ${Money.fmt(pocket.balance, withSymbol: true, cur: pocket.currency ?? 'YER')}${pocket.currency == 'YER' ? '' : ' • تحويل آلي'}',
                            style: TextStyle(
                              fontSize: 10,
                              color: A2Z.ink3Of(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            )
            .toList(),
        onChanged: (id) {
          if (id == null) return;
          final pocket = _cashPockets.where((p) => p.id == id).firstOrNull;
          if (pocket == null) return;
          setState(() {
            _selectedPocket = pocket;
            _previewData = null;
            _error = null;
          });
        },
      ),
    );
  }

  Future<void> _reloadFinanceData() async {
    final app = context.read<AppState>();
    final me = app.me;
    if (me == null) return;
    try {
      final pms = await app.fin.listPaymentMethods(me.id);
      final gifts = (await app.fin.myGiftBaskets(
        me.id,
      )).where((g) => g.usable).toList();
      if (!mounted) return;
      setState(() {
        _paymentMethods = pms;
        _giftBaskets = gifts;
      });
    } catch (_) {}
  }

  /// v16.9.7 (REQ العميل — «هذي اهم شي»): الدفع الفوري من محفظة مرتبطة
  /// «مافيش معي اشتي ادفع من حسابي في ون كاش او جيب — هل بجلس ادخل بياناتي
  ///  كل مرة؟ لا — الحسابات مفعّلة والـ API يرتبط معاهم ويدفع فوراً:
  ///  السيرفر يرسل أمر التحويل للمحفظة فتتحول النقاط لحسابه لحظياً» —
  /// يُصدر أمر التحويل WTX لحظياً ويُضاف المبلغ لجيب الريال ثم يكمل
  /// الطلب طبيعياً من الجيب — بلا إدخال بيانات ولا انتظار تأكيد يدوي.
  Future<void> _instantPayFromLinked() async {
    final app = context.read<AppState>();
    final me = app.me;
    if (me == null || _selectedPm == null) return;
    if (!_selectedPm!.isLinked) {
      toast(
        context,
        'هذه الوسيلة غير مرتبطة بعد — اربطها من صفحة حساباتي بكود التحقق أو عبر API ليصبح الدفع فورياً',
        error: true,
      );
      return;
    }
    // المبلغ الفعلي للطلب بعد الكوبون — من المعاينة إن وجدت وإلا الحساب المباشر
    int grandAmount = _totalYer;
    if (_previewData != null && _previewData!['ok'] == true) {
      final st = (_previewData!['subtotal'] as num?)?.toInt();
      final fee = (_previewData!['deliveryFee'] as num?)?.toInt();
      if (st != null) grandAmount = st + (fee ?? 0);
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          'دفع فوري من ${_selectedPm!.providerName}',
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'المطلوب: ${Money.fmt(grandAmount, withSymbol: true)} — الحساب المرتبط: ${_selectedPm!.maskedNumber}',
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'السيرفر يرسل أمر التحويل إلى محفظتك لحظياً — تحول المال إلى حساب المنصة وتُصدر نقاطك فوراً ثم يُكمل الطلب تلقائياً من جيبك — بلا إدخال بيانات الحساب',
              style: TextStyle(fontSize: 12, height: 1.6),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('تراجع'),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.primary,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            icon: const Icon(Icons.bolt_rounded, size: 18),
            label: const Text('ادفع فوراً'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _submitting = true);
    final r = await app.fin.instantPayViaLinked(
      userId: me.id,
      paymentMethodId: _selectedPm!.id,
      amount: grandAmount,
      targetCurrency: 'YER',
      note: 'دفع فوري لطلب تسوق A2Z',
    );
    if (!mounted) return;
    if (!r.ok) {
      setState(() => _submitting = false);
      toast(context, r.message, error: true);
      return;
    }
    // نجح الأمر — أعد تحميل الجيوب واختر جيب الريال المُصدَر له ثم أكمل الطلب DIGITAL
    final pockets = await app.repo.pockets(me.id);
    final cash = pockets
        .where((p) => p.currency != null && p.pocketNumber != 'POCKET_4')
        .toList();
    if (!mounted) return;
    if (cash.isEmpty) {
      setState(() => _submitting = false);
      toast(context, r.message);
      return;
    }
    final yer = cash.firstWhere(
      (p) => p.currency == 'YER',
      orElse: () => cash.first,
    );
    setState(() {
      _submitting = false;
      _instantPaid = true;
      _instantPaidRef = (r.data['wtxRef'] ?? '') as String;
      _payMethod = 'DIGITAL';
      _cashPockets = cash;
      _selectedPocket = yer;
      _directPayId = null;
      _directPayNumber = null;
      _directPayCode = null;
      _error = null;
    });
    app.bump();
    toast(
      context,
      'تم الدفع الفوري من ${_selectedPm!.providerName} — اكتمل رصيدك، أكمل الطلب الآن',
    );
  }

  /// تدفق الدفع المباشر (بدون تغذية) — REQ العميل 2/12:
  /// 1) ينشئ نية دفع بمبلغ الطلب إلى حساب المنصة (محفظة/بنك)
  /// 2) يودع المستخدم من حسابه الخارجي ويدخل رقم العملية
  /// 3) يتحقق المحرك من الوصول → يصله رمز إلى الهاتف
  /// 4) يدخل الرمز → عند إرسال الطلب يُصدر رصيد مستحق للتاجر
  Future<void> _openDirectPayFlow() async {
    final app = context.read<AppState>();
    final me = app.me;
    if (me == null) return;
    if (_selectedPm == null) {
      toast(context, 'اختر وسيلة الدفع أولاً', error: true);
      return;
    }
    // المبلغ الفعلي للطلب بعد الكوبون — من المعاينة إن وجدت وإلا الحساب المباشر
    int grandAmount = _totalYer;
    if (_previewData != null && _previewData!['ok'] == true) {
      final st = (_previewData!['subtotal'] as num?)?.toInt();
      final fee = (_previewData!['deliveryFee'] as num?)?.toInt();
      if (st != null) grandAmount = st + (fee ?? 0);
    }
    final claimCtrl = TextEditingController();
    final codeCtrl = TextEditingController();
    int? dpId;
    String? dpNumber;
    bool arrived = false;
    bool busy = false;
    String? flowError;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom,
          ),
          child: Container(
            padding: const EdgeInsets.all(20),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'الدفع المباشر — ${_payMethod == 'BANK' ? 'من حسابك البنكي' : 'من محفظتك الإلكترونية'}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 17,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'يودع من حسابك إلى حساب المنصة مباشرة — أسرع من التغذية — ثم يصلك رمز تأكيد إلى هاتفك',
                    style: TextStyle(
                      fontSize: 11,
                      color: A2Z.ink3Of(ctx),
                      height: 1.5,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: A2Z.softBgOf(ctx),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: A2Z.lineOf(ctx)),
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'وسيلتك',
                              style: TextStyle(
                                fontSize: 11,
                                color: A2Z.ink3Of(ctx),
                              ),
                            ),
                            Text(
                              '${_selectedPm!.providerName} • ${_selectedPm!.maskedNumber}',
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'المبلغ المطلوب',
                              style: TextStyle(
                                fontSize: 11,
                                color: A2Z.ink3Of(ctx),
                              ),
                            ),
                            Text(
                              Money.fmt(_totalYer, withSymbol: true),
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                        if (dpNumber != null) ...[
                          const SizedBox(height: 6),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'رقم العملية',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: A2Z.ink3Of(ctx),
                                ),
                              ),
                              Text(
                                dpNumber!,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 1,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (dpId == null) ...[
                    FilledButton.icon(
                      icon: busy
                          ? SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Theme.of(context).colorScheme.onPrimary,
                              ),
                            )
                          : const Icon(Icons.play_arrow_rounded),
                      label: const Text(
                        'إنشاء عملية الدفع وعرض حساب المنصة',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      onPressed: busy
                          ? null
                          : () async {
                              setS(() {
                                busy = true;
                                flowError = null;
                              });
                              final r = await app.fin.directPayStart(
                                userId: me.id,
                                paymentMethodId: _selectedPm!.id,
                                kind: _payMethod,
                                amount: grandAmount,
                              );
                              if (!ctx.mounted) return;
                              setS(() {
                                busy = false;
                              });
                              if (!r.ok) {
                                setS(() => flowError = r.message);
                                return;
                              }
                              setS(() {
                                dpId = r.data['dpId'] as int?;
                                dpNumber = r.data['dpNumber'] as String?;
                              });
                            },
                    ),
                  ] else ...[
                    Text(
                      '1) حوّل ${Money.fmt(grandAmount, withSymbol: true)} إلى حساب المنصة من ${_selectedPm!.providerName}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '2) أدخل رقم العملية الواصل من إشعار التحويل:',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: claimCtrl,
                      textDirection: TextDirection.ltr,
                      decoration: const InputDecoration(
                        labelText: 'رقم العملية (من إشعار المحفظة/البنك)',
                        prefixIcon: Icon(Icons.receipt_long_rounded),
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (!arrived)
                      FilledButton.icon(
                        icon: busy
                            ? SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.onPrimary,
                                ),
                              )
                            : const Icon(Icons.task_alt_rounded),
                        label: const Text(
                          'تحقق من وصول الدفع وأرسل الرمز لهاتفي',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 12,
                          ),
                        ),
                        onPressed: busy
                            ? null
                            : () async {
                                setS(() {
                                  busy = true;
                                  flowError = null;
                                });
                                final r = await app.fin.directPayMarkArrived(
                                  userId: me.id,
                                  dpId: dpId!,
                                  claimRef: claimCtrl.text,
                                );
                                if (!ctx.mounted) return;
                                setS(() {
                                  busy = false;
                                });
                                if (!r.ok) {
                                  setS(() => flowError = r.message);
                                  return;
                                }
                                setS(() => arrived = true);
                                toast(context, r.message);
                              },
                      )
                    else ...[
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: A2Z.okSoftOf(ctx),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: A2Z.okOf(ctx).withValues(alpha: 0.35),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.sms_rounded,
                              color: A2Z.okOf(ctx),
                              size: 18,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'وصل الدفع ✓ — رمز التأكيد (6 خانات) أُرسل إلى هاتفك، أدخله هنا:',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: A2Z.okOf(ctx),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: codeCtrl,
                        textDirection: TextDirection.ltr,
                        keyboardType: TextInputType.number,
                        maxLength: 6,
                        decoration: const InputDecoration(
                          labelText: 'رمز التأكيد',
                          prefixIcon: Icon(Icons.password_rounded),
                          border: OutlineInputBorder(),
                          counterText: '',
                          contentPadding: EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      FilledButton.icon(
                        icon: busy
                            ? SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.onPrimary,
                                ),
                              )
                            : const Icon(Icons.check_circle_rounded),
                        label: const Text(
                          'تأكيد الرمز وجاهزية الدفع',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                        onPressed: busy
                            ? null
                            : () async {
                                final code = codeCtrl.text.trim();
                                if (code.length != 6) {
                                  setS(() => flowError = 'الرمز 6 خانات');
                                  return;
                                }
                                setS(() {
                                  busy = true;
                                  flowError = null;
                                });
                                // تحقق مبدئي قبل إغلاق الورقة — التحقق النهائي يحدث عند إنشاء الطلب
                                try {
                                  final dbi = await app.fin.db;
                                  final rows = await dbi.query(
                                    'direct_pay_intents',
                                    where: 'id = ?',
                                    whereArgs: [dpId],
                                  );
                                  final intent = rows.isNotEmpty
                                      ? rows.first
                                      : null;
                                  final exp = DateTime.tryParse(
                                    (intent?['codeExpiresAt'] ?? '') as String,
                                  );
                                  if (intent == null ||
                                      (intent['confirmCode'] ?? '') != code ||
                                      (exp != null &&
                                          exp.isBefore(DateTime.now()))) {
                                    setS(() {
                                      busy = false;
                                      flowError = 'رمز غير صحيح أو منتهي';
                                    });
                                    return;
                                  }
                                } catch (_) {}
                                if (!ctx.mounted) return;
                                setS(() {
                                  busy = false;
                                });
                                Navigator.pop(ctx);
                                if (!mounted) return;
                                setState(() {
                                  _directPayId = dpId;
                                  _directPayNumber = dpNumber;
                                  _directPayCode = code;
                                });
                                toast(
                                  context,
                                  'الدفع المباشر جاهز — أكمل الطلب الآن',
                                );
                              },
                      ),
                    ],
                  ],
                  if (flowError != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Text(
                        flowError!,
                        style: TextStyle(
                          fontSize: 11,
                          color: A2Z.destructiveOf(ctx),
                          fontWeight: FontWeight.w600,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSuccessScreen() {
    return Scaffold(
      // v16.9.12 (REQ العميل): شريط كحلي ثابت قديم → شريط الثيم الرسمي
      appBar: AppBar(
        title: const Text(
          'إيصال الطلب',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        automaticallyImplyLeading: false,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: A2Z.okSoftOf(context),
                shape: BoxShape.circle,
                border: Border.all(
                  color: A2Z.okOf(context).withValues(alpha: 0.5),
                  width: 3,
                ),
              ),
              child: Icon(
                Icons.check_rounded,
                color: A2Z.okOf(context),
                size: 54,
              ),
            ),
            const SizedBox(height: 16),
            Semantics(
              container: true,
              liveRegion: true,
              label: 'تم إتمام الطلب بنجاح',
              child: ExcludeSemantics(
                child: Text(
                  'تم إتمام الطلب بنجاح!',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w600,
                    color: A2Z.inkOf(context),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'تم تسجيل القيد المزدوج وحجز أمانة الطلب بنجاح',
              style: TextStyle(fontSize: 13, color: A2Z.ink3Of(context)),
            ),
            const SizedBox(height: 24),

            // بطاقة تفاصيل الإيصال
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: A2Z.surfaceOf(context),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: A2Z.lineOf(context)),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'رقم الطلب:',
                        style: TextStyle(
                          fontSize: 13,
                          color: A2Z.ink3Of(context),
                        ),
                      ),
                      Semantics(
                        container: true,
                        label: customerOrderReceiptSemanticsLabel(
                          title: _completedAllOrders.length > 1 ? 'أرقام الطلبات' : 'رقم الطلب',
                          value: _completedAllOrders.map((o) => o.code).join('، '),
                        ),
                        child: ExcludeSemantics(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                _completedAllOrders.length > 1
                                    ? '${_completedAllOrders.length} طلبات: ${_completedAllOrders.first.code} …'
                                    : _completedOrder!.code,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 15,
                                  color: A2Z.royalBlue,
                                ),
                              ),
                              if (_completedAllOrders.length > 1)
                                Text(
                                  _completedAllOrders.map((o) => o.code).join(' • '),
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    color: A2Z.ink3Of(context),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'رمز تسليم الكابتن (PIN):',
                        style: TextStyle(
                          fontSize: 13,
                          color: A2Z.ink3Of(context),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Theme.of(
                            context,
                          ).colorScheme.primary.withValues(alpha: 0.07),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: Theme.of(
                              context,
                            ).colorScheme.primary.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Semantics(
                          container: true,
                          label: customerOrderReceiptSemanticsLabel(
                            title: 'رمز تسليم الكابتن',
                            value: _completedOrder!.deliveryPin,
                          ),
                          child: ExcludeSemantics(
                            child: Text(
                              _completedOrder!.deliveryPin,
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 16,
                                letterSpacing: 4,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'الإجمالي المدفوع:',
                        style: TextStyle(
                          fontSize: 13,
                          color: A2Z.ink3Of(context),
                        ),
                      ),
                      Semantics(
                        container: true,
                        label: customerOrderReceiptSemanticsLabel(
                          title: 'الإجمالي المدفوع',
                          value:
                              '${Money.fmt(_completedGrandTotal > 0 ? _completedGrandTotal : _completedOrder!.total + _completedOrder!.deliveryFee)} ريال يمني',
                        ),
                        child: ExcludeSemantics(
                          child: Text(
                            '${Money.fmt(_completedGrandTotal > 0 ? _completedGrandTotal : _completedOrder!.total + _completedOrder!.deliveryFee)} ر.ي${_completedAllOrders.length > 1 ? ' (${_completedAllOrders.length} متاجر) ' : ''}',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 15,
                              color: A2Z.inkOf(context),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'طريقة الدفع:',
                        style: TextStyle(
                          fontSize: 13,
                          color: A2Z.ink3Of(context),
                        ),
                      ),
                      Semantics(
                        container: true,
                        label: customerOrderReceiptSemanticsLabel(
                          title: 'طريقة الدفع',
                          value: _completedOrder!.isPrepaid
                              ? 'مدفوع من المحفظة'
                              : 'نقدي عند الاستلام',
                        ),
                        child: ExcludeSemantics(
                          child: Text(
                            _completedOrder!.isPrepaid
                                ? 'مدفوع من المحفظة'
                                : 'نقدي عند الاستلام',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                              color: A2Z.inkOf(context),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 28),

            // أزرار الانتقال
            Semantics(
              button: true,
              label: 'تتبع مسار الطلب والكابتن مباشرة',
              child: ElevatedButton.icon(
                onPressed: () {
                  Navigator.pushReplacement(
                    context,
                    MaterialPageRoute(
                      builder: (_) => CustomerOrderTrackingView(
                        orderId: _completedOrder!.id,
                      ),
                    ),
                  );
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: A2Z.royalBlue,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    vertical: 16,
                    horizontal: 24,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  minimumSize: const Size.fromHeight(50),
                ),
                icon: const Icon(Icons.two_wheeler, size: 22),
                label: const Text(
                  'تتبع مسار الطلب والكابتن مباشرة →',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Semantics(
              button: true,
              label: 'متابعة التسوق',
              child: OutlinedButton(
                onPressed: () => Navigator.pop(context),
                style: OutlinedButton.styleFrom(
                  foregroundColor: A2Z.inkSoftOf(context),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  minimumSize: const Size.fromHeight(48),
                ),
                child: const Text(
                  'متابعة التسوق',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
