// اختبار انحدار: حذف نهائي للبطاقة الافتراضية وصناديق الادخار وإدارة المصروفات
// — لا تُنشأ جداولها على التثبيت الجديد، وتُحذف جداولها القديمة عند فتح قاعدة قديمة.
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:a2z_horizon/data/db.dart';

const List<String> _removedTables = [
  'money_boxes',
  'money_box_logs',
  'virtual_cards',
  'virtual_card_logs',
  'expenses',
  'expense_budgets',
];

Future<Set<String>> _schemaNames(Database db, {required String type}) async {
  final rows = await db.rawQuery(
    "SELECT name FROM sqlite_master WHERE type = ? AND name NOT LIKE 'sqlite_%'",
    [type],
  );
  return rows.map((r) => r['name'] as String).toSet();
}

Future<Database> _openMemory() => databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(singleInstance: false),
    );

void main() {
  setUpAll(sqfliteFfiInit);

  test('التثبيت الجديد: createSchema + الترحيل الآمن لا ينشئان جداول الميزات المحذوفة', () async {
    final db = await _openMemory();
    await Db.createSchema(db);
    await Db.runSafeMigrationsForTest(db);

    final tables = await _schemaNames(db, type: 'table');
    final indexes = await _schemaNames(db, type: 'index');
    for (final t in _removedTables) {
      expect(tables.contains(t), isFalse, reason: 'يجب ألا يُنشأ جدول $t');
    }
    expect(indexes.contains('idx_expenses_user_month'), isFalse);
    // جداول الميزات الباقية لم تتأثر
    expect(tables.contains('airtime_advances'), isTrue);
    expect(tables.contains('users'), isTrue);
    await db.close();
  });

  test('جهاز مرقّى: قاعدة قديمة تحوي الجداول الستة تُحذف جداولها عند الترحيل الآمن', () async {
    final db = await _openMemory();
    // محاكاة قاعدة جهاز قديم فيها الجداول الستة وفهرس المصروفات
    await db.execute('''
      CREATE TABLE money_boxes (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        userId INTEGER NOT NULL,
        pocketId INTEGER NOT NULL,
        name TEXT NOT NULL,
        goalAmount INTEGER NOT NULL,
        savedAmount INTEGER NOT NULL DEFAULT 0,
        color TEXT NOT NULL DEFAULT 'GOLD',
        status TEXT NOT NULL DEFAULT 'OPEN',
        autoMode TEXT NOT NULL DEFAULT 'MANUAL',
        autoAmount INTEGER NOT NULL DEFAULT 0,
        targetDate TEXT,
        createdAt TEXT NOT NULL,
        closedAt TEXT
      )''');
    await db.execute('''
      CREATE TABLE money_box_logs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        boxId INTEGER NOT NULL,
        amount INTEGER NOT NULL,
        type TEXT NOT NULL,
        note TEXT,
        createdAt TEXT NOT NULL
      )''');
    await db.execute('''
      CREATE TABLE virtual_cards (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        userId INTEGER NOT NULL,
        pocketId INTEGER NOT NULL,
        cardNumber TEXT NOT NULL,
        cvv TEXT NOT NULL,
        holderName TEXT NOT NULL,
        color TEXT NOT NULL DEFAULT 'GOLD',
        status TEXT NOT NULL DEFAULT 'ACTIVE',
        createdAt TEXT NOT NULL
      )''');
    await db.execute('''
      CREATE TABLE virtual_card_logs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        cardId INTEGER NOT NULL,
        amount INTEGER NOT NULL,
        type TEXT NOT NULL,
        note TEXT,
        createdAt TEXT NOT NULL
      )''');
    await db.execute('''
      CREATE TABLE expenses (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        userId INTEGER NOT NULL,
        category TEXT NOT NULL,
        amount INTEGER NOT NULL,
        currency TEXT NOT NULL DEFAULT 'YER',
        note TEXT,
        spentAt TEXT NOT NULL,
        createdAt TEXT NOT NULL
      )''');
    await db.execute('CREATE INDEX idx_expenses_user_month ON expenses(userId, spentAt)');
    await db.execute('''
      CREATE TABLE expense_budgets (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        userId INTEGER NOT NULL,
        monthKey TEXT NOT NULL,
        category TEXT NOT NULL DEFAULT '__ALL__',
        cap INTEGER NOT NULL,
        UNIQUE(userId, monthKey, category)
      )''');
    await db.insert('money_boxes', {
      'userId': 1,
      'pocketId': 1,
      'name': 'هدف قديم',
      'goalAmount': 1000,
      'savedAmount': 0,
      'createdAt': DateTime.now().toIso8601String(),
    });

    final before = await _schemaNames(db, type: 'table');
    for (final t in _removedTables) {
      expect(before.contains(t), isTrue, reason: 'تهيئة الاختبار: جدول $t موجود');
    }

    // فتح القاعدة على الجهاز المرقّى يشغّل الترحيل الآمن (ويعاد عند كل فتح)
    await Db.runSafeMigrationsForTest(db);
    await Db.runSafeMigrationsForTest(db);

    final tables = await _schemaNames(db, type: 'table');
    final indexes = await _schemaNames(db, type: 'index');
    for (final t in _removedTables) {
      expect(tables.contains(t), isFalse, reason: 'يجب حذف الجدول القديم $t');
    }
    expect(indexes.contains('idx_expenses_user_month'), isFalse);
    // بقية الجداول أُنشئت/بقيت سليمة
    expect(tables.contains('airtime_advances'), isTrue);
    expect(tables.contains('users'), isTrue);
    await db.close();
  });
}
