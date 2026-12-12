// ============================================================
// A2Z HORIZON — مساعد القيود المزدوجة (JE) — القاعدة الذهبية
// كل عملية مالية = قيد متوازن: مجموع المدين = مجموع الدائن
// ============================================================
import 'package:sqflite/sqflite.dart';
import '../core/constants.dart';
import '../core/format.dart';

class OpFail implements Exception {
  final String message;
  OpFail(this.message);

  /// v16.19 (تدقيق التشغيل الفعلي): رسالة مفهومة للزبون — الواجهات تعرض
  /// الخطأ بـ e.toString() فكان الزبون يرى «Instance of 'OpFail'» بدل
  /// «الكمية تتجاوز المخزون المتاح» ونحوها
  @override
  String toString() => message;
}

class Ledger {
  /// توليد الرقم التسلسلي التالي (مثال: JE-20261026-000123)
  static Future<String> nextCode(DatabaseExecutor txn, String seqKey, String prefix) async {
    final now = DateTime.now();
    final day = Dates.dayKey(now);
    final rows = await txn.query('seq', where: 'key = ?', whereArgs: [seqKey]);
    int counter = 0;
    if (rows.isEmpty) {
      await txn.insert('seq', {'key': seqKey, 'value': 0});
    } else {
      counter = (rows.first['value'] as int?) ?? 0;
    }
    counter += 1;
    await txn.update('seq', {'value': counter}, where: 'key = ?', whereArgs: [seqKey]);
    final width = seqKey == 'seq_je' ? 6 : 6;
    final n = counter.toString().padLeft(width, '0');
    return '$prefix-$day-$n';
  }

  static Future<int> entry(
    DatabaseExecutor txn, {
    required String opType,
    required String note,
    required String currency,
    required int amount,
    int? actorId,
    String? refType,
    int? refId,
    required List<(String, String, int)> lines, // (accountCode, side, amount)
    DateTime? at,
  }) async {
    // تحقق القاعدة الذهبية قبل الكتابة — لا يُكتب قيد غير متوازن أبداً
    int debits = 0, credits = 0;
    for (final l in lines) {
      if (l.$3 <= 0) throw OpFail('مبلغ سطر القيد غير صالح');
      if (l.$2 == 'DEBIT') {
        debits += l.$3;
      } else if (l.$2 == 'CREDIT') {
        credits += l.$3;
      } else {
        throw OpFail('طرف القيد غير صالح');
      }
    }
    if (debits != credits) throw OpFail('قيد غير متوازن — رفض الكتابة');

    final code = await nextCode(txn, SettingsKeys.jeCounter, 'JE');
    final id = await txn.insert('journal_entries', {
      'code': code,
      'opType': opType,
      'note': note,
      'currency': currency,
      'amount': amount,
      'actorId': actorId,
      'refType': refType,
      'refId': refId,
      'createdAt': (at ?? DateTime.now()).toIso8601String(),
    });
    for (final l in lines) {
      await txn.insert('journal_lines', {
        'entryId': id,
        'accountCode': l.$1,
        'side': l.$2,
        'amount': l.$3,
        'currency': currency,
      });
    }

    // مزامنة بنك الأمانة (P0 — مطابقة الأمانة تماماً): كل حركة دفترية على
    // حساب بنوك الأمانة 1101 تنعكس فوراً على رصيد البنك الرئيسي لعملة القيد
    // داخل نفس المعاملة — فلا يمكن أن تنفصل «الفلوس الحقيقية بالبنوك» عن
    // القيود مهما تتابعت العمليات. شاشة الأمانة تقرأ bank_accounts ولذا
    // أصبحت مطابقة بالبناء لا بالتدخل اليدوي.
    final bankDelta = lines
        .where((l) => l.$1 == Acct.trustBanks)
        .fold<int>(0, (acc, l) => acc + (l.$2 == 'DEBIT' ? l.$3 : -l.$3));
    if (bankDelta != 0) {
      final bankRows = await txn.query(
        'bank_accounts',
        where: 'currency = ?',
        whereArgs: [currency],
        orderBy: 'id',
        limit: 1,
      );
      if (bankRows.isNotEmpty) {
        await txn.rawUpdate(
          'UPDATE bank_accounts SET currentBalance = currentBalance + ?, lastStatementAt = ? WHERE id = ?',
          [bankDelta, (at ?? DateTime.now()).toIso8601String(), bankRows.first['id']],
        );
      }
    }
    return id;
  }

  /// حركة جيب مضمونة: debit يرفض إن لم يكفِ الرصيد (ذرية على مستوى SQL)
  static Future<void> movePocket(DatabaseExecutor txn, int pocketId, int delta) async {
    if (delta == 0) return;
    if (delta < 0) {
      final n = await txn.rawUpdate(
        'UPDATE pockets SET balance = balance + ? WHERE id = ? AND balance + ? >= 0',
        [delta, pocketId, delta],
      );
      if (n != 1) throw OpFail('الرصيد غير كافٍ');
    } else {
      final n = await txn.rawUpdate('UPDATE pockets SET balance = balance + ? WHERE id = ?', [delta, pocketId]);
      if (n != 1) throw OpFail('الجيب غير موجود');
    }
  }

  static Future<void> moveMetal(DatabaseExecutor txn, int userId, String metal, int deltaMilli) async {
    final rows = await txn.query('metal_vault', where: 'userId = ? AND metal = ?', whereArgs: [userId, metal]);
    if (rows.isEmpty) {
      if (deltaMilli < 0) throw OpFail('الرصيد المعدني غير كافٍ');
      await txn.insert('metal_vault', {'userId': userId, 'metal': metal, 'milliGrams': deltaMilli});
    } else {
      final cur = (rows.first['milliGrams'] as int?) ?? 0;
      if (cur + deltaMilli < 0) throw OpFail('الرصيد المعدني غير كافٍ');
      await txn.update('metal_vault', {'milliGrams': cur + deltaMilli}, where: 'userId = ? AND metal = ?', whereArgs: [userId, metal]);
    }
  }

  static Future<void> notify(
    DatabaseExecutor txn,
    int userId,
    String title,
    String body, {
    String type = 'system',
    DateTime? at,
  }) async {
    await txn.insert('notifications', {
      'userId': userId,
      'title': title,
      'body': body,
      'type': type,
      'read': 0,
      'createdAt': (at ?? DateTime.now()).toIso8601String(),
    });
  }
}
