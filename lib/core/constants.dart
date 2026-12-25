// ============================================================
// A2Z HORIZON — الثوابت (مطابقة لمشروع الويب v15)
// ============================================================

class Roles {
  static const admin = 'ADMIN';
  static const client = 'CLIENT';
  static const merchant = 'MERCHANT';
  static const cashier = 'CASHIER';
  static const driver = 'DRIVER';
  static const agent = 'AGENT'; // وكيل تغذية — تغذية/استرداد/تسوية فقط (REQ العميل)
  // v16.51 (طلب العميل): مديرو الغرف — شبكات واي فاي وشركات التوصيل المعتمدة
  static const network = 'NETWORK'; // مدير شبكة واي فاي معتمدة
  static const delivery = 'DELIVERY'; // مدير شركة توصيل معتمدة

  static const labels = {
    admin: 'مدير النظام',
    client: 'عميل',
    merchant: 'تاجر',
    cashier: 'كاشير',
    driver: 'كابتن توصيل',
    agent: 'وكيل تغذية',
    network: 'مدير شبكة واي فاي',
    delivery: 'مدير شركة توصيل',
  };
}

class UserStatus {
  static const active = 'ACTIVE';
  static const pending = 'PENDING';
  static const suspended = 'SUSPENDED';
}

class Kyc {
  static const unverified = 'UNVERIFIED';
  static const verified = 'VERIFIED';
}

/// حسابات دفتر الأستاذ (مطابقة لـ src/lib/engine/accounts.ts)
class Acct {
  static const trustBanks = '1101'; // بنوك الأمانة — أصول
  static const clearing = '1103'; // مقاصة الأمانة — جسر رصيده صفر
  static const treasury = '1201'; // خزينة المنصة — إيرادات
  static const clientCash = '2101'; // أمانة عملاء — كاش
  static const clientMetals = '2102'; // أمانة عملاء — ذهب وفضة
  static const merchantEscrow = '2103'; // أمانة تجار
  static const providerEscrow = '2104'; // أمانة مزودين
  static const logisticsEscrow = '2105'; // أمانة لوجستيات
  static const vouchersEscrow = '2106'; // أمانة القسائم — قيمة القسائم غير المستخدمة
  static const giftEscrow = '2107'; // أمانة إهداء السلات — رصيد السلة المحجوز
  static const merchantPending = '2108'; // مستحقات التجار المعلقة — رصيد مستحق قابل للتسوية
  static const equity = '3001'; // رأس المال التأسيسي — تُحمَّل عليه تسويات المطابقة الافتتاحية

  static const names = {
    trustBanks: 'بنوك الأمانة',
    clearing: 'مقاصة الأمانة',
    treasury: 'خزينة المنصة',
    clientCash: 'أمانة عملاء — كاش',
    clientMetals: 'أمانة عملاء — ذهب وفضة',
    merchantEscrow: 'أمانة تجار',
    providerEscrow: 'أمانة مزودين',
    logisticsEscrow: 'أمانة لوجستيات',
    vouchersEscrow: 'أمانة القسائم',
    giftEscrow: 'أمانة إهداء السلات',
    merchantPending: 'مستحقات التجار المعلقة',
    equity: 'رأس المال التأسيسي',
  };

  static const liabilities = [clientCash, clientMetals, merchantEscrow, providerEscrow, logisticsEscrow, vouchersEscrow, giftEscrow, merchantPending];
}

class Currencies {
  static const all = ['YER', 'SAR', 'USD', 'AED', 'EGP'];
  static const names = {
    'YER': 'ريال يمني',
    'SAR': 'ريال سعودي',
    'USD': 'دولار أمريكي',
    'AED': 'درهم إماراتي',
    'EGP': 'جنيه مصري',
  };
  static const symbols = {'YER': 'ر.ي', 'SAR': 'ر.س', 'USD': '\$', 'AED': 'د.إ', 'EGP': 'ج.م'};

  // ---------- v16.8: تخصيص العملة (REQ العميل) ----------
  // «قفل العملة للمستخدم: يستطيع المستخدم تغيير رمز العملة إلى ما يشاء» —
  // تجاوز وقت التشغيل للاسم والرمز يُحفظ محلياً ويُطبق على كل تنسيقات
  // المبالغ في التطبيق كله (Money.fmt / ServerAmt.withCur / أي استخدام
  // مباشر للخرائط أدناه) دون تغيير الوحدة المالية المخزنة إطلاقاً.
  static final Map<String, String> _nameOverrides = {};
  static final Map<String, String> _symbolOverrides = {};

  /// الاسم المعروض: التجاوز المخصص أولاً ثم الاسم الرسمي ثم الكود
  static String nameOf(String cur) => _nameOverrides[cur] ?? names[cur] ?? cur;

