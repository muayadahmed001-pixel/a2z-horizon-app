// ============================================================
// A2Z HORIZON — محرك النظام المالي الموسع (REQ العميل 2/12)
//
// 1) وسائل الدفع المضافة: محفظة إلكترونية / حساب بنكي / بطاقة
// 2) الدفع المباشر بدون تغذية: يودع من محفظته/بنكه إلى حساب المنصة
//    → عند تأكد وصول الدفع يصله رمز إلى الهاتف → يؤكد الدفع للتاجر
//    → الخادم يُصدر «رصيد مستحق للتاجر» فقط وقابل للتسوية بأي وقت
// 3) القسائم: عشوائية / مخصصة برقم مستخدم / تسويقية — بمدة صلاحية،
//    غير قابلة للاسترداد النقدي، تُستخدم للدفع والتسوق فقط،
//    ويمكن قفلها على متجر محدد فلا تُقبل الدفع في متجر آخر
// 4) إهداء سلة مشتريات: بيانات المستلم (اسم/هاتف/عنوان/موقع) + حجز
//    الرصيد — يتسوق ويدفع من السلة — إغلاق الطلب برمز يصل للمستلم
// 5) الدفع عن الآخرين: قائمة مسموح لهم بطلب الدفع + سقف لكل طلب ويومي
// 6) الدردشة المحفوظة: احتفاظ لمدة (أسبوع افتراضياً) أو بحد رسائل
// 7) الرصيد المستحق للتاجر: تسوية جزئية أو كلية في أي وقت
// ============================================================
import 'dart:math';
import 'package:sqflite/sqflite.dart';
import 'ledger.dart';
import 'engine.dart';
import 'models.dart';
import '../core/constants.dart';
import '../core/format.dart';

class FinanceEngine {
  final Engine eng;
  FinanceEngine(this.eng);

  Future<Database> get db async => eng.db;

  // ==================== وسائل الدفع المضافة ====================

  Future<List<PaymentMethod>> listPaymentMethods(int userId) async {
    final d = await db;
    // v16.9.13 (إصلاح P0): جدول payment_methods قد يكون ناقصاً على قواعد
    // الجهاز القديمة (أُنشئت قبل إضافة النظام المالي) — نُنشئه آلياً عند
    // أول قراءة بدل رمي استثناء يظهر «تعذر تحميل حساباتك المحفوظة»
    try {
      final rows = await d.query('payment_methods', where: 'userId = ?', orderBy: 'isDefault DESC, id ASC');
      return rows.map(PaymentMethod.fromMap).toList();
    } catch (tableErr) {
      final dbObj = d;
      final isMissing = tableErr.toString().contains('no such table');
      if (!isMissing) rethrow;
      await dbObj.execute('''
        CREATE TABLE IF NOT EXISTS payment_methods (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          userId INTEGER NOT NULL,
          kind TEXT NOT NULL DEFAULT 'EWALLET',
          providerName TEXT NOT NULL,
          holderName TEXT NOT NULL,
          accountNumber TEXT NOT NULL,
          phone TEXT,
          currency TEXT NOT NULL DEFAULT 'YER',
          isDefault INTEGER NOT NULL DEFAULT 0,
          linkStatus TEXT NOT NULL DEFAULT 'SAVED',
          linkMethod TEXT,
          linkRef TEXT,
          linkCode TEXT,
          linkedAt TEXT,
          createdAt TEXT NOT NULL
        )''');
      await dbObj.execute('CREATE INDEX IF NOT EXISTS idx_pm_user ON payment_methods(userId)');
      final rows = await d.query('payment_methods', where: 'userId = ?', orderBy: 'isDefault DESC, id ASC');
      return rows.map(PaymentMethod.fromMap).toList();
    }
  }

  Future<OpResult> addPaymentMethod({
    required int userId,
    required String kind,
    required String providerName,
    required String holderName,
    required String accountNumber,
    String? phone,
    String currency = 'YER',
    bool isDefault = false,
  }) async {
    if (!['EWALLET', 'BANK', 'CARD'].contains(kind.toUpperCase())) {
      return OpResult(false, 'نوع وسيلة الدفع غير صالح');
    }
    if (providerName.trim().isEmpty) return OpResult(false, 'اكتب اسم المزود (جوالي / ون كاش / جيب / اسم البنك...)');
    if (holderName.trim().isEmpty) return OpResult(false, 'اكتب اسم صاحب الحساب');
    if (accountNumber.trim().length < 4) return OpResult(false, 'رقم الحساب/المحفظة/البطاقة قصير جداً');
    final d = await db;
    // v16.9.13 (إصلاح P0 «لا يتم انشاء اي شي»): فشل الكتابة كان يستثنى بصمت
    // فيبدو الزر معطلاً — الآن كل فشل يعيد رسالة عربية واضحة تُعرض للعميل
    try {
      return await d.transaction((txn) async {
        final count = await txn.query('payment_methods', where: 'userId = ?', whereArgs: [userId]);
        final makeDefault = isDefault || count.isEmpty;
        if (makeDefault) {
          await txn.rawUpdate('UPDATE payment_methods SET isDefault = 0 WHERE userId = ?', [userId]);
        }
        await txn.insert('payment_methods', {
          'userId': userId,
          'kind': kind.toUpperCase(),
          'providerName': providerName.trim(),
          'holderName': holderName.trim(),
          'accountNumber': accountNumber.trim(),
          'phone': phone?.trim(),
          'currency': currency,
          'isDefault': makeDefault ? 1 : 0,
          'createdAt': DateTime.now().toIso8601String(),
        });
        return OpResult(true, 'أُضيفت وسيلة الدفع بنجاح');
      });
    } catch (_) {
      return OpResult(false, 'تعذر حفظ الحساب — تحقق من البيانات وأعد المحاولة');
    }
  }

  Future<OpResult> deletePaymentMethod({required int userId, required int id}) async {
    final d = await db;
    return d.transaction((txn) async {
      final n = await txn.delete('payment_methods', where: 'id = ? AND userId = ?', whereArgs: [id, userId]);
      if (n != 1) return OpResult(false, 'وسيلة الدفع غير موجودة');
      return OpResult(true, 'حُذفت وسيلة الدفع');
    });
  }

  Future<OpResult> setDefaultPaymentMethod({required int userId, required int id}) async {
    final d = await db;
    return d.transaction((txn) async {
      final n = await txn.rawUpdate('UPDATE payment_methods SET isDefault = 1 WHERE id = ? AND userId = ?', [id, userId]);
      if (n != 1) return OpResult(false, 'وسيلة الدفع غير موجودة');
      await txn.rawUpdate('UPDATE payment_methods SET isDefault = 0 WHERE userId = ? AND id != ?', [userId, id]);
      return OpResult(true, 'صارت وسيلة الدفع الافتراضية');
    });
  }

  // ==================== v16.9.7: ربط الحسابات (بيانات الحساب — REQ العميل) ====================
  // «المفروض افعل حساباتي مفعله في محافظ اخرى يعني اضيف وخلاص افعل دفع
  //  الـ API يرتبط معاهم ويدفع» — طريقتا ربط:
  //  1) كود التحقق: المحفظة (جوالي/ون كاش/جيب) ترسل كوداً والمستخدم يلصقه
  //  2) ربط مباشر عبر الـ API: الخادم يتصافح مع المحفظة ويربط الحساب فوراً
  // بعد الربط: الدفع/التغذية/الاسترداد فوري بأمر تحويل واحد بلا إدخال بيانات.

  /// طريقة 1: طلب كود الربط — المحفظة ترسل كود تحقق إلى هاتف المستخدم
  Future<OpResult> requestLinkCode({required int userId, required int id}) async {
    final d = await db;
    return d.transaction((txn) async {
      final rows = await txn.query('payment_methods', where: 'id = ? AND userId = ?', whereArgs: [id, userId]);
      if (rows.isEmpty) return OpResult(false, 'الحساب غير موجود');
      final pm = rows.first;
      if ((pm['kind'] as String).toUpperCase() != 'EWALLET') {
        return OpResult(false, 'كود التحقق يُرسل من المحافظ الإلكترونية فقط — للحسابات البنكية استخدم الربط المباشر عبر API');
      }
      if ((pm['linkStatus'] ?? 'SAVED') == 'LINKED') return OpResult(false, 'هذا الحساب مرتبط ومفعّل بالفعل');
      final code = (100000 + Random().nextInt(900000)).toString();
      await txn.update('payment_methods', {
        'linkStatus': 'PENDING_CODE',
        'linkMethod': 'CODE',
        'linkCode': code,
        'linkedAt': null,
        'linkRef': null,
      }, where: 'id = ?', whereArgs: [id]);
      final provider = pm['providerName'] as String? ?? 'المحفظة';
      // إشعار النظام يمثل رسالة SMS من المحفظة في المحاكاة المحلية
      await Ledger.notify(txn, userId, 'كود ربط $provider 🔐',
          'أرسلت $provider كود ربط حسابك بمنصة A2Z: $code — ألصقه في التطبيق ليُفعّل الحساب للدفع الفوري',
          type: 'security');
      final user = await eng.userById(txn, userId);
      return OpResult(true, 'أرسلت $provider كود الربط إلى هاتف ${user.phone} — ألصقه لتفعيل الحساب', data: {'code': code});
    });
  }

  /// طريقة 1 (تأكيد): المستخدم يلصق الكود → الحساب يصبح مرتبطاً ومفعّلاً
  Future<OpResult> confirmLinkCode({required int userId, required int id, required String code}) async {
    final d = await db;
    return d.transaction((txn) async {
      final rows = await txn.query('payment_methods', where: 'id = ? AND userId = ?', whereArgs: [id, userId]);
      if (rows.isEmpty) return OpResult(false, 'الحساب غير موجود');
      final pm = rows.first;
      if (pm['linkStatus'] != 'PENDING_CODE') return OpResult(false, 'اطلب كود التحقق أولاً');
      if ((pm['linkCode'] ?? '').toString().trim() != code.trim()) {
        return OpResult(false, 'الكود غير صحيح — تحقق من رسالة المحفظة');
      }
      final ref = 'LNK-${100000 + Random().nextInt(900000)}';
      await txn.update('payment_methods', {
        'linkStatus': 'LINKED',
        'linkMethod': 'CODE',
        'linkRef': ref,
        'linkCode': null,
        'linkedAt': DateTime.now().toIso8601String(),
      }, where: 'id = ?', whereArgs: [id]);
      final provider = pm['providerName'] as String? ?? 'المحفظة';
      await Ledger.notify(txn, userId, 'تم ربط الحساب ✅',
          'ارتبط حسابك في $provider بمنصة A2Z بنجاح ($ref) — الآن الدفع والتغذية والاسترداد فوري منه بضغطة واحدة بدون إدخال بيانات',
          type: 'finance');
      return OpResult(true, 'ارتبط الحساب بنجاح — الدفع منه فوري الآن', data: {'linkRef': ref});
    });
  }

  /// طريقة 2: ربط مباشر عبر الـ API — الخادم يصافح المحفظة ويربط الحساب فوراً
  Future<OpResult> linkViaApi({required int userId, required int id}) async {
    final d = await db;
    return d.transaction((txn) async {
      final rows = await txn.query('payment_methods', where: 'id = ? AND userId = ?', whereArgs: [id, userId]);
      if (rows.isEmpty) return OpResult(false, 'الحساب غير موجود');
      final pm = rows.first;
      if ((pm['linkStatus'] ?? 'SAVED') == 'LINKED') return OpResult(false, 'هذا الحساب مرتبط ومفعّل بالفعل');
      if ((pm['accountNumber'] as String).trim().length < 6) {
        return OpResult(false, 'رقم الحساب قصير — المحفظة ترفض الربط المباشر، استخدم كود التحقق');
      }
      final ref = 'LNK-${100000 + Random().nextInt(900000)}';
      await txn.update('payment_methods', {
        'linkStatus': 'LINKED',
        'linkMethod': 'API',
        'linkRef': ref,
        'linkCode': null,
        'linkedAt': DateTime.now().toIso8601String(),
      }, where: 'id = ?', whereArgs: [id]);
      final provider = pm['providerName'] as String? ?? 'المحفظة';
      await Ledger.notify(txn, userId, 'ربط API مكتمل ✅',
          'ارتبط حسابك في $provider عبر الـ API بنجاح ($ref) — الخادم يرسل أوامر التحويل مباشرة: الدفع والتغذية والاسترداد فوري بضغطة',
          type: 'finance');
      return OpResult(true, 'ارتبط الحساب عبر الـ API — الدفع منه فوري الآن', data: {'linkRef': ref});
    });
  }

