# سجل عمل الوكيل 4-b — التحليل الدفاعي لجلب البيانات من الخادم

- التاريخ: جلسة الحالية
- المستودع: /home/z/work/a2z-horizon-app (إصدار 16.3.0+37)
- الملفات المعدلة (ملكية حصرية، لم يُلمس أي ملف آخر):
  1. `lib/core/server_meta.dart` (ملف جديد كامل)
  2. `lib/core/network/endpoints.dart` (إضافة ثابت واحد فقط: `meta`)
  3. `lib/state/app_state.dart` (تحليل دفاعي لكل دوال الجلب المطلوبة + رسائل الأخطاء)

## ما نُفذ

### 1. القراءة والتحليل
- قُرأ `lib/core/network/` كاملاً: `api_client.dart` (Dio، baseUrl من ApiConfig: `https://a2z.durra-abhar.com/api` للإنتاج، مهل 8/15/15 ث، قاطع دائرة 45 ث، `_unwrapResponse` يفحص `ok:false`، ApiException من Dio)، `api_exception.dart`، `auth_interceptor.dart` (Bearer + Idempotency + 401)، `api_config.dart`.
- قُرئ `lib/state/app_state.dart` كاملاً (2096 سطر قبل التعديل) وسُجل لكل دالة الشكل المتوقع ومسار الفشل.
- فُحصت مواقع الاستدعاء في UI (FutureBuilder/try-catch) لضمان عدم كسر التواقيع: `agent_request_sheets`, `redeem_requests_page`, `merchant_payout_view`, `agent_accounts_sheet`, `agent_portal`, `agent_limits_sheet`, `admin_treasury_view`.

### 2. ملف جديد: lib/core/server_meta.dart
- `ServerResponse`:
  - `list<T>(body, {keys = ['items','list','data','results'], required fromJson})`: الجسم List → تحليل مباشر؛ وإلا أول مفتاح من keys يحمل قائمة غير فارغة؛ وإلا دفاعياً أول مفتاح آخر يحمل قائمة خرائط؛ وإلا `[]` بلا استثناء. العناصر التالفة تُتخطى.
  - `map(body, {key})`: خريطة داخلية عبر key إن وجدت، وإلا الجسم نفسه، وإلا `{}`.
  - `str/numv/boolv`: تحويل متسامح (نصوص رقمية، فواصل آلاف، true/1/نعم…).
  - `mapItem` مساعد جاهز لتمريره كـ fromJson.
- `ServerErrors.message(err)`: رسائل عربية — انقطاع إنترنت (SocketException/ConnectionError بفحص نصي متوافق مع الويب)، مهلة، `500/502/503 → «الخادم مشغول (500) — حاول لاحقاً»`، `404 → «الخدمة غير متوفرة على الخادم (404) — الخادم بحاجة إلى التحديث إلى v16.3 من الإدارة»`، `401/403 → غير مصرح`، 429، 400، ورسالة الخادم العربية تُحترم عند توفرها (حتى لا تتدهور رسالة «كلمة المرور غير صحيحة» في الدخول). لا رسائل إنجليزية خاماً.
- `probe({required resolve})`: GET `/api/meta` مرة واحدة بحد مهلة 4 ثوان (Dio مستقل، validateStatus يمنع رمي 404)، يخزن version/features في متغير ثابت، 404/فشل → null ويُخزن. `getServerMeta()` تعيد المخزن بدون إعادة طلب. `invalidateServerMeta()` اختيارية.
- لا استيراد dart:io (متوافق مع بناء الويب).

### 3. endpoints.dart
- أضيف بنفس نمط الملف:
  ```dart
  // ---------- وصف الخادم (Server Meta — v16.3: كشف إصدار الخادم وميزاته) ----------
  static const String meta = '/api/meta';
  ```

### 4. app_state.dart — التحليل الدفاعي المطبق
- حقول/مساعدات جديدة داخل AppState (بدون تغيير أي تواقيع):
  - `String? lastServerNotice` — آخر رسالة فشل جلب بالعربية لتعرضها الشاشات إن أرادت.
  - `_serverFailureMessage` (404 → `ServerErrors.featureMissing` = «هذه الميزة تتطلب تحديث خادم المنصة إلى إصدار 16.3+»)، `_recordFetchFailure`، `_featureUnavailableMap()`، `_failedFetchMap(err)`.
- `bootstrap()`: يشغّل `unawaited(ServerMeta.probe(resolve: (p) => p))` مرة واحدة لكل جلسة (غير معيق).

### 5. جدول الدوال (الشكل القديم المتوقع → ما صارت تتحمله الآن)

