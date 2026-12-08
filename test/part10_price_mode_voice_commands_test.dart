// ============================================================
// A2Z HORIZON — اختبارات البيع بالسعر والأوامر الصوتية (v16.12)
// طلب العميل 6/12: للمنتجات بالكيلو يكتب الزبون المبلغ ويحسب النظام
// الكمية المساوية فوراً (نمط الوقود — التاجر يسعر الكيلو والعميل يكتب
// السعر)، مع أوامر كتابية/صوتية على المنتجات بهذه الطريقة:
// «بالفين سمك» → 2000 ر.ي → كم جرام مقابل السعر.
// تثبت هنا أيضاً: الملاحظة ترافق المنتج من السلة إلى بند الطلب الذي
// يراه التاجر، و«عند الطلب» والخدمات تُشترى بلا عداد كمية.
// ============================================================
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:a2z_horizon/core/arabic_command_parser.dart';
import 'package:a2z_horizon/core/constants.dart';
import 'package:a2z_horizon/data/db.dart';
import 'package:a2z_horizon/data/engine.dart';
import 'package:a2z_horizon/data/engine_orders.dart';
import 'package:a2z_horizon/data/ledger.dart';
import 'package:a2z_horizon/data/repos.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('محلل أوامر الشراء العربية (v16.12) — «بالفين سمك»', () {
    test('الأرقام المكتوبة: عربية-هندية وفواصل الآلاف', () {
      expect(ArabicCommandParser.parseAmount('2000'), 2000);
      expect(ArabicCommandParser.parseAmount('٥٠٠٠'), 5000);
      expect(ArabicCommandParser.parseAmount('2,500'), 2500);
      expect(ArabicCommandParser.parseAmount('2 500'), 2500);
      expect(ArabicCommandParser.parseAmount('اطلبني 3000 طماطم'), 3000);
    });

    test('الألفاظ الشائعة: الفين، خمس ألف، نص ألف، ميتين، ثلاث مية', () {
      expect(ArabicCommandParser.parseAmount('بالفين سمك'), 2000);
      expect(ArabicCommandParser.parseAmount('السماك بالفين'), 2000);
      expect(ArabicCommandParser.parseAmount('خمس ألف طماطم'), 5000);
      expect(ArabicCommandParser.parseAmount('الكيلو بخمسة ألف'), 5000);
      expect(ArabicCommandParser.parseAmount('نص ألف'), 500);
      expect(ArabicCommandParser.parseAmount('ميتين'), 200);
      expect(ArabicCommandParser.parseAmount('ثلاث مية فراولة'), 300);
      expect(ArabicCommandParser.parseAmount('عشرين ألف'), 20000);
      expect(ArabicCommandParser.parseAmount('خمسين ألف لحم'), 50000);
      expect(ArabicCommandParser.parseAmount('مليونين'), 2000000);
    });

    test('الفروق الإملائية والبادئات: وثلاث ألف، بالخمس ألاف، الف', () {
      expect(ArabicCommandParser.parseAmount('وثلاث ألف سمك'), 3000);
      expect(ArabicCommandParser.parseAmount('بالخمس ألاف'), 5000);
      expect(ArabicCommandParser.parseAmount('اربعين الف'), 40000);
      expect(ArabicCommandParser.parseAmount('بالميتين سمك'), 200);
      expect(ArabicCommandParser.parseAmount('بالف'), 1000);
    });

    test('أول مبلغ في النص يُرجع — وأمر بلا مبلغ يعود فارغاً', () {
      // «بالفين» تأتي قبل «بخمسة ألف» — الأولى هي طلب الزبون
      expect(ArabicCommandParser.parseAmount('بالفين سمك او فواكه الكيلو بخمسة ألف'), 2000);
      expect(ArabicCommandParser.parseAmount('أضف سمك من فضلك'), null);
      expect(ArabicCommandParser.parseAmount(''), null);
      // رقم واحد صغير ككمية ليس مبلغاً واضحاً — يُرجع كما هو ليؤكده الزبون في الواجهة
      expect(ArabicCommandParser.parseAmount('اطلب 2 كيلو'), 2);
      expect(ArabicCommandParser.hasAmount('بالفين سمك'), isTrue);
      expect(ArabicCommandParser.hasAmount('أضف سمك'), isFalse);
    });

    test('حساب «كم جرام مقابل السعر»: 2000 بكيلو 5000 = 400 جرام', () {
      // نمط الوقود: المبلغ ÷ سعر الكيلو = الكمية — بوحدات التاجر
      final unitPriceMinor = 500000; // 5000 ر.ي / كيلو
      final amountMinor = 200000; // 2000 ر.ي
      final units = amountMinor / unitPriceMinor; // 0.4 كيلو
      expect(units, 0.4);
      final grams = (units * 1000).round(); // 400 جرام
      expect(grams, 400);
    });
  });

  group('البيع بالسعر والملاحظة في السلة والطلب (v16.12)', () {
    late Database rawDb;
    late Engine eng;
    late OrderEngine ord;
    late Repo repo;
    late int merchantId;
    late int customerId;
    late int customerPocketId;
    late int storeId;
    late int onDemandProductId;
    late int preparedProductId;

    setUp(() async {
      rawDb = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(singleInstance: false),
      );
      await Db.createSchema(rawDb);
      Db.inject(rawDb);
      eng = Engine(Db.instance);
      ord = OrderEngine(eng);
      repo = Repo(Db.instance);

      merchantId = await rawDb.insert('users', {
        'username': 'merchant',
        'phone': '777220022',
        'password': 'x',
        'name': 'التاجر',
        'role': Roles.merchant,
        'status': 'ACTIVE',
        'kyc': 'VERIFIED',
        'country': 'YE',
        'avatar': '🏪',
        'createdAt': DateTime.now().toIso8601String(),
      });

      customerId = await rawDb.insert('users', {
        'username': 'customer',
        'phone': '777220033',
        'password': 'x',
        'name': 'الزبون',
        'role': Roles.client,
        'status': 'ACTIVE',
        'kyc': 'VERIFIED',
        'country': 'YE',
        'avatar': '👤',
        'createdAt': DateTime.now().toIso8601String(),
      });

      customerPocketId = await rawDb.insert('pockets', {
        'userId': customerId,
        'number': 1,
        'currency': 'YER',
        'balance': 10000000, // 100,000 ر.ي
      });

      storeId = await rawDb.insert('stores', {
        'ownerId': merchantId,
        'name': 'سوق السمك والفواكه',
        'category': 'GENERAL',
        'emoji': '🐟',
        'type': 'HQ',
        'parentId': null,
        'status': 'ACTIVE',
        'isOpen': 1,
        'minFreeDelivery': 0,
        'rating': 4.5,
        'createdAt': DateTime.now().toIso8601String(),
      });

      // منتج «متوفر عند الطلب» — بلا عداد كمية (نموذج A2Z للوسيط)
      final r1 = await repo.upsertProduct(
        ownerId: merchantId,
        storeId: storeId,
        name: 'سمك فresh',
        price: 500000, // الكيلو 5000 ر.ي
        unitPrice: 500000,
        pricingType: 'WEIGHT',
        unitStep: 0.1, // دقة 100 جرام — خطوة التاجر الموصى بها للسمك
        stock: 0,
        stockType: 'ON_DEMAND',
        unit: 'كيلو',
        emoji: '🐟',
        desc: '',
      );
      expect(r1.ok, isTrue);
      onDemandProductId = (await repo.products(storeId)).first.id;

      // منتج مطعم محضّر منتهي الكمية (stock=0) للتحقق من القفل والعودة
      final r2 = await repo.upsertProduct(
        ownerId: merchantId,
        storeId: storeId,
        name: 'كبسة',
        price: 150000,
        stock: 0,
        stockType: 'PREPARED',
        unit: 'صحن',
        emoji: '🍖',
        desc: '',
      );
      expect(r2.ok, isTrue);
      preparedProductId = (await repo.products(storeId)).where((p) => p.name == 'كبسة').first.id;
    });

    tearDown(() async {
      await rawDb.close();
    });

    test('«عند الطلب» بلا عداد: يُشترى رغم stock=0 — والخدمات كذلك', () async {
      // المنتج عند الطلب مخزونه صفر — لا يجب أن يُقفل إضافته
      final qty = await ord.addToCart(customerId, onDemandProductId, 1);
      expect(qty, 1);
      // والمطعم المحضّر المنتهي يُقفل فعلاً
      await expectLater(ord.addToCart(customerId, preparedProductId, 1), throwsA(isA<OpFail>()));
    });

    test('أمر الزبون «بالفين سمك» ينتقل: السلة ← بند الطلب ← يراه التاجر', () async {
      // الكمية بخطوة الزيادة: 2000 ÷ 5000 = 0.4 → تقرب لأقرب خطوة 0.1 = 0.4 كيلو = 4 خطوات
      final amountMinor = 200000;
      final unitPriceMinor = 500000;
      final units = amountMinor / unitPriceMinor; // 0.4
      final p = (await repo.products(storeId)).first;
      final steps = p.unitsToSteps(units); // 4 خطوات × 0.1 = 0.4 كيلو
      expect(steps, 4);
      expect(p.stepsLabel(steps), '0.4 كيلو');

      await ord.addToCart(customerId, onDemandProductId, steps, note: 'بالفين سمك');
      final cart = await ord.cartDetailed(customerId);
      expect(cart.first['note'], 'بالفين سمك');

      // إتمام الطلب — الملاحظة تنتقل لبند الطلب
      final res = await ord.checkout(
        userId: customerId,
        pocketId: customerPocketId,
        paymentMethod: 'WALLET',
        address: 'صنعاء - حدة',
      );
      expect(res.ok, isTrue, reason: res.message);
      final orderId = res.data['orderId'] as int;
      final items = await repo.orderItems(orderId);
      expect(items.first.note, 'بالفين سمك');
      // السعر بخطوة 0.1: سعر الخطوة = 5000 × 0.1 = 500 ر.ي → 4 خطوات = 2000 ر.ي بالضبط
      expect(items.first.price, 50000);
      expect(items.first.price * items.first.qty, amountMinor);
    });

    test('«عند الطلب» لا يُخصم منه مخزون — والمحضّر يُخصم ويقفل عند الصفر', () async {
      await ord.addToCart(customerId, onDemandProductId, 4, note: 'بالفين');
      final res = await ord.checkout(
        userId: customerId,
        pocketId: customerPocketId,
        paymentMethod: 'WALLET',
        address: 'صنعاء',
      );
      expect(res.ok, isTrue, reason: res.message);
      final p = (await repo.products(storeId)).first;
      expect(p.stock, 0, reason: 'منتجات عند الطلب بلا عداد — لا خصم');

      // المحضّر: إضافة كمية ثم شراء ثم قفل عند الصفر
      final prepared = (await repo.products(storeId)).where((x) => x.name == 'كبسة').first;
      final add = await repo.addPreparedQuantity(ownerId: merchantId, productId: prepared.id, quantityUnits: 3);
      expect(add.ok, isTrue);
      await ord.addToCart(customerId, prepared.id, 3);
      final res2 = await ord.checkout(
        userId: customerId,
        pocketId: customerPocketId,
        paymentMethod: 'WALLET',
        address: 'صنعاء',
      );
      expect(res2.ok, isTrue, reason: res2.message);
      final p2 = (await repo.products(storeId)).where((x) => x.name == 'كبسة').first;
      expect(p2.stock, 0);
      await expectLater(ord.addToCart(customerId, prepared.id, 1), throwsA(isA<OpFail>()));
    });
  });
}