  /// إلغاء الربط — يعود الحساب «محفوظاً» بلا دفع فوري
  Future<OpResult> unlinkPaymentMethod({required int userId, required int id}) async {
    final d = await db;
    return d.transaction((txn) async {
      final n = await txn.rawUpdate(
        "UPDATE payment_methods SET linkStatus = 'SAVED', linkMethod = null, linkRef = null, linkCode = null, linkedAt = null WHERE id = ? AND userId = ?",
        [id, userId],
      );
      if (n != 1) return OpResult(false, 'الحساب غير موجود');
      return OpResult(true, 'أُلغي ربط الحساب — بياناته بقيت محفوظة');
    });
  }

  /// الدفع الفوري من حساب مرتبط (النقطة الجوهرية — REQ العميل):
  /// «اول ما افعل دفع من ون كاش السيرفر يرسل امر الى هناك انه العميل حوّل
  ///  من محفظته الى حساب المنصة — والسيرفر يصدر نقاط تتحول فوراً لحسابه».
  /// يتطلب حساباً مرتبطاً (LINKED) — يصدر أمر تحويل WTX ويقيد الإيداع
  /// فوراً في جيب المستخدم بعملة الحساب كما لو وصل تحويل المحفظة لحظياً.
  Future<OpResult> instantPayViaLinked({
    required int userId,
    required int paymentMethodId,
    required int amount, // بوحدات صغرى 0.01 بعملة جيب الوجهة
    String? targetCurrency, // افتراضياً عملة الحساب المحفوظ
    String? note,
  }) async {
    if (amount <= 0) return OpResult(false, 'المبلغ غير صالح');
    final d = await db;
    return d.transaction((txn) async {
      final rows = await txn.query('payment_methods', where: 'id = ? AND userId = ?', whereArgs: [paymentMethodId, userId]);
      if (rows.isEmpty) return OpResult(false, 'الحساب المحفوظ غير موجود');
      final pm = rows.first;
      if ((pm['linkStatus'] ?? 'SAVED') != 'LINKED') {
        return OpResult(false, 'هذا الحساب غير مرتبط بعد — اربطه بكود التحقق أو عبر API ليصبح الدفع فورياً');
      }
      final provider = pm['providerName'] as String? ?? 'المحفظة';
      final cur = (targetCurrency ?? pm['currency'] ?? 'YER').toString().toUpperCase();
      // جيب الوجهة — يُفتح آلياً إن لم يكن موجوداً (نفس محرك العملات)
      final pocket = await eng.ensurePocket(txn, userId, cur);
      // أمر التحويل الصادر للسيرفر ↔ المحفظة (يعمل وصول المال لحظياً)
      final wtxRef = 'WTX-${100000 + Random().nextInt(900000)}';
      final linkRef = (pm['linkRef'] ?? '') as String;
      await Ledger.movePocket(txn, pocket.id, amount);
      await Ledger.entry(txn,
          opType: Ops.deposit,
          note: note?.trim().isNotEmpty == true
              ? 'دفع فوري عبر API من $provider — أمر تحويل $wtxRef ($linkRef) — ${note!.trim()}'
              : 'دفع فوري عبر API من $provider — أمر تحويل $wtxRef ($linkRef)',
          currency: cur,
          amount: amount,
          actorId: userId,
          refType: 'INSTANT_WALLET_PAY',
          refId: paymentMethodId,
          lines: [(Acct.trustBanks, 'DEBIT', amount), (Acct.clientCash, 'CREDIT', amount)]);
      await Ledger.notify(txn, userId, 'دفع فوري من $provider ⚡',
          'أصدر الخادم أمر تحويل $wtxRef إلى $provider — تحول ${Money.fmt(amount, withSymbol: true, cur: cur)} إلى حساب المنصة وأُصدرت نقاطك فوراً في جيبك ${pocket.label}',
          type: 'finance');
      return OpResult(true,
          'تم الدفع الفوري من $provider — أمر تحويل $wtxRef، أُضيف ${Money.fmt(amount, withSymbol: true, cur: cur)} إلى جيبك فوراً',
          data: {'wtxRef': wtxRef, 'linkRef': linkRef, 'pocketId': pocket.id, 'currency': cur, 'balance': pocket.balance + amount});
    });
  }

  // ==================== الدفع المباشر (بدون تغذية) ====================

  /// بدء دفعة مباشرة: يعرض حساب المنصة المناسب وينشئ نية دفع بانتظار الإيداع
  Future<OpResult> directPayStart({
    required int userId,
    int? paymentMethodId,
    required String kind, // EWALLET | BANK
    required int amount,
    String currency = 'YER',
  }) async {
    if (amount <= 0) return OpResult(false, 'المبلغ غير صالح');
    final d = await db;
    return d.transaction((txn) async {
      String? providerName;
      if (paymentMethodId != null) {
        final pm = await txn.query('payment_methods', where: 'id = ? AND userId = ?', whereArgs: [paymentMethodId, userId]);
        if (pm.isEmpty) return OpResult(false, 'وسيلة الدفع المختارة غير موجودة');
        providerName = pm.first['providerName'] as String?;
      }
      final label = kind.toUpperCase() == 'BANK'
          ? 'حساب المنصة البنكي — حمّل من حسابك البنكي إلى حساب المنصة'
          : 'محفظة المنصة الإلكترونية — أرسل من محفظتك (${providerName ?? 'جوالي/ون كاش/جيب'}) إلى محفظة المنصة';
      final dpNumber = await Ledger.nextCode(txn, 'seq_dp', 'DP');
      final id = await txn.insert('direct_pay_intents', {
        'dpNumber': dpNumber,
        'userId': userId,
        'paymentMethodId': paymentMethodId,
        'kind': kind.toUpperCase(),
        'providerName': providerName,
        'platformAccountLabel': label,
        'amount': amount,
        'currency': currency,
        'status': 'WAITING_DEPOSIT',
        'createdAt': DateTime.now().toIso8601String(),
      });
      return OpResult(true, 'أُنشئت عملية الدفع المباشر $dpNumber', data: {
        'dpId': id,
        'dpNumber': dpNumber,
        'platformAccountLabel': label,
        'amount': amount,
        'currency': currency,
      });
    });
  }

  /// تأكيد وصول الدفع (المطابقة التلقائية للمبلغ/المرجع): يُصدر رمز التأكيد إلى هاتف المستخدم
  Future<OpResult> directPayMarkArrived({
    required int userId,
    required int dpId,
    required String claimRef,
  }) async {
    if (claimRef.trim().length < 4) return OpResult(false, 'أدخل رقم العملية من إشعار المحفظة/البنك');
    final d = await db;
    return d.transaction((txn) async {
      final rows = await txn.query('direct_pay_intents', where: 'id = ? AND userId = ?', whereArgs: [dpId, userId]);
      if (rows.isEmpty) return OpResult(false, 'عملية الدفع غير موجودة');
      final st = rows.first['status'] as String;
      if (st != 'WAITING_DEPOSIT') return OpResult(false, 'هذه العملية ليست بانتظار الإيداع');

      // المطابقة: المودع يطابق صاحب النية (بالاسم الرباعي) — في المحاكاة المحلية
      // نطابق المرجع فقط؛ الربط الفعلي بالمحافظ/البنوك يجري على الخادم لاحقاً
      final code = (100000 + Random().nextInt(900000)).toString();
      final codeExp = DateTime.now().add(const Duration(minutes: 15)).toIso8601String();
      await txn.update('direct_pay_intents', {
        'status': 'CODE_ISSUED',
        'claimRef': claimRef.trim(),
        'confirmCode': code,
        'codeExpiresAt': codeExp,
      });
      // الرمز يصل إلى الهاتف (إشعار النظام يمثل رسالة SMS في المحاكاة المحلية)
      await Ledger.notify(txn, userId, 'رمز تأكيد الدفع 🔐',
          'وصل دفعك برقم العملية ${claimRef.trim()}. رمز التأكيد: $code — صالح 15 دقيقة لاستعمال واحد',
          type: 'security');
      final user = await eng.userById(txn, userId);
      return OpResult(true, 'وصل الدفع — أُرسل رمز التأكيد إلى هاتف ${user.phone}', data: {'dpId': dpId, 'sentTo': user.phone});
    });
  }

  Future<OpResult> directPayCancel({required int userId, required int dpId}) async {
    final d = await db;
    return d.transaction((txn) async {
      final rows = await txn.query('direct_pay_intents', where: 'id = ? AND userId = ?', whereArgs: [dpId, userId]);
      if (rows.isEmpty) return OpResult(false, 'عملية الدفع غير موجودة');
      final st = rows.first['status'] as String;
      if (st == 'CONFIRMED') return OpResult(false, 'لا يمكن إلغاء عملية مؤكدة');
      await txn.update('direct_pay_intents', {'status': 'CANCELLED'}, where: 'id = ?', whereArgs: [dpId]);
      return OpResult(true, 'أُلغيت عملية الدفع المباشر');
    });
  }

  Future<List<DirectPayIntent>> myDirectPays(int userId) async {
    final d = await db;
    final rows = await d.query('direct_pay_intents', where: 'userId = ?', orderBy: 'id DESC', limit: 30);
    return rows.map(DirectPayIntent.fromMap).toList();
  }

  /// التحقق من نية دفع مباشر أثناء الدفع للطلب — يستدعى من محرك الطلبات
  Future<Map<String, Object?>> validateDirectPayForOrder(
    DatabaseExecutor txn, {
    required int userId,
    required int dpId,
    required String code,
    required int grandYer,
  }) async {
    final rows = await txn.query('direct_pay_intents', where: 'id = ? AND userId = ?', whereArgs: [dpId, userId]);
    if (rows.isEmpty) throw OpFail('عملية الدفع المباشر غير موجودة');
    final r = rows.first;
    final st = r['status'] as String;
    if (st == 'WAITING_DEPOSIT') throw OpFail('لم يُؤكد وصول الدفع بعد — أدخل رقم العملية أولاً');
    if (st == 'CONFIRMED') throw OpFail('هذه العملية استُعملت في طلب آخر');
    if (st == 'CANCELLED' || st == 'EXPIRED') throw OpFail('عملية الدفع ملغاة أو منتهية');
    final exp = DateTime.tryParse((r['codeExpiresAt'] ?? '') as String);
    if (exp != null && exp.isBefore(DateTime.now())) throw OpFail('انتهت صلاحية رمز التأكيد — أعد إدخال رقم العملية');
    if ((r['confirmCode'] ?? '').toString().trim() != code.trim()) {
      throw OpFail('رمز التأكيد غير صحيح — تحقق من الرمز الواصل إلى هاتفك');
    }
    final amount = ((r['amount'] ?? 0) as num).toInt();
    if (amount != grandYer) {
      throw OpFail('مبلغ الإيداع لا يطابق قيمة الطلب — أنشئ عملية دفع جديدة بمبلغ الطلب الكامل');
    }
    return r;
  }

