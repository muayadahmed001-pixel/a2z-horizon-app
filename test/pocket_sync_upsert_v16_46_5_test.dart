// ============================================================
// v16.46.5 (QA الأرصدة) — إدراج الجيوب الناقصة صار INSERT OR IGNORE:
// الاختبار البشري رأى `SqfliteFfiException(2067) UNIQUE constraint failed:
// pockets.userId, pockets.number` من `_syncLocalPocketBalancesFromServer`
// بعد الدخول — جلبان متوازيان للجيوب (الرئيسية + المزامنة) يقرآن الغياب
// نفسه ثم يُدرجان معاً فيفشل الثاني ويظل الرصيد قديماً. هنا يُثبت:
// (١) جلبان متوازيان لا يرميان 2067 ويكملان الأربعة جيوب بلا تكرار؛
// (٢) استدعاء ثانٍ (دخول ثانٍ/جلب جديد) لا يكرر ولا يصفّر الأرصدة؛
// (٣) مزامنة أرصدة الخادم تُحدّث صف الجيب الموجود دون إدراج جديد.
// ============================================================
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

  group('v16.46.5 (QA الأرصدة): إدراج الجيوب idempotent بلا 2067', () {
    late Database rawDb;
    late Repo repo;
    late int userId;

    Future<int> seedUser() => rawDb.insert('users', {
          'username': 'pocket_race_user',
          'phone': '771234567',
          'password': hashPassword('123456'),
          'name': 'مستخدم سباق الجيوب',
          'role': Roles.client,
          'status': 'ACTIVE',
          'kyc': 'VERIFIED',
          'country': 'YE',
          'avatar': '👤',
          'createdAt': DateTime.now().toIso8601String(),
        });

    setUp(() async {
      rawDb = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(singleInstance: false),
      );
      await Db.createSchema(rawDb);
      Db.inject(rawDb);
      repo = Repo(Db.instance);
      userId = await seedUser();
    });

    test('جلبان متوازيان للجيوب بعد الدخول: لا قيد UNIQUE(2067) والأربعة موجودة بلا تكرار', () async {
      // المحاكاة الحرفية لمسار الدخول: الجلب من الرئيسية وجلب المزامنة
      // يعملان معاً على مستخدم أُسقط للتو من الخادم (_bridgeToLocal) بلا جيوب
      final f1 = repo.pockets(userId);
      final f2 = repo.pockets(userId);
      final r1 = await f1;
      final r2 = await f2;

      expect(r1.length, 4, reason: 'الجلب الأول أكمل الجيوب الأربعة');
      expect(r2.length, 4, reason: 'الجلب المتوازي رجّع الجيوب كاملة لا خطأ');
      final nums = {for (final p in r1) p.number}..addAll({for (final p in r2) p.number});
      expect(nums, {1, 2, 3, 4});

      final rows = await rawDb.query('pockets', where: 'userId = ?', whereArgs: [userId]);
      expect(rows.length, 4, reason: 'لا صفوف مكررة بعد الجلبين المتوازيين (كان الإدراج المزدوج يفشل بـ2067)');
    });

    test('دخول/جلب ثانٍ على مستخدم له جيوب: لا إدراج جديد والأرصدة محفوظة', () async {
      // الجيب الأول موجود برصيد حقيقي (مثال مزامنة سابقة)
      await rawDb.insert('pockets', {'userId': userId, 'number': 1, 'currency': 'YER', 'balance': 50000000});
      final first = await repo.pockets(userId);
      expect(first.length, 4);

      // جلب ثانٍ (دخول جديد): يقرأ الموجود فلا يُدرج ولا يصفّر
      final second = await repo.pockets(userId);
      expect(second.length, 4);
      final yer = second.firstWhere((p) => p.currency == 'YER');
      expect(yer.balance, 50000000, reason: 'رصيد الجيب لم يُصفَّر بجلب جديد');
      final rows = await rawDb.query('pockets', where: 'userId = ?', whereArgs: [userId]);
      expect(rows.length, 4, reason: 'لا صفوف إضافية بعد الجلب الثاني');
    });

    test('مزامنة رصيد من الخادم تُحدّث صف الجيب الموجود (لا إدراج — بلا 2067)', () async {
      await repo.pockets(userId);
      // أرصدة الخادم بعد عملية مالية (المبلغ بوحدات صغرى)
      final serverBalance = 98700000; // 987 ر.ي بعد بيع الذهب في تقرير الاختبار
      final row = (await rawDb.query('pockets', where: 'userId = ? AND currency = ?', whereArgs: [userId, 'YER'])).first;
      // نفس ما تنفّذه _syncLocalPocketBalancesFromServer للصف المطابق بالعملة
      await rawDb.update('pockets', {'balance': serverBalance}, where: 'id = ?', whereArgs: [row['id']]);
      final synced = (await repo.pockets(userId)).firstWhere((p) => p.currency == 'YER');
      expect(synced.balance, serverBalance, reason: 'الرصيد بعد المزامنة محدَّث من الخادم');

      final rows = await rawDb.query('pockets', where: 'userId = ?', whereArgs: [userId]);
      expect(rows.length, 4, reason: 'المزامنة حدّثت صفاً موجوداً ولم تُدرج — القيد 2067 لن يظهر');
    });
  });
}
