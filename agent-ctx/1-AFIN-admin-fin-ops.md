# سجل عمل الوكيل 1-AFIN — وحدة العمليات المالية للإدارة (Admin Financial-Ops)

- التاريخ: الجلسة الحالية
- التطبيق: /home/z/my-project/work/a2z-horizon-app (Flutter 3.35.4)
- الواجهة الخلفية: /home/z/my-project/work/a2z-horizon-backend (ccb3aea)

## الملكية (ملفاتي حصرياً — لم يُلمس غيرها)

| # | الملف | الحالة |
|---|---|---|
| 1 | `lib/data/api/admin_fin_api.dart` | جديد (527 سطراً) |
| 2 | `lib/ui/admin/admin_banking_view.dart` | إعادة بناء كاملة بالخادم (1746) |
| 3 | `lib/ui/admin/admin_bank_module_view.dart` | جديد (1270) |
| 4 | `lib/ui/admin/admin_reconciliation_view.dart` | جديد (1277) |
| 5 | `lib/ui/admin/admin_settlements_view.dart` | جديد (768) |
| 6 | `lib/ui/admin/admin_reservations_view.dart` | جديد (282) |
| 7 | `lib/ui/admin/admin_deposited_cash_view.dart` | جديد (297) |
| 8 | `lib/ui/admin/admin_escrow_review_view.dart` | جديد (1166) |
| 9 | `lib/ui/admin/admin_disputes_aml_view.dart` | امتداد تبويب ثالث (1246) |

لم يُلمس: admin_portal.dart وكل ملفات وكلاء آخرين (إجمالي analyze للتطبيق فيه أخطاء
الآخرين المؤقتة فقط — ملفاتي صفر أخطاء/تحذيرات).

## ما نُفذ

### 1) طبقة API موحدة — lib/data/api/admin_fin_api.dart
- دوال مساعدة عامة: `serverRows/serverRowsOf/serverText/serverMoney/serverMap/serverJson/serverInt/serverBool`
  (دلالات server_market_view السطرية 15-27).
- `AdminFinApi.instance` (داخلها `ApiClient.instance`): كل المسارات كثوابت + غلافات
  مكتوبة النوع لكل إجراء:
  - admin: banks, banking-overview, trust-overview, bank-account-statement, bank-event,
    reconcile, reconcile-bank, reconciliation-run(s), reconciliation-review,
    hold-reconciliation, provider-reconcile, settlement-build/submit/acknowledge/settle,
    settlement-batches, settle-provider, reservations, reservation-release,
    deposited-cash-return-claims(cursor).
  - bank: accounts-balance, payments(POST), payments-status, statements(from/to), webhooks.
  - escrow: list, detail, review, prepare, release-review, release, cancel, operation-status.
  - consent: pending, collection-review, resolve-collection-v1, collection-status, resolve-refund(رفض فقط).
  - مساندة: wallet/pockets و auth/lookup (لجيب المصدر/المستلم في الضمان والتحصيل).
- كل POST مالي يرسل X-Idempotency-Key (توليد جديد). العمليات ثنائية الطور
  (escrow prepare/release و consent resolve-collection) تُعيد استخدام مفتاح المعاينة
  الذي أصدره الخادم لأن التوكن موثّق بذلك المفتاح (verifyP2PReview/verifyQuote
  يتحققان nonce === key).

### 2) المصرفية (admin_banking_view) — 5 تبويبات = 5 إجراءات
banking-overview (المحافظ الست كاملة الحقول) / banks (دول+كيانات+بنوك+حسابات بالأغراض)
/ bank-account-statement (تحديث كشف بالحساب+الرصيد) / trust-overview (كل العملات
بكسر التوزيع التسعة + التغذية/المحروق/قبل التسوية + المكافآت + المعادن + ختم الشهادة
+ حالة hold المدمجة) / bank-event (محاكي إشعار: حساب+اتجاه+مبلغ+مرجع اختياري+بيان).
حافظنا على بطاقة «خزينة الرسوم والمطالبات» أعلى الشاشة (تنقل لـ AdminTreasuryView).

### 3) وحدة التكامل المصرفي (admin_bank_module_view) — المواصفة 9
9.1 accounts-balance (حساب+استعلام+الرد الكامل مع التحذير اللحظي) / 9.2 payments
(تعليمة دفع POST: حساب+اتجاه+مبلغ+غرض+مستفيد) / 9.3 payments-status (بالمرجع) /
9.5 statements (حساب+من+إلى، قائمة حركات بحد أقصى عرض قابلة للتمرير) / 9.4 webhooks
(نموذج الحقول الست الإلزامية كاملة توقيع HMAC — الرد برفض الخادم عند توقيع خاطئ).