  /// الرمز المعروض: التجاوز المخصص أولاً ثم الرمز الرسمي ثم الكود
  static String symbolOf(String cur) => _symbolOverrides[cur] ?? symbols[cur] ?? cur;

  /// حفظ تخصيص مستخدم (null يزيل التخصيص ويعيد الرسمي)
  static void setCustom(String cur, {String? name, String? symbol}) {
    if (name != null && name.trim().isNotEmpty) {
      _nameOverrides[cur] = name.trim();
    } else {
      _nameOverrides.remove(cur);
    }
    if (symbol != null && symbol.trim().isNotEmpty) {
      _symbolOverrides[cur] = symbol.trim();
    } else {
      _symbolOverrides.remove(cur);
    }
  }

  /// خريطة الرموز المدمجة (الرسمي + التجاوز) — استعملها في كل القراءات
  static Map<String, String> get mergedSymbols => {...symbols, ..._symbolOverrides};

  static bool isCustomized(String cur) =>
      _nameOverrides.containsKey(cur) || _symbolOverrides.containsKey(cur);
}

class Countries {
  static const all = ['YE', 'SA', 'AE', 'EG', 'US'];
  static const names = {'YE': 'اليمن', 'SA': 'السعودية', 'AE': 'الإمارات', 'EG': 'مصر', 'US': 'أمريكا'};
  static const currency = {'YE': 'YER', 'SA': 'SAR', 'AE': 'AED', 'EG': 'EGP', 'US': 'USD'};
  /// رمز الاتصال الدولي — يُعرض بادئةً لحقل الهاتف في التسجيل (v16.19)
  static const dial = {'YE': '+967', 'SA': '+966', 'AE': '+971', 'EG': '+20', 'US': '+1'};

  /// عملات الجيوب النقدية الثلاثة لعميل بحسب بلد إقامته (بترتيب أرقام الجيوب
  /// 1→3) — قاعدة واحدة للتسجيل المحلي ولترحيل القاعدة: عملة البلد، ثم الريال
  /// السعودي (أو اليمني إن كانت عملة البلد الريال)، ثم الدولار (أو اليمني إن
  /// كانت عملة البلد الدولار — كان العميل المسجَّل ببلد أمريكا يحصل على جيبين
  /// بالدولار وبلا جيب يمني).
  static List<String> walletCurrencies(String country) {
    final cur = currency[country] ?? 'YER';
    final second = cur == 'SAR' ? 'YER' : 'SAR';
    final third = (cur == 'USD' || second == 'USD') ? 'YER' : 'USD';
    return [cur, second, third];
  }
}

class Ops {
  static const deposit = 'DEPOSIT';
  static const withdraw = 'WITHDRAW';
  static const transfer = 'TRANSFER';
  static const gift = 'GIFT';
  static const familyFund = 'FAMILY_FUND';
  static const familyWithdraw = 'FAMILY_WITHDRAW';
  static const purchase = 'PURCHASE';
  static const metalBuy = 'METAL_BUY';
  static const metalSell = 'METAL_SELL';
  static const exchange = 'CURRENCY_EXCHANGE';
  static const branchSupply = 'BRANCH_SUPPLY';
  static const merchantFundUser = 'MERCHANT_FUND_USER';
  static const merchantPayMerchant = 'MERCHANT_PAY_MERCHANT';
  static const refund = 'REFUND';
  static const cashierSale = 'CASHIER_SALE';
  static const cashDeposit = 'CASH_DEPOSIT';
  static const billPayment = 'BILL_PAYMENT';
  static const providerSettle = 'PROVIDER_SETTLE';
  static const deliveryFee = 'DELIVERY_FEE';
  static const driverPayout = 'DRIVER_PAYOUT';
  static const redeemReward = 'REDEEM_REWARD';
  static const openingAdjust = 'OPENING_ADJUST'; // تسوية مطابقة الأمانة الافتتاحية
  // النظام المالي الموسع (REQ العميل 2/12)
  static const voucherIssue = 'VOUCHER_ISSUE'; // إصدار قسيمة
  static const voucherRedeem = 'VOUCHER_REDEEM'; // استعمال قسيمة في الدفع
  static const giftBasket = 'GIFT_BASKET'; // حجز رصيد إهداء سلة مشتريات
  static const giftBasketPay = 'GIFT_BASKET_PAY'; // دفع طلب من سلة إهداء
  static const directPay = 'DIRECT_PAY'; // دفع مباشر من محفظة/بنك (بدون تغذية)
  static const merchantPendingSettle = 'MERCHANT_PENDING_SETTLE'; // تسوية الرصيد المستحق للتاجر
  static const pfoPay = 'PAY_FOR_OTHERS'; // الدفع عن الآخرين

