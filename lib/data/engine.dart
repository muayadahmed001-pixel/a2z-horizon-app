// ============================================================
// A2Z HORIZON — المحرك المالي (الجزء 1)
// كل عملية: معاملة ذرية + Idempotency + قيد مزدوج متوازن + إشعارات
// القاعدة الصارمة: أي رفض عمل داخل المعاملة = throw OpFail → تراجع كامل
// المحرك مرآة لمحرك الويب (operations.ts + engine.ts)
// ============================================================
import 'dart:convert';
import 'package:crypto/crypto.dart' as crypto;
import 'package:sqflite/sqflite.dart';
import '../core/constants.dart';
import '../core/format.dart';
import 'ledger.dart';
import 'models.dart';
import 'engine_finance.dart';

String hashPassword(String p) => crypto.sha256.convert(utf8.encode('a2z:p15:$p')).toString();

class Engine {
  final Future<Database> Function() open;
  Engine(this.open);

  // v16.7: وصول محرك التمويل الموسع (سلفة/حصالات/بطاقة افتراضية) من داخل المحرك
  late final FinanceEngine fin = FinanceEngine(this);

  Future<Database> get db async => await open();

  // ==================== الإعدادات ====================
  Future<Map<String, String>> settings([DatabaseExecutor? exec]) async {
    final d = exec ?? await db;
    final rows = await d.query('settings');
    return {for (final r in rows) r['key'] as String: r['value'] as String};
  }

  Future<double> fxRate(DatabaseExecutor txn, String cur) async {
    if (cur == 'YER' || cur == 'YER-N') return 1.0;
    if (cur == 'YER-S') return 0.32;
    if (cur == 'SAR') return 141.33;
    if (cur == 'USD') return 530.50;
    if (cur == 'AED') return 144.40;
    if (cur == 'KWD') return 1720.0;
    if (cur == 'EGP') return 11.40;
    final rows = await txn.query('settings', where: 'key = ?', whereArgs: ['fx_$cur']);
    if (rows.isNotEmpty) {
      return double.tryParse((rows.first['value'] as String?) ?? '') ?? 1.0;
    }
    return 1.0;
  }

  Future<int> convert(DatabaseExecutor txn, int amountMinor, String from, String to) async {
    if (from == to) return amountMinor;
    final rf = await fxRate(txn, from);
    final rt = await fxRate(txn, to);
    return ((amountMinor / 100.0) * rf / rt * 100).round();
  }

  // ==================== الحماية: العقوبات والحدود ====================
  Future<bool> isSanctioned(DatabaseExecutor txn, String phone) async {
    final rows = await txn.query('sanctions', where: 'phone = ? AND active = 1', whereArgs: [phone.trim()]);
    return rows.isNotEmpty;
  }

