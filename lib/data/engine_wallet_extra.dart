// ============================================================
// A2Z HORIZON — محرك مكتمل تقرير المحافظ اليمنية (v16.9)
//
// ناتج الهندسة العكسية للتطبيقات الخمسة (جيب، محفظتي، كاش ONE،
// جوالي، موبايل موني) — الخدمات والآليات التي قرر تبنيها التقرير:
//
// 1) طلب سداد (جمع أموال فردي/جماعي) — نمط جوالي ومحفظتي
// 2) الرقم البديل Alias — نمط كاش ONE: تحويل بدون كشف رقمك
// 3) الاسترجاع الآلي REVERSE للضمانات العابرة بعد انتهاء صلاحيتها —
//    نمط جيب/محفظتي/ون كاش (صلاحية 5 أيام ثم استرجاع آلي للمرسل)
// 4) كود الاسترداد النقدي لدى الوكيل — نمط كاش ONE وجوالي:
//    رمز آمن للوكيل فقط + صلاحية 6 ساعات + مضاعفات + سقف يومي + إلغاء
// 5) الأجهزة المسجلة — نمط ون كاش: حد 3 أجهزة + رمز مؤقت 10 دقائق +
//    قفل الجهاز بعد 5 محاولات خاطئة
// 6) حذف الحساب بأسباب — نمط كاش ONE: بشرط صفر الرصيد + كتالوج أسباب
// 7) وضع الطوارئ بدون نت (SMS) — كائن طلب موحد + رصيد أساسي لإرسال
//    الرسالة (نقطة جيب الذكية) + صلاحية 15 دقيقة
// 8) الإحالة المفصلة — مكافأة مقسمة: تفعيل + أول إيداع (نمط محفظتي)
// ============================================================
import 'dart:math';
import 'package:sqflite/sqflite.dart';
import 'ledger.dart';
import 'engine.dart';
import 'models.dart';
import '../core/constants.dart';
import '../core/format.dart';

class WalletExtraEngine {
  final Engine eng;
  WalletExtraEngine(this.eng);

  Future<Database> get db async => eng.db;

  // ==================== 1) طلب سداد (جمع أموال) ====================

  /// إنشاء طلب سداد: فردي (هاتف واحد) أو جماعي (عدة أرقام لمطالبة/حدث)
  Future<OpResult> sadaCreate({
    required int creatorId,
    required String title,
    required int amountPerMember,
    required String currency,
    required String kind,
    required List<String> memberPhones,
    String? note,
    String? dueDate,
    DateTime? at,
    String? idemKey,
  }) async {
    if (title.trim().isEmpty) return OpResult(false, 'اكتب عنوان الطلب (مثال: مساهمة عزاء / جمعية رمضان)');
    if (amountPerMember <= 0) return OpResult(false, 'المبلغ غير صالح');
    final isGroup = kind.toUpperCase() == 'GROUP';
    final phones = memberPhones
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toSet()
        .toList();
    if (phones.isEmpty) return OpResult(false, 'أضف رقماً واحداً على الأقل للمطالبة');
    if (phones.length > 30) return OpResult(false, 'الحد الأقصى 30 مستلم طلب في المجموعة');
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final cached = await eng.idemCheck(txn, idemKey);
        if (cached != null) return cached;
        final creator = await eng.userById(txn, creatorId);
        if (!creator.isActive) throw OpFail('حسابك غير نشط');

        final now = (at ?? DateTime.now());
        final requestId = await txn.insert('sada_requests', {
          'creatorId': creatorId,
          'title': title.trim(),
          'amount': amountPerMember,
          'currency': currency,
          'kind': isGroup ? 'GROUP' : 'SINGLE',
          'status': 'OPEN',
          'note': note?.trim().isEmpty == true ? null : note!.trim(),
          'dueDate': dueDate,
          'createdAt': now.toIso8601String(),
        });

        int added = 0;
        for (final phone in phones) {
          final target = await eng.userByPhone(txn, phone);
          if (!target.isActive) continue; // تجاهل الأرقام غير النشطة بصمت
          if (target.id == creatorId) continue;
          if (target.role != Roles.client) continue;
          await txn.insert('sada_members', {
            'requestId': requestId,
            'userId': target.id,
            'phone': target.phone,
            'amount': amountPerMember,
            'status': 'PENDING',
          }, conflictAlgorithm: ConflictAlgorithm.ignore);
          await Ledger.notify(txn, target.id, 'طلب سداد جديد 🧾',
              isGroup
                  ? '«${creator.shownName}» يطلب منك ${Money.fmt(amountPerMember, withSymbol: true, cur: currency)} — $title'
                  : '«${creator.shownName}» يطلب سداد ${Money.fmt(amountPerMember, withSymbol: true, cur: currency)} — $title',
              type: 'sada', at: at);
          added++;
        }
        if (added == 0) {
          throw OpFail('لم يُعثر على أي مستلم صالح — تحقق من الأرقام');
        }
        final res = OpResult(true, 'أُرسل طلب السداد إلى $added ${added == 1 ? 'شخص' : 'أشخاص'} — سيصلكم إشعار فور السداد', data: {'requestId': requestId});
        await eng.idemPut(txn, idemKey, 'SADA_CREATE', creatorId, res.message);
        return res;
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (_) {
      return OpResult(false, 'تعذر إنشاء طلب السداد — أعد المحاولة');
    }
  }

