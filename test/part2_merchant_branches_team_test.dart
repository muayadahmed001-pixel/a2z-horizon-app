import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:a2z_horizon/core/constants.dart';
import 'package:a2z_horizon/data/db.dart';
import 'package:a2z_horizon/data/engine.dart';
import 'package:a2z_horizon/data/repos.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('الجزء 2: النشاط التجاري، التوثيق، الفروع، وصلاحيات الفريق المستقلة', () {
    late Database rawDb;
    late Repo repo;
    late int merchantId;

    setUp(() async {
      rawDb = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(singleInstance: false),
      );
      await Db.createSchema(rawDb);
      Db.inject(rawDb);
      repo = Repo(Db.instance);

      merchantId = await rawDb.insert('users', {
        'username': 'owais',
        'phone': '777000003',
        'password': hashPassword('123456'),
        'name': 'التاجر أويس',
        'role': Roles.merchant,
        'status': 'ACTIVE',
        'kyc': 'UNVERIFIED',
        'country': 'YE',
        'avatar': '🏪',
        'createdAt': DateTime.now().toIso8601String(),
      });

      // إنشاء المتجر الأول للتاجر غير الموثق
      await rawDb.insert('stores', {
        'ownerId': merchantId,
        'name': 'مركز أويس التجاري',
        'category': 'GROCERY',
        'emoji': '🛒',
        'type': 'HQ',
        'parentId': null,
        'status': 'ACTIVE',
        'isOpen': 1,
        'minFreeDelivery': 500000,
        'rating': 4.9,
        'createdAt': DateTime.now().toIso8601String(),
      });
    });

    tearDown(() async {
      await rawDb.close();
    });

    test('القاعدة 2: التاجر غير الموثق يمتلك متجراً واحداً والتوثيق يمنحه اعتماد الفروع', () async {
      final me = await repo.userByPhone('777000003');
      expect(me, isNotNull);
      expect(me!.isVerified, isFalse);

      final initialStores = await repo.myStores(me.id);
      expect(initialStores.length, 1);

      // المتجر له معرف وهوية وكود STR-000X
      final store = initialStores.first;
      expect(store.id, isPositive);
      final storeCode = 'STR-${store.id.toString().padLeft(4, "0")}';
      expect(storeCode, 'STR-0001');

      // توثيق الحساب التجاري بالسجل التجاري الرسمي
      final kycRes = await repo.submitCommercialKyc(
        userId: me.id,
        commercialRegNo: 'CR-1049281',
        taxNo: 'TAX-9921',
        businessType: 'مؤسسة فردية',
        documentRef: 'doc_cr_verified.pdf',
      );
      expect(kycRes.ok, isTrue);

      final verifiedMe = await repo.userByPhone('777000003');
      expect(verifiedMe!.isVerified, isTrue);

      // فتح فرع تجاري مع ربطه بالمركز الرئيسي
      await repo.createBranch(
        ownerId: me.id,
        name: 'فرع حدة التجاري',
        parentId: store.id,
      );

      final updatedStores = await repo.myStores(me.id);
      expect(updatedStores.length, 2);

      final branch = updatedStores.firstWhere((s) => s.isBranch);
      expect(branch.parentId, store.id);
      expect(branch.name, 'فرع حدة التجاري');
    });

    test('القاعدة 7: صلاحيات الموظف الأربع مستقلة تماماً عن المسمى الوظيفي الإداري', () async {
      final me = await repo.userByPhone('777000003');
      final stores = await repo.myStores(me!.id);
      final storeId = stores.first.id;

      // إنشاء موظف مشرف بدور SUPERVISOR مع منح مبيعات فقط وحجب السحب والتحويل والتسوية
      await repo.createStaffAccount(
        ownerId: me.id,
        storeId: storeId,
        name: 'سامر المشرف',
        phone: '777000099',
        password: 'password123',
        roleType: 'SUPERVISOR',
        hashedPassword: hashPassword('password123'),
        canViewSales: true,
        canWalletTransfer: false,
        canWalletWithdraw: false,
        canSettlement: false,
      );

      final staffUser = await repo.userByPhone('777000099');
      expect(staffUser, isNotNull);

      // استعلام الصلاحيات المستقلة
      final perms = await repo.staffPermissions(userId: staffUser!.id, storeId: storeId);
      expect(perms, isNotNull);
      expect(perms!['canViewSales'], 1);
      expect(perms['canWalletTransfer'], 0);
      expect(perms['canWalletWithdraw'], 0);
      expect(perms['canSettlement'], 0);

      // التحقق من قائمة أعضاء الفريق بالصلاحيات
      final staffList = await repo.storeStaffWithPermissions(me.id);
      final found = staffList.firstWhere((s) => s.userId == staffUser.id);
      expect(found.name, 'سامر المشرف');
      expect(found.roleType, 'SUPERVISOR');
      expect(found.canViewSales, isTrue);
      expect(found.canWalletTransfer, isFalse);
      expect(found.canWalletWithdraw, isFalse);
      expect(found.canSettlement, isFalse);
    });
  });
}
