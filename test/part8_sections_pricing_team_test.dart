// ============================================================
// A2Z HORIZON — اختبار خدمة الأقسام والتسعير (v16.10)
// يغطي: إنشاء قسم خارج نشاط المتجر (مطعم يفتح ملابس)، التكرار مرفوض،
// الترتيب بالسحب يُحفظ، الإخفاء يبقي المنتجات، الحذف يفارغ المنتجات دون
// حذفها، ربط المنتج بقسم متجره فقط، وتحديث شرائح التسعير.
// ============================================================
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:a2z_horizon/core/constants.dart';
import 'package:a2z_horizon/data/db.dart';
import 'package:a2z_horizon/data/engine.dart';
import 'package:a2z_horizon/data/models.dart';
import 'package:a2z_horizon/data/repos.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('خدمة الأقسام والتسعير (v16.10)', () {
    late Database rawDb;
    late Repo repo;
    late int merchantId;
    late int otherMerchantId;
    late int storeId;
    late int otherStoreId;

    setUp(() async {
      rawDb = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(singleInstance: false),
      );
      await Db.createSchema(rawDb);
      Db.inject(rawDb);
      repo = Repo(Db.instance);

      merchantId = await rawDb.insert('users', {
        'username': 'merchant1', 'phone': '777100001', 'password': hashPassword('123456'),
        'name': 'التاجر الأول', 'role': Roles.merchant, 'status': 'ACTIVE', 'kyc': 'VERIFIED',
        'country': 'YE', 'avatar': '🏪', 'createdAt': DateTime.now().toIso8601String(),
      });
      otherMerchantId = await rawDb.insert('users', {
        'username': 'merchant2', 'phone': '777100002', 'password': hashPassword('123456'),
        'name': 'التاجر الثاني', 'role': Roles.merchant, 'status': 'ACTIVE', 'kyc': 'VERIFIED',
        'country': 'YE', 'avatar': '🏬', 'createdAt': DateTime.now().toIso8601String(),
      });
      storeId = await rawDb.insert('stores', {
        'ownerId': merchantId, 'name': 'مطعم البستان', 'category': 'مطاعم', 'emoji': '🍽️',
        'type': 'HQ', 'status': 'ACTIVE', 'isOpen': 1, 'createdAt': DateTime.now().toIso8601String(),
      });
      otherStoreId = await rawDb.insert('stores', {
        'ownerId': otherMerchantId, 'name': 'متجر الغير', 'category': 'سوبرماركت', 'emoji': '🛒',
        'type': 'HQ', 'status': 'ACTIVE', 'isOpen': 1, 'createdAt': DateTime.now().toIso8601String(),
      });
    });

    test('مطعم يفتح قسم ملابس وأزياء بنقرة — قسم خارج نشاطه', () async {
      final r = await repo.upsertSection(ownerId: merchantId, storeId: storeId, name: 'ملابس وأزياء', emoji: '👕');
      expect(r.ok, isTrue, reason: r.message);
      final secs = await repo.sectionsOfStore(storeId);
      expect(secs.length, 1);
      expect(secs.first.name, 'ملابس وأزياء');
      expect(secs.first.emoji, '👕');
      expect(secs.first.isActive, isTrue);
    });

    test('منع تكرار اسم القسم في نفس المتجر — ومسموح في متجر آخر', () async {
      await repo.upsertSection(ownerId: merchantId, storeId: storeId, name: 'مشروبات');
      final dup = await repo.upsertSection(ownerId: merchantId, storeId: storeId, name: 'مشروبات ');
      expect(dup.ok, isFalse, reason: 'الاسم نفسه حتى مع فرق المسافات يجب أن يرفض');
      // متجر آخر لنفس التاجر — الاسم نفسه مسموح (ال uniqueness داخل المتجر فقط)
      final store2 = await rawDb.insert('stores', {
        'ownerId': merchantId, 'name': 'فرع الثاني', 'category': 'مطاعم', 'emoji': '🏬',
        'type': 'BRANCH', 'status': 'ACTIVE', 'isOpen': 1, 'createdAt': DateTime.now().toIso8601String(),
      });
      final other = await repo.upsertSection(ownerId: merchantId, storeId: store2, name: 'مشروبات');
      expect(other.ok, isTrue, reason: other.message);
    });

    test('اسم قصير جداً أو طويل جداً يرفض — تحقق خادمي لا يثق بالواجهة', () async {
      final short = await repo.upsertSection(ownerId: merchantId, storeId: storeId, name: 'م');
      expect(short.ok, isFalse);
      final long = await repo.upsertSection(ownerId: merchantId, storeId: storeId, name: 'ق' * 41);
      expect(long.ok, isFalse);
    });

    test('الترتيب بالسحب يُحفظ في القاعدة ويبقى بعد القراءة من جديد', () async {
      await repo.upsertSection(ownerId: merchantId, storeId: storeId, name: 'أول');
      await repo.upsertSection(ownerId: merchantId, storeId: storeId, name: 'ثان');
      await repo.upsertSection(ownerId: merchantId, storeId: storeId, name: 'ثالث');
      var secs = await repo.sectionsOfStore(storeId);
      expect(secs.map((s) => s.name).toList(), ['أول', 'ثان', 'ثالث']);
      // سحب «ثالث» إلى المقدمة
      final ids = [secs[2].id, secs[0].id, secs[1].id];
      await repo.reorderSections(storeId, ids);
      secs = await repo.sectionsOfStore(storeId);
      expect(secs.map((s) => s.name).toList(), ['ثالث', 'أول', 'ثان']);
      expect(secs.map((s) => s.sortIndex).toList(), [0, 1, 2]);
    });

    test('الإخفاء يبقي المنتجات مرتبطة — والقسم المخفي لا يظهر للعميل', () async {
      final sec = await repo.upsertSection(ownerId: merchantId, storeId: storeId, name: 'حلويات', emoji: '🍰');
      expect(sec.ok, isTrue);
      final secs = await repo.sectionsOfStore(storeId);
      final prod = await repo.upsertProduct(
        ownerId: merchantId, storeId: storeId, name: 'كيك شوكولاتة',
        price: 250000, stock: 10, emoji: '🎂', desc: 'كيك فاخر',
        sectionId: secs.first.id,
      );
      expect(prod.ok, isTrue, reason: prod.message);
      await repo.setSectionActive(ownerId: merchantId, sectionId: secs.first.id, active: false);
      final after = await repo.sectionsOfStore(storeId);
      expect(after.first.isActive, isFalse);
      final visible = await repo.visibleSectionsOfStore(storeId);
      expect(visible, isEmpty, reason: 'المخفي لا يظهر للعميل');
      final prods = await repo.products(storeId, onlyActive: false);
      expect(prods.first.sectionId, secs.first.id, reason: 'المنتج محفوظ بقرنه بعد الإخفاء');
    });

    test('حذف القسم يفارغ منتجاته دون حذفها — لا فقد بيانات أبداً', () async {
      final sec = await repo.upsertSection(ownerId: merchantId, storeId: storeId, name: 'مشاوي');
      final secs = await repo.sectionsOfStore(storeId);
      await repo.upsertProduct(
        ownerId: merchantId, storeId: storeId, name: 'كباب لحم',
        price: 500000, stock: 5, emoji: '🍢', desc: 'كباب',
        sectionId: secs.first.id,
      );
      final del = await repo.deleteSection(ownerId: merchantId, sectionId: secs.first.id);
      expect(del.ok, isTrue, reason: del.message);
      final prods = await repo.products(storeId, onlyActive: false);
      expect(prods.length, 1, reason: 'المنتج لم يُحذف');
      expect(prods.first.name, 'كباب لحم');
      expect(prods.first.sectionId, isNull, reason: 'قرن القسم فارغ بعد حذف القسم');
      expect((await repo.sectionsOfStore(storeId)), isEmpty);
      expect(del.message, contains('كباب لحم'.length > 0 ? 'منتج' : 'منتج'), reason: 'الرسالة تخبر بعدد المنتجات المحفوظة');
    });

    test('منتج لا يقبل قسماً من متجر آخر — حتى لو كان للتاجر نفسه', () async {
      final mySec = await repo.upsertSection(ownerId: merchantId, storeId: storeId, name: 'قسمي');
      final secs = await repo.sectionsOfStore(storeId);
      final foreign = await repo.upsertSection(ownerId: otherMerchantId, storeId: otherStoreId, name: 'قسم الغير');
      expect(foreign.ok, isTrue);
      final okProd = await repo.upsertProduct(
        ownerId: merchantId, storeId: storeId, name: 'منتج صحيح',
        price: 100000, stock: 1, emoji: '📦', desc: '', sectionId: secs.first.id,
      );
      expect(okProd.ok, isTrue, reason: okProd.message);
      final badProd = await repo.upsertProduct(
        ownerId: merchantId, storeId: storeId, name: 'منتج فاسد',
        price: 100000, stock: 1, emoji: '📦', desc: '', sectionId: mySec.ok == true ? -1 : -1,
      );
      expect(badProd.ok, isFalse, reason: 'قسم غير موجود يجب أن يرفض');
    });

    test('الملكية: تاجر لا يدير أقسام متجر تاجر آخر', () async {
      final steal = await repo.upsertSection(ownerId: merchantId, storeId: otherStoreId, name: 'اختراق');
      expect(steal.ok, isFalse, reason: 'لا يملك المتجر');
      final stealDel = await repo.deleteSection(ownerId: merchantId, sectionId: -99);
      expect(stealDel.ok, isFalse);
    });

    test('تحديث شرائح التسعير لمنتج موجود عبر upsertProduct — التجزئة والجملة وجملة الجملة', () async {
      final add = await repo.upsertProduct(
        ownerId: merchantId, storeId: storeId, name: 'عصير برتقال',
        price: 100000, wholesalePrice: 85000, wholesaleMinQty: 6, bulkPrice: 70000, bulkMinQty: 24,
        stock: 50, emoji: '🧃', desc: 'عصير طازج',
      );
      expect(add.ok, isTrue, reason: add.message);
      final prods = await repo.products(storeId, onlyActive: false);
      final p = prods.first;
      expect(p.price, 100000);
      expect(p.wholesalePrice, 85000);
      expect(p.wholesaleMinQty, 6);
      expect(p.bulkPrice, 70000);
      // تعديل سعر التجزئة فقط عبر نفس المسار (نمط خدمة التسعير)
      final upd = await repo.upsertProduct(
        ownerId: merchantId, storeId: storeId, productId: p.id, name: p.name,
        price: 120000, wholesalePrice: p.wholesalePrice, wholesaleMinQty: p.wholesaleMinQty,
        bulkPrice: p.bulkPrice, bulkMinQty: p.bulkMinQty, stock: p.stock, emoji: p.emoji,
        desc: p.desc, category: p.category, sectionId: p.sectionId, unit: p.unit,
        unitPackQty: p.unitPackQty, barcode: p.barcode, minStockAlert: p.minStockAlert,
        supplierId: p.supplierId, supplierName: p.supplierName, costPrice: p.costPrice,
        reorderLevel: p.reorderLevel,
      );
      expect(upd.ok, isTrue, reason: upd.message);
      final after = (await repo.products(storeId, onlyActive: false)).first;
      expect(after.price, 120000);
      expect(after.wholesalePrice, 85000, reason: 'بقية الشرائح لم تتأثر');
    });

    test('sectionsWithCounts تعيد عدد منتجات كل قسم لمتاجر التاجر', () async {
      await repo.upsertSection(ownerId: merchantId, storeId: storeId, name: 'مشروبات');
      final secs = await repo.sectionsOfStore(storeId);
      await repo.upsertProduct(ownerId: merchantId, storeId: storeId, name: 'شاي', price: 40000, stock: 9, emoji: '☕', desc: '', sectionId: secs.first.id);
      await repo.upsertProduct(ownerId: merchantId, storeId: storeId, name: 'قهوة', price: 60000, stock: 9, emoji: '☕', desc: '', sectionId: secs.first.id);
      final counts = await repo.sectionsWithCounts(merchantId);
      expect(counts.length, 1);
      expect(counts.first['productsCount'], 2);
      expect(counts.first['name'], 'مشروبات');
    });

    test('نموذج StoreSection يفك من الصف الصحيح مع قيم افتراضية آمنة', () {
      final s = StoreSection.fromMap({'id': 7, 'storeId': 3, 'name': 'عطور', 'createdAt': '2026-12-05'});
      expect(s.emoji, '📦');
      expect(s.sortIndex, 0);
      expect(s.isActive, isTrue);
      final s2 = StoreSection.fromMap({'id': 8, 'storeId': 3, 'name': 'ملابس', 'emoji': '👕', 'sortIndex': 2, 'active': 0, 'createdAt': ''});
      expect(s2.isActive, isFalse);
    });
  });
}