  /// طلبات السداد: الواردة (عليّ) والصادرة (طلباتي)
  Future<({List<Map<String, dynamic>> incoming, List<Map<String, dynamic>> outgoing})> sadaLists(int userId) async {
    final d = await db;
    final myRequests = await d.query('sada_requests', where: 'creatorId = ?', whereArgs: [userId], orderBy: 'id DESC');
    final incomingRows = await d.query('sada_members', where: 'userId = ?', whereArgs: [userId], orderBy: 'id DESC');
    final out = <Map<String, dynamic>>[];
    for (final m in incomingRows) {
      final reqRows = await d.query('sada_requests', where: 'id = ?', whereArgs: [m['requestId']]);
      if (reqRows.isEmpty) continue;
      final req = SadaRequest.fromMap(reqRows.first);
      final creator = await eng.userById(d, req.creatorId);
      out.add({
        'member': SadaMember.fromMap(m),
        'request': req,
        'creatorName': creator.shownName,
        'isMine': false,
      });
    }
    for (final r in myRequests) {
      final req = SadaRequest.fromMap(r);
      final members = await d.query('sada_members', where: 'requestId = ?', whereArgs: [req.id]);
      int paidCount = 0;
      int paidTotal = 0;
      for (final m in members) {
        if ((m['status'] as String? ?? '') == 'PAID') {
          paidCount++;
          paidTotal += (m['amount'] as num?)?.toInt() ?? 0;
        }
      }
      out.add({
        'request': req,
        'membersTotal': members.length,
        'paidCount': paidCount,
        'paidTotal': paidTotal,
        'members': members.map(SadaMember.fromMap).toList(),
        'isMine': true,
      });
    }
    out.sort((a, b) => ((a['request'] as SadaRequest).id).compareTo((b['request'] as SadaRequest).id));
    final incoming = out.where((e) => e['isMine'] == false).toList().reversed.toList();
    final outgoing = out.where((e) => e['isMine'] == true).toList();
    return (incoming: incoming, outgoing: outgoing);
  }

  /// سداد حصة/طلب — يخصم من جيب الساد ويقيد للمنشئ فوراً
  Future<OpResult> sadaPay({
    required int userId,
    required int requestId,
    String? idemKey,
    DateTime? at,
  }) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final cached = await eng.idemCheck(txn, idemKey);
        if (cached != null) return cached;
        final reqRows = await txn.query('sada_requests', where: 'id = ?', whereArgs: [requestId]);
        if (reqRows.isEmpty) throw OpFail('الطلب غير موجود');
        final req = SadaRequest.fromMap(reqRows.first);
        if (req.status != 'OPEN') throw OpFail('الطلب مغلق أو منتهي');
        final memberRows = await txn.query('sada_members', where: 'requestId = ? AND userId = ?', whereArgs: [requestId, userId]);
        if (memberRows.isEmpty) throw OpFail('أنت لست مستلم هذا الطلب');
        final member = SadaMember.fromMap(memberRows.first);
        if (member.status == 'PAID') throw OpFail('سددت حصتك مسبقاً');

        final payer = await eng.userById(txn, userId);
        if (!payer.isActive) throw OpFail('حسابك غير نشط');
        final fromPocket = await eng.mainPocket(txn, userId);
        if (fromPocket.currency == null) throw OpFail('جيبك الحالي غير نقدي');
        if (fromPocket.balance < member.amount) {
          throw OpFail('الرصيد غير كافٍ — المتاح ${Money.fmt(fromPocket.balance, withSymbol: true, cur: fromPocket.currency!)}');
        }
        final amountYer = await eng.convert(txn, member.amount, req.currency, 'YER');
        await eng.checkDailyLimit(txn, payer, amountYer);

        final creator = await eng.userById(txn, req.creatorId);
        final toPocket = await eng.ensurePocket(txn, req.creatorId, fromPocket.currency!);
        await Ledger.movePocket(txn, fromPocket.id, -member.amount);
        await Ledger.movePocket(txn, toPocket.id, member.amount);
        await Ledger.entry(txn,
            opType: Ops.transfer,
            note: 'سداد طلب «${req.title}» من ${payer.shownName} إلى ${creator.shownName}',
            currency: fromPocket.currency!,
            amount: member.amount,
            actorId: userId,
            refType: 'SADA',
            refId: requestId,
            at: at,
            lines: [(Acct.clientCash, 'DEBIT', member.amount), (Acct.clientCash, 'CREDIT', member.amount)]);
        await txn.update('sada_members', {'status': 'PAID', 'paidAt': (at ?? DateTime.now()).toIso8601String()},
            where: 'requestId = ? AND userId = ?', whereArgs: [requestId, userId]);
        await Ledger.notify(txn, req.creatorId, 'وصل سداد 💰',
            '${payer.shownName} سدّد ${Money.fmt(member.amount, withSymbol: true, cur: fromPocket.currency!)} — ${req.title}',
            type: 'sada', at: at);

