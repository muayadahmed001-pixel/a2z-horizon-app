/// مسارات الـ REST API في الواجهة الخلفية Next.js
class Endpoints {
  // ---------- وصف الخادم (Server Meta — v16.3: كشف إصدار الخادم وميزاته) ----------
  static const String meta = '/api/meta';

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
  // v16.53.0 (موافقة العميل 02/01): رفع طلبات محرك الجهاز إلى الخادم (mirror — لا تنفيذ مال مزدوج)
  static const String ordersSync = '/market/orders/sync';
  // قائمة طلبات متجر (للتاجر/موظفه) — تشمل طلبات أجهزة العملاء المرفوعة
  static const String marketOrders = '/market/orders';
  static const String inquiriesMy = '/market/inquiries-my';

  // ---------- عمليات المتاجر والكباتن (Orders Lifecycle) ----------
  static const String storeOrders = '/orders/store-orders';
  static const String customerOrders = '/orders/customer-orders';
  static const String confirmOrder = '/orders/confirm';
  static const String cancelOrder = '/orders/cancel';
  static const String deliverOrder = '/orders/deliver';
  static const String driverQueue = '/orders/driver-queue';
  static const String driverHistory = '/orders/driver-history';
  static const String assignDriver = '/orders/assign-driver';
  static const String driverAccept = '/orders/driver-accept';
  // v16.46.1: عقد التوصيل الكامل على الخادم — ملف الكابتن (توفر/مركبة)،
  // مرحلة الرحلة المشتركة بين الأجهزة، بلاغ التعثر، موقع GPS الحي،
  // واستعادة إيصال التسليم بعد انقطاع الشبكة
  static const String driverProfile = '/orders/driver-profile';
  static const String driverStage = '/orders/driver-stage';
  static const String driverIssue = '/orders/driver-issue';
  static const String driverLocation = '/orders/driver-location';
  static const String handoffReceipt = '/orders/handoff-receipt';

  // ---------- فريق العمل (Merchant Staff — عقد الدعوات v3) ----------
  // الخادم لا يسمح بإسناد مباشر؛ التدفق: دعوة → موافقة الموظف → دور موثق
  static const String staffTeam = '/merchant/staff-team';
  static const String staffInvitations = '/merchant/staff-invitations';
  static const String staffInvite = '/merchant/staff-invite';
  static const String staffInvitationCancel = '/merchant/staff-invitation-cancel';
  static const String staffInvitationRespond = '/merchant/staff-invitation-respond';
  static const String removeStaff = '/merchant/remove-staff';
  static const String staffGrantReview = '/merchant/staff-grant-review';
  static const String staffRevocationReview = '/merchant/staff-revocation-review';

  // ---------- بوابة التاجر (Merchant Portal) ----------
  // إصلاح P0: التاجر المعتمد عبر الخادم يجلب متاجر شجرته من الخادم
  static const String merchantMyStores = '/merchant/my-stores';
  static const String merchantStoreUpdate = '/merchant/store-update';
  static const String merchantMyTree = '/merchant/my-tree';

  // ---------- طلبات الانضمام (Join Requests) ----------
  static const String submitJoin = '/join/submit';
  static const String myJoin = '/join/my';

  // ---------- الإشعارات من الخادم (v16.1 — إصلاح: إشعارات الخادم لم تكن تصل للتطبيق) ----------
  static const String notifyMy = '/notify/my';
  static const String notifyReadAll = '/notify/read-all';

  // ---------- الغرف: تسجيل مزودي الخدمة الذاتي (REQ العميل 29/11) ----------
  // أصحاب شبكات الواي فاي + شركات التوصيل — التقديم من نفس البوابة
  static const String registryMy = '/registry/my';
  static const String registrySubmit = '/registry/submit';

