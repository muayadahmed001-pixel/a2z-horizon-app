// ============================================================
// A2Z HORIZON — اختبارات محرك إدخال المنتجات متعدد الأنشطة (v16.14)
// طلب العميل: واجهات إدخال متخصصة حسب النشاط مبنية على دراسة أنظمة
// حقيقية (WooCommerce/Odoo/PrestaShop/Magento) — الاختبار يثبت:
// A) سجل القوالب: 15+ نشاطاً بمعرفات فريدة وحقول صالحة وحدود صور
//    قابلة للتجاوز من إعدادات النظام، ومحاور تشكيلات حسب النشاط.
// B) التشكيلات المستقلة: توليد التوليفات، حفظها بأسعار ومخزون وباركود
//    مستقل، البحث بباركود التشكيلة، ودورة مبيعات كاملة بالتشكيلة
//    (سلة بجيبيتين مختلفين → تسعير التشكيلة → خصم مخزونها ذرياً).
// ============================================================
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:a2z_horizon/core/constants.dart';
import 'package:a2z_horizon/core/product_templates.dart';
import 'package:a2z_horizon/data/db.dart';
import 'package:a2z_horizon/data/engine.dart';
import 'package:a2z_horizon/data/engine_orders.dart';
import 'package:a2z_horizon/data/ledger.dart';
import 'package:a2z_horizon/data/models.dart';
import 'package:a2z_horizon/data/repos.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  // ============================================================
  // A) سجل القوالب — كل نشاط مستقل (بدون قاعدة بيانات)
  // ============================================================
  group('A) محرك قوالب الأنشطة — 15+ نشاطاً بحقول حقيقية', () {
    test('A1) كل قالب له معرف فريد وتسمية وأيقونة وحدود صور بين 1 و12', () {
      final ids = kProductTemplates.map((t) => t.id).toSet();
      expect(ids.length, kProductTemplates.length, reason: 'لا تكرار في معرفات القوالب');
      expect(kProductTemplates.length, greaterThanOrEqualTo(16), reason: 'الأنشطة الـ 15 + العام');
      for (final t in kProductTemplates) {
        expect(t.label.length, greaterThan(2), reason: '${t.id} تسمية');
        expect(t.photoLimitDefault, inInclusiveRange(1, 12), reason: '${t.id} حدود الصور');
        for (final f in t.fields) {
          expect(f.key.length, greaterThan(1), reason: '${t.id}/${f.key} مفتاح');
          for (final o in f.options) {
            expect(o.isNotEmpty, isTrue, reason: '${t.id}/${f.key} خيار فارغ');
          }
        }
      }
    });

    test('A2) حدود الصور حسب النشاط: ملابس 6، أحذية 4، أثاث 8 مع 360°، وقود 1', () {
      expect(templateForKind('CLOTHES').photoLimitDefault, 6);
      expect(templateForKind('SHOES').photoLimitDefault, 4);
      final furniture = templateForKind('FURNITURE');
      expect(furniture.photoLimitDefault, 8);
      expect(furniture.photo360, isTrue, reason: 'الأثاث يقبل 360°');
      expect(templateForKind('FUEL').photoLimitDefault, 1);
      expect(templateForKind('FUEL').photo360, isFalse);
    });

    test('A3) محاور التشكيلات حسب النشاط: ملابس لون×مقاس بصورة، صيدلية ووقود وقطع غيار بلا محاور', () {
      final clothes = templateForKind('CLOTHES');
      expect(clothes.axes.map((a) => a.key), containsAll(['اللون', 'المقاس']));
      expect(clothes.axes.first.withImage, isTrue, reason: 'اللون يحمل صورة');

      final sofas = templateForKind('SOFAS');
      expect(sofas.axes.map((a) => a.key), containsAll(['اللون', 'القماش']), reason: 'الأرائك: لون × قماش');
      expect(sofas.fields.map((f) => f.key), contains('عدد المقاعد'), reason: 'الأرائك: عدد المقاعد');

      for (final noAxes in ['PHARMACY', 'FUEL', 'AUTOPARTS', 'SERVICES']) {
        expect(templateForKind(noAxes).axes, isEmpty, reason: '$noAxes بلا محاور تشكيلات');
      }
    });

    test('A4) حقول متخصصة حقيقية: أبعاد الأثاث، قوة الأجهزة، رقم قطعة السيارات إجباري، صلاحية الصيدلية', () {
      expect(templateForKind('FURNITURE').fields.map((f) => f.key), containsAll(['الطول سم', 'العرض سم', 'الارتفاع سم']));
      expect(templateForKind('APPLIANCES').fields.map((f) => f.key), contains('القدرة'));
      expect(templateForKind('AUTOPARTS').fields.where((f) => f.key == 'رقم القطعة').first.required, isTrue);
      expect(templateForKind('PHARMACY').fields.map((f) => f.key), contains('تاريخ الصلاحية'));
      expect(templateForKind('ELECTRONICS').fields.map((f) => f.key), containsAll(['الذاكرة', 'الضمان']));
      expect(templateForKind('PERFUMES').fields.map((f) => f.key), contains('التركيز'));
    });

    test('A5) القالب غير المعروف يرجع للعام بأمان', () {
      expect(templateForKind('UNKNOWN_KIND').id, 'GENERIC');
    });

    test('A6) توليد التوليفات: 3 ألوان × 2 مقاس = 6 توليفات فريدة، محور واحد، وفراغ', () {
      final combos = generateVariantCombos([
        ('اللون', ['أسود', 'أبيض', 'أزرق']),
        ('المقاس', ['M', 'L']),
      ]);
      expect(combos.length, 6);
      final keys = combos.map((c) => variantLabel(c)).toSet();
      expect(keys.length, 6, reason: 'كل توليفة فريدة');
      expect(combos.first, containsPair('اللون', 'أسود'));

      expect(generateVariantCombos([('اللون', ['أحمر'])]).length, 1);
      expect(generateVariantCombos([]), isEmpty);
      // محور بقيم فارغة يُتجاهل
      expect(generateVariantCombos([('اللون', [])]), isEmpty);
    });

    test('A7) حدود الصور قابلة للتجاوز من إعدادات النظام — والقيمة غير الصالحة ترفض', () {
      expect(photoLimitForTemplate('CLOTHES', {'photos.CLOTHES': '5'}), 5, reason: 'تجاوز صالح');
      expect(photoLimitForTemplate('SHOES', {'photos.SHOES': '0'}), 4, reason: '0 غير صالحة → الافتراضي');
      expect(photoLimitForTemplate('FUEL', {'photos.FUEL': '20'}), 1, reason: 'أعلى من 12 غير صالحة');
      expect(photoLimitForTemplate('SHOES', {'photos.CLOTHES': '9'}), 4, reason: 'تجاوز نشاط آخر لا يمس هذا');
    });

    test('A8) تسمية التوليفة: القيم فقط مفصولة بشرطة مائلة', () {
      expect(variantLabel({'اللون': 'أسود', 'المقاس': 'M'}), 'أسود / M');
      expect(variantLabel({'اللون': '', 'المقاس': 'L'}), 'L');
      expect(variantLabel({}), isEmpty);
    });
  });

  // ============================================================
  // B) التشكيلات في قاعدة البيانات والمبيعات — منتج ملابس كامل
  // ============================================================
  group('B) محرك التشكيلات المستقلة في القاعدة والمبيعات', () {
    late Database db;
    late Repo repo;
    late Engine eng;
    late OrderEngine ord;
    late int merchantId, customerId, storeId, productId;

    setUp(() async {
      db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath, options: OpenDatabaseOptions(singleInstance: false));
      await Db.createSchema(db);
      Db.inject(db);
      eng = Engine(Db.instance);
      ord = OrderEngine(eng);
      repo = Repo(Db.instance);

      merchantId = await db.insert('users', {
        'username': 'merchant', 'phone': '777110011', 'password': 'x', 'name': 'بوتيك التاجر',
        'role': Roles.merchant, 'status': 'ACTIVE', 'kyc': 'VERIFIED', 'country': 'YE', 'avatar': '🏪',
        'createdAt': DateTime.now().toIso8601String(),
      });
      customerId = await db.insert('users', {
        'username': 'ziad', 'phone': '770000001', 'password': 'x', 'name': 'زياد الزبون',
        'role': Roles.client, 'status': 'ACTIVE', 'kyc': 'VERIFIED', 'country': 'YE', 'avatar': '👤',
        'createdAt': DateTime.now().toIso8601String(),
      });
      await db.insert('pockets', {'userId': customerId, 'number': 1, 'currency': 'YER', 'balance': 10000000});

      storeId = await db.insert('stores', {
        'ownerId': merchantId, 'name': 'بوتيك الأناقة', 'category': 'ملابس وأزياء', 'emoji': '👕',
        'type': 'HQ', 'status': 'ACTIVE', 'isOpen': 1, 'minFreeDelivery': 0, 'rating': 4.5,
        'createdAt': DateTime.now().toIso8601String(),
      });

      // منتج ملابس بقالب النشاط: سمات + محاور لون×مقاس + تشكيلات مولّدة
      final r = await repo.upsertProduct(
        ownerId: merchantId,
        storeId: storeId,
        name: 'قميص قطن كلاسيك',
        desc: 'قميص قطن فاخر — كل تشكيلة بمخزونها',
        price: 100000, // 1000 ر.ي سعر الأساس (أصغر وحدات)
        stock: 30, // مجموع مخزون التشكيلات بالقطع (خطوة 1)
        emoji: '👕',
        unit: 'قطعة',
        attributesJson: '{"الماركة":"Elegance","الخامة":"قطن","الجنس":"رجالي","الفئة العمرية":"بالغين"}',
      );
      expect(r.ok, isTrue, reason: r.message);
      productId = r.entityId!;

      final combos = generateVariantCombos([
        ('اللون', ['أسود', 'أبيض']),
        ('المقاس', ['M', 'L']),
      ]);
      final vr = await repo.saveProductVariants(
        ownerId: merchantId,
        storeId: storeId,
        productId: productId,
        variants: [
          for (final c in combos) (
            options: c,
            price: c['اللون'] == 'أسود' ? 110000 : null, // الأسود +100 ر.ي
            priceDelta: 0,
            stockSteps: c['اللون'] == 'أسود' ? 10 : 10,
            barcode: c['اللون'] == 'أسود' ? 'SHIRT-BLK-${c['المقاس']}' : '',
            image: '',
          ),
        ],
      );
      expect(vr.ok, isTrue, reason: vr.message);
    });

    tearDown(() async => db.close());

    test('B1) السمات تُحفظ وتُقرأ بنفس المفاتيح العربية', () async {
      final rows = await db.query('products', where: 'id = ?', whereArgs: [productId]);
      final p = Product.fromMap(rows.first);
      expect(p.attributes['الماركة'], 'Elegance');
      expect(p.attributes['الخامة'], 'قطن');
      expect(p.attributes.length, 4);
    });

    test('B2) التشكيلات محفوظة: 4 توليفات بخيارات صحيحة وسعر مستقل للأسود', () async {
      final variants = await repo.variantsOf(productId);
      expect(variants.length, 4);
      final black = variants.where((v) => v.options['اللون'] == 'أسود' && v.options['المقاس'] == 'M').first;
      expect(black.price, 110000, reason: 'سعر صريح للتشكيلة السوداء');
      expect(black.label, 'أسود / M');
      expect(black.barcode, 'SHIRT-BLK-M');

      final white = variants.where((v) => v.options['اللون'] == 'أبيض').first;
      expect(white.price, isNull, reason: 'الأبيض بلا سعر صريح → الأساس');
      expect(white.hasBarcode, isFalse);
    });

    test('B3) البحث بباركود التشكيلة يعيد المنتج والتشكيلة معاً', () async {
      final hit = await repo.variantByBarcode('SHIRT-BLK-L');
      expect(hit.$1, isNotNull);
      expect(hit.$1!.name, 'قميص قطن كلاسيك');
      expect(hit.$2, isNotNull);
      expect(hit.$2!.options['المقاس'], 'L');
      expect(hit.$2!.options['اللون'], 'أسود');
      final miss = await repo.variantByBarcode('NOT-EXIST');
      expect(miss.$1, isNull);
    });

    test('B4) باركود مكرر بين تشكيلات المتجر مرفوض — ولا يُفقد الحفظ السابق', () async {
      final r = await repo.saveProductVariants(
        ownerId: merchantId,
        storeId: storeId,
        productId: productId,
        variants: [
          (options: {'اللون': 'أحمر', 'المقاس': 'M'}, price: null, priceDelta: 0, stockSteps: 5, barcode: 'SHIRT-BLK-M', image: ''),
        ],
      );
      expect(r.ok, isFalse, reason: 'الباركود مستخدم لتشكيلة أخرى');
      // الحفظ السابق لم يمس
      final variants = await repo.variantsOf(productId);
      expect(variants.length, 4);
    });

    test('B5) إعادة الحفظ بمجموعة جديدة تحدّث الموجود وتحذف المستبعد', () async {
      final vr = await repo.saveProductVariants(
        ownerId: merchantId,
        storeId: storeId,
        productId: productId,
        variants: [
          (options: {'اللون': 'أسود', 'المقاس': 'M'}, price: 120000, priceDelta: 0, stockSteps: 8, barcode: 'SHIRT-BLK-M', image: ''),
          (options: {'اللون': 'أبيض', 'المقاس': 'M'}, price: null, priceDelta: 0, stockSteps: 12, barcode: '', image: ''),
        ],
      );
      expect(vr.ok, isTrue, reason: vr.message);
      final variants = await repo.variantsOf(productId);
      expect(variants.length, 2, reason: 'حُذفت توليدي المقاس L');
      expect(variants.firstWhere((v) => v.options['المقاس'] == 'M' && v.options['اللون'] == 'أسود').price, 120000);
    });

    test('B6) سلة الزبون تحمل تشكيلتين لنفس المنتج كصفين مستقلين', () async {
      final variants = await repo.variantsOf(productId);
      final black = variants.firstWhere((v) => v.options['اللون'] == 'أسود');
      final white = variants.firstWhere((v) => v.options['اللون'] == 'أبيض');

      final q1 = await ord.addToCart(customerId, productId, 2, variantId: black.id);
      expect(q1, 2);
      final q2 = await ord.addToCart(customerId, productId, 1, variantId: white.id);
      expect(q2, 1, reason: 'صف مستقل للتشكيلة الثانية');

      final rows = await db.query('cart_items', where: 'userId = ?', whereArgs: [customerId]);
      expect(rows.length, 2, reason: 'تشكيلتان = صفان بفضل الفهرس الجديد');

      // تجاوز مخزون التشكيلة يُرفض (الأسود 10 قطع فقط)
      await expectLater(
        ord.addToCart(customerId, productId, 9, variantId: black.id),
        throwsA(isA<OpFail>()),
        reason: '2+9=11 > مخزون الأسود 10',
      );
    });

    test('B7) دورة مبيعات كاملة بالتشكيلة: تسعير الأسود (+100) وخصم مخزونها ذرياً', () async {
      final variants = await repo.variantsOf(productId);
      final black = variants.firstWhere((v) => v.options['اللون'] == 'أسود' && v.options['المقاس'] == 'M');

      await ord.addToCart(customerId, productId, 3, variantId: black.id);
      final res = await ord.checkout(
        userId: customerId,
        address: 'صنعاء - شارع الستين',
        paymentMethod: 'WALLET',
        note: 'الأسود فقط',
      );
      expect(res.ok, isTrue, reason: res.message);

      // سعر البند = سعر التشكيلة الصريح 110000 (وليس الأساس 100000)
      final items = await db.query('order_items', where: 'productId = ?', whereArgs: [productId]);
      expect(items.first['price'], 110000);
      expect(items.first['name'], contains('أسود / M'), reason: 'اسم البند يتضمن التشكيلة');
      expect(items.first['variantId'], black.id);

      // مخزون التشكيلة انخفض 10→7 والمخزون الكلي 30→27
      final vRow = await db.query('product_variants', where: 'id = ?', whereArgs: [black.id]);
      expect(vRow.first['stockSteps'], 7);
      final pRow = await db.query('products', where: 'id = ?', whereArgs: [productId]);
      expect(pRow.first['stock'], 27);
    });

    test('B8) تشكيلة نفدت أثناء المراجعة تُفشل الخروج بأمان (ذرية)', () async {
      final variants = await repo.variantsOf(productId);
      final black = variants.firstWhere((v) => v.options['اللون'] == 'أسود');
      // يستهلك مخزون الأسود كاملاً
      await ord.addToCart(customerId, productId, 10, variantId: black.id);
      await db.update('product_variants', {'stockSteps': 1}, where: 'id = ?', whereArgs: [black.id]);
      final res = await ord.checkout(
        userId: customerId,
        address: 'صنعاء - شارع الستين',
        paymentMethod: 'WALLET',
      );
      expect(res.ok, isFalse, reason: 'مخزون التشكيلة لا يكفي');
      // ولم يُخصم شيء من المخزون الكلي
      final pRow = await db.query('products', where: 'id = ?', whereArgs: [productId]);
      expect(pRow.first['stock'], 30);
    });

    test('B9) الفئة الفرعية: تُحفظ بأب من نفس المتجر وترفض أباً من متجر آخر', () async {
      final parent = await repo.upsertCategory(ownerId: merchantId, storeId: storeId, name: 'قمصان', emoji: '👔');
      expect(parent.ok, isTrue, reason: parent.message);
      final child = await repo.upsertCategory(ownerId: merchantId, storeId: storeId, sectionId: null, name: 'قمصان صيفية', parentCategoryId: parent.entityId ?? (await db.query('product_categories', where: 'name = ?', whereArgs: ['قمصان'])).first['id'] as int);
      expect(child.ok, isTrue, reason: child.message);
      final childRow = await db.query('product_categories', where: 'name = ?', whereArgs: ['قمصان صيفية']);
      expect(childRow.first['parentCategoryId'], isNotNull);

      // أب من متجر آخر مرفوض
      final otherStore = await db.insert('stores', {
        'ownerId': merchantId, 'name': 'متجر آخر', 'category': 'بقالة', 'emoji': '🛒',
        'type': 'HQ', 'status': 'ACTIVE', 'isOpen': 1, 'minFreeDelivery': 0, 'rating': 4.5,
        'createdAt': DateTime.now().toIso8601String(),
      });
      // مستخدم آخر يملك متجراً
      final otherMerchant = await db.insert('users', {
        'username': 'm2', 'phone': '777110022', 'password': 'x', 'name': 'تاجر آخر',
        'role': Roles.merchant, 'status': 'ACTIVE', 'kyc': 'VERIFIED', 'country': 'YE', 'avatar': '🏪',
        'createdAt': DateTime.now().toIso8601String(),
      });
      await db.update('stores', {'ownerId': otherMerchant}, where: 'id = ?', whereArgs: [otherStore]);
      final bad = await repo.upsertCategory(ownerId: otherMerchant, storeId: otherStore, name: 'فئة مقلدة', parentCategoryId: (await db.query('product_categories', where: 'name = ?', whereArgs: ['قمصان'])).first['id'] as int);
      expect(bad.ok, isFalse, reason: 'الأب لا يخص هذا المتجر');
    });

    test('B10) إعدادات النظام: حفظ وقراءة وتجاوز بنفس المفتاح', () async {
      await repo.setSystemSetting('photos.CLOTHES', '9');
      expect(await repo.systemSetting('photos.CLOTHES'), '9');
      await repo.setSystemSetting('photos.CLOTHES', '7');
      expect(await repo.systemSetting('photos.CLOTHES'), '7', reason: 'الاستبدال يعمل');
      final all = await repo.systemSettingsAll();
      expect(all['photos.CLOTHES'], '7');
      expect(await repo.systemSetting('photos.MISSING', fallback: '5'), '5');
    });
  });
}
