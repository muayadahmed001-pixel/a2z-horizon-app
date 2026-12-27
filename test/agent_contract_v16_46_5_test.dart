// ============================================================
// A2Z HORIZON — اختبار عقد بوابة الوكيل v16.46.5 مع الخادم الحالي
// مطابقة نصية لتحققات الخادم (المصدر):
//  - src/lib/agent-direct-reviewed.ts  (feed-user-review / feed-user-v3)
//  - src/lib/agent-atomic-approval.ts (approve v2 — exact)
// الخادم يرفض أي حقل زائد أو ناقص (exact) ويقارن المبالغ نصياً،
// فتختبر هنا مجموعات الحقول حصراً + محارف السند + نصوص المبالغ +
// صدى expectedAmount النصي + علم إقرار استلام النقد.
// ============================================================
import 'package:flutter_test/flutter_test.dart';
import 'package:a2z_horizon/state/app_state.dart';

void main() {
  group('بنّاء جسم معاينة التغذية (feed-user-review)', () {
    test('يعيد مجموعة الحقول المطلوبة حصراً بلا حقل زائد أو ناقص', () {
      final body = buildAgentFeedReviewBody(
        agentWalletId: 'w1',
        phone: '770000001',
        currency: 'YER',
        amount: '1000',
        cashReceiptRef: 'RCP-2026_001',
      );
      // الخادم: required = [agentWalletId, currency, amount, cashReceiptRef, phone] + optional [note]
      expect(body.keys.toSet(), {
        'agentWalletId',
        'currency',
        'amount',
        'cashReceiptRef',
        'phone',
      });
    });

    test('لا يضيف مفتاح note عند الفراغ أو null (الخادم يقبل غيابه فقط)', () {
      final b1 = buildAgentFeedReviewBody(
        agentWalletId: 'w1',
        phone: '770000001',
        currency: 'YER',
        amount: '1000',
        cashReceiptRef: 'RCP-1',
      );
      final b2 = buildAgentFeedReviewBody(
        agentWalletId: 'w1',
        phone: '770000001',
        currency: 'YER',
        amount: '1000',
        cashReceiptRef: 'RCP-1',
        note: '',
      );
      expect(b1.containsKey('note'), isFalse);
      expect(b2.containsKey('note'), isFalse);
      // note موجود حصراً عند نص غير فارغ
      final b3 = buildAgentFeedReviewBody(
        agentWalletId: 'w1',
        phone: '770000001',
        currency: 'YER',
        amount: '1000',
        cashReceiptRef: 'RCP-1',
        note: 'استلام نقدي بمكتب الوكيل',
      );
      expect(b3['note'], 'استلام نقدي بمكتب الوكيل');
    });

    test('كل الحقول نصوص كما يقارنها الخادم (لا أرقاماً ولا أعداداً)', () {
      final body = buildAgentFeedReviewBody(
        agentWalletId: 'w1',
        phone: '770000001',
        currency: 'YER',
        amount: '1000.5',
        cashReceiptRef: 'RCP-1',
      );
      expect(body['agentWalletId'], isA<String>());
      expect(body['currency'], isA<String>());
      expect(body['amount'], isA<String>());
      expect(body['cashReceiptRef'], isA<String>());
      expect(body['phone'], isA<String>());
    });
  });

  group('بنّاء جسم تنفيذ التغذية (feed-user-v3)', () {
    test('حقول المرحلة 1 نفسها + reviewToken + confirmCashReceived حصراً', () {
      final body = buildAgentFeedExecuteBody(
        agentWalletId: 'w1',
        phone: '770000001',
        currency: 'YER',
        amount: '1000',
        cashReceiptRef: 'RCP-2026_001',
        reviewToken: 'uuid.1735318xxx.sig',
      );
      expect(body.keys.toSet(), {
        'agentWalletId',
        'currency',
        'amount',
        'cashReceiptRef',
        'phone',
        'reviewToken',
        'confirmCashReceived',
      });
      // إقرار استلام النقد علمٌ منطقي صريح true — الخادم يرفض غير true
      expect(body['confirmCashReceived'], isTrue);
      expect(body['confirmCashReceived'], isA<bool>());
      expect(body['reviewToken'], 'uuid.1735318xxx.sig');
    });

    test('مفتاح العملية يُرسل ترويسةً (idempotencyKey) لا حزءاً من الجسم', () {
      // الجسم لا يحوي idempotencyKey — يمرر عميل API ترويسة X-Idempotency-Key
      // بقيمة idempotencyKey العائدة من المعاينة نفسها
      final body = buildAgentFeedExecuteBody(
        agentWalletId: 'w1',
        phone: '770000001',
        currency: 'YER',
        amount: '1000',
        cashReceiptRef: 'RCP-2026_001',
        reviewToken: 'tok',
      );
      expect(body.containsKey('idempotencyKey'), isFalse);
    });
  });

  group('بنّاء جسم الاعتماد الذرّي (approve v2)', () {
    test('مجموعة الحقول المطلوبة حصراً — بنص أسماء expected* كما في الخادم', () {
      final body = buildAgentApproveAtomicBody(
        requestId: 'req1',
        expectedAgentWalletId: 'w1',
        expectedCustomerUserId: 'u9',
        expectedCurrency: 'YER',
        expectedAmount: '1000',
        cashReceiptRef: 'RCP-2026_001',
      );
      // الخادم: exact(['requestId','expectedAgentWalletId','expectedCustomerUserId',
      // 'expectedCurrency','expectedAmount','confirmCashReceived','cashReceiptRef'],['note'])
      expect(body.keys.toSet(), {
        'requestId',
        'expectedAgentWalletId',
        'expectedCustomerUserId',
        'expectedCurrency',
        'expectedAmount',
        'confirmCashReceived',
        'cashReceiptRef',
      });
      expect(body['confirmCashReceived'], isTrue);
    });

    test('صدى المبلغ النصي الحرفي — expectedAmount نص الطلب نفسه بلا تطبيع', () {
      // Prisma يخزن المبالغ حتى 8 كسور عشرية؛ الخادم يقارن q.amount !== b.expectedAmount
      // سلسلة نصية — أي تطبيع للقيمة يوقع 409 «تغير الطلب»
      const serverAmount = '1000.00000000';
      final body = buildAgentApproveAtomicBody(
        requestId: 'req1',
        expectedAgentWalletId: 'w1',
        expectedCustomerUserId: 'u9',
        expectedCurrency: 'YER',
        expectedAmount: serverAmount,
        cashReceiptRef: 'RCP-1',
      );
      expect(body['expectedAmount'], serverAmount);
      expect(body['expectedAmount'], isA<String>());

      // كذلك كسور موجزة وأعداد صحيحة تبقى كما أدخلها الخادم
      expect(
        buildAgentApproveAtomicBody(
          requestId: 'r',
          expectedAgentWalletId: 'w',
          expectedCustomerUserId: 'u',
          expectedCurrency: 'USD',
          expectedAmount: '12.5',
          cashReceiptRef: 'RCP-1',
        )['expectedAmount'],
        '12.5',
      );
      expect(
        buildAgentApproveAtomicBody(
          requestId: 'r',
          expectedAgentWalletId: 'w',
          expectedCustomerUserId: 'u',
          expectedCurrency: 'YER',
          expectedAmount: '500',
          cashReceiptRef: 'RCP-1',
        )['expectedAmount'],
        '500',
      );
    });

    test('note اختياري: غيابها عند الفراغ ووجودها عند النص', () {
      final without = buildAgentApproveAtomicBody(
        requestId: 'r',
        expectedAgentWalletId: 'w',
        expectedCustomerUserId: 'u',
        expectedCurrency: 'YER',
        expectedAmount: '500',
        cashReceiptRef: 'RCP-1',
      );
      final withNote = buildAgentApproveAtomicBody(
        requestId: 'r',
        expectedAgentWalletId: 'w',
        expectedCustomerUserId: 'u',
        expectedCurrency: 'YER',
        expectedAmount: '500',
        cashReceiptRef: 'RCP-1',
        note: 'سند رقم 44',
      );
      expect(without.containsKey('note'), isFalse);
      expect(withNote['note'], 'سند رقم 44');
    });
  });

  group('محارف مرجع سند استلام النقد (cashReceiptRef)', () {
    test('يقبل 4–128 حرفاً من [A-Za-z0-9_-] حصراً', () {
      expect(isValidAgentCashReceiptRef('RCP-2026_001'), isTrue);
      expect(isValidAgentCashReceiptRef('abcd'), isTrue); // الحد الأدنى 4
      expect(isValidAgentCashReceiptRef('A2Z_99-x'), isTrue);
      expect(isValidAgentCashReceiptRef('a' * 128), isTrue); // الحد الأعلى 128
      expect(isValidAgentCashReceiptRef('aBcD1234567890-_'), isTrue);
    });

    test('يرفض أقصر من 4 وأطول من 128', () {
      expect(isValidAgentCashReceiptRef('abc'), isFalse); // 3
      expect(isValidAgentCashReceiptRef('a' * 129), isFalse); // 129
      expect(isValidAgentCashReceiptRef(''), isFalse);
    });

    test('يرفض كل محرف خارج المحارف المسموحة', () {
      // مسافة وعلامات ترقيم ومحارف عربية ورموز
      expect(isValidAgentCashReceiptRef('ab cd'), isFalse);
      expect(isValidAgentCashReceiptRef('RCP 2026'), isFalse);
      expect(isValidAgentCashReceiptRef('ab!cd'), isFalse);
      expect(isValidAgentCashReceiptRef('ab#cd'), isFalse);
      expect(isValidAgentCashReceiptRef('ab.cd'), isFalse);
      expect(isValidAgentCashReceiptRef('ab/cd'), isFalse);
      expect(isValidAgentCashReceiptRef('سند-2026'), isFalse);
      expect(isValidAgentCashReceiptRef('مرجع_١٢٣'), isFalse);
      expect(isValidAgentCashReceiptRef('rcp+1'), isFalse);
      expect(isValidAgentCashReceiptRef('ر'), isFalse);
    });
  });

  group('نص المبلغ (amount) — مطابقة محرفية لتحقق الخادم', () {
    test('يقبل عدداً صحيحاً وكسوراً حتى 8 خانات ضمن حد التغذية', () {
      expect(isValidAgentAmountString('1000'), isTrue);
      expect(isValidAgentAmountString('1'), isTrue);
      expect(isValidAgentAmountString('0.25'), isTrue);
      expect(isValidAgentAmountString('1000.5'), isTrue);
      expect(isValidAgentAmountString('12.12345678'), isTrue); // 8 كسور بالضبط
      expect(isValidAgentAmountString('2000000'), isTrue); // الحد الأعلى للتغذية الواحدة
    });

    test('الشكل النحوي يتحمل حتى 12 خانة صحيحة (regex الخادم) — الحصر المالي منفصل', () {
      // '123456789012' = 12 خانة صحيحة يوافق (0|[1-9]\d{0,11}) لكنه فوق حد
      // التغذية الواحدة — فحص الشكل وحده (checkMax:false) يمر، والفحص المالي
      // الافتراضي يرفض كما يرفضه الخادم
      expect(isValidAgentAmountString('123456789012', checkMax: false), isTrue);
      expect(isValidAgentAmountString('123456789012'), isFalse);
      expect(isValidAgentAmountString('1234567890123', checkMax: false), isFalse); // 13 خانة
    });

    test('يرفض الصفر والسالب والصفر البادئ والفواصل والكسور الزائدة', () {
      expect(isValidAgentAmountString('0'), isFalse); // الخادم: المبلغ يجب أن يكون أكبر من صفر
      expect(isValidAgentAmountString('0.00'), isFalse);
      expect(isValidAgentAmountString('-5'), isFalse);
      expect(isValidAgentAmountString('-0.5'), isFalse);
      expect(isValidAgentAmountString('007'), isFalse); // صفر بادئ
      expect(isValidAgentAmountString('1,000'), isFalse); // فاصل آلاف
      expect(isValidAgentAmountString('1.'), isFalse); // كسر بلا أرقام
      expect(isValidAgentAmountString('1.123456789'), isFalse); // 9 كسور
      expect(isValidAgentAmountString('abc'), isFalse);
      expect(isValidAgentAmountString('1e3'), isFalse);
      expect(isValidAgentAmountString(''), isFalse);
      expect(isValidAgentAmountString('1234567890123'), isFalse); // 13 خانة صحيحة
    });

    test('حد التغذية الواحدة 2,000,000 يُسبق محلياً بلا استثناء للشكل', () {
      expect(isValidAgentAmountString('2000000.01'), isFalse); // فوق الحد
      expect(isValidAgentAmountString('99999999'), isFalse); // فوق الحد
      // الشكل نفسه صحيح والحصر المالي يرده الخادم — checkMax:false للتحقق الشكلي وحده
      expect(isValidAgentAmountString('2000000.01', checkMax: false), isTrue);
    });
  });

  group('رقم هاتف العميل (phone) — 4–15 رقماً', () {
    test('يقبل الأرقام ضمن المدى', () {
      expect(isValidAgentPhone('770000001'), isTrue);
      expect(isValidAgentPhone('1234'), isTrue); // 4
      expect(isValidAgentPhone('77000000123456'), isTrue); // 14
      expect(isValidAgentPhone('770000001234567'), isTrue); // 15
    });

    test('يرفض الأقصر والأطول وغير الأرقام', () {
      expect(isValidAgentPhone('123'), isFalse); // 3
      expect(isValidAgentPhone('7700000012345678'), isFalse); // 16
      expect(isValidAgentPhone('77000000a'), isFalse);
      expect(isValidAgentPhone('7700 00001'), isFalse);
      expect(isValidAgentPhone(''), isFalse);
      expect(isValidAgentPhone('+96770000001'), isFalse); // الخادم يتوقع الخانة المحلية حصراً
    });
  });

  group('الملاحظة (note) — ≤200 حرفاً بلا محارف تحكم', () {
    test('يقبل النص ضمن الحد ويرفض تجاوزه', () {
      expect(isValidAgentNote(''), isTrue);
      expect(isValidAgentNote('استلام نقدي'), isTrue);
      expect(isValidAgentNote('ن' * 200), isTrue); // 200 بالضبط
      expect(isValidAgentNote('ن' * 201), isFalse); // 201
    });

    test('يرفض محارف التحكم (سطر جديد/جدولة/DEL) كما يتحقق الخادم', () {
      expect(isValidAgentNote('سطر\nجديد'), isFalse);
      expect(isValidAgentNote('جدول\tداخل'), isFalse);
      expect(isValidAgentNote('محو\x7f'), isFalse);
      expect(isValidAgentNote('ب\x00دء'), isFalse);
    });
  });

  group('ثوابت العقد المستخدمة في الواجهة', () {
    test('حد التغذية الواحدة = 2,000,000 كما في الخادم', () {
      expect(kAgentFeedMaxAmount, 2000000);
    });

    test('أنماط المحارف تطابق تعبيرات الخادم حرفياً', () {
      // proofRef: ^[A-Za-z0-9_-]{4,128}$
      expect(kAgentCashReceiptRefRx.pattern, r'^[A-Za-z0-9_-]{4,128}$');
      // amount: ^(0|[1-9]\d{0,11})(\.\d{1,8})?$
      expect(kAgentAmountStringRx.pattern, r'^(0|[1-9]\d{0,11})(\.\d{1,8})?$');
      // phone: ^\d{4,15}$
      expect(kAgentPhoneRx.pattern, r'^\d{4,15}$');
    });
  });
}