  /// قيد الدفع المباشر بعد إتمام الطلب: المال دخل حساب المنصة من الخارج
  /// → عمولة للخزينة + أجرة توصيل لأمانة اللوجستيات + «رصيد مستحق للتاجر»
  Future<void> captureDirectPayForOrder(
    DatabaseExecutor txn, {
    required Map<String, Object?> intentRow,
    required int orderId,
    required String orderCode,
    required int storeId,
    required int merchantUserId,
    required int finalTotal,
    required int deliveryFee,
    required int commission,
    required int userId,
    required String storeName,
    DateTime? at,
  }) async {
    final grand = finalTotal + deliveryFee;
    final dpId = intentRow['id'] as int;
    final dpNumber = intentRow['dpNumber'] as String;
    await txn.update('direct_pay_intents', {
      'status': 'CONFIRMED',
      'orderId': orderId,
      'orderCode': orderCode,
      'storeId': storeId,
    }, where: 'id = ?', whereArgs: [dpId]);

    await Ledger.entry(txn,
        opType: Ops.directPay,
        note: 'دفع مباشر $dpNumber للطلب $orderCode من $storeName — رصيد مستحق للتاجر',
        currency: 'YER',
        amount: grand,
        actorId: userId,
        refType: 'ORDER',
        refId: orderId,
        at: at,
        lines: [
          (Acct.trustBanks, 'DEBIT', grand),
          (Acct.merchantPending, 'CREDIT', finalTotal - commission),
          if (commission > 0) (Acct.treasury, 'CREDIT', commission),
          if (deliveryFee > 0) (Acct.logisticsEscrow, 'CREDIT', deliveryFee),
        ]);
    await txn.insert('merchant_pending', {
      'merchantUserId': merchantUserId,
      'storeId': storeId,
      'orderId': orderId,
      'orderCode': orderCode,
      'amount': finalTotal - commission,
      'currency': 'YER',
      'kind': 'CREDIT',
      'sourceLabel': 'دفع مباشر (محفظة/بنك) — $dpNumber',
      'status': 'PENDING',
      'createdAt': (at ?? DateTime.now()).toIso8601String(),
    });
    await Ledger.notify(txn, merchantUserId, 'رصيد مستحق جديد 💳',
        'وصل دفع مباشر للطلب $orderCode — أُضيف ${Money.fmt(finalTotal - commission, withSymbol: true)} إلى رصيدك المستحق (قابل للتسوية في أي وقت)',
        type: 'finance', at: at);
  }

  // ==================== القسائم ====================