| الدالة | كان تتوقع | صارت تتحمل | الفشل الآن |
|---|---|---|---|
| fetchServerPockets | `res['wallet']['pockets']` List، بلا try/catch (استثناء خام) | `{wallet:{pockets}}` أو `{pockets}` أو List مباشرة | `[]` + رسالة في lastServerNotice، بلا استثناء |
| fetchAgents | `res['agents']` List، بلا try/catch | `agents/items/list/data/results` أو List مباشرة | `[]` + رسالة |
| fetchAgentWallet | جسم كامل، بلا try/catch | خريطة عبر ServerResponse.map | خريطة دفاعية `{ok:false,message}` |
| fetchAgentRequests | `res['requests']`، بلا try/catch | مفاتيح متعددة/List مباشرة | `[]` + رسالة |
| fetchAgentSettlements | `res['settlements']`، بلا try/catch | مفاتيح متعددة | `[]` + رسالة |
| fetchAgentHistory | `res['entries']`، بلا try/catch | مفاتيح متعددة | `[]` + رسالة |
| fetchAgentQuote | `res['quote']` (مع فحص `as Map?`)، بلا try/catch | `{quote:{…}}` أو حقول بالجسم مباشرة | 404 → خريطة دفاعية برسالة «…إصدار 16.3+»؛ فشل آخر → `{ok:false,message}` بلا استثناء |
| sendAgentRequestMessage | catch برسالة عامة | نفس التواقيع | رسائل ServerErrors العربية |
| fetchAgentMyLimits | الجسم كامل، بلا try/catch | الجسم كامل متسامح (يقرأ AgentLimitsView.parse منها) | 404 → خريطة دفاعية؛ فشل → `{ok:false,message}` |
| saveAgentMyLimits | catch عام | — | رسائل ServerErrors |
| fetchAgentMyAccounts | `res['accounts']`، بلا try/catch | مفاتيح متعددة | `[]` + رسالة |
| saveAgentMyAccount | catch عام | — | رسائل ServerErrors |
| fetchPlatformAccounts | `res['accounts']`، بلا try/catch | مفاتيح متعددة | `[]` + رسالة |
| submitDepositClaim | `res['message']` + catch عام | str متسامح | رسائل ServerErrors |
| fetchDepositClaims | `res['claims']`، بلا try/catch | مفاتيح متعددة | `[]` + رسالة |
| cancelDepositClaim | catch عام | — | رسائل ServerErrors |
| fetchRedeemQuote | الجسم كامل، بلا try/catch | `{quote:{…}}` أو الجسم | 404 → خريطة دفاعية؛ فشل → `{ok:false,message}` |
| requestRedeem | catch عام | — | رسائل ServerErrors |
| fetchRedeemRequests | `res['requests']`، بلا try/catch | مفاتيح متعددة | `[]` + رسالة |
| fetchPayoutQuote | الجسم كامل، بلا try/catch | `{quote:{…}}` أو الجسم | 404 → خريطة دفاعية؛ فشل → `{ok:false,message}` |
| requestPayout | catch عام | — | رسائل ServerErrors |
| fetchPayoutRequests | `res['requests']`، بلا try/catch | مفاتيح متعددة | `[]` + رسالة |
| saveDisplayName | `e.message` عند رفض غير شبكي | نفس المسار | ServerErrors.message (رسالة عربية أفضل) |
| adminFetchDepositClaims | `res['claims']`، بلا try/catch | مفاتيح متعددة | `[]` + رسالة (لم تعد تكسر FutureBuilder) |
| adminReviewDepositClaim | `entryNumber ?? entry.entryNumber` + catch عام | str متسامح | رسائل ServerErrors |
| adminFetchPayoutRequests | `res['requests']`، بلا try/catch | مفاتيح متعددة | `[]` + رسالة |
| adminReviewPayoutRequest | entryNumber + catch عام | str متسامح | رسائل ServerErrors |
| adminFetchFeesHold | الجسم كامل، بلا try/catch | الجسم متسامح | 404 → خريطة دفاعية؛ فشل → `{ok:false,message}` |
| adminReleaseFees | entryNumber + catch عام | str متسامح | رسائل ServerErrors |
| (إضافي) fetchAgentRequests/Settlements/History، adminFetchAgents، adminFetchAgentsFull، adminFetchAgentRequests، adminFetchAgentHistory، adminFetchServerSettings، adminFetchServerLimits، adminFetchAgentControls | بلا حماية/casts خام | تحليل دفاعي موحد | بلا استثناءات تكسر الواجهة |
| (إضافي) كل كتل catch برسائل عامة أو `$e` إنجليزية خام (login/verifyOtp/register/switchPocketCurrency/checkoutOrder/…كل بوابة الوكيل والإدارة) | رسائل غامضة | ServerErrors.message | رسائل عربية واضحة |

### 6. التحقق الإلزامي
- `grep -c "ServerErrors" lib/state/app_state.dart` = **72** (> 10 ✓)، `ServerResponse` = 53.
- لا وجود لـ `body![` أو casts `as List?` داخل الدوال المطلوبة (الثلاثة الباقية في دوال غير مطلوبة لها try/catch + سقوط محلي أصلاً: adminFetchKycQueue/adminFetchJoinRequests/adminFetchRegistry).
- كل الـ imports صحيحة ومستخدمة: `dart:async` (unawaited)، `../core/server_meta.dart` في app_state؛ وdio/api_config/api_exception/endpoints في server_meta.
- توازن الأقواس بالفحص الحرفي: app_state 0/0/0، server_meta 0/0/0، endpoints 0/0/0. لا تعريفات مكررة.
- Flutter SDK غير موجود (`/home/z/sdk/flutter` غير موجود، لا dart على النظام) → لم يُنفذ `flutter analyze`. أُجري فحص تركيبي يدوي مكافئ (توازن + رمزية) ونتائجه نظيفة.

### 7. ملاحظات/أخطاء خارج ملكيتي (للتسجيل فقط)
- لم يُعدّل أي ملف UI أو lib/data/* أو format.dart أو pay_pin.dart.
- ملاحظة للوكيل القادم: UI في `admin_treasury_view` يعرض ErrorRetryCard عند `snap.hasError` — لن يظهر بعد الآن لأن دوال الجلب لا ترمي؛ إن رغبت في إظهار سبب الفشل يمكن قراءة `AppState.lastServerNotice`.
- كل دوال الجلب الآن «لا ترمي أبداً» للدوال المطلوبة — أي FutureBuilder سيعرض الحالة الفارغة بدل الانهيار.