  static const labels = {
    openingAdjust: 'تسوية مطابقة الأمانة',
    deposit: 'إيداع',
    withdraw: 'سحب نقدي',
    transfer: 'تحويل',
    gift: 'إهداء',
    familyFund: 'تغذية عائلية',
    familyWithdraw: 'سحب رب الأسرة',
    purchase: 'تسوق',
    metalBuy: 'شراء معدن',
    metalSell: 'بيع معدن',
    exchange: 'تبديل عملة',
    branchSupply: 'توريد للمركز',
    merchantFundUser: 'تاجر يغذي مستخدماً',
    merchantPayMerchant: 'سداد تاجر لمورد',
    refund: 'استرداد',
    cashierSale: 'بيع رقمي كاشير',
    cashDeposit: 'إيداع مبيعات نقدية',
    billPayment: 'دفع فاتورة',
    providerSettle: 'تسديد مزود',
    deliveryFee: 'أجرة توصيل',
    driverPayout: 'صرف أتعاب كابتن',
    redeemReward: 'استبدال نقاط',
    voucherIssue: 'إصدار قسيمة',
    voucherRedeem: 'دفع بقسيمة',
    giftBasket: 'حجز سلة إهداء',
    giftBasketPay: 'دفع من سلة إهداء',
    directPay: 'دفع مباشر (محفظة/بنك)',
    merchantPendingSettle: 'تسوية رصيد مستحق',
    pfoPay: 'دفع عن الآخرين',
  };

  /// العمليات التي تخص سجل القيود للعميل
  static const clientVisible = [
    deposit, withdraw, transfer, gift, familyFund, familyWithdraw, purchase,
    metalBuy, metalSell, exchange, billPayment, refund, redeemReward,
  ];
}

class OrderStatus {
  static const pending = 'PENDING';
  static const confirmed = 'CONFIRMED';
  static const inDelivery = 'IN_DELIVERY';
  static const delivered = 'DELIVERED';
  static const cancelled = 'CANCELLED';

  static const labels = {
    pending: 'بانتظار تأكيد المتجر',
    confirmed: 'مؤكد — بانتظار الكابتن',
    inDelivery: 'قيد التوصيل',
    delivered: 'تم التسليم',
    cancelled: 'ملغي',
  };
}

class MetalType {
  static const gold = 'GOLD';
  static const silver = 'SILVER';
  static const labels = {gold: 'ذهب', silver: 'فضة'};
  static const emoji = {gold: '🥇', silver: '🥈'};
}

class SettingsKeys {
  static const fx = 'fx_'; // fx_YER = 1.0 (YER لكل وحدة)
  static const goldPrice = 'metal_gold_price'; // YER لكل غرام
  static const silverPrice = 'metal_silver_price';
  static const deliveryFee = 'delivery_fee'; // أجرة التوصيل الأساسية
  static const commissionBps = 'commission_bps'; // عمولة المنصة من قيمة الطلب
  static const cashbackBps = 'cashback_bps'; // كاش باك من التسوق
  static const posCashbackBps = 'pos_cashback_bps'; // كاش باك من نقطة البيع
  static const posFeeBps = 'pos_fee_bps'; // عمولة نقطة البيع الرقمي
  static const jeCounter = 'seq_je';
  static const ordCounter = 'seq_ord';
  static const saleCounter = 'seq_sale';
  static const limitUnverifiedUsd = 'limit_unverified_usd'; // 500
  static const limitVerifiedUsd = 'limit_verified_usd'; // 2000
  static const vpnRequired = 'security.vpnRequired';

  // REQ العميل 30/11
  static const payPocketCurrency = 'pay.pocketCurrency'; // null/'' = من أي جيب • أو رمز عملة الجيب المخصص
  static const payPinHash = 'security.payPinHash'; // SHA-256 لرمز الدفع (6 أرقام) — نفس الرمز للفواتير والطلبات
  static const payPinEnabled = 'security.payPinEnabled';
  static const displayName = 'profile.displayName'; // اسم العرض (أجزاء من الاسم المسجل)
}

/// سقوف العائلة عبر الدول (بالدولار) — مطابقة للويب
class FamilyLimits {
  static const unverifiedDailyUsd = 500.0;
  static const unverifiedMonthlyUsd = 2000.0;
  static const verifiedDailyUsd = 2000.0;
  static const verifiedMonthlyUsd = 5000.0;
}

/// حماية من المضاربة: ممنوع بيع المعدن قبل 4 ساعات من آخر شراء
const metalSellLockHours = 4;