  // ---------- v16.48 (طلب العميل 02/01): بوابة المزود — سلسلة /api/registry ----------
  // كل العقود موجودة ومختبرة في الخلفية (tests/wifi-*.test.ts وdelivery-*.test.ts)
  // — اللوحة استهلاك لها فقط، بلا أي تعديل خلفي. عمليات التسجيل والتخطيط
  // والمراجعة كلها IdempotencyKey + expectedRevision وتفعيلها بيد الإدارة.
  static const String registryWorkspaces = '/registry/workspaces';
  static const String registryWorkspace = '/registry/workspace';
  static const String registryWorkspaceDraftSave = '/registry/workspace-draft-save';
  static const String registryTeam = '/registry/team';
  static const String registryTeamInvitations = '/registry/team-invitations';
  static const String registryTeamInvite = '/registry/team-invite';
  static const String registryTeamChangeRole = '/registry/team-change-role';
  static const String registryTeamRevoke = '/registry/team-revoke';
  static const String registryTeamRespond = '/registry/team-respond';
  static const String registryWifiCatalog = '/registry/wifi-catalog';
  static const String registryWifiPlanSave = '/registry/wifi-plan-save';
  static const String registryWifiPlanDisable = '/registry/wifi-plan-disable';
  static const String registryWifiStockBatches = '/registry/wifi-stock-batches';
  static const String registryWifiStockImport = '/registry/wifi-stock-import';
  static const String registryWifiStockRevoke = '/registry/wifi-stock-revoke';
  static const String registryWifiReadiness = '/registry/wifi-readiness';
  static const String registryWifiReadinessSubmit = '/registry/wifi-readiness-submit';
  static const String registryWifiFulfillment = '/registry/wifi-fulfillment';
  static const String registryWifiFulfillmentPropose = '/registry/wifi-fulfillment-propose';
  static const String registryDeliverySetup = '/registry/delivery-setup';
  static const String registryDeliveryZoneSave = '/registry/delivery-zone-save';
  static const String registryDeliveryZoneDisable = '/registry/delivery-zone-disable';
  static const String registryDeliveryRosterSave = '/registry/delivery-roster-save';
  static const String registryDeliveryRosterDisable = '/registry/delivery-roster-disable';
  static const String registryDeliveryReadiness = '/registry/delivery-readiness';
  static const String registryDeliveryReadinessSubmit = '/registry/delivery-readiness-submit';

  // ---------- وكيل التغذية (Agent Wallet — REQ العميل 28/11) ----------
  static const String agentList = '/agent/agents';
  static const String agentMyWallet = '/agent/my-wallet';
  static const String agentRequests = '/agent/requests';
  static const String agentMyRequests = '/agent/my-requests';
  static const String agentSettlements = '/agent/settlements';
  static const String agentHistory = '/agent/history';
  static const String agentRequestFund = '/agent/request-fund';
  static const String agentRequestRefund = '/agent/request-refund';
  static const String agentCancelRequest = '/agent/cancel-request';
  static const String agentApprove = '/agent/approve';
  static const String agentReject = '/agent/reject';
  // v16.46.5 (عقد الخادم v3): التغذية النقدية الموثّقة بمرحلتين — معاينة بلا
  // قيد مالي (feed-user-review) ثم تنفيذ بمفتاح العملية ذاته من المعاينة
  // (feed-user-v3 بترويسة X-Idempotency-Key). المسار القديم feed-user موقوف
  // على الخادم نهائياً (503) ومسار refund-user موقوف كذلك — لا يجوز استدعاؤهما.
  static const String agentFeedUserReview = '/agent/feed-user-review';
  static const String agentFeedUserV3 = '/agent/feed-user-v3';
  static const String agentSettleRequest = '/agent/settle-request';
  // REQ العميل 30/11: حدود الوكيل الذاتية + عمولاته + حساباته + سجل الدردشة المحفوظ + معاينة الرسوم
  static const String agentQuote = '/agent/quote';
  static const String agentRequestMessage = '/agent/request-message';
  static const String agentMyLimits = '/agent/my-limits';
  static const String agentMyAccounts = '/agent/my-accounts';

  // ---------- تغذية الحساب عبر بنك/محفظة: حسابات المنصة + مطالبات الإيداع (مطابقة الاسم + تحقق بشري) ----------
  static const String platformAccounts = '/wallet/platform-accounts';
  static const String depositClaim = '/wallet/deposit-claim';
  static const String depositClaims = '/wallet/deposit-claims';
  static const String depositClaimCancel = '/wallet/deposit-claim-cancel';

  // ---------- استرداد الرصيد عبر المنصة (بنك/محفظة): حجز + موافقة بشرية ----------
  static const String redeemQuote = '/tx/redeem-quote';
  static const String redeemRequest = '/tx/redeem-request';
  static const String redeemRequests = '/tx/redeem-requests';

  // ---------- تسوية/دفع التاجر: حجز + موافقة بشرية ----------
  static const String merchantPayoutQuote = '/merchant/payout-quote';
  static const String merchantPayoutRequest = '/merchant/payout-request';
  static const String merchantPayoutRequests = '/merchant/payout-requests';

  // ---------- اسم العرض ----------
  static const String profileDisplayName = '/auth/profile-display-name';

  // ---------- إدارة الوكلاء (Admin — Agents) ----------
  static const String adminAgentList = '/admin/agent-list';
  static const String adminAgentRequests = '/admin/agent-requests';
  static const String adminAgentCreate = '/admin/agent-create';
  static const String adminAgentToggle = '/admin/agent-toggle';
  static const String adminAgentFund = '/admin/agent-fund';
  static const String adminAgentSettleResolve = '/admin/agent-settle-resolve';

  // ---------- حوكمة الجليبة v16 — تحكم الإدارة الكامل ----------
  static const String adminAgentFundDeduct = '/admin/agent-fund-deduct';
  static const String adminAgentControls = '/admin/agent-controls';
  static const String adminAgentHistory = '/admin/agent-history';

