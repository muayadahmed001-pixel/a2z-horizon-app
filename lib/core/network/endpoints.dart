/// مسارات الـ REST API في الواجهة الخلفية Next.js
class Endpoints {
  // ---------- المصادقة والحساب (Auth) ----------
  static const String login = '/auth/login';
  static const String register = '/auth/register';
  static const String verifyOtp = '/auth/verify-otp';
  static const String logout = '/auth/logout';
  static const String me = '/auth/me';
  static const String lookup = '/auth/lookup';
  static const String changePassword = '/auth/change-password';
  static const String kycSubmit = '/auth/kyc-submit';
  static const String countries = '/auth/countries';

  // ---------- المحافظ والجيوب (Wallets & Pockets) ----------
  static const String walletPockets = '/wallet/pockets';
  static const String switchCurrency = '/wallet/switch-currency';
  static const String displayCurrency = '/wallet/display-currency';

  // ---------- العمليات المالية والتحويلات (Transactions & Ledger) ----------
  static const String txRates = '/tx/rates';
  static const String txFxQuote = '/tx/fx-quote';
  static const String txDeposit = '/tx/deposit';
  static const String txWithdraw = '/tx/withdraw';
  static const String txTransfer = '/tx/transfer';
  static const String txGift = '/tx/gift';
  static const String txExchange = '/tx/exchange';
  static const String txMetalBuy = '/tx/metal-buy';
  static const String txMetalSell = '/tx/metal-sell';
  static const String txRedeem = '/tx/redeem';
  static const String txMerchantPay = '/tx/merchant-pay';
  static const String txPaymentStart = '/tx/payment-start';
  static const String txPaymentReserve = '/tx/payment-reserve';
  static const String txPaymentRelease = '/tx/payment-release';
  static const String txPaymentCapture = '/tx/payment-capture';
  static const String txPaymentStatus = '/tx/payment-status';

  // ---------- السوق التجاري والطلبات (Market & Cart) ----------
  static const String stores = '/market/stores';
  static const String products = '/market/products';
  static const String cart = '/market/cart';
  static const String cartAdd = '/market/cart-add';
  static const String cartUpdate = '/market/cart-update';
  static const String cartClear = '/market/cart-clear';
  static const String checkout = '/market/checkout';
  static const String myOrders = '/market/orders-my';
  static const String inquiriesMy = '/market/inquiries-my';

  // ---------- عمليات المتاجر والكباتن (Orders Lifecycle) ----------
  static const String storeOrders = '/orders/store-orders';
  static const String confirmOrder = '/orders/confirm';
  static const String cancelOrder = '/orders/cancel';
  static const String deliverOrder = '/orders/deliver';
  static const String driverQueue = '/orders/driver-queue';
  static const String driverHistory = '/orders/driver-history';

  // ---------- بوابة التاجر (Merchant Portal) ----------
  // إصلاح P0: التاجر المعتمد عبر الخادم يجلب متاجر شجرته من الخادم
  static const String merchantMyStores = '/merchant/my-stores';
  static const String merchantMyTree = '/merchant/my-tree';

  // ---------- طلبات الانضمام (Join Requests) ----------
  static const String submitJoin = '/join/submit';
}