### 4) المطابقة (admin_reconciliation_view) — 5 تبويبات
الفحوص السبعة (reconcile POST بتأكيد تحذيري «أي فشل يوقف النظام») /
المطابقة البنكية (reconciliation-run بحساب وفترة + سجل reconciliation-runs مع
breakdown الفروق + reconciliation-review بمبرر ≥5 أحرف) /
مطابقة بنك حقيقي (reconcile-bank: TrustBank id + actualBalance) /
الأرصدة المحجوزة (hold-reconciliation كامل: حالة/اكتمال المسح/قيم لكل عملة/
رموز الملاحظات/نقاط المكافآت/تفويضات POS/توزيع المصادر السبعة بالدلاء السبعة) /
تسوية المزود (provider-reconcile: matched + نوايا مقابل قيود لكل عملة + mismatches).

### 5) التسويات (admin_settlements_view) — 3 تبويبات
دفعات التسوية (settlement-batches مع تفصيل مستحقات كل تاجر وأزمنة الدورة وسجل
الحالة + أزرار دورة الحياة: submit/acknowledge بمرجع بنك حقيقي/settle بـconfirmMoney) /
بناء دفعة (settlement-build: دولة/عملة/نقاط أساس) / تسديد مزود (settle-provider:
billId+providerName+providerCountry+currency+amount — الخادم يرفضه حالياً برسالة
التحقق من المزود، تُعرض كما هي).

### 6) الحجوزات (admin_reservations_view)
reservations (قائمة كاملة بفلاتر ACTIVE/CAPTURED/RELEASED وتمييز المنتهي) +
reservation-release (تحرير بمبرر إلزامي يختمه الخادم «تحرير إداري: …»).

### 7) مرتجعات النقد المودع (admin_deposited_cash_view)
deposited-cash-return-claims (تقرير قراءة فقط بترقيم cursor 50/صفحة، بطاقة لكل
مطالبة بكل حقول view: التسلسل/المراجعة/السطور/الحالة/الأوقات/مراجع الإقرارات).

### 8) الضمانات (admin_escrow_review_view) — دورة ثنائية الطور كاملة
ضماناتي (list بكل حقول escrowView + detail + release-review→release بمفتاح المعاينة
نفسه + cancel) / ضمان جديد (review→prepare: جيبي من wallet/pockets + مستلم من
auth/lookup + 8 حقول الطلب ثم تأكيد) / حالة العملية (operation-status بمفتاح +
متابعة تلقائية). شريط متابعة العملية (EscrowOpBanner): المفتاح + الحالة + زر تحديث
+ Timer.periodic كل 5 ثوان يُلغى في dispose().

### 9) النزاعات والامتثال (admin_disputes_aml_view) — تبويب ثالث «موافقات التحصيل»
consent/pending (قائمة) → اختيار جيب الخصم (customerPocketId من wallet/pockets) →
consent/collection-review (عرض كامل: payer/payee/المصدر/المستلم/المبلغ/الرسوم/
المكافئ الدولاري/حدود الدورات الأربعة/صلاحية المعاينة/المفتاح) →
consent/resolve-collection-v1 (بنفس مفتاح المعاينة + quoteToken + confirm) →
consent/collection-status (متابعة تلقائية كل 5 ثوان + استعلام بمفتاح) + رفض
(resolve-refund approve:false). تحذير صريح في الواجهة: التحصيل خصم لصالح التاجر
وليس استرداداً.

## نقاط دقيقة من قراءة الخادم (مهمة لمن يأتي بعدي)
- escrow: `object()` يرفض أي مفتاح خارج القائمة — أجسام الطلبات مطابقة حرفياً
  (8 للمعاينة، 12 للتأكيد، 3 للتحرير، 1 للإلغاء).
- consent: `object()` يشترط تطابق عدد المفاتيح — review=2 وresolve=4 وrefund=2.
- `settle-provider` معطّل في الخادم (opProviderSettle يرمي 503 برسالة عربية ثابتة) —
  الواجهة تبني النموذج الحقيقي وتعرض رد الرفض.
- `reconcile` يسجل DailyReconciliation وقد يوقف النظام عند الفشل — تأكيد تحذيري قبل التشغيل.
- `bank/webhooks` نقطة عامة موقّعة HMAC — النموذج يستقبل التوقيع كحقل إدخال من البنك
  ولا يحوي أي سر.
- مصدر TrustBank id (reconcile-bank) لا يُعاد من أي GET في نطاقي — حقل إدخال نصي مع إرشاد.
- admin/payments وpayments GET عام غير ملكي فلم يُبن.

## التحقق
`flutter analyze` بعد كل الإصلاحات: ملفاتي التسعة صفر أخطاء/تحذيرات/معلومات
(الأخطاء الظاهرة في التقرير العام لملفات وكلاء آخرين فقط: pos/merchant/cash_code…).