  // ---------- إعدادات وحدود النظام عبر الخادم (Admin — v16: نهاية الإعدادات الشبحية) ----------
  static const String adminSettings = '/admin/settings';
  static const String adminSettingsSet = '/admin/settings-set';
  static const String adminLimits = '/admin/limits';
  static const String adminLimitUpdate = '/admin/limit-update';

  // v16.46.5 (توجيه المالك: «ما يجب التحقق من الخادم يجب التحقق من الخادم»):
  // أرقام KPI مركز القيادة (مستخدمون/متاجر/طلبات/قيود + مجموعات KYC) من
  // الخادم أولاً عند الاتصال — GET /admin/overview (قراءة فقط)؛ الأوفلاين
  // أو 403/404 يسقط لأرقام قاعدة الجهاز في الواجهة.
  static const String adminOverview = '/admin/overview';

  // ---------- إعدادات تشغيلية عامة (v16.5.1 — احتياط الأدمن) ----------
  // GET عام بلا مصادقة: حالة التغذية (مفعّلة/موقوفة — نقدي فقط) لعرضها في مركز التغذية
  static const String settingsPublic = '/settings/public';

  // ---------- مراجعة الإدارة: طلبات الانضمام + الغرف + التوثيق + الإشعارات ----------
  static const String adminJoinList = '/admin/join-list';
  static const String adminJoinApprove = '/admin/join-approve';
  static const String adminJoinReject = '/admin/join-reject';
  static const String adminRegistryList = '/admin/registry-list'; // POST فقط على الخادم
  static const String adminRegistryApprove = '/admin/registry-approve';
  static const String adminRegistryReject = '/admin/registry-reject';
  static const String adminKycQueue = '/admin/kyc-queue';
  static const String adminKycReview = '/admin/kyc-review';
  static const String notifyRead = '/notify/read';

  // ---------- إدارة: مطالبات الإيداع + طلبات الصرف + الرسوم المعلقة (2107) ----------
  static const String adminDepositClaims = '/admin/deposit-claims';
  static const String adminDepositClaimReview = '/admin/deposit-claim-review';
  static const String adminPayoutRequests = '/admin/payout-requests';
  static const String adminPayoutRequestReview = '/admin/payout-request-review';
  static const String adminFeesHold = '/admin/fees-hold';
  static const String adminFeesRelease = '/admin/fees-release';

  // ---------- النظام المالي الموسع (REQ العميل 2/12) — نسخة الخادم للربط ----------
  static const String financePmList = '/finance/pm-list';
  static const String financePmAdd = '/finance/pm-add';
  static const String financePmDelete = '/finance/pm-delete';
  static const String financePmDefault = '/finance/pm-default';
  static const String financeDpStart = '/finance/dp-start';
  static const String financeDpArrived = '/finance/dp-arrived';
  static const String financeDpConfirm = '/finance/dp-confirm';
  static const String financeDpCancel = '/finance/dp-cancel';
  static const String financeDpList = '/finance/dp-list';
  static const String financeVoucherSend = '/finance/voucher-send';
  static const String financeVoucherList = '/finance/voucher-list';
  static const String financeVoucherCancel = '/finance/voucher-cancel';
  static const String financeGiftCreate = '/finance/gift-create';
  static const String financeGiftList = '/finance/gift-list';
  static const String financeGiftCancel = '/finance/gift-cancel';
  static const String financePfoAllowees = '/finance/pfo-allowees';
  static const String financePfoSetAllowee = '/finance/pfo-set-allowee';
  static const String financePfoRemoveAllowee = '/finance/pfo-remove-allowee';
  static const String financePfoRequest = '/finance/pfo-request';
  static const String financePfoIncoming = '/finance/pfo-incoming';
  static const String financePfoMyRequests = '/finance/pfo-my-requests';
  static const String financePfoRespond = '/finance/pfo-respond';
  static const String financePfoPay = '/finance/pfo-pay';
  static const String financeChatSend = '/finance/chat-send';
  static const String financeChatThread = '/finance/chat-thread';
  static const String financeChatThreads = '/finance/chat-threads';
  static const String financePendingSummary = '/finance/pending-summary';
  static const String financePendingItems = '/finance/pending-items';
  static const String financePendingSettle = '/finance/pending-settle';

  // ---------- v16.25: عروض السوق + مكاتب التوصيل + تتبع الإعلانات ----------
  static const String marketOffersList = '/market/offers-list';
  static const String marketDeliveryOffices = '/market/delivery-offices';
  static const String marketAdTrack = '/market/ad-track';
  static const String adminDeliveryOffices = '/admin/delivery-offices';
  static const String adminDeliveryOfficeSave = '/admin/delivery-office-save';
  static const String adminDeliveryOfficeToggle = '/admin/delivery-office-toggle';
}