  Future<int> todayOutYer(DatabaseExecutor txn, int userId) async {
    final d = DateTime.now();
    final dayPrefix = '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    final rows = await txn.rawQuery(
      "SELECT currency, amount FROM journal_entries WHERE actorId = ? AND opType IN ('TRANSFER','GIFT','FAMILY_FUND') AND substr(createdAt,1,10) = ?",
      [userId, dayPrefix],
    );
    int total = 0;
    for (final r in rows) {
      total += await convert(txn, (r['amount'] ?? 0) as int, r['currency'] as String, 'YER');
    }
    return total;
  }

  /// يرمي OpFail عند تجاوز الحد — يُستدعى قبل تحريك أي مال
  Future<void> checkDailyLimit(DatabaseExecutor txn, User user, int amountYer) async {
    final s = await settings(txn);
    final limitUsd = user.isVerified
        ? (double.tryParse(s[SettingsKeys.limitVerifiedUsd] ?? '') ?? 2000)
        : (double.tryParse(s[SettingsKeys.limitUnverifiedUsd] ?? '') ?? 500);
    final fxUsd = await fxRate(txn, 'USD');
    final limitYerMinor = (limitUsd * fxUsd * 100).round();
    final used = await todayOutYer(txn, user.id);
    if (used + amountYer > limitYerMinor) {
      final left = limitYerMinor - used;
      throw OpFail('تجاوزت الحد اليومي للتحويل (${user.isVerified ? "موثق: ${Money.fmtInt(limitYerMinor ~/ 100)} ر.ي" : "غير موثق"}): المتبقي ${Money.fmt(left < 0 ? 0 : left, withSymbol: true)}');
    }
  }

  // ==================== Idempotency ====================
  Future<OpResult?> idemCheck(DatabaseExecutor txn, String? key) async {
    if (key == null || key.isEmpty) return null;
    final rows = await txn.query('idempotency_keys', where: 'key = ?', whereArgs: [key]);
    if (rows.isEmpty) return null;
    return OpResult(true, (rows.first['resultNote'] as String?) ?? 'تمت العملية سابقاً (لا تكرار)');
  }

  Future<void> idemPut(DatabaseExecutor txn, String? key, String opType, int userId, String note) async {
    if (key == null || key.isEmpty) return;
    await txn.insert('idempotency_keys', {
      'key': key,
      'opType': opType,
      'userId': userId,
      'resultNote': note,
      'createdAt': Dates.nowIso(),
    });
  }

  // ==================== المصادقة ====================
  Future<OpResult> login(String phone, String password) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        if (await isSanctioned(txn, phone)) {
          return OpResult(false, 'هذا الرقم مدرج في قائمة العقوبات — راجع الإدارة');
        }
        final rows = await txn.query('users', where: 'phone = ?', whereArgs: [phone.trim()]);
        if (rows.isEmpty) return OpResult(false, 'لا يوجد حساب بهذا الرقم');
        final stored = (rows.first['password'] ?? '') as String;
        if (stored != hashPassword(password)) return OpResult(false, 'كلمة المرور غير صحيحة');
        final u = User.fromMap(rows.first);
        if (u.status == UserStatus.pending) return OpResult(false, 'حسابك جديد — بانتظار موافقة الإدارة');
        if (u.status == UserStatus.suspended) return OpResult(false, 'حسابك موقوف — راجع الإدارة');
        // v16.19 (تدقيق): حساب محلي لم يكتمل تحقق رقم هاتفه لا يفتح جلسة —
        // كما على الخادم: يُعاد إصدار الرمز وتُعرض شاشة إدخاله. كان الحساب
        // يدخل بكلمة المرور قبل الرمز، فكانت خطوة التحقق شكلية
        if (!u.phoneVerified) {
          final code = await _writeOtp(txn, phone.trim());
          return OpResult(false, 'لم يكتمل التحقق من رقم هاتفك — أدخل رمز التحقق',
              data: {'needsOtp': true, 'devCode': code, 'userId': u.id});
        }
        return OpResult(true, 'مرحباً ${u.name}', data: {'user': u.toMap()});
      });
    } catch (e) {
      return OpResult(false, 'تعذر تسجيل الدخول — أعد المحاولة');
    }
  }

  Future<OpResult> changePassword({
    required int userId,
    required String currentPassword,
    required String newPassword,
  }) async {
    final d = await db;
    try {
      if (newPassword.length < 6) return OpResult(false, 'كلمة المرور الجديدة يجب أن تكون 6 أحرف على الأقل');
      final rows = await d.query('users', where: 'id = ?', whereArgs: [userId]);
      if (rows.isEmpty) return OpResult(false, 'المستخدم غير موجود');
      final stored = (rows.first['password'] ?? '') as String;
      if (stored != hashPassword(currentPassword)) return OpResult(false, 'كلمة المرور الحالية غير صحيحة');

      await d.update('users', {
        'password': hashPassword(newPassword),
      }, where: 'id = ?', whereArgs: [userId]);

      return OpResult(true, 'تم تغيير كلمة المرور بنجاح ✓');
    } catch (_) {
      return OpResult(false, 'تعذر تغيير كلمة المرور');
    }
  }

  Future<OpResult> register({
    required String name,
    required String username,
    required String phone,
    required String password,
    required bool asMerchant,
    String storeName = '',
    String category = 'مطاعم',
    String country = 'YE',
  }) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        if (name.trim().length < 3) throw OpFail('الاسم قصير جداً');
        if (phone.trim().length < 7 || !RegExp(r'^[0-9]+$').hasMatch(phone.trim())) throw OpFail('رقم الهاتف غير صالح');
        if (password.length < 6) throw OpFail('كلمة المرور يجب أن تكون 6 أحرف على الأقل');
        if (username.trim().length < 3) throw OpFail('اسم المستخدم قصير جداً');
        if (await isSanctioned(txn, phone)) throw OpFail('هذا الرقم مدرج في قائمة العقوبات');
        final dupU = await txn.query('users', where: 'username = ?', whereArgs: [username.trim()]);
        if (dupU.isNotEmpty) throw OpFail('اسم المستخدم محجوز');
        final dupP = await txn.query('users', where: 'phone = ?', whereArgs: [phone.trim()]);
        if (dupP.isNotEmpty) throw OpFail('الرقم مسجل مسبقاً');

        final status = asMerchant ? UserStatus.pending : UserStatus.active;
        final uid = await txn.insert('users', {
          'username': username.trim(),
          'phone': phone.trim(),
          'password': hashPassword(password),
          'name': name.trim(),
          'role': asMerchant ? Roles.merchant : Roles.client,
          'status': status,
          'kyc': Kyc.unverified,
          'country': country,
          'avatar': asMerchant ? '🏪' : '👤',
          // v16.19: العميل الجديد يبدأ غير موثَّق الرقم حتى إدخال رمز التحقق؛
          // طلب التاجر ينتظر موافقة الإدارة أصلاً فلا يتغير
          'phoneVerified': asMerchant ? 1 : 0,
          'createdAt': Dates.nowIso(),
        });
        // v16.19 (تدقيق): الجيوب الثلاثة من قاعدة واحدة (Countries.walletCurrencies) —
        // كان الجيب الثالث دولاراً دائماً فيصبح للعميل الأمريكي جيبان بالدولار
        final wallets = Countries.walletCurrencies(country);
        await txn.insert('pockets', {'userId': uid, 'number': 1, 'currency': wallets[0], 'balance': 0});
        if (!asMerchant) {
          await txn.insert('pockets', {'userId': uid, 'number': 2, 'currency': wallets[1], 'balance': 0});
          await txn.insert('pockets', {'userId': uid, 'number': 3, 'currency': wallets[2], 'balance': 0});
        }
        int? storeId;
        if (asMerchant) {
          if (storeName.trim().length < 3) throw OpFail('اسم المتجر قصير جداً');
          storeId = await txn.insert('stores', {
            'ownerId': uid,
            'name': storeName.trim(),
            'category': category,
            'emoji': '🏪',
            'type': 'HQ',
            'status': 'PENDING',
            'isOpen': 1,
            'createdAt': Dates.nowIso(),
          });
          await txn.insert('merchant_roles', {'storeId': storeId, 'userId': uid, 'roleType': 'OWNER'});
        }
        await Ledger.notify(txn, uid, 'أهلاً بك في A2Z Horizon 🎉',
            asMerchant ? 'أُرسل طلب انضمام متجرك «$storeName» — بانتظار موافقة الإدارة' : 'حسابك جاهز — ابدأ بتغذية محفظتك من زر تغذية الحساب',
            type: 'system');
        return OpResult(
            true,
            asMerchant ? 'أُرسل الطلب — بانتظار موافقة الإدارة' : 'تم إنشاء حسابك — سجّل الدخول الآن',
            data: {'userId': uid, 'storeId': storeId});
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (e) {
      return OpResult(false, 'تعذر إنشاء الحساب — تحقق من البيانات');
    }
  }

  /// إصدار رمز تحقق محلي (وضع أوفلاين — بديل SMS) — يُخزن في settings لمدة 10 دقائق
  Future<String> issueOtp(String phone) async {
    final d = await db;
    return _writeOtp(d, phone);
  }

  /// كتابة رمز تحقق لرقم ما داخل معاملة (10 دقائق) — يُستعمل عند التسجيل
  /// وعند محاولة الدخول بحساب لم يكتمل تحقق رقمه
  Future<String> _writeOtp(DatabaseExecutor txn, String phone) async {
    final code = (100000 + (DateTime.now().microsecondsSinceEpoch % 900000)).toString();
    final expiry = DateTime.now().add(const Duration(minutes: 10)).toIso8601String();
    await txn.insert(
      'settings',
      {'key': 'otp_$phone', 'value': '$code|$expiry'},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    return code;
  }

  /// إلغاء تسجيل محلي لم يكتمل تحقق رقم هاتفه — يستدعيه زر «رجوع وتغيير
  /// الرقم» بعد تسجيل بلا خادم، فلا يبقى على الجهاز حساب معلَّق على رقم
  /// كتبه المستخدم خطأً. يحذف الحساب فقط إذا كان عميلاً غير موثَّق الرقم،
  /// بلا أي رصيد وبلا أي حركة (قيد أو طلب) — وإلا يرفض ولا يمس شيئاً.
  Future<OpResult> abandonUnverifiedRegistration(String phone) async {
    final d = await db;
    final key = phone.trim();
    try {
      return await d.transaction((txn) async {
        final rows = await txn.query('users', where: 'phone = ?', whereArgs: [key], limit: 1);
        if (rows.isEmpty) return OpResult(true, 'لا يوجد تسجيل معلَّق بهذا الرقم');
        final u = rows.first;
        final uid = u['id'] as int;
        final verified = ((u['phoneVerified'] ?? 1) as int) == 1;
        if (verified || u['role'] != Roles.client) {
          return OpResult(false, 'لا يمكن إلغاء حساب موثَّق الرقم أو ليس حساب عميل');
        }
        final pockets = await txn.query('pockets', where: 'userId = ?', whereArgs: [uid]);
        if (pockets.any((p) => ((p['balance'] ?? 0) as int) != 0)) {
          return OpResult(false, 'لا يمكن إلغاء الحساب: فيه رصيد');
        }
        final moves = Sqflite.firstIntValue(
                await txn.rawQuery('SELECT COUNT(*) FROM journal_entries WHERE actorId = ?', [uid])) ??
            0;
        if (moves > 0) return OpResult(false, 'لا يمكن إلغاء الحساب: عليه حركات مالية');
        final orders = Sqflite.firstIntValue(
                await txn.rawQuery('SELECT COUNT(*) FROM orders WHERE customerId = ?', [uid])) ??
            0;
        if (orders > 0) return OpResult(false, 'لا يمكن إلغاء الحساب: له طلبات');
        for (final p in pockets) {
          await txn.delete('pockets', where: 'id = ?', whereArgs: [p['id']]);
        }
        await txn.delete('notifications', where: 'userId = ?', whereArgs: [uid]);
        await txn.delete('settings', where: 'key = ?', whereArgs: ['otp_$key']);
        await txn.delete('users', where: 'id = ?', whereArgs: [uid]);
        return OpResult(true, 'أُلغي التسجيل المعلَّق للرقم $key');
      });
    } catch (e) {
      return OpResult(false, 'تعذر إلغاء التسجيل المعلَّق');
    }
  }

  /// تحقق محلي من رمز OTP (أوفلاين) — يعيد userId عند النجاح ويحذف الرمز (استخدام واحد)
  Future<OpResult> verifyOtpLocal(String phone, String otp) async {
    final d = await db;
    final row = await d.query('settings', where: 'key = ?', whereArgs: ['otp_$phone'], limit: 1);
    if (row.isEmpty) {
      return OpResult(false, 'لا يوجد رمز تحقق — سجّل الدخول بكلمة المرور أو أعد التسجيل');
    }
    final parts = (row.first['value'] as String).split('|');
    if (parts.first.trim() != otp.trim()) {
      return OpResult(false, 'رمز التحقق غير صحيح');
    }
    final expiry = DateTime.tryParse(parts.length > 1 ? parts[1] : '');
    if (expiry == null || expiry.isBefore(DateTime.now())) {
      await d.delete('settings', where: 'key = ?', whereArgs: ['otp_$phone']);
      return OpResult(false, 'انتهت صلاحية الرمز — أعد تسجيل الدخول');
    }
    final u = await d.query('users', where: 'phone = ?', whereArgs: [phone.trim()], limit: 1);
    if (u.isEmpty) return OpResult(false, 'الحساب غير موجود');
    final uid = u.first['id'] as int;
    // استعمال الرمز وتوثيق الرقم في معاملة واحدة — لا يُحذف الرمز دون إكمال التحقق
    await d.transaction((txn) async {
      await txn.delete('settings', where: 'key = ?', whereArgs: ['otp_$phone']);
      // v16.19: إدخال الرمز الصحيح يوثّق الرقم — بعدها فقط يفتح الحساب جلسة
      if (((u.first['phoneVerified'] ?? 1) as int) != 1) {
        await txn.update('users', {'phoneVerified': 1}, where: 'id = ?', whereArgs: [uid]);
      }
    });
    return OpResult(true, 'تم التحقق بنجاح', data: {'userId': uid});
  }

  // ==================== مساعدات ====================
  Future<User> userById(DatabaseExecutor txn, int id) async {
    final rows = await txn.query('users', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) throw OpFail('المستخدم غير موجود');
    return User.fromMap(rows.first);
  }

  Future<User> userByPhone(DatabaseExecutor txn, String phone) async {
    final rows = await txn.query('users', where: 'phone = ?', whereArgs: [phone.trim()]);
    if (rows.isEmpty) throw OpFail('لا يوجد مستخدم بهذا الرقم');
    return User.fromMap(rows.first);
  }

  Future<Pocket> pocketById(DatabaseExecutor txn, int id) async {
    final rows = await txn.query('pockets', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) throw OpFail('الجيب غير موجود');
    return Pocket.fromMap(rows.first);
  }

  Future<Pocket> mainPocket(DatabaseExecutor txn, int userId) async {
    final rows = await txn.query('pockets', where: 'userId = ? AND number = 1', whereArgs: [userId]);
    if (rows.isEmpty) throw OpFail('لا يوجد جيب رئيسي');
    return Pocket.fromMap(rows.first);
  }

  Future<Pocket?> pocketByCurrency(DatabaseExecutor txn, int userId, String cur) async {
    final rows = await txn.query('pockets', where: 'userId = ? AND currency = ?', whereArgs: [userId, cur]);
    return rows.isEmpty ? null : Pocket.fromMap(rows.first);
  }

  Future<Pocket> ensurePocket(DatabaseExecutor txn, int userId, String cur) async {
    final ex = await pocketByCurrency(txn, userId, cur);
    if (ex != null) return ex;
    final nid = await txn.insert('pockets', {'userId': userId, 'number': 2, 'currency': cur, 'balance': 0});
    return Pocket(id: nid, userId: userId, number: 2, currency: cur, balance: 0);
  }

  // ==================== إيداع ====================
  Future<OpResult> deposit({
    required int userId,
    required int pocketId,
    required int amount,
    String? idemKey,
    String method = 'محاكاة بوابة دفع',
    DateTime? at,
  }) async {
    if (amount <= 0) return OpResult(false, 'المبلغ غير صالح');
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final cached = await idemCheck(txn, idemKey);
        if (cached != null) return cached;
        final user = await userById(txn, userId);
        if (!user.isActive) throw OpFail('الحساب غير نشط');
        if (user.isFamilyRestricted) {
          throw OpFail('الحساب العائلي التابع لا يسمح بالشحن الخارجي — التغذية تتم حصرياً عبر رب الأسرة');
        }
        final pocket = await pocketById(txn, pocketId);
        if (pocket.currency == null) throw OpFail('لا يمكن الإيداع النقدي في جيب المعادن');
        await Ledger.movePocket(txn, pocketId, amount);
        await txn.insert('deposit_intents', {
          'userId': userId,
          'pocketId': pocketId,
          'amount': amount,
          'method': method,
          'status': 'CONFIRMED',
          'createdAt': (at ?? DateTime.now()).toIso8601String(),
          'confirmedAt': (at ?? DateTime.now()).toIso8601String(),
        });
        await Ledger.entry(txn,
            opType: Ops.deposit,
            note: 'إيداع $method — ${user.name}',
            currency: pocket.currency!,
            amount: amount,
            actorId: userId,
            refType: 'DEPOSIT',
            at: at,
            lines: [(Acct.trustBanks, 'DEBIT', amount), (Acct.clientCash, 'CREDIT', amount)]);
        await Ledger.notify(txn, userId, 'إيداع ناجح ✅',
            'أُضيف ${Money.fmt(amount, withSymbol: true, cur: pocket.currency!)} إلى جيبك ${pocket.label}',
            type: 'wallet', at: at);
        // v16.7 (نمط كاش ONE): سداد السلف القائمة آلياً من أول إيداع
        await fin.autoRepayAdvancesFromDeposit(txn, userId, pocketId);
        final res = OpResult(true, 'تم الإيداع: ${Money.fmt(amount, withSymbol: true, cur: pocket.currency!)}');
        await idemPut(txn, idemKey, Ops.deposit, userId, res.message);
        return res;
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (e) {
      return OpResult(false, 'تعذر تنفيذ الإيداع — أعد المحاولة');
    }
  }

  // ==================== سحب ====================
  Future<OpResult> withdraw({
    required int userId,
    required int pocketId,
    required int amount,
    String? idemKey,
    DateTime? at,
  }) async {
    if (amount <= 0) return OpResult(false, 'المبلغ غير صالح');
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final cached = await idemCheck(txn, idemKey);
        if (cached != null) return cached;
        final user = await userById(txn, userId);
        if (!user.isActive) throw OpFail('الحساب غير نشط');
        if (user.isFamilyRestricted) {
          throw OpFail('الحساب العائلي التابع لا يسمح بالسحب النقدي الخارجي أو الاسترداد');
        }
        final pocket = await pocketById(txn, pocketId);
        if (pocket.currency == null) throw OpFail('سحب المعادن غير متاح هنا');
        if (pocket.balance < amount) throw OpFail('الرصيد غير كافٍ — المتاح ${Money.fmt(pocket.balance, withSymbol: true, cur: pocket.currency!)}');
        await Ledger.movePocket(txn, pocketId, -amount);
        await Ledger.entry(txn,
            opType: Ops.withdraw,
            note: 'سحب نقدي — ${user.name}',
            currency: pocket.currency!,
            amount: amount,
            actorId: userId,
            refType: 'WITHDRAW',
            at: at,
            lines: [(Acct.clientCash, 'DEBIT', amount), (Acct.trustBanks, 'CREDIT', amount)]);
        await Ledger.notify(txn, userId, 'سحب ناجح ✅',
            'خُصم ${Money.fmt(amount, withSymbol: true, cur: pocket.currency!)} من جيبك — استلم من أقرب نقطة',
            type: 'wallet', at: at);
        final res = OpResult(true, 'تم السحب: ${Money.fmt(amount, withSymbol: true, cur: pocket.currency!)}');
        await idemPut(txn, idemKey, Ops.withdraw, userId, res.message);
        return res;
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (e) {
      return OpResult(false, 'تعذر تنفيذ السحب — أعد المحاولة');
    }
  }

  // ==================== تحويل / إهداء ====================
  Future<OpResult> sendMoney({
    required int fromUserId,
    required int fromPocketId,
    required String toPhone,
    required int amount,
    required bool asGift,
    String? note,
    String? idemKey,
    DateTime? at,
  }) async {
    if (amount <= 0) return OpResult(false, 'المبلغ غير صالح');
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final cached = await idemCheck(txn, idemKey);
        if (cached != null) return cached;
        final fromUser = await userById(txn, fromUserId);
        if (!fromUser.isActive) throw OpFail('حسابك غير نشط');
        if (await isSanctioned(txn, toPhone)) throw OpFail('رقم المستلم مدرج في قائمة العقوبات');
        final toUser = await userByPhone(txn, toPhone);
        if (!toUser.isActive) throw OpFail('حساب المستلم غير نشط');
        if (toUser.id == fromUserId) throw OpFail('لا يمكنك التحويل لنفسك');
        if (toUser.role != Roles.client) throw OpFail('التحويل متاح بين المحافظ الفردية فقط');

        final fromPocket = await pocketById(txn, fromPocketId);
        if (fromPocket.currency == null) throw OpFail('اختر جيباً نقدياً');
        if (fromPocket.balance < amount) throw OpFail('الرصيد غير كافٍ — المتاح ${Money.fmt(fromPocket.balance, withSymbol: true, cur: fromPocket.currency!)}');

        // فحص الحد اليومي قبل تحريك أي مال
        final amountYer = await convert(txn, amount, fromPocket.currency!, 'YER');
        await checkDailyLimit(txn, fromUser, amountYer);

        final toPocket = await ensurePocket(txn, toUser.id, fromPocket.currency!);
        final opType = asGift ? Ops.gift : Ops.transfer;
        final label = asGift ? 'إهداء' : 'تحويل';
        // v16.7 (نمط جوالي وجيب): إخفاء اسم المرسل عن المستلم عند تفعيل الخصوصية
        final senderShown = fromUser.hideName ? 'مستخدم مجهول' : fromUser.name;
        await Ledger.movePocket(txn, fromPocket.id, -amount);
        await Ledger.movePocket(txn, toPocket.id, amount);
        await Ledger.entry(txn,
            opType: opType,
            note: note?.trim().isEmpty == false ? '$label من ${fromUser.name} إلى ${toUser.name} — ${note!.trim()}' : '$label من ${fromUser.name} إلى ${toUser.name}',
            currency: toPocket.currency!,
            amount: amount,
            actorId: fromUserId,
            refType: 'TRANSFER',
            refId: toUser.id,
            at: at,
            lines: [(Acct.clientCash, 'DEBIT', amount), (Acct.clientCash, 'CREDIT', amount)]);
        await Ledger.notify(txn, toUser.id, asGift ? 'هدية وصلت 🎁' : 'تحويل وارد 💸',
            'استلمت ${Money.fmt(amount, withSymbol: true, cur: toPocket.currency!)} من $senderShown${note?.trim().isEmpty == false ? ' — ${note!.trim()}' : ''}',
            type: 'wallet', at: at);
        final res = OpResult(true, 'تم $label ${Money.fmt(amount, withSymbol: true, cur: fromPocket.currency!)} إلى ${toUser.name}');
        await idemPut(txn, idemKey, opType, fromUserId, res.message);
        return res;
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (e) {
      return OpResult(false, 'تعذر تنفيذ العملية — أعد المحاولة');
    }
  }

  // ==================== تبديل عملة بين الجيوب ====================
  Future<OpResult> exchange({
    required int userId,
    required int fromPocketId,
    int? toPocketId,
    String? targetCurrency,
    required int amount,
    String? idemKey,
    DateTime? at,
  }) async {
    if (amount <= 0) return OpResult(false, 'المبلغ غير صالح');
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final cached = await idemCheck(txn, idemKey);
        if (cached != null) return cached;
        await userById(txn, userId);
        final from = await pocketById(txn, fromPocketId);
        final Pocket to;
        if (toPocketId != null) {
          to = await pocketById(txn, toPocketId);
        } else if (targetCurrency != null && targetCurrency.isNotEmpty) {
          to = await ensurePocket(txn, userId, targetCurrency);
        } else {
          throw OpFail('يرجى تحديد جيب الوجهة أو عملة التحويل');
        }
        if (from.currency == null || to.currency == null) throw OpFail('التبديل بين الجيوب النقدية فقط');
        if (from.id == to.id) throw OpFail('اختر جيبين مختلفين');
        if (from.currency == to.currency) throw OpFail('نفس العملة — لا معنى للتبديل');
        if (from.balance < amount) throw OpFail('الرصيد غير كافٍ في جيب ${from.label}');
        final got = await convert(txn, amount, from.currency!, to.currency!);
        if (got <= 0) throw OpFail('المبلغ صغير جداً لهذا التبديل');
        final rate = got / amount;
        await Ledger.movePocket(txn, from.id, -amount);
        await Ledger.movePocket(txn, to.id, got);
        await Ledger.entry(txn,
            opType: Ops.exchange,
            note: 'تبديل ${from.currency}→${to.currency} — مضاعف ${rate.toStringAsFixed(4)}',
            currency: from.currency!,
            amount: amount,
            actorId: userId,
            refType: 'EXCHANGE',
            refId: to.id,
            at: at,
            lines: [(Acct.clientCash, 'DEBIT', amount), (Acct.clearing, 'CREDIT', amount)]);
        await Ledger.entry(txn,
            opType: Ops.exchange,
            note: 'تبديل ${from.currency}→${to.currency} — مضاعف ${rate.toStringAsFixed(4)}',
            currency: to.currency!,
            amount: got,
            actorId: userId,
            refType: 'EXCHANGE',
            refId: from.id,
            at: at,
            lines: [(Acct.clearing, 'DEBIT', got), (Acct.clientCash, 'CREDIT', got)]);
        await Ledger.notify(txn, userId, 'تبديل عملة ✅',
            'بدّلت ${Money.fmt(amount, withSymbol: true, cur: from.currency!)} وحصلت على ${Money.fmt(got, withSymbol: true, cur: to.currency!)}',
            type: 'wallet', at: at);
        final res = OpResult(true, 'تم التبديل: حصلت على ${Money.fmt(got, withSymbol: true, cur: to.currency!)}');
        await idemPut(txn, idemKey, Ops.exchange, userId, res.message);
        return res;
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (e) {
      return OpResult(false, 'تعذر تنفيذ التبديل — أعد المحاولة');
    }
  }

  // ==================== الذهب والفضة ====================
  Future<int> metalPrice(DatabaseExecutor txn, String metal) async {
    final key = metal == MetalType.gold ? SettingsKeys.goldPrice : SettingsKeys.silverPrice;
    final rows = await txn.query('settings', where: 'key = ?', whereArgs: [key]);
    return int.tryParse((rows.first['value'] as String?) ?? '') ?? (metal == MetalType.gold ? 6200000 : 78000);
  }

  Future<OpResult> metalBuy({
    required int userId,
    required String metal,
    required int milliGrams,
    int? pocketId,
    int karatPurityMilli = 1000,
    String? idemKey,
    DateTime? at,
  }) async {
    if (milliGrams <= 0) return OpResult(false, 'الوزن غير صالح');
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final cached = await idemCheck(txn, idemKey);
        if (cached != null) return cached;
        final user = await userById(txn, userId);
        final pocket = pocketId != null
            ? (await txn.query('pockets', where: 'id = ? AND userId = ?', whereArgs: [pocketId, userId])).map(Pocket.fromMap).first
            : await mainPocket(txn, userId);
        final pricePerGram = await metalPrice(txn, metal);
        final pureMilliGrams = (milliGrams * karatPurityMilli / 1000).round();
        final costYer = (pricePerGram * pureMilliGrams / 1000).round();
        final costInCur = await convert(txn, costYer, 'YER', pocket.currency ?? 'YER');

        if (pocket.balance < costInCur) {
          throw OpFail('الرصيد غير كافٍ — المطلوب ${Money.fmt(costInCur, withSymbol: true, cur: pocket.currency ?? 'YER')}');
        }
        await Ledger.movePocket(txn, pocket.id, -costInCur);
        await Ledger.moveMetal(txn, userId, metal, pureMilliGrams);
        await txn.rawInsert(
            'INSERT INTO metal_locks (userId, metal, lastBuyAt) VALUES (?, ?, ?) ON CONFLICT(userId, metal) DO UPDATE SET lastBuyAt = excluded.lastBuyAt',
            [userId, metal, (at ?? DateTime.now()).toIso8601String()]);
        final entryId = await Ledger.entry(txn,
            opType: Ops.metalBuy,
            note: 'شراء ${Grams.fmt(milliGrams)} غرام ${MetalType.labels[metal]} — ${user.name}',
            currency: pocket.currency ?? 'YER',
            amount: costInCur,
            actorId: userId,
            refType: 'METAL',
            at: at,
            lines: [(Acct.clientCash, 'DEBIT', costInCur), (Acct.clientMetals, 'CREDIT', costInCur)]);
        final entryRows = await txn.query('journal_entries', columns: ['code'], where: 'id = ?', whereArgs: [entryId]);
        final entryCode = (entryRows.firstOrNull?['code'] as String?) ?? 'JE-$entryId';
        await Ledger.notify(txn, userId, 'شراء ${MetalType.labels[metal]} ✅',
            'أُضيف ${Grams.fmt(milliGrams)} غرام إلى الجيب الرابع — ${Money.fmt(costInCur, withSymbol: true, cur: pocket.currency ?? 'YER')}',
            type: 'wallet', at: at);
        final res = OpResult(
          true,
          'اشتريت ${Grams.fmt(milliGrams)} غرام ${MetalType.labels[metal]} بـ ${Money.fmt(costInCur, withSymbol: true, cur: pocket.currency ?? 'YER')}',
          data: {
            'entryCode': entryCode,
            'amount': costInCur,
            'currency': pocket.currency ?? 'YER',
            'grams': Grams.fmt(milliGrams),
            'pureGrams': Grams.fmt(pureMilliGrams),
          },
        );
        await idemPut(txn, idemKey, Ops.metalBuy, userId, res.message);
        return res;
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (e) {
      return OpResult(false, 'تعذر تنفيذ الشراء — أعد المحاولة');
    }
  }

  Future<OpResult> metalSell({
    required int userId,
    required String metal,
    required int milliGrams,
    int? pocketId,
    int karatPurityMilli = 1000,
    String? idemKey,
    DateTime? at,
  }) async {
    if (milliGrams <= 0) return OpResult(false, 'الوزن غير صالح');
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final cached = await idemCheck(txn, idemKey);
        if (cached != null) return cached;
        final user = await userById(txn, userId);
        final pocket = pocketId != null
            ? (await txn.query('pockets', where: 'id = ? AND userId = ?', whereArgs: [pocketId, userId])).map(Pocket.fromMap).first
            : await mainPocket(txn, userId);
        final pricePerGram = await metalPrice(txn, metal);
        final pureMilliGrams = (milliGrams * karatPurityMilli / 1000).round();

        final lockRows = await txn.query('metal_locks', where: 'userId = ? AND metal = ?', whereArgs: [userId, metal]);
        if (lockRows.isNotEmpty) {
          final lastBuy = DateTime.tryParse((lockRows.first['lastBuyAt'] ?? '') as String);
          if (lastBuy != null) {
            // v16.18: مدة القفل من إعدادات القاعدة (metal_lock_hours) — تعديل الإدارة يسري
            // فوراً دون إصدار جديد، والثابت 4 ساعات يبقى احتياطاً عند غياب الإعداد
            final sCfg = await settings(txn);
            final lockHours = int.tryParse(sCfg['metal_lock_hours'] ?? '') ?? metalSellLockHours;
            final hrs = DateTime.now().difference(lastBuy).inHours;
            if (hrs < lockHours) {
              throw OpFail('ممنوع البيع قبل $lockHours ساعات من آخر شراء (حماية من المضاربة) — باقي ${lockHours - hrs} ساعة');
            }
          }
        }
        final grossYer = (pricePerGram * pureMilliGrams / 1000).round();
        final proceedsYer = (grossYer * 0.995).round();
        final grossInCur = await convert(txn, grossYer, 'YER', pocket.currency ?? 'YER');
        final proceedsInCur = await convert(txn, proceedsYer, 'YER', pocket.currency ?? 'YER');
        final spreadInCur = grossInCur - proceedsInCur;

        await Ledger.moveMetal(txn, userId, metal, -pureMilliGrams);
        await Ledger.movePocket(txn, pocket.id, proceedsInCur);
        final entryId = await Ledger.entry(txn,
            opType: Ops.metalSell,
            note: 'بيع ${Grams.fmt(milliGrams)} غرام ${MetalType.labels[metal]} — ${user.name}',
            currency: pocket.currency ?? 'YER',
            amount: grossInCur,
            actorId: userId,
            refType: 'METAL',
            at: at,
            lines: [(Acct.clientMetals, 'DEBIT', grossInCur), (Acct.clientCash, 'CREDIT', proceedsInCur), if (spreadInCur > 0) (Acct.treasury, 'CREDIT', spreadInCur)]);
        final entryRows = await txn.query('journal_entries', columns: ['code'], where: 'id = ?', whereArgs: [entryId]);
        final entryCode = (entryRows.firstOrNull?['code'] as String?) ?? 'JE-$entryId';
        await Ledger.notify(txn, userId, 'بيع ${MetalType.labels[metal]} ✅',
            'بعت ${Grams.fmt(milliGrams)} غرام وحصلت على ${Money.fmt(proceedsInCur, withSymbol: true, cur: pocket.currency ?? 'YER')}',
            type: 'wallet', at: at);
        final res = OpResult(
          true,
          'بعت ${Grams.fmt(milliGrams)} غرام وحصلت على ${Money.fmt(proceedsInCur, withSymbol: true, cur: pocket.currency ?? 'YER')}',
          data: {
            'entryCode': entryCode,
            'amount': proceedsInCur,
            'currency': pocket.currency ?? 'YER',
            'grams': Grams.fmt(milliGrams),
            'pureGrams': Grams.fmt(pureMilliGrams),
          },
        );
        await idemPut(txn, idemKey, Ops.metalSell, userId, res.message);
        return res;
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (e) {
      return OpResult(false, 'تعذر تنفيذ البيع — أعد المحاولة');
    }
  }

  // ==================== العائلة ====================
  Future<OpResult> familyFund({
    required int headUserId,
    required int memberUserId,
    required int amount,
    int? fromPocketId,
    bool preview = false,
    String? note,
    String? idemKey,
    DateTime? at,
  }) async {
    if (amount <= 0) return OpResult(false, 'المبلغ غير صالح');
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final cached = await idemCheck(txn, idemKey);
        if (cached != null) return cached;
        final head = await userById(txn, headUserId);
        final member = await userById(txn, memberUserId);
        final gRows = await txn.query('family_groups', where: 'headUserId = ?', whereArgs: [headUserId]);
        if (gRows.isEmpty) throw OpFail('أنت لا تدير مجموعة عائلية');
        final groupId = gRows.first['id'] as int;
        final mRows = await txn.query('family_members', where: 'groupId = ? AND userId = ?', whereArgs: [groupId, memberUserId]);
        if (mRows.isEmpty) throw OpFail('هذا المستخدم ليس من أفراد عائلتك');

        final headPocket = fromPocketId != null
            ? (await txn.query('pockets', where: 'id = ? AND userId = ?', whereArgs: [fromPocketId, headUserId])).map(Pocket.fromMap).first
            : await mainPocket(txn, headUserId);

        if (headPocket.balance < amount) throw OpFail('رصيدك غير كافٍ — المتاح ${Money.fmt(headPocket.balance, withSymbol: true, cur: headPocket.currency!)}');
        final cur = headPocket.currency!;

        final isCrossBorder = head.country != member.country;

        if (preview) {
          final lines = isCrossBorder
              ? [
                  {'account': '2101 أمانات عملاء (جيب $cur)', 'side': 'DEBIT', 'amount': Money.fmt(amount, withSymbol: true, cur: cur)},
                  {'account': '1103 مقاصة دولية وتسويات عبر الحدود', 'side': 'CREDIT', 'amount': Money.fmt(amount, withSymbol: true, cur: cur)},
                  {'account': '1103 مقاصة دولية وتسويات عبر الحدود', 'side': 'DEBIT', 'amount': Money.fmt(amount, withSymbol: true, cur: cur)},
                  {'account': '2101 أمانات عملاء (جيب العضو)', 'side': 'CREDIT', 'amount': Money.fmt(amount, withSymbol: true, cur: cur)},
                ]
              : [
                  {'account': '2101 أمانات عملاء (جيب $cur)', 'side': 'DEBIT', 'amount': Money.fmt(amount, withSymbol: true, cur: cur)},
                  {'account': '2101 أمانات عملاء (جيب العضو)', 'side': 'CREDIT', 'amount': Money.fmt(amount, withSymbol: true, cur: cur)},
                ];
          return OpResult(true, 'معاينة القيد المحاسبي', data: {'preview': lines, 'isCrossBorder': isCrossBorder});
        }

        final amountYer = await convert(txn, amount, cur, 'YER');
        await checkDailyLimit(txn, head, amountYer);
        final memberPocket = await ensurePocket(txn, memberUserId, cur);
        await Ledger.movePocket(txn, headPocket.id, -amount);
        await Ledger.movePocket(txn, memberPocket.id, amount);
        final entryId = await Ledger.entry(txn,
            opType: Ops.familyFund,
            note: note ?? 'تغذية عائلية من ${head.name} إلى ${member.name}',
            currency: cur,
            amount: amount,
            actorId: headUserId,
            refType: 'FAMILY',
            refId: memberUserId,
            at: at,
            lines: [(Acct.clientCash, 'DEBIT', amount), (Acct.clientCash, 'CREDIT', amount)]);
        final entryCode = 'JE-$entryId';
        await Ledger.notify(txn, memberUserId, 'تغذية من العائلة 👨‍👩‍👧',
            'أُضيف ${Money.fmt(amount, withSymbol: true, cur: cur)} من ${head.name}',
            type: 'wallet', at: at);
        final res = OpResult(true, 'تم تغذية ${member.name} بـ ${Money.fmt(amount, withSymbol: true, cur: cur)}', data: {'entryNumber': entryCode});
        await idemPut(txn, idemKey, Ops.familyFund, headUserId, res.message);
        return res;
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (e) {
      return OpResult(false, 'تعذر تنفيذ التغذية — أعد المحاولة');
    }
  }

  Future<OpResult> familyWithdraw({
    required int headUserId,
    required int memberUserId,
    required int amount,
    String? idemKey,
    DateTime? at,
  }) async {
    if (amount <= 0) return OpResult(false, 'المبلغ غير صالح');
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final cached = await idemCheck(txn, idemKey);
        if (cached != null) return cached;
        final head = await userById(txn, headUserId);
        final member = await userById(txn, memberUserId);
        final gRows = await txn.query('family_groups', where: 'headUserId = ?', whereArgs: [headUserId]);
        if (gRows.isEmpty) throw OpFail('أنت لا تدير مجموعة عائلية');
        final groupId = gRows.first['id'] as int;
        final mRows = await txn.query('family_members', where: 'groupId = ? AND userId = ?', whereArgs: [groupId, memberUserId]);
        if (mRows.isEmpty) throw OpFail('هذا المستخدم ليس من أفراد عائلتك');
        if (member.isVerified && !member.isFamilyRestricted) throw OpFail('لا يمكن السحب من محفظة فرد موثق — التوثيق يحمي أمواله');
        if (member.country != head.country) throw OpFail('السحب متاح داخل نفس الدولة فقط');
        final memberPocket = await mainPocket(txn, memberUserId);
        if (memberPocket.balance < amount) throw OpFail('رصيد الفرد غير كافٍ');
        final headPocket = await ensurePocket(txn, headUserId, memberPocket.currency!);
        await Ledger.movePocket(txn, memberPocket.id, -amount);
        await Ledger.movePocket(txn, headPocket.id, amount);
        final entryId = await Ledger.entry(txn,
            opType: Ops.familyWithdraw,
            note: 'سحب رب الأسرة من ${member.name} — ${head.name}',
            currency: memberPocket.currency!,
            amount: amount,
            actorId: headUserId,
            refType: 'FAMILY',
            refId: memberUserId,
            at: at,
            lines: [(Acct.clientCash, 'DEBIT', amount), (Acct.clientCash, 'CREDIT', amount)]);
        final entryCode = 'JE-$entryId';
        await Ledger.notify(txn, memberUserId, 'سحب إداري من رب الأسرة',
            'سحب ${head.name} ${Money.fmt(amount, withSymbol: true, cur: memberPocket.currency!)} من محفظتك',
            type: 'wallet', at: at);
        final res = OpResult(true, 'تم سحب ${Money.fmt(amount, withSymbol: true, cur: memberPocket.currency!)} من محفظة ${member.name}', data: {'entryNumber': entryCode});
        await idemPut(txn, idemKey, Ops.familyWithdraw, headUserId, res.message);
        return res;
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (e) {
      return OpResult(false, 'تعذر تنفيذ السحب — أعد المحاولة');
    }
  }

  // ==================== الفواتير (نمط جيب المتعدد للعملات) ====================
  Future<OpResult> payBill({
    required int userId,
    required int providerId,
    required String accountNo,
    required int amount,
    int? pocketId,
    bool preview = false,
    String? idemKey,
    DateTime? at,
  }) async {
    if (amount <= 0) return OpResult(false, 'المبلغ غير صالح');
    if (accountNo.trim().length < 3) return OpResult(false, 'رقم الحساب قصير جداً');
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final cached = await idemCheck(txn, idemKey);
        if (cached != null) return cached;
        final user = await userById(txn, userId);
        final prov = await txn.query('bill_providers', where: 'id = ?', whereArgs: [providerId]);
        if (prov.isEmpty) throw OpFail('المزود غير موجود');
        final providerName = prov.first['name'] as String;
        final billCur = (prov.first['currency'] as String?) ?? 'YER';

        final pocket = pocketId != null
            ? (await txn.query('pockets', where: 'id = ? AND userId = ?', whereArgs: [pocketId, userId])).map(Pocket.fromMap).first
            : await mainPocket(txn, userId);

        final pocketCur = pocket.currency ?? 'YER';

        final int debitAmount;
        if (pocketCur == billCur) {
          debitAmount = amount;
        } else {
          debitAmount = await convert(txn, amount, billCur, pocketCur);
        }

        if (pocket.balance < debitAmount) {
          throw OpFail('الرصيد غير كافٍ في جيب $pocketCur — المطلوب ${Money.fmt(debitAmount, withSymbol: true, cur: pocketCur)} والمتاح ${Money.fmt(pocket.balance, withSymbol: true, cur: pocketCur)}');
        }

        if (preview) {
          final lines = pocketCur == billCur
              ? [
                  {'account': '2101 أمانات عملاء (جيب $pocketCur)', 'side': 'DEBIT', 'amount': Money.fmt(debitAmount, withSymbol: true, cur: pocketCur)},
                  {'account': '2103 أمانات مزودي الفواتير ($providerName)', 'side': 'CREDIT', 'amount': Money.fmt(amount, withSymbol: true, cur: billCur)},
                ]
              : [
                  {'account': '2101 أمانات عملاء (جيب $pocketCur)', 'side': 'DEBIT', 'amount': Money.fmt(debitAmount, withSymbol: true, cur: pocketCur)},
                  {'account': '1102 حسابات البنوك وجسر الصرف', 'side': 'CREDIT', 'amount': Money.fmt(debitAmount, withSymbol: true, cur: pocketCur)},
                  {'account': '1102 حسابات البنوك وجسر الصرف', 'side': 'DEBIT', 'amount': Money.fmt(amount, withSymbol: true, cur: billCur)},
                  {'account': '2103 أمانات مزودي الفواتير ($providerName)', 'side': 'CREDIT', 'amount': Money.fmt(amount, withSymbol: true, cur: billCur)},
                ];
          return OpResult(true, 'معاينة القيد المحاسبي', data: {
            'preview': lines,
            'debitAmount': debitAmount,
            'pocketCurrency': pocketCur,
            'billCurrency': billCur,
          });
        }

        await Ledger.movePocket(txn, pocket.id, -debitAmount);
        await txn.insert('bills', {
          'userId': userId,
          'providerId': providerId,
          'accountNo': accountNo.trim(),
          'amount': amount,
          'createdAt': (at ?? DateTime.now()).toIso8601String(),
        });
        final entryId = await Ledger.entry(txn,
            opType: Ops.billPayment,
            note: 'فاتورة $providerName — حساب $accountNo — ${user.name}',
            currency: pocketCur,
            amount: debitAmount,
            actorId: userId,
            refType: 'BILL',
            refId: providerId,
            at: at,
            lines: [(Acct.clientCash, 'DEBIT', debitAmount), (Acct.providerEscrow, 'CREDIT', debitAmount)]);
        final entryCode = 'JE-$entryId';
        await Ledger.notify(txn, userId, 'سُددت الفاتورة ✅', 'دفعت ${Money.fmt(debitAmount, withSymbol: true, cur: pocketCur)} لـ $providerName (حساب $accountNo)', type: 'wallet', at: at);
        final res = OpResult(true, 'سُددت فاتورة $providerName: ${Money.fmt(amount, withSymbol: true, cur: billCur)}', data: {'entryNumber': entryCode});
        await idemPut(txn, idemKey, Ops.billPayment, userId, res.message);
        return res;
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (e) {
      return OpResult(false, 'تعذر سداد الفاتورة — أعد المحاولة');
    }
  }

  // ==================== نقاط المكافآت ====================
  Future<void> earnPoints(DatabaseExecutor txn, int userId, int points, String kind, String note, {DateTime? at}) async {
    if (points <= 0) return;
    await txn.rawInsert('INSERT INTO rewards (userId, points) VALUES (?, ?) ON CONFLICT(userId) DO UPDATE SET points = points + excluded.points', [userId, points]);
    await txn.insert('reward_logs', {'userId': userId, 'kind': kind, 'points': points, 'note': note, 'createdAt': (at ?? DateTime.now()).toIso8601String()});
  }

  Future<OpResult> redeemPoints({required int userId, required int points, String? idemKey, DateTime? at}) async {
    if (points < 100) return OpResult(false, 'أدنى حد للاستبدال 100 نقطة');
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final cached = await idemCheck(txn, idemKey);
        if (cached != null) return cached;
        final user = await userById(txn, userId);
        final rows = await txn.query('rewards', where: 'userId = ?', whereArgs: [userId]);
        final cur = rows.isEmpty ? 0 : (rows.first['points'] as int?) ?? 0;
        if (cur < points) throw OpFail('نقاطك ${Money.fmtInt(cur)} — غير كافية');
        await txn.rawUpdate('UPDATE rewards SET points = points - ? WHERE userId = ?', [points, userId]);
        final pocket = await mainPocket(txn, userId);
        await Ledger.movePocket(txn, pocket.id, points);
        await txn.insert('reward_logs', {'userId': userId, 'kind': 'REDEEM', 'points': -points, 'note': 'استبدال نقاط برصيد نقدي', 'createdAt': (at ?? DateTime.now()).toIso8601String()});
        await Ledger.entry(txn,
            opType: Ops.redeemReward,
            note: 'استبدال ${Money.fmtInt(points)} نقطة — ${user.name}',
            currency: 'YER',
            amount: points,
            actorId: userId,
            refType: 'REWARD',
            at: at,
            lines: [(Acct.treasury, 'DEBIT', points), (Acct.clientCash, 'CREDIT', points)]);
        await Ledger.notify(txn, userId, 'استبدال نقاط 🎁', 'حُولت ${Money.fmtInt(points)} نقطة إلى ${Money.fmt(points, withSymbol: true)} في محفظتك', type: 'wallet', at: at);
        final res = OpResult(true, 'حُولت ${Money.fmtInt(points)} نقطة إلى ${Money.fmt(points, withSymbol: true)}');
        await idemPut(txn, idemKey, Ops.redeemReward, userId, res.message);
        return res;
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (e) {
      return OpResult(false, 'تعذر الاستبدال — أعد المحاولة');
    }
  }

  // ==================== تفويض نقطة البيع ====================
  Future<OpResult> createPosAuthCode({required int userId, required int amount}) async {
    if (amount <= 0) return OpResult(false, 'المبلغ غير صالح');
    final d = await db;
    try {
      return await d.transaction((txn) async {
        await userById(txn, userId);
        final code = (100000 + DateTime.now().microsecondsSinceEpoch % 900000).toString();
        await txn.insert('pos_auth_codes', {
          'userId': userId,
          'code': code,
          'amount': amount,
          'expiresAt': DateTime.now().add(const Duration(minutes: 5)).toIso8601String(),
          'createdAt': Dates.nowIso(),
        });
        return OpResult(true, 'الرمز جاهز — صالح 5 دقائق لمرة واحدة', data: {'code': code, 'amount': amount});
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (e) {
      return OpResult(false, 'تعذر توليد الرمز');
    }
  }
}