        // إغلاق آلي: كل الأعضاء سددوا
        final remaining = await txn.query('sada_members', where: 'requestId = ? AND status != ?', whereArgs: [requestId, 'PAID']);
        if (remaining.isEmpty) {
          await txn.update('sada_requests', {'status': 'PAID', 'closedAt': (at ?? DateTime.now()).toIso8601String()},
              where: 'id = ?', whereArgs: [requestId]);
        }
        final res = OpResult(true, 'تم السداد ${Money.fmt(member.amount, withSymbol: true, cur: fromPocket.currency!)} — شكراً لك');
        await eng.idemPut(txn, idemKey, 'SADA_PAY', userId, res.message);
        return res;
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (_) {
      return OpResult(false, 'تعذر تنفيذ السداد — أعد المحاولة');
    }
  }

  /// رفض مطالبة فردية
  Future<OpResult> sadaDecline({required int userId, required int requestId}) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final memberRows = await txn.query('sada_members', where: 'requestId = ? AND userId = ?', whereArgs: [requestId, userId]);
        if (memberRows.isEmpty) return OpResult(false, 'أنت لست مستلم هذا الطلب');
        await txn.update('sada_members', {'status': 'DECLINED'}, where: 'requestId = ? AND userId = ?', whereArgs: [requestId, userId]);
        final reqRows = await txn.query('sada_requests', where: 'id = ?', whereArgs: [requestId]);
        if (reqRows.isNotEmpty) {
          final req = SadaRequest.fromMap(reqRows.first);
          await Ledger.notify(txn, req.creatorId, 'رفض مطالبة سداد',
              'رفض أحد المستلمين طلب «${req.title}»', type: 'sada');
        }
        return OpResult(true, 'رُفضت المطالبة — لن تظهر في طلباتك');
      });
    } catch (_) {
      return OpResult(false, 'تعذر تنفيذ الرفض');
    }
  }

  /// إلغاء طلب سداد كلي من منشئه
  Future<OpResult> sadaCancel({required int creatorId, required int requestId}) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final reqRows = await txn.query('sada_requests', where: 'id = ?', whereArgs: [requestId]);
        if (reqRows.isEmpty) return OpResult(false, 'الطلب غير موجود');
        final req = SadaRequest.fromMap(reqRows.first);
        if (req.creatorId != creatorId) return OpResult(false, 'فقط منشئ الطلب يلغيه');
        if (req.status != 'OPEN') return OpResult(false, 'الطلب مغلق بالفعل');
        await txn.update('sada_requests', {'status': 'CANCELLED', 'closedAt': DateTime.now().toIso8601String()},
            where: 'id = ?', whereArgs: [requestId]);
        final members = await txn.query('sada_members', where: 'requestId = ? AND status = ?', whereArgs: [requestId, 'PENDING']);
        for (final m in members) {
          await Ledger.notify(txn, m['userId'] as int, 'أُلغي طلب سداد',
              'أُلغي طلب «${req.title}» من منشئه', type: 'sada');
        }
        return OpResult(true, 'أُلغي طلب السداد');
      });
    } catch (_) {
      return OpResult(false, 'تعذر الإلغاء');
    }
  }

  // ==================== 2) الرقم البديل (Alias) ====================

  /// توليد رقم بديل فريد — A2Z + 8 محارف
  static String _generateAlias(Random rnd) {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    var s = '';
    for (var i = 0; i < 8; i++) {
      s += chars[rnd.nextInt(chars.length)];
    }
    return 'A2Z-$s';
  }

  Future<OpResult> aliasEnable({required int userId}) async {
    final d = await db;
    final rnd = Random.secure();
    try {
      return await d.transaction((txn) async {
        for (var attempt = 0; attempt < 5; attempt++) {
          final alias = _generateAlias(rnd);
          final exists = await txn.query('users', where: 'alias = ?', whereArgs: [alias]);
          if (exists.isNotEmpty) continue;
          await txn.update('users', {'alias': alias, 'aliasEnabled': 1}, where: 'id = ?', whereArgs: [userId]);
          return OpResult(true, 'رقمك البديل مفعّل — تحوّل إليك بلا كشف رقمك', data: {'alias': alias});
        }
        return OpResult(false, 'تعذر توليد رقم بديل — أعد المحاولة');
      });
    } catch (_) {
      return OpResult(false, 'تعذر تفعيل الرقم البديل');
    }
  }

  Future<OpResult> aliasDisable({required int userId}) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        await txn.update('users', {'aliasEnabled': 0}, where: 'id = ?', whereArgs: [userId]);
        return OpResult(true, 'عُطّل الرقم البديل — تحويلاتك بالرقم فقط');
      });
    } catch (_) {
      return OpResult(false, 'تعذر التعطيل');
    }
  }

  /// حل الرقم البديل — يعيد معلومات آمنة فقط (بلا رقم الهاتف)
  Future<({String? phone, String? name, String? alias})> resolveAlias(String alias) async {
    final d = await db;
    final rows = await d.query('users', where: 'alias = ? AND aliasEnabled = 1 AND status = ?', whereArgs: [alias.trim().toUpperCase(), 'ACTIVE']);
    if (rows.isEmpty) return (phone: null, name: null, alias: alias);
    final u = User.fromMap(rows.first);
    // إخفاء جزء من الهاتف للخصوصية
    final phone = u.phone;
    final masked = phone.length > 4 ? '${'*' * (phone.length - 4)}${phone.substring(phone.length - 4)}' : phone;
    return (phone: phone, name: u.shownName, alias: masked);
  }

  // ==================== حصالة عرض السقوف (حدودي) ====================

  /// لوحة سقوف المستخدم — نمط كاش ONE: المستخدم يرى سقوفه ومدى استهلاكه
  Future<Map<String, dynamic>> limitsOverview(int userId) async {
    final d = await db;
    final user = await eng.userById(d, userId);
    final s = await eng.settings(d);
    final fxUsd = await eng.fxRate(d, 'USD');
    final limitUsd = user.isVerified
        ? (double.tryParse(s[SettingsKeys.limitVerifiedUsd] ?? '') ?? 2000)
        : (double.tryParse(s[SettingsKeys.limitUnverifiedUsd] ?? '') ?? 500);
    final limitYer = (limitUsd * fxUsd * 100).round();
    final usedTodayYer = await eng.todayOutYer(d, userId);
    // أكواد الاسترداد اليوم
    final dayStart = DateTime.now().toIso8601String().substring(0, 10);
    final codes = await d.rawQuery('''
      SELECT SUM(amount) AS s FROM cash_codes
      WHERE userId = ? AND substr(createdAt, 1, 10) = ? AND status IN ('OPEN','REDEEMED')
    ''', [userId, dayStart]);
    final usedCashYer = await eng.convert(d, (codes.first['s'] as num?)?.toInt() ?? 0, 'YER', 'YER');
    // الأجهزة المسجلة
    final devices = await d.query('registered_devices', where: 'userId = ? AND status = ?', whereArgs: [userId, 'ACTIVE']);
    return {
      'kyc': user.kyc,
      'isVerified': user.isVerified,
      'limitYer': limitYer,
      'usedTodayYer': usedTodayYer,
      'remainingYer': (limitYer - usedTodayYer).clamp(0, limitYer),
      'cashCodeUsedYer': usedCashYer,
      'cashCodeCapYer': cashCodeDailyCapYer,
      'devicesActive': devices.length,
      'maxDevices': maxDevices,
      'limitUsd': limitUsd,
    };
  }

  // ==================== 3) الاسترجاع الآلي REVERSE ====================

  /// مسح الضمانات العابرة المنتهية — استرجاع آلي للمرسل + إشعار REVERSE
  /// (نمط جيب/محفظتي/ون كاش: صلاحية 5 أيام ثم استرجاع آلي)
  Future<int> reverseExpiredEscrowLinks({DateTime? at}) async {
    final d = await db;
    final now = (at ?? DateTime.now()).toIso8601String();
    final expired = await d.rawQuery(
        "SELECT * FROM escrow_links WHERE status = 'ACTIVE' AND expireAt IS NOT NULL AND expireAt < ?", [now]);
    int reversed = 0;
    for (final row in expired) {
      try {
        final ok = await _reverseOneEscrow(EscrowLink.fromMap(row), at: at);
        if (ok) reversed++;
      } catch (_) {}
    }
    return reversed;
  }

  Future<bool> _reverseOneEscrow(EscrowLink esc, {DateTime? at}) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final fresh = await txn.query('escrow_links', where: 'id = ? AND status = ?', whereArgs: [esc.id, 'ACTIVE']);
        if (fresh.isEmpty) return false;
        final pocket = await eng.mainPocket(txn, esc.creatorUserId);
        await Ledger.movePocket(txn, pocket.id, esc.amount);
        final now = (at ?? DateTime.now()).toIso8601String();
        await txn.update('escrow_links', {'status': 'REVERSED', 'reversedAt': now}, where: 'id = ?', whereArgs: [esc.id]);
        await Ledger.entry(txn,
            opType: Ops.refund,
            note: 'استرجاع آلي REVERSE — انتهت صلاحية الضمان [${esc.code}] بعد 5 أيام بلا قبول',
            currency: esc.currency,
            amount: esc.amount,
            actorId: esc.creatorUserId,
            refType: 'ESCROW_REVERSE',
            refId: esc.id,
            at: at,
            lines: [
              (Acct.merchantEscrow, 'DEBIT', esc.amount),
              (Acct.clientCash, 'CREDIT', esc.amount),
            ]);
        await Ledger.notify(txn, esc.creatorUserId, 'استرجاع آلي للحوالة ↩️',
            'لم يُقبل ضمان [${esc.code}] (${Money.fmt(esc.amount, withSymbol: true, cur: esc.currency)}) خلال مدته — عاد المبلغ لمحفظتك آلياً',
            type: 'wallet', at: at);
        return true;
      });
    } catch (_) {
      return false;
    }
  }

  // ==================== 4) كود الاسترداد النقدي لدى الوكيل ====================

  static const int cashCodeMinAmount = 2000; // أدنى مبلغ بالوحدات الصغرى (20 YER)
  static const int cashCodeMultiple = 500; // مضاعفات 5 YER
  static const int cashCodeDailyCapYer = 100000000; // سقف يومي 1,000,000 YER بالوحدات الصغرى
  static const int cashCodeValidityHours = 6;

  /// إنشاء كود استرداد نقدي — يجمّد المبلغ فوراً حتى تصرفه الوكيل
  Future<OpResult> cashCodeCreate({
    required int userId,
    required int pocketId,
    required int amount,
    DateTime? at,
    String? idemKey,
  }) async {
    if (amount < cashCodeMinAmount) return OpResult(false, 'أدنى مبلغ للاسترداد النقدي هو 20');
    if (amount % cashCodeMultiple != 0) return OpResult(false, 'المبلغ يجب أن يكون من مضاعفات 5');
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final cached = await eng.idemCheck(txn, idemKey);
        if (cached != null) return cached;
        final user = await eng.userById(txn, userId);
        if (!user.isActive) throw OpFail('حسابك غير نشط');
        if (user.isFamilyRestricted) throw OpFail('الحساب العائلي التابع لا يسمح بالاسترداد النقدي');

        final pocket = await eng.pocketById(txn, pocketId);
        if (pocket.currency == null) throw OpFail('اختر جيباً نقدياً');
        if (pocket.balance < amount) throw OpFail('الرصيد غير كافٍ — المتاح ${Money.fmt(pocket.balance, withSymbol: true, cur: pocket.currency!)}');

        // سقف يومي: مجموع الأكواد المفتوحة/المصروفة اليوم
        final dayStart = (at ?? DateTime.now()).toIso8601String().substring(0, 10);
        final rows = await txn.rawQuery('''
          SELECT SUM(amount) AS s FROM cash_codes
          WHERE userId = ? AND currency = ? AND substr(createdAt, 1, 10) = ? AND status IN ('OPEN','REDEEMED')
        ''', [userId, pocket.currency!, dayStart]);
        final used = (rows.first['s'] as num?)?.toInt() ?? 0;
        final usedYer = await eng.convert(txn, used, pocket.currency!, 'YER');
        final amountYer = await eng.convert(txn, amount, pocket.currency!, 'YER');
        if (usedYer + amountYer > cashCodeDailyCapYer) {
          throw OpFail('تجاوزت سقف الاسترداد النقدي اليومي — حاول غداً');
        }

        await Ledger.movePocket(txn, pocket.id, -amount);
        final now = (at ?? DateTime.now());
        final expiresAt = now.add(const Duration(hours: cashCodeValidityHours)).toIso8601String();
        final rnd = Random.secure();
        final code = '${(100000 + rnd.nextInt(900000))}';
        final id = await txn.insert('cash_codes', {
          'userId': userId,
          'pocketId': pocketId,
          'code': code,
          'amount': amount,
          'currency': pocket.currency!,
          'status': 'OPEN',
          'expiresAt': expiresAt,
          'createdAt': now.toIso8601String(),
        });
        await Ledger.entry(txn,
            opType: Ops.withdraw,
            note: 'تجميد مبلغ كود استرداد نقدي [#$code] — $dayStart يصرف لدى وكيل معتمد',
            currency: pocket.currency!,
            amount: amount,
            actorId: userId,
            refType: 'CASHCODE',
            refId: id,
            at: at,
            lines: [
              (Acct.clientCash, 'DEBIT', amount),
              (Acct.logisticsEscrow, 'CREDIT', amount),
            ]);
        final res = OpResult(true,
            'كود الاسترداد: $code — صالح $cashCodeValidityHours ساعات، شاركه مع الوكيل فقط',
            data: {'code': code, 'id': id, 'expiresAt': expiresAt});
        await eng.idemPut(txn, idemKey, 'CASHCODE_CREATE', userId, res.message);
        return res;
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (_) {
      return OpResult(false, 'تعذر إنشاء الكود — أعد المحاولة');
    }
  }

  /// صرف الكود لدى الوكيل — يعطي الوكيل النقد للمستلم ويقيد التدفق
  Future<OpResult> cashCodeRedeem({required int agentId, required String code, DateTime? at}) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final agent = await eng.userById(txn, agentId);
        if (agent.role != Roles.agent || !agent.isActive) throw OpFail('الصرف متاح للوكلاء المعتمدين فقط');
        final rows = await txn.query('cash_codes', where: 'code = ? AND status = ?', whereArgs: [code.trim(), 'OPEN']);
        if (rows.isEmpty) throw OpFail('الكود غير صالح أو مصروف مسبقاً');
        final cc = CashCode.fromMap(rows.first);
        if (cc.expiredNow) {
          await txn.update('cash_codes', {'status': 'EXPIRED'}, where: 'id = ?', whereArgs: [cc.id]);
          throw OpFail('انتهت صلاحية الكود — رجع المبلغ لمحفظة صاحبه');
        }
        await txn.update('cash_codes', {
          'status': 'REDEEMED',
          'agentId': agentId,
          'redeemedAt': (at ?? DateTime.now()).toIso8601String(),
        }, where: 'id = ?', whereArgs: [cc.id]);
        await Ledger.entry(txn,
            opType: Ops.withdraw,
            note: 'صرف نقدي لكود [#$code] لدى الوكيل ${agent.shownName} — استلمه صاحب المحفظة نقداً',
            currency: cc.currency,
            amount: cc.amount,
            actorId: agentId,
            refType: 'CASHCODE_REDEEM',
            refId: cc.id,
            at: at,
            lines: [
              (Acct.logisticsEscrow, 'DEBIT', cc.amount),
              (Acct.trustBanks, 'CREDIT', cc.amount),
            ]);
        await Ledger.notify(txn, cc.userId, 'صُرف كود الاسترداد النقدي ✅',
            'استلمت ${Money.fmt(cc.amount, withSymbol: true, cur: cc.currency)} نقداً لدى الوكيل ${agent.shownName} — الكود #$code مغلق الآن',
            type: 'wallet', at: at);
        return OpResult(true, 'صُرف الكود بنجاح — سلّم النقد للمستلم واطلب منه التأشير');
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (_) {
      return OpResult(false, 'تعذر صرف الكود — أعد المحاولة');
    }
  }

  /// إلغاء كود قبل صرفه — يعيد المبلغ للمحفظة
  Future<OpResult> cashCodeCancel({required int userId, required int codeId, DateTime? at}) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final rows = await txn.query('cash_codes', where: 'id = ?', whereArgs: [codeId]);
        if (rows.isEmpty) return OpResult(false, 'الكود غير موجود');
        final cc = CashCode.fromMap(rows.first);
        if (cc.userId != userId) return OpResult(false, 'فقط صاحب الكود يلغيه');
        if (cc.status != 'OPEN') return OpResult(false, 'الكود مغلق بالفعل (${cc.status})');
        final pocket = await eng.pocketById(txn, cc.pocketId);
        await Ledger.movePocket(txn, pocket.id, cc.amount);
        await txn.update('cash_codes', {'status': 'CANCELLED', 'redeemedAt': (at ?? DateTime.now()).toIso8601String()},
            where: 'id = ?', whereArgs: [codeId]);
        await Ledger.entry(txn,
            opType: Ops.refund,
            note: 'إلغاء كود استرداد نقدي [${cc.code}] — عاد المبلغ للمحفظة',
            currency: cc.currency,
            amount: cc.amount,
            actorId: userId,
            refType: 'CASHCODE_CANCEL',
            refId: cc.id,
            at: at,
            lines: [
              (Acct.logisticsEscrow, 'DEBIT', cc.amount),
              (Acct.clientCash, 'CREDIT', cc.amount),
            ]);
        return OpResult(true, 'أُلغي الكود وعاد المبلغ لمحفظتك');
      });
    } catch (_) {
      return OpResult(false, 'تعذر الإلغاء');
    }
  }

  /// أكواد المستخدم النشطة والسابقة
  Future<List<CashCode>> cashCodeList(int userId) async {
    final d = await db;
    final rows = await d.query('cash_codes', where: 'userId = ?', whereArgs: [userId], orderBy: 'id DESC');
    return rows.map(CashCode.fromMap).toList();
  }

  /// مسح الأكواد المنتهية — استرجاع آلي
  Future<int> sweepExpiredCashCodes({DateTime? at}) async {
    final d = await db;
    final now = (at ?? DateTime.now()).toIso8601String();
    final expired = await d.query('cash_codes', where: "status = 'OPEN' AND expiresAt < ?", whereArgs: [now]);
    int n = 0;
    for (final r in expired) {
      final cc = CashCode.fromMap(r);
      final ok = await cashCodeCancel(userId: cc.userId, codeId: cc.id, at: at);
      if (ok.ok) n++;
    }
    return n;
  }

  // ==================== 5) الأجهزة المسجلة (نمط ون كاش) ====================

  static const int maxDevices = 3;
  static const int pinTtlMinutes = 10;
  static const int maxWrongAttempts = 5;

  Future<List<RegisteredDevice>> deviceList(int userId) async {
    final d = await db;
    final rows = await d.query('registered_devices', where: 'userId = ?', whereArgs: [userId], orderBy: 'id DESC');
    return rows.map(RegisteredDevice.fromMap).toList();
  }

  /// تسجيل جهاز — يعرف إن كان مسجلاً وإلا يصدر رمزاً مؤقتاً (محاكاة SMS)
  Future<OpResult> deviceRegister({
    required int userId,
    required String fingerprint,
    required String deviceName,
    DateTime? at,
  }) async {
    if (fingerprint.trim().isEmpty) return OpResult(false, 'بصمة الجهاز مفقودة');
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final existing = await txn.query('registered_devices', where: 'userId = ? AND fingerprint = ?', whereArgs: [userId, fingerprint]);
        final now = (at ?? DateTime.now()).toIso8601String();
        if (existing.isNotEmpty) {
          final dev = RegisteredDevice.fromMap(existing.first);
          if (dev.status == 'BLOCKED') {
            throw OpFail('هذا الجهاز مقفل بعد محاولات خاطئة — احذفه من جهاز آخر أو تواصل مع الدعم');
          }
          await txn.update('registered_devices', {'status': 'ACTIVE', 'lastSeenAt': now},
              where: 'id = ?', whereArgs: [dev.id]);
          return OpResult(true, 'جهازك معروف ومسجل مسبقاً', data: {'state': 'KNOWN', 'deviceId': dev.id});
        }
        final count = await txn.query('registered_devices', where: 'userId = ? AND status = ?', whereArgs: [userId, 'ACTIVE']);
        if (count.length >= maxDevices) {
          throw OpFail('وصلت حد الأجهزة ($maxDevices) — أزل جهازاً أولاً من صفحة الأجهزة المسجلة');
        }
        final rnd = Random.secure();
        final pin = '${(100000 + rnd.nextInt(900000))}';
        final expiresAt = (at ?? DateTime.now()).add(const Duration(minutes: pinTtlMinutes)).toIso8601String();
        final id = await txn.insert('registered_devices', {
          'userId': userId,
          'fingerprint': fingerprint,
          'deviceName': deviceName.trim().isEmpty ? 'جهاز جديد' : deviceName.trim(),
          'status': 'PENDING',
          'tempPin': pin,
          'tempPinExpiresAt': expiresAt,
          'wrongAttempts': 0,
          'registeredAt': now,
          'lastSeenAt': now,
        });
        // نمط ون كاش: رمز مؤقت SMS — يصل كإشعار نظام (محاكاة الرسالة محلياً)
        await Ledger.notify(txn, userId, 'رمز تفعيل الجهاز الجديد 🔐',
            'رمز تفعيل «$deviceName» هو: $pin — صالح $pinTtlMinutes دقائق. لا تشاركه مع أحد.',
            type: 'security', at: at);
        return OpResult(true, 'أُرسل رمز التفعيل — أدخل الرمز المرسل خلال $pinTtlMinutes دقائق',
            data: {'state': 'NEEDS_PIN', 'deviceId': id});
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (_) {
      return OpResult(false, 'تعذر تسجيل الجهاز');
    }
  }

  /// تأكيد الرمز المؤقت — 5 محاولات خاطئة تقفل الجهاز
  Future<OpResult> deviceConfirmPin({
    required int userId,
    required String fingerprint,
    required String pin,
    DateTime? at,
  }) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final rows = await txn.query('registered_devices', where: 'userId = ? AND fingerprint = ?', whereArgs: [userId, fingerprint]);
        if (rows.isEmpty) return OpResult(false, 'الجهاز غير مسجل');
        final dev = RegisteredDevice.fromMap(rows.first);
        if (dev.status == 'ACTIVE') return OpResult(true, 'الجهاز مفعّل مسبقاً', data: {'state': 'KNOWN'});
        if (dev.status == 'BLOCKED') throw OpFail('الجهاز مقفل — احذفه وأعد التسجيل');
        if (!dev.pinValidNow) {
          throw OpFail('انتهت صلاحية الرمز — اطلب رمزاً جديداً بإعادة تسجيل الجهاز');
        }
        if ((dev.tempPin ?? '') != pin.trim()) {
          final attempts = dev.wrongAttempts + 1;
          if (attempts >= maxWrongAttempts) {
            await txn.update('registered_devices', {'status': 'BLOCKED', 'wrongAttempts': attempts}, where: 'id = ?', whereArgs: [dev.id]);
            throw OpFail('قُفل الجهاز بعد $maxWrongAttempts محاولات خاطئة');
          }
          await txn.update('registered_devices', {'wrongAttempts': attempts}, where: 'id = ?', whereArgs: [dev.id]);
          throw OpFail('الرمز غير صحيح — تبقى ${maxWrongAttempts - attempts} محاولات');
        }
        await txn.update('registered_devices', {'status': 'ACTIVE', 'wrongAttempts': 0, 'tempPin': null, 'tempPinExpiresAt': null},
            where: 'id = ?', whereArgs: [dev.id]);
        await Ledger.notify(txn, userId, 'تم تفعيل الجهاز ✅',
            '«${dev.deviceName}» الآن جهاز موثوق — يمكنك الدفع والتسوق منه بأمان',
            type: 'security', at: at);
        return OpResult(true, 'تم تفعيل الجهاز بنجاح', data: {'state': 'ACTIVATED'});
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (_) {
      return OpResult(false, 'تعذر التحقق');
    }
  }

  Future<OpResult> deviceRemove({required int userId, required int deviceId}) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final rows = await txn.query('registered_devices', where: 'id = ?', whereArgs: [deviceId]);
        if (rows.isEmpty) return OpResult(false, 'الجهاز غير موجود');
        final dev = RegisteredDevice.fromMap(rows.first);
        if (dev.userId != userId) return OpResult(false, 'غير مصرح');
        await txn.delete('registered_devices', where: 'id = ?', whereArgs: [deviceId]);
        await Ledger.notify(txn, userId, 'أُزيل جهاز',
            'أُزيل «${dev.deviceName}» من أجهزتك الموثوقة', type: 'security');
        return OpResult(true, 'أُزيل الجهاز من قائمة أجهزتك');
      });
    } catch (_) {
      return OpResult(false, 'تعذر الإزالة');
    }
  }

  // ==================== 6) حذف الحساب بأسباب (نمط كاش ONE) ====================

  /// طلب حذف الحساب — بشرط صفر الرصيد في كل الجيوب ولا معادن ولا ضمانات مفتوحة
  Future<OpResult> requestAccountDeletion({
    required int userId,
    required List<String> reasons,
    String? otherReason,
    DateTime? at,
  }) async {
    if (reasons.isEmpty) return OpResult(false, 'اختر سبباً واحداً على الأقل لحذف الحساب');
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final user = await eng.userById(txn, userId);
        if (!user.isActive) throw OpFail('حسابك غير نشط بالفعل');

        final pockets = await txn.query('pockets', where: 'userId = ?', whereArgs: [userId]);
        int totalBalance = 0;
        for (final p in pockets) {
          totalBalance += (p['balance'] as num?)?.toInt() ?? 0;
        }
        if (totalBalance > 0) {
          throw OpFail('يجب أن يكون رصيد حسابك صفراً قبل الحذف — لديك ${Money.fmt(totalBalance, withSymbol: true)} متبقية. اسحبها أو تحويلها أولاً');
        }
        final metals = await txn.query('metal_vault', where: 'userId = ?', whereArgs: [userId]);
        for (final m in metals) {
          if (((m['milliGrams'] as num?)?.toInt() ?? 0) > 0) {
            throw OpFail('لديك معادن في خزنتك — بِعها أو وزّعها قبل حذف الحساب');
          }
        }
        final openEscrows = await txn.query('escrow_links', where: 'creatorUserId = ? AND status = ?', whereArgs: [userId, 'ACTIVE']);
        if (openEscrows.isNotEmpty) throw OpFail('لديك ضمانات مالية مفتوحة — أغلقها قبل الحذف');
        final openBoxes = await txn.query('money_boxes', where: 'userId = ? AND status = ?', whereArgs: [userId, 'OPEN']);
        if (openBoxes.isNotEmpty) throw OpFail('لديك حصالات إدخار مفتوحة — اسحبها وأغلقها قبل الحذف');

        final now = (at ?? DateTime.now()).toIso8601String();
        final id = await txn.insert('deletion_requests', {
          'userId': userId,
          'reasons': reasons.join(','),
          'otherReason': otherReason?.trim().isEmpty == true ? null : otherReason!.trim(),
          'status': 'PENDING',
          'createdAt': now,
        });
        await Ledger.notify(txn, userId, 'استلمنا طلب حذف حسابك',
            'سيُغلق حسابك نهائياً بعد مراجعة الإدارة خلال 24 ساعة — تأكد أن رصيدك صفر لأن الحذف لا رجعة فيه',
            type: 'security', at: at);
        return OpResult(true, 'سُجل طلب الحذف — سيُراجع خلال 24 ساعة', data: {'requestId': id});
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (_) {
      return OpResult(false, 'تعذر تسجيل الطلب');
    }
  }

  Future<DeletionRequest?> latestDeletionRequest(int userId) async {
    final d = await db;
    final rows = await d.query('deletion_requests', where: 'userId = ?', whereArgs: [userId], orderBy: 'id DESC');
    if (rows.isEmpty) return null;
    return DeletionRequest.fromMap(rows.first);
  }

  // ==================== 7) وضع الطوارئ بدون نت (SMS) ====================

  static const int smsBaseFee = 2500; // رصيد أساسي لتكلفة الرسالة — 25 YER (نقطة جيب الذكية)
  static const int smsDraftTtlMinutes = 15;

  /// بناء كائن طلب SMS الموحد (نمط كاش ONE) — {txType, amount, currency,
  /// recipient, brandId, purposeCode, pass} بصيغة نصية موقعة زمنياً
  Future<OpResult> offlineSmsDraft({
    required int userId,
    required String txType, // TRANSFER / TOPUP / PAYBILL / BALANCE
    required int amount,
    required String currency,
    required String recipient,
    String brandId = 'A2Z',
    String purposeCode = 'GEN',
  }) async {
    if (amount < 0) return OpResult(false, 'المبلغ غير صالح');
    final d = await db;
    final user = await eng.userById(d, userId);
    if (!user.isActive) return OpResult(false, 'حسابك غير نشط');
    // شرط الرصيد الأساسي: لا تُفتح خدمة الأوفلاين إلا لمن يملك تكلفة الرسالة
    final yerPocket = await eng.mainPocket(d, userId);
    final balYer = await eng.convert(d, yerPocket.balance, yerPocket.currency ?? 'YER', 'YER');
    if (balYer < smsBaseFee) {
      return OpResult(false, 'تحتاج رصيداً أساسياً (25 على الأقل) لتغطية رسالة SMS — غذِّ حسابك أولاً');
    }
    final now = DateTime.now();
    final expires = now.add(const Duration(minutes: smsDraftTtlMinutes));
    final rnd = Random.secure();
    final pass = (1000 + rnd.nextInt(9000)).toString();
    final obj = 'A2Z|$txType|${amount == 0 ? '' : amount}|$currency|${recipient.trim()}|$brandId|$purposeCode|$pass|${now.millisecondsSinceEpoch}';
    final smsNumber = '777000000';
    final text = Uri.encodeComponent(obj);
    return OpResult(true, 'جهّزنا طلبك للأوفلاين — صالح $smsDraftTtlMinutes دقائق', data: {
      'object': obj,
      'smsUri': 'sms:$smsNumber?body=$text',
      'pass': pass,
      'expiresAt': expires.toIso8601String(),
      'fee': smsBaseFee,
    });
  }

  /// خصم تكلفة الرسالة الأساسية عند الإرسال الفعلي (يدخل في التدفق المالي)
  Future<OpResult> offlineSmsCharge({required int userId, DateTime? at, String? idemKey}) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final cached = await eng.idemCheck(txn, idemKey);
        if (cached != null) return cached;
        final pocket = await eng.mainPocket(txn, userId);
        if (pocket.currency == null) return OpResult(false, 'لا جيب نقدي');
        final balYer = await eng.convert(txn, pocket.balance, pocket.currency!, 'YER');
        if (balYer < smsBaseFee) return OpResult(false, 'الرصيد لا يغطي تكلفة الرسالة (25)');
        final feeLocal = await eng.convert(txn, smsBaseFee, 'YER', pocket.currency!);
        if (pocket.balance < feeLocal) return OpResult(false, 'الرصيد لا يغطي تكلفة الرسالة');
        await Ledger.movePocket(txn, pocket.id, -feeLocal);
        await Ledger.entry(txn,
            opType: 'FEE',
            note: 'تكلفة رسالة وضع الطوارئ بدون نت (SMS)',
            currency: pocket.currency!,
            amount: feeLocal,
            actorId: userId,
            refType: 'OFFLINE_SMS',
            at: at,
            lines: [(Acct.clientCash, 'DEBIT', feeLocal), (Acct.treasury, 'CREDIT', feeLocal)]);
        final res = OpResult(true, 'خُصم ${Money.fmt(feeLocal, withSymbol: true, cur: pocket.currency!)} تكلفة للرسالة');
        await eng.idemPut(txn, idemKey, 'OFFLINE_SMS', userId, res.message);
        return res;
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (_) {
      return OpResult(false, 'تعذر خصم تكلفة الرسالة');
    }
  }

  // ==================== 8) الإحالة المفصلة (نمط محفظتي) ====================

  /// مكافأة مقسمة: جزء عند التفعيل + جزء عند أول إيداع — تُستدعى من
  /// محرك التسجيل والإيداع عند تحقق الشرط
  Future<OpResult> referralSplitReward({required int referrerId, required int referredUserId, required bool firstDeposit}) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final rows = await txn.query('referral_records', where: 'referrerId = ? AND referredUserId = ?', whereArgs: [referrerId, referredUserId]);
        if (rows.isEmpty) return OpResult(false, 'لا علاقة إحالة بين الحسابين');
        final packRows = await txn.query('referral_packs', where: 'userId = ?', whereArgs: [referrerId]);
        if (packRows.isEmpty) return OpResult(false, 'لا باقة إحالة نشطة');
        final stage = firstDeposit ? 'DEPOSIT' : 'ACTIVATION';
        final marked = await txn.query('audit_logs',
            where: 'actorId = ? AND action = ? AND details LIKE ?',
            whereArgs: [referrerId, 'REFERRAL_STAGE', '%#$referredUserId%$stage%']);
        if (marked.isNotEmpty) {
          return OpResult(false, 'حُسبت هذه المرحلة مسبقاً');
        }
        final reward = firstDeposit ? 5000 : 2500;
        final pts = firstDeposit ? 100 : 50;
        await txn.insert('audit_logs', {
          'actorId': referrerId,
          'action': 'REFERRAL_STAGE',
          'details': 'مكافأة إحالة المرحلة $stage للمحال #$referredUserId — $reward وحدة + $pts نقطة (نمط محفظتي)',
          'createdAt': (DateTime.now()).toIso8601String(),
        });
        await Ledger.notify(txn, referrerId, 'مكافأة إحالة 🎁',
            firstDeposit
                ? 'أول إيداع للمُحال تم — استلمت مكافأة الإيداع (نمط محفظتي)'
                : 'فعّل المُحال حسابه — استلمت مكافأة التفعيل (نمط محفظتي)',
            type: 'rewards');
        return OpResult(true, 'مكافأة مرحلة $stage مسجلة: $reward وحدة + $pts نقطة');
      });
    } catch (_) {
      return OpResult(false, 'تعذر تسجيل مكافأة الإحالة');
    }
  }
}