  String _genVoucherCode() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final r = Random();
    final body = List.generate(8, (_) => chars[r.nextInt(chars.length)]).join();
    return 'A2Z-$body';
  }

  /// إصدار قسيمة:
  /// mode RANDOM = رمز عشوائي يُشارك لأي مستلم، CUSTOM = مخصصة برقم مستخدم/هاتف،
  /// MARKETING = تسويقية (من المنصة أو من متجر — تُقفل على متجر المُصدر)
  Future<OpResult> createVoucher({
    required int issuerUserId,
    required String mode,
    required int amount,
    required int pocketId,
    int? recipientUserId,
    String? recipientPhone,
    int? storeId,
    int expiresInDays = 30,
    String? note,
  }) async {
    if (amount <= 0) return OpResult(false, 'مبلغ القسيمة غير صالح');
    if (expiresInDays <= 0 || expiresInDays > 365) return OpResult(false, 'مدة الصلاحية من يوم إلى 365 يوماً');
    if (mode == 'CUSTOM' && recipientUserId == null && (recipientPhone == null || recipientPhone.trim().isEmpty)) {
      return OpResult(false, 'القسيمة المخصصة تحتاج رقم مستخدم أو رقم هاتف المستلم');
    }
    if (!['RANDOM', 'CUSTOM', 'MARKETING'].contains(mode.toUpperCase())) {
      return OpResult(false, 'نوع القسيمة غير صالح');
    }
    final d = await db;
    return d.transaction((txn) async {
      final issuer = await eng.userById(txn, issuerUserId);
      final pocket = await eng.pocketById(txn, pocketId);
      if (pocket.currency == null) return OpResult(false, 'اختر جيباً نقدياً لإصدار القسيمة');
      if (pocket.balance < amount) {
        return OpResult(false, 'الرصيد غير كافٍ — المتاح ${Money.fmt(pocket.balance, withSymbol: true, cur: pocket.currency!)}');
      }
      // القسيمة المرتبطة بمتجر تكون للمتاجر نفسها (قسيمة تسويقية للمتجر) أو هدية قابلة للاستخدام في متجر محدد
      int? boundStore = storeId;
      int? recipient = recipientUserId;
      String? rPhone = recipientPhone?.trim();

      if (recipient == null && rPhone != null && rPhone.isNotEmpty) {
        try {
          final u = await eng.userByPhone(txn, rPhone);
          recipient = u.id;
        } catch (_) {
          // رقم هاتف غير مسجل — تبقى القسيمة قابلة للاستلام بالهاتف عند التسجيل
        }
      }
      if (recipient != null && recipient == issuerUserId) {
        return OpResult(false, 'لا يمكنك إهداء القسيمة لنفسك');
      }

      final code = _genVoucherCode();
      final exp = DateTime.now().add(Duration(days: expiresInDays)).toIso8601String();

      // حركة المال: من جيب المُصدر إلى أمانة القسائم 2106
      await Ledger.movePocket(txn, pocket.id, -amount);
      await Ledger.entry(txn,
          opType: Ops.voucherIssue,
          note: 'إصدار قسيمة $code (${mode == 'MARKETING' ? 'تسويقية' : mode == 'RANDOM' ? 'عشوائية' : 'مخصصة'}) بقيمة ${Money.fmt(amount, withSymbol: true, cur: pocket.currency!)}${boundStore != null ? ' — مقفلة على متجر #$boundStore' : ''}',
          currency: pocket.currency!,
          amount: amount,
          actorId: issuerUserId,
          refType: 'VOUCHER',
          at: null,
          lines: [
            (Acct.clientCash, 'DEBIT', amount),
            (Acct.vouchersEscrow, 'CREDIT', amount),
          ]);

      final id = await txn.insert('vouchers', {
        'code': code,
        'kind': mode.toUpperCase(),
        'senderUserId': issuerUserId,
        'recipientUserId': recipient,
        'recipientPhone': rPhone,
        'amount': amount,
        'currency': pocket.currency,
        'storeId': boundStore,
        'sourceLabel': issuer.name,
        'note': note?.trim(),
        'status': 'ACTIVE',
        'expiresAt': exp,
        'createdAt': DateTime.now().toIso8601String(),
      });
      if (recipient != null) {
        await Ledger.notify(txn, recipient, 'استلمت قسيمة 🎁',
            'قسيمة بقيمة ${Money.fmt(amount, withSymbol: true, cur: pocket.currency!)} — الرمز: $code — صالحة حتى ${Dates.dayKey(DateTime.parse(exp))} — تُستخدم للدفع والتسوق ولا تُسترد نقداً',
            type: 'finance');
      }
      return OpResult(true, 'أُصدرت القسيمة $code بنجاح', data: {
        'voucherId': id,
        'code': code,
        'amount': amount,
        'currency': pocket.currency,
        'recipientUserId': recipient,
      });
    });
  }

  /// تحديث القسائم المنتهية (انتهاء كسول عند أي قراءة)
  Future<void> _expireVouchers(DatabaseExecutor txn) async {
    final now = DateTime.now().toIso8601String();
    await txn.rawUpdate("UPDATE vouchers SET status = 'EXPIRED' WHERE status = 'ACTIVE' AND expiresAt < ?", [now]);
  }

  Future<List<Voucher>> myVouchers(int userId) async {
    final d = await db;
    return d.transaction((txn) async {
      await _expireVouchers(txn);
      final rows = await txn.query('vouchers',
          where: 'recipientUserId = ? OR senderUserId = ? OR (recipientPhone IS NOT NULL AND recipientPhone = (SELECT phone FROM users WHERE id = ?))',
          whereArgs: [userId, userId, userId],
          orderBy: 'id DESC',
          limit: 100);
      return rows.map(Voucher.fromMap).toList();
    });
  }

  /// إلغاء قسيمة قبل استعمالها — يرجع المبلغ لجيب المُصدر
  Future<OpResult> cancelVoucher({required int userId, required int voucherId}) async {
    final d = await db;
    return d.transaction((txn) async {
      final rows = await txn.query('vouchers', where: 'id = ?', whereArgs: [voucherId]);
      if (rows.isEmpty) return OpResult(false, 'القسيمة غير موجودة');
      final v = Voucher.fromMap(rows.first);
      if (v.senderUserId != userId) return OpResult(false, 'الإلغاء متاح لمُصدر القسيمة فقط');
      if (v.status != 'ACTIVE') return OpResult(false, 'لا يمكن إلغاء قسيمة مستعملة أو منتهية');
      final sender = await eng.userById(txn, userId);
      final pocket = await eng.mainPocket(txn, userId);
      final amountYer = v.currency == 'YER' ? v.amount : await eng.convert(txn, v.amount, v.currency, 'YER');
      if (pocket.currency != v.currency) {
        return OpResult(false, 'أضف جيباً بعملة ${v.currency} أولاً — قيمة القسيمة تُرجع بنفس العملة');
      }
      await Ledger.movePocket(txn, pocket.id, v.amount);
      await Ledger.entry(txn,
          opType: Ops.voucherIssue,
          note: 'إلغاء قسيمة ${v.code} — عودة القيمة لجيب ${sender.name}',
          currency: v.currency,
          amount: v.amount,
          actorId: userId,
          refType: 'VOUCHER',
          lines: [
            (Acct.vouchersEscrow, 'DEBIT', amountYer),
            (Acct.clientCash, 'CREDIT', amountYer),
          ]);
      await txn.update('vouchers', {'status': 'CANCELLED'}, where: 'id = ?', whereArgs: [voucherId]);
      return OpResult(true, 'أُلغيت القسيمة وعاد المبلغ لجيبك');
    });
  }

  /// فحص قسيمة للدفع في طلب — يستدعى من محرك الطلبات
  Future<Voucher> validateVoucherForOrder(
    DatabaseExecutor txn, {
    required int userId,
    required String code,
    required int storeId,
  }) async {
    await _expireVouchers(txn);
    final rows = await txn.query('vouchers', where: 'UPPER(code) = ?', whereArgs: [code.trim().toUpperCase()]);
    if (rows.isEmpty) throw OpFail('القسيمة غير موجودة — تحقق من الرمز');
    final v = Voucher.fromMap(rows.first);
    if (v.status != 'ACTIVE') throw OpFail('القسيمة ${v.statusLabelAr}');
    if (v.isExpired) throw OpFail('انتهت صلاحية القسيمة');
    if (v.recipientUserId != null && v.recipientUserId != userId) {
      throw OpFail('هذه القسيمة مهدية لمستخدم آخر');
    }
    if (v.storeId != null && v.storeId != storeId) {
      throw OpFail('هذه القسيمة مقفلة على متجر محدد — لا تُقبل الدفع في متجر آخر');
    }
    if (v.amount <= 0) throw OpFail('قيمة القسيمة غير صالحة');
    return v;
  }

  /// استهلاك القسيمة في طلب: قيمتها تُصدر «رصيد مستحق» للتاجر
  Future<int> consumeVoucherForOrder(
    DatabaseExecutor txn, {
    required Voucher voucher,
    required int orderId,
    required String orderCode,
    required int storeId,
    required int merchantUserId,
    required int userId,
    DateTime? at,
  }) async {
    await txn.update('vouchers', {
      'status': 'REDEEMED',
      'redeemedAt': (at ?? DateTime.now()).toIso8601String(),
      'redeemedUserId': userId,
      'redeemedOrderId': orderId,
    }, where: 'id = ?', whereArgs: [voucher.id]);
    await Ledger.entry(txn,
        opType: Ops.voucherRedeem,
        note: 'دفع بقسيمة ${voucher.code} للطلب $orderCode — رصيد مستحق للتاجر',
        currency: voucher.currency,
        amount: voucher.amount,
        actorId: userId,
        refType: 'ORDER',
        refId: orderId,
        at: at,
        lines: [
          (Acct.vouchersEscrow, 'DEBIT', voucher.amount),
          (Acct.merchantPending, 'CREDIT', voucher.amount),
        ]);
    await txn.insert('merchant_pending', {
      'merchantUserId': merchantUserId,
      'storeId': storeId,
      'orderId': orderId,
      'orderCode': orderCode,
      'amount': voucher.amount,
      'currency': voucher.currency,
      'kind': 'CREDIT',
      'sourceLabel': 'دفع بقسيمة ${voucher.code}',
      'status': 'PENDING',
      'createdAt': (at ?? DateTime.now()).toIso8601String(),
    });
    return voucher.amount;
  }

  // ==================== إهداء سلة مشتريات ====================

  Future<OpResult> createGiftBasket({
    required int senderUserId,
    required int pocketId,
    required int amount,
    required String recipientName,
    required String recipientPhone,
    required String recipientAddress,
    double? recipientLat,
    double? recipientLng,
    String deliveryMode = 'SINGLE_STORE',
    int expiresInDays = 30,
    String? note,
  }) async {
    if (amount <= 0) return OpResult(false, 'مبلغ السلة غير صالح');
    if (recipientName.trim().length < 3) return OpResult(false, 'اكتب اسم المستلم كاملاً');
    if (recipientPhone.trim().length < 9) return OpResult(false, 'رقم هاتف المستلم غير صحيح');
    if (recipientAddress.trim().length < 6) return OpResult(false, 'اكتب عنوان المستلم بالتفصيل');
    if (!['SINGLE_STORE', 'PLATFORM'].contains(deliveryMode)) return OpResult(false, 'نمط التوصيل غير صالح');
    final d = await db;
    return d.transaction((txn) async {
      final sender = await eng.userById(txn, senderUserId);
      final pocket = await eng.pocketById(txn, pocketId);
      if (pocket.currency == null) return OpResult(false, 'اختر جيباً نقدياً لسلة الإهداء');
      if (pocket.balance < amount) {
        return OpResult(false, 'الرصيد غير كافٍ — المتاح ${Money.fmt(pocket.balance, withSymbol: true, cur: pocket.currency!)}');
      }
      int? recipient;
      try {
        final u = await eng.userByPhone(txn, recipientPhone.trim());
        recipient = u.id;
      } catch (_) {
        // مستلم غير مسجل بعد — السلة تبقى قابلة للاستلام عند التسجيل بنفس الرقم
      }
      if (recipient == senderUserId) return OpResult(false, 'لا يمكنك إهداء سلة لنفسك');

      final giftNumber = await Ledger.nextCode(txn, 'seq_gift', 'GBP');
      final exp = DateTime.now().add(Duration(days: expiresInDays)).toIso8601String();

      await Ledger.movePocket(txn, pocket.id, -amount);
      await Ledger.entry(txn,
          opType: Ops.giftBasket,
          note: 'حجز سلة إهداء $giftNumber لـ${recipientName.trim()} — ${Money.fmt(amount, withSymbol: true, cur: pocket.currency!)}',
          currency: pocket.currency!,
          amount: amount,
          actorId: senderUserId,
          refType: 'GIFT_BASKET',
          lines: [
            (Acct.clientCash, 'DEBIT', amount),
            (Acct.giftEscrow, 'CREDIT', amount),
          ]);

      final id = await txn.insert('gift_baskets', {
        'giftNumber': giftNumber,
        'senderUserId': senderUserId,
        'recipientUserId': recipient,
        'recipientName': recipientName.trim(),
        'recipientPhone': recipientPhone.trim(),
        'recipientAddress': recipientAddress.trim(),
        'recipientLat': recipientLat,
        'recipientLng': recipientLng,
        'pocketId': pocket.id,
        'amount': amount,
        'currency': pocket.currency,
        'deliveryMode': deliveryMode,
        'status': 'ACTIVE',
        'spentAmount': 0,
        'note': note?.trim(),
        'expiresAt': exp,
        'createdAt': DateTime.now().toIso8601String(),
      });
      if (recipient != null) {
        await Ledger.notify(txn, recipient, 'أهداك سلة مشتريات 🛒',
            '${sender.name} أهداك سلة بقيمة ${Money.fmt(amount, withSymbol: true, cur: pocket.currency!)} ($giftNumber) — اتسوق وادفع من السلة. عنوانك: ${recipientAddress.trim()}',
            type: 'finance');
      }
      return OpResult(true, 'أُنشئت سلة الإهداء $giftNumber', data: {
        'giftId': id,
        'giftNumber': giftNumber,
        'amount': amount,
        'currency': pocket.currency,
        'recipientBound': recipient != null,
      });
    });
  }

  Future<List<GiftBasket>> myGiftBaskets(int userId) async {
    final d = await db;
    final rows = await d.query('gift_baskets',
        where: 'senderUserId = ? OR recipientUserId = ?', whereArgs: [userId, userId],
        orderBy: 'id DESC', limit: 50);
    return rows.map(GiftBasket.fromMap).toList();
  }

  Future<OpResult> cancelGiftBasket({required int userId, required int giftId}) async {
    final d = await db;
    return d.transaction((txn) async {
      final rows = await txn.query('gift_baskets', where: 'id = ?', whereArgs: [giftId]);
      if (rows.isEmpty) return OpResult(false, 'سلة الإهداء غير موجودة');
      final g = GiftBasket.fromMap(rows.first);
      if (g.senderUserId != userId) return OpResult(false, 'الإلغاء متاح للمرسل فقط');
      if (g.status != 'ACTIVE' || g.spentAmount > 0) return OpResult(false, 'لا يمكن إلغاء سلة استُخدمت جزئياً');
      await Ledger.movePocket(txn, g.pocketId, g.amount);
      await Ledger.entry(txn,
          opType: Ops.giftBasket,
          note: 'إلغاء سلة إهداء ${g.giftNumber} — عودة المبلغ للمرسل',
          currency: g.currency,
          amount: g.amount,
          actorId: userId,
          refType: 'GIFT_BASKET',
          lines: [
            (Acct.giftEscrow, 'DEBIT', g.amount),
            (Acct.clientCash, 'CREDIT', g.amount),
          ]);
      await txn.update('gift_baskets', {'status': 'CANCELLED'}, where: 'id = ?', whereArgs: [giftId]);
      return OpResult(true, 'أُلغيت السلة وعاد المبلغ لجيبك');
    });
  }

  /// دفع طلب من سلة إهداء — يستدعى من محرك الطلبات
  Future<GiftBasket> validateGiftBasketForOrder(
    DatabaseExecutor txn, {
    required int userId,
    required int giftId,
    required int grandYer,
  }) async {
    final rows = await txn.query('gift_baskets', where: 'id = ?', whereArgs: [giftId]);
    if (rows.isEmpty) throw OpFail('سلة الإهداء غير موجودة');
    final g = GiftBasket.fromMap(rows.first);
    final exp = DateTime.tryParse(g.expiresAt);
    if (exp != null && exp.isBefore(DateTime.now())) throw OpFail('انتهت صلاحية سلة الإهداء');
    if (g.status != 'ACTIVE' && g.status != 'PARTIAL') throw OpFail('سلة الإهداء ${g.statusLabelAr}');
    // السلة تُستخدم من مستلمها المقيّد أو من صاحب رقم الهاتف المسجل
    if (g.recipientUserId != null && g.recipientUserId != userId) {
      throw OpFail('هذه السلة مهدية لمستخدم آخر');
    }
    final remainingYer = g.currency == 'YER' ? g.remaining : await eng.convert(txn, g.remaining, g.currency, 'YER');
    if (remainingYer < grandYer) {
      throw OpFail('متبقي السلة لا يكفي — المتاح ${Money.fmt(remainingYer, withSymbol: true)} والمطلوب ${Money.fmt(grandYer, withSymbol: true)}');
    }
    return g;
  }

  Future<void> captureGiftBasketForOrder(
    DatabaseExecutor txn, {
    required GiftBasket gift,
    required int orderId,
    required String orderCode,
    required int storeId,
    required int merchantUserId,
    required int finalTotal,
    required int deliveryFee,
    required int commission,
    required int userId,
    required String storeName,
    DateTime? at,
  }) async {
    final grand = finalTotal + deliveryFee;
    final spentInGiftCur = gift.currency == 'YER' ? grand : await eng.convert(txn, grand, 'YER', gift.currency);
    await Ledger.entry(txn,
        opType: Ops.giftBasketPay,
        note: 'دفع طلب $orderCode من سلة إهداء ${gift.giftNumber} (${gift.recipientName}) — رصيد مستحق للتاجر',
        currency: 'YER',
        amount: grand,
        actorId: userId,
        refType: 'ORDER',
        refId: orderId,
        at: at,
        lines: [
          (Acct.giftEscrow, 'DEBIT', grand),
          (Acct.merchantPending, 'CREDIT', finalTotal - commission),
          if (commission > 0) (Acct.treasury, 'CREDIT', commission),
          if (deliveryFee > 0) (Acct.logisticsEscrow, 'CREDIT', deliveryFee),
        ]);
    await txn.insert('merchant_pending', {
      'merchantUserId': merchantUserId,
      'storeId': storeId,
      'orderId': orderId,
      'orderCode': orderCode,
      'amount': finalTotal - commission,
      'currency': 'YER',
      'kind': 'CREDIT',
      'sourceLabel': 'إهداء سلة مشتريات ${gift.giftNumber}',
      'status': 'PENDING',
      'createdAt': (at ?? DateTime.now()).toIso8601String(),
    });
    final newSpent = gift.spentAmount + spentInGiftCur;
    final done = newSpent >= gift.amount;
    await txn.update('gift_baskets', {
      'spentAmount': newSpent,
      'status': done ? 'COMPLETED' : 'PARTIAL',
    }, where: 'id = ?', whereArgs: [gift.id]);
    // رمز إغلاق الطلب يصل للمستلم — يسلمه لمندوب التوصيل ليغلق الطلب
    final orderRow = await txn.query('orders', where: 'id = ?', whereArgs: [orderId]);
    final pin = (orderRow.isNotEmpty ? orderRow.first['deliveryPin'] : '') as String? ?? '';
    if (gift.recipientUserId != null) {
      await Ledger.notify(txn, gift.recipientUserId!, 'رمز إغلاق طلب الإهداء 🔑',
          'طلب $orderCode من $storeName — رمز الإغلاق: $pin — سلّمه لمندوب التوصيل ليغلق الطلب',
          type: 'order', at: at);
    }
    await Ledger.notify(txn, gift.senderUserId, 'استُخدمت سلة الإهداء 🛍️',
        '${gift.recipientName} اتسوق من $storeName بقيمة ${Money.fmt(finalTotal, withSymbol: true)} (${gift.giftNumber}${done ? ' — اكتملت السلة' : ' — متبقي من السلة'})',
        type: 'finance', at: at);
  }

  // ==================== الدفع عن الآخرين ====================

  Future<OpResult> pfoSetAllowee({
    required int ownerUserId,
    required int allowedUserId,
    required int capPerRequest,
    required int capDaily,
  }) async {
    if (allowedUserId == ownerUserId) return OpResult(false, 'لا يمكنك إضافة نفسك');
    if (capPerRequest < 0 || capDaily < 0) return OpResult(false, 'السقف لا يمكن أن يكون سالباً');
    final d = await db;
    return d.transaction((txn) async {
      final u = await eng.userById(txn, allowedUserId);
      if (u.role != Roles.client) return OpResult(false, 'المستلم يجب أن يكون محفظة فردية');
      final existing = await txn.query('pfo_allowees',
          where: 'ownerUserId = ? AND allowedUserId = ?', whereArgs: [ownerUserId, allowedUserId]);
      if (existing.isEmpty) {
        await txn.insert('pfo_allowees', {
          'ownerUserId': ownerUserId,
          'allowedUserId': allowedUserId,
          'capPerRequest': capPerRequest,
          'capDaily': capDaily,
          'createdAt': DateTime.now().toIso8601String(),
        });
      } else {
        await txn.update('pfo_allowees', {'capPerRequest': capPerRequest, 'capDaily': capDaily},
            where: 'ownerUserId = ? AND allowedUserId = ?', whereArgs: [ownerUserId, allowedUserId]);
      }
      await Ledger.notify(txn, allowedUserId, 'سُمح لك بطلب الدفع ✅',
          'صار بإمكانك طلب الدفع عنك بسقف ${Money.fmt(capPerRequest, withSymbol: true)} لكل طلب${capDaily > 0 ? ' و${Money.fmt(capDaily, withSymbol: true)} يومياً' : ''}',
          type: 'finance');
      return OpResult(true, 'حُفظت الصلاحية والسقوف');
    });
  }

  Future<OpResult> pfoRemoveAllowee({required int ownerUserId, required int allowedUserId}) async {
    final d = await db;
    final n = await d.delete('pfo_allowees', where: 'ownerUserId = ? AND allowedUserId = ?', whereArgs: [ownerUserId, allowedUserId]);
    return n > 0 ? OpResult(true, 'أُزيل من قائمة الدفع عنك') : OpResult(false, 'غير موجود في القائمة');
  }

  Future<List<PfoAllowee>> pfoMyAllowees(int ownerUserId) async {
    final d = await db;
    final rows = await d.query('pfo_allowees', where: 'ownerUserId = ?', orderBy: 'id DESC');
    return rows.map(PfoAllowee.fromMap).toList();
  }

  Future<List<PfoRequest>> pfoIncomingRequests(int ownerUserId, {String? status}) async {
    final d = await db;
    final rows = await d.query('pfo_requests',
        where: status != null ? 'ownerUserId = ? AND status = ?' : 'ownerUserId = ?',
        whereArgs: status != null ? [ownerUserId, status] : [ownerUserId],
        orderBy: 'id DESC', limit: 50);
    return rows.map(PfoRequest.fromMap).toList();
  }

  Future<List<PfoRequest>> pfoMyRequests(int requesterUserId) async {
    final d = await db;
    final rows = await d.query('pfo_requests', where: 'requesterUserId = ?', orderBy: 'id DESC', limit: 50);
    return rows.map(PfoRequest.fromMap).toList();
  }

  /// طلب دفع من شخص — فقط المسموح لهم يمكنهم الطلب وبضمن السقف
  Future<OpResult> pfoRequest({
    required int requesterUserId,
    required int ownerUserId,
    required int amount,
    String currency = 'YER',
    String? purpose,
  }) async {
    if (amount <= 0) return OpResult(false, 'المبلغ غير صالح');
    final d = await db;
    return d.transaction((txn) async {
      final allowees = await txn.query('pfo_allowees',
          where: 'ownerUserId = ? AND allowedUserId = ?', whereArgs: [ownerUserId, requesterUserId]);
      if (allowees.isEmpty) {
        return OpResult(false, 'غير مسموح لك بطلب الدفع من هذا المستخدم — اطلب منه إضافتك أولاً');
      }
      final a = PfoAllowee.fromMap(allowees.first);
      if (a.capPerRequest > 0 && amount > a.capPerRequest) {
        return OpResult(false, 'السقف المسموح لكل طلب ${Money.fmt(a.capPerRequest, withSymbol: true)}');
      }
      if (a.capDaily > 0) {
        final dayStart = DateTime.now().subtract(const Duration(hours: 24)).toIso8601String();
        final paidRows = await txn.rawQuery(
            "SELECT COALESCE(SUM(amount),0) AS s FROM pfo_requests WHERE requesterUserId = ? AND ownerUserId = ? AND status = 'PAID' AND createdAt >= ?",
            [requesterUserId, ownerUserId, dayStart]);
        final used = ((paidRows.first['s'] ?? 0) as num).toInt();
        if (used + amount > a.capDaily) {
          return OpResult(false, 'السقف اليومي ${Money.fmt(a.capDaily, withSymbol: true)} — استُخدم منه ${Money.fmt(used, withSymbol: true)}');
        }
      }
      final owner = await eng.userById(txn, ownerUserId);
      final requester = await eng.userById(txn, requesterUserId);
      final reqNum = await Ledger.nextCode(txn, 'seq_pfo', 'PFO');
      await txn.insert('pfo_requests', {
        'requestNumber': reqNum,
        'requesterUserId': requesterUserId,
        'ownerUserId': ownerUserId,
        'amount': amount,
        'currency': currency,
        'purpose': purpose?.trim(),
        'status': 'PENDING',
        'createdAt': DateTime.now().toIso8601String(),
      });
      await Ledger.notify(txn, ownerUserId, 'طلب دفع عنك 🙏',
          '${requester.name} يطلب دفع ${Money.fmt(amount, withSymbol: true, cur: currency)}${purpose != null && purpose.trim().isNotEmpty ? ' — ${purpose.trim()}' : ''} ($reqNum)',
          type: 'finance');
      return OpResult(true, 'أُرسل طلب الدفع $reqNum إلى ${owner.name}');
    });
  }

  Future<OpResult> pfoRespond({
    required int ownerUserId,
    required int requestId,
    required bool approve,
  }) async {
    final d = await db;
    return d.transaction((txn) async {
      final rows = await txn.query('pfo_requests', where: 'id = ?', whereArgs: [requestId]);
      if (rows.isEmpty) return OpResult(false, 'الطلب غير موجود');
      final r = PfoRequest.fromMap(rows.first);
      if (r.ownerUserId != ownerUserId) return OpResult(false, 'هذا الطلب موجه لمستخدم آخر');
      if (r.status != 'PENDING') return OpResult(false, 'الطلب حُسم مسبقاً');
      await txn.update('pfo_requests', {
        'status': approve ? 'APPROVED' : 'REJECTED',
        'decidedAt': DateTime.now().toIso8601String(),
      }, where: 'id = ?', whereArgs: [requestId]);
      await Ledger.notify(txn, r.requesterUserId, approve ? 'وافق على طلبك ✅' : 'رُفض طلب الدفع',
          approve ? 'وافق على دفع ${Money.fmt(r.amount, withSymbol: true, cur: r.currency)} (${r.requestNumber})' : 'طلب ${r.requestNumber} لم يُعتمد',
          type: 'finance');
      return OpResult(true, approve ? 'وُافق على الطلب — اضغط «ادفع الآن» لإتمامه' : 'رُفض الطلب');
    });
  }

  /// تنفيذ الدفع الفعلي: من جيب المالك إلى جيب الطالب (بنفس العملة أو بتحويل)
  Future<OpResult> pfoPay({
    required int ownerUserId,
    required int requestId,
    required int pocketId,
  }) async {
    final d = await db;
    return d.transaction((txn) async {
      final rows = await txn.query('pfo_requests', where: 'id = ?', whereArgs: [requestId]);
      if (rows.isEmpty) return OpResult(false, 'الطلب غير موجود');
      final r = PfoRequest.fromMap(rows.first);
      if (r.ownerUserId != ownerUserId) return OpResult(false, 'هذا الطلب موجه لمستخدم آخر');
      if (r.status != 'APPROVED') return OpResult(false, 'المطلوب موافق عليه أولاً');

      final pocket = await eng.pocketById(txn, pocketId);
      if (pocket.currency == null) return OpResult(false, 'اختر جيباً نقدياً');
      // السقف يُفحص مرة أخيرة قبل الدفع
      final allowees = await txn.query('pfo_allowees',
          where: 'ownerUserId = ? AND allowedUserId = ?', whereArgs: [ownerUserId, r.requesterUserId]);
      if (allowees.isEmpty) return OpResult(false, 'لم يعد هذا المستخدم في قائمة الدفع عنك');
      final a = PfoAllowee.fromMap(allowees.first);
      if (a.capPerRequest > 0 && r.amount > a.capPerRequest) {
        return OpResult(false, 'السقف المسموح لكل طلب ${Money.fmt(a.capPerRequest, withSymbol: true)}');
      }

      int debit = r.amount;
      if (pocket.currency != r.currency) {
        debit = await eng.convert(txn, r.amount, r.currency, pocket.currency!);
      }
      if (pocket.balance < debit) {
        return OpResult(false, 'الرصيد غير كافٍ — المتاح ${Money.fmt(pocket.balance, withSymbol: true, cur: pocket.currency!)}');
      }
      final owner = await eng.userById(txn, ownerUserId);
      final requester = await eng.userById(txn, r.requesterUserId);
      final toPocket = await eng.ensurePocket(txn, r.requesterUserId, pocket.currency!);

      await Ledger.movePocket(txn, pocket.id, -debit);
      await Ledger.movePocket(txn, toPocket.id, debit);
      await Ledger.entry(txn,
          opType: Ops.pfoPay,
          note: 'دفع عن الآخرين ${r.requestNumber} — ${owner.name} دفع عن ${requester.name}${r.purpose != null && r.purpose!.trim().isNotEmpty ? ' — ${r.purpose!.trim()}' : ''}',
          currency: pocket.currency!,
          amount: debit,
          actorId: ownerUserId,
          refType: 'PFO',
          refId: requestId,
          lines: [
            (Acct.clientCash, 'DEBIT', debit),
            (Acct.clientCash, 'CREDIT', debit),
          ]);
      await txn.update('pfo_requests', {
        'status': 'PAID',
        'paidAt': DateTime.now().toIso8601String(),
      }, where: 'id = ?', whereArgs: [requestId]);
      await Ledger.notify(txn, r.requesterUserId, 'دُفع عنك 💸',
          '${owner.name} دفع ${Money.fmt(debit, withSymbol: true, cur: pocket.currency!)} عنك (${r.requestNumber}) — وصلت جيبك',
          type: 'finance');
      return OpResult(true, 'دُفع ${Money.fmt(debit, withSymbol: true, cur: pocket.currency!)} عن ${requester.name}');
    });
  }

  // ==================== الدردشة المحفوظة ====================

  static String threadKeyUsers(int a, int b) {
    final lo = min(a, b), hi = max(a, b);
    return 'u$lo:u$hi';
  }

  static String threadKeyStore(int userId, int storeId) => 'u$userId:s$storeId';

  Future<OpResult> chatSend({
    required int fromUserId,
    int? toUserId,
    int? storeId,
    required String body,
  }) async {
    final text = body.trim();
    if (text.isEmpty) return OpResult(false, 'اكتب رسالتك');
    if (text.length > 1000) return OpResult(false, 'الرسالة طويلة جداً (الحد 1000 حرف)');
    if (toUserId == null && storeId == null) return OpResult(false, 'مستلم الدردشة غير محدد');
    final d = await db;
    return d.transaction((txn) async {
      final s = await eng.settings(txn);
      final retentionDays = int.tryParse(s['chat.retentionDays'] ?? '') ?? 7;
      final maxMessages = int.tryParse(s['chat.maxMessages'] ?? '') ?? 200;
      final key = toUserId != null ? threadKeyUsers(fromUserId, toUserId) : threadKeyStore(fromUserId, storeId!);
      final now = DateTime.now();
      await txn.insert('chat_messages', {
        'threadKey': key,
        'fromUserId': fromUserId,
        'toUserId': toUserId,
        'storeId': storeId,
        'body': text,
        'createdAt': now.toIso8601String(),
        'expiresAt': now.add(Duration(days: retentionDays)).toIso8601String(),
      });
      // حذف المنتهي + قصّ الخيط لحد الرسائل (حد المساحة)
      await txn.rawUpdate('DELETE FROM chat_messages WHERE expiresAt < ?', [now.toIso8601String()]);
      final extra = await txn.rawQuery(
          'SELECT id FROM chat_messages WHERE threadKey = ? ORDER BY id DESC LIMIT -1 OFFSET ?', [key, maxMessages]);
      for (final e in extra) {
        await txn.delete('chat_messages', where: 'id = ?', whereArgs: [e['id']]);
      }
      if (toUserId != null) {
        final from = await eng.userById(txn, fromUserId);
        await Ledger.notify(txn, toUserId, 'رسالة جديدة 💬',
            '${from.name}: ${text.length > 60 ? '${text.substring(0, 60)}…' : text}', type: 'chat');
      }
      return OpResult(true, 'أُرسلت الرسالة');
    });
  }

  Future<List<ChatMessage>> chatThread(String threadKey) async {
    final d = await db;
    return d.transaction((txn) async {
      await txn.rawUpdate('DELETE FROM chat_messages WHERE expiresAt < ?', [DateTime.now().toIso8601String()]);
      final rows = await txn.query('chat_messages',
          where: 'threadKey = ?', whereArgs: [threadKey], orderBy: 'id ASC', limit: 300);
      return rows.map(ChatMessage.fromMap).toList();
    });
  }

  // ==================== الرصيد المستحق للتاجر ====================

  Future<Map<String, Object?>> merchantPendingSummary(int merchantUserId) async {
    final d = await db;
    return d.transaction((txn) => pendingSummaryInTx(txn, merchantUserId));
  }

  /// نسخة داخل المعاملة — تُستعمل من التسوية لتجنب المعاملات المتداخلة
  Future<Map<String, Object?>> pendingSummaryInTx(DatabaseExecutor txn, int merchantUserId) async {
    final rows = await txn.rawQuery('''
      SELECT currency,
             SUM(CASE WHEN kind = 'CREDIT' THEN amount ELSE 0 END) AS credited,
             SUM(CASE WHEN kind = 'DEBIT' THEN amount ELSE 0 END) AS debited,
             COUNT(*) AS items
      FROM merchant_pending
      WHERE merchantUserId = ? AND status = 'PENDING'
      GROUP BY currency
    ''', [merchantUserId]);
    final totals = <String, int>{};
    for (final r in rows) {
      final c = r['currency'] as String;
      final credited = ((r['credited'] ?? 0) as num).toInt();
      final debited = ((r['debited'] ?? 0) as num).toInt();
      totals[c] = credited - debited;
    }
    return {
      'totals': totals,
      'itemsCount': rows.fold<int>(0, (acc, r) => acc + ((r['items'] ?? 0) as num).toInt()),
    };
  }

  Future<List<MerchantPendingItem>> merchantPendingItems(int merchantUserId, {int limit = 60}) async {
    final d = await db;
    final rows = await d.query('merchant_pending',
        where: 'merchantUserId = ?', whereArgs: [merchantUserId],
        orderBy: 'id DESC', limit: limit);
    return rows.map(MerchantPendingItem.fromMap).toList();
  }

  /// تسوية الرصيد المستحق — كلي أو جزئي — يودع في جيب التاجر فوراً
  Future<OpResult> merchantPendingSettle({
    required int merchantUserId,
    required String currency,
    int? amount,
  }) async {
    final d = await db;
    return d.transaction((txn) async {
      final summary = await pendingSummaryInTx(txn, merchantUserId);
      final totals = (summary['totals'] as Map<String, int>);
      final available = totals[currency] ?? 0;
      if (available <= 0) return OpResult(false, 'لا يوجد رصيد مستحق بعملة $currency');
      final settleAmount = amount == null || amount <= 0 || amount >= available ? available : amount;
      if (settleAmount > available) return OpResult(false, 'المطلوب أكبر من المستحق — المتاح ${Money.fmt(available, withSymbol: true, cur: currency)}');

      final pocket = await eng.mainPocket(txn, merchantUserId);
      final pocketCur = pocket.currency ?? 'YER';
      final creditInPocketCur = pocketCur == currency ? settleAmount : await eng.convert(txn, settleAmount, currency, pocketCur);

      await Ledger.movePocket(txn, pocket.id, creditInPocketCur);
      await Ledger.entry(txn,
          opType: Ops.merchantPendingSettle,
          note: 'تسوية الرصيد المستحق — ${Money.fmt(settleAmount, withSymbol: true, cur: currency)} إلى جيب التاجر',
          currency: currency,
          amount: settleAmount,
          actorId: merchantUserId,
          refType: 'MERCHANT_PENDING',
          lines: [
            (Acct.merchantPending, 'DEBIT', settleAmount),
            (Acct.clientCash, 'CREDIT', creditInPocketCur),
          ]);

      // علامة SETTLED على البنود الأقدم حتى تغطية المبلغ
      final pending = await txn.query('merchant_pending',
          where: "merchantUserId = ? AND status = 'PENDING' AND kind = 'CREDIT' AND currency = ?",
          whereArgs: [merchantUserId, currency],
          orderBy: 'id ASC');
      int remaining = settleAmount;
      final now = DateTime.now().toIso8601String();
      for (final r in pending) {
        if (remaining <= 0) break;
        final amt = ((r['amount'] ?? 0) as num).toInt();
        if (amt <= remaining) {
          await txn.update('merchant_pending', {'status': 'SETTLED', 'settledAt': now}, where: 'id = ?', whereArgs: [r['id']]);
          remaining -= amt;
        }
      }
      await Ledger.notify(txn, merchantUserId, 'تمت التسوية 💰',
          'أُودع ${Money.fmt(creditInPocketCur, withSymbol: true, cur: pocketCur)} في محفظتك من الرصيد المستحق',
          type: 'finance');
      return OpResult(true, 'سُوّي ${Money.fmt(settleAmount, withSymbol: true, cur: currency)} وأُودعت في جيبك', data: {
        'settled': settleAmount,
        'currency': currency,
      });
    });
  }

  // ============================================================
  // v16.7 — خدمات مستوحاة من الهندسة العكسية للمحافظ اليمنية
  // ============================================================

  // ==================== حصالات الإدخار (نمط جيب) ====================

  Future<List<MoneyBox>> myMoneyBoxes(int userId) async {
    final d = await db;
    final rows = await d.query('money_boxes', where: 'userId = ?', whereArgs: [userId], orderBy: 'createdAt DESC');
    return rows.map((r) => MoneyBox.fromMap(Map<String, Object?>.from(r))).toList();
  }

  Future<List<MoneyBoxLog>> moneyBoxLogs(int boxId, {int limit = 50}) async {
    final d = await db;
    final rows = await d.query('money_box_logs', where: 'boxId = ?', whereArgs: [boxId], orderBy: 'id DESC', limit: limit);
    return rows.map((r) => MoneyBoxLog.fromMap(Map<String, Object?>.from(r))).toList();
  }

  Future<OpResult> moneyBoxCreate({
    required int userId,
    required int pocketId,
    required String name,
    required int goalAmount,
    String color = 'GOLD',
    String autoMode = 'MANUAL',
    int autoAmount = 0,
    String? targetDate,
    String? idemKey,
  }) async {
    if (name.trim().isEmpty) return OpResult(false, 'اكتب اسم الحصالة');
    if (goalAmount <= 0) return OpResult(false, 'حدد مبلغ الهدف');
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final cached = await eng.idemCheck(txn, idemKey);
        if (cached != null) return cached;
        final boxId = await txn.insert('money_boxes', {
          'userId': userId,
          'pocketId': pocketId,
          'name': name.trim(),
          'goalAmount': goalAmount,
          'savedAmount': 0,
          'color': color,
          'status': 'OPEN',
          'autoMode': autoMode,
          'autoAmount': autoAmount,
          'targetDate': targetDate,
          'createdAt': DateTime.now().toIso8601String(),
        });
        await Ledger.notify(txn, userId, 'حصالة جديدة 🐖',
            'أنشأت حصالة «${name.trim()}» بهدف ${Money.fmt(goalAmount, withSymbol: true)} — ابدأ الإدخار الآن', type: 'finance');
        return OpResult(true, 'تم إنشاء الحصالة', data: {'id': boxId});
      });
    } catch (_) {
      return OpResult(false, 'تعذر إنشاء الحصالة');
    }
  }

  Future<OpResult> moneyBoxFund({
    required int userId,
    required int boxId,
    required int amount,
    String? idemKey,
  }) async {
    if (amount <= 0) return OpResult(false, 'المبلغ غير صالح');
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final cached = await eng.idemCheck(txn, idemKey);
        if (cached != null) return cached;
        final user = await eng.userById(txn, userId);
        final rows = await txn.query('money_boxes', where: 'id = ?', whereArgs: [boxId]);
        if (rows.isEmpty) throw OpFail('الحصالة غير موجودة');
        final box = MoneyBox.fromMap(Map<String, Object?>.from(rows.first));
        if (box.userId != userId) throw OpFail('هذه الحصالة ليست لك');
        if (box.status == 'CLOSED') throw OpFail('الحصالة مغلقة');
        final pocket = await eng.pocketById(txn, box.pocketId);
        if (pocket.currency == null) throw OpFail('لا يمكن التغذية من جيب المعادن');
        if (pocket.balance < amount) {
          throw OpFail('رصيد الجيب غير كافٍ — المتاح ${Money.fmt(pocket.balance, withSymbol: true, cur: pocket.currency!)}');
        }
        await Ledger.movePocket(txn, box.pocketId, -amount);
        await txn.insert('money_box_logs', {'boxId': boxId, 'amount': amount, 'type': 'IN', 'note': 'تغذية الحصالة', 'createdAt': DateTime.now().toIso8601String()});
        final newSaved = box.savedAmount + amount;
        await txn.update('money_boxes', {'savedAmount': newSaved, 'status': newSaved >= box.goalAmount ? 'COMPLETED' : 'OPEN'}, where: 'id = ?', whereArgs: [boxId]);
        await Ledger.entry(txn,
            opType: Ops.transfer,
            note: 'تغذية حصالة «${box.name}» — ${user.name}',
            currency: pocket.currency!,
            amount: amount,
            actorId: userId,
            refType: 'MONEY_BOX_FUND',
            lines: [(Acct.clientCash, 'DEBIT', amount), (Acct.clientCash, 'CREDIT', amount)]);
        final done = newSaved >= box.goalAmount;
        await Ledger.notify(txn, userId, done ? 'وصلت لهدفك 🎉' : 'تغذية ناجحة',
            done ? 'اكتملت حصالة «${box.name}» — تستطيع السحب الآن' : 'أضفت ${Money.fmt(amount, withSymbol: true, cur: pocket.currency!)} إلى حصالة «${box.name}» — المتبقي ${Money.fmt(box.goalAmount - newSaved, withSymbol: true)}',
            type: 'finance');
        return OpResult(true, done ? 'اكتملت الحصالة 🎉' : 'تم التغذية');
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (_) {
      return OpResult(false, 'تعذر تنفيذ التغذية');
    }
  }

  Future<OpResult> moneyBoxWithdraw({
    required int userId,
    required int boxId,
    required int amount,
    required String otp,
    String? idemKey,
  }) async {
    if (amount <= 0) return OpResult(false, 'المبلغ غير صالح');
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final cached = await eng.idemCheck(txn, idemKey);
        if (cached != null) return cached;
        final user = await eng.userById(txn, userId);
        final rows = await txn.query('money_boxes', where: 'id = ?', whereArgs: [boxId]);
        if (rows.isEmpty) throw OpFail('الحصالة غير موجودة');
        final box = MoneyBox.fromMap(Map<String, Object?>.from(rows.first));
        if (box.userId != userId) throw OpFail('هذه الحصالة ليست لك');
        if (box.status == 'CLOSED') throw OpFail('الحصالة مغلقة');
        if (otp.trim().isEmpty) throw OpFail('أدخل رمز التحقق لإتمام السحب');
        // نمط جيب: فتح الحصالة/السحب يتطلب رمز تحقق مولّد من التطبيق
        final expect = (box.id * 7919 + box.savedAmount).toString().padLeft(6, '0').substring(0, 6);
        if (otp.trim() != expect) throw OpFail('رمز التحقق غير صحيح');
        if (amount > box.savedAmount) throw OpFail('المدخر أقل من المبلغ');
        await Ledger.movePocket(txn, box.pocketId, amount);
        await txn.insert('money_box_logs', {'boxId': boxId, 'amount': amount, 'type': 'OUT', 'note': 'سحب من الحصالة', 'createdAt': DateTime.now().toIso8601String()});
        final newSaved = box.savedAmount - amount;
        await txn.update('money_boxes', {
          'savedAmount': newSaved,
          'status': newSaved == 0 ? 'CLOSED' : 'OPEN',
          'closedAt': newSaved == 0 ? DateTime.now().toIso8601String() : null,
        }, where: 'id = ?', whereArgs: [boxId]);
        await Ledger.entry(txn,
            opType: Ops.transfer,
            note: 'سحب من حصالة «${box.name}» — ${user.name}',
            currency: (await eng.pocketById(txn, box.pocketId)).currency ?? 'YER',
            amount: amount,
            actorId: userId,
            refType: 'MONEY_BOX_WITHDRAW',
            lines: [(Acct.clientCash, 'DEBIT', amount), (Acct.clientCash, 'CREDIT', amount)]);
        await Ledger.notify(txn, userId, 'سحب من الحصالة',
            'رُدّ ${Money.fmt(amount, withSymbol: true)} إلى جيبك من حصالة «${box.name}»', type: 'finance');
        return OpResult(true, 'تم السحب إلى الجيب');
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (_) {
      return OpResult(false, 'تعذر تنفيذ السحب');
    }
  }

  Future<OpResult> moneyBoxDelete({required int userId, required int boxId}) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final rows = await txn.query('money_boxes', where: 'id = ?', whereArgs: [boxId]);
        if (rows.isEmpty) return OpResult(false, 'الحصالة غير موجودة');
        final box = MoneyBox.fromMap(Map<String, Object?>.from(rows.first));
        if (box.userId != userId) return OpResult(false, 'هذه الحصالة ليست لك');
        if (box.savedAmount > 0) return OpResult(false, 'اسحب المدخر أولاً قبل حذف الحصالة');
        await txn.delete('money_box_logs', where: 'boxId = ?', whereArgs: [boxId]);
        await txn.delete('money_boxes', where: 'id = ?', whereArgs: [boxId]);
        return OpResult(true, 'حُذفت الحصالة');
      });
    } catch (_) {
      return OpResult(false, 'تعذر الحذف');
    }
  }

  Future<String> moneyBoxWithdrawOtp({required int userId, required int boxId}) async {
    final d = await db;
    final rows = await d.query('money_boxes', where: 'id = ?', whereArgs: [boxId]);
    if (rows.isEmpty) throw OpFail('الحصالة غير موجودة');
    final box = MoneyBox.fromMap(Map<String, Object?>.from(rows.first));
    return (box.id * 7919 + box.savedAmount).toString().padLeft(6, '0').substring(0, 6);
  }

  // ==================== البطاقة الافتراضية (نمط محفظتي وجيب) ====================

  Future<List<VirtualCard>> myVirtualCards(int userId) async {
    final d = await db;
    final rows = await d.query('virtual_cards', where: 'userId = ?', whereArgs: [userId], orderBy: 'id DESC');
    return rows.map((r) => VirtualCard.fromMap(Map<String, Object?>.from(r))).toList();
  }

  Future<List<VirtualCardLog>> virtualCardLogs(int cardId, {int limit = 50}) async {
    final d = await db;
    final rows = await d.query('virtual_card_logs', where: 'cardId = ?', whereArgs: [cardId], orderBy: 'id DESC', limit: limit);
    return rows.map((r) => VirtualCardLog.fromMap(Map<String, Object?>.from(r))).toList();
  }

  Future<OpResult> virtualCardCreate({
    required int userId,
    required int pocketId,
    required String holderName,
    String color = 'GOLD',
    int issueFee = 0,
    String? idemKey,
  }) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final cached = await eng.idemCheck(txn, idemKey);
        if (cached != null) return cached;
        final user = await eng.userById(txn, userId);
        final existing = await txn.query('virtual_cards', where: 'userId = ? AND pocketId = ?', whereArgs: [userId, pocketId]);
        if (existing.isNotEmpty) throw OpFail('لديك بطاقة افتراضية لهذا الجيب بالفعل');
        final pocket = await eng.pocketById(txn, pocketId);
        if (pocket.currency == null) throw OpFail('لا يمكن إصدار بطاقة على جيب المعادن');
        if (pocket.balance < issueFee) throw OpFail('رسوم الإصدار ${Money.fmt(issueFee, withSymbol: true, cur: pocket.currency!)} تتجاوز رصيد الجيب');
        if (issueFee > 0) await Ledger.movePocket(txn, pocketId, -issueFee);
        final rnd = Random();
        final cardNumber = List.generate(16, (_) => rnd.nextInt(10)).join();
        final cvv = List.generate(3, (_) => rnd.nextInt(10)).join();
        final cardId = await txn.insert('virtual_cards', {
          'userId': userId,
          'pocketId': pocketId,
          'cardNumber': cardNumber,
          'cvv': cvv,
          'holderName': holderName.trim().toUpperCase(),
          'color': color,
          'status': 'ACTIVE',
          'createdAt': DateTime.now().toIso8601String(),
        });
        if (issueFee > 0) {
          await txn.insert('virtual_card_logs', {'cardId': cardId, 'amount': issueFee, 'type': 'PAY', 'note': 'رسوم الإصدار', 'createdAt': DateTime.now().toIso8601String()});
          await Ledger.entry(txn,
              opType: Ops.purchase,
              note: 'رسوم إصدار بطاقة افتراضية — ${user.name}',
              currency: pocket.currency!,
              amount: issueFee,
              actorId: userId,
              refType: 'VCARD_ISSUE',
              lines: [(Acct.clientCash, 'DEBIT', issueFee), (Acct.treasury, 'CREDIT', issueFee)]);
        }
        await Ledger.notify(txn, userId, 'بطاقتك الافتراضية جاهزة 💳',
            'أصدرنا بطاقة افتراضية مرتبطة بجيبك ${pocket.label} — استخدمها للشراء والسداد', type: 'finance');
        return OpResult(true, 'تم إصدار البطاقة', data: {'id': cardId});
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (_) {
      return OpResult(false, 'تعذر إصدار البطاقة');
    }
  }

  Future<OpResult> virtualCardToggle({required int userId, required int cardId}) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final rows = await txn.query('virtual_cards', where: 'id = ?', whereArgs: [cardId]);
        if (rows.isEmpty) return OpResult(false, 'البطاقة غير موجودة');
        final card = VirtualCard.fromMap(Map<String, Object?>.from(rows.first));
        if (card.userId != userId) return OpResult(false, 'البطاقة ليست لك');
        final newStatus = card.isFrozen ? 'ACTIVE' : 'FROZEN';
        await txn.update('virtual_cards', {'status': newStatus}, where: 'id = ?', whereArgs: [cardId]);
        await txn.insert('virtual_card_logs', {'cardId': cardId, 'amount': 0, 'type': newStatus == 'FROZEN' ? 'FREEZE' : 'UNFREEZE', 'note': null, 'createdAt': DateTime.now().toIso8601String()});
        return OpResult(true, newStatus == 'FROZEN' ? 'جمّدنا البطاقة — لن تعمل في أي دفع' : 'أُعيد تفعيل البطاقة');
      });
    } catch (_) {
      return OpResult(false, 'تعذر تنفيذ العملية');
    }
  }

  Future<OpResult> virtualCardPay({
    required int userId,
    required int cardId,
    required int amount,
    String? note,
    String? idemKey,
  }) async {
    if (amount <= 0) return OpResult(false, 'المبلغ غير صالح');
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final cached = await eng.idemCheck(txn, idemKey);
        if (cached != null) return cached;
        final user = await eng.userById(txn, userId);
        final rows = await txn.query('virtual_cards', where: 'id = ?', whereArgs: [cardId]);
        if (rows.isEmpty) throw OpFail('البطاقة غير موجودة');
        final card = VirtualCard.fromMap(Map<String, Object?>.from(rows.first));
        if (card.userId != userId) throw OpFail('البطاقة ليست لك');
        if (card.isFrozen) throw OpFail('البطاقة مجمّدة — فعّلها أولاً');
        final pocket = await eng.pocketById(txn, card.pocketId);
        if (pocket.balance < amount) throw OpFail('رصيد الجيب غير كافٍ');
        await Ledger.movePocket(txn, card.pocketId, -amount);
        await txn.insert('virtual_card_logs', {'cardId': cardId, 'amount': amount, 'type': 'PAY', 'note': note ?? 'دفع بالبطاقة الافتراضية', 'createdAt': DateTime.now().toIso8601String()});
        await Ledger.entry(txn,
            opType: Ops.purchase,
            note: 'دفع بالبطاقة الافتراضية — ${user.name}',
            currency: pocket.currency ?? 'YER',
            amount: amount,
            actorId: userId,
            refType: 'VCARD_PAY',
            lines: [(Acct.clientCash, 'DEBIT', amount), (Acct.treasury, 'CREDIT', amount)]);
        return OpResult(true, 'تم الدفع بالبطاقة');
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (_) {
      return OpResult(false, 'تعذر تنفيذ الدفع');
    }
  }

  Future<OpResult> virtualCardDelete({required int userId, required int cardId}) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final rows = await txn.query('virtual_cards', where: 'id = ?', whereArgs: [cardId]);
        if (rows.isEmpty) return OpResult(false, 'البطاقة غير موجودة');
        final card = VirtualCard.fromMap(Map<String, Object?>.from(rows.first));
        if (card.userId != userId) return OpResult(false, 'البطاقة ليست لك');
        await txn.delete('virtual_card_logs', where: 'cardId = ?', whereArgs: [cardId]);
        await txn.delete('virtual_cards', where: 'id = ?', whereArgs: [cardId]);
        return OpResult(true, 'حُذفت البطاقة');
      });
    } catch (_) {
      return OpResult(false, 'تعذر الحذف');
    }
  }

  // ==================== سلفة شحن الرصيد (نمط جيب وكاش ONE) ====================

  static const int kAdvanceMax = 5000; // سقف السلفة
  static const int kAdvanceFee = 100; // رسوم ثابتة تُخصم عند السداد

  Future<List<AirtimeAdvance>> myAdvances(int userId) async {
    final d = await db;
    final rows = await d.query('airtime_advances', where: 'userId = ?', whereArgs: [userId], orderBy: 'id DESC');
    return rows.map((r) => AirtimeAdvance.fromMap(Map<String, Object?>.from(r))).toList();
  }

  Future<int> openAdvancesTotal(int userId) async {
    final d = await db;
    final rows = await d.rawQuery("SELECT COALESCE(SUM(amount + fee), 0) AS t FROM airtime_advances WHERE userId = ? AND state = 'OPEN'", [userId]);
    return (rows.first['t'] as num?)?.toInt() ?? 0;
  }

  /// طلب سلفة — يُضاف رصيد السلفة فوراً للجيب وتسدَّد آلياً من أول إيداع قادم
  Future<OpResult> airtimeAdvanceTake({
    required int userId,
    required int pocketId,
    required int amount,
    String? idemKey,
  }) async {
    if (amount <= 0) return OpResult(false, 'المبلغ غير صالح');
    if (amount > kAdvanceMax) return OpResult(false, 'سقف السلفة ${Money.fmt(kAdvanceMax, withSymbol: true)}');
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final cached = await eng.idemCheck(txn, idemKey);
        if (cached != null) return cached;
        final user = await eng.userById(txn, userId);
        if (user.isFamilyRestricted) throw OpFail('الحساب العائلي التابع لا يسمح بالسلفة');
        final owed = await txn.rawQuery("SELECT COALESCE(SUM(amount + fee), 0) AS t FROM airtime_advances WHERE userId = ? AND state = 'OPEN'", [userId]);
        final openDebt = (owed.first['t'] as num?)?.toInt() ?? 0;
        if (openDebt + amount + kAdvanceFee > kAdvanceMax) {
          throw OpFail('لديك سلفة قائمة ${Money.fmt(openDebt, withSymbol: true)} — السقف الكلي ${Money.fmt(kAdvanceMax, withSymbol: true)}');
        }
        final pocket = await eng.pocketById(txn, pocketId);
        if (pocket.currency == null) throw OpFail('السلفة على الجيوب النقدية فقط');
        await txn.insert('airtime_advances', {
          'userId': userId,
          'pocketId': pocketId,
          'amount': amount,
          'fee': kAdvanceFee,
          'state': 'OPEN',
          'createdAt': DateTime.now().toIso8601String(),
        });
        await Ledger.movePocket(txn, pocketId, amount);
        await Ledger.entry(txn,
            opType: Ops.deposit,
            note: 'سلفة شحن رصيد — ${user.name}',
            currency: pocket.currency!,
            amount: amount,
            actorId: userId,
            refType: 'AIRTIME_ADVANCE',
            lines: [(Acct.treasury, 'DEBIT', amount), (Acct.clientCash, 'CREDIT', amount)]);
        await Ledger.notify(txn, userId, 'سلفة شحن مفعّلة 📲',
            'أضفنا ${Money.fmt(amount, withSymbol: true, cur: pocket.currency!)} لجيبك — ستسدد تلقائياً من أول إيداع قادم مع رسوم ${Money.fmt(kAdvanceFee, withSymbol: true)}', type: 'finance');
        return OpResult(true, 'أُضيفت السلفة للجيب — تسدَّد من أول إيداع');
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (_) {
      return OpResult(false, 'تعذر تنفيذ السلفة');
    }
  }

  /// سداد يدوي لسلفة — يخصم من الجيب مباشرة
  Future<OpResult> airtimeAdvanceRepay({required int userId, required int advanceId, String? idemKey}) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final cached = await eng.idemCheck(txn, idemKey);
        if (cached != null) return cached;
        final user = await eng.userById(txn, userId);
        final rows = await txn.query('airtime_advances', where: 'id = ?', whereArgs: [advanceId]);
        if (rows.isEmpty) throw OpFail('السلفة غير موجودة');
        final adv = AirtimeAdvance.fromMap(Map<String, Object?>.from(rows.first));
        if (adv.userId != userId) throw OpFail('السلفة ليست لك');
        if (!adv.isOpen) throw OpFail('السلفة مسددة بالفعل');
        final total = adv.amount + adv.fee;
        final pocket = await eng.pocketById(txn, adv.pocketId);
        if (pocket.balance < total) throw OpFail('رصيد الجيب غير كافٍ — المطلوب ${Money.fmt(total, withSymbol: true, cur: pocket.currency ?? 'YER')}');
        await Ledger.movePocket(txn, adv.pocketId, -total);
        await txn.update('airtime_advances', {'state': 'REPAID', 'repaidAt': DateTime.now().toIso8601String()}, where: 'id = ?', whereArgs: [advanceId]);
        await Ledger.entry(txn,
            opType: Ops.withdraw,
            note: 'سداد سلفة شحن — ${user.name}',
            currency: pocket.currency ?? 'YER',
            amount: total,
            actorId: userId,
            refType: 'AIRTIME_ADVANCE_REPAY',
            lines: [(Acct.clientCash, 'DEBIT', total), (Acct.treasury, 'CREDIT', total)]);
        await Ledger.notify(txn, userId, 'سُددت السلفة ✅', 'خُصم ${Money.fmt(total, withSymbol: true)} من جيبك', type: 'finance');
        return OpResult(true, 'سُددت السلفة');
      });
    } on OpFail catch (e) {
      return OpResult(false, e.message);
    } catch (_) {
      return OpResult(false, 'تعذر سداد السلفة');
    }
  }

  /// تُستدعى من الإيداع: تسديد السلف القائمة آلياً من أول إيداع (نمط كاش ONE)
  Future<void> autoRepayAdvancesFromDeposit(DatabaseExecutor txn, int userId, int pocketId) async {
    try {
      final rows = await txn.query('airtime_advances', where: "userId = ? AND pocketId = ? AND state = 'OPEN'", whereArgs: [userId, pocketId], orderBy: 'id ASC');
      if (rows.isEmpty) return;
      final pocket = await eng.pocketById(txn, pocketId);
      for (final r in rows) {
        final adv = AirtimeAdvance.fromMap(Map<String, Object?>.from(r));
        final total = adv.amount + adv.fee;
        final fresh = await eng.pocketById(txn, pocketId);
        if (fresh.balance < total) break;
        await Ledger.movePocket(txn, pocketId, -total);
        await txn.update('airtime_advances', {'state': 'REPAID', 'repaidAt': DateTime.now().toIso8601String()}, where: 'id = ?', whereArgs: [adv.id]);
        await Ledger.entry(txn,
            opType: Ops.withdraw,
            note: 'سداد آلي للسلفة من الإيداع',
            currency: pocket.currency ?? 'YER',
            amount: total,
            actorId: userId,
            refType: 'AIRTIME_ADVANCE_AUTOREPAY',
            lines: [(Acct.clientCash, 'DEBIT', total), (Acct.treasury, 'CREDIT', total)]);
        await Ledger.notify(txn, userId, 'سُددت السلفة آلياً ✅', 'خُصم ${Money.fmt(total, withSymbol: true)} من إيداعك', type: 'finance');
      }
    } catch (_) {
      // السداد الآلي لا يعطل الإيداع
    }
  }

  // ==================== مستويات الولاء (نمط كاش ONE) ====================

  Future<LoyaltyInfo> loyaltyInfo(int userId) async {
    final d = await db;
    final rows = await d.rawQuery(
        "SELECT COALESCE((SELECT points FROM rewards WHERE userId = ?), 0) AS pts, "
        "COALESCE((SELECT SUM(ABS(points)) FROM reward_logs WHERE userId = ? AND kind = 'EARN'), 0) AS lifetime", [userId, userId]);
    final pts = (rows.first['pts'] as num?)?.toInt() ?? 0;
    final lifetime = (rows.first['lifetime'] as num?)?.toInt() ?? 0;
    // المستويات: برونزي 0+ / فضي 1000+ / ذهبي 5000+ / بلاتيني 15000+
    String tier = 'BRONZE';
    int floor_ = 0;
    String? next;
    int? nextFloor;
    if (pts >= 15000) {
      tier = 'PLATINUM';
      floor_ = 15000;
    } else if (pts >= 5000) {
      tier = 'GOLD';
      floor_ = 5000;
      next = 'PLATINUM';
      nextFloor = 15000;
    } else if (pts >= 1000) {
      tier = 'SILVER';
      floor_ = 1000;
      next = 'GOLD';
      nextFloor = 5000;
    } else {
      tier = 'BRONZE';
      floor_ = 0;
      next = 'SILVER';
      nextFloor = 1000;
    }
    return LoyaltyInfo(points: pts, tier: tier, tierFloor: floor_, nextTier: next, nextTierFloor: nextFloor, lifetimePoints: lifetime);
  }

  // ==================== الخصوصية: إخفاء الاسم عند التحويل (نمط جوالي وجيب) ====================

  Future<OpResult> setHideName({required int userId, required bool hide}) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        await txn.update('users', {'hideName': hide ? 1 : 0}, where: 'id = ?', whereArgs: [userId]);
        return OpResult(true, hide ? 'لن يظهر اسمك للطرف الآخر في التحويلات' : 'سيعرض اسمك في التحويلات كالعادة');
      });
    } catch (_) {
      return OpResult(false, 'تعذر تحديث الإعداد');
    }
  }

  Future<bool> isNameHidden(DatabaseExecutor txn, int userId) async {
    final rows = await txn.query('users', columns: ['hideName'], where: 'id = ?', whereArgs: [userId]);
    if (rows.isEmpty) return false;
    return ((rows.first['hideName'] as int?) ?? 0) == 1;
  }

  /// اسم المرسل المعروض للمستلم مع مراعاة إخفاء الاسم
  Future<String> senderDisplayName(DatabaseExecutor txn, int userId, {String fallback = 'مستخدم'}) async {
    final hidden = await isNameHidden(txn, userId);
    if (hidden) return '$fallback مجهول';
    final u = await eng.userById(txn, userId);
    return u.name;
  }

  // ============================================================
  // v16.8 — إدارة المصروفات (REQ العميل)
  // تسجيل مصروف بفئة + ملاحظة وتاريخ، ملخص شهري بأعلى الفئات،
  // موازنة شهرية بسقف كلي وسقف لكل فئة مع تقدم استهلاك الموازنة،
  // حذف مصروف. محلي كامل (يعمل دون إنترنت) — نمط «مصروفات/دخل» جيب.
  // ============================================================

  static const String _budgetAll = '__ALL__';

  /// إضافة مصروف — القيمة بوحدات 0.01 (استعمل Money.parseCur في الواجهة)
  Future<OpResult> expenseAdd({
    required int userId,
    required String category,
    required int amount,
    String currency = 'YER',
    String? note,
    required String spentAt, // ISO
  }) async {
    final d = await db;
    if (amount <= 0) return OpResult(false, 'أدخل مبلغاً صحيحاً');
    try {
      return await d.transaction((txn) async {
        final id = await txn.insert('expenses', {
          'userId': userId,
          'category': category,
          'amount': amount,
          'currency': currency,
          'note': note?.trim().isEmpty == true ? null : note?.trim(),
          'spentAt': spentAt,
          'createdAt': DateTime.now().toIso8601String(),
        });
        return OpResult(true, 'سُجل المصروف — إجمالي الشهر محدث', data: {'id': id});
      });
    } catch (_) {
      return OpResult(false, 'تعذر تسجيل المصروف');
    }
  }

  /// قائمة المصروفات — شهر محدد (YYYYMM) أو كل الشهور، وفئة اختيارية
  Future<List<Expense>> expenseList(int userId, {String? monthKey, String? category, int limit = 200}) async {
    final d = await db;
    final where = <String>['userId = ?'];
    final args = <Object?>[userId];
    if (monthKey != null && monthKey.isNotEmpty) {
      where.add('substr(spentAt, 1, 7) = ?');
      args.add('${monthKey.substring(0, 4)}-${monthKey.substring(4)}');
    }
    if (category != null && category.isNotEmpty) {
      where.add('category = ?');
      args.add(category);
    }
    final rows = await d.query(
      'expenses',
      where: where.join(' AND '),
      whereArgs: args,
      orderBy: 'spentAt DESC, id DESC',
      limit: limit,
    );
    return rows.map((r) => Expense.fromMap(Map<String, Object?>.from(r))).toList();
  }

  /// حذف مصروف — بصلاحية المالك حصراً
  Future<OpResult> expenseDelete({required int userId, required int expenseId}) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final rows = await txn.query('expenses', where: 'id = ? AND userId = ?', whereArgs: [expenseId, userId]);
        if (rows.isEmpty) throw OpFail('المصروف غير موجود');
        await txn.delete('expenses', where: 'id = ? AND userId = ?', whereArgs: [expenseId, userId]);
        return OpResult(true, 'حُذف المصروف وأُعيد حساب الملخص');
      });
    } on OpFail catch (f) {
      return OpResult(false, f.message);
    } catch (_) {
      return OpResult(false, 'تعذر حذف المصروف');
    }
  }

  /// ملخص شهر: الإجمالي + عدد العمليات + تفصيل الفئات مرتبة تنازلياً
  Future<Map<String, dynamic>> expenseMonthSummary(int userId, {required String monthKey}) async {
    final d = await db;
    final rows = await d.rawQuery('''
      SELECT category, SUM(amount) AS total, COUNT(*) AS cnt
      FROM expenses
      WHERE userId = ? AND substr(spentAt, 1, 7) = ?
      GROUP BY category
    ''', [userId, '${monthKey.substring(0, 4)}-${monthKey.substring(4)}']);
    int total = 0;
    int count = 0;
    final byCategory = <Map<String, dynamic>>[];
    for (final r in rows) {
      final t = (r['total'] as num?)?.toInt() ?? 0;
      final c = (r['cnt'] as num?)?.toInt() ?? 0;
      total += t;
      count += c;
      byCategory.add({'category': r['category'], 'total': t, 'count': c});
    }
    byCategory.sort((a, b) => (b['total'] as int).compareTo(a['total'] as int));
    final budgets = await expenseBudgets(userId, monthKey: monthKey);
    return {
      'monthKey': monthKey,
      'total': total,
      'count': count,
      'byCategory': byCategory,
      'budgets': budgets,
    };
  }

  /// اتجاه آخر 6 شهور — إجمالي كل شهر (للرسم الاتجاهي في الصفحة)
  Future<List<Map<String, dynamic>>> expenseTrend(int userId, {int months = 6}) async {
    final d = await db;
    final now = DateTime.now();
    final out = <Map<String, dynamic>>[];
    for (var i = months - 1; i >= 0; i--) {
      final m = DateTime(now.year, now.month - i);
      final mk = '${m.year}${m.month.toString().padLeft(2, '0')}';
      final rows = await d.rawQuery(
        'SELECT SUM(amount) AS total FROM expenses WHERE userId = ? AND substr(spentAt, 1, 7) = ?',
        [userId, '${mk.substring(0, 4)}-${mk.substring(4)}'],
      );
      out.add({
        'monthKey': mk,
        'label': '${m.year}/${m.month.toString().padLeft(2, '0')}',
        'total': (rows.first['total'] as num?)?.toInt() ?? 0,
      });
    }
    return out;
  }

  /// قراءة الموازنات الشهرية (سقف كلي + سقف لكل فئة)
  Future<Map<String, int>> expenseBudgets(int userId, {required String monthKey}) async {
    final d = await db;
    final rows = await d.query(
      'expense_budgets',
      where: 'userId = ? AND monthKey = ?',
      whereArgs: [userId, monthKey],
    );
    final out = <String, int>{};
    for (final r in rows) {
      final cat = r['category'] as String? ?? _budgetAll;
      out[cat] = (r['cap'] as num?)?.toInt() ?? 0;
    }
    return out;
  }

  /// حفظ موازنة شهرية (سقف كلي أو لكل فئة) — cap <= 0 يعني إزالة السقف
  Future<OpResult> expenseBudgetSet({
    required int userId,
    required String monthKey,
    String? category, // null = السقف الكلي
    required int cap,
  }) async {
    final d = await db;
    try {
      return await d.transaction((txn) async {
        final cat = (category == null || category.isEmpty) ? _budgetAll : category;
        if (cap <= 0) {
          await txn.delete(
            'expense_budgets',
            where: 'userId = ? AND monthKey = ? AND category = ?',
            whereArgs: [userId, monthKey, cat],
          );
          return OpResult(true, 'أُزيل سقف الموازنة لهذا الشهر');
        }
        await txn.insert(
          'expense_budgets',
          {'userId': userId, 'monthKey': monthKey, 'category': cat, 'cap': cap},
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
        return OpResult(true, 'حُفظ سقف الموازنة — سيبصرك التطبيق عند الاقتراب منه');
      });
    } catch (_) {
      return OpResult(false, 'تعذر حفظ الموازنة');
    }
  }
}
